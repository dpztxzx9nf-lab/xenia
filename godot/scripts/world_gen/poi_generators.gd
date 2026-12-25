extends Node3D
## Persistent POI power generators and the outposts they light.
##
## Four key places start dark. A survivor walks up, starts the diesel set, and the
## floodlights and field bench come on for everyone. Fuel burns down unless someone
## refuels. The dedicated server, a keeper on the relay, and a lone game all keep
## the same packed state.

const Places := preload("res://scripts/world_gen/live_places.gd")
const MeshKit := preload("res://scripts/world_gen/poi_generator_mesh.gd")
const Hud := preload("res://scripts/world_gen/poi_generator_hud.gd")

const FUEL_FULL := 300.0
const FUEL_LOW := 50.0
const REACH := 3.4
const BENCH_REACH := 3.4
const RESUPPLY_COOLDOWN := 45.0
const LIGHT_SIGHT := 90.0

## [pad, generator x, z, bench dx, dz, flood A dx, dz, flood B dx, dz, yaw]
const SITES: Array[Array] = [
	[&"main_street", -33.0, -12.0, 3.2, 0.4, -2.4, -3.6, 2.6, 3.4, 90.0],
	[&"airfield", -48.0, -96.0, 3.4, 0.2, -3.2, -4.0, 3.4, 4.2, 0.0],
	[&"desert_rose_motel", 6.0, -10.0, 3.2, 0.6, -3.0, -3.4, 3.2, 3.6, 180.0],
	[&"kelp_bay_port", 8.0, 278.0, 3.3, 0.4, -3.4, -3.2, 3.2, 3.8, 90.0],
]

## Seconds a full tank lasts. A check can shorten this.
var fuel_full := FUEL_FULL
var zone: Node3D
var player: Node3D
var hud
var rows: Array[Dictionary] = []
var views: Array[Node3D] = []
var resupply_wait := 0.0
var supply_ready_at: Dictionary = {}  # survivor id -> msec when they may resupply again

var _shown := false
var _hum: AudioStream
var _crank: AudioStream
var _clock := 0.0
var _was_on: Array[bool] = []
var _heard: Array[bool] = []


func setup(live_zone: Node3D, who: Node3D, with_view := true) -> void:
	name = "PoiGenerators"
	zone = live_zone
	player = who
	_shown = with_view
	_fill_sites()
	if _shown:
		_hum = _tone(0.55, 46.0, 0.18, true)
		_crank = _tone(0.42, 28.0, 0.55, false)


func boot_rules() -> void:
	name = "PoiGenerators"
	_shown = false
	_fill_sites()


func _ready() -> void:
	if rows.is_empty():
		_fill_sites()
	if not _shown or zone == null:
		return
	hud = Hud.new()
	add_child(hud)
	for i in rows.size():
		views.append(_raise(i))
	_paint_all()


func _fill_sites() -> void:
	if not rows.is_empty():
		return
	for i in SITES.size():
		var site: Array = SITES[i]
		var at := Places.stand([site[0], site[1], site[2]])
		var bench := Places.stand([site[0], site[1] + site[3], site[2] + site[4]])
		rows.append({
			"id": site[0],
			"name": Places.place_name(site[0]),
			"at": at,
			"bench": bench,
			"yaw": float(site[9]),
			"on": false,
			"fuel": 0.0,
		})
		_was_on.append(false)
		_heard.append(false)


func site_count() -> int:
	return SITES.size()


func index_of(id: StringName) -> int:
	for i in rows.size():
		if rows[i]["id"] == id:
			return i
	return -1


func powered(i: int) -> bool:
	return i >= 0 and i < rows.size() and bool(rows[i]["on"])


func fuel_of(i: int) -> float:
	return float(rows[i]["fuel"]) if i >= 0 and i < rows.size() else 0.0


func generator_at(i: int) -> Vector3:
	return rows[i]["at"] if i >= 0 and i < rows.size() else Vector3.ZERO


func bench_at(i: int) -> Vector3:
	return rows[i]["bench"] if i >= 0 and i < rows.size() else Vector3.ZERO


func flood_lit(i: int) -> bool:
	if not powered(i) or i >= views.size():
		return false
	var tower := views[i].get_node_or_null(^"FloodA") as Node3D
	if tower == null:
		return false
	var lamp := tower.get_node_or_null(^"Lamp") as MeshInstance3D
	return lamp != null and lamp.material_override != null and (lamp.material_override as StandardMaterial3D).emission_enabled


func tick_fuel(delta: float) -> Array[int]:
	var died: Array[int] = []
	for i in rows.size():
		if not rows[i]["on"]:
			continue
		rows[i]["fuel"] = maxf(0.0, float(rows[i]["fuel"]) - delta)
		if float(rows[i]["fuel"]) <= 0.0:
			rows[i]["on"] = false
			rows[i]["fuel"] = 0.0
			died.append(i)
	return died


