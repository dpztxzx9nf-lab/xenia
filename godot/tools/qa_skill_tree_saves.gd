extends Node
## Players who had progress in the two old skill trees keep all of it in the one there is now, and
## the perks do in the live world what they say.
## godot --headless --path godot res://tools/qa_skill_tree_saves.tscn -- --no-signin

const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const BaseSave := preload("res://scripts/player_bases/player_base_save.gd")
const PackSave := preload("res://scripts/vehicles/logistics_save.gd")

const SAVE := "user://qa_skill_tree_saves.json"
const OLD_K := "user://qa_skill_tree_saves_k.json"
const OLD_O := "user://qa_skill_tree_saves_o.json"
const BASE_SAVE := "user://qa_skill_tree_saves_bases.json"
const PACK_SAVE := "user://qa_skill_tree_saves_pack.json"

const OLD_O_ALL: Array[String] = ["quick_reload", "steady_ads", "snap_shot", "iron_grip", "deadeye", "trail_pack", "keen_harvest", "quiet_camp", "field_dress", "apex_hunter", "cheap_frames", "hot_rig", "thick_plate", "nest_optics", "compound_grid"]
const OLD_K_ALL: Array[String] = ["quick_hands", "steady_aim", "heavy_hitter", "parkour_flow", "demolitionist", "iron_lungs", "scavenger", "quiet_step", "field_medic", "grit", "power_savant", "master_smith", "grease_monkey", "fortifier", "salvage_eye"]

const K := {"level": 4, "xp": 75, "points": 1, "respecs": 2, "unlocked": ["iron_lungs", "quick_hands"]}
const O := {"level": 3, "xp": 80, "points": 0, "unlocked": ["trail_pack", "quick_reload"]}

