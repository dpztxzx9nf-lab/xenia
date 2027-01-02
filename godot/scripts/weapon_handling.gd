extends RefCounted
class_name WeaponHandling

# How each weapon moves in the hands: what slides when it fires, how it is reloaded,
# how hard it pushes, and which sound goes with each contact.
# The body, the first-person view and the audio all read the same timings from here.
#
# Points are in the model's own space: X along the barrel, Y up, +Z the gun's right side.
# Reload times run from 0 to 1 over the length of that reload, which its plan gives in seconds.

## How far each weapon's moving parts travel. What happens in a reload is in reload_plans.gd.
## finish: what chambers the next round. tap (left palm on the bolt catch), tug (a short pull on
##   the charging handle lets the bolt go), handle (a full pull on it), right (right hand on the
##   bolt), port (a shell dropped in the open port, then the release), bolt (lift, pull, push,
##   close), pump, slide and rack (left hand over the slide).
const DEFS := {
	"m4": {"finish": "tap", "travel": 0.062},
	"ak": {"finish": "right", "travel": 0.085},
	"scar": {"finish": "tap", "travel": 0.080},
	"rattler": {"finish": "tap", "travel": 0.055, "pull": 0.070},
	"uzi": {"finish": "handle", "travel": 0.090, "pull": 0.090, "open_bolt": true},
	"mpx": {"finish": "tug", "travel": 0.050, "pull": 0.075},
	"mp5": {"finish": "handle", "travel": 0.040, "pull": 0.046},
	"aug": {"finish": "tug", "travel": 0.055, "pull": 0.050},
	"tavor": {"finish": "tug", "travel": 0.042, "pull": 0.060},
	"mp7": {"finish": "tug", "travel": 0.045, "pull": 0.055},
	"m18": {"finish": "slide", "travel": 0.070},
	"spas12": {"finish": "port", "travel": 0.070},
	"ruger22": {"finish": "right", "travel": 0.046},
	"mini14": {"finish": "right", "travel": 0.058},
	"lever3030": {"finish": "pump", "travel": 0.064, "slide": 0.0, "lever": Vector3(0.118, 0.008, 0.0), "hammer": Vector3(0.027, 0.048, 0.0)},
	"m1911": {"finish": "slide", "travel": 0.072},
	"honeybadger": {"finish": "tap", "travel": 0.058, "pull": 0.070},
	"galil": {"finish": "handle", "travel": 0.076, "pull": 0.082},
	"mp9": {"finish": "tug", "travel": 0.044, "pull": 0.050},
	"staccato": {"finish": "slide", "travel": 0.070},
	"mcx_spear": {"finish": "tap", "travel": 0.064, "pull": 0.070},
	"vss": {"finish": "bolt", "travel": 0.060},
	"ksg": {"finish": "pump", "travel": 0.075, "slide": 0.075},
	"m79": {"finish": "none", "travel": 0.0},
	"mgl": {"finish": "none", "travel": 0.0},
	"svch": {"finish": "tap", "travel": 0.080},
	"cal50": {"finish": "right", "travel": 0.105},
	"bolt": {"finish": "bolt", "travel": 0.100, "axis": Vector2(0.055, 0.0)},
	"lmg_tan": {"finish": "none", "travel": 0.0, "pull": 0.075, "cover": Vector3(0.290, 0.196, 0.0)},
	"mossberg": {"finish": "pump", "travel": 0.075, "slide": 0.085},
	"mac1014": {"finish": "port", "travel": 0.075},
	"sawed_off": {"finish": "pump", "travel": 0.075, "slide": 0.080},
	"pipe_shotgun": {"finish": "none", "travel": 0.0},
	"rpg": {"finish": "none", "travel": 0.0, "back": 0.22},
	"chainsaw": {"finish": "none", "travel": 0.0},
	"flamethrower": {"finish": "none", "travel": 0.0},
	"glock": {"finish": "slide", "travel": 0.078},
	"deagle": {"finish": "rack", "travel": 0.095},
	"revolver": {"finish": "none", "travel": 0.0},
	"bow": {"finish": "none", "travel": 0.0},
	"crossbow": {"finish": "none", "travel": 0.0},
}

