extends Node3D
## Prone crawl, stance clearance, footstep and decoy radii, investigation pull, and a rear
## stealth takedown.
## godot --headless --path godot res://tools/qa_stealth_distractions.tscn -- --no-signin

const Zombie := preload("res://scripts/zombie.gd")
const Stance := preload("res://scripts/stealth/stealth_stance.gd")
const Decoys := preload("res://scripts/stealth/stealth_decoys.gd")
const Takedown := preload("res://scripts/stealth/stealth_takedown.gd")
const Awareness := preload("res://scripts/stealth/stealth_awareness.gd")
const Senses := preload("res://scripts/stealth/stealth_senses.gd")

var fails := 0
var player: CharacterBody3D
var stance: Stance
var decoys: Decoys
var takedown: Takedown
var senses: Senses


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["PASS" if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func _ready() -> void:
	Engine.max_fps = 0
	WorldStimuli.reset()
	var stage := _stage()
	await ticks(16)
	await _check_stances(stage)
	_check_radii()
	await _check_decoy(stage)
	await _check_takedown(stage)
	_check_senses()
	stage.queue_free()
	await ticks(2)
	WorldStimuli.reset()
	print("%s  qa_stealth_distractions, %d failed" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _stage() -> Node3D:
	var stage := Node3D.new()
	add_child(stage)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400.0, 1.0, 400.0)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position.y = -0.5
	stage.add_child(floor_body)
	player = load("res://scenes/player.tscn").instantiate()
	player.flat_ground = true
	player.position = Vector3(0.0, 0.05, 0.0)
	stage.add_child(player)
	var rig := Node3D.new()
	rig.set_script(load("res://scripts/orbit_camera.gd"))
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	camera.current = true
	rig.add_child(camera)
	rig.target = player
	player.camera_rig = rig
	stage.add_child(rig)
	stance = player.stealth
	decoys = Decoys.new()
	decoys.setup(self, null, player)
	stage.add_child(decoys)
	takedown = Takedown.new()
	takedown.setup(player, stance)
	player.takedown = takedown
	stage.add_child(takedown)
	senses = Senses.new()
	senses.setup(player, stance)
	stage.add_child(senses)
	return stage


func _zombie(stage: Node3D, at: Vector3, prey: Node3D = null) -> CharacterBody3D:
	var zombie := CharacterBody3D.new()
	zombie.set_script(Zombie)
	zombie.arena_id = 200 + stage.get_child_count()
	zombie.position = at
	zombie.player = prey
	zombie.chase_speed = 2.3
	zombie.notice_range = 8.0
	zombie.lose_range = 14.0
	stage.add_child(zombie)
	return zombie


func _lid(stage: Node3D, height: float) -> StaticBody3D:
	var lid := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 0.2, 4.0)
	shape.shape = box
	lid.add_child(shape)
	lid.position = Vector3(0.0, height, 0.0)
	stage.add_child(lid)
	return lid


func _check_stances(stage: Node3D) -> void:
	ok("starts standing", stance != null and not stance.is_low(), stance.stance if stance else -1)
	var stand_h := stance.capsule_height()
	ok("standing capsule is full height", stand_h > 1.7, stand_h)
	stance.force(Stance.Stance.CROUCH)
	await ticks(20)
	ok("crouch lowers the capsule", stance.capsule_height() < stand_h - 0.3, stance.capsule_height())
	ok("and counts as crouched", player.net_crouching)
	stance.force(Stance.Stance.PRONE)
	await ticks(24)
	ok("prone lowers it further", stance.capsule_height() < 0.85, stance.capsule_height())
	ok("and the player is prone", player.net_prone and stance.is_prone())
	var before := player.global_position
	Input.action_press("move_forward")
	await ticks(40)
	Input.action_release("move_forward")
	var crawled := player.global_position.distance_to(before)
	ok("prone crawl still moves", crawled > 0.25, crawled)
	ok("and stays slower than a crouch-walk would", crawled < 1.7 * 40.0 / 60.0 + 0.4, crawled)
	player.global_position = Vector3(0.0, 0.05, 0.0)
	player.velocity = Vector3.ZERO
	var lid := _lid(stage, 0.95)
	await ticks(4)
	stance.force(Stance.Stance.STAND)
	await ticks(8)
	ok("a low ceiling keeps the body from standing", stance.is_low(), stance.stance)
	lid.queue_free()
	await ticks(4)
	stance.force(Stance.Stance.CROUCH)
	await ticks(6)
	stance.force(Stance.Stance.STAND)
	await ticks(16)
	ok("with room overhead it stands again", not stance.is_low() and stance.capsule_height() > 1.6, stance.capsule_height())


