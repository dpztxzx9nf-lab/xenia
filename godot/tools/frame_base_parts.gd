extends Node
## What a fully built base costs at night, and what each part of it does. Everything is switched in turns,
## over and over in one run, so a laptop that gets warm slows all of them down alike.
## For a real graphics card, in a scratch copy of the game with its own saves:
##   godot --path godot --resolution 1920x1080 res://tools/frame_base_parts.tscn -- --no-signin
## --day             at eleven in the morning instead.
## --outside         seen from outside the walls instead of from the yard.
## --rounds=N        how often everything takes its turn (24).
## --infected        with those that roam there, and what they cost instead of the base's own parts.
## --shots=<folder>  only pictures from fixed places, to compare how it looks before and after a change.
## --profile         the costliest script functions, with and without the base, see profile_host.gd.
const CalmSky := preload("res://tools/calm_sky.gd")
const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const LAYOUT := ["turret", "armory", "gunsmith", "turret", "garage", "vault", "generator", "turret", "home", "tower", "tower", "tower", "garden", "greenhouse", "garden", "water"]
const BLOCK := 40
const SETTLE := 6
## "still" stops every script and all physics, so what is left is drawing.
const LEVERS := ["full", "no paths", "hidden", "asleep", "hidden and asleep", "no lamps", "no beams", "beams stand", "no shade", "no solids", "no particles", "no yard", "no walls", "no stations", "no farm", "still", "still hidden", "still no lamps", "still no paths"]
const INFECTED := ["full", "no steps", "no poses", "neither", "none in sight"]
## Name, where from and to where from the core, and the height of the eyes.
const SHOTS := [["yard", Vector3(0.5, 1.7, 12), Vector3(0, 1, -8)], ["back", Vector3(-1, 1.7, -12), Vector3(0, 1, 8)], ["above", Vector3(24, 18, 24), Vector3(0, 0, 0)], ["outside", Vector3(16, 1.7, 26), Vector3(0, 1.5, 0)],
	["home", Vector3(-5, 1.7, -5), Vector3(-10, 1.2, -10)], ["shops", Vector3(4, 1.7, 1), Vector3(12, 1.2, 1)], ["garden", Vector3(8, 1.7, 8), Vector3(13, 0.5, 13)]]

var p: Node
var bases: Node3D
var spot := Vector3.INF
var _undo: Array[Callable] = []
var _hour := 23.5
var _roam := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	var rounds := 24
	var shots := ""
	for arg in args:
		if arg.begins_with("--rounds="):
			rounds = int(arg.trim_prefix("--rounds="))
		elif arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
	_roam = "--infected" in args
	if "--day" in args:
		_hour = 11.0
	Save.path = "user://frame_base_parts.json"
	Save.wipe()
	RenderingServer.render_loop_enabled = shots == ""  # Not while it only waits.
	p = load("res://scenes/play.tscn").instantiate()
	p.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(p)
	await _wait(90)
	Engine.max_fps = 0
	OS.low_processor_usage_mode_sleep_usec = 1  # Without a window it would sleep until 6.9 ms are over.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	CalmSky.hold(get_tree())
	bases = p.player_bases
	p.player.max_health = 1e9
	p.player.health = 1e9
	for guess: Vector3 in [Places.stand([&"main_street", 70.0, 55.0]), Places.stand([&"camp", 48.0, 36.0]), Vector3(90, 0, 70)]:
		if bases.valid_surface(guess)["ok"]:
			spot = guess
			break
	await _stand(Vector3(0, 0.2, 3.4), Vector3.ZERO)
	if not bases.plant_core(spot):
		print("COST no base: ", bases.last_error)
		get_tree().quit(1)
		return
	bases.rank = 5  # Older checks still fill every bay.
	bases._yaw = 0.0
	bases.walls_tier = 3
	bases.nights_held = 4
	bases.fitted = {"wire": 2, "siren": 1}
	for i in Catalog.BAYS:
		bases._bays[str(i)] = {"kind": LAYOUT[i], "tier": 3}
	bases.shared = true
	bases.paths = {"who": {}, "shelf": 30}
	for path: String in bases.Talents.PATHS:
		bases.paths["who"][ClanPass.uid_of(path.rpad(64, "x"))] = [path, 3]
	bases._raise()
	p.zone.atmosphere.paused = true
	p.zone.atmosphere.set_time_of_day(_hour)
	p.zone.atmosphere.snap()
	_send_away()
	await _stand(Vector3(16, 0.3, 26) if "--outside" in args else Vector3(0.5, 0.3, 12), Vector3.ZERO if "--outside" in args else Vector3(0, 0, -8))
	await get_tree().create_timer(6.0).timeout
	var root: Node3D = bases._root
	print("COST GPU %s  size %s  %s build  pieces %d  lamps %d  solids %d  meshes %d" % [RenderingServer.get_video_adapter_name(), get_viewport().size, "debug" if OS.is_debug_build() else "release", root.get_child_count(),
		root.find_children("*", "Light3D", true, false).size(), root.find_children("*", "CollisionShape3D", true, false).size(), root.find_children("*", "GeometryInstance3D", true, false).size()])
	for piece in root.get_children():
		if "--list" in args:
			print("PIECE %-14s %-10s meshes %d solids %d" % [piece.name, piece.get_meta("kind", ""), piece.find_children("*", "GeometryInstance3D", true, false).filter(func(m: Node) -> bool: return m.is_visible_in_tree()).size(), piece.find_children("*", "CollisionShape3D", true, false).size()])
	if shots != "":
		await _shoot(shots)
	elif "--profile" in args:
		for lever: String in ["full", "hidden and asleep"]:
			_pull(lever)
			await _wait(60)
			print("PROF-ON ", lever)
			await get_tree().create_timer(6.0).timeout
			print("PROF-OFF")
			await get_tree().create_timer(0.5).timeout
			_let_go()
	else:
		await _measure(rounds)
	Save.wipe()
	get_tree().quit()


