extends "res://tools/qa_bullet_flight.gd"
## Hollow points, armor-piercing and subsonic rounds and slugs: what each does to infected, vests,
## raiders and cover, how they get into a gun and out of it again, and where they are found.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_ammo_types.tscn -- --no-signin

const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const Logistics := preload("res://scripts/vehicles/vehicle_logistics.gd")
const TradeBag := preload("res://scripts/trade/trade_bag.gd")
const Stalls := preload("res://scripts/trade/stalls.gd")
const GroupTrade := preload("res://scripts/settlements/group_trade.gd")
const RaiderNpc := preload("res://scripts/raiders/raider_npc.gd")
const Server := preload("res://scripts/dedicated_server.gd")

var pack: RefCounted


func _ready() -> void:
	Engine.max_fps = 0
	seed(7)
	_check_table()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for group in p._packs:
		group["rest"] = 99999.0
	clear_all()
	brawl = p.player.brawl
	me = p.player
	me.rounds_landed.connect(func(from: Vector3, ends: Array) -> void: landed.append([from, ends, Engine.get_physics_frames()]))
	await field()
	pack = p.logistics.pack
	pack.slots.clear()
	await _check_harm()
	await _check_through()
	await _check_loading()
	await _check_single()
	await _check_put_away()
	_check_places()
	await _check_online()
	_check_time()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func item(kind: String, round: String) -> String:
	return AmmoTypes.item_of(kind, round)


func _check_table() -> void:
	for it: String in AmmoTypes.all():
		ok("%s is an item for the pack" % it, Trunk.ITEMS.has(it) and Trunk.checked({"id": it, "n": 999})["n"] == Trunk.ITEMS[it]["stack"])
		ok("%s has a picture" % it, load("res://scripts/hud/glass.gd").picture(it) != null)
		ok("%s is worth something in trade" % it, float(TradeBag.describe("pack:" + it).get("worth", 0.0)) > 0.0 and TradeBag.category("pack:" + it) == "ammo")
		ok("%s is fired by some gun" % it, not AmmoTypes.guns_for(it, Weapons.ORDER.filter(func(k: String) -> bool: return k != "")).is_empty())
	for kind in Weapons.ORDER:
		for round: String in AmmoTypes.kinds(kind):
			var load := AmmoTypes.load_of(kind, round)
			ok("%s with %s is on where its sights say" % [kind, round], absf(Rounds.rise_at(load, load[2])) < 0.001)
			ok("%s with %s keeps its name" % [kind, round], AmmoTypes.gun(kind, round)["label"] == Weapons.spec(kind)["label"] and AmmoTypes.gun(kind, round)["round"] == round)
	ok("a subsonic round stays under the speed of sound", Rounds.muzzle_speed(AmmoTypes.load_of("ak", "sub")) < Rounds.SOUND)
	ok("a gun that is slow as it comes needs none", "sub" not in AmmoTypes.kinds("honeybadger") and "sub" in AmmoTypes.kinds("rattler"))
	ok("those two share the others", item("honeybadger", "ap") == item("rattler", "ap"))
	ok("the KSG keeps its own slugs", AmmoTypes.kinds("ksg").is_empty())
	ok("a crossbow has none", AmmoTypes.kinds("crossbow").is_empty() and AmmoTypes.kinds("").is_empty())
	ok("nonsense over the wire is an ordinary round", AmmoTypes.in_code("x") == "" and AmmoTypes.in_code(NAN) == "" and AmmoTypes.in_code(-4) == "")
	for round: String in AmmoTypes.TYPES:
		ok("%s goes over the wire and back" % round, AmmoTypes.in_code(AmmoTypes.code(round)) == round)


func send(kind: String, round: String, from: Vector3, dir := Vector3.RIGHT) -> void:
	me.weapon = kind
	landed.clear()
	me._send_rounds(AmmoTypes.gun(kind, round), AmmoTypes.load_of(kind, round), from, [dir] as Array[Vector3], 0.0, from, 0.0)
	await settle()


