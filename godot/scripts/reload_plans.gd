extends RefCounted
class_name ReloadPlans
## What happens in each weapon's reload, partial and empty: where both hands go, what they hold,
## how the gun is held up, which parts of it move, and which sound goes with each contact.
## reload_motion.gd turns a plan into places.
##
## Times run from 0 to 1 over the reload, so changing its length in weapons.gd keeps it all in step.
## Guns loaded a round at a time are as long as there are rounds to put in, and are worked out in
## seconds here (SHELLS, _bolt_rifle).
## Lengths are metres. "Eye" places are in front of the camera: X right, Y up, Z back.

const WRIST := -0.105
const POUCH := Vector3(-0.09, -0.47, -0.27)

var _kind := ""
var _made := {}
var _left: Array = []
var _right: Array = []


func build(kind: String, dry: bool, rounds: int) -> Dictionary:
	_kind = kind
	_left = []
	_right = []
	var gun := Weapons.spec(kind)
	_made = {
		"kind": kind,
		# Parts of the gun, each a track of [time, value].
		"action": [], "lift": [], "handle": [], "pump": [], "cover": [], "swing": [], "eject": [], "cock": [], "draw": [], "spin": [], "spent_cases": [2.0, 2.0],
		# When the empty cases fall out of a launcher.
		"throws": 2.0,
		"cues": [], "gun": [], "press": [],
		# What is being loaded: where it sits, on which part, and what it turns about in the hand.
		"seat": Vector3.ZERO, "origin": Vector3.ZERO, "load_on": "", "pin": Vector3.ZERO, "middle": Vector3.ZERO,
		# When a hand holds it, when it waits part way in, and when it is not there at all.
		"hold": [], "stay": [], "gone": [],
		# When the old magazine is let go, and how it leaves.
		"drop": -1.0, "drop_slide": 0.0, "drop_way": Vector3.ZERO, "drop_from": Transform3D.IDENTITY, "drop_toss": Vector3.ZERO, "drop_spin": Vector3.ZERO,
		"seconds": float(gun.get("reload_dry" if dry else "reload", gun.get("reload", 2.0))),
		# When each round is in, for guns that are loaded one at a time.
		"loads": [],
	}
	if WeaponHandling.DEFS.has(kind):
		match kind:
			"glock", "m18", "m1911", "staccato":
				_glock(dry)
			"deagle":
				_deagle(dry)
			"revolver":
				_revolver()
			"m4", "scar", "rattler", "honeybadger", "mcx_spear":
				_catch_rifle(dry)
			"mp5" when dry:
				_slap()
			"mpx", "uzi", "mp5", "aug", "tavor", "mp7", "mp9":
				_handle_gun(dry)
			"m79", "pipe_shotgun":
				_break_open()
			"mgl":
				_drum(rounds)
			"ak", "svch", "cal50", "mini14", "ruger22", "galil", "vss":
				_rocked_rifle(dry)
			"lmg_tan":
				_machine_gun(dry)
			"mossberg", "ksg", "mac1014", "spas12", "sawed_off", "lever3030":
				_shotgun(dry, rounds)
			"bolt":
				_bolt_rifle(rounds)
			"crossbow":
				_crossbow()
			"bow":
				_bow()
			"rpg":
				_launcher()
			"chainsaw":
				_chainsaw()
			"flamethrower":
				_gas_bottle()
	if _left.is_empty():
		_rest(0.0)
	if _right.is_empty():
		_right.append({"t": 0.0, "on": "rest"})
	if (_made["gun"] as Array).is_empty():
		_view(0.0, Vector3(0.10, -0.17, -0.46), Vector3(0.4, 0.3, 0.3))
	# The gun is brought up, and at the end the hand closes on it again.
	_cue(0.02, "lift")
	if _left.size() > 1 and _left[-1]["on"] == "rest":
		_cue(float(_left[-1]["t"]) - 0.02 / float(_made["seconds"]), "hold")
	(_made["gun"] as Array).sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_made["left"] = _left
	_made["right"] = _right
	(_made["cues"] as Array).sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return _made


# The words a plan is written in. Each adds the next place for the left hand unless it says so.

func _rest(t: float) -> void:
	_left.append({"t": t, "on": "rest"})


## In front of the eye: where the wrist is, which way the fingers point and the palm faces.
func _eye(t: float, at: Vector3, fingers: Vector3, palm: Vector3, more := {}) -> void:
	var y := fingers.normalized()
	var x := (palm - y * palm.dot(y)).normalized()
	_left.append({"t": t, "on": "eye", "at": Transform3D(Basis(x, y, x.cross(y)), at)}.merged(more))


## Down at the belt, out of sight.
func _belt(t: float, grip := "", more := {}) -> void:
	_eye(t, POUCH, Vector3(0.40, -0.45, -1.0), Vector3(1.0, 0.1, 0.4), {"belt": 1.0, "pose": grip, "stop": true}.merged(more))


## On a part of the gun.
func _on(t: float, grip: String, more := {}) -> void:
	_left.append({"t": t, "on": grip}.merged(more))


## On what is being loaded, while that is `off` from its seat and turned by `turn`.
func _load(t: float, grip: String, off: Vector3, turn := Vector3.ZERO, more := {}) -> void:
	_left.append({"t": t, "on": grip, "load": true, "off": off, "turn": turn}.merged(more))


func _right_on(t: float, grip: String, more := {}) -> void:
	_right.append({"t": t, "on": grip}.merged(more))


## The gun held up to the eye: where, then its roll (over to the right), turn (muzzle to the
## left) and pitch (muzzle up). It is given for a wrist WRIST behind the gun's middle, so that the
## arm is as far from the eye on every gun.
func _view(t: float, at: Vector3, lean: Vector3) -> void:
	var wrist := ReloadMotion.grip(_kind, "grip").at.origin.x
	(_made["gun"] as Array).append([t, at + Vector3(0.0, 0.0, wrist - WRIST), lean])


func _hold(from: float, to: float, grip: String) -> void:
	(_made["hold"] as Array).append([from, to, ReloadMotion.grip(_kind, grip).at])


## No hand is on it: it waits `off` from its seat, or slides from there to `till`.
func _stay(from: float, to: float, off: Vector3, till := off) -> void:
	(_made["stay"] as Array).append([from, to, off, till])


func _gone(from: float, to: float) -> void:
	(_made["gone"] as Array).append([from, to])


func _cue(t: float, sound: String) -> void:
	(_made["cues"] as Array).append([t, sound])


## Contact sounds that start with a rattle land their hit this long after they begin.
func _hit(t: float, sound: String) -> void:
	_cue(t - 0.085 / float(_made["seconds"]), sound)


## The magazine that was let go reaches the ground.
func _land() -> void:
	_cue(float(_made["drop"]) + (float(_made["drop_slide"]) + 0.50) / float(_made["seconds"]), "mag_land")


# Pistols

func _glock(dry: bool) -> void:
	# The way up into the grip, and where the magazine is held and turned.
	var ways: Array = {
		"glock": [Vector3(0.281, 0.960, 0.0), Vector3(-0.012, -0.044, 0.0), Vector3(-0.006, 0.0, 0.0)],
		"m18": [Vector3(0.236, 0.972, 0.0), Vector3(-0.028, -0.044, 0.0), Vector3(-0.020, 0.0, 0.0)],
		"m1911": [Vector3(0.256, 0.967, 0.0), Vector3(-0.040, -0.044, 0.0), Vector3(-0.028, 0.0, 0.0)],
		"staccato": [Vector3(0.220, 0.975, 0.0), Vector3(-0.050, -0.064, 0.0), Vector3(-0.040, 0.0, 0.0)],
	}[_kind]
	var up: Vector3 = ways[0]
	var deep := up * -0.046
	var clear := up * -0.104
	_made["pin"] = ways[1]
	_made["middle"] = ways[2]
	_rest(0.0)
	_view(0.00, Vector3(0.120, -0.170, -0.420), Vector3(0.10, 0.20, 0.05))
	if dry:
		# The thumb drops the empty one while the other hand is already on its way down.
		_made["press"].append([0.095, 0.050, 0, [0.10, 0.10, 0.0, 0.30, 0.25]])
		_made["drop"] = 0.100
		_made["drop_slide"] = 0.080
		_made["drop_way"] = up * -0.100
		_made["drop_toss"] = Vector3(-0.22, -0.10, 0.02)
		_made["drop_spin"] = Vector3(0.6, 0.5, 2.6)
		_land()
		_gone(0.100, 0.188)
		_cue(0.095, "mag_out_pistol")
		_belt(0.180, "mag")
		_belt(0.195, "mag")
		_cue(0.182, "grab")
		_load(0.325, "mag", clear + Vector3(0.085, -0.008, -0.035), Vector3(0.16, 0.30, -0.42))
		_load(0.415, "mag", clear)
		_load(0.490, "mag", deep, Vector3.ZERO, {"go": "line"})
		_hold(0.187, 0.490, "mag")
		_stay(0.490, 0.560, deep)
		_load(0.525, "mag", deep, Vector3.ZERO, {"open": 0.9, "clear": Vector3(0.022, -0.040, -0.030)})
		_load(0.560, "push", deep, Vector3.ZERO, {"go": "hit"})
		_load(0.585, "push", Vector3.ZERO, Vector3.ZERO, {"go": "hit"})
		_hold(0.560, 0.585, "push")
		_hit(0.585, "mag_in_pistol")
		_load(0.620, "push", Vector3.ZERO, Vector3.ZERO, {"open": 0.3, "clear": up * -0.006})
		# Then over the top for the slide, which the two hands pull apart.
		_on(0.655, "rack", {"part": "action", "open": 1.0, "clear": Vector3(-0.020, -0.075, -0.075)})
		_on(0.700, "rack", {"part": "action", "open": 0.7, "clear": Vector3(0.004, 0.010, -0.022)})
		_on(0.730, "rack", {"part": "action", "stop": true})
		_on(0.785, "rack", {"part": "action", "clear": Vector3(-0.004, 0.0, 0.0), "stop": true})
		_on(0.825, "rack", {"open": 0.7, "clear": Vector3(-0.070, 0.026, -0.022)})
		_made["action"] = [[0.784, 1.0], [0.804, 0.0]]
		_cue(0.738, "charge_back_slide")
		_cue(0.785, "charge_forward_slide")
		_on(0.920, "support", {"open": 0.6, "clear": Vector3(-0.004, -0.020, -0.040)})
		_rest(0.985)
		_view(0.09, Vector3(0.105, -0.095, -0.365), Vector3(0.10, 0.72, 0.42))
		_view(0.17, Vector3(0.108, -0.078, -0.318), Vector3(0.14, 0.92, 0.56))
		_view(0.28, Vector3(0.112, -0.090, -0.312), Vector3(0.18, 0.98, 0.46))
		_view(0.42, Vector3(0.098, -0.076, -0.312), Vector3(0.16, 0.94, 0.54))
		_view(0.555, Vector3(0.094, -0.092, -0.312), Vector3(0.12, 0.90, 0.48))
		_view(0.600, Vector3(0.096, -0.064, -0.318), Vector3(0.08, 0.80, 0.64))
		_view(0.700, Vector3(0.078, -0.108, -0.365), Vector3(-0.42, 0.22, 0.78))
		_view(0.735, Vector3(0.080, -0.110, -0.370), Vector3(-0.46, 0.20, 0.82))
		_view(0.782, Vector3(0.084, -0.100, -0.370), Vector3(-0.52, 0.24, 0.90))
		_view(0.830, Vector3(0.080, -0.122, -0.405), Vector3(-0.38, 0.14, 0.58))
		_view(1.00, Vector3(0.130, -0.200, -0.440), Vector3(-0.04, 0.02, -0.04))
		return
	# There are rounds left, so the hand saves the old magazine before it brings a new one.
	_load(0.105, "mag", deep, Vector3.ZERO, {"open": 0.9, "clear": Vector3(0.030, -0.050, -0.030)})
	_load(0.165, "mag", deep, Vector3.ZERO, {"stop": true})
	_made["press"].append([0.125, 0.050, 0, [0.10, 0.10, 0.0, 0.30, 0.25]])
	_cue(0.122, "mag_out_pistol")
	_stay(0.122, 0.165, Vector3.ZERO, deep)
	_load(0.240, "mag", clear, Vector3.ZERO, {"go": "line"})
	_belt(0.400, "mag")
	_belt(0.425, "mag")
	_hold(0.165, 0.400, "mag")
	_gone(0.400, 0.412)
	_hold(0.412, 0.695, "mag")
	_cue(0.405, "grab")
	_load(0.560, "mag", clear + Vector3(0.085, -0.008, -0.035), Vector3(0.16, 0.30, -0.42))
	_load(0.620, "mag", clear)
	_load(0.695, "mag", deep, Vector3.ZERO, {"go": "line"})
	_stay(0.695, 0.765, deep)
	_load(0.730, "mag", deep, Vector3.ZERO, {"open": 0.9, "clear": Vector3(0.022, -0.040, -0.030)})
	_load(0.765, "push", deep, Vector3.ZERO, {"go": "hit"})
	_load(0.790, "push", Vector3.ZERO, Vector3.ZERO, {"go": "hit"})
	_hold(0.765, 0.790, "push")
	_hit(0.790, "mag_in_pistol")
	_load(0.825, "push", Vector3.ZERO, Vector3.ZERO, {"open": 0.3, "clear": up * -0.006})
	_on(0.910, "support", {"open": 0.6, "clear": Vector3(-0.004, -0.020, -0.040)})
	_rest(0.985)
	_view(0.12, Vector3(0.105, -0.085, -0.335), Vector3(0.12, 0.80, 0.50))
	_view(0.24, Vector3(0.112, -0.064, -0.318), Vector3(0.16, 0.96, 0.62))
	_view(0.40, Vector3(0.118, -0.092, -0.312), Vector3(0.20, 1.00, 0.44))
	_view(0.62, Vector3(0.098, -0.076, -0.312), Vector3(0.16, 0.94, 0.54))
	_view(0.760, Vector3(0.094, -0.092, -0.312), Vector3(0.12, 0.90, 0.48))
	_view(0.805, Vector3(0.096, -0.064, -0.312), Vector3(0.08, 0.82, 0.64))
	_view(1.00, Vector3(0.130, -0.200, -0.440), Vector3(-0.04, 0.02, -0.04))


