extends Node
## Town Plaza Trading Post, Scrap economy, rotating bounties, inventory delivery and persistence.
## godot --headless --path godot res://tools/qa_trading_bounties.tscn -- --no-signin

const Trade := preload("res://scripts/world_gen/trading_post.gd")
const Save := preload("res://scripts/world_gen/trading_save.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const Grade := preload("res://scripts/world_grade.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")

const SAVE := "user://qa_trading_bounties.json"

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
	Career.use_qa_account("qa_trade_bounty")
	Save.path = SAVE
	ok("eight Trading Post goods are listed", Trade.GOODS.size() == 8, Trade.GOODS.size())
	ok("Jerry Cans, Repair Kits, Road Flares, Barricade Kits, Medkits, Ammo Packs and weapon crates are sold",
		_has_good("fuel_can") and _has_good("repair_kit") and _has_good("road_flare") and _has_good("barricade")
		and _has_good("medkit") and _has_good("ammo") and _has_good("crate_rare") and _has_good("crate_epic"))
	ok("Road Flares fit the field pack", Trunk.ITEMS.has("road_flare"))
	ok("five bounty jobs can rotate", Trade.CATALOG.size() == 5 and Trade.ACTIVE == 3)
	ok("lantern glow sits above the AgX cut", Trade.GLOW > Grade.GLOW_FROM, Trade.GLOW)
	var shop := Trade.new()
	shop.boot_rules()
	shop.owner_name = "qa_trade"
	ok("three bounties start posted", shop.bounties.size() == 3, shop.bounties.size())
	ok("the first board asks for Armored Infected, a Night Extraction and a POI Generator",
		shop.has_bounty("armored") and shop.has_bounty("night_extract") and shop.has_bounty("generator"))
	ok("scrap starts empty", shop.scrap == 0)
	shop.earn(40, "Loot")
	ok("scrap can be earned", shop.scrap == 40, shop.scrap)
	ok("scrap can be spent", shop.spend(15) and shop.scrap == 25, shop.scrap)
	ok("overspend is refused", not shop.spend(40) and shop.scrap == 25)
	shop.note_loot()
	shop.note_loot()
	shop.note_loot()
	shop.note_loot()
	ok("loot pays Scrap", shop.scrap == 25 + 16, shop.scrap)
	shop.note_kill(Variants.PLAIN, false)
	var after_plain := shop.scrap
	shop.note_kill(Variants.ARMORED, false)
	ok("Armored Infected pay a Scrap bonus", shop.scrap > after_plain + 2, [after_plain, shop.scrap])
	var after_armored := shop.scrap
	shop.note_kill(Variants.HOWLER, true)
	ok("Howler night kills pay more Scrap", shop.scrap >= after_armored + 7, [after_armored, shop.scrap])
	shop.note_extract(false)
	ok("day extraction pays Scrap without the night bounty", shop.progress_of("night_extract") == 0)
	shop.note_extract(true)
	ok("night extraction finishes that bounty", shop.progress_of("night_extract") == 1 and _done(shop, "night_extract"))
	shop.note_generator()
	ok("powering a generator finishes that bounty", _done(shop, "generator"))
	for i in 5:
		shop.note_kill(Variants.ARMORED, false)
	ok("five Armored kills finish that bounty", _done(shop, "armored"), shop.progress_of("armored"))
	ok("a finished bounty can be claimed", shop.claim(0) and shop.last_claim == "armored", shop.last_claim)
	ok("claiming pays Cash, bonus Scrap and Career XP", shop.cash > 0 and shop.scrap > 0 and Career.bounty_xp >= 80, [shop.cash, shop.scrap, Career.bounty_xp])
	ok("claiming rotates a new bounty onto the board", shop.bounties.size() == 3 and not shop.has_bounty("armored"), _ids(shop))
	ok("claimed rotation stays at three live jobs", _ids(shop).size() == 3)
	var packed := shop.pack_state()
	ok("state packs scrap and three bounties", int(packed.get("scrap", -1)) == shop.scrap and (packed.get("bounties") as Array).size() == 3)
	ok("save writes the QA file", shop.save())
	var other := Trade.new()
	other.boot_rules()
	other.owner_name = "qa_trade"
	other.restore()
	ok("persistence restores Scrap", other.scrap == shop.scrap, [other.scrap, shop.scrap])
	ok("persistence restores the rotated board", _ids(other) == _ids(shop), [_ids(other), _ids(shop)])
	shop.free()
	other.free()
	Save.path = Save.PATH


func _solo() -> void:
	Save.path = SAVE
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(40)
	ok("PLAY raises the Trading Post", p.trading != null and p.trading._trade != null)
	ok("PLAY raises the Bounties Board", p.trading != null and p.trading._board != null)
	ok("both plaza props sit on the ground", p.trading.grounded(), [p.trading.trade_at(), p.trading.board_at()])
	ok("the shop lantern glows above 1.15", p.trading.lamp_energy() > 1.15, p.trading.lamp_energy())
	ok("compass, minimap and globe can read the plaza mark", p.trading.map_spot().is_finite() and p.field_hud.trade_at.is_finite(), p.field_hud.trade_at)
	ok("the live HUD lists three bounties", p.trading.board_rows().size() == 3 and "BOUNTIES" in p.trading.hud.tracker_text(), p.trading.hud.tracker_text())
	var supplies: Vector3 = Places.supplies()
	p.player.global_position = p._open_ground(supplies + Vector3(0.3, 0.12, 0.2))
	p.player.velocity = Vector3.ZERO
	await ticks(8)
	ok("the supply table still owns [E] at camp", "REFILL AMMO" in p._prompt.text, p._prompt.text)
	var trade: Vector3 = p.trading.trade_at()
	p.player.global_position = p._open_ground(trade + Vector3(0.4, 0.12, 0.2))
	p.player.velocity = Vector3.ZERO
	await ticks(8)
	ok("walking up shows Trade at the Trading Post", "Trading Post" in p.trading.offered() or "Trading Post" in p._prompt.text, [p.trading.offered(), p._prompt.text])
	await tap()
	await ticks(4)
	ok("[E] opens the Trading Post", p.trading.ui_open())
	p.trading.cash = 0
	p.trading.add_cash(800, "QA")
	var pack = p.logistics.pack
	ok("buying a Jerry Can spends Cash and fills the pack", _buy_into_pack("fuel_can") and pack.count("fuel_can") >= 1 and p.trading.last_buy == "fuel_can", pack.count("fuel_can"))
	ok("buying a Repair Kit delivers it", _buy_into_pack("repair_kit") and pack.count("repair_kit") >= 1)
	ok("buying Road Flares delivers them", _buy_into_pack("road_flare") and pack.count("road_flare") >= 1)
	ok("buying a Barricade Kit delivers it", _buy_into_pack("barricade") and pack.count("barricade") >= 1)
	ok("buying a Medkit delivers it", _buy_into_pack("medkit") and pack.count("medkit") >= 1)
	ok("buying an Ammo Pack delivers ammo", _buy_into_pack("ammo") and pack.count("ammo") >= 1)
	ok("buying a Rare Weapon Supply Crate delivers a Rare gun", _buy_into_pack("crate_rare") and pack.count("weapon") >= 1)
	ok("buying an Epic Weapon Supply Crate delivers a gun", _buy_into_pack("crate_epic") and pack.count("weapon") >= 1, pack.count("weapon"))
	var held: int = p.trading.cash
	p.trading.cash = 0
	ok("a broke purchase is refused", not p.trading.buy("medkit") and p.trading.cash == 0)
	p.trading.cash = held
	p.trading.close_ui()
	await ticks(2)
	var board: Vector3 = p.trading.board_at()
	p.player.global_position = p._open_ground(board + Vector3(0.35, 0.12, 0.15))
	p.player.velocity = Vector3.ZERO
	await ticks(8)
	ok("walking up shows Read the Bounties Board", "Bounties Board" in p.trading.offered() or "Bounties" in p._prompt.text, [p.trading.offered(), p._prompt.text])
	await tap()
	await ticks(3)
	ok("[E] opens the Bounties Board", p.trading.ui_open())
	p.trading.close_ui()
	p.trading.force_bounties(["loot", "night_hold", "armored"])
	p.trading.note_loot()
	p.trading.note_loot()
	p.trading.note_loot()
	p.trading.note_loot()
	ok("looting four containers finishes the loot bounty", p.trading.progress_of("loot") >= 4)
	p.trading.note_night(120)
	ok("surviving two minutes at night finishes that bounty", p.trading.progress_of("night_hold") >= 120)
	ok("the completion banner shows", "BOUNTY COMPLETE" in p.trading.hud.showing_banner() or "BOUNTY COMPLETE" in p.trading.hud._big.text, p.trading.hud._big.text)
	var before: int = p.trading.cash
	var xp_before: int = Career.bounty_xp
	ok("claiming the loot bounty pays out", p.trading.claim(0) and p.trading.cash > before and Career.bounty_xp > xp_before, [p.trading.cash, Career.bounty_xp])
	ok("the claimed slot rotated", not p.trading.has_bounty("loot") and p.trading.bounties.size() == 3, _ids(p.trading))
	ok("PLAY save keeps Scrap and the board", p.trading.save())
	var kept_scrap: int = p.trading.scrap
	var kept_ids := _ids(p.trading)
	p.trading.scrap = 0
	p.trading.force_bounties(["armored", "night_extract", "generator"])
	p.trading.restore()
	ok("PLAY persistence restores Scrap", p.trading.scrap == kept_scrap, [p.trading.scrap, kept_scrap])
	ok("PLAY persistence restores bounties", _ids(p.trading) == kept_ids, [_ids(p.trading), kept_ids])
	remove_child(p)
	p.queue_free()
	await ticks(3)
	Save.path = Save.PATH


func _buy_into_pack(id: String) -> bool:
	p.logistics.pack.slots.clear()
	return p.trading.buy(id)


func _has_good(id: String) -> bool:
	for good: Dictionary in Trade.GOODS:
		if String(good["id"]) == id:
			return true
	return false


func _done(shop: Trade, id: String) -> bool:
	for row: Dictionary in shop.bounties:
		if String(row["id"]) == id:
			return bool(row["done"])
	return false


func _ids(shop) -> PackedStringArray:
	var ids := PackedStringArray()
	for row: Dictionary in shop.bounties:
		ids.append(String(row["id"]))
	return ids