func harm(kind: String, round: String, up := 1.15) -> float:
	clear_zombies()
	var from := high()
	var zombie: CharacterBody3D = await floating(from, 8.0)
	await ticks(2)
	var to: Vector3 = zombie.global_position + Vector3.UP * up
	await send(kind, round, from, (to + Vector3.UP * 0.02 - from).normalized())
	return 60.0 - zombie.health


func _check_harm() -> void:
	for kind: String in ["glock", "m4"]:
		var plain := await harm(kind, "")
		var hp := await harm(kind, "hp")
		var ap := await harm(kind, "ap")
		print("     %s to the chest: plain %.2f  hp %.2f  ap %.2f" % [kind, plain, hp, ap])
		ok("%s: hollow points hurt infected most" % kind, hp > plain * 1.25 and hp < plain * 1.45)
		ok("%s: armor-piercing hurts them least" % kind, ap < plain * 0.95 and ap > plain * 0.75)
	# Sums on a body in a vest, without the luck of where a round lands on it.
	clear_zombies()
	while Gear.outfit_for(_next + 1) != Gear.Outfit.POLICE:
		_next += 1
	var zombie := dummy(8.0, 0, Variants.ARMORED)
	await ticks(3)
	var vest := {}
	for round: String in ["", "hp", "ap", "sub"]:
		zombie.hit_by = "m4"
		zombie.hit_round = round
		vest[round] = zombie.after_armor(1.0, Zombie.Zone.VEST)
	print("     through a police vest: ", vest)
	ok("a vest stops hollow points even more", vest["hp"] < vest[""] * 0.6)
	ok("and armor-piercing not at all", is_equal_approx(vest["ap"], 1.0) and vest[""] < 0.5)
	zombie.hit_by = "crowbar"
	ok("the next blow is not a bullet any more", zombie.hit_round == "")
	zombie.hit_by = "bolt"
	zombie.hit_round = "hp"
	ok("hollow points from a long rifle no longer pierce", zombie.after_armor(1.0, Zombie.Zone.VEST) < 0.5)
	clear_zombies()
	# On those who shoot back. Only the sum is asked for, so a stand-in will do.
	var dealt := {}
	for round: String in ["", "hp", "ap"]:
		var man := StandIn.new()
		man.add_to_group("raiders")
		add_child(man)
		me.weapon = "m4"
		me._round_kind = round
		var told: Callable = me.match_hit
		me.match_hit = Callable()
		me._hurt_combat_target(man, 1.0)
		me.match_hit = told
		me._round_kind = ""
		dealt[round] = man.took
		man.queue_free()
	print("     a raider: ", dealt)
	ok("armor-piercing is for raiders", dealt["ap"] > dealt[""] * 1.4 and dealt["hp"] < dealt[""] * 0.75)


class StandIn extends Node3D:
	var took := 0.0
	var dead := false
	func take_hit(amount: float, _zone := 0) -> bool:
		took += amount
		return false


