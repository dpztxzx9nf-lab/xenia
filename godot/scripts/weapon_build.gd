extends Node

## Saved Gunsmith builds, one for each weapon that takes parts. What each weapon accepts
## and where the parts go is in weapon_sockets.gd.

signal changed

const Sockets := preload("res://scripts/weapon_sockets.gd")
const Attachments := preload("res://scripts/weapon_attachments.gd")
const Mods := preload("res://scripts/weapon_mods/blueprint_registry.gd")
const PATH := "user://weapon_builds.cfg"
const QA_PATH := "user://weapon_builds_qa.cfg"
const PRIMARY := "m4"

const CATEGORIES: Array[Dictionary] = [
	{"id": "optic", "label": "OPTIC"},
	{"id": "muzzle", "label": "MUZZLE"},
	{"id": "underbarrel", "label": "GRIP"},
	{"id": "side", "label": "RAIL"},
	{"id": "magazine", "label": "MAG"},
	{"id": "stock", "label": "STOCK"},
	{"id": "finish", "label": "FINISH"},
]

const PARTS := {
	"optic": [
		{"id": "factory", "label": "FACTORY SIGHT", "blurb": "The sight it ships with."},
		{"id": "iron", "label": "IRON SIGHTS", "blurb": "Open irons. Clear view."},
		{"id": "reflex", "label": "REFLEX", "blurb": "Small dot, quick raise."},
		{"id": "red_dot", "label": "RED DOT", "blurb": "Tube sight, fine dot."},
		{"id": "holo", "label": "HOLOGRAPHIC", "blurb": "Wide hood, ring and dot."},
		{"id": "holo2", "label": "2X TACTICAL HOLO", "blurb": "Holo glass with a 2x raise."},
		{"id": "magnifier", "label": "HOLO + MAGNIFIER", "blurb": "Swings in when you aim."},
		{"id": "scope", "label": "TACTICAL SCOPE", "blurb": "Strong zoom, slower raise."},
		{"id": "marksman", "label": "MARKSMAN SCOPE", "blurb": "Longest zoom, slowest raise."},
	],
	"muzzle": [
		{"id": "flash_hider", "label": "STANDARD", "blurb": "The muzzle it ships with."},
		{"id": "suppressor", "label": "SUPPRESSOR", "blurb": "Quiet shot, small flash."},
		{"id": "compensator", "label": "COMPENSATOR", "blurb": "Flatter recoil, big flash."},
	],
	"underbarrel": [
		{"id": "bare", "label": "NO GRIP", "blurb": "Clean handguard."},
		{"id": "angled", "label": "ANGLED GRIP", "blurb": "Quicker to the shoulder."},
		{"id": "vertical", "label": "VERTICAL GRIP", "blurb": "Steadier spray."},
		{"id": "bipod", "label": "FOLDING BIPOD", "blurb": "Front weight, less kick."},
	],
	"side": [
		{"id": "none", "label": "NONE", "blurb": "Nothing fitted."},
		{"id": "laser", "label": "LASER MODULE", "blurb": "Green beam and dot."},
		{"id": "light", "label": "FLASHLIGHT", "blurb": "White weapon light."},
	],
	"magazine": [
		{"id": "standard", "label": "STANDARD MAG", "blurb": "%d rounds."},
		{"id": "window", "label": "WINDOW MAG", "blurb": "%d rounds you can see."},
		{"id": "extended", "label": "EXTENDED MAG", "blurb": "%d rounds, slower reload."},
	],
	"stock": [
		{"id": "standard", "label": "STANDARD", "blurb": "The stock it ships with."},
		{"id": "tactical", "label": "TACTICAL", "blurb": "Cheek pad, less kick."},
	],
	"finish": [
		{"id": "standard", "label": "DEFAULT TACTICAL", "blurb": "Grounded charcoal, gunmetal, FDE, and steel."},
		{"id": "fde", "label": "FDE TAN", "blurb": "Flat dark earth."},
		{"id": "black", "label": "MATTE BLACK", "blurb": "Black all over."},
		{"id": "silver", "label": "BRUSHED SILVER", "blurb": "Bare brushed metal."},
		{"id": "od", "label": "OD GREEN", "blurb": "Olive drab."},
		{"id": "steel", "label": "STEEL", "blurb": "Dark gunmetal, black grip."},
		{"id": "cobalt", "label": "COBALT", "blurb": "Deep blue anodise."},
		{"id": "prisma", "label": "PRISMA", "blurb": "Colour turns with the light."},
		{"id": "bronze", "label": "BRONZE", "blurb": "Weapon mastery. 15 kills."},
		{"id": "ember_pulse", "label": "EMBER PULSE", "blurb": "Weapon mastery. 25 kills. Molten rails."},
		{"id": "tactical_black", "label": "MATTE TACTICAL BLACK", "blurb": "Weapon mastery. 40 kills."},
		{"id": "cobalt_arc", "label": "COBALT ARC", "blurb": "Weapon mastery. 60 kills. Electric veins."},
		{"id": "titanium", "label": "BRUSHED TITANIUM", "blurb": "Weapon mastery. 80 kills."},
		{"id": "verdant_volt", "label": "VERDANT VOLT", "blurb": "Weapon mastery. 100 kills. Emerald glow."},
		{"id": "desert_gold", "label": "DESERT GOLD", "blurb": "Weapon mastery. 150 kills."},
	],
}

