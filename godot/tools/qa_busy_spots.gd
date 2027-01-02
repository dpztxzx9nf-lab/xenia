extends Node
## What a frame costs at the busiest places, and what each part of it costs. Offline, uncapped, clear morning.
## Needs a real graphics card, a window in front and a scratch copy of the game with its own saves:
##   godot --path godot --resolution 1920x1080 res://tools/qa_busy_spots.tscn -- --no-signin --play-host=127.0.0.1 --play-port=7799
## --only=cove street,city avenue   just those spots. Beside those of qa_places_fps.gd: "poles", the undergrounds
##                                  "drain" and "mine shaft", "gunfight" (a shot every 0.12 s, limbs flying, in the fishing
##                                  village), "sprint" (to and fro along the same street with a rifle), "base night", which is a fully built base after dark,
##                                  "driving" (the town hub pickup on the road) and "holdout" (the town generator with its wave).
## --levers                         also switch one part off at a time, over and over in turns, so a graphics clock that
##                                  moves during the run counts for all of them alike.
## --levers=season                  only what the seasons brought, told as milliseconds against the same round with all of it on.
## --levers=storm                   what a storm costs beside a clear sky, so a cost reads as a negative saving.
## --hold=3.4                       a time of the year to hold (3.4 winter, 1.4 summer). Works in a release build too.
## --profile                        list the costliest script functions instead, see profile_host.gd.
## --quick                          fewer frames at each spot, for a machine that draws in software.
const CalmSky := preload("res://tools/calm_sky.gd")
const Fps := preload("res://tools/qa_places_fps.gd")
const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const LAYOUT := ["turret", "armory", "gunsmith", "turret", "garage", "vault", "generator", "turret", "home", "tower", "tower", "tower", "garden", "greenhouse", "garden", "water"]
## "still" stops every script and all physics, so what is left is drawing.
const LEVERS := ["none", "no hud", "no infected", "no player", "no sun shadow", "no lamps", "no glow", "no msaa", "half size", "no 3d", "still", "still no infected", "still no sun shadow", "still no hud", "still no 3d"]
## "mild" is spring, which has neither snow nor dry grass. "plain shaders" have no season in them at all.
const SEASON_LEVERS := ["none", "mild", "plain shaders", "old lamps", "no room eyes", "no breath", "still", "still mild", "still plain shaders"]
const SEASONED := ["world_ground", "world_road", "world_foliage", "poi/poi_matte", "poi/poi_leaves", "surfaces/surface_painted"]
## What a storm costs: a blizzard with --hold=3.4, rain with --hold=0.4.
## --levers=wildfire                what flames, smoke and glow of a wildfire cost, 22 m in front of one.
const FIRE_LEVERS := ["none", "no fire", "still", "still no fire"]
const FIRE_BURNED := 620.0
const STORM_LEVERS := ["none", "storm", "still", "still storm"]
const SEASON_ROUNDS := 14
const NO_SEASON := """const vec3 SEASON_SNOW = vec3(0.6);
const vec4 season_here = vec4(0.0);
float season_snow(vec4 land, float tall) { return 0.0; }
float season_cover(float lies, float pattern) { return 0.0; }
vec3 season_turf(vec3 c) { return c; }
vec3 season_leaf(vec3 c, vec3 was, float tone) { return c; }
"""
const Rooms := preload("res://tools/qa_props_fps.gd")
const Limbs := preload("res://scripts/zombie_limbs.gd")
const Zombie := preload("res://scripts/zombie.gd")
const SHOT_EVERY := 0.12
const ROUNDS := 5
var _block := 50
var _settle := 5
var _plain_rounds := 12
var p: Node
var _levers := LEVERS
var _rounds := ROUNDS
var _year := 0.4
var _fire_at := Vector2.INF
var _undo: Array[Callable] = []
var _fight := false
var _shot_wait := 0.0
var _shots := 0
var _runs := false
var _ran := 0.0
var _sprinted := 0  # Frames in which the player really ran.
var _drives := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var only := PackedStringArray()
	var levers := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
		levers = levers or arg.begins_with("--levers")
		if arg == "--levers=season":
			_levers = SEASON_LEVERS
			_rounds = SEASON_ROUNDS
		if arg == "--levers=storm":
			_levers = STORM_LEVERS
			_rounds = SEASON_ROUNDS
		if arg == "--levers=wildfire":
			_levers = FIRE_LEVERS
			_rounds = SEASON_ROUNDS
			_year = 1.4
			Climate.hold(_year)
		if arg.begins_with("--hold="):
			_year = float(arg.trim_prefix("--hold="))
			Climate.hold(_year)
		if arg == "--quick":
			_block = 24
			_settle = 3
			_plain_rounds = 4
	Save.path = "user://qa_busy_spots.json"
	Save.wipe()
	p = load("res://scenes/play.tscn").instantiate()
	p.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(p)
	await _wait(90)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	CalmSky.hold(get_tree())
	_hour(10.0)
	var v := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(v, true)
	print("COST GPU %s  size %s  %s build" % [RenderingServer.get_video_adapter_name(), get_viewport().size, "debug" if OS.is_debug_build() else "release"])
	if _levers == FIRE_LEVERS:
		_fire_at = Wildfire.site(Vector2i(4, 1), 1440.0, Vector4(0, 1, 0, 0))
		Wildfire.hold(_fire_at, FIRE_BURNED)
		var ahead := Wildfire.head(Wildfire.now()) + Wildfire.WAY * 22.0
		await _stand(p.zone.to_global(Vector3(ahead.x, p.zone.height_at(ahead.x, ahead.y) + 0.3, ahead.y)), -Wildfire.WAY)
		await _wait(300)
		await _measure("wildfire", levers)
		Wildfire.release()
		Save.wipe()
		get_tree().quit()
		return
	for spot: Array in Fps.SPOTS:
		if only.is_empty() or spot[0] in only:
			var at := Fps.Places.stand([spot[1], spot[2].x, spot[2].y])
			var to := Fps.Places.stand([spot[1], spot[3].x, spot[3].y])
			await _stand(p._open_ground(at), Vector2(to.x - at.x, to.z - at.z))
			await _measure(spot[0], levers)
	for name: String in ["poles", "drain", "mine shaft"]:
		if only.is_empty() or name in only:
			await _room(name)
			await _measure(name, levers)
	if only.is_empty() or "gunfight" in only:
		var spot: Array = Fps.SPOTS.filter(func(each: Array) -> bool: return each[0] == "cove street")[0]
		var at := Fps.Places.stand([spot[1], spot[2].x, spot[2].y])
		await _stand(p._open_ground(at), Vector2(0, 1))
		_fight = true
		await _measure("gunfight", levers)
		_fight = false
	if only.is_empty() or "sprint" in only:
		var spot: Array = Fps.SPOTS.filter(func(each: Array) -> bool: return each[0] == "cove street")[0]
		var at := Fps.Places.stand([spot[1], spot[2].x, spot[2].y])
		var to := Fps.Places.stand([spot[1], spot[3].x, spot[3].y])
		p.player.equip_weapon("m4")
		await _stand(p._open_ground(at), Vector2(to.x - at.x, to.z - at.z))
		_runs = true
		await _measure("sprint", levers)
		_runs = false
		_keys(false)
		print("COST sprinted in ", _sprinted, " frames")
		p.player.equip_weapon("glock")
	if only.is_empty() or "base night" in only:
		await _base(levers)
	if only.is_empty() or "driving" in only:
		await _drive(levers)
	if only.is_empty() or "holdout" in only:
		await _holdout(levers)
	Save.wipe()
	get_tree().quit()


