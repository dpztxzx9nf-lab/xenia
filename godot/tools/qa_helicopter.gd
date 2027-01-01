extends "res://tools/qa_open_world.gd"
## The helicopters of the open world, flown alone with real keys:
## godot --headless --path godot res://tools/qa_helicopter.tscn -- --no-signin
## Add --part=ground, flight, far, walls or leaving to run one of them, side by side.

const Aircraft := preload("res://scripts/aircraft/world_aircraft.gd")
const Helicopter := preload("res://scripts/aircraft/helicopter.gd")
const HeliMesh := preload("res://scripts/aircraft/helicopter_mesh.gd")
const Sound := preload("res://scripts/aircraft/helicopter_audio.gd")

const HURRY := 4

var air: Aircraft


func _ready() -> void:
	Engine.max_fps = 0
	seed(5)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	air = p.aircraft
	clear_all()
	await ticks(10)
	# Four times as many steps a second, each as long as ever: the same flight, sooner.
	Engine.physics_ticks_per_second = 60 * HURRY
	Engine.time_scale = HURRY
	Engine.max_physics_steps_per_frame = 8 * HURRY
	if _part("ground"):
		_check_mesh()
		_check_sound()
		for id: String in Aircraft.SPOTS:
			await _check_parked(id)
	if _part("flight"):
		await _check_flight()
	if _part("far"):
		await _check_shift()
	if _part("walls"):
		await _check_walls()
	if _part("leaving"):
		await _check_bail_out()
		await _check_water()
	print("%s  qa_helicopter fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _part(which: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return arg == "--part=" + which
	return true


func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func tap(code: Key) -> void:
	key(code, true)
	await ticks(2)
	key(code, false)
	await ticks(2)


func hold(code: Key, count: int) -> void:
	key(code, true)
	await ticks(count)
	key(code, false)


func _check_mesh() -> void:
	for livery: String in HeliMesh.LIVERIES:
		var made := HeliMesh.new(livery)
		add_child(made)
		var corners := 0
		var sound := true
		var box := AABB(Vector3(0, 1, 0), Vector3.ZERO)
		for part: MeshInstance3D in made.find_children("*", "MeshInstance3D", true, false):
			var spots: PackedVector3Array = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
			corners += spots.size()
			var bad := 0
			for i in spots.size():
				if not spots[i].is_finite() or not normals[i].is_finite() or normals[i].length() < 0.5:
					bad += 1
			if bad > 0:
				sound = false
				print("  ", part.name, " has ", bad, " bad corners")
			box = box.merge(made.global_transform.affine_inverse() * part.global_transform * part.get_aabb())
		ok("%s mesh builds cleanly" % livery, sound and corners > 5000 and corners < 90000, "%d triangles" % (corners / 3.0))
		ok("%s stands on its skids at zero" % livery, absf(box.position.y) < 0.002, box)
		ok("%s has both rotors, the canopy and the lamp" % livery, made.main_rotor.has_node(^"Blades") and made.tail_rotor.has_node(^"Blades") and made.hub.has_node(^"Canopy") and made.hub.has_node(^"Searchlight"))
		made.spin(1.0, 0.1)
		ok("%s blurs its rotor at speed" % livery, made.rotor_blur() > 0.9 and made.main_rotor.rotation.y != 0.0 and made.tail_rotor.rotation.x != 0.0)
		made.free()


func _check_sound() -> void:
	var made := Sound.synth()
	var good := made.size() == 3
	for title: String in made:
		var data: PackedByteArray = made[title].data
		var loudest := 0
		for i in range(0, data.size(), 2):
			loudest = maxi(loudest, absi(data.decode_s16(i)))
		var seam := absi(data.decode_s16(0) - data.decode_s16(data.size() - 2))
		good = good and loudest > 6000 and seam < 9000
		print("  ", title, " peak ", loudest, " seam ", seam)
	ok("turbine, blades and wash are made in code", good)
	ok("and stay quiet with no sound device", air.helicopters["airfield"]._sound.silent)


## The gap under each end of the skids, by a ray of this test's own.
func gaps(craft: Helicopter) -> Array[float]:
	var found: Array[float] = []
	for foot in Helicopter.FEET:
		var at := craft.global_transform * foot
		var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.4, at + Vector3.DOWN * 4.0, 1, [craft.get_rid(), p.player.get_rid()])
		var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(ray)
		found.append(99.0 if hit.is_empty() else snappedf(at.y - hit["position"].y, 0.001))
	return found


func flat_on(craft: Helicopter, within := 0.012) -> bool:
	return gaps(craft).all(func(gap: float) -> bool: return absf(gap) <= within)


