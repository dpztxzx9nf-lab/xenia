extends Node3D
## Checks the buggy by playing it: real keys, real physics and two games' worth of messages.
##   godot --headless --path godot res://scripts/vehicles/qa_buggy.tscn -- --no-signin
## Prints a line for every check and leaves with code 1 if any fails.

const NewFeel := preload("res://scripts/new_feel.gd")
const Buggy := preload("res://scripts/vehicles/drivable_buggy.gd")
const Sync := preload("res://scripts/vehicles/vehicle_sync.gd")
const Highway := preload("res://scripts/vehicles/highway_buggies.gd")
const Profiles := preload("res://scripts/vehicles/vehicle_profiles.gd")
const Remote := preload("res://scripts/remote_player.gd")
const GROUND := Boot.PLANET_RADIUS

var _failed := 0
var _passed := 0
var _player: CharacterBody3D
var _rig: Node3D
var _buggy: Buggy
var _crashes: Array[float] = []
var _bumps: Array[Node3D] = []


func _ready() -> void:
	_block(Vector3(0, GROUND - 5, 0), Vector3(6000, 10, 6000))
	await _add_player()
	_buggy = await _park(Vector3.ZERO)
	await _check_getting_in()
	await _check_dashboard()
	await _check_driving()
	await _check_turning()
	await _check_boost()
	await _check_extras()
	_check_variants()
	await _check_dirt()
	await _check_obstacles()
	await _check_ground()
	await _check_seats()
	await _check_locks_and_wires()
	await _check_fuel()
	await _check_getting_out()
	await _check_messages()
	await _check_endings()
	await _check_classes()
	print("%d passed, %d failed" % [_passed, _failed])
	# The sound thread lets go of stopped sounds in real time, not in game time.
	for child in get_children():
		child.queue_free()
	await _steps(2)
	OS.delay_msec(1000)
	await _steps(2)
	get_tree().quit(1 if _failed else 0)


# Tools

func _check(title: String, good: bool, detail: Variant = "") -> void:
	if good:
		_passed += 1
	else:
		_failed += 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", title, detail])


func _block(at: Vector3, size: Vector3, turn := Basis.IDENTITY) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.transform = Transform3D(turn, at)
	add_child(body)
	return body


func _add_player() -> void:
	_player = load("res://scenes/player.tscn").instantiate()
	_player.flat_ground = true
	add_child(_player)
	_rig = Node3D.new()
	_rig.set_script(load("res://scripts/orbit_camera.gd"))
	var lens := Camera3D.new()
	lens.name = "Camera3D"
	lens.current = true
	_rig.add_child(lens)
	_rig.target = _player
	_player.camera_rig = _rig
	add_child(_rig)
	await _steps(2)


func _park(at: Vector3, key := true) -> Buggy:
	var made := Buggy.new()
	made.flat_ground = true
	made.has_key = key
	made.local_player = _player
	add_child(made)
	made.global_position = at + Vector3(0, GROUND, 0)
	made.settle()
	made.crashed.connect(func(speed: float) -> void: _crashes.append(speed))
	made.bumped.connect(func(body: Node3D, _speed: float) -> void: _bumps.append(body))
	await _steps(3)
	return made


func _put(at: Vector3, facing := 0.0) -> void:
	_buggy.global_transform = Transform3D(Basis(Vector3.UP, facing), at + Vector3(0, GROUND, 0))
	_buggy.settle()
	_buggy.speed = 0.0
	await _steps(3)