## Where the empty case leaves, and its size in metres: radius, length, and whether it is a shotgun shell.
const PORTS := {
	"ak": [Vector3(0.115, 0.083, 0.018), 0.0056, 0.039, false], "m4": [Vector3(0.088, 0.170, 0.018), 0.0048, 0.045, false],
	"scar": [Vector3(0.158, 0.178, 0.020), 0.0060, 0.051, false],
	"rattler": [Vector3(0.150, 0.130, 0.020), 0.0050, 0.035, false], "uzi": [Vector3(0.008, 0.166, 0.022), 0.0049, 0.019, false],
	"mpx": [Vector3(0.188, 0.188, 0.020), 0.0049, 0.019, false], "glock": [Vector3(0.132, 0.196, 0.022), 0.0049, 0.019, false],
	"mp5": [Vector3(0.112, 0.184, 0.020), 0.0049, 0.019, false], "aug": [Vector3(-0.119, 0.151, 0.026), 0.0048, 0.045, false],
	"tavor": [Vector3(-0.250, 0.110, 0.024), 0.0048, 0.045, false], "mp7": [Vector3(-0.023, 0.091, 0.024), 0.0039, 0.030, false],
	"m18": [Vector3(0.117, 0.190, 0.022), 0.0049, 0.019, false], "spas12": [Vector3(0.228, 0.132, 0.024), 0.0102, 0.058, true],
	"ruger22": [Vector3(0.126, 0.055, 0.018), 0.0029, 0.015, false], "mini14": [Vector3(0.124, 0.062, 0.020), 0.0048, 0.045, false],
	"lever3030": [Vector3(0.112, 0.060, 0.020), 0.0060, 0.052, false], "m1911": [Vector3(0.108, 0.192, 0.022), 0.0060, 0.023, false],
	"honeybadger": [Vector3(0.088, 0.170, 0.018), 0.0050, 0.035, false], "galil": [Vector3(0.115, 0.082, 0.020), 0.0048, 0.045, false],
	"mp9": [Vector3(0.076, 0.079, 0.024), 0.0049, 0.019, false], "staccato": [Vector3(0.106, 0.192, 0.022), 0.0049, 0.019, false],
	"mcx_spear": [Vector3(0.088, 0.170, 0.018), 0.0060, 0.051, false], "vss": [Vector3(0.097, 0.076, 0.020), 0.0056, 0.039, false],
	"ksg": [Vector3(-0.180, 0.050, 0.000), 0.0102, 0.058, true],
	"m79": [Vector3(0.090, 0.095, 0.010), 0.0198, 0.046, false], "mgl": [Vector3(0.090, 0.190, -0.070), 0.0198, 0.046, false],
	"deagle": [Vector3(0.082, 0.226, 0.024), 0.0069, 0.033, false],
	"svch": [Vector3(0.118, 0.094, 0.020), 0.0060, 0.051, false],
	"bolt": [Vector3(0.105, 0.058, 0.018), 0.0060, 0.063, false],
	"revolver": [Vector3(0.020, 0.048, -0.030), 0.0056, 0.034, false],
	"cal50": [Vector3(0.132, 0.104, 0.024), 0.0102, 0.099, false], "lmg_tan": [Vector3(0.200, 0.120, 0.036), 0.0048, 0.045, false],
	"mossberg": [Vector3(0.136, 0.053, 0.020), 0.0102, 0.058, true],
	"mac1014": [Vector3(0.230, 0.132, 0.022), 0.0102, 0.058, true],
	"sawed_off": [Vector3(0.242, 0.052, 0.022), 0.0102, 0.058, true],
	"pipe_shotgun": [Vector3(0.090, 0.090, 0.010), 0.0105, 0.060, true],
}

