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

## Other players are told of a part by its place in its list, so a new one goes to the end.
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
		{"id": "marksman", "label": "MARKSMAN SCOPE", "blurb": "Long zoom, slow raise."},
		{"id": "micro", "label": "MICRO DOT", "blurb": "Tiny dot, fastest raise."},
		{"id": "green_dot", "label": "GREEN DOT", "blurb": "Tube sight, green dot."},
		{"id": "prism", "label": "2.5X PRISM", "blurb": "Short scope, clear view."},
		{"id": "lpvo", "label": "3X LOW POWER SCOPE", "blurb": "Wide tube for middle range."},
		{"id": "long_range", "label": "8X LONG RANGE SCOPE", "blurb": "Longest zoom, slowest raise."},
	],
	"muzzle": [
		{"id": "flash_hider", "label": "STANDARD", "blurb": "The muzzle it ships with."},
		{"id": "suppressor", "label": "SUPPRESSOR", "blurb": "Quiet shot, small flash."},
		{"id": "compensator", "label": "COMPENSATOR", "blurb": "Flatter recoil, big flash."},
		{"id": "short_can", "label": "SHORT SUPPRESSOR", "blurb": "Light can, cuts some noise."},
		{"id": "heavy_can", "label": "HEAVY SUPPRESSOR", "blurb": "Quietest can, slower raise."},
		{"id": "bottle", "label": "BOTTLE SILENCER", "blurb": "A soda bottle and tape. Lasts a few shots."},
		{"id": "brake", "label": "MUZZLE BRAKE", "blurb": "Least kick, loudest blast."},
		{"id": "flash_cone", "label": "FLASH CONE", "blurb": "Hides most of the flash."},
		{"id": "linear", "label": "BLAST CAN", "blurb": "Throws the noise forward."},
		{"id": "choke", "label": "CHOKE TUBE", "blurb": "Tighter pellets."},
		{"id": "breacher", "label": "BREACHER", "blurb": "Toothed end, less kick."},
	],
	"underbarrel": [
		{"id": "bare", "label": "NO GRIP", "blurb": "Clean handguard."},
		{"id": "angled", "label": "ANGLED GRIP", "blurb": "Quicker to the shoulder."},
		{"id": "vertical", "label": "VERTICAL GRIP", "blurb": "Steadier spray."},
		{"id": "bipod", "label": "FOLDING BIPOD", "blurb": "Front weight, less kick."},
		{"id": "stubby", "label": "STUBBY GRIP", "blurb": "Short grip, a bit of both."},
		{"id": "handstop", "label": "HAND STOP", "blurb": "Almost no weight, quick raise."},
		{"id": "skeleton_grip", "label": "SKELETON GRIP", "blurb": "Cut out frame, quick and steady."},
		{"id": "grip_pod", "label": "GRIP POD", "blurb": "Grip with feet. Steady, heavy."},
	],
	"side": [
		{"id": "none", "label": "NONE", "blurb": "Nothing fitted."},
		{"id": "laser", "label": "LASER MODULE", "blurb": "Green beam and dot."},
		{"id": "light", "label": "FLASHLIGHT", "blurb": "White weapon light."},
		{"id": "red_laser", "label": "RED LASER", "blurb": "Small box, red beam."},
		{"id": "mini_light", "label": "MINI LIGHT", "blurb": "Tiny light, quicker raise."},
		{"id": "search_light", "label": "SEARCHLIGHT", "blurb": "Far, narrow beam. Heavy."},
	],
	"magazine": [
		{"id": "standard", "label": "STANDARD MAG", "blurb": "%d rounds."},
		{"id": "window", "label": "WINDOW MAG", "blurb": "%d rounds you can see."},
		{"id": "extended", "label": "EXTENDED MAG", "blurb": "%d rounds, slower reload."},
		{"id": "quick", "label": "QUICK PULL MAG", "blurb": "%d rounds, faster reload."},
		{"id": "short_mag", "label": "SHORT MAG", "blurb": "%d rounds, light and quick."},
		{"id": "coupled", "label": "COUPLED MAGS", "blurb": "%d rounds, fastest reload."},
		{"id": "drum", "label": "DRUM MAG", "blurb": "%d rounds, slow and heavy."},
	],
	"stock": [
		{"id": "standard", "label": "STANDARD", "blurb": "The stock it ships with."},
		{"id": "tactical", "label": "TACTICAL", "blurb": "Cheek pad, less kick."},
		{"id": "light_stock", "label": "LIGHT STOCK", "blurb": "Cut out frame, quick raise."},
		{"id": "marksman_stock", "label": "MARKSMAN STOCK", "blurb": "Heavy and steady."},
		{"id": "wire_stock", "label": "WIRE STOCK", "blurb": "Bent steel rod, quicker still."},
		{"id": "end_cap", "label": "NO STOCK", "blurb": "Quickest raise, hard kick."},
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
const BIPODS := ["svch", "bolt", "cal50", "lmg_tan"]
const DRUMS := ["m4", "ak", "scar", "rattler", "mpx", "mp5"]
const COUPLED := ["m4", "ak", "rattler", "mpx", "mp5"]
const SHORT_MAGS := ["m4", "ak", "rattler", "mpx", "mp5"]
## Ends that only a smoothbore takes, and ends that it does not.
const SHOTGUN_ENDS := ["choke", "breacher"]
const RIFLE_ENDS := ["flash_cone", "linear", "heavy_can"]
## Silencers of every size. The shot sounds and looks quiet with any of them.
const QUIET := ["suppressor", "short_can", "heavy_can", "bottle"]
const LOUD := ["compensator", "brake"]

## What each part does, as shares of what the weapon does without it. `aim` is the time to bring
## the sights up, `noise` how far the shot is heard, `size` the rounds in the magazine.
const EFFECTS := {
	"suppressor": {"recoil": 0.94, "flash": 0.16, "noise": 0.40},
	"compensator": {"recoil": 0.82, "flash": 1.18, "noise": 1.18},
	"short_can": {"recoil": 0.97, "flash": 0.35, "noise": 0.58},
	"heavy_can": {"recoil": 0.90, "flash": 0.10, "noise": 0.30, "aim": 1.12},
	"bottle": {"flash": 0.40, "noise": 0.50, "aim": 1.10},
	"brake": {"recoil": 0.75, "flash": 1.35, "noise": 1.32},
	"flash_cone": {"recoil": 0.97, "flash": 0.30},
	"linear": {"recoil": 0.93, "noise": 0.85},
	"choke": {"spread": 0.80, "recoil": 1.05},
	"breacher": {"recoil": 0.90, "flash": 1.10},
	"vertical": {"recoil": 0.88, "spread": 0.88, "aim": 0.94},
	"angled": {"recoil": 0.94, "spread": 0.96, "aim": 0.88},
	"bipod": {"recoil": 0.86},
	"stubby": {"recoil": 0.92, "spread": 0.93, "aim": 0.92},
	"handstop": {"recoil": 0.98, "aim": 0.85},
	"skeleton_grip": {"recoil": 0.93, "spread": 0.94, "aim": 0.90},
	"grip_pod": {"recoil": 0.84, "spread": 0.86, "aim": 1.06},
	"laser": {"spread": 0.94},
	"red_laser": {"spread": 0.96, "aim": 0.98},
	"mini_light": {"aim": 0.97},
	"search_light": {"aim": 1.05},
	"extended": {"size": 1.40, "reload": 1.08},
	"quick": {"reload": 0.90},
	"short_mag": {"size": 0.67, "reload": 0.88, "aim": 0.90},
	"coupled": {"reload": 0.80, "aim": 1.08},
	"drum": {"size": 1.80, "reload": 1.35, "aim": 1.16},
	"tactical": {"recoil": 0.92, "aim": 0.94},
	"light_stock": {"recoil": 1.03, "aim": 0.87},
	"marksman_stock": {"recoil": 0.86, "spread": 0.94, "aim": 1.08},
	"wire_stock": {"recoil": 1.08, "aim": 0.83},
	"end_cap": {"recoil": 1.20, "spread": 1.10, "aim": 0.76},
}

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
	"long_range": {"model": "optic_long", "line": 0.0345, "span": Vector2(-0.045, 0.345), "eye": 0.090, "zoom": 8.0, "time": 0.48, "type": "scope", "scope": "tree"},
	"green_dot": {"model": "optic_tube", "line": 0.0360, "span": Vector2(0.000, 0.370), "eye": 0.110, "zoom": 1.28, "time": 0.21, "type": "dot",
		"glass": [Vector2(0.0120, 0.0360), 0.0300, 0.0300, 0.0150], "mark": ["dot", 0.0044, Color(0.20, 1.0, 0.25)]},
	# These three are built in weapon_attachments.gd, like the other parts.
	"micro": {"model": "made_micro", "line": 0.0250, "span": Vector2(0.000, 0.330), "eye": 0.115, "zoom": 1.18, "time": 0.17, "type": "dot",
		"glass": [Vector2(0.0060, 0.0250), 0.0200, 0.0176, 0.0060], "mark": ["dot", 0.0052, Color(1.0, 0.06, 0.03)]},
	"prism": {"model": "made_prism", "line": 0.0300, "span": Vector2(-0.046, 0.046), "eye": 0.090, "zoom": 2.5, "time": 0.25, "type": "scope", "scope": "dots"},
	"lpvo": {"model": "made_lpvo", "line": 0.0330, "span": Vector2(-0.105, 0.110), "eye": 0.090, "zoom": 3.0, "time": 0.30, "type": "scope", "scope": "hash"},
}