func _check_through() -> void:
	# Three in a row.
	for round: String in ["", "ap"]:
		clear_zombies()
		var from := high()
		var row: Array = []
		for away: float in [4.0, 5.2, 6.4, 7.6]:
			var one := dummy(away)
			one.health = 60.0
			one.set_physics_process(false)
			row.append([one, away])
		await ticks(3)
		for each: Array in row:
			each[0].global_position = from + Vector3(each[1], -1.15, 0.0)
			each[0].reset_physics_interpolation()
		await ticks(3)
		await send("m4", round, from)
		var hurt := row.map(func(each: Array) -> float: return 60.0 - each[0].health)
		print("     four in a row with '%s': %s" % [round, hurt])
		if round == "":
			ok("an ordinary round stops in the first", hurt[0] > 0.0 and hurt[1] == 0.0)
		else:
			ok("armor-piercing goes through two and ends in the third", hurt[0] > 0.0 and hurt[1] > 0.0 and hurt[2] > 0.0 and hurt[3] == 0.0)
			ok("weaker each time", hurt[1] < hurt[0] and hurt[2] < hurt[1])
	clear_zombies()
	var thick := {}
	for round: String in ["hp", "", "ap"]:
		thick[round] = 0
		for cm in range(4, 120, 4):
			var from := high()
			var board := slab(from, 10.0, "wood", cm * 0.01)
			await ticks(2)
			await send("glock", round, from)
			var past: bool = landed[0][1][0].x - from.x > 11.5
			board.queue_free()
			await ticks(1)
			if not past:
				break
			thick[round] = cm
	print("     a pistol goes through so many cm of wood: ", thick)
	ok("hollow points stop early, armor-piercing late", thick["hp"] < thick[""] and thick[""] < thick["ap"], thick)
	# Two boards that are too much together still are with somebody in between.
	var ends: Array[float] = []
	for between: bool in [false, true]:
		clear_zombies()
		var from := high()
		if between:
			var one := dummy(4.0)
			one.health = 60.0
			one.set_physics_process(false)
			await ticks(3)
			one.global_position = from + Vector3(3.2, -1.15, 0.0)
			one.reset_physics_interpolation()
		var boards := [slab(from, 2.0, "wood", thick["ap"] * 0.006), slab(from, 4.4, "wood", thick["ap"] * 0.006)]
		await ticks(3)
		await send("glock", "ap", from)
		ends.append(landed[0][1][-1].x - from.x)
		if between:
			ok("the one between two boards is hit", get_tree().get_nodes_in_group("zombies").any(func(it: Node) -> bool: return it.health < 60.0))
		for board: Node in boards:
			board.queue_free()
		await ticks(1)
	ok("the second board stops it either way", ends.all(func(x: float) -> bool: return x < 4.6), ends)
	clear_zombies()


func give(kind: String, others := true) -> void:
	await field()
	if others:
		me.lose_special()
		pack.slots.clear()
	me.give_weapon(kind)
	me.equip_weapon(kind)
	me.picked.clear()
	await ticks(60)


func press_action(action: String) -> void:
	var press := InputEventAction.new()
	press.action = action
	press.pressed = true
	Input.action_press(action)
	me._unhandled_input(press)
	await ticks(2)
	Input.action_release(action)
	await ticks(1)


func loaded() -> void:
	await until(func() -> bool: return not me._reloading, 12.0)
	await ticks(2)


func bag_of(kind: String) -> Dictionary:
	return me._ammo[kind]


func aim(on: bool) -> void:
	if on:
		Input.action_press("weapon_aim")
	else:
		Input.action_release("weapon_aim")
	await ticks(20)