func _measure(rounds: int) -> void:
	var port := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(port, true)
	var sums := {}
	for i in rounds:
		# Every second round the other way round, so nothing always comes after the same.
		var names: Array = (INFECTED if _roam else LEVERS).duplicate()
		if i % 2:
			names.reverse()
		_send_away()
		for lever: String in names:
			_pull(lever)
			await _wait(SETTLE)
			var row: Array = sums.get_or_add(lever, [[], 0.0, 0.0, 0.0, 0.0])
			var before := Time.get_ticks_usec()
			for f in BLOCK:
				await get_tree().process_frame
				var now := Time.get_ticks_usec()
				row[0].append((now - before) / 1000.0)
				before = now
				row[1] += RenderingServer.viewport_get_measured_render_time_gpu(port)
				row[2] += RenderingServer.viewport_get_measured_render_time_cpu(port)
			row[3] = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			row[4] = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
			_let_go()
	if _roam:
		var eye := get_viewport().get_camera_3d()
		var gaps: Array = p._zombies.values().map(func(one: Node3D) -> String: return "%d%s%s" % [one.global_position.distance_to(eye.global_position), "" if eye.is_position_in_frustum(one.global_position + Vector3.UP) else " unseen", " asleep" if one.asleep else (" after somebody" if one._chasing else "")])
		print("COST infected, metres away: ", ", ".join(gaps))
	var whole := 0.0
	for lever: String in INFECTED if _roam else LEVERS:
		var row: Array = sums[lever]
		var gaps: Array = row[0]
		gaps.sort()
		# The middle eight tenths, so that one hitch doesn't count for a part.
		var kept := gaps.slice(gaps.size() / 10, gaps.size() * 9 / 10)
		var mean: float = kept.reduce(func(a: float, b: float) -> float: return a + b) / kept.size()
		if lever == "full":
			whole = mean
		print("COST %-20s fps %.0f  mean %.2f  saves %.2f  p99 %.2f  gpu %.2f  cpu %.2f  draws %d  triangles %d  infected %d" % [lever, 1000.0 / mean, mean, whole - mean, gaps[int(gaps.size() * 0.99)], row[1] / gaps.size(), row[2] / gaps.size(), row[3], row[4], p._zombies.size()])


