extends RefCounted
class_name WeaponSights

# How each weapon is aimed. The camera, the first-person view and the shot spread all read this.
#
# rear, front: the two points the eye looks through, in weapon space (x along the barrel, y up).
# eye: metres from the eye to the rear point. zoom: how much larger things look when aiming.
# time: seconds to bring the sights up. optic: a sight fitted to the rail, and where it sits.
# glass: a red dot window [centre, width, height, corner] in the optic's space, or the weapon's.
# mark: what glows in a red dot (dot, holo or triangle), its size in radians and its colour.
# scope: the look of a full scope view, from SCOPES.

const DEFS := {
	"m4": {"type": "holo", "rear": Vector2(0.130, 0.2370), "front": Vector2(0.600, 0.2370), "eye": 0.115, "zoom": 1.35, "time": 0.21,
		"optic": ["optic_holo", Vector2(0.115, 0.2045)], "glass": [Vector2(0.020, 0.0330), 0.0322, 0.0248, 0.0035], "mark": ["holo", 0.0165, Color(1.0, 0.06, 0.03)]},
	"rattler": {"type": "dot", "rear": Vector2(0.060, 0.2140), "front": Vector2(0.450, 0.2140), "eye": 0.105, "zoom": 1.25, "time": 0.20,
		"optic": ["optic_reflex", Vector2(0.050, 0.1815)], "glass": [Vector2(0.0158, 0.0322), 0.0274, 0.0210, 0.0065], "mark": ["dot", 0.0048, Color(1.0, 0.06, 0.03)]},
	"mpx": {"type": "dot", "rear": Vector2(0.060, 0.2715), "front": Vector2(0.430, 0.2715), "eye": 0.110, "zoom": 1.25, "time": 0.17,
		"optic": ["optic_tube", Vector2(0.060, 0.2355)], "glass": [Vector2(0.012, 0.0360), 0.0300, 0.0300, 0.0150], "mark": ["dot", 0.0040, Color(1.0, 0.06, 0.03)]},
	"mp5": {"type": "iron", "rear": Vector2(-0.0055, 0.2160), "front": Vector2(0.3458, 0.2160), "eye": 0.072, "zoom": 1.25, "time": 0.17},
	"aug": {"type": "dot", "rear": Vector2(0.040, 0.2212), "front": Vector2(0.430, 0.2212), "eye": 0.105, "zoom": 1.35, "time": 0.22,
		"optic": ["optic_reflex", Vector2(0.030, 0.1887)], "glass": [Vector2(0.0158, 0.0322), 0.0274, 0.0210, 0.0065], "mark": ["dot", 0.0048, Color(1.0, 0.06, 0.03)]},
	"flamethrower": {"type": "iron", "rear": Vector2(-0.018, 0.1560), "front": Vector2(0.370, 0.1580), "eye": 0.100, "zoom": 1.15, "time": 0.25},
	"tavor": {"type": "dot", "rear": Vector2(0.042, 0.2185), "front": Vector2(0.510, 0.2185), "eye": 0.105, "zoom": 1.38, "time": 0.22, "fit": 1.2,
		"optic": ["optic_reflex", Vector2(0.030, 0.1795)], "glass": [Vector2(0.0158, 0.0322), 0.0274, 0.0210, 0.0065], "mark": ["dot", 0.0048, Color(1.0, 0.06, 0.03)]},
	"mp7": {"type": "dot", "rear": Vector2(0.015, 0.1578), "front": Vector2(0.405, 0.1578), "eye": 0.105, "zoom": 1.25, "time": 0.16,
		"optic": ["optic_reflex", Vector2(0.005, 0.1253)], "glass": [Vector2(0.0158, 0.0322), 0.0274, 0.0210, 0.0065], "mark": ["dot", 0.0048, Color(1.0, 0.06, 0.03)]},
	"m18": {"type": "iron", "rear": Vector2(-0.056, 0.2155), "front": Vector2(0.267, 0.2125), "eye": 0.135, "zoom": 1.18, "time": 0.14},
	"spas12": {"type": "iron", "rear": Vector2(0.0665, 0.1665), "front": Vector2(0.755, 0.1700), "eye": 0.100, "zoom": 1.18, "time": 0.27},
	"ruger22": {"type": "iron", "rear": Vector2(0.2253, 0.0846), "front": Vector2(0.5820, 0.0846), "eye": 0.340, "zoom": 1.34, "time": 0.20},
	"mini14": {"type": "iron", "rear": Vector2(0.0240, 0.0985), "front": Vector2(0.5720, 0.0985), "eye": 0.090, "zoom": 1.42, "time": 0.24},
	"lever3030": {"type": "iron", "rear": Vector2(0.2245, 0.0862), "front": Vector2(0.6400, 0.0876), "eye": 0.340, "zoom": 1.38, "time": 0.24},
	"m1911": {"type": "iron", "rear": Vector2(-0.056, 0.2145), "front": Vector2(0.264, 0.2130), "eye": 0.135, "zoom": 1.18, "time": 0.15},
	"honeybadger": {"type": "dot", "rear": Vector2(0.100, 0.2370), "front": Vector2(0.490, 0.2370), "eye": 0.105, "zoom": 1.30, "time": 0.19,
		"optic": ["optic_reflex", Vector2(0.090, 0.2045)], "glass": [Vector2(0.0158, 0.0322), 0.0274, 0.0210, 0.0065], "mark": ["dot", 0.0048, Color(1.0, 0.06, 0.03)]},
	"galil": {"type": "iron", "rear": Vector2(-0.0620, 0.1270), "front": Vector2(0.4310, 0.1270), "eye": 0.075, "zoom": 1.34, "time": 0.23},
	"mp9": {"type": "iron", "rear": Vector2(-0.0640, 0.1330), "front": Vector2(0.1410, 0.1330), "eye": 0.090, "zoom": 1.22, "time": 0.14},
	"staccato": {"type": "iron", "rear": Vector2(-0.066, 0.2150), "front": Vector2(0.265, 0.2130), "eye": 0.135, "zoom": 1.18, "time": 0.14},
	"mcx_spear": {"type": "holo", "rear": Vector2(0.115, 0.2370), "front": Vector2(0.540, 0.2370), "eye": 0.115, "zoom": 1.42, "time": 0.25,
		"optic": ["optic_holo", Vector2(0.100, 0.2045)], "glass": [Vector2(0.020, 0.0330), 0.0322, 0.0248, 0.0035], "mark": ["holo", 0.0165, Color(1.0, 0.06, 0.03)]},
	"vss": {"type": "scope", "rear": Vector2(-0.065, 0.1395), "front": Vector2(0.235, 0.1395), "eye": 0.090, "zoom": 3.0, "time": 0.27, "scope": "horseshoe",
		"optic": ["optic_hunt", Vector2(0.040, 0.1110)]},
	"ksg": {"type": "dot", "rear": Vector2(0.020, 0.1885), "front": Vector2(0.400, 0.1885), "eye": 0.105, "zoom": 1.22, "time": 0.22,
		"optic": ["optic_reflex", Vector2(0.010, 0.1560)], "glass": [Vector2(0.0158, 0.0322), 0.0274, 0.0210, 0.0065], "mark": ["dot", 0.0060, Color(0.25, 1.0, 0.20)]},
	# The ladder stands far out on the barrel, so the eye is well behind it.
	"m79": {"type": "bead", "rear": Vector2(0.2922, 0.0985), "front": Vector2(0.4480, 0.0978), "eye": 0.360, "zoom": 1.20, "time": 0.25},
	"mgl": {"type": "dot", "rear": Vector2(0.200, 0.2715), "front": Vector2(0.600, 0.2715), "eye": 0.215, "zoom": 1.25, "time": 0.31,
		"glass": [Vector2(0.2190, 0.2715), 0.0360, 0.0296, 0.0040], "mark": ["dot", 0.0060, Color(1.0, 0.06, 0.03)]},
	"mossberg": {"type": "dot", "rear": Vector2(0.060, 0.0850), "front": Vector2(0.700, 0.0850), "eye": 0.105, "zoom": 1.18, "time": 0.23,
		"glass": [Vector2(0.0610, 0.0850), 0.0212, 0.0128, 0.0030], "mark": ["dot", 0.0062, Color(0.25, 1.0, 0.20)]},
	"ak": {"type": "iron", "rear": Vector2(0.1685, 0.1162), "front": Vector2(0.553, 0.1145), "eye": 0.110, "zoom": 1.32, "time": 0.23},
	"scar": {"type": "iron", "rear": Vector2(-0.022, 0.264), "front": Vector2(0.425, 0.264), "eye": 0.068, "zoom": 1.38, "time": 0.26},
	"svch": {"type": "iron", "rear": Vector2(-0.003, 0.153), "front": Vector2(0.4035, 0.153), "eye": 0.064, "zoom": 1.70, "time": 0.29},
	"lmg_tan": {"type": "iron", "rear": Vector2(-0.018, 0.250), "front": Vector2(0.527, 0.250), "eye": 0.070, "zoom": 1.38, "time": 0.36},
	"uzi": {"type": "iron", "rear": Vector2(-0.188, 0.2085), "front": Vector2(0.276, 0.2085), "eye": 0.075, "zoom": 1.22, "time": 0.18},
	"rpg": {"type": "iron", "rear": Vector2(-0.1175, 0.166), "front": Vector2(0.1445, 0.166), "eye": 0.115, "zoom": 1.45, "time": 0.38},
	"glock": {"type": "iron", "rear": Vector2(-0.044, 0.2155), "front": Vector2(0.3225, 0.2145), "eye": 0.135, "zoom": 1.18, "time": 0.14},
	"deagle": {"type": "iron", "rear": Vector2(-0.019, 0.2615), "front": Vector2(0.403, 0.2635), "eye": 0.150, "zoom": 1.22, "time": 0.19},
	"revolver": {"type": "iron", "rear": Vector2(0.0032, 0.1046), "front": Vector2(0.1785, 0.1046), "eye": 0.330, "zoom": 1.24, "time": 0.20},
	"bow": {"type": "iron", "rear": Vector2(-0.0200, 0.1150), "front": Vector2(0.5760, 0.1150), "eye": 0.080, "zoom": 1.35, "time": 0.22},
	"crossbow": {"type": "iron", "rear": Vector2(-0.0460, 0.1640), "front": Vector2(0.4560, 0.1640), "eye": 0.075, "zoom": 1.45, "time": 0.28},
	"mac1014": {"type": "iron", "rear": Vector2(0.087, 0.1740), "front": Vector2(0.771, 0.1680), "eye": 0.100, "zoom": 1.18, "time": 0.25},
	"pipe_shotgun": {"type": "bead", "rear": Vector2(0.118, 0.0885), "front": Vector2(0.4440, 0.0880), "eye": 0.150, "zoom": 1.12, "time": 0.24},
	"sawed_off": {"type": "bead", "rear": Vector2(0.160, 0.0850), "front": Vector2(0.6415, 0.0845), "eye": 0.190, "zoom": 1.10, "time": 0.19},
	"cal50": {"type": "scope", "rear": Vector2(-0.030, 0.163), "front": Vector2(0.257, 0.163), "eye": 0.090, "zoom": 5.0, "time": 0.40, "scope": "posts"},
	"bolt": {"type": "scope", "rear": Vector2(0.030, 0.1120), "front": Vector2(0.330, 0.1120), "eye": 0.090, "zoom": 3.5, "time": 0.29, "scope": "duplex",
		"optic": ["optic_hunt", Vector2(0.135, 0.0835)]},
}
# Each scope: which reticle, how much of the view the glass fills, how thick the shadow at its
# edge is, the tint of the lenses, and the colour of the lit part of the reticle (none if clear).
const SCOPES := {
	"grid": [0, 0.452, 0.20, Color(0.92, 1.0, 0.97), Color(1.0, 0.10, 0.05)],
	"dots": [1, 0.430, 0.27, Color(1.0, 0.98, 0.90), Color(0, 0, 0, 0)],
	"hash": [2, 0.446, 0.18, Color(0.95, 0.99, 1.0), Color(0, 0, 0, 0)],
	"tree": [3, 0.462, 0.16, Color(0.94, 1.0, 0.94), Color(0, 0, 0, 0)],
	"posts": [4, 0.418, 0.30, Color(1.0, 0.97, 0.86), Color(0, 0, 0, 0)],
	"duplex": [5, 0.470, 0.13, Color(1.0, 1.0, 0.98), Color(0, 0, 0, 0)],
	"fine": [6, 0.464, 0.15, Color(0.96, 0.98, 1.0), Color(1.0, 0.10, 0.05)],
	"horseshoe": [7, 0.440, 0.22, Color(0.93, 0.99, 1.0), Color(1.0, 0.12, 0.05)],
}
# How far a scoped weapon is raised before the scope fills the view.
const SCOPE_AT := 0.86


