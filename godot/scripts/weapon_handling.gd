extends RefCounted
class_name WeaponHandling

# How each weapon moves in the hands: what slides when it fires, how it is reloaded,
# how hard it pushes, and which sound goes with each contact.
# The body, the first-person view and the audio all read the same timings from here.
#
# Points are in the model's own space: X along the barrel, Y up, +Z the gun's right side.
# Reload times run from 0 to 1 over the weapon's reload time, so changing that time
# keeps everything in step.

## How a weapon is reloaded.
## style: mag (swap a magazine), shells (one at a time), rounds (one at a time from the top),
##   single (one cartridge in the breech), rocket, cord (pull start), pistol.
## finish: what chambers the next round. tap (left palm on the bolt catch), handle (left hand
##   on the charging handle), right (right hand on the bolt), bolt (lift, pull, push, close),
##   pump, slide (released by the thumb), rack (left hand over the slide).
const DEFS := {
	"m4": {"style": "mag", "finish": "tap", "travel": 0.062, "hold": Vector3(0.172, -0.035, 0.0), "out": Vector3(0.05, -0.19, 0.0), "catch": Vector3(0.030, 0.135, -0.018), "metal": "poly", "charge": "light"},
	"ak": {"style": "mag", "finish": "right", "travel": 0.085, "hold": Vector3(0.200, -0.115, 0.0), "out": Vector3(0.06, -0.20, 0.0), "pivot": Vector3(0.185, 0.030, 0.0), "rock": 0.55, "bolt": Vector3(0.129, 0.085, 0.032), "metal": "steel", "charge": "heavy"},
	"scar": {"style": "mag", "finish": "tap", "travel": 0.080, "hold": Vector3(0.165, 0.010, 0.0), "out": Vector3(0.03, -0.17, 0.0), "catch": Vector3(0.045, 0.136, -0.020), "metal": "steel", "charge": "heavy"},
	"tavor": {"style": "mag", "finish": "handle", "travel": 0.060, "hold": Vector3(-0.150, -0.110, 0.0), "out": Vector3(-0.05, -0.21, 0.0), "handle": Vector3(0.168, 0.128, -0.026), "pull": 0.085, "metal": "poly", "charge": "light", "back": 0.02},
	"rattler": {"style": "mag", "finish": "handle", "travel": 0.055, "hold": Vector3(0.190, -0.100, 0.0), "out": Vector3(0.05, -0.20, 0.0), "handle": Vector3(-0.018, 0.176, -0.010), "pull": 0.070, "metal": "poly", "charge": "light"},
	"uzi": {"style": "mag", "finish": "handle", "travel": 0.090, "hold": Vector3(0.006, -0.105, 0.0), "out": Vector3(0.03, -0.21, 0.0), "handle": Vector3(0.160, 0.212, 0.0), "pull": 0.090, "metal": "steel", "charge": "heavy", "open_bolt": true},
	"mpx": {"style": "mag", "finish": "handle", "travel": 0.050, "hold": Vector3(0.262, -0.095, 0.0), "out": Vector3(0.08, -0.19, 0.0), "handle": Vector3(-0.026, 0.216, -0.018), "pull": 0.075, "metal": "poly", "charge": "light"},
	"svch": {"style": "mag", "finish": "tap", "travel": 0.080, "hold": Vector3(0.130, 0.002, 0.0), "out": Vector3(0.02, -0.16, 0.0), "catch": Vector3(0.014, 0.077, -0.020), "metal": "heavy", "charge": "heavy"},
	"cal50": {"style": "mag", "finish": "right", "travel": 0.105, "hold": Vector3(0.150, -0.030, 0.0), "out": Vector3(0.02, -0.18, 0.0), "bolt": Vector3(0.098, 0.103, 0.036), "metal": "heavy", "charge": "heavy"},
	"xm500": {"style": "mag", "finish": "bolt", "travel": 0.120, "hold": Vector3(-0.150, -0.030, 0.0), "out": Vector3(0.0, -0.18, 0.0), "axis": Vector2(0.135, 0.0), "bolt": Vector3(-0.003, 0.101, 0.044), "metal": "heavy", "back": 0.03},
	"ballista": {"style": "mag", "finish": "bolt", "travel": 0.110, "hold": Vector3(0.148, -0.008, 0.0), "out": Vector3(0.0, -0.16, 0.0), "axis": Vector2(0.117, 0.0), "bolt": Vector3(0.044, 0.079, 0.044), "metal": "heavy"},
	"hti": {"style": "held_mag", "finish": "bolt", "travel": 0.120, "axis": Vector2(0.058, 0.0), "bolt": Vector3(-0.604, 0.012, 0.045), "metal": "heavy"},
	"m99": {"style": "single", "finish": "bolt", "travel": 0.130, "axis": Vector2(0.139, 0.004), "bolt": Vector3(-0.030, 0.070, 0.043), "breech": Vector3(-0.085, 0.139, 0.004)},
	"bolt": {"style": "rounds", "count": 4, "finish": "bolt", "travel": 0.100, "axis": Vector2(0.055, 0.0), "bolt": Vector3(0.042, 0.011, 0.037), "breech": Vector3(0.105, 0.062, 0.0)},
	"lmg_tan": {"style": "belt", "finish": "none", "travel": 0.0, "hold": Vector3(0.212, -0.085, 0.0), "out": Vector3(0.0, -0.22, -0.05), "handle": Vector3(0.055, 0.086, 0.030), "pull": 0.075, "cover": Vector3(0.290, 0.196, 0.0), "latch": Vector3(0.160, 0.200, 0.0), "metal": "poly", "charge": "heavy"},
	"lmg_black": {"style": "drum", "finish": "right", "travel": 0.085, "hold": Vector3(0.185, -0.140, 0.0), "out": Vector3(0.0, -0.24, -0.03), "bolt": Vector3(0.243, 0.116, 0.036), "metal": "steel", "charge": "heavy"},
	"mossberg": {"style": "shells", "count": 5, "finish": "pump", "travel": 0.075, "port": Vector3(0.115, 0.012, 0.0), "slide": 0.085},
	"gauge12": {"style": "shells", "count": 4, "finish": "pump", "travel": 0.085, "port": Vector3(0.235, 0.052, 0.0), "slide": 0.095},
	"mac1014": {"style": "shells", "count": 6, "finish": "right", "travel": 0.075, "port": Vector3(0.215, 0.092, 0.0), "bolt": Vector3(0.257, 0.125, 0.027), "charge": "heavy"},
	"sawed_off": {"style": "shells", "count": 2, "finish": "pump", "travel": 0.075, "port": Vector3(0.235, 0.012, 0.0), "slide": 0.080},
	"rpg": {"style": "rocket", "finish": "none", "travel": 0.0, "back": 0.22},
	"chainsaw": {"style": "cord", "finish": "none", "travel": 0.0, "cord": Vector3(0.200, 0.010, -0.068)},
	"glock": {"style": "pistol", "finish": "slide", "travel": 0.078, "charge": "slide"},
	"m18": {"style": "pistol", "finish": "rack", "travel": 0.070, "rack": Vector3(-0.035, 0.185, 0.0), "charge": "slide"},
	"deagle": {"style": "pistol", "finish": "rack", "travel": 0.095, "rack": Vector3(-0.005, 0.220, 0.0), "charge": "heavy"},
	"deagle_silver": {"style": "pistol", "finish": "rack", "travel": 0.095, "rack": Vector3(-0.005, 0.220, 0.0), "charge": "heavy"},
	"bolt_tan": {"style": "mag", "finish": "bolt", "travel": 0.115, "hold": Vector3(0.155, -0.010, 0.0), "out": Vector3(0.0, -0.17, 0.0), "axis": Vector2(0.114, 0.0), "bolt": Vector3(0.054, 0.070, 0.044), "metal": "heavy"},
	"cal50_tan": {"style": "mag", "finish": "right", "travel": 0.072, "hold": Vector3(0.156, -0.036, 0.0), "out": Vector3(0.02, -0.19, 0.0), "bolt": Vector3(0.088, 0.104, 0.036), "metal": "heavy", "charge": "heavy"},
}