func start(i: int, spot: Vector3, reach := REACH) -> bool:
	if i < 0 or i >= rows.size() or rows[i]["on"]:
		return false
	if not _near(spot, rows[i]["at"], reach):
		return false
	rows[i]["on"] = true
	rows[i]["fuel"] = fuel_full
	return true


func refuel(i: int, spot: Vector3, reach := REACH) -> bool:
	if i < 0 or i >= rows.size() or not rows[i]["on"]:
		return false
	if float(rows[i]["fuel"]) > FUEL_LOW:
		return false
	if not _near(spot, rows[i]["at"], reach):
		return false
	rows[i]["fuel"] = fuel_full
	return true


func can_resupply(i: int, spot: Vector3, wait: float, reach := BENCH_REACH) -> bool:
	if i < 0 or i >= rows.size() or not rows[i]["on"] or wait > 0.0:
		return false
	return _near(spot, rows[i]["bench"], reach)


func near_gen(spot: Vector3, reach := REACH) -> int:
	var best := -1
	var gap := reach
	for i in rows.size():
		var d := _flat(spot, rows[i]["at"])
		if d <= gap and absf(spot.y - rows[i]["at"].y) < 3.2:
			gap = d
			best = i
	return best


func near_bench(spot: Vector3, reach := BENCH_REACH) -> int:
	var best := -1
	var gap := reach
	for i in rows.size():
		var d := _flat(spot, rows[i]["bench"])
		if d <= gap and absf(spot.y - rows[i]["bench"].y) < 3.2:
			gap = d
			best = i
	return best


## What the prompt should say, and which action E would take.
func offer(spot: Vector3, key: String) -> Dictionary:
	var gen := near_gen(spot)
	if gen >= 0:
		if not rows[gen]["on"]:
			return {"text": "%s  Start POI Generator" % key, "act": "start", "i": gen}
		if float(rows[gen]["fuel"]) <= FUEL_LOW:
			return {"text": "%s  Refuel Generator" % key, "act": "refuel", "i": gen}
	var bench := near_bench(spot)
	if bench >= 0 and rows[bench]["on"]:
		if resupply_wait > 0.0:
			return {"text": "RESUPPLY READY IN %d" % ceili(resupply_wait), "act": "", "i": bench}
		return {"text": "%s  Resupply Ammo & Meds" % key, "act": "resupply", "i": bench}
	return {}


func apply(act: String, i: int, spot: Vector3) -> bool:
	match act:
		"start":
			return start(i, spot)
		"refuel":
			return refuel(i, spot)
		"resupply":
			if not can_resupply(i, spot, resupply_wait):
				return false
			resupply_wait = RESUPPLY_COOLDOWN
			return true
	return false


func pack() -> Array:
	var packed: Array = []
	for row in rows:
		packed.append([1 if row["on"] else 0, snappedf(float(row["fuel"]), 0.1)])
	return packed


static func unpack(payload: Variant) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if typeof(payload) != TYPE_ARRAY:
		return found
	for i in mini(payload.size(), SITES.size()):
		var row: Variant = payload[i]
		if typeof(row) != TYPE_ARRAY or row.size() < 2:
			continue
		if typeof(row[0]) not in [TYPE_INT, TYPE_FLOAT] or typeof(row[1]) not in [TYPE_INT, TYPE_FLOAT]:
			continue
		if not is_finite(float(row[1])):
			continue
		found.append({"on": int(row[0]) == 1, "fuel": maxf(0.0, float(row[1]))})
	return found


func follow(payload: Variant) -> void:
	var next := unpack(payload)
	for i in mini(rows.size(), next.size()):
		rows[i]["on"] = next[i]["on"]
		rows[i]["fuel"] = next[i]["fuel"]
		if not rows[i]["on"]:
			rows[i]["fuel"] = 0.0
		# Snapshots keep the look in step. Toasts come from the live event, not from a late join.
		_was_on[i] = rows[i]["on"]
		_heard[i] = rows[i]["on"]


func toast(i: int, on: bool) -> void:
	if i < 0 or i >= rows.size():
		return
	if on:
		_heard[i] = false
	if hud == null:
		return
	var title := String(rows[i]["name"])
	if on:
		hud.announce("%s Power Restored!" % title, "Floodlights and the field bench are live", "on")
	else:
		hud.announce("%s Power Lost" % title, "The generator ran dry", "off")


