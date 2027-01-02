class_name SkillTrees
extends Node
## The open world's one skill tree: the Gunsmith, Scavenger and Fighter paths, with three branches
## in each, as skill_branches.gd draws them. Nothing in it is bought. A branch grows by doing what it
## is about, and each step that it reaches teaches a skill. Where it forks the player picks one of
## two, and the last skill also needs a lesson out of the world. A player's strongest path, or the one
## they choose, is what they bring to the base they live at: see player_bases/base_talents.gd.
##
## Whoever sees the player do something says so with `SkillTrees.practise("lock")`. Gameplay systems
## read what was learned with `SkillTrees.modifier("reload_speed_mult")`. Missing trees leave every key
## at its default, so practice and local modes stay unchanged.
##
## Players who had points and levels before this keep every skill they had learned, and what they had
## not spent yet has become practice: see _read_points(). Older still are two trees with a file
## each: see _read_old_saves(). Those files stay where they are.

signal changed
## A skill is known from now on.
signal learned_skill(id: String)
## A branch has come to a fork, and the player can pick.
signal fork_reached(branch: String)
## Something in the world has taught what the last step of a branch needs.
signal lesson_learned(id: String)
## Somebody who teaches has asked for work, or all of it is done. See teachers.gd.
signal homework_told(id: String)

const QuietSave := preload("res://scripts/quiet_save.gd")
const Branches := preload("res://scripts/progression/skill_branches.gd")
const Teachers := preload("res://scripts/progression/teachers.gd")

const LOCAL_ACCOUNT := "local"
const SAVE_WAIT := 1.2
const RANKS: Array[int] = [2, 5, 8]  # Skills in a path for what it brings to a base: I, II and III.
const PACK_BASE := 24  # As vehicle_logistics.gd has it.
const PATHS := Branches.PATHS
const PERKS := Branches.PERKS
const LESSONS := Branches.LESSONS

## What the player did: which branch it teaches, and how much.
const DEEDS := {
	"gun_kill": ["shooting", 3.0],
	"head_kill": ["shooting", 3.0],  # On top of the kill,
	"far_kill": ["shooting", 3.0],  # and so is this.
	"craft": ["bench", 30.0],
	"tune": ["bench", 25.0],
	"load": ["bench", 3.0],
	"blast_kill": ["bench", 2.0],
	"build": ["mechanic", 25.0],
	"mend": ["mechanic", 0.4],  # For each percent of a vehicle.
	"patch": ["mechanic", 8.0],
	"fort": ["mechanic", 5.0],
	"loot": ["searching", 5.0],
	"lock": ["searching", 12.0],
	"vault": ["searching", 25.0],
	"hunt": ["hunting", 14.0],
	"fish": ["hunting", 8.0],
	"legend": ["hunting", 50.0],
	"slip": ["stealth", 6.0],
	"quiet_kill": ["stealth", 10.0],
	"clean": ["bench", 8.0],
	"unjam": ["bench", 3.0],
	"haul": ["running", 3.0],
	"ground": ["running", 2.0],
	"climb": ["running", 2.0],
	"hand_kill": ["brawling", 6.0],
	"treat": ["survival", 15.0],
	"revive": ["survival", 30.0],
	"raid": ["survival", 25.0],
	"siege": ["survival", 70.0],
}
## The same place has only so much to teach: so much of each branch, and after that only a share of
## it until some time has passed. Nobody gets good at anything by repeating it in a corner.
const PLACE := 80.0  # Metres.
const PLACE_TEACHES := 120.0
const PLACE_FORGETS := 6.0  # Each minute.
const WORN_OUT := 0.15
const BOOK_LEAST := 0.02  # That a book is where one might be, the first time,
const BOOK_MORE := 0.003  # and how much likelier each time after.
const SWITCHING := 70.0  # Practice until a fork has been learned the other way.

## Which skills were in which path while they were bought with points.
const PATHS_BEFORE := {
	"gunsmith": ["steady_ads", "bench_hand", "iron_grip", "fine_tuning", "steady_aim", "field_repair", "master_smith", "grease_monkey", "nest_optics", "cheap_frames"],
	"scavenger": ["salvage_eye", "deep_search", "scavenger", "lock_picks", "deep_pockets", "tracker", "trail_pack", "keen_harvest", "quiet_step", "apex_hunter"],
	"fighter": ["iron_lungs", "grit", "parkour_flow", "field_medic", "second_wind", "quick_reload", "heavy_hitter", "crowd_fighter", "quick_hands", "demolitionist"],
}

