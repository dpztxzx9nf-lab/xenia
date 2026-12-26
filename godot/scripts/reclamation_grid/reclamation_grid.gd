class_name ReclamationGrid
extends Node3D
## The Reclamation Grid: town substations, radio repeaters, rail switches and Outpost Market
## Docks tied to the 24 km freight loop, the highway power poles, Cash hauls and the globe.
##
## Players walk up to a dark breaker and repair it with [E] and Scrap. Live nodes hum, glow
## and feed town lamps. A trip on a key node cascades down the highway sectors, strands the
## freight on unpowered switches and puts a distress call on the shortwave.
##
## This node lies over the zone, so a place in here is a place in world metres.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Plan := preload("res://scripts/world_gen/density/density_plan.gd")
const Sites := preload("res://scripts/reclamation_grid/grid_sites.gd")
const Meshes := preload("res://scripts/reclamation_grid/grid_meshes.gd")
const Sounds := preload("res://scripts/reclamation_grid/grid_sounds.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")

const REACH := 3.2
const DOCK_REACH := 4.0
const TRAIN_DOCK := 38.0
const ESCORT_REACH := 42.0
const HUM_REACH := 28.0
const HUM_ROUND := 0.8
const GLOW_REACH := 36.0
const COST := {Sites.Kind.SUBSTATION: 10, Sites.Kind.REPEATER: 7, Sites.Kind.SWITCH: 5, Sites.Kind.DOCK: 0, Sites.Kind.POLE: 6}
const ESCORT_PAY := 85
const STORM_EVERY := 18.0

static var live: ReclamationGrid

var world: Node
var zone: Node3D
var player: Node3D
var plan: Plan
var hud: LootHud
var nodes: Array[Dictionary] = []
var views: Array[Node3D] = []
var corridors: Array[Dictionary] = []

var local_scrap := 0
var local_cash := 0
var haul: Dictionary = {}
var escort := false
var escort_paid := 0
var last_pay := 0
var last_distress := ""
var cascade_live := false
var cascade_from := ""
var ambush_live := false
var radio_static: Dictionary = {}  # town id -> true while its feed is cut

var _shown := true
var _offer := ""
var _storm_wait := STORM_EVERY
var _hum_due := 0.0  # how many sites are owed their hum
var _hum_next := 0
var _bound_poles := false
var _rules := false
var _held_train := false


static func boot(host: Node, live_zone: Node3D, who: Node3D) -> Node3D:
	var made: ReclamationGrid = new()
	made.setup(host, live_zone, who)
	host.add_child(made)
	return made


func setup(host: Node, live_zone: Node3D, who: Node3D, with_view := true) -> void:
	name = "ReclamationGrid"
	world = host
	zone = live_zone
	player = who
	_shown = with_view
	live = self


func boot_rules() -> void:
	name = "ReclamationGrid"
	_shown = false
	_rules = true
	live = self
	_fill()
	_propagate()


func _ready() -> void:
	if zone:
		global_transform = zone.global_transform
	_bind_plan()
	if nodes.is_empty():
		_fill()
	_propagate()
	if not _shown:
		return
	hud = LootHud.new()
	hud.name = "GridHud"
	add_child(hud)
	for i in nodes.size():
		views.append(_raise(i))
	_place_views()
	_paint_all()
	_bind_poles()


func _exit_tree() -> void:
	if live == self:
		live = null
	for view in views:
		WorldStimuli.silence(view)


func shift_world(_by: Vector3) -> void:
	if zone:
		global_transform = zone.global_transform
		force_update_transform()
	_place_views()


func tick(free: bool, key: String, pressed: bool) -> void:
	if hud == null:
		return
	if not free or player == null or (player.get("dying") == true) or Boot.map_open:
		hud.offer("", "")
		_offer = ""
		return
	var offer := offer_at(_here(), key)
	if offer.is_empty():
		hud.offer("", "")
		_offer = ""
		return
	hud.offer(key, String(offer.get("words", "")), Color("F7B317"), String(offer.get("detail", "")))
	_offer = String(offer.get("words", ""))
	if pressed and String(offer.get("act", "")) != "":
		apply(String(offer["act"]), int(offer.get("i", -1)), _here())


func offered() -> String:
	return hud.offered() if hud else _offer


