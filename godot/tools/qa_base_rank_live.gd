extends Node
## Live compound ranks: Camp slots, a called raid with a radio warning, rank-up, storage loss, disk and the shared row.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_base_rank_live.tscn -- --no-signin

const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Tiers := preload("res://scripts/player_bases/base_tiers.gd")
const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")
const Siege := preload("res://scripts/player_bases/base_siege.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const News := preload("res://scripts/world_gen/world_news.gd")

const SAVE := "user://qa_base_rank_live.json"
const SKILL_SAVE := "user://qa_base_rank_live_skills.json"

var fails := 0
var p: Node3D
var bases: Node3D


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		p.player.health = 100.0
		await get_tree().physics_frame


func until(done: Callable, most: int) -> bool:
	for i in most:
		if done.call():
			return true
		await ticks(1)
	return done.call()


func _wipe() -> void:
	Save.path = SAVE
	SkillTrees.save_override = SKILL_SAVE
	for path: String in [SAVE, SKILL_SAVE]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _spot() -> Vector3:
	for spot: Vector3 in [Places.stand([&"camp", 48.0, 36.0]), Places.stand([&"main_street", 70.0, 55.0]), Vector3(90.0, 0.0, 70.0)]:
		if bases.valid_surface(spot)["ok"]:
			return spot
	return Places.stand([&"camp", 48.0, 36.0])


func _ready() -> void:
	Engine.max_fps = 0
	_wipe()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(12)
	bases = p.player_bases
	for pack: Dictionary in p._packs:
		pack["rest"] = 1e9
	var spot := _spot()
	p.player.global_position = p._open_ground(spot + Vector3(0, 0.2, 3.4))
	p._snap_footing()
	await ticks(6)
	ok("a Camp is planted", bases.plant_core(spot) and bases.rank == Tiers.CAMP, [bases.rank, bases.last_error])
	ok("the first Camp starts the hint flow", bases.hints_step <= 1, bases.hints_step)
	ok("Camp shows its tent, fire and crate", bases._root.get_node_or_null(^"RankLook/Camp") != null)
	ok("Camp has no walls of its own", bases.walls_tier == 0 and bases._root.get_node_or_null(^"Perimeter") == null)
	ok("Camp opens four slots", bases.slot_open(0) and bases.slot_open(7) and not bases.slot_open(4) and not bases.slot_open(15))
	bases.cycle_paint()
	ok("Camp cannot paint the yard yet", bases.paint_i == 0 and bases.last_error.contains("Outpost"), bases.last_error)
	bases.toggle_yard_flag()
	ok("Camp cannot raise a yard flag yet", not bases.yard_flag, bases.last_error)
	p.trading.add_hardware(4000, "QA")
	p.trading.add_scrap(4000, "QA")
	ok("a closed slot refuses a vault", not bases.place_or_upgrade("vault", 4) and bases.last_error.contains("slot"), bases.last_error)
	ok("an open slot takes a generator", bases.place_or_upgrade("generator", 0), bases.last_error)
	ok("rank-up without a held raid is refused", not bases.raise_rank() and bases.last_error.contains("raid"), bases.last_error)
	ok("a rank raid can be called", bases.call_rank_raid(), bases.last_error)
	ok("the horde is on its way", await until(func() -> bool: return bases.watch.night.siege.rows.has(0) and int(bases.watch.night.siege.rows[0]["slot"]) != -2, 800), bases.watch.night.siege.rows)
	ok("the proving raid is marked and sized for Camp", bases.watch.night.siege.rows[0].get("rank") == true and int(bases.watch.night.siege.rows[0]["size"]) >= Tiers.raid_size(Tiers.CAMP) and int(bases.watch.night.siege.rows[0]["rest"]) > 0, bases.watch.night.siege.rows[0])
	ok("the radio warns of the raid", await until(func() -> bool: return bases.watch.night.rows.size() > 0, 200), [bases.watch.night.rows, News.rows()])
	ok("the warning is a proving raid", bases.watch.night.rows.size() > 0 and Siege.proving(bases.watch.night.rows[0]), bases.watch.night.rows)
	bases.stash_hardware = 200
	bases.stash_scrap = 80
	bases.watch.night.siege._end(0, Siege.Phase.LOST)
	await until(func() -> bool: return bases.stash_hardware < 200 or bases.stash_scrap < 80, 120)
	ok("a lost raid costs storage", bases.stash_hardware < 200 or bases.stash_scrap < 80, [bases.stash_hardware, bases.stash_scrap])
	ok("and the Camp still stands", bases.planted() and bases.rank == Tiers.CAMP and bases._root != null)
	ok("a lost raid does not count as held", not bases.raid_held)
	ok("the lost raid leaves the map", await until(func() -> bool: return not bases.watch.night.siege.rows.has(0), 800), bases.watch.night.siege.rows)
	ok("another rank raid can be called", bases.call_rank_raid(), bases.last_error)
	ok("it sets out", await until(func() -> bool: return bases.watch.night.siege.rows.has(0) and int(bases.watch.night.siege.rows[0]["slot"]) != -2, 800), bases.watch.night.siege.rows)
	ok("the radio warns again", await until(func() -> bool: return bases.watch.night.rows.size() > 0, 200), bases.watch.night.rows)
	bases.watch.night.siege._end(0, Siege.Phase.HELD)
	ok("holding it marks the rank", await until(func() -> bool: return bases.raid_held, 120), bases.raid_held)
	ok("then Outpost can be raised", bases.raise_rank() and bases.rank == Tiers.OUTPOST, [bases.rank, bases.last_error])
	ok("the rank-up is announced", bases.watch.hud.last_banner == "OUTPOST STANDS", bases.watch.hud.last_banner)
	ok("Outpost puts up scrap walls", bases.walls_tier >= 1 and bases._root.get_node_or_null(^"Perimeter") != null, bases.walls_tier)
	ok("Outpost opens the ring", bases.slot_open(4) and not bases.slot_open(8))
	bases.cycle_paint()
	ok("Outpost can paint the yard", bases.paint_i > 0, bases.paint_i)
	bases.toggle_yard_flag()
	ok("Outpost can raise a yard flag", bases.yard_flag)
	ok("the vault can snap in now", bases.place_or_upgrade("vault", 4), bases.last_error)
	bases.raid_held = true
	ok("a clanmate rank with the wrong cost is refused", not bases.take_paid_rank(0, 0) and bases.rank == Tiers.OUTPOST, bases.last_error)
	ok("a paid clanmate rank does not charge the owner again", bases.take_paid_rank(Tiers.cost_hardware(Tiers.COMPOUND), Tiers.cost_scrap(Tiers.COMPOUND)) and bases.rank == Tiers.COMPOUND, bases.last_error)
	ok("Compound follows the same rule", bases.rank == Tiers.COMPOUND, bases.last_error)
	ok("Compound walls are concrete tier", bases.walls_tier >= 2, bases.walls_tier)
	bases.raid_held = true
	ok("Stronghold raises", bases.raise_rank() and bases.rank == Tiers.STRONGHOLD, bases.last_error)
	ok("Stronghold has a radio tower", bases._root.get_node_or_null(^"RankLook/RadioTower") != null)
	ok("Stronghold has watch posts", bases._root.get_node_or_null(^"RankLook/WatchPosts") != null)
	ok("the Stronghold raise is announced", bases.watch.hud.last_banner == "STRONGHOLD STANDS", bases.watch.hud.last_banner)
	bases.raid_held = true
	ok("Fortress raises", bases.raise_rank() and bases.rank == Tiers.FORTRESS, bases.last_error)
	ok("Fortress has reinforced walls and a vault hatch", bases.walls_tier >= 3 and bases._root.get_node_or_null(^"RankLook/VaultHatch") != null, bases.walls_tier)
	ok("Fortress opens every slot", bases.slot_open(15))
	var row := Rules.clean(bases.pack())
	ok("the shared row carries the rank", row.get("rank") == Tiers.FORTRESS and row.get("raid_held") == false, row)
	bases.save_state()
	bases.rank = Tiers.CAMP
	bases.load_state()
	ok("the rank is on disk", bases.rank == Tiers.FORTRESS, bases.rank)
	p.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_wipe()
	Save.path = Save.DEFAULT
	SkillTrees.save_override = ""
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))