## Perks that the three paths have no place for. Whoever had learned one keeps it and all it does.
## Nobody can learn them any more.
const KEPT: Dictionary[String, String] = {
	"snap_shot": "Snap Shot",
	"deadeye": "Deadeye",
	"quiet_camp": "Quiet Camp",
	"field_dress": "Field Dress",
	"hot_rig": "Hot Rig",
	"thick_plate": "Thick Plate",
	"compound_grid": "Compound Grid",
	"power_savant": "Power Savant",
	"fortifier": "Fortifier",
}

const PERK_MODS := {
	"quick_reload": {"reload_speed_mult": 1.18},
	"steady_ads": {"ads_sway_mult": 0.82, "recoil_mult": 0.82},
	"snap_shot": {"reload_speed_mult": 1.10, "ads_sway_mult": 0.92},
	"iron_grip": {"recoil_mult": 0.88},
	"deadeye": {"reload_speed_mult": 1.08, "ads_sway_mult": 0.90},
	"trail_pack": {"pack_slots_bonus": 6.0, "carry_bonus": 20.0},
	"keen_harvest": {"hunt_yield_mult": 1.25},
	"quiet_camp": {"pack_slots_bonus": 1.0, "hunt_yield_mult": 1.10},
	"field_dress": {"hunt_yield_mult": 1.20},
	"apex_hunter": {"pack_slots_bonus": 6.0, "carry_bonus": 30.0, "hunt_yield_mult": 1.15},
	"cheap_frames": {"base_cost_mult": 0.85},
	"hot_rig": {"rig_payout_mult": 1.20},
	"thick_plate": {"wall_hp_mult": 1.25},
	"nest_optics": {"turret_damage_mult": 1.20, "turret_range_mult": 1.20},
	"compound_grid": {"base_cost_mult": 0.90, "rig_payout_mult": 1.15},
	"iron_lungs": {"sprint_stamina_mult": 1.20, "sprint_regen_mult": 1.20},
	"scavenger": {"loot_scrap_mult": 1.25, "loot_goods_mult": 1.25},
	"quiet_step": {"footstep_noise_mult": 0.75},
	"field_medic": {"heal_mult": 1.30},
	"grit": {"max_hp_bonus": 20.0, "fall_slow_mult": 0.70},
	"power_savant": {"power_output_mult": 1.20},
	"master_smith": {"craft_cost_mult": 0.80},
	"grease_monkey": {"fuel_economy_mult": 1.25, "repair_mult": 1.25},
	"fortifier": {"fort_hp_mult": 1.25},
	"salvage_eye": {"salvage_eye": 1.0},
	"quick_hands": {"reload_speed_mult": 1.20},
	"steady_aim": {"recoil_mult": 0.80, "ads_sway_mult": 0.80},
	"heavy_hitter": {"melee_damage_mult": 1.25, "melee_stagger_mult": 1.25},
	"parkour_flow": {"slide_recovery_mult": 1.15, "mantle_speed_mult": 1.15},
	"demolitionist": {"blast_radius_mult": 1.20, "blast_damage_mult": 1.20},
	"bench_hand": {"part_cost_mult": 0.75},
	"fine_tuning": {"tuning_bonus": 1.0, "tuning_cost_mult": 0.80},
	"field_repair": {"field_repair_bonus": 1.0},
	"deep_search": {"bundle_bonus": 0.34},
	"lock_picks": {"lock_picks_bonus": 1.0},
	"deep_pockets": {"reserve_mult": 1.30},
	"tracker": {"tracker_bonus": 1.0},
	"second_wind": {"kill_stamina_bonus": 14.0},
	"crowd_fighter": {"crowd_damage_mult": 1.15},
	"one_breath": {"one_breath_bonus": 1.0},
	"hand_loader": {"hand_load_bonus": 1.0},
	"limp_home": {"limp_home_bonus": 1.0},
	"light_eater": {"appetite_mult": 0.70},
	"cool_head": {"seen_mult": 0.85},
	"night_owl": {"seen_dark_mult": 0.70},
	"still_life": {"seen_still_mult": 0.60},
	"silent_kill": {"silent_kill_bonus": 1.0},
	"long_legs": {"tac_time_mult": 1.60},
	"sure_feet": {"landing_mult": 1.22},
	"steady_swing": {"swing_cost_mult": 0.70},
	"duelist": {"duel_damage_mult": 1.30},
	"hard_shove": {"shove_bonus": 1.0},
	"thick_skin": {"bite_mult": 0.50},
	"slow_bleed": {"bleed_mult": 0.50},
	"last_stand": {"last_stand_bonus": 1.0},
	"gun_care": {"gun_work_mult": 0.50, "dirt_mult": 0.67},
	"tinkerer": {"drone_time_mult": 1.50, "drone_mend_mult": 0.50, "hook_bonus": 6.0},
	"can_maker": {"can_maker_bonus": 1.0},
	"strong_back": {"carry_bonus": 25.0},
}