var revision := 0
var gunsmith_return := "lobby"
## The weapon on the bench, and the one the range hands back afterwards.
var bench := PRIMARY
var _saved := {}
var _drafts := {}
var _sights := {}
## The open world's own builds: what is really bolted to each gun the player carries there, as
## weapon -> part ids. None of it comes from `_saved`, except the finish. See gun_parts.gd.
var field: Dictionary = {}
## Set while the player is out in the open world with their own guns. Matches, the range and
## every other mode use the builds of the menu's Gunsmith.
var in_field := false:
	set(on):
		if in_field != on:
			in_field = on
			_field_changed()
var _field_builds := {}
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
		if part["id"] == Homemade.BOTTLE and not in_field:
			continue  # Nobody tapes one on for a match.
		if _takes(kind, category, String(part["id"])):
			made.append(part)
	return made


func _takes(kind: String, category: String, part: String) -> bool:
	match category:
		"optic":
			var takes: Array = Sockets.of(kind)["optics"]
			return part in takes or Sockets.SEAT_LIKE.get(part, "") in takes
		"muzzle":
			if Sockets.of(kind)["slots"] == Sockets.SHOTGUN and not Sockets.of(kind).get("pistol", false):
				return part not in RIFLE_ENDS
			# On a pistol a long can would be longer than the gun.
			return part not in SHOTGUN_ENDS and (part != "heavy_can" or "underbarrel" in slots(kind))
		"magazine":
			match part:
				"extended", "quick":
					return EXTENDED.has(kind)
				"window":
					return kind in WINDOWED
				"drum":
					return kind in DRUMS
				"coupled":
					return kind in COUPLED
				"short_mag":
					return kind in SHORT_MAGS
		"underbarrel":
			return part != "bipod" or kind in BIPODS
	return true


