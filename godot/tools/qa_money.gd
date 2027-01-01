extends "res://tools/qa_core_loop.gd"
## Money is somewhere: on the player, in the bank of the Vault Hub or in the vault of their base.
## What is carried drops on death and can be fetched again, what is stored is safe, and nobody
## loses anything with the first start after there was a bank.
## godot --headless --path godot res://tools/qa_money.tscn -- --no-signin
##
## Everything it saves goes into files of its own, which it removes again.

const OnFloor := preload("res://tools/loot_on_ground.gd")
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
	# As a player's file was before there was a bank.
	SAVES["cash"].write("local", {"cash": 2400, "scrap": 310})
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
	return Vector2i(purse.cash + purse.banked_cash + p.player_bases.stash_cash, purse.scrap + purse.banked_scrap + p.player_bases.stash_scrap)


func _to_bank() -> void:
	put(Hub.HUB + Hub.stood(Hub.BANK, Hub.BANK_YAW) * Vector3(0.4, 0.05, 1.3))
	face(Hub.stood(Hub.BANK, Hub.BANK_YAW).basis * Vector3.FORWARD)
	await ticks(20)


func _wild() -> Vector3:
	return _surface()


func _check_first_start() -> void:
	var purse: Node = p.trading
	ok("the money from before is all in the bank, and none of it is carried", purse.banked_cash == 2400 and purse.banked_scrap == 310 and purse.cash == 0 and purse.scrap == 0, purse.pack_state())


func _check_bank() -> void:
	var purse: Node = p.trading
	purse.add_cash(150)
	purse.add_scrap(20)
	await _to_bank()
	await look_for("$150 and 20 scrap")
	ok("the bank offers to take what is carried", "$150 and 20 scrap" in p.vaults.offered(), offers())
	await key(KEY_E)
	await ticks(6)
	ok("a tap puts all of it in", purse.banked_cash == 2550 and purse.cash == 0 and purse.scrap == 0, purse.pack_state())
	ok("the screen says so", p.vaults.view.account[0].text == "$2,550", p.vaults.view.account[0].text)
	await hold_key(1.0)
	ok("a short hold takes a little of it out", purse.cash > 0 and purse.cash < 400 and _all() == Vector2i(2550, 330), purse.pack_state())
	var little: int = purse.cash
	await hold_key(2.4)
	ok("a longer one takes much more", purse.cash - little > 600 and _all() == Vector2i(2550, 330), purse.pack_state())
	purse.take_from_bank(99999, 99999)
	ok("never more than there is", purse.banked_cash == 0 and purse.cash == 2550, purse.pack_state())
	ok("and no more scrap than fits on them", purse.scrap == purse.CARRY and purse.banked_scrap == 330 - purse.CARRY, purse.pack_state())
	purse.bank_all()
	ok("what is in the bank pays down here", purse.within_reach() == Vector2i(2550, 330) and purse.pay(50, 30) and purse.banked_cash == 2500, purse.pack_state())


func _check_death() -> void:
	var purse: Node = p.trading
	purse.take_from_bank(500, 60)
	put(_wild())
	await ticks(30)
	ok("out there only what is carried pays", purse.within_reach() == Vector2i(500, 60) and not purse.pay(501, 0), purse.within_reach())
	var at: Vector3 = p.zone.to_local(p.player.global_position)
	p.player.dying = true
	# As if some had been stored, and some earned, after the last living moment.
	p.dropped_kits._live_kit["cash"] = 740
	p.dropped_kits._live_kit["scrap"] = 10
	var had := Vector2i(purse.cash, purse.scrap)
	var id: String = p.dropped_kits.drop_on_death()
	var fell: Dictionary = p.dropped_kits.active_own()
	ok("the pack has exactly what was on them", Vector2i(fell["kit"]["cash"], fell["kit"]["scrap"]) == had, [fell.get("kit"), had])
	p.player.dying = false
	ok("whoever dies drops all they carry", id != "" and purse.cash == 0 and purse.scrap == 0, purse.pack_state())
	ok("and nothing of what is stored", purse.banked_cash == 2000 and purse.banked_scrap == 240, purse.pack_state())
	put(at + Vector3(0.9, 0.1, 0))
	await ticks(20)
	await look_for("$500 and 60 scrap")
	ok("the pack says what is in it", "$500 and 60 scrap" in p.dropped_kits.offered(), offers())
	await key(KEY_E)
	await ticks(10)
	ok("fetching it brings every bit back", purse.cash == 500 and purse.scrap == 60 and _all() == Vector2i(2500, 300), purse.pack_state())