const DEFAULTS := {
	"sprint_stamina_mult": 1.0,
	"sprint_regen_mult": 1.0,
	"loot_scrap_mult": 1.0,
	"loot_goods_mult": 1.0,
	"footstep_noise_mult": 1.0,
	"heal_mult": 1.0,
	"max_hp_bonus": 0.0,
	"fall_slow_mult": 1.0,
	"power_output_mult": 1.0,
	"craft_cost_mult": 1.0,
	"fuel_economy_mult": 1.0,
	"repair_mult": 1.0,
	"fort_hp_mult": 1.0,
	"salvage_eye": 0.0,
	"reload_speed_mult": 1.0,
	"recoil_mult": 1.0,
	"ads_sway_mult": 1.0,
	"melee_damage_mult": 1.0,
	"melee_stagger_mult": 1.0,
	"slide_recovery_mult": 1.0,
	"mantle_speed_mult": 1.0,
	"blast_radius_mult": 1.0,
	"blast_damage_mult": 1.0,
	"pack_slots_bonus": 0.0,
	"carry_bonus": 0.0,
	"carry_mult": 1.0,
	"hunt_yield_mult": 1.0,
	"base_cost_mult": 1.0,
	"rig_payout_mult": 1.0,
	"wall_hp_mult": 1.0,
	"turret_damage_mult": 1.0,
	"turret_range_mult": 1.0,
	"part_cost_mult": 1.0,
	"tuning_bonus": 0.0,
	"tuning_cost_mult": 1.0,
	"field_repair_bonus": 0.0,
	"bundle_bonus": 0.0,
	"lock_picks_bonus": 0.0,
	"reserve_mult": 1.0,
	"tracker_bonus": 0.0,
	"kill_stamina_bonus": 0.0,
	"crowd_damage_mult": 1.0,
	"one_breath_bonus": 0.0,
	"hand_load_bonus": 0.0,
	"limp_home_bonus": 0.0,
	"appetite_mult": 1.0,
	"seen_mult": 1.0,
	"seen_dark_mult": 1.0,
	"seen_still_mult": 1.0,
	"silent_kill_bonus": 0.0,
	"tac_time_mult": 1.0,
	"landing_mult": 1.0,
	"swing_cost_mult": 1.0,
	"duel_damage_mult": 1.0,
	"shove_bonus": 0.0,
	"bite_mult": 1.0,
	"bleed_mult": 1.0,
	"last_stand_bonus": 0.0,
	"gun_work_mult": 1.0,
	"dirt_mult": 1.0,
	"drone_time_mult": 1.0,
	"drone_mend_mult": 1.0,
	"hook_bonus": 0.0,
	"can_maker_bonus": 0.0,
	"lock_feel": 0.0,  # 0 for a beginner and 1 for a master. See _rebuild_mods().
}

## What helps in a fight. None of it counts in a match between players.
const FIGHTING: Array[String] = [
	"sprint_stamina_mult", "sprint_regen_mult", "fall_slow_mult", "reload_speed_mult", "recoil_mult", "ads_sway_mult",
	"melee_damage_mult", "melee_stagger_mult", "slide_recovery_mult", "mantle_speed_mult",
	"kill_stamina_bonus", "crowd_damage_mult", "reserve_mult",
	"one_breath_bonus", "tac_time_mult", "swing_cost_mult", "duel_damage_mult", "shove_bonus",
]

static var current: SkillTrees
static var even_fight := false
## What a tool wall takes off parts and tuning here and now. The base sets it, see base_talents.gd.
static var bench_scale := 1.0
static var lab_scale := 1.0  # Set by the compound while an Attachment Lab stands.
## What is sewn from hides does, see fur_lining.gd: how loud a step is, and more room in the backpack.
static var soft_steps := 1.0
static var sewn_slots := 0
## What a workout at a training post does, and until when.
const WARM := {"sprint_stamina_mult": 1.20, "melee_damage_mult": 1.10}
static var _warm_until := 0
## Checks point this at their own file before the node is made.
static var save_override := ""
## And these at the files of the two old trees, if they want any.
static var old_saves_override: Array[String] = []

var account := LOCAL_ACCOUNT
var unlocked: Array[String] = []
var practice: Dictionary[String, float] = {}  # By branch.
var lessons: Array[String] = []  # The skills whose lesson has been learned.
var tries: Dictionary[String, int] = {}  # How far along a lesson is that takes more than one go.
var turning: Dictionary[String, Array] = {}  # Branch -> [the skill learned in place of the other, practice left].
var chosen := ""  # The path the player wants to bring to a base. "" is whichever is strongest.

