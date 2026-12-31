extends Node3D
## The three town substations and everything they feed. Every streetlamp and every lit window
## belongs to the nearest one. When it trips, the dark runs outwards from it, lamp by lamp, and
## when it is mended the light comes back the same way.
##
## For the systems that build on the town substations:
##
##   grid_state_changed(substation_id, online)     a substation has just gone off or come back
##   get_substation_states() -> Dictionary         all of them, by id
##   is_substation_online(id) -> bool
##   trigger_blackout(id, cascade) -> bool         take one down
##   repair_substation(id, scrap_spent) -> bool    mend one and bring it back
##   is_powered(place) -> bool                     whether the current reaches a place just now
##
## The ids are "north_valley", "harbor_basin" and "red_mesa". open_world.gd's FireGrid node has
## this one as `grid`.
##
## This node lies over the world, so places in here do not change when the floating origin moves.

## Sent once each time a substation really changes, as soon as it does. The lamps follow over the
## next WAVE_TIME seconds.
signal grid_state_changed(substation_id: String, online: bool)

const Aim := preload("res://scripts/aim_use.gd")
const Station := preload("res://scripts/fire_grid/town_substation.gd")
const Meshes := preload("res://scripts/fire_grid/substation_mesh.gd")
const Audio := preload("res://scripts/fire_grid/fire_grid_audio.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")

const WAVE_TIME := 1.6  # Seconds for the dark to reach the last lamp.
const LEAST_REACH := 60.0
const SWITCH_EVERY := 0.05
const LOOK_EVERY := 1.0
const DIMMED_EACH_FRAME := 4  # Buildings whose windows are looked at in one frame.
const BOOM_RADIUS := 95.0
const TRIP_WEAR := 25.0  # What a forced blackout or a surge burns off every coil.
const BOLT_WEAR := 45.0
const BOLT_DRAWN := 450.0  # Tall steel draws lightning from this far...
const BOLT_CHANCE := 0.25  # ...one time in four.
const REPAIR_BASE := 8
const REPAIR_PER_COIL := 10
const REPAIR_TIME := 1.4  # Seconds that the key is held.
const TELL_EVERY := 0.3  # Seconds between two words of coils under fire.
const HEAR_AGAIN := 400  # Milliseconds between two changes heard from one friend.
const GOLD := Color("F7B317")
const GOOD := Color("4ED88C")
const BAD := Color("FF6A55")

var stations: Dictionary[String, Station] = {}
var hud: LootHud
var audio: Audio
## How much scrap there is to spend, and how to spend it: spend_scrap.call(amount) -> bool.
var scrap: Callable
var spend_scrap: Callable
## Tells friends of a change. Set only where there is anyone to tell.
var tell: Callable

var _player: Node3D
var _lights: Array[Dictionary] = []  # {node, at, station, on, full}
var _reach: Dictionary[String, float] = {}
var _base: Dictionary[String, bool] = {}  # What the lamps had before any wave now under way.
var _waves: Dictionary[String, Array] = {}  # Oldest first: {on, age}.
var _switch_wait := 0.0
var _look_wait := 0.0
var _hold := 0.0
var _worked := false  # This press of the key has done its work.
var _heard: Dictionary[int, int] = {}
var _worn: Dictionary[String, bool] = {}  # Whose coils were hit since friends were last told.
var _tell_wait := 0.0
var _undimmed: Array = []  # Buildings whose windows are still to be looked at.
var _dim_again := false
var _homes: Callable  # Returns the nodes of the buildings that have windows, as [node, place].
var _night_lights: Node3D
var _landmarks: Node3D  # poi_generators.gd, whose main breakers stand between the lines and the lamps.
var _was_busy := false
var _climate: WorldWeather

static var _dark: Array[StandardMaterial3D] = []