## Where the empty case leaves, and its size in metres: radius, length, and whether it is a shotgun shell.
const PORTS := {
	"ak": [Vector3(0.115, 0.083, 0.018), 0.0056, 0.039, false], "m4": [Vector3(0.088, 0.170, 0.018), 0.0048, 0.045, false],
	"scar": [Vector3(0.158, 0.178, 0.020), 0.0060, 0.051, false], "tavor": [Vector3(-0.250, 0.110, 0.024), 0.0048, 0.045, false],
	"rattler": [Vector3(0.150, 0.130, 0.020), 0.0050, 0.035, false], "uzi": [Vector3(0.008, 0.166, 0.022), 0.0049, 0.019, false],
	"mpx": [Vector3(0.188, 0.188, 0.020), 0.0049, 0.019, false], "glock": [Vector3(0.132, 0.196, 0.022), 0.0049, 0.019, false],
	"m18": [Vector3(0.117, 0.190, 0.022), 0.0049, 0.019, false], "deagle": [Vector3(0.082, 0.226, 0.024), 0.0069, 0.033, false],
	"svch": [Vector3(0.118, 0.094, 0.020), 0.0060, 0.051, false], "hti": [Vector3(-0.668, 0.060, 0.022), 0.0100, 0.099, false],
	"m99": [Vector3(-0.110, 0.139, 0.024), 0.0102, 0.099, false], "xm500": [Vector3(0.012, 0.135, 0.026), 0.0102, 0.099, false],
	"ballista": [Vector3(0.148, 0.118, 0.022), 0.0074, 0.069, false], "bolt": [Vector3(0.105, 0.058, 0.018), 0.0060, 0.063, false],
	"cal50": [Vector3(0.132, 0.104, 0.024), 0.0102, 0.099, false], "lmg_tan": [Vector3(0.200, 0.120, 0.036), 0.0048, 0.045, false],
	"lmg_black": [Vector3(0.182, 0.094, 0.030), 0.0060, 0.051, false], "mossberg": [Vector3(0.136, 0.053, 0.020), 0.0102, 0.058, true],
	"gauge12": [Vector3(0.238, 0.094, 0.022), 0.0102, 0.058, true], "mac1014": [Vector3(0.230, 0.132, 0.022), 0.0102, 0.058, true],
	"sawed_off": [Vector3(0.242, 0.052, 0.022), 0.0102, 0.058, true], "deagle_silver": [Vector3(0.082, 0.226, 0.024), 0.0069, 0.033, false],
	"bolt_tan": [Vector3(0.155, 0.114, 0.024), 0.0102, 0.083, false], "cal50_tan": [Vector3(0.165, 0.110, 0.026), 0.0102, 0.099, false],
}

