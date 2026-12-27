extends RefCounted
## The bodies of the animals, sculpted from rings: one skinned mesh for each kind and coat, made
## once and shared. Sizes are those of real animals, in metres, facing -z with the feet on y = 0.
##
## A plan says where the joints are, for wildlife_rig.gd to move, and `mesh` draws it. The colour
## is in the vertices, so every animal shares the one material.

const Kit := preload("res://scripts/map_kit.gd")

enum Bone { ROOT, NECK, HEAD, EAR_L, EAR_R, TAIL, FL, FL2, FL3, FR, FR2, FR3, BL, BL2, BL3, BR, BR2, BR3 }
const BONES := 18
const LEGS: Array[int] = [Bone.FL, Bone.FR, Bone.BL, Bone.BR]
const SIDES := 9

const DARK := Color("1E1A1C")
const HOOF := Color("2B2320")
const ANTLER := Color("D9C39A")
const TUSK := Color("E9DFC4")

## Coats: back, belly, legs, face, muzzle, ears, tail and what is under the tail.
const COATS := {
	"doe": {"top": Color("B5713A"), "under": Color("EAD9BC"), "leg": Color("A5642F"), "face": Color("B5713A"), "muzzle": Color("5B3A26"), "ear": Color("9A5C2C"), "tail": Color("B5713A"), "flag": Color("F6F0E2")},
	"buck": {"top": Color("9C5E2E"), "under": Color("E3D0B0"), "leg": Color("8C5327"), "face": Color("8C5327"), "muzzle": Color("4A2F20"), "ear": Color("85502A"), "tail": Color("9C5E2E"), "flag": Color("F6F0E2")},
	"wolf": {"top": Color("5F6670"), "under": Color("C9C3B4"), "leg": Color("A89F8E"), "face": Color("7B8088"), "muzzle": Color("D5CFC0"), "ear": Color("4A4F58"), "tail": Color("5F6670"), "flag": Color("9A968C")},
	"blight": {"top": Color("3A3C40"), "under": Color("6A6760"), "leg": Color("4A4742"), "face": Color("4E4C48"), "muzzle": Color("5C5852"), "ear": Color("2C2E32"), "tail": Color("3A3C40"), "flag": Color("5A5854")},
	"hound": {"top": Color("4A3C32"), "under": Color("6B5A4C"), "leg": Color("3F332C"), "face": Color("534338"), "muzzle": Color("3A2E28"), "ear": Color("3A2E28"), "tail": Color("4A3C32"), "flag": Color("5C4A3C")},
	"bear": {"top": Color("2B2627"), "under": Color("231F20"), "leg": Color("231F20"), "face": Color("2B2627"), "muzzle": Color("8A6242"), "jaw": Color("2B2627"), "ear": Color("1F1B1C"), "tail": Color("2B2627"), "flag": Color("231F20")},
	"boar": {"top": Color("4A3B30"), "under": Color("67533F"), "leg": Color("2E2622"), "face": Color("44362B"), "muzzle": Color("6E5648"), "ear": Color("352A23"), "tail": Color("2E2622"), "flag": Color("2E2622")},
	"rabbit": {"top": Color("8E7558"), "under": Color("D9CDB6"), "leg": Color("9C8364"), "face": Color("8E7558"), "muzzle": Color("B9A588"), "jaw": Color("CDBFA6"), "ear": Color("7C6448"), "tail": Color("A58F72"), "flag": Color("F6F2E8")},
	"shepherd": {"top": Color("2F2826"), "under": Color("D08A3E"), "leg": Color("C98337"), "face": Color("C98337"), "muzzle": Color("2F2826"), "ear": Color("2F2826"), "tail": Color("2F2826"), "flag": Color("B87530")},
	"lab": {"top": Color("E3B25C"), "under": Color("F2D596"), "leg": Color("E3B25C"), "face": Color("E3B25C"), "muzzle": Color("EFCD88"), "ear": Color("C48F3D"), "tail": Color("E3B25C"), "flag": Color("F2D596")},
	"husky": {"top": Color("4B5666"), "under": Color("F4F2EC"), "leg": Color("F4F2EC"), "face": Color("4B5666"), "muzzle": Color("F4F2EC"), "ear": Color("3B4452"), "tail": Color("4B5666"), "flag": Color("F4F2EC")},
}

static var _plans: Dictionary[String, Dictionary] = {}
static var _meshes: Dictionary[String, Mesh] = {}
static var _paint: StandardMaterial3D

var _tool := SurfaceTool.new()


static func paint() -> StandardMaterial3D:
	if _paint == null:
		_paint = Kit.painted()
	return _paint


## Let go of the shared meshes, so nothing outlives the renderer at exit.
static func clear() -> void:
	_plans.clear()
	_meshes.clear()
	_paint = null


# Where the joints are