var _qa_account := ""
var _save_left := -1.0
var _loading := false
## True while the file on disk could not be read and could not be moved aside.
var _unread := false
var _mods: Dictionary = {}
var _world: Node
var _player: Node
var homework: Dictionary[String, Array] = {}  # Skill -> [who asked for it, how much is done], see teachers.gd.
var teachers: Teachers
var practice_watch: Node  # Sees what nobody reports, see practice.gd.
var _floors: Dictionary[String, int] = {}  # The rank a path had before skills moved between them.
var _before := {}  # The points and levels from before, as they were. Only kept.
var _places: Dictionary[String, Vector2] = {}  # Branch and place -> what was learned there, and when in minutes.
var _hides := 0
var _meat := 0
var _hunt_seen := false


static func boot(world: Node, player: Node) -> SkillTrees:
	var made := SkillTrees.new()
	made._world = world
	made._player = player
	return made


func _ready() -> void:
	name = "SkillTrees"
	process_mode = Node.PROCESS_MODE_ALWAYS
	current = self
	if _player is CharacterBody3D:
		practice_watch = preload("res://scripts/progression/practice.gd").new(_world, _player)
		add_child(practice_watch)
		teachers = Teachers.new(self, _world, _player)
		add_child(teachers)
	if Account:
		Account.changed.connect(_on_account_changed)
	reload()


func _exit_tree() -> void:
	save()
	if current == self:
		current = null


func _process(delta: float) -> void:
	if _save_left < 0.0:
		return
	_save_left -= delta
	if _save_left <= 0.0:
		_save_left = -1.0
		save()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save()


func _on_account_changed() -> void:
	save()
	reload()


static func live() -> SkillTrees:
	return current


static func modifier(key: String, fallback := NAN) -> float:
	if even_fight and key in FIGHTING:
		return float(DEFAULTS[key])
	if current != null:
		return current.get_modifier(key) * (float(WARM[key]) if WARM.has(key) and workout_left() > 0.0 else 1.0)
	if not is_nan(fallback):
		return fallback
	return float(DEFAULTS.get(key, 1.0))


static func work_out(seconds: float) -> void:
	_warm_until = Time.get_ticks_msec() + int(seconds * 1000.0)


## Seconds that a workout still helps.
static func workout_left() -> float:
	return maxf(0.0, (_warm_until - Time.get_ticks_msec()) / 1000.0)


## What crafting and fortifications cost.
static func scaled_cost(amount: int) -> int:
	return _cost(amount, "craft_cost_mult")


## What the stations of the player's own compound cost.
static func station_cost(amount: int) -> int:
	return _cost(amount, "base_cost_mult")


## What a weapon part or a step of tuning costs: the player's own hand, and the tool wall of the
## base they stand in.
static func part_cost(amount: int) -> int:
	return maxi(1, ceili(amount * modifier("part_cost_mult") * bench_scale * lab_scale)) if amount > 0 else 0


## The spare rounds that fit for a gun.
static func most_reserve(kind: String) -> int:
	return int(int(Weapons.spec(kind)["reserve"]) * 2 * modifier("reserve_mult"))


static func _cost(amount: int, key: String) -> int:
	if amount <= 0:
		return 0
	return maxi(1, int(ceil(float(amount) * modifier(key))))


static func scaled_loot(amount: int, hardware := false) -> int:
	if amount <= 0:
		return 0
	var key := "loot_goods_mult" if hardware else "loot_scrap_mult"
	return maxi(amount, int(round(float(amount) * modifier(key))))


func get_modifier(key: String) -> float:
	if _mods.has(key):
		return float(_mods[key])
	return float(DEFAULTS.get(key, 1.0))


func has_perk(id: String) -> bool:
	return unlocked.has(id)


static func perk_of(id: String) -> Dictionary:
	return PERKS.get(id, {})


## How many skills of a path are known.
func learned(path: String) -> int:
	var count := 0
	for tree: Dictionary in PATHS:
		if tree["id"] == path:
			for branch: Dictionary in tree["branches"]:
				for step: Array in branch["steps"]:
					count += step.filter(has_perk).size()
	return count


## 0 to 3: how much a path brings to a base.
func rank(path: String) -> int:
	var known := learned(path)
	return maxi(RANKS.filter(func(need: int) -> bool: return known >= need).size(), _floors.get(path, 0))