## Push straight back (metres), muzzle rise (radians), roll (radians), and seconds to settle.
const RECOIL := {
	"ak": [0.030, 0.034, 0.030, 0.15], "m4": [0.018, 0.018, 0.014, 0.11], "scar": [0.032, 0.030, 0.016, 0.15],
	"tavor": [0.022, 0.014, 0.012, 0.11], "rattler": [0.018, 0.026, 0.022, 0.10], "uzi": [0.014, 0.022, 0.026, 0.10],
	"mpx": [0.011, 0.013, 0.012, 0.09], "glock": [0.022, 0.085, 0.030, 0.15], "m18": [0.020, 0.074, 0.024, 0.16],
	"deagle": [0.045, 0.230, 0.050, 0.27], "svch": [0.036, 0.048, 0.016, 0.21], "hti": [0.085, 0.070, 0.020, 0.42],
	"m99": [0.095, 0.080, 0.024, 0.48], "xm500": [0.080, 0.062, 0.020, 0.42], "ballista": [0.058, 0.054, 0.016, 0.34],
	"bolt": [0.054, 0.070, 0.026, 0.33], "cal50": [0.080, 0.082, 0.022, 0.32], "lmg_tan": [0.016, 0.012, 0.014, 0.11],
	"lmg_black": [0.021, 0.015, 0.018, 0.12], "mossberg": [0.066, 0.090, 0.026, 0.30], "gauge12": [0.068, 0.082, 0.024, 0.31],
	"mac1014": [0.050, 0.068, 0.022, 0.23], "sawed_off": [0.072, 0.190, 0.060, 0.36], "rpg": [0.018, 0.045, 0.030, 0.50],
	"chainsaw": [0.0, 0.0, 0.0, 0.1], "deagle_silver": [0.049, 0.255, 0.054, 0.30],
	"bolt_tan": [0.078, 0.064, 0.018, 0.40], "cal50_tan": [0.074, 0.074, 0.020, 0.31],
}

