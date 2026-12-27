extends Node
## Rob Run-style 3-branch skill tree: Combat, Survival & Hunting, Base Tech.
## Spend earned skill points from XP. Gameplay reads modifiers through `modifier()`.

signal changed
signal leveled_up(level: int, points: int)

const Save := preload("res://scripts/skill_tree/run_skill_save.gd")

const BASE_LEVEL_XP := 50
const LEVEL_XP_STEP := 25
const PACK_BASE := 16  # As vehicle_logistics.gd has it.

const XP := {
	"kill": 12,
	"loot": 8,
	"hunt": 16,
	"build": 20,
	"payout": 4,
}

const TREES: Array[Dictionary] = [
	{
		"id": "combat",
		"title": "COMBAT",
		"blurb": "Reload, ADS, and the next shot.",
		"perks": [
			{"id": "quick_reload", "title": "Quick Reload", "tip": "+18% faster weapon reload."},
			{"id": "steady_ads", "title": "Steady ADS", "tip": "-18% ADS sway and recoil."},
			{"id": "snap_shot", "title": "Snap Shot", "tip": "+10% faster reload and tighter ADS."},
			{"id": "iron_grip", "title": "Iron Grip", "tip": "-12% recoil while aiming."},
			{"id": "deadeye", "title": "Deadeye", "tip": "+8% reload speed and steadier ADS."},
		],
	},
	{
		"id": "survival",
		"title": "SURVIVAL & HUNTING",
		"blurb": "Pack room, harvest, and the trail.",
		"perks": [
			{"id": "trail_pack", "title": "Trail Pack", "tip": "+2 field pack slots."},
			{"id": "keen_harvest", "title": "Keen Harvest", "tip": "+25% hunting yield."},
			{"id": "quiet_camp", "title": "Quiet Camp", "tip": "+1 pack slot and +10% hunting yield."},
			{"id": "field_dress", "title": "Field Dress", "tip": "+20% hunting yield."},
			{"id": "apex_hunter", "title": "Apex Hunter", "tip": "+2 pack slots and +15% hunting yield."},
		],
	},
	{
		"id": "base_tech",
		"title": "BASE TECH",
		"blurb": "Cheaper tiers, stronger nests, fatter rig payouts.",
		"perks": [
			{"id": "cheap_frames", "title": "Cheap Frames", "tip": "-15% base station cash and scrap cost."},
			{"id": "hot_rig", "title": "Hot Rig", "tip": "+20% tycoon rig payout."},
			{"id": "thick_plate", "title": "Thick Plate", "tip": "+25% wall and gate durability."},
			{"id": "nest_optics", "title": "Nest Optics", "tip": "+20% turret damage and range."},
			{"id": "compound_grid", "title": "Compound Grid", "tip": "-10% costs and +15% rig payout."},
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
}

const DEFAULTS := {
	"reload_speed_mult": 1.0,
	"ads_sway_mult": 1.0,
	"recoil_mult": 1.0,
	"pack_slots_bonus": 0.0,
	"hunt_yield_mult": 1.0,
	"base_cost_mult": 1.0,
	"rig_payout_mult": 1.0,
	"wall_hp_mult": 1.0,
	"turret_damage_mult": 1.0,
	"turret_range_mult": 1.0,
}

static var current: Node
static var save_override := ""

var level := 1
var xp := 0
var points := 0
var unlocked: Array[String] = []

var _mods: Dictionary = {}
var _world: Node
var _player: Node
var _kills := 0
var _hides := 0
var _meat := 0
var _hunt_seen := false
var _reload_base := 1.0
var _reload_seen := false
var _pack_base := PACK_BASE

func _ready() -> void:
	name = "RunSkillTree"
	process_mode = Node.PROCESS_MODE_ALWAYS
	current = self
	_rebuild_mods()
	reload()


func _exit_tree() -> void:
	save()
	if current == self:
		current = null


static func boot(world: Node, player: Node) -> Node:
	var made := new()
	made._world = world
	made._player = player
	return made


static func live() -> Node:
	return current


static func modifier(key: String, fallback := NAN) -> float:
	if current != null and current.has_method("get_modifier"):
		return float(current.get_modifier(key))
	if not is_nan(fallback):
		return fallback
	return float(DEFAULTS.get(key, 1.0))


static func scaled_cost(amount: int) -> int:
	if amount <= 0:
		return 0
	return maxi(1, int(ceil(float(amount) * modifier("base_cost_mult"))))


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
	apply_effects()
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
	save()
	changed.emit()
	return gained


func award(kind: String) -> int:
	return award_xp(int(XP.get(kind, 0)), kind)


func grant_points(n: int) -> void:
	points += maxi(0, n)
	changed.emit()


func wipe() -> void:
	level = 1
	xp = 0
	points = 0
	unlocked.clear()
	_rebuild_mods()
	apply_effects()
	Save.wipe()
	changed.emit()


func save() -> void:
	if save_override != "":
		Save.path = save_override
	Save.write({
		"level": level,
		"xp": xp,
		"points": points,
		"unlocked": unlocked.duplicate(),
	})


func reload() -> void:
	if save_override != "":
		Save.path = save_override
	var data := Save.read()
	level = maxi(1, int(data.get("level", 1)))
	xp = maxi(0, int(data.get("xp", 0)))
	points = maxi(0, int(data.get("points", 0)))
	unlocked.clear()
	var raw: Variant = data.get("unlocked", [])
	if raw is Array:
		for id: Variant in raw:
			var perk := String(id)
			if perk_of(perk).is_empty() or unlocked.has(perk):
				continue
			unlocked.append(perk)
	_rebuild_mods()
	apply_effects()
	changed.emit()


func apply_effects() -> void:
	_apply_player()
	_apply_pack()


func tick_world() -> void:
	if _player != null and _player.get("kills") != null:
		var now := int(_player.kills)
		if now > _kills:
			for i in now - _kills:
				award("kill")
		_kills = now
	_tick_hunt()
	apply_effects()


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


func _apply_player() -> void:
	if _player == null or _player.get("reload_scale") == null:
		return
	if not _reload_seen:
		_reload_base = float(_player.reload_scale)
		_reload_seen = true
	_player.reload_scale = _reload_base / maxf(get_modifier("reload_speed_mult"), 0.05)


func _apply_pack() -> void:
	if _world == null:
		return
	var logistics: Variant = _world.get("logistics")
	if logistics == null or logistics.get("pack") == null:
		return
	var pack: Variant = logistics.pack
	if pack.get("capacity") == null:
		return
	if _pack_base <= 0:
		_pack_base = int(pack.capacity)
	pack.capacity = _pack_base + int(get_modifier("pack_slots_bonus"))


func _rebuild_mods() -> void:
	_mods = DEFAULTS.duplicate()
	for id in unlocked:
		var row: Dictionary = PERK_MODS.get(id, {})
		for key: String in row:
			var value := float(row[key])
			if key.ends_with("_bonus"):
				_mods[key] = float(_mods.get(key, 0.0)) + value
			elif key.ends_with("_mult") and float(DEFAULTS.get(key, 1.0)) < 1.0:
				_mods[key] = float(_mods.get(key, 1.0)) * value
			elif key.ends_with("_mult") and key in ["ads_sway_mult", "recoil_mult", "base_cost_mult"]:
				_mods[key] = float(_mods.get(key, 1.0)) * value
			elif key.ends_with("_mult"):
				_mods[key] = float(_mods.get(key, 1.0)) * value
			else:
				_mods[key] = value