func present(delta: float) -> void:
	_storm_wait = maxf(0.0, _storm_wait - delta)
	_watch_storm()
	_watch_train()
	_watch_escort()
	if not _shown:
		return
	_paint_all()
	_pulse(delta)
	_bind_poles()


# Layout and power

func _bind_plan() -> void:
	if plan != null:
		return
	if world:
		var density := world.get_node_or_null("WorldDensity")
		if density and density.get("plan"):
			plan = density.plan
	if plan == null and zone and zone.get("field"):
		plan = Plan.of(zone.field)
	if plan:
		plan.survey()


func _fill() -> void:
	if not nodes.is_empty():
		return
	_bind_plan()
	for row in Sites.SUBSTATIONS:
		_add_node(Sites.Kind.SUBSTATION, row["id"], Places.stand(row["spot"]), bool(row["start"]), row["id"], -1.0)
	for row in Sites.REPEATERS:
		_add_node(Sites.Kind.REPEATER, row["id"], Places.stand(row["spot"]), bool(row["start"]), row["feed"], -1.0)
	for town in Sites.DOCK_TOWNS:
		var sw := Sites.switch_pose(plan, town)
		_add_node(Sites.Kind.SWITCH, town, sw["at"], true, Sites.town_feed(town), float(sw["metres"]))
		var dock := Sites.dock_pose(plan, town)
		_add_node(Sites.Kind.DOCK, town, dock["at"], true, Sites.town_feed(town), float(dock["metres"]))
	for row in Sites.CORRIDORS:
		corridors.append({
			"id": row["id"],
			"from": row["from"],
			"to": row["to"],
			"road": row["road"],
			"live": true,
		})


func _add_node(kind: int, id: StringName, at: Vector3, repaired: bool, feed: StringName, metres: float) -> void:
	nodes.append({
		"kind": kind,
		"id": id,
		"name": _title(kind, id),
		"at": at,
		"repaired": repaired,
		"online": false,
		"feed": feed,
		"metres": metres,
	})


func _title(kind: int, id: StringName) -> String:
	var place := Places.place_name(id)
	match kind:
		Sites.Kind.SUBSTATION:
			return "%s Substation" % place
		Sites.Kind.REPEATER:
			return "%s Repeater" % place
		Sites.Kind.SWITCH:
			return "%s Rail Switch" % place
		Sites.Kind.DOCK:
			return "%s Market Dock" % place
		_:
			return place


func _propagate() -> void:
	for node in nodes:
		node["online"] = false
	var sources: Dictionary = {}
	for node in nodes:
		if int(node["kind"]) == Sites.Kind.SUBSTATION and bool(node["repaired"]):
			node["online"] = true
			sources[node["id"]] = true
	var grew := true
	while grew:
		grew = false
		for row in corridors:
			var a: StringName = row["from"]
			var b: StringName = row["to"]
			var open := _corridor_intact(row)
			row["live"] = open and (sources.get(a, false) or sources.get(b, false) or _town_source(a) or _town_source(b))
			if row["live"] and sources.get(a, false) and not sources.get(b, false) and _town_ready(b):
				sources[b] = true
				grew = true
			if row["live"] and sources.get(b, false) and not sources.get(a, false) and _town_ready(a):
				sources[a] = true
				grew = true
	for node in nodes:
		if int(node["kind"]) == Sites.Kind.SUBSTATION:
			continue
		var feed: StringName = node["feed"]
		var fed: bool = sources.get(feed, false) or _town_source(feed)
		if int(node["kind"]) == Sites.Kind.DOCK or int(node["kind"]) == Sites.Kind.SWITCH:
			fed = fed or _switch_fed(node)
		node["online"] = bool(node["repaired"]) and fed
	_sync_town_feeds()
	_sync_train()
	_sync_radio_static()


func _town_source(id: StringName) -> bool:
	var i := index_of(Sites.Kind.SUBSTATION, id)
	return i >= 0 and bool(nodes[i]["online"])


func _town_ready(id: StringName) -> bool:
	var i := index_of(Sites.Kind.SUBSTATION, id)
	if i >= 0:
		return bool(nodes[i]["repaired"])
	var r := index_of(Sites.Kind.REPEATER, id)
	return r >= 0 and bool(nodes[r]["repaired"])


func _corridor_intact(row: Dictionary) -> bool:
	return _town_ready(row["from"]) and _town_ready(row["to"]) and not _pole_cut(row)


