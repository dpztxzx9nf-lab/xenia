extends RefCounted
## The bodies of the dogs, one for each breed and coat. A breed is a few measures, as a judge at a
## show would take them: how tall, how long, how deep in the chest, how the ears and the tail hang.
## From those come the joints, for dog_rig.gd to move, and one skinned mesh with its markings in
## the vertices, made once and shared.
##
## Shares are of the height at the withers. A dog faces -z with its feet on y = 0. The first
## bones are those of every other animal here, in the same order.

const Ring := preload("res://scripts/wildlife/dog_skin.gd")

enum Bone { ROOT, NECK, HEAD, EAR_L, EAR_R, TAIL, FL, FL2, FL3, FR, FR2, FR3, BL, BL2, BL3, BR, BR2, BR3, CHEST, JAW, TONGUE, TAIL2 }
const BONES := 22
const LEGS: Array[int] = [Bone.FL, Bone.FR, Bone.BL, Bone.BR]

## `tall` is in metres. `angle` is how far behind the hip a hind foot stands.
const PLAIN := {
	"tall": 0.58, "long": 1.10, "deep": 0.47, "wide": 0.155, "tuck": 0.74, "loin": 0.78, "croup": 0.96, "angle": 0.11,
	"neck": 0.285, "neck_up": 0.90, "neck_wide": 0.115, "throat": 0.088, "skull": 0.112, "skull_long": 0.20, "muzzle": 0.17, "muzzle_wide": 0.058, "muzzle_deep": 0.066, "stop": 0.040, "lips": 0.0,
	"ear": &"drop", "ear_long": 0.17, "ear_wide": 0.060, "tail": &"sabre", "tail_long": 0.55, "tail_thick": 0.036, "bone": 1.0, "shag": 0.0, "ruff": 0.0, "reach": 5.5,
}
const SHAPES := {
	"shepherd": {"tall": 0.62, "long": 1.16, "deep": 0.46, "wide": 0.145, "tuck": 0.76, "croup": 0.92, "angle": 0.17, "neck_wide": 0.125, "skull": 0.104, "skull_long": 0.19, "muzzle": 0.19, "muzzle_wide": 0.050, "stop": 0.026,
		"ear": &"prick", "ear_long": 0.185, "ear_wide": 0.062, "tail_long": 0.62, "tail_thick": 0.055, "shag": 0.05, "ruff": 0.16},
	"lab": {"tall": 0.57, "long": 1.10, "deep": 0.50, "wide": 0.178, "tuck": 0.84, "loin": 0.88, "neck_wide": 0.130, "throat": 0.100, "skull": 0.124, "muzzle_wide": 0.070, "muzzle_deep": 0.076, "stop": 0.044, "lips": 0.012,
		"ear_long": 0.17, "ear_wide": 0.064, "tail": &"otter", "tail_long": 0.56, "tail_thick": 0.058, "bone": 1.10},
	"husky": {"tall": 0.57, "long": 1.10, "deep": 0.47, "wide": 0.165, "tuck": 0.80, "neck_wide": 0.135, "throat": 0.105, "skull": 0.118, "skull_long": 0.19, "muzzle": 0.165, "muzzle_wide": 0.054, "stop": 0.036,
		"ear": &"prick", "ear_long": 0.145, "ear_wide": 0.062, "tail": &"curl", "tail_long": 0.58, "tail_thick": 0.080, "shag": 0.06, "ruff": 0.20},
	"collie": {"tall": 0.51, "long": 1.14, "deep": 0.46, "wide": 0.145, "tuck": 0.76, "angle": 0.13, "neck_wide": 0.128, "skull": 0.108, "skull_long": 0.19, "muzzle": 0.175, "muzzle_wide": 0.050, "stop": 0.032,
		"ear": &"semi", "ear_long": 0.165, "ear_wide": 0.064, "tail_long": 0.66, "tail_thick": 0.088, "bone": 0.90, "shag": 0.09, "ruff": 0.24},
	"rottweiler": {"tall": 0.64, "long": 1.10, "deep": 0.52, "wide": 0.205, "tuck": 0.86, "loin": 0.90, "neck": 0.26, "neck_wide": 0.165, "throat": 0.128, "skull": 0.150, "skull_long": 0.21, "muzzle": 0.145, "muzzle_wide": 0.080, "muzzle_deep": 0.084, "stop": 0.056, "lips": 0.020,
		"ear": &"button", "ear_long": 0.115, "ear_wide": 0.068, "tail_long": 0.52, "tail_thick": 0.040, "bone": 1.26, "reach": 5.0},
	"bloodhound": {"tall": 0.66, "long": 1.12, "deep": 0.50, "wide": 0.170, "tuck": 0.84, "loin": 0.86, "neck": 0.29, "neck_up": 0.72, "neck_wide": 0.130, "throat": 0.112, "skull": 0.106, "skull_long": 0.22, "muzzle": 0.20, "muzzle_wide": 0.064, "muzzle_deep": 0.092, "stop": 0.026, "lips": 0.040,
		"ear": &"long", "ear_long": 0.34, "ear_wide": 0.074, "tail": &"flag", "tail_long": 0.62, "tail_thick": 0.036, "bone": 1.16, "reach": 5.0},
	"pointer": {"tall": 0.62, "long": 1.04, "deep": 0.49, "wide": 0.140, "tuck": 0.66, "loin": 0.76, "neck": 0.33, "neck_wide": 0.105, "throat": 0.078, "skull": 0.100, "muzzle": 0.185, "muzzle_wide": 0.054, "muzzle_deep": 0.070, "stop": 0.036, "lips": 0.010,
		"ear_long": 0.20, "ear_wide": 0.066, "tail": &"docked", "tail_long": 0.24, "tail_thick": 0.030, "reach": 6.0},
	"greyhound": {"tall": 0.71, "long": 1.06, "deep": 0.52, "wide": 0.118, "tuck": 0.46, "loin": 0.80, "croup": 0.95, "angle": 0.17, "neck": 0.40, "neck_up": 1.02, "neck_wide": 0.082, "throat": 0.056, "skull": 0.074, "skull_long": 0.18, "muzzle": 0.19, "muzzle_wide": 0.038, "muzzle_deep": 0.048, "stop": 0.012,
		"ear": &"rose", "ear_long": 0.10, "ear_wide": 0.034, "tail": &"whip", "tail_long": 0.66, "tail_thick": 0.020, "bone": 0.84, "reach": 7.0},
	"terrier": {"tall": 0.32, "long": 1.12, "deep": 0.50, "wide": 0.165, "tuck": 0.82, "loin": 0.86, "neck": 0.29, "neck_wide": 0.130, "throat": 0.105, "skull": 0.148, "skull_long": 0.24, "muzzle": 0.20, "muzzle_wide": 0.074, "muzzle_deep": 0.084, "stop": 0.046,
		"ear": &"button", "ear_long": 0.15, "ear_wide": 0.084, "tail": &"up", "tail_long": 0.38, "tail_thick": 0.040, "bone": 1.12, "shag": 0.03, "reach": 6.2},
	"mutt": {"tall": 0.53, "long": 1.12, "deep": 0.47, "wide": 0.155, "tuck": 0.76, "neck_wide": 0.118, "skull": 0.116, "muzzle": 0.175, "muzzle_wide": 0.056, "stop": 0.036,
		"ear": &"semi", "ear_long": 0.17, "ear_wide": 0.066, "tail": &"flag", "tail_long": 0.60, "tail_thick": 0.046, "shag": 0.05, "ruff": 0.06},
}