func beside(craft: Helicopter) -> void:
	put(p.zone.to_local(craft.global_transform * Vector3(2.1, 0.3, -0.6)))
	await ticks(25)
	for i in 3:
		await get_tree().process_frame


func _check_parked(id: String) -> void:
	var craft: Helicopter = air.helicopters[id]
	await beside(craft)
	var spot: Vector3 = p.zone.to_local(craft.global_position)
	var home := Aircraft.home(id)
	ok("%s helicopter waits on its pad" % id, Vector2(spot.x - home.x, spot.z - home.z).length() < 0.05 and absf(spot.y - home.y) < 0.02, spot - home)
	ok("%s skids touch the ground, no gap and no sinking" % id, flat_on(craft), gaps(craft))
	var room := PhysicsShapeQueryParameters3D.new()
	var disc := CylinderShape3D.new()
	disc.radius = 6.0
	disc.height = 3.0
	room.shape = disc
	room.transform = Transform3D(Basis.IDENTITY, craft.global_position + Vector3.UP * 2.2)
	room.exclude = [craft.get_rid(), p.player.get_rid()]
	ok("%s pad has room for the rotor" % id, p.get_world_3d().direct_space_state.intersect_shape(room).is_empty())
	await look_for("[E] Fly Helicopter")
	ok("%s pad offers the key" % id, air.hud.offered() == "[E] Fly Helicopter" and air.hud.visible, air.hud.offered())
	ok("%s helicopter is off" % id, craft.parked() and craft.rpm == 0.0)


func _check_flight() -> void:
	var craft: Helicopter = air.helicopters["airfield"]
	await beside(craft)
	p.player.equip_weapon("m4")
	await ticks(3)
	var began := Engine.get_physics_frames()
	await tap(KEY_E)
	ok("E boards", craft.pilot == p.player and air.flown() == craft)
	ok("walking and shooting are off", p.player.match_controls_locked and not p.player.is_physics_processing() and p.player.weapon == "" and p.player.collision_layer == 0)
	ok("the chase camera has the view", p.get_viewport().get_camera_3d() == craft._camera)
	for i in 3:
		await get_tree().process_frame  # Several steps can pass between two pictures.
	ok("the flight panel is up and the prompt is gone", air.hud.piloting() and air.hud.offered() == "" and p._prompt.text == "" and not p._crosshair.visible, [air.hud.piloting(), air.hud.offered(), p._prompt.text, p._crosshair.visible])
	ok("the panel lists the keys", air.hud.hint() == "SPACE/CTRL Lift · WASD Fly · L Searchlight · G Rope · B Cargo · E Exit", air.hud.hint())
	var floor_y := craft.global_position.y
	key(KEY_SPACE, true)
	var took := 0
	while craft.altitude < 0.05 and took < 400:
		await get_tree().physics_frame
		took = Engine.get_physics_frames() - began
	ok("the rotor takes about 2.5 s to lift it", took > 120 and took < 200, "%.2f s, rpm %.2f" % [took / 60.0, craft.rpm])
	await ticks(180)
	key(KEY_SPACE, false)
	ok("rotor at full speed", craft.rpm > 0.99, craft.rpm)
	ok("it climbs", craft.global_position.y - floor_y > 10.0 and craft.altitude > 10.0, craft.altitude)
	await ticks(120)
	var high := craft.global_position.y
	await ticks(180)
	ok("hands off, it holds its height, level", absf(craft.global_position.y - high) < 0.4 and craft.global_basis.y.y > 0.999 and craft.velocity.length() < 0.3, [craft.global_position.y - high, craft.velocity])
	ok("up here nobody can step out", not craft.can_leave())
	await tap(KEY_E)
	ok("and E does not drop the pilot", craft.pilot == p.player)
	# Forward, over the runway and away.
	var nose := craft._nose()
	key(KEY_W, true)
	await ticks(60)
	ok("W puts the nose down", craft._pitch < -0.25, rad_to_deg(craft._pitch))
	await ticks(180)
	var ahead := craft.velocity.dot(nose)
	ok("and drives it forward", ahead > 12.0, "%.0f km/h" % (ahead * 3.6))
	ok("holding height as it goes", absf(craft.global_position.y - high) < 4.0, craft.global_position.y - high)
	var was := craft._yaw
	key(KEY_A, true)
	await ticks(75)
	ok("A turns left and banks into it", wrapf(craft._yaw - was, -PI, PI) > 0.3 and craft._roll > 0.12, [craft._yaw - was, craft._roll])
	key(KEY_A, false)
	was = craft._yaw
	key(KEY_D, true)
	await ticks(110)
	ok("D turns right and banks into it", wrapf(craft._yaw - was, -PI, PI) < -0.3 and craft._roll < -0.12, [craft._yaw - was, craft._roll])
	key(KEY_D, false)
	key(KEY_W, false)
	await hold(KEY_S, 150)
	await ticks(420)
	ok("released, it settles to a level hover", craft.velocity.length() < 1.5 and craft.global_basis.y.y > 0.995, craft.velocity)
	var right := craft._nose().cross(Vector3.UP)
	await hold(KEY_Z, 90)
	ok("Z slides right", craft.velocity.dot(right) > 1.0, craft.velocity.dot(right))
	await hold(KEY_Q, 180)
	ok("Q slides left", craft.velocity.dot(right) < -0.5, craft.velocity.dot(right))
	await tap(KEY_L)
	ok("L lights the searchlight", craft.searchlight_on and craft.model.searchlight.visible and air.hud.readings()[3][1] == "ON")
	var beam := -craft.model.searchlight.global_basis.z
	ok("which points ahead and down", beam.y < -0.2 and beam.dot(craft._nose()) > 0.7, beam)
	await tap(KEY_L)
	ok("and L puts it out", not craft.searchlight_on and not craft.model.searchlight.visible)
	await _land(craft)
	await tap(KEY_E)
	ok("E lets the pilot out", craft.pilot == null and not p.player.match_controls_locked and p.player.is_physics_processing() and p.player.weapon == "m4")
	await ticks(20)
	var side: Vector3 = craft.global_transform.affine_inverse() * p.player.global_position
	ok("standing on the ground beside the skids", p.player.is_on_floor() and absf(side.x) > 1.4 and side.length() < 4.0, side)
	ok("with their own camera back", p.get_viewport().get_camera_3d() == p.player.camera_rig.camera)
	await ticks(480)
	ok("the rotor winds down", craft.parked() and craft.rpm == 0.0, craft.rpm)