func _check_base() -> void:
	var purse: Node = p.trading
	var bases: Node3D = p.player_bases
	ok("a base goes up", bases.plant_core(_surface()), bases.last_error)
	put(bases.core_at() + Vector3(5.6, 0.2, 0))
	await ticks(20)
	ok("the bank pays for what is ordered to a base", purse.within_reach() == Vector2i(2500, 300), purse.within_reach())
	var before := _all()
	ok("a vault goes up", bases.place_or_upgrade("vault", 0), bases.last_error)
	ok("what is carried goes before the bank does", purse.cash < 500 and purse.banked_cash == 2000, purse.pack_state())
	var price := before - _all()
	purse.add_cash(300)
	bases.use_vault()
	ok("the vault takes what is carried", bases.stash_cash == 800 - price.x and purse.cash == 0, [bases.stash_cash, purse.pack_state()])
	ok("the vault is the first to pay", purse.pay(100, 0) and bases.stash_cash == 700 - price.x and purse.banked_cash == 2000, [bases.stash_cash, purse.pack_state()])
	var lost: Vector2i = bases.lose_vault(99999, 5)
	ok("what is taken from the vault is gone, and only what was there", lost == Vector2i(700 - price.x, 5) and bases.stash_cash == 0 and purse.cash == 0, [lost, purse.cash])
	bases.stash_cash = 640
	put(_wild() + Vector3(60, 0, 0))
	await ticks(20)
	ok("away from home the vault pays for nothing", purse.within_reach() == Vector2i.ZERO, purse.within_reach())
	var market: Node = p.get_node(^"BlackMarket")
	ok("the Black Market sees only what is carried", market.cash() == 0, market.cash())
	bases.stash_cash = 0


func _check_new_start() -> void:
	var purse: Node = p.trading
	purse.add_cash(77)
	purse.save()
	var kept: Dictionary = purse.pack_state()
	p.queue_free()
	await ticks(5)
	await _start()
	await ticks(30)
	ok("a new start keeps what is carried and what is in the bank apart", p.trading.pack_state() == kept, [kept, p.trading.pack_state()])
	p.trading.add_cash(23)
	await ticks(4)
	p.player.dying = true
	p.queue_free()
	await ticks(5)
	await _start()
	await ticks(30)
	ok("closing the game while down does not save what was carried", p.trading.cash == 0 and p.trading.banked_cash == kept["banked_cash"], p.trading.pack_state())
	var left: Dictionary = p.dropped_kits.active_own()
	ok("it lies where they fell", int(left.get("kit", {}).get("cash", 0)) == 100, left)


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
	bases.ask(-1, "take", {"cash": 20, "scrap": 4})
	ok("what is on its way out of a clan mate's vault counts as carried", bases._scrap_coming() == 4, bases._scrap_coming())
	bases._asked.clear()
	if not bases.planted():
		bases.plant_core(_surface())
	purse.add_cash(5000)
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
	bases.rig_cash = 30.0
	bases.empty_rig()
	ok("what does not fit stays in the rig", purse.scrap == most and int(bases.rig_scrap) == 35 and int(bases.rig_cash) == 0, [purse.scrap, bases.rig_scrap, bases.rig_cash])