## Push straight back (metres), muzzle rise (radians), roll (radians), and seconds to settle.
static var RECOIL := {
	"ak": [0.030, 0.034, 0.030, 0.15], "m4": [0.018, 0.018, 0.014, 0.11], "scar": [0.032, 0.030, 0.016, 0.15],
	"rattler": [0.018, 0.026, 0.022, 0.10], "uzi": [0.014, 0.022, 0.026, 0.10],
	"mpx": [0.011, 0.013, 0.012, 0.09], "mp5": [0.010, 0.014, 0.014, 0.09], "aug": [0.017, 0.017, 0.013, 0.11],
	"tavor": [0.018, 0.018, 0.013, 0.11], "mp7": [0.009, 0.012, 0.015, 0.08], "m18": [0.021, 0.078, 0.028, 0.15],
	"spas12": [0.056, 0.074, 0.024, 0.25],
	"ruger22": [0.006, 0.008, 0.007, 0.09], "mini14": [0.026, 0.030, 0.016, 0.16],
	"lever3030": [0.046, 0.062, 0.022, 0.29], "m1911": [0.030, 0.135, 0.036, 0.20],
	"honeybadger": [0.015, 0.017, 0.013, 0.10], "galil": [0.022, 0.022, 0.020, 0.13],
	"mp9": [0.011, 0.018, 0.020, 0.08], "staccato": [0.018, 0.066, 0.022, 0.13],
	"mcx_spear": [0.036, 0.036, 0.020, 0.18], "vss": [0.024, 0.030, 0.014, 0.13], "ksg": [0.060, 0.080, 0.022, 0.28],
	"m79": [0.050, 0.085, 0.030, 0.34], "mgl": [0.042, 0.062, 0.026, 0.32], "glock": [0.022, 0.085, 0.030, 0.15],
	"deagle": [0.045, 0.230, 0.050, 0.27], "svch": [0.036, 0.048, 0.016, 0.21],
	"bolt": [0.054, 0.070, 0.026, 0.33], "cal50": [0.080, 0.082, 0.022, 0.32], "lmg_tan": [0.016, 0.012, 0.014, 0.11],
	"mossberg": [0.066, 0.090, 0.026, 0.30],
	"mac1014": [0.050, 0.068, 0.022, 0.23], "sawed_off": [0.072, 0.190, 0.060, 0.36], "pipe_shotgun": [0.074, 0.150, 0.066, 0.38], "rpg": [0.018, 0.045, 0.030, 0.50],
	"chainsaw": [0.0, 0.0, 0.0, 0.1], "flamethrower": [0.002, 0.002, 0.002, 0.1],
	"revolver": [0.040, 0.250, 0.040, 0.26], "bow": [0.010, 0.012, 0.008, 0.16], "crossbow": [0.016, 0.022, 0.012, 0.20],
}

const LIFT := -1.12
## Seen from outside the gun comes back level with hardly a dip, so the arms never wobble.
const BODY_DAMP := 0.80
const BOLT_START := 0.12
const BOLT_END := 0.95

static var _plans := {}


## Everything that happens in one reload (see reload_plans.gd). dry means it was fired empty.
## `rounds` is how many go in, for guns that are loaded one at a time; 0 fills an empty one.
static func plan(kind: String, dry: bool, rounds: int = 0) -> Dictionary:
	if not loads_singly(kind):
		rounds = 0
	elif rounds <= 0:
		rounds = int(Weapons.spec(kind)["mag"])
	var key := "%s%s%d" % [kind, "!" if dry else "", rounds]
	if not _plans.has(key):
		_plans[key] = ReloadPlans.new().build(kind, dry, rounds)
	return _plans[key]


## How long that takes, before any upgrade.
static func reload_seconds(kind: String, dry: bool, rounds: int = 0) -> float:
	return float(plan(kind, dry, rounds)["seconds"]) if DEFS.has(kind) else 1.0


## Shell by shell or round by round, so the reload is as long as what is missing and can be stopped.
static func loads_singly(kind: String) -> bool:
	return kind in ["mossberg", "ksg", "mac1014", "spas12", "sawed_off", "bolt", "mgl", "lever3030"]