func _keys(down: bool) -> void:
	for key: StringName in [&"move_forward", &"sprint"]:
		if down:
			Input.action_press(key)
		else:
			Input.action_release(key)


func _process(delta: float) -> void:
	if _drives and not get_tree().paused:
		Input.action_press(&"move_forward")
	if _runs and not get_tree().paused:
		_keys(true)
		_ran += delta
		_sprinted += int(p.player.net_sprinting)
		if _ran > 2.5:
			_ran = 0.0
			p.player.camera_rig.yaw += PI
	if not _fight or get_tree().paused:
		return
	_shot_wait -= delta
	if _shot_wait > 0.0:
		return
	_shot_wait = SHOT_EVERY
	p.player._fire_hitscan(Weapons.spec("ak"), 0.0)
	var near: Array = get_tree().get_nodes_in_group(&"zombies").filter(func(body: Node) -> bool: return body is Zombie and not body.dead)
	near.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(p.player.global_position) < b.global_position.distance_squared_to(p.player.global_position))
	_shots += 1
	for i in mini(near.size(), 6):
		if _shoot(near[(_shots + i) % mini(near.size(), 6)]):
			return


## A rifle round into a limb that is still on, from the player's side.
func _shoot(zombie: CharacterBody3D) -> bool:
	for i in 4:
		var limb := (_shots + i) % 4
		var depth := 1 + Limbs.depth_of(zombie.lost, limb)
		if depth > 2:
			continue
		var to: Vector3 = zombie.humanoid.limb_place(limb, depth)
		var from: Vector3 = to + (p.player.global_position + Vector3.UP * 1.4 - to).normalized() * 2.0
		var met: Dictionary = zombie.humanoid.intersect_skin(from, to + (to - from) * 0.15)
		if met.is_empty():
			continue
		zombie.hit_from = from
		zombie.hit_by = "ak"
		zombie.hit_dir = Vector3.ZERO
		zombie.hit_at = met["position"]
		if zombie.take_hit(1.05, Zombie.Zone.BODY if Limbs.is_arm(limb) else Zombie.Zone.LEGS) and p._zombies.erase(zombie.arena_id):
			# The world has to know, or it keeps a body that is gone and crashes when that pack goes to sleep.
			p._packs[zombie.get_meta("pack")]["left"] -= 1
		return true
	return false


