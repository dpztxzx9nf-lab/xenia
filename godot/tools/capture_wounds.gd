extends Node
## A limp from in front and behind, and what the screen says of each wound.
## xvfb-run godot --path godot --resolution 1280x720 res://tools/capture_wounds.tscn -- --no-signin --out=<folder> [--limp | --friend]

const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

var p: Node3D
var out := "user://"
var limp_only := false
var with_friend := false
var walks := Vector3.ZERO  # Where the friend is, seen from the player, and how fast they go.
var pace := 0.0
var beat := 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--limp":
			limp_only = true
		elif arg == "--friend":
			with_friend = true
		elif arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	RenderingServer.render_loop_enabled = false
	Career.use_qa_account("capture_wounds")
	if limp_only:
		await _limp()
		get_tree().quit()
		return
	if with_friend:  # Only somebody saying what another game would.
		Net.set_process(false)
		Net.connected = true
		Net.local_id = 1
		Net.peers = {2: true}
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(12)
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	if is_instance_valid(p.first_steps):
		p.first_steps.queue_free()
	var pad: Dictionary = p.zone.field.poi(&"main_street")
	# Beside the road. For a while after a jump the road is still drawn too high, and hides feet and blood.
	var from := Vector2(pad["x"], pad["z"]) + Vector2(-13, 40)
	p.player.global_position = p.zone.to_global(Vector3(from.x, Places.height_at(from.x, from.y) + 0.3, from.y))
	p.zone.terrain.flush()
	p.zone.pois.flush()
	p.zone.atmosphere.time_of_day = 11.0
	p.zone.atmosphere.snap()
	await _wait(60, 10)
	var kit: Node = p.survival
	kit.played = 1e5
	if with_friend:
		await _friend(kit)
	else:
		await _words(kit)
	get_tree().quit()


## Eight moments of one pair of steps on a bare floor, broken and in a splint.
func _limp() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.mesh.size = Vector2(400, 400)
	ground.add_child(floor_mesh)
	add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, -0.9, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var body: CharacterBody3D = load("res://scenes/player.tscn").instantiate()
	body.flat_ground = true
	add_child(body)
	var eye := Camera3D.new()
	eye.fov = 40.0
	add_child(eye)
	Input.action_press("move_forward")
	for state: Array in [["broken", 1.0], ["splint", 0.4]]:
		for view: Array in [["back", Vector3(0, 0.2, 3.4)], ["side", Vector3(-3.4, 0.2, 0)]]:
			for i in 60:
				body.humanoid.limp = state[1]
				body.match_pace = preload("res://scripts/survival/wounds.gd").LAME_WALK if state[1] == 1.0 else 1.0
				await get_tree().physics_frame
			for i in 8:
				for k in 6:
					await get_tree().physics_frame
				eye.look_at_from_position(body.global_position + Vector3(0, 0.95, 0) + view[1], body.global_position + Vector3(0, 0.9, 0))
				eye.make_current()
				RenderingServer.render_loop_enabled = true
				get_tree().paused = true
				for k in 3:
					await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(out.path_join("limp-%s-%s-%d.png" % [state[0], view[0], i]))
				get_tree().paused = false
				RenderingServer.render_loop_enabled = false
	Input.action_release("move_forward")


## A friend limps across, bleeding, and is bandaged. Then the wheel.
func _friend(kit: Node) -> void:
	p._names[2] = "Sam"
	kit.bleeding = false  # Left over from the last time.
	kit.wounds.clear()
	kit.satchel.bandages = 3
	p.player.humanoid.visible = true
	walks = Vector3(-5.0, 0, -2.6)
	pace = 1.9
	while walks.x < 0.3:
		await _wait(1)
	await _shot("7-friend-limps", 0, Vector3(0.6, 1.4, 0.3))
	pace = 0.0
	walks = Vector3(0.45, 0, -1.7)
	await _wait(50)
	Input.action_press("interact")
	await _wait(12, 60)
	await _shot("8-friend-bandaged", 0)
	Input.action_release("interact")
	kit.bleeding = true
	p.hud.wheel.open(KEY_X)
	p.hud.wheel.at = p.hud.wheel.items.find("aid")
	await _shot("9-wheel")


func _tell() -> void:
	beat += 1
	walks.x += pace / 60.0
	if beat % 3 != 0:
		return
	var at: Vector3 = p.player.global_position + walks
	var turn := -PI * 0.5 if pace > 0.0 else PI
	Net.message.emit(2, {"t": "state", "p": WorldNet.pack_vec3(at + p._frame), "q": [0, sin(turn * 0.5), 0, cos(turn * 0.5)], "s": pace, "w": "", "hp": 46.0, "dn": false, "fl": true, "wd": 3})


func _words(kit: Node) -> void:
	kit.satchel.clear()
	kit.bleeding = true
	await _shot("1-bleeding")
	kit.satchel.bandages = 3
	p.trading.scrap = 40
	kit.bleeding = false
	kit.break_leg()
	await _shot("2-leg")
	kit.satchel.bandages = 0
	kit.bitten()
	await _shot("3-bitten")
	kit.wounds.mend_leg()
	kit.wounds.bite = 605.0
	await _shot("4-burning")
	kit.wounds.clear()
	kit.satchel.antibiotics = 2
	kit.satchel.bandages = 2
	p.hud.kit._open_pack()
	await _shot("5-backpack")
	p.hud.kit._close_pack() if p.hud.kit.has_method("_close_pack") else p.hud.kit._open_pack()
	var from_here: Vector3 = p.player.global_position
	preload("res://scripts/world_gen/loot_spill.gd").burst(p, from_here + Vector3(0, 0.8, -1.6), [["antibiotics", 1], ["bandage", 1], ["medkit", 1]])
	await _wait(80)
	await _shot("6-ground", 0, Vector3(0, 1.5, -0.9))


func _shot(name: String, settle := 30, eye := Vector3.ZERO) -> void:
	await _wait(settle)
	var rig: Node3D = p.player.camera_rig
	var camera: Camera3D = rig.camera
	var was := camera.global_transform
	if eye != Vector3.ZERO:
		camera.top_level = true
		var body: Vector3 = p.player.global_position
		var aim := body + Vector3.UP * 0.9 if absf(eye.x) + absf(eye.z) > 1.0 else body + Vector3(0, 0.0, -2.2)
		camera.look_at_from_position(body + eye, aim, Vector3.UP)
		camera.reset_physics_interpolation()
	RenderingServer.render_loop_enabled = true
	get_tree().paused = eye != Vector3.ZERO
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(out.path_join(name + ".jpg"), 0.9)
	get_tree().paused = false
	RenderingServer.render_loop_enabled = false
	if eye != Vector3.ZERO:
		camera.top_level = false
		camera.global_transform = was
	print("WROTE ", name)


func _wait(frames: int, pause := 0) -> void:
	for i in frames:
		p.player.health = 80.0
		p.player.look_yaw = 0.0
		p.player.camera_rig.yaw = 0.0
		p.player.camera_rig.pitch = -0.1
		if with_friend and walks != Vector3.ZERO:
			_tell()
		await get_tree().physics_frame
		if pause:
			OS.delay_msec(pause)