## The bolt or slide stays back once the last round is gone.
static func locks_open(kind: String) -> bool:
	return String(DEFS.get(kind, {}).get("finish", "")) in ["tap", "slide", "rack", "tug", "port"]


## Sounds after a shot, in seconds from the trigger.
static func cycle_cues(kind: String) -> Array:
	var length := Weapons.cycle_time(kind)
	match String(Weapons.spec(kind).get("mode", "")):
		"bolt":
			return [[length * 0.26, "bolt_open"], [length * 0.55, "bolt_close"]]
		"pump" when DEFS[kind]["finish"] == "pump":
			return [[length * 0.24, "pump_back"], [length * 0.47, "pump_forward"]]
	return []


## When the case leaves, in seconds from the trigger.
static func eject_delay(kind: String) -> float:
	var length := Weapons.cycle_time(kind)
	match String(Weapons.spec(kind).get("mode", "")):
		"bolt":
			return length * 0.46
		"pump":
			return length * 0.36
		"auto", "semi":
			# As the bolt or slide nears the end of its travel, not before it has moved.
			return _open_time(length) * 0.78
	return 0.0


# How long a self-loading action takes to come fully back.
static func _open_time(length: float) -> float:
	return minf(length * 0.32, 0.030)


## Where the moving parts are after a shot. All values run from 0 (closed) to 1 (fully back).
static func cycle(kind: String, elapsed: float) -> Dictionary:
	var state := {"action": 0.0, "lift": 0.0, "pump": 0.0, "right": 0.0}
	var length := Weapons.cycle_time(kind)
	if elapsed < 0.0 or elapsed > length:
		return state
	var u := elapsed / length
	match String(Weapons.spec(kind).get("mode", "")):
		"bolt":
			state["right"] = smoothstep(BOLT_START, 0.26, u) * (1.0 - smoothstep(0.80, BOLT_END, u))
			state["lift"] = smoothstep(0.26, 0.34, u) * (1.0 - smoothstep(0.68, 0.76, u))
			state["action"] = smoothstep(0.34, 0.47, u) * (1.0 - smoothstep(0.54, 0.68, u))
		"pump":
			state["pump"] = smoothstep(0.24, 0.38, u) * (1.0 - smoothstep(0.46, 0.60, u))
			state["action"] = state["pump"]
		"auto", "semi":
			var open := _open_time(length)
			var shut := minf(length * 0.82, 0.095)
			state["action"] = smoothstep(0.0, open, elapsed) * (1.0 - smoothstep(open * 1.25, shut, elapsed))
	return state


## Width of the muzzle flash in metres. The harder a gun pushes, the more powder is burning.
static func flash_size(kind: String) -> float:
	return 0.13 + 2.6 * float(RECOIL.get(kind, [0.02])[0])


## Recoil at this moment: [push back, muzzle rise, roll].
static func recoil(kind: String, elapsed: float) -> Vector3:
	var gun: Array = RECOIL.get(kind, [0.02, 0.02, 0.0, 0.12])
	if elapsed < 0.0 or elapsed > float(gun[3]) * 3.0:
		return Vector3.ZERO
	# A sharp hit and a quick return. The push peaks first and the muzzle climbs just after it.
	var settle := float(gun[3])
	var push := _spring(elapsed, settle * 0.18, BODY_DAMP)
	var rise := _spring(elapsed, settle * 0.24, BODY_DAMP)
	return Vector3(float(gun[0]) * push, float(gun[1]) * rise, float(gun[2]) * rise)