const HEAD := 1.12  # Heads are drawn this much over the measures below, thick with fur as they are.

const PINK := Color("C9807E")
const TONGUE := Color("D4767C")
const GUMS := Color("4A2B2E")
const BLACK := Color("1D1A1C")
const PAD := Color("2B2525")
const BROWN_EYE := Color("5A341C")
const AMBER_EYE := Color("9A6426")
const BLUE_EYE := Color("8FBEDC")

## `how` names the markings that _tint draws. `a` is the main colour, `b` the second and `c` the
## third. The first of a breed is what an older save has.
const COATS := {
	"shepherd": {
		"tan": {"how": &"saddle", "a": Color("C59259"), "b": Color("2C2624"), "c": Color("DDB57F"), "title": "black and tan"},
		"sable": {"how": &"saddle", "a": Color("8E7453"), "b": Color("3D352E"), "c": Color("B79C74"), "title": "sable"},
		"black": {"how": &"solid", "a": Color("28262A"), "b": Color("1E1C20"), "c": Color("33302F"), "title": "black"},
	},
	"lab": {
		"yellow": {"how": &"solid", "a": Color("DDB576"), "b": Color("C4985D"), "c": Color("EFD5A0"), "title": "yellow"},
		"black": {"how": &"solid", "a": Color("26252A"), "b": Color("1C1B20"), "c": Color("302E32"), "title": "black"},
		"chocolate": {"how": &"solid", "a": Color("5A3C2D"), "b": Color("472E23"), "c": Color("6C4A39"), "nose": Color("4A3128"), "eye": AMBER_EYE, "title": "chocolate"},
	},
	"husky": {
		"grey": {"how": &"mask", "a": Color("5B6370"), "b": Color("343A45"), "c": Color("F1EEE6"), "eye": BLUE_EYE, "title": "grey and white"},
		"black": {"how": &"mask", "a": Color("2E2F36"), "b": Color("202126"), "c": Color("F1EEE6"), "eye": BLUE_EYE, "title": "black and white"},
		"red": {"how": &"mask", "a": Color("A5704E"), "b": Color("7F5238"), "c": Color("F4EBDD"), "nose": Color("6B4439"), "eye": AMBER_EYE, "title": "red and white"},
	},
	"collie": {
		"black": {"how": &"irish", "a": Color("26252A"), "b": Color("1C1B1F"), "c": Color("F2EFE8"), "title": "black and white"},
		"red": {"how": &"irish", "a": Color("8A573B"), "b": Color("6E432E"), "c": Color("F4ECE0"), "nose": Color("5E3C32"), "eye": AMBER_EYE, "title": "red and white"},
		"merle": {"how": &"merle", "a": Color("7F8894"), "b": Color("30333B"), "c": Color("F0EEE8"), "eye": BLUE_EYE, "title": "blue merle"},
	},
	"rottweiler": {"black": {"how": &"points", "a": Color("252227"), "b": Color("9A633E"), "c": Color("1B191D"), "title": "black and mahogany"}},
	"bloodhound": {
		"red": {"how": &"solid", "a": Color("8F624A"), "b": Color("74503D"), "c": Color("A87E60"), "nose": Color("4B302A"), "eye": AMBER_EYE, "title": "red"},
		"black": {"how": &"blanket", "a": Color("A97147"), "b": Color("2A2526"), "c": Color("BC8659"), "title": "black and tan"},
	},
	"pointer": {
		"liver": {"how": &"roan", "a": Color("4E332A"), "b": Color("8D7B70"), "c": Color("CFC5BA"), "nose": Color("4A3029"), "eye": AMBER_EYE, "title": "liver roan"},
		"black": {"how": &"roan", "a": Color("27252A"), "b": Color("77777C"), "c": Color("D3D1CE"), "title": "black roan"},
	},
	"greyhound": {
		"brindle": {"how": &"brindle", "a": Color("9C7551"), "b": Color("4A3629"), "c": Color("EDE5D8"), "title": "brindle"},
		"fawn": {"how": &"solid", "a": Color("C49C70"), "b": Color("A68059"), "c": Color("E6D3B8"), "title": "fawn"},
		"blue": {"how": &"solid", "a": Color("5E656F"), "b": Color("4A5059"), "c": Color("7C838C"), "title": "blue grey"},
	},
	"terrier": {
		"tan": {"how": &"patched", "a": Color("F1ECE2"), "b": Color("A87047"), "c": Color("F7F3EB"), "title": "white and tan"},
		"black": {"how": &"patched", "a": Color("F1ECE2"), "b": Color("29262A"), "c": Color("F7F3EB"), "title": "white and black"},
	},
	"mutt": {
		"brown": {"how": &"socks", "a": Color("7B5A3E"), "b": Color("4C3728"), "c": Color("E8DCC8"), "title": "brown, white socks"},
		"brindle": {"how": &"brindle", "a": Color("856447"), "b": Color("3A2B22"), "c": Color("E4D8C4"), "title": "dark brindle"},
		"sandy": {"how": &"socks", "a": Color("BE9869"), "b": Color("6E533C"), "c": Color("EDE1CC"), "title": "sandy, white socks"},
	},
}