## Heavier than the Glock and worked slower. Empty, the whole hand goes over the slide to let it go.
func _deagle(dry: bool) -> void:
	var up := Vector3(0.122, 0.993, 0.0)
	var deep := up * -0.055
	var clear := up * -0.125
	_made["pin"] = Vector3(0.0, -0.046, 0.0)
	_made["middle"] = Vector3(0.005, 0.012, 0.0)
	var t: Array[float] = [0.180, 0.205, 0.320, 0.400, 0.480]
	_rest(0.0)
	_view(0.00, Vector3(0.115, -0.175, -0.430), Vector3(0.20, 0.12, 0.20))
	if dry:
		_made["drop"] = 0.085
		_made["drop_slide"] = 0.110
		_made["drop_way"] = clear
		_made["drop_toss"] = Vector3(-0.08, 0.0, 0.04)
		_made["drop_spin"] = Vector3(0.8, 0.6, -2.4)
		_land()
		_gone(0.085, 0.190)
		_cue(0.080, "mag_out_pistol")
		_made["press"].append([0.080, 0.045, 0, [0.10, 0.10, 0.0, 0.30, 0.25]])
		_view(0.10, Vector3(0.110, -0.087, -0.365), Vector3(0.11, 0.82, 0.58))
		_view(0.22, Vector3(0.097, -0.097, -0.345), Vector3(0.14, 0.90, 0.44))
	else:
		t = [0.360, 0.390, 0.510, 0.590, 0.670]
		_load(0.115, "mag", deep, Vector3.ZERO, {"open": 0.8, "clear": Vector3(-0.004, -0.014, -0.014)})
		_load(0.160, "mag", deep, Vector3.ZERO, {"stop": true})
		_made["press"].append([0.115, 0.045, 0, [0.10, 0.10, 0.0, 0.30, 0.25]])
		_cue(0.112, "mag_out_pistol")
		_stay(0.112, 0.160, Vector3.ZERO, deep)
		_load(0.240, "mag", clear, Vector3.ZERO, {"go": "line"})
		_hold(0.160, 0.360, "mag")
		_gone(0.360, 0.378)
		_view(0.14, Vector3(0.105, -0.087, -0.360), Vector3(0.12, 0.84, 0.54))
		_view(0.25, Vector3(0.097, -0.070, -0.345), Vector3(0.13, 0.88, 0.58))
		_view(0.40, Vector3(0.095, -0.097, -0.345), Vector3(0.14, 0.90, 0.42))
	_belt(t[0], "mag")
	_belt(t[1], "mag")
	_cue(t[0] + 0.012, "grab")
	_load(t[2], "mag", clear + Vector3(0.085, -0.012, -0.035), Vector3(0.16, 0.30, -0.42))
	_load(t[3], "mag", clear)
	_load(t[4], "mag", deep, Vector3.ZERO, {"go": "line"})
	_hold(t[1] - 0.012, t[4], "mag")
	_stay(t[4], t[4] + 0.100, deep)
	_load(t[4] + 0.040, "mag", deep, Vector3.ZERO, {"open": 0.9, "clear": Vector3(-0.012, -0.030, -0.035)})
	_load(t[4] + 0.078, "push", deep, Vector3.ZERO, {"open": 0.5, "clear": up * -0.045})
	_load(t[4] + 0.100, "push", deep, Vector3.ZERO, {"go": "hit"})
	_load(t[4] + 0.122, "push", Vector3.ZERO, Vector3.ZERO, {"go": "hit"})
	_hold(t[4] + 0.100, t[4] + 0.122, "push")
	_hit(t[4] + 0.122, "mag_in_pistol")
	_load(t[4] + 0.155, "push", Vector3.ZERO, Vector3.ZERO, {"open": 0.4, "clear": up * -0.012})
	_view(t[3], Vector3(0.090, -0.072, -0.335), Vector3(0.13, 0.88, 0.52))
	_view(t[4] + 0.085, Vector3(0.087, -0.084, -0.335), Vector3(0.11, 0.85, 0.50))
	_view(t[4] + 0.130, Vector3(0.089, -0.062, -0.335), Vector3(0.10, 0.82, 0.62))
	if dry:
		_on(0.690, "rack", {"part": "action", "open": 1.0, "clear": Vector3(-0.020, -0.075, -0.075)})
		_on(0.740, "rack", {"part": "action", "open": 0.7, "clear": Vector3(0.004, 0.010, -0.022)})
		_on(0.775, "rack", {"part": "action", "stop": true})
		_on(0.825, "rack", {"part": "action", "clear": Vector3(-0.004, 0.0, 0.0), "stop": true})
		_on(0.860, "rack", {"open": 0.7, "clear": Vector3(-0.075, 0.018, -0.012)})
		_made["action"] = [[0.824, 1.0], [0.846, 0.0]]
		_cue(0.780, "charge_back_heavy")
		_cue(0.826, "charge_forward_heavy")
		_view(0.735, Vector3(0.078, -0.112, -0.370), Vector3(-0.42, 0.22, 0.74))
		_view(0.775, Vector3(0.080, -0.114, -0.375), Vector3(-0.46, 0.20, 0.78))
		_view(0.822, Vector3(0.084, -0.104, -0.358), Vector3(-0.54, 0.24, 0.90))
		_view(0.858, Vector3(0.080, -0.126, -0.405), Vector3(-0.38, 0.14, 0.52))
		_rest(0.965)
	else:
		_rest(0.950)
	_view(1.00, Vector3(0.150, -0.215, -0.450), Vector3(0.0, 0.02, -0.04))


## Out rolls the cylinder, the muzzle goes up and the cases are punched free, then six go in at once.
func _revolver() -> void:
	_made["swing"] = [[0.090, 0.0], [0.165, 1.0], [0.790, 1.0], [0.850, 0.0]]
	_made["eject"] = [[0.255, 0.0], [0.290, 1.0], [0.350, 0.0]]
	_made["spent_cases"] = [0.290, 0.680]
	_made["cock"] = [[0.900, 0.0], [0.960, 1.0]]
	_made["load_on"] = "crane"
	_made["seat"] = Vector3(0.031, 0.0675, 0.0)
	_made["origin"] = _made["seat"]
	_gone(0.0, 0.440)
	_gone(0.680, 1.0)
	_rest(0.0)
	_on(0.080, "cyl", {"stop": true})
	_on(0.170, "cyl", {"clear": Vector3(0.0, -0.030, -0.030)})
	_on(0.235, "cyl", {"clear": Vector3(0.055, -0.020, -0.050)})
	_on(0.290, "cyl", {"clear": Vector3(0.018, -0.020, -0.050), "go": "hit"})
	_belt(0.420, "loader")
	_belt(0.455, "loader")
	_cue(0.440, "grab")
	_hold(0.440, 0.680, "loader")
	# It fits any way round, so the wrist need not follow the cylinder's roll.
	var round := Vector3(1.45, 0.0, 0.0)
	_load(0.560, "loader", Vector3(-0.105, 0.0, 0.0), round + Vector3(0.0, 0.0, -0.20))
	_load(0.620, "loader", Vector3(-0.052, 0.0, 0.0), round)
	_load(0.675, "loader", Vector3.ZERO, round, {"go": "line"})
	_load(0.715, "loader", Vector3(-0.050, 0.0, 0.0), round, {"open": 0.6})
	_on(0.775, "cyl", {"open": 0.5, "clear": Vector3(0.0, -0.030, -0.045)})
	_on(0.850, "cyl", {"go": "hit"})
	_rest(0.955)
	_cue(0.090, "cylinder_open")
	_cue(0.255, "cylinder_eject")
	_cue(0.290 + 0.48 / float(_made["seconds"]), "cases_land")
	_cue(0.655, "cylinder_load")
	_cue(0.838, "cylinder_close")
	_view(0.00, Vector3(0.120, -0.185, -0.440), Vector3(0.0, 0.14, 0.10))
	_view(0.10, Vector3(0.095, -0.105, -0.335), Vector3(0.10, 0.66, 0.26))
	_view(0.19, Vector3(0.100, -0.095, -0.325), Vector3(0.18, 0.80, 0.55))
	_view(0.29, Vector3(0.100, -0.085, -0.325), Vector3(0.16, 0.70, 1.00))
	_view(0.36, Vector3(0.095, -0.100, -0.330), Vector3(0.12, 0.60, 0.62))
	_view(0.53, Vector3(0.100, -0.100, -0.400), Vector3(0.06, 0.62, -0.06))
	_view(0.67, Vector3(0.100, -0.108, -0.405), Vector3(0.04, 0.58, -0.12))
	_view(0.78, Vector3(0.080, -0.115, -0.335), Vector3(0.16, 0.46, 0.14))
	_view(0.86, Vector3(0.075, -0.130, -0.340), Vector3(-0.20, 0.16, 0.16))
	_view(1.00, Vector3(0.160, -0.215, -0.450), Vector3(0.0, 0.03, -0.04))