## The character of each kind of gun's kick in first person. This moves the picture only.
## push, climb, roll: how much harder it hits than the body shows it. turn: how far it wanders
## to the side. snap: how much faster than its RECOIL time it is thrown back and returns.
## damp: how soon the spring dies out; a low one dips past level and rocks back.
## jolt: how much of a bolt, slide or magazine slamming home is felt in the hands.
## aim_push, aim_climb: what is left of the push and of the climb behind the sights.
## aim_damp: the damping there, high enough that the sight bounces once and is back on.
## The rest is the view itself. attack: how fast it takes up a shot (per second).
## tail: how much faster it comes back once firing stops. tilt: how far it rolls, as a share
## of the climb. tilt_rate, tilt_damp: the spring that levels it again (Hz, damping).
const FEEL := {
	"pistol": {"push": 1.30, "climb": 1.22, "roll": 1.16, "turn": 0.26, "snap": 1.56, "damp": 0.60, "jolt": 1.10, "aim_push": 0.56, "aim_climb": 0.30, "aim_damp": 0.88,
		"attack": 98.0, "tail": 2.32, "tilt": 0.20, "tilt_rate": 9.4, "tilt_damp": 0.70},
	"smg": {"push": 1.36, "climb": 1.16, "roll": 1.42, "turn": 0.70, "snap": 1.46, "damp": 0.70, "jolt": 0.96, "aim_push": 0.52, "aim_climb": 0.24, "aim_damp": 0.92,
		"attack": 94.0, "tail": 2.52, "tilt": 0.24, "tilt_rate": 10.4, "tilt_damp": 0.76},
	"rifle": {"push": 1.46, "climb": 1.24, "roll": 1.20, "turn": 0.42, "snap": 1.48, "damp": 0.66, "jolt": 1.16, "aim_push": 0.52, "aim_climb": 0.26, "aim_damp": 0.90,
		"attack": 84.0, "tail": 2.36, "tilt": 0.20, "tilt_rate": 8.6, "tilt_damp": 0.72},
	"shotgun": {"push": 1.58, "climb": 1.40, "roll": 1.46, "turn": 0.20, "snap": 1.36, "damp": 0.54, "jolt": 1.64, "aim_push": 0.48, "aim_climb": 0.32, "aim_damp": 0.82,
		"attack": 62.0, "tail": 2.14, "tilt": 0.18, "tilt_rate": 5.8, "tilt_damp": 0.60},
	"dmr": {"push": 1.46, "climb": 1.30, "roll": 1.12, "turn": 0.16, "snap": 1.40, "damp": 0.60, "jolt": 1.24, "aim_push": 0.48, "aim_climb": 0.28, "aim_damp": 0.88,
		"attack": 64.0, "tail": 2.20, "tilt": 0.15, "tilt_rate": 6.2, "tilt_damp": 0.68},
	"sniper": {"push": 1.52, "climb": 1.36, "roll": 1.12, "turn": 0.12, "snap": 1.30, "damp": 0.58, "jolt": 1.48, "aim_push": 0.48, "aim_climb": 0.28, "aim_damp": 0.86,
		"attack": 52.0, "tail": 2.10, "tilt": 0.13, "tilt_rate": 5.0, "tilt_damp": 0.64},
	"heavy": {"push": 1.58, "climb": 1.10, "roll": 1.58, "turn": 0.50, "snap": 1.26, "damp": 0.74, "jolt": 1.50, "aim_push": 0.56, "aim_climb": 0.26, "aim_damp": 0.90,
		"attack": 74.0, "tail": 2.10, "tilt": 0.22, "tilt_rate": 6.4, "tilt_damp": 0.80},
	# Launchers, the crossbow, and anything not named below.
	"special": {"push": 1.40, "climb": 1.18, "roll": 1.24, "turn": 0.26, "snap": 1.22, "damp": 0.66, "jolt": 1.46, "aim_push": 0.50, "aim_climb": 0.30, "aim_damp": 0.86,
		"attack": 52.0, "tail": 2.00, "tilt": 0.16, "tilt_rate": 5.2, "tilt_damp": 0.70},
}
## Core guns keep their class spring, then take a small extra of climb and side wander so an
## AK still walks more than an M4, and a Glock still snaps more than an MPX.
const GUN_KICK := {
	"glock": {"climb": 1.08, "turn": 0.94},
	"m4": {"climb": 0.94, "turn": 0.86},
	"ak": {"climb": 1.12, "turn": 1.20},
	"scar": {"climb": 1.10, "turn": 1.04},
	"rattler": {"climb": 0.96, "turn": 1.08},
	"mpx": {"climb": 0.90, "turn": 1.04},
	"mp5": {"climb": 0.92, "turn": 0.96},
	"aug": {"climb": 0.90, "turn": 0.80},
	"tavor": {"climb": 0.92, "turn": 0.88},
	"mp7": {"climb": 0.92, "turn": 1.00},
	"m18": {"climb": 1.00, "turn": 0.90},
	"ruger22": {"climb": 0.78, "turn": 0.70},
	"mini14": {"climb": 1.00, "turn": 0.94},
	"lever3030": {"climb": 1.08, "turn": 0.86},
	"m1911": {"climb": 1.04, "turn": 0.98},
	"honeybadger": {"climb": 0.90, "turn": 0.88},
	"galil": {"climb": 1.02, "turn": 1.00},
	"mp9": {"climb": 1.00, "turn": 1.12},
	"staccato": {"climb": 0.92, "turn": 0.82},
	"mcx_spear": {"climb": 1.12, "turn": 0.96},
	"vss": {"climb": 0.94, "turn": 0.86},
	"ksg": {"climb": 1.06, "turn": 0.86},
	"uzi": {"climb": 1.06, "turn": 1.16},
	"mossberg": {"climb": 1.10, "turn": 0.90},
	"mac1014": {"climb": 1.06, "turn": 0.92},
	"spas12": {"climb": 1.08, "turn": 0.90},
	"sawed_off": {"climb": 1.16, "turn": 1.08},
	"pipe_shotgun": {"climb": 1.18, "turn": 1.12},
	"bolt": {"climb": 1.06, "turn": 0.84},
	"cal50": {"climb": 1.14, "turn": 0.80},
	"svch": {"climb": 1.08, "turn": 0.88},
	"deagle": {"climb": 1.16, "turn": 1.06},
	"revolver": {"climb": 1.18, "turn": 1.04},
	"lmg_tan": {"climb": 1.02, "turn": 1.08},
	"m79": {"climb": 1.12, "turn": 0.78},
	"mgl": {"climb": 1.08, "turn": 0.90},
	"rpg": {"climb": 1.04, "turn": 0.86},
	"bow": {"climb": 0.82, "turn": 0.60},
	"crossbow": {"climb": 0.90, "turn": 0.70},
	"flamethrower": {"climb": 0.40, "turn": 0.50},
}
const FEEL_OF := {
	"m4": "rifle", "ak": "rifle", "scar": "rifle", "aug": "rifle", "tavor": "rifle", "mp5": "smg", "mp7": "smg", "m18": "pistol", "m1911": "pistol", "staccato": "pistol", "mcx_spear": "rifle", "vss": "dmr", "ksg": "shotgun", "honeybadger": "smg", "mp9": "smg", "galil": "rifle", "ruger22": "smg", "mini14": "dmr", "lever3030": "dmr",
	"spas12": "shotgun",
	"rattler": "smg", "uzi": "smg", "mpx": "smg", "glock": "pistol", "deagle": "pistol", "revolver": "pistol",
	"mossberg": "shotgun", "mac1014": "shotgun", "sawed_off": "shotgun", "pipe_shotgun": "shotgun", "svch": "dmr", "bolt": "sniper", "cal50": "sniper",
	"lmg_tan": "heavy",
	"m79": "special", "mgl": "special", "rpg": "special", "bow": "special", "crossbow": "special",
	"flamethrower": "special", "chainsaw": "special",
}