const LIFT := -1.12
const BOLT_START := 0.12
const BOLT_END := 0.95

static var _plans := {}


## Everything that happens in one reload, as tracks of [time, value]. dry means it was fired empty.
static func plan(kind: String, dry: bool) -> Dictionary:
	var key := kind + ("!" if dry else "")
	if not _plans.has(key):
		_plans[key] = _build(kind, dry)
	return _plans[key]


static func locks_open(kind: String) -> bool:
	return String(DEFS.get(kind, {}).get("finish", "")) in ["tap", "slide", "rack"]


static func _build(kind: String, dry: bool) -> Dictionary:
	var gun: Dictionary = DEFS.get(kind, {})
	var made := {"action": [], "lift": [], "handle": [], "pump": [], "cover": [], "gap": [], "stow": [], "hidden": [], "left": [], "right": [], "cues": []}
	if gun.is_empty():
		return made
	var metal := String(gun.get("metal", "steel"))
	var charge := String(gun.get("charge", "light"))
	var seconds := float(Weapons.spec(kind).get("reload", 2.0))
	var done := 0.72
	match String(gun["style"]):
		"mag", "drum":
			var slow := String(gun["style"]) == "drum"
			var t: Array = [0.10, 0.24, 0.36, 0.42, 0.52, 0.68] if not slow else [0.08, 0.22, 0.34, 0.42, 0.55, 0.70]
			made["gap"] = [[t[0], 0.0], [t[1], 1.0], [t[4] - 0.02, 1.0], [t[5], 0.0]]
			made["stow"] = [[t[1], 0.0], [t[2], 1.0], [t[3], 1.0], [t[4], 0.0]]
			made["hidden"] = [t[2] - 0.02, t[3] + 0.02]
			made["left"] = [[0.0, "rest"], [t[0], "mag"], [t[1], "mag"], [t[2], "belt"], [t[3], "belt"], [t[4], "mag"], [t[5] + 0.02, "mag"]]
			made["cues"] = [[t[0], "mag_out_" + metal], [t[2], "grab"], [t[5] - 0.085 / seconds, "mag_in_" + metal]]
			done = t[5] + 0.02
		"belt":
			# Bolt back, cover up, old box off, new box on, belt across, cover down.
			made["handle"] = [[0.06, 0.0], [0.10, 1.0], [0.13, 0.0]]
			made["cover"] = [[0.17, 0.0], [0.25, 1.0], [0.84, 1.0], [0.89, 0.0]]
			made["gap"] = [[0.31, 0.0], [0.38, 1.0], [0.51, 1.0], [0.61, 0.0]]
			made["stow"] = [[0.38, 0.0], [0.44, 1.0], [0.46, 1.0], [0.52, 0.0]]
			made["hidden"] = [0.42, 0.48]
			made["right"] = [[0.0, "grip"], [0.06, "handle"], [0.13, "handle"], [0.18, "grip"]]
			made["left"] = [[0.10, "rest"], [0.17, "latch"], [0.24, "latch"], [0.31, "mag"], [0.38, "mag"], [0.44, "belt"], [0.46, "belt"], [0.52, "mag"], [0.62, "mag"],
				[0.68, Vector3(0.200, 0.150, -0.050)], [0.76, Vector3(0.215, 0.165, -0.005)], [0.83, "latch"], [0.90, "latch"], [0.98, "rest"]]
			made["cues"] = [[0.06, "charge_back_heavy"], [0.125, "charge_forward_heavy"], [0.17, "cover_open"], [0.31, "mag_out_" + metal], [0.44, "grab"], [0.59, "mag_in_" + metal], [0.68, "belt"], [0.885, "cover_close"]]
		"held_mag":
			made["cues"] = [[0.12, "mag_out_" + metal], [0.46, "grab"], [0.81 - 0.085 / seconds, "mag_in_" + metal]]
			done = 0.80
		"shells", "rounds":
			var count := int(gun["count"])
			var top := String(gun["style"]) == "rounds"
			var from := 0.20 if top else 0.10
			var till := 0.78
			var step := (till - from) / count
			made["loads"] = [from, step, count]
			made["left"] = [[0.0, "rest"], [from, "round"], [till, "round"], [till + 0.09, "rest"]]
			for i in count:
				made["cues"].append([from + step * (i + 0.60) - 0.05 / seconds, "round_in" if top else "shell_in"])
			if top:
				made["lift"] = [[0.05, 0.0], [0.08, 1.0], [0.84, 1.0], [0.88, 0.0]]
				made["action"] = [[0.08, 0.0], [0.13, 1.0], [0.79, 1.0], [0.84, 0.0]]
				made["right"] = [[0.0, "grip"], [0.05, "bolt"], [0.13, "bolt"], [0.18, "grip"], [0.73, "grip"], [0.79, "bolt"], [0.89, "bolt"], [0.97, "grip"]]
				made["cues"] += [[0.05, "bolt_open"], [0.79, "bolt_close"]]
				made["cues"].sort_custom(func(a, b): return a[0] < b[0])
			done = till + 0.02
		"single":
			made["lift"] = [[0.06, 0.0], [0.10, 1.0], [0.84, 1.0], [0.89, 0.0]]
			made["action"] = [[0.10, 0.0], [0.18, 1.0], [0.76, 1.0], [0.84, 0.0]]
			made["right"] = [[0.0, "grip"], [0.06, "bolt"], [0.18, "bolt"], [0.25, "grip"], [0.70, "grip"], [0.76, "bolt"], [0.90, "bolt"], [0.97, "grip"]]
			made["left"] = [[0.10, "rest"], [0.26, "belt"], [0.32, "belt"], [0.46, "round"], [0.68, "round"], [0.86, "rest"]]
			made["cues"] = [[0.06, "bolt_open"], [0.30, "grab"], [0.61, "round_in"], [0.76, "bolt_close"]]
		"rocket":
			made["left"] = [[0.02, "rest"], [0.16, "belt"], [0.26, "belt"], [0.42, "round"], [0.80, "round"], [0.94, "rest"]]
			made["cues"] = [[0.22, "grab"], [0.54, "rocket_slide"], [0.70, "rocket_lock"]]
		"cord":
			var cord: Vector3 = gun["cord"]
			var out := cord + Vector3(-0.09, 0.15, -0.20)
			made["left"] = [[0.02, "rest"], [0.18, cord], [0.24, cord], [0.33, out], [0.43, cord], [0.47, cord], [0.55, out], [0.66, cord], [0.86, "rest"]]
			made["cues"] = [[0.24, "cord_pull"], [0.47, "saw_start"]]
		"pistol":
			var seat := Weapons.GLOCK_MAG_SEATED if kind == "glock" else 0.81
			var free := Weapons.GLOCK_MAG_OUT if kind == "glock" else 0.13
			made["cues"] = [[free, "mag_out_pistol"], [0.46, "grab"], [seat - 0.085 / seconds, "mag_in_pistol"]]
			if String(gun["finish"]) == "rack":
				made["action"] = [[0.86, 1.0 if dry else 0.0], [0.90, 1.0], [0.93, 0.0]]
				made["cues"] += [[0.86, "charge_back_" + charge], [0.92, "charge_forward_" + charge]]
			elif dry:
				made["action"] = [[0.87, 1.0], [0.90, 0.0]]
				made["cues"].append([0.88, "charge_forward_" + charge])
			return made
	var left: Array = made["left"]
	var cues: Array = made["cues"]
	match String(gun["finish"]):
		"tap":
			left.append_array([[done + 0.09, gun["catch"]], [done + 0.14, gun["catch"]], [0.98, "rest"]])
			if dry:
				made["action"] = [[done + 0.11, 1.0], [done + 0.135, 0.0]]
				cues.append([done + 0.11, "charge_forward_" + charge])
			else:
				cues.append([done + 0.11, "grab"])
		"handle":
			left.append_array([[done + 0.08, "handle"], [done + 0.17, "handle"], [0.99, "rest"]])
			made["handle"] = [[done + 0.09, 0.0], [done + 0.14, 1.0], [done + 0.17, 0.0]]
			made["action"] = made["handle"]
			cues.append_array([[done + 0.09, "charge_back_" + charge], [done + 0.155, "charge_forward_" + charge]])
		"right":
			left.append([done + 0.10, "rest"])
			made["right"] = [[done - 0.02, "grip"], [done + 0.07, "bolt"], [done + 0.15, "bolt"], [0.98, "grip"]]
			made["action"] = [[done + 0.08, 0.0], [done + 0.13, 1.0], [done + 0.155, 0.0]]
			cues.append_array([[done + 0.08, "charge_back_" + charge], [done + 0.145, "charge_forward_" + charge]])
		"bolt":
			if made["right"].is_empty():
				if not left.is_empty():
					left.append([done + 0.10, "rest"])
				var a := done - 0.01
				var u := (0.99 - a) / 0.99
				made["lift"] = [[a + 0.15 * u, 0.0], [a + 0.28 * u, 1.0], [a + 0.68 * u, 1.0], [a + 0.80 * u, 0.0]]
				made["action"] = [[a + 0.28 * u, 0.0], [a + 0.46 * u, 1.0], [a + 0.50 * u, 1.0], [a + 0.68 * u, 0.0]]
				made["right"] = [[a - 0.08, "grip"], [a + 0.13 * u, "bolt"], [a + 0.82 * u, "bolt"], [0.995, "grip"]]
				cues.append_array([[a + 0.12 * u, "bolt_open"], [a + 0.48 * u, "bolt_close"]])
		"pump":
			made["pump"] = [[0.89, 0.0], [0.925, 1.0], [0.96, 0.0]]
			made["action"] = made["pump"]
			cues.append_array([[0.89, "pump_back"], [0.93, "pump_forward"]])
	return made


