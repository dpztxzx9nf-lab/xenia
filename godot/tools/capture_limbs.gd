extends Node3D
## Pictures of zombies that lose limbs, standing and dead:
## xvfb-run godot --path godot --fixed-fps 60 res://tools/capture_limbs.tscn -- --out=DIR

const Zombie := preload("res://scripts/zombie.gd")
const Limbs := preload("res://scripts/zombie_limbs.gd")

var out := "/tmp/shots"
var eye := Camera3D.new()
var still: Array[CharacterBody3D] = []


func _ready() -> void:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--out="):
			out = word.trim_prefix("--out=")
	var floor_ := StaticBody3D.new()
	var hull := CollisionShape3D.new()
	hull.shape = WorldBoundaryShape3D.new()
	floor_.add_child(hull)
	var ground := MeshInstance3D.new()
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(60, 60)
	ground.mesh = sheet
	ground.material_override = Boot.matte(Color("5E5A52"))
	floor_.add_child(ground)
	add_child(floor_)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.6, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.background_mode = Environment.BG_COLOR
	air.environment.background_color = Color("9AA5AD")
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color("B9C2C8")
	air.environment.ambient_light_energy = 0.6
	add_child(air)
	eye.fov = 45
	add_child(eye)
	eye.current = true
	await _run()
	get_tree().quit()


func zombie(at: Vector3, id: int, kind := 0, variant := 0, state := 0) -> CharacterBody3D:
	var one := CharacterBody3D.new()
	one.set_script(Zombie)
	one.arena_id = id
	one.kind = kind
	one.variant = variant
	one.start_state = state
	one.position = at
	one.rotation.y = PI  # Looks at the camera.
	add_child(one)
	one.health = [3.0, 2.4, 13.0, 40.0][kind]
	one.full_health = one.health
	one.set_physics_process(false)  # It stays where it is put, and only its body moves.
	still.append(one)
	return one


func _process(delta: float) -> void:
	for one in still:
		if is_instance_valid(one) and one.dead:
			one.set_physics_process(true)
		if is_instance_valid(one) and not one.dead:
			one.humanoid.animate(delta, one.get_meta(&"pace", 0.0), one.get_meta(&"pace", 0.0) > 4.0, true)


func look(from: Vector3, to: Vector3) -> void:
	eye.look_at_from_position(from, to)


func shoot(title: String) -> void:
	# Frames nobody looks at are not drawn, which needs --fixed-fps.
	RenderingServer.render_loop_enabled = true
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, title])
	RenderingServer.render_loop_enabled = false


func _clean() -> void:
	for child in get_children():
		if child is RigidBody3D:
			child.queue_free()
	Zombie.FX.Pool.of(self).blood.clear()


func wait(seconds: float) -> void:
	for i in int(seconds * 60.0):
		await get_tree().process_frame


## Shoot it from here at this limb, as a player would.
func hit(one: CharacterBody3D, limb: int, depth: int, weapon: String, amount: float, from: Vector3) -> void:
	var to: Vector3 = one.humanoid.limb_place(limb, depth)
	var met: Dictionary = one.humanoid.intersect_skin(from, to + (to - from).normalized())
	one.hit_from = Vector3(from.x, 0, from.z)
	one.hit_by = weapon
	one.hit_at = met.get("position", Vector3.ZERO)
	one.take_hit(amount, Zombie.Zone.BODY if Limbs.is_arm(limb) else Zombie.Zone.LEGS)


func _run() -> void:
	# Each look with another set of losses, seen quietly.
	var sets := [0b10, 0b0001, 0b1100, 0b0110, 0b0011, 0b1001, 0b0101]
	for i in 6:
		var one := zombie(Vector3(-2.5 + i, 0, 0), i, 0 if i < 4 else (1 if i == 4 else 2))
		one.show_lost(sets[i], true)
	look(Vector3(0, 1.6, 5.4), Vector3(0, 0.95, 0))
	await wait(0.5)
	await shoot("lineup")
	for child in get_children():
		if child is Zombie:
			child.queue_free()
	await wait(0.1)
	# One arm shot off, in steps.
	var one := zombie(Vector3.ZERO, 0)
	look(Vector3(0.9, 1.45, 2.0), Vector3(0, 1.05, 0))
	await wait(0.6)
	hit(one, 0, 1, "ak", 1.05, Vector3(0.5, 1.5, 6.0))
	print("lost after a rifle round to the hand: ", one.lost)
	for k in 4:
		await wait(0.05)
		await shoot("hand%d" % k)
	hit(one, 0, 2, "ak", 1.05, Vector3(0.5, 1.5, 6.0))
	await wait(0.5)
	hit(one, 1, 2, "machete", 1.0, Vector3(0.5, 1.5, 6.0))
	print("then ", one.lost, " health ", one.health)
	await wait(0.4)
	await shoot("arms")
	look(Vector3(0.35, 1.35, 0.95), Vector3(0.1, 1.05, 0))
	await shoot("arms_close")
	one.queue_free()
	_clean()
	# A foot goes, and it crawls.
	one = zombie(Vector3.ZERO, 1)
	look(Vector3(1.3, 1.1, 2.2), Vector3(0, 0.5, 0))
	await wait(0.6)
	hit(one, 2, 1, "ak", 1.05, Vector3(0.5, 1.5, 6.0))
	print("foot: ", one.lost, " crawls ", one.crawling)
	for k in 3:
		await wait(0.12)
		await shoot("foot%d" % k)
	await wait(1.5)
	await shoot("crawl")
	one.queue_free()
	_clean()
	await wait(0.1)
	# Killed by a .50 to the arm, and by a blast.
	one = zombie(Vector3(-0.7, 0, 0), 2)
	var two := zombie(Vector3(0.9, 0, 0), 3)
	look(Vector3(0.6, 1.9, 3.6), Vector3(0, 0.6, -0.6))
	await wait(0.6)
	hit(one, 1, 2, "cal50", 4.6, Vector3(0.5, 1.5, 6.0))
	two.hit_from = Vector3(0.9, 0, 3)
	two.take_hit(9.0, Zombie.Zone.BLAST)
	print("fifty: ", one.lost, " dead ", one.dead, "  blast: ", two.lost)
	for k in 3:
		await wait(0.13)
		await shoot("kill%d" % k)
	await wait(2.0)
	await shoot("dead")
	one.queue_free()
	two.queue_free()
	_clean()
	# In their gear, and a blade up close.
	var worn := [1, 1, 5, 6, 1, 3]
	for i in 6:
		one = zombie(Vector3(-2.5 + i, 0, 0), 20 + i, 0, worn[i])
		one.show_lost([0b10, 0b01000000, 0b1100, 0b00010000, 0b0011, 0b01000010][i], true)
	look(Vector3(0, 1.6, 5.4), Vector3(0, 0.95, 0))
	await wait(0.5)
	await shoot("gear")
	look(Vector3(-0.5, 1.0, 2.6), Vector3(-0.5, 0.7, 0))
	await shoot("gear_close")
	for old in still:
		if is_instance_valid(old):
			old.queue_free()
	one = zombie(Vector3.ZERO, 40)
	look(Vector3(1.0, 1.45, 1.7), Vector3(0, 1.05, 0))
	await wait(0.6)
	hit(one, 0, 2, "fire_axe", 4.0, Vector3(0.5, 1.5, 1.6))
	print("axe: ", one.lost, " ", one.dead)
	for k in 2:
		await wait(0.09)
		await shoot("axe%d" % k)
