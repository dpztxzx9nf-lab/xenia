extends Node3D
## The handling of the cars: what a driver can do with it.
##   godot --headless --fixed-fps 60 --path godot res://tools/qa_vehicle_feel.tscn -- --no-signin

const Buggy := preload("res://scripts/vehicles/drivable_buggy.gd")
const G := Boot.PLANET_RADIUS

var car: Buggy
var fails := 0


func ok(what: String, passed: bool, got: Variant = "") -> void:
	print(("ok    %s" if passed else "FAIL  %s") % what, "  ", got)
	fails += int(not passed)


func _ready() -> void:
	var floor_ := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6000, 10, 6000)
	shape.shape = box
	floor_.add_child(shape)
	floor_.position.y = G - 5.0
	add_child(floor_)

	await _reach("muscle_car", 15.0)
	for kind: String in ["muscle_car", "dune_buggy", "pickup_truck"]:
		await _bends(kind)
	await _drifts()
	await _dead_zone()
	await _scrapes()
	await _weather()
	print("QA vehicle feel: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(int(fails > 0))


## A wall that is met at an angle turns the car along itself. It does not hold the nose for good.
func _scrapes() -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(300, 3, 1)
	shape.shape = box
	wall.add_child(shape)
	add_child(wall)
	wall.global_position = Vector3(0, G + 1.5, -60)
	for kind: String in ["muscle_car", "dune_buggy", "pickup_truck"]:
		for lean: float in [20.0, 40.0]:
			await _reach(kind, 0.0)
			var way := Basis(Vector3.UP, -deg_to_rad(90.0 - lean))
			car.global_transform = Transform3D(way, Vector3(0, G + 0.05, -59.5) + way.z * 10.0)
			car.settle()
			car.velocity = -way.z * 6.0
			car.speed = 6.0
			car.autopilot = [0.8, 0.0, 0.0, false]
			await _steps(210)
			ok("%s scrapes along a wall it meets at %d degrees" % [kind, lean], car.velocity.x > 6.0, car.velocity.x)
	wall.queue_free()


## Rain and snow lengthen a stop and loosen the tail, and a calm driver still gets round and up a hill.
func _weather() -> void:
	for kind: String in ["muscle_car", "dune_buggy", "pickup_truck"]:
		var ran := {}
		for air: String in ["dry", "wet", "packed", "gravel"]:
			await _reach(kind, 0.0)
			car.is_paved = func(_at: Vector3) -> bool: return air != "gravel"
			car.tyre_ground = func(_at: Vector3, _steep: float, _hard: bool) -> String: return air if air in ["packed", "gravel"] else "asphalt"
			car.road_wet = func() -> float: return 1.0 if air == "wet" else 0.0
			car.autopilot = [1.0, 0.0, 0.0, false]
			for i in 1200:
				if car.speed > 25.0:
					break
				await get_tree().physics_frame
			var from := car.global_position
			car.autopilot = [0.0, 1.0, 0.0, false]
			for i in 900:
				if car.speed < 0.5:
					break
				await get_tree().physics_frame
			ran[air] = car.global_position.distance_to(from)
			car.autopilot = [1.0, 0.0, 0.0, false]
			for i in 1200:
				if car.speed > 25.0:
					break
				await get_tree().physics_frame
			var most := 0.0
			for i in 120:
				car.autopilot = [clampf(0.3 + (25.0 - car.speed) * 0.3, 0.0, 1.0), 0.0, 1.0, false]
				await get_tree().physics_frame
				most = maxf(most, absf(_tail()))
			ok("%s: full steering at speed doesn't spin it (%s)" % [kind, air], most < 25.0, most)
		ok("%s: rain and snow lengthen a stop" % kind, ran["dry"] < ran["wet"] and ran["wet"] < ran["packed"] and ran["packed"] < ran["dry"] * 3.0, ran)


func _reach(kind: String, pace: float) -> void:
	if car:
		car.queue_free()
		await get_tree().physics_frame
	car = Buggy.new()
	car.set_class(kind)
	car.flat_ground = true
	add_child(car)
	car.global_position = Vector3(0, G + 0.05, 0)
	car.settle()
	car.engine = car.Engine_.ON
	car.has_key = true
	car.autopilot = [0.0, 0.0, 0.0, false]
	await _steps(20)
	car.autopilot = [1.0, 0.0, 0.0, false]
	for i in 1500:
		if car.speed >= pace:
			return
		await get_tree().physics_frame


func _steps(many: int) -> void:
	for i in many:
		await get_tree().physics_frame


## How far the tail is out, in degrees.
func _tail() -> float:
	return rad_to_deg(atan2(car.slip, maxf(car.speed, 0.1)))


## A stick resting inside the dead zone the player chose doesn't steer.
func _dead_zone() -> void:
	var view := preload("res://scripts/vehicles/vehicle_camera.gd")
	ok("inside the dead zone the stick does nothing", view.shaped(0.25, 0.3, 1.0) == 0.0 and view.shaped(0.31, 0.3, 1.0) < 0.05)
	var seat: Node = view.new()
	Input.action_press("move_right", 0.25)
	var pedals: Array = seat.read_pedals()
	ok("nor does it get through as if it were a key", pedals[2] == 0.0, pedals[2])
	Input.action_press("move_right", 1.0)
	pedals = seat.read_pedals()
	ok("a key still steers", pedals[2] == 1.0, pedals[2])
	Input.action_release("move_right")
	seat.free()


func _bends(kind: String) -> void:
	await _reach(kind, 34.0)
	var most := 0.0
	for i in 150:
		car.autopilot = [clampf(0.4 + (34.0 - car.speed) * 0.3, 0.0, 1.0), 0.0, 1.0, false]
		await get_tree().physics_frame
		most = maxf(most, absf(_tail()))
	ok("%s: all the steering at speed doesn't throw it off the road" % kind, most < 15.0, most)
	ok("%s: and it does turn" % kind, car.speed * car.yaw_rate > 9.0, car.speed * car.yaw_rate)
	var loads: Array = car.body.load
	ok("%s: the weight goes to the outside" % kind, absf(loads[0] + loads[2] - loads[1] - loads[3]) > 1500.0, loads)


## A slide is held where the driver wants it, with the steering and the throttle alone.
func _drifts() -> void:
	for goal: float in [20.0, 35.0]:
		await _reach("muscle_car", 22.0)
		car.autopilot = [0.6, 0.0, 1.0, true]
		await _steps(28)
		var last := _tail()
		var sum := 0.0
		for i in 240:
			var now := _tail()
			var off := -goal - now
			var turning := (now - last) * 60.0
			last = now
			car.autopilot = [clampf(0.65 + (goal - absf(now)) * 0.02, 0.2, 1.0), 0.0, clampf(turning * 0.02 - off * 0.05, -1.0, 1.0), false]
			await get_tree().physics_frame
			if i >= 120:
				sum += absf(now)
		ok("a slide is held at %d degrees" % goal, absf(sum / 120.0 - goal) < 9.0 and car.speed > 8.0, [sum / 120.0, car.speed])
	await _reach("muscle_car", 22.0)
	car.autopilot = [0.6, 0.0, 1.0, true]
	await _steps(28)
	ok("the handbrake brings the tail out", absf(_tail()) > 12.0, _tail())
	car.autopilot = [0.0, 0.0, 0.0, false]
	await _steps(150)
	ok("letting go of everything settles it", absf(_tail()) < 5.0, _tail())
	await _reach("muscle_car", 12.0)
	car.autopilot = [1.0, 0.0, 1.0, false]
	var most := 0.0
	for i in 150:
		await get_tree().physics_frame
		most = maxf(most, absf(_tail()))
	ok("too much throttle in a tight bend spins it", most > 45.0, most)
