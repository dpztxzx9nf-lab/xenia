class_name SkillTrees
extends Node
## The open world's one skill tree: XP, skill points, and the Combat, Survival & Hunting and
## Base Tech branches, with two lanes of five perks in each.
##
## Gameplay systems read modifiers through `SkillTrees.modifier("reload_speed_mult")` or
## `get_modifier`. Missing trees leave every key at its default, so practice and local
## modes stay unchanged.
##
## There were two trees once, each with its own level, points and file. The first start brings both
## over: see _read_old_saves(). The old files stay where they are.

signal changed
signal leveled_up(level: int, points: int)

const QuietSave := preload("res://scripts/quiet_save.gd")

const LOCAL_ACCOUNT := "local"
const SAVE_WAIT := 1.2
const RESPEC_CASH := 250
const BASE_LEVEL_XP := 52
const LEVEL_XP_STEP := 15
const PACK_BASE := 16  # As vehicle_logistics.gd has it.
const MOST_SCORE := 40  # More than this at once is a score the server gave back, not play.

## A kill used to pay both trees, and pays "kill" and "score" now. Everything else paid one.
## Together with the level costs that brings points as fast as the two trees did side by side.
const XP := {
	"kill": 15,
	"score": 14,
	"loot": 10,
	"vault": 40,
	"craft": 18,
	"raid": 50,
	"siege": 80,
	"hunt": 19,
	"build": 24,
	"payout": 5,
}

const TREES: Array[Dictionary] = [
	{
		"id": "combat",
		"title": "COMBAT",
		"blurb": "Reload, aim, hit, climb, and breach.",
		"lanes": [
			{"title": "GUNPLAY", "perks": [
				{"id": "quick_reload", "title": "Quick Reload", "tip": "+18% faster weapon reload."},
				{"id": "steady_ads", "title": "Steady ADS", "tip": "-18% aim sway and recoil."},
				{"id": "snap_shot", "title": "Snap Shot", "tip": "+10% faster reload, -8% aim sway."},
				{"id": "iron_grip", "title": "Iron Grip", "tip": "-12% recoil."},
				{"id": "deadeye", "title": "Deadeye", "tip": "+8% faster reload, -10% aim sway."},
			]},
			{"title": "VANGUARD", "perks": [
				{"id": "quick_hands", "title": "Quick Hands", "tip": "A further +20% faster reload."},
				{"id": "steady_aim", "title": "Steady Aim", "tip": "A further -20% recoil and aim sway."},
				{"id": "heavy_hitter", "title": "Heavy Hitter", "tip": "+25% melee damage and zombie stagger."},
				{"id": "parkour_flow", "title": "Parkour Flow", "tip": "+15% faster slide recovery and mantling."},
				{"id": "demolitionist", "title": "Demolitionist", "tip": "+20% throwable and trap blast size and damage."},
			]},
		],
	},
	{
		"id": "survival",
		"title": "SURVIVAL & HUNTING",
		"blurb": "Stay alive, stay quiet, and live off the trail.",
		"lanes": [
			{"title": "HUNTER", "perks": [
				{"id": "trail_pack", "title": "Trail Pack", "tip": "+2 backpack slots."},
				{"id": "keen_harvest", "title": "Keen Harvest", "tip": "+25% hunting yield."},
				{"id": "quiet_camp", "title": "Quiet Camp", "tip": "+1 backpack slot, +10% hunting yield."},
				{"id": "field_dress", "title": "Field Dress", "tip": "+20% hunting yield."},
				{"id": "apex_hunter", "title": "Apex Hunter", "tip": "+2 backpack slots, +15% hunting yield."},
			]},
			{"title": "SURVIVOR", "perks": [
				{"id": "iron_lungs", "title": "Iron Lungs", "tip": "+20% sprint stamina and faster regen."},
				{"id": "scavenger", "title": "Scavenger", "tip": "+25% Scrap and Cash from containers and wrecks."},
				{"id": "quiet_step", "title": "Quiet Step", "tip": "-25% footstep noise."},
				{"id": "field_medic", "title": "Field Medic", "tip": "+30% healing, and faster bandages."},
				{"id": "grit", "title": "Grit", "tip": "+20 max health, and falls slow you less."},
			]},
		],
	},
	{
		"id": "base_tech",
		"title": "BASE TECH",
		"blurb": "Power, salvage, and a base that holds.",
		"lanes": [
			{"title": "COMPOUND", "perks": [
				{"id": "cheap_frames", "title": "Cheap Frames", "tip": "-15% base station Cash and Scrap cost."},
				{"id": "hot_rig", "title": "Hot Rig", "tip": "+20% tycoon rig payout."},
				{"id": "thick_plate", "title": "Thick Plate", "tip": "+25% base wall and gate durability."},
				{"id": "nest_optics", "title": "Nest Optics", "tip": "+20% turret damage and range."},
				{"id": "compound_grid", "title": "Compound Grid", "tip": "-10% station cost, +15% rig payout."},
			]},
			{"title": "ENGINEER", "perks": [
				{"id": "power_savant", "title": "Power Savant", "tip": "+20% solar, wind, and generator output."},
				{"id": "master_smith", "title": "Master Smith", "tip": "-20% crafting and foundry Scrap cost."},
				{"id": "grease_monkey", "title": "Grease Monkey", "tip": "+25% fuel economy and vehicle repair."},
				{"id": "fortifier", "title": "Fortifier", "tip": "+25% barricade and fortification durability."},
				{"id": "salvage_eye", "title": "Salvage Eye", "tip": "Unsearched containers and wrecks nearby pulse."},
			]},
		],
	},
]