func _pull(lever: String) -> void:
	var root: Node3D = bases._root
	if lever.begins_with("still"):
		get_tree().paused = true
		_undo.append(func() -> void: get_tree().paused = false)
	for one: Node3D in p._zombies.values() if _roam else []:
		if lever in ["no steps", "neither"]:
			one.set_physics_process(false)
			_undo.append(func() -> void:
				if is_instance_valid(one):
					one.set_physics_process(true))
		if lever in ["no poses", "neither"]:
			_flip(one.humanoid, &"process_mode", Node.PROCESS_MODE_DISABLED)
		if lever == "none in sight":
			_flip(one, &"visible", false)
	match lever.trim_prefix("still "):
		"no paths":
			for piece: Node in root.get_children():
				if piece.has_meta(&"talent"):
					_flip(piece, &"visible", false)
		"hidden":
			_hold_out([root])
		"asleep":
			_flip(bases, &"process_mode", Node.PROCESS_MODE_DISABLED)
		"hidden and asleep":
			_flip(bases, &"process_mode", Node.PROCESS_MODE_DISABLED)
			_hold_out([root])
		"no lamps":
			_hold_out(root.find_children("*", "Light3D", true, false))
		"no beams":
			_hold_out(bases._beams)
		"beams stand":
			_flip(bases, &"_beams", [] as Array[Node3D])
		"no shade":
			_hold_out(root.find_children("Shade", "", true, false))
		"no solids":
			for shape in root.find_children("*", "CollisionShape3D", true, false):
				_flip(shape, &"disabled", true)
		"no particles":
			_hold_out(root.find_children("*", "GPUParticles3D", true, false) + root.find_children("*", "CPUParticles3D", true, false))
		"no yard":
			_hold_out(root.get_children().filter(func(piece: Node) -> bool: return piece is Node3D and not piece.has_meta("kind") and not piece.has_meta(&"talent") and piece.name not in [&"Perimeter", &"Shade", &"Glow"]))
		"no walls":
			_hold_out([root.get_node(^"Perimeter")])
		"no stations":
			_hold_out(root.get_children().filter(func(piece: Node) -> bool: return piece.has_meta("kind")))
		"no farm":
			_hold_out(root.get_children().filter(func(piece: Node) -> bool: return piece.get_meta("kind", "") in ["garden", "greenhouse", "water"]))


## The game shows them again as it goes, so they are hidden once more before each frame is drawn.
func _hold_out(things: Array) -> void:
	var shown := things.filter(func(thing: Node) -> bool: return thing.visible)
	var out := func() -> void:
		for thing: Variant in shown:
			if is_instance_valid(thing) and thing.visible:
				thing.visible = false
	out.call()
	RenderingServer.frame_pre_draw.connect(out)
	_undo.append(func() -> void:
		RenderingServer.frame_pre_draw.disconnect(out)
		for thing: Variant in shown:
			if is_instance_valid(thing):
				thing.visible = true)


func _flip(what: Object, key: StringName, to: Variant) -> void:
	var was: Variant = what.get(key)
	what.set(key, to)
	_undo.append(func() -> void:
		if is_instance_valid(what):
			what.set(key, was))


func _let_go() -> void:
	while not _undo.is_empty():
		_undo.pop_back().call()


func _shoot(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	p.player.visible = false
	for layer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	var eye := Camera3D.new()
	eye.fov = 70.0
	add_child(eye)
	for shot: Array in SHOTS:
		eye.global_position = p.zone.to_global(bases._at + shot[1])
		eye.look_at(p.zone.to_global(bases._at + shot[2]))
		eye.make_current()
		RenderingServer.render_loop_enabled = false
		await _wait(30)
		RenderingServer.render_loop_enabled = true
		await _wait(6)
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [folder, shot[0]])
	print("COST pictures in ", folder)


func _stand(off: Vector3, to: Vector3) -> void:
	var at := spot + off
	at.y = Places.height_at(at.x, at.z) + off.y
	p.player.global_position = p.zone.to_global(at)
	p.player.velocity = Vector3.ZERO
	p._snap_footing()
	await _wait(30)
	var ahead := to - off
	p.player.camera_rig.yaw = atan2(-ahead.x, -ahead.z)
	p.player.camera_rig.pitch = 0.0
	p.player.look_yaw = p.player.camera_rig.yaw


## Nobody in reach, and no pack for a base to draw them from.
func _send_away() -> void:
	if _roam:
		return
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
		p._packs[i]["count"] = 0


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