## The part each category starts with. The sight depends on the weapon.
const DEFAULTS := {
	"muzzle": "flash_hider", "underbarrel": "bare", "side": "none", "side_slot": 1,
	"magazine": "standard", "stock": "standard", "finish": "standard",
}
const EXTENDED := {
	"m4": 40, "ak": 40, "scar": 30, "rattler": 40, "mpx": 45, "uzi": 50, "mp5": 40, "aug": 42, "tavor": 42, "mp7": 50, "honeybadger": 40, "mcx_spear": 25, "vss": 20, "galil": 50, "mp9": 42, "ruger22": 25, "mini14": 30,
	"glock": 33, "m18": 32, "staccato": 26, "m1911": 10, "deagle": 10, "svch": 15, "bolt": 8, "cal50": 15,
}
const WINDOWED := ["m4", "ak", "scar", "rattler", "mpx", "svch", "mp5", "aug"]
## Built round a silencer that does not come off.
const SILENCED := ["honeybadger", "vss"]
const BIPODS := ["svch", "bolt"]

# How far a fitted sight is above its rail, where the eye looks in and out along the rail,
# and how it behaves. The glass and the mark are drawn like the ones in WeaponSights.
const OPTICS := {
	"reflex": {"model": "optic_reflex", "line": 0.0325, "span": Vector2(0.010, 0.400), "eye": 0.105, "zoom": 1.25, "time": 0.20, "type": "dot",
		"glass": [Vector2(0.0158, 0.0322), 0.0274, 0.0210, 0.0065], "mark": ["dot", 0.0048, Color(1.0, 0.06, 0.03)]},
	"red_dot": {"model": "optic_tube", "line": 0.0360, "span": Vector2(0.000, 0.370), "eye": 0.110, "zoom": 1.28, "time": 0.21, "type": "dot",
		"glass": [Vector2(0.0120, 0.0360), 0.0300, 0.0300, 0.0150], "mark": ["dot", 0.0040, Color(1.0, 0.06, 0.03)]},
	"holo": {"model": "optic_holo", "line": 0.0325, "span": Vector2(0.015, 0.485), "eye": 0.115, "zoom": 1.35, "time": 0.23, "type": "holo",
		"glass": [Vector2(0.0200, 0.0330), 0.0322, 0.0248, 0.0035], "mark": ["holo", 0.0165, Color(1.0, 0.06, 0.03)]},
	"holo2": {"model": "optic_holo", "line": 0.0325, "span": Vector2(0.015, 0.485), "eye": 0.108, "zoom": 2.0, "time": 0.26, "type": "holo",
		"glass": [Vector2(0.0200, 0.0330), 0.0322, 0.0248, 0.0035], "mark": ["holo", 0.0165, Color(1.0, 0.06, 0.03)]},
	"magnifier": {"model": "optic_holo", "line": 0.0325, "span": Vector2(-0.125, 0.400), "eye": 0.072, "zoom": 2.4, "time": 0.29, "type": "holo",
		"glass": [Vector2(0.0200, 0.0330), 0.0322, 0.0248, 0.0035], "mark": ["holo", 0.0165, Color(1.0, 0.06, 0.03)]},
	"scope": {"model": "optic_hunt", "line": 0.0285, "span": Vector2(-0.105, 0.195), "eye": 0.090, "zoom": 4.0, "time": 0.34, "type": "scope", "scope": "duplex"},
	# Only the Black Market sells this one, so it is not among the parts of the bench.
	"acog": {"model": "optic_hunt", "line": 0.0285, "span": Vector2(-0.057, 0.078), "eye": 0.090, "zoom": 3.5, "time": 0.28, "type": "scope", "scope": "horseshoe"},
	"marksman": {"model": "optic_long", "line": 0.0345, "span": Vector2(-0.045, 0.345), "eye": 0.090, "zoom": 6.0, "time": 0.42, "type": "scope", "scope": "fine"},
}