func present(delta: float) -> void:
	resupply_wait = maxf(0.0, resupply_wait - delta)
	_clock += delta
	if not _shown or zone == null:
		_remember()
		return
	var night := 0.0
	if zone.get("atmosphere"):
		night = WorldAtmosphere.light_trigger_at(zone.atmosphere.time_of_day)
	var here := player.global_position if player else Vector3.ZERO
	for i in rows.size():
		if i >= views.size():
			break
		var view := views[i]
		var stands: Vector3 = zone.to_global(rows[i]["at"])
		# Setting it again would move everything that hangs from it.
		if view.global_position.distance_squared_to(stands) > 0.0001:
			view.global_position = stands
		var on: bool = rows[i]["on"]
		if on and not _heard[i]:
			_crank_at(view.global_position)
		_heard[i] = on
		_was_on[i] = on
		var body := view.get_node(^"Generator") as Node3D
		MeshKit.set_beacon(body, on)
		MeshKit.set_fuel(body, float(rows[i]["fuel"]) / maxf(fuel_full, 0.01) if on else 0.0)
		MeshKit.set_exhaust(body, on, _clock)
		var near := view.global_position.distance_to(here) < LIGHT_SIGHT
		MeshKit.set_flood(view.get_node(^"FloodA"), on, night, near)
		MeshKit.set_flood(view.get_node(^"FloodB"), on, night, near)
		MeshKit.set_bench(view.get_node(^"Bench"), on)
		_hum_at(view, on, near)
	_remember()


func shift_world(_by: Vector3) -> void:
	if zone == null:
		return
	for i in views.size():
		views[i].global_position = zone.to_global(rows[i]["at"])


func grounded(i: int) -> bool:
	if i < 0 or i >= rows.size():
		return false
	var at: Vector3 = rows[i]["at"]
	return absf(at.y - Places.height_at(at.x, at.z)) < 0.08


func _raise(i: int) -> Node3D:
	var site: Array = SITES[i]
	var root := Node3D.new()
	root.name = "PoiHub%d" % i
	add_child(root)
	root.global_position = zone.to_global(rows[i]["at"])
	var gen := MeshKit.generator()
	gen.rotation.y = deg_to_rad(float(site[9]))
	root.add_child(gen)
	var bench := MeshKit.bench()
	bench.position = rows[i]["bench"] - rows[i]["at"]
	root.add_child(bench)
	var flood_a := MeshKit.flood_tower()
	flood_a.name = "FloodA"
	var flood_a_at := Places.stand([site[0], site[1] + site[5], site[2] + site[6]])
	flood_a.position = flood_a_at - rows[i]["at"]
	root.add_child(flood_a)
	var flood_b := MeshKit.flood_tower()
	flood_b.name = "FloodB"
	var flood_b_at := Places.stand([site[0], site[1] + site[7], site[2] + site[8]])
	flood_b.position = flood_b_at - rows[i]["at"]
	root.add_child(flood_b)
	var hum := AudioStreamPlayer3D.new()
	hum.name = "Hum"
	hum.stream = _hum
	hum.max_distance = 36.0
	hum.unit_size = 8.0
	hum.volume_db = -18.0
	hum.bus = &"Effects" if AudioServer.get_bus_index(&"Effects") >= 0 else &"Master"
	root.add_child(hum)
	return root


func _paint_all() -> void:
	for i in views.size():
		_was_on[i] = rows[i]["on"]
		_heard[i] = rows[i]["on"]
	present(0.0)


func _remember() -> void:
	for i in rows.size():
		_was_on[i] = rows[i]["on"]
		_heard[i] = rows[i]["on"]


func _near(spot: Vector3, at: Vector3, reach: float) -> bool:
	return _flat(spot, at) <= reach and absf(spot.y - at.y) < 3.2


func _flat(spot: Vector3, at: Vector3) -> float:
	return Vector2(spot.x - at.x, spot.z - at.z).length()


func _crank_at(at: Vector3) -> void:
	if DisplayServer.get_name() == "headless" or _crank == null:
		return
	var voice := AudioStreamPlayer3D.new()
	voice.stream = _crank
	voice.max_distance = 42.0
	voice.unit_size = 8.0
	voice.volume_db = -8.0
	add_child(voice)
	voice.global_position = at
	voice.finished.connect(voice.queue_free)
	voice.play()


func _hum_at(view: Node3D, on: bool, near: bool) -> void:
	var hum := view.get_node_or_null(^"Hum") as AudioStreamPlayer3D
	if hum == null:
		return
	if on and near and DisplayServer.get_name() != "headless":
		if not hum.playing:
			hum.play()
	elif hum.playing:
		hum.stop()


func _tone(seconds: float, freq: float, grit: float, loop: bool) -> AudioStreamWAV:
	var rate := 22050
	var samples := int(seconds * rate)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	for i in samples:
		var t := float(i) / float(rate)
		var env := 1.0
		if not loop:
			env = clampf(t / 0.05, 0.0, 1.0) * clampf((seconds - t) / 0.08, 0.0, 1.0)
			freq = lerpf(22.0, 54.0, clampf(t / seconds, 0.0, 1.0))
		var wave := sin(TAU * freq * t) * 0.55 + sin(TAU * freq * 2.03 * t) * 0.18
		wave += (rng.randf() * 2.0 - 1.0) * grit * 0.25
		var sample := int(clampf(wave * env, -1.0, 1.0) * 24000.0)
		data[i * 2] = sample & 255
		data[i * 2 + 1] = (sample >> 8) & 255
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = samples
	return wav