# Magazines

## The empty one falls out on its own while the hand is already on its way to the next.
func _let_fall(t: float, slide: float, clear: Vector3, middle: Vector3, toss: Vector3, spin: Vector3) -> void:
	_made["drop"] = t
	_made["drop_slide"] = slide
	_made["drop_way"] = clear
	_made["middle"] = middle
	_made["drop_toss"] = toss
	_made["drop_spin"] = spin
	_land()
	# The first finger presses the catch.
	_made["press"].append([t - 0.005, 0.035, 1, [0.12, -0.05, 0.0, 0.18, 0.10]])


## Take the old magazine out, keep it, and come back with a full one. Ends in line with the well.
func _trade(t: Array, clear: Vector3, metal: String, aside := Vector3(0.060, -0.045, -0.045), turned := Vector3(0.12, 0.24, -0.26)) -> void:
	_on(t[0] - 0.045, "mag", {"open": 0.8, "clear": Vector3(-0.010, -0.018, -0.030)})
	_on(t[0], "mag", {"stop": true})
	_cue(t[0], "mag_out_" + metal)
	_load(t[1], "mag", clear, Vector3.ZERO, {"go": "line"})
	_belt(t[2], "mag")
	_hold(t[0], t[2], "mag")
	_gone(t[2], t[2] + 0.015)
	_fetch([t[2] + 0.030, t[3], t[4]], clear, aside, turned)


## A full one from the belt: grabbed, shown to the eye as it turns upright, and lined up.
func _fetch(t: Array, clear: Vector3, aside := Vector3(0.060, -0.045, -0.045), turned := Vector3(0.12, 0.24, -0.26)) -> void:
	_belt(t[0], "mag")
	_cue(t[0] - 0.015, "grab")
	_load(t[1], "mag", clear + aside, turned)
	_load(t[2], "mag", clear)


## Straight up into its catch.
func _seat(t: float, from: float, metal: String) -> void:
	_load(t, "mag", Vector3.ZERO, Vector3.ZERO, {"go": "hit"})
	_hold(from, t, "mag")
	_hit(t, "mag_in_" + metal)


## A palm on the floor of it, to be sure.
func _pat(t: float) -> void:
	_on(t - 0.045, "mag", {"open": 0.9, "clear": Vector3(-0.015, -0.035, -0.040)})
	_on(t - 0.018, "push", {"open": 0.5, "clear": Vector3(0.0, -0.045, 0.0)})
	_on(t, "push", {"go": "hit"})
	_cue(t, "mag_pat")
	_on(t + 0.030, "push", {"open": 0.4, "clear": Vector3(0.0, -0.012, 0.0)})


## Rifles whose bolt stays back when they run dry: the palm sends it home.
func _catch_rifle(dry: bool) -> void:
	var gun: Dictionary = {
		"m4": {"clear": Vector3(-0.004, -0.050, 0.0), "middle": Vector3(0.150, 0.030, 0.0), "at": Vector3(0.0, 0.0, 0.0), "metal": "poly", "charge": "light"},
		"honeybadger": {"clear": Vector3(-0.004, -0.050, 0.0), "middle": Vector3(0.150, 0.030, 0.0), "at": Vector3(0.0, 0.0, 0.0), "metal": "poly", "charge": "light"},
		"mcx_spear": {"clear": Vector3(-0.004, -0.060, 0.0), "middle": Vector3(0.148, 0.045, 0.0), "at": Vector3(0.0, 0.0, 0.0), "metal": "poly", "charge": "heavy"},
		"scar": {"clear": Vector3(0.0, -0.062, 0.0), "middle": Vector3(0.152, 0.042, 0.0), "at": Vector3(0.0, -0.005, 0.0), "metal": "steel", "charge": "heavy"},
		"rattler": {"clear": Vector3(-0.006, -0.075, 0.0), "middle": Vector3(0.165, -0.030, 0.0), "at": Vector3(0.0, 0.020, 0.0), "metal": "poly", "charge": "light"},
	}[_kind]
	var clear: Vector3 = gun["clear"]
	var middle: Vector3 = gun["middle"]
	var at: Vector3 = gun["at"]
	var metal: String = gun["metal"]
	_made["pin"] = middle
	_made["middle"] = middle
	_rest(0.0)
	_view(0.00, at + Vector3(0.125, -0.175, -0.430), Vector3(0.12, 0.14, 0.10))
	if dry:
		_let_fall(0.075, 0.090, clear, middle, Vector3(-0.12, -0.10, 0.02), Vector3(0.9, 0.5, -1.6))
		_cue(0.070, "mag_out_" + metal)
		_gone(0.075, 0.195)
		_fetch([0.200, 0.335, 0.425], clear)
		_seat(0.490, 0.190, metal)
		_on(0.545, "mag", {"open": 0.9, "clear": Vector3(-0.030, -0.010, -0.040)})
		_on(0.655, "catch", {"open": 0.5, "clear": Vector3(-0.012, 0.010, -0.070)})
		_on(0.690, "catch", {"go": "hit"})
		_on(0.720, "catch", {"clear": Vector3(0.0, 0.0, -0.004)})
		_rest(0.900)
		_made["action"] = [[0.690, 1.0], [0.708, 0.0]]
		_cue(0.688, "charge_forward_" + String(gun["charge"]))
		_view(0.09, at + Vector3(0.125, -0.120, -0.410), Vector3(0.15, 0.70, 0.41))
		_view(0.22, at + Vector3(0.110, -0.120, -0.385), Vector3(0.20, 0.78, 0.33))
		_view(0.42, at + Vector3(0.102, -0.100, -0.370), Vector3(0.19, 0.78, 0.37))
		_view(0.47, at + Vector3(0.102, -0.104, -0.370), Vector3(0.18, 0.77, 0.34))
		_view(0.505, at + Vector3(0.104, -0.082, -0.372), Vector3(0.17, 0.75, 0.43))
		_view(0.655, at + Vector3(0.082, -0.140, -0.375), Vector3(0.30, 0.34, 0.20))
		_view(0.700, at + Vector3(0.092, -0.140, -0.378), Vector3(0.20, 0.28, 0.17))
	else:
		_trade([0.130, 0.195, 0.330, 0.490, 0.580], clear, metal)
		_seat(0.650, 0.350, metal)
		_pat(0.755)
		_rest(0.930)
		_view(0.13, at + Vector3(0.120, -0.120, -0.395), Vector3(0.16, 0.72, 0.39))
		_view(0.21, at + Vector3(0.110, -0.098, -0.380), Vector3(0.19, 0.76, 0.45))
		_view(0.36, at + Vector3(0.110, -0.120, -0.380), Vector3(0.20, 0.78, 0.33))
		_view(0.58, at + Vector3(0.102, -0.100, -0.370), Vector3(0.19, 0.78, 0.37))
		_view(0.63, at + Vector3(0.102, -0.104, -0.370), Vector3(0.18, 0.77, 0.34))
		_view(0.665, at + Vector3(0.104, -0.084, -0.372), Vector3(0.17, 0.75, 0.43))
		_view(0.740, at + Vector3(0.108, -0.102, -0.378), Vector3(0.15, 0.72, 0.35))
		_view(0.768, at + Vector3(0.110, -0.088, -0.380), Vector3(0.13, 0.69, 0.40))
	_view(1.00, at + Vector3(0.150, -0.195, -0.440), Vector3(-0.06, 0.05, -0.01))