func defaults(kind: String) -> Dictionary:
	var made := DEFAULTS.duplicate()
	made["optic"] = String(Sockets.of(kind)["optics"][0])
	made["side_slot"] = mini(1, maxi(0, side_slots(kind) - 1))
	return made


## What is on the weapon: the parts it carries out in the open world, and the menu's own build
## of it everywhere else.
func current(kind: String) -> Dictionary:
	return _now(kind).duplicate()


## The build saved in the menu's Gunsmith.
func saved(kind: String) -> Dictionary:
	return (_saved.get(kind, defaults(kind)) as Dictionary).duplicate()


func _now(kind: String) -> Dictionary:
	if not in_field or not supports(kind):
		return _saved[kind] if _saved.has(kind) else defaults(kind)
	if not _field_builds.has(kind):
		_field_builds[kind] = build_with(kind, field.get(kind, []))
	return _field_builds[kind]


## A whole build out of a list of part ids, with the finish saved for the weapon. Whatever does
## not fit is left out.
func build_with(kind: String, ids: Array) -> Dictionary:
	var made := bare(kind)
	for category: String in slots(kind):
		if category != "finish":
			for id: Variant in ids:
				if id is String and _listed(category, id) and _takes(kind, category, id):
					made[category] = id
	var menu := saved(kind)
	made["finish"] = menu["finish"]
	made["side_slot"] = menu["side_slot"]
	return made