func _pole_cut(row: Dictionary) -> bool:
	var poles := _poles()
	if poles == null:
		return false
	var a := Places.flat([row["from"], 0.0, 0.0])
	var b := Places.flat([row["to"], 0.0, 0.0])
	for pole in poles.poles:
		if pole["state"] == poles.State.STANDING:
			continue
		var at: Vector3 = pole["at"]
		if _near_segment(Vector2(at.x, at.z), a, b, 90.0):
			return true
	return false


func _near_segment(p: Vector2, a: Vector2, b: Vector2, reach: float) -> bool:
	var ab := b - a
	var span := ab.length_squared()
	if span < 1.0:
		return p.distance_to(a) <= reach
	var t := clampf((p - a).dot(ab) / span, 0.0, 1.0)
	return p.distance_to(a + ab * t) <= reach


func _any_source() -> bool:
	for node in nodes:
		if int(node["kind"]) == Sites.Kind.SUBSTATION and bool(node["online"]):
			return true
	return false


func _switch_fed(node: Dictionary) -> bool:
	# The rail loop stays live while any town source is up, unless this switch was tripped
	# or the town that owns it has gone dark in a cascade.
	if not _any_source():
		return false
	var town: StringName = node["id"]
	if town_powered(town):
		return true
	if cascade_live and not town_powered(town):
		return false
	return true


func town_powered(id: StringName) -> bool:
	var i := index_of(Sites.Kind.SUBSTATION, id)
	if i >= 0:
		return bool(nodes[i]["online"])
	var feed := Sites.town_feed(id)
	var r := index_of(Sites.Kind.REPEATER, id)
	if r >= 0:
		return bool(nodes[r]["online"])
	return town_powered(feed) if feed != id else false


func index_of(kind: int, id: StringName) -> int:
	for i in nodes.size():
		if int(nodes[i]["kind"]) == kind and nodes[i]["id"] == id:
			return i
	return -1


func node_online(i: int) -> bool:
	return i >= 0 and i < nodes.size() and bool(nodes[i]["online"])


func repair(i: int, spot: Vector3, reach := REACH) -> bool:
	if i < 0 or i >= nodes.size() or bool(nodes[i]["repaired"]):
		return false
	if int(nodes[i]["kind"]) == Sites.Kind.DOCK:
		return false
	if not _rules and not _near(spot, nodes[i]["at"], reach):
		return false
	var cost := int(COST.get(int(nodes[i]["kind"]), 8))
	if not _pay_scrap(cost):
		return false
	nodes[i]["repaired"] = true
	if int(nodes[i]["kind"]) == Sites.Kind.SUBSTATION:
		var sw := index_of(Sites.Kind.SWITCH, nodes[i]["id"])
		if sw >= 0:
			nodes[sw]["repaired"] = true
	_propagate()
	_announce_repair(i)
	return true


func trip(i: int, why := "sabotage") -> bool:
	if i < 0 or i >= nodes.size() or not bool(nodes[i]["repaired"]):
		return false
	nodes[i]["repaired"] = false
	nodes[i]["online"] = false
	cascade_live = true
	cascade_from = String(nodes[i]["name"])
	if int(nodes[i]["kind"]) == Sites.Kind.SUBSTATION:
		var sw := index_of(Sites.Kind.SWITCH, nodes[i]["id"])
		if sw >= 0:
			nodes[sw]["repaired"] = false
	_propagate()
	_distress(i, why)
	_play_at(nodes[i]["at"], "crack")
	if _shown and i < views.size():
		WorldStimuli.crash(_world_of(nodes[i]["at"]), 48.0, views[i])
	return true


func trip_town(id: StringName, why := "sabotage") -> bool:
	var i := index_of(Sites.Kind.SUBSTATION, id)
	if i < 0:
		i = index_of(Sites.Kind.REPEATER, id)
	return trip(i, why)


func storm_hit() -> bool:
	for i in nodes.size():
		if int(nodes[i]["kind"]) == Sites.Kind.REPEATER and bool(nodes[i]["repaired"]):
			return trip(i, "storm")
	for i in nodes.size():
		if int(nodes[i]["kind"]) == Sites.Kind.SUBSTATION and bool(nodes[i]["repaired"]):
			return trip(i, "storm")
	return false


