extends "res://tools/qa_core_loop.gd"
## What people own is somewhere: on the player, in the strongroom of the Vault Hub or in the vault of their base.
## What is carried drops on death and can be fetched again, what is stored is safe, and nobody
## loses anything with the first start after there was no cash any more.
## godot --headless --path godot res://tools/qa_money.tscn -- --no-signin
##
## Everything it saves goes into files of its own, which it removes again.

const OnFloor := preload("res://tools/loot_on_ground.gd")
const Goods := preload("res://scripts/trade/goods.gd")
const Homes := preload("res://scripts/player_bases/player_base_save.gd")
const Saves := preload("res://scripts/world_gen/wallet_save.gd")
const Materials := preload("res://scripts/trade/materials.gd")
const Hub := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")


func _file(id: String) -> String:
	return "user://qa_money_%s.json" % id


func _ready() -> void:
	Engine.max_fps = 0
	_clean_up()
	Career.use_qa_account(CAREER)
	WeaponBuild._path = BUILDS
	WeaponBuild._load()
	for id: String in SAVES:
		SAVES[id].path = _file(id)
	SkillTrees.save_override = SKILLS
	# As a player's file was before people stopped taking cash.
	SAVES["cash"].write("local", {"cash": 400, "banked_cash": 2400, "banked_scrap": 310, "scrap": 0})
	await _start()
	await ticks(60)
	await _check_first_start()
	await _check_bank()
	await _check_death()
	await _check_base()
	await _check_new_start()
	await _check_heavy()
	p.queue_free()
	await ticks(5)
	_clean_up()
	print("%s  qa_money  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _all() -> Vector2i:
	var purse: Node = p.trading
	return Vector2i(purse.hardware + purse.banked_hardware + p.player_bases.stash_hardware, purse.scrap + purse.banked_scrap + p.player_bases.stash_scrap)


func _to_bank() -> void:
	put(Hub.HUB + Hub.stood(Hub.BANK, Hub.BANK_YAW) * Vector3(0.4, 0.05, 1.3))
	face(Hub.stood(Hub.BANK, Hub.BANK_YAW).basis * Vector3.FORWARD)
	await ticks(20)


func _wild() -> Vector3:
	return _surface()


func _check_first_start() -> void:
	var purse: Node = p.trading
	var carried: int = purse.hardware * 10 + Goods.worth_of(purse.goods)
	var stored: int = purse.banked_hardware * 10 + Goods.worth_of(purse.banked_goods)
	ok("the cash of before is goods of the same worth, where it was", carried >= 400 and carried < 460 and stored >= 2400 and stored < 2460 and purse.banked_scrap == 310, purse.pack_state())
	ok("half of it is hardware to build with", purse.hardware == 20 and purse.banked_hardware == 120, purse.pack_state())
	ok("the old numbers stay in the file", Saves.read("local").get("old_money", {}).get("banked", 0) == 2400, Saves.read("local"))
	for odd: Array in [[{}, 0], [{"cash": 7}, 7], [{"cash": 90000, "scrap": 3}, 90000], [{"cash": "x"}, 0], [{"hardware": 5, "cash": 900}, 50]]:
		var other: Node = preload("res://scripts/world_gen/wallet.gd").new()
		other.boot_rules()
		other.load_state(odd[0])
		var worth: int = other.all_worth()
		ok("an old file of %s loses nothing" % odd[0], worth >= odd[1] and worth <= odd[1] * 1.02 + 60, worth)
		var once: Dictionary = other.pack_state()
		other.load_state(once)
		ok("and is turned into goods once", other.pack_state() == once, [once, other.pack_state()])
		other.free()
	purse.hardware = 0
	purse.goods.clear()
	purse.banked_goods.clear()
	purse.banked_hardware = 240


func _check_bank() -> void:
	var purse: Node = p.trading
	purse.add_hardware(15)
	purse.add_scrap(20)
	purse.add_goods("coffee", 6)
	await _to_bank()
	await look_for("15 hardware, 5 nails")
	ok("the strongroom offers to take what is carried", "15 hardware, 5 nails" in p.vaults.offered() and "6 trade goods" in p.vaults.offered() and "scrap" not in p.vaults.offered(), offers())
	await key(KEY_E)
	await ticks(6)
	ok("a tap puts all of it in", purse.banked_hardware == 255 and purse.hardware == 0 and purse.scrap == 0 and purse.goods.is_empty() and purse.banked_goods == {"coffee": 6}, purse.pack_state())
	ok("the screen says so", "255" in p.vaults.view.account[0].text, p.vaults.view.account[0].text)
	await hold_key(1.0)
	ok("a short hold takes a little of it out", purse.hardware > 0 and purse.hardware < 40 and _all() == Vector2i(255, 330), purse.pack_state())
	ok("and a little of the goods", purse.goods.get("coffee", 0) > 0 and purse.goods.get("coffee", 0) + purse.banked_goods.get("coffee", 0) == 6, purse.pack_state())
	var little: int = purse.hardware
	await hold_key(2.4)
	ok("a longer one takes much more", purse.hardware - little > 60 and _all() == Vector2i(255, 330), purse.pack_state())
	purse.take_from_bank(99999, 99999)
	ok("never more than there is", purse.banked_hardware == 0 and purse.hardware == 255, purse.pack_state())
	ok("and no more scrap than fits on them", purse.scrap == purse.CARRY and purse.banked_scrap == 330 - purse.CARRY, purse.pack_state())
	purse.bank_all()
	ok("what is in the strongroom pays down here", purse.within_reach() == Vector2i(255, 330) and purse.pay(5, 30) and purse.banked_hardware == 250 and purse.goods_in_reach("coffee") == 6, purse.pack_state())


func _check_death() -> void:
	var purse: Node = p.trading
	purse.take_from_bank(50, 60)
	purse.goods_from_bank(4)
	put(_wild())
	await ticks(30)
	ok("out there only what is carried pays", purse.within_reach() == Vector2i(50, 60) and not purse.pay(51, 0) and not purse.spend_goods("coffee", 5), purse.within_reach())
	var at: Vector3 = p.zone.to_local(p.player.global_position)
	p.player.dying = true
	# As if some had been stored, and some earned, after the last living moment.
	p.dropped_kits._live_kit["hardware"] = 74
	p.dropped_kits._live_kit["scrap"] = 10
	var had := Vector2i(purse.hardware, purse.scrap)
	var id: String = p.dropped_kits.drop_on_death()
	var fell: Dictionary = p.dropped_kits.active_own()
	ok("the pack has exactly what was on them", Vector2i(fell["kit"]["hardware"], fell["kit"]["scrap"]) == had and fell["kit"]["goods"] == {"coffee": 4}, [fell.get("kit"), had])
	p.player.dying = false
	ok("whoever dies drops all they carry", id != "" and purse.hardware == 0 and purse.scrap == 0 and purse.goods.is_empty(), purse.pack_state())
	ok("and nothing of what is stored", purse.banked_hardware == 200 and purse.banked_scrap == 240, purse.pack_state())
	put(at + Vector3(0.9, 0.1, 0))
	await ticks(20)
	var said := "50 hardware, %s" % Materials.words(fell["kit"].get("materials", {}))
	await look_for(said)
	ok("the pack says what is in it", said in p.dropped_kits.offered() and "4 trade goods" in p.dropped_kits.offered() and "scrap" not in p.dropped_kits.offered(), offers())
	await key(KEY_E)
	await ticks(10)
	ok("fetching it brings every bit back", purse.hardware == 50 and purse.scrap == 60 and purse.materials == fell["kit"].get("materials", {}) and purse.goods == {"coffee": 4} and _all() == Vector2i(250, 300), purse.pack_state())


func _check_base() -> void:
	var purse: Node = p.trading
	var bases: Node3D = p.player_bases
	ok("a base goes up", bases.plant_core(_surface()), bases.last_error)
	bases.rank = 5  # Older checks still fill every bay.
	put(bases.core_at() + Vector3(5.6, 0.2, 0))
	await ticks(20)
	ok("the bank pays for what is ordered to a base", purse.within_reach() == Vector2i(250, 300), purse.within_reach())
	var before := _all()
	ok("a vault goes up", bases.place_or_upgrade("vault", 0), bases.last_error)
	ok("what is carried goes before the bank does", purse.hardware < 50 and purse.banked_hardware == 200, purse.pack_state())
	var price := before - _all()
	purse.add_hardware(60)
	bases.use_vault()
	ok("the vault takes what is carried", bases.stash_hardware == 80 and purse.hardware == 30 - price.x and bases.stash_goods == {"coffee": 4} and purse.goods.is_empty(), [price, bases.stash_hardware, purse.pack_state()])
	purse.hand_over(purse.hardware, 0)
	ok("the vault is the first to pay", purse.pay(10, 0) and bases.stash_hardware == 70 and purse.banked_hardware == 200, [bases.stash_hardware, purse.pack_state()])
	var lost: Vector2i = bases.lose_vault(99999, 5)
	ok("what is taken from the vault is gone, and only what was there", lost == Vector2i(70, 5) and bases.stash_hardware == 0 and purse.hardware == 0, [lost, purse.hardware])
	bases.stash_hardware = 64
	put(_wild() + Vector3(60, 0, 0))
	await ticks(20)
	ok("away from home the vault pays for nothing", purse.within_reach() == Vector2i.ZERO, purse.within_reach())
	ok("nor can what is stored be traded out here", purse.goods_in_reach("coffee") == 0, purse.goods_in_reach("coffee"))
	bases.save_state()
	var kept := Homes.read()
	ok("the goods are in the file of the base", Goods.clean(kept["stash_goods"]) == {"coffee": 4}, kept["stash_goods"])
	var old := kept.duplicate(true)
	for gone: String in ["stash_hardware", "stash_goods", "rig_hardware", "old_cash"]:
		old.erase(gone)
	old["stash_cash"] = 735
	old["away"] = [77, 2, 205, 3]
	old["loose"] = [105, 0]
	old["rig_cash"] = 120.0
	Homes.write(old)
	bases.load_state()
	ok("what raiders had taken of it by then counts in hardware too", bases._heard_away == [77, 2, 20, 3] and bases.loose.x == 10, [bases._heard_away, bases.loose])
	const Book := preload("res://scripts/coop/base_book.gd")
	var away: Dictionary = Book._clean_away({"n": 77, "rev": 3, "cash": 305, "scrap": 4})
	ok("and so does what the server still has to tell", away["hardware"] == 30 and away["scrap"] == 4 and Book._clean_away(away) == away, away)
	ok("a base from when there was cash has hardware for it", bases.stash_hardware == 74 and is_equal_approx(bases.rig_hardware, 12.0) and bases.old_cash.map(func(each: Variant) -> int: return int(each)) == [735, 120], [bases.stash_hardware, bases.rig_hardware, bases.old_cash])
	Homes.write(kept)
	bases.load_state()
	bases.stash_hardware = 0


func _check_new_start() -> void:
	var purse: Node = p.trading
	purse.add_hardware(77)
	purse.save()
	var kept: Dictionary = purse.pack_state()
	p.queue_free()
	await ticks(5)
	await _start()
	await ticks(30)
	ok("a new start keeps what is carried and what is in the bank apart", p.trading.pack_state() == kept, [kept, p.trading.pack_state()])
	p.trading.add_hardware(23)
	await ticks(4)
	p.player.dying = true
	p.queue_free()
	await ticks(5)
	await _start()
	await ticks(30)
	ok("closing the game while down does not save what was carried", p.trading.hardware == 0 and p.trading.banked_hardware == kept["banked_hardware"], p.trading.pack_state())
	var left: Dictionary = p.dropped_kits.active_own()
	ok("it lies where they fell", int(left.get("kit", {}).get("hardware", 0)) == 100, left)


## Scrap is heavy. Nobody loses any, but nobody takes more along than they can carry.
func _check_heavy() -> void:
	var purse: Node = p.trading
	var most: int = purse.CARRY
	var dear := 0
	for kind: String in p.player_bases.Catalog.SPECS.keys() + p.player_bases.Catalog.WORKS.keys():
		for price: int in p.player_bases.Catalog.spec(kind).get("scrap", []):
			dear = maxi(dear, price)
	for price: Vector2i in p.player_bases.Tuning.PRICES:
		dear = maxi(dear, price.y)
	ok("no single price is more than fits on a player", dear > 0 and dear <= most, [dear, most])
	put(_wild() + Vector3(60, 0, 0))
	await ticks(30)
	OnFloor.clear(p)
	purse.scrap = most * 3
	purse.banked_scrap = 500
	purse.save()
	purse.scrap = 0
	purse.restore()
	ok("who had more before keeps all of it", purse.scrap == most * 3, purse.scrap)
	purse.note_kill(0, false)
	ok("infected leave nothing more for them", purse.scrap == most * 3 and OnFloor.amount(p, "scrap") == 0, purse.scrap)
	purse.pay_scrap(50, "Base defended")
	ok("what they are paid lies at their feet", purse.scrap == most * 3 and OnFloor.amount(p, "scrap") == 50, [purse.scrap, OnFloor.amount(p, "scrap")])
	var heap: Node3D = OnFloor.all(p, "scrap")[0]
	ok("and stays there while they are full", not p.loot.take(heap) and is_instance_valid(heap) and purse.scrap == most * 3)
	ok("the bank counts out no more to them", purse.take_from_bank(0, 40).y == 0 and purse.banked_scrap == 500, purse.pack_state())
	ok("spending works with all of it", purse.pay(0, most * 2 + 1) and purse.scrap == most - 1, purse.scrap)
	var count: int = heap.count
	ok("with a little room a whole heap is picked up", p.loot.take(heap) and purse.scrap == most - 1 + count, purse.scrap)
	purse.scrap = most - 10
	ok("the bank fills them up exactly", purse.take_from_bank(0, 40).y == 10 and purse.scrap == most and purse.banked_scrap == 490, purse.pack_state())
	purse.add_scrap(25, "Kit")
	ok("their own dropped kit always comes back whole", purse.scrap == most + 25, purse.scrap)
	var bag: RefCounted = p.logistics.pack
	bag.add("ingot")
	p.logistics.use_item(bag, bag.find("ingot"))
	ok("an ingot is not melted down for nothing", bag.count("ingot") == 1 and purse.scrap == most + 25, purse.scrap)
	bag.add("salvage", 4)
	p.logistics.use_item(bag, bag.find("salvage"))
	ok("nor is raw salvage", bag.count("salvage") == 4 and purse.scrap == most + 25, purse.scrap)
	purse.scrap = most - 1
	p.logistics.use_item(bag, bag.find("salvage"))
	ok("and with room for one only one is", bag.count("salvage") == 3 and purse.scrap >= most, [bag.count("salvage"), purse.scrap])
	var bases: Node3D = p.player_bases
	bases.ask(-1, "take", {"hardware": 20, "scrap": 4})
	ok("what is on its way out of a clan mate's vault counts as carried", bases._scrap_coming() == 4, bases._scrap_coming())
	bases._asked.clear()
	if not bases.planted():
		bases.plant_core(_surface())
		bases.rank = 5  # Older checks still fill every bay.
	purse.add_hardware(5000)
	purse.scrap = most
	put(bases.core_at() + Vector3(5.6, 0.2, 0))
	await ticks(20)
	if bases.tier_of("vault") == 0:
		bases.place_or_upgrade("vault", 0)
	bases.stash_scrap = 0
	purse.scrap = most * 2
	bases.use_vault()
	ok("the vault at home takes twice what fits on a player", bases.stash_scrap == most * 2 and purse.scrap == 0, [bases.stash_scrap, purse.scrap])
	purse.scrap = most - 5
	bases.rig_scrap = 40.0
	bases.rig_hardware = 30.0
	bases.empty_rig()
	ok("what does not fit stays in the rig", purse.scrap == most and int(bases.rig_scrap) == 35 and int(bases.rig_hardware) == 0, [purse.scrap, bases.rig_scrap, bases.rig_hardware])