## The weapon with nothing bolted on. Where it has irons of its own, those are its sight.
func bare(kind: String) -> Dictionary:
	var made := defaults(kind)
	if "iron" in Sockets.of(kind)["optics"]:
		made["optic"] = "iron"
	return made


func _listed(category: String, id: String) -> bool:
	return PARTS[category].any(func(part: Dictionary) -> bool: return part["id"] == id)


## Another set of parts on a gun in the open world. An empty list leaves it bare.
func set_field(kind: String, ids: Array) -> void:
	if field.has(kind) and field[kind] == ids:
		return
	field[kind] = ids.duplicate()
	_field_changed()


func drop_field(kind: String) -> void:
	if field.erase(kind):
		_field_changed()


func _field_changed() -> void:
	_field_builds.clear()
	_sights.clear()
	revision += 1
	changed.emit()


func working(kind: String) -> Dictionary:
	return (_drafts.get(kind, saved(kind)) as Dictionary).duplicate()


## A weapon whose bench build differs from its saved one, or any weapon.
func unsaved(kind := "") -> bool:
	if kind != "":
		return working(kind) != saved(kind)
	for one: String in _drafts:
		if unsaved(one):
			return true
	return false


func part_id(kind: String, category: String) -> String:
	if not supports(kind):
		return ""
	return String(_now(kind)[category])


## The saved build with any blueprint mods in place of the parts they cover. The mods are the
## open world's alone. Anywhere else this is the saved build.
func worn(kind: String) -> Dictionary:
	return Mods.over(kind, current(kind))


# What others see of it

## The places of a build as they are told to other players, one letter for each. Parts are told by
## their number in PARTS, so new ones go to the end of their list.
const TOLD: Array[String] = ["optic", "muzzle", "underbarrel", "side", "magazine", "stock", "finish"]
const TOLD_MOST := 24


## The weapon as it is carried, in a few letters: its parts, its rail, how worn it is and its mods.
func told(kind: String, wear := 0.0) -> String:
	var build := current(kind) if supports(kind) else {"finish": finish_of(kind)}
	var words := ""
	for category in TOLD:
		words += _letter(PARTS[category].find_custom(func(part: Dictionary) -> bool: return part["id"] == build.get(category, "")))
	words += _letter(int(build.get("side_slot", 0))) + _letter(roundi(clampf(wear, 0.0, 1.0) * 25.0))
	for id: String in Mods.on(kind):
		words += _letter(Mods.ALL.find(id))
	return words


## A build out of what somebody else's game told of it. Whatever makes no sense is as it left the
## factory. A hand weapon has only a finish and mods.
func heard(kind: String, words: Variant) -> Dictionary:
	var letters: String = words if words is String and words.length() <= TOLD_MOST else ""
	var raw := {}
	for i in TOLD.size():
		var at := _number(letters, i)
		if at >= 0 and at < PARTS[TOLD[i]].size():
			raw[TOLD[i]] = PARTS[TOLD[i]][at]["id"]
	var mods: Array[String] = []
	for i in range(TOLD.size() + 2, letters.length()):
		var at := _number(letters, i)
		if at >= 0 and at < Mods.ALL.size() and Mods.ALL[at] not in mods and Mods.fits(kind, Mods.ALL[at]) and not mods.any(Mods.clash.bind(Mods.ALL[at])):
			mods.append(Mods.ALL[at])
	if not supports(kind):
		return {"finish": raw.get("finish", "standard"), "mods": mods}
	if _number(letters, TOLD.size()) >= 0:
		raw["side_slot"] = _number(letters, TOLD.size())
	return Mods.with(kind, _validated(kind, raw), mods)


## How worn it looks, out of the same letters.
static func wear_heard(words: Variant) -> float:
	return clampf(_number(words, TOLD.size() + 1) / 25.0, 0.0, 1.0) if words is String and words.length() <= TOLD_MOST else 0.0


