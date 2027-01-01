class_name Rounds
extends RefCounted
## What each gun shoots and how that flies: the cartridge, how fast it leaves this barrel, and
## where the sights are set. Air slows a round by the standard G1 drag curve and the round's own
## ballistic coefficient, so speed, drop and energy at any distance follow from these figures.
##
## Another kind of ammunition is one more row in LOADS, and a gun names the one it is loaded with.

const AIR := 1.225  # Kilograms in a cubic metre.
const SECTIONAL := 703.07  # A coefficient in pounds per square inch, in kilograms per square metre.
const SOUND := 343.0  # Metres a second.
const GRAVITY := 9.81
const LONGEST := 2.5  # Seconds in the air. Far beyond what anybody sees land.
const LOW := 0.5
const SPENT := 0.06  # Share of its energy below which a round hurts nobody.

# For the motion gym.
static var SPEED := 1.0
static var DROP := 1.0
static var FADE := 1.0  # How much the air takes.

## bc: G1 ballistic coefficient. near: a gun does its full damage up to here, in
## metres, and loses energy from there on.
const LOADS := {
	"22lr": {"bc": 0.138, "near": 25.0},
	"4.6x30": {"bc": 0.145, "near": 25.0},
	"9mm": {"bc": 0.149, "near": 25.0},
	"45acp": {"bc": 0.195, "near": 25.0},
	"357": {"bc": 0.206, "near": 25.0},
	"50ae": {"bc": 0.120, "near": 25.0},
	"5.56": {"bc": 0.304, "near": 25.0},
	"300blk": {"bc": 0.290, "near": 25.0},
	"300sub": {"bc": 0.629, "near": 25.0},
	"7.62x39": {"bc": 0.275, "near": 25.0},
	"9x39": {"bc": 0.430, "near": 25.0},
	"30-30": {"bc": 0.193, "near": 25.0},
	"7.62x51": {"bc": 0.393, "near": 25.0},
	"277": {"bc": 0.475, "near": 25.0},
	"7.62x54": {"bc": 0.411, "near": 25.0},
	"30-06": {"bc": 0.480, "near": 25.0},
	"50bmg": {"bc": 0.670, "near": 25.0},
	"buck": {"bc": 0.047, "near": 8.0},
	"slug": {"bc": 0.109, "near": 25.0},
}

## load, metres a second at the muzzle, and the distance in metres that the sights are set for.
const GUNS := {
	"glock": ["9mm", 375.0, 25.0], "m18": ["9mm", 360.0, 25.0], "staccato": ["9mm", 372.0, 25.0],
	"m1911": ["45acp", 253.0, 25.0], "deagle": ["50ae", 450.0, 25.0], "revolver": ["357", 381.0, 25.0],
	"uzi": ["9mm", 400.0, 50.0], "mp5": ["9mm", 400.0, 50.0], "mpx": ["9mm", 395.0, 50.0], "mp9": ["9mm", 380.0, 50.0],
	"mp7": ["4.6x30", 720.0, 50.0], "ruger22": ["22lr", 375.0, 50.0],
	"m4": ["5.56", 880.0, 100.0], "aug": ["5.56", 940.0, 100.0], "tavor": ["5.56", 900.0, 100.0],
	"galil": ["5.56", 860.0, 100.0], "mini14": ["5.56", 925.0, 100.0], "lmg_tan": ["5.56", 905.0, 100.0],
	"rattler": ["300blk", 590.0, 50.0], "honeybadger": ["300sub", 310.0, 50.0],
	"ak": ["7.62x39", 715.0, 100.0], "vss": ["9x39", 290.0, 50.0],
	"scar": ["7.62x51", 790.0, 100.0], "mcx_spear": ["277", 880.0, 100.0],
	"lever3030": ["30-30", 728.0, 100.0], "svch": ["7.62x54", 830.0, 100.0],
	"bolt": ["30-06", 840.0, 150.0], "cal50": ["50bmg", 880.0, 200.0],
	"mossberg": ["buck", 400.0, 20.0], "ksg": ["buck", 395.0, 20.0], "mac1014": ["buck", 400.0, 20.0],
	"spas12": ["buck", 400.0, 20.0], "sawed_off": ["buck", 350.0, 20.0], "pipe_shotgun": ["buck", 310.0, 15.0],
}
## Arrows and bolts fly by crossbow_bolt.gd. This is for whoever only asks how fast they are.
const STRUNG := {"bow": 62.0, "crossbow": 68.0}
const SLUG := ["slug", 475.0, 50.0]
const UNKNOWN := ["5.56", 880.0, 100.0]  # For a gun nobody has given a round yet.

