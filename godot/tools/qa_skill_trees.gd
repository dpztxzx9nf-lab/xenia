extends Node
## XP, the three paths of the skill tree, real modifiers, save/load, and Cash respec.
## godot --headless --path godot res://tools/qa_skill_trees.tscn -- --no-signin

const Trees := preload("res://scripts/progression/skill_trees.gd")
const SkillUi := preload("res://scripts/progression/skill_panel.gd")
const Wallet := preload("res://scripts/world_gen/wallet.gd")
const SAVE := "user://qa_skill_trees.json"

const BODY: Array[String] = ["iron_lungs", "grit", "parkour_flow", "field_medic", "second_wind"]
const OTHERS: Array[Array] = [
	["steady_ads", "bench_hand", "iron_grip", "fine_tuning", "steady_aim"], ["field_repair", "master_smith", "grease_monkey", "nest_optics", "cheap_frames"],
	["salvage_eye", "deep_search", "scavenger", "lock_picks", "deep_pockets"], ["tracker", "trail_pack", "keen_harvest", "quiet_step", "apex_hunter"],
	["quick_reload", "heavy_hitter", "crowd_fighter", "quick_hands", "demolitionist"],
]
const Tuning := preload("res://scripts/progression/gun_tuning.gd")
const Mods := preload("res://scripts/weapon_mods/weapon_mod_system.gd")

var PART: String = Mods.Registry.ORDER[0]

const RELOAD := 1.18 * 1.20

var fails := 0
var trees: Trees
var shop: Wallet
var body: CharacterBody3D


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func _ready() -> void:
	_wipe()
	Trees.save_override = SAVE
	trees = Trees.new()
	add_child(trees)
	trees.wipe()
	shop = Wallet.new()
	shop.boot_rules()
	add_child(shop)
	body = load("res://scenes/player.tscn").instantiate()
	add_child(body)
	await get_tree().process_frame
	_check_start()
	_check_xp_and_level()
	_check_unlocks()
	_check_modifiers()
	_check_save_load()
	_check_respec()
	_check_panel()
	trees.free()
	_wipe()
	Trees.save_override = ""
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _wipe() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


func _check_start() -> void:
	ok("starts at level 1 with no points", trees.level == 1 and trees.xp == 0 and trees.points == 0 and trees.unlocked.is_empty())
	var perks := {}
	for tree: Dictionary in Trees.TREES:
		for lane: Dictionary in tree["lanes"]:
			ok("%s has five perks" % lane["title"], lane["perks"].size() == 5)
			for perk: Dictionary in lane["perks"]:
				perks[perk["id"]] = true
	ok("three paths, thirty perks, each with an effect", Trees.TREES.map(func(tree: Dictionary) -> String: return tree["id"]) == ["gunsmith", "scavenger", "fighter"] and perks.size() == 30 and perks.keys().all(func(id: String) -> bool: return Trees.PERK_MODS.has(id)), perks.size())
	ok("nine old perks still do what they did, and are in no path", Trees.KEPT.size() == 9 and Trees.KEPT.keys().all(func(id: String) -> bool: return Trees.PERK_MODS.has(id) and not perks.has(id)))
	ok("every effect has a default", Trees.PERK_MODS.values().all(func(mods: Dictionary) -> bool: return mods.keys().all(func(key: String) -> bool: return Trees.DEFAULTS.has(key))))
	ok("default reload modifier is 1", is_equal_approx(trees.get_modifier("reload_speed_mult"), 1.0))
	ok("query API matches the static helper", is_equal_approx(Trees.modifier("reload_speed_mult"), trees.get_modifier("reload_speed_mult")))


func _check_xp_and_level() -> void:
	ok("a zombie kill pays XP", trees.award("kill") == 0 and trees.xp == 15, trees.xp)
	ok("a search pays XP", trees.award("loot") == 0 and trees.xp == 25, trees.xp)
	ok("crafting pays XP", trees.award("craft") == 0 and trees.xp == 43, trees.xp)
	ok("a POI raid pays XP and levels up", trees.award("raid") == 1 and trees.level == 2 and trees.points == 1 and trees.xp == 41, [trees.level, trees.points, trees.xp])
	var before := trees.level
	var gained := trees.award("vault") + trees.award("siege")
	ok("a vault breach and a night siege can level again", gained >= 1 and trees.level > before and trees.points >= 2, [trees.level, trees.points, trees.xp, gained])
	while trees.points < 30:
		trees.award_xp(trees.xp_to_next(), "qa")
	ok("thirty skill points are ready for every perk", trees.points == 30, trees.points)