func _check_loading() -> void:
	await give("m4")
	var full: int = me.mag_capacity("m4")
	var spare := int(bag_of("m4")["reserve"])
	await aim(true)
	await press_action("reload")
	ok("with nothing else in the pack, aiming changes nothing", not me._reloading and me.round_choices("m4") == ([""] as Array[String]))
	pack.add(item("m4", "hp"), 40)
	pack.add(item("m4", "ap"), 10)
	p.hud.kit.bag.sync()
	ok("the gun knows what there is", me.round_choices("m4") == (["", "hp", "ap"] as Array[String]), me.round_choices("m4"))
	await aim(false)
	await press_action("reload")
	ok("a tap without aiming is an ordinary reload", not me._reloading and me.picked.get("m4", "") == "")
	await aim(true)
	await press_action("reload")
	ok("aim and reload starts on the next kind", me._reloading and me.picked["m4"] == "hp")
	ok("until it is done the old ones are in", me.loaded_round() == "" and bag_of("m4")["mag"] == full)
	await aim(false)
	await loaded()
	ok("then the magazine is hollow points", me.loaded_round() == "hp" and bag_of("m4")["mag"] == full, bag_of("m4"))
	ok("the old ones went back to the others", bag_of("m4")["reserve"] == spare + full)
	ok("and the pack has that many fewer", pack.count(item("m4", "hp")) == 40 - full)
	ok("the screen counts what goes in next", me.ammo_text() == "%d / %d" % [full, 40 - full], me.ammo_text())
	ok("the gun fires them", me.loaded_gun()["round"] == "hp" and me.loaded_gun()["damage"] == Weapons.spec("m4")["damage"])
	attack(true)
	await ticks(20)
	attack(false)
	await ticks(20)
	var shot := full - int(bag_of("m4")["mag"])
	ok("shots come out of the magazine", shot > 0)
	await press_action("reload")
	await loaded()
	ok("a reload tops them up with the same", me.loaded_round() == "hp" and pack.count(item("m4", "hp")) == maxi(0, 40 - full - shot) and bag_of("m4")["reserve"] == spare + full)
	# The next ones, of which there are few.
	await aim(true)
	await press_action("reload")
	await aim(false)
	await loaded()
	ok("then armor-piercing, as many as there are", me.loaded_round() == "ap" and bag_of("m4")["mag"] == 10, bag_of("m4"))
	ok("and no hollow point is lost", pack.count(item("m4", "hp")) == 40 - shot, pack.count(item("m4", "hp")))
	await press_action("reload")
	ok("with no more of them, reload leaves them in", not me._reloading and me.empty_gun() == "")
	bag_of("m4")["mag"] = 0
	ok("empty, there is something to load", me.empty_gun() == "reload")
	await press_action("reload")
	await loaded()
	ok("and that is the ordinary ones", me.loaded_round() == "" and bag_of("m4")["mag"] == full, bag_of("m4"))
	# Nothing ordinary left: better than an empty gun.
	bag_of("m4")["mag"] = 0
	bag_of("m4")["reserve"] = 0
	me._share_rounds()
	await press_action("reload")
	await loaded()
	ok("without ordinary ones it takes what there is", me.loaded_round() == "hp", bag_of("m4"))
	# From the backpack.
	bag_of("m4")["reserve"] = 90
	me.pick_round("m4", "")
	await loaded()
	var at: int = pack.find(item("m4", "hp"))
	ok("the backpack loads them too", p.logistics.use_item(pack, at) and me._reloading)
	await loaded()
	ok("and they are in", me.loaded_round() == "hp")
	# In the middle of a reload.
	me.pick_round("m4", "")
	await ticks(10)
	me.pick_round("m4", "hp")
	ok("changing back while it is under way is no reload at all", not me._reloading or me._loading == "hp")
	await loaded()
	ok("with nothing lost", me.loaded_round() == "hp" and pack.count(item("m4", "hp")) + int(bag_of("m4")["mag"]) == 40 - shot)
	# What is in it when the game is closed.
	DevMode.save()
	DevMode._loaded = false
	ok("the save knows what is in it", DevMode.special_in("m4") == ["hp", int(bag_of("m4")["mag"])], DevMode.special_in("m4"))
	var n := int(bag_of("m4")["mag"])
	me._ammo.erase("m4")
	me._ensure_ammo("m4")
	ok("and so does the gun the next time", me.loaded_round("m4") == "hp" and bag_of("m4")["mag"] == n)
	# Closed at any moment, no round is both in the gun and in the pack the next time.
	GunParts._settle("m4", ["short_mag"])
	var short := int(bag_of("m4")["mag"])
	ok("a smaller magazine is saved with what it holds", short < n and on_file("m4") == ["hp", short], [n, short, on_file("m4")])
	GunParts._settle("m4", [])
	me.pick_round("m4", "")
	await loaded()
	ok("ordinary rounds in, and the file has no special ones left in the gun", me.loaded_round("m4") == "" and on_file("m4") == [], on_file("m4"))
	me.pick_round("m4", "hp")
	await loaded()
	n = int(bag_of("m4")["mag"])
	me._shoot(me.loaded_gun())
	DevMode.save_special()
	ok("what was fired is gone on the way out", on_file("m4") == ["hp", n - 1], on_file("m4"))
	# A match has none of it.
	me.in_match = true
	ok("in a match there is no choice", me.round_choices("m4").size() == 1)
	me.in_match = false