const PERK_MODS := {
	"quick_reload": {"reload_speed_mult": 1.18},
	"steady_ads": {"ads_sway_mult": 0.82, "recoil_mult": 0.82},
	"snap_shot": {"reload_speed_mult": 1.10, "ads_sway_mult": 0.92},
	"iron_grip": {"recoil_mult": 0.88},
	"deadeye": {"reload_speed_mult": 1.08, "ads_sway_mult": 0.90},
	"trail_pack": {"pack_slots_bonus": 2.0},
	"keen_harvest": {"hunt_yield_mult": 1.25},
	"quiet_camp": {"pack_slots_bonus": 1.0, "hunt_yield_mult": 1.10},
	"field_dress": {"hunt_yield_mult": 1.20},
	"apex_hunter": {"pack_slots_bonus": 2.0, "hunt_yield_mult": 1.15},
	"cheap_frames": {"base_cost_mult": 0.85},
	"hot_rig": {"rig_payout_mult": 1.20},
	"thick_plate": {"wall_hp_mult": 1.25},
	"nest_optics": {"turret_damage_mult": 1.20, "turret_range_mult": 1.20},
	"compound_grid": {"base_cost_mult": 0.90, "rig_payout_mult": 1.15},
	"iron_lungs": {"sprint_stamina_mult": 1.20, "sprint_regen_mult": 1.20},
	"scavenger": {"loot_scrap_mult": 1.25, "loot_cash_mult": 1.25},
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
}

const DEFAULTS := {
	"sprint_stamina_mult": 1.0,
	"sprint_regen_mult": 1.0,
	"loot_scrap_mult": 1.0,
	"loot_cash_mult": 1.0,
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
	"hunt_yield_mult": 1.0,
	"base_cost_mult": 1.0,
	"rig_payout_mult": 1.0,
	"wall_hp_mult": 1.0,
	"turret_damage_mult": 1.0,
	"turret_range_mult": 1.0,
}

## What helps in a fight. None of it counts in a match between players.
const FIGHTING: Array[String] = [
	"sprint_stamina_mult", "sprint_regen_mult", "fall_slow_mult", "reload_speed_mult", "recoil_mult", "ads_sway_mult",
	"melee_damage_mult", "melee_stagger_mult", "slide_recovery_mult", "mantle_speed_mult",
]

static var current: SkillTrees
static var even_fight := false
## Checks point this at their own file before the node is made.
static var save_override := ""
## And these at the files of the two old trees, if they want any.
static var old_saves_override: Array[String] = []

var account := LOCAL_ACCOUNT
var level := 1
var xp := 0
var points := 0
var respecs := 0
var unlocked: Array[String] = []

var _qa_account := ""
var _save_left := -1.0
var _loading := false
var _mods: Dictionary = {}
var _world: Node
var _player: Node
var _score := 0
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
		return current.get_modifier(key)
	if not is_nan(fallback):
		return fallback
	return float(DEFAULTS.get(key, 1.0))


## What crafting, the foundry and fortifications cost.
static func scaled_cost(amount: int) -> int:
	return _cost(amount, "craft_cost_mult")


## What the stations of the player's own compound cost.
static func station_cost(amount: int) -> int:
	return _cost(amount, "base_cost_mult")


static func _cost(amount: int, key: String) -> int:
	if amount <= 0:
		return 0
	return maxi(1, int(ceil(float(amount) * modifier(key))))


static func scaled_loot(amount: int, cash := false) -> int:
	if amount <= 0:
		return 0
	var key := "loot_cash_mult" if cash else "loot_scrap_mult"
	return maxi(amount, int(round(float(amount) * modifier(key))))


func get_modifier(key: String) -> float:
	if _mods.has(key):
		return float(_mods[key])
	return float(DEFAULTS.get(key, 1.0))


func xp_to_next() -> int:
	return BASE_LEVEL_XP + (level - 1) * LEVEL_XP_STEP


func has_perk(id: String) -> bool:
	return unlocked.has(id)


## The lane of five that a perk is in, or [] when there is no such perk.
func lane_of(id: String) -> Array:
	for tree: Dictionary in TREES:
		for lane: Dictionary in tree["lanes"]:
			for perk: Dictionary in lane["perks"]:
				if String(perk["id"]) == id:
					return lane["perks"]
	return []


func perk_of(id: String) -> Dictionary:
	for perk: Dictionary in lane_of(id):
		if String(perk["id"]) == id:
			return perk
	return {}


func can_unlock(id: String) -> bool:
	if points < 1 or has_perk(id):
		return false
	var before := ""
	for perk: Dictionary in lane_of(id):
		if String(perk["id"]) == id:
			return before == "" or has_perk(before)
		before = String(perk["id"])
	return false