var revision := 0
var gunsmith_return := "lobby"
## The weapon on the bench, and the one the range hands back afterwards.
var bench := PRIMARY
var _saved := {}
var _drafts := {}
var _sights := {}
## Finish-only records for live weapons that never go on the Gunsmith bench.
var _loose := {}
var _path := PATH


func _ready() -> void:
	if "--weapon-build-qa" in OS.get_cmdline_user_args():
		_path = QA_PATH
	_load()


func supports(kind: String) -> bool:
	return Sockets.has(kind)


## Guns on the bench, plus RPG, chainsaw, and hand weapons that still take a finish.
func can_finish(kind: String) -> bool:
	return kind != "" and kind in Weapons.ORDER


func finish_ids() -> Array[String]:
	var made: Array[String] = []
	for part: Dictionary in PARTS["finish"]:
		made.append(String(part["id"]))
	return made


func valid_finish(finish: String) -> bool:
	return finish in finish_ids()


## The finish this weapon is wearing, or Default Tactical.
func finish_of(kind: String) -> String:
	if supports(kind):
		return worn_id(kind, "finish")
	var finish := String(_loose.get(kind, "standard"))
	return finish if valid_finish(finish) else "standard"


## Every weapon that can go on the bench, in the order they are listed everywhere else.
func weapons() -> Array[String]:
	var made: Array[String] = []
	for kind in Weapons.ORDER:
		if supports(kind):
			made.append(kind)
	return made


func slots(kind: String) -> Array:
	return Sockets.of(kind).get("slots", [])


func side_slots(kind: String) -> int:
	var gun := Sockets.of(kind)
	return (gun["side"]["at"] as Array).size() if gun.has("side") else 0


## The parts this weapon accepts in a category.
func parts(kind: String, category: String) -> Array[Dictionary]:
	var made: Array[Dictionary] = []
	if category not in slots(kind):
		return made
	for part: Dictionary in PARTS[category]:
		if _takes(kind, category, String(part["id"])):
			made.append(part)
	return made


func _takes(kind: String, category: String, part: String) -> bool:
	match category:
		"optic":
			return part in Sockets.of(kind)["optics"]
		"magazine":
			return part == "standard" or (part == "extended" and EXTENDED.has(kind)) or (part == "window" and kind in WINDOWED)
		"underbarrel":
			return part != "bipod" or kind in BIPODS
	return true


