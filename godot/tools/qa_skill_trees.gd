extends Node
## XP, the three branches of the skill tree, real modifiers, save/load, and Cash respec.
## godot --headless --path godot res://tools/qa_skill_trees.tscn -- --no-signin

const Trees := preload("res://scripts/progression/skill_trees.gd")
const SkillUi := preload("res://scripts/progression/skill_panel.gd")
const Wallet := preload("res://scripts/world_gen/wallet.gd")
const Barricade := preload("res://scripts/world_gen/placeable_barricade.gd")
const SAVE := "user://qa_skill_trees.json"

const GUNPLAY: Array[String] = ["quick_reload", "steady_ads", "snap_shot", "iron_grip", "deadeye"]
const HUNTER: Array[String] = ["trail_pack", "keen_harvest", "quiet_camp", "field_dress", "apex_hunter"]
const COMPOUND: Array[String] = ["cheap_frames", "hot_rig", "thick_plate", "nest_optics", "compound_grid"]
const SURVIVOR: Array[String] = ["iron_lungs", "scavenger", "quiet_step", "field_medic", "grit"]
const ENGINEER: Array[String] = ["power_savant", "master_smith", "grease_monkey", "fortifier", "salvage_eye"]
const VANGUARD: Array[String] = ["quick_hands", "steady_aim", "heavy_hitter", "parkour_flow", "demolitionist"]

const RELOAD := 1.18 * 1.10 * 1.08 * 1.20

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
	ok("three branches, thirty perks, each with an effect", Trees.TREES.size() == 3 and perks.size() == 30 and Trees.PERK_MODS.keys().all(func(id: String) -> bool: return perks.has(id)) and Trees.PERK_MODS.size() == 30, perks.size())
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
	ok("later Survivor perks stay locked", not trees.can_unlock("scavenger") and not trees.unlock("scavenger"))
	ok("Iron Lungs unlocks first", trees.unlock("iron_lungs") and trees.has_perk("iron_lungs"))
	ok("Scavenger opens after Iron Lungs", trees.unlock("scavenger"))
	for id in SURVIVOR:
		if not trees.has_perk(id):
			ok("unlock %s" % id, trees.unlock(id), trees.points)
	for id in ENGINEER:
		ok("unlock %s" % id, trees.unlock(id), trees.points)
	for id in VANGUARD:
		ok("unlock %s" % id, trees.unlock(id), trees.points)
	for id: String in GUNPLAY + HUNTER + COMPOUND:
		ok("unlock %s" % id, trees.unlock(id), trees.points)
	ok("all thirty perks are owned", trees.unlocked.size() == 30, trees.unlocked.size())
	ok("spent points are gone", trees.points == 0, trees.points)


func _check_modifiers() -> void:
	ok("Iron Lungs raises sprint stamina", is_equal_approx(trees.get_modifier("sprint_stamina_mult"), 1.20) and is_equal_approx(trees.get_modifier("sprint_regen_mult"), 1.20))
	ok("Scavenger raises loot", is_equal_approx(trees.get_modifier("loot_scrap_mult"), 1.25) and is_equal_approx(trees.get_modifier("loot_cash_mult"), 1.25))
	ok("Quiet Step cuts footsteps", is_equal_approx(trees.get_modifier("footstep_noise_mult"), 0.75))
	ok("Field Medic raises healing", is_equal_approx(trees.get_modifier("heal_mult"), 1.30))
	ok("Grit adds Max HP and eases falls", is_equal_approx(trees.get_modifier("max_hp_bonus"), 20.0) and is_equal_approx(trees.get_modifier("fall_slow_mult"), 0.70))
	ok("Power Savant raises output", is_equal_approx(trees.get_modifier("power_output_mult"), 1.20))
	ok("Master Smith cuts craft cost", is_equal_approx(trees.get_modifier("craft_cost_mult"), 0.80) and Trees.scaled_cost(120) == 96, Trees.scaled_cost(120))
	ok("Grease Monkey helps vehicles", is_equal_approx(trees.get_modifier("fuel_economy_mult"), 1.25) and is_equal_approx(trees.get_modifier("repair_mult"), 1.25))
	ok("Fortifier raises structure HP", is_equal_approx(trees.get_modifier("fort_hp_mult"), 1.25))
	ok("Salvage Eye is on", trees.get_modifier("salvage_eye") >= 0.5)
	ok("every reload perk counts, as it did in two trees", is_equal_approx(trees.get_modifier("reload_speed_mult"), RELOAD))
	ok("and every recoil and aim perk", is_equal_approx(trees.get_modifier("recoil_mult"), 0.80 * 0.82 * 0.88) and is_equal_approx(trees.get_modifier("ads_sway_mult"), 0.80 * 0.82 * 0.92 * 0.90))
	ok("backpack slots, hunting, bases and turrets", is_equal_approx(trees.get_modifier("pack_slots_bonus"), 5.0) and is_equal_approx(trees.get_modifier("hunt_yield_mult"), 1.25 * 1.10 * 1.20 * 1.15) and Trees.station_cost(200) == 153 and is_equal_approx(trees.get_modifier("rig_payout_mult"), 1.20 * 1.15) and is_equal_approx(trees.get_modifier("wall_hp_mult"), 1.25) and is_equal_approx(trees.get_modifier("turret_range_mult"), 1.20), Trees.station_cost(200))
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

	var wall: Node3D = Barricade.new()
	add_child(wall)
	wall.setup("wood", 1, 0)
	ok("Fortifier raises a wood barricade to 312.5 HP", is_equal_approx(wall.max_hp, 312.5), wall.max_hp)

	shop.scrap = 0
	shop.cash = 0
	shop.note_loot()
	ok("Scavenger pays 8 Scrap and $23 from a search", shop.scrap == 8 and shop.cash == 23, [shop.scrap, shop.cash])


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
	ok("reload restores respec count", trees.respecs == kept_respecs, trees.respecs)
	ok("reload restores what they do", is_equal_approx(trees.get_modifier("reload_speed_mult"), RELOAD))


func _check_respec() -> void:
	shop.cash = 100
	ok("a cheap purse cannot respec", not trees.respec(shop) and trees.unlocked.size() == 30 and shop.cash == 100)
	shop.cash = 250
	ok("Respec spends $250 and refunds every point", trees.respec(shop) and shop.cash == 0 and trees.unlocked.is_empty() and trees.points == 30, [shop.cash, trees.points, trees.unlocked.size()])
	ok("respec count is saved", trees.respecs >= 1, trees.respecs)
	ok("modifiers return to default after respec", is_equal_approx(trees.get_modifier("reload_speed_mult"), 1.0) and is_equal_approx(trees.get_modifier("max_hp_bonus"), 0.0))
	trees.apply_to_player(body)
	ok("Max HP returns to 100 after respec", is_equal_approx(body.max_health, 100.0), body.max_health)
	shop.scrap = 0
	shop.cash = 0
	shop.note_loot()
	ok("loot pays the base 6 Scrap and $18 after respec", shop.scrap == 6 and shop.cash == 18, [shop.scrap, shop.cash])


func _check_panel() -> void:
	var panel: SkillUi = SkillUi.new()
	panel.setup(self, trees, body)
	add_child(panel)
	ok("the skills panel starts closed", not panel.ui_open())
	panel.show_skills()
	ok("the skills panel opens", panel.ui_open())
	ok("with a button for every perk", panel._perk_buttons.size() == 30)
	panel.close()
	ok("the skills panel closes", not panel.ui_open())
