extends Node
## Co-op POI raids and player-to-player trading.
## godot --headless --path godot res://tools/qa_coop_raids_trading.tscn -- --no-signin

const Raids := preload("res://scripts/world_gen/coop_raids/coop_raids.gd")
const Trade := preload("res://scripts/world_gen/coop_raids/p2p_trading.gd")
const MeshKit := preload("res://scripts/world_gen/coop_raids/raid_mesh.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const WorldGrade := preload("res://scripts/world_grade.gd")

var fails := 0
var p


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["PASS" if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func _ready() -> void:
	_raid_rules()
	_trade_rules()
	await _play_hooks()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _raid_rules() -> void:
	WorldStimuli.reset()
	var raids := Raids.new()
	raids.boot_rules()
	ok("three raid sites are planned", raids.site_count() == 3 and Raids.SITES.size() == 3, raids.site_count())
	ok("Main Town, Red Mesa and Kelp Bay are the raid POIs",
		raids.rows[0]["name"] == "Main Town Courtyard" and raids.rows[1]["name"] == "Red Mesa Airfield"
		and raids.rows[2]["name"] == "Kelp Bay Harbor")
	for i in 3:
		ok("%s sits on the ground" % raids.rows[i]["name"], raids.grounded(i), raids.site_at(i))
		ok("%s starts idle" % raids.rows[i]["name"], raids.phase_of(i) == Raids.Phase.IDLE)
	ok("beacon glow sits above the AgX cut", MeshKit.LED_GLOW > WorldGrade.GLOW_FROM and MeshKit.LED_GLOW > 1.2, MeshKit.LED_GLOW)
	ok("lock strobe glow sits above 1.2", MeshKit.STROBE_GLOW > 1.2, MeshKit.STROBE_GLOW)
	ok("trade crate glow sits above 1.2", MeshKit.CRATE_GLOW > 1.2, MeshKit.CRATE_GLOW)
	ok("a far breach is refused", not raids.start(1, raids.site_at(1) + Vector3(24, 0, 0)))
	ok("standing at Red Mesa starts Stage 1", raids.start(1, raids.site_at(1)) and raids.phase_of(1) == Raids.Phase.PERIMETER, raids.phase_of(1))
	ok("Stage 1 holds a defending pack", raids.remaining_of(1) == Raids.PACK, raids.remaining_of(1))
	ok("the live raid shows on the map", raids.live_spots().size() == 1, raids.live_spots())
	for n in Raids.PACK:
		raids.note_kill(1)
	ok("clearing the pack opens Stage 2", raids.phase_of(1) == Raids.Phase.LOCK and raids.remaining_of(1) == 0, [raids.phase_of(1), raids.remaining_of(1)])
	ok("the lock stays shut until the terminal is powered", not raids.power_lock(1, raids.site_at(1)))
	WorldStimuli.reset()
	ok("powering the lock starts the hold", raids.power_lock(1, raids.lock_at(1)) and raids.phase_of(1) == Raids.Phase.HOLD, raids.hold_left(1))
	ok("the lock emits a WorldStimuli hum", raids.stimuli_live() and WorldStimuli.count() > 0, [raids.last_stimuli, WorldStimuli.count()])
	var heard := WorldStimuli.strongest(raids.lock_at(1))
	ok("that pulse is a HUM or GLOW", heard != null and (heard.kind == WorldStimuli.Kind.HUM or heard.kind == WorldStimuli.Kind.GLOW), heard.kind if heard else -1)
	raids.hold_seconds = 1.2
	raids.rows[1]["hold"] = 1.2
	var bodies: Array = [raids.site_at(1)]
	raids.tick(0.4, bodies)
	ok("the hold countdown runs while someone stays", raids.phase_of(1) == Raids.Phase.HOLD and raids.hold_left(1) < 1.2, raids.hold_left(1))
	raids.rows[1]["hold"] = 0.15
	raids.tick(0.3, bodies)
	ok("the vault unlocks for Stage 3", raids.phase_of(1) == Raids.Phase.VAULT, raids.phase_of(1))
	ok("claiming away from the cache is refused", not raids.claim(1, raids.site_at(1)))
	ok("the cache pays Cash and Scrap", raids.claim(1, raids.vault_at(1)) and int(raids.last_reward.get("cash", 0)) >= Raids.CASH_PAY
		and int(raids.last_reward.get("scrap", 0)) >= Raids.SCRAP_PAY, raids.last_reward)
	ok("the payout also includes ammo, medkits and rarity gear",
		int(raids.last_reward.get("ammo", 0)) > 0 and int(raids.last_reward.get("medkit", 0)) > 0
		and String(raids.last_reward.get("weapon", "")) != "" and int(raids.last_reward.get("tier", 0)) >= 2, raids.last_reward)
	ok("a second claim by the same player is refused", not raids.claim(1, raids.vault_at(1)))
	raids.linger_seconds = 0.4
	raids.rows[1]["hold"] = 0.2
	raids.tick(0.3, bodies)
	ok("the vault cools down after the claim window", raids.phase_of(1) == Raids.Phase.COOL and float(raids.rows[1]["cool"]) > 0.0, [raids.phase_of(1), raids.rows[1]["cool"]])
	raids.cooldown = 0.5
	raids.rows[1]["cool"] = 0.2
	raids.tick(0.3, bodies)
	ok("cooldown reset returns the site to idle", raids.phase_of(1) == Raids.Phase.IDLE, raids.phase_of(1))
	ok("the raid can be started again", raids.start(1, raids.site_at(1)))
	var packed := raids.pack()
	ok("raid state packs and unpacks", Raids.unpack(packed).size() == 3 and Raids.unpack(packed)[1]["phase"] == Raids.Phase.PERIMETER)
	var other := Raids.new()
	other.boot_rules()
	other.follow(packed)
	ok("shared stage progress follows the packed raid", other.phase_of(1) == Raids.Phase.PERIMETER and other.remaining_of(1) == Raids.PACK, [other.phase_of(1), other.remaining_of(1)])
	raids.free()
	other.free()
	WorldStimuli.reset()


func _trade_rules() -> void:
	var trade := Trade.new()
	trade.boot_rules()
	var a := Trade.empty_bag()
	a["cash"] = 120
	a["scrap"] = 40
	a["ammo"] = 30
	a["medkit"] = 2
	a["supplies"] = {"fuel_can": 1, "road_flare": 2}
	var b := Trade.empty_bag()
	b["cash"] = 50
	b["scrap"] = 10
	b["ammo"] = 8
	b["medkit"] = 1
	b["supplies"] = {"repair_kit": 1}
	trade.set_bag(1, a)
	trade.set_bag(2, b)
	ok("loopback trade opens between two player states", trade.begin_loopback(1, 2) and trade.last_result == "open")
	var offer_a := Trade.empty_bag()
	offer_a["cash"] = 40
	offer_a["scrap"] = 8
	offer_a["ammo"] = 10
	offer_a["medkit"] = 1
	offer_a["supplies"] = {"road_flare": 1}
	var offer_b := Trade.empty_bag()
	offer_b["cash"] = 15
	offer_b["scrap"] = 4
	offer_b["ammo"] = 3
	offer_b["supplies"] = {"repair_kit": 1}
	ok("both sides can post an offer", trade.offer_loopback(1, offer_a) and trade.offer_loopback(2, offer_b))
	ok("ready escrows the offered goods", trade.ready_loopback(1) and trade.ready_loopback(2)
		and int(trade.bag_of(1)["cash"]) == 80 and int(trade.bag_of(2)["cash"]) == 35, [trade.bag_of(1)["cash"], trade.bag_of(2)["cash"]])
	ok("the first confirm waits for the other side", trade.confirm_loopback(1) and trade.last_result == "confirm" and trade.session.get("live", false) == true)
	ok("the second confirm swaps atomically", trade.confirm_loopback(2) and trade.last_result == "swap")
	ok("player A received B's offer with no duplication",
		int(trade.bag_of(1)["cash"]) == 95 and int(trade.bag_of(1)["scrap"]) == 36
		and int(trade.bag_of(1)["ammo"]) == 23 and int(trade.bag_of(1)["medkit"]) == 1
		and int(trade.bag_of(1)["supplies"].get("repair_kit", 0)) == 1
		and int(trade.bag_of(1)["supplies"].get("road_flare", 0)) == 1,
		trade.bag_of(1))
	ok("player B received A's offer with no duplication",
		int(trade.bag_of(2)["cash"]) == 75 and int(trade.bag_of(2)["scrap"]) == 14
		and int(trade.bag_of(2)["ammo"]) == 15 and int(trade.bag_of(2)["medkit"]) == 2
		and int(trade.bag_of(2)["supplies"].get("road_flare", 0)) == 1
		and int(trade.bag_of(2)["supplies"].get("fuel_can", 0)) == 0,
		trade.bag_of(2))
	var cash_sum := int(trade.bag_of(1)["cash"]) + int(trade.bag_of(2)["cash"])
	var scrap_sum := int(trade.bag_of(1)["scrap"]) + int(trade.bag_of(2)["scrap"])
	ok("Cash and Scrap totals stay the same after the swap", cash_sum == 170 and scrap_sum == 50, [cash_sum, scrap_sum])

	trade.set_bag(1, a)
	trade.set_bag(2, b)
	trade.begin_loopback(1, 2)
	trade.offer_loopback(1, offer_a)
	trade.offer_loopback(2, offer_b)
	trade.ready_loopback(1)
	trade.cancel_loopback()
	ok("cancel rolls escrow back with no leftover debit",
		int(trade.bag_of(1)["cash"]) == 120 and int(trade.bag_of(1)["scrap"]) == 40
		and int(trade.bag_of(2)["cash"]) == 50 and int(trade.bag_of(2)["medkit"]) == 1
		and trade.last_result == "cancel",
		[trade.bag_of(1), trade.bag_of(2)])

	var short := Trade.empty_bag()
	short["cash"] = 4
	trade.set_bag(1, short)
	trade.set_bag(2, b)
	trade.begin_loopback(1, 2)
	trade.offer_loopback(1, offer_a)
	ok("an offer larger than the bag is refused", not trade.ready_loopback(1) and int(trade.bag_of(1)["cash"]) == 4)

	var snap_a := Trade.copy_bag(a)
	var snap_b := Trade.copy_bag(b)
	ok("a direct bag swap is atomic", Trade.swap_bags(snap_a, snap_b, offer_a, offer_b)
		and int(snap_a["cash"]) == 95 and int(snap_b["cash"]) == 75)
	var bad := Trade.copy_bag(a)
	var keep := Trade.copy_bag(b)
	var before := int(bad["cash"])
	ok("a refused swap leaves both bags unchanged", not Trade.swap_bags(bad, keep, offer_a, {"cash": 999})
		and int(bad["cash"]) == before and int(keep["cash"]) == 50)

	trade.set_bag(1, Trade.copy_bag(a))
	var crate: Node3D = trade.drop_satchel(1, offer_a, Vector3.ZERO)
	ok("a trade satchel escrows the dropped goods", crate != null and int(trade.bag_of(1)["cash"]) == 80, trade.bag_of(1)["cash"])
	trade.set_bag(2, Trade.copy_bag(b))
	ok("a squadmate can accept the satchel", trade.accept_satchel(2, crate) and int(trade.bag_of(2)["cash"]) == 90
		and int(trade.bag_of(1)["cash"]) == 80, [trade.bag_of(1)["cash"], trade.bag_of(2)["cash"]])
	trade.set_bag(1, Trade.copy_bag(a))
	var back: Node3D = trade.drop_satchel(1, offer_a, Vector3(1, 0, 0))
	ok("the owner can reclaim an unused satchel", trade.reclaim_satchel(1, back) and int(trade.bag_of(1)["cash"]) == 120, trade.bag_of(1)["cash"])
	trade.free()


func _play_hooks() -> void:
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(40)
	var raids: Node = p.get_node_or_null(^"CoopRaids")
	ok("PLAY raises the co-op raid sites", raids != null and raids.views.size() == 3, raids.views.size() if raids else 0)
	if raids:
		for i in 3:
			ok("%s breach is grounded in PLAY" % raids.rows[i]["name"], raids.grounded(i), raids.site_at(i))
			ok("%s beacon LEDs glow above 1.2" % raids.rows[i]["name"], raids.led_energy(i) > 1.2, raids.led_energy(i))
		ok("PLAY also raises player-to-player trading", raids.trading != null)
		ok("the maps can read the three raid markers", raids.map_spots().size() == 3, raids.map_spots())
	if p.get("_full_map") and p._full_map.get("play_root") == null:
		p._full_map.play_root = p
	remove_child(p)
	p.queue_free()
	await ticks(3)
