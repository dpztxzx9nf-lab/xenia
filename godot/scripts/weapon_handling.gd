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
##   rocket, cord (pull start), pistol, cylinder (six at once from a loader), crossbow.
## finish: what chambers the next round. tap (left palm on the bolt catch), handle (left hand
##   on the charging handle), right (right hand on the bolt), bolt (lift, pull, push, close),
##   pump, slide (released by the thumb), rack (left hand over the slide).
const DEFS := {
	"m4": {"style": "mag", "finish": "tap", "travel": 0.062, "hold": Vector3(0.172, -0.035, 0.0), "out": Vector3(0.05, -0.19, 0.0), "catch": Vector3(0.030, 0.135, -0.018), "metal": "poly", "charge": "light"},
	"ak": {"style": "mag", "finish": "right", "travel": 0.085, "hold": Vector3(0.200, -0.115, 0.0), "out": Vector3(0.06, -0.20, 0.0), "pivot": Vector3(0.185, 0.030, 0.0), "rock": 0.55, "bolt": Vector3(0.129, 0.085, 0.032), "metal": "steel", "charge": "heavy"},
	"scar": {"style": "mag", "finish": "tap", "travel": 0.080, "hold": Vector3(0.165, 0.010, 0.0), "out": Vector3(0.03, -0.17, 0.0), "catch": Vector3(0.045, 0.136, -0.020), "metal": "steel", "charge": "heavy"},
	"rattler": {"style": "mag", "finish": "handle", "travel": 0.055, "hold": Vector3(0.190, -0.100, 0.0), "out": Vector3(0.05, -0.20, 0.0), "handle": Vector3(-0.018, 0.176, -0.010), "pull": 0.070, "metal": "poly", "charge": "light"},
	"uzi": {"style": "mag", "finish": "handle", "travel": 0.090, "hold": Vector3(0.006, -0.105, 0.0), "out": Vector3(0.03, -0.21, 0.0), "handle": Vector3(0.160, 0.212, 0.0), "pull": 0.090, "metal": "steel", "charge": "heavy", "open_bolt": true},
	"mpx": {"style": "mag", "finish": "handle", "travel": 0.050, "hold": Vector3(0.262, -0.095, 0.0), "out": Vector3(0.08, -0.19, 0.0), "handle": Vector3(-0.026, 0.216, -0.018), "pull": 0.075, "metal": "poly", "charge": "light"},
	"svch": {"style": "mag", "finish": "tap", "travel": 0.080, "hold": Vector3(0.130, 0.002, 0.0), "out": Vector3(0.02, -0.16, 0.0), "catch": Vector3(0.014, 0.077, -0.020), "metal": "heavy", "charge": "heavy"},
	"cal50": {"style": "mag", "finish": "right", "travel": 0.105, "hold": Vector3(0.150, -0.030, 0.0), "out": Vector3(0.02, -0.18, 0.0), "bolt": Vector3(0.098, 0.103, 0.036), "metal": "heavy", "charge": "heavy"},
	"bolt": {"style": "rounds", "count": 4, "finish": "bolt", "travel": 0.100, "axis": Vector2(0.055, 0.0), "bolt": Vector3(0.042, 0.011, 0.037), "breech": Vector3(0.105, 0.062, 0.0)},
	"lmg_tan": {"style": "belt", "finish": "none", "travel": 0.0, "hold": Vector3(0.212, -0.085, 0.0), "out": Vector3(0.0, -0.22, -0.05), "handle": Vector3(0.055, 0.086, 0.030), "pull": 0.075, "cover": Vector3(0.290, 0.196, 0.0), "latch": Vector3(0.160, 0.200, 0.0), "metal": "poly", "charge": "heavy"},
	"mossberg": {"style": "shells", "count": 5, "finish": "pump", "travel": 0.075, "port": Vector3(0.115, 0.012, 0.0), "slide": 0.085},
	"mac1014": {"style": "shells", "count": 6, "finish": "right", "travel": 0.075, "port": Vector3(0.215, 0.092, 0.0), "bolt": Vector3(0.257, 0.125, 0.027), "charge": "heavy"},
	"sawed_off": {"style": "shells", "count": 2, "finish": "pump", "travel": 0.075, "port": Vector3(0.235, 0.012, 0.0), "slide": 0.080},
	"rpg": {"style": "rocket", "finish": "none", "travel": 0.0, "back": 0.22},
	"chainsaw": {"style": "cord", "finish": "none", "travel": 0.0, "cord": Vector3(0.200, 0.010, -0.068)},
	"glock": {"style": "pistol", "finish": "slide", "travel": 0.078, "charge": "slide"},
	"deagle": {"style": "pistol", "finish": "rack", "travel": 0.095, "rack": Vector3(-0.005, 0.220, 0.0), "charge": "heavy"},
	"revolver": {"style": "cylinder", "finish": "none", "travel": 0.0},
	"crossbow": {"style": "crossbow", "finish": "none", "travel": 0.0},
}