static func feel(kind: String) -> Dictionary:
	return FEEL[FEEL_OF.get(kind, "special")]


## One shot's kick in first person at this age: push back, muzzle rise, roll and turn.
## `side` is from -1 to 1 and says which way this shot wanders. `aimed` is how far the sights are
## up, from 0 to 1: behind them the spring is stiffer, so the sight is soon back on.
static func kick(kind: String, age: float, side: float, aimed: float = 0.0) -> Vector4:
	var gun: Array = RECOIL.get(kind, [0.02, 0.02, 0.0, 0.12])
	if age < 0.0 or age > float(gun[3]) * 4.0:
		return Vector4.ZERO
	var own := feel(kind)
	var settle := float(gun[3]) / float(own["snap"])
	var damp := lerpf(float(own["damp"]), float(own["aim_damp"]), aimed)
	# The push lands first and is held; the muzzle climbs just after it and rocks back past level.
	var push := _spring(age, settle * 0.14, clampf(damp + 0.20, 0.0, 0.88)) * float(gun[0]) * float(own["push"])
	var rise := _spring(age, settle * 0.24, damp)
	var extra: Dictionary = GUN_KICK.get(kind, {})
	var climb := rise * float(gun[1]) * float(own["climb"]) * float(extra.get("climb", 1.0))
	return Vector4(push, climb, rise * float(gun[2]) * float(own["roll"]) * side, climb * float(own["turn"]) * float(extra.get("turn", 1.0)) * side)