## `body`, `neck` and `head` are rings of [z, y, half width, half height].
static func plan(coat: String) -> Dictionary:
	if not _plans.has(coat):
		var made: Dictionary
		match coat:
			"doe", "buck":
				made = _deer(coat == "buck")
			"bear":
				made = _bear()
			"boar":
				made = _boar()
			"rabbit":
				made = _rabbit()
			_:
				made = _canine(coat)
		made["coat"] = coat
		_plans[coat] = made
	return _plans[coat]


static func _deer(antlers: bool) -> Dictionary:
	return {
		"root": Vector3(0, 0.84, 0), "neck_at": Vector3(0, 0.95, -0.44), "head_at": Vector3(0, 1.33, -0.70),
		"body": [[0.60, 0.92, 0.04, 0.05], [0.53, 0.89, 0.12, 0.15], [0.34, 0.87, 0.155, 0.185], [0.05, 0.84, 0.155, 0.20], [-0.25, 0.85, 0.15, 0.215], [-0.44, 0.89, 0.115, 0.185], [-0.56, 0.93, 0.05, 0.09]],
		"neck": [[-0.36, 0.93, 0.095, 0.165], [-0.51, 1.07, 0.076, 0.12], [-0.62, 1.22, 0.062, 0.09], [-0.70, 1.34, 0.055, 0.072]],
		"head": [[-0.65, 1.365, 0.035, 0.045], [-0.71, 1.372, 0.064, 0.074], [-0.79, 1.352, 0.061, 0.070], [-0.865, 1.318, 0.046, 0.055], [-0.93, 1.290, 0.039, 0.046], [-0.96, 1.278, 0.028, 0.034]],
		"eye": Vector3(0.057, 1.378, -0.785), "nose": Vector3(0, 1.297, -0.955),
		"ear": [Vector3(0.045, 1.41, -0.70), Vector3(0.105, 1.475, -0.68), Vector3(0.165, 1.53, -0.655)], "ear_wide": 0.036,
		"tail": [Vector3(0, 0.95, 0.57), Vector3(0, 0.86, 0.64), Vector3(0, 0.74, 0.66)], "tail_wide": 0.038,
		"fore": {"hip": Vector3(0.092, 0.80, -0.40), "a": 0.215, "b": 0.31, "c": 0.31, "foot": -0.31, "tilt": 0.0},
		"hind": {"hip": Vector3(0.095, 0.84, 0.37), "a": 0.28, "b": 0.32, "c": 0.36, "foot": 0.46, "tilt": 0.08},
		"thick": 1.0, "hoofed": true, "antlers": antlers, "stride": 1.0, "half": 0.16,
	}


## A grown black bear: some 1.7 m from nose to tail and just over 0.9 m at the shoulder.
static func _bear() -> Dictionary:
	return {
		"root": Vector3(0, 0.65, 0), "neck_at": Vector3(0, 0.72, -0.48), "head_at": Vector3(0, 0.80, -0.72),
		"body": [[0.68, 0.66, 0.06, 0.08], [0.60, 0.64, 0.19, 0.21], [0.36, 0.65, 0.235, 0.26], [0.06, 0.63, 0.24, 0.265], [-0.24, 0.65, 0.23, 0.265], [-0.46, 0.69, 0.185, 0.23], [-0.60, 0.71, 0.09, 0.12]],
		"neck": [[-0.40, 0.72, 0.170, 0.205], [-0.57, 0.76, 0.145, 0.165], [-0.71, 0.80, 0.122, 0.130]],
		"head": [[-0.65, 0.82, 0.070, 0.075], [-0.73, 0.825, 0.122, 0.118], [-0.83, 0.810, 0.112, 0.106], [-0.90, 0.775, 0.074, 0.074], [-0.98, 0.755, 0.060, 0.058], [-1.02, 0.750, 0.044, 0.044]],
		"eye": Vector3(0.074, 0.838, -0.868), "nose": Vector3(0, 0.776, -1.018),
		"ear": [Vector3(0.080, 0.905, -0.735), Vector3(0.102, 0.955, -0.730), Vector3(0.106, 0.976, -0.730)], "ear_wide": 0.054, "ear_tip": 0.70,
		"tail": [Vector3(0, 0.72, 0.65), Vector3(0, 0.67, 0.71), Vector3(0, 0.61, 0.72)], "tail_wide": 0.045,
		"fore": {"hip": Vector3(0.150, 0.62, -0.40), "a": 0.24, "b": 0.245, "c": 0.155, "foot": -0.375, "tilt": 0.0},
		"hind": {"hip": Vector3(0.155, 0.64, 0.38), "a": 0.27, "b": 0.255, "c": 0.165, "foot": 0.46, "tilt": 0.25},
		"thick": 2.0, "big": 1.75, "hoofed": false, "antlers": false, "stride": 1.0, "half": 0.24,
	}


