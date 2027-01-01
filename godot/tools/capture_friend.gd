extends Node
## The player on the right and, on the left, the same player as a friend's game draws them: from
## nothing but what this game sends. Whatever differs is something that friends see wrongly.
## xvfb-run godot --path godot --resolution 1000x720 res://tools/capture_friend.tscn -- --no-signin --out=<folder> [--only=run,aim] [--skin=drift]
## In real time: what a friend sees is drawn by the real clock.

const APART := 1.7  # Metres between the two.
## Name, what is in the hands, keys held, seconds, and what is done on the way: [after seconds, what].
const SCENES: Array[Array] = [
	["rifle", "m4", [], 0.8, []],
	["aim", "m4", ["weapon_aim"], 0.9, []],
	["walk", "m4", ["move_forward"], 1.2, []],
	["aimwalk", "m4", ["move_right", "weapon_aim"], 1.2, []],
	["sprint", "m4", ["move_forward", "sprint"], 1.3, []],
	["back", "m4", ["move_back"], 1.1, []],
	["crouch", "m4", ["crouch"], 0.9, []],
	["crouchwalk", "m4", ["crouch", "move_forward"], 1.2, []],
	["dive", "m4", ["move_forward", "sprint"], 1.5, [[1.1, "dive"]]],
	["downed", "m4", [], 1.0, [[0.1, "down"]]],
	["jump", "m4", ["move_forward"], 0.75, [[0.45, "jump"]]],
	["slide", "m4", ["move_forward", "sprint"], 1.55, [[1.2, "crouch"]]],
	["reload", "m4", [], 1.1, [[0.0, "attack"], [0.3, "reload"]]],
	["fire", "m4", ["attack"], 0.7, []],
	["pistol", "glock", ["weapon_aim"], 0.9, []],
	["shotgun", "mossberg", ["move_forward"], 1.0, []],
	["bow", "bow", ["attack"], 1.0, []],
	["sniper", "svch", ["weapon_aim"], 0.9, []],
	["rpg", "rpg", [], 0.9, []],
	["katana", "katana", [], 0.55, [[0.35, "attack"]]],
	["bat", "baseball_bat", ["move_forward", "sprint"], 1.1, []],
	["windup", "sledgehammer", ["attack"], 1.0, []],
	["smash", "sledgehammer", ["attack"], 1.05, [[0.9, "let go"]]],
	["saw", "chainsaw", ["attack"], 0.9, []],
	["hands", "", ["move_forward", "sprint"], 1.1, []],
	["throw", "m4", [], 0.75, [[0.4, "act:throw"]]],
	["eat", "m4", [], 1.2, [[0.3, "act:consume"]]],
	["kick", "m4", [], 0.55, [[0.3, "kick"]]],
	["up", "m4", ["weapon_aim"], 0.9, [[0.0, "pitch:0.6"]]],
	["fitted", "m4", [], 0.8, [[0.0, "parts:holo,suppressor,grip,drum"], [0.0, "paint:desert_gold"]]],
	["fitted2", "ak", [], 0.8, [[0.0, "parts:scope,brake,bipod,tactical"], [0.0, "paint:od"]]],
	["fitted3", "glock", [], 0.8, [[0.0, "parts:micro,suppressor,extended"], [0.0, "paint:silver"]]],
	["painted", "katana", [], 0.8, [[0.0, "paint:prisma"]]],
	["modded", "nail_bat", [], 0.8, [[0.0, "mod:battery_coil"]]],
	["bottle", "glock", ["weapon_aim"], 0.8, [[0.0, "parts:bottle"]]],
	["pipe", "pipe_shotgun", [], 0.8, []],
	["down", "m4", ["weapon_aim"], 0.9, [[0.0, "pitch:-0.6"]]],
	["lamp", "glock", ["move_forward"], 0.9, [[0.0, "night"], [0.0, "lamp"]]],
	["lampdown", "m4", ["weapon_aim"], 0.9, [[0.0, "night"], [0.0, "lamp"], [0.0, "pitch:-0.4"]]],
	["lampfar", "m4", [], 0.9, [[0.0, "night"], [0.0, "lamp"], [0.0, "far"]]],
	["lampaway", "m4", [], 0.9, [[0.0, "night"], [0.0, "lamp"], [0.0, "behind"]]],
	["gunlight", "m4", ["weapon_aim"], 0.9, [[0.0, "night"], [0.0, "parts:light"], [0.0, "behind"]]],
	["hook", "m4", [], 0.75, [[0.0, "wall"], [0.0, "pitch:0.25"], [0.1, "hook"]]],
	["leanr", "m4", ["weapon_aim"], 1.0, [[0.6, "lean:1"], [0.0, "behind"]]],
	["leanl", "m4", ["weapon_aim"], 1.0, [[0.6, "lean:-1"]]],
	["laser", "m4", ["weapon_aim"], 0.9, [[0.0, "night"], [0.0, "parts:laser"], [0.0, "behind"]]],
]

