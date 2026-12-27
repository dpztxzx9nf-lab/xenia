extends Node3D
## Speed-sensitive steering, brake and handbrake recovery, and lamp state.
##   godot --headless --path godot res://tools/qa_vehicle_handling.tscn -- --no-signin

const Buggy := preload("res://scripts/vehicles/drivable_buggy.gd")
const Condition := preload("res://scripts/vehicles/vehicle_condition.gd")
const GROUND := Boot.PLANET_RADIUS
const BRAKE_RED := Color("FF2A2A")
const TAIL_NIGHT := Color("C01038")

var fails := 0
var car: Buggy
var rider: CharacterBody3D
var rig: Node3D


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func _ready() -> void:
	Engine.max_fps = 0
	WorldStimuli.reset()
	_block(Vector3(0, GROUND - 5, 0), Vector3(800, 10, 4000))
	rider = load("res://scenes/player.tscn").instantiate()
	rider.flat_ground = true
	add_child(rider)
	rig = Node3D.new()
	rig.set_script(load("res://scripts/orbit_camera.gd"))
	var lens := Camera3D.new()
	lens.name = "Camera3D"
	lens.current = true
	rig.add_child(lens)
	rig.target = rider
	rider.camera_rig = rig
	add_child(rig)
	rider.global_position = Vector3(-1.4, GROUND + 0.05, 0.2)
	car = Buggy.new()
	car.flat_ground = true
	car.local_player = rider
	add_child(car)
	car.global_position = Vector3(0, GROUND + 0.05, 0)
	car.settle()
	await ticks(16)
	_check_steer_curve()
	await _check_steer_live()
	await _check_brake_and_handbrake()
	await _check_lamps()
	await _check_stimuli()
	_check_fuel_and_damage()
	print("DONE fails=", fails)
	for child in get_children():
		child.queue_free()
	await ticks(2)
	get_tree().quit(mini(fails, 1))


func _check_steer_curve() -> void:
	car.speed = 0.0
	var slow := car.steer_follow_rate()
	car.speed = float(car.profile["top_speed"]) * 0.92
	var fast := car.steer_follow_rate()
	ok("steering follows faster at walking pace than flat out", slow > fast + 1.5, [slow, fast])
	car.speed = 0.0
	for kind: String in ["pickup_truck", "muscle_car", "dirt_bike"]:
		var other := Buggy.new()
		other.set_class(kind)
		other.speed = 0.0
		var low := other.steer_follow_rate()
		other.speed = float(other.profile["top_speed"]) * 0.92
		var high := other.steer_follow_rate()
		ok("%s steering is calmer at speed" % kind, low > high + 1.0, [low, high])
		other.free()


func _check_steer_live() -> void:
	car.engine = car.Engine_.ON
	car.autopilot = [1.0, 0.0, 0.0, false]
	await ticks(18)
	car.steer = 0.0
	car.autopilot = [0.4, 0.0, 1.0, false]
	await ticks(8)
	var slow_lock := absf(car.steer)
	car.autopilot = [1.0, 0.0, 0.0, false]
	while car.speed < float(car.profile["top_speed"]) * 0.72:
		await get_tree().physics_frame
	car.steer = 0.0
	car.autopilot = [0.55, 0.0, 1.0, false]
	await ticks(8)
	var fast_lock := absf(car.steer)
	ok("the same steer input turns in more slowly at speed", slow_lock > fast_lock + 0.04, [slow_lock, fast_lock])
	car.autopilot = [0.0, 1.0, 0.0, false]
	await ticks(50)
	car.autopilot = []


func _check_brake_and_handbrake() -> void:
	await _park()
	car.engine = car.Engine_.ON
	car.autopilot = [1.0, 0.0, 0.0, false]
	while car.speed < 22.0:
		await get_tree().physics_frame
	var from := car.speed
	car.autopilot = [0.0, 1.0, 0.0, false]
	await ticks(8)
	ok("braking lights the tail", car.model._tail.albedo_color.is_equal_approx(WorldGrade.hot(BRAKE_RED)))
	ok("and the road glow comes on", car.model._brake_glow.visible and car.model._brake_glow.light_energy > 0.4, car.model._brake_glow.light_energy)
	await ticks(70)
	ok("brakes pull the speed down without a spin", car.speed < from * 0.45 and car.global_basis.y.dot(Vector3.UP) > 0.97, [from, car.speed])
	car.autopilot = [0.0, 1.0, 0.0, false]
	await ticks(40)
	ok("holding the brake then shows reverse lamps", car.gear == "R" or car.speed < 0.4, [car.gear, car.speed])
	if car.gear == "R":
		ok("reverse keeps the brake lamps bright", car.model._tail.albedo_color.is_equal_approx(WorldGrade.hot(BRAKE_RED)))

	await _park()
	car.engine = car.Engine_.ON
	car.autopilot = [1.0, 0.0, 0.0, false]
	while car.speed < 20.0:
		await get_tree().physics_frame
	car.autopilot = [0.8, 0.0, 1.0, true]
	var widest := 0.0
	for i in 50:
		await get_tree().physics_frame
		widest = maxf(widest, absf(atan2(car.slip, maxf(car.speed, 1.0))))
	ok("the handbrake lets the tail go", widest > 0.12, rad_to_deg(widest))
	car.autopilot = [0.7, 0.0, 0.0, false]
	await ticks(90)
	ok("and the car catches itself again", absf(car.slip) < 1.2 and car.speed > 6.0 and car.global_basis.y.dot(Vector3.UP) > 0.96, [car.slip, car.speed])
	car.autopilot = []


