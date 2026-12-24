extends Node

## Saved modular builds for the primary rifle. Other weapons keep their stock models
## until they opt into the same slots.

signal changed

const PATH := "user://weapon_builds.cfg"
const QA_PATH := "user://weapon_builds_qa.cfg"
const PRIMARY := "m4"

const CATEGORIES: Array[Dictionary] = [
	{"id": "optic", "label": "OPTICS", "hint": "Top rail"},
	{"id": "muzzle", "label": "MUZZLE", "hint": "Barrel tip"},
	{"id": "underbarrel", "label": "GRIP", "hint": "Underbarrel"},
	{"id": "side", "label": "RAIL", "hint": "M-LOK side"},
	{"id": "magazine", "label": "MAG", "hint": "Magazine"},
	{"id": "stock", "label": "STOCK", "hint": "Stock / grip"},
]

const PARTS := {
	"optic": [
		{"id": "iron", "label": "IRON SIGHTS", "blurb": "Open irons. Fast picture."},
		{"id": "red_dot", "label": "RED DOT", "blurb": "Holographic window."},
		{"id": "magnifier", "label": "RED DOT + MAG", "blurb": "Dot with flip magnifier."},
		{"id": "scope", "label": "TACTICAL SCOPE", "blurb": "4x glass, slower raise."},
	],
	"muzzle": [
		{"id": "flash_hider", "label": "FLASH HIDER", "blurb": "Stock birdcage."},
		{"id": "suppressor", "label": "SUPPRESSOR", "blurb": "Quiet shot, small flash."},
		{"id": "compensator", "label": "COMPENSATOR", "blurb": "Flatter recoil, louder bark."},
	],
	"underbarrel": [
		{"id": "bare", "label": "BARE RAIL", "blurb": "Clean handguard."},
		{"id": "angled", "label": "ANGLED GRIP", "blurb": "Quicker shoulder."},
		{"id": "vertical", "label": "VERTICAL GRIP", "blurb": "Steadier spray."},
	],
	"side": [
		{"id": "none", "label": "NONE", "blurb": "Empty M-LOK."},
		{"id": "laser", "label": "LASER MODULE", "blurb": "Green beam and dot."},
		{"id": "light", "label": "FLASHLIGHT", "blurb": "White weapon light."},
	],
	"magazine": [
		{"id": "standard", "label": "STANDARD MAG", "blurb": "30 rounds."},
		{"id": "window", "label": "WINDOW MAG", "blurb": "See remaining rounds."},
		{"id": "extended", "label": "EXTENDED MAG", "blurb": "40 rounds, slower reload."},
	],
	"stock": [
		{"id": "standard", "label": "STANDARD", "blurb": "Issue stock and grip."},
		{"id": "tactical", "label": "TACTICAL", "blurb": "Ergonomic stock and grip."},
	],
}

const DEFAULTS := {
	"optic": "red_dot",
	"muzzle": "flash_hider",
	"underbarrel": "bare",
	"side": "none",
	"side_slot": 1,
	"magazine": "standard",
	"stock": "standard",
}

const SIDE_SLOTS := 4
const TOP_SLOTS := 5

var revision := 0
var draft: Dictionary = {}
var saved: Dictionary = {}
var gunsmith_return := "lobby"
var _path := PATH


func _ready() -> void:
	if "--weapon-build-qa" in OS.get_cmdline_user_args():
		_path = QA_PATH
	saved = _load()
	draft = saved.duplicate(true)


func supports(kind: String) -> bool:
	return kind == PRIMARY


func current() -> Dictionary:
	return saved.duplicate(true)


func working() -> Dictionary:
	return draft.duplicate(true)


func part_id(category: String, build: Dictionary = {}) -> String:
	var src: Dictionary = saved if build.is_empty() else build
	return String(src.get(category, DEFAULTS.get(category, "")))


func side_slot(build: Dictionary = {}) -> int:
	var src: Dictionary = saved if build.is_empty() else build
	return clampi(int(src.get("side_slot", 1)), 0, SIDE_SLOTS - 1)


func set_draft(category: String, value: String) -> void:
	if not PARTS.has(category):
		return
	var ok := false
	for part: Dictionary in PARTS[category]:
		if String(part["id"]) == value:
			ok = true
			break
	if not ok:
		return
	draft[category] = value
	changed.emit()


func set_draft_slot(slot: int) -> void:
	draft["side_slot"] = clampi(slot, 0, SIDE_SLOTS - 1)
	changed.emit()


func reset_draft() -> void:
	draft = saved.duplicate(true)
	changed.emit()