var out := "user://"
var _only := PackedStringArray()
var _skin := "drift"
var _player: CharacterBody3D
var _friend: Node3D
var _eye: Camera3D
var _pitch := 0.0
var _beat := 0
var _behind := false
var _far := false
var _wall: StaticBody3D
var _lean: Node
var _torch: TacticalFlashlight
var _sun: DirectionalLight3D
var _air: Environment


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var part := arg.split("=")
		match part[0]:
			"--out": out = part[1]
			"--only": _only = part[1].split(",")
			"--skin": _skin = part[1]
	Career.use_qa_account("capture_friend")
	RenderingServer.render_loop_enabled = false
	Boot.player_skin = _skin
	_make_room()
	_player = load("res://scenes/player.tscn").instantiate()
	Boot.flat_world = true
	_player.flat_ground = true
	add_child(_player)
	var rig: Node3D = load("res://scripts/orbit_camera.gd").new()
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	rig.add_child(camera)
	rig.target = _player
	add_child(rig)
	_player.camera_rig = rig
	_friend = load("res://scripts/remote_player.gd").new()
	add_child(_friend)
	_friend.apply_look({"skin": _skin, "tint": Boot.player_tint, "female": true})
	_player.net_shot.connect(func(from: Vector3, ends: Array) -> void: _friend.show_shot({"from": _list(from), "ends": ends.map(_list)}))
	_player.net_swing.connect(func() -> void: _friend.show_shot({"swing": true, "hv": int(_player.brawl.smashing)}))
	_player.net_kick.connect(func() -> void: _friend.show_shot({"swing": true, "kick": true}))
	get_viewport().canvas_cull_mask = 0  # No words in the way.
	await _wait(30)
	for scene: Array in SCENES:
		if _only.is_empty() or scene[0] in _only:
			await _play_out(scene)
	get_tree().quit()


func _make_room() -> void:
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
	sun.rotation = Vector3(-0.9, -2.6, 0)
	sun.shadow_enabled = true
	add_child(sun)
	_sun = sun
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.background_mode = Environment.BG_COLOR
	air.environment.background_color = Color("9fb4c0")
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color.WHITE
	air.environment.ambient_light_energy = 0.5
	add_child(air)
	_air = air.environment
	_eye = Camera3D.new()
	_eye.fov = 36.0
	add_child(_eye)


func _wait(frames: int) -> void:
	for i in frames:
		if not _player.dying:
			_player.health = 100.0
		_player.look_yaw = 0.0
		_player.camera_rig.yaw = 0.0
		_player.camera_rig.pitch = _pitch
		_beat += 1
		if _beat % 4 == 0:  # 15 times a second, as play.gd does.
			_tell()
		await get_tree().physics_frame


func _tell() -> void:
	var st: Dictionary = JSON.parse_string(JSON.stringify(_player.net_state()))
	for key: String in ["p", "ml", "gh"]:
		if st.has(key):
			for k in 3:
				st[key][k] += _aside()[k]
	_friend.push_state(st)


func _aside() -> Vector3:
	return _player.global_basis.x.slide(Vector3.UP).normalized() * APART


