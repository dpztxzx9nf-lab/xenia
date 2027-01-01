extends "res://tools/qa_open_world.gd"
## Locational zombie hits and melee knockback, played alone in the open world.
## godot --headless --path godot res://tools/qa_zombie_hits.tscn -- --no-signin

const Zombie := preload("res://scripts/zombie.gd")
const Melee := preload("res://scripts/melee.gd")
const Sounds := preload("res://scripts/melee_sounds.gd")
const Ragdoll := preload("res://scripts/zombie_ragdoll.gd")

const FIELD := [&"airfield", 0.0, -170.0]

var _next := 9800


func _ready() -> void:
	Engine.max_fps = 0
	seed(11)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	ok("the player and melee brawl loaded", p.player != null and p.player.brawl != null)
	await field()
	await _check_headshots()
	await _check_legs()
	await _check_torso()
	await _check_melee()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func field() -> void:
	clear_zombies()
	put(Places.stand(FIELD) + Vector3.UP * 0.1)
	face(Vector3.RIGHT)
	p.player.camera_rig.pitch = 0.0
	p.player.health = p.player.max_health
	await ticks(12)


func clear_zombies() -> void:
	for zombie in p._zombies.values():
		zombie.queue_free()
	p._zombies.clear()


func dummy(ahead: float, kind := 0) -> CharacterBody3D:
	_next += 1
	p._packs[0].left = 1
	var at: Vector3 = p.player.global_position + Vector3(ahead, 0.05, 0.0)
	var zombie: CharacterBody3D = p._make_zombie(_next, at, false, kind, false, 0, 0, PI * 0.5)
	zombie.notice_range = 40.0
	zombie.chase_speed = 2.15
	zombie._hit_cd = 99.0
	zombie.health = 40.0
	zombie.full_health = 40.0
	return zombie


func _check_headshots() -> void:
	ok("headshots still deal double", is_equal_approx(p.player.HEADSHOT, 2.0), p.player.HEADSHOT)
	ok("the player has a headshot feedback hook", p.player.has_method("headshot_felt"))
	var z := dummy(8.0)
	await ticks(8)
	p.player.equip_weapon("m4")
	await ticks(4)
	var before: float = z.health
	p.player._hurt_combat_target(z, 1.0, Zombie.Zone.BODY)
	var body: float = before - z.health
	before = z.health
	p.player._mark_hit(Zombie.Zone.HEAD, 2.0)
	ok("a headshot marks gold and remembers the head", p.player.hit_was_head and p.player.hit_marker_tint == Color("FFC23D"))
	p.player._hurt_combat_target(z, 1.0, Zombie.Zone.HEAD)
	var head: float = before - z.health
	ok("a headshot takes twice what the round is worth, and the body less than that", is_equal_approx(head, 2.0) and is_equal_approx(body, Zombie.FLESH_TAKES), [body, head])
	z.hit_by = "m4"
	z.hit_from = p.player.global_position
	z.hit_dir = Vector3.ZERO
	z.take_hit(z.health + 0.2, Zombie.Zone.HEAD)
	await ticks(8)
	ok("a headshot kill starts a ragdoll or a grounded fall", z.dead and (z.humanoid.has_ragdoll() or z.humanoid.dead), z.humanoid.has_ragdoll())
	ok("ragdolls stay available off a dedicated server", Ragdoll.can_simulate())


func _check_legs() -> void:
	await field()
	var z := dummy(7.0)
	z._chasing = true
	z.player = p.player
	await ticks(40)  # It has to come round first.
	var cruise := 0.0
	for i in 18:
		await get_tree().physics_frame
		cruise = maxf(cruise, z.velocity.slide(Vector3.UP).length())
	z.hit_by = "m4"
	z.hit_from = p.player.global_position
	z.take_hit(0.4, Zombie.Zone.LEGS)
	ok("one leg shot buckles a knee without dropping them", not z.crawling and not z.dead and z._cripple > 1.0 and z._stunned > 0.0, [z._cripple, z._stunned, z.crawling])
	await ticks(20)
	var limp := 0.0
	for i in 24:
		await get_tree().physics_frame
		limp = maxf(limp, z.velocity.slide(Vector3.UP).length())
	ok("and then they limp, slower than they charged", limp < cruise * 0.85 and z._cripple > 0.0, [cruise, limp, z._cripple])
	var brute := dummy(7.0, Zombie.Kind.BRUTE)
	brute.health = 40.0
	brute.full_health = 40.0
	brute.take_hit(0.8, Zombie.Zone.LEGS)
	ok("a brute is not crippled by a leg shot", not brute.crawling and brute._cripple == 0.0, brute._cripple)
	await ticks(100)
	ok("the limp wears off", z._cripple == 0.0, z._cripple)


func _check_torso() -> void:
	await field()
	var z := dummy(8.0)
	await ticks(10)
	z.hit_by = "m4"
	z.hit_from = p.player.global_position
	z.hit_dir = Vector3.ZERO
	z.velocity = Vector3.ZERO
	z.take_hit(0.2, Zombie.Zone.BODY)
	var push := z.velocity.slide(Vector3.UP)
	var away: Vector3 = (z.global_position - p.player.global_position).slide(Vector3.UP).normalized()
	ok("a torso hit shoves away from the shooter", push.length() > 1.0 and push.normalized().dot(away) > 0.9, [push.length(), push.normalized().dot(away)])
	ok("and flinches in proportion to the rifle", z.humanoid._jolt_speed.length() > 1.0 or z._flinch_t > 0.0, z._flinch_t)
	ok("without dropping navigation or killing them", not z.dead and z.is_inside_tree())


func _check_melee() -> void:
	await field()
	p.player.equip_weapon("baseball_bat")
	await ticks(6)
	var z := dummy(1.55)
	z.health = 50.0
	z.full_health = 50.0
	await ticks(6)
	var from := z.global_position
	p.player._how = Melee.How.SWING
	var along: Vector3 = p.player.cam_forward.slide(Vector3.UP).normalized()
	p.player._hurt_combat_target(z, 1.2, Zombie.Zone.MELEE)
	ok("a melee hit aims knockback along the camera", along.length() > 0.1, along)
	await ticks(8)
	var moved := (z.global_position - from).slide(Vector3.UP)
	ok("and pushes the live zombie that way", moved.dot(along) > 0.04 or z.velocity.slide(Vector3.UP).dot(along) > 0.6, [moved, z.velocity])
	p.player.brawl.struck(z, Melee.How.SWING, false, true)
	ok("a flesh hit plays the crunch cue", p.player.brawl.cues.get("crunch", 0) >= 1, p.player.brawl.cues)
	var sound: AudioStreamWAV = Sounds.cue("crunch")
	ok("the crunch is a short grounded cue", sound.get_length() < 0.4 and sound.data.size() > 100, sound.get_length())
	var held: float = p.player.brawl.hitstop(0.04)
	ok("hitstop stays brief", held >= 0.03 and held <= 0.05, held)
	z.hit_by = "baseball_bat"
	z.struck_how = Melee.How.SWING
	z.hit_from = p.player.global_position
	z.hit_dir = Vector3.RIGHT
	z.take_hit(z.health + 1.0, Zombie.Zone.MELEE)
	await ticks(10)
	ok("a killing melee blow ragdolls or drops the body", z.dead and (z.humanoid.has_ragdoll() or z.humanoid.dead), z.humanoid.has_ragdoll())
	ok("the game clock never changes", Engine.time_scale == 1.0 and not get_tree().paused)