## What a restart would find in this gun.
func on_file(kind: String) -> Array:
	var file := ConfigFile.new()
	file.load(DevMode.SAVE_PATH)
	return file.get_value("loadout", "special", {}).get(kind, [])


func _check_single() -> void:
	await give("mossberg")
	var full: int = me.mag_capacity("mossberg")
	pack.add(item("mossberg", "slug"), 4)
	bag_of("mossberg")["mag"] = 3
	var spare := int(bag_of("mossberg")["reserve"])
	await aim(true)
	await press_action("reload")
	await aim(false)
	await ticks(2)
	ok("the shells stay in until the first slug", me.loaded_round() == "" and bag_of("mossberg")["mag"] == 3)
	await loaded()
	ok("four slugs, one by one", me.loaded_round() == "slug" and bag_of("mossberg")["mag"] == 4 and pack.count(item("mossberg", "slug")) == 0, bag_of("mossberg"))
	ok("the buckshot is back with the rest", bag_of("mossberg")["reserve"] == spare + 3)
	var gun: Dictionary = me.loaded_gun()
	ok("a slug is one heavy ball", gun["pellets"] == 1 and gun["damage"] > 2.0 and me.reticle_spread() < 0.02, gun["damage"])
	landed.clear()
	me._shoot(gun)
	await settle()
	ok("and flies as one", landed.size() == 1 and landed[0][1].size() == 1)
	me.pick_round("mossberg", "")
	await loaded()
	ok("out again, none is lost", pack.count(item("mossberg", "slug")) == 3 and bag_of("mossberg")["mag"] == full, pack.count(item("mossberg", "slug")))


func load_up(kind: String, round: String, n: int) -> void:
	await give(kind)
	pack.add(item(kind, round), n)
	me.pick_round(kind, round)
	await loaded()