func _steps(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
	await get_tree().process_frame


func _seconds(time: float) -> void:
	await _steps(roundi(time * Engine.physics_ticks_per_second))


func _key(key: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap(key: Key) -> void:
	_key(key, true)
	await _steps(2)
	_key(key, false)
	await _steps(2)


func _mph() -> float:
	return _buggy.speed * Buggy.MPH


# Checks

func _check_getting_in() -> void:
	_player.equip_weapon("ak")
	_player.global_position = Vector3(-6, GROUND, 0)
	await _tap(KEY_E)
	_check("the use key does nothing from far away", _buggy.local_seat() == -1)
	_player.global_position = Vector3(-1.4, GROUND, 0.2)
	await _steps(4)
	_check("standing at the left offers the driver's seat", _buggy.seat_in_reach(_player) == 0)
	NewFeel.cars = true
	var stood: Vector3 = _player.humanoid._bone_pos("hand_r")
	var looked: Vector3 = get_viewport().get_camera_3d().global_position
	await _tap(KEY_E)
	_check("the body starts from where it stood", (_player.humanoid._bone_pos("hand_r") as Vector3).distance_to(stood) < 0.45, (_player.humanoid._bone_pos("hand_r") as Vector3).distance_to(stood))
	_check("and so does the view", _buggy.view.camera.global_position.distance_to(looked) < 0.9, _buggy.view.camera.global_position.distance_to(looked))
	NewFeel.cars = false
	await _steps(24)
	_check("the body is in the seat", (_player.humanoid as Node3D).transform.is_equal_approx(Transform3D.IDENTITY))
	_check("the use key sits the player down to drive", _buggy.local_seat() == 0 and _buggy.occupant(0) == _player)
	_check("walking, shooting and bumping are off", not _player.is_physics_processing() and _player.weapon == "" and _player.collision_layer == 0)
	_check("the view is from the seat", _buggy.view.camera.current and _buggy.view.first_person)
	var eye: Vector3 = _buggy.global_transform.affine_inverse() * _buggy.view.camera.global_position
	_check("the eye is behind the wheel", absf(eye.x + 0.36) < 0.05 and eye.y > 1.5 and eye.y < 1.7, eye)
	_check("the driver's hands are shown", _buggy.view._hands.visible)
	_check("the seat is taken", not _buggy.enter_seat(_player, 1) and not _buggy.seat_free(0) and _buggy.seat_free(1))


func _check_dashboard() -> void:
	_key(KEY_W, true)
	await _seconds(0.5)
	_key(KEY_W, false)
	_check("it does not move with the engine off", absf(_buggy.speed) < 0.01 and _buggy.gear == "P")
	await _tap(KEY_F)
	_check("F opens the dashboard on Ignition", _buggy.hud.is_open and _buggy.hud.row == 0)
	_check("a key offers Turn On", _buggy.dash_options(0)[0][2] == "Turn On")
	await _tap(KEY_ENTER)
	_check("the starter turns", _buggy.engine == Buggy.Engine_.STARTING)
	await _seconds(1.0)
	_check("the engine runs and shows D", _buggy.engine == Buggy.Engine_.ON and _buggy.gear == "D" and _buggy.rpm > 700)
	await _tap(KEY_DOWN)
	await _tap(KEY_ENTER)
	var beams := _buggy.model.find_children("*", "SpotLight3D", true, false)
	_check("Headlights turns on both beams", _buggy.lights_on and beams.size() == 2 and beams.all(func(b: Node) -> bool: return b.visible))
	_check("the lenses and the menu follow", _buggy.dash_options(0)[1][2] == "Turn Off" and _buggy.model._lens.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED)
	await _tap(KEY_DOWN)
	await _tap(KEY_ENTER)
	_check("Lock Doors locks", _buggy.locked and _buggy.dash_options(0)[2][2] == "Unlock Doors")
	await _tap(KEY_ENTER)
	_check("Unlock Doors unlocks", not _buggy.locked and _buggy.dash_options(0)[2][2] == "Lock Doors")
	await _tap(KEY_DOWN)
	await _tap(KEY_ENTER)
	_check("Radio plays", _buggy.radio_on and _buggy._sound.radio.is_on())
	await _tap(KEY_ENTER)
	_check("Radio stops", not _buggy.radio_on and not _buggy._sound.radio.is_on())
	await _tap(KEY_F)
	_check("F closes the dashboard", not _buggy.hud.is_open)
	_buggy.view._pitch = -0.62
	_buggy.view._yaw = -0.35
	await _steps(2)
	_check("looking down finds the dashboard", _buggy.view.looking_at_dash())
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	Input.parse_input_event(click)
	await _steps(2)
	_check("a click on the dashboard opens it", _buggy.hud.is_open)
	await _tap(KEY_ESCAPE)
	_check("Escape only closes the menu", not _buggy.hud.is_open and is_inside_tree())
	_buggy.view._pitch = _buggy.view.REST_PITCH
	_buggy.view._yaw = 0.0


func _check_driving() -> void:
	await _put(Vector3(0, 0, 2500))
	var gears: Array[String] = []
	var time := 0.0
	var to_sixty := 0.0
	_key(KEY_W, true)
	var fuel := _buggy.fuel
	while time < 40.0:
		await get_tree().physics_frame
		time += 1.0 / Engine.physics_ticks_per_second
		if _buggy.gear not in gears:
			gears.append(_buggy.gear)
		if to_sixty == 0.0 and _mph() >= 60.0:
			to_sixty = time
	_check("top speed is 85 to 90 mph", _mph() > 85.0 and _mph() < 90.0, "%.1f mph" % _mph())
	_check("60 mph comes up in 4 to 8 seconds", to_sixty > 4.0 and to_sixty < 8.0, "%.1f s" % to_sixty)
	_check("it shifts through every gear", ["1", "2", "3", "4"].all(func(g: String) -> bool: return g in gears), gears)
	_check("it drives straight", absf(_buggy.global_position.x) < 0.05, _buggy.global_position.x)
	_check("driving uses fuel", _buggy.fuel < fuel - 3.0, "%.1f%%" % (fuel - _buggy.fuel))
	_check("the view widens with speed", _buggy.view.camera.fov > float(Settings.get_value("fov_first")) + 3.0)
	_check("the occupant is carried along", _player.global_position.distance_to(_buggy.global_position) < 1.5)
	_key(KEY_W, false)
	await _steps(2)
	var from := _buggy.global_position
	var start := _mph()
	_key(KEY_S, true)
	await _steps(6)
	_check("braking lights the tail", _buggy.model._tail.albedo_color.is_equal_approx(WorldGrade.hot(Color("FF2A2A"))))
	while _buggy.speed > 0.7:
		await get_tree().physics_frame
	var metres := from.distance_to(_buggy.global_position)
	_check("brakes stop it firmly", metres > 25.0 and metres < 75.0, "%.0f m from %.0f mph" % [metres, start])
	await _seconds(3.0)
	_check("holding brake then reverses", _buggy.gear == "R" and _buggy.speed < -5.0 and _buggy.speed > -9.0, "%.1f mph" % _mph())
	_key(KEY_S, false)
	await _seconds(0.1)
	_key(KEY_W, true)
	await _seconds(1.6)
	_key(KEY_W, false)
	_check("the throttle pulls out of reverse", _buggy.speed > 0.0)
	await _seconds(12.0)
	_check("letting go rolls to a stop", absf(_buggy.speed) < 0.5, "%.2f mph" % _mph())


func _check_turning() -> void:
	for side: Array in [[KEY_D, 1.0, "right"], [KEY_A, -1.0, "left"]]:
		await _put(Vector3.ZERO)
		_key(KEY_W, true)
		await _seconds(1.2)
		_key(side[0], true)
		await _seconds(0.8)
		_check("steering %s goes %s" % [side[2], side[2]], _buggy.global_position.x * side[1] > 0.5 and _buggy.steer * side[1] > 0.9, "%.1f m" % _buggy.global_position.x)
		_check("the steering wheel and front wheels follow", _buggy.model.rim.rotation.z * side[1] < -0.8 and _buggy.model._wheels[0].rotation.y * side[1] < -0.1)
		_key(side[0], false)
		await _seconds(0.7)
		_check("the wheel centres itself", absf(_buggy.steer) < 0.02)
		_key(KEY_W, false)
	await _put(Vector3(0, 0, 400))
	_key(KEY_W, true)
	while _mph() < 70.0:
		await get_tree().physics_frame
	_key(KEY_D, true)
	var most_slip := 0.0
	for i in 90:
		await get_tree().physics_frame
		most_slip = maxf(most_slip, absf(_buggy.slip))
	_check("full lock at 70 mph holds the road", most_slip < 2.0 and _mph() > 50.0, "slip %.1f m/s, %.0f mph" % [most_slip, _mph()])
	_key(KEY_D, false)
	_key(KEY_W, false)
	await _put(Vector3(0, 0, 400))
	_key(KEY_W, true)
	while _mph() < 45.0:
		await get_tree().physics_frame
	_key(KEY_D, true)
	_key(KEY_SPACE, true)
	var drift := 0.0
	for i in 60:
		await get_tree().physics_frame
		drift = maxf(drift, absf(_buggy.slip))
	_check("the handbrake makes it slide", drift > 4.0, "%.1f m/s sideways" % drift)
	_key(KEY_D, false)
	_key(KEY_SPACE, false)
	await _seconds(1.6)
	_check("and the slide is caught again", absf(_buggy.slip) < 1.0 and _buggy.speed > 3.0, "%.1f m/s sideways, %.0f mph" % [_buggy.slip, _mph()])
	_key(KEY_W, false)


func _check_boost() -> void:
	await _put(Vector3(0, 0, 2500))
	await _seconds(8.0)
	_key(KEY_W, true)
	await _seconds(2.0)
	var plain := _mph()
	_key(KEY_W, false)
	await _put(Vector3(0, 0, 2500))
	_key(KEY_W, true)
	_key(KEY_SHIFT, true)
	await _seconds(0.5)
	var kicked := _buggy.boosting and _buggy.view._kick > 0.0
	await _seconds(1.5)
	_check("the boost is quicker off the line", kicked and _mph() > plain + 10.0, "%.0f against %.0f mph" % [_mph(), plain])
	_check("it runs dry and must be let go", not _buggy.boosting and _buggy.boost < 0.1, "%.2f" % _buggy.boost)
	await _seconds(3.0)
	_check("holding the key does not restart it", not _buggy.boosting and _buggy.boost > 0.3)
	_key(KEY_SHIFT, false)
	await _seconds(12.0)
	_check("it fills up again", _buggy.boost == 1.0)
	var top := 0.0
	_key(KEY_SHIFT, true)
	for i in 120:
		await get_tree().physics_frame
		top = maxf(top, _buggy.velocity.length())
	_key(KEY_SHIFT, false)
	_key(KEY_W, false)
	_check("flat out it stays inside the world's speed limit", top > 43.0 and top < Profiles.limit_of("dune_buggy") + Highway.SPEED_ROOM, "%.1f m/s" % top)
	await _seconds(12.0)
	_key(KEY_W, true)
	_key(KEY_SHIFT, true)
	await _seconds(0.4)
	_check("the flame burns while it boosts", _buggy._flames.visible and _buggy._flames.burn > 0.9 and _buggy.hud.boost_label() == "ACTIVE")
	_key(KEY_SHIFT, false)
	await _steps(4)
	var left := _buggy.boost
	_check("then it cools down first", _buggy.hud.boost_label() == "COOLDOWN" and not _buggy.boost_ready() and left < 0.9, "%.2f" % left)
	await _seconds(0.2)
	_check("without filling", _buggy.boost == left and not _buggy._flames.visible)
	await _seconds(1.0)
	_check("and fills after that", _buggy.boost > left and _buggy.hud.boost_label() == "READY")
	_key(KEY_W, false)
	# Hold a slide with the throttle, then steer into it.
	await _put(Vector3(0, 0, 400))
	_key(KEY_W, true)
	while _mph() < 45.0:
		await get_tree().physics_frame
	_key(KEY_D, true)
	_key(KEY_SPACE, true)
	var widest := 0.0
	var shown := false
	for i in 150:
		await get_tree().physics_frame
		widest = maxf(widest, absf(atan2(_buggy.slip, _buggy.speed)))
		shown = shown or _buggy.drifting()
	_check("a held drift never spins round", shown and widest > 0.25 and widest < 1.1, "%.0f degrees, %.0f mph after" % [rad_to_deg(widest), _mph()])
	var before := absf(atan2(_buggy.slip, _buggy.speed))
	_key(KEY_D, false)
	_key(KEY_A, true)
	await _seconds(0.5)
	_key(KEY_A, false)
	_key(KEY_SPACE, false)
	_check("steering into it straightens the car", absf(atan2(_buggy.slip, _buggy.speed)) < before * 0.7, "%.0f to %.0f degrees" % [rad_to_deg(before), rad_to_deg(absf(atan2(_buggy.slip, _buggy.speed)))])
	await _seconds(1.5)
	_key(KEY_W, false)


func _check_extras() -> void:
	await _put(Vector3.ZERO)
	if _buggy.lights_on:
		_buggy.use_dash("lights", _player)
	var seen: Array = []
	for i in 3:
		await _tap(KEY_L)
		seen.append([_buggy.lights_on, _buggy.high_beam])
	_check("L goes low, high, off", seen == [[true, false], [true, true], [false, false]], seen)
	await _tap(KEY_H)
	_check("H sounds the horn", _buggy._sound._horn.playing and _buggy._horn_left > 0.0)
	_check("and other games are told", int(_buggy.get_network_state().get("x", 0)) & Sync.HORN != 0)
	await _seconds(0.6)
	_check("standing still the cluster shows N", _buggy.hud.gear_label() == "N", _buggy.gear)
	_check("once", _buggy._horn_left == 0.0 and not _buggy.get_network_state().has("x"))


func _check_variants() -> void:
	for look: String in Sync.VARIANTS:
		_buggy.set_variant(look)
		var model: Node3D = _buggy.model
		var tyre: AABB = model._tyres[0].mesh.get_aabb()
		model.pose_wheels([0.0, 0.0, 0.0, 0.0] as Array[float], 0.0, [0.0, 0.0, 0.0, 0.0] as Array[float])
		var foot: float = model._wheels[0].position.y + tyre.position.y
		_check("%s stands on the ground" % look, model.variant == look and absf(foot) < 0.012, "%.3f m" % foot)
	_check("every look has a place in the messages", Buggy.MODELS.values().all(func(shape: GDScript) -> bool: return shape.LOOKS.keys() == Sync.VARIANTS))
	var told: Dictionary = JSON.parse_string(JSON.stringify(_buggy.get_network_state()))
	told["w"] = 1
	_check("a state names its look", Sync.checked(told)["w"] == 1)
	told["w"] = 99
	_check("a look from the future is ignored", not Sync.checked(told).is_empty() and not Sync.checked(told).has("w"))


func _check_dirt() -> void:
	_buggy.is_paved = func(_at: Vector3) -> bool: return false
	await _put(Vector3(200, 0, 2000))
	_key(KEY_W, true)
	await _seconds(25.0)
	_check("dirt is slower than the road", _mph() > 40.0 and _mph() < 65.0, "%.0f mph" % _mph())
	_key(KEY_W, false)
	_buggy.is_paved = Callable()
	var dirt := _block(Vector3(400, GROUND - 0.4, 0), Vector3(40, 1, 40))
	dirt.add_to_group("offroad")
	await _put(Vector3(400, 0.1, 0))
	await _steps(10)
	_check("ground in the offroad group counts as dirt", not _buggy.paved)
	dirt.queue_free()


func _check_obstacles() -> void:
	var wall := _block(Vector3(0, GROUND + 1.5, -60), Vector3(30, 3, 1))
	await _put(Vector3.ZERO)
	_crashes.clear()
	_key(KEY_W, true)
	await _seconds(6.0)
	_key(KEY_W, false)
	var nose := _buggy.global_position.z - 1.64
	_check("a wall stops it dead", nose > -59.75 and absf(_buggy.speed) < 1.5, "nose %.2f m from the wall" % (nose + 59.5))
	_check("it stays level after a crash", _buggy.global_basis.y.dot(Vector3.UP) > 0.995 and absf(_buggy.global_position.y - GROUND) < 0.05)
	_check("the crash is reported once with its speed", _crashes.size() == 1 and _crashes[0] > 12.0, _crashes)
	await _put(Vector3(-10, 0, -52), -1.2)
	_key(KEY_W, true)
	await _seconds(2.5)
	_key(KEY_W, false)
	_check("a crash shows on the health bar", _buggy.health < 80.0 and _buggy.health >= Buggy.HEALTH_LEAST, _buggy.health)
	var bits := int(_buggy.get_network_state().get("x", 0))
	_check("and in the messages", (bits & Sync.DAMAGE) >> Sync.DAMAGE_SHIFT == ceili((100.0 - _buggy.health) * 0.07), bits)
	_check("a glancing hit slides along the wall", _buggy.global_position.x > 0.0 and _buggy.global_position.z > -59.0, _buggy.global_position - Vector3(0, GROUND, 0))
	_buggy.apply_tires_mask(0)
	_buggy.health = 100.0
	wall.queue_free()
	var walker := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.position.y = 1.0
	walker.add_child(shape)
	add_child(walker)
	walker.global_position = Vector3(0, GROUND, -40)
	await _put(Vector3.ZERO)
	_bumps.clear()
	_key(KEY_W, true)
	await _seconds(4.0)
	_key(KEY_W, false)
	_check("a person is bumped, not a wall", _bumps == [walker] and _buggy.global_position.z < -45.0, "%.0f mph after, %d hits, at %.0f m" % [_mph(), _bumps.size(), _buggy.global_position.z])
	walker.queue_free()


func _check_ground() -> void:
	var hill := _block(Vector3(0, GROUND, -100), Vector3(20, 6, 60), Basis(Vector3.RIGHT, 0.26))
	await _put(Vector3(0, 0, -40))
	_key(KEY_W, true)
	var highest := 0.0
	var tilt := 0.0
	for i in 420:
		await get_tree().physics_frame
		highest = maxf(highest, _buggy.global_position.y - GROUND)
		tilt = maxf(tilt, _buggy.global_basis.y.angle_to(Vector3.UP))
	_key(KEY_W, false)
	_check("it climbs a 15 degree hill and leans with it", highest > 5.0 and tilt > 0.2 and tilt < 0.6, "%.1f m up" % highest)
	await _seconds(3.0)
	_check("it lands on its wheels", _buggy.global_basis.y.dot(Vector3.UP) > 0.99 and _buggy.wheels_down == 4 and absf(_buggy.global_position.y - GROUND) < 0.05, _buggy.global_position.y - GROUND)
	hill.queue_free()
	var kerb := _block(Vector3(0, GROUND, -30), Vector3(20, 0.26, 4))
	await _put(Vector3.ZERO)
	_key(KEY_W, true)
	var travel := 0.0
	var lift := 0.0
	for i in 280:
		await get_tree().physics_frame
		for h in _buggy.wheel_heights:
			travel = maxf(travel, absf(h))
		lift = maxf(lift, _buggy.global_position.y - GROUND)
	_key(KEY_W, false)
	_check("a kerb works the springs without launching it", _buggy.global_position.z < -34.0 and travel > 0.03 and lift < 0.7, "travel %.2f m, body %.2f m" % [travel, lift])
	kerb.queue_free()
	var slope := _block(Vector3(0, GROUND, 60), Vector3(30, 6, 60), Basis(Vector3.RIGHT, 0.2))
	_buggy.global_transform = Transform3D(Basis(Vector3.RIGHT, 0.2), slope.global_transform * Vector3(0, 3.02, 0))
	_buggy.settle()
	_buggy.use_dash("ignition", _player)
	await _steps(20)
	var before := _buggy.global_position
	await _seconds(2.0)
	_check("parked on a slope it stays put", before.distance_to(_buggy.global_position) < 0.1, before.distance_to(_buggy.global_position))
	slope.queue_free()
	_buggy.use_dash("ignition", _player)
	await _put(Vector3.ZERO)
	await _seconds(1.0)


func _check_seats() -> void:
	await _put(Vector3.ZERO)
	_key(KEY_W, true)
	await _seconds(2.5)
	await _tap(KEY_2)
	_check("2 moves to Seat 2 while driving", _buggy.local_seat() == 1 and _buggy.seat_free(0) and _buggy.speed > 8.0)
	_check("the passenger's view is from the other side", (_buggy.global_transform.affine_inverse() * _buggy.view.camera.global_position).x > 0.3 and not _buggy.view._hands.visible)
	_check("the seat card says Seat 2", _buggy.hud._seat == 1)
	var pace := _buggy.speed
	await _seconds(2.0)
	_check("a passenger cannot drive it", _buggy.speed < pace, "%.0f to %.0f mph" % [pace * Buggy.MPH, _mph()])
	_key(KEY_W, false)
	_check("a passenger cannot work the ignition", not _buggy.dash_options(1)[0][3])
	await _tap(KEY_1)
	_check("1 moves back to the wheel", _buggy.local_seat() == 0)
	var friend := Remote.new()
	add_child(friend)
	await _steps(2)
	_check("a friend can ride along", _buggy.enter_seat(friend, 1))
	await _tap(KEY_2)
	_check("a taken seat cannot be swapped into", _buggy.local_seat() == 0 and _buggy.occupant(1) == friend)
	await _tap(KEY_V)
	_check("V shows the chase view", not _buggy.view.first_person and _player.humanoid.visible and not _buggy.view._hands.visible)
	await _tap(KEY_V)
	_check("V goes back to the seat", _buggy.view.first_person and not _player.humanoid.visible)
	_check("the friend can get out", _buggy.exit_vehicle(friend) and friend.is_processing())
	friend.queue_free()


func _check_locks_and_wires() -> void:
	await _put(Vector3.ZERO)
	var friend := Remote.new()
	add_child(friend)
	_buggy.use_dash("lock", _player)
	_check("locked doors keep others out", not _buggy.enter_seat(friend, 1))
	_buggy.exit_vehicle(_player)
	await _steps(3)
	_check("whoever locked it can get back in", _buggy.enter_seat(_player, 0))
	_buggy.use_dash("lock", _player)
	_check("unlocked doors let others in", _buggy.enter_seat(friend, 1))
	_buggy.exit_vehicle(friend)
	friend.queue_free()
	_buggy.exit_vehicle(_player)
	var other := await _park(Vector3(30, 0, 0), false)
	other.enter_seat(_player, 0)
	_check("without a key it offers Hotwire", other.dash_options(0)[0][2] == "Hotwire")
	other.use_dash("ignition", _player)
	await _seconds(1.0)
	_check("hotwiring takes a moment", other.engine == Buggy.Engine_.HOTWIRING and other.hotwire_progress() > 0.3 and other.hotwire_progress() < 0.5)
	other.swap_seat(_player)
	_check("leaving the wheel stops it", other.engine == Buggy.Engine_.OFF and not other.hotwired)
	other.swap_seat(_player)
	other.use_dash("ignition", _player)
	await _seconds(3.6)
	_check("then the engine runs", other.engine == Buggy.Engine_.ON and other.hotwired)
	other.use_dash("ignition", _player)
	_check("once hotwired it offers Turn On", other.engine == Buggy.Engine_.OFF and other.dash_options(0)[0][2] == "Turn On")
	other.exit_vehicle(_player)
	other.queue_free()
	await _steps(2)
	_buggy.enter_seat(_player, 0)


func _check_fuel() -> void:
	await _put(Vector3(0, 0, 1000))
	if _buggy.engine != Buggy.Engine_.ON:
		_buggy.use_dash("ignition", _player)
		await _seconds(1.0)
	_buggy.fuel = 0.15
	_key(KEY_W, true)
	await _seconds(3.0)
	_key(KEY_W, false)
	_check("an empty tank stops the engine", _buggy.fuel == 0.0 and _buggy.engine == Buggy.Engine_.OFF)
	_check("and it will not start", _buggy.use_dash("ignition", _player) == "OUT OF FUEL")
	_buggy.refuel(250.0)
	_check("refuelling fills to 100", _buggy.fuel == 100.0)
	_buggy.use_dash("ignition", _player)
	await _seconds(1.0)
	_check("and it starts again", _buggy.engine == Buggy.Engine_.ON)


func _check_getting_out() -> void:
	await _put(Vector3(0, 0, 1000))
	_key(KEY_W, true)
	await _seconds(3.0)
	await _tap(KEY_E)
	_check("the use key will not jump out at speed", _buggy.local_seat() == 0)
	_key(KEY_W, false)
	await _put(Vector3.ZERO)
	_buggy.velocity = Vector3.ZERO
	await _tap(KEY_E)
	await _steps(5)
	_check("the use key gets out when slow", _buggy.local_seat() == -1 and _buggy.view.player == null)
	var beside := _player.global_position - _buggy.global_position
	_check("beside the driver's side, on the ground", beside.x < -1.0 and absf(beside.y) < 0.15 and beside.length() < 2.0, beside)
	_check("stepping out does not shove the buggy", absf(_buggy.global_position.x) < 0.01, _buggy.global_position.x)
	_check("everything is given back", _player.is_physics_processing() and _player.weapon == "ak" and _player.collision_layer == 1 and _player.collision_mask == 1 and not _player.match_controls_locked)
	_check("the walking camera is back", _rig.camera.current and _rig.visible and _rig.is_physics_processing())
	_check("the cluster is gone", _buggy.hud._seat == -1 and _buggy.hud._shown == 0.0)
	_check("facing the way the buggy faced", _player.cam_forward.dot(-_buggy.global_basis.z) > 0.99)
	var from := _player.global_position
	_key(KEY_W, true)
	await _seconds(0.6)
	_key(KEY_W, false)
	_check("and the player walks again", from.distance_to(_player.global_position) > 0.8)
	var fence := _block(Vector3(-1.35, GROUND + 1.5, 0), Vector3(0.6, 3, 8))
	await _steps(2)
	_buggy.enter_seat(_player, 0)
	_buggy.exit_vehicle(_player)
	await _steps(3)
	_check("with a wall on that side it uses the other", _player.global_position.x > 1.0, _player.global_position.x)
	fence.queue_free()
	await _steps(2)


## Two copies of one buggy, joined only by JSON text, as two games would be.
func _check_messages() -> void:
	var a := await _park(Vector3(100, 0, 0))
	var b := await _park(Vector3(100, 0, 0))
	b.collision_layer = 0
	b.collision_mask = 1 << 10
	a.collision_mask = 1
	b.local_player = null
	var in_a := {}  # id -> body, as each game sees the two players
	var in_b := {}
	var ghost := Remote.new()  # How game B sees the player of game A.
	var guest := Remote.new()  # How game A sees the player of game B.
	add_child(ghost)
	add_child(guest)
	in_a[2] = guest
	in_b[1] = ghost
	var rider := CharacterBody3D.new()  # The player of game B.
	add_child(rider)
	b.local_player = rider
	var log_size := [0, 0]
	a.sync.local_id = 1
	b.sync.local_id = 2
	a.sync.post = func(_to: int, data: Dictionary) -> void:
		var text := JSON.stringify(data)
		log_size[0] = maxi(log_size[0], text.length())
		log_size[1] += 1
		b.sync.receive(1, JSON.parse_string(text))
	b.sync.post = func(_to: int, data: Dictionary) -> void:
		a.sync.receive(2, JSON.parse_string(JSON.stringify(data)))
	var ticks := func() -> float: return float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second
	a.sync.clock = ticks
	b.sync.clock = ticks
	a.sync.go_online("qa", func(id: int) -> Node3D: return in_a.get(id))
	b.sync.go_online("qa", func(id: int) -> Node3D: return in_b.get(id))
	a.enter_seat(_player, 0)
	await _steps(3)
	_check("the other game sees the driver", b.occupant(0) == ghost and b.following and not a.following)
	a.use_dash("ignition", _player)
	await _seconds(1.0)
	_key(KEY_W, true)
	await _seconds(2.0)
	_key(KEY_D, true)
	log_size[1] = 0
	var worst := 0.0
	var step := 0.0
	var last := b.global_position
	for i in 120:
		await get_tree().physics_frame
		# The follower runs a moment behind; compare it with where that puts it.
		worst = maxf(worst, b.global_position.distance_to(a.global_position) - a.velocity.length() * 0.30)
		step = maxf(step, last.distance_to(b.global_position) - a.velocity.length() / 60.0)
		last = b.global_position
	_key(KEY_D, false)
	_key(KEY_W, false)
	_check("it follows closely and smoothly", worst < 0.5 and step < 0.35, "worst gap %.2f m, worst jump %.2f m" % [worst, step])
	_check("messages stay small and few", log_size[0] < 420 and log_size[1] <= 34, "%d bytes, %d in 2 s" % log_size)
	_check("gear, fuel, engine and steering arrive", b.gear == a.gear and absf(b.fuel - a.fuel) < 0.2 and b.engine == a.engine and absf(b.steer - a.steer) < 0.35)
	_check("a rider in the other game can climb in", b.enter_seat(rider, 1))
	await _steps(4)
	_check("and the driver's game agrees", a.occupant(1) == guest and b.local_seat() == 1)
	b.use_dash("lights", rider)
	await _steps(6)
	_check("the rider can work the lights for both", a.lights_on and b.lights_on)
	a.cycle_lights(_player)
	a.honk()
	a.set_variant("desert_baja")
	await _steps(8)
	_check("horn, high beam and look reach the other game", b._horn_heard and b._sound._horn.playing and b.high_beam and b.model.variant == "desert_baja")
	b.use_dash("ignition", rider)
	_check("but not the ignition", a.engine == Buggy.Engine_.ON)
	a.exit_vehicle(_player)
	await _seconds(1.5)
	_check("the driver leaves in both games", b.occupant(0) == null and b.local_seat() == 1)
	_check("the rider can take the wheel", b.swap_seat(rider) and b.local_seat() == 0)
	await _steps(4)
	_check("which hands the buggy over", a.following and not b.following and a.occupant(0) == guest and a.occupant(1) == null)
	_check("and the seat is closed to others", not a.enter_seat(_player, 0) and a.enter_seat(_player, 1))
	await _steps(4)
	_check("the first player rides along now", b.occupant(1) == ghost and a.local_seat() == 1)
	b.exit_vehicle(rider)
	a.exit_vehicle(_player)
	await _seconds(0.5)
	# Both jump in before hearing from each other.
	var hold: Array = []
	var post_a: Callable = a.sync.post
	var post_b: Callable = b.sync.post
	a.sync.post = func(to: int, data: Dictionary) -> void: hold.append([post_a, to, data.duplicate(true)])
	b.sync.post = func(to: int, data: Dictionary) -> void: hold.append([post_b, to, data.duplicate(true)])
	a.enter_seat(_player, 0)
	b.enter_seat(rider, 0)
	a.sync.post = post_a
	b.sync.post = post_b
	for item: Array in hold:
		item[0].call(item[1], item[2])
	await _seconds(0.5)
	_check("if two sit down at once, one gets the seat in both games", a.local_seat() == 0 and b.local_seat() == -1 and b.occupant(0) == ghost, [a.sync._claim, b.sync._claim])
	_check_bad_messages(a, b)
	a.exit_vehicle(_player)
	for node: Node in [a, b, ghost, guest, rider]:
		node.queue_free()
	await _steps(2)


func _check_bad_messages(a: Buggy, b: Buggy) -> void:
	var good: Dictionary = JSON.parse_string(JSON.stringify(a.get_network_state()))
	_check("a state survives JSON", not Sync.checked(good).is_empty())
	var refused := 0
	var tried := 0
	var before := [a.gear, a.health]
	for title: String in ["R", "4", "5", "6"]:
		a.gear = title
		a.health = 50.0
		var told: Dictionary = JSON.parse_string(JSON.stringify(a.get_network_state()))
		_check("gear %s reaches the other game" % title, told["g"] in ["R", "4"] and b.apply_network_state(told) and b.gear == title and absf(b.health - 50.0) < 15.0, [told["g"], b.gear, b.health])
	a.gear = before[0]
	a.health = before[1]
	for key: String in good:
		for junk: Variant in [null, "x", NAN, INF, -1e17, [], {}, [NAN, 0, 0], [1e9, 0, 0, 0], true]:
			var bad := good.duplicate(true)
			bad[key] = junk
			tried += 1
			refused += int(not b.apply_network_state(bad))
		if key in ["x", "w", "c"]:
			continue  # Optional: older games do not send them.
		var short := good.duplicate(true)
		short.erase(key)
		tried += 1
		refused += int(not b.apply_network_state(short))
	_check("broken states are refused", refused == tried, "%d of %d" % [refused, tried])
	var place := b.global_position
	for junk: Variant in [{}, {"id": "qa"}, {"id": 4, "t": "vehicle"}, {"id": "qa", "t": "vehicle", "claim": "9", "n": 1, "at": 1, "state": good}, {"id": "qa", "t": "vehicle", "claim": 99, "n": 1, "at": 1, "state": {}}, {"id": "qa", "t": "vehicle_ask", "do": 5}, {"id": "other", "t": "vehicle", "claim": 99, "n": 1, "at": 1, "state": good}]:
		b.sync.receive(7, junk)
		a.sync.receive(7, junk)
	_check("broken messages change nothing", b.global_position == place and b.sync._runner == 1 and a.sync._runner == 1)


func _check_endings() -> void:
	_buggy.enter_seat(_player, 0)
	_player.manual_respawn = true
	_player.take_damage(1000.0)
	await _steps(3)
	_check("a player who goes down is let out", _buggy.local_seat() == -1 and _rig.camera.current)
	_player.respawn()
	await _steps(2)
	_buggy.enter_seat(_player, 1)
	_buggy.queue_free()
	await _steps(3)
	_check("removing the buggy frees its rider", _player.is_physics_processing() and _player.collision_layer == 1 and _rig.camera.current)
	_buggy = await _park(Vector3(50, 0, 0))
	_buggy.enter_seat(_player, 0)
	_player.queue_free()
	_rig.queue_free()
	await _steps(3)
	_check("a player who disappears frees the seat", _buggy.seat_free(0))
	_buggy.queue_free()
	await _steps(2)


# The vehicle classes, driven through the autopilot so that every class gets the same input.

func _check_classes() -> void:
	var sprint := {}
	var top := {}
	var drop := {}
	var bend := {}
	var shapes := {}
	var slides := {}
	var sways := {}
	for kind: String in Profiles.CLASSES:
		_buggy = Buggy.new()
		_buggy.flat_ground = true
		_buggy.set_class(kind)
		add_child(_buggy)
		_buggy.engine = Buggy.Engine_.ON
		var body: RefCounted = _buggy.body
		var profile: Dictionary = _buggy.profile
		shapes[_buggy.model.get_script().resource_path] = true
		_check("%s has its own name and seats" % kind, _buggy.class_title() == profile["title"] and _buggy.seat_count() == int(profile["seats"]), _buggy.class_title())
		await _put(Vector3(0, 0, 2800))
		await _hold([0.0, 0.0, 0.0, false], 1.0)
		var rest: Array = body.squash.duplicate()
		_check("%s rests on its springs" % kind, _buggy.grounded() and range(rest.size()).all(func(i: int) -> bool: return rest[i] > 0.01 and rest[i] < body.travel[i]), rest)

		_buggy.autopilot = [1.0, 0.0, 0.0, false]
		var highest := 0
		for tick in 1500:
			await get_tree().physics_frame
			highest = maxi(highest, body.gear)
			if not sprint.has(kind) and _mph() >= 50.0:
				sprint[kind] = tick / 60.0
		top[kind] = _mph()
		_check("%s uses its whole gearbox" % kind, highest == _buggy.gear_count(), highest)
		_buggy.autopilot = [1.0, 0.0, 0.0, false, true]
		await _seconds(1.7)
		_check("%s surges on the boost" % kind, _mph() > top[kind] + 8.0 and _buggy.velocity.length() < Profiles.limit_of(kind) + Highway.SPEED_ROOM, "%.0f to %.0f mph" % [top[kind], _mph()])

		# A handbrake turn, then hands off: it must come back by itself.
		await _put(Vector3(0, 0, 0))
		for tick in 900:
			_buggy.autopilot = [1.0, 0.0, 0.0, false]
			await get_tree().physics_frame
			if _buggy.speed > 21.0:
				break
		await _hold([0.8, 0.0, 1.0, true], 0.9)
		var out := absf(atan2(_buggy.slip, _buggy.speed))
		await _hold([0.8, 0.0, 0.0, false], 1.6)
		slides[kind] = out
		_check("%s slides on the handbrake and recovers" % kind, out > 0.12 and out < 1.1 and absf(_buggy.slip) < 1.0 and _buggy.speed > 8.0, "%.0f degrees, then %.1f m/s sideways" % [rad_to_deg(out), _buggy.slip])

		await _put(Vector3(0, 0, 0))
		for tick in 600:
			_buggy.autopilot = [1.0, 0.0, 0.0, false]
			await get_tree().physics_frame
			if _buggy.speed >= 12.0:
				break
		var first_bars := 0.0
		for tick in 90:
			_buggy.autopilot = [1.0 if _buggy.speed < 12.0 else 0.2, 0.0, 1.0, false]
			await get_tree().physics_frame
			if tick < 12:
				first_bars = minf(first_bars, body.steer_angle)
		bend[kind] = [_buggy.lean.y, first_bars, _buggy.yaw_rate]

		await _put(Vector3(0, 1.6, 0))
		var squash := 0.0
		var flew := false
		for tick in 120:
			_buggy.autopilot = [0.0, 0.0, 0.0, false]
			await get_tree().physics_frame
			flew = flew or _buggy.wheels_down == 0
			for at: float in body.squash:
				squash = maxf(squash, at)
			sways[kind] = maxf(sways.get(kind, 0.0), _buggy._sway.z)
		drop[kind] = [flew, squash, rest.max(), _buggy.global_basis.y.y, _buggy.grounded()]
		_check("%s squats when it lands, then settles" % kind, flew and squash > rest.max() * 1.3 and _buggy.grounded() and _buggy.global_basis.y.y > 0.97, drop[kind])
		_buggy.queue_free()
		await _steps(2)

	_check("the muscle car slides the furthest of the cars", slides["muscle_car"] > slides["pickup_truck"], slides)
	_check("the buggy sinks the most on landing", sways["dune_buggy"] == sways.values().max() and sways["dirt_bike"] == 0.0, sways)
	_check("no two classes share a model", shapes.size() == Profiles.CLASSES.size())
	_check("the muscle car is the fastest and quickest", top["muscle_car"] == top.values().max() and sprint["muscle_car"] == sprint.values().min(), [top, sprint])
	_check("the pickup is the slowest", top["pickup_truck"] == top.values().min() and sprint["pickup_truck"] == sprint.values().max())
	_check("all of them turn the way they are steered", bend.values().all(func(row: Array) -> bool: return signf(row[2]) == signf(bend["dune_buggy"][2]) and absf(row[2]) > 0.3), bend)
	_check("the bike leans into a bend and cars roll out of it", signf(bend["dirt_bike"][0]) == -signf(bend["pickup_truck"][0]) and absf(bend["dirt_bike"][0]) > 0.3, bend)
	_check("the bike goes the steered way from the start, like the cars", bend["dirt_bike"][1] >= 0.0 and bend["muscle_car"][1] >= 0.0, [bend["dirt_bike"][1], bend["muscle_car"][1]])
	await _check_wedged()
	await _check_one_seat()
	_check_class_messages()
	var truck: Dictionary = Highway.roadkill(13.0, 0, "pickup_truck")
	var bike: Dictionary = Highway.roadkill(13.0, 0, "dirt_bike")
	_check("the pickup throws harder than the bike", truck["knock"] > bike["knock"], [truck, bike])
	_check("every spot has a class", Highway.IDS.all(func(id: String) -> bool: return Profiles.known(Highway.class_of(id))))


func _hold(input: Array, time: float) -> void:
	for tick in roundi(time * 60.0):
		_buggy.autopilot = input
		await get_tree().physics_frame


## Caught on top of a post with its wheels off the ground, it must not claim to be moving.
func _check_wedged() -> void:
	var things: Array[Node] = [_block(Vector3(0, GROUND + 1.0, 100), Vector3(0.5, 2.0, 0.5)), _block(Vector3(0, GROUND + 2.6, 98.4), Vector3(3, 2.4, 0.4)), _block(Vector3(0, GROUND + 2.6, 101.6), Vector3(3, 2.4, 0.4))]
	_buggy = Buggy.new()
	_buggy.flat_ground = true
	_buggy.set_class("dirt_bike")
	add_child(_buggy)
	_buggy.engine = Buggy.Engine_.ON
	await _put(Vector3(0, 2.05, 100))
	_buggy.velocity = Vector3(0, 0, -16)
	await _hold([1.0, 0.0, 0.0, false], 1.0)
	var before := _buggy.global_position
	await _hold([1.0, 0.0, 0.0, false], 0.5)
	var moved := _buggy.global_position.distance_to(before) * 2.0
	_check("a wedged bike does not show a speed it has not got", absf(_buggy.velocity.length() - moved) < 1.5, [_buggy.velocity.length(), moved])
	_buggy.queue_free()
	for thing in things:
		thing.queue_free()
	await _steps(2)


func _check_one_seat() -> void:
	await _add_player()
	_buggy = Buggy.new()
	_buggy.flat_ground = true
	_buggy.set_class("dirt_bike")
	_buggy.local_player = _player
	add_child(_buggy)
	await _put(Vector3.ZERO)
	_check("nobody rides on the back of the bike", not _buggy.seat_free(1) and not _buggy.enter_seat(_player, 1) and _buggy.local_seat() == -1)
	_check("but it can be ridden", _buggy.enter_seat(_player, 0) and _buggy.local_seat() == 0)
	_check("changing the class lets the rider out first", _buggy.set_class("muscle_car") and _buggy.local_seat() == -1 and _player.is_physics_processing())
	_player.queue_free()
	_rig.queue_free()
	_buggy.queue_free()
	await _steps(3)


func _check_class_messages() -> void:
	var told := Buggy.new()
	told.set_class("muscle_car")
	add_child(told)
	var state: Dictionary = JSON.parse_string(JSON.stringify(told.get_network_state()))
	var heard := Buggy.new()
	add_child(heard)
	_check("the class travels with the state", heard.apply_network_state(state) and heard.vehicle_class == "muscle_car", heard.vehicle_class)
	state["c"] = 99
	_check("a class from the future is ignored", heard.apply_network_state(state) and heard.vehicle_class == "muscle_car")
	state["c"] = 1
	heard.class_fixed = true
	_check("a parked spot keeps its class", heard.apply_network_state(state) and heard.vehicle_class == "muscle_car")
	told.queue_free()
	heard.queue_free()