static var _plans: Dictionary[String, Dictionary] = {}
static var _meshes: Dictionary[String, Mesh] = {}

var _skin := Ring.new()
var _plan := {}
var _coat := {}
var _how := &""


static func is_dog(kind: String) -> bool:
	return SHAPES.has(kind)


## The coat of that name, or the breed's first.
static func coat_of(breed: String, fur: String) -> String:
	return fur if (COATS[breed] as Dictionary).has(fur) else (COATS[breed] as Dictionary).keys()[0]


static func clear() -> void:
	_plans.clear()
	_meshes.clear()


## Where the joints are, in metres, in the words of wildlife_mesh_builder.gd where it has them.
static func plan(breed: String) -> Dictionary:
	if _plans.has(breed):
		return _plans[breed]
	var s := PLAIN.merged(SHAPES[breed], true)
	for key: String in ["skull", "skull_long", "muzzle", "muzzle_wide", "muzzle_deep", "ear_long", "ear_wide"]:
		s[key] = float(s[key]) * HEAD
	var h: float = s["tall"]
	var long: float = float(s["long"]) * h
	var out := s.duplicate()
	out["breed"] = breed
	out["length"] = long
	out["root"] = Vector3(0, 0.76 * h, 0.20 * long)
	out["chest_at"] = Vector3(0, 0.78 * h, 0.04 * long)
	out["neck_at"] = Vector3(0, 0.83 * h, -0.335 * long)
	var up: float = s["neck_up"]
	out["head_at"] = (out["neck_at"] as Vector3) + Vector3(0, sin(up), -cos(up)) * float(s["neck"]) * h
	var head: Vector3 = out["head_at"]
	var skull_long: float = float(s["skull_long"]) * h
	out["jaw_at"] = head + Vector3(0, -0.055 * h, -skull_long * 0.55)
	out["nose"] = head + Vector3(0, 0.012 * h - float(s["stop"]) * h * 0.6, -skull_long - float(s["muzzle"]) * h)
	out["eye"] = head + Vector3(float(s["skull"]) * h * 0.64, 0.020 * h, -skull_long * 0.90)
	out["fore"] = {"hip": Vector3(float(s["wide"]) * h * 0.66, 0.70 * h, -0.30 * long), "a": 0.245 * h, "b": 0.325 * h, "c": 0.165 * h, "foot": -0.30 * long + 0.01 * h, "tilt": -0.08}
	var angle: float = float(s["angle"]) * h
	out["hind"] = {"hip": Vector3(float(s["wide"]) * h * 0.60, 0.74 * h * float(s["croup"]), 0.345 * long), "a": 0.29 * h, "b": 0.31 * h, "c": 0.255 * h, "foot": 0.345 * long + angle, "tilt": 0.10}
	out["ear_at"] = head + Vector3(float(s["skull"]) * h * 0.66, 0.066 * h, -skull_long * 0.30)
	out["tail_at"] = Vector3(0, float(s["croup"]) * h * 0.92, 0.485 * long)
	out["tail_path"] = _tail_path(s, h)
	out["thick"] = 1.0
	out["half"] = float(s["wide"]) * h
	out["stride"] = 1.0
	_plans[breed] = out
	return out


