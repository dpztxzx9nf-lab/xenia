extends "res://tools/qa_open_world.gd"
## Outpost Market Dock and heli pad: tiers, lit beacons, WorldStimuli, selling supplies,
## powered payouts, blackout pause, and persistence.
## godot --headless --path godot res://tools/qa_base_market_dock.tscn -- --no-signin

const Bases := preload("res://scripts/world_gen/clan_bases.gd")
const Dock := preload("res://scripts/world_gen/base_market_dock.gd")
const Save := preload("res://scripts/world_gen/base_market_save.gd")
const TradeSave := preload("res://scripts/world_gen/trading_save.gd")
const Grade := preload("res://scripts/world_grade.gd")
const Kind := WorldStimuli.Kind

const BASES := "user://qa_base_market_dock_bases.json"
const DOCK := "user://qa_base_market_dock.json"
const TRADE := "user://qa_base_market_dock_trade.json"
const ACCOUNT := "qa_base_market_dock"

var c: Bases
var d: Dock


func _ready() -> void:
	Engine.max_fps = 0
	Bases.save_path = BASES
	Save.path = DOCK
	TradeSave.path = TRADE
	Career.use_qa_account(ACCOUNT)
	_clean_up()
	Career.reload()
	_rules()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(12)
	c = p.clan_bases
	d = c.market
	d.owner_name = ACCOUNT
	p.trading.owner_name = ACCOUNT
	p.zone.atmosphere.day_length_seconds = 1.0e9
	clear_all()
	await _live()
	p.queue_free()
	await ticks(3)
	_clean_up()
	Save.path = Save.PATH
	TradeSave.path = TradeSave.PATH
	Bases.save_path = Bases.SAVE
	ok("nothing of the check is left on disk", not FileAccess.file_exists(DOCK) and not FileAccess.file_exists(BASES))
	print("%s  qa_base_market_dock, %d failed" % ["PASS" if fails == 0 else "FAIL", fails])
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _clean_up() -> void:
	for path: String in [BASES, DOCK, TRADE, "user://xenia_career_%s.json" % ACCOUNT]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func both(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func stand(i: int, local: Vector3) -> void:
	p.player.global_position = p.zone.to_global(c.spot_of(i, local))
	p.player.velocity = Vector3.ZERO
	p._snap_footing()
	face(c.bases[i]["frame"].basis * Vector3.FORWARD)
	await both(4)


func press_interact() -> void:
	Input.action_press("interact")
	await both(2)
	Input.action_release("interact")
	await both(2)


func _rules() -> void:
	ok("beacon emission sits above 1.2", Dock.BEACON_EMISSION > 1.2, Dock.BEACON_EMISSION)
	ok("beacon glow sits above the AgX cut", Dock.BEACON_GLOW > Grade.GLOW_FROM, Dock.BEACON_GLOW)
	ok("three dock tiers are named", Dock.TIER_NAME.size() == 4 and Dock.TIER_NAME[1] == "Loading Crate" and Dock.TIER_NAME[2] == "Lit Helipad" and Dock.TIER_NAME[3] == "Survivor Trade Hub")
	ok("payouts grow with the dock", Dock.PAY[1] < Dock.PAY[2] and Dock.PAY[2] < Dock.PAY[3])
	var shop := Dock.new()
	shop.boot_rules()
	ok("every base starts as a loading crate", shop.rows.size() == 5 and shop.tier_of(0) == 1 and shop.payout_of(0) == 0)
	shop.free()


func _live() -> void:
	ok("PLAY raises a market dock on every clan base", d != null and d.rows.size() == c.base_count(), d.rows.size() if d else 0)
	ok("each yard has a trade terminal and a helipad", d.terminal_at(0).is_finite() and d.pad_at(0).is_finite())
	ok("the dock starts at tier 1", d.tier_of(0) == 1 and not d.beacons_on(0))
	await stand(0, Dock.TERMINAL + Vector3(0, 0.1, 1.1))
	ok("an unclaimed terminal stays locked", "locked" in c.offered() or "locked" in d.offered(), [c.offered(), d.offered()])
	ok("the farmhouse is claimed", c.claim(0, "DOCK", 2) and c.is_mine(0))
	await stand(0, Dock.TERMINAL + Vector3(0, 0.1, 1.1))
	ok("the claimed terminal offers the Base Trade Terminal", "Base Trade Terminal" in d.offered() or "Base Trade Terminal" in c.offered(), [c.offered(), d.offered()])
	await press_interact()
	ok("[E] opens the Base Trade Terminal", d.ui_open())
	ok("the market panel focuses a button for the controller", d.hud._first != null and d.hud._first.has_focus())
	d.close_ui()
	await both(2)
	p.trading.scrap = 0
	p.trading.earn(200, "QA")
	c.stash.supplies = {"ammo": 3, "armor": 2, "meds": 1}
	c.stash.save_stash()
	var scrap_before: int = p.trading.scrap
	d._open_i = 0
	ok("stash supplies sell for Scrap", d.sell_stash() and p.trading.scrap == scrap_before + 3 * 2 + 2 * 5 + 1 * 4, [scrap_before, p.trading.scrap])
	ok("the stash is emptied by the sale", int(c.stash.supplies["ammo"]) == 0 and int(c.stash.supplies["armor"]) == 0)
	p.logistics.pack.slots.clear()
	p.logistics.pack.add("medkit", 1)
	p.logistics.pack.add("fuel_can", 1)
	scrap_before = p.trading.scrap
	ok("pack supplies sell for Scrap", d.sell_pack() and p.trading.scrap == scrap_before + 8 + 10, [scrap_before, p.trading.scrap])
	ok("sold pack goods leave the pack", p.logistics.pack.count("medkit") == 0 and p.logistics.pack.count("fuel_can") == 0)
	ok("tier 1 cannot light the pad", not d.toggle_beacons() and d.beacon_energy(0) == 0.0)
	ok("the dock upgrades to a lit helipad", d.upgrade() and d.tier_of(0) == 2, d.tier_of(0))
	ok("upgrading to the helipad switches the beacons on", d.beacons_on(0))
	ok("unpowered beacons stay dark", d.beacon_energy(0) == 0.0, d.beacon_energy(0))
	ok("the breaker powers the base", c.set_power(0, true) and c.powered(0))
	d.present(0.05)
	ok("lit beacons emit above 1.2", d.beacon_energy(0) > 1.2, d.beacon_energy(0))
	WorldStimuli.reset()
	d.report()
	var pad_scene: Vector3 = p.zone.to_global(d.pad_at(0))
	ok("lit pad beacons leave a WorldStimuli glow", WorldStimuli.signature(pad_scene, 8.0)["light"] > 0.0, WorldStimuli.signature(pad_scene, 8.0))
	ok("the beacons can be switched off", d.toggle_beacons() and not d.beacons_on(0))
	d.blackout(0)
	WorldStimuli.reset()
	d.report()
	ok("switched-off beacons leave no light signature", WorldStimuli.signature(pad_scene, 8.0)["light"] == 0.0)
	ok("the beacons can be switched back on", d.toggle_beacons() and d.beacons_on(0))
	d.present(0.05)
	ok("the dock upgrades to a survivor trade hub", d.upgrade() and d.tier_of(0) == 3, d.tier_of(0))
	d.rows[0]["payout"] = 0
	d.rows[0]["play"] = 0.0
	d.advance_play(0, Dock.PAY_EVERY)
	ok("powered play fills a supply payout", d.payout_of(0) == Dock.PAY[3], d.payout_of(0))
	ok("the breaker can black the base out", c.set_power(0, false) and not c.powered(0))
	var held := d.payout_of(0)
	d.advance_play(0, Dock.PAY_EVERY * 2.0)
	ok("a blackout pauses the supply payout", d.payout_of(0) == held, d.payout_of(0))
	ok("claiming a payout is refused in a blackout", not d.claim_payout() and d.payout_of(0) == held)
	ok("power returns", c.set_power(0, true) and c.powered(0))
	scrap_before = p.trading.scrap
	d._open_i = 0
	ok("the waiting payout can be claimed", d.claim_payout() and d.payout_of(0) == 0 and p.trading.scrap == scrap_before + held, [p.trading.scrap, scrap_before, held])
	d.rows[0]["payout"] = 12
	d.rows[0]["beacons"] = true
	ok("the dock writes its own save", d.save())
	d.rows[0]["tier"] = 1
	d.rows[0]["payout"] = 0
	d.rows[0]["beacons"] = false
	d.restore()
	ok("persistence restores the trade hub", d.tier_of(0) == 3, d.tier_of(0))
	ok("persistence restores the unpaid payout", d.payout_of(0) == 12, d.payout_of(0))
	ok("persistence restores the beacon switch", d.beacons_on(0))
	var other := Dock.new()
	other.boot_rules()
	other.owner_name = ACCOUNT
	other.restore()
	ok("a fresh dock reads the same saved hub", other.tier_of(0) == 3 and other.payout_of(0) == 12 and other.beacons_on(0), other.pack_state())
	other.free()
	var packed: Array = c.pack()
	ok("relay pack carries dock tier and pad beacons", packed.size() == 1 and packed[0].size() >= 6 and int(packed[0][4]) == 3 and int(packed[0][5]) == 1, packed)
	c.release(0)
	c.accept(501, [[0, "OWL", 2, 1, 2, 1]])
	ok("a friend's lit helipad shows on this game", c.claimed(0) and not c.is_mine(0) and d.shown_tier(0) == 2 and d.shown_beacons(0), [c.bases[0]["tag"], d.shown_tier(0), d.shown_beacons(0)])
	c.set_power(0, true)
	d.present(0.05)
	ok("the keeper can light a friend's pad beacons", d.beacon_energy(0) > 1.2, d.beacon_energy(0))
	c.accept(501, [])
	ok("a friend who leaves takes the guest pad with them", not c.claimed(0) and d.shown_tier(0) == 1)
