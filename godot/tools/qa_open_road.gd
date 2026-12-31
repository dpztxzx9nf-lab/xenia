extends Node
## Drives the real roads of the open world and says how the car copes: the ground its tyres feel,
## bumps, wheels in the air, and whether it stays on the road.
##   godot --headless --fixed-fps 60 --path godot res://tools/qa_open_road.tscn -- --no-signin [--year=3.4] [--only=coast_highway] [--class=muscle_car]

const Highway := preload("res://scripts/vehicles/highway_buggies.gd")
const RUN := 900.0  # Metres of each road.
const CARS := {"muscle_car": "crossroads", "pickup_truck": "town_hub", "dune_buggy": "desert_gas", "dirt_bike": "desert_motel"}

const USUAL: Array[String] = ["camp_road", "millbrook_road"]  # Of all of them, without --only.

var p: Node3D
var fails := 0


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func _arg(name_: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % name_):
			return arg.get_slice("=", 1)
	return ""


func _ready() -> void:
	Engine.max_fps = 0
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for i in 45:
		await get_tree().physics_frame
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 999.0
	_joints()
	_ask_time()
	var driven := 0
	for road: Dictionary in p.zone.field.roads.lines:
		if _arg("only") == "" and not String(road["id"]) in USUAL:
			continue
		if _arg("only") != "" and _arg("only") != String(road["id"]):
			continue
		for kind: String in CARS:
			if _arg("class") == "" or _arg("class") == kind:
				await _drive(road, kind)
				driven += 1
	ok("something was driven", driven > 0, driven)
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


## A road that ends on another lies in its slope there, or its edge would stick out as a ridge.
func _joints() -> void:
	var field: WorldField = p.zone.field
	var roads := field.roads
	var worst := 0.0
	var where := ""
	for road: Dictionary in roads.lines:
		for ending in [false, true]:
			var joint: Dictionary = field.junctions.get(road["to" if ending else "from"], {})
			if joint.is_empty():
				continue
			var on: int = joint["point"]
			var i: int = road["first"] + (int(road["count"]) - 1 if ending else 0)
			for off: float in [-1.0, 0.0, 1.0]:
				var out := roads.side(i) * roads.half[i] * off
				var best := INF
				var level := 0.0
				for m in range(on - 2, on + 2):
					var gap := roads._gap(m, roads.px[i] + out.x, roads.pz[i] + out.z)
					if gap < best:
						best = gap
						level = lerpf(roads.py[m], roads.py[m + 1], roads._part(m, roads.px[i] + out.x, roads.pz[i] + out.z))
				var ridge := absf(roads.py[i] + roads.tilt[i] * roads.half[i] * off - level)
				if ridge > worst:
					worst = ridge
					where = road["id"]
	ok("no road sticks out of the one it joins", worst < 0.03, "%.3f m at %s" % [worst, where])


func _ask_time() -> void:
	var from := Time.get_ticks_usec()
	for i in 500:
		p.zone.tyre_ground(p.zone.to_global(Vector3(420 + i, 30, -330)), 0.0, false)
	print("one tyre asks for %.0f us" % ((Time.get_ticks_usec() - from) / 500.0))


