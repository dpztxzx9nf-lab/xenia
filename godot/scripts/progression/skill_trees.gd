class_name SkillTrees
extends Node
## Open-world XP, skill points, and the Survivor / Engineer / Vanguard perk trees.
##
## Gameplay systems read modifiers through `SkillTrees.modifier("reload_speed_mult")` or
## `get_modifier`. Missing trees leave every key at its default, so practice and local
## modes stay unchanged.

signal changed
signal leveled_up(level: int, points: int)

const LOCAL_ACCOUNT := "local"
const SAVE_WAIT := 1.2
const RESPEC_CASH := 250
const BASE_LEVEL_XP := 60
const LEVEL_XP_STEP := 30

const XP := {
	"kill": 15,
	"loot": 10,
	"vault": 40,
	"craft": 18,
	"raid": 50,
	"siege": 80,
}

const TREES: Array[Dictionary] = [
	{
		"id": "survivor",
		"title": "SURVIVOR",
		"blurb": "Stay alive, stay quiet, keep moving.",
		"perks": [
			{"id": "iron_lungs", "title": "Iron Lungs", "tip": "+20% sprint stamina pool and faster regen."},
			{"id": "scavenger", "title": "Scavenger", "tip": "+25% Scrap and Cash from searchable containers and wrecks."},
			{"id": "quiet_step", "title": "Quiet Step", "tip": "-25% WorldStimuli footstep noise radius."},
			{"id": "field_medic", "title": "Field Medic", "tip": "+30% faster healing and medkit / bandage potency."},
			{"id": "grit", "title": "Grit", "tip": "+20 Max HP and reduced fall impact slow."},
		],
	},
	{
		"id": "engineer",
		"title": "ENGINEER",
		"blurb": "Power, salvage, and a base that holds.",
		"perks": [
			{"id": "power_savant", "title": "Power Savant", "tip": "+20% solar, wind, and generator output."},
			{"id": "master_smith", "title": "Master Smith", "tip": "-20% Scrap crafting and foundry cost."},
			{"id": "grease_monkey", "title": "Grease Monkey", "tip": "+25% vehicle fuel economy and faster repair."},
			{"id": "fortifier", "title": "Fortifier", "tip": "+25% barricade and base structure durability."},
			{"id": "salvage_eye", "title": "Salvage Eye", "tip": "Nearby unlooted containers and wrecks pulse when you are close."},
		],
	},
	{
		"id": "vanguard",
		"title": "VANGUARD",
		"blurb": "Reload, aim, hit, climb, and breach.",
		"perks": [
			{"id": "quick_hands", "title": "Quick Hands", "tip": "+20% faster weapon reload speed."},
			{"id": "steady_aim", "title": "Steady Aim", "tip": "-20% weapon recoil and ADS sway."},
			{"id": "heavy_hitter", "title": "Heavy Hitter", "tip": "+25% melee damage and stronger zombie stagger."},
			{"id": "parkour_flow", "title": "Parkour Flow", "tip": "+15% faster slide recovery and mantle speed."},
			{"id": "demolitionist", "title": "Demolitionist", "tip": "+20% throwable and trap blast radius and damage."},
		],
	},
]

const PERK_MODS := {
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
}

static var current: SkillTrees
## Checks point this at their own file before the node is made.
static var save_override := ""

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
	if current != null:
		return current.get_modifier(key)
	if not is_nan(fallback):
		return fallback
	return float(DEFAULTS.get(key, 1.0))


static func scaled_cost(amount: int) -> int:
	if amount <= 0:
		return 0
	return maxi(1, int(ceil(float(amount) * modifier("craft_cost_mult"))))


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


func perk_of(id: String) -> Dictionary:
	for tree: Dictionary in TREES:
		for perk: Dictionary in tree["perks"]:
			if String(perk["id"]) == id:
				return perk
	return {}


func tree_of(id: String) -> Dictionary:
	for tree: Dictionary in TREES:
		for perk: Dictionary in tree["perks"]:
			if String(perk["id"]) == id:
				return tree
	return {}


func can_unlock(id: String) -> bool:
	if points < 1 or has_perk(id) or perk_of(id).is_empty():
		return false
	var tree := tree_of(id)
	var perks: Array = tree.get("perks", [])
	for i in perks.size():
		if String(perks[i]["id"]) == id:
			return i == 0 or has_perk(String(perks[i - 1]["id"]))
	return false


func unlock(id: String) -> bool:
	if not can_unlock(id):
		return false
	unlocked.append(id)
	points -= 1
	_rebuild_mods()
	_touch()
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
	_touch()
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
	return "user://xenia_skills_%s.json" % (who if who != "" else account_key())


func use_qa_account(who: String) -> void:
	_qa_account = _clean_account(who)
	reload()


func reload() -> void:
	_loading = true
	account = account_key()
	_blank()
	var path := save_path()
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(parsed) == TYPE_DICTIONARY:
			_read(parsed)
	_rebuild_mods()
	_loading = false
	changed.emit()


func save() -> bool:
	var path := save_path(account if account != "" else account_key())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({
		"level": level,
		"xp": xp,
		"points": points,
		"respecs": respecs,
		"unlocked": unlocked,
	}))
	return true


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
	var rows: Variant = data.get("unlocked", [])
	if typeof(rows) == TYPE_ARRAY:
		for item: Variant in rows:
			var id := String(item)
			if not perk_of(id).is_empty() and not unlocked.has(id):
				unlocked.append(id)


func _rebuild_mods() -> void:
	_mods = DEFAULTS.duplicate()
	for id in unlocked:
		var pack: Dictionary = PERK_MODS.get(id, {})
		for key: String in pack:
			var value := float(pack[key])
			if key == "max_hp_bonus" or key == "salvage_eye":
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