func restore_all() -> void:
	for node in nodes:
		node["repaired"] = true
	cascade_live = false
	cascade_from = ""
	_propagate()


# Cargo, docks, escort

func dock_powered(town: StringName) -> bool:
	var i := index_of(Sites.Kind.DOCK, town)
	return i >= 0 and bool(nodes[i]["online"])


func load_haul(town: StringName, cargo_id: String, dest: StringName) -> bool:
	if not dock_powered(town) or not dock_powered(dest) or town == dest:
		return false
	if not haul.is_empty():
		return false
	var spec := _cargo(cargo_id)
	if spec.is_empty():
		return false
	haul = {
		"from": town,
		"to": dest,
		"cargo": cargo_id,
		"label": spec["label"],
		"pay": int(spec["pay"]) + _haul_bonus(town, dest),
		"loaded": true,
	}
	var train := _train()
	if train:
		train.load_player_cargo(spec["load"])
	ambush_live = true
	_raise_ambush()
	if hud:
		hud.toast("Loaded %s for %s" % [spec["label"], Places.place_name(dest)], Color("F7B317"))
	return true


func deliver_haul(town: StringName) -> int:
	if haul.is_empty() or StringName(haul.get("to", &"")) != town:
		return 0
	if not dock_powered(town):
		return 0
	var pay := int(haul.get("pay", 0))
	_pay_cash(pay, "Freight haul")
	last_pay = pay
	haul.clear()
	ambush_live = false
	if escort:
		_pay_cash(ESCORT_PAY, "Escort")
		escort_paid = ESCORT_PAY
		escort = false
		pay += ESCORT_PAY
	if hud:
		hud.toast("+$%d  cargo delivered" % pay, Color("3DDC97"))
	return pay


func take_escort() -> bool:
	if escort or haul.is_empty():
		return false
	escort = true
	if hud:
		hud.toast("Escort contract  ·  stay with the freight", Color("F7B317"))
	return true


func train_stranded() -> bool:
	var train := _train()
	if train == null:
		return not _any_switch_online()
	return not bool(train.grid_powered) or float(train.speed) < 0.08


# Globe and radio

func globe_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for node in nodes:
		if int(node["kind"]) == Sites.Kind.DOCK:
			continue
		var at: Vector3 = node["at"]
		rows.append({
			"at": Vector2(at.x, at.z),
			"name": node["name"],
			"online": bool(node["online"]),
			"kind": int(node["kind"]),
			"town": node["id"],
		})
	return rows


func globe_corridors() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for row in corridors:
		var a := Places.flat([row["from"], 0.0, 0.0])
		var b := Places.flat([row["to"], 0.0, 0.0])
		rows.append({"from": a, "to": b, "live": bool(row["live"]), "id": row["id"]})
	return rows


func blackout_towns() -> Array[StringName]:
	var dark: Array[StringName] = []
	for id: StringName in Places.PLACES:
		if not town_powered(id):
			dark.append(id)
	return dark


func distress_alerts(here: Vector3) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if not cascade_live and last_distress == "":
		return rows
	for i in nodes.size():
		if bool(nodes[i]["online"]):
			continue
		if int(nodes[i]["kind"]) == Sites.Kind.DOCK:
			continue
		var at: Vector3 = nodes[i]["at"]
		var extra := "CASCADE BLACKOUT" if cascade_live else "GRID DOWN"
		if train_stranded():
			extra += "  STRANDED FREIGHT"
		rows.append(RadioSystem.alert_row("GRID DISTRESS  %s" % String(nodes[i]["name"]).to_upper(), here, at, extra))
	return rows


func radio_feed_live(town: StringName) -> bool:
	return not bool(radio_static.get(town, false)) and town_powered(town)


# Interaction