## From the root of the tail on, as it hangs when nothing is the matter.
static func _tail_path(s: Dictionary, h: float) -> Array[Vector3]:
	var way: Array[Vector2] = []  # Out behind, and up.
	match s["tail"]:
		&"curl":
			way = [Vector2(0.10, 0.16), Vector2(0.10, 0.40), Vector2(-0.10, 0.52), Vector2(-0.34, 0.44), Vector2(-0.44, 0.28)]
		&"otter":
			way = [Vector2(0.18, -0.02), Vector2(0.42, -0.08), Vector2(0.68, -0.12), Vector2(0.90, -0.10), Vector2(1.0, -0.06)]
		&"whip":
			way = [Vector2(0.10, -0.12), Vector2(0.20, -0.38), Vector2(0.27, -0.66), Vector2(0.38, -0.88), Vector2(0.54, -0.98)]
		&"docked":
			way = [Vector2(0.22, 0.08), Vector2(0.46, 0.16), Vector2(0.68, 0.22), Vector2(0.86, 0.26), Vector2(1.0, 0.28)]
		&"up":
			way = [Vector2(0.10, 0.20), Vector2(0.18, 0.44), Vector2(0.22, 0.66), Vector2(0.22, 0.84), Vector2(0.18, 1.0)]
		&"flag":
			way = [Vector2(0.18, 0.06), Vector2(0.40, 0.18), Vector2(0.60, 0.38), Vector2(0.72, 0.60), Vector2(0.76, 0.80)]
		_:
			way = [Vector2(0.14, -0.10), Vector2(0.28, -0.34), Vector2(0.38, -0.58), Vector2(0.52, -0.78), Vector2(0.70, -0.88)]
	var path: Array[Vector3] = [Vector3.ZERO]
	for at in way:
		path.append(Vector3(0, at.y, at.x) * float(s["tail_long"]) * h)
	return path


static func joints(made: Dictionary) -> Array[Vector3]:
	var spots: Array[Vector3] = []
	spots.resize(BONES)
	spots[Bone.ROOT] = made["root"]
	spots[Bone.CHEST] = made["chest_at"]
	spots[Bone.NECK] = made["neck_at"]
	spots[Bone.HEAD] = made["head_at"]
	spots[Bone.JAW] = made["jaw_at"]
	spots[Bone.TONGUE] = made["jaw_at"]
	spots[Bone.EAR_R] = made["ear_at"]
	spots[Bone.EAR_L] = (made["ear_at"] as Vector3) * Vector3(-1, 1, 1)
	spots[Bone.TAIL] = made["tail_at"]
	spots[Bone.TAIL2] = (made["tail_at"] as Vector3) + made["tail_path"][2]
	for i in 4:
		var limb: Dictionary = made["fore"] if i < 2 else made["hind"]
		var hip: Vector3 = limb["hip"] * Vector3(-1.0 if i % 2 == 0 else 1.0, 1, 1)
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
		Bone.EAR_L, Bone.EAR_R, Bone.JAW:
			return Bone.HEAD
		Bone.TONGUE:
			return Bone.JAW
		Bone.TAIL2:
			return Bone.TAIL
		Bone.NECK, Bone.FL, Bone.FR:
			return Bone.CHEST
		Bone.CHEST, Bone.TAIL, Bone.BL, Bone.BR:
			return Bone.ROOT
	return bone - 1


## As in wildlife_mesh_builder.gd: the turns of a leg about x that put its end at a place.
static func reach(limb: Dictionary, hip: Vector2, foot: Vector2, tilt: float, hind: bool) -> Array[float]:
	var a: float = limb["a"]
	var b: float = limb["b"]
	var hock := foot + Vector2(sin(tilt), cos(tilt)) * float(limb["c"])
	var out := hock - hip
	var far := clampf(out.length(), absf(a - b) + 0.004, (a + b) * 0.997)
	var way := atan2(out.x, out.y)
	var bend := acos(clampf((a * a + far * far - b * b) / (2.0 * a * far), -1.0, 1.0))
	var upper := way + (bend if hind else -bend)
	var knee := hip + Vector2(sin(upper), cos(upper)) * a
	var end := hip + Vector2(sin(way), cos(way)) * far
	var shin := end - knee
	return [upper, atan2(shin.x, shin.y), tilt + PI]


# Drawing

static func mesh(breed: String, fur: String) -> ArrayMesh:
	var key := "%s:%s" % [breed, coat_of(breed, fur)]
	if not _meshes.has(key):
		_meshes[key] = new()._draw(breed, COATS[breed][coat_of(breed, fur)])
	return _meshes[key]


func _draw(breed: String, coat: Dictionary) -> ArrayMesh:
	_plan = plan(breed)
	_coat = coat
	_how = coat["how"]
	_skin.shag = _plan["shag"]
	_torso()
	_neck()
	_head()
	for side: float in [-1.0, 1.0]:
		_ear(side)
		_eye(side)
	_tail()
	var spots := joints(_plan)
	for i in 4:
		_leg(i, spots)
	return _skin.commit()


func _torso() -> void:
	var h: float = _plan["tall"]
	var long: float = _plan["length"]
	var deep: float = float(_plan["deep"]) * h
	var wide: float = float(_plan["wide"]) * h
	var loin: float = _plan["loin"]
	var tuck: float = _plan["tuck"]
	var croup: float = _plan["croup"]
	var ruff: float = _plan["ruff"]
	# [along, top, bottom, half width, how low the widest place is]
	var rows := [
		[0.500, 0.90 * croup, 0.80 * croup, 0.30, 0.0],
		[0.470, 0.94 * croup, 0.68 * croup, 0.62, 0.0],
		[0.400, 0.975 * croup, 0.60 * croup, 0.86, 0.0],
		[0.300, lerpf(1.0, croup, 0.7), 0.97 - deep / h * lerpf(tuck, 1.0, 0.10), 0.92, 0.0],
		[0.160, lerpf(0.98, croup, 0.25), 0.985 - deep / h * tuck, loin, 0.05],
		[0.040, 0.975, 0.99 - deep / h * lerpf(tuck, 1.0, 0.45), lerpf(loin, 1.0, 0.55), 0.12],
		[-0.090, 0.980, 0.99 - deep / h * lerpf(tuck, 1.0, 0.88), 0.98, 0.18],
		[-0.210, 0.995, 1.0 - deep / h, 1.0, 0.18],
		[-0.310, 0.99, 1.005 - deep / h * 0.98, 0.98, 0.10],
		[-0.395, 0.955, 1.04 - deep / h * 0.92, 0.88, 0.0],
		[-0.455, 0.885, 0.62, 0.66, 0.0],
		[-0.490, 0.80, 0.69, 0.32, 0.0],
	]
	var rings: Array[Dictionary] = []
	for row: Array in rows:
		var top: float = row[1] * h
		var low: float = row[2] * h
		var front := smoothstep(0.14, -0.10, row[0])
		var fluff := 1.0 + ruff * 0.5 * smoothstep(-0.16, -0.42, row[0])
		rings.append({"at": Vector3(0, (top + low) * 0.5, row[0] * long), "wide": wide * row[3] * fluff, "high": (top - low) * 0.5 * lerpf(1.0, fluff, 0.4), "egg": row[4], "up": Vector3.UP,
			"bone": Bone.ROOT, "other": Bone.CHEST, "share": front, "shag": 0.55 + ruff * 1.5})
	_skin.loft(rings, 16, 2, _tint.bind(&"body"))