## Submachine guns: a quick swap, then the charging handle for an empty one. The MPX has stayed open,
## so a short tug lets its bolt go. The Uzi's bolt has gone forward and is hauled all the way back.
func _handle_gun(dry: bool) -> void:
	var gun: Dictionary = {
		"mpx": {"clear": Vector3(-0.010, -0.085, 0.0), "middle": Vector3(0.195, -0.010, 0.0), "at": Vector3(0.0, 0.0, 0.0), "metal": "poly", "charge": "light", "pull": 0.0615, "lean": Vector3(-0.40, 0.40, 0.08)},
		"mp5": {"clear": Vector3(-0.022, -0.080, 0.0), "middle": MP5_MAG, "at": Vector3(0.0, 0.0, 0.0), "metal": "steel"},
		"aug": {"clear": Vector3(-0.012, -0.135, 0.0), "middle": Vector3(-0.108, 0.045, 0.0), "at": Vector3(0.0, 0.055, -0.115), "metal": "poly", "charge": "light", "pull": 0.050, "lean": Vector3(-0.30, 0.34, 0.06)},
		"tavor": {"clear": Vector3(0.020, -0.135, 0.0), "middle": Vector3(-0.116, 0.000, 0.0), "at": Vector3(0.0, 0.055, -0.115), "metal": "poly", "charge": "light", "pull": 0.048, "lean": Vector3(-0.30, 0.34, 0.06)},
		"mp7": {"clear": Vector3(-0.014, -0.090, 0.0), "middle": Vector3(0.006, -0.060, 0.0), "at": Vector3(-0.025, 0.030, 0.0), "metal": "poly", "charge": "light", "pull": 0.055, "lean": Vector3(-0.40, 0.40, 0.08)},
		"mp9": {"clear": Vector3(0.0, -0.130, 0.0), "middle": Vector3(-0.018, -0.090, 0.0), "at": Vector3(-0.025, 0.040, 0.0), "metal": "poly", "charge": "light", "pull": 0.050, "lean": Vector3(-0.20, 0.44, 0.06)},
		"uzi": {"clear": Vector3(0.0, -0.075, 0.0), "middle": Vector3(0.004, -0.066, 0.0), "at": Vector3(-0.030, 0.030, 0.0), "metal": "steel", "charge": "heavy", "pull": 0.0765, "lean": Vector3(-0.42, 0.42, 0.12)},
	}[_kind]
	var clear: Vector3 = gun["clear"]
	var middle: Vector3 = gun["middle"]
	var at: Vector3 = gun["at"]
	var metal: String = gun["metal"]
	var open_bolt := _kind == "uzi"
	_made["pin"] = middle
	_made["middle"] = middle
	_rest(0.0)
	_view(0.00, at + Vector3(0.120, -0.175, -0.420), Vector3(0.12, 0.14, 0.10))
	if dry:
		_let_fall(0.070, 0.085, clear, middle, Vector3(-0.14, -0.10, 0.02), Vector3(1.1, 0.4, -2.2))
		_cue(0.065, "mag_out_" + metal)
		_gone(0.070, 0.185)
		_fetch([0.190, 0.320, 0.405], clear)
		_seat(0.465, 0.180, metal)
		_on(0.520, "mag", {"open": 0.9, "clear": Vector3(-0.030, -0.010, -0.040)})
		_on(0.640, "handle", {"part": "handle", "open": 0.7, "clear": Vector3(0.012, 0.022, -0.022)})
		_on(0.672, "handle", {"part": "handle", "stop": true})
		if open_bolt:
			_on(0.768, "handle", {"part": "handle", "stop": true})
			_on(0.810, "handle", {"open": 0.7, "clear": Vector3(-float(gun["pull"]) - 0.035, 0.012, -0.018)})
			_made["handle"] = [[0.675, 0.0], [0.755, 1.0], [0.768, 1.0], [0.788, 0.0]]
			_made["action"] = [[0.675, 0.0], [0.755, 1.0]]
			_cue(0.752, "charge_forward_heavy")
		else:
			_on(0.722, "handle", {"part": "handle", "stop": true})
			_on(0.765, "handle", {"open": 0.7, "clear": Vector3(-0.055, 0.012, -0.018)})
			_made["handle"] = [[0.678, 0.0], [0.712, 0.42], [0.722, 0.42], [0.734, 0.0]]
			_made["action"] = [[0.720, 1.0], [0.740, 0.0]]
			_cue(0.722, "charge_forward_light")
		_rest(0.945)
		_cue(0.678, "charge_back_" + String(gun["charge"]))
		var lean: Vector3 = gun["lean"]
		_view(0.09, at + Vector3(0.120, -0.115, -0.395), Vector3(0.16, 0.70, 0.45))
		_view(0.21, at + Vector3(0.105, -0.115, -0.375), Vector3(0.20, 0.78, 0.35))
		_view(0.41, at + Vector3(0.098, -0.095, -0.360), Vector3(0.19, 0.78, 0.39))
		_view(0.445, at + Vector3(0.098, -0.100, -0.360), Vector3(0.18, 0.77, 0.36))
		_view(0.480, at + Vector3(0.100, -0.076, -0.362), Vector3(0.17, 0.75, 0.47))
		_view(0.665, at + Vector3(0.078, -0.165, -0.400), lean)
		_view(0.755, at + Vector3(0.080, -0.160, -0.370), lean + Vector3(-0.05, 0.03, 0.09))
		_view(0.795, at + Vector3(0.086, -0.160, -0.408), lean + Vector3(0.02, -0.06, -0.05))
	else:
		if open_bolt:
			_made["action"] = [[0.0, 1.0], [1.0, 1.0]]
		_trade([0.125, 0.185, 0.315, 0.470, 0.560], clear, metal)
		_seat(0.625, 0.335, metal)
		_pat(0.730)
		_rest(0.915)
		_view(0.13, at + Vector3(0.115, -0.115, -0.385), Vector3(0.17, 0.72, 0.41))
		_view(0.20, at + Vector3(0.105, -0.090, -0.370), Vector3(0.20, 0.76, 0.47))
		_view(0.34, at + Vector3(0.105, -0.115, -0.370), Vector3(0.21, 0.78, 0.33))
		_view(0.56, at + Vector3(0.098, -0.095, -0.360), Vector3(0.19, 0.78, 0.39))
		_view(0.605, at + Vector3(0.098, -0.100, -0.360), Vector3(0.18, 0.77, 0.36))
		_view(0.640, at + Vector3(0.100, -0.078, -0.362), Vector3(0.17, 0.75, 0.46))
		_view(0.715, at + Vector3(0.104, -0.098, -0.368), Vector3(0.15, 0.72, 0.37))
		_view(0.745, at + Vector3(0.106, -0.082, -0.370), Vector3(0.13, 0.69, 0.43))
	_view(1.00, at + Vector3(0.150, -0.195, -0.440), Vector3(-0.06, 0.05, -0.01))


const MP5_MAG := Vector3(0.150, 0.020, 0.0)


## The MP5 closes on nothing when it runs dry. So its handle is hauled back first and hooked up into
## its notch, and once the full magazine is in, the palm slaps it down and the bolt flies home.
func _slap() -> void:
	var clear := Vector3(-0.022, -0.080, 0.0)
	_made["pin"] = MP5_MAG
	_made["middle"] = MP5_MAG
	_rest(0.0)
	_on(0.070, "handle", {"part": "handle", "open": 0.7, "clear": Vector3(0.012, 0.022, -0.022)})
	_on(0.105, "handle", {"part": "handle", "stop": true})
	_on(0.170, "handle", {"part": "handle", "stop": true})
	_on(0.205, "handle", {"part": "handle", "open": 0.8, "clear": Vector3(-0.020, 0.020, -0.035)})
	_made["handle"] = [[0.108, 0.0], [0.165, 1.0], [0.742, 1.0], [0.757, 0.0]]
	_made["action"] = [[0.108, 0.0], [0.165, 1.0], [0.742, 1.0], [0.760, 0.0]]
	_cue(0.108, "charge_back_light")
	_let_fall(0.240, 0.085, clear, MP5_MAG, Vector3(-0.14, -0.10, 0.02), Vector3(1.1, 0.4, -2.2))
	_cue(0.235, "mag_out_steel")
	_gone(0.240, 0.330)
	_fetch([0.335, 0.450, 0.530], clear)
	_seat(0.585, 0.325, "steel")
	_on(0.630, "mag", {"open": 0.9, "clear": Vector3(-0.030, -0.010, -0.040)})
	_on(0.705, "handle", {"part": "handle", "open": 0.9, "clear": Vector3(0.000, 0.085, -0.030)})
	_on(0.742, "handle", {"part": "handle", "open": 0.8, "clear": Vector3(0.004, 0.012, -0.004), "go": "hit"})
	_on(0.785, "handle", {"open": 0.8, "clear": Vector3(-0.030, -0.055, -0.035)})
	_cue(0.742, "charge_forward_light")
	_rest(0.930)
	_view(0.00, Vector3(0.120, -0.175, -0.420), Vector3(0.12, 0.14, 0.10))
	_view(0.10, Vector3(0.080, -0.160, -0.400), Vector3(-0.30, 0.36, 0.08))
	_view(0.17, Vector3(0.082, -0.155, -0.375), Vector3(-0.34, 0.38, 0.16))
	_view(0.26, Vector3(0.115, -0.115, -0.390), Vector3(0.16, 0.70, 0.45))
	_view(0.36, Vector3(0.105, -0.115, -0.375), Vector3(0.20, 0.78, 0.35))
	_view(0.53, Vector3(0.098, -0.095, -0.360), Vector3(0.19, 0.78, 0.39))
	_view(0.570, Vector3(0.098, -0.100, -0.360), Vector3(0.18, 0.77, 0.36))
	_view(0.600, Vector3(0.100, -0.076, -0.362), Vector3(0.17, 0.75, 0.47))
	_view(0.715, Vector3(0.080, -0.160, -0.400), Vector3(-0.32, 0.38, 0.14))
	_view(0.760, Vector3(0.084, -0.180, -0.405), Vector3(-0.26, 0.34, 0.02))
	_view(1.00, Vector3(0.150, -0.195, -0.440), Vector3(-0.06, 0.05, -0.01))


## The right hand leaves its grip, hauls a handle back, lets it fly and comes home.
func _haul(from: float, on: float, back: float, away: float, part: String, pull: float, charge: String) -> void:
	_right_on(from, "rest")
	_right_on(on - 0.025, "bolt", {"part": part, "open": 0.7, "clear": Vector3(0.012, 0.010, 0.030)})
	_right_on(on, "bolt", {"part": part, "stop": true})
	_right_on(back + 0.010, "bolt", {"part": part, "stop": true})
	_right_on(away + 0.030, "bolt", {"open": 0.7, "clear": Vector3(-pull - 0.030, -0.006, 0.026)})
	_right_on(minf(0.985, away + 0.130), "rest")
	_cue(on + 0.004, "charge_back_" + charge)
	_cue(back + 0.014, "charge_forward_" + charge)