func offer_at(spot: Vector3, key: String) -> Dictionary:
	var near := _near_node(spot, REACH)
	if near >= 0:
		var node := nodes[near]
		if not bool(node["repaired"]) and int(node["kind"]) != Sites.Kind.DOCK:
			var cost := int(COST.get(int(node["kind"]), 8))
			return {"act": "repair", "i": near, "words": "Repair %s" % node["name"], "detail": "%d Scrap  ·  wire in power" % cost}
		if bool(node["online"]) and int(node["kind"]) != Sites.Kind.DOCK:
			return {"act": "trip", "i": near, "words": "Throw %s breaker" % node["name"], "detail": "Cuts the feed"}
	var dock := _near_dock(spot)
	if dock >= 0:
		var town: StringName = nodes[dock]["id"]
		if not bool(nodes[dock]["online"]):
			return {"act": "", "i": dock, "words": "%s is dark" % nodes[dock]["name"], "detail": "Restore the town feed"}
		if haul.is_empty() and _train_near_dock(town):
			return {"act": "load", "i": dock, "words": "Load cargo haul", "detail": "Crops, ammo or crafted gear  ·  pays Cash"}
		if not haul.is_empty() and StringName(haul.get("to", &"")) == town and _train_near_dock(town):
			return {"act": "deliver", "i": dock, "words": "Deliver %s" % haul.get("label", "cargo"), "detail": "+$%d" % int(haul.get("pay", 0))}
		if not haul.is_empty() and not escort:
			return {"act": "escort", "i": dock, "words": "Take escort contract", "detail": "+$%d on delivery" % ESCORT_PAY}
		return {"act": "", "i": dock, "words": String(nodes[dock]["name"]), "detail": "Dock powered"}
	return {}


func apply(act: String, i: int, spot: Vector3) -> bool:
	match act:
		"repair":
			return repair(i, spot)
		"trip":
			return trip(i, "sabotage")
		"load":
			if i < 0 or i >= nodes.size():
				return false
			var town: StringName = nodes[i]["id"]
			var dest := _next_powered_dock(town)
			return load_haul(town, "crops", dest)
		"deliver":
			if i < 0 or i >= nodes.size():
				return false
			return deliver_haul(nodes[i]["id"]) > 0
		"escort":
			return take_escort()
	return false


# Internals

func _here() -> Vector3:
	if player == null:
		return Vector3.ZERO
	if zone:
		return zone.to_local(player.global_position)
	return player.global_position


func _world_of(at: Vector3) -> Vector3:
	return zone.to_global(at) if zone else at


func _near(spot: Vector3, at: Vector3, reach: float) -> bool:
	return Vector2(spot.x - at.x, spot.z - at.z).length() <= reach and absf(spot.y - at.y) < 4.0


func _near_node(spot: Vector3, reach: float) -> int:
	var best := -1
	var gap := reach
	for i in nodes.size():
		if int(nodes[i]["kind"]) == Sites.Kind.DOCK:
			continue
		var d := Vector2(spot.x - nodes[i]["at"].x, spot.z - nodes[i]["at"].z).length()
		if d <= gap:
			gap = d
			best = i
	return best


func _near_dock(spot: Vector3) -> int:
	var best := -1
	var gap := DOCK_REACH
	for i in nodes.size():
		if int(nodes[i]["kind"]) != Sites.Kind.DOCK:
			continue
		var d := Vector2(spot.x - nodes[i]["at"].x, spot.z - nodes[i]["at"].z).length()
		if d <= gap:
			gap = d
			best = i
	return best


func _train() -> Node:
	if world == null:
		return null
	return world.get_node_or_null("FreightTrain")


func _poles() -> Node:
	if world == null:
		return null
	var density := world.get_node_or_null("WorldDensity")
	if density:
		return density.get("poles")
	return null


func _train_near_dock(town: StringName) -> bool:
	if _rules:
		return true
	var train := _train()
	var i := index_of(Sites.Kind.DOCK, town)
	if train == null or i < 0:
		return _rules
	var at: Vector3 = train.get_train_world_pos()
	var dock: Vector3 = nodes[i]["at"]
	return Vector2(at.x - dock.x, at.z - dock.z).length() <= TRAIN_DOCK


func _next_powered_dock(from: StringName) -> StringName:
	var ids := Sites.DOCK_TOWNS
	var start := ids.find(from)
	for step in ids.size():
		var town: StringName = ids[(start + 1 + step) % ids.size()]
		if town != from and dock_powered(town):
			return town
	return from


func _cargo(id: String) -> Dictionary:
	for row in Sites.CARGO:
		if row["id"] == id:
			return row
	return {}


func _haul_bonus(a: StringName, b: StringName) -> int:
	var from := Places.flat([a, 0.0, 0.0])
	var to := Places.flat([b, 0.0, 0.0])
	return int(from.distance_to(to) / 80.0)


func _scrap() -> int:
	if world and world.get("trading"):
		return int(world.trading.scrap)
	return local_scrap