## The one path this player brings to a base, "" while no path has got that far.
func path() -> String:
	if chosen != "" and rank(chosen) > 0:
		return chosen
	var best := ""
	for tree: Dictionary in PATHS:
		if rank(tree["id"]) > 0 and (best == "" or learned(tree["id"]) > learned(best)):
			best = tree["id"]
	return best


func choose(path: String) -> bool:
	if rank(path) < 1 or chosen == path:
		return false
	chosen = path
	_touch()
	changed.emit()
	return true


## What was learned in the tree there was before, and is in none of the paths.
func kept() -> Array[String]:
	var names: Array[String] = []
	for id in unlocked:
		if KEPT.has(id):
			names.append(KEPT[id])
	return names


# Growing

## Somebody has done something that teaches. `at` is where, in the scene; without it, where the player
## is. Returns how much was learned.
static func practise(deed: String, times := 1.0, at := Vector3.INF) -> float:
	return current.award(deed, times, at) if current != null else 0.0


func award(deed: String, times := 1.0, at := Vector3.INF) -> float:
	if not DEEDS.has(deed) or times <= 0.0:
		return 0.0
	var branch: String = DEEDS[deed][0]
	var much := _fresh(branch, float(DEEDS[deed][1]) * times, at)
	practice[branch] = minf(practice.get(branch, 0.0) + much, most(branch))
	if turning.has(branch):
		turning[branch][1] = float(turning[branch][1]) - much
		if turning[branch][1] <= 0.0:
			_turn(branch)
	_grow(branch)
	_work(deed, times)
	_touch()
	changed.emit()
	return much


## Somebody asks for work before they teach this.
func take_homework(id: String, who: int) -> void:
	if homework.has(id) or id in lessons:
		return
	homework[id] = [who, 0.0]
	homework_told.emit(id)
	_touch()
	changed.emit()


# Work that somebody asked for counts whole, wherever it is done.
func _work(deed: String, times: float) -> void:
	for id: String in homework:
		var asked: Dictionary = Teachers.LESSONS[id]
		if asked["deed"] != deed or homework[id][1] >= asked["times"]:
			continue
		homework[id][1] = minf(float(homework[id][1]) + (times if asked.get("whole", false) else 1.0), asked["times"])
		if homework[id][1] >= asked["times"]:
			homework_told.emit(id)


# What is left of a lesson in this place.
func _fresh(branch: String, much: float, at: Vector3) -> float:
	var zone: Variant = _world.get("zone") if _world != null else null
	if not at.is_finite() and _player is Node3D and _player.is_inside_tree():
		at = _player.global_position
	if not at.is_finite() or not zone is Node3D:
		return much
	var here: Vector3 = (zone as Node3D).to_local(at)
	var key := "%s %d %d" % [branch, floori(here.x / PLACE), floori(here.z / PLACE)]
	var now := Time.get_ticks_msec() / 60000.0
	var was: Vector2 = _places.get(key, Vector2(0.0, now))
	var taught := maxf(0.0, was.x - (now - was.y) * PLACE_FORGETS)
	var whole := clampf(PLACE_TEACHES - taught, 0.0, much)
	_places[key] = Vector2(taught + whole, now)
	return whole + (much - whole) * WORN_OUT


## The practice that a whole branch takes.
static func most(branch: String) -> float:
	return float(Branches.NEEDS[(Branches.branch(branch)["steps"] as Array).size() - 1])


## How many steps of a branch there has been enough practice for.
func reached(branch: String) -> int:
	var have: float = practice.get(branch, 0.0)
	return mini(Branches.NEEDS.filter(func(need: int) -> bool: return have >= need).size(), (Branches.branch(branch)["steps"] as Array).size())


## From 0 to 1, how far along the way from the step before to this one.
func share_of(branch: String, step: int) -> float:
	var from := float(Branches.NEEDS[step - 1]) if step > 0 else 0.0
	return clampf((practice.get(branch, 0.0) - from) / (Branches.NEEDS[step] - from), 0.0, 1.0)


# Learn what the practice is enough for, from the first step on, as far as nothing is missing.
func _grow(branch: String, aloud := true) -> void:
	var steps: Array = Branches.branch(branch)["steps"]
	for i in reached(branch):
		var step: Array = steps[i]
		if step.any(has_perk):
			continue
		if step.size() > 1:
			if aloud and not has_meta("fork_" + branch):
				set_meta("fork_" + branch, true)
				fork_reached.emit(branch)
			return
		if LESSONS.has(step[0]) and step[0] not in lessons:
			return
		_learn_one(step[0], aloud)


func _learn_one(id: String, aloud := true) -> void:
	unlocked.append(id)
	_rebuild_mods()
	_apply_pack()
	_touch()
	if aloud:
		learned_skill.emit(id)
		changed.emit()


