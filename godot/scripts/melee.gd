extends RefCounted

## How each hand weapon is held and swung. The first-person view, the body and the hit all
## read this table, so what lands is what is seen.
##
## A place is [where the right fist is, which way the head end points, which way the striking
## side faces], from the eye: X right, Y up, -Z ahead, in metres. Weapon models lie along X
## with the head end forward and the striking side down.
##
## hold      at rest
## swings    keys of one swing, [time, fist, head end, striking side, slide], from 0 to 1 over
##           the weapon's cycle. A weapon with two swings takes turns
## contact   when it lands, on the same clock
## left      where the left fist holds the handle, for a two-handed weapon
## guard     where an empty left fist waits, for one that is held up in front
## arc       how wide it cuts, in degrees, and how many it can hit at once
## knock     push in metres a second, and how long what it hits is stopped for
## head      extra damage on a clean hit to the head
## stick     how long the swing catches on what it hits, in seconds

const DEFS := {
	"combat_knife": {
		"hold": [Vector3(0.205, -0.215, -0.420), Vector3(-0.46, 0.76, -0.46), Vector3(-0.74, -0.58, -0.34)],
		"swings": [
			[[0.18, Vector3(0.330, -0.130, -0.360), Vector3(0.45, 0.68, -0.58), Vector3(-0.55, -0.25, -0.80)],
				[0.40, Vector3(0.090, -0.150, -0.560), Vector3(-0.20, 0.34, -0.92), Vector3(-0.95, -0.28, 0.10)],
				[0.60, Vector3(-0.110, -0.250, -0.470), Vector3(-0.86, 0.05, -0.50), Vector3(-0.40, -0.55, 0.60)]],
			[[0.18, Vector3(-0.050, -0.170, -0.400), Vector3(-0.80, 0.50, -0.33), Vector3(0.10, -0.40, -0.90)],
				[0.40, Vector3(0.120, -0.140, -0.560), Vector3(0.05, 0.36, -0.93), Vector3(0.95, -0.28, -0.05)],
				[0.60, Vector3(0.330, -0.220, -0.440), Vector3(0.80, 0.22, -0.55), Vector3(0.50, -0.55, 0.50)]],
		],
		"contact": 0.38, "guard": Vector3(-0.190, -0.265, -0.360),
		"arc": 70.0, "targets": 1, "knock": 0.8, "stagger": 0.18, "head": 1.0, "stick": 0.030, "air": "melee_swing_light", "hit": "melee_hit_blade",
	},
	"camp_hatchet": {
		"hold": [Vector3(0.235, -0.255, -0.450), Vector3(-0.24, 0.91, -0.33), Vector3(-0.72, -0.36, -0.60)],
		"swings": [
			[[0.30, Vector3(0.280, -0.020, -0.350), Vector3(0.22, 0.86, 0.46), Vector3(-0.10, 0.45, -0.89)],
				[0.46, Vector3(0.170, -0.150, -0.540), Vector3(-0.32, 0.50, -0.80), Vector3(-0.34, -0.80, -0.50)],
				[0.60, Vector3(0.070, -0.300, -0.480), Vector3(-0.42, -0.22, -0.88), Vector3(-0.22, -0.93, 0.30)]],
		],
		"contact": 0.46,
		"arc": 60.0, "targets": 1, "knock": 2.5, "stagger": 0.30, "head": 1.15, "stick": 0.055, "air": "melee_swing_light", "hit": "melee_hit_axe_chop",
	},
	"crowbar": {
		"hold": [Vector3(0.225, -0.280, -0.440), Vector3(-0.36, 0.82, -0.44), Vector3(-0.80, -0.50, -0.34)],
		"swings": [
			[[0.28, Vector3(0.360, -0.050, -0.320), Vector3(0.55, 0.75, 0.36), Vector3(-0.50, 0.05, -0.86)],
				[0.46, Vector3(0.080, -0.160, -0.550), Vector3(-0.10, 0.32, -0.94), Vector3(-0.80, -0.58, -0.10)],
				[0.62, Vector3(-0.120, -0.330, -0.440), Vector3(-0.78, -0.28, -0.56), Vector3(-0.40, -0.75, 0.52)]],
			[[0.28, Vector3(-0.060, -0.080, -0.360), Vector3(-0.72, 0.68, 0.10), Vector3(0.15, -0.05, -0.98)],
				[0.46, Vector3(0.120, -0.160, -0.550), Vector3(0.00, 0.32, -0.95), Vector3(0.84, -0.52, -0.14)],
				[0.62, Vector3(0.330, -0.320, -0.420), Vector3(0.74, -0.20, -0.64), Vector3(0.45, -0.72, 0.52)]],
		],
		"contact": 0.45,
		"arc": 75.0, "targets": 2, "knock": 3.5, "stagger": 0.40, "head": 1.1, "stick": 0.065, "air": "melee_swing_heavy", "hit": "melee_hit_metal_crowbar",
	},
	"baseball_bat": {
		"hold": [Vector3(0.190, -0.270, -0.420), Vector3(0.36, 0.88, -0.30), Vector3(-0.45, -0.12, -0.88)],
		"swings": [
			[[0.32, Vector3(0.320, -0.130, -0.270), Vector3(0.60, 0.62, 0.50), Vector3(-0.55, -0.10, -0.83)],
				[0.50, Vector3(0.050, -0.190, -0.520), Vector3(0.10, 0.10, -0.99), Vector3(-1.00, 0.0, -0.08)],
				[0.66, Vector3(-0.170, -0.170, -0.400), Vector3(-0.93, 0.20, -0.30), Vector3(-0.30, 0.0, 0.95)],
				[0.78, Vector3(-0.170, -0.160, -0.330), Vector3(-0.88, 0.46, 0.10), Vector3(0.10, 0.0, 0.99)]],
		],
		"contact": 0.49, "left": -0.090,
		"arc": 110.0, "targets": 3, "knock": 8.0, "stagger": 0.50, "head": 1.0, "stick": 0.070, "air": "melee_swing_heavy", "hit": "melee_hit_wood_bat",
	},
	"iron_club": {
		"hold": [Vector3(0.170, -0.285, -0.420), Vector3(-0.22, -0.20, -0.95), Vector3(-0.95, -0.18, 0.25)],
		"swings": [
			[[0.30, Vector3(0.330, -0.040, -0.300), Vector3(0.62, 0.66, 0.42), Vector3(-0.50, -0.10, -0.86)],
				[0.47, Vector3(0.060, -0.150, -0.530), Vector3(0.04, 0.16, -0.98), Vector3(-0.99, 0.05, -0.05)],
				[0.60, Vector3(-0.150, -0.060, -0.400), Vector3(-0.80, 0.52, -0.30), Vector3(-0.35, 0.15, 0.92)],
				[0.74, Vector3(-0.140, -0.030, -0.330), Vector3(-0.60, 0.78, 0.18), Vector3(0.10, -0.15, 0.98)]],
		],
		"contact": 0.46, "left": -0.095,
		"arc": 60.0, "targets": 1, "knock": 2.5, "stagger": 0.28, "head": 1.7, "stick": 0.040, "air": "melee_swing_light", "hit": "melee_hit_metal_crowbar",
	},
	"machete": {
		"hold": [Vector3(0.245, -0.265, -0.440), Vector3(-0.44, 0.76, -0.48), Vector3(-0.76, -0.60, -0.26)],
		"swings": [
			[[0.26, Vector3(0.350, 0.000, -0.310), Vector3(0.62, 0.74, 0.25), Vector3(-0.45, 0.10, -0.88)],
				[0.45, Vector3(0.080, -0.150, -0.560), Vector3(-0.05, 0.28, -0.96), Vector3(-0.78, -0.60, -0.12)],
				[0.62, Vector3(-0.170, -0.320, -0.440), Vector3(-0.90, -0.18, -0.40), Vector3(-0.25, -0.70, 0.66)]],
			[[0.26, Vector3(-0.080, -0.230, -0.390), Vector3(-0.92, 0.12, -0.36), Vector3(0.10, 0.30, -0.95)],
				[0.45, Vector3(0.110, -0.170, -0.560), Vector3(-0.04, 0.22, -0.97), Vector3(0.88, 0.46, 0.02)],
				[0.62, Vector3(0.340, -0.080, -0.420), Vector3(0.80, 0.42, -0.42), Vector3(0.30, 0.45, 0.84)]],
		],
		"contact": 0.44,
		"arc": 110.0, "targets": 3, "knock": 1.8, "stagger": 0.28, "head": 1.1, "stick": 0.045, "air": "melee_swing_light", "hit": "melee_hit_blade",
	},
	"fire_axe": {
		"hold": [Vector3(0.170, -0.230, -0.460), Vector3(0.30, 0.84, -0.45), Vector3(-0.78, -0.10, -0.62)],
		"swings": [
			[[0.36, Vector3(0.190, 0.010, -0.360), Vector3(0.30, 0.82, 0.48), Vector3(-0.30, 0.45, -0.84)],
				[0.44, Vector3(0.190, 0.035, -0.360), Vector3(0.28, 0.84, 0.44), Vector3(-0.30, 0.42, -0.86)],
				[0.55, Vector3(0.110, -0.170, -0.500), Vector3(-0.14, 0.52, -0.84), Vector3(-0.22, -0.82, -0.52), 0.8],
				[0.66, Vector3(0.050, -0.300, -0.460), Vector3(-0.26, -0.20, -0.94), Vector3(-0.16, -0.96, 0.22), 1.0],
				[0.76, Vector3(0.060, -0.310, -0.440), Vector3(-0.24, -0.16, -0.95), Vector3(-0.16, -0.96, 0.18), 0.8]],
		],
		"contact": 0.55, "left": -0.250, "slide": 0.130,
		"arc": 80.0, "targets": 3, "knock": 6.0, "stagger": 0.90, "head": 1.0, "stick": 0.110, "air": "melee_swing_heavy", "hit": "melee_hit_axe_chop",
	},
}