## Where the empty case leaves, and its size in metres: radius, length, and whether it is a shotgun shell.
const PORTS := {
	"ak": [Vector3(0.115, 0.083, 0.018), 0.0056, 0.039, false], "m4": [Vector3(0.088, 0.170, 0.018), 0.0048, 0.045, false],
	"scar": [Vector3(0.158, 0.178, 0.020), 0.0060, 0.051, false],
	"rattler": [Vector3(0.150, 0.130, 0.020), 0.0050, 0.035, false], "uzi": [Vector3(0.008, 0.166, 0.022), 0.0049, 0.019, false],
	"mpx": [Vector3(0.188, 0.188, 0.020), 0.0049, 0.019, false], "glock": [Vector3(0.132, 0.196, 0.022), 0.0049, 0.019, false],
	"deagle": [Vector3(0.082, 0.226, 0.024), 0.0069, 0.033, false],
	"svch": [Vector3(0.118, 0.094, 0.020), 0.0060, 0.051, false],
	"bolt": [Vector3(0.105, 0.058, 0.018), 0.0060, 0.063, false],
	"revolver": [Vector3(0.020, 0.048, -0.030), 0.0056, 0.034, false],
	"cal50": [Vector3(0.132, 0.104, 0.024), 0.0102, 0.099, false], "lmg_tan": [Vector3(0.200, 0.120, 0.036), 0.0048, 0.045, false],
	"mossberg": [Vector3(0.136, 0.053, 0.020), 0.0102, 0.058, true],
	"mac1014": [Vector3(0.230, 0.132, 0.022), 0.0102, 0.058, true],
	"sawed_off": [Vector3(0.242, 0.052, 0.022), 0.0102, 0.058, true],
}

## Push straight back (metres), muzzle rise (radians), roll (radians), and seconds to settle.
const RECOIL := {
	"ak": [0.030, 0.034, 0.030, 0.15], "m4": [0.018, 0.018, 0.014, 0.11], "scar": [0.032, 0.030, 0.016, 0.15],
	"rattler": [0.018, 0.026, 0.022, 0.10], "uzi": [0.014, 0.022, 0.026, 0.10],
	"mpx": [0.011, 0.013, 0.012, 0.09], "glock": [0.022, 0.085, 0.030, 0.15],
	"deagle": [0.045, 0.230, 0.050, 0.27], "svch": [0.036, 0.048, 0.016, 0.21],
	"bolt": [0.054, 0.070, 0.026, 0.33], "cal50": [0.080, 0.082, 0.022, 0.32], "lmg_tan": [0.016, 0.012, 0.014, 0.11],
	"mossberg": [0.066, 0.090, 0.026, 0.30],
	"mac1014": [0.050, 0.068, 0.022, 0.23], "sawed_off": [0.072, 0.190, 0.060, 0.36], "rpg": [0.018, 0.045, 0.030, 0.50],
	"chainsaw": [0.0, 0.0, 0.0, 0.1],
	"revolver": [0.040, 0.250, 0.040, 0.26], "crossbow": [0.016, 0.022, 0.012, 0.20],
}