## Sounds after a shot, in seconds from the trigger.
static func cycle_cues(kind: String) -> Array:
	var length := Weapons.cycle_time(kind)
	match String(Weapons.spec(kind).get("mode", "")):
		"bolt":
			return [] if kind == "m99" else [[length * 0.26, "bolt_open"], [length * 0.55, "bolt_close"]]
		"pump":
			return [[length * 0.24, "pump_back"], [length * 0.47, "pump_forward"]]
	return []


## When the case leaves, in seconds from the trigger. Below zero means it stays in until the reload.
static func eject_delay(kind: String) -> float:
	var length := Weapons.cycle_time(kind)
	match String(Weapons.spec(kind).get("mode", "")):
		"bolt":
			return -1.0 if kind == "m99" else length * 0.46
		"pump":
			return length * 0.36
	return 0.0


## Where the moving parts are after a shot. All values run from 0 (closed) to 1 (fully back).
static func cycle(kind: String, elapsed: float) -> Dictionary:
	var state := {"action": 0.0, "lift": 0.0, "pump": 0.0, "right": 0.0}
	var length := Weapons.cycle_time(kind)
	if elapsed < 0.0 or elapsed > length:
		return state
	var u := elapsed / length
	match String(Weapons.spec(kind).get("mode", "")):
		"bolt":
			if kind != "m99":
				state["right"] = smoothstep(BOLT_START, 0.26, u) * (1.0 - smoothstep(0.80, BOLT_END, u))
				state["lift"] = smoothstep(0.26, 0.34, u) * (1.0 - smoothstep(0.68, 0.76, u))
				state["action"] = smoothstep(0.34, 0.47, u) * (1.0 - smoothstep(0.54, 0.68, u))
		"pump":
			state["pump"] = smoothstep(0.24, 0.38, u) * (1.0 - smoothstep(0.46, 0.60, u))
			state["action"] = state["pump"]
		"auto", "semi":
			var open := minf(length * 0.32, 0.030)
			var shut := minf(length * 0.82, 0.095)
			state["action"] = smoothstep(0.0, open, elapsed) * (1.0 - smoothstep(open * 1.25, shut, elapsed))
	return state