## Magazines that are rocked out by the heel and hooked in by the toe. Empty, the old one is thrown
## clear. Then the left hand of the AK, the Mini-14 and the .22 reaches under the gun for the bolt, the SVCh's palm sends its bolt
## home, and the right arm hauls back the big one on the .50, which never stays open.
func _rocked_rifle(dry: bool) -> void:
	var gun: Dictionary = {
		"ak": {"toe": Vector3(0.185, 0.030, 0.0), "middle": Vector3(0.150, -0.055, 0.0), "at": Vector3(0.0, 0.025, 0.0), "metal": "steel", "size": 1.0, "hook": 0.50,
			true: [0.105, 0.155, 0.195, 0.232, 0.290, 0.310, 0.415, 0.480, 0.540], false: [0.105, 0.155, 0.210, 0.0, 0.330, 0.355, 0.500, 0.580, 0.655]},
		"mini14": {"toe": Vector3(0.140, 0.030, 0.0), "middle": Vector3(0.115, -0.045, 0.0), "at": Vector3(0.0, 0.025, 0.0), "metal": "steel", "size": 0.9, "hook": 0.42,
			true: [0.100, 0.150, 0.190, 0.226, 0.285, 0.305, 0.410, 0.478, 0.536], false: [0.105, 0.155, 0.210, 0.0, 0.330, 0.355, 0.500, 0.580, 0.652]},
		"galil": {"toe": Vector3(0.145, 0.030, 0.0), "middle": Vector3(0.125, -0.050, 0.0), "at": Vector3(0.0, 0.025, 0.0), "metal": "poly", "size": 1.0, "hook": 0.46,
			true: [0.100, 0.150, 0.190, 0.226, 0.285, 0.305, 0.410, 0.478, 0.536], false: [0.105, 0.155, 0.210, 0.0, 0.330, 0.355, 0.500, 0.580, 0.655]},
		"vss": {"toe": Vector3(0.126, 0.030, 0.0), "middle": Vector3(0.100, -0.015, 0.0), "at": Vector3(0.0, 0.025, 0.0), "metal": "steel", "size": 0.8, "hook": 0.38,
			true: [0.100, 0.145, 0.185, 0.220, 0.280, 0.300, 0.410, 0.480, 0.536], false: [0.105, 0.150, 0.205, 0.0, 0.330, 0.355, 0.500, 0.585, 0.652]},
		"ruger22": {"toe": Vector3(0.141, 0.010, 0.0), "middle": Vector3(0.120, 0.002, 0.0), "at": Vector3(0.0, 0.030, 0.0), "metal": "poly", "size": 0.75, "hook": 0.16,
			true: [0.100, 0.140, 0.180, 0.215, 0.275, 0.295, 0.410, 0.485, 0.535], false: [0.105, 0.150, 0.205, 0.0, 0.330, 0.355, 0.505, 0.590, 0.650]},
		"svch": {"toe": Vector3(0.160, 0.058, 0.0), "middle": Vector3(0.128, 0.029, 0.0), "at": Vector3(0.0, 0.020, 0.0), "metal": "steel", "size": 0.75, "hook": 0.42,
			true: [0.095, 0.145, 0.182, 0.215, 0.275, 0.295, 0.410, 0.480, 0.535], false: [0.105, 0.160, 0.215, 0.0, 0.340, 0.365, 0.520, 0.605, 0.670]},
		"cal50": {"toe": Vector3(0.196, 0.044, 0.0), "middle": Vector3(0.142, 0.006, 0.0), "at": Vector3(0.0, 0.015, -0.010), "metal": "heavy", "size": 1.0, "hook": 0.66,
			true: [0.080, 0.130, 0.170, 0.198, 0.245, 0.262, 0.365, 0.430, 0.492], false: [0.105, 0.170, 0.225, 0.0, 0.345, 0.370, 0.510, 0.595, 0.675]},
	}[_kind]
	var toe: Vector3 = gun["toe"]
	var at: Vector3 = gun["at"]
	var metal: String = gun["metal"]
	var size: float = gun["size"]
	var hook: float = gun["hook"]
	var t: Array = gun[dry]
	_made["pin"] = toe
	_made["middle"] = gun["middle"]
	_rest(0.0)
	_view(0.00, at + Vector3(0.125, -0.175, -0.430), Vector3(0.12, 0.14, 0.10))
	_on(t[0] - 0.035, "mag", {"open": 0.8, "clear": Vector3(-0.016, -0.012, -0.030)})
	_on(t[0], "mag", {"stop": true})
	_cue(t[0], "mag_out_" + metal)
	_load(t[1], "mag", Vector3.ZERO, Vector3(0.0, 0.0, hook * 0.84))
	_view(t[0], at + Vector3(0.125, -0.120, -0.405), Vector3(0.15, 0.70, 0.33))
	_view(t[1] + 0.015, at + Vector3(0.115, -0.100, -0.390), Vector3(0.17, 0.75, 0.47))
	if dry:
		var off := Vector3(0.050, -0.075, -0.020) * size
		var turn := Vector3(0.0, 0.20, hook * 1.6)
		var turned := Basis.from_euler(turn)
		_load(t[2], "mag", off, turn)
		_hold(t[0], t[2], "mag")
		_made["drop"] = t[2]
		_made["drop_from"] = Transform3D(turned, off + toe - turned * toe)
		# The heavy one is only let go of.
		_made["drop_toss"] = Vector3(-0.30, 0.0, -0.15) if metal == "heavy" else Vector3(-0.85, 0.15, -0.35)
		_made["drop_spin"] = Vector3(0.6, 0.8, 2.0) if metal == "heavy" else Vector3(1.5, 2.0, 5.5)
		_land()
		_gone(t[2], t[4])
		_eye(t[3], Vector3(-0.150, -0.260, -0.400), Vector3(0.5, 0.3, -1.0), Vector3(1.0, 0.2, 0.2), {"free": "open"})
		_belt(t[4], "mag")
	else:
		_load(t[2], "mag", Vector3(0.030, -0.070, -0.020) * size, Vector3(0.0, 0.10, hook * 1.24))
		_belt(t[4], "mag")
		_hold(t[0], t[4], "mag")
		_gone(t[4], t[4] + 0.012)
	_belt(t[5], "mag")
	_cue(t[5] - 0.010, "grab")
	_load(t[6], "mag", Vector3(0.030, -0.085, -0.050) * maxf(size, 0.9), Vector3(-0.22, 0.25, hook * 1.5))
	_load(t[7], "mag", Vector3(0.0, -0.004, 0.0), Vector3(0.0, 0.0, hook))
	_cue(t[7] - 0.004, "mag_hook")
	_load(t[8], "mag", Vector3.ZERO, Vector3.ZERO, {"go": "hit"})
	_hold(t[4] if dry else t[4] + 0.012, t[8], "mag")
	_hit(t[8], "mag_in_" + metal)
	_view(t[5], at + Vector3(0.110, -0.120, -0.385), Vector3(0.20, 0.78, 0.31))
	_view(t[7], at + Vector3(0.104, -0.098, -0.375), Vector3(0.18, 0.78, 0.41))
	_view(t[8] - 0.02, at + Vector3(0.104, -0.105, -0.372), Vector3(0.17, 0.77, 0.43))
	_view(t[8] + 0.015, at + Vector3(0.108, -0.102, -0.385), Vector3(0.15, 0.74, 0.29))
	_view(1.00, at + Vector3(0.150, -0.200, -0.440), Vector3(-0.06, 0.05, -0.01))
	if not dry:
		_on(t[8] + 0.035, "mag", {"clear": Vector3(-0.004, -0.002, 0.0)})
		if metal == "heavy":
			_pat(0.775)
			_rest(0.935)
		else:
			_on(t[8] + 0.090, "mag", {"open": 0.8, "clear": Vector3(-0.010, -0.012, -0.040)})
			_rest(0.900)
			_view(0.760, at + Vector3(0.095, -0.150, -0.395), Vector3(0.24, 0.22, 0.16))
	elif _kind in ["ak", "mini14", "ruger22", "vss"]:
		_on(0.590, "mag", {"open": 0.9, "clear": Vector3(-0.010, -0.040, -0.045)})
		_on(0.665, "bolt", {"part": "action", "open": 0.7, "clear": Vector3(0.016, -0.028, 0.020)})
		_on(0.700, "bolt", {"part": "action", "stop": true})
		_on(0.788, "bolt", {"part": "action", "stop": true})
		_on(0.825, "bolt", {"open": 0.7, "clear": Vector3(-0.105, -0.032, 0.022)})
		_rest(0.955)
		_made["action"] = [[0.703, 0.0], [0.775, 1.0], [0.788, 1.0], [0.801, 0.0]]
		_cue(0.705, "charge_back_heavy")
		_cue(0.789, "charge_forward_heavy")
		_view(0.690, at + Vector3(0.080, -0.155, -0.400), Vector3(-0.50, 0.14, 0.16))
		_view(0.775, at + Vector3(0.086, -0.148, -0.372), Vector3(-0.58, 0.12, 0.26))
		_view(0.812, at + Vector3(0.092, -0.156, -0.412), Vector3(-0.44, 0.12, 0.08))
	elif _kind == "galil":
		# Its handle is on the left, where the hand already is.
		_on(0.585, "mag", {"open": 0.9, "clear": Vector3(-0.020, -0.010, -0.045)})
		_on(0.668, "handle", {"part": "handle", "open": 0.7, "clear": Vector3(0.014, 0.008, -0.026)})
		_on(0.696, "handle", {"part": "handle", "stop": true})
		_on(0.782, "handle", {"part": "handle", "stop": true})
		_on(0.822, "handle", {"open": 0.7, "clear": Vector3(-0.105, 0.006, -0.028)})
		_rest(0.945)
		_made["handle"] = [[0.699, 0.0], [0.770, 1.0], [0.782, 1.0], [0.795, 0.0]]
		_made["action"] = [[0.699, 0.0], [0.770, 1.0], [0.782, 1.0], [0.795, 0.0]]
		_cue(0.701, "charge_back_heavy")
		_cue(0.783, "charge_forward_heavy")
		_view(0.685, at + Vector3(0.082, -0.158, -0.398), Vector3(-0.28, 0.36, 0.10))
		_view(0.770, at + Vector3(0.088, -0.150, -0.370), Vector3(-0.34, 0.38, 0.20))
		_view(0.808, at + Vector3(0.092, -0.158, -0.410), Vector3(-0.24, 0.32, 0.04))
	elif _kind == "svch":
		_on(0.585, "mag", {"open": 0.9, "clear": Vector3(-0.030, -0.010, -0.040)})
		_on(0.690, "catch", {"open": 0.5, "clear": Vector3(-0.012, 0.010, -0.070)})
		_on(0.725, "catch", {"go": "hit"})
		_on(0.755, "catch", {"clear": Vector3(0.0, 0.0, -0.004)})
		_rest(0.915)
		_made["action"] = [[0.725, 1.0], [0.739, 0.0]]
		_cue(0.723, "charge_forward_heavy")
		_view(0.690, at + Vector3(0.082, -0.140, -0.375), Vector3(0.30, 0.34, 0.20))
		_view(0.735, at + Vector3(0.092, -0.140, -0.378), Vector3(0.20, 0.28, 0.17))
	else:
		_on(0.540, "mag", {"open": 0.9, "clear": Vector3(-0.012, -0.030, -0.045)})
		_rest(0.625)
		_haul(0.600, 0.668, 0.765, 0.785, "action", 0.1008, "heavy")
		_made["action"] = [[0.672, 0.0], [0.760, 1.0], [0.778, 1.0], [0.789, 0.0]]
		_view(0.655, at + Vector3(0.100, -0.170, -0.410), Vector3(0.16, 0.16, 0.12))
		_view(0.765, at + Vector3(0.104, -0.162, -0.375), Vector3(0.22, 0.15, 0.22))
		_view(0.800, at + Vector3(0.108, -0.168, -0.425), Vector3(0.10, 0.14, 0.03))