## Whether the branch stands at the fork that this skill is one side of.
func can_pick(id: String) -> bool:
	var at := Branches.place(id)
	if at.is_empty() or has_perk(id):
		return false
	var steps: Array = Branches.branch(at[0])["steps"]
	return (steps[at[1]] as Array).size() > 1 and not (steps[at[1]] as Array).any(has_perk) and reached(at[0]) > at[1] and (at[1] == 0 or (steps[at[1] - 1] as Array).any(has_perk))


## The other side of a fork that was taken already can still be learned, in place of the first.
func can_turn(id: String) -> bool:
	var at := Branches.place(id)
	if at.is_empty() or has_perk(id):
		return false
	var step: Array = Branches.branch(at[0])["steps"][at[1]]
	return step.size() > 1 and step.any(has_perk)


func pick(id: String) -> bool:
	if can_turn(id):
		var branch: String = Branches.place(id)[0]
		if turning.has(branch) and turning[branch][0] == id:
			turning.erase(branch)  # They have thought better of it.
		else:
			turning[branch] = [id, SWITCHING]
		_touch()
		changed.emit()
		return true
	if not can_pick(id):
		return false
	_learn_one(id)
	_grow(Branches.place(id)[0])
	save()
	return true


func _turn(branch: String) -> void:
	var id: String = turning[branch][0]
	turning.erase(branch)
	var at := Branches.place(id)
	for other: String in Branches.branch(branch)["steps"][at[1]]:
		unlocked.erase(other)
	_learn_one(id)


# Lessons

## The player has read a book. True if there was something new in it.
func read_book(item: String) -> bool:
	for id: String in LESSONS:
		if LESSONS[id].get("book", "") == item:
			return teach(id)
	return false


## One more place where a book might be. True if it is there.
func looks_for(item: String) -> bool:
	for id: String in LESSONS:
		if LESSONS[id].get("book", "") == item and id not in lessons:
			tries[id] = int(tries.get(id, 0)) + 1
			_touch()
			if randf() < BOOK_LEAST + BOOK_MORE * tries[id]:
				tries[id] = 0
				return true
	return false


func has_read(item: String) -> bool:
	return lessons.any(func(id: String) -> bool: return LESSONS[id].get("book", "") == item)


## The player has been through something, once more.
static func went_through(feat: String) -> void:
	if current == null:
		return
	for id: String in LESSONS:
		if LESSONS[id].get("feat", "") != feat or id in current.lessons:
			continue
		var need := int(LESSONS[id].get("times", 1))
		current.tries[id] = int(current.tries.get(id, 0)) + 1
		current._touch()
		if current.tries[id] >= need:
			current.teach(id)
		else:
			current.changed.emit()


## Back to the start with one that has to be done in a row.
static func start_over(feat: String) -> void:
	if current == null:
		return
	for id: String in LESSONS:
		if LESSONS[id].get("feat", "") == feat and id not in current.lessons and current.tries.erase(id):
			current.changed.emit()


func teach(id: String) -> bool:
	if not LESSONS.has(id) or id in lessons:
		return false
	lessons.append(id)
	tries.erase(id)
	homework.erase(id)
	lesson_learned.emit(id)
	_grow(Branches.place(id)[0])
	save()
	changed.emit()
	return true


## A few times a second, for what nobody reports: the hunt and the room in the backpack.
func tick_world() -> void:
	_tick_hunt()
	_apply_pack()


func _tick_hunt() -> void:
	if _world == null:
		return
	var wildlife: Variant = _world.get_node_or_null("Wildlife")
	if wildlife == null:
		return
	var hides := int(wildlife.get("hides")) if wildlife.get("hides") != null else 0
	var meat := int(wildlife.get("raw_meat")) if wildlife.get("raw_meat") != null else 0
	if not _hunt_seen:
		# What was saved from another day is not a new hunt.
		_hunt_seen = true
		_hides = hides
		_meat = meat
		return
	# Every kill has a hide. Meat alone may have come out of a fridge.
	var gained := maxi(0, hides - _hides)
	if gained > 0:
		gained += maxi(0, meat - _meat)
		award("hunt")
		var extra := get_modifier("hunt_yield_mult") - 1.0
		if extra > 0.0:
			var bonus_meat := int(floor(float(gained) * extra))
			if _world.get("survival"):
				bonus_meat = mini(bonus_meat, _world.survival.satchel.fits("raw_meat"))
			if bonus_meat > 0 and wildlife.get("raw_meat") != null:
				wildlife.raw_meat = int(wildlife.raw_meat) + bonus_meat
				meat += bonus_meat
			var trade: Variant = _world.get("trading")
			if trade != null and trade.has_method("pay_scrap"):
				var scrap_bonus := int(round(float(gained) * extra * 2.0))
				if scrap_bonus > 0:
					trade.pay_scrap(scrap_bonus, "Hunt yield")
	_hides = hides
	_meat = meat


