extends Node
## Two clients on a local 60 Hz world: seats, highway speed and roadkill.
## godot --headless --path godot res://tools/qa_highway_buggies_net.tscn -- --port=7788

const Highway := preload("res://scripts/vehicles/highway_buggies.gd")
const Sync := preload("res://scripts/vehicles/vehicle_sync.gd")
const Regions := preload("res://scripts/world_regions.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

var port := 7788
var fails := 0
var _a := Rider.new()
var _b := Rider.new()


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func _ready() -> void:
	Regions.live = true
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			port = int(arg.trim_prefix("--port="))
	_a.name = "Driver"
	_b.name = "Rider"
	if not _a.open(port) or not _b.open(port):
		push_error("could not connect")
		get_tree().quit(1)


func _process(_delta: float) -> void:
	_a.poll()
	_b.poll()
	if _a.failed or _b.failed:
		push_error("a client lost the world")
		get_tree().quit(1)
		return
	if _a.phase == 0 and _a.ready and _b.ready:
		_a.wait += _delta
		if _a.seats.size() < 3 and _a.wait < 2.0:
			return
		_a.phase = 1
		_b.phase = 1
		_check_hello()
	if _a.phase == 1:
		if _a.due():
			_a.walk_to(Highway.spot("crossroads"))
		if _b.due():
			_b.walk_to(Highway.spot("crossroads") + Vector2(1.5, 0))
		if _a.arrived() and _b.arrived():
			_a.phase = 2
	if _a.phase == 2:
		_a.sit_driver("crossroads")
		_a.phase = 3
		_a.wait = 0.0
	if _a.phase == 3:
		_a.wait += _delta
		if _a.wait > 0.4:
			_b.ask_seat("crossroads")
		if (_seated_together() and not _a.nearest_zombie().is_empty()) or _a.wait > 8.0:
			ok("driver and passenger share the seats", _seated_together(), str(_b.seats.get("crossroads", [])))
			ok("zombies wake beside the crossroads", not _a.nearest_zombie().is_empty(), _a.zombies.size())
			_a.phase = 4
			_a.wait = 0.0
			_a.corrections = 0
			_b.tune("crossroads", 4)
	if _a.phase == 4:
		_a.wait += _delta
		if _a.due():
			_a.drive_north(40.0)
		if _b.due():
			_b.follow_pose(_a.at)
		if _a.wait > 2.4:
			var mph := _a.speed * 2.23694
			ok("highway speed stays above 85 mph", mph >= 85.0, "%.1f mph" % mph)
			ok("the server does not rubber-band the driver", _a.corrections == 0, _a.corrections)
			ok("the passenger sees the buggy moving", _b.seen_speed("crossroads") > 30.0, _b.seen_speed("crossroads"))
			ok("a passenger's radio station reaches the driver", _a.stations.get("crossroads", -1) == 4, _a.stations)
			ok("both clients still show both seats", _seated_together(), str(_a.seats.get("crossroads", [])))
			_a.phase = 5
			_a.wait = 0.0
	if _a.phase == 5:
		_a.wait += _delta
		var prey := _a.nearest_zombie()
		if prey.is_empty() and _a.wait < 8.0:
			if _a.due():
				_a.chase(Vector3(0, _a.ground_y, 8))
			if _b.due():
				_b.follow_pose(_a.at)
			return
		if prey.is_empty():
			ok("a zombie is near the road", false)
			_finish()
			return
		var gap := Vector2(float(prey["at"].x) - _a.at.x, float(prey["at"].z) - _a.at.z).length()
		if gap > 4.5 and _a.wait < 12.0:
			if _a.due():
				_a.chase(prey["at"])
			if _b.due():
				_b.follow_pose(_a.at)
			return
		if gap > 4.5:
			ok("the buggy reaches the zombie", false, gap)
			_finish()
			return
		_a.strike(prey)
		_a.phase = 6
		_a.wait = 0.0
		_a.prey = int(prey["id"])
	if _a.phase == 6:
		_a.wait += _delta
		if _a.zombie_gone(_a.prey) and _b.zombie_gone(_a.prey):
			ok("highway roadkill kills the zombie for both clients", true, _a.prey)
			_finish()
			return
		if _a.wait > 3.0:
			ok("highway roadkill kills the zombie for both clients", false, _a.prey)
			_finish()
			return
	if _a.clock > 40.0:
		push_error("vehicle sync timed out")
		get_tree().quit(1)


func _check_hello() -> void:
	ok("welcome offers vehicles", _a.vehicles and _b.vehicles)
	for id in Highway.IDS:
		ok("server parked %s" % id, _a.seats.has(id) and _b.seats.has(id))
		if _a.places.has(id):
			var spot: Vector3 = _a.places[id]
			ok("%s is at its pull-off" % id, Vector2(spot.x, spot.z).distance_to(Highway.spot(id)) < 2.0, spot)
			ok("%s stands on the ground there" % id, absf(spot.y - Boot.PLANET_RADIUS - Places.height_at(spot.x, spot.z)) < 0.1, spot.y - Boot.PLANET_RADIUS)
	ok("both are told the same hour", _a.clock_at > 0.0 and absf((_a.clock_at - _a.tick_at / 60.0) - (_b.clock_at - _b.tick_at / 60.0)) < 0.03, [_a.clock_at, _b.clock_at])
	ok("the hour is in the welcome", _a.hours >= 0.0 and _a.hours < 24.0, _a.hours)


func _seated_together() -> bool:
	var seats: Array = _b.seats.get("crossroads", [0, 0])
	return seats.size() >= 2 and int(seats[0]) == _a.id and int(seats[1]) == _b.id and int(_a.seats.get("crossroads", [0, 0])[1]) == _b.id


func _finish() -> void:
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


class Rider:
	var name := ""
	var link := EnetLink.new()
	var id := 0
	var ready := false
	var failed := false
	var vehicles := false
	var stations := {}
	var phase := 0
	var wait := 0.0
	var clock := 0.0
	var at := Vector3.ZERO
	var goal := Vector2.ZERO
	var speed := 0.0
	var corrections := 0
	var seats: Dictionary = {}
	var places: Dictionary = {}
	var motion: Dictionary = {}
	var zombies: Dictionary = {}
	var dead: Dictionary = {}
	var prey := 0
	var ground_y := 18000.4
	var clock_at := 0.0
	var tick_at := 0.0
	var hours := -1.0
	var pose_gap := 0
	var next_send := 0
	var claim := 1
	var n := 0
	var asked := false
	var driving := false

	func open(port: int) -> bool:
		link.connected.connect(_joined)
		link.received.connect(_heard)
		link.disconnected.connect(func(_who): failed = not ready)
		return link.connect_to("127.0.0.1", port, "localhost", TLSOptions.client_unsafe()) == OK

	func poll() -> void:
		clock += 1.0 / 60.0
		link.poll()

	func due() -> bool:
		var now := Time.get_ticks_msec()
		if now < next_send:
			return false
		next_send = now + 125
		return true

	func _joined(_who: ENetPacketPeer) -> void:
		link.send({"op": "auth", "world": Net.SHARED_WORLD, "name": name, "ticket": "", "look": {}}, true)

	func _heard(_from: ENetPacketPeer, data: Dictionary, _reliable: bool) -> void:
		var op := String(data.get("op", ""))
		if op == "welcome":
			id = int(data.get("id", 0))
			vehicles = int(data.get("vehicles", 0)) == 1
			at = WorldNet.vec3(data.get("spawn", [0, 18000, 0]))
			ground_y = at.y
			hours = float(data.get("world_time_hours", -1.0))
			ready = true
			link.send({"op": "hello", "look": {}}, true)
			link.send({"op": "vehicle_hello"}, true)
		elif op == "vehicle":
			var vid := String(data.get("id", ""))
			var state: Dictionary = data.get("state", {})
			if typeof(state.get("o")) == TYPE_ARRAY:
				seats[vid] = state["o"]
			if state.has("s"):
				stations[vid] = int(state["s"])
			if typeof(state.get("p")) == TYPE_ARRAY:
				places[vid] = WorldNet.vec3(state["p"])
			if typeof(state.get("l")) == TYPE_ARRAY:
				motion[vid] = WorldNet.vec3(state["l"]).length()
		elif op == "correct":
			corrections += 1
			at = WorldNet.vec3(data.get("p", at))
		elif op == "snap":
			var ow = data.get("ow", {})
			if typeof(ow) != TYPE_DICTIONARY:
				return
			clock_at = float(ow.get("clock", 0.0))
			tick_at = float(data.get("tick", 0))
			zombies.clear()
			for row in ow.get("z", []):
				if typeof(row) == TYPE_ARRAY and row.size() >= 4:
					zombies[int(row[0])] = Vector3(float(row[1]), float(row[2]), float(row[3]))
			for row in ow.get("dead", []):
				if typeof(row) == TYPE_ARRAY and row.size() >= 1:
					dead[int(row[0])] = true
		elif op == "reject":
			failed = true

	func walk_to(spot: Vector2) -> void:
		goal = spot
		var target := Vector3(spot.x, at.y, spot.y)
		var step := target - at
		step.y = 0.0
		if step.length() > 3.2:
			step = step.normalized() * 3.2
		at += step
		_pose(0.0)

	func arrived() -> bool:
		return Vector2(at.x, at.z).distance_to(goal) < 2.5

	func sit_driver(vehicle: String) -> void:
		driving = true
		n += 1
		link.send({"op": "vehicle", "id": vehicle, "claim": claim, "n": n, "at": Time.get_ticks_msec(), "sure": true, "state": _state(vehicle, speed)}, true)

	func ask_seat(vehicle: String) -> void:
		if asked:
			return
		asked = true
		link.send({"op": "vehicle_ask", "id": vehicle, "do": "sit"}, true)

	func tune(vehicle: String, station: int) -> void:
		link.send({"op": "vehicle_ask", "id": vehicle, "do": "tune%d" % station}, true)

	func drive_north(mps: float) -> void:
		speed = mps
		at.z -= mps * 0.125
		at.x = move_toward(at.x, 0.0, 2.0)
		at.y = ground_y
		# About 8 Hz, so each step is past the walking clamp. A seated rider must still be accepted.
		_pose(mps)
		_send_drive(mps)

	func chase(spot: Vector3) -> void:
		var flat := Vector3(spot.x - at.x, 0.0, spot.z - at.z)
		if flat.length() > 0.4:
			at += flat.normalized() * minf(flat.length(), 20.0 * 0.125)
		speed = 20.0
		_pose(speed)
		_send_drive(speed)

	func _send_drive(mps: float) -> void:
		n += 1
		if n % 3 != 0:
			return
		link.send({"op": "vehicle", "id": "crossroads", "claim": claim, "n": n, "at": Time.get_ticks_msec(), "sure": false, "state": _state("crossroads", mps)}, false)

	func follow_pose(driver_at: Vector3) -> void:
		at = driver_at
		_pose(speed)

	func strike(prey: Dictionary) -> void:
		var spot: Vector3 = prey["at"]
		at = Vector3(spot.x, ground_y, spot.z)
		speed = 20.0
		_pose(speed)
		n += 1
		link.send({"op": "vehicle", "id": "crossroads", "claim": claim, "n": n, "at": Time.get_ticks_msec(), "sure": true, "state": _state_at("crossroads", at, 20.0)}, true)
		link.send({"op": "ow_road", "id": int(prey["id"]), "vehicle": "crossroads", "s": 20.0}, true)

	func nearest_zombie() -> Dictionary:
		var best := {}
		var gap := 80.0
		for zombie_id in zombies:
			var spot: Vector3 = zombies[zombie_id]
			var dist := Vector2(spot.x - at.x, spot.z - at.z).length()
			if dist < gap:
				gap = dist
				best = {"id": zombie_id, "at": spot}
		return best

	func zombie_gone(zombie_id: int) -> bool:
		return dead.has(zombie_id) or (not zombies.is_empty() and not zombies.has(zombie_id))

	func seen_speed(vehicle: String) -> float:
		return float(motion.get(vehicle, 0.0))

	func _pose(mps: float) -> void:
		link.send({"op": "pose", "p": WorldNet.pack_vec3(at), "q": [0, 0, 0, 1], "s": mps, "w": ""}, false)

	func _state(vehicle: String, mps: float) -> Dictionary:
		return _state_at(vehicle, at, mps)

	func _state_at(_vehicle: String, spot: Vector3, mps: float) -> Dictionary:
		return {
			"v": Sync.VERSION,
			"p": Sync.pack(spot, 0.001),
			"q": [0.0, 0.0, 0.0, 1.0],
			"l": [0.0, 0.0, -mps],
			"st": 0.0, "th": 1.0 if mps > 1.0 else 0.0, "g": "D", "r": 4000.0,
			"e": 3, "f": 80.0,
			"b": (1 << 4) | (1 << 7),
			"k": 0,
			"o": [id, 0],
		}