var fails := 0
var p: Node3D


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _write(path: String, words: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(words)
	file.close()


func _wipe() -> void:
	for path: String in [SAVE, OLD_K, OLD_O, BASE_SAVE, PACK_SAVE]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _made() -> SkillTrees:
	var trees := SkillTrees.new()
	add_child(trees)
	return trees


func _ready() -> void:
	Engine.max_fps = 0
	_wipe()
	SkillTrees.save_override = SAVE
	SkillTrees.old_saves_override = [OLD_K, OLD_O]
	BaseSave.path = BASE_SAVE
	PackSave.path = PACK_SAVE
	_check_both()
	_check_one_of_them()
	_check_everything()
	await _check_live()
	_wipe()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_both() -> void:
	_write(OLD_K, JSON.stringify(K))
	_write(OLD_O, JSON.stringify(O))
	var trees := _made()
	ok("every perk of both trees is still known", trees.unlocked.size() == 4 and (K["unlocked"] + O["unlocked"]).all(trees.has_perk), trees.unlocked)
	# Half a level and four fifths of one are a whole level and three tenths of the next.
	ok("levels and points of both add up", trees.level == 7 and trees.points == 2 and trees.respecs == 2, [trees.level, trees.points, trees.respecs])
	ok("so does what was earned towards the next", trees.xp == 43, [trees.xp, trees.xp_to_next()])
	ok("each lane goes on from where it was", trees.can_unlock("grit") and trees.can_unlock("keen_harvest") and trees.can_unlock("heavy_hitter") and trees.can_unlock("demolitionist") and not trees.can_unlock("scavenger"))
	trees.unlock("grit")
	trees.free()
	ok("the old files stay as they were", FileAccess.get_file_as_string(OLD_K) == JSON.stringify(K) and FileAccess.get_file_as_string(OLD_O) == JSON.stringify(O))
	trees = _made()
	ok("a second start counts nothing twice", trees.level == 7 and trees.points == 1 and trees.unlocked.size() == 5 and trees.xp == 43, [trees.level, trees.points, trees.unlocked])
	trees.free()
	_write(SAVE, "{ broken")
	trees = _made()
	ok("a broken file falls back on the old ones", trees.level == 7 and trees.unlocked.size() == 4, [trees.level, trees.unlocked])
	trees.free()


func _check_one_of_them() -> void:
	for each: Array in [[OLD_K, K, 4, 1], [OLD_O, O, 3, 0]]:
		_wipe()
		_write(each[0], JSON.stringify(each[1]))
		var trees := _made()
		ok("with only one old tree it is just that one", trees.level == each[2] and trees.points == each[3] and trees.unlocked.size() == 2, [trees.level, trees.points, trees.unlocked])
		trees.free()
	_wipe()
	var fresh := _made()
	ok("a new player starts at level 1", fresh.level == 1 and fresh.points == 0 and fresh.xp == 0 and fresh.unlocked.is_empty())
	fresh.free()


func _check_everything() -> void:
	_wipe()
	_write(OLD_K, JSON.stringify({"level": 21, "xp": 0, "points": 5, "respecs": 0, "unlocked": OLD_K_ALL}))
	_write(OLD_O, JSON.stringify({"level": 16, "xp": 0, "points": 0, "unlocked": OLD_O_ALL}))
	var trees := _made()
	ok("somebody who had it all still has it all, and the spare points", trees.unlocked.size() == 30 and trees.points == 5 and trees.level == 36, [trees.unlocked.size(), trees.points, trees.level])
	ok("and is as strong as before", is_equal_approx(trees.get_modifier("reload_speed_mult"), 1.18 * 1.10 * 1.08 * 1.20) and is_equal_approx(trees.get_modifier("recoil_mult"), 0.82 * 0.88 * 0.80) and is_equal_approx(trees.get_modifier("rig_payout_mult"), 1.20 * 1.15) and is_equal_approx(trees.get_modifier("wall_hp_mult"), 1.25) and is_equal_approx(trees.get_modifier("pack_slots_bonus"), 13.0) and is_equal_approx(trees.get_modifier("fort_hp_mult"), 1.25) and is_equal_approx(trees.get_modifier("power_output_mult"), 1.20))
	ok("the nine that have no place any more are kept", trees.kept().size() == 9, trees.kept())
	trees.free()
	# The one tree as it was saved until the three paths came.
	_wipe()
	_write(SAVE, JSON.stringify({"level": 31, "xp": 5, "points": 0, "respecs": 1, "unlocked": OLD_K_ALL + OLD_O_ALL}))
	trees = _made()
	ok("a save of the last tree loses nothing either", trees.unlocked.size() == 30 and trees.level == 31 and trees.xp == 5, trees.unlocked.size())
	trees.grant_points(9)
	for id: String in ["bench_hand", "fine_tuning", "field_repair", "deep_search", "lock_picks", "deep_pockets", "tracker", "second_wind", "crowd_fighter"]:
		ok("and %s can be learned on top" % id, trees.unlock(id))
	trees.save()
	trees.free()
	trees = _made()
	ok("all of it is there the next day", trees.unlocked.size() == 39, trees.unlocked.size())
	trees.free()
	_wipe()


func _check_live() -> void:
	_write(OLD_K, JSON.stringify(K))
	_write(OLD_O, JSON.stringify(O))
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(30)
	var live: SkillTrees = p.skill_trees
	ok("the open world brings the old trees over", live.level == 7 and live.unlocked.size() == 4, [live.level, live.unlocked])
	ok("Trail Pack still adds to the backpack", p.logistics.pack.capacity == 30, p.logistics.pack.capacity)
	p.player.equip_weapon("m4")
	var plain: float = float(Weapons.spec("m4")["reload"]) * WeaponBuild.reload_scale("m4") * p.player.loot_reload_scale()
	ok("both reload perks still shorten the M4's reload", is_equal_approx(p.player.reload_time(), plain / (1.18 * 1.20)), [p.player.reload_time(), plain])
	var xp := live.xp
	p.player.kills += 1
	live.tick_world()
	ok("a point of score pays XP", live.xp == xp + SkillTrees.XP["score"], [xp, live.xp])
	p.player.kills += 500
	live.tick_world()
	ok("a score that the server gives back does not", live.xp == xp + SkillTrees.XP["score"], [xp, live.xp])
	live.grant_points(1)
	live.unlocked.append_array(["field_repair", "master_smith", "grease_monkey", "nest_optics"])
	ok("Cheap Frames is learned", live.unlock("cheap_frames"))
	ok("and lowers what a generator costs", p.player_bases.priced_hardware("generator", 1) == ceili(Catalog.cost_hardware("generator", 1) * 0.85), [p.player_bases.priced_hardware("generator", 1), Catalog.cost_hardware("generator", 1)])
	var pack: RefCounted = p.logistics.pack
	pack.slots.clear()
	pack.add("barricade", 500)
	var full: int = pack.used()
	p.trading.goods["coffee"] = 12
	ok("respec gives every point back", live.respec(p.trading) and live.points == 2 + 1 + 4 + 4 and live.unlocked.is_empty(), [live.points, live.unlocked])
	await ticks(30)
	ok("the backpack is as small as it was, and nothing fell out of it", pack.capacity == 24 and full == 30 and pack.used() == full, [pack.capacity, full, pack.used()])
	p.queue_free()
	await ticks(3)