# Middle of what the closed fist holds, from the wrist. The left hand mirrors it.
const FIST := Vector3(-0.031, 0.092, 0.010)
# An empty fist held up in front.
static var GUARD_TURN := Basis.from_euler(Vector3(0.50, -0.35, -0.30))
# Lowered and tipped forward while running.
const RUN := Vector3(0.050, -0.120, 0.070)
const RUN_TILT := -0.42

static var _paths := {}


static func has(kind: String) -> bool:
	return DEFS.has(kind)


static func of(kind: String) -> Dictionary:
	return DEFS.get(kind, {})


## Where the weapon is, from the eye. `at` runs from 0 to 1 over a swing, or is below zero at
## rest. `side` counts swings, and `run` lowers it for a sprint.
static func place(kind: String, at: float, side: int = 0, run: float = 0.0) -> Transform3D:
	var gun: Dictionary = DEFS[kind]
	var fist: Vector3
	var turn: Quaternion
	var slid := 0.0
	if at < 0.0 or at >= 1.0:
		fist = gun["hold"][0]
		turn = _facing(gun["hold"][1], gun["hold"][2])
	else:
		var path := _path(kind, side % (gun["swings"] as Array).size())
		var i := 1
		while i < path.size() - 2 and at > float(path[i + 1][0]):
			i += 1
		var a: Array = path[i - 1]
		var b: Array = path[i]
		var c: Array = path[i + 1]
		var d: Array = path[mini(i + 2, path.size() - 1)]
		var span := float(c[0]) - float(b[0])
		var t := (at - float(b[0])) / span
		var before := float(a[0]) - float(b[0])
		var after := float(d[0]) - float(b[0])
		fist = (b[1] as Vector3).cubic_interpolate_in_time(c[1], a[1], d[1], t, span, before, after)
		turn = (b[2] as Quaternion).spherical_cubic_interpolate_in_time(c[2], a[2], d[2], t, span, before, after)
		slid = lerpf(b[3], c[3], smoothstep(0.0, 1.0, t)) * float(gun.get("slide", 0.0))
	var basis := Basis(turn)
	if run > 0.0:
		fist += RUN * run
		basis = Basis(Vector3.RIGHT, RUN_TILT * run) * basis
	# Sliding lets the handle run up through the right fist, toward the left one.
	return Transform3D(basis, fist + basis.x * slid)