func _land(craft: Helicopter) -> void:
	key(KEY_CTRL, true)
	var fastest := 0.0
	var count := 0
	while not craft.grounded and count < 2400:
		count += 1
		fastest = maxf(fastest, 0.0) if craft.altitude > 0.6 else maxf(fastest, -craft.velocity.y)
		await get_tree().physics_frame
	await ticks(60)
	key(KEY_CTRL, false)
	ok("Ctrl brings it down softly", craft.grounded and fastest < 2.0, "%.2f m/s at the ground" % fastest)
	var found := gaps(craft)
	ok("and it stands on its skids", found.min() > -0.02 and found.min() < 0.02 and found.max() < 0.25, found)
	ok("quite still", craft.velocity.length() < 0.01, craft.velocity)


## Far enough for the floating origin to move under it, flat out.
func _check_shift() -> void:
	var craft: Helicopter = air.helicopters["airfield"]
	await beside(craft)
	await look_for("[E] Fly Helicopter")
	await tap(KEY_E)
	key(KEY_SPACE, true)
	await ticks(420)
	key(KEY_SPACE, false)
	var frame: Vector3 = p._frame
	var jump := 0.0
	var top := 0.0
	var last: Vector3 = p.zone.to_local(craft.global_position)
	var low := INF
	key(KEY_W, true)
	for i in 2700:
		# Over the mesas: climb when the ground comes up.
		if i % 10 == 0:
			key(KEY_SPACE, craft.altitude < 45.0)
		await get_tree().physics_frame
		var now: Vector3 = p.zone.to_local(craft.global_position)
		jump = maxf(jump, now.distance_to(last))
		last = now
		top = maxf(top, craft.velocity.length())
		low = minf(low, now.y - p.zone.height_at(now.x, now.z))
		if p._frame != frame and i > 1500:
			break
	key(KEY_W, false)
	key(KEY_SPACE, false)
	ok("it reaches flying speed", top > 45.0 and top < 66.0, "%.0f km/h" % (top * 3.6))
	ok("the origin moved under it without a jump", p._frame != frame and jump < 1.4, jump)
	ok("never through the ground", low > -0.05, low)
	ok("the pilot is still aboard", craft.pilot == p.player and p.player.global_position.distance_to(craft.global_position) < 3.0)
	craft.leave()
	put(Aircraft.home("airfield") + Vector3(6, 0.2, 0))
	craft.global_transform = Transform3D(Basis(Vector3.UP, 0.55), p.zone.to_global(Aircraft.home("airfield")))
	craft.rpm = 0.0
	craft.engine_on = false
	craft.settle()
	await ticks(5)
	ok("and it can be stood back on its pad", flat_on(craft), gaps(craft))