const LIFT := -1.12
## Seen from outside the gun comes back level with hardly a dip, so the arms never wobble.
const BODY_DAMP := 0.80
const BOLT_START := 0.12
const BOLT_END := 0.95

static var _plans := {}


## Everything that happens in one reload, as tracks of [time, value]. dry means it was fired empty.
static func plan(kind: String, dry: bool) -> Dictionary:
	var key := kind + ("!" if dry else "")
	if not _plans.has(key):
		var made := _build(kind, dry)
		made["work"] = _build_work(kind, made)
		_plans[key] = made
	return _plans[key]


static func locks_open(kind: String) -> bool:
	return String(DEFS.get(kind, {}).get("finish", "")) in ["tap", "slide", "rack"]


static func _build(kind: String, dry: bool) -> Dictionary:
	var gun: Dictionary = DEFS.get(kind, {})
	var made := {"action": [], "lift": [], "handle": [], "pump": [], "cover": [], "gap": [], "stow": [], "hidden": [], "left": [], "right": [], "cues": [],
		"swing": [], "eject": [], "load": [], "cock": [], "draw": []}
	if gun.is_empty():
		return made
	var metal := String(gun.get("metal", "steel"))
	var charge := String(gun.get("charge", "light"))
	var seconds := float(Weapons.spec(kind).get("reload", 2.0))
	var done := 0.72
	match String(gun["style"]):
		"mag":
			var t: Array = [0.10, 0.24, 0.36, 0.42, 0.52, 0.68]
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
		"rocket":
			made["left"] = [[0.02, "rest"], [0.16, "belt"], [0.26, "belt"], [0.42, "round"], [0.80, "round"], [0.94, "rest"]]
			made["cues"] = [[0.22, "grab"], [0.54, "rocket_slide"], [0.70, "rocket_lock"]]
		"cord":
			var cord: Vector3 = gun["cord"]
			var out := cord + Vector3(-0.09, 0.15, -0.20)
			made["left"] = [[0.02, "rest"], [0.18, cord], [0.24, cord], [0.33, out], [0.43, cord], [0.47, cord], [0.55, out], [0.66, cord], [0.86, "rest"]]
			made["cues"] = [[0.24, "cord_pull"], [0.47, "saw_start"]]
		"cylinder":
			# Thumb the latch, roll the cylinder out, punch six cases free, drop six in, shut it.
			made["swing"] = [[0.09, 0.0], [0.19, 1.0], [0.80, 1.0], [0.87, 0.0]]
			made["eject"] = [[0.25, 0.0], [0.30, 1.0], [0.35, 0.0]]
			made["hidden"] = [0.30, 0.74]
			made["load"] = [[0.52, 1.0], [0.68, 0.0]]
			made["cock"] = [[0.90, 0.0], [0.97, 1.0]]
			made["left"] = [[0.0, "rest"], [0.08, "cylinder"], [0.32, "cylinder"], [0.44, "belt"], [0.48, "belt"], [0.58, "loader"], [0.72, "loader"], [0.80, "cylinder"], [0.89, "cylinder"], [0.98, "rest"]]
			made["cues"] = [[0.09, "cylinder_open"], [0.255, "cylinder_eject"], [0.46, "grab"], [0.655, "cylinder_load"], [0.855, "cylinder_close"]]
		"crossbow":
			# Haul the string back to the latch, then lay a fresh bolt in the groove.
			made["draw"] = [[0.15, 0.0], [0.40, 1.0]]
			made["load"] = [[0.70, 1.0], [0.85, 0.0]]
			made["hidden"] = [-1.0, 0.555]
			made["left"] = [[0.0, "rest"], [0.13, "cord"], [0.42, "cord"], [0.51, "belt"], [0.52, "belt"], [0.555, "round"], [0.86, "round"], [0.98, "rest"]]
			made["cues"] = [[0.15, "crossbow_draw"], [0.395, "crossbow_latch"], [0.55, "grab"], [0.835, "crossbow_seat"]]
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