## The point on the handle the right fist is on.
static func grip(kind: String, tool: Transform3D, at: float) -> Vector3:
	var gun: Dictionary = DEFS[kind]
	if not gun.has("slide") or at < 0.0:
		return tool.origin
	var path := _path(kind, 0)
	var i := 1
	while i < path.size() - 2 and at > float(path[i + 1][0]):
		i += 1
	var t := clampf((at - float(path[i][0])) / (float(path[i + 1][0]) - float(path[i][0])), 0.0, 1.0)
	return tool.origin - tool.basis.x * lerpf(path[i][3], path[i + 1][3], smoothstep(0.0, 1.0, t)) * float(gun["slide"])


## A fist closed on the handle: the head end leaves on the thumb's side, and the knuckles
## face the way it strikes.
static func fist(tool: Transform3D, at: Vector3, left: bool = false) -> Transform3D:
	var hand := Basis(tool.basis.z, -tool.basis.y, tool.basis.x)
	var middle := Vector3(-FIST.x, FIST.y, FIST.z) if left else FIST
	return Transform3D(hand, at - hand * middle)


## Where the swing is on the clock when it lands, in seconds from the start.
static func contact(kind: String) -> float:
	return Weapons.cycle_time(kind) * float(DEFS[kind]["contact"])


static func _path(kind: String, side: int) -> Array:
	var key := "%s%d" % [kind, side]
	if not _paths.has(key):
		var gun: Dictionary = DEFS[kind]
		var hold: Array = gun["hold"]
		var rest := _facing(hold[1], hold[2])
		var made := [[-0.2, hold[0], rest, 0.0], [0.0, hold[0], rest, 0.0]]
		for step: Array in gun["swings"][side]:
			made.append([step[0], step[1], _facing(step[2], step[3]), step[4] if step.size() > 4 else 0.0])
		made.append_array([[1.0, hold[0], rest, 0.0], [1.2, hold[0], rest, 0.0]])
		_paths[key] = made
	return _paths[key]


static func _facing(head: Vector3, edge: Vector3) -> Quaternion:
	var along := head.normalized()
	var up := -(edge - along * edge.dot(along)).normalized()
	return Basis(along, up, along.cross(up)).get_rotation_quaternion()
