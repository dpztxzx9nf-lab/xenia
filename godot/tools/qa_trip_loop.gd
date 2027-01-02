extends "res://tools/qa_money.gd"
## Why go out, and farther: what a trip brings home and says, how far places are worth more, what
## gets better at the Gunsmith Bay, and what only one stall of the Black Market has.
## godot --headless --path godot res://tools/qa_trip_loop.tscn -- --no-signin
##
## Everything it saves goes into files of its own, which it removes again.

const Ground := preload("res://tools/loot_on_ground.gd")
const Trip := preload("res://scripts/progression/trip.gd")
const Goals := preload("res://scripts/progression/next_goal.gd")
const Tuning := preload("res://scripts/progression/gun_tuning.gd")
const Worth := preload("res://scripts/world_gen/place_worth.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Market := preload("res://scripts/black_market/market_catalog.gd")
const TRIPS := "user://qa_trip_loop_trips.json"

var trip: Node


func _file(id: String) -> String:
	return "user://qa_trip_loop_%s.json" % id


func _files() -> Array[String]:
	return super() + ([TRIPS] as Array[String])


func _ready() -> void:
	Engine.max_fps = 0
	_clean_up()
	Career.use_qa_account(CAREER)
	WeaponBuild._path = BUILDS
	WeaponBuild._load()
	for id: String in SAVES:
		SAVES[id].path = _file(id)
	SkillTrees.save_override = SKILLS
	Trip.path = TRIPS
	_check_worth()
	await _start()
	trip = p.get_node(^"Trip")
	clear_all()
	await ticks(40)
	_check_boxes()
	await ticks(90)  # They pay for having been opened.
	await _check_trip()
	await _check_bay()
	await _check_market()
	p.queue_free()
	await ticks(5)
	_clean_up()
	print("%s  qa_trip_loop  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _check_worth() -> void:
	var levels := [&"main_street", &"camp", &"timber_lodge", &"desert_rose_motel", &"kelp_bay_port", &"airfield", &"fire_lookout", &"lighthouse"].map(func(pad: StringName) -> int: return Worth.level(Places.stand([pad, 0.0, 0.0])))
	ok("places get more dangerous with the distance from Main Town", levels == [0, 1, 2, 2, 2, 3, 3, 3], levels)
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var near := 0
	var far := 0
	var most := 0
	for i in 4000:
		near += Worth.tier("poi_crate", dice, Places.stand([&"main_street", 0.0, 0.0]), false)
		var tier := Worth.tier("hotspot", dice, Places.stand([&"airfield", 0.0, 0.0]), true)
		most = maxi(most, tier)
		far += Worth.tier("poi_crate", dice, Places.stand([&"airfield", 0.0, 0.0]), false)
	ok("guns are better far out", far - near > 2200, [near / 4000.0, far / 4000.0])
	ok("but nothing on the ground is as good as contraband", most == Rarity.Tier.LEGENDARY, most)
	ok("money as well", Worth.pay(Places.stand([&"main_street", 0.0, 0.0]), 100) == 100 and Worth.pay(Places.stand([&"airfield", 0.0, 0.0]), 100) == 200)
	var kinds := [[0, 0, 0], [0, 0, 0]]
	for i in 1000:
		kinds[0][Worth.kind(Places.stand([&"main_street", 0.0, 0.0]), i / 1000.0)] += 1
		kinds[1][Worth.kind(Places.stand([&"airfield", 0.0, 0.0]), i / 1000.0)] += 1
	ok("and more of the infected run", kinds[1][1] > kinds[0][1] * 2 and kinds[1][2] > kinds[0][2] * 2, kinds)


## Each sort of box there is, opened and filled again.
func _check_boxes() -> void:
	var seen: Dictionary[String, bool] = {}
	var stuck: Array[String] = []
	var stays: Array[String] = []
	for box: Node in p.no_fake.containers + p.trading.registers + p.get_node(^"PoiInteriors").boxes():
		var sort: String = "%s %s" % [(box.get_script() as Script).resource_path.get_file(), box.title()]
		if seen.has(sort) or not box.grounded or box.looted:
			continue
		seen[sort] = true
		var opened: bool = box.crack() if box.has_method("crack") else box.search()
		box.shut()
		if box.looted:
			stays.append(sort)
		elif not opened:
			stuck.append(sort)
	ok("every sort of box can be filled again", stuck.is_empty() and seen.size() > 6, [seen.size(), stuck])
	ok("but for a crate that was pried apart", stays.size() <= 1, stays)


func _check_trip() -> void:
	ok("down in the hub the player is at home", trip.at_home() and not trip.out)
	ok("coming home from nothing says nothing", not trip.card.shown())
	put(town(20, 30))
	await ticks(30)
	ok("out in the world a trip begins", trip.out and trip.number == 1, trip.number)
	var purse: Node = p.trading
	purse.add_hardware(240)
	purse.add_scrap(31)
	p.player_bases._refund(500, 50, "Stored")  # Their own money is no find.
	p.player_bases._refund(60, 0)
	purse.hand_over(560, 50)
	p.player.take_weapon("ak", Rarity.Tier.RARE)
	var till: Node = purse.registers.filter(func(each: Node) -> bool: return each.grounded and not each.looted)[0]
	till.crack()
	var indoors: Node = p.get_node(^"PoiInteriors").boxes().filter(func(each: Node) -> bool: return each.grounded and not each.looted)[0]
	indoors.search()
	Ground.fill(p, till, 0.0)
	Ground.fill(p, indoors, 0.0)
	await ticks(30)
	put(Hub.HUB + Vector3(0, 0.1, 3))
	await ticks(30)
	var words: String = trip.card.words()
	ok("coming home says what it brought", trip.card.shown() and "240 hardware and 31 scrap" in words and "Good" in words and "Put it in the strongroom" in words, words)
	ok("and what to want next", "Your own base" in words, words)
	ok("what was searched on this trip is still empty", till.looted and indoors.looted)
	trip._leave()
	trip._arrive()
	ok("coming home fills nothing", till.looted and indoors.looted)
	trip.number -= 1
	put(town(20, 30))
	await ticks(30)
	put(Hub.HUB + Vector3(0, 0.1, 3))
	await ticks(30)
	ok("nor does a trip that brings nothing, indoors or out", till.looted and indoors.looted and trip.records["trips"] == 1, [till.looted, indoors.looted, trip.records])
	put(town(20, 30))
	await ticks(30)
	purse.add_hardware(10)
	put(Hub.HUB + Vector3(0, 0.1, 3))
	await ticks(30)
	ok("each time out is a new trip", trip.number == 3, trip.number)
	ok("a smaller trip is not the best one", trip.records["best"] == 2400 and trip.records["trips"] == 2 and not "BEST" in trip.card.words(), trip.records)
	put(town(20, 30))
	await ticks(30)
	purse.add_hardware(55)
	p.player.dying = true
	await ticks(30)
	p.dropped_kits.drop_on_death()
	put(Hub.HUB + Vector3(0, 0.1, 3))
	p.player.dying = false
	var told: int = trip.records["trips"]
	await ticks(30)
	ok("who dies brings nothing home", trip.records["trips"] == told and not trip.out, trip.records)


func _check_bay() -> void:
	var bases: Node3D = p.player_bases
	var purse: Node = p.trading
	ok("a base goes up", bases.plant_core(_surface()), bases.last_error)
	bases.rank = 5  # Older checks still fill every bay.
	put(bases.core_at() + Vector3(5.6, 0.2, 0))
	await ticks(30)
	ok("a base is home as well", trip.at_home())
	purse.add_hardware(3000)
	purse.add_scrap(600)
	ok("the bay goes up", bases.place_or_upgrade("gunsmith", 0), bases.last_error)
	p.player.take_weapon("mpx", Rarity.Tier.COMMON)
	put(bases.core_at() + bases.Catalog.bay_offset(0).rotated(Vector3.UP, bases._yaw) + Vector3.UP * 0.1)
	await ticks(20)
	await Facing.about(p, "12 hardware")
	var cash: int = purse.hardware
	ok("it says what it can do for the gun in hand", "Worn" in bases.prompt.detail and "12 hardware" in bases.prompt.detail, bases.prompt.detail)
	await hold_key(1.2)
	ok("a hold makes the gun better, for its price", p.player.loot_rarity_of("mpx") == Rarity.Tier.UNCOMMON and purse.hardware == cash - 12, [p.player.loot_rarity_of("mpx"), purse.hardware])
	ok("Tuning.improve once more", Tuning.improve(p.player, 1, purse) == "")
	ok("a first bay goes no further than Rare", Tuning.improve(p.player, 1, purse) != "" and p.player.loot_rarity_of("mpx") == Rarity.Tier.RARE)
	ok("a better bay does", Tuning.improve(p.player, 2, purse) == "" and p.player.loot_rarity_of("mpx") == Rarity.Tier.EPIC)
	purse.add_hardware(5000)
	ok("and the best ends at Legendary", Tuning.improve(p.player, 3, purse) == "" and Tuning.next_tier(p.player, "mpx") == 0)
	ok("a gun is as good after a new start", DevMode.tier_of("mpx") == Rarity.Tier.LEGENDARY)
	var goal := Goals.next(p, p.player, purse)
	ok("there is always something to want", not goal.is_empty(), goal)


func _check_market() -> void:
	var market: Node3D = p.get_node(^"BlackMarket")
	var titles: Array = market.stalls.map(func(stall: Node3D) -> String: return stall.title)
	var mods := p.get_node(^"WeaponMods")
	for kind: String in Market.CONTRABAND:
		var row: Dictionary = Market.CONTRABAND[kind]
		var parts: Array = row["parts"]
		ok("contraband %s has a stall, and its parts fit" % kind, row["place"] in titles and parts.all(func(id: String) -> bool: return mods.Registry.fits(kind, id)) \
				and not parts.any(func(a: String) -> bool: return parts.any(func(b: String) -> bool: return mods.Registry.clash(a, b))), row)
	var stall: Node3D = market.stalls.filter(func(each: Node3D) -> bool: return each.title == "Red Mesa Airfield")[0]
	put(p.zone.to_local(stall.front()) + Vector3.UP * 0.1)
	await ticks(20)
	var purse: Node = p.trading
	purse.hand_over(purse.hardware, 0)
	purse.goods.clear()
	purse.banked_hardware = 90000
	var table: RefCounted = market.table_with(market.trader_of(stall))
	table.want("rare:scar", 1)
	ok("what is in the strongroom buys nothing out here", not table.make_fair() and not table.strike())
	purse.add_hardware(1000)
	table.clear()
	table.want("rare:scar", 1)
	table.want("rare:mpx", 1)
	ok("another stall's gun is not here", not table.theirs.has("rare:mpx") and "Timber" in market.hindrance("rare:bolt"), market.hindrance("rare:bolt"))
	ok("its own is, with its parts on", table.make_fair() and table.strike() and purse.hardware == 1000 - ceili(Market.CONTRABAND["scar"]["price"] / 12.0) and p.player.loot_rarity_of("scar") == Rarity.Tier.CONTRABAND \
			and Market.CONTRABAND["scar"]["parts"].all(func(id: String) -> bool: return mods.is_fitted("scar", id)), purse.hardware)
	ok("and only once", market.hindrance("rare:scar") == "You carry it")
	ok("it hits harder than any found gun", Rarity.damage_scale(Rarity.Tier.CONTRABAND) > Rarity.damage_scale(Rarity.Tier.LEGENDARY))
