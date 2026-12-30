extends RefCounted
## The numbers that decide how moving, aiming and shooting feel, for the sliders of the motion gym.
##
## Each one lives where it always did, as a `static var` in the script that uses it, and the game
## only ever reads it. The gym is the one place that writes them, and `leave` puts the real ones
## back. What was tuned is kept in a file of its own, and `as_text` is what goes back into the
## source with scripts/apply-feel.py.

const QuietSave := preload("res://scripts/quiet_save.gd")
const HandlingScript := preload("res://scripts/weapon_handling.gd")
const SAVED := "user://gym_feel.cfg"
const TITLE := "XENIA FEEL"
const NEAR := 0.00001

const FILES := {
	"player.gd": preload("res://scripts/player.gd"),
	"player_movement_tech.gd": preload("res://scripts/player_movement_tech.gd"),
	"orbit_camera.gd": preload("res://scripts/orbit_camera.gd"),
	"view_punch.gd": preload("res://scripts/view_punch.gd"),
	"weapon_sights.gd": preload("res://scripts/weapon_sights.gd"),
	"mockup_human.gd": preload("res://scripts/mockup_human.gd"),
}

## [what it is called, file, name there, least, most, step, unit]
const GROUPS := {
	"Moving": [
		["Walk speed", "player.gd", "WALK_SPEED", 1.5, 7.0, 0.1, "m/s"],
		["Sprint speed", "player.gd", "SPRINT_SPEED", 4.0, 12.0, 0.1, "m/s"],
		["Tactical sprint speed", "player.gd", "TAC_SPRINT_SPEED", 5.0, 16.0, 0.1, "m/s"],
		["Tactical sprint lasts", "player.gd", "TAC_SPRINT_TIME", 1.0, 10.0, 0.1, "s"],
		["Crouch speed", "player.gd", "CROUCH_SPEED", 0.6, 4.0, 0.1, "m/s"],
		["Speeding up", "player.gd", "ACCEL", 6.0, 120.0, 1.0, "m/s²"],
		["Stopping", "player.gd", "DECEL", 6.0, 120.0, 1.0, "m/s²"],
		["Turning around", "player.gd", "TURN_ACCEL", 6.0, 140.0, 1.0, "m/s²"],
		["Steering in the air", "player.gd", "AIR_ACCEL", 0.0, 60.0, 1.0, "m/s²"],
		["Jump strength", "player.gd", "JUMP_VELOCITY", 3.0, 14.0, 0.1, "m/s"],
		["Gravity", "player.gd", "GRAVITY", 6.0, 40.0, 0.1, "m/s²"],
		["Pull on the way down", "player.gd", "FALL_PULL", 0.5, 2.5, 0.05, "x gravity"],
		["Jump pressed early", "player.gd", "JUMP_EARLY", 0.0, 0.4, 0.01, "s"],
		["Jump pressed late", "player.gd", "JUMP_LATE", 0.0, 0.4, 0.01, "s"],
	],
	"Slides": [
		["Speed needed to slide", "player_movement_tech.gd", "SLIDE_MIN_SPEED", 2.0, 9.0, 0.1, "m/s"],
		["How far a slide carries", "player_movement_tech.gd", "SLIDE_TIME_FLAT", 0.3, 2.5, 0.02, "s"],
		["Speed a slide ends at", "player_movement_tech.gd", "SLIDE_END_SPEED", 0.5, 5.0, 0.05, "m/s"],
		["Dive height", "player_movement_tech.gd", "DIVE_UP", 0.5, 6.0, 0.05, "m/s"],
		["Dive hang", "player_movement_tech.gd", "DIVE_GRAVITY", 0.3, 1.5, 0.01, "x gravity"],
		["Skid after a dive", "player_movement_tech.gd", "DIVE_SKID", 0.1, 1.5, 0.02, "s"],
	],
	"Camera": [
		["Distance", "orbit_camera.gd", "DISTANCE", 1.2, 5.0, 0.02, "m"],
		["Height", "orbit_camera.gd", "HEIGHT", 1.2, 2.2, 0.01, "m"],
		["Shoulder", "orbit_camera.gd", "SHOULDER", 0.0, 1.6, 0.01, "m"],
		["Distance when aiming", "orbit_camera.gd", "AIM_DISTANCE", 0.8, 3.5, 0.02, "m"],
		["Shoulder when aiming", "orbit_camera.gd", "AIM_SHOULDER", 0.0, 1.6, 0.01, "m"],
		["Follows sideways", "orbit_camera.gd", "FOLLOW_FLAT", 4.0, 80.0, 1.0, ""],
		["Follows up and down", "orbit_camera.gd", "FOLLOW_UP", 2.0, 60.0, 1.0, ""],
		["Comes in to aim", "orbit_camera.gd", "AIM_LAG", 2.0, 40.0, 0.5, ""],
		["Dips in a crouch", "orbit_camera.gd", "CROUCH_DROP", 0.0, 0.8, 0.01, "m"],
		["Settles after a landing", "orbit_camera.gd", "LANDING_SETTLE", 0.1, 1.0, 0.01, "s"],
		["View in a sprint", "orbit_camera.gd", "SPRINT_FOV", 80.0, 100.0, 0.5, "°"],
		["View in a tactical sprint", "orbit_camera.gd", "TAC_SPRINT_FOV", 80.0, 110.0, 0.5, "°"],
	],
	"Body": [
		["Blend between moves", "mockup_human.gd", "BLEND_TIME", 0.02, 0.6, 0.01, "s"],
		["Into and out of a crouch", "mockup_human.gd", "CROUCH_TIME", 0.05, 0.8, 0.01, "s"],
		["Settling into a stand", "mockup_human.gd", "STAND_TIME", 0.05, 0.8, 0.01, "s"],
		["Landing", "mockup_human.gd", "PLAYER_LAND_TIME", 0.13, 0.8, 0.01, "s"],
		["Gun up and down", "mockup_human.gd", "CARRY_TIME", 0.05, 0.8, 0.01, "s"],
		["Changing guns", "mockup_human.gd", "SWAP_FADE", 0.04, 0.6, 0.01, "s"],
		["Hips bounce", "mockup_human.gd", "HIP_BOB", 0.0, 1.2, 0.01, "x"],
		["Lean into hills", "mockup_human.gd", "HILL_LEAN", 0.0, 0.8, 0.01, "rad"],
	],
}

