extends Node3D
## The dirt bike: it goes where it is steered, leans into bends, stands straight on slopes, follows a
## jump over and lands on both wheels, and carries nothing that has nowhere to go. All of it runs a
## quarter of the way round the planet, where up is not Vector3.UP.
##
##   godot --headless --fixed-fps 60 --path godot res://tools/qa_dirt_bike.tscn -- --no-signin
##
## --load checks only the supply crate on the rider's back. With a display, --film=DIR saves the ride frame by frame instead. --side films it from beside the
## bike, --first from the seat, and --stills=DIR shows every class of vehicle with all of its gear.

const Buggy := preload("res://scripts/vehicles/drivable_buggy.gd")
const Gear := preload("res://scripts/vehicle_gear/vehicle_gear_manager.gd")
const Parts := preload("res://scripts/vehicle_gear/car_parts.gd")
const SupplyView := preload("res://scripts/supply_run_view.gd")
const Profiles := preload("res://scripts/vehicles/vehicle_profiles.gd")
const DIRT := Color("A08257")
const SIZE := Vector2i(960, 540)

## Seconds, then [throttle, brake, steer, handbrake, boost].
const RIDE: Array = [
	[0.4, [0.0, 0.0, 0.0, false, false]], [1.4, [1.0, 0.0, 0.0, false, false]], [0.8, [0.5, 0.0, 1.0, false, false]], [1.0, [0.5, 0.0, -1.0, false, false]],
	[0.5, [0.7, 0.0, 1.0, false, false]], [4.2, [1.0, 0.0, 0.0, false, false]], [0.9, [0.5, 0.0, 0.8, false, false]],
	[0.9, [0.7, 0.0, -0.9, true, false]], [0.5, [0.8, 0.0, 0.0, false, false]], [0.9, [0.0, 1.0, 0.0, false, false]],
]


## Looks once everything has been put where this frame draws it.
class Late extends Node:
	var look: Callable
	var found: Array[float] = []

	func _init() -> void:
		process_priority = 200

	func _process(_delta: float) -> void:
		found.append(look.call())


