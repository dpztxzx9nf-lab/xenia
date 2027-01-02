extends RefCounted
## How a gun kicks through a burst. Every gun climbs and
## wanders along a path of its own that is the same each time, with a little chance on top, so it can
## be learnt and pulled against. What a shot does when it lands is not decided here.

static var PATH := 1.0  # How far a gun wanders to the sides along its path.
static var CHANCE := 0.25  # How much of the wander is chance, against the most a shot can go to a side.
static var CLIMB := 1.0  # How far the aim climbs, times the gun's own.
static var HOLD_BACK := 0.8  # How fast the aim comes back while still firing, times the gun's own.
static var CONTROL := 1.0  # How much of a pull against the kick is taken off what comes back by itself.
static var START_OVER := 0.35  # Seconds without a shot until the path starts from the beginning.
static var CLICK_EARLY := 0.12  # Seconds before a gun is ready in which a click still counts.
static var WEIGHT := 1.0  # How far a gun is left behind when the view turns.
static var SWING := 0.85  # Lower swings further past before it comes to rest.

## Along the burst: the shot, how hard it climbs, and which way it goes, right being above zero.
## Both are shares of the gun's own kick. After the last row the side keeps weaving between the last two.
const PATHS := {
	"m4": [[0, 1.10, 0.02], [4, 1.05, 0.06], [8, 0.70, 0.22], [13, 0.55, -0.20], [19, 0.52, 0.18], [26, 0.52, -0.16]],
	"ak": [[0, 1.20, 0.00], [3, 1.15, -0.12], [6, 0.90, -0.36], [11, 0.60, 0.42], [18, 0.55, -0.40], [25, 0.55, 0.36]],
	"scar": [[0, 1.16, 0.00], [4, 1.06, 0.12], [8, 0.82, 0.28], [13, 0.60, 0.08], [20, 0.58, -0.24]],
	"rattler": [[0, 1.10, 0.04], [4, 1.00, 0.20], [9, 0.65, 0.34], [15, 0.52, -0.30], [22, 0.50, 0.26], [29, 0.50, -0.22]],
	"mpx": [[0, 1.00, 0.00], [5, 0.95, -0.08], [10, 0.62, -0.18], [16, 0.50, 0.16], [24, 0.50, -0.14]],
	"mp5": [[0, 1.02, 0.00], [5, 0.96, 0.08], [10, 0.62, 0.18], [16, 0.48, -0.16], [24, 0.46, 0.14]],
	"aug": [[0, 1.06, 0.00], [4, 0.98, -0.05], [9, 0.64, -0.16], [14, 0.50, 0.14], [21, 0.48, -0.12]],
	"tavor": [[0, 1.10, -0.04], [4, 0.98, 0.10], [9, 0.68, 0.20], [14, 0.54, -0.18], [21, 0.50, 0.16]],
	"mp7": [[0, 0.95, 0.04], [4, 0.90, -0.14], [10, 0.62, -0.26], [17, 0.50, 0.28], [26, 0.48, -0.26]],
	"m18": [[0, 1.00, -0.06], [4, 0.88, 0.12], [9, 0.72, 0.14]],
	"ruger22": [[0, 1.00, 0.02], [6, 0.90, 0.08], [12, 0.80, -0.08]],
	"mini14": [[0, 1.00, -0.04], [5, 0.95, -0.14], [10, 0.82, 0.14]],
	"m1911": [[0, 1.00, 0.10], [3, 1.00, 0.16], [6, 0.92, -0.12]],
	"honeybadger": [[0, 1.00, 0.02], [4, 0.95, 0.12], [9, 0.64, 0.24], [15, 0.52, -0.22], [22, 0.50, 0.18]],
	"galil": [[0, 1.12, 0.00], [4, 1.05, 0.10], [8, 0.74, 0.26], [13, 0.57, -0.26], [20, 0.54, 0.24], [28, 0.54, -0.20]],
	"mp9": [[0, 1.00, 0.06], [4, 0.95, 0.20], [9, 0.64, -0.30], [15, 0.52, 0.32], [23, 0.50, -0.28]],
	"staccato": [[0, 1.00, 0.04], [5, 0.86, 0.10], [10, 0.70, -0.10]],
	"mcx_spear": [[0, 1.20, 0.02], [3, 1.12, 0.10], [7, 0.84, 0.24], [12, 0.66, -0.24], [18, 0.62, 0.18]],
	"vss": [[0, 1.05, 0.04], [3, 0.95, 0.14], [7, 0.76, -0.18]],
	"uzi": [[0, 1.05, 0.08], [3, 1.00, 0.28], [7, 0.70, -0.38], [12, 0.55, 0.40], [18, 0.52, -0.38], [25, 0.52, 0.34]],
	"lmg_tan": [[0, 1.10, 0.00], [5, 1.05, 0.14], [10, 0.70, 0.24], [18, 0.48, -0.22], [30, 0.42, 0.20], [44, 0.40, -0.18]],
	"glock": [[0, 1.00, 0.08], [4, 0.90, 0.16], [9, 0.75, -0.14]],
	"deagle": [[0, 1.00, 0.14], [3, 1.05, 0.22], [6, 1.00, -0.10]],
	"revolver": [[0, 1.02, 0.14], [5, 1.00, 0.20]],
	"svch": [[0, 1.00, 0.06], [4, 0.95, 0.16], [9, 0.85, -0.12]],
	"lever3030": [[0, 1.04, 0.04], [3, 1.00, 0.10], [6, 0.96, -0.08]],
	"bolt": [[0, 1.08, 0.02], [3, 1.04, 0.06]],
	"cal50": [[0, 1.10, 0.04], [3, 1.06, 0.08]],
	"mossberg": [[0, 1.06, 0.06], [3, 1.02, 0.10]],
	"ksg": [[0, 1.08, 0.04], [3, 1.04, 0.08]],
	"mac1014": [[0, 1.04, 0.08], [3, 1.00, 0.14], [6, 0.96, -0.10]],
	"spas12": [[0, 1.06, 0.06], [3, 1.02, 0.12], [6, 0.98, -0.08]],
	"sawed_off": [[0, 1.10, 0.10], [3, 1.06, 0.16]],
	"pipe_shotgun": [[0, 1.12, 0.12], [3, 1.08, 0.18]],
	"rpg": [[0, 1.04, 0.06]],
	"m79": [[0, 1.08, 0.04]],
	"mgl": [[0, 1.06, 0.08], [3, 1.02, 0.12], [6, 0.98, -0.10]],
	"bow": [[0, 1.00, 0.02]],
	"crossbow": [[0, 1.02, 0.04]],
	"chainsaw": [[0, 0.70, 0.10], [8, 0.55, -0.12], [16, 0.50, 0.10]],
	"flamethrower": [[0, 0.40, 0.04], [10, 0.30, -0.06], [20, 0.28, 0.05]],
}
const PLAIN := [[0, 1.0, 0.10], [6, 1.0, 0.10]]
const WANDER := 0.35  # The most a shot goes to a side, as a share of the kick.