func defaults(kind: String) -> Dictionary:
	var made := DEFAULTS.duplicate()
	made["optic"] = String(Sockets.of(kind)["optics"][0])
	made["side_slot"] = mini(1, maxi(0, side_slots(kind) - 1))
	return made


func current(kind: String) -> Dictionary:
	return (_saved.get(kind, defaults(kind)) as Dictionary).duplicate()


func working(kind: String) -> Dictionary:
	return (_drafts.get(kind, current(kind)) as Dictionary).duplicate()


## A weapon whose bench build differs from its saved one, or any weapon.
func unsaved(kind := "") -> bool:
	if kind != "":
		return working(kind) != current(kind)
	for one: String in _drafts:
		if unsaved(one):
			return true
	return false


func part_id(kind: String, category: String) -> String:
	if not supports(kind):
		return ""
	return String((_saved[kind] if _saved.has(kind) else defaults(kind))[category])


## The saved build with any blueprint mods in place of the parts they cover. The mods are the
## open world's alone. Anywhere else this is the saved build.
func worn(kind: String) -> Dictionary:
	return Mods.over(kind, current(kind))


func worn_id(kind: String, category: String) -> String:
	return part_id(kind, category) if Mods.on(kind).is_empty() or not supports(kind) else String(worn(kind)[category])


## The blueprint mods that are fitted have changed.
func mods_changed() -> void:
	_sights.clear()
	revision += 1
	changed.emit()


func set_draft(kind: String, category: String, value: String) -> void:
	for part in parts(kind, category):
		if String(part["id"]) == value:
			var build := working(kind)
			build[category] = value
			_drafts[kind] = build
			changed.emit()
			return


func set_draft_slot(kind: String, slot: int) -> void:
	var build := working(kind)
	build["side_slot"] = clampi(slot, 0, maxi(0, side_slots(kind) - 1))
	_drafts[kind] = build
	changed.emit()


func reset_drafts() -> void:
	_drafts.clear()
	changed.emit()


## Save every weapon changed on the bench.
func save_drafts() -> bool:
	var builds := _saved.duplicate(true)
	for kind: String in _drafts:
		builds[kind] = _validated(kind, _drafts[kind])
	_saved = builds
	if not _write_saved():
		return false
	_drafts.clear()
	_sights.clear()
	revision += 1
	changed.emit()
	return true


func _write_saved() -> bool:
	var cfg := ConfigFile.new()
	for kind: String in _saved:
		for key: String in _saved[kind]:
			cfg.set_value(kind, key, _saved[kind][key])
	for kind: String in _loose:
		cfg.set_value(kind, "finish", _loose[kind])
	return cfg.save(_path) == OK


## Put a weapon on the bench. Anything without sockets leaves the last one there.
func open_from(place: String, kind := "") -> void:
	gunsmith_return = place
	if supports(kind):
		bench = kind
	reset_drafts()


# --- What the fitted parts do -----------------------------------------------

func extended_size(base: int) -> int:
	return maxi(base + 1, int(round(float(base) * 1.40)))


func mag_size(kind: String, base: int) -> int:
	if Mods.has(kind, Mods.LONG_MAG):
		return maxi(base + 2, roundi(base * Mods.LONG_MAG_SIZE))
	if worn_id(kind, "magazine") != "extended" and not Mods.has(kind, Mods.DRUM):
		return base
	return extended_size(base)


func reload_scale(kind: String) -> float:
	if Mods.has(kind, Mods.LONG_MAG):
		return Mods.LONG_MAG_RELOAD
	return 1.08 if worn_id(kind, "magazine") == "extended" else 1.0


