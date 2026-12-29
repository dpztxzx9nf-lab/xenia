extends Node3D
## Persistent POI power generators and the outposts they light.
##
## Four key places start dark. A survivor walks up, starts the diesel set, and the
## floodlights and field bench come on for everyone. Fuel burns down unless someone
## refuels. The dedicated server, a keeper on the relay, and a lone game all keep
## the same packed state.
##
## Each of the eight landmarks also has a main breaker in a box of its own. Thrown, it blacks
## out every lamp there, inside and out, and thrown home it floods the place with light. A
## generator works through the same breaker: starting one throws it home and carries the lamps
## even while the town's lines are down, and shutting one down by hand takes the place dark.

const Places := preload("res://scripts/world_gen/live_places.gd")
const MeshKit := preload("res://scripts/world_gen/poi_generator_mesh.gd")
const Hud := preload("res://scripts/world_gen/poi_generator_hud.gd")
const Feed := preload("res://scripts/world_gen/poi_power_feed.gd")
const Audio := preload("res://scripts/fire_grid/fire_grid_audio.gd")

const FUEL_FULL := 300.0
const FUEL_LOW := 50.0
const REACH := 3.4
const BENCH_REACH := 3.4
const RESUPPLY_COOLDOWN := 45.0
const LIGHT_SIGHT := 90.0
const STIRS_NEAR := 110.0
const FAR := 120.0  # Further off than this nothing of it is seen to move,
const FAR_EVERY := 0.1  # so this often is enough.
const HUM_RADIUS := 55.0
const HUM_PULSE := 0.4

## [pad, generator x, z, bench dx, dz, flood A dx, dz, flood B dx, dz, yaw]
const SITES: Array[Array] = [
	[&"main_street", -33.0, -12.0, 3.2, 0.4, -2.4, -3.6, 2.6, 3.4, 90.0],
	[&"airfield", -48.0, -96.0, 3.4, 0.2, -3.2, -4.0, 3.4, 4.2, 0.0],
	[&"desert_rose_motel", 6.0, -10.0, 3.2, 0.6, -3.0, -3.4, 3.2, 3.6, 180.0],
	[&"kelp_bay_port", 8.0, 278.0, 3.3, 0.4, -3.4, -3.2, 3.2, 3.8, 90.0],
]

## The main breakers: [pad, x, z, yaw], front to +z at yaw 0. Each stands on open level ground,
## out of reach of anything else that wants the same key.
const BOXES: Array[Array] = [
	[&"main_street", -11.0, -25.0, 0.0],
	[&"camp", 10.0, -28.0, 0.0],
	[&"timber_lodge", -10.0, 11.0, 0.0],
	[&"fire_lookout", 5.0, -16.0, 0.0],
	[&"desert_rose_motel", -8.0, -24.0, 0.0],
	[&"airfield", -49.0, -37.0, 0.0],
	[&"kelp_bay_port", 5.0, 99.0, 0.0],
	[&"lighthouse", 94.0, 84.0, 0.0],
	[&"kelp_bay_city", 24.0, -44.4, 0.0],
	[&"maple_heights", -44.4, 43.0, 60.0],
	[&"millbrook", -66.6, -39.0, 90.0],
	[&"cinder_ridge", -39.0, 13.0, -90.0],
	[&"silver_gulch", -88.0, -15.0, 0.0],
	[&"gull_cove", 37.0, 84.0, 0.0],
]
const BOX_REACH := 2.2
const FLIP_AGAIN := 1200  # Milliseconds before the same switch moves again, so none can strobe.
const BOX_TOLD := 320.0  # Word of a breaker reaches those who could see its lamps.
const FLOOD_GLOW := 34.0  # How far a place that lights up at night is noticed.
const DARK_FROM := 0.25

## Seconds a full tank lasts. A check can shorten this.
var fuel_full := FUEL_FULL
var zone: Node3D
## Something near the player moves by itself, so present() is wanted in every frame.
var stirs := true
var player: Node3D
var hud
var rows: Array[Dictionary] = []
var boxes: Array[Dictionary] = []  # {id, name, at, yaw, cut, moved}
var box_views: Array[Node3D] = []
## What the lamps get of all this, moment by moment.
var feed := Feed.new()
var audio: Audio
## False while whoever keeps the shared state is from before there were breakers. Then each
## player has breakers of their own.
var shares_breakers := true
var views: Array[Node3D] = []
var resupply_wait := 0.0
var supply_ready_at: Dictionary = {}  # survivor id -> msec when they may resupply again