## How the whole weapon is worked in first person during a reload: tracks of [time, value] that
## all start and end at 0. cant, turn and nose are radians (roll, yaw, muzzle up); rise and
## back are metres up and towards the eye. The times are the plan's own, so each heave lands
## with the hand and the sound that cause it.
static func _build_work(kind: String, made: Dictionary) -> Dictionary:
	var gun: Dictionary = DEFS.get(kind, {})
	var work := {"cant": [], "turn": [], "nose": [], "rise": [], "back": []}
	if gun.is_empty():
		return work
	var over := 0.0  # The roll left when the last round is in, for the finish to take up.
	match String(gun["style"]):
		"mag":
			# Roll the well open, tug the old magazine out, heave the new one home from below.
			over = 0.06
			work["cant"] = [[0.0, 0.0], [0.10, 0.10], [0.24, 0.24], [0.50, 0.20], [0.64, 0.12], [0.69, over]]
			work["turn"] = [[0.04, 0.0], [0.24, 0.07], [0.52, 0.05], [0.70, 0.0]]
			work["nose"] = [[0.08, 0.0], [0.13, -0.075], [0.24, 0.05], [0.50, 0.07], [0.62, -0.01], [0.68, 0.11], [0.76, 0.0]]
			work["rise"] = [[0.08, 0.0], [0.13, -0.014], [0.24, 0.006], [0.60, -0.004], [0.68, 0.018], [0.76, 0.0]]
		"belt":
			# A heavy lean while the cover is up. It floats with the box off and drops as one goes on.
			over = 0.0
			work["cant"] = [[0.02, 0.0], [0.13, -0.08], [0.27, 0.22], [0.40, 0.30], [0.56, 0.26], [0.64, 0.12], [0.84, 0.10], [0.90, -0.05], [0.98, 0.0]]
			work["turn"] = [[0.15, 0.0], [0.30, 0.09], [0.66, 0.06], [0.92, 0.0]]
			work["nose"] = [[0.03, 0.0], [0.10, 0.09], [0.14, -0.02], [0.25, 0.05], [0.33, -0.05], [0.42, 0.07], [0.56, 0.05], [0.61, -0.09], [0.67, 0.02], [0.84, 0.04], [0.895, -0.09], [0.98, 0.0]]
			work["rise"] = [[0.29, 0.0], [0.34, -0.020], [0.42, 0.014], [0.56, 0.010], [0.61, -0.028], [0.68, 0.0], [0.85, 0.006], [0.895, -0.020], [0.98, 0.0]]
			work["back"] = [[0.05, 0.0], [0.10, 0.030], [0.135, -0.012], [0.20, 0.0]]
		"shells", "rounds":
			# Every round thumbed in rocks the gun, one beat each.
			var top := String(gun["style"]) == "rounds"
			var loads: Array = made["loads"]
			var from := float(loads[0])
			var step := float(loads[1])
			over = 0.0 if top else 0.12
			work["cant"] = [[from - 0.04, 0.0]]
			work["nose"] = [[from - 0.04, 0.0]]
			work["rise"] = [[from - 0.04, 0.0]]
			for i in int(loads[2]):
				var beat := from + step * i
				work["cant"].append_array([[beat + step * 0.35, over], [beat + step * 0.62, over + (-0.05 if top else 0.11)], [beat + step * 0.95, over]])
				work["nose"].append_array([[beat + step * 0.35, 0.0], [beat + step * 0.62, -0.055 if top else 0.060], [beat + step * 0.95, 0.0]])
				work["rise"].append_array([[beat + step * 0.35, 0.0], [beat + step * 0.62, -0.012 if top else 0.012], [beat + step * 0.95, 0.0]])
			if top:
				# Lift the handle, haul it back; at the end shove it forward and lock it down.
				work["cant"] = [[0.02, 0.0], [0.08, -0.16], [0.14, -0.05], [0.18, 0.0]] + work["cant"].slice(1) + [[0.79, 0.0], [0.84, -0.06], [0.885, 0.12], [0.98, 0.0]]
				work["nose"] = [[0.05, 0.0], [0.13, 0.08], [0.18, 0.0]] + work["nose"].slice(1) + [[0.79, 0.03], [0.84, -0.05], [0.95, 0.0]]
				work["back"] = [[0.07, 0.0], [0.13, 0.032], [0.19, 0.0], [0.78, 0.012], [0.84, -0.020], [0.93, 0.0]]
		"rocket":
			# The muzzle comes round for the round, then takes its weight and the shove that locks it.
			work["cant"] = [[0.04, 0.0], [0.26, 0.10], [0.54, 0.14], [0.70, -0.05], [0.94, 0.0]]
			work["turn"] = [[0.04, 0.0], [0.30, 0.10], [0.72, 0.08], [0.94, 0.0]]
			work["nose"] = [[0.16, 0.0], [0.42, 0.05], [0.54, -0.07], [0.66, -0.04], [0.71, 0.05], [0.94, 0.0]]
			work["back"] = [[0.50, 0.0], [0.64, -0.012], [0.71, 0.034], [0.90, 0.0]]
		"cord":
			for pull: Array in [[0.24, 0.33, 0.43], [0.47, 0.55, 0.66]]:
				work["cant"].append_array([[pull[0], 0.0], [pull[1], 0.17], [pull[2], 0.0]])
				work["nose"].append_array([[pull[0], 0.0], [pull[1], 0.10], [pull[2], 0.0]])
				work["rise"].append_array([[pull[0], 0.0], [pull[1], 0.018], [pull[2], 0.0]])
		"cylinder":
			# Tip the muzzle up to dump the cases, down to feed it, and flick the cylinder shut.
			work["cant"] = [[0.06, 0.0], [0.19, -0.20], [0.40, -0.10], [0.79, -0.14], [0.87, 0.16], [0.98, 0.0]]
			work["nose"] = [[0.18, 0.0], [0.29, 0.34], [0.36, 0.22], [0.50, -0.20], [0.70, -0.24], [0.82, 0.0], [0.90, 0.07], [0.98, 0.0]]
			work["rise"] = [[0.24, 0.0], [0.30, 0.018], [0.38, 0.0], [0.62, 0.0], [0.68, -0.014], [0.76, 0.0]]
		"crossbow":
			# Lean on it to draw the string, let the latch take it, then press the bolt down.
			work["cant"] = [[0.05, 0.0], [0.38, 0.07], [0.44, -0.03], [0.60, 0.10], [0.85, 0.05], [0.97, 0.0]]
			work["nose"] = [[0.10, 0.0], [0.38, -0.12], [0.43, 0.05], [0.55, 0.0], [0.85, -0.05], [0.96, 0.0]]
			work["back"] = [[0.13, 0.0], [0.38, 0.026], [0.42, -0.008], [0.50, 0.0]]
		"pistol":
			var free := Weapons.GLOCK_MAG_OUT if kind == "glock" else 0.13
			var seat := Weapons.GLOCK_MAG_SEATED if kind == "glock" else 0.81
			# A flick drops the magazine; the palm drives the next one up into the grip.
			work["cant"] = [[0.02, 0.0], [free + 0.06, 0.26], [0.42, 0.16], [seat - 0.07, 0.20], [seat, 0.04], [seat + 0.05, -0.08], [0.99, 0.0]]
			work["turn"] = [[0.04, 0.0], [free + 0.08, 0.09], [seat - 0.05, 0.05], [seat + 0.04, 0.0]]
			work["nose"] = [[0.02, 0.0], [free + 0.03, 0.17], [free + 0.14, 0.04], [seat - 0.06, 0.0], [seat, 0.13], [seat + 0.045, 0.02]]
			work["rise"] = [[seat - 0.12, 0.0], [seat - 0.05, -0.010], [seat, 0.022], [seat + 0.06, 0.0]]
			if String(gun["finish"]) == "rack":
				work["nose"].append_array([[0.90, -0.07], [0.935, 0.09], [0.99, 0.0]])
				work["back"] = [[0.86, 0.0], [0.90, 0.020], [0.935, -0.014], [0.99, 0.0]]
			else:
				work["nose"].append_array([[0.885, 0.02], [0.91, -0.05], [0.99, 0.0]])
				work["back"] = [[0.87, 0.0], [0.90, -0.012], [0.98, 0.0]]
			return work
		_:
			return work
	var done := 0.80 if String(gun["style"]) == "shells" else 0.70
	match String(gun["finish"]):
		"tap":
			# The palm slaps the catch from the left.
			work["cant"].append_array([[done + 0.09, over], [done + 0.125, -0.10], [0.98, 0.0]])
			work["turn"].append_array([[done + 0.09, 0.0], [done + 0.125, -0.045], [0.97, 0.0]])
			work["back"].append_array([[done + 0.105, 0.0], [done + 0.135, -0.012], [0.96, 0.0]])
		"handle", "right":
			# Roll the bolt into view, haul it to the stop and let it slam shut.
			var lean := -0.17 if String(gun["finish"]) == "right" else 0.10
			work["cant"].append_array([[done + 0.08, lean], [done + 0.135, lean * 1.2], [done + 0.175, lean * 0.3], [0.99, 0.0]])
			work["nose"].append_array([[done + 0.085, 0.0], [done + 0.135, 0.085], [done + 0.17, -0.045], [0.99, 0.0]])
			work["back"].append_array([[done + 0.085, 0.0], [done + 0.135, 0.030], [done + 0.17, -0.016], [0.99, 0.0]])
		"pump":
			work["cant"].append_array([[0.88, 0.02], [0.925, -0.10], [0.96, 0.05], [1.0, 0.0]])
			work["nose"].append_array([[0.885, 0.0], [0.925, 0.12], [0.96, -0.055], [1.0, 0.0]])
			work["back"].append_array([[0.885, 0.0], [0.925, 0.036], [0.96, -0.020], [1.0, 0.0]])
	return work