func _check_unlocks() -> void:
	ok("later Body perks stay locked", not trees.can_unlock("grit") and not trees.unlock("grit"))
	ok("an old perk cannot be learned any more", not trees.can_unlock("snap_shot") and not trees.unlock("snap_shot"))
	ok("Iron Lungs unlocks first", trees.unlock("iron_lungs") and trees.has_perk("iron_lungs"))
	ok("Grit opens after Iron Lungs", trees.unlock("grit"))
	ok("two perks are the first rank of a path", trees.learned("fighter") == 2 and trees.rank("fighter") == 1 and trees.path() == "fighter", [trees.learned("fighter"), trees.rank("fighter"), trees.path()])
	for id in BODY:
		if not trees.has_perk(id):
			ok("unlock %s" % id, trees.unlock(id), trees.points)
	ok("five are the second", trees.rank("fighter") == 2)
	for lane in OTHERS:
		for id: String in lane:
			ok("unlock %s" % id, trees.unlock(id), trees.points)
	ok("a whole path is the third, and the player says which one they bring", trees.rank("scavenger") == 3 and trees.choose("scavenger") and trees.path() == "scavenger" and not trees.choose("nothing"), trees.path())
	ok("all thirty perks are owned", trees.unlocked.size() == 30, trees.unlocked.size())
	ok("spent points are gone", trees.points == 0, trees.points)


func _check_modifiers() -> void:
	ok("Iron Lungs raises sprint stamina", is_equal_approx(trees.get_modifier("sprint_stamina_mult"), 1.20) and is_equal_approx(trees.get_modifier("sprint_regen_mult"), 1.20))
	ok("Scavenger raises loot", is_equal_approx(trees.get_modifier("loot_scrap_mult"), 1.25) and is_equal_approx(trees.get_modifier("loot_goods_mult"), 1.25))
	ok("Quiet Step cuts footsteps", is_equal_approx(trees.get_modifier("footstep_noise_mult"), 0.75))
	ok("Field Medic raises healing", is_equal_approx(trees.get_modifier("heal_mult"), 1.30))
	ok("Grit adds Max HP and eases falls", is_equal_approx(trees.get_modifier("max_hp_bonus"), 20.0) and is_equal_approx(trees.get_modifier("fall_slow_mult"), 0.70))
	ok("Master Smith cuts craft cost", is_equal_approx(trees.get_modifier("craft_cost_mult"), 0.80) and Trees.scaled_cost(120) == 96, Trees.scaled_cost(120))
	ok("Grease Monkey helps vehicles", is_equal_approx(trees.get_modifier("fuel_economy_mult"), 1.25) and is_equal_approx(trees.get_modifier("repair_mult"), 1.25))
	ok("Bench Hand makes attachments cheaper", Trees.part_cost(100) == 75 and Mods.craft_price(PART) == (Mods.Registry.SPECS[PART]["craft"] as Array).map(func(cost: int) -> int: return ceili(cost * 0.75)), Mods.craft_price(PART))
	ok("Fine Tuning goes one step past the bay, for less", Tuning.best(1) == Tuning.MOST[1] + 1 and Tuning.best(0) == Tuning.MOST[0] and Tuning.best(3) == Tuning.PRICES.size() - 1 and Tuning.price(2) == Vector2i(24, 36) and Tuning.bay_for(3) == 1, [Tuning.best(1), Tuning.price(2)])
	ok("Salvage Eye is on", trees.get_modifier("salvage_eye") >= 0.5)
	ok("both reload perks count", is_equal_approx(trees.get_modifier("reload_speed_mult"), RELOAD))
	ok("and every recoil and aim perk", is_equal_approx(trees.get_modifier("recoil_mult"), 0.80 * 0.82 * 0.88) and is_equal_approx(trees.get_modifier("ads_sway_mult"), 0.80 * 0.82))
	ok("backpack slots, hunting, bases and turrets", is_equal_approx(trees.get_modifier("pack_slots_bonus"), 12.0) and is_equal_approx(trees.get_modifier("hunt_yield_mult"), 1.25 * 1.15) and Trees.station_cost(200) == 170 and is_equal_approx(trees.get_modifier("turret_range_mult"), 1.20), Trees.station_cost(200))
	ok("Heavy Hitter raises melee", is_equal_approx(trees.get_modifier("melee_damage_mult"), 1.25) and is_equal_approx(trees.get_modifier("melee_stagger_mult"), 1.25))
	ok("Parkour Flow speeds recovery", is_equal_approx(trees.get_modifier("slide_recovery_mult"), 1.15) and is_equal_approx(trees.get_modifier("mantle_speed_mult"), 1.15))
	ok("Demolitionist raises blasts", is_equal_approx(trees.get_modifier("blast_radius_mult"), 1.20) and is_equal_approx(trees.get_modifier("blast_damage_mult"), 1.20))

	trees.apply_to_player(body)
	ok("Grit raises the player's Max HP", is_equal_approx(body.max_health, 120.0), body.max_health)
	body.health = 50.0
	var healed: float = body.heal(10.0)
	ok("Field Medic makes a 10-point heal land as 13", is_equal_approx(healed, 13.0), healed)
	body.equip_weapon("m4")
	var reload: float = body.reload_time()
	var base_reload: float = float(Weapons.spec("m4")["reload"]) * body.reload_scale * WeaponBuild.reload_scale("m4") * body.loot_reload_scale()
	ok("the reload perks shorten the M4 reload", reload < base_reload - 0.01 and is_equal_approx(reload, base_reload / RELOAD), [reload, base_reload])
	ok("Iron Lungs raises melee stamina", is_equal_approx(body.brawl.max_stamina(), 120.0), body.brawl.max_stamina())

	WorldStimuli.reset()
	WorldStimuli.rain = 0.0
	WorldStimuli.footstep(Vector3.ZERO, false, false, body)
	var radius := 0.0
	for noise in WorldStimuli._sounds:
		if noise.kind == WorldStimuli.Kind.FOOTSTEP:
			radius = noise.radius
	ok("Quiet Step shrinks a walk footstep to 9 m", is_equal_approx(radius, 9.0), radius)

	var most: int = int(Weapons.spec("m4")["reserve"]) * 2
	body.add_rounds("m4", 5000)
	ok("Deep Pockets carries 30%% more than %d rounds" % most, int(body._ammo["m4"]["reserve"]) == int(most * 1.3), body._ammo["m4"]["reserve"])
	body.brawl.stamina = 20.0
	body.catch_breath(Trees.modifier("kill_stamina_bonus"))
	ok("Second Wind gives back stamina for a kill", is_equal_approx(body.brawl.stamina, 34.0), body.brawl.stamina)
	var crowd: Array[Node3D] = []
	for i in 4:
		var one := Node3D.new()
		one.add_to_group("zombies")
		add_child(one)
		one.global_position = body.global_position + Vector3(2.0 + i, 0, 0)
		crowd.append(one)
	ok("four infected close by are a crowd", body._in_a_crowd())
	crowd[0].global_position += Vector3(40, 0, 0)
	body._crowd_until = 0
	ok("three are not", not body._in_a_crowd())
	for one in crowd:
		one.free()
	Trees.even_fight = true
	ok("none of it counts in a match", Trees.modifier("kill_stamina_bonus") == 0.0 and Trees.modifier("crowd_damage_mult") == 1.0 and Trees.most_reserve("m4") == most)
	Trees.even_fight = false

	var change: Array = shop.loose_change()
	ok("Scavenger finds 8 Scrap and 23 worth of goods in a search", change == [["swap", 23], ["scrap", 8]], change)