## Charge it, throw the cover open, change the box, lay the belt and slam the cover down.
func _machine_gun(dry: bool) -> void:
	var middle := Vector3(0.195, 0.010, 0.0)
	var clear := Vector3(0.0, -0.170, -0.020)
	_made["pin"] = middle
	_made["middle"] = middle
	_rest(0.0)
	_view(0.00, Vector3(0.135, -0.200, -0.440), Vector3(0.06, 0.12, 0.05))
	if dry:
		_haul(0.010, 0.050, 0.095, 0.105, "handle", 0.069, "heavy")
		_made["handle"] = [[0.052, 0.0], [0.092, 1.0], [0.105, 1.0], [0.112, 0.0]]
		_view(0.050, Vector3(0.125, -0.200, -0.430), Vector3(0.14, 0.16, 0.08))
		_view(0.095, Vector3(0.125, -0.190, -0.400), Vector3(0.18, 0.16, 0.16))
		_view(0.122, Vector3(0.125, -0.198, -0.435), Vector3(0.10, 0.18, 0.04))
	_rest(0.100)
	_on(0.150, "latch", {"part": "cover", "open": 0.6, "clear": Vector3(0.0, 0.030, -0.030)})
	_on(0.175, "latch", {"part": "cover", "stop": true})
	_on(0.240, "latch", {"part": "cover"})
	_made["cover"] = [[0.177, 0.0], [0.240, 1.0], [0.856, 1.0], [0.885, 0.0]]
	_cue(0.175, "cover_open")
	_view(0.180, Vector3(0.095, -0.210, -0.420), Vector3(0.10, 0.34, 0.02))
	_view(0.245, Vector3(0.090, -0.195, -0.405), Vector3(0.18, 0.38, 0.10))
	_trade([0.320, 0.370, 0.440, 0.545, 0.590], clear, "poly", Vector3(0.0, -0.060, -0.060), Vector3(-0.20, 0.15, 0.20))
	_seat(0.625, 0.455, "poly")
	_view(0.320, Vector3(0.115, -0.140, -0.415), Vector3(0.15, 0.80, 0.21))
	_view(0.375, Vector3(0.110, -0.115, -0.405), Vector3(0.16, 0.82, 0.29))
	_view(0.590, Vector3(0.106, -0.115, -0.400), Vector3(0.15, 0.82, 0.27))
	_view(0.615, Vector3(0.106, -0.122, -0.400), Vector3(0.15, 0.82, 0.21))
	_view(0.638, Vector3(0.108, -0.098, -0.402), Vector3(0.14, 0.81, 0.33))
	_on(0.665, "mag", {"open": 0.9, "clear": Vector3(-0.010, 0.020, -0.050)})
	_on(0.710, "belt", {"clear": Vector3(-0.010, -0.030, -0.055)})
	_on(0.745, "belt", {"clear": Vector3(0.0, 0.026, -0.020)})
	_on(0.780, "belt", {"stop": true})
	_cue(0.745, "belt")
	_on(0.835, "latch", {"part": "cover", "open": 0.8, "clear": Vector3(0.0, 0.020, 0.0)})
	_on(0.850, "latch", {"part": "cover", "stop": true})
	_on(0.892, "latch", {"part": "cover", "stop": true})
	_cue(0.882, "cover_close")
	_on(0.915, "latch", {"open": 0.6, "clear": Vector3(-0.006, 0.022, -0.012)})
	_rest(0.980)
	_view(0.740, Vector3(0.080, -0.215, -0.400), Vector3(0.16, 0.38, -0.02))
	_view(0.845, Vector3(0.082, -0.205, -0.400), Vector3(0.12, 0.36, 0.05))
	_view(0.895, Vector3(0.090, -0.232, -0.405), Vector3(0.04, 0.28, -0.05))
	_view(1.00, Vector3(0.150, -0.210, -0.440), Vector3(-0.05, 0.06, 0.0))


# Single rounds

## Shells thumbed up into the tube, each gun its own way: one for each trip to the belt, or two with
## the second rolled up from the palm. In seconds: up from the belt, each shell, and back down.
const SHELLS := {
	"mossberg": {"each": 1, "up": 0.31, "push": 0.19, "down": 0.18, "port": Vector3(0.1012, 0.0106, 0.0), "at": Vector3(0.0, 0.030, 0.060)},
	# Loaded from below, behind the grip, into one tube and then the other.
	"ksg": {"each": 2, "up": 0.40, "push": 0.27, "down": 0.22, "port": Vector3(-0.1700, 0.0180, 0.0), "at": Vector3(-0.010, 0.060, -0.075), "lean": Vector3(0.50, 0.66, 0.34)},
	"mac1014": {"each": 2, "up": 0.38, "push": 0.24, "down": 0.22, "port": Vector3(0.1892, 0.0810, 0.0), "at": Vector3(0.0, -0.020, 0.040)},
	"spas12": {"each": 1, "up": 0.33, "push": 0.20, "down": 0.17, "port": Vector3(0.1830, 0.0640, 0.0), "at": Vector3(0.0, 0.000, 0.045)},
	# Its gate is on the right, so the hand comes over the top of the rifle, which is leaned to show it.
	"lever3030": {"each": 1, "up": 0.33, "push": 0.20, "down": 0.16, "port": Vector3(0.1290, 0.0265, 0.0085), "at": Vector3(-0.026, -0.020, -0.010),
		"low": Vector3(-0.050, 0.006, 0.020), "home": Vector3(0.034, 0.002, -0.006), "turn": Vector3(1.45, -0.12, 0.0), "lean": Vector3(-0.44, 0.34, 0.20)},
	"sawed_off": {"each": 2, "up": 0.40, "push": 0.27, "down": 0.24, "port": Vector3(0.1763, 0.0090, 0.0), "at": Vector3(0.0, 0.030, 0.030)},
}


func _shotgun(dry: bool, rounds: int) -> void:
	var gun: Dictionary = SHELLS[_kind]
	var each: int = gun["each"]
	var at: Vector3 = gun["at"]
	var up: float = gun["up"]
	var push: float = gun["push"]
	var low: Vector3 = gun.get("low", Vector3(-0.052, -0.030, -0.012))
	var home: Vector3 = gun.get("home", Vector3(0.030, 0.004, 0.0))
	var turn: Vector3 = gun.get("turn", Vector3.ZERO)
	var lean: Vector3 = gun.get("lean", Vector3(0.45, 0.74, 0.32))
	# The self-loading ones have stayed open, so their first shell is dropped straight in and the bolt let go.
	var port := dry and _kind in ["mac1014", "spas12"]
	var from := 0.36
	var start := from + 1.22 if port else from
	var tube := rounds - int(port)
	var trips := ceili(float(tube) / each)
	var last := start + trips * up + tube * push + maxi(0, trips - 1) * float(gun["down"]) if tube > 0 else 1.12
	var pumped := dry and not port
	var long := last + (0.98 if pumped else 0.42)
	_made["seconds"] = long
	_made["seat"] = gun["port"]
	_rest(0.0)
	_view(0.00, at + Vector3(0.125, -0.175, -0.430), Vector3(0.16, 0.16, 0.12))
	var gone := 0.0
	if port:
		_into_the_port(from, long, at)
		gone = from + 0.62
	for i in trips:
		var t := start + i * (up + each * push + float(gun["down"]))
		_belt(t / long, "round")
		_belt((t + 0.03) / long, "round")
		_cue((t + 0.01) / long, "grab")
		_gone(gone / long, t / long)
		_view((t + 0.08) / long, at + Vector3(0.106, -0.128, -0.385), lean)
		for k in mini(each, tube - i * each):
			var a := t + up + push * k
			if k > 0:
				_load((a - push * 0.20) / long, "round", low * 1.25, turn + Vector3(0.0, 0.0, 0.32), {"open": 0.15})
				_gone(gone / long, (a - push * 0.38) / long)
			_load(a / long, "round", low, turn + Vector3(0.0, 0.0, 0.24))
			_load((a + push * 0.42) / long, "round", home, turn * Vector3(1.0, 0.0, 1.0), {"go": "line"})
			gone = a + push * 0.42
			_hold((t if k == 0 else a - push * 0.38) / long, gone / long, "round")
			_hit(gone / long + 0.010 / long, "shell_in")
			_made["loads"].append(gone / long)
			_view(a / long, at + Vector3(0.102, -0.113, -0.378), lean + Vector3(0.01, 0.01, 0.02))
			_view((gone + 0.015) / long, at + Vector3(0.106, -0.102, -0.386), lean + Vector3(-0.02, -0.01, 0.09))
		_load((gone + push * 0.16) / long, "round", low * 0.9, turn + Vector3(0.0, 0.0, 0.10), {"open": 0.5})
	_gone(gone / long, 1.01)
	_view(1.00, at + Vector3(0.150, -0.200, -0.440), Vector3(-0.04, 0.05, 0.0))
	if not pumped:
		_rest((long - 0.08) / long)
		return
	var racked := long - 0.60
	_rest((racked - 0.02) / long)
	# As fast as after a shot, so that one sound fits both.
	var stroke := Weapons.cycle_time(_kind) * 0.14
	_made["pump"] = [[racked / long, 0.0], [(racked + stroke) / long, 1.0], [(racked + stroke + 0.04) / long, 1.0], [(racked + stroke * 2.0 + 0.04) / long, 0.0]]
	_made["action"] = _made["pump"]
	_cue(racked / long, "pump_back")
	_cue((racked + stroke + 0.04) / long, "pump_forward")
	_view((racked - 0.01) / long, at + Vector3(0.115, -0.165, -0.420), Vector3(0.10, 0.16, 0.10))
	_view((racked + 0.13) / long, at + Vector3(0.118, -0.158, -0.385), Vector3(-0.10, 0.14, 0.24))
	_view((racked + 0.29) / long, at + Vector3(0.130, -0.175, -0.440), Vector3(0.02, 0.09, 0.0))


## One shell carried over the top to the open port on the right side, and the release pressed there.
func _into_the_port(from: float, long: float, at: Vector3) -> void:
	var over := Vector3(0.036, 0.034, 0.030)
	var turned := Vector3(1.45, 0.0, 0.0)
	_belt(from / long, "round")
	_belt((from + 0.03) / long, "round")
	_cue((from + 0.01) / long, "grab")
	_gone(0.0, from / long)
	_load((from + 0.34) / long, "round", over + Vector3(-0.050, 0.060, -0.060), turned + Vector3(-0.35, 0.10, 0.10))
	_load((from + 0.50) / long, "round", over + Vector3(0.0, 0.034, 0.012), turned)
	_load((from + 0.62) / long, "round", over + Vector3(0.0, 0.0, -0.016), turned, {"go": "hit"})
	_hold(from / long, (from + 0.62) / long, "round")
	_hit((from + 0.62) / long, "port_in")
	_made["loads"].append((from + 0.62) / long)
	_load((from + 0.72) / long, "round", over + Vector3(-0.004, 0.026, 0.020), turned, {"open": 0.5})
	_load((from + 0.80) / long, "round", over + Vector3(-0.004, -0.010, 0.004), turned, {"open": 0.3, "go": "hit"})
	_load((from + 0.86) / long, "round", over + Vector3(-0.020, 0.040, 0.006), turned, {"open": 0.5})
	_made["action"] = [[(from + 0.80) / long, 1.0], [(from + 0.835) / long, 0.0]]
	_cue((from + 0.795) / long, "charge_forward_heavy")
	_view((from + 0.18) / long, at + Vector3(0.090, -0.135, -0.400), Vector3(-0.10, 0.36, 0.16))
	_view((from + 0.48) / long, at + Vector3(0.080, -0.150, -0.395), Vector3(-0.42, 0.32, 0.22))
	_view((from + 0.64) / long, at + Vector3(0.080, -0.160, -0.395), Vector3(-0.46, 0.31, 0.16))
	_view((from + 0.83) / long, at + Vector3(0.082, -0.156, -0.400), Vector3(-0.38, 0.32, 0.14))