static func gun(kind: String) -> Dictionary:
	if not DEFS.has(kind):
		return {}
	return WeaponBuild.sight_def(kind, DEFS[kind])


static func has(kind: String) -> bool:
	return DEFS.has(kind)


static func scoped(kind: String) -> bool:
	var spec := gun(kind)
	return not spec.is_empty() and spec["type"] == "scope"


## Every weapon's sights come up this much sooner than its own time says. One number, so the
## lighter guns stay quicker than the heavy ones by as much as ever.
static var RAISE_PACE := 0.74


## Seconds to bring the sights up.
static func raise_time(kind: String) -> float:
	var spec := gun(kind)
	return float(spec["time"]) * RAISE_PACE if not spec.is_empty() else 0.2


static func zoom(kind: String) -> float:
	var spec := gun(kind)
	return float(spec["zoom"]) if not spec.is_empty() else 1.0


## The field of view that makes things look this many times larger.
static func zoomed(fov: float, times: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(fov) * 0.5) / times))


## Where the weapon goes so the camera looks straight through its sights.
## Gives the position and the pitch that levels the line between them.
static func sighted(kind: String, size: float) -> Array:
	var spec: Dictionary = gun(kind)
	var rear: Vector2 = spec["rear"]
	var line: Vector2 = (spec["front"] as Vector2) - rear
	var pitch := -line.angle()
	var turned := rear.rotated(pitch) * size
	return [Vector3(0.0, -turned.y, turned.x - float(spec["eye"])), pitch]


## Shots go where the sights point. From the hip the weapon's own spread applies.
static func spread_scale(kind: String, raised: float) -> float:
	if not DEFS.has(kind):
		return 1.0
	return (1.0 - raised * (1.0 if scoped(kind) else 0.9)) * WeaponBuild.spread_scale(kind)