## A wild boar: high in the shoulder, low behind, and a third of it is head.
static func _boar() -> Dictionary:
	return {
		"root": Vector3(0, 0.53, 0), "neck_at": Vector3(0, 0.60, -0.38), "head_at": Vector3(0, 0.57, -0.57),
		"body": [[0.57, 0.60, 0.05, 0.06], [0.50, 0.57, 0.12, 0.15], [0.29, 0.55, 0.155, 0.20], [0.02, 0.55, 0.165, 0.225], [-0.22, 0.58, 0.165, 0.250], [-0.40, 0.60, 0.130, 0.210], [-0.50, 0.60, 0.070, 0.120]],
		"neck": [[-0.32, 0.60, 0.125, 0.200], [-0.46, 0.59, 0.115, 0.165], [-0.57, 0.57, 0.100, 0.130]],
		"head": [[-0.51, 0.585, 0.060, 0.075], [-0.58, 0.585, 0.100, 0.115], [-0.68, 0.555, 0.085, 0.095], [-0.77, 0.510, 0.060, 0.065], [-0.86, 0.475, 0.047, 0.048], [-0.90, 0.465, 0.043, 0.044]],
		"eye": Vector3(0.069, 0.602, -0.690), "nose": Vector3(0, 0.468, -0.898),
		"ear": [Vector3(0.060, 0.68, -0.570), Vector3(0.086, 0.745, -0.575), Vector3(0.102, 0.805, -0.590)], "ear_wide": 0.036,
		"tail": [Vector3(0, 0.63, 0.54), Vector3(0, 0.53, 0.60), Vector3(0, 0.40, 0.61)], "tail_wide": 0.016,
		"fore": {"hip": Vector3(0.095, 0.50, -0.30), "a": 0.17, "b": 0.19, "c": 0.16, "foot": -0.265, "tilt": 0.0},
		"hind": {"hip": Vector3(0.100, 0.54, 0.32), "a": 0.20, "b": 0.20, "c": 0.19, "foot": 0.40, "tilt": 0.12},
		"thick": 1.12, "big": 1.2, "hoofed": true, "antlers": false, "tusks": true, "stride": 1.0, "half": 0.17,
	}


## A cottontail: 0.35 m long, and 0.3 m to the tips of its ears.
static func _rabbit() -> Dictionary:
	return {
		"root": Vector3(0, 0.115, 0), "neck_at": Vector3(0, 0.13, -0.09), "head_at": Vector3(0, 0.155, -0.12),
		"body": [[0.155, 0.110, 0.015, 0.020], [0.130, 0.108, 0.050, 0.060], [0.060, 0.115, 0.066, 0.080], [-0.020, 0.112, 0.060, 0.070], [-0.080, 0.115, 0.047, 0.056], [-0.115, 0.120, 0.025, 0.030]],
		"neck": [[-0.070, 0.122, 0.040, 0.048], [-0.100, 0.140, 0.035, 0.040], [-0.122, 0.155, 0.030, 0.034]],
		"head": [[-0.100, 0.165, 0.018, 0.020], [-0.125, 0.168, 0.034, 0.036], [-0.155, 0.163, 0.031, 0.034], [-0.180, 0.152, 0.022, 0.025], [-0.195, 0.147, 0.013, 0.015]],
		"eye": Vector3(0.0285, 0.172, -0.152), "nose": Vector3(0, 0.153, -0.194),
		"ear": [Vector3(0.014, 0.205, -0.120), Vector3(0.021, 0.240, -0.106), Vector3(0.025, 0.292, -0.092)], "ear_wide": 0.019, "ear_tip": 0.45,
		"tail": [Vector3(0, 0.125, 0.140), Vector3(0, 0.140, 0.170), Vector3(0, 0.150, 0.186)], "tail_wide": 0.027,
		"fore": {"hip": Vector3(0.028, 0.095, -0.075), "a": 0.042, "b": 0.045, "c": 0.028, "foot": -0.070, "tilt": 0.0},
		"hind": {"hip": Vector3(0.040, 0.100, 0.070), "a": 0.060, "b": 0.075, "c": 0.060, "foot": 0.075, "tilt": 0.55},
		"thick": 0.40, "big": 0.55, "hoofed": false, "antlers": false, "stride": 3.2, "half": 0.065,
	}