func recoil_scale(kind: String) -> float:
	var scale := Mods.recoil_scale(kind)
	match worn_id(kind, "muzzle"):
		"suppressor":
			scale *= 0.94
		"compensator":
			scale *= 0.82
	match part_id(kind, "underbarrel"):
		"vertical":
			scale *= 0.88
		"angled":
			scale *= 0.94
		"bipod":
			scale *= 0.86
	if part_id(kind, "stock") == "tactical":
		scale *= 0.92
	return scale


func spread_scale(kind: String) -> float:
	var scale := 1.0
	match part_id(kind, "underbarrel"):
		"vertical":
			scale *= 0.88
		"angled":
			scale *= 0.96
	if worn_id(kind, "side") == "laser":
		scale *= 0.94
	return scale


## For the saved build, or for the one given.
func flash_scale(kind: String, build: Dictionary = {}) -> float:
	if kind in SILENCED:
		return 0.16
	match String(build.get("muzzle", worn_id(kind, "muzzle"))):
		"suppressor":
			return 0.16
		"compensator":
			return 1.18
	return 1.0


func suppressed(kind: String, build: Dictionary = {}) -> bool:
	return kind in SILENCED or String(build.get("muzzle", worn_id(kind, "muzzle"))) == "suppressor"


func compensated(kind: String, build: Dictionary = {}) -> bool:
	return String(build.get("muzzle", worn_id(kind, "muzzle"))) == "compensator"


## Share of the bare gunshot radius zombies hear. A suppressor cuts it by about 60%.
func stimuli_scale(kind: String, build: Dictionary = {}) -> float:
	if suppressed(kind, build):
		return 0.40 * Mods.hush(kind)
	if compensated(kind, build):
		return 1.18
	return 1.0


## Shot loudness shift in dB. Compensators bark; suppressors already swap takes.
func report_db(kind: String, build: Dictionary = {}) -> float:
	if compensated(kind, build):
		return 2.4
	return 0.0


## Fit one part and write it to disk. Used by the field benches.
## Save a finish on any live weapon. Bench guns keep it with the rest of the build.
func apply_finish(kind: String, finish: String) -> bool:
	if not can_finish(kind) or not valid_finish(finish):
		return false
	if Career.is_mastery_finish(finish) and not Career.finish_unlocked(kind, finish):
		return false
	if supports(kind):
		return apply_part(kind, "finish", finish)
	_loose[kind] = finish
	if not _write_saved():
		return false
	revision += 1
	changed.emit()
	return true


## Save a finish from the bench at once. Other parts that are not saved yet stay as they are.
func equip_finish(kind: String, finish: String) -> bool:
	var before := current(kind)
	var draft := working(kind)
	var drafted := _drafts.has(kind)
	var done := apply_finish(kind, finish)
	if not supports(kind):
		return done
	if done:
		draft["finish"] = finish
	else:
		_saved[kind] = before
	if drafted and draft != current(kind):
		_drafts[kind] = draft
		changed.emit()
	return done


func apply_part(kind: String, category: String, value: String) -> bool:
	if not supports(kind):
		return false
	var ok := false
	for part in parts(kind, category):
		if String(part["id"]) == value:
			ok = true
			break
	if not ok:
		return false
	var build := current(kind)
	build[category] = value
	_saved[kind] = _validated(kind, build)
	_drafts.erase(kind)
	_sights.erase(kind)
	if not _write_saved():
		return false
	revision += 1
	changed.emit()
	return true


## How the weapon is aimed with these parts, or with its saved ones when none are given.
func sight_def(kind: String, base: Dictionary, build: Dictionary = {}) -> Dictionary:
	if not supports(kind) or base.is_empty():
		return base
	if not build.is_empty():
		return _sight(kind, base, build)
	if not _sights.has(kind):
		_sights[kind] = _sight(kind, base, worn(kind))
	return _sights[kind]