func _neck() -> void:
	var h: float = _plan["tall"]
	var from: Vector3 = _plan["neck_at"]
	var to: Vector3 = _plan["head_at"]
	var way := (to - from).normalized()
	var over := Vector3.RIGHT.cross(way)
	if over.y < 0.0:
		over = -over
	var broad: float = float(_plan["neck_wide"]) * h
	var thin: float = float(_plan["throat"]) * h
	var ruff: float = 1.0 + _plan["ruff"]
	var rings: Array[Dictionary] = []
	for row: Array in [[-0.42, 1.02, 1.55, 0.0], [-0.10, 1.08, 1.42, 0.0], [0.25, 0.98, 1.16, 0.0], [0.60, 0.62, 0.90, 0.3], [0.92, 0.25, 0.80, 0.8], [1.12, 0.0, 0.62, 1.0]]:
		var part: float = row[0]
		var size := lerpf(thin, broad, row[1])
		var fluff := lerpf(1.0, ruff, sin(PI * clampf(part * 0.7 + 0.3, 0.0, 1.0)))
		var low: bool = part < 0.1
		rings.append({"at": from.lerp(to, part) - over * (0.018 * h if part < 0.3 else 0.0) + (Vector3(0, -0.02 * h, 0.0) if part > 1.0 else Vector3.ZERO), "wide": size * fluff, "high": lerpf(thin, broad, row[1]) * row[2] * lerpf(1.0, fluff, 0.7), "egg": 0.0, "up": over,
			"bone": Bone.NECK, "other": Bone.CHEST if low else Bone.HEAD, "share": (0.85 if part < -0.3 else 0.45) if low else row[3], "shag": 1.0 + float(_plan["ruff"]) * 2.0})
	_skin.loft(rings, 14, 2, _tint.bind(&"neck"))


func _head() -> void:
	var h: float = _plan["tall"]
	var head: Vector3 = _plan["head_at"]
	var broad: float = float(_plan["skull"]) * h
	var back: float = float(_plan["skull_long"]) * h
	var snout: float = float(_plan["muzzle"]) * h
	var narrow: float = float(_plan["muzzle_wide"]) * h
	var deep: float = float(_plan["muzzle_deep"]) * h
	var stop: float = float(_plan["stop"]) * h
	var lips: float = float(_plan["lips"]) * h
	var crown := broad * 0.62 + 0.012 * h
	var bridge := crown - stop - 0.018 * h
	var rings: Array[Dictionary] = []
	# [along, top, bottom, half width]
	for row: Array in [
		[0.035 * h, crown * 0.30, -0.060 * h, broad * 0.42],
		[-0.005 * h, crown * 0.78, -0.088 * h, broad * 0.76],
		[-back * 0.34, crown * 1.0, -0.098 * h, broad * 0.99],
		[-back * 0.62, crown * 1.02, -0.094 * h, broad * 1.0],
		[-back * 0.84, crown * 0.93, -0.080 * h, broad * 0.86],
		[-back * 1.0, lerpf(crown, bridge, 0.72), bridge - deep * 1.55 - lips * 0.6, lerpf(broad, narrow, 0.66)],
		[-back - snout * 0.24, bridge, bridge - deep * 1.50 - lips, narrow * 1.06],
		[-back - snout * 0.56, bridge - 0.006 * h, bridge - deep * 1.45 - lips, narrow * 1.0],
		[-back - snout * 0.84, bridge - 0.010 * h, bridge - deep * 1.38 - lips * 0.8, narrow * 0.92],
		[-back - snout * 0.99, bridge - 0.018 * h, bridge - deep * 1.18, narrow * 0.66],
	]:
		rings.append({"at": head + Vector3(0, (row[1] + row[2]) * 0.5, row[0]), "wide": row[3], "high": (row[1] - row[2]) * 0.5, "egg": 0.0, "up": Vector3.UP, "square": 0.35 if row[0] < -back else 0.12, "bone": Bone.HEAD, "shag": 0.4 if row[0] > -back * 0.4 else 0.0})
	_skin.loft(rings, 14, 1, _tint.bind(&"head"))
	# The lower jaw, tucked inside the lips, and the tongue in it.
	var jaw: Array[Dictionary] = []
	var under := bridge - deep * 1.42
	for row: Array in [[-back * 0.50, -0.080 * h, broad * 0.55, 0.030 * h], [-back * 0.85, under - 0.004 * h, narrow * 0.98, 0.026 * h], [-back - snout * 0.35, under - 0.010 * h, narrow * 0.80, 0.020 * h], [-back - snout * 0.74, under - 0.004 * h, narrow * 0.70, 0.016 * h], [-back - snout * 0.92, under + 0.004 * h, narrow * 0.44, 0.010 * h]]:
		jaw.append({"at": head + Vector3(0, row[1], row[0]), "wide": row[2], "high": row[3], "egg": 0.0, "up": Vector3.UP, "bone": Bone.JAW})
	_skin.loft(jaw, 8, 1, _tint.bind(&"jaw"))
	var tongue: Array[Dictionary] = []
	for row: Array in [[-back * 0.9, 0.0, 0.5], [-back - snout * 0.4, 0.004 * h, 0.62], [-back - snout * 0.74, 0.004 * h, 0.55], [-back - snout * 0.86, 0.0, 0.30]]:
		tongue.append({"at": head + Vector3(0, under + 0.016 * h + row[1], row[0]), "wide": narrow * row[2], "high": 0.006 * h, "egg": 0.0, "up": Vector3.UP, "bone": Bone.TONGUE})
	_skin.loft(tongue, 6, 1, func(_at: Vector3, _along: float, _high: float) -> Color: return TONGUE)
	var nose: Color = _coat.get("nose", BLACK)
	_skin.ball(head + Vector3(0, bridge - 0.030 * h, -back - snout * 1.0), Vector3(narrow * 0.52, deep * 0.36, narrow * 0.44), Bone.HEAD, func(_way: Vector3) -> Color: return nose)