static func _canine(coat: String) -> Dictionary:
	var made := {
		"root": Vector3(0, 0.47, 0), "neck_at": Vector3(0, 0.53, -0.27), "head_at": Vector3(0, 0.71, -0.41),
		"body": [[0.37, 0.52, 0.035, 0.045], [0.31, 0.50, 0.09, 0.10], [0.15, 0.48, 0.096, 0.112], [-0.06, 0.465, 0.112, 0.135], [-0.24, 0.475, 0.112, 0.150], [-0.33, 0.51, 0.082, 0.115], [-0.39, 0.54, 0.04, 0.055]],
		"neck": [[-0.23, 0.53, 0.092, 0.125], [-0.33, 0.62, 0.082, 0.102], [-0.41, 0.70, 0.070, 0.080]],
		"head": [[-0.36, 0.725, 0.04, 0.045], [-0.42, 0.735, 0.073, 0.07], [-0.49, 0.725, 0.067, 0.064], [-0.535, 0.698, 0.046, 0.047], [-0.59, 0.686, 0.039, 0.040], [-0.618, 0.682, 0.028, 0.031]],
		"eye": Vector3(0.049, 0.748, -0.515), "nose": Vector3(0, 0.702, -0.616),
		"ear": [Vector3(0.046, 0.775, -0.42), Vector3(0.053, 0.835, -0.425), Vector3(0.057, 0.878, -0.43)], "ear_wide": 0.041,
		"tail": [Vector3(0, 0.53, 0.34), Vector3(0, 0.44, 0.46), Vector3(0, 0.31, 0.52)], "tail_wide": 0.038,
		"fore": {"hip": Vector3(0.080, 0.45, -0.265), "a": 0.135, "b": 0.19, "c": 0.15, "foot": -0.205, "tilt": 0.0},
		"hind": {"hip": Vector3(0.082, 0.47, 0.24), "a": 0.168, "b": 0.187, "c": 0.17, "foot": 0.31, "tilt": 0.18},
		"thick": 1.0, "hoofed": false, "antlers": false, "stride": 1.0, "half": 0.115,
	}
	match coat:
		"lab":
			made["thick"] = 1.14
			made["ear"] = [Vector3(0.062, 0.775, -0.425), Vector3(0.088, 0.735, -0.435), Vector3(0.09, 0.67, -0.445)]
			made["tail"] = [Vector3(0, 0.53, 0.34), Vector3(0, 0.52, 0.48), Vector3(0, 0.50, 0.63)]
			made["tail_wide"] = 0.03
		"husky":
			made["thick"] = 1.06
			made["ear"] = [Vector3(0.047, 0.775, -0.42), Vector3(0.052, 0.825, -0.425), Vector3(0.053, 0.868, -0.43)]
			made["tail"] = [Vector3(0, 0.54, 0.33), Vector3(0, 0.67, 0.42), Vector3(0, 0.74, 0.30)]
			made["tail_wide"] = 0.05
		"wolf", "blight":
			made["thick"] = 0.98
			made["neck"] = [[-0.20, 0.53, 0.105, 0.14], [-0.31, 0.61, 0.102, 0.122], [-0.40, 0.70, 0.076, 0.085]]
			made["tail_wide"] = 0.05
			_grow(made, 1.26)
		"hound":
			made["thick"] = 1.04
			made["ear"] = [Vector3(0.058, 0.775, -0.425), Vector3(0.078, 0.742, -0.432), Vector3(0.082, 0.688, -0.440)]
			_grow(made, 1.08)
	return made


static func _grow(made: Dictionary, by: float) -> void:
	for part: String in ["body", "neck", "head"]:
		made[part] = (made[part] as Array).map(func(ring: Array) -> Array: return ring.map(func(n: float) -> float: return n * by))
	for part: String in ["root", "neck_at", "head_at", "eye", "nose", "ear_wide", "tail_wide", "half"]:
		made[part] = made[part] * by
	for part: String in ["ear", "tail"]:
		made[part] = (made[part] as Array).map(func(at: Vector3) -> Vector3: return at * by)
	for part: String in ["fore", "hind"]:
		for key: String in ["hip", "a", "b", "c", "foot"]:
			made[part][key] = made[part][key] * by
	made["thick"] *= by


## Which half of a plan a leg goes by, and the side it is on.
static func leg(made: Dictionary, which: int) -> Dictionary:
	return made["fore"] if which < 2 else made["hind"]


static func side(which: int) -> float:
	return -1.0 if which % 2 == 0 else 1.0


## The angles of a leg, about x, that put the end of it at a place under the hip. All in the
## (z, y) plane: [upper, lower, cannon], each turned from straight up.
static func reach(plan_leg: Dictionary, hip: Vector2, foot: Vector2, tilt: float, hind: bool) -> Array[float]:
	var a: float = plan_leg["a"]
	var b: float = plan_leg["b"]
	var hock := foot + Vector2(sin(tilt), cos(tilt)) * float(plan_leg["c"])
	var out := hock - hip
	var far := clampf(out.length(), absf(a - b) + 0.01, a + b - 0.002)
	var way := atan2(out.x, out.y)
	var bend := acos(clampf((a * a + far * far - b * b) / (2.0 * a * far), -1.0, 1.0))
	var upper := way + (bend if hind else -bend)
	var knee := hip + Vector2(sin(upper), cos(upper)) * a
	var end := hip + Vector2(sin(way), cos(way)) * far
	var shin := end - knee
	return [upper, atan2(shin.x, shin.y), tilt + PI]


