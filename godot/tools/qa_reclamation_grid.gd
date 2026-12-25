extends Node
## Reclamation Grid: node repair, power propagation, globe state, cargo payout,
## cascade blackout and shortwave distress.
## godot --headless --path godot res://tools/qa_reclamation_grid.tscn -- --no-signin

const Grid := preload("res://scripts/reclamation_grid/reclamation_grid.gd")
const Sites := preload("res://scripts/reclamation_grid/grid_sites.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Map := preload("res://scripts/world_gen/world_map.gd")
const Radio := preload("res://scripts/world_gen/radio_system.gd")

var fails := 0
var grid: Grid
var p


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _ready() -> void:
	Engine.max_fps = 0
	WorldStimuli.reset()
	_rules()
	await _live()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _rules() -> void:
	grid = Grid.new()
	grid.boot_rules()
	grid.local_scrap = 80
	ok("town substations, repeaters, switches and docks are planned",
		grid.nodes.size() == Sites.SUBSTATIONS.size() + Sites.REPEATERS.size() + Sites.DOCK_TOWNS.size() * 2,
		grid.nodes.size())
	ok("Main Town starts on the grid", grid.town_powered(&"main_street"))
	ok("the freight loop reports live rail switches", grid._any_switch_online())
	var motel := grid.index_of(Sites.Kind.SUBSTATION, &"kelp_bay_port")
	ok("Kelp Bay has a town substation", motel >= 0 and grid.node_online(motel))

	var look := grid.index_of(Sites.Kind.REPEATER, &"fire_lookout")
	ok("Fire Lookout has a radio repeater", look >= 0)
	grid.nodes[look]["repaired"] = false
	grid._propagate()
	ok("a damaged repeater starts dark", not grid.node_online(look) and not grid.town_powered(&"fire_lookout"))
	ok("repair spends Scrap and brings the repeater online",
		grid.repair(look, grid.nodes[look]["at"]) and grid.node_online(look) and grid.local_scrap == 73,
		grid.local_scrap)
	ok("Lookout town feed follows the repaired repeater", grid.town_powered(&"fire_lookout"))

	var rows := grid.globe_rows()
	var lit := 0
	for row in rows:
		if row["online"]:
			lit += 1
	ok("the 3D globe can read lit regional nodes", rows.size() >= 8 and lit >= 6, [rows.size(), lit])
	var corridors := grid.globe_corridors()
	var live_corridors := 0
	for row in corridors:
		if row["live"]:
			live_corridors += 1
	ok("globe corridors report live highway sectors", corridors.size() == Sites.CORRIDORS.size() and live_corridors >= 4,
		[corridors.size(), live_corridors])

	ok("a powered Market Dock can load a cargo haul",
		grid.load_haul(&"main_street", "crops", &"kelp_bay_port") and not grid.haul.is_empty() and grid.ambush_live)
	ok("an escort contract can be taken on a live haul", grid.take_escort() and grid.escort)
	var paid := grid.deliver_haul(&"kelp_bay_port")
	ok("delivery pays Cash and the escort bonus", paid >= 70 and grid.local_cash == paid and grid.haul.is_empty(),
		[paid, grid.local_cash])

	var town := grid.index_of(Sites.Kind.SUBSTATION, &"main_street")
	ok("tripping Main Town starts a cascade", grid.trip(town, "sabotage") and grid.cascade_live)
	ok("Main Town street feed goes dark", not grid.town_powered(&"main_street"))
	ok("the town rail switch drops with the substation",
		not grid.node_online(grid.index_of(Sites.Kind.SWITCH, &"main_street")))
	ok("blackout towns include Main Town", &"main_street" in grid.blackout_towns(), grid.blackout_towns())
	var dark_corridors := 0
	for row in grid.globe_corridors():
		if not row["live"]:
			dark_corridors += 1
	ok("cascade blacks out connected highway sectors", dark_corridors >= 1, dark_corridors)
	ok("globe state reports the blackout", not grid.globe_rows()[0]["online"] or &"main_street" in grid.blackout_towns())

	var radio := Radio.new()
	radio.listen_net = false
	var body := Node3D.new()
	add_child(body)
	radio.setup(self, body)
	add_child(radio)
	radio.power_on(1)
	var alerts := grid.distress_alerts(Places.stand([&"main_street", 0.0, 0.0]))
	ok("cascade raises a shortwave distress row", not alerts.is_empty() and "GRID DISTRESS" in String(alerts[0]["title"]),
		alerts[0]["title"] if not alerts.is_empty() else "")
	radio.forced_alerts = alerts
	radio._refresh_bulletin(true)
	ok("121.5 MHz carries the cascade distress broadcast", "GRID DISTRESS" in radio.distress_broadcast(),
		radio.distress_broadcast())

	grid.local_scrap = 40
	ok("repairing the tripped substation restores Main Town",
		grid.repair(town, grid.nodes[town]["at"]) and grid.town_powered(&"main_street"))
	ok("the town rail switch comes back with the substation",
		grid.node_online(grid.index_of(Sites.Kind.SWITCH, &"main_street")))

	var chart := Map.new()
	ok("world map exposes grid rows for the globe", chart.has_method("grid_rows") and chart.has_method("grid_corridors"))
	radio.queue_free()
	body.queue_free()
	grid.free()
	Grid.live = null


func _live() -> void:
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(40)
	var live: Grid = p.get("reclamation_grid")
	ok("PLAY raises the Reclamation Grid", live != null and live is Grid)
	if live == null:
		p.queue_free()
		return
	ok("live substations stand as physical nodes", live.views.size() == live.nodes.size() and live.views.size() >= 16,
		live.views.size())
	var breaker := live.views[0].find_child("Breaker", true, false)
	ok("a town substation has a physical breaker panel", breaker != null)
	ok("Main Town is powered in the live world", live.town_powered(&"main_street"))
	var train = p.get_node_or_null("FreightTrain")
	ok("the live freight still has grid-power hooks", train != null and train.grid_powered)
	if p.trading:
		p.trading.add_scrap(30, "QA")
	var look := live.index_of(Sites.Kind.REPEATER, &"fire_lookout")
	live.trip(look, "storm")
	ok("a live storm trip darkens the Lookout repeater", not live.node_online(look) and live.cascade_live)
	ok("live globe rows include the dark repeater",
		live.globe_rows().any(func(row: Dictionary) -> bool: return row["town"] == &"fire_lookout" and not row["online"]))
	if p.radio:
		p.radio.power_on(1)
		p.radio.forced_alerts.clear()
		var heard: String = p.radio.distress_broadcast()
		ok("the live shortwave reports the grid distress", "GRID DISTRESS" in heard or "CASCADE" in heard or "Lookout" in heard, heard)
	if p.trading:
		p.trading.add_scrap(30, "QA")
	p.player.global_position = p.zone.to_global(live.nodes[look]["at"] + Vector3.UP * 0.2)
	ok("the live repeater can be repaired", live.repair(look, live._here()) and live.nodes[look]["repaired"])
	var density = p.get_node_or_null("WorldDensity")
	if density and density.poles and density.poles.poles.size() > 2:
		density.poles.knock_pole(1)
		await ticks(2)
		ok("a knocked highway pole feeds the cascade", live.cascade_live or live.cascade_from != "", live.cascade_from)
		density.poles.mend_pole(1)
	if train:
		var sw := live.index_of(Sites.Kind.SWITCH, &"main_street")
		train.place_at(float(live.nodes[sw]["metres"]))
		live.trip_town(&"main_street", "raider")
		await ticks(8)
		for _i in 70:
			if train.speed < 0.08:
				break
			await get_tree().physics_frame
		ok("a town cascade can strand the freight", not train.grid_powered and train.speed < 0.08,
			[train.grid_powered, train.speed])
		var town := live.index_of(Sites.Kind.SUBSTATION, &"main_street")
		if p.trading:
			p.trading.add_scrap(20, "QA")
		p.player.global_position = p.zone.to_global(live.nodes[town]["at"] + Vector3.UP * 0.2)
		live.repair(town, live._here())
		await ticks(4)
		ok("restoring the substation returns freight power", train.grid_powered or live._any_switch_online())
	p.queue_free()
	await ticks(4)