func _check_lamps() -> void:
	await _park()
	WorldStimuli.darkness = 0.0
	car.is_dark = Callable()
	ok("by day the night check stays off", not car.after_dark())
	WorldStimuli.darkness = 1.0
	ok("without a map hour, world darkness still counts as night", car.after_dark())
	car.is_dark = func() -> bool: return false
	ok("a map can still say it is day", not car.after_dark())
	car.is_dark = func() -> bool: return true
	ok("or that it is night", car.after_dark())

	ok("a driver can sit down", car.enter_seat(rider, 0))
	await ticks(8)
	ok("headlights come on after dark", car.lights_on)
	var beams := car.model.find_children("*", "SpotLight3D", true, false)
	ok("the beams themselves are lit", beams.size() >= 1 and beams.all(func(lamp: Node) -> bool: return lamp.visible), beams.size())
	ok("and the tail lamps run with them", car.model._tail.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED)
	car.set_lights(false)
	await ticks(4)
	ok("the driver can still turn the beams off", not car.lights_on and beams.all(func(lamp: Node) -> bool: return not lamp.visible))
	ok("night tails stay on while occupied", car.model._tail.albedo_color.is_equal_approx(WorldGrade.hot(TAIL_NIGHT)) or car.model._tail.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED, car.model._tail.albedo_color)
	car.cycle_lights(rider)
	await ticks(3)
	ok("L turns the beams back on", car.lights_on)
	car.autopilot = [0.0, 1.0, 0.0, false]
	await ticks(6)
	ok("braking still brightens the tail", car.model._tail.albedo_color.is_equal_approx(WorldGrade.hot(BRAKE_RED)))
	car.autopilot = []
	car.exit_vehicle(rider)
	await ticks(4)
	WorldStimuli.darkness = 0.0
	car.is_dark = Callable()


func _check_stimuli() -> void:
	await _park()
	WorldStimuli.reset()
	ok("a driver sits for the noise check", car.enter_seat(rider, 0) or car.occupant(0) == rider)
	car.engine = car.Engine_.ON
	car.set_lights(true)
	car.autopilot = [0.0, 0.0, 0.0, false]
	await ticks(40)
	ok("idling draws nobody", WorldStimuli.strongest(car.global_position) == null)
	car.autopilot = [1.0, 0.0, 0.0, false]
	await ticks(80)
	var engine := WorldStimuli.strongest(car.global_position)
	ok("driving reports engine noise", engine != null and engine.kind == WorldStimuli.Kind.ENGINE, engine.kind if engine else "none")
	var lamps: Node = car.get_node("VehicleHeadlights")
	ok("occupied headlights report a beam", WorldStimuli.has_beam(lamps.get_instance_id()))
	car.autopilot = []
	car.exit_vehicle(rider)
	await ticks(6)
	ok("an empty car's beam draws nobody", not WorldStimuli.has_beam(lamps.get_instance_id()))
	WorldStimuli.reset()


func _check_fuel_and_damage() -> void:
	car.fuel = 100.0
	car.health = 100.0
	ok("a full tank is not low", not car.is_fuel_low() and car.status_label() == "")
	car.fuel = 12.0
	ok("low fuel is named on the dash", car.is_fuel_low() and car.status_label() == "LOW FUEL", car.status_label())
	ok("fuel still burns with the work asked of it", Condition.burn(car.profile, 1.0) > Condition.burn(car.profile, 0.0))
	car.fuel = 100.0
	car.health = 36.0
	ok("a hurt engine is named", car.status_label() == "ENGINE DAMAGED", car.status_label())
	car.health = 18.0
	ok("a failing engine is named first", car.status_label() == "ENGINE FAILING", car.status_label())
	car.health = 100.0


func _park() -> void:
	car.autopilot = []
	car.velocity = Vector3.ZERO
	car.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, GROUND + 0.05, 0))
	car.settle()
	car.speed = 0.0
	car.steer = 0.0
	await ticks(10)


func _block(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.global_position = at