## The bones at rest: where each of them begins, in the model's own space.
static func joints(made: Dictionary) -> Array[Vector3]:
	var spots: Array[Vector3] = []
	spots.resize(BONES)
	spots[Bone.ROOT] = made["root"]
	spots[Bone.NECK] = made["neck_at"]
	spots[Bone.HEAD] = made["head_at"]
	spots[Bone.EAR_L] = made["ear"][0] * Vector3(-1, 1, 1)
	spots[Bone.EAR_R] = made["ear"][0]
	spots[Bone.TAIL] = made["tail"][0]
	for i in 4:
		var limb := leg(made, i)
		var hip: Vector3 = limb["hip"] * Vector3(side(i), 1, 1)
		var turns := reach(limb, Vector2(hip.z, hip.y), Vector2(limb["foot"], 0.0), limb["tilt"], i >= 2)
		var knee := hip + Vector3(0, cos(turns[0]), sin(turns[0])) * float(limb["a"])
		spots[LEGS[i]] = hip
		spots[LEGS[i] + 1] = knee
		spots[LEGS[i] + 2] = knee + Vector3(0, cos(turns[1]), sin(turns[1])) * float(limb["b"])
	return spots


static func parent_of(bone: int) -> int:
	match bone:
		Bone.ROOT:
			return -1
		Bone.HEAD:
			return Bone.NECK
		Bone.EAR_L, Bone.EAR_R:
			return Bone.HEAD
	return bone - 1 if bone > Bone.FL and (bone - Bone.FL) % 3 != 0 else Bone.ROOT


# Drawing

static func mesh(coat: String) -> Mesh:
	if not _meshes.has(coat):
		_meshes[coat] = new()._draw(plan(coat), COATS[coat])
	return _meshes[coat]


func _draw(made: Dictionary, tint: Dictionary) -> Mesh:
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top: Color = tint["top"]
	var under: Color = tint["under"]
	var canine: bool = not made["hoofed"]
	var saddled: bool = made["coat"] == "shepherd"
	var thick: float = made["thick"]
	var fat := thick if made["coat"] in ["lab", "husky"] else 1.0

	var rings: Array[Dictionary] = []
	for ring: Array in made["body"]:
		rings.append(_ring(Vector3(0, ring[1], ring[0]), ring[2] * fat, ring[3] * lerpf(1.0, fat, 0.5), Bone.ROOT, top, under))
	_tube(rings)
	rings.clear()
	var necks: Array = made["neck"]
	for i in necks.size():
		var ring: Array = necks[i]
		var part := float(i) / (necks.size() - 1)
		var made_ring := _ring(Vector3(0, ring[1], ring[0]), ring[2], ring[3], Bone.NECK, top if part < 0.6 or not saddled else tint["face"], under)
		made_ring["other"] = Bone.ROOT if i == 0 else Bone.HEAD
		made_ring["share"] = 0.6 if i == 0 else (0.5 if i == necks.size() - 1 else 0.0)
		rings.append(made_ring)
	_tube(rings)
	rings.clear()
	var heads: Array = made["head"]
	for i in heads.size():
		var ring: Array = heads[i]
		var snout := i >= heads.size() - 3
		rings.append(_ring(Vector3(0, ring[1], ring[0]), ring[2], ring[3], Bone.HEAD, tint["muzzle"] if snout else tint["face"], tint.get("jaw", tint["muzzle"]) if canine else under))
	_tube(rings)

	var big: float = made["big"] if made.has("big") else 1.26 if made["coat"] in ["wolf", "blight"] else (1.08 if made["coat"] == "hound" else (1.25 if made["hoofed"] else 1.0))
	var nose: Vector3 = made["nose"]
	_blob(nose, Vector3(0.017, 0.013, 0.016) * big, Bone.HEAD, DARK)
	for way: float in [-1.0, 1.0]:
		var turned := Vector3(way, 1, 1)
		_blob(made["eye"] * turned, Vector3(0.010, 0.013, 0.013) * big, Bone.HEAD, DARK)
		var ear: Array = made["ear"]
		var bone := Bone.EAR_L if way < 0.0 else Bone.EAR_R
		var wide: float = made["ear_wide"]
		_tube([
			_ring(ear[0] * turned - Vector3(0, 0.012, 0), wide * 0.7, wide * 0.35, bone, tint["ear"], tint["ear"]),
			_ring(ear[1] * turned, wide, wide * 0.32, bone, tint["ear"], tint["ear"]),
			_ring(ear[2] * turned, wide * float(made.get("ear_tip", 0.16)), wide * 0.1, bone, tint["ear"], tint["ear"]),
		])
		if made["antlers"]:
			_antler(turned)
		if made.has("tusks"):
			_tube([_ring(Vector3(0.040, 0.462, -0.835) * turned, 0.011, 0.011, Bone.HEAD, TUSK, TUSK), _ring(Vector3(0.062, 0.500, -0.855) * turned, 0.009, 0.009, Bone.HEAD, TUSK, TUSK),
				_ring(Vector3(0.063, 0.545, -0.842) * turned, 0.003, 0.003, Bone.HEAD, TUSK, TUSK)], 5)
	if made.has("tusks"):
		# The bristles along its back.
		var crest: Array[Dictionary] = []
		for at: Vector2 in [Vector2(0.30, 0.715), Vector2(0.04, 0.757), Vector2(-0.20, 0.812), Vector2(-0.40, 0.790)]:
			crest.append(_ring(Vector3(0, at.y, at.x), 0.022, 0.030, Bone.ROOT, tint["leg"], tint["leg"]))
		_tube(crest, 5)

	var tail: Array = made["tail"]
	var bushy: float = made["tail_wide"]
	_tube([
		_ring(tail[0], bushy * 0.7, bushy * 0.7, Bone.TAIL, tint["tail"], tint["flag"]),
		_ring((tail[0] as Vector3).lerp(tail[1], 0.55), bushy, bushy * 0.9, Bone.TAIL, tint["tail"], tint["flag"]),
		_ring(tail[1], bushy * 1.05, bushy * 0.95, Bone.TAIL, tint["tail"], tint["flag"]),
		_ring(tail[2], bushy * 0.25, bushy * 0.25, Bone.TAIL, tint["flag"] if made["coat"] == "husky" else tint["tail"], tint["flag"]),
	])

	var spots := joints(made)
	for i in 4:
		_leg(made, i, spots, tint, thick)
	_tool.set_material(paint())
	return _tool.commit()


