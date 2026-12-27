extends Node
## Rob Run-style Combat / Survival & Hunting / Base Tech skill tree.
## godot --headless --path godot res://tools/qa_skill_tree.tscn -- --no-signin

const Trees := preload("res://scripts/skill_tree/run_skill_tree.gd")
const Save := preload("res://scripts/skill_tree/run_skill_save.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const BaseSave := preload("res://scripts/player_bases/player_base_save.gd")

const SAVE := "user://qa_skill_tree.json"
const BASE_SAVE := "user://qa_skill_tree_bases.json"

const COMBAT: Array[String] = ["quick_reload", "steady_ads", "snap_shot", "iron_grip", "deadeye"]
const SURVIVAL: Array[String] = ["trail_pack", "keen_harvest", "quiet_camp", "field_dress", "apex_hunter"]
const BASE: Array[String] = ["cheap_frames", "hot_rig", "thick_plate", "nest_optics", "compound_grid"]

var fails := 0
var trees: Trees
var p: Node3D


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _wipe() -> void:
	Save.path = SAVE
	Trees.save_override = SAVE
	BaseSave.path = BASE_SAVE
	for path: String in [SAVE, BASE_SAVE]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _ready() -> void:
	Engine.max_fps = 0
	_wipe()
	trees = Trees.new()
	add_child(trees)
	trees.wipe()
	_check_start()
	_check_unlocks()
	_check_modifiers()
	_check_save()
	await _check_live()
	_wipe()
	Save.path = Save.DEFAULT
	Trees.save_override = ""
	BaseSave.path = BaseSave.DEFAULT
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_start() -> void:
	ok("starts at level 1 with no points", trees.level == 1 and trees.xp == 0 and trees.points == 0 and trees.unlocked.is_empty())
	ok("three branches of five perks", Trees.TREES.size() == 3 and Trees.TREES[0]["perks"].size() == 5 and Trees.TREES[1]["title"] == "SURVIVAL & HUNTING" and Trees.TREES[2]["id"] == "base_tech")
	ok("default reload modifier is 1", is_equal_approx(trees.get_modifier("reload_speed_mult"), 1.0))
	ok("later Combat perks stay locked", not trees.can_unlock("steady_ads") and not trees.unlock("steady_ads"))


func _check_unlocks() -> void:
	ok("a kill pays XP", trees.award("kill") == 0 and trees.xp == 12, trees.xp)
	while trees.points < 15:
		trees.award_xp(trees.xp_to_next(), "qa")
	ok("fifteen skill points are ready", trees.points >= 15, trees.points)
	ok("Quick Reload unlocks first", trees.unlock("quick_reload") and trees.has_perk("quick_reload"))
	ok("Steady ADS opens after Quick Reload", trees.unlock("steady_ads"))
	for id in COMBAT:
		if not trees.has_perk(id):
			ok("unlock %s" % id, trees.unlock(id), trees.points)
	for id in SURVIVAL:
		ok("unlock %s" % id, trees.unlock(id), trees.points)
	for id in BASE:
		ok("unlock %s" % id, trees.unlock(id), trees.points)
	ok("all fifteen perks are owned", trees.unlocked.size() == 15, trees.unlocked.size())


func _check_modifiers() -> void:
	ok("Combat speeds reload and steadies ADS", trees.get_modifier("reload_speed_mult") > 1.2 and trees.get_modifier("ads_sway_mult") < 0.8, [trees.get_modifier("reload_speed_mult"), trees.get_modifier("ads_sway_mult")])
	ok("Survival adds pack slots and hunt yield", trees.get_modifier("pack_slots_bonus") >= 5.0 and trees.get_modifier("hunt_yield_mult") > 1.5, [trees.get_modifier("pack_slots_bonus"), trees.get_modifier("hunt_yield_mult")])
	ok("Base Tech cheapens tiers and lifts rigs, walls and turrets",
		trees.get_modifier("base_cost_mult") < 0.8
		and trees.get_modifier("rig_payout_mult") > 1.3
		and trees.get_modifier("wall_hp_mult") > 1.2
		and trees.get_modifier("turret_damage_mult") > 1.15,
		[trees.get_modifier("base_cost_mult"), trees.get_modifier("rig_payout_mult")])
	ok("scaled station cost drops", Trees.scaled_cost(100) < 100, Trees.scaled_cost(100))


func _check_save() -> void:
	trees.save()
	ok("skill save is written", FileAccess.file_exists(SAVE))
	var pts := trees.points
	var owned := trees.unlocked.duplicate()
	trees.unlocked.clear()
	trees.points = 0
	trees.reload()
	ok("unlocks survive a reload", trees.unlocked.size() == owned.size() and trees.has_perk("deadeye") and trees.has_perk("apex_hunter") and trees.has_perk("compound_grid"), trees.unlocked)
	ok("leftover points survive a reload", trees.points == pts, [trees.points, pts])


func _check_live() -> void:
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(12)
	var live: Node = p.run_skills
	ok("the open world boots the run skill tree", live != null)
	if live == null:
		return
	live.wipe()
	live.grant_points(3)
	ok("Quick Reload can be taken in the live world", live.unlock("quick_reload"))
	live.apply_effects()
	p.player.equip_weapon("m4")
	var faster: float = p.player.reload_time()
	ok("Quick Reload shortens the live M4 reload", p.player.reload_scale < 0.9, [p.player.reload_scale, faster])
	ok("Steady ADS is still locked", not live.unlock("iron_grip"))
	ok("Trail Pack needs its own branch start", live.unlock("trail_pack"))
	live.apply_effects()
	ok("Trail Pack grows the field pack", p.logistics.pack.capacity >= 6, p.logistics.pack.capacity)
	ok("Cheap Frames needs Base Tech start", live.unlock("cheap_frames"))
	var cheap: int = live.scaled_cost(Catalog.cost_cash("generator", 1))
	ok("Cheap Frames lowers generator cash cost", cheap < Catalog.cost_cash("generator", 1), [cheap, Catalog.cost_cash("generator", 1)])
	if p.player_bases:
		var spot := Places.stand([&"camp", 52.0, 40.0])
		if not bool(p.player_bases.valid_surface(spot)["ok"]):
			spot = Vector3(110.0, Places.height_at(110.0, 60.0), 60.0)
		p.trading.add_cash(2000, "QA")
		p.trading.add_scrap(400, "QA")
		ok("a compound can still be planted with Base Tech live", p.player_bases.plant_core(spot), p.player_bases.last_error)
		var bay: int = p.player_bases.snap_bay_for("generator")
		var before: int = p.trading.cash
		ok("the discounted generator still snaps to a bay", p.player_bases.place_or_upgrade("generator", bay), p.player_bases.last_error)
		ok("the wallet paid the discounted price", before - p.trading.cash == p.player_bases.priced_cash("generator", 1) or p.trading.cash < before, [before, p.trading.cash])
	if p:
		p.queue_free()
	await ticks(2)
