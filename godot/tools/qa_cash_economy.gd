extends Node
## Hardware and Scrap earned, spent and kept on disk, and the cash registers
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
	_check_unreadable()
	await _solo()
	_wipe()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _wipe() -> void:
	Save.path = SAVE
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	var folder := DirAccess.open("user://")
	if folder:
		for name: String in folder.get_files():
			if name.begins_with("qa_cash_economy.json.bad-"):
				DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + name))
	Save.path = Save.PATH


## A torn wallet file is moved aside. The next save must not write over those words.
func _check_unreadable() -> void:
	Save.path = SAVE
	Save.write("qa_cash", {"hardware": 12, "scrap": 3})
	Save.write("other", {"hardware": 9, "scrap": 1})
	var torn := "{not a wallet"
	var file := FileAccess.open(SAVE, FileAccess.WRITE)
	file.store_string(torn)
	file.close()
	Save.read("qa_cash")
	Save.write("qa_cash", {"hardware": 1, "scrap": 0})
	var kept := ""
	var folder := DirAccess.open("user://")
	if folder:
		for name: String in folder.get_files():
			if name.begins_with("qa_cash_economy.json.bad-"):
				kept = name
	ok("a wallet save that cannot be read is kept", kept != "" and FileAccess.get_file_as_string("user://" + kept) == torn, kept)
	ok("and the torn words are not written back", not FileAccess.file_exists(SAVE) or FileAccess.get_file_as_string(SAVE) != torn)
	if kept != "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + kept))
	ok("and a later save can write again", Save.write("qa_cash", {"hardware": 4, "scrap": 2}) and int(Save.read("qa_cash").get("hardware", 0)) == 4)
	Save.path = Save.PATH


func _rules() -> void:
	Career.use_qa_account("qa_cash_economy")
	Save.path = SAVE
	ok("registers and safes stand in shops, gas stations, motels and offices", Spots.TILLS.size() >= 12, Spots.TILLS.size())
	var shop := Wallet.new()
	shop.boot_rules()
	shop.owner_name = "qa_cash"
	ok("Hardware and Scrap both start empty", shop.hardware == 0 and shop.scrap == 0)
	shop.add_hardware(85, "QA")
	ok("Hardware can be earned", shop.hardware == 85, shop.hardware)
	ok("Hardware can be spent", shop.spend_hardware(25) and shop.hardware == 60, shop.hardware)
	ok("Hardware overspend is refused", not shop.spend_hardware(90) and shop.hardware == 60)
	shop.add_scrap(20, "QA")
	ok("Scrap still earns through the old API", shop.earn(10) == 30 and shop.scrap == 30, shop.scrap)
	ok("Scrap still spends through the old API", shop.spend(8) and shop.scrap == 22, shop.scrap)
	ok("add_scrap and spend_scrap stay available", shop.add_scrap(5) == 27 and shop.spend_scrap(7) and shop.scrap == 20)
	var change: Array = shop.loose_change()
	ok("a search finds Hardware and Scrap", change.map(func(row: Array) -> String: return row[0]) == ["swap", "scrap"] and change.all(func(row: Array) -> bool: return row[1] > 0), change)
	var packed := shop.pack_state()
	ok("state packs Hardware beside Scrap", int(packed.get("hardware", -1)) == shop.hardware and int(packed.get("scrap", -1)) == shop.scrap)
	ok("save writes the QA file", shop.save())
	var other := Wallet.new()
	other.boot_rules()
	other.owner_name = "qa_cash"
	other.restore()
	ok("persistence restores Hardware", other.hardware == shop.hardware, [other.hardware, shop.hardware])
	ok("persistence restores Scrap beside Hardware", other.scrap == shop.scrap, [other.scrap, shop.scrap])
	var legacy := Wallet.new()
	legacy.boot_rules()
	legacy.load_state({"scrap": 44, "bounties": [], "rotate": 0})
	ok("an old Scrap-only save still loads", legacy.banked_scrap == 44 and legacy.scrap == 0 and legacy.hardware == 0, [legacy.banked_scrap, legacy.scrap, legacy.hardware])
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
	ok("the HUD bankroll shows Hardware and Scrap", "HARDWARE" in p.trading.hud.chip_text() and "SCRAP" in p.trading.hud.chip_text(), p.trading.hud.chip_text())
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
		var had_before: int = p.trading.hardware
		await tap()
		await ticks(16)
		ok("[E] cracks the register open", till.looted and p.trading.hardware == had_before and Ground.amount(p, "swap") > 0, [till.looted, Ground.amount(p, "swap"), had_before])
		ok("the drawer stays visibly popped open", till.popped() > 0.12, till.popped())
		ok("the payout sits in the 60 to 180 band", p.trading.last_crack >= Wallet.TILL_MIN and p.trading.last_crack <= Wallet.TILL_MAX, p.trading.last_crack)
		ok("a cracked register cannot be opened twice", not till.crack() and till.looted)
	ok("PLAY save keeps Hardware and Scrap", p.trading.save())
	var kept_hardware: int = p.trading.hardware
	var kept_scrap: int = p.trading.scrap
	p.trading.hardware = 0
	p.trading.scrap = 0
	p.trading.restore()
	ok("PLAY persistence restores Hardware", p.trading.hardware == kept_hardware, [p.trading.hardware, kept_hardware])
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