func _leg(made: Dictionary, i: int, spots: Array[Vector3], tint: Dictionary, thick: float) -> void:
	var hoofed: bool = made["hoofed"]
	var bone: int = LEGS[i]
	var hip := spots[bone]
	var knee := spots[bone + 1]
	var hock := spots[bone + 2]
	var limb := leg(made, i)
	var foot := Vector3(hip.x, 0.0, limb["foot"])
	var way := (foot - hock).normalized()
	var skin: Color = tint["leg"]
	# The haunch carries the colour of the back down into the leg.
	var high: Color = tint["top"] if made["coat"] != "husky" else tint["under"]
	if made["coat"] == "shepherd":
		high = skin
	var w: Array = [0.058, 0.115, 0.040, 0.056, 0.024, 0.030, 0.019, 0.021] if i < 2 else [0.066, 0.135, 0.050, 0.080, 0.024, 0.036, 0.020, 0.023]
	if not hoofed:
		w = [0.050, 0.085, 0.037, 0.047, 0.026, 0.029, 0.022, 0.023] if i < 2 else [0.054, 0.105, 0.042, 0.062, 0.024, 0.030, 0.021, 0.023]
	w = w.map(func(n: float) -> float: return n * thick)
	var inside := hip * Vector3(0.75, 1, 1)
	var rings: Array[Dictionary] = [
		_ring(inside * Vector3(0.7, 1, 1) + (hip - knee).normalized() * w[1] * 0.9, w[0] * 0.55, w[1] * 0.6, bone, high, high),
		_ring(inside.lerp(knee, 0.12), w[0], w[1], bone, high, high),
		_ring(hip.lerp(knee, 0.6), (w[0] + w[2]) * 0.5, (w[1] + w[3]) * 0.5, bone, high, high),
		_ring(knee, w[2], w[3], bone, skin, skin),
		_ring(knee.lerp(hock, 0.55), lerpf(w[2], w[4], 0.7), lerpf(w[3], w[5], 0.7), bone + 1, skin, skin),
		_ring(hock, w[4], w[5], bone + 1, skin, skin),
		_ring(hock.lerp(foot, 0.45), w[6], w[7], bone + 2, skin, skin),
	]
	rings[3]["other"] = bone + 1
	rings[3]["share"] = 0.5
	rings[5]["other"] = bone + 2
	rings[5]["share"] = 0.5
	if hoofed:
		rings.append(_ring(foot - way * 0.075, 0.023, 0.026, bone + 2, skin, skin))
		_tube(rings)
		_tube([_ring(foot - way * 0.075, 0.021, 0.025, bone + 2, HOOF, HOOF), _ring(foot + Vector3(0, 0.004, -0.012), 0.028, 0.04, bone + 2, HOOF, HOOF)])
	else:
		rings.append(_ring(foot - way * 0.045 * thick, w[6], w[7] * 1.05, bone + 2, skin, skin))
		_tube(rings)
		_blob(foot + Vector3(0, 0.022 * thick, -0.018 * thick), Vector3(0.030, 0.023, 0.046) * thick, bone + 2, skin)