var _shown := false
var _ran: Dictionary[int, bool] = {}
var _hum: AudioStream
var _crank: AudioStream
var _clock := 0.0
var _far_owed := 0.0
var _was_on: Array[bool] = []
var _heard: Array[bool] = []
var _started: Dictionary[int, int] = {}
var _pulse_at := 0.0
var _crank_voice: AudioStreamPlayer3D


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
	audio = Audio.new()
	audio.setup(["relay_on", "relay_off"], 3)
	add_child(audio)
	_crank_voice = AudioStreamPlayer3D.new()
	_crank_voice.name = "Crank"
	_crank_voice.stream = _crank
	_crank_voice.max_distance = 42.0
	_crank_voice.unit_size = 8.0
	_crank_voice.volume_db = -8.0
	_crank_voice.bus = &"Effects" if AudioServer.get_bus_index(&"Effects") >= 0 else &"Master"
	add_child(_crank_voice)
	for i in rows.size():
		views.append(_raise(i))
	for n in boxes.size():
		box_views.append(_raise_box(n))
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
	for box in BOXES:
		boxes.append({"id": box[0], "name": Places.place_name(box[0]), "at": Places.stand([box[0], box[1], box[2]]), "yaw": float(box[3]), "cut": false, "moved": -FLIP_AGAIN})
	feed.setup(boxes.map(func(box: Dictionary) -> StringName: return box["id"]))


func site_count() -> int:
	return SITES.size()


func index_of(id: StringName) -> int:
	for i in rows.size():
		if rows[i]["id"] == id:
			return i
	return -1


func powered(i: int) -> bool:
	return i >= 0 and i < rows.size() and bool(rows[i]["on"])


## True while WorldStimuli still holds this set's running hum.
func humming(i: int) -> bool:
	if i < 0 or i >= views.size():
		return false
	var source := views[i].get_instance_id()
	var time := WorldStimuli.now()
	for noise in WorldStimuli._sounds:
		if noise.source == source and noise.kind == WorldStimuli.Kind.HUM and noise.until > time:
			return true
	return false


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
	_set_cut(rows[i]["id"], false)
	_started[i] = Time.get_ticks_msec()
	return true


## Shut a running set down by hand. The breaker opens with it, so the whole place goes dark.
func stop(i: int, spot: Vector3, reach := REACH) -> bool:
	if i < 0 or i >= rows.size() or not rows[i]["on"] or not _near(spot, rows[i]["at"], reach):
		return false
	if Time.get_ticks_msec() - int(_started.get(i, -FLIP_AGAIN)) < FLIP_AGAIN:
		return false
	rows[i]["on"] = false
	rows[i]["fuel"] = 0.0
	_set_cut(rows[i]["id"], true)
	return true


## Throw a main breaker the other way.
func flip(n: int, spot: Vector3, reach := BOX_REACH) -> bool:
	if n < 0 or n >= boxes.size() or not _near(spot, boxes[n]["at"], reach):
		return false
	var now := Time.get_ticks_msec()
	if now - int(boxes[n]["moved"]) < FLIP_AGAIN:
		return false
	boxes[n]["moved"] = now
	boxes[n]["cut"] = not boxes[n]["cut"]
	return true


func _set_cut(id: StringName, cut: bool) -> void:
	var n := box_of(id)
	if n >= 0:
		boxes[n]["cut"] = cut


func box_of(id: StringName) -> int:
	for n in boxes.size():
		if boxes[n]["id"] == id:
			return n
	return -1


func is_cut(n: int) -> bool:
	return n >= 0 and n < boxes.size() and bool(boxes[n]["cut"])


func box_at(n: int) -> Vector3:
	return boxes[n]["at"] if n >= 0 and n < boxes.size() else Vector3.ZERO


func near_box(spot: Vector3, reach := BOX_REACH) -> int:
	for n in boxes.size():
		if _near(spot, boxes[n]["at"], reach):
			return n
	return -1


## The landmark that a place in world metres belongs to, or "".
func pad_at(at: Vector3) -> StringName:
	for id: StringName in PoiKits.SITES:
		var pad := Places.field().poi(id)
		var middle: Vector2 = PoiKits.SITES[id]["middle"]
		if Vector2(at.x - pad["x"] - middle.x, at.z - pad["z"] - middle.y).length() < float(PoiKits.SITES[id]["reach"]):
			return id
	return &""