func unlock(id: String) -> bool:
	if not can_unlock(id):
		return false
	unlocked.append(id)
	points -= 1
	_rebuild_mods()
	_apply_pack()
	save()
	changed.emit()
	return true


func award_xp(amount: int, _why := "") -> int:
	if amount <= 0:
		return 0
	xp += amount
	var gained := 0
	while xp >= xp_to_next():
		xp -= xp_to_next()
		level += 1
		points += 1
		gained += 1
		leveled_up.emit(level, points)
	_touch()
	changed.emit()
	return gained


func award(kind: String) -> int:
	return award_xp(int(XP.get(kind, 0)), kind)


func grant_points(n: int) -> void:
	points += maxi(0, n)
	_touch()
	changed.emit()


## A few times a second, for what nobody reports: the score, the hunt and the room in the backpack.
func tick_world() -> void:
	if _player != null:
		var now := int(_player.kills)
		if now > _score and now - _score <= MOST_SCORE:
			award_xp(int(XP["score"]) * (now - _score), "score")
		_score = now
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
	var gained := maxi(0, hides - _hides) + maxi(0, meat - _meat)
	if gained > 0:
		award("hunt")
		var extra := get_modifier("hunt_yield_mult") - 1.0
		if extra > 0.0:
			var bonus_meat := int(floor(float(gained) * extra))
			if bonus_meat > 0 and wildlife.get("raw_meat") != null:
				wildlife.raw_meat = int(wildlife.raw_meat) + bonus_meat
				meat += bonus_meat
			var trade: Variant = _world.get("trading")
			if trade != null and trade.has_method("add_scrap"):
				var scrap_bonus := int(round(float(gained) * extra * 2.0))
				if scrap_bonus > 0:
					trade.add_scrap(scrap_bonus, "Hunt yield")
	_hides = hides
	_meat = meat


func _apply_pack() -> void:
	var logistics: Variant = _world.get("logistics") if _world != null else null
	if logistics != null and logistics.get("pack") != null:
		logistics.pack.capacity = PACK_BASE + int(get_modifier("pack_slots_bonus"))


func respec(purse: Object) -> bool:
	if unlocked.is_empty():
		return false
	if purse == null or not purse.has_method("spend_cash"):
		return false
	if not bool(purse.spend_cash(RESPEC_CASH)):
		return false
	points += unlocked.size()
	unlocked.clear()
	respecs += 1
	_rebuild_mods()
	_apply_pack()
	save()
	changed.emit()
	return true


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
	return QuietSave.put(save_path(account), JSON.stringify({
		"level": level,
		"xp": xp,
		"points": points,
		"respecs": respecs,
		"unlocked": unlocked,
	}))


static func _read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


## The two trees from before they were one: [the old K tree of this account, the old O tree of this
## computer], each with what a level cost in it.
func _old_saves() -> Array[Dictionary]:
	var paths: Array[String] = ["user://xenia_skills_%s.json" % account, "user://xenia_run_skills.json"]
	if save_override != "":
		paths = old_saves_override
	var costs: Array[Vector2i] = [Vector2i(60, 30), Vector2i(50, 25)]
	var made: Array[Dictionary] = []
	for i in paths.size():
		var data := _read_file(paths[i])
		if not data.is_empty():
			made.append({"data": data, "first": costs[i].x, "step": costs[i].y})
	return made


## Every perk and every point of both trees comes along, and every level that was earned in either.
## What each had towards its next level counts for as large a part of this one.
func _read_old_saves() -> void:
	var perks: Array = []
	var part := 0.0
	for old in _old_saves():
		var data: Dictionary = old["data"]
		var was := maxi(1, int(data.get("level", 1)))
		level += was - 1
		points += maxi(0, int(data.get("points", 0)))
		respecs += maxi(0, int(data.get("respecs", 0)))
		part += clampf(float(data.get("xp", 0)) / float(old["first"] + (was - 1) * old["step"]), 0.0, 1.0)
		if data.get("unlocked") is Array:
			perks.append_array(data["unlocked"])
	if part >= 1.0:
		part -= 1.0
		level += 1
		points += 1
	xp = mini(int(round(part * xp_to_next())), xp_to_next() - 1)
	_learn(perks)


func wipe() -> void:
	_blank()
	_rebuild_mods()
	var path := save_path()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	changed.emit()


func _blank() -> void:
	level = 1
	xp = 0
	points = 0
	respecs = 0
	unlocked.clear()


func _read(data: Dictionary) -> void:
	level = maxi(1, int(data.get("level", 1)))
	xp = maxi(0, int(data.get("xp", 0)))
	points = maxi(0, int(data.get("points", 0)))
	respecs = maxi(0, int(data.get("respecs", 0)))
	unlocked.clear()
	if data.get("unlocked") is Array:
		_learn(data["unlocked"])


func _learn(perks: Array) -> void:
	for item: Variant in perks:
		var id := String(item)
		if not perk_of(id).is_empty() and not unlocked.has(id):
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