func _pay_scrap(amount: int) -> bool:
	if amount <= 0:
		return true
	if world and world.get("trading"):
		return world.trading.spend_scrap(amount)
	if local_scrap < amount:
		return false
	local_scrap -= amount
	return true


func _pay_cash(amount: int, why: String) -> void:
	if amount <= 0:
		return
	if world and world.get("trading"):
		world.trading.add_cash(amount, why)
	else:
		local_cash += amount


func _any_switch_online() -> bool:
	for node in nodes:
		if int(node["kind"]) == Sites.Kind.SWITCH and bool(node["online"]):
			return true
	return false


func _switch_near_train() -> int:
	var train := _train()
	if train == null or plan == null:
		return -1
	var metres := float(train.head_metres)
	var best := -1
	var gap := INF
	var length := plan.rail_length()
	for i in nodes.size():
		if int(nodes[i]["kind"]) != Sites.Kind.SWITCH:
			continue
		var d := absf(fposmod(float(nodes[i]["metres"]) - metres + length * 0.5, length) - length * 0.5)
		if d < gap:
			gap = d
			best = i
	return best


func _sync_train() -> void:
	var train := _train()
	if train == null:
		return
	var i := _switch_near_train()
	var powered := true
	if i >= 0:
		powered = bool(nodes[i]["online"])
	elif not _any_switch_online():
		powered = false
	# Only take the freight when a switch is dark, and only give it back if this grid
	# was the one that stranded it. A direct set_grid_powered() still holds.
	if not powered:
		train.set_grid_powered(false)
		_held_train = true
	elif _held_train:
		train.set_grid_powered(true)
		_held_train = false


func _sync_town_feeds() -> void:
	if world == null or world.get("night_lights") == null:
		return
	world.night_lights.refresh()


func _sync_radio_static() -> void:
	radio_static.clear()
	for id: StringName in Places.PLACES:
		radio_static[id] = not town_powered(id)
	if cascade_live and blackout_towns().is_empty() and _any_switch_online():
		cascade_live = false


func _watch_storm() -> void:
	if _storm_wait > 0.0 or zone == null or zone.get("atmosphere") == null:
		return
	var climate = zone.atmosphere.get("climate")
	if climate == null:
		return
	if int(climate.state) != WorldWeather.State.THUNDERSTORM:
		return
	_storm_wait = STORM_EVERY
	storm_hit()


func _watch_train() -> void:
	_sync_train()


func _watch_escort() -> void:
	if not escort or player == null:
		return
	var train := _train()
	if train == null:
		return
	var at: Vector3 = train.get_train_world_pos()
	if player.global_position.distance_to(at if zone == null else zone.to_global(at)) > ESCORT_REACH * 3.0:
		pass


func _raise_ambush() -> void:
	if world == null:
		return
	var raiders := world.get_node_or_null("Raiders")
	var train := _train()
	if raiders == null or train == null:
		return
	var at: Vector3 = train.get_train_world_pos()
	var spot := Vector2(at.x, at.z)
	for squad in raiders.squads:
		squad.focus = spot
		squad.mood = squad.Mood.ALERT


func _bind_poles() -> void:
	if _bound_poles:
		return
	var poles := _poles()
	if poles == null:
		return
	if poles.has_signal("pole_changed") and not poles.pole_changed.is_connected(_on_pole_changed):
		poles.pole_changed.connect(_on_pole_changed)
	_bound_poles = true


func _on_pole_changed(index: int, _state: int) -> void:
	_propagate()
	var poles := _poles()
	if poles == null or index < 0 or index >= poles.poles.size():
		return
	if poles.poles[index]["state"] == poles.State.STANDING:
		return
	cascade_live = true
	cascade_from = "Highway power pole"
	var at: Vector3 = poles.poles[index]["at"]
	last_distress = "CASCADE BLACKOUT  highway pole %d" % index
	if world and world.get("radio"):
		world.radio.forced_alerts = distress_alerts(at)
	_play_at(at, "crack")


func _distress(i: int, why: String) -> void:
	last_distress = "GRID DISTRESS  %s  %s" % [String(nodes[i]["name"]).to_upper(), why.to_upper()]
	if world and world.get("radio"):
		var here := _here()
		world.radio.forced_alerts = distress_alerts(here)
		if world.radio.powered:
			world.radio._refresh_bulletin(true)