## Whether a lamp at a place in world metres is lit, given what the town's lines bring there.
func carries(at: Vector3, mains: bool) -> bool:
	var id := pad_at(at)
	return mains if id == &"" else feed.carries(id, mains, hash(at.snapped(Vector3.ONE)))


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
	if gen >= 0 and shares_breakers:
		return {"text": "%s  Shut Down Generator" % key, "act": "stop", "i": gen}
	var box := near_box(spot)
	if box >= 0:
		return {"text": "%s  %s" % [key, "Restore Main Breaker" if is_cut(box) else "Cut Main Breaker"], "act": "flip", "i": box}
	return {}


func apply(act: String, i: int, spot: Vector3) -> bool:
	match act:
		"start":
			return start(i, spot)
		"refuel":
			return refuel(i, spot)
		"stop":
			return stop(i, spot)
		"flip":
			return flip(i, spot)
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
	# The breakers that are open, as one number in a row of its own. Older games only read the
	# rows of the generators.
	var open := 0
	for n in boxes.size():
		open |= int(is_cut(n)) << n
	packed.append([open])
	return packed


## The open breakers in a payload, or -1 where it does not speak of any.
static func unpack_breakers(payload: Variant) -> int:
	if typeof(payload) != TYPE_ARRAY or payload.size() <= SITES.size():
		return -1
	var row: Variant = payload[SITES.size()]
	if typeof(row) != TYPE_ARRAY or row.is_empty() or typeof(row[0]) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(row[0])):
		return -1
	return int(row[0]) & ((1 << BOXES.size()) - 1)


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
	if next.is_empty():
		return
	var open := unpack_breakers(payload)
	shares_breakers = open >= 0
	for n in boxes.size() if shares_breakers else 0:
		boxes[n]["cut"] = open & 1 << n != 0
	for i in mini(rows.size(), next.size()):
		if next[i]["on"] and not rows[i]["on"] and not shares_breakers:
			_set_cut(rows[i]["id"], false)
		rows[i]["on"] = next[i]["on"]
		rows[i]["fuel"] = next[i]["fuel"]
		if not rows[i]["on"]:
			rows[i]["fuel"] = 0.0
		# Snapshots keep the look in step. Toasts come from the live event, not from a late join.
		_was_on[i] = rows[i]["on"]
		_heard[i] = rows[i]["on"]


func toast(i: int, on: bool, act := "") -> void:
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
		hud.announce("%s Power Lost" % title, "The generator was shut down" if act == "stop" else "The generator ran dry", "off")


## Word of a main breaker, for those near enough to see what it did.
func toast_box(n: int) -> void:
	if hud == null or player == null or n < 0 or n >= boxes.size() or zone.to_local(player.global_position).distance_to(boxes[n]["at"]) > BOX_TOLD:
		return
	if is_cut(n):
		hud.announce("%s Blackout" % boxes[n]["name"], "The main breaker is open", "off")
	else:
		hud.announce("%s Breaker Restored" % boxes[n]["name"], "The main breaker is home", "on")


## Take the lamps as they stand, with no show made of it: for someone who has only now arrived.
func settle() -> void:
	for n in boxes.size():
		var id: StringName = boxes[n]["id"]
		feed.settle(id, not is_cut(n), powered(index_of(id)))


## Pass on what has changed, with a clunk of the relay and a call to whoever is out there.
func _tell_feed(delta: float) -> void:
	feed.advance(delta)
	for n in boxes.size():
		var id: StringName = boxes[n]["id"]
		var gen := index_of(id)
		var ran: bool = gen >= 0 and _ran.get(gen, false)
		var runs := powered(gen)
		var closed := not is_cut(n)
		if gen >= 0:
			_ran[gen] = runs
		if not feed.tell(id, closed, runs):
			continue
		# At the generator when that is what was started or stopped.
		var from: Node3D = views[gen] if runs != ran else box_views[n]
		var at := from.global_position + Vector3.UP
		audio.play("relay_on" if closed else "relay_off", at)
		if not closed or not runs and ran:
			WorldStimuli.silence(from)
			WorldStimuli.sound(WorldStimuli.Kind.BREAKER, at, WorldStimuli.BREAKER_RADIUS, from)
		else:
			WorldStimuli.breaker(at, from)
			if WorldStimuli.darkness >= DARK_FROM:
				WorldStimuli.sound(WorldStimuli.Kind.GLOW, at, FLOOD_GLOW, from)