func _check_put_away() -> void:
	await load_up("ak", "ap", 50)
	var bag: RefCounted = p.hud.kit.bag
	bag.sync()
	ok("loaded", me.loaded_round("ak") == "ap", bag_of("ak"))
	ok("put down, the gun leaves them in the pack", bag.drop_gun("ak") and pack.count(item("ak", "ap")) == 50, pack.count(item("ak", "ap")))
	await load_up("ak", "ap", 50)
	var boot := Trunk.new(4)
	p.logistics.stow_weapon(boot, "ak")
	ok("stowed in a trunk as well", boot.slots.size() == 1 and boot.slots[0]["mag"] == 0 and pack.count(item("ak", "ap")) == 50)
	await load_up("ak", "ap", 50)
	me.take_weapon("ak", 1)
	ok("another one found fills it with ordinary ones", me.loaded_round("ak") == "" and bag_of("ak")["mag"] == me.mag_capacity("ak") and pack.count(item("ak", "ap")) == 50)
	# Parts with a smaller magazine.
	await load_up("ak", "ap", 50)
	GunParts._settle("ak", ["short_mag"])
	var held := int(bag_of("ak")["mag"])
	ok("what a short magazine has no room for goes back", held == me.mag_capacity("ak") and pack.count(item("ak", "ap")) + held == 50, [held, pack.count(item("ak", "ap"))])
	GunParts._settle("ak", [])
	# A full pack.
	await load_up("ak", "ap", 20)
	while pack.add("repair_kit") > 0:
		pass
	var lying: int = p.logistics.supplies.supplies.size()
	me.unload_special("ak")
	ok("with a full pack they lie at the feet", p.logistics.supplies.supplies.size() == lying + 1 and p.logistics.supplies.supplies[-1].amount == 20, [lying, p.logistics.supplies.supplies.size(), p.logistics.supplies.supplies[-1].amount, pack.slots])
	# A match, and back.
	await load_up("ak", "ap", 50)
	var before := [int(bag_of("ak")["mag"]), pack.count(item("ak", "ap"))]
	p.matches._put_away()
	me.resupply_match_ammo()
	ok("a match starts with ordinary ones", me.loaded_round("ak") == "")
	p.matches._give_back()
	await ticks(3)
	ok("and gives everything back once", me.loaded_round("ak") == "ap" and [int(bag_of("ak")["mag"]), pack.count(item("ak", "ap"))] == before, [bag_of("ak"), pack.count(item("ak", "ap")), before])
	# Everybody's ammunition at a station.
	me.resupply_match_ammo()
	ok("a resupply puts them in the pack first", me.loaded_round("ak") == "" and pack.count(item("ak", "ap")) == 50)
	# Who dies drops all of it.
	await load_up("ak", "ap", 50)
	var kits: Node = p.dropped_kits
	var kit: Dictionary = kits.snapshot_kit()
	var sum := 0
	for row: Dictionary in kit["pack"]:
		sum += int(row["n"]) if row["id"] == item("ak", "ap") else 0
	ok("a dropped kit has all of them", sum == 50 and me.loaded_round("ak") == "ap", kit["pack"])
	kits._strip_kit(kit)
	ok("and nothing stays behind", pack.slots.is_empty() and me.loaded_round("ak") == "")
	kits._grant_kit(kit)
	await ticks(3)
	ok("back they come", pack.count(item("ak", "ap")) == 50, pack.slots)
	# A belt holds more than one place of the pack.
	var belt: String = Weapons.ORDER.filter(func(k: String) -> bool: return "ap" in AmmoTypes.kinds(k) and int(Weapons.spec(k)["mag"]) > int(Trunk.ITEMS[item(k, "ap")]["stack"]))[0]
	await load_up(belt, "ap", 300)
	var all: int = int(bag_of(belt)["mag"]) + pack.count(item(belt, "ap"))
	kit = kits.snapshot_kit()
	kits._strip_kit(kit)
	kits._grant_kit(JSON.parse_string(JSON.stringify(kit)))
	await ticks(3)
	ok("nor is any of a full belt lost", pack.count(item(belt, "ap")) == all, [belt, all, pack.count(item(belt, "ap"))])
	# The game was closed with some in a gun that is not in hand the next time.
	await load_up("ak", "ap", 50)
	all = int(bag_of("ak")["mag"]) + pack.count(item("ak", "ap"))
	DevMode.save()
	DevMode._loaded = false
	me._ammo.erase("ak")
	me.picked.clear()
	me.weapon = "m4"
	DevMode.apply_player(me)
	kit = kits.snapshot_kit()
	kits._strip_kit(kit)
	kits._grant_kit(kit)
	await ticks(3)
	ok("nor what is in a gun that was not drawn yet", pack.count(item("ak", "ap")) == all, [all, pack.count(item("ak", "ap"))])


