extends Node
## Co-op POI raids.
## godot --headless --path godot res://tools/qa_coop_raids.tscn -- --no-signin

const Raids := preload("res://scripts/world_gen/coop_raids/coop_raids.gd")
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
	ok("cache crate glow sits above 1.2", MeshKit.CRATE_GLOW > 1.2, MeshKit.CRATE_GLOW)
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
	ok("the cache pays Cash and Scrap", raids.claim(1, raids.vault_at(1)) and int(raids.last_reward.get("swap", 0)) >= Raids.WORTH_PAY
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
	var told: Array = []
	raids.tell = func(rows: Array) -> void: told.append(rows)
	raids.tick(0.3, bodies)
	ok("and everybody else is told so", not told.is_empty() and told[-1][1][0] == Raids.Phase.IDLE, told.size())
	raids.tell = Callable()
	ok("cooldown reset returns the site to idle", raids.phase_of(1) == Raids.Phase.IDLE, raids.phase_of(1))
	ok("the raid can be started again", raids.start(1, raids.site_at(1)))
	var packed := raids.pack()
	ok("raid state packs and unpacks", Raids.unpack(packed).size() == 3 and Raids.unpack(packed)[1]["phase"] == Raids.Phase.PERIMETER)
	var other := Raids.new()
	other.boot_rules()
	other.follow(packed)
	ok("shared stage progress follows the packed raid", other.phase_of(1) == Raids.Phase.PERIMETER and other.remaining_of(1) == Raids.PACK, [other.phase_of(1), other.remaining_of(1)])
	_new_keeper(packed)
	raids.free()
	other.free()
	WorldStimuli.reset()


class Stub extends Node3D:
	var arena_id := 0
	var dead := false
	var wits: Variant = 1
	var home := Vector3.ZERO
	var home_range := 0.0
	var notice_range := 0.0
	var lose_range := 0.0
	var way_by := Vector3.INF


class Keeper extends Node:
	var _zombies := {}
	var _packs := []


func _new_keeper(packed: Array) -> void:
	var ground := Node3D.new()
	add_child(ground)
	var keeper := Keeper.new()
	for id in [31, 32, 33, 90]:
		var zombie := Stub.new()
		zombie.arena_id = id
		ground.add_child(zombie)
		keeper._zombies[id] = zombie
	packed[1][4] = [31, 32, 33, 555]
	var raids := Raids.new()
	raids.boot_rules()
	raids.host = keeper
	raids.zone = ground
	raids.follow(packed)
	raids.take_over()
	ok("a new keeper carries on with the pack that is there", raids._up(1) == [keeper._zombies[31], keeper._zombies[32], keeper._zombies[33]] and keeper._zombies[31].wits == null and keeper._zombies[90].wits == 1)
	ok("and raises only who is missing", raids.rows[1]["due"].size() == Raids.PACK - 3, raids.rows[1]["due"].size())
	keeper._zombies[31].dead = true
	raids._watch_pack(1)
	ok("whoever of them falls counts", raids.remaining_of(1) == Raids.PACK - 1, raids.remaining_of(1))
	for i in 3:
		var one: Stub = keeper._zombies[[90, 32, 33][i]]
		one.position = raids.site_at(i)
		one.way_by = one.global_position
		raids.rows[i]["pack"] = [one]
		raids.rows[i]["due"] = []
	for i in 6:
		raids._raise_due(0.25, [])
	ok("three packs at once all find round their corners", [90, 32, 33].all(func(id: int) -> bool: return not keeper._zombies[id].way_by.is_finite()))
	raids.free()
	keeper.free()
	ground.free()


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
		ok("the maps can read the three raid markers", raids.map_spots().size() == 3, raids.map_spots())
	if p.get("_full_map") and p._full_map.get("play_root") == null:
		p._full_map.play_root = p
	remove_child(p)
	p.queue_free()
	await ticks(3)