## `sites` has a row for each substation: {id, title, frame}, with the frame in this node's space.
func setup(player: Node3D, sites: Array[Dictionary], with_hud := true) -> void:
	name = "SubstationGrid"
	_player = player
	audio = Audio.new()
	audio.setup(["arc", "trip", "power_up", "lever", "mend"], 5)
	add_child(audio)
	for site in sites:
		var station := Station.new()
		station.setup(site["id"], site["title"])
		station.transform = site["frame"]
		station.watcher = player
		station.overloaded.connect(func(which: Station) -> void: _trip(which, "coils", true))
		station.coil_hit.connect(_on_coil_hit)
		add_child(station)
		var id := String(site["id"])
		stations[id] = station
		_reach[id] = LEAST_REACH
		_base[id] = true
		_waves[id] = []
	if with_hud:
		hud = LootHud.new()
		add_child(hud)
		hud.name = "GridHud"


## Where the substations stand. With a field, beside its highways; without one, in a row on the
## flat at y = 0, for checks that have no world.
static func sites_for(field: WorldField = null) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if field and field.roads:
		for yard in Meshes.yards(field):
			found.append({"id": yard["id"], "title": yard["title"], "frame": Transform3D(yard["turn"], Vector3(yard["x"], float(yard["y"]) + 0.04, yard["z"]))})
		return found
	for i in Meshes.SITES.size():
		found.append({"id": Meshes.SITES[i][0], "title": Meshes.SITES[i][1], "frame": Transform3D(Basis.IDENTITY, Vector3((i - 1) * 400.0, 0, 0))})
	return found


# For other systems

## Every substation by its id: {online, breaker_up, cause, coil_share, coils, repair_cost, title,
## position}. The position is in the scene, `coils` the health of each from 0 to 100, and `cause`
## "breaker", "coils", "lightning" or "blackout" while it is off. A copy: changing it does nothing.
func get_substation_states() -> Dictionary:
	var states := {}
	for id in stations:
		var station := stations[id]
		states[id] = {
			"online": station.online, "breaker_up": station.breaker_up, "cause": station.cause,
			"coil_share": station.coil_share(), "coils": station.coils.map(func(coil: Station.Coil) -> float: return coil.health),
			"repair_cost": repair_cost(id), "title": station.title, "position": station.global_position,
		}
	return states


## False for an id that there is none of.
func is_substation_online(id: String) -> bool:
	return stations.has(id) and stations[id].online


## Take a substation down, as a surge would: it scorches the coils a little, so it has to be mended
## at the cabinet. With `cascade` the lamps go out one after another, the nearest first; without
## it they all go at once. False if there is none, or it is off already.
func trigger_blackout(id: String, cascade: bool = true) -> bool:
	if not is_substation_online(id):
		return false
	_scorch(stations[id], TRIP_WEAR)
	return _trip(stations[id], "blackout", cascade)


## Mend the coils, close the breaker and bring the power back. `scrap_spent` is what has been paid
## already; nothing is taken here. It has to cover repair_cost(id), or nothing happens. 0 is a
## repair that costs nothing, for scripted events. False if there is none, it was not enough, or
## nothing is wrong.
func repair_substation(id: String, scrap_spent: int = 0) -> bool:
	if not needs_repair(id) or scrap_spent < 0 or (scrap_spent > 0 and scrap_spent < repair_cost(id)):
		return false
	var station := stations[id]
	station.mend_coils()
	audio.play("mend", station.cabinet_spot() + Vector3.UP)
	WorldStimuli.sound(WorldStimuli.Kind.TOOLS, station.cabinet_spot(), 10.0, station)
	if station.online:
		_tell(station)
	else:
		_restore(station)
	return true


## What a repair at the cabinet costs in scrap, or 0 if there is nothing to mend.
func repair_cost(id: String) -> int:
	if not needs_repair(id):
		return 0
	var worn := 0.0
	for coil in stations[id].coils:
		worn += 1.0 - coil.health / Station.COIL_HP
	return REPAIR_BASE + ceili(worn * REPAIR_PER_COIL - 0.001)


func needs_repair(id: String) -> bool:
	return stations.has(id) and (not stations[id].online or stations[id].is_damaged())


