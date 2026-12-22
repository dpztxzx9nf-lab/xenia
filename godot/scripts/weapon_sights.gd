extends RefCounted
class_name WeaponSights

# How each weapon is aimed. The camera, the first-person view and the shot spread all read this.
#
# rear, front: the two points the eye looks through, in weapon space (x along the barrel, y up).
# eye: metres from the eye to the rear point. zoom: how much larger things look when aiming.
# time: seconds to bring the sights up. optic: a sight fitted to the rail, and where it sits.
# glass: a red dot window [centre, width, height, corner] in the optic's space, or the weapon's.
# scope: the reticle drawn in a full scope view.

const DEFS := {
	"m4": {"type": "holo", "rear": Vector2(0.130, 0.2370), "front": Vector2(0.600, 0.2370), "eye": 0.115, "zoom": 1.35, "time": 0.23,
		"optic": ["optic_holo", Vector2(0.115, 0.2045)], "glass": [Vector2(0.020, 0.0330), 0.0322, 0.0248, 0.0035]},
	"tavor": {"type": "dot", "rear": Vector2(0.060, 0.2155), "front": Vector2(0.480, 0.2155), "eye": 0.105, "zoom": 1.35, "time": 0.23,
		"optic": ["optic_tube", Vector2(0.060, 0.1795)], "glass": [Vector2(0.026, 0.0360), 0.0280, 0.0280, 0.0140]},
	"rattler": {"type": "dot", "rear": Vector2(0.060, 0.2140), "front": Vector2(0.450, 0.2140), "eye": 0.105, "zoom": 1.25, "time": 0.20,
		"optic": ["optic_reflex", Vector2(0.050, 0.1815)], "glass": [Vector2(0.0158, 0.0322), 0.0274, 0.0210, 0.0065]},
	"mpx": {"type": "dot", "rear": Vector2(0.060, 0.2715), "front": Vector2(0.430, 0.2715), "eye": 0.110, "zoom": 1.25, "time": 0.19,
		"optic": ["optic_tube", Vector2(0.060, 0.2355)], "glass": [Vector2(0.026, 0.0360), 0.0280, 0.0280, 0.0140]},
	"mossberg": {"type": "dot", "rear": Vector2(0.060, 0.0850), "front": Vector2(0.700, 0.0850), "eye": 0.105, "zoom": 1.18, "time": 0.25,
		"glass": [Vector2(0.0610, 0.0850), 0.0212, 0.0128, 0.0030]},
	"ak": {"type": "iron", "rear": Vector2(0.1685, 0.1162), "front": Vector2(0.553, 0.1145), "eye": 0.110, "zoom": 1.32, "time": 0.25},
	"scar": {"type": "iron", "rear": Vector2(-0.022, 0.264), "front": Vector2(0.425, 0.264), "eye": 0.068, "zoom": 1.38, "time": 0.26},
	"svch": {"type": "iron", "rear": Vector2(-0.003, 0.153), "front": Vector2(0.4035, 0.153), "eye": 0.064, "zoom": 1.70, "time": 0.29},
	"lmg_tan": {"type": "iron", "rear": Vector2(-0.018, 0.250), "front": Vector2(0.527, 0.250), "eye": 0.070, "zoom": 1.38, "time": 0.36},
	"lmg_black": {"type": "iron", "rear": Vector2(-0.030, 0.193), "front": Vector2(0.614, 0.193), "eye": 0.068, "zoom": 1.38, "time": 0.37},
	"uzi": {"type": "iron", "rear": Vector2(-0.188, 0.2085), "front": Vector2(0.276, 0.2085), "eye": 0.075, "zoom": 1.22, "time": 0.18},
	"rpg": {"type": "iron", "rear": Vector2(-0.1175, 0.166), "front": Vector2(0.1445, 0.166), "eye": 0.080, "zoom": 1.45, "time": 0.38},
	"glock": {"type": "iron", "rear": Vector2(-0.044, 0.2155), "front": Vector2(0.3225, 0.2145), "eye": 0.165, "zoom": 1.18, "time": 0.15},
	"m18": {"type": "iron", "rear": Vector2(-0.056, 0.2155), "front": Vector2(0.267, 0.2125), "eye": 0.165, "zoom": 1.18, "time": 0.15},
	"deagle": {"type": "iron", "rear": Vector2(-0.019, 0.2615), "front": Vector2(0.403, 0.2635), "eye": 0.180, "zoom": 1.22, "time": 0.19},
	"mac1014": {"type": "iron", "rear": Vector2(0.086, 0.1740), "front": Vector2(0.768, 0.1545), "eye": 0.120, "zoom": 1.18, "time": 0.25},
	"gauge12": {"type": "bead", "rear": Vector2(0.120, 0.1255), "front": Vector2(0.800, 0.1215), "eye": 0.170, "zoom": 1.15, "time": 0.25},
	"sawed_off": {"type": "bead", "rear": Vector2(0.160, 0.0850), "front": Vector2(0.642, 0.0825), "eye": 0.190, "zoom": 1.10, "time": 0.19},
	"hti": {"type": "scope", "rear": Vector2(-0.578, 0.1285), "front": Vector2(-0.196, 0.1285), "eye": 0.090, "zoom": 6.5, "time": 0.40, "scope": "mil"},
	"m99": {"type": "scope", "rear": Vector2(0.005, 0.2010), "front": Vector2(0.395, 0.2010), "eye": 0.090, "zoom": 6.5, "time": 0.41, "scope": "mil",
		"optic": ["optic_long", Vector2(0.050, 0.1665)]},
	"xm500": {"type": "scope", "rear": Vector2(-0.038, 0.191), "front": Vector2(0.327, 0.191), "eye": 0.090, "zoom": 6.0, "time": 0.40, "scope": "mil"},
	"ballista": {"type": "scope", "rear": Vector2(-0.040, 0.181), "front": Vector2(0.342, 0.181), "eye": 0.090, "zoom": 5.0, "time": 0.34, "scope": "tree"},
	"cal50": {"type": "scope", "rear": Vector2(-0.030, 0.163), "front": Vector2(0.257, 0.163), "eye": 0.090, "zoom": 5.0, "time": 0.40, "scope": "tree"},
	"deagle_silver": {"type": "iron", "rear": Vector2(-0.019, 0.2615), "front": Vector2(0.403, 0.2635), "eye": 0.180, "zoom": 1.22, "time": 0.20},
	"bolt_tan": {"type": "scope", "rear": Vector2(0.055, 0.1780), "front": Vector2(0.445, 0.1780), "eye": 0.090, "zoom": 7.0, "time": 0.39, "scope": "tree",
		"optic": ["optic_long", Vector2(0.100, 0.1435)]},
	"cal50_tan": {"type": "scope", "rear": Vector2(0.070, 0.1690), "front": Vector2(0.460, 0.1690), "eye": 0.090, "zoom": 6.0, "time": 0.41, "scope": "mil",
		"optic": ["optic_long", Vector2(0.115, 0.1345)]},
	"bolt": {"type": "scope", "rear": Vector2(0.030, 0.1120), "front": Vector2(0.330, 0.1120), "eye": 0.090, "zoom": 3.5, "time": 0.32, "scope": "duplex",
		"optic": ["optic_hunt", Vector2(0.135, 0.0835)]},
}
# How far a scoped weapon is raised before the scope fills the view.
const SCOPE_AT := 0.86