func _check_places() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 3
	var ours := 0
	for i in 300:
		var row := AmmoTypes.found(["m4", "glock"], [], dice)
		ours += int(not AmmoTypes.guns_for(row[0], ["m4", "glock"]).is_empty())
		if not Trunk.ITEMS.has(row[0]) or row[1] < 1:
			ok("a find is a thing", false, row)
	ok("most finds are for what they carry, not all", ours > 190 and ours < 290, ours)
	ok("raiders have no hollow points", range(200).all(func(_i: int) -> bool: return AmmoTypes.kind_in(AmmoTypes.found(["m4"], ["ap", "sub"], dice)[0]) != "hp"))
	var shelf := Stalls.shelf("Black Market Station", ["m4", "ak", "glock"], {})
	ok("the gun stall has armor-piercing for each of them", shelf.filter(func(row: Dictionary) -> bool: return String(row["id"]).ends_with("_ap")).size() == 3, shelf)
	ok("for no gun, none", Stalls.shelf("Black Market Station", ["crowbar"], {}).all(func(row: Dictionary) -> bool: return not String(row["id"]).begins_with("pack:rounds_")))
	var kept := GroupTrade.level_for(0, "pack:" + item("m4", "hp"))
	ok("the farm keeps hollow points for those they trust", kept == 3, kept)
	pack.slots.clear()
	var table := TradeBag.new(p, me)
	table.give("pack:" + item("m4", "hp"), 30)
	ok("what is traded for is in the pack", pack.count(item("m4", "hp")) == 30 and table.rows().any(func(row: Dictionary) -> bool: return row["id"] == "pack:" + item("m4", "hp") and row["n"] == 30))
	ok("there is room for more", table.lacks_room({}, {"pack:" + item("m4", "hp"): 20}) == "")
	# The rounds in a gun that goes stay here, and need the place that looked free.
	var before: Array = pack.pack_rows()
	pack.slots.clear()
	me._ammo["ak"] = {"mag": 30, "reserve": 0, "round": "ap"}
	while pack.slots.size() < pack.capacity - 1:
		pack.put({"id": "repair_kit", "n": Trunk.ITEMS["repair_kit"]["stack"]})
	ok("rounds left behind by a gun that goes count as well", table.lacks_room({"gun:ak": 1}, {"pack:" + item("m4", "hp"): 20}) != "" and table.lacks_room({}, {"pack:" + item("m4", "hp"): 20}) == "", pack.slots.size())
	me._ammo.erase("ak")
	pack.slots.assign(before)
	ok("and it can be given away", table.take("pack:" + item("m4", "hp"), 30) and pack.count(item("m4", "hp")) == 0)
	ok("a drop may hold them", not load("res://scripts/world_gen/supply_drops/drop_loot.gd").clean([item("m4", "hp"), 20]).is_empty())


func _check_online() -> void:
	# What is told of a hit, and what is made of it.
	clear_zombies()
	await field()
	var zombie := dummy(6.0)
	zombie.health = 60.0
	await ticks(3)
	p._pending_hits.clear()
	var was: bool = p.is_keeper
	p.is_keeper = false
	me.weapon = "m4"
	me._round_kind = "ap"
	me._hurt_combat_target(zombie, 1.0, Zombie.Zone.VEST)
	me._round_kind = ""
	p.is_keeper = was
	ok("the hit is told with its round", p._pending_hits.size() == 1 and p._pending_hits.keys()[0][4] == AmmoTypes.code("ap"), p._pending_hits)
	p._pending_hits.clear()
	p._land_hit(Net.local_id, zombie.arena_id, 1.0, Zombie.Zone.BODY, 0, -1, "hp")
	ok("and lands with it", zombie.hit_round == "hp")
	# How far each is heard.
	ok("a subsonic shot carries less", AmmoTypes.hush_said({"sb": 1}) < 1.0 and AmmoTypes.hush_said({"sb": 1, "q": 1}) < AmmoTypes.hush_said({"sb": 1}) and AmmoTypes.hush_said({"q": 1}) == 1.0)
	await give("ak")
	pack.add(item("ak", "sub"), 60)
	var far := {}
	for round: String in ["", "sub"]:
		me.pick_round("ak", round)
		await loaded()
		me._shoot(me.loaded_gun())
		far[round] = me.shot_hush
		await ticks(20)
	ok("the gun in hand too", far[""] == 1.0 and far["sub"] == 0.8, far)
	clear_zombies()


func _check_time() -> void:
	pack.slots.clear()
	for it: String in AmmoTypes.all().keys().slice(0, 12):
		pack.add(it, 5)
	var start := Time.get_ticks_usec()
	for i in 1000:
		me.ammo_text()
	print("     what is left in the gun, for the screen: %.1f microseconds" % ((Time.get_ticks_usec() - start) / 1000.0))