func save_draft() -> bool:
	saved = _validated(draft)
	draft = saved.duplicate(true)
	var cfg := ConfigFile.new()
	for key in saved:
		cfg.set_value(PRIMARY, key, saved[key])
	if cfg.save(_path) != OK:
		return false
	revision += 1
	changed.emit()
	return true


func mag_size(kind: String, base: int) -> int:
	if not supports(kind):
		return base
	return 40 if part_id("magazine") == "extended" else base


func reload_scale(kind: String) -> float:
	if not supports(kind):
		return 1.0
	return 1.08 if part_id("magazine") == "extended" else 1.0


func recoil_scale(kind: String) -> float:
	if not supports(kind):
		return 1.0
	var scale := 1.0
	match part_id("muzzle"):
		"suppressor":
			scale *= 0.94
		"compensator":
			scale *= 0.82
	match part_id("underbarrel"):
		"vertical":
			scale *= 0.88
		"angled":
			scale *= 0.94
	if part_id("stock") == "tactical":
		scale *= 0.92
	return scale


func spread_scale(kind: String) -> float:
	if not supports(kind):
		return 1.0
	var scale := 1.0
	if part_id("underbarrel") == "vertical":
		scale *= 0.92
	if part_id("side") == "laser":
		scale *= 0.94
	return scale


func flash_scale(kind: String) -> float:
	if not supports(kind):
		return 1.0
	match part_id("muzzle"):
		"suppressor":
			return 0.16
		"compensator":
			return 1.18
	return 1.0


func suppressed(kind: String) -> bool:
	return supports(kind) and part_id("muzzle") == "suppressor"


func muzzle_extra(kind: String) -> float:
	if not supports(kind):
		return 0.0
	match part_id("muzzle"):
		"suppressor":
			return 0.128
		"compensator":
			return 0.028
	return 0.0


func raise_scale(kind: String) -> float:
	if not supports(kind):
		return 1.0
	var scale := 1.0
	if part_id("underbarrel") == "angled":
		scale *= 0.90
	if part_id("stock") == "tactical":
		scale *= 0.94
	if part_id("optic") == "scope":
		scale *= 1.12
	return scale


func sight_def(kind: String, base: Dictionary, build: Dictionary = {}) -> Dictionary:
	if not supports(kind) or base.is_empty():
		return base
	var gun := base.duplicate(true)
	match part_id("optic", build):
		"iron":
			gun["type"] = "iron"
			gun["rear"] = Vector2(0.078, 0.226)
			gun["front"] = Vector2(0.548, 0.226)
			gun["eye"] = 0.108
			gun["zoom"] = 1.28
			gun["time"] = 0.21
			gun.erase("optic")
			gun.erase("glass")
			gun.erase("mark")
			gun.erase("scope")
		"magnifier":
			gun["zoom"] = 2.15
			gun["time"] = 0.26
			gun["eye"] = 0.102
		"scope":
			gun["type"] = "scope"
			gun["rear"] = Vector2(0.042, 0.248)
			gun["front"] = Vector2(0.318, 0.248)
			gun["eye"] = 0.090
			gun["zoom"] = 4.0
			gun["time"] = 0.34
			gun["scope"] = "duplex"
			gun.erase("glass")
			gun.erase("mark")
			gun["optic"] = ["optic_long", Vector2(0.118, 0.2045)]
	gun["time"] = float(gun["time"]) * _raise_scale_for(build)
	return gun


func _raise_scale_for(build: Dictionary) -> float:
	var scale := 1.0
	if part_id("underbarrel", build) == "angled":
		scale *= 0.90
	if part_id("stock", build) == "tactical":
		scale *= 0.94
	if part_id("optic", build) == "scope":
		scale *= 1.12
	return scale


func open_from(place: String) -> void:
	gunsmith_return = place
	draft = saved.duplicate(true)


func _load() -> Dictionary:
	var cfg := ConfigFile.new()
	var raw: Dictionary = DEFAULTS.duplicate(true)
	if cfg.load(_path) == OK and cfg.has_section(PRIMARY):
		for key in cfg.get_section_keys(PRIMARY):
			raw[key] = cfg.get_value(PRIMARY, key)
	return _validated(raw)


func _validated(raw: Dictionary) -> Dictionary:
	var clean: Dictionary = DEFAULTS.duplicate(true)
	for category in PARTS:
		var value := String(raw.get(category, DEFAULTS[category]))
		for part: Dictionary in PARTS[category]:
			if String(part["id"]) == value:
				clean[category] = value
				break
	clean["side_slot"] = clampi(int(raw.get("side_slot", 1)), 0, SIDE_SLOTS - 1)
	return clean