## Width of the muzzle flash in metres. The harder a gun pushes, the more powder is burning.
static func flash_size(kind: String) -> float:
	return 0.13 + 2.6 * float(RECOIL.get(kind, [0.02])[0])


## Recoil at this moment: [push back, muzzle rise, roll].
static func recoil(kind: String, elapsed: float) -> Vector3:
	var feel: Array = RECOIL.get(kind, [0.02, 0.02, 0.0, 0.12])
	if elapsed < 0.0 or elapsed > float(feel[3]) * 3.0:
		return Vector3.ZERO
	# A sharp hit, then a slower return. The push peaks first and the muzzle climbs just after it.
	var settle := float(feel[3])
	var push := _pulse(elapsed, settle * 0.14)
	var rise := _pulse(elapsed, settle * 0.24)
	return Vector3(float(feel[0]) * push, float(feel[1]) * rise, float(feel[2]) * rise)


static func _pulse(elapsed: float, peak: float) -> float:
	var t := (elapsed + 0.004) / peak
	return t * exp(1.0 - t)


static func sample(track: Array, at: float, fallback: float = 0.0) -> float:
	if track.is_empty():
		return fallback
	if at <= float(track[0][0]):
		return float(track[0][1])
	for i in range(1, track.size()):
		if at <= float(track[i][0]):
			return lerpf(float(track[i - 1][1]), float(track[i][1]), smoothstep(float(track[i - 1][0]), float(track[i][0]), at))
	return float(track[-1][1])


## The two places a hand is moving between, and how far along it is.
static func hand(track: Array, at: float, home: String) -> Array:
	if track.is_empty() or at < 0.0:
		return [home, home, 0.0]
	if at <= float(track[0][0]):
		return [track[0][1], track[0][1], 0.0]
	for i in range(1, track.size()):
		if at <= float(track[i][0]):
			return [track[i - 1][1], track[i][1], smoothstep(float(track[i - 1][0]), float(track[i][0]), at)]
	return [track[-1][1], track[-1][1], 0.0]


## Blends a pose in at the start of a reload and out at the end.
static func reload_weight(phase: float) -> float:
	if phase < 0.0:
		return 0.0
	return smoothstep(0.0, 0.12, phase) * (1.0 - smoothstep(0.88, 1.0, phase))
