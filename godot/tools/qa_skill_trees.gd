extends Node
## The skill tree: how branches grow, forks, lessons, what each skill does, save and load, and its screen.
## godot --headless --path godot res://tools/qa_skill_trees.tscn -- --no-signin

const Trees := preload("res://scripts/progression/skill_trees.gd")
const SkillUi := preload("res://scripts/progression/skill_panel.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const Wallet := preload("res://scripts/world_gen/wallet.gd")
const SAVE := "user://qa_skill_trees.json"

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
	_check_growing()
	_check_forks()
	_check_lessons()
	_check_places()
	_everything()
	_check_modifiers()
	_check_save_load()
	_check_plain()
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
	ok("starts with nothing", trees.unlocked.is_empty() and trees.practice.is_empty() and trees.path() == "")
	var perks := {}
	for branch in Trees.Branches.branches():
		var steps: Array = branch["steps"]
		ok("%s has a fork, and one skill at the top" % branch["title"], steps.size() <= Trees.Branches.NEEDS.size() and steps.any(func(step: Array) -> bool: return step.size() == 2) and steps[-1].size() == 1 and Trees.LESSONS.has(steps[-1][0]))
		for step: Array in steps:
			for id: String in step:
				perks[id] = true
	ok("three paths, nine branches, each skill with words, a picture and an effect", Trees.PATHS.size() == 3 and Trees.Branches.branches().size() == 9 and perks.size() == Trees.PERKS.size() \
			and perks.keys().all(func(id: String) -> bool: return Trees.PERK_MODS.has(id) and Trees.PERKS.has(id) and ResourceLoader.exists(SkillUi.ICONS + Trees.PERKS[id]["icon"] + ".svg")), perks.size())
	ok("every skill there was before is still in the tree", Trees.PATHS_BEFORE.values().all(func(ids: Array) -> bool: return ids.all(func(id: String) -> bool: return perks.has(id))))
	ok("nine old perks still do what they did, and are in no path", Trees.KEPT.size() == 9 and Trees.KEPT.keys().all(func(id: String) -> bool: return Trees.PERK_MODS.has(id) and not perks.has(id)))
	ok("every effect has a default", Trees.PERK_MODS.values().all(func(mods: Dictionary) -> bool: return mods.keys().all(func(key: String) -> bool: return Trees.DEFAULTS.has(key))))
	ok("every branch has something that teaches it", Trees.Branches.branches().all(func(branch: Dictionary) -> bool: return Trees.DEEDS.values().any(func(deed: Array) -> bool: return deed[0] == branch["id"])))
	ok("every book is an item", Trees.LESSONS.values().all(func(one: Dictionary) -> bool: return not one.has("book") or Trunk.ITEMS.has(one["book"])))
	ok("default reload modifier is 1", is_equal_approx(trees.get_modifier("reload_speed_mult"), 1.0))
	ok("query API matches the static helper", is_equal_approx(Trees.modifier("reload_speed_mult"), trees.get_modifier("reload_speed_mult")))


func _check_growing() -> void:
	var heard: Array[String] = []
	var hear := func(id: String) -> void: heard.append(id)
	trees.learned_skill.connect(hear)
	trees.award("gun_kill", 9)
	ok("nine kills are not enough for the first skill", trees.unlocked.is_empty() and is_equal_approx(trees.share_of("shooting", 0), 0.9), trees.practice)
	trees.award("gun_kill")
	ok("the tenth teaches it, and nothing else grew", trees.unlocked == ["steady_ads"] and heard == ["steady_ads"] and trees.practice.keys() == ["shooting"], trees.practice)
	ok("an unknown deed teaches nothing", trees.award("nap") == 0.0)
	trees.learned_skill.disconnect(hear)


func _check_forks() -> void:
	var forks: Array[String] = []
	trees.fork_reached.connect(func(branch: String) -> void: forks.append(branch))
	trees.award("gun_kill", 250)
	ok("practice goes on, but the branch waits at the fork", trees.unlocked == ["steady_ads", "quick_reload"] and forks == ["shooting"] and trees.reached("shooting") == 5, [trees.unlocked, forks])
	ok("only the two sides can be picked", trees.can_pick("iron_grip") and trees.can_pick("quick_hands") and not trees.can_pick("steady_aim") and not trees.can_pick("lungs") and not trees.pick("grit"))
	ok("the one that is picked is known, and what comes after it", trees.pick("iron_grip") and trees.has_perk("iron_grip") and trees.has_perk("steady_aim") and not trees.has_perk("quick_hands") and not trees.can_pick("quick_hands"), trees.unlocked)
	ok("the top waits for its lesson", not trees.has_perk("one_breath"))
	ok("the other side can be learned in its place", trees.can_turn("quick_hands") and trees.pick("quick_hands") and trees.has_perk("iron_grip") and not trees.has_perk("quick_hands"))
	trees.award("gun_kill", 20)
	ok("which takes practice", trees.has_perk("iron_grip") and trees.turning.has("shooting"), trees.turning)
	trees.award("gun_kill", 20)
	ok("and then it is swapped", trees.has_perk("quick_hands") and not trees.has_perk("iron_grip") and trees.turning.is_empty(), trees.unlocked)


func _check_lessons() -> void:
	Trees.went_through("long_shot")
	ok("with the lesson the top is learned at once", trees.has_perk("one_breath"))
	Trees.went_through("nearly_dead")
	Trees.went_through("nearly_dead")
	ok("some take more than one go", "last_stand" not in trees.lessons and trees.tries["last_stand"] == 2)
	Trees.start_over("nearly_dead")
	Trees.went_through("nearly_dead")
	ok("and can start over", trees.tries["last_stand"] == 1)
	ok("a lesson can come before the practice", trees.read_book("book_cars") and trees.has_read("book_cars") and not trees.read_book("book_cars") and not trees.has_perk("limp_home"))
	var looks := 0
	while not trees.looks_for("book_locks") and looks < 500:
		looks += 1
	ok("a book turns up before long", looks < 200, looks)
	ok("one that was read does not", not range(500).any(func(_i: int) -> bool: return trees.looks_for("book_cars")))


var zone: Node3D


func _check_places() -> void:
	trees.wipe()
	zone = Node3D.new()
	add_child(zone)
	trees._world = self
	trees.award("hand_kill", 40, Vector3.ZERO)
	var here: float = trees.practice["brawling"]
	ok("one corner has only so much to teach", here > Trees.PLACE_TEACHES and here < Trees.PLACE_TEACHES * 1.3, here)
	trees.award("hand_kill", 10, Vector3(500, 0, 0))
	ok("somewhere else it goes on as before", is_equal_approx(trees.practice["brawling"] - here, 60.0), trees.practice["brawling"] - here)
	trees.award("loot", 2, Vector3.ZERO)
	ok("and so does anything else in that corner", is_equal_approx(trees.practice["searching"], 10.0))
	trees._world = null


# Every skill there is, both sides of each fork too.
func _everything() -> void:
	trees.wipe()
	for branch in Trees.Branches.branches():
		trees.practice[branch["id"]] = Trees.most(branch["id"])
		trees._grow(branch["id"])
	for id: String in Trees.PERKS:
		trees.teach(id)
		trees.pick(id)
	ok("with all practice, every lesson and every choice a branch is done", Trees.Branches.branches().all(func(branch: Dictionary) -> bool: return branch["steps"].all(func(step: Array) -> bool: return step.filter(trees.has_perk).size() == 1)), trees.unlocked.size())
	trees.turning.clear()
	ok("a whole path is the third rank, and the player says which one they bring", trees.rank("scavenger") == 3 and trees.choose("scavenger") and trees.path() == "scavenger" and not trees.choose("nothing"), trees.path())
	trees._learn(Trees.PERKS.keys())
	trees._rebuild_mods()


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
	ok("four infected close by are a crowd", body._close_infected() == 4)
	crowd[0].global_position += Vector3(40, 0, 0)
	body._crowd_until = 0
	ok("and then there are three", body._close_infected() == 3)
	for one in crowd:
		one.free()
	Trees.even_fight = true
	ok("none of it counts in a match", Trees.modifier("kill_stamina_bonus") == 0.0 and Trees.modifier("crowd_damage_mult") == 1.0 and Trees.most_reserve("m4") == most)
	Trees.even_fight = false

	var change: Array = shop.loose_change()
	ok("Scavenger finds 8 Scrap and 23 worth of goods in a search", change == [["swap", 23], ["scrap", 8]], change)


func _check_save_load() -> void:
	trees.practice["shooting"] = 612.0
	trees.tries["last_stand"] = 2
	trees.lessons.erase("last_stand")
	ok("save writes the QA file", trees.save() and FileAccess.file_exists(SAVE))
	var lessons := trees.lessons.duplicate()
	trees._blank()
	trees.reload()
	ok("reload restores the practice", is_equal_approx(trees.practice["shooting"], 612.0) and is_equal_approx(trees.practice["survival"], Trees.most("survival")), trees.practice)
	ok("every skill, lesson and try", trees.unlocked.size() == Trees.PERKS.size() and lessons.all(func(id: String) -> bool: return id in trees.lessons) and trees.tries["last_stand"] == 2, trees.unlocked.size())
	ok("the path they chose", trees.path() == "scavenger", trees.path())
	ok("and what they do", is_equal_approx(trees.get_modifier("reload_speed_mult"), RELOAD))


func _check_plain() -> void:
	trees.wipe()
	ok("without skills every number is the plain one", Trees.DEFAULTS.keys().all(func(key: String) -> bool: return is_equal_approx(trees.get_modifier(key), Trees.DEFAULTS[key])))
	trees.apply_to_player(body)
	ok("Max HP is 100 again", is_equal_approx(body.max_health, 100.0), body.max_health)
	var change: Array = shop.loose_change()
	ok("a search finds the base 6 Scrap and 18 worth of goods", change == [["swap", 18], ["scrap", 6]], change)


func _check_panel() -> void:
	var panel: SkillUi = SkillUi.new()
	panel.setup(self, trees, body)
	add_child(panel)
	ok("the skills panel starts closed", not panel.ui_open())
	panel.show_skills()
	ok("the skills panel opens, with a place for every skill and path", panel.ui_open() and panel._spots.size() == Trees.PERKS.size() + 3, panel._spots.size())
	var boxes: Array = panel._spots.values().map(func(spot: Button) -> Rect2: return Rect2(spot.position, spot.size))
	ok("none of them on top of another, all on the screen", range(boxes.size()).all(func(i: int) -> bool: return Rect2(Vector2.ZERO, SkillUi.STAGE).encloses(boxes[i]) and range(i).all(func(k: int) -> bool: return not boxes[i].intersects(boxes[k]))))
	trees.practice["running"] = 300.0
	trees._grow("running")
	ok("each says how it stands", panel.state("iron_lungs") == "known" and panel.state("second_wind") == "pick" and panel.state("sure_feet") == "far" and panel.state("steady_ads") == "next" and panel.state("grit") == "far")
	panel._press("second_wind")
	ok("a press picks a side", trees.has_perk("second_wind") and panel.state("long_legs") == "other" and panel.state("strong_back") == "next" and panel.state("sure_feet") == "far")
	panel._press("sure_feet")
	panel._press("steady_ads")
	ok("and does nothing where there is nothing to pick", not trees.has_perk("sure_feet") and not trees.has_perk("steady_ads"))
	ok("every one of them has words", panel._spots.keys().all(func(id: String) -> bool:
		var words: Dictionary = panel._path_words(id.trim_prefix("@")) if id.begins_with("@") else panel._skill_words(id)
		return ["title", "small", "tip", "head", "how"].all(func(key: String) -> bool: return String(words.get(key, "")) != "")))
	trees.unlocked.append("snap_shot")
	ok("an old perk is named", "Snap Shot" in panel._path_words("gunsmith")["tip"])
	panel.close()
	ok("the skills panel closes", not panel.ui_open())