func _check_radii() -> void:
	WorldStimuli.reset()
	WorldStimuli.footstep(Vector3.ZERO, false, false, self, true)
	var prone := WorldStimuli.strongest(Vector3(1.2, 0, 0))
	ok("a prone crawl is heard close by", prone != null)
	ok("and not at crouch range", WorldStimuli.strongest(Vector3(2.4, 0, 0)) == null)
	WorldStimuli.reset()
	WorldStimuli.footstep(Vector3.ZERO, true, false, self)
	ok("a crouch-walk carries further than a crawl", WorldStimuli.strongest(Vector3(2.4, 0, 0)) != null)
	ok("and less far than a walk", WorldStimuli.strongest(Vector3(5.0, 0, 0)) == null)
	WorldStimuli.reset()
	WorldStimuli.footstep(Vector3.ZERO, false, false, self)
	ok("a walk is heard at 10 m", WorldStimuli.strongest(Vector3(10, 0, 0)) != null)
	WorldStimuli.reset()
	WorldStimuli.footstep(Vector3.ZERO, false, true, self)
	ok("a sprint carries further than a walk", WorldStimuli.strongest(Vector3(16, 0, 0)) != null)
	WorldStimuli.reset()
	WorldStimuli.jumped(Vector3.ZERO, self)
	ok("a jump is as loud as a sprint", WorldStimuli.strongest(Vector3(16, 0, 0)) != null)
	WorldStimuli.reset()
	WorldStimuli.decoy(Vector3.ZERO, 20.0, self)
	ok("a rock decoy carries 18 m", WorldStimuli.strongest(Vector3(18, 0, 0)) != null)
	ok("and is a decoy", WorldStimuli.strongest(Vector3.ZERO).kind == WorldStimuli.Kind.DECOY)
	WorldStimuli.reset()
	ok("prone radius is the smallest", WorldStimuli.PRONE_RADIUS < WorldStimuli.CREEP_RADIUS \
			and WorldStimuli.CREEP_RADIUS < WorldStimuli.WALK_RADIUS \
			and WorldStimuli.WALK_RADIUS < WorldStimuli.RUN_RADIUS)