func _check_save_load() -> void:
	ok("save writes the QA file", trees.save() and FileAccess.file_exists(SAVE))
	var kept_level := trees.level
	var kept_xp := trees.xp
	var kept_respecs := trees.respecs
	trees.level = 1
	trees.xp = 0
	trees.points = 0
	trees.unlocked.clear()
	trees.reload()
	ok("reload restores level and XP", trees.level == kept_level and trees.xp == kept_xp, [trees.level, trees.xp])
	ok("reload restores every unlocked perk", trees.unlocked.size() == 30 and trees.has_perk("demolitionist") and trees.has_perk("grit"))
	ok("reload restores the path they chose", trees.path() == "scavenger", trees.path())
	ok("reload restores respec count", trees.respecs == kept_respecs, trees.respecs)
	ok("reload restores what they do", is_equal_approx(trees.get_modifier("reload_speed_mult"), RELOAD))


func _check_respec() -> void:
	shop.goods.clear()
	shop.add_goods("coffee", 11)
	ok("a cheap purse cannot respec", not trees.respec(shop) and trees.unlocked.size() == 30 and shop.goods["coffee"] == 11)
	shop.add_goods("coffee", 1)
	ok("Respec costs twelve tins of coffee and refunds every point", trees.respec(shop) and shop.goods.is_empty() and trees.unlocked.is_empty() and trees.points == 30, [shop.goods, trees.points, trees.unlocked.size()])
	ok("and no path is any good to a base", trees.path() == "" and trees.chosen == "")
	ok("respec count is saved", trees.respecs >= 1, trees.respecs)
	ok("modifiers return to default after respec", is_equal_approx(trees.get_modifier("reload_speed_mult"), 1.0) and is_equal_approx(trees.get_modifier("max_hp_bonus"), 0.0))
	trees.apply_to_player(body)
	ok("Max HP returns to 100 after respec", is_equal_approx(body.max_health, 100.0), body.max_health)
	var change: Array = shop.loose_change()
	ok("a search finds the base 6 Scrap and 18 worth of goods after respec", change == [["swap", 18], ["scrap", 6]], change)


func _check_panel() -> void:
	var panel: SkillUi = SkillUi.new()
	panel.setup(self, trees, body)
	add_child(panel)
	ok("the skills panel starts closed", not panel.ui_open())
	panel.show_skills()
	ok("the skills panel opens", panel.ui_open())
	ok("with a button for every perk", panel._perk_buttons.size() == 30)
	ok("nothing is kept from an old tree here", not panel._kept.visible)
	trees.unlocked.append("snap_shot")
	trees.changed.emit()
	ok("an old perk is named", panel._kept.visible and "Snap Shot" in panel._kept.text, panel._kept.text)
	panel.close()
	ok("the skills panel closes", not panel.ui_open())