func _eye(side: float) -> void:
	var h: float = _plan["tall"]
	var broad: float = float(_plan["skull"]) * h
	var at: Vector3 = _plan["eye"] * Vector3(side, 1, 1)
	var size := (0.012 + 0.010 * h)
	var iris: Color = _coat.get("eye", BROWN_EYE)
	var looks := Vector3(side * 0.62, 0.12, -0.78).normalized()
	at.x = side * broad * 0.62
	_skin.ball(at, Vector3.ONE * size, Bone.HEAD, func(way: Vector3) -> Color:
		var near := way.dot(looks)
		return BLACK if near > 0.93 or near < 0.42 else iris, 10, 7, looks)


## A leaf of skin along a path: how it stands or falls is the breed.
func _ear(side: float) -> void:
	var h: float = _plan["tall"]
	var at: Vector3 = _plan["ear_at"] * Vector3(side, 1, 1)
	var long: float = float(_plan["ear_long"]) * h
	var wide: float = float(_plan["ear_wide"]) * h
	var path: Array[Vector3] = []
	var across := Vector3(side * 0.55, -0.12, 0.83).normalized()
	var widths: Array[float] = [0.80, 1.0, 0.86, 0.55, 0.10]
	match _plan["ear"]:
		&"prick":
			path = [Vector3(0, -0.10, 0), Vector3(0.05, 0.22, 0.0), Vector3(0.09, 0.52, -0.02), Vector3(0.12, 0.80, -0.03), Vector3(0.13, 1.0, -0.03)]
			across = Vector3(1.0, 0, side * 0.35).normalized()
			widths = [0.95, 1.0, 0.80, 0.44, 0.06]
		&"semi":
			path = [Vector3(0, -0.10, 0.02), Vector3(0.05, 0.28, 0.03), Vector3(0.09, 0.56, -0.02), Vector3(0.12, 0.60, -0.24), Vector3(0.13, 0.36, -0.44)]
			across = Vector3(1.0, 0, side * 0.12).normalized()
		&"button":
			path = [Vector3(-0.05, -0.05, 0), Vector3(0.14, 0.16, 0.0), Vector3(0.36, 0.12, -0.12), Vector3(0.48, -0.22, -0.26), Vector3(0.50, -0.56, -0.34)]
			across = Vector3(0.45, 0, side * 0.9).normalized()
		&"rose":
			path = [Vector3(0, 0, 0), Vector3(0.10, 0.10, 0.30), Vector3(0.20, 0.10, 0.62), Vector3(0.32, -0.02, 0.92), Vector3(0.36, -0.14, 1.15)]
			across = Vector3(0.35, 0.93, 0).normalized()
		&"long":
			path = [Vector3(-0.02, -0.06, 0.02), Vector3(0.10, -0.10, 0.03), Vector3(0.155, -0.36, 0.0), Vector3(0.15, -0.70, -0.05), Vector3(0.11, -1.0, -0.09)]
			across = Vector3(0, 0, 1)
			widths = [0.70, 0.95, 1.10, 1.0, 0.30]
		_:
			path = [Vector3(-0.05, 0.02, 0), Vector3(0.18, 0.06, 0.0), Vector3(0.32, -0.22, -0.03), Vector3(0.33, -0.58, -0.08), Vector3(0.26, -0.92, -0.12)]
			across = Vector3(0, 0, 1)
			widths = [0.85, 1.0, 1.08, 0.86, 0.22]
	var spots: Array[Vector3] = []
	for step in path:
		spots.append(at + Vector3(step.x * side, step.y, step.z) * long)
	var bone := Bone.EAR_L if side < 0.0 else Bone.EAR_R
	var stands: bool = _plan["ear"] == &"prick"
	_skin.leaf(spots, widths, wide, across, side, bone, func(_at: Vector3, along: float, inner: bool) -> Color:
		var outer := _tint(at, along, 1.0, &"ear")
		return (PINK.lerp(outer, 0.62) if stands else outer.lerp(PINK, 0.25)) if inner else outer, 0.22 if stands else 0.10)