func _room(name: String) -> void:
	var row: Array = Rooms.ROOMS.filter(func(each: Array) -> bool: return each[0] == name.trim_suffix(" shaft"))[0]
	var at: Vector3 = Rooms.Drains.stand_in(Rooms.DRAINS[row[1]]) if Rooms.DRAINS.has(row[1]) else Fps.Places.stand([row[1], row[2].x, row[2].y])
	var house := Transform3D(Basis(Vector3.UP, deg_to_rad(row[3])), at)
	var ahead: Vector3 = house * row[5] - house * row[4]
	await _stand(p.zone.to_global(house * row[4]), Vector2(ahead.x, ahead.z), false)


func _hour(hour: float) -> void:
	p.zone.atmosphere.paused = true
	p.zone.atmosphere.set_time_of_day(hour)
	p.zone.atmosphere.snap()


func _stand(at: Vector3, ahead: Vector2, snap := true) -> void:
	p.player.max_health = 1e9
	p.player.health = 1e9
	p.player.global_position = at
	p.player.velocity = Vector3.ZERO
	if snap:
		p._snap_footing()
	await _wait(30)
	p.player.camera_rig.yaw = atan2(-ahead.x, -ahead.y)
	p.player.camera_rig.pitch = 0.0
	p.player.look_yaw = p.player.camera_rig.yaw
	await get_tree().create_timer(9.0).timeout


func _drive(levers: bool) -> void:
	var buggy: Node3D = p.buggies.get("crossroads")
	if buggy == null:
		print("COST no vehicle")
		return
	await _stand(buggy.global_position + Vector3(2.6, 0.4, 0.0), Vector2(1, 0))
	if not buggy.enter_seat(p.player, 0):
		print("COST could not sit in the car")
		return
	buggy.work("ignition", 0)
	var waited := 0.0
	while buggy.engine != buggy.Engine_.ON and waited < 3.0:
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
	if buggy.engine != buggy.Engine_.ON:
		print("COST engine would not start")
		buggy.exit_vehicle(p.player)
		return
	var from: Vector3 = buggy.global_position
	_drives = true
	await _measure("driving", levers)
	_drives = false
	Input.action_release(&"move_forward")
	print("COST drove %.1f m" % from.distance_to(buggy.global_position))
	buggy.exit_vehicle(p.player)


func _holdout(levers: bool) -> void:
	var at: Vector3 = p.holdouts.generator_at(0)
	if not at.is_finite():
		print("COST no holdout")
		return
	await _stand(p._open_ground(p.zone.to_global(at) + Vector3(0.0, 0.2, 1.4)), Vector2(0, -1))
	if not p.holdouts.start(0, p.zone.to_local(p.player.global_position)):
		print("COST holdout would not start")
		return
	await _wait(240)
	await _measure("holdout", levers)