func _apply_pack() -> void:
	var logistics: Variant = _world.get("logistics") if _world != null else null
	if logistics != null and logistics.get("pack") != null:
		logistics.pack.capacity = PACK_BASE + int(get_modifier("pack_slots_bonus")) + sewn_slots


func apply_to_player(body: Node) -> void:
	if body == null:
		return
	var bonus := get_modifier("max_hp_bonus")
	var base := 100.0
	if body.get("MAX_HEALTH") != null:
		base = float(body.MAX_HEALTH)
	var extra := 0.0
	var survival: Variant = body.get("survival")
	if survival != null and survival.has_method("stew_bonus"):
		extra = float(survival.stew_bonus())
	var want := base + bonus + extra
	var had_max := float(body.get("max_health")) if body.get("max_health") != null else base
	body.set("max_health", want)
	if body.get("health") != null:
		var hp := float(body.get("health"))
		if want > had_max:
			hp += want - had_max
		body.set("health", clampf(hp, 0.0, want))
	if body.get("brawl") != null and body.brawl != null and body.brawl.has_method("refresh_pool"):
		body.brawl.refresh_pool()


func account_key() -> String:
	if _qa_account != "":
		return _qa_account
	if Account and Account.signed_in:
		var named := _clean_account(Account.player_name)
		if named != "":
			return named
	return LOCAL_ACCOUNT


func save_path(who := "") -> String:
	if save_override != "":
		return save_override
	return "user://xenia_skill_tree_%s.json" % (who if who != "" else account_key())


func use_qa_account(who: String) -> void:
	_qa_account = _clean_account(who)
	reload()


func reload() -> void:
	_loading = true
	account = account_key()
	_blank()
	_unread = false
	var data := _read_file(save_path())
	if data.is_empty():
		_read_old_saves()
	else:
		_read(data)
	_rebuild_mods()
	_loading = false
	_apply_pack()
	changed.emit()


func save() -> bool:
	_save_left = -1.0
	if _unread:
		push_error("The skill save could not be read. It is kept as it was.")
		return false
	return QuietSave.put(save_path(account), JSON.stringify({
		"v": 2,
		"unlocked": unlocked,
		"practice": practice,
		"lessons": lessons,
		"tries": tries,
		"homework": homework,
		"turning": turning,
		"floors": _floors,
		"path": chosen,
		"before": _before,
	}))


func _read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		return parsed
	# Never write over something that could not be read.
	push_error("The skill save could not be read. It is kept as it was.")
	var kept := "%s.bad-%d" % [path, int(Time.get_unix_time_from_system())]
	var moved := DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(kept)) == OK
	if path == save_path() and not moved:
		_unread = true
	return {}


## The two trees from before they were one: the old K tree of this account, and the old O tree of this
## computer.
func _old_saves() -> Array[Dictionary]:
	var paths: Array[String] = ["user://xenia_skills_%s.json" % account, "user://xenia_run_skills.json"]
	if save_override != "":
		paths = old_saves_override
	var made: Array[Dictionary] = []
	for path in paths:
		var data := _read_file(path)
		if not data.is_empty():
			made.append(data)
	return made


## Every skill and every point of both trees comes along.
func _read_old_saves() -> void:
	var perks: Array = []
	var points := 0
	var levels := 1
	for data in _old_saves():
		levels += maxi(1, int(data.get("level", 1))) - 1
		points += maxi(0, int(data.get("points", 0)))
		if data.get("unlocked") is Array:
			perks.append_array(data["unlocked"])
	if not perks.is_empty() or points > 0:
		_read_points({"level": levels, "points": points, "unlocked": perks})