## Throw the main breaker the other way, as the key does at the lever. It does not hold while the
## coils are burnt or the substation has tripped: that takes a repair. True if it moved.
func flip_breaker(id: String) -> bool:
	if not stations.has(id):
		return false
	var station := stations[id]
	audio.play("lever", station.lever.global_position)
	if station.online:
		return _trip(station, "breaker", true)
	if station.cause != "breaker" or not station.can_carry():
		station.refuse()
		audio.play("arc", station.lever.global_position)
		return false
	_restore(station)
	return true


## Lightning came down at a place in the scene. True if it hit a substation that was on.
func lightning_strike(at: Vector3, radius := 30.0) -> bool:
	for id in stations:
		var station := stations[id]
		var gap := station.global_position - at
		if Vector2(gap.x, gap.z).length() <= radius:
			audio.play("arc", station.heart(), 6.0)
			_scorch(station, BOLT_WEAR)
			return _trip(station, "lightning", true)
	return false


## A blast at a place in the scene. The guns and gadgets see to the coils themselves; this is for
## anything else that explodes. `damage` is in the weapons' own measure, 8 for a fuel barrel.
func blast(at: Vector3, radius: float, damage: float) -> void:
	for station: Station in stations.values():
		for coil in station.coils:
			if coil.global_position.distance_to(at) <= radius:
				coil.strike(coil.global_position, coil.global_position - at, damage, &"blast")


## The substation that feeds a place in here.
func station_of(at: Vector3) -> String:
	var best := ""
	var gap := INF
	for id in stations:
		var away := _flat_gap(stations[id].position, at)
		if away < gap:
			gap = away
			best = id
	return best


## Whether the current reaches a place in here just now, with the wave that may be under way.
func is_powered(at: Vector3) -> bool:
	var id := station_of(at)
	if id == "":
		return true
	var waves := _waves[id]
	var due := delay_to(id, at)
	# The newest wave that has come this far has the last word.
	for k in range(waves.size() - 1, -1, -1):
		if waves[k]["age"] >= due:
			return waves[k]["on"]
	return _base[id]


## Seconds from a trip until a place in here goes dark. The first lamps go one by one, and the far
## ones closer together, so that whoever stands near sees it run.
func delay_to(id: String, at: Vector3) -> float:
	return WAVE_TIME * sqrt(clampf(_flat_gap(stations[id].position, at) / _reach[id], 0.0, 1.0))


## Whether a lamp at a place in here is lit: what the lines bring, and what the landmark's own
## breaker and generator make of it.
func carries(at: Vector3) -> bool:
	return _landmarks.carries(at, is_powered(at)) if is_instance_valid(_landmarks) else is_powered(at)


## Put a lamp on the grid. It has set_powered(on), or is a Light3D. `at` is its place in here, or
## left out for where it now is.
func connect_light(light: Node3D, at := Vector3.INF) -> void:
	var spot := at if at.is_finite() else to_local(light.global_position)
	var id := station_of(spot)
	if id == "":
		return
	var full := (light as Light3D).light_energy if light is Light3D else 0.0
	_lights.append({"node": light, "at": spot, "station": id, "on": true, "full": full})
	_reach[id] = maxf(_reach[id], _flat_gap(stations[id].position, spot))
	if not carries(spot):
		_switch(_lights[-1], false)


## How many lamps a substation feeds, and how many of them have power now.
func lights_of(id: String) -> Vector2i:
	var count := Vector2i.ZERO
	for row in _lights:
		if row["station"] == id:
			count += Vector2i(1, int(row["on"]))
	return count