func _tail() -> void:
	var h: float = _plan["tall"]
	var at: Vector3 = _plan["tail_at"]
	var thick: float = float(_plan["tail_thick"]) * h
	var path: Array[Vector3] = _plan["tail_path"]
	var bushy: bool = _plan["tail"] in [&"sabre", &"curl", &"flag"] and float(_plan["shag"]) > 0.0
	var sizes: Array = [0.70, 0.95, 1.12, 1.18, 1.0, 0.30] if bushy else ([1.0, 1.0, 0.92, 0.80, 0.62, 0.26])
	var rings: Array[Dictionary] = []
	for i in path.size():
		var share := clampf((i - 1.0) / 2.0, 0.0, 1.0)
		rings.append({"at": at + path[i] + (-path[1].normalized() * 0.05 * h if i == 0 else Vector3.ZERO), "wide": thick * sizes[i], "high": thick * sizes[i], "egg": 0.0, "up": Vector3.UP if i < 2 or _plan["tail"] != &"curl" else Vector3.ZERO, "bone": Bone.TAIL, "other": Bone.TAIL2, "share": share, "shag": 1.8})
	_skin.loft(rings, 8, 2 if bushy else 1, _tint.bind(&"tail"))


func _leg(i: int, spots: Array[Vector3]) -> void:
	var h: float = _plan["tall"]
	var hind := i >= 2
	var bone: int = LEGS[i]
	var limb: Dictionary = _plan["hind"] if hind else _plan["fore"]
	var hip := spots[bone]
	var knee := spots[bone + 1]
	var hock := spots[bone + 2]
	var foot := Vector3(hip.x, 0.0, limb["foot"])
	var stout: float = _plan["bone"]
	var side := signf(hip.x)
	var half: float = float(_plan["wide"]) * h
	var fur := 1.0 + float(_plan["shag"]) * 1.6
	# [place, half width, half depth, bone, next bone, share]
	var rows: Array[Array] = []
	if hind:
		var meat := 1.18 if _plan["breed"] == "greyhound" else 1.0
		rows = [
			[hip + Vector3(-side * half * 0.10, 0.10 * h, -0.010 * h), 0.060, 0.120, 0, 0.0],
			[hip + Vector3(0, 0.015 * h, 0.0), 0.088, 0.172 * meat, 0, 0.0],
			[hip.lerp(knee, 0.48) + Vector3(0, 0, 0.026 * h), 0.080, 0.142 * meat * fur, 0, 0.0],
			[knee + Vector3(0, 0, 0.022 * h), 0.060, 0.092 * fur, 0, 0.45],
			[knee.lerp(hock, 0.48) + Vector3(0, 0, 0.004 * h), 0.042, 0.062, 1, 0.0],
			[knee.lerp(hock, 0.88), 0.030, 0.042, 1, 0.15],
			[hock + Vector3(0, 0, 0.006 * h), 0.031, 0.043, 1, 0.5],
			[hock.lerp(foot, 0.35), 0.029, 0.034, 2, 0.0],
			[hock.lerp(foot, 0.80), 0.031, 0.036, 2, 0.0],
		]
	else:
		rows = [
			[hip + Vector3(-side * half * 0.16, 0.15 * h, 0.045 * h), 0.050, 0.100, 0, 0.0],
			[hip + Vector3(0, 0.03 * h, 0.018 * h), 0.076, 0.142, 0, 0.0],
			[hip.lerp(knee, 0.55) + Vector3(0, 0, 0.006 * h), 0.074, 0.120, 0, 0.0],
			[knee, 0.056, 0.076 * fur, 0, 0.5],
			[knee.lerp(hock, 0.40), 0.044, 0.052 * fur, 1, 0.0],
			[knee.lerp(hock, 0.82), 0.036, 0.038, 1, 0.1],
			[hock, 0.038, 0.042, 1, 0.5],
			[hock.lerp(foot, 0.40), 0.034, 0.036, 2, 0.0],
			[hock.lerp(foot, 0.74), 0.036, 0.040, 2, 0.0],
		]
	var rings: Array[Dictionary] = []
	for k in rows.size():
		var row := rows[k]
		var size := h * (stout if k > 1 else lerpf(1.0, stout, 0.5))
		rings.append({"at": row[0], "wide": row[1] * size, "high": row[2] * size, "egg": 0.0, "up": Vector3.BACK, "bone": bone + row[3], "other": mini(bone + row[3] + 1, bone + 2), "share": row[4], "shag": 0.8 if k < 4 else 0.0})
	_skin.loft(rings, 8, 1, _tint.bind(&"hind" if hind else &"fore"))
	_skin.paw(foot + Vector3(0, 0, -0.022 * h), 0.052 * h * stout, 0.078 * h * lerpf(1.0, stout, 0.5), 0.062 * h, bone + 2, _tint(foot, 1.0, 0.0, &"paw"), PAD)


# The coat