## A save from when skills were bought. All that was learned stays, and each branch is as far along as
## what is known of it. Every point that was not spent is practice for one more step, where the
## player had got furthest. It picks no side at a fork and is no lesson, so it stops there.
func _read_points(data: Dictionary) -> void:
	_before = data.duplicate(true)
	if data.get("unlocked") is Array:
		_learn(data["unlocked"])
	for path: String in PATHS_BEFORE:
		var known: int = (PATHS_BEFORE[path] as Array).filter(has_perk).size()
		_floors[path] = RANKS.filter(func(need: int) -> bool: return known >= need).size()
	var order := Branches.branches()
	var known_of := {}
	for branch in order:
		var steps: Array = branch["steps"]
		var known: int = steps.filter(func(step: Array) -> bool: return step.any(has_perk)).size()
		known_of[branch["id"]] = known
		practice[branch["id"]] = float(Branches.NEEDS[known - 1]) if known > 0 else 0.0
		_grow(branch["id"], false)
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return known_of[a["id"]] > known_of[b["id"]])
	var points := maxi(0, int(data.get("points", 0)))
	for branch in order:
		while points > 0 and reached(branch["id"]) < (branch["steps"] as Array).size() - 1:
			points -= 1
			practice[branch["id"]] = float(Branches.NEEDS[reached(branch["id"])])
			_grow(branch["id"], false)


## How many skills count for what the player can carry. Levels did before, and who had more of those
## than skills now keeps what they could carry.
func hauls() -> int:
	var was: Variant = _before.get("level")
	return maxi(unlocked.size(), int(was) - 1 if ClanPass.number(was) else 0)


func wipe() -> void:
	_blank()
	_rebuild_mods()
	var path := save_path()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	changed.emit()


func _blank() -> void:
	practice.clear()
	lessons.clear()
	tries.clear()
	homework.clear()
	if teachers:
		teachers.stop(false)
	turning.clear()
	_floors.clear()
	_before = {}
	chosen = ""
	unlocked.clear()
	for branch in Branches.branches():
		if has_meta("fork_" + branch["id"]):
			remove_meta("fork_" + branch["id"])


func _read(data: Dictionary) -> void:
	var told := str(data.get("path", ""))
	chosen = told if PATHS.any(func(tree: Dictionary) -> bool: return tree["id"] == told) else ""
	if int(data.get("v", 1)) < 2:
		_read_points(data)
		return
	if data.get("unlocked") is Array:
		_learn(data["unlocked"])
	var of := func(key: String) -> Dictionary: return data[key] if data.get(key) is Dictionary else {}
	_before = of.call("before")
	var floors: Dictionary = of.call("floors")
	for path: String in PATHS_BEFORE:
		if ClanPass.number(floors.get(path)):
			_floors[path] = clampi(int(floors[path]), 0, 3)
	var had: Dictionary = of.call("practice")
	var turns: Dictionary = of.call("turning")
	for branch in Branches.branches():
		var id: String = branch["id"]
		if ClanPass.number(had.get(id)):
			practice[id] = clampf(float(had[id]), 0.0, most(id))
		var turn: Variant = turns.get(id)
		if turn is Array and turn.size() == 2 and turn[0] is String and ClanPass.number(turn[1]) and can_turn(turn[0]) and Branches.place(turn[0])[0] == id:
			turning[id] = [turn[0], clampf(float(turn[1]), 0.0, SWITCHING)]
	var tried: Dictionary = of.call("tries")
	for id: String in LESSONS:
		if data.get("lessons") is Array and id in data["lessons"]:
			lessons.append(id)
		elif ClanPass.number(tried.get(id)):
			tries[id] = maxi(0, int(tried[id]))
	var asked: Dictionary = of.call("homework")
	for id: String in Teachers.LESSONS:
		var row: Variant = asked.get(id)
		if id not in lessons and row is Array and row.size() == 2 and ClanPass.number(row[0]) and ClanPass.number(row[1]) and Teachers.taught_by(int(row[0])) == id:
			homework[id] = [int(row[0]), clampf(float(row[1]), 0.0, Teachers.LESSONS[id]["times"])]
	for branch in Branches.branches():
		_grow(branch["id"], false)


func _learn(perks: Array) -> void:
	for item: Variant in perks:
		var id := String(item)
		if (KEPT.has(id) or not perk_of(id).is_empty()) and not unlocked.has(id):
			unlocked.append(id)


func _rebuild_mods() -> void:
	_mods = DEFAULTS.duplicate()
	for id in unlocked:
		var pack: Dictionary = PERK_MODS.get(id, {})
		for key: String in pack:
			var value := float(pack[key])
			if key.ends_with("_bonus") or key == "salvage_eye":
				_mods[key] = float(_mods.get(key, 0.0)) + value
			else:
				_mods[key] = float(_mods.get(key, 1.0)) * value
	# Every step of Searching steadies the hand on a lock.
	_mods["lock_feel"] = 1.0 if has_perk("lock_picks") else minf(0.2 * reached("searching"), 0.6)


func _touch() -> void:
	if _loading:
		return
	_save_left = SAVE_WAIT


func _clean_account(who: String) -> String:
	var cleaned := ""
	for ch in who.strip_edges().to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-":
			cleaned += ch
	return cleaned.substr(0, 32)