## The bolt up and back, long rounds pressed down past the lips two to a trip, and the bolt driven home.
func _bolt_rifle(rounds: int) -> void:
	var up := 0.40
	var each := 0.33
	var down := 0.38
	var pressed := 0.11  # From the lips to under them.
	var from := 0.60
	var trips := ceili(rounds / 2.0)
	var last := from + trips * (up + pressed) + (rounds - trips) * each + (trips - 1) * down
	var long := last + 1.02
	_made["seconds"] = long
	_made["lift"] = [[0.17 / long, 0.0], [0.27 / long, 1.0], [(last + 0.47) / long, 1.0], [(last + 0.58) / long, 0.0]]
	_made["action"] = [[0.27 / long, 0.0], [0.44 / long, 1.0], [(last + 0.29) / long, 1.0], [(last + 0.46) / long, 0.0]]
	_right_on(0.0, "rest")
	_right_on(0.16 / long, "bolt", {"part": "action", "stop": true})
	_right_on(0.46 / long, "bolt", {"part": "action", "stop": true})
	_right_on(0.62 / long, "rest")
	_right_on((last + 0.05) / long, "rest")
	_right_on((last + 0.26) / long, "bolt", {"part": "action", "stop": true})
	_right_on((last + 0.61) / long, "bolt", {"part": "action", "stop": true})
	_right_on((last + 0.84) / long, "rest")
	_cue(0.17 / long, "bolt_open")
	_cue((last + 0.30) / long, "bolt_close")
	_made["seat"] = Vector3(0.105, 0.062, 0.0)
	_rest(0.0)
	_rest(0.27 / long)
	_view(0.00, Vector3(0.125, -0.190, -0.420), Vector3(0.05, 0.12, 0.05))
	_view(0.18 / long, Vector3(0.100, -0.175, -0.390), Vector3(0.22, 0.20, 0.10))
	_view(0.41 / long, Vector3(0.092, -0.170, -0.355), Vector3(0.26, 0.26, 0.18))
	var gone := 0.0
	var t := from
	for i in trips:
		_belt(t / long, "round")
		_belt((t + 0.04) / long, "round")
		_cue((t + 0.01) / long, "grab")
		_gone(gone / long, t / long)
		for k in mini(2, rounds - i * 2):
			var a := t + up + each * k
			var held := t if k == 0 else a - 0.12
			if k > 0:
				_gone(gone / long, held / long)
				_load((a - 0.08) / long, "round", Vector3(-0.020, 0.044, -0.022), Vector3(0.0, 0.10, 0.10), {"open": 0.2})
			_load(a / long, "round", Vector3(-0.008, 0.030, -0.006), Vector3(0.0, 0.04, 0.05))
			_load((a + pressed) / long, "round", Vector3(0.0, -0.010, 0.0), Vector3.ZERO, {"go": "hit"})
			gone = a + pressed
			_hold(held / long, gone / long, "round")
			_hit(gone / long, "round_in")
			_made["loads"].append(gone / long)
			_view(a / long, Vector3(0.078, -0.185, -0.360), Vector3(-0.18, 0.34, 0.30))
			_view((gone + 0.012) / long, Vector3(0.078, -0.198, -0.360), Vector3(-0.20, 0.34, 0.25))
		_load((gone + 0.07) / long, "round", Vector3(-0.016, 0.034, -0.030), Vector3.ZERO, {"open": 0.6})
		t = gone + down
	_gone(gone / long, 1.01)
	_rest((last + 0.42) / long)
	_view((last + 0.27) / long, Vector3(0.095, -0.180, -0.360), Vector3(0.18, 0.24, 0.18))
	_view((last + 0.44) / long, Vector3(0.105, -0.185, -0.420), Vector3(0.14, 0.18, 0.00))
	_view((last + 0.56) / long, Vector3(0.112, -0.192, -0.410), Vector3(0.24, 0.14, 0.03))
	_view(1.00, Vector3(0.150, -0.205, -0.440), Vector3(-0.05, 0.05, 0.0))


# The rest

## The string is hauled back to its latch, and then a bolt is laid in the groove and drawn to it.
func _crossbow() -> void:
	_made["draw"] = [[0.150, 0.0], [0.380, 1.0]]
	_rest(0.0)
	_on(0.110, "cord", {"part": "cord", "open": 0.7, "clear": Vector3(-0.020, 0.030, -0.015)})
	_on(0.145, "cord", {"part": "cord", "stop": true})
	_on(0.392, "cord", {"part": "cord", "stop": true})
	_on(0.430, "cord", {"part": "cord", "open": 0.8, "clear": Vector3(-0.030, 0.040, -0.020)})
	_belt(0.520, "round")
	_belt(0.545, "round")
	_gone(0.0, 0.532)
	_hold(0.532, 0.835, "round")
	_load(0.665, "round", Vector3(0.110, 0.055, -0.020), Vector3(0.10, 0.20, 0.16))
	_load(0.735, "round", Vector3(0.095, 0.0, 0.0))
	_load(0.830, "round", Vector3.ZERO, Vector3.ZERO, {"go": "line"})
	_load(0.870, "round", Vector3(0.010, 0.030, -0.030), Vector3.ZERO, {"open": 0.8})
	_rest(0.965)
	_cue(0.150, "crossbow_draw")
	_cue(0.376, "crossbow_latch")
	_cue(0.532, "grab")
	_cue(0.815, "crossbow_seat")
	_view(0.00, Vector3(0.125, -0.200, -0.440), Vector3(0.05, 0.12, 0.02))
	_view(0.14, Vector3(0.085, -0.215, -0.430), Vector3(0.10, 0.22, -0.06))
	_view(0.37, Vector3(0.080, -0.205, -0.385), Vector3(0.16, 0.26, -0.14))
	_view(0.41, Vector3(0.082, -0.212, -0.415), Vector3(0.10, 0.25, -0.04))
	_view(0.56, Vector3(0.082, -0.205, -0.405), Vector3(0.20, 0.32, 0.04))
	_view(0.74, Vector3(0.080, -0.205, -0.400), Vector3(0.18, 0.34, 0.0))
	_view(0.84, Vector3(0.082, -0.210, -0.388), Vector3(0.14, 0.32, -0.02))
	_view(1.00, Vector3(0.150, -0.215, -0.445), Vector3(-0.03, 0.05, 0.0))


## The left hand keeps the bow. The right takes an arrow out of the quiver, brings it round behind
## the bow, slides it over the rest and closes on the string.
func _bow() -> void:
	_rest(0.0)
	var quiver := Vector3(-0.045, -0.330, 0.043)
	_gone(0.0, 0.200)
	_right_on(0.0, "rest")
	_right_load(0.150, quiver, Vector3(0.0, 0.0, PI * 0.5), {"open": 0.5})
	_right_load(0.210, quiver, Vector3(0.0, 0.0, PI * 0.5), {"stop": true})
	_right_load(0.340, Vector3(-0.170, -0.260, 0.170), Vector3(0.0, 0.10, 1.10))
	_right_load(0.540, Vector3(-0.480, 0.020, 0.050), Vector3(0.0, 0.06, 0.16))
	_right_load(0.780, Vector3.ZERO, Vector3.ZERO, {"go": "line"})
	_right_load(0.820, Vector3.ZERO, Vector3.ZERO, {"stop": true})
	_right_on(0.960, "rest")
	(_made["hold"] as Array).append([0.200, 0.800, ReloadMotion.grip(_kind, "round").at, "right"])
	_cue(0.200, "grab")
	_cue(0.770, "crossbow_seat")
	_view(0.00, Vector3(0.060, -0.250, -0.300), Vector3(0.22, 0.05, 0.0))
	_view(0.25, Vector3(0.030, -0.235, -0.310), Vector3(0.45, 0.10, 0.04))
	_view(0.60, Vector3(0.030, -0.225, -0.310), Vector3(0.50, 0.12, 0.05))
	_view(0.82, Vector3(0.040, -0.235, -0.300), Vector3(0.38, 0.08, 0.02))
	_view(1.00, Vector3(0.060, -0.250, -0.300), Vector3(0.22, 0.05, 0.0))


func _right_load(t: float, off: Vector3, turn: Vector3, more := {}) -> void:
	_right.append({"t": t, "on": "round", "load": true, "off": off, "turn": turn}.merged(more))


## The round comes up from below, slides down the tube and is turned into its notch.
func _launcher() -> void:
	var mouth := Vector3(0.310, 0.0, 0.0)
	_made["pin"] = Vector3(0.290, 0.078, 0.0)
	_gone(0.0, 0.180)
	_rest(0.0)
	_belt(0.165, "round")
	_belt(0.200, "round")
	_cue(0.180, "grab")
	_hold(0.180, 0.720, "round")
	_load(0.360, "round", mouth + Vector3(0.030, -0.110, -0.080), Vector3(0.35, 0.40, -0.25))
	_load(0.470, "round", mouth, Vector3(0.35, 0.0, 0.0))
	_load(0.630, "round", Vector3.ZERO, Vector3(0.35, 0.0, 0.0), {"go": "line"})
	_load(0.700, "round", Vector3.ZERO, Vector3.ZERO, {"stop": true})
	_load(0.760, "round", Vector3(0.0, -0.030, -0.040), Vector3.ZERO, {"open": 0.8})
	_rest(0.930)
	_cue(0.490, "rocket_slide")
	_cue(0.680, "rocket_lock")
	# The thumb cocks the hammer behind the grip.
	_made["press"].append([0.870, 0.045, 0, [0.10, 0.10, 0.0, 0.30, 0.25]])
	_cue(0.868, "rocket_cock")
	_view(0.00, Vector3(0.200, -0.250, -0.520), Vector3(0.0, 0.10, 0.0))
	_view(0.18, Vector3(0.150, -0.210, -0.400), Vector3(0.10, 0.45, 0.10))
	_view(0.36, Vector3(0.130, -0.190, -0.340), Vector3(0.16, 0.62, 0.12))
	_view(0.49, Vector3(0.130, -0.200, -0.330), Vector3(0.14, 0.62, 0.04))
	_view(0.63, Vector3(0.130, -0.190, -0.305), Vector3(0.10, 0.58, 0.10))
	_view(0.70, Vector3(0.132, -0.190, -0.325), Vector3(-0.02, 0.56, 0.08))
	_view(1.00, Vector3(0.210, -0.265, -0.560), Vector3(0.0, 0.04, 0.0))


