extends "res://tools/qa_core_loop.gd"
## The gadgets are things that are found: nobody has one from the start, each works only for whoever
## carries it, the wheel shows no others, and whoever dies leaves them in their kit.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_field_gear.tscn -- --no-signin
##
## Everything it saves goes into files of its own, which it removes again.

const Gear := preload("res://scripts/field_gear/field_gear.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const Goods := preload("res://scripts/world_gen/interactive_props/logistics_meshes.gd")
const Loose := preload("res://scripts/world_gen/interactive_props/logistics_supplies.gd")
const Stalls := preload("res://scripts/trade/stalls.gd")
const Bag := preload("res://scripts/trade/trade_bag.gd")
const Drops := preload("res://scripts/world_gen/supply_drops/drop_loot.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const Interiors := preload("res://scripts/world_gen/poi_interiors/interior_loot.gd")

const GADGETS: Array[String] = [Gear.GRAPPLE, Gear.DRONE, Gear.RADIO, Gear.ROD, Gear.CHUTE, Gear.SIEGE, Gear.FLARE, Gear.NOISE]


func _ready() -> void:
	Engine.max_fps = 0
	_clean_up()
	Career.use_qa_account(CAREER)
	WeaponBuild._path = BUILDS
	WeaponBuild._load()
	for id: String in SAVES:
		SAVES[id].path = _file(id)
	SkillTrees.save_override = SKILLS
	_check_tables()
	await _start()
	await _check_start()
	await _check_keys_say_where()
	await _check_grapple()
	await _check_drone()
	await _check_radio()
	await _check_flares()
	await _check_rod()
	await _check_siege_and_chute()
	await _check_decoys()
	await _check_wheel()
	await _check_pack_and_save()
	await _check_death()
	p.queue_free()
	await ticks(3)
	_clean_up()
	print("%s  qa_field_gear  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _wheel() -> CanvasLayer:
	return p.hud.wheel


func _air() -> Node:
	return p.get_node(^"AerialGear")


func _siege() -> Node:
	return p.get_node(^"SiegeTactics")


func _empty() -> void:
	p.logistics.pack.slots.clear()
	p.logistics._changed()


func _said(what: String) -> bool:
	return Array(p.logistics.hud.toasts() + p.get_node(^"SiegeTactics").hud.toasts()).any(func(line: String) -> bool: return what in line)


func _check_tables() -> void:
	for id in GADGETS + [Gear.WRECK]:
		ok("%s is an item with a name, a shape and a picture" % id, Trunk.ITEMS.has(id) and Goods.mesh_of(id) != Goods.mesh_of("repair_kit") and ResourceLoader.exists("res://assets/icons/items/%s.png" % id))
		ok("%s can lie in a loot pile online" % id, Drops.clean([id, 1, ""]).size() > 0, Drops.clean([id, 1, ""]))
	for id in GADGETS:
		if id != Gear.NOISE:
			ok("%s is on a shelf" % id, Bag.PACK.get(id, 0) > 0 and Bag.WHAT_FOR.has(id) and Stalls.ALL.values().any(func(stall: Dictionary) -> bool: return stall["shelf"].has("pack:" + id)))
	# Where they turn up, over many searches.
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var found := {}
	for where: Array in [[&"gear_locker", &"city_police"], [&"tool_chest", &"city_hardware"], [&"supply_crate", &"cove_chandler"], [&"armory_case", &"station"], [&"gear_locker", &"city_fire"], [&"supply_crate", &"city_hardware"], [&"gear_locker", &""]]:
		for i in 400:
			for row: Array in Gear.roll(where[0], where[1], dice):
				found[row[0]] = found.get(row[0], 0) + 1
	for id in GADGETS:
		ok("%s is found in buildings" % id, found.get(id, 0) > 0, found)
	for style: StringName in Gear.BOXES:
		ok("%s is a container there is" % style, Interiors.FINDS.has(style))
	for room: StringName in Gear.ROOMS:
		for style: StringName in Gear.ROOMS[room]:
			ok("%s in %s too" % [style, room], Interiors.FINDS.has(style))
	for id: String in [Gear.ROD, Gear.RADIO, Gear.GRAPPLE, Gear.CHUTE, Gear.SIEGE, Gear.FLARE]:
		ok("%s lies somewhere outdoors" % id, Loose.SPOTS.any(func(row: Array) -> bool: return row[0] == id))


func _check_start() -> void:
	for id in GADGETS:
		ok("nobody starts with a %s" % id, Gear.count(p, id) == 0)
	ok("but everybody has a flashlight", p.field_kit.can_use())
	p.field_kit.toggle()
	ok("and it works", p.field_kit.on)
	p.field_kit.toggle()
	await ticks(2)


func _check_keys_say_where() -> void:
	put(_surface())
	await ticks(30)
	for row: Array in [[KEY_U, Gear.GRAPPLE], [KEY_N, Gear.RADIO], [p.field_kit.flare_key(), Gear.FLARE], [KEY_L, Gear.SIEGE]]:
		await key(row[0])
		await ticks(2)
		ok("pressing for a %s says where to find one" % row[1], _said(Gear.where(row[1])), p.logistics.hud.toasts())
	await key(KEY_X)
	await ticks(2)
	ok("no drone goes up", not is_instance_valid(_air().drone))
	ok("no radio plays", not p.radio.powered)
	ok("no flare flies", p.field_kit.flare_wait <= 0.0)
	ok("no siege kit in hand", _siege().kit == "")
	ok("no rod comes out", not p.fishing.take_out())
	ok("no parachute opens", not _air().parachute.can_open())


func _check_grapple() -> void:
	ok("no grapple on the belt", not p.player.grapple.is_owned() and not p.player.grapple.can_use())
	Gear.give(p, Gear.GRAPPLE)
	ok("a grapple in the pack is one on the belt", p.player.grapple.is_owned() and p.player.grapple.can_use())
	_empty()
	ok("and gone with it", not p.player.grapple.is_owned())
	await ticks(1)


func _check_drone() -> void:
	var air := _air()
	ok("no drone, no plate for it", air._pill_text() == "", air._pill_text())
	Gear.give(p, Gear.DRONE)
	await ticks(20)
	air.press_drone()
	await ticks(20)
	ok("the drone goes up", is_instance_valid(air.drone))
	air.recall()
	air._wreck()
	await ticks(4)
	ok("shot down it is a broken one in the pack", Gear.count(p, Gear.DRONE) == 0 and Gear.count(p, Gear.WRECK) == 1 and air.broken)
	Gear.give(p, Gear.DRONE)
	air.battery = 1.0
	air.press_drone()
	await ticks(20)
	ok("another one that is found goes up whole", is_instance_valid(air.drone) and air.drone.health == air.Drone.HEALTH)
	air.recall()
	air._clear_drone()
	p.logistics.pack.spend(Gear.DRONE)
	await ticks(4)
	p.trading.add_scrap(200) if p.trading.has_method("add_scrap") else p.trading.set("scrap", 200)
	ok("scrap mends it", air.rebuild() and Gear.count(p, Gear.DRONE) == 1 and Gear.count(p, Gear.WRECK) == 0 and not air.broken)
	air.press_drone()
	await ticks(10)
	var up := is_instance_valid(air.drone)
	_empty()
	await ticks(4)
	ok("lost while it was up, it is gone from the sky", up and not is_instance_valid(air.drone) and not p.player.chat_controls_locked)


func _check_radio() -> void:
	Gear.give(p, Gear.RADIO)
	await key(KEY_N)
	await ticks(4)
	ok("the radio switches on", p.radio.powered)
	_empty()
	await ticks(4)
	ok("and falls silent when it is gone", not p.radio.powered)


func _check_flares() -> void:
	Gear.give(p, Gear.FLARE, 2)
	ok("a flare is thrown", p.field_kit.throw_flare() != null and Gear.count(p, Gear.FLARE) == 1)
	p.field_kit.flare_wait = 0.0
	ok("and another", p.field_kit.throw_flare() != null and Gear.count(p, Gear.FLARE) == 0)
	p.field_kit.flare_wait = 0.0
	ok("then there are none", p.field_kit.throw_flare() == null)
	await ticks(1)


func _check_rod() -> void:
	Gear.give(p, Gear.ROD)
	await ticks(30)
	ok("the rod comes out", p.fishing.take_out(), [p.fishing.may_fish(), p.fishing.phase])
	_empty()
	await ticks(4)
	ok("and is put away when it is gone", p.fishing.phase == p.fishing.Phase.AWAY)


func _check_siege_and_chute() -> void:
	Gear.give(p, Gear.SIEGE)
	await ticks(30)
	await key(KEY_L)
	await ticks(4)
	ok("the siege kit comes out", _siege().kit != "")
	_empty()
	await ticks(4)
	ok("and is put away when it is gone", _siege().kit == "")
	put(_surface() + Vector3.UP * 60.0)
	p.player.velocity = Vector3.DOWN * 14.0
	await ticks(6)
	var chute: Node = _chute()
	ok("no parachute, no canopy", chute != null and not chute.can_open())
	Gear.give(p, Gear.CHUTE)
	ok("with one it opens", chute != null and chute.can_open(), p.player.velocity)
	_empty()
	put(_surface())
	p.player.velocity = Vector3.ZERO
	await ticks(40)


func _chute() -> Node:
	return _air().parachute


func _check_decoys() -> void:
	var decoys: Node = p.stealth.decoys
	ok("empty pockets at first", decoys._first_held() == "", decoys.counts)
	decoys.give("noisemaker", 2)
	ok("noisemakers are in the pack", Gear.count(p, Gear.NOISE) == 2 and decoys.count_of("noisemaker") == 2)
	decoys.selected = "noisemaker"
	decoys.throw_now()
	ok("and run out", Gear.count(p, Gear.NOISE) == 1, decoys.count_of("noisemaker"))
	_empty()
	await ticks(1)


func _check_wheel() -> void:
	p.trading.set("scrap", 0)
	_wheel().open(KEY_X)
	ok("the wheel shows only the flashlight to who has nothing", not _wheel().items.any(func(id: String) -> bool: return id in ["grapple", "drone", "radio", "flare", "rod", "whistle"]) and "flashlight" in _wheel().items, _wheel().items)
	_wheel().point(Vector2.from_angle(_wheel()._angle(0)))
	ok("and it can be chosen", _wheel().at == 0)
	await ticks(3)
	_wheel().close(false)
	for id: String in [Gear.GRAPPLE, Gear.DRONE, Gear.RADIO, Gear.ROD, Gear.FLARE]:
		Gear.give(p, id)
	_wheel().open(KEY_X)
	ok("and everything to who has it", ["grapple", "drone", "radio", "flare", "rod"].all(func(id: String) -> bool: return id in _wheel().items), _wheel().items)
	for i in _wheel().items.size():
		_wheel().point(Vector2.from_angle(_wheel()._angle(i)))
		if _wheel().at != i:
			ok("slice %d answers to its way" % i, false, _wheel().at)
	await ticks(3)
	_wheel().close(false)
	_empty()


func _check_pack_and_save() -> void:
	for id in GADGETS:
		Gear.give(p, id)
	ok("each takes one slot", p.logistics.pack.used() == GADGETS.size(), p.logistics.pack.used())
	var other := Trunk.new(24)
	other.load_rows(JSON.parse_string(JSON.stringify(p.logistics.pack.pack_rows())))
	ok("they are saved and come back", GADGETS.all(func(id: String) -> bool: return other.count(id) == 1), other.slots)
	await ticks(1)


func _check_death() -> void:
	p.stealth.decoys.give("rock")
	p.player.take_damage(9999.0)
	for i in 900:
		await ticks(1)
		if GADGETS.all(func(id: String) -> bool: return Gear.count(p, id) == 0):
			break
	ok("whoever dies loses every gadget", GADGETS.all(func(id: String) -> bool: return Gear.count(p, id) == 0), p.logistics.pack.slots.slice(0, 9))
	ok("and what was in the pockets", p.stealth.decoys._first_held() == "")
	ok("they lie in the kit that is left behind", GADGETS.all(func(id: String) -> bool: return "\"%s\"" % id in JSON.stringify(p.dropped_kits._rows)), JSON.stringify(p.dropped_kits._rows).left(600))