## Where the reload has the weapon now: a shift in the view, then roll, turn and pitch.
static func working(kind: String, dry: bool, phase: float) -> Array[Vector3]:
	if phase < 0.0 or not DEFS.has(kind):
		return [Vector3.ZERO, Vector3.ZERO]
	var work: Dictionary = plan(kind, dry)["work"]
	return [Vector3(0.0, sample(work["rise"], phase), sample(work["back"], phase)),
		Vector3(sample(work["cant"], phase), sample(work["turn"], phase), sample(work["nose"], phase))]


## Sounds after a shot, in seconds from the trigger.
static func cycle_cues(kind: String) -> Array:
	var length := Weapons.cycle_time(kind)
	match String(Weapons.spec(kind).get("mode", "")):
		"bolt":
			return [[length * 0.26, "bolt_open"], [length * 0.55, "bolt_close"]]
		"pump":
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
	"pistol": {"push": 1.24, "climb": 1.18, "roll": 1.12, "turn": 0.24, "snap": 1.50, "damp": 0.62, "jolt": 1.05, "aim_push": 0.58, "aim_climb": 0.32, "aim_damp": 0.86,
		"attack": 260.0, "tail": 2.25, "tilt": 0.18, "tilt_rate": 9.0, "tilt_damp": 0.70},
	"smg": {"push": 1.32, "climb": 1.12, "roll": 1.38, "turn": 0.66, "snap": 1.40, "damp": 0.72, "jolt": 0.92, "aim_push": 0.54, "aim_climb": 0.26, "aim_damp": 0.90,
		"attack": 255.0, "tail": 2.45, "tilt": 0.22, "tilt_rate": 10.0, "tilt_damp": 0.76},
	"rifle": {"push": 1.40, "climb": 1.20, "roll": 1.16, "turn": 0.40, "snap": 1.42, "damp": 0.68, "jolt": 1.12, "aim_push": 0.54, "aim_climb": 0.28, "aim_damp": 0.88,
		"attack": 240.0, "tail": 2.30, "tilt": 0.18, "tilt_rate": 8.2, "tilt_damp": 0.72},
	"shotgun": {"push": 1.52, "climb": 1.36, "roll": 1.42, "turn": 0.18, "snap": 1.32, "damp": 0.56, "jolt": 1.58, "aim_push": 0.50, "aim_climb": 0.34, "aim_damp": 0.80,
		"attack": 205.0, "tail": 2.10, "tilt": 0.16, "tilt_rate": 5.6, "tilt_damp": 0.60},
	"dmr": {"push": 1.40, "climb": 1.26, "roll": 1.10, "turn": 0.16, "snap": 1.36, "damp": 0.62, "jolt": 1.20, "aim_push": 0.50, "aim_climb": 0.30, "aim_damp": 0.86,
		"attack": 200.0, "tail": 2.15, "tilt": 0.14, "tilt_rate": 6.0, "tilt_damp": 0.68},
	"sniper": {"push": 1.46, "climb": 1.32, "roll": 1.10, "turn": 0.12, "snap": 1.26, "damp": 0.60, "jolt": 1.42, "aim_push": 0.50, "aim_climb": 0.30, "aim_damp": 0.84,
		"attack": 175.0, "tail": 2.05, "tilt": 0.12, "tilt_rate": 4.8, "tilt_damp": 0.64},
	"heavy": {"push": 1.52, "climb": 1.06, "roll": 1.55, "turn": 0.48, "snap": 1.22, "damp": 0.76, "jolt": 1.46, "aim_push": 0.58, "aim_climb": 0.28, "aim_damp": 0.88,
		"attack": 190.0, "tail": 2.05, "tilt": 0.20, "tilt_rate": 6.2, "tilt_damp": 0.80},
	# Launchers, the crossbow, and anything not named below.
	"special": {"push": 1.32, "climb": 1.12, "roll": 1.20, "turn": 0.24, "snap": 1.18, "damp": 0.68, "jolt": 1.40, "aim_push": 0.52, "aim_climb": 0.32, "aim_damp": 0.84,
		"attack": 170.0, "tail": 1.95, "tilt": 0.15, "tilt_rate": 5.0, "tilt_damp": 0.70},
}
## Core guns keep their class spring, then take a small extra of climb and side wander so an
## AK still walks more than an M4, and a Glock still snaps more than an MPX.
const GUN_KICK := {
	"glock": {"climb": 1.06, "turn": 0.92},
	"m4": {"climb": 0.94, "turn": 0.86},
	"ak": {"climb": 1.10, "turn": 1.18},
	"mpx": {"climb": 0.92, "turn": 1.06},
	"uzi": {"climb": 1.04, "turn": 1.14},
	"mossberg": {"climb": 1.08, "turn": 0.90},
	"bolt": {"climb": 1.04, "turn": 0.84},
}
const FEEL_OF := {
	"m4": "rifle", "ak": "rifle", "scar": "rifle",
	"rattler": "smg", "uzi": "smg", "mpx": "smg", "glock": "pistol", "deagle": "pistol", "revolver": "pistol",
	"mossberg": "shotgun", "mac1014": "shotgun", "sawed_off": "shotgun", "svch": "dmr", "bolt": "sniper", "cal50": "sniper",
	"lmg_tan": "heavy",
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
	"mag_out": Vector3(0.002, -0.005, 0.0), "mag_in": Vector3(-0.004, 0.012, 0.0),
	"charge_back": Vector3(0.002, 0.0, 0.009), "charge_forward": Vector3(-0.003, 0.002, -0.012),
	"bolt_open": Vector3(0.004, 0.003, 0.006), "bolt_close": Vector3(-0.005, -0.002, -0.010),
	"pump_back": Vector3(0.002, -0.003, 0.012), "pump_forward": Vector3(-0.003, 0.003, -0.014),
	"shell_in": Vector3(0.001, 0.006, 0.0), "round_in": Vector3(0.001, -0.005, 0.0),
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
	return smoothstep(0.0, 0.09, phase) * (1.0 - smoothstep(0.90, 1.0, phase))