func _check_decoy(stage: Node3D) -> void:
	WorldStimuli.reset()
	player.position = Vector3(0.0, 0.05, 40.0)
	player.velocity = Vector3.ZERO
	await ticks(4)
	var zombie := _zombie(stage, Vector3(0.0, 0.05, 0.0), player)
	zombie.home = zombie.position
	zombie.home_range = 3.0
	await ticks(20)
	ok("starts unaware with nobody close", Awareness.of(zombie) == Awareness.State.UNAWARE, Awareness.of(zombie))
	decoys.give("rock")
	var rock: Node3D = decoys.throw_now("rock")
	ok("a rock can be thrown", rock != null)
	var land := Vector3(6.0, 0.1, 0.0)
	if rock:
		rock.global_position = land
		rock.velocity = Vector3.ZERO
		rock.flying = false
		rock.met({"position": land, "normal": Vector3.UP, "collider": null})
	await ticks(8)
	ok("the impact is a live decoy noise", WorldStimuli.strongest(land) != null \
			and WorldStimuli.strongest(land).kind == WorldStimuli.Kind.DECOY)
	await ticks(160)
	var left := zombie.global_position.distance_to(land)
	ok("the zombie walks toward the decoy", left < 4.5, "%.1f m left" % left)
	ok("and is investigating", Awareness.of(zombie) == Awareness.State.INVESTIGATING \
			or zombie.global_position.distance_to(land) < 2.2, Awareness.of(zombie))
	zombie.queue_free()
	if is_instance_valid(rock):
		rock.queue_free()
	WorldStimuli.reset()
	decoys.scrap_override = 6
	decoys.counts = {"rock": 0, "can": 0, "noisemaker": 0}
	ok("scrap makes a noisemaker", decoys.craft() and decoys.count_of("noisemaker") == 1)
	ok("and spends the scrap", decoys.scrap_override == 3, decoys.scrap_override)
	player.position = Vector3(0.0, 0.05, 0.0)


func _check_takedown(stage: Node3D) -> void:
	stance.force(Stance.Stance.CROUCH)
	await ticks(10)
	var zombie := _zombie(stage, Vector3(0.0, 0.05, 0.0))
	zombie.player = player
	zombie.notice_range = 4.0
	# Face north (-Z). Stand south of it, behind its back.
	zombie.set_physics_process(false)
	zombie.rotation.y = 0.0
	zombie.global_basis = Basis.IDENTITY
	player.global_position = zombie.global_position + Vector3(0.0, 0.0, 1.35)
	player.velocity = Vector3.ZERO
	await ticks(4)
	zombie.rotation.y = 0.0
	ok("the rear cone sees a crouched approach", takedown.from_rear(zombie), \
			(-zombie.global_basis.z).dot((player.global_position - zombie.global_position).normalized()))
	var front := zombie.global_position + Vector3(0.0, 0.0, -1.35)
	var saved := player.global_position
	player.global_position = front
	ok("the front is not a rear takedown", not takedown.from_rear(zombie))
	player.global_position = saved
	var health_before: float = zombie.health
	var seen := [0]
	player.net_swing.connect(func() -> void: seen[0] += 1)
	ok("a rear takedown lands", takedown.try_takedown())
	ok("and friends see the blow", seen[0] == 1, seen[0])
	ok("and deals the stealth bonus", zombie.dead or zombie.health <= health_before - 3.5, \
			"health %.1f -> %.1f dead=%s" % [health_before, zombie.health, zombie.dead])
	ok("the bonus is larger than a bare melee hit", Takedown.DAMAGE > 1.0)
	zombie.queue_free()
	await ticks(2)
	var other := _zombie(stage, Vector3(8.0, 0.05, 0.0))
	other.player = player
	player.global_position = other.global_position + Vector3(0.0, 0.0, -1.3)
	stance.force(Stance.Stance.STAND)
	await ticks(8)
	ok("standing in front has no takedown", takedown.ready_target() == null)
	other.queue_free()
	player.global_position = Vector3(0.0, 0.05, 0.0)


func _check_senses() -> void:
	stance.force(Stance.Stance.STAND)
	var open := senses.factor()
	stance.force(Stance.Stance.CROUCH)
	var crouched := senses.factor()
	stance.force(Stance.Stance.PRONE)
	var prone := senses.factor()
	ok("prone is harder to see than crouch", prone < crouched, "%.2f < %.2f" % [prone, crouched])
	ok("crouch is harder to see than standing", crouched < open, "%.2f < %.2f" % [crouched, open])
	WorldStimuli.darkness = 1.0
	stance.force(Stance.Stance.STAND)
	var night := senses.factor()
	ok("night lowers standing exposure", night < open, "%.2f < %.2f" % [night, open])
	WorldStimuli.darkness = 0.0
	stance.force(Stance.Stance.STAND)