func present(delta: float) -> void:
	resupply_wait = maxf(0.0, resupply_wait - delta)
	_clock += delta
	if zone == null:
		_remember()
		return
	if not _shown:
		_report_runs()
		_remember()
		return
	var night := 0.0
	if zone.get("atmosphere"):
		night = WorldAtmosphere.light_trigger_at(zone.atmosphere.time_of_day)
	_tell_feed(delta)
	stirs = feed.busy()
	var here := player.global_position if player else Vector3.ZERO
	# While something stirs this comes in every frame. What stands far from here still waits its time.
	_far_owed += delta
	var whole := stirs or _far_owed >= FAR_EVERY or delta <= 0.0
	for n in box_views.size():
		if not whole and box_views[n].global_position.distance_squared_to(here) > FAR * FAR:
			continue
		var stands: Vector3 = zone.to_global(boxes[n]["at"])
		if box_views[n].global_position.distance_squared_to(stands) > 0.0001:
			box_views[n].global_position = stands
		MeshKit.set_breaker(box_views[n], not is_cut(n), _far_owed if whole else delta)
	for i in rows.size():
		if i >= views.size():
			break
		var view := views[i]
		if not whole and rows[i]["on"] == _heard[i] and view.global_position.distance_squared_to(here) > FAR * FAR:
			continue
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
		MeshKit.set_motion(body, on, _clock)
		var gap := view.global_position.distance_to(here)
		var near := gap < LIGHT_SIGHT
		stirs = stirs or gap < STIRS_NEAR or on
		var id: StringName = rows[i]["id"]
		var fed := on and not is_cut(box_of(id))
		for k in 2:
			var glow := feed.share(id, i * 2 + k) if feed.backed(id) else 0.0
			MeshKit.set_flood(view.get_node([^"FloodA", ^"FloodB"][k]), fed, night, near, glow)
		MeshKit.set_bench(view.get_node(^"Bench"), on)
		_hum_at(view, on, near)
	if whole:
		_far_owed = 0.0
	_report_runs()
	_remember()


func shift_world(_by: Vector3) -> void:
	if zone == null:
		return
	for i in views.size():
		views[i].global_position = zone.to_global(rows[i]["at"])
	for n in box_views.size():
		box_views[n].global_position = zone.to_global(boxes[n]["at"])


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


func _raise_box(n: int) -> Node3D:
	var box := MeshKit.breaker_box()
	box.name = "PoiHubBreaker%d" % n
	add_child(box)
	box.global_position = zone.to_global(boxes[n]["at"])
	box.rotation.y = deg_to_rad(boxes[n]["yaw"])
	return box


func _paint_all() -> void:
	settle()
	for i in rows.size():
		_ran[i] = powered(i)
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
	if DisplayServer.get_name() == "headless" or _crank == null or _crank_voice == null:
		return
	if _crank_voice.playing:
		_crank_voice.stop()
	_crank_voice.global_position = at
	_crank_voice.play()


## Keep a running set humming for WorldStimuli, and hush it the moment it stops.
func _report_runs() -> void:
	var due := WorldStimuli.now() >= _pulse_at
	if due:
		_pulse_at = WorldStimuli.now() + HUM_PULSE
	for i in rows.size():
		var src: Object = views[i] if i < views.size() else self
		var at: Vector3 = views[i].global_position + Vector3.UP * 0.7 if i < views.size() else (zone.to_global(rows[i]["at"]) if zone else rows[i]["at"])
		if rows[i]["on"]:
			stirs = true
			if due:
				WorldStimuli.sound(WorldStimuli.Kind.HUM, at, HUM_RADIUS, src)
				if WorldStimuli.darkness >= DARK_FROM:
					WorldStimuli.sound(WorldStimuli.Kind.GLOW, at, FLOOD_GLOW, src)
		else:
			WorldStimuli.silence(src)
			if i < views.size():
				var hum := views[i].get_node_or_null(^"Hum") as AudioStreamPlayer3D
				if hum and hum.playing:
					hum.stop()


func _hum_at(view: Node3D, on: bool, near: bool) -> void:
	var hum := view.get_node_or_null(^"Hum") as AudioStreamPlayer3D
	if hum == null:
		return
	if on and near and DisplayServer.get_name() != "headless":
		if not hum.playing:
			hum.play()
	elif hum.playing:
		hum.stop()
		hum.stream_paused = false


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