## How heavy a gun is to swing about: times how far it trails, and how fast it swings (Hz).
const HEFT := {
	"pistol": Vector2(0.60, 3.6), "smg": Vector2(0.80, 3.1), "rifle": Vector2(1.00, 2.6), "shotgun": Vector2(1.10, 2.4),
	"dmr": Vector2(1.15, 2.3), "sniper": Vector2(1.35, 1.9), "heavy": Vector2(1.60, 1.6), "special": Vector2(1.45, 1.8),
}


## Climb and side of this shot of a burst, as shares of the gun's kick, without any chance.
static func step(kind: String, shot: float) -> Vector2:
	var path: Array = PATHS.get(kind, PLAIN)
	var last: int = path.size() - 1
	var end := float(path[last][0])
	if shot > end:
		# There and back between the last two for as long as the magazine lasts.
		var span := end - float(path[last - 1][0])
		shot = end - pingpong(shot - end, span)
	for i in range(1, path.size()):
		if shot <= float(path[i][0]):
			var part := smoothstep(float(path[i - 1][0]), float(path[i][0]), shot)
			return Vector2(lerpf(path[i - 1][1], path[i][1], part) * CLIMB, lerpf(path[i - 1][2], path[i][2], part) * PATH)
	return Vector2(float(path[last][1]) * CLIMB, float(path[last][2]) * PATH)


## Which shot of the path the next one is, after this long without one.
static func resume(shot: float, idle: float, cycle: float) -> float:
	return shot * (1.0 - clampf((idle - cycle * 1.2) / maxf(START_OVER, 0.01), 0.0, 1.0))


## How fast the aim comes back this long after a shot, times the gun's own.
static func comes_back(age: float, cycle: float, tail: float) -> float:
	var busy := minf(cycle, 0.14) * 1.05
	return lerpf(HOLD_BACK, tail, smoothstep(busy, busy + 0.12, age))


## Where the aim goes in a burst that nobody pulls against, in radians: side and climb at the height of
## each shot. It is worked out the way orbit_camera.gd does it. The gun's own feel is in weapon_handling.gd.
static func trace(kind: String, shots: int, kick: float, recover: float, own: Dictionary, cycle: float) -> PackedVector2Array:
	var made := PackedVector2Array()
	var at := Vector2.ZERO
	var due := Vector2.ZERO
	for i in shots:
		var one := step(kind, i)
		due += Vector2(one.y, one.x) * kick
		var top := Vector2(0.0, -INF)
		for tick in maxi(roundi(cycle * 60.0), 1):
			var taken := due * (1.0 - exp(-float(own["attack"]) / 60.0))
			due -= taken
			at += taken
			at *= exp(-recover * comes_back(tick / 60.0, cycle, own["tail"]) / 60.0)
			if at.y > top.y:
				top = at
		made.append(top)
	return made
