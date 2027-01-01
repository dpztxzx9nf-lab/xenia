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
	ok("every perk of both trees is still known", (K["unlocked"] + O["unlocked"]).all(trees.has_perk), trees.unlocked)
	ok("each branch goes on from what was known of it", trees.reached("running") >= 1 and trees.reached("shooting") >= 2 and trees.reached("bench") == 0, trees.practice)
	ok("the spare point has become practice, and picks nothing", trees.practice.values().reduce(func(sum: float, one: float) -> float: return sum + one, 0.0) > 30.0 and not trees.can_pick("iron_grip"), trees.practice)
	var known := trees.unlocked.duplicate()
	var grown := trees.practice.duplicate()
	trees.save()
	trees.free()
	ok("the old files stay as they were", FileAccess.get_file_as_string(OLD_K) == JSON.stringify(K) and FileAccess.get_file_as_string(OLD_O) == JSON.stringify(O))
	trees = _made()
	ok("a second start counts nothing twice", trees.practice == grown and known.size() == trees.unlocked.size(), [trees.practice, trees.unlocked])
	trees.free()
	_write(SAVE, "{ broken")
	trees = _made()
	ok("a broken file falls back on the old ones", trees.practice == grown and known.all(trees.has_perk), trees.unlocked)
	trees.free()


func _check_one_of_them() -> void:
	for each: Array in [[OLD_K, K], [OLD_O, O]]:
		_wipe()
		_write(each[0], JSON.stringify(each[1]))
		var trees := _made()
		ok("with only one old tree it is just that one", each[1]["unlocked"].all(trees.has_perk) and trees.unlocked.size() < 5, trees.unlocked)
		trees.free()
	_wipe()
	var fresh := _made()
	ok("a new player starts with nothing", fresh.unlocked.is_empty() and fresh.practice.is_empty())
	fresh.free()


func _check_everything() -> void:
	_wipe()
	_write(OLD_K, JSON.stringify({"level": 21, "xp": 0, "points": 5, "respecs": 0, "unlocked": OLD_K_ALL}))
	_write(OLD_O, JSON.stringify({"level": 16, "xp": 0, "points": 0, "unlocked": OLD_O_ALL}))
	var trees := _made()
	ok("somebody who had it all still has it all", (OLD_K_ALL + OLD_O_ALL).all(trees.has_perk), trees.unlocked.size())
	ok("and is at least as strong as before", trees.get_modifier("reload_speed_mult") >= 1.18 * 1.10 * 1.08 * 1.20 - 0.001 and trees.get_modifier("recoil_mult") <= 0.82 * 0.88 * 0.80 + 0.001 and is_equal_approx(trees.get_modifier("rig_payout_mult"), 1.20 * 1.15) and is_equal_approx(trees.get_modifier("wall_hp_mult"), 1.25) and trees.get_modifier("pack_slots_bonus") >= 13.0 and is_equal_approx(trees.get_modifier("fort_hp_mult"), 1.25) and is_equal_approx(trees.get_modifier("power_output_mult"), 1.20))
	ok("the nine that have no place any more are kept", trees.kept().size() == 9, trees.kept())
	trees.free()
	# The tree with points as it was saved until skills were learned by doing.
	for path: String in SkillTrees.PATHS_BEFORE:
		_wipe()
		var had: Array = SkillTrees.PATHS_BEFORE[path]
		_write(SAVE, JSON.stringify({"level": 31, "xp": 5, "points": 3, "respecs": 1, "path": path, "unlocked": had}))
		trees = _made()
		ok("a whole %s keeps every skill and its place at a base" % path, had.all(trees.has_perk) and trees.rank(path) == 3 and trees.path() == path, [trees.rank(path), trees.unlocked.size()])
		ok("and has learned nothing new that takes a lesson", trees.unlocked.all(func(id: String) -> bool: return id in had or not SkillTrees.LESSONS.has(id)))
		var all := trees.unlocked.size()
		trees.save()
		trees.free()
		trees = _made()
		ok("all of it is there the next day", trees.unlocked.size() == all and trees.rank(path) == 3, trees.unlocked.size())
		ok("and the levels still carry what they did", trees.hauls() == maxi(30, all), trees.hauls())
		var kept: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		ok("with the old save inside the new one", kept["before"]["points"] == 3 and kept["before"]["level"] == 31)
		trees.free()
	for broken: String in ['{"v":2,"unlocked":"all","practice":[1],"lessons":7,"tries":{"one_breath":"x"},"turning":{"shooting":[1,2,3]},"floors":{"gunsmith":99}}', '{"v":2,"practice":{"shooting":1e99,"nowhere":5},"turning":{"shooting":["grit",5]}}']:
		_wipe()
		_write(SAVE, broken)
		trees = _made()
		ok("nonsense in the file does no harm", trees.practice.get("shooting", 0.0) <= SkillTrees.most("shooting") and trees.turning.is_empty() and trees.rank("gunsmith") <= 3, trees.practice)
		trees.free()
	_wipe()


func _check_live() -> void:
	_write(OLD_K, JSON.stringify(K))
	_write(OLD_O, JSON.stringify(O))
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(30)
	var live: SkillTrees = p.skill_trees
	ok("the open world brings the old trees over", (K["unlocked"] + O["unlocked"]).all(live.has_perk), live.unlocked)
	ok("Trail Pack still adds to the backpack", p.logistics.pack.capacity == 30, p.logistics.pack.capacity)
	p.player.equip_weapon("m4")
	var plain: float = float(Weapons.spec("m4")["reload"]) * WeaponBuild.reload_scale("m4") * p.player.loot_reload_scale()
	ok("both reload perks still shorten the M4's reload", is_equal_approx(p.player.reload_time(), plain / (1.18 * 1.20)), [p.player.reload_time(), plain])
	live.practice["mechanic"] = 250.0
	live._grow("mechanic")
	ok("Good bones is picked", live.pick("cheap_frames"))
	ok("and lowers what a generator costs", p.player_bases.priced_hardware("generator", 1) == ceili(Catalog.cost_hardware("generator", 1) * 0.85), [p.player_bases.priced_hardware("generator", 1), Catalog.cost_hardware("generator", 1)])
	var pack: RefCounted = p.logistics.pack
	pack.slots.clear()
	pack.add("barricade", 500)
	var full: int = pack.used()
	live.wipe()
	await ticks(30)
	ok("without Trail pack the backpack is twenty-four again, and nothing fell out of it", pack.capacity == 24 and full == 30 and pack.used() == full, [pack.capacity, full, pack.used()])
	p.queue_free()
	await ticks(3)