static func _letter(number: int) -> String:
	return char(65 + number) if number >= 0 and number < 26 else "-"


static func _number(letters: String, at: int) -> int:
	return letters.unicode_at(at) - 65 if at < letters.length() and letters[at] >= "A" and letters[at] <= "Z" else -1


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
	_field_changed()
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


## Rounds in a magazine of this sort on this weapon.
func size_with(part: String, base: int) -> int:
	if part == "extended":
		return extended_size(base)
	var size := float((EFFECTS.get(part, {}) as Dictionary).get("size", 1.0))
	return base if size == 1.0 else maxi(2, roundi(base * size))


func mag_size(kind: String, base: int) -> int:
	if Mods.has(kind, Mods.LONG_MAG):
		return maxi(base + 2, roundi(base * Mods.LONG_MAG_SIZE))
	if Mods.has(kind, Mods.DRUM):
		return extended_size(base)
	return size_with(worn_id(kind, "magazine"), base)


func reload_scale(kind: String) -> float:
	if Mods.has(kind, Mods.LONG_MAG):
		return Mods.LONG_MAG_RELOAD
	return effect(kind, "reload", ["magazine"])


const HANDLING := ["muzzle", "underbarrel", "side", "magazine", "stock"]


## One number of EFFECTS over all the parts on the weapon, or over those of the build given.
func effect(kind: String, what: String, places: Array = HANDLING, build: Dictionary = {}) -> float:
	var scale := 1.0
	if build.is_empty() and not supports(kind):
		return scale
	for category: String in places:
		var part := String(build.get(category, "")) if not build.is_empty() else worn_id(kind, category)
		scale *= float((EFFECTS.get(part, {}) as Dictionary).get(what, 1.0))
	return scale


func recoil_scale(kind: String) -> float:
	return Mods.recoil_scale(kind) * effect(kind, "recoil")


func spread_scale(kind: String) -> float:
	return effect(kind, "spread")


## For the saved build, or for the one given.
func flash_scale(kind: String, build: Dictionary = {}) -> float:
	if kind in SILENCED:
		return float(EFFECTS["suppressor"]["flash"])
	return effect(kind, "flash", ["muzzle"], build)


func suppressed(kind: String, build: Dictionary = {}) -> bool:
	return kind in SILENCED or String(build.get("muzzle", worn_id(kind, "muzzle"))) in QUIET


func compensated(kind: String, build: Dictionary = {}) -> bool:
	return String(build.get("muzzle", worn_id(kind, "muzzle"))) in LOUD


## Share of the bare gunshot radius zombies hear. A suppressor cuts it by about 60%.
func stimuli_scale(kind: String, build: Dictionary = {}) -> float:
	var end := float(EFFECTS["suppressor"]["noise"]) if kind in SILENCED else effect(kind, "noise", ["muzzle"], build)
	return end * (Mods.hush(kind) if suppressed(kind, build) else 1.0)


## What is left to multiply once WorldStimuli has counted the shot as quiet, loud or neither.
func hush(kind: String) -> float:
	return stimuli_scale(kind) / (0.40 / Homemade.leak(kind) if suppressed(kind) else (1.18 if compensated(kind) else 1.0))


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
	var before := saved(kind)
	var draft := working(kind)
	var drafted := _drafts.has(kind)
	var done := apply_finish(kind, finish)
	if not supports(kind):
		return done
	if done:
		draft["finish"] = finish
	else:
		_saved[kind] = before
	if drafted and draft != saved(kind):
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
	var build := saved(kind)
	build[category] = value
	_saved[kind] = _validated(kind, build)
	_drafts.erase(kind)
	_field_builds.erase(kind)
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
	gun["time"] = float(gun["time"]) * effect(kind, "aim", HANDLING, build)
	if Mods.OPTIC in build.get("mods", []):
		gun["time"] = float(gun["time"]) * Mods.AIM_TIME
		if gun.has("mark"):
			gun["mark"] = [gun["mark"][0], gun["mark"][1], Mods.AMBER]
	return gun


# --- Saved file -------------------------------------------------------------

func reload_saved() -> void:
	_load()
	_field_changed()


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