## `along` is 0 to 1 from the first ring to the last, `high` -1 at the bottom to 1 on top.
func _tint(at: Vector3, along: float, high: float, part: StringName) -> Color:
	var a: Color = _coat["a"]
	var b: Color = _coat["b"]
	var c: Color = _coat["c"]
	var h: float = _plan["tall"]
	var up := at.y / h  # Of the height at the withers.
	match _how:
		&"saddle":
			match part:
				&"body":
					return b if high > -0.12 - 0.25 * sin(along * PI) and along > 0.03 and along < 0.90 else (c if high < -0.75 else a)
				&"neck":
					return b if high > 0.25 else (c if high < -0.6 else a)
				&"head":
					return b if along > 0.66 or along > 0.40 and high > 0.55 else a.lerp(b, 0.25 if high > 0.5 else 0.0)
				&"jaw":
					return b
				&"ear":
					return b
				&"tail":
					return b if high > 0.0 or along > 0.80 else a
				&"hind", &"fore":
					return a.lerp(c, clampf(along - 0.5, 0.0, 0.5))
			return a
		&"blanket":
			match part:
				&"body":
					return b if high > -0.35 and along > 0.03 else a
				&"neck":
					return b if high > -0.3 else a
				&"head":
					return b if high > 0.72 and along < 0.55 else a
				&"tail":
					return b if high > -0.2 else a
			return a
		&"mask":
			match part:
				&"body":
					return c if high < -0.08 or along > 0.93 else (b if high > 0.72 else a)
				&"neck":
					return c if high < 0.18 else (b if high > 0.8 else a)
				&"head":
					if along < 0.42:
						return (b if high > 0.8 else a) if high > -0.05 else c
					if along < 0.66:
						# The cap comes down between the brows to a point.
						return a if high > 0.80 or high > 0.30 and along < 0.52 else c
					return a.lerp(c, 0.4) if high > 0.92 else c
				&"jaw":
					return c
				&"ear":
					return b
				&"tail":
					return c if high < -0.15 or along > 0.90 else a
				&"hind", &"fore":
					return a if along < 0.22 else c
			return c
		&"irish", &"merle":
			var dark := a
			if _how == &"merle":
				dark = b if _spots(at, 17.0) > 0.60 else (a.lerp(c, 0.25) if _spots(at, 9.0) > 0.62 else a)
			match part:
				&"body":
					return c if high < -0.72 or along > 0.86 else dark
				&"neck":
					return c if along > 0.12 and along < 0.52 or high < -0.2 else dark
				&"head":
					return c if along > 0.80 or high > 0.88 and along > 0.35 or high < -0.6 else dark
				&"jaw":
					return c
				&"tail":
					return c if along > 0.78 else dark
				&"fore":
					return c if up < 0.52 else dark
				&"hind":
					return c if up < 0.24 else dark
				&"paw":
					return c
			return dark
		&"points":
			match part:
				&"body":
					return b if high < -0.80 and along > 0.10 or along > 0.94 and high < 0.0 else a
				&"head":
					return b if along > 0.60 and high < 0.45 or along > 0.45 and along < 0.56 and high > 0.55 and high < 0.90 or along > 0.42 and high < -0.35 else a
				&"jaw":
					return b
				&"neck":
					return b if along < 0.12 and high < -0.7 else a
				&"fore":
					return b if up < 0.40 else a
				&"hind":
					return b if up < 0.30 else a
				&"paw":
					return b.lerp(a, 0.15)
			return a
		&"roan":
			match part:
				&"head", &"ear", &"jaw":
					return a
				&"neck":
					return a if along > 0.55 or high > 0.5 else (b if _spots(at, 38.0) > 0.42 else b.lerp(c, 0.5))
				&"body":
					if _spots(at + Vector3(0, 0, 0.07), 5.2) > 0.60 and high > -0.2:
						return a
			return b.lerp(c, 0.55) if _spots(at, 41.0) > 0.56 else (a.lerp(b, 0.72) if _spots(at, 33.0) < 0.36 else b)
		&"brindle":
			var bar := a.lerp(b, 0.34 + 0.26 * smoothstep(-0.2, 0.7, sin(at.z / h * 58.0 + sin(at.y / h * 13.0 + at.x * 9.0) * 2.2)))
			match part:
				&"body":
					return c if high < -0.86 and along > 0.55 else bar
				&"neck":
					return c if high < -0.62 else bar
				&"head":
					return b if along > 0.72 else bar.lerp(b, 0.3)
				&"jaw", &"ear":
					return b
				&"paw":
					return c
			return bar
		&"patched":
			match part:
				&"head":
					return a if along > 0.68 or high > 0.90 and along > 0.18 or high < -0.72 else b
				&"ear":
					return b
				&"body":
					return b if along < 0.22 and high > 0.1 or _spots(at, 7.5) > 0.70 and high > 0.0 else a
				&"tail":
					return b if along < 0.45 else a
			return a
		&"socks":
			match part:
				&"body":
					return c if along > 0.86 and high < 0.2 or high < -0.88 else a.lerp(b, 0.35 if high > 0.7 else 0.0)
				&"neck":
					return c if high < -0.45 else a
				&"head":
					return b if along > 0.70 and high > -0.4 else (c if high < -0.6 else a)
				&"jaw":
					return b
				&"ear":
					return b
				&"tail":
					return c if along > 0.84 else a
				&"fore", &"hind":
					return c if up < 0.17 else a
				&"paw":
					return c
			return a
	# One colour, darker on the ears and lighter underneath.
	match part:
		&"ear":
			return b
		&"body", &"neck":
			return a.lerp(c, smoothstep(-0.45, -0.95, high))
		&"head":
			return a.lerp(c, 0.5 if along > 0.7 else 0.0) if a.get_luminance() > 0.35 else a
		&"jaw":
			return a.lerp(c, 0.5)
		&"tail":
			return a.lerp(c, 0.6 if high < -0.3 else 0.0)
	return a


## Soft blots, 0 to 1, that stay where they are on the coat.
static func _spots(at: Vector3, fine: float) -> float:
	var p := at * fine
	var said := sin(p.x * 1.7 + sin(p.y * 1.3) * 1.5) + sin(p.y * 1.9 + sin(p.z * 1.1 + 1.3) * 1.6) + sin(p.z * 1.6 + sin(p.x * 1.5 + 2.1) * 1.4)
	return clampf(said / 6.0 + 0.5, 0.0, 1.0)