func _antler(turned: Vector3) -> void:
	var beam: Array[Vector3] = [Vector3(0.032, 1.42, -0.715), Vector3(0.10, 1.53, -0.66), Vector3(0.19, 1.63, -0.69), Vector3(0.21, 1.72, -0.80)]
	var wide: Array[float] = [0.014, 0.012, 0.009, 0.004]
	var rings: Array[Dictionary] = []
	for i in beam.size():
		rings.append(_ring(beam[i] * turned, wide[i], wide[i], Bone.HEAD, ANTLER, ANTLER))
	_tube(rings, 6)
	for tine: Array in [[Vector3(0.075, 1.49, -0.68), Vector3(0.085, 1.58, -0.77)], [Vector3(0.155, 1.595, -0.675), Vector3(0.16, 1.73, -0.68)]]:
		_tube([_ring(tine[0] * turned, 0.009, 0.009, Bone.HEAD, ANTLER, ANTLER), _ring(tine[1] * turned, 0.003, 0.003, Bone.HEAD, ANTLER, ANTLER)], 5)


static func _ring(at: Vector3, wide: float, high: float, bone: int, top: Color, under: Color) -> Dictionary:
	return {"at": at, "wide": wide, "high": high, "bone": bone, "other": bone, "share": 0.0, "top": top, "under": under}


func _blob(at: Vector3, size: Vector3, bone: int, tint: Color) -> void:
	var rings: Array[Dictionary] = []
	for i in 5:
		var turn := PI * (0.06 + 0.88 * i / 4.0)
		rings.append(_ring(at + Vector3(0, 0, cos(turn) * size.z), sin(turn) * size.x, sin(turn) * size.y, bone, tint, tint))
	_tube(rings, 7)


## A skin over a row of rings, closed at both ends. Each ring stands across the line it is on.
func _tube(rings: Array[Dictionary], sides := SIDES) -> void:
	var rows: Array[Array] = []
	var before_up := Vector3.ZERO
	for i in rings.size():
		var ring := rings[i]
		var before: Vector3 = rings[maxi(i - 1, 0)]["at"]
		var after: Vector3 = rings[mini(i + 1, rings.size() - 1)]["at"]
		var along := (after - before).normalized()
		var right := (Vector3.RIGHT - along * along.x).normalized()
		var up := right.cross(along)
		# Every ring starts on the same side as the last, or the skin would be wrung.
		if before_up.dot(up) < 0.0 or before_up == Vector3.ZERO and (up.y < -0.001 or absf(up.y) <= 0.001 and up.z > 0.0):
			up = -up
		before_up = up
		var row: Array[Dictionary] = []
		for k in sides:
			var turn := TAU * (k + 0.5) / sides
			var across := right * cos(turn) * float(ring["wide"]) + up * sin(turn) * float(ring["high"])
			var normal := (right * cos(turn) * float(ring["high"]) + up * sin(turn) * float(ring["wide"])).normalized()
			row.append({"at": (ring["at"] as Vector3) + across, "normal": normal, "tint": ring["under"] if sin(turn) < -0.45 else ring["top"], "ring": ring})
		rows.append(row)
	for i in rings.size() - 1:
		for k in sides:
			var next := (k + 1) % sides
			_face(rows[i][k], rows[i + 1][k], rows[i + 1][next])
			_face(rows[i][k], rows[i + 1][next], rows[i][next])
	for end: int in [0, rings.size() - 1]:
		var out: Vector3 = (rings[end]["at"] - rings[1 if end == 0 else end - 1]["at"]).normalized()
		var cap: Array = rows[end].map(func(point: Dictionary) -> Dictionary: return point.merged({"normal": out}, true))
		for k in range(1, sides - 1):
			_face(cap[0], cap[k], cap[k + 1])


## Whichever way round the corners come, the face looks the way its normals do.
func _face(a: Dictionary, b: Dictionary, c: Dictionary) -> void:
	var looks: Vector3 = a["normal"] + b["normal"] + c["normal"]
	var turns := (b["at"] - a["at"] as Vector3).cross(c["at"] - a["at"])
	for point: Dictionary in ([a, c, b] if turns.dot(looks) > 0.0 else [a, b, c]):
		var ring: Dictionary = point["ring"]
		_tool.set_color(point["tint"])
		_tool.set_normal(point["normal"])
		_tool.set_bones(PackedInt32Array([ring["bone"], ring["other"], 0, 0]))
		_tool.set_weights(PackedFloat32Array([1.0 - ring["share"], ring["share"], 0.0, 0.0]))
		_tool.add_vertex(point["at"])