func _base(levers: bool) -> void:
	var spot := Vector3.INF
	for guess: Vector3 in [Fps.Places.stand([&"main_street", 70.0, 55.0]), Fps.Places.stand([&"camp", 48.0, 36.0]), Vector3(90, 0, 70)]:
		if p.player_bases.valid_surface(guess)["ok"]:
			spot = guess
			break
	await _stand(p._open_ground(spot + Vector3(0, 0.2, 3.4)), Vector2(0, -1))
	if not p.player_bases.plant_core(spot):
		print("COST no base: ", p.player_bases.last_error)
		return
	p.player_bases.rank = 5  # Older checks still fill every bay.
	p.player_bases._yaw = 0.0
	p.player_bases.walls_tier = 3
	for i in Catalog.BAYS:
		p.player_bases._bays[str(i)] = {"kind": LAYOUT[i], "tier": 3}
	p.player_bases._raise()
	_hour(23.5)
	var at := spot + Vector3(0.5, 0, 12)
	at.y = Fps.Places.height_at(at.x, at.z) + 0.3
	await _stand(p.zone.to_global(at), Vector2(-0.5, -20))
	await _measure("base night", levers)


func _measure(spot: String, levers: bool) -> void:
	print("COST starting ", spot)
	if "--profile" in OS.get_cmdline_user_args():
		print("PROF-ON ", spot)
		await get_tree().create_timer(6.0).timeout
		print("PROF-OFF")
		await get_tree().create_timer(0.5).timeout
		return
	var names := _levers if levers else ["none"]
	var sums := {}
	var means := {}  # Of every round, by lever.
	for i in _rounds if levers else _plain_rounds:
		for lever: String in names:
			_pull(lever)
			await _wait(_settle)
			var row: Array = sums.get_or_add(lever, [[], 0.0, 0.0, 0.0, 0.0])
			var before := Time.get_ticks_usec()
			for f in _block:
				await get_tree().process_frame
				var now := Time.get_ticks_usec()
				row[0].append((now - before) / 1000.0)
				before = now
				row[1] += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
				row[2] += RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid())
			means.get_or_add(lever, []).append(row[0].slice(-_block).reduce(func(a: float, b: float) -> float: return a + b) / _block)
			row[3] = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			row[4] = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
			while not _undo.is_empty():
				_undo.pop_back().call()
	for lever: String in names:
		var row: Array = sums[lever]
		var gaps: Array = row[0]
		var sum: float = gaps.reduce(func(a: float, b: float) -> float: return a + b)
		gaps.sort()
		print("COST %-20s %-20s fps %.0f  mean %.2f  middle %.2f  p99 %.2f  worst %.1f  gpu %.2f  cpu %.2f  draws %d  triangles %d  infected %d" % [spot, lever, gaps.size() * 1000.0 / sum, sum / gaps.size(),
			gaps[gaps.size() / 2], gaps[int(gaps.size() * 0.99)], gaps[-1], row[1] / gaps.size(), row[2] / gaps.size(), row[3], row[4], get_tree().get_nodes_in_group(&"zombies").size()])
	for lever: String in names:
		var beside := "still" if lever.begins_with("still") else "none"
		if lever == beside or _levers == LEVERS:
			continue
		var apart: Array = range(means[lever].size()).map(func(i: int) -> float: return means[beside][i] - means[lever][i])
		apart.sort()
		var mean: float = apart.reduce(func(a: float, b: float) -> float: return a + b) / apart.size()
		var spread := sqrt(apart.reduce(func(a: float, b: float) -> float: return a + (b - mean) * (b - mean), 0.0) / (apart.size() - 1) / apart.size())
		print("SAVES %-20s %-20s %.3f ms, give or take %.3f, middle %.3f" % [spot, lever, mean, spread, apart[apart.size() / 2]])