## The barrel is broken open like a shotgun's, the case drops out behind it, and one fat round goes in.
func _break_open() -> void:
	_made["swing"] = [[0.115, 0.0], [0.200, 1.0], [0.735, 1.0], [0.805, 0.0]]
	_made["throws"] = 0.195
	_made["load_on"] = "barrel"
	_made["pin"] = Vector3(0.150 if _kind == "m79" else 0.134, 0.0516, 0.0)
	_gone(0.0, 0.355)
	_rest(0.0)
	_on(0.090, "support", {"part": "barrel", "stop": true})
	_on(0.205, "support", {"part": "barrel", "stop": true})
	_on(0.245, "support", {"part": "barrel", "open": 0.8, "clear": Vector3(-0.010, -0.040, -0.030)})
	_belt(0.340, "round")
	_belt(0.370, "round")
	_cue(0.355, "grab")
	_hold(0.355, 0.600, "round")
	_load(0.480, "round", Vector3(-0.145, 0.030, -0.030), Vector3(0.0, 0.25, -0.18))
	_load(0.530, "round", Vector3(-0.105, 0.0, 0.0))
	_load(0.600, "round", Vector3.ZERO, Vector3.ZERO, {"go": "line"})
	_hit(0.600, "shell_in")
	_load(0.635, "round", Vector3(-0.030, 0.030, -0.030), Vector3.ZERO, {"open": 0.8})
	_on(0.705, "support", {"part": "barrel", "open": 0.5, "clear": Vector3(0.0, -0.030, -0.010)})
	_on(0.730, "support", {"part": "barrel", "stop": true})
	_on(0.808, "support", {"part": "barrel", "stop": true})
	_rest(0.930)
	_cue(0.110, "cylinder_open")
	_cue(0.735, "cylinder_close")
	_view(0.00, Vector3(0.125, -0.175, -0.430), Vector3(0.05, 0.12, 0.05))
	_view(0.110, Vector3(0.105, -0.160, -0.420), Vector3(0.10, 0.22, 0.12))
	_view(0.205, Vector3(0.095, -0.165, -0.400), Vector3(0.18, 0.34, 0.26))
	_view(0.360, Vector3(0.090, -0.170, -0.400), Vector3(0.20, 0.40, 0.24))
	_view(0.530, Vector3(0.090, -0.165, -0.395), Vector3(0.18, 0.40, 0.26))
	_view(0.605, Vector3(0.092, -0.160, -0.412), Vector3(0.17, 0.38, 0.22))
	_view(0.735, Vector3(0.098, -0.168, -0.405), Vector3(0.10, 0.26, 0.22))
	_view(0.812, Vector3(0.105, -0.150, -0.410), Vector3(-0.04, 0.14, 0.14))
	_view(1.00, Vector3(0.150, -0.200, -0.440), Vector3(-0.04, 0.05, 0.0))


## The front half swings out to the left with the cylinder in it, the empties drop, and as many fat
## rounds as are missing go in, two to a trip, each one turning the cylinder on to the next chamber.
func _drum(rounds: int) -> void:
	const UP := 0.44
	const EACH := 0.34
	const DOWN := 0.26
	const RUN := 0.13  # Seconds from the mouth of the chamber to the bottom of it.
	var from := 0.80
	var trips := ceili(rounds / 2.0)
	var last := from + trips * UP + (rounds - trips) * EACH + trips * RUN + (trips - 1) * DOWN
	var long := last + 1.06
	_made["seconds"] = long
	_made["swing"] = [[0.24 / long, 0.0], [0.50 / long, 1.0], [(last + 0.42) / long, 1.0], [(last + 0.66) / long, 0.0]]
	_made["throws"] = 0.50 / long
	_made["load_on"] = "front"
	# From the chamber the round was modelled in, to the uppermost one of the open cylinder.
	_made["seat"] = Vector3(0.0, 0.047 * cos(-PI / 3.0) - 0.047, 0.047 * sin(-PI / 3.0))
	_made["pin"] = Vector3(0.150, 0.152, 0.0)
	_made["spin"] = [[0.0, 0.0]]
	_rest(0.0)
	_on(0.20 / long, "support", {"part": "front", "stop": true})
	_on(0.51 / long, "support", {"part": "front", "stop": true})
	_on(0.60 / long, "support", {"part": "front", "open": 0.8, "clear": Vector3(-0.030, -0.020, -0.030)})
	_view(0.00, Vector3(0.135, -0.200, -0.440), Vector3(0.05, 0.12, 0.05))
	_view(0.22 / long, Vector3(0.120, -0.195, -0.430), Vector3(0.10, 0.16, 0.08))
	_view(0.52 / long, Vector3(0.150, -0.200, -0.440), Vector3(-0.12, 0.10, 0.16))
	var gone := 0.0
	var t := from
	for i in trips:
		_belt(t / long, "round")
		_belt((t + 0.04) / long, "round")
		_cue((t + 0.01) / long, "grab")
		_gone(gone / long, (t + 0.01) / long)
		for k in mini(2, rounds - i * 2):
			var a := t + UP + EACH * k
			var held := t + 0.01 if k == 0 else a - 0.16
			if k > 0:
				_gone(gone / long, held / long)
				_load((a - 0.10) / long, "round", Vector3(-0.150, 0.012, -0.040), Vector3(0.0, 0.20, -0.12), {"open": 0.2})
			_load(a / long, "round", Vector3(-0.108, 0.0, 0.0))
			gone = a + RUN
			_load(gone / long, "round", Vector3.ZERO, Vector3.ZERO, {"go": "line"})
			_hold(held / long, gone / long, "round")
			_hit(gone / long, "shell_in")
			_made["loads"].append(gone / long)
			var n: int = _made["loads"].size()
			_made["spin"].append_array([[(gone + 0.05) / long, n - 1.0], [(gone + 0.16) / long, float(n)]])
			_view(a / long, Vector3(0.150, -0.190, -0.430), Vector3(-0.14, 0.12, 0.18))
			_view((gone + 0.012) / long, Vector3(0.152, -0.186, -0.442), Vector3(-0.15, 0.11, 0.16))
		_load((gone + 0.07) / long, "round", Vector3(-0.045, 0.020, -0.030), Vector3.ZERO, {"open": 0.6})
		t = gone + DOWN
	_gone(gone / long, 1.01)
	_on((last + 0.36) / long, "support", {"part": "front", "open": 0.4, "clear": Vector3(-0.010, -0.020, -0.020)})
	_on((last + 0.41) / long, "support", {"part": "front", "stop": true})
	_on((last + 0.68) / long, "support", {"part": "front", "stop": true})
	_rest((last + 0.90) / long)
	_cue(0.24 / long, "cylinder_open")
	_cue((last + 0.42) / long, "cylinder_close")
	_view((last + 0.42) / long, Vector3(0.140, -0.195, -0.430), Vector3(-0.10, 0.10, 0.12))
	_view((last + 0.68) / long, Vector3(0.130, -0.180, -0.425), Vector3(0.10, 0.10, 0.04))
	_view(1.00, Vector3(0.150, -0.205, -0.440), Vector3(-0.03, 0.05, 0.0))


## Two hard pulls on the starter cord: the first one catches nothing.
## The empty bottle is screwed off its valve and goes to the belt, and a full one is screwed on.
func _gas_bottle() -> void:
	var down := Vector3(0.2588, -0.9659, 0.0)  # Along the bottle, away from the valve.
	var loose := Vector3(0.0, 0.85, 0.0)
	_made["pin"] = Vector3(0.262, -0.055, 0.0)
	_made["middle"] = _made["pin"]
	_rest(0.0)
	_on(0.090, "mag", {"open": 0.8, "clear": Vector3(-0.010, -0.020, -0.035)})
	_on(0.130, "mag", {"stop": true})
	_hold(0.130, 0.400, "mag")
	_load(0.215, "mag", Vector3.ZERO, loose, {"stop": true})
	_load(0.275, "mag", down * 0.055, loose, {"go": "line"})
	_belt(0.400, "mag")
	_gone(0.400, 0.425)
	_belt(0.440, "mag")
	_hold(0.425, 0.800, "mag")
	_load(0.560, "mag", down * 0.065 + Vector3(0.045, -0.030, -0.045), Vector3(0.25, 0.10, -0.30))
	_load(0.630, "mag", down * 0.050, -loose)
	_load(0.675, "mag", Vector3.ZERO, -loose, {"stop": true})
	_load(0.790, "mag", Vector3.ZERO, Vector3.ZERO, {"stop": true})
	_on(0.840, "mag", {"open": 0.8, "clear": Vector3(-0.010, -0.025, -0.040)})
	_rest(0.950)
	_cue(0.150, "bottle_off")
	_cue(0.425, "grab")
	_cue(0.672, "bottle_seat")
	_cue(0.695, "bottle_on")
	_cue(0.870, "pilot")
	var at := Vector3(0.0, 0.020, 0.0)
	_view(0.00, at + Vector3(0.160, -0.230, -0.480), Vector3(0.05, 0.10, 0.04))
	_view(0.13, at + Vector3(0.115, -0.140, -0.400), Vector3(0.24, 0.62, 0.34))
	_view(0.24, at + Vector3(0.110, -0.120, -0.385), Vector3(0.30, 0.66, 0.42))
	_view(0.42, at + Vector3(0.110, -0.145, -0.395), Vector3(0.24, 0.62, 0.30))
	_view(0.62, at + Vector3(0.105, -0.120, -0.380), Vector3(0.27, 0.68, 0.38))
	_view(0.69, at + Vector3(0.106, -0.100, -0.380), Vector3(0.26, 0.66, 0.44))
	_view(0.80, at + Vector3(0.110, -0.130, -0.392), Vector3(0.20, 0.58, 0.34))
	_view(1.00, at + Vector3(0.190, -0.250, -0.520), Vector3(-0.02, 0.05, 0.0))


func _chainsaw() -> void:
	var knob := Vector3(0.200, 0.010, -0.068)
	var out := knob + Vector3(-0.130, 0.170, -0.150)
	_rest(0.0)
	_on(0.130, "cord", {"open": 0.7, "clear": knob + Vector3(-0.010, 0.010, -0.030)})
	_on(0.180, "cord", {"clear": knob, "stop": true})
	_on(0.290, "cord", {"clear": out, "stop": true})
	_on(0.420, "cord", {"clear": knob, "stop": true})
	_on(0.470, "cord", {"clear": knob, "stop": true})
	_on(0.560, "cord", {"clear": out + Vector3(-0.020, 0.030, -0.010), "stop": true})
	_on(0.690, "cord", {"clear": knob, "stop": true})
	_on(0.740, "cord", {"open": 0.8, "clear": knob + Vector3(-0.010, 0.020, -0.035)})
	_rest(0.900)
	_cue(0.200, "cord_pull")
	_cue(0.475, "saw_start")
	_view(0.00, Vector3(0.200, -0.260, -0.560), Vector3(0.0, 0.08, 0.0))
	_view(0.18, Vector3(0.140, -0.230, -0.500), Vector3(0.20, 0.22, 0.06))
	_view(0.28, Vector3(0.150, -0.245, -0.520), Vector3(0.02, 0.16, -0.04))
	_view(0.44, Vector3(0.138, -0.228, -0.498), Vector3(0.22, 0.22, 0.07))
	_view(0.55, Vector3(0.152, -0.248, -0.525), Vector3(-0.02, 0.15, -0.06))
	_view(0.70, Vector3(0.145, -0.232, -0.505), Vector3(0.16, 0.20, 0.05))
	_view(1.00, Vector3(0.210, -0.270, -0.600), Vector3(0.0, 0.03, -0.03))