## The same for every gun.
const ALL_GUNS := [
	["Bringing up the sights", "weapon_sights.gd", "RAISE_PACE", 0.2, 2.0, 0.01, "x"],
	["Jolt of the view", "view_punch.gd", "PER_KICK", 0.0, 90.0, 1.0, "x"],
]
## For the gun in hand: a text key is in weapons.gd, and a number is a place in RECOIL of weapon_handling.gd.
const ONE_GUN := [
	["Aim climbs", "recoil", 0.0, 0.25, 0.001, "rad"],
	["Aim comes back", "recover", 1.0, 25.0, 0.1, ""],
	["Bullet spread", "spread", 0.0, 0.12, 0.001, ""],
	["Shots a minute", "rpm", 30.0, 1400.0, 5.0, ""],
	["Gun pushes back", 0, 0.0, 0.2, 0.001, "m"],
	["Muzzle rises", 1, 0.0, 0.5, 0.001, "rad"],
	["Gun rolls", 2, 0.0, 0.2, 0.001, "rad"],
	["Gun settles", 3, 0.04, 1.0, 0.01, "s"],
]

## What the game really has, by id, for everything that a slider has touched. An id is a file and a name.
static var _real: Dictionary[String, float] = {}
static var _tuned: Dictionary[String, float] = {}
static var comparing := false


static func id_of(row: Array) -> String:
	return "%s %s" % [row[1], row[2]]


static func gun_id(kind: String, key: Variant) -> String:
	return "weapon_handling.gd %s RECOIL[%d]" % [kind, key] if key is int else "weapons.gd %s %s" % [kind, key]


## The rows that this gun has a number for, as [label, id, least, most, step, unit].
static func gun_rows(kind: String) -> Array:
	var rows := []
	for row: Array in ONE_GUN:
		var id := gun_id(kind, row[1])
		if known(id):
			rows.append([row[0], id, row[2], row[3], row[4], row[5]])
	return rows


static func known(id: String) -> bool:
	return read(id) != INF


## What the game uses now. INF if there is no such number.
static func read(id: String) -> float:
	var words := id.split(" ")
	if words.size() == 2 and FILES.has(words[0]):
		var found: Variant = FILES[words[0]].get(words[1])
		return float(found) if found is float else INF
	if words.size() != 3:
		return INF
	if words[0] == "weapons.gd" and Weapons.DEFS.has(words[1]):
		return float(Weapons.DEFS[words[1]].get(words[2], INF))
	if words[0] == "weapon_handling.gd" and HandlingScript.RECOIL.has(words[1]):
		return float(HandlingScript.RECOIL[words[1]][int(words[2])])
	return INF


static func _write(id: String, value: float) -> void:
	var words := id.split(" ")
	if words.size() == 2:
		FILES[words[0]].set(words[1], value)
	elif words[0] == "weapons.gd":
		Weapons.DEFS[words[1]][words[2]] = value
	else:
		HandlingScript.RECOIL[words[1]][int(words[2])] = value


static func real(id: String) -> float:
	return _real.get(id, read(id))


## What the slider says, which is not in use while comparing.
static func value(id: String) -> float:
	return _tuned.get(id, real(id))


static func changed(id: String) -> bool:
	return _tuned.has(id)


static func count() -> int:
	return _tuned.size()


static func tune(id: String, to: float) -> void:
	if not known(id):
		return
	if not _real.has(id):
		_real[id] = read(id)
	if absf(to - _real[id]) < NEAR:
		_tuned.erase(id)
	else:
		_tuned[id] = to
	_write(id, _real[id] if comparing else value(id))


static func reset(id: String) -> void:
	tune(id, real(id))


static func reset_all() -> void:
	for id: String in _tuned.keys():
		reset(id)


## The real game's feel for a moment, without losing what was tuned.
static func compare(on: bool) -> void:
	comparing = on
	for id: String in _tuned:
		_write(id, _real[id] if on else _tuned[id])


## Into the gym: what was tuned last time counts again.
static func enter() -> void:
	comparing = false
	var file := ConfigFile.new()
	if file.load(SAVED) != OK or not file.has_section("tuned"):
		return
	for id: String in file.get_section_keys("tuned"):
		var kept: Variant = file.get_value("tuned", id)
		if (kept is float or kept is int) and is_finite(kept):
			tune(id, kept)


static func save() -> void:
	var file := ConfigFile.new()
	for id: String in _tuned:
		file.set_value("tuned", id, _tuned[id])
	QuietSave.put(SAVED, file.encode_to_text())


## Out of the gym: the rest of the game never sees any of it.
static func leave() -> void:
	save()
	for id: String in _real:
		_write(id, _real[id])
	_real.clear()
	_tuned.clear()
	comparing = false


## One line for each number that was changed, for scripts/apply-feel.py.
static func as_text() -> String:
	var lines := [TITLE]
	var ids := _tuned.keys()
	ids.sort()
	for id: String in ids:
		lines.append("%s %s -> %s" % [id, short(_real[id]), short(_tuned[id])])
	return "\n".join(lines)


static func short(number: float) -> String:
	return String.num(snappedf(number, 0.0001), 4)