static func _flat_gap(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# The open world

## Put the lamps and the windows of the open world on the grid, and listen to its weather.
func bind_world(world: Node, zone: Node3D) -> void:
	var props: Variant = world.get("props")
	if is_instance_valid(props):
		for lamp: Node3D in props.lamps:
			connect_light(lamp, lamp.spot)
	var density := world.get_node_or_null("WorldDensity")
	if density and density.poles:
		for lamp: Node3D in density.poles.lamps:
			connect_light(lamp, lamp.spot)
		_string_wires(density.poles)
	_night_lights = world.get("night_lights")
	if _night_lights:
		_night_lights.fed = is_powered
		_night_lights.redim = _dim_windows
	_landmarks = world.get("poi_gens")
	_homes = func() -> Array:
		var found := []
		for id: StringName in Places.PLACES:
			var place: Node3D = zone.pois.node_of(id)
			if place:
				found.append(place)
		if density and density.stops:
			for stop: Dictionary in density.stops.stops:
				found.append(stop["node"])
		return found
	_climate = zone.atmosphere.climate
	_climate.lightning.connect(_on_lightning)


## Service wires from the nearest pole of the power line, over the road to the busbars.
func _string_wires(line: Node3D) -> void:
	for station: Station in stations.values():
		var i: int = line.pole_near(station.position, 90.0)
		if i < 0:
			continue
		var kit := Meshes.Kit.new()
		kit.ground_shade = false
		for k in 3:
			var from: Vector3 = station.transform.affine_inverse() * (line.poles[i]["frame"] * line.TIES[k])
			var to := Vector3((k - 1) * 0.6, Meshes.BUS_Y, Meshes.BANK_Z)
			var last := from
			for step in range(1, 11):
				var part := step / 10.0
				var at := from.lerp(to, part) + Vector3.DOWN * 1.6 * 4.0 * part * (1.0 - part)
				kit.tube(last, at, 0.022, line.WIRE, 4, -1.0, false)
				last = at
		var shown: MeshInstance3D = kit.commit(station, Meshes.paint(), ["main"])["main"]
		shown.name = "ServiceWires"
		shown.visibility_range_end = 420.0


func _on_lightning(distance: float) -> void:
	if _player == null:
		return
	var at := _player.global_position + _climate.flash_way * distance
	for station: Station in stations.values():
		if station.online and _flat_gap(station.global_position, at) < BOLT_DRAWN and randf() < BOLT_CHANCE:
			lightning_strike(station.global_position)
			return


# Off and on

func _scorch(station: Station, wear: float) -> void:
	for coil in station.coils:
		coil.set_health(maxf(coil.health - wear, 1.0))


func _trip(station: Station, why: String, cascade: bool, heard := false) -> bool:
	if not station.online:
		return false
	station.set_power(false, why)
	var at := station.heart()
	audio.play("trip", at)
	WorldStimuli.sound(WorldStimuli.Kind.BREAKER, at, BOOM_RADIUS, station)
	WorldStimuli.crash(at, BOOM_RADIUS * 0.7, station)
	_send_wave(String(station.id), false, cascade)
	if not heard:
		_tell(station)
	_say("%s offline" % station.title, BAD, at)
	grid_state_changed.emit(String(station.id), false)
	return true


func _restore(station: Station, heard := false) -> void:
	station.set_power(true)
	var at := station.heart()
	audio.play("power_up", at)
	WorldStimuli.breaker(at, station)
	_send_wave(String(station.id), true, true)
	if not heard:
		_tell(station)
	_say("%s online" % station.title, GOOD, at)
	grid_state_changed.emit(String(station.id), true)


## Word of it reaches those close enough to see their lamps change.
func _say(words: String, tint: Color, at: Vector3) -> void:
	if hud and _player and _player.global_position.distance_to(at) < 600.0:
		hud.toast(words, tint)


func _send_wave(id: String, on: bool, cascade: bool) -> void:
	if cascade:
		_waves[id].append({"on": on, "age": 0.0})
	else:
		_waves[id].clear()
		_base[id] = on
	_switch_wait = 0.0
	_switch_all()


func _on_coil_hit(station: Station, _coil: StaticBody3D, at: Vector3) -> void:
	audio.play("arc", at)
	WorldStimuli.sound(WorldStimuli.Kind.CRASH, at, 24.0, _coil)
	_worn[String(station.id)] = true


func _process(delta: float) -> void:
	advance(delta)


## Move the waves on. Checks may call this themselves to let time pass.
func advance(delta: float) -> void:
	_tell_wait -= delta
	if _tell_wait <= 0.0 and not _worn.is_empty():
		_tell_wait = TELL_EVERY
		for id in _worn:
			_tell(stations[id])
		_worn.clear()
	_dim_some(delta)
	var moving := false
	for id in _waves:
		var waves := _waves[id]
		for wave: Dictionary in waves:
			wave["age"] += delta
			moving = true
	_switch_wait -= delta
	_look_wait -= delta
	if moving and _switch_wait <= 0.0:
		_switch_wait = SWITCH_EVERY
		_switch_all()
	elif _landmarks_busy() and _switch_wait <= 0.0:
		_switch_wait = SWITCH_EVERY
		_switch_lamps()
	elif _look_wait <= 0.0:
		_look_wait = LOOK_EVERY
		# Buildings are raised and struck as the player travels.
		if not stations.values().all(func(station: Station) -> bool: return station.online):
			_dim_windows()
	for id in _waves:
		var waves := _waves[id]
		# One that has reached the last lamp has done its work, and so has all that came before it.
		for k in range(waves.size() - 1, -1, -1):
			if waves[k]["age"] > WAVE_TIME + SWITCH_EVERY:
				_base[id] = waves[k]["on"]
				_waves[id] = waves.slice(k + 1)
				break


## While a landmark's lamps strike or fade, and once more when they have settled.
func _landmarks_busy() -> bool:
	var busy: bool = is_instance_valid(_landmarks) and _landmarks.feed.busy()
	var look := busy or _was_busy
	_was_busy = busy
	return look


func _switch_all() -> void:
	_switch_lamps()
	if is_instance_valid(_night_lights):
		_night_lights.refresh()
	_dim_windows()


func _switch_lamps() -> void:
	for i in range(_lights.size() - 1, -1, -1):
		var row := _lights[i]
		if not is_instance_valid(row["node"]):
			_lights.remove_at(i)
			continue
		var on := carries(row["at"])
		if on != row["on"]:
			_switch(row, on)


func _switch(row: Dictionary, on: bool) -> void:
	row["on"] = on
	var node: Node3D = row["node"]
	if node.has_method("set_powered"):
		node.set_powered(on)
	elif node is Light3D:
		(node as Light3D).light_energy = float(row["full"]) if on else 0.0


## Lit windows and signs share one paint for the whole world, so a dark building wears another.
## There are many buildings, so they take turns over the next few frames.
func _dim_windows() -> void:
	if not _homes.is_valid():
		return
	if not _undimmed.is_empty():
		_dim_again = true  # Those already seen to are due once more.
		return
	_undimmed = _homes.call()


## A long step, as in a check, does all of them.
func _dim_some(delta: float) -> void:
	if _undimmed.is_empty():
		return
	if _dark.is_empty():
		for kind: P.Coat in [P.Coat.GLOW, P.Coat.PANE]:
			var paint: StandardMaterial3D = P.skin(kind).duplicate()
			paint.emission_enabled = false
			paint.albedo_color = Color(0.34, 0.35, 0.4) if kind == P.Coat.GLOW else paint.albedo_color
			_dark.append(paint)
	for turn in (_undimmed.size() if delta > 0.1 else mini(DIMMED_EACH_FRAME, _undimmed.size())):
		var place: Variant = _undimmed.pop_back()
		if not is_instance_valid(place):
			continue
		if place.has_meta(&"own_panes"):
			continue  # Its breaker is out, and night_lights.gd paints it.
		var on := carries(to_local(place.global_position))
		for tier in place.get_children():
			if tier.name not in [&"Skyline", &"Shell", &"Detail"]:
				continue
			for k in 2:
				var piece := tier.get_node_or_null([^"Glow", ^"Pane"][k]) as MeshInstance3D
				if piece:
					piece.material_override = null if on else _dark[k]
	if _undimmed.is_empty() and _dim_again:
		_dim_again = false
		_undimmed = _homes.call()


# The key

## Every frame. `free` says that nothing else wants the key just now.
func tick(free: bool, key: String, pressed: bool) -> void:
	if hud == null:
		return
	var station: Station = null
	var what := ""
	if free and _player:
		var look := Aim.new(_player)
		for each: Station in stations.values():
			each.weigh(look)
		var found: Variant = look.take()
		if found:
			what = found[0]
			station = found[1]
	if station == null:
		_hold = 0.0
		hud.offer("", "")
		return
	var id := String(station.id)
	if what == "lever":
		_hold = 0.0
		var stuck: bool = not station.online and (station.cause != "breaker" or not station.can_carry())
		hud.offer(key, "Throw Main Breaker  ·  %s" % ("OFF" if station.online else "ON"), BAD if stuck else GOLD, "Tripped: repair it at the control cabinet" if stuck else "")
		if pressed and not flip_breaker(id):
			hud.toast("The breaker will not hold", BAD)
		return
	if not needs_repair(id):
		_hold = 0.0
		hud.offer("·", "%s  ·  Online" % station.title, GOOD)
		return
	var cost := repair_cost(id)
	var have := int(scrap.call()) if scrap.is_valid() else 0
	if have < cost:
		_hold = 0.0
		hud.offer(key, "Repair Substation  ·  %d Scrap" % cost, BAD, "You have %d Scrap" % have)
		if pressed:
			hud.toast("A repair takes %d Scrap" % cost, BAD)
		return
	if pressed:
		_worked = false
	if Input.is_action_pressed("interact") and not _worked and (_hold > 0.0 or pressed):
		_hold += get_process_delta_time()
	else:
		_hold = 0.0
	hud.offer(key, "Hold to Repair Substation  ·  %d Scrap" % cost, GOLD, "Repairing  %d%%" % mini(roundi(100.0 * _hold / REPAIR_TIME), 100) if _hold > 0.0 else "Coils at %d%%" % roundi(station.coil_share() * 100.0))
	if _hold >= REPAIR_TIME:
		_hold = 0.0
		_worked = true
		pay_for_repair(id)


## A repair out of the player's own scrap, as at the cabinet.
func pay_for_repair(id: String) -> bool:
	var cost := repair_cost(id)
	if cost <= 0 or not spend_scrap.is_valid() or not bool(spend_scrap.call(cost)):
		return false
	return repair_substation(id, cost)


func offered() -> String:
	return hud.offered() if hud else ""


# Friends

func _tell(station: Station) -> void:
	if tell.is_valid():
		tell.call(row_of(String(station.id)))


## One substation as it is sent to friends.
func row_of(id: String) -> Dictionary:
	var station := stations[id]
	return {"id": id, "on": station.online, "why": station.cause, "hp": station.coils.map(func(coil: Station.Coil) -> int: return roundi(coil.health))}


## A row from a friend's game. It counts only if it makes sense. True if it was taken.
func follow(from: int, row: Variant) -> bool:
	if row is not Dictionary or row.get("id") is not String or not stations.has(row["id"]) or row.get("on") is not bool or row.get("hp") is not Array:
		return false
	var station := stations[row["id"]]
	var health: Array = row["hp"]
	if health.size() != station.coils.size() or health.any(func(left: Variant) -> bool: return typeof(left) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(left))):
		return false
	var now := Time.get_ticks_msec()
	# A flood of changes from one place would make every lamp flicker.
	# A world server has seen to that already, and tells of all of them at once.
	if from != 0 and row["on"] != station.online and now < int(_heard.get(from, 0)):
		return false
	# Hits here that nobody has been told of yet stay, unless it has been mended in the meantime.
	var hit_here: bool = _worn.has(row["id"]) and health.any(func(left: Variant) -> bool: return float(left) < Station.COIL_HP)
	if not hit_here:
		_worn.erase(row["id"])
	for k in health.size():
		station.coils[k].set_health(minf(float(health[k]), station.coils[k].health) if hit_here else float(health[k]))
	if row["on"] == station.online:
		return true
	_heard[from] = now + HEAR_AGAIN
	if row["on"]:
		_restore(station, true)
	else:
		var why: Variant = row.get("why")
		_trip(station, why if why is String and why in ["breaker", "coils", "lightning"] else "blackout", true, true)
	return true


## The floating origin moved by this much. The solid parts have to be there in this very step.
func shift_origin(delta: Vector3) -> void:
	global_position += delta
	force_update_transform()
	for station: Station in stations.values():
		station.force_update()