var fails := 0
var bike: Buggy
var rider: CharacterBody3D
var gear: Gear
var tilt := Basis(Vector3(1, 0, 0.4).normalized(), 1.3)
var film := ""
var stills := ""


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("PASS  " if good else "FAIL  ", what, "  ", note)


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--film="):
			film = arg.trim_prefix("--film=")
		elif arg.begins_with("--stills="):
			stills = arg.trim_prefix("--stills=")
	Boot.player_tint = "imani"
	_block(Vector3(0, -5, 0), Vector3(1200, 10, 3000), Basis.IDENTITY, Color("7C9A55"))
	await _add_rider()
	bike = _vehicle("dirt_bike", Vector3.ZERO)
	gear = Gear.new()
	gear.listen_keys = false
	gear.setup(self, null, rider)
	add_child(gear)
	await _ticks(40)
	if film != "" or stills != "":
		_light()
		if stills != "":
			await _show_gear()
		else:
			await _film()
		get_tree().quit()
		return
	if "--load" in OS.get_cmdline_user_args():
		await _check_load()
		get_tree().quit(mini(fails, 1))
		return
	await _check_gear()
	await _check_steering()
	await _check_keys()
	await _check_slides()
	await _check_reverse()
	await _check_slopes()
	await _check_jumps()
	await _check_rider()
	await _check_load()
	await _check_wheels()
	await _check_other_game()
	print("%s  qa_dirt_bike fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


# The course

func _world(at: Vector3) -> Vector3:
	return tilt * (at + Vector3(0, Boot.PLANET_RADIUS, 0))


func _here() -> Vector3:
	return tilt.inverse() * bike.global_position - Vector3(0, Boot.PLANET_RADIUS, 0)


func _block(at: Vector3, size: Vector3, turn := Basis.IDENTITY, tint := DIRT) -> StaticBody3D:
	var body := StaticBody3D.new()
	var hit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	hit.shape = box
	body.add_child(hit)
	var shown := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	shown.mesh = mesh
	shown.material_override = Boot.matte(tint)
	body.add_child(shown)
	body.transform = Transform3D(tilt * turn, _world(at))
	body.add_to_group("step_dirt")
	add_child(body)
	return body


func _add_rider() -> void:
	rider = load("res://scenes/player.tscn").instantiate()
	rider.manual_respawn = true
	add_child(rider)
	rider.global_position = _world(Vector3(-3, 0.1, 0))
	var rig := Node3D.new()
	rig.set_script(load("res://scripts/orbit_camera.gd"))
	var lens := Camera3D.new()
	lens.name = "Camera3D"
	rig.add_child(lens)
	rig.target = rider
	rider.camera_rig = rig
	add_child(rig)
	lens.make_current()


func _vehicle(kind: String, at: Vector3) -> Buggy:
	var made := Buggy.new()
	made.set_class(kind)
	made.local_player = rider
	add_child(made)
	made.global_transform = Transform3D(tilt, _world(at + Vector3(0, 0.05, 0)))
	made.settle()
	return made


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


## Puts the bike down at some speed, with the engine running and nothing pressed.
func _put(at: Vector3, pace: float, turn := Basis.IDENTITY) -> void:
	bike.global_transform = Transform3D(tilt * turn, _world(at))
	bike.settle()
	bike.engine = Buggy.Engine_.ON
	bike.steer = 0.0
	bike.throttle = 0.0
	bike.brake = 0.0
	bike.autopilot = [0.0, 0.0, 0.0, false]
	await _ticks(20)
	bike.velocity = -bike.global_basis.z * pace


func _hold(input: Array, time: float, look := Callable()) -> void:
	for i in roundi(time * 60.0):
		bike.autopilot = input
		await get_tree().physics_frame
		await get_tree().process_frame
		if look.is_valid():
			look.call()


## Degrees from upright, to the right.
func _roll() -> float:
	return rad_to_deg(-asin(bike.global_basis.x.dot(bike.up_way())))


func _pitch() -> float:
	return rad_to_deg(asin((-bike.global_basis.z).dot(bike.up_way())))


# The checks

func _check_gear() -> void:
	var lamp := gear.flood_of(bike)
	ok("nothing is bolted over the bike", lamp != null and not lamp.has_bar() and lamp.get_child_count() == 0)
	ok("and no winch hangs on its forks", bike.model.hub.get_node_or_null(^"WinchDrum") == null and gear.attach_winch(bike, rider) == null)
	gear.cycle_lights(bike)
	gear.cycle_lights(bike)
	ok("its third light setting is the high beam", bike.lights_on and bike.high_beam and not lamp.spots_on())
	gear.cycle_lights(bike)
	bike.wear(Parts.build_of(["crash_bars", "steel_plates", "roof_rack", "jerry_rack", "intake", "muffler"]))
	var widest := 0.0
	var highest := 0.0
	var ahead := 0.0
	for title: String in ["CarParts"]:
		for piece: MeshInstance3D in bike.model.hub.get_node(title).find_children("*", "MeshInstance3D", true, false):
			var box: AABB = bike.model.hub.global_transform.affine_inverse() * piece.global_transform * piece.get_aabb()
			widest = maxf(widest, maxf(box.end.x, -box.position.x))
			highest = maxf(highest, box.end.y)
			ahead = minf(ahead, box.position.z)
	ok("bars and cases stay against the bike", widest < 0.45 and highest < 1.15 and ahead > -0.6, [widest, highest, ahead])
	bike.wear(0)
	bike.set_class("pickup_truck")
	await _ticks(30)
	ok("a truck still gets its light bar and winch", lamp.has_bar() and bike.model.hub.get_node_or_null(^"WinchDrum") != null)
	bike.set_class("dirt_bike")
	await _ticks(30)
	ok("and a bike in its place does not keep them", not lamp.has_bar() and bike.model.hub.get_node_or_null(^"WinchDrum") == null)


func _check_steering() -> void:
	for pace: float in [3.0, 7.0, 14.0, 28.0]:
		for side: float in [1.0, -1.0]:
			await _put(Vector3.ZERO, pace)
			var seen := {"wrong": 0.0, "bars": 0.0, "lean": 0.0, "slip": 0.0, "yaw": 0.0}
			await _hold([0.35, 0.0, side, false], 0.7, func() -> void:
				seen["wrong"] = maxf(seen["wrong"], -_here().x * side)
				seen["bars"] = minf(seen["bars"], bike._front_angle() * side)
				seen["lean"] = minf(seen["lean"], _roll() * side)
				seen["yaw"] = minf(seen["yaw"], bike.yaw_rate * side)
				seen["slip"] = maxf(seen["slip"], absf(bike.slip)))
			ok("steered %s at %.0f m/s it goes there at once" % ["right" if side > 0.0 else "left", pace], seen["wrong"] < 0.02 and seen["bars"] > -0.01 and seen["yaw"] > -0.02 and _here().x * side > 0.8, [_here().x, seen])
			ok("and leans into it", seen["lean"] > -0.5 and _roll() * side > 12.0 and _roll() * side < 50.0, _roll())
			await _hold([0.35, 0.0, -side, false], 0.6, func() -> void: seen["slip"] = maxf(seen["slip"], absf(bike.slip)))
			ok("flicked over it holds the road", _roll() * side < -10.0 and seen["slip"] < 1.5, [_roll(), seen["slip"]])
			await _hold([0.35, 0.0, 0.0, false], 0.6)
			ok("and stands up when let go", absf(_roll()) < 2.0 and absf(bike.yaw_rate) < 0.05, _roll())


## The same with a real key and a real stick, from the seat.
func _check_keys() -> void:
	await _put(Vector3.ZERO, 0.0)
	bike.autopilot = []
	ok("the rider gets on", bike.enter_seat(rider, 0))
	await _ticks(4)
	for row: Array in [["D", KEY_D, 1.0], ["A", KEY_A, -1.0]]:
		await _put(Vector3.ZERO, 14.0)
		bike.autopilot = []
		_key(row[1], true)
		await _ticks(40)
		_key(row[1], false)
		ok("%s turns it the right way" % row[0], _here().x * row[2] > 1.0 and _roll() * row[2] > 20.0, [_here().x, _roll()])
	for side: float in [1.0, -1.0]:
		await _put(Vector3.ZERO, 14.0)
		bike.autopilot = []
		_stick(side)
		await _ticks(40)
		_stick(0.0)
		if absf(_here().x) < 0.01 and Input.get_connected_joypads().is_empty():
			print("SKIP  no controller to push here")
			break
		ok("so does the left stick", _here().x * side > 1.0 and _roll() * side > 20.0, [_here().x, _roll()])
	bike.exit_vehicle(rider)
	await _ticks(4)


func _key(key: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _stick(value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = JOY_AXIS_LEFT_X
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## Its slides come from the back tyre: the throttle starts one on loose ground and not on asphalt, the
## rider catches it before it comes round, and it grips again once the throttle is let go.
func _check_slides() -> void:
	var under := [""]
	var paved := bike.is_paved
	var tyres := bike.tyre_ground
	bike.is_paved = func(_at: Vector3) -> bool: return under[0] == "asphalt"
	bike.tyre_ground = func(_at: Vector3, _steep: float, _hard: bool) -> String: return under[0]
	for ground: String in ["asphalt", "dirt", "gravel", "snow"]:
		under[0] = ground
		for pace: float in [8.0, 14.0, 24.0]:
			await _put(Vector3.ZERO, pace)
			var seen := [0.0, 0.0]
			await _hold([1.0, 0.0, 1.0, false], 2.5, func() -> void:
				seen[0] = maxf(seen[0], absf(_tail()))
				seen[1] = maxf(seen[1], absf(_roll())))
			ok("full throttle in a bend on %s at %.0f m/s never spins it" % [ground, pace], seen[0] < 38.0 and seen[1] < 50.0 and bike.speed > 6.0, [seen, bike.speed])
			if ground == "asphalt":
				ok("and it hooks up", seen[0] < 6.0, seen[0])
			elif pace == 8.0:
				ok("and slides the tail", seen[0] > 15.0, seen[0])
				await _hold([0.0, 0.0, 0.0, false], 0.8)
				ok("which grips again when let go", absf(_tail()) < 4.0 and absf(_roll()) < 4.0, [_tail(), _roll()])
		await _put(Vector3.ZERO, 14.0)
		await _hold([0.0, 0.0, 1.0, true], 0.4)
		ok("the handbrake brings the tail out on %s" % ground, absf(_tail()) > 9.0, _tail())
		await _hold([0.4, 0.0, 0.0, false], 1.2)
		ok("and it comes back into line", absf(_tail()) < 3.0 and bike.speed > 5.0, [_tail(), bike.speed])
	bike.is_paved = paved
	bike.tyre_ground = tyres


## How far the tail is out, in degrees.
func _tail() -> float:
	return rad_to_deg(atan2(bike.slip, maxf(bike.speed, 0.1)))


func _check_reverse() -> void:
	for side: float in [1.0, -1.0]:
		await _put(Vector3.ZERO, 0.0)
		var least := [1.0]
		await _hold([0.0, 1.0, side, false], 1.6, func() -> void: least[0] = minf(least[0], bike._front_angle() * side))
		var nose := tilt.inverse() * -bike.global_basis.z
		ok("backing up, the bars stay where they are turned and the tail follows them", least[0] > -0.01 and bike.speed < -1.0 and nose.x * side < -0.3, [least[0], nose.x])
		ok("and it stays upright", absf(_roll()) < 4.0, _roll())


func _check_slopes() -> void:
	for degrees: float in [15.0, 25.0, -25.0]:
		var hill := _block(Vector3(300, 0, 0), Vector3(60, 2, 1000), Basis(Vector3.BACK, deg_to_rad(degrees)))
		await _put(Vector3(300, 1.2, 0), 12.0)
		await _hold([0.3, 0.0, 0.0, false], 2.0)
		ok("crossing a %.0f degree slope it stands straight and holds its line" % degrees, absf(_roll()) < 2.0 and absf(_here().x - 300.0) < 0.6 and bike.grounded(), [_roll(), _here().x])
		for side: float in [1.0, -1.0]:
			var from := bike.velocity.normalized()
			await _hold([0.4, 0.0, side, false], 0.5)
			ok("and still turns %s" % ["right" if side > 0.0 else "left"], from.cross(bike.velocity.normalized()).dot(bike.up_way()) * side < -0.08 and _roll() * side > 8.0, _roll())
		hill.queue_free()
		await _ticks(2)


func _check_jumps() -> void:
	var ramp := _block(Vector3(0, 0.4, -30), Vector3(8, 1.0, 12), Basis(Vector3.RIGHT, deg_to_rad(18)))
	var hill := _block(Vector3(0, -2.0, -86), Vector3(20, 10, 60), Basis(Vector3.RIGHT, deg_to_rad(-12)))
	for downhill: bool in [true, false]:
		if not downhill:
			hill.queue_free()
			await _ticks(2)
		await _put(Vector3(0, 0.05, -10), 21.0)
		var seen := {"air": 0.0, "top": 0.0, "before": 0.0, "slope": 0.0, "bounce": 0.0, "roll": 0.0, "landed": -1.0, "low": 90.0, "high": -90.0, "peak": -90.0}
		await _hold([0.6, 0.0, 0.0, false], 3.2, func() -> void:
			if bike.wheels_down == 0:
				if seen["landed"] < 0.0:
					seen["air"] += 1.0 / 60.0
					seen["before"] = _pitch()
					if _here().y > seen["top"]:
						seen["top"] = _here().y
						seen["peak"] = _pitch()
				elif seen["landed"] > 0.1:
					seen["bounce"] += 1.0 / 60.0
			elif seen["air"] > 0.4:
				if seen["landed"] < 0.0:
					seen["landed"] = 0.0
					seen["slope"] = rad_to_deg(asin((-bike.global_basis.z).slide(bike.body.ground_normal(bike.up_way())).normalized().dot(bike.up_way())))
				seen["landed"] += 1.0 / 60.0
				if seen["landed"] > 0.12 and seen["landed"] < 0.6:
					seen["low"] = minf(seen["low"], _pitch() - seen["slope"])
					seen["high"] = maxf(seen["high"], _pitch() - seen["slope"])
			seen["roll"] = maxf(seen["roll"], absf(_roll())))
		var where := "a slope" if downhill else "the flat"
		ok("a jump onto %s flies" % where, seen["air"] > 0.6 and seen["top"] > 1.5, seen)
		ok("the nose comes down with it to meet the ground", seen["before"] < seen["peak"] and absf(seen["before"] - seen["slope"]) < 12.0, [seen["peak"], seen["before"], seen["slope"]])
		ok("it lands once, without rocking", seen["bounce"] < 0.09 and seen["low"] > -8.0 and seen["high"] < 9.0 and seen["roll"] < 2.0, [seen["bounce"], seen["low"], seen["high"]])
	ramp.queue_free()
	await _ticks(2)


func _check_rider() -> void:
	await _put(Vector3.ZERO, 14.0)
	bike.autopilot = []
	bike.enter_seat(rider, 0)
	bike.view.toggle_view()  # Their own body is only posed when it is seen.
	await _hold([0.3, 0.0, 0.0, false], 0.5)
	var seat := func(bone := "thigh_r") -> Vector3: return (bike.model.global_transform * bike.model.hub.transform).affine_inverse() * (rider.humanoid._bone_pos(bone) as Vector3)
	var still: Vector3 = seat.call()
	var head: Vector3 = seat.call("Head")
	await _hold([0.3, 0.0, 1.0, false], 0.7)
	ok("in a bend the rider stays more upright than the bike", (seat.call("Head") as Vector3).x < head.x - 0.05, [head, seat.call("Head")])
	bike.global_position += bike.up_way() * 2.5
	bike.settle()
	bike.velocity = -bike.global_basis.z * 12.0
	var most := [0.0, 0.0]
	await _hold([0.3, 0.0, 0.0, false], 1.2, func() -> void:
		most[0] = maxf(most[0], (seat.call() as Vector3).y - still.y)
		most[1] = maxf(most[1], _loose()))
	ok("in the air they stand on the pegs", most[0] > 0.05, most[0])
	ok("and never let go of the bars or the pegs", most[1] < 0.03, most[1])
	bike.exit_vehicle(rider)
	bike.velocity = Vector3.ZERO
	await _ticks(4)


## The crate of a supply run is drawn on the back of whoever rides, not where they were a moment ago.
func _check_load() -> void:
	var plain := GDScript.new()
	plain.source_code = "extends Node3D\nfunc height_at(_x: float, _z: float) -> float:\n\treturn 0.0\n"
	plain.reload()
	var zone := Node3D.new()
	zone.set_script(plain)
	add_child(zone)
	var view := SupplyView.new()
	view.zone = zone
	view.player = rider
	view.body_of = func(_id: int) -> Node3D: return null
	view.name_of = func(_id: int) -> String: return ""
	add_child(view)
	view.state = {"phase": SupplyView.Run.Phase.CARRY, "carrier": Net.local_id, "crew": [Net.local_id], "site": 0, "number": 1, "at": Vector3.ZERO}
	await _put(Vector3.ZERO, 14.0)
	bike.autopilot = []
	bike.enter_seat(rider, 0)
	if bike.view.first_person:
		bike.view.toggle_view()
	await _hold([0.6, 0.0, 0.0, false], 0.5)
	# Several frames are drawn for each step of the physics, as on a fast screen.
	var steps := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = 24
	var watch := Late.new()
	watch.look = func() -> float: return view._case.get_global_transform_interpolated().origin.distance_to(rider.humanoid._bone_pos("spine_01")) if view._case.visible else -1.0
	await _ticks(4)
	add_child(watch)
	await _ticks(24)
	var seen := watch.found.size()
	var least: float = watch.found.min()
	var most: float = watch.found.max()
	watch.queue_free()
	Engine.physics_ticks_per_second = steps
	ok("a supply crate stays put on the rider's back", seen > 30 and least > 0.0 and most - least < 0.02, [seen, least, most])
	bike.exit_vehicle(rider)
	bike.velocity = Vector3.ZERO
	view.queue_free()
	zone.queue_free()
	await _ticks(4)


## The furthest any hand or foot is from what it should be holding.
func _loose() -> float:
	var worst := 0.0
	var hub := bike.model.global_transform * bike.model.hub.transform
	for limb: Array in bike.model.driver_limbs():
		worst = maxf(worst, (rider.humanoid._bone_pos(limb[2]) as Vector3).distance_to(hub * (limb[3] as Vector3)))
	return worst


## Every wheel of every vehicle rolls forward together, whichever side it is on.
func _check_wheels() -> void:
	for kind: String in Profiles.CLASSES:
		var craft := _vehicle(kind, Vector3(30, 0, 0))
		await _ticks(2)
		var heights: Array[float] = [0.0, 0.0, 0.0, 0.0]
		var turns: Array = []
		for angle: float in [0.0, 0.3]:
			var spins: Array[float] = [angle, angle, angle, angle]
			craft.model.pose_wheels(heights, 0.0, spins)
			turns.append(craft.model._wheels.map(func(wheel: Node3D) -> Basis: return (wheel.get_child(0) as Node3D).basis))
		var tops: Array = range(turns[0].size()).map(func(i: int) -> float: return (turns[1][i] * turns[0][i].inverse() * Vector3.UP).z)
		ok("the %s's wheels all roll forward" % kind, tops.all(func(z: float) -> bool: return z < -0.2), tops)
		craft.queue_free()
		await _ticks(2)


## Another player's game only hears where the bike is. Its bars must still turn the right way.
func _check_other_game() -> void:
	var ghost := Buggy.new()
	add_child(ghost)
	ghost.set_physics_process(false)
	for side: float in [1.0, -1.0]:
		await _put(Vector3.ZERO, 14.0)
		await _hold([0.3, 0.0, side, false], 0.6)
		ghost.apply_network_state(JSON.parse_string(JSON.stringify(bike.get_network_state())))
		ghost.following = true
		ghost.speed = bike.speed
		ghost.yaw_rate = bike.yaw_rate
		ok("another player sees the bars turn the same way", ghost.vehicle_class == "dirt_bike" and ghost._front_angle() * side > 0.08, ghost._front_angle())
	ghost.queue_free()
	await _ticks(2)


# Pictures. They need a display and --fixed-fps.

func _light() -> void:
	var world := WorldEnvironment.new()
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Color("8FC3E8")
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color("DCE6F2")
	air.ambient_light_energy = 0.7
	world.environment = air
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	add_child(sun)
	load("res://scripts/map_kit.gd").smooth_shadows(self, sun)
	sun.global_basis = tilt * Basis.from_euler(Vector3(deg_to_rad(-50), deg_to_rad(40), 0))
	get_window().size = SIZE


func _snap(path: String) -> void:
	RenderingServer.render_loop_enabled = true
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(path, 0.9)
	RenderingServer.render_loop_enabled = false


func _film() -> void:
	_block(Vector3(0, 0.4, -118), Vector3(80, 1.2, 12), Basis(Vector3.RIGHT, deg_to_rad(18)))
	for i in 60:
		_block(Vector3(-22.0 if i % 2 else 22.0, 0.5, 10.0 - i * 9.0), Vector3(0.25, 1.0, 0.25), Basis.IDENTITY, Color("E2B02A"))
	await _put(Vector3.ZERO, 0.0)
	bike.autopilot = []
	bike.enter_seat(rider, 0)
	if not "--first" in OS.get_cmdline_user_args():
		bike.view.toggle_view()
	var side: Camera3D = null
	if "--side" in OS.get_cmdline_user_args():
		side = Camera3D.new()
		side.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		side.fov = 40.0
		add_child(side)
		side.make_current()
	RenderingServer.render_loop_enabled = false
	var frame := 0
	for leg: Array in RIDE:
		for i in roundi(leg[0] * 60.0):
			var input: Array = (leg[1] as Array).duplicate()
			if input[2] == 0.0:
				# Riding straight means straight down the course.
				input[2] = clampf(-(tilt.inverse() * bike.velocity).normalized().x * 2.5 - _here().x * 0.03, -0.6, 0.6) if bike.speed > 3.0 else 0.0
			bike.autopilot = input
			await get_tree().physics_frame
			await get_tree().process_frame
			if side:
				var at: Vector3 = bike.model.global_position + bike.up_way() * 0.8
				var way: Vector3 = (-bike.model.global_basis.z).slide(bike.up_way()).normalized()
				side.global_position = at + way * 2.6 + way.cross(bike.up_way()) * 3.8 + bike.up_way() * 0.3
				side.look_at(at, bike.up_way())
			frame += 1
			if frame % 2 == 0:
				await _snap(film.path_join("%04d.jpg" % (frame / 2)))


func _show_gear() -> void:
	bike.queue_free()
	var lens := Camera3D.new()
	lens.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	lens.fov = 24.0
	add_child(lens)
	RenderingServer.render_loop_enabled = false
	for kind: String in Profiles.CLASSES:
		for look: String in Buggy.Model.REGIONS:
			var craft := _vehicle(kind, Vector3(0, 0, -20))
			craft.set_variant(look)
			await _ticks(40)
			var big := float(craft.profile["nose"]) + 1.6
			lens.global_position = _world(Vector3(big * 1.8, 1.0 + big * 0.6, -20.0 - big * 1.1))
			lens.look_at(_world(Vector3(0, 0.9, -20)), craft.up_way())
			lens.make_current()
			await _snap(stills.path_join("%s_%s_1.jpg" % [kind, look]))
			craft.wear(Parts.checked(Parts.build_of(["ram_plow", "heavy_plates", "roof_rack", "jerry_rack", "supercharger"]), kind))
			await _ticks(4)
			await _snap(stills.path_join("%s_%s_2.jpg" % [kind, look]))
			craft.queue_free()
			await _ticks(4)