func _play_out(scene: Array) -> void:
	_player.global_position = Vector3(0, 0.05, 0)
	_player.velocity = Vector3.ZERO
	_pitch = 0.0
	_behind = false
	_far = false
	if _wall:
		_wall.queue_free()
		_wall = null
	_make_dark(false)
	if scene[1] != "":
		_player.give_weapon(scene[1])
	_player._set_weapon(scene[1])
	_player.resupply_match_ammo()
	await _wait(50)
	for key: String in scene[2]:
		Input.action_press(key)
	var left: Array = scene[4].duplicate()
	for i in roundi(scene[3] * 60.0):
		while not left.is_empty() and i >= left[0][0] * 60.0:
			_do(left.pop_front()[1])
		await _wait(1)
	get_tree().paused = true
	print(scene[0], "  ", JSON.stringify(_player.net_state()))
	var toward := -_player.global_basis.z.slide(Vector3.UP).normalized() * (-1.0 if _behind else 1.0)
	var middle := _player.global_position + _aside() * 0.5 + Vector3.UP * 0.95
	_eye.global_position = middle + toward * (60.0 if _far else 4.6) + Vector3.UP * 0.4
	_eye.look_at(middle)
	_eye.reset_physics_interpolation()  # Or it glides over from the last picture.
	_eye.make_current()
	_friend._process(0.0)  # Their lamp looks different from in front.
	RenderingServer.render_loop_enabled = true
	for i in 2:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(out.path_join("%s.jpg" % scene[0]), 0.92)
	RenderingServer.render_loop_enabled = false
	get_tree().paused = false
	_player.camera_rig.camera.make_current()
	for key: String in scene[2]:
		Input.action_release(key)
	if _player.dying:
		_player.revive(100.0)
	await _wait(20)
	if _player.net_crouching or _player.net_prone:
		_do("crouch")
		await _wait(20)


func _make_dark(dark: bool) -> void:
	WorldStimuli.darkness = 1.0 if dark else 0.0
	_sun.visible = not dark
	_air.ambient_light_energy = 0.04 if dark else 0.5
	_air.background_color = Color("06080c") if dark else Color("9fb4c0")
	if _torch:
		_torch.on = false


func _do(what: String) -> void:
	if what == "night":
		_make_dark(true)
		return
	if what == "wall":
		_wall = StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		(shape.shape as BoxShape3D).size = Vector3(30, 8, 2)
		_wall.add_child(shape)
		_wall.position = Vector3(0, 4, -17)
		add_child(_wall)
		return
	if what == "hook":
		_player.grapple.enabled = true
		print("     hook ", _player.grapple.fire(), " ", _player.grapple.refused)
		return
	if what.begins_with("lean:"):
		if _lean == null:
			_lean = preload("res://scripts/siege_tactics/ads_lean_controller.gd").new()
			_lean.setup(_player)
			add_child(_lean)
		_lean._pad_side = int(what.trim_prefix("lean:"))
		return
	if what == "let go":
		Input.action_release("attack")
		return
	if what == "far":
		_far = true
		return
	if what == "behind":
		_behind = true
		return
	if what == "lamp":
		if _torch == null:
			_torch = TacticalFlashlight.new()
			_player.add_child(_torch)
		_torch.on = true
		return
	if what.begins_with("act:"):
		_player.act(what.trim_prefix("act:"))
	elif what == "down":
		_player.go_down()
	elif what.begins_with("parts:"):
		WeaponBuild.in_field = true
		WeaponBuild.set_field(_player.weapon, Array(what.trim_prefix("parts:").split(",")))
	elif what.begins_with("mod:"):
		WeaponBuild.Mods.fitted = {_player.weapon: [what.trim_prefix("mod:")]}
		WeaponBuild.mods_changed()
	elif what.begins_with("paint:"):
		WeaponBuild.apply_finish(_player.weapon, what.trim_prefix("paint:"))
		WeaponBuild.changed.emit()
	elif what.begins_with("pitch:"):
		_pitch = float(what.trim_prefix("pitch:"))
	else:
		Input.action_press(what)
		get_tree().create_timer(0.1).timeout.connect(Input.action_release.bind(what))


func _list(at: Vector3) -> Array:
	at += _aside()
	return [at.x, at.y, at.z]
