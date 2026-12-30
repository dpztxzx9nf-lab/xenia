extends "res://tools/qa_open_world.gd"
## Junk wrecks of the open world, and the rule that no intact prop vehicle is left as scenery.
## godot --headless --path godot res://tools/qa_searchable_wrecks.tscn -- --no-signin

const Ground := preload("res://tools/loot_on_ground.gd")
const Kits := preload("res://scripts/world_gen/poi/poi_kits.gd")
const Wrecks := preload("res://scripts/world_gen/searchable_wrecks.gd")

const INTACT := ["Boats", "Aircraft", "PropCar", "StaticCar", "ParkedCar", "ParkedTruck"]

var wrecks: Wrecks


func _ready() -> void:
	Engine.max_fps = 0
	seed(7)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	wrecks = p.wrecks
	if wrecks == null:
		ok("the world raises junk wrecks", false, "wrecks missing")
		print("DONE fails=", fails)
		get_tree().quit(1)
		return
	wrecks.dice.seed = 3
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(20)
	_check_no_intact_props()
	# Those at the stops along the highways come on top; qa_world_density.gd looks at them.
	var in_places := wrecks.wrecks.filter(func(wreck: Dictionary) -> bool: return wreck["pad"] != &"roadside") if wrecks else []
	ok("the world raises junk wrecks", wrecks != null and in_places.size() == Wrecks.SPOTS.size(), in_places.size())
	for wreck in wrecks.wrecks:
		await _check_wreck(wreck)
	await _check_supplies()
	await _check_respawn()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_no_intact_props() -> void:
	var leftover: PackedStringArray = []
	for pad in p.zone.field.pads:
		if not Kits.SITES.has(pad["id"]):
			continue
		var built: PoiBuilder = Kits.build(p.zone.field, pad)
		for solid in built.solids:
			var named := String(solid["group"])
			if named in INTACT or named.to_lower().contains("boat") or named.to_lower().contains("aircraft"):
				leftover.append("%s:%s" % [pad["id"], named])
	ok("WorldField POIs keep no intact boat or aircraft solids", leftover.is_empty(), leftover)
	var scenery: PackedStringArray = []
	_collect_scenery(p.zone, scenery)
	ok("the streamed world has no intact prop vehicle nodes", scenery.is_empty(), scenery)
	var kits := [
		"res://scripts/world_gen/poi/poi_kit_harbor.gd",
		"res://scripts/world_gen/poi/poi_kit_mesa.gd",
		"res://scripts/world_gen/poi/poi_kit_town.gd",
		"res://scripts/world_gen/poi/poi_kit_mountain.gd",
		"res://scripts/world_gen/world_field_props.gd",
		"res://scripts/world_gen/props/world_prop_layout.gd",
	]
	var painted: PackedStringArray = []
	for path in kits:
		var text := FileAccess.get_file_as_string(path)
		if text.contains("static func boat") or text.contains("static func aircraft") or text.contains("b.group(&\"Boats\")") or text.contains("b.group(&\"Aircraft\")"):
			painted.append(path.get_file())
	ok("POI kits no longer build intact boats or planes", painted.is_empty(), painted)
	ok("every junk wreck is a searchable wreck node", wrecks.wrecks.all(func(wreck: Dictionary) -> bool:
		return String(wreck["node"].name).begins_with("JunkWreck") and wreck["body"] != null))


func _collect_scenery(node: Node, into: PackedStringArray) -> void:
	var named := String(node.name)
	if named in INTACT or named.begins_with("PropCar") or named.begins_with("StaticVehicle"):
		into.append(named)
	for child in node.get_children():
		_collect_scenery(child, into)


func visit(wreck: Dictionary, off := 1.7) -> void:
	put(wreck["spot"] + Basis(Vector3.UP, wreck["yaw"]) * Vector3(0, 0.1, off))
	for i in 90:
		if wreck["grounded"]:
			break
		await get_tree().physics_frame
	if wreck["grounded"]:
		p.player.global_position = wrecks.to_global(wreck["node"].transform * Vector3(0, 0.08, off))
		p.player.velocity = Vector3.ZERO
		p._snap_footing()
	face(wrecks.global_basis * Basis(Vector3.UP, wreck["yaw"]) * Vector3.FORWARD)
	await ticks(12)
	await get_tree().process_frame


func press() -> void:
	Input.action_press("interact")
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release("interact")
	await get_tree().process_frame


