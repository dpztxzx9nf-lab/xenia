extends Node
## Dual-currency economy: Cash for trading, Scrap for crafting, Trading Post dollar buys,
## bounty Cash payouts, persistence, and POI cash registers that stay visibly open.
## godot --headless --path godot res://tools/qa_cash_economy.tscn -- --no-signin

const Trade := preload("res://scripts/world_gen/trading_post.gd")
const Save := preload("res://scripts/world_gen/trading_save.gd")
const Till := preload("res://scripts/world_gen/cash_register.gd")
const Spots := preload("res://scripts/world_gen/cash_spots.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

const SAVE := "user://qa_cash_economy.json"

var fails := 0
var p


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func tap() -> void:
	Input.action_press("interact")
	await ticks(2)
	Input.action_release("interact")
	await ticks(2)


func _ready() -> void:
	_wipe()
	_rules()
	await _solo()
	_wipe()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _wipe() -> void:
	Save.path = SAVE
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	Save.path = Save.PATH


func _rules() -> void:
	Career.use_qa_account("qa_cash_economy")
	Save.path = SAVE
	ok("shop goods are priced in Cash", Trade.GOODS.size() == 8 and int(Trade.GOODS[0]["price"]) >= 20)
	ok("bounties pay Cash and Career XP", int(Trade.CATALOG[0]["cash"]) > 0 and int(Trade.CATALOG[0]["xp"]) > 0)
	ok("heavy bounty jobs still pay bonus Scrap", int(Trade.CATALOG[0]["scrap"]) > 0 and int(Trade.CATALOG[3]["scrap"]) == 0)
	ok("registers and safes stand in shops, gas stations, motels and offices", Spots.TILLS.size() >= 12, Spots.TILLS.size())
	var shop := Trade.new()
	shop.boot_rules()
	shop.owner_name = "qa_cash"
	ok("Cash and Scrap both start empty", shop.cash == 0 and shop.scrap == 0)
	shop.add_cash(85, "QA")
	ok("Cash can be earned", shop.cash == 85, shop.cash)
	ok("Cash can be spent", shop.spend_cash(25) and shop.cash == 60, shop.cash)
	ok("Cash overspend is refused", not shop.spend_cash(90) and shop.cash == 60)
	shop.add_scrap(20, "QA")
	ok("Scrap still earns through the old API", shop.earn(10) == 30 and shop.scrap == 30, shop.scrap)
	ok("Scrap still spends through the old API", shop.spend(8) and shop.scrap == 22, shop.scrap)
	ok("add_scrap and spend_scrap stay available", shop.add_scrap(5) == 27 and shop.spend_scrap(7) and shop.scrap == 20)
	ok("Scrap-for-Cash exchange liquidates extra Scrap", shop.exchange() and shop.scrap == 15 and shop.cash == 72, [shop.scrap, shop.cash])
	shop.force_bounties(["loot", "armored", "generator"])
	shop.note_loot()
	shop.note_loot()
	shop.note_loot()
	shop.note_loot()
	var cash_before := shop.cash
	var scrap_before := shop.scrap
	ok("a light bounty pays Cash and XP", shop.claim(0) and shop.last_claim == "loot" and shop.cash > cash_before and Career.bounty_xp >= 60, [shop.cash, Career.bounty_xp])
	ok("a light bounty pays Cash without spending Scrap", shop.scrap == scrap_before, shop.scrap)
	var armored_slot := -1
	for i in shop.bounties.size():
		if String(shop.bounties[i]["id"]) == "armored":
			shop.bounties[i]["progress"] = int(shop.bounties[i]["need"])
			shop.bounties[i]["done"] = true
			armored_slot = i
	cash_before = shop.cash
	scrap_before = shop.scrap
	ok("a heavy bounty pays Cash, XP and bonus Scrap", armored_slot >= 0 and shop.claim(armored_slot) and shop.cash > cash_before and shop.scrap > scrap_before, [shop.cash, shop.scrap])
	var packed := shop.pack_state()
	ok("state packs Cash beside Scrap", int(packed.get("cash", -1)) == shop.cash and int(packed.get("scrap", -1)) == shop.scrap)
	ok("save writes the QA file", shop.save())
	var other := Trade.new()
	other.boot_rules()
	other.owner_name = "qa_cash"
	other.restore()
	ok("persistence restores Cash", other.cash == shop.cash, [other.cash, shop.cash])
	ok("persistence restores Scrap beside Cash", other.scrap == shop.scrap, [other.scrap, shop.scrap])
	var legacy := Trade.new()
	legacy.boot_rules()
	legacy.load_state({"scrap": 44, "bounties": [], "rotate": 0})
	ok("an old Scrap-only save still loads", legacy.scrap == 44 and legacy.cash == 0, [legacy.scrap, legacy.cash])
	shop.free()
	other.free()
	legacy.free()
	Save.path = Save.PATH


func _solo() -> void:
	Save.path = SAVE
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(40)
	ok("PLAY raises the Trading Post", p.trading != null and p.trading._trade != null)
	ok("PLAY raises POI cash registers", p.trading.registers.size() >= 12, p.trading.registers.size())
	ok("the HUD bankroll shows Cash and Scrap", "$" in p.trading.hud.chip_text() and "SCRAP" in p.trading.hud.chip_text(), p.trading.hud.chip_text())
	var trade: Vector3 = p.trading.trade_at()
	p.player.global_position = p._open_ground(trade + Vector3(0.4, 0.12, 0.2))
	p.player.velocity = Vector3.ZERO
	await ticks(8)
	await tap()
	await ticks(4)
	ok("[E] opens the Trading Post", p.trading.ui_open())
	p.trading.cash = 0
	p.trading.add_cash(800, "QA")
	var pack = p.logistics.pack
	ok("buying a Jerry Can spends Cash and fills the pack", _buy_into_pack("fuel_can") and pack.count("fuel_can") >= 1 and p.trading.last_buy == "fuel_can", [pack.count("fuel_can"), p.trading.cash])
	ok("buying a Medkit spends Cash", _buy_into_pack("medkit") and pack.count("medkit") >= 1)
	var held: int = p.trading.cash
	p.trading.cash = 0
	ok("a broke Cash purchase is refused", not p.trading.buy("ammo") and p.trading.cash == 0)
	p.trading.cash = held
	pack.slots.clear()
	pack.add("medkit")
	var sold_before: int = p.trading.cash
	ok("selling surplus loot pays Cash", p.trading.sell_slot(0) and p.trading.cash > sold_before and pack.count("medkit") == 0, p.trading.cash)
	_ammo_sales(pack)
	p.trading.scrap = 0
	p.trading.add_scrap(10)
	var scrap_held: int = p.trading.scrap
	ok("the post exchanges Scrap for Cash", p.trading.exchange() and p.trading.scrap == scrap_held - Trade.EXCHANGE_SCRAP, [p.trading.scrap, p.trading.cash])
	p.trading.close_ui()
	await ticks(2)
	p.trading.force_bounties(["loot", "night_hold", "armored"])
	p.trading.note_loot()
	p.trading.note_loot()
	p.trading.note_loot()
	p.trading.note_loot()
	var bounty_cash: int = p.trading.cash
	var xp_before: int = Career.bounty_xp
	ok("claiming a bounty pays Cash and Career XP", p.trading.claim(0) and p.trading.cash > bounty_cash and Career.bounty_xp > xp_before, [p.trading.cash, Career.bounty_xp])
	var till: Till = p.trading.till_on(&"main_street", &"gas_station")
	ok("the Main Street gas station has a cash register", till != null and till.kind == Till.Kind.REGISTER)
	if till:
		p.player.global_position = p._open_ground(till.spot + Vector3.UP * 0.12)
		await ticks(12)
		await _wait_till(till)
		ok("the register sits ready on the counter", till.grounded and till.visible, [till.grounded, till.global_position])
		var stand := till.global_position + till.global_transform.basis.z * 1.05
		stand.y += 0.12
		p.player.global_position = stand
		p.player.velocity = Vector3.ZERO
		p._snap_footing()
		await ticks(10)
		ok("walking up offers Crack the Cash Register", "Cash Register" in p.trading.offered() or "Cash Register" in p._prompt.text, [p.trading.offered(), p._prompt.text])
		var cash_before: int = p.trading.cash
		await tap()
		await ticks(16)
		ok("[E] cracks the register open", till.looted and p.trading.cash >= cash_before + Trade.CASH_MIN, [till.looted, p.trading.cash, cash_before])
		ok("the drawer stays visibly popped open", till.popped() > 0.12, till.popped())
		ok("the payout sits in the $40-$180 band", p.trading.last_crack >= Trade.CASH_MIN and p.trading.last_crack <= Trade.CASH_MAX, p.trading.last_crack)
		ok("a cracked register cannot be opened twice", not till.crack() and till.looted)
	ok("PLAY save keeps Cash and Scrap", p.trading.save())
	var kept_cash: int = p.trading.cash
	var kept_scrap: int = p.trading.scrap
	p.trading.cash = 0
	p.trading.scrap = 0
	p.trading.restore()
	ok("PLAY persistence restores Cash", p.trading.cash == kept_cash, [p.trading.cash, kept_cash])
	ok("PLAY persistence restores Scrap", p.trading.scrap == kept_scrap, [p.trading.scrap, kept_scrap])
	remove_child(p)
	p.queue_free()
	await ticks(3)
	Save.path = Save.PATH


func _ammo_sales(pack) -> void:
	for sale: Array in [[60, 6], [30, 3], [1, 1]]:
		pack.slots.clear()
		pack.put({"id": "ammo", "n": sale[0], "weapon": "m4"})
		var rows: Array = p.trading.sell_rows()
		var shown: int = rows[0]["price"] if rows.size() == 1 else -1
		var before: int = p.trading.cash
		var sold: bool = p.trading.sell_slot(0)
		var paid: int = p.trading.cash - before
		ok("%d rounds sell for $%d, as shown" % sale, sold and paid == sale[1] and shown == paid and pack.count("ammo") == 0, [shown, paid])
	var cost := 0
	for good: Dictionary in Trade.GOODS:
		if good["id"] == "ammo":
			cost = good["price"]
	var start: int = p.trading.cash
	var bought := _buy_into_pack("ammo")
	var spent: int = start - p.trading.cash
	var held: int = p.trading.cash
	var resold: bool = p.trading.sell_slot(0)
	var back: int = p.trading.cash - held
	ok("a bought Ammo Pack resells for less than it cost", bought and resold and spent == cost and back > 0 and back < cost, [spent, back])
	var dearest := 0
	for kind: String in Weapons.DEFS:
		var rounds := int(Weapons.spec(kind).get("mag", 0)) * 2
		if rounds > 0:
			dearest = maxi(dearest, Trade._payout({"id": "ammo", "n": rounds, "weapon": kind}))
	ok("no gun's Ammo Pack resells at a profit", dearest > 0 and dearest < cost, [dearest, cost])


func _buy_into_pack(id: String) -> bool:
	p.logistics.pack.slots.clear()
	return p.trading.buy(id)


func _wait_till(till: Till) -> void:
	for i in 80:
		p.trading.tick_world(0.2)
		if till.grounded:
			return
		await ticks(2)