## The G1 curve: how hard the air holds, by how many times the speed of sound it goes.
const MACH: Array[float] = [0.0, 0.5, 0.7, 0.8, 0.9, 0.95, 1.0, 1.05, 1.1, 1.2, 1.4, 1.6, 1.8, 2.0, 2.5, 3.0, 4.0]
const HOLDS: Array[float] = [0.263, 0.203, 0.217, 0.255, 0.342, 0.408, 0.481, 0.543, 0.588, 0.639, 0.663, 0.655, 0.634, 0.609, 0.556, 0.521, 0.501]

static var _paths := {}
static var _tuned := Vector3.ONE


## The round in a gun. `slug` for the one that holds both kinds.
static func of(weapon: String, slug := false) -> Array:
	return SLUG if slug else GUNS.get(weapon, UNKNOWN)


static func shoots(weapon: String) -> bool:
	return GUNS.has(weapon)


static func muzzle_speed(load: Array) -> float:
	return float(load[1]) * SPEED


static func grip(mach: float) -> float:
	for i in range(1, MACH.size()):
		if mach < MACH[i]:
			return lerpf(HOLDS[i - 1], HOLDS[i], (mach - MACH[i - 1]) / (MACH[i] - MACH[i - 1]))
	return HOLDS[-1]


## Metres a second that the air takes off this round in one second, at this speed.
static func slowing(load: Array, speed: float) -> float:
	return AIR * speed * speed * grip(speed / SOUND) * (PI / 8.0) / (float(LOADS[load[0]]["bc"]) * SECTIONAL) * FADE


## A row for every metre that a level shot goes: [speed, metres fallen, seconds]. Worked out once.
static func path(load: Array) -> Array[PackedFloat32Array]:
	var tuned := Vector3(SPEED, DROP, FADE)
	if tuned != _tuned:
		_tuned = tuned
		_paths.clear()
	if not _paths.has(load):
		var speeds := PackedFloat32Array()
		var falls := PackedFloat32Array()
		var times := PackedFloat32Array()
		var speed := muzzle_speed(load)
		var fell := 0.0
		var sinks := 0.0
		var clock := 0.0
		var least := speed * speed * SPENT
		while clock < LONGEST and speed * speed > least:
			speeds.append(speed)
			falls.append(fell)
			times.append(clock)
			var step := 1.0 / speed
			fell += sinks * step + 0.5 * GRAVITY * DROP * step * step
			sinks += GRAVITY * DROP * step
			sinks -= sinks * slowing(load, speed) / speed * step
			speed -= slowing(load, speed) * step
			clock += step
		_paths[load] = [speeds, falls, times] as Array[PackedFloat32Array]
	return _paths[load]


static func _read(row: PackedFloat32Array, away: float) -> float:
	var at := clampf(away, 0.0, row.size() - 1.0)
	var i := int(at)
	return row[i] if i + 1 >= row.size() else lerpf(row[i], row[i + 1], at - i)


static func speed_at(load: Array, away: float) -> float:
	return _read(path(load)[0], away)


static func time_to(load: Array, away: float) -> float:
	return _read(path(load)[2], away)


## How far off the line of the sights it is here: above it is more than 0.
static func rise_at(load: Array, away: float) -> float:
	return away * lift(load) - _read(path(load)[1], away)


## How much the barrel points up for the sights to be right at the distance they are set for.
static func lift(load: Array) -> float:
	var zero := float(load[2])
	return _read(path(load)[1], zero) / zero


## Share of a gun's damage that is left at this speed.
static func power(load: Array, speed: float) -> float:
	var full := speed_at(load, float(LOADS[load[0]]["near"]))
	return clampf(speed * speed / (full * full), 0.0, 1.0)


## How far a gun is good for, in metres: to where a hit does half its damage, where what was aimed
## at the chest goes into the legs, or where half the pellets go past a body.
static func reach(weapon: String) -> float:
	var load := of(weapon)
	var speeds := path(load)[0]
	var away := 0
	while away < speeds.size() - 1 and power(load, speeds[away]) > 0.5 and rise_at(load, away) > -LOW:
		away += 1
	var gun := Weapons.spec(weapon)
	return minf(away, 1.0 / float(gun["spread"])) if int(gun.get("pellets", 1)) > 1 else float(away)