## Take whatever the last search left lying here.
func _pick_up() -> void:
	p.logistics.pack.slots.clear()
	await ticks(2)
	for i in 4:
		if not p.logistics.offered().contains("Pick Up"):
			return
		await press()
		await ticks(4)


func named(wreck: Dictionary) -> String:
	return "%s wreck %d" % [wreck["pad"], wreck["id"]]


func _check_wreck(wreck: Dictionary) -> void:
	p.logistics.pack.slots.clear()
	await visit(wreck)
	ok("%s finds its floor" % named(wreck), wreck["grounded"] and wreck["node"].visible, wreck["node"].position - wreck["spot"])
	if not wreck["grounded"]:
		return
	ok("%s looks wrecked, not parked" % named(wreck), wreck["hood"].rotation.x < deg_to_rad(-20.0) and absf(wreck["tilt"]) >= 8.0, [rad_to_deg(wreck["hood"].rotation.x), wreck["tilt"]])
	ok("%s can be walked up to" % named(wreck), p.player.is_on_floor() and p.player.global_position.distance_to(wrecks.to_global(wreck["node"].position)) < 2.8, p.player.global_position.distance_to(wrecks.to_global(wreck["node"].position)))
	await look_for("] Search Wreck")
	ok("%s says Search Wreck" % named(wreck), wrecks.offered().ends_with("] Search Wreck") and wrecks.offered().begins_with("["), wrecks.offered())
	wreck["find"] = Wrecks.Find.AMMO
	p.player.equip_weapon("m4")
	p.player._ammo["m4"]["reserve"] = 20
	await press()
	ok("%s searches on the key" % named(wreck), wreck["searched"], wrecks.hud.toasts())
	await ticks(60)
	Ground.clear(p)  # A gun beside it may have the key.
	# Salvage falls out of it too, and has the key until it is picked up.
	await turn_to(p.logistics.supplies.supplies[-1])
	ok("%s leaves salvage to pick up" % named(wreck), p.logistics.offered().contains("Pick Up"), p.logistics.offered())
	await _pick_up()
	await look_for("] Empty Wreck")
	ok("%s is empty afterwards" % named(wreck), wrecks.offered().ends_with("] Empty Wreck"), wrecks.offered())
	await press()
	ok("%s stays empty when checked again" % named(wreck), wreck["searched"] and "Empty Wreck" in wrecks.hud.toasts(), wrecks.hud.toasts())
	Ground.fill(p, wreck)


func _check_supplies() -> void:
	var wreck: Dictionary = wrecks.wrecks[0]
	await visit(wreck)
	p.player.equip_weapon("m4")
	p.player._ammo["m4"]["reserve"] = 20
	p.player.health = 40.0
	p.player.armor = 0.0
	wreck["find"] = Wrecks.Find.AMMO
	Ground.clear(p)
	wrecks.search(wreck)
	ok("rifle rounds come out of a wreck", Ground.amount(p, "ammo") == 40 and int(p.player._ammo["m4"]["reserve"]) == 20, Ground.amount(p, "ammo"))
	Ground.clear(p)
	Ground.fill(p, wreck)
	wreck["find"] = Wrecks.Find.MEDKIT
	wrecks.search(wreck)
	ok("or a bandage", Ground.amount(p, "bandage") == 1 and p.player.health == 40.0, Ground.amount(p, "bandage"))
	Ground.clear(p)
	Ground.fill(p, wreck)
	wreck["find"] = Wrecks.Find.SCRAP
	var scrap: int = p.trading.scrap
	wrecks.search(wreck)
	ok("or scrap", Ground.amount(p, "scrap") >= 14 and p.trading.scrap == scrap, Ground.amount(p, "scrap"))
	Ground.clear(p)
	Ground.fill(p, wreck)


func _check_respawn() -> void:
	var wreck: Dictionary = wrecks.wrecks[0]
	await visit(wreck)
	await _pick_up()
	wreck["find"] = Wrecks.Find.AMMO
	p.player._ammo["m4"]["reserve"] = 20
	await press()
	ok("searched before the wait", wreck["searched"])
	await _pick_up()
	p.stock.rules.advance(12.0 * 3600.0, [p.zone.to_local(p.player.global_position)])
	await get_tree().create_timer(1.8).timeout
	ok("stays empty for as long as somebody is there", wreck["searched"])
	Ground.fill(p, wreck, 0.5)
	ok("has something in it once somebody has left it there", not wreck["searched"])
	await ticks(6)
	await look_for("Search Wreck")
	ok("and can be searched once more", wrecks.offered().contains("Search Wreck"), wrecks.offered())
