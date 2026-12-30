extends Node
## The two currencies: Cash and Scrap earned, spent and kept on disk, and the cash registers
## and safes that stay visibly open.
## godot --headless --path godot res://tools/qa_cash_economy.tscn -- --no-signin

const Ground := preload("res://tools/loot_on_ground.gd")
const Facing := preload("res://tools/qa_look.gd")
const Wallet := preload("res://scripts/world_gen/wallet.gd")
const Save := preload("res://scripts/world_gen/wallet_save.gd")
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
	ok("registers and safes stand in shops, gas stations, motels and offices", Spots.TILLS.size() >= 12, Spots.TILLS.size())
	var shop := Wallet.new()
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
	var change: Array = shop.loose_change()
	ok("a search finds Cash and Scrap", change.map(func(row: Array) -> String: return row[0]) == ["cash", "scrap"] and change.all(func(row: Array) -> bool: return row[1] > 0), change)
	var packed := shop.pack_state()
	ok("state packs Cash beside Scrap", int(packed.get("cash", -1)) == shop.cash and int(packed.get("scrap", -1)) == shop.scrap)
	ok("save writes the QA file", shop.save())
	var other := Wallet.new()
	other.boot_rules()
	other.owner_name = "qa_cash"
	other.restore()
	ok("persistence restores Cash", other.cash == shop.cash, [other.cash, shop.cash])
	ok("persistence restores Scrap beside Cash", other.scrap == shop.scrap, [other.scrap, shop.scrap])
	var legacy := Wallet.new()
	legacy.boot_rules()
	legacy.load_state({"scrap": 44, "bounties": [], "rotate": 0})
	ok("an old Scrap-only save still loads", legacy.banked_scrap == 44 and legacy.scrap == 0 and legacy.cash == 0, [legacy.banked_scrap, legacy.scrap, legacy.cash])
	shop.free()
	other.free()
	legacy.free()
	Save.path = Save.PATH


func _solo() -> void:
	Save.path = SAVE
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(40)
	ok("PLAY raises the wallet", p.trading != null and p.trading is Wallet)
	ok("PLAY raises POI cash registers", p.trading.registers.size() >= 12, p.trading.registers.size())
	ok("the HUD bankroll shows Cash and Scrap", "$" in p.trading.hud.chip_text() and "SCRAP" in p.trading.hud.chip_text(), p.trading.hud.chip_text())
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
		await Facing.about(p, "Cash Register")
		ok("walking up offers Crack the Cash Register", "Cash Register" in p.trading.offered() or "Cash Register" in p._prompt.text, [p.trading.offered(), p._prompt.text])
		var cash_before: int = p.trading.cash
		await tap()
		await ticks(16)
		ok("[E] cracks the register open", till.looted and p.trading.cash == cash_before and Ground.amount(p, "cash") >= Wallet.CASH_MIN, [till.looted, Ground.amount(p, "cash"), cash_before])
		ok("the drawer stays visibly popped open", till.popped() > 0.12, till.popped())
		ok("the payout sits in the $60-$180 band", p.trading.last_crack >= Wallet.CASH_MIN and p.trading.last_crack <= Wallet.CASH_MAX, p.trading.last_crack)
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


func _wait_till(till: Till) -> void:
	for i in 80:
		p.trading.tick_world(0.2)
		if till.grounded:
			return
		await ticks(2)