# Birds. A crow is some 45 cm long and 90 cm across the wings.

const CROW := Color("23262F")
const CROW_LIGHT := Color("38404F")
const WING_SPAN := 0.21  # Each of the two parts of a wing.


static func crow(part: StringName) -> Mesh:
	var key := "crow_%s" % part
	if not _meshes.has(key):
		_meshes[key] = new()._draw_crow(part)
	return _meshes[key]


func _draw_crow(part: StringName) -> Mesh:
	var kit := Kit.new()
	kit.ground_shade = false
	match part:
		&"perched", &"body":
			# Upright on a perch, level in the air.
			var lean := Basis(Vector3.RIGHT, 0.62) if part == &"perched" else Basis.IDENTITY
			var lift := Vector3(0, 0.145, 0) if part == &"perched" else Vector3.ZERO
			var at := func(x: float, y: float, z: float) -> Vector3: return lean * Vector3(x, y, z) + lift
			kit.tube(at.call(0, -0.004, 0.11), at.call(0, -0.012, 0.25), 0.026, CROW, 6, 0.036)
			var head: Vector3 = at.call(0, 0.03, -0.145)
			if part == &"perched":
				head += Vector3(0, 0.020, -0.010)
			# One skin from the root of the tail to the bill.
			_loft(kit, [at.call(0, 0.0, 0.14), at.call(0, 0.0, 0.07), at.call(0, 0.0, 0.0), at.call(0, 0.008, -0.06), at.call(0, 0.018, -0.100), head + Vector3(0, 0.002, 0.0), head + Vector3(0, 0.0, -0.022), head + Vector3(0, -0.004, -0.040)] as Array[Vector3],
				[0.024, 0.046, 0.060, 0.058, 0.044, 0.036, 0.031, 0.014] as Array[float], CROW)
			kit.tube(head + Vector3(0, -0.004, -0.034), head + Vector3(0, -0.012, -0.092), 0.013, DARK, 6, 0.003)
			for way: float in [-1.0, 1.0]:
				kit.box(head + Vector3(0.030 * way, 0.009, -0.016), Vector3(0.006, 0.007, 0.007), Color("A7B0BF"))
				if part == &"perched":
					# Wings laid along the back, and two thin legs to the perch.
					kit.tube(at.call(0.047 * way, 0.012, -0.06), at.call(0.03 * way, 0.012, 0.20), 0.034, CROW_LIGHT, 6, 0.008)
					kit.tube(Vector3(0.024 * way, 0.10, 0.02), Vector3(0.024 * way, 0.0, 0.0), 0.006, DARK, 5)
					kit.box(Vector3(0.024 * way, 0.004, -0.014), Vector3(0.012, 0.008, 0.05), DARK)
		&"inner":
			_wing(kit, 0.0, WING_SPAN, 0.085, 0.10, CROW_LIGHT)
		&"outer":
			_wing(kit, 0.0, WING_SPAN * 1.15, 0.10, 0.035, CROW)
	var root := Node3D.new()
	kit.commit(root, paint())
	var made := (root.get_child(0) as MeshInstance3D).mesh
	made.surface_set_material(0, paint())
	root.free()
	return made


# A round body through these points, this thick at each.
func _loft(kit: Kit, spine: Array[Vector3], thick: Array[float], tint: Color) -> void:
	const SIDES := 10
	var rings: Array[PackedVector3Array] = []
	for i in spine.size():
		var along := (spine[mini(i + 1, spine.size() - 1)] - spine[maxi(i - 1, 0)]).normalized()
		var up := Vector3.RIGHT.cross(along).normalized()
		var ring := PackedVector3Array()
		for k in SIDES:
			var turn := TAU * k / SIDES
			ring.append(spine[i] + (Vector3.RIGHT * cos(turn) + up * sin(turn)) * thick[i])
		rings.append(ring)
	for i in rings.size() - 1:
		for k in SIDES:
			var next := (k + 1) % SIDES
			var out := (rings[i][k] + rings[i][next] + rings[i + 1][k] + rings[i + 1][next] - (spine[i] + spine[i + 1]) * 2.0).normalized()
			kit.quad(rings[i][k], rings[i][next], rings[i + 1][next], rings[i + 1][k], out, tint)


# One part of a wing, from the shoulder out along +x, thin and tapering.
func _wing(kit: Kit, from: float, to: float, deep: float, end_deep: float, tint: Color) -> void:
	for side_up: float in [-1.0, 1.0]:
		var a := Vector3(from, 0.006 * side_up, -0.05)
		var b := Vector3(to, 0.003 * side_up, -0.035)
		var c := Vector3(to, 0.003 * side_up, end_deep)
		var d := Vector3(from, 0.006 * side_up, deep)
		kit.quad(a, b, c, d, Vector3.UP * side_up, tint)