func _drive(road: Dictionary, kind: String) -> void:
	var roads: WorldRoadSplines = p.zone.field.roads
	var first: int = road["first"]
	var many: int = road["count"]
	var at := first + int(_arg("from")) if _arg("from") != "" else first + clampi(many / 3, 12, 80)
	# Each stops short of where the one before it was left.
	var last := mini(first + many - 14, at + int(RUN / roads.STEP)) - CARS.keys().find(kind) * 6
	var car: Node3D = p.buggies[CARS[kind]]
	var from := roads.point(at)
	car.process_mode = Node.PROCESS_MODE_INHERIT
	p._open_ground(from)
	var ahead := roads.point(at + 1) - from
	car.global_transform = Transform3D(p.zone.global_basis.orthonormalized() * Basis(Vector3.UP, atan2(-ahead.x, -ahead.z)), p.zone.to_global(from + Vector3.UP * 0.1))
	car.velocity = Vector3.ZERO
	car.settle()
	p.player.global_position = car.global_position + car.global_basis.x * -1.6 + Vector3.UP * 0.2
	for i in 6:
		await get_tree().physics_frame
	car.enter_seat(p.player, 0)
	car.engine = car.Engine_.ON
	car.fuel = car.fuel_max
	car.health = car.health_max
	car.handbrake = false
	var felt := {}
	var flips := 0
	var before := ""
	var air := 0
	var jolts: Array = []
	var off := 0.0
	var ticks := 0
	var fast := 0.0
	var crashes := [0]
	var heard := func(_s: float) -> void: crashes[0] += 1
	car.crashed.connect(heard)
	var climb := 0.0
	var stuck := 0
	var spun := 0
	var grip: float = car.profile["grip"]["asphalt" if road["kind"] == 0 else "dirt"]
	var began := at
	while at < last and ticks < 60 * 90:
		var spot: Vector3 = p.zone.to_local(car.global_position)
		while at < last and Vector2(spot.x - roads.px[at + 1], spot.z - roads.pz[at + 1]).length() < Vector2(spot.x - roads.px[at], spot.z - roads.pz[at]).length():
			at += 1
		var look := mini(last + 10, at + 1 + int(car.speed * 0.5 / roads.STEP))
		var to: Vector3 = car.to_local(p.zone.to_global(roads.point(look)))
		var turn := atan2(to.x, -to.z)
		# As fast as the bends ahead allow with some grip to spare.
		var limit := 60.0
		for j in range(at, mini(last + 8, at + 14)):
			var a := roads.point(j + 1) - roads.point(j)
			var b := roads.point(j + 2) - roads.point(j + 1)
			var bend := absf(Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z))) / roads.STEP
			var here := sqrt(grip * 9.8 * 0.6 / maxf(bend, 0.0005))
			limit = minf(limit, sqrt(here * here + 2.0 * grip * 5.0 * (j - at) * roads.STEP))
		var gas := clampf((limit - car.speed) * 0.4, 0.0, 1.0)
		car.autopilot = [gas, clampf((car.speed - limit - 1.0) * 0.3, 0.0, 1.0), clampf(turn * 2.4, -1.0, 1.0), false]
		await get_tree().physics_frame
		ticks += 1
		var now: String = car.body.surface
		felt[now] = int(felt.get(now, 0)) + 1
		flips += int(before != "" and now != before)
		before = now
		air += int(car.wheels_down < car.body.count)
		var rise: float = car.velocity.dot(car.up_way())
		if absf(rise - climb) * 60.0 > 14.0 and ticks > 60:
			jolts.append([at - first, snappedf((rise - climb) * 60.0, 1.0)])
		climb = rise
		off = maxf(off, roads.gap_at(spot.x, spot.z))
		fast = maxf(fast, car.speed)
		stuck = stuck + 1 if car.speed < 1.0 and ticks > 120 else 0
		spun += int(absf(car.slip) > car.speed and car.speed > 3.0)
		if stuck > 180:
			break
	car.crashed.disconnect(heard)
	var metres := (at - began) * roads.STEP
	var shares := {}
	for key: String in felt:
		shares[key] = snappedf(float(felt[key]) / ticks, 0.01)
	ok("%s on %s" % [kind, road["id"]], at >= last and crashes[0] == 0 and off < 2.0, "%dm/%d at %d mph (max %d) feels=%s flips=%d wheels off ground=%d%% crashes=%d off by %.1f spun=%d jolts=%d %s at=%d" % [
		metres, (last - began) * roads.STEP, metres / maxf(ticks / 60.0, 0.1) * 2.237, fast * 2.237, shares, flips, air * 100 / maxi(ticks, 1), crashes[0], off, spun, jolts.size(), jolts.slice(0, 6), at - first])
	car.autopilot = []
	car.exit_vehicle(p.player)
	car.velocity = Vector3.ZERO
	# Out of the way of the next one.
	car.global_position += car.up_way() * 400.0
	car.process_mode = Node.PROCESS_MODE_DISABLED