func _announce_repair(i: int) -> void:
	_play_at(nodes[i]["at"], "breaker")
	if hud:
		hud.toast("%s online" % nodes[i]["name"], Color("2FBF6A"))
	if _shown and i < views.size():
		WorldStimuli.breaker(_world_of(nodes[i]["at"]), views[i])
	if blackout_towns().size() < Places.PLACES.size():
		cascade_live = cascade_live and not town_powered(nodes[i]["id"])


func _raise(i: int) -> Node3D:
	var node := nodes[i]
	var root: Node3D
	match int(node["kind"]):
		Sites.Kind.SUBSTATION:
			root = Meshes.substation()
		Sites.Kind.REPEATER:
			root = Meshes.repeater()
		Sites.Kind.SWITCH:
			root = Meshes.rail_switch()
		_:
			root = Meshes.market_dock()
	root.name = "GridNode%d" % i
	add_child(root)
	var lamp := Meshes.street_lamp()
	root.add_child(lamp)
	lamp.position = Vector3(0, 3.2, 0)
	var hum := AudioStreamPlayer3D.new()
	hum.name = "Hum"
	hum.stream = Sounds.cue("hum")
	hum.max_distance = 32.0
	hum.unit_size = 8.0
	hum.volume_db = -16.0
	hum.bus = &"Effects" if AudioServer.get_bus_index(&"Effects") >= 0 else &"Master"
	root.add_child(hum)
	root.global_position = _world_of(node["at"])
	return root


func _place_views() -> void:
	for i in mini(views.size(), nodes.size()):
		views[i].global_position = _world_of(nodes[i]["at"])


func _paint_all() -> void:
	for i in mini(views.size(), nodes.size()):
		_paint(i)


func _paint(i: int) -> void:
	var view := views[i]
	var on: bool = nodes[i]["online"]
	_tend_hum(view, on)
	if view.get_meta(&"painted", not on) == on:
		return
	view.set_meta(&"painted", on)
	var beacon := view.find_child("Beacon", true, false) as MeshInstance3D
	var indicator := view.find_child("Indicator", true, false) as MeshInstance3D
	var dock_lamp := view.find_child("DockLamp", true, false) as MeshInstance3D
	Meshes.set_live(beacon, on)
	Meshes.set_live(indicator, on)
	if dock_lamp:
		dock_lamp.material_override = Meshes.paint(Meshes.WARM if on else Meshes.IRON, on)
	var lamp := view.get_node_or_null(^"TownFeed") as OmniLight3D
	if lamp:
		lamp.light_energy = 1.6 if on else 0.0


func _tend_hum(view: Node3D, on: bool) -> void:
	var hum := view.get_node_or_null(^"Hum") as AudioStreamPlayer3D
	if hum:
		var near := player != null and view.global_position.distance_to(player.global_position) < HUM_REACH
		if on and near and DisplayServer.get_name() != "headless":
			if not hum.playing:
				hum.play()
		elif hum.playing:
			hum.stop()


## Every site hums afresh each HUM_ROUND seconds, a few of them each frame.
func _pulse(delta: float) -> void:
	var sites := mini(views.size(), nodes.size())
	_hum_due = minf(_hum_due + delta * sites / HUM_ROUND, sites)
	while _hum_due >= 1.0:
		_hum_due -= 1.0
		_hum_next = (_hum_next + 1) % sites
		var i := _hum_next
		if not bool(nodes[i]["online"]):
			WorldStimuli.silence(views[i])
			continue
		var at := views[i].global_position
		WorldStimuli.sound(WorldStimuli.Kind.HUM, at, HUM_REACH, views[i])
		WorldStimuli.sound(WorldStimuli.Kind.GLOW, at + Vector3.UP * 2.2, GLOW_REACH, views[i])


func _play_at(at: Vector3, named: String) -> void:
	if not _shown or DisplayServer.get_name() == "headless":
		return
	var voice := AudioStreamPlayer3D.new()
	voice.stream = Sounds.cue(named)
	voice.max_distance = 40.0
	voice.bus = &"Effects" if AudioServer.get_bus_index(&"Effects") >= 0 else &"Master"
	add_child(voice)
	voice.global_position = _world_of(at)
	voice.finished.connect(voice.queue_free)
	voice.play()