## A struck spring: up to 1 at `peak` seconds, then back through level, less each time.
static func _spring(age: float, peak: float, damp: float) -> float:
	var turn := acos(damp)
	var rate := turn / peak
	var loss := damp / sin(turn)
	# A few milliseconds in already, so the frame that fires shows it.
	var t := (age + 0.004) * rate
	return exp(loss * (turn - t)) * sin(t) / sin(turn)


## What the hands feel at each contact sound: roll, lift and push back, in metres of the gun.
static func jolt(cue: String) -> Vector3:
	for start: String in JOLTS:
		if cue.begins_with(start):
			return JOLTS[start]
	return Vector3.ZERO


const JOLTS := {
	"mag_out": Vector3(0.003, -0.007, 0.0), "mag_in": Vector3(-0.006, 0.016, 0.0),
	"charge_back": Vector3(0.003, 0.0, 0.012), "charge_forward": Vector3(-0.004, 0.003, -0.016),
	"bolt_open": Vector3(0.005, 0.004, 0.008), "bolt_close": Vector3(-0.007, -0.003, -0.013),
	"pump_back": Vector3(0.003, -0.004, 0.015), "pump_forward": Vector3(-0.004, 0.004, -0.018),
	"shell_in": Vector3(0.002, 0.008, 0.0), "round_in": Vector3(0.002, -0.007, 0.0),
	"cover_open": Vector3(0.003, 0.004, 0.0), "cover_close": Vector3(0.0, -0.009, 0.0), "belt": Vector3(-0.002, -0.003, 0.0),
	"cylinder_open": Vector3(-0.005, 0.0, 0.0), "cylinder_eject": Vector3(0.0, 0.004, 0.006), "cylinder_close": Vector3(0.006, 0.002, 0.0), "cylinder_load": Vector3(0.0, 0.0, -0.005),
	"crossbow_latch": Vector3(0.0, 0.0, 0.009), "crossbow_seat": Vector3(0.0, 0.0, 0.004), "rocket_lock": Vector3(0.003, 0.0, 0.008),
}


static func sample(track: Array, at: float, fallback: float = 0.0) -> float:
	if track.is_empty():
		return fallback
	if at <= float(track[0][0]):
		return float(track[0][1])
	for i in range(1, track.size()):
		if at <= float(track[i][0]):
			return lerpf(float(track[i - 1][1]), float(track[i][1]), smoothstep(float(track[i - 1][0]), float(track[i][0]), at))
	return float(track[-1][1])


## Blends a pose in at the start of a reload and out at the end.
## A long reload is not brought up and put away any slower than a short one.
static func reload_weight(phase: float, seconds: float = 2.0) -> float:
	if phase < 0.0:
		return 0.0
	return smoothstep(0.0, minf(0.10, 0.28 / seconds), phase) * (1.0 - smoothstep(maxf(0.88, 1.0 - 0.40 / seconds), 1.0, phase))