## Straight at the control tower and into a hangar.
func _check_walls() -> void:
	var craft: Helicopter = air.helicopters["airfield"]
	await beside(craft)
	craft.board(p.player)
	for target: Array in [[Vector3(8, 8, -58), Vector3(40, 8, -58)], [Vector3(-68, 6, -58), Vector3(-50, 25, -110)], [Vector3(62, 2, -62), Vector3(62, 9, -95)]]:
		var pad: Dictionary = p.zone.field.poi(&"airfield")
		var base := Vector3(pad["x"], pad["height"], pad["z"])
		var way: Vector3 = target[0] - target[1]
		craft.rpm = 1.0
		craft.global_position = p.zone.to_global(base + target[1])
		craft.velocity = way.normalized() * 20.0
		craft._yaw = atan2(-way.x, -way.z)
		craft.grounded = false
		craft.autopilot = [-0.5 if way.y < -5.0 else 0.0, 1.0, 0.0, 0.0]
		await ticks(240)
		var here_now: Vector3 = p.zone.to_local(craft.global_position)
		ok("a building stops it", here_now.is_finite() and here_now.y > pad["height"] - 0.1, here_now - base)
		craft.autopilot = [1.0, -1.0, 0.0, 0.0]
		await ticks(300)
		var free: Vector3 = p.zone.to_local(craft.global_position)
		ok("and it backs away again", free.distance_to(here_now) > 8.0, free.distance_to(here_now))
	craft.autopilot = []


## Hovering low, the pilot steps out and the helicopter lands itself. Going down in the air too.
func _check_bail_out() -> void:
	var craft: Helicopter = air.helicopters["airfield"]
	var home := Aircraft.home("airfield")
	await beside(craft)
	if craft.pilot == null:
		craft.board(p.player)
	craft.rpm = 1.0
	craft.grounded = false
	craft.global_position = p._open_ground(home) + Vector3.UP * 1.8
	craft.velocity = Vector3.ZERO
	await ticks(90)
	ok("low and slow is good enough to step out", craft.can_leave() and craft.altitude > 0.5, craft.altitude)
	await tap(KEY_E)
	await ticks(60)
	var feet: Vector3 = here()
	ok("the pilot is on the ground", craft.pilot == null and p.player.is_on_floor() and absf(feet.y - home.y) < 0.15, feet - home)
	await ticks(720)
	ok("the empty helicopter lands and shuts down", craft.parked() and flat_on(craft, 0.02), gaps(craft))
	craft.board(p.player)
	craft.rpm = 1.0
	craft.global_position += Vector3.UP * 12.0
	craft.grounded = false
	await ticks(5)
	# An online world can turn a player back. The helicopter has to go back with them.
	var back: Vector3 = p.player.global_position + Vector3(6, 0, 3)
	p._on_dedicated_event({"op": "correct", "p": WorldNet.pack_vec3(back + p._frame)})
	await ticks(3)
	ok("a server's correction moves pilot and helicopter together", p.player.global_position.distance_to(back) < 0.6 and craft.pilot == p.player, p.player.global_position - back)
	p.player.take_damage(500.0)
	await ticks(5)
	ok("a pilot who goes down is let go", craft.pilot == null and not p.player.match_controls_locked)
	await ticks(1200)
	ok("and comes back on foot", not p.player.dying and p.player.is_physics_processing() and p.player.collision_layer != 0)
	ok("while the helicopter comes down alone", craft.parked(), [craft.altitude, craft.rpm])


func _check_water() -> void:
	var craft: Helicopter = air.helicopters["airfield"]
	var sea := Vector3(450, 6, 5200)
	var at: Vector3 = p._open_ground(sea)
	p.player.global_position = at
	craft.global_position = at
	craft.board(p.player)
	craft.rpm = 1.0
	craft.grounded = false
	craft.autopilot = [-1.0, 0.0, 0.0, 0.0]
	await ticks(420)
	var spot: Vector3 = p.zone.to_local(craft.global_position)
	ok("the sea holds it up", p.zone.height_at(spot.x, spot.z) < -2.0 and absf(spot.y) < 0.05, spot)
	ok("but nobody gets out into it", not craft.can_leave())
	craft.autopilot = [1.0, 0.0, 0.0, 0.0]
	await ticks(180)
	ok("and it takes off from it", craft.altitude > 5.0, craft.altitude)
	craft.autopilot = []
	p.fast_travel("town_hub")
	await ticks(30)
	ok("fast travel is for the tunnels, not the air", air.flown() == craft, here())