static func has(kind: String) -> bool:
	return DEFS.has(kind)


static func scoped(kind: String) -> bool:
	return DEFS.has(kind) and DEFS[kind]["type"] == "scope"


## Seconds to bring the sights up.
static func raise_time(kind: String) -> float:
	return float(DEFS[kind]["time"]) if DEFS.has(kind) else 0.2


static func zoom(kind: String) -> float:
	return float(DEFS[kind]["zoom"]) if DEFS.has(kind) else 1.0


## The field of view that makes things look this many times larger.
static func zoomed(fov: float, times: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(fov) * 0.5) / times))


## Where the weapon goes so the camera looks straight through its sights.
## Gives the position and the pitch that levels the line between them.
static func sighted(kind: String, size: float) -> Array:
	var gun: Dictionary = DEFS[kind]
	var rear: Vector2 = gun["rear"]
	var line: Vector2 = (gun["front"] as Vector2) - rear
	var pitch := -line.angle()
	var turned := rear.rotated(pitch) * size
	return [Vector3(0.0, -turned.y, turned.x - float(gun["eye"])), pitch]


## Shots go where the sights point. From the hip the weapon's own spread applies.
static func spread_scale(kind: String, raised: float) -> float:
	if not DEFS.has(kind):
		return 1.0
	return 1.0 - raised * (1.0 if scoped(kind) else 0.9)