func _sight(kind: String, base: Dictionary, build: Dictionary) -> Dictionary:
	var gun := base.duplicate()
	var socket := Sockets.of(kind)
	var optic := String(build["optic"])
	var k := float(socket["scale"])
	if optic != String(socket["optics"][0]):
		for key: String in ["optic", "glass", "mark", "scope"]:
			gun.erase(key)
		if optic == "iron":
			var top := float(Sockets.rail(kind)[0]) + 0.0330 * k
			gun.merge({"type": "iron", "rear": Vector2(socket["flip"][0], top), "front": Vector2(socket["flip"][1], top), "eye": 0.085, "zoom": 1.30, "time": 0.21}, true)
		else:
			var look: Dictionary = OPTICS[optic]
			var seat := Sockets.seat(kind, optic)
			if optic == "magnifier":
				# The magnifier stands on the back of the rail, with the sight in front of it.
				seat.x = float(Sockets.rail(kind)[1]) + (Attachments.MAGNIFIER_BACK + Attachments.MAGNIFIER_AHEAD) * k
			var span: Vector2 = look["span"]
			var line := float(look["line"]) * k
			gun.merge({"type": look["type"], "rear": seat + Vector2(span.x * k, line), "front": seat + Vector2(span.y * k, line),
				"eye": look["eye"], "zoom": look["zoom"], "optic": [look["model"], seat], "fit": k}, true)
			# A heavy weapon is still slower to raise with a light sight on it.
			gun["time"] = float(look["time"]) * clampf(float(base["time"]) / 0.25, 0.80, 1.35)
			if "stock" not in socket["slots"] and "underbarrel" not in socket["slots"] and (socket.has("mag") or socket.get("pistol", false)):
				gun["eye"] = float(look["eye"]) + 0.060  # a pistol is held at arm's length
			for key: String in ["glass", "mark", "scope"]:
				if look.has(key):
					gun[key] = look[key]
			if socket.get("slide", false):
				gun["on"] = "action"
	if String(build["underbarrel"]) == "angled":
		gun["time"] = float(gun["time"]) * 0.88
	elif String(build["underbarrel"]) == "vertical":
		gun["time"] = float(gun["time"]) * 0.94
	if String(build["stock"]) == "tactical":
		gun["time"] = float(gun["time"]) * 0.94
	if Mods.OPTIC in build.get("mods", []):
		gun["time"] = float(gun["time"]) * Mods.AIM_TIME
		if gun.has("mark"):
			gun["mark"] = [gun["mark"][0], gun["mark"][1], Mods.AMBER]
	return gun


# --- Saved file -------------------------------------------------------------

func reload_saved() -> void:
	_load()
	revision += 1
	changed.emit()


func _load() -> void:
	_saved.clear()
	_drafts.clear()
	_sights.clear()
	_loose.clear()
	var cfg := ConfigFile.new()
	if cfg.load(_path) != OK:
		return
	for section in cfg.get_sections():
		var kind := Weapons.resolve(section)
		# A build for a retired weapon moves to its replacement, unless that has its own.
		if kind != section and (cfg.has_section(kind) or _saved.has(kind) or _loose.has(kind)):
			continue
		var raw := {}
		if Weapons.RETIRED_FINISH.has(section):
			raw["finish"] = Weapons.RETIRED_FINISH[section]
		for key in cfg.get_section_keys(section):
			raw[key] = cfg.get_value(section, key)
		if supports(kind):
			_saved[kind] = _validated(kind, raw)
		elif can_finish(kind):
			var finish := str(raw.get("finish", "standard"))
			_loose[kind] = finish if valid_finish(finish) else "standard"


func _validated(kind: String, raw: Dictionary) -> Dictionary:
	var clean := defaults(kind)
	for category: String in PARTS:
		var value := str(raw.get(category, ""))
		for part in parts(kind, category):
			if String(part["id"]) == value:
				clean[category] = value
	var slot: Variant = raw.get("side_slot", clean["side_slot"])
	if slot is int or slot is float:
		clean["side_slot"] = clampi(int(slot), 0, maxi(0, side_slots(kind) - 1))
	return clean