func _pull(lever: String) -> void:
	if _fire_at.is_finite():
		Wildfire.hold(_fire_at, FIRE_BURNED)  # Back to where it was, or it would walk over the player.
	if lever.begins_with("still"):
		get_tree().paused = true
		_undo.append(func() -> void: get_tree().paused = false)
	var root := get_tree().root
	match lever.trim_prefix("still "):
		"no fire":
			var fire: Node3D = p.get_node("Wildfire")
			_flip(fire, &"process_mode", Node.PROCESS_MODE_DISABLED)
			_flip(fire, &"visible", false)
		"no hud":
			for layer in root.find_children("*", "CanvasLayer", true, false):
				if layer.visible:
					_flip(layer, &"visible", false)
		"no infected":
			for body in get_tree().get_nodes_in_group(&"zombies"):
				_flip(body, &"visible", false)
		"no player":
			_flip(p.player, &"visible", false)
		"no sun shadow":
			_flip(p.zone.atmosphere.key_light, &"shadow_enabled", false)
		"no lamps":
			var lamps := root.find_children("*", "Light3D", true, false).filter(func(lamp: Node) -> bool: return not lamp is DirectionalLight3D)
			for lamp in lamps:
				if lamp.visible:
					_flip(lamp, &"visible", false)
			# The game lights them again as it goes, so they are put out once more before each frame is drawn.
			var put_out := func() -> void:
				for lamp: Variant in lamps:
					if is_instance_valid(lamp) and lamp.visible:
						lamp.visible = false
			RenderingServer.frame_pre_draw.connect(put_out)
			_undo.append(func() -> void: RenderingServer.frame_pre_draw.disconnect(put_out))
		"no glow":
			for env in root.find_children("*", "WorldEnvironment", true, false):
				if env.environment:
					_flip(env.environment, &"glow_enabled", false)
		"no msaa":
			_flip(root, &"msaa_3d", Viewport.MSAA_DISABLED)
		"half size":
			_flip(root, &"scaling_3d_scale", 0.5)
		"storm":
			_storm(true)
			_undo.append(_storm.bind(false))
		"mild":
			_season(0.4)
			_undo.append(_season.bind(_year))
		"plain shaders":
			for name: String in SEASONED:
				_recut(load("res://scripts/world_gen/%s.gdshader" % name), '#include "res://scripts/world_gen/surfaces/season.gdshaderinc"', NO_SEASON)
		"old lamps":
			for name: String in SEASONED:
				_recut(load("res://scripts/world_gen/%s.gdshader" % name), '#include "res://scripts/world_gen/surfaces/style_light.gdshaderinc"', _old_lamps())
		"no room eyes":
			_flip(p.zone.atmosphere._eyes, &"_wait", 1e9)
		"no breath":
			for part in root.find_children("Breath*", "CPUParticles3D", true, false):
				_flip(part, &"process_mode", Node.PROCESS_MODE_DISABLED)
				_flip(part, &"visible", false)
		"no 3d":
			_flip(root, &"disable_3d", true)


func _season(year: float) -> void:
	Climate.hold(year)
	var weather: Node = p.zone.atmosphere.weather
	p.zone.atmosphere._seasons.tick(0.0, weather._x, weather._z, 0.0)


func _storm(on: bool) -> void:
	var air: Node = p.zone.atmosphere
	air.climate.force_state(WorldWeather.State.THUNDERSTORM if on else WorldWeather.State.CLEAR, 0.0)
	air.snap()


## A lamp's light as it was before it counted what other lamps gave.
func _old_lamps() -> String:
	var code: String = load("res://scripts/world_gen/surfaces/style_light.gdshaderinc").code
	return code.replace("float had = dot(DIFFUSE_LIGHT * ALBEDO, vec3(0.3, 0.59, 0.11));", "").replace("lamp_shows(had + adds) - lamp_shows(had)", "lamp_shows(adds)")


## The same shader with one line of it changed, on everything that wears it.
func _recut(shader: Shader, line: String, to: String) -> void:
	assert(shader.code.contains(line), shader.resource_path)
	_flip(shader, &"code", shader.code.replace(line, to))


func _flip(what: Object, key: StringName, to: Variant) -> void:
	var was: Variant = what.get(key)
	what.set(key, to)
	_undo.append(func() -> void:
		if is_instance_valid(what):
			what.set(key, was))


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
