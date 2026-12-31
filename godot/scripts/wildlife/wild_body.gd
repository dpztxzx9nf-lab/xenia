extends RefCounted
## The bodies of the wild animals. wild_shapes.gd has the measures of each; from those come the
## joints, for wild_rig.gd to move, and one skinned mesh for each coat with its markings in the
## vertices, made once and shared. There is a fine one for near by and a plain one for far off.

const Shapes := preload("res://scripts/wildlife/wild_shapes.gd")
const Hide := preload("res://scripts/wildlife/dog_skin.gd")

enum Bone { ROOT, NECK, HEAD, EAR_L, EAR_R, TAIL, FL, FL2, FL3, FR, FR2, FR3, BL, BL2, BL3, BR, BR2, BR3, CHEST, JAW, TAIL2 }
const BONES := 21
const LEGS: Array[int] = [Bone.FL, Bone.FR, Bone.BL, Bone.BR]

const BLACK := Color("171314")
const HOOF := Color("2A2320")
const PAD := Color("2B2424")
const ANTLER := Color("A98F6B")
const TINE := Color("D8C7A3")
const HORN := Color("2A2522")
const RAM_HORN := Color("8C7657")
const TUSK := Color("E2D8BE")
const EYE := Color("2A1B14")
const DEAD_EYE := Color("C6C3B4")
const MOUTH := Color("6E3B38")
const RAW := Color("7B4F47")
const GORE := Color("3F1714")

static var _plans: Dictionary[String, Dictionary] = {}
static var _meshes: Dictionary[String, ArrayMesh] = {}

var _skin := Hide.new()
var _plan: Dictionary
var _coat: Dictionary
var _how: StringName
var _fine := true


static func clear() -> void:
	_plans.clear()
	_meshes.clear()


# Where the joints are

static func plan(coat: String) -> Dictionary:
	var name := Shapes.shape_of(coat)
	if _plans.has(name):
		return _plans[name]
	var s := Shapes.shape(coat)
	var h: float = s["tall"]
	var long: float = float(s["long"]) * h
	var out := s.duplicate()
	out["shape"] = name
	out["length"] = long
	out["root"] = Vector3(0, (0.76 if s["foot"] == &"hoof" else 0.72) * h * minf(1.0, float(s["hind_y"]) / 0.74), 0.20 * long)
	out["chest_at"] = Vector3(0, (out["root"] as Vector3).y + 0.02 * h, 0.03 * long)
	out["neck_at"] = Vector3(0, (0.84 - float(s["neck_low"])) * h, -0.345 * long)
	var up: float = s["neck_up"]
	out["head_at"] = (out["neck_at"] as Vector3) + Vector3(0, sin(up), -cos(up)) * float(s["neck"]) * h
	var head: Vector3 = out["head_at"]
	var nod: float = s["nod"]
	var size: float = float(s["head_long"]) * h
	out["skull_size"] = size
	out["head_along"] = Vector3(0, -sin(nod), -cos(nod))
	out["head_over"] = Vector3(0, cos(nod), -sin(nod))
	out["nose"] = head + (out["head_along"] as Vector3) * size
	out["jaw_at"] = head + (out["head_along"] as Vector3) * size * 0.34 - (out["head_over"] as Vector3) * size * 0.12
	var fy: float = float(s["fore_y"]) * h
	var hy: float = float(s["hind_y"]) * h
	var x: float = float(s["wide"]) * h
	var fz := -0.30 * long
	var hz := 0.332 * long
	var back: float = float(s["back"]) * h
	match s["foot"]:
		&"hoof":
			out["fore"] = {"hip": Vector3(x * 0.60, fy, fz), "a": 0.30 * fy, "b": 0.385 * fy, "c": 0.355 * fy, "foot": fz + 0.01 * h, "tilt": 0.0}
			out["hind"] = {"hip": Vector3(x * 0.56, hy, hz), "a": 0.345 * hy, "b": 0.385 * hy, "c": 0.425 * hy, "foot": hz + back, "tilt": 0.05}
		&"flat":
			out["fore"] = {"hip": Vector3(x * 0.68, fy, fz), "a": 0.42 * fy, "b": 0.46 * fy, "c": 0.17 * fy, "foot": fz - 0.02 * h, "tilt": -0.15}
			out["hind"] = {"hip": Vector3(x * 0.64, hy, hz), "a": 0.45 * hy, "b": 0.43 * hy, "c": 0.18 * hy, "foot": hz + back, "tilt": 0.35}
		_:
			out["fore"] = {"hip": Vector3(x * 0.66, fy, fz), "a": 0.35 * fy, "b": 0.464 * fy, "c": 0.236 * fy, "foot": fz + 0.01 * h, "tilt": -0.08}
			out["hind"] = {"hip": Vector3(x * 0.60, hy, hz), "a": 0.392 * hy, "b": 0.42 * hy, "c": 0.345 * hy, "foot": hz + back, "tilt": 0.10}
	out["tail_at"] = Vector3(0, float(s["croup"]) * h * 0.92, (0.480 if s["tail"] != &"short" else 0.470) * long)
	out["tail_path"] = _tail_path(s, h)
	out["half"] = x
	out["thick"] = float(s["bone"])
	out["belly"] = (0.99 - float(s["deep"]) * maxf(1.0, float(s["tuck"])) - float(s["sag"])) * h
	out["stride"] = 1.0
	_plans[name] = out
	return out


static func _tail_path(s: Dictionary, h: float) -> Array[Vector3]:
	var way: Array[Vector2] = []  # Out behind, and up.
	match s["tail"]:
		&"brush":
			way = [Vector2(0.14, -0.08), Vector2(0.30, -0.30), Vector2(0.42, -0.54), Vector2(0.56, -0.74), Vector2(0.72, -0.86)]
		&"cat":
			way = [Vector2(0.14, -0.10), Vector2(0.26, -0.32), Vector2(0.38, -0.52), Vector2(0.56, -0.62), Vector2(0.76, -0.54)]
		&"puff":
			way = [Vector2(0.10, 0.14), Vector2(0.26, 0.34), Vector2(0.40, 0.52), Vector2(0.50, 0.64), Vector2(0.56, 0.74)]
		&"short":
			way = [Vector2(0.10, -0.10), Vector2(0.14, -0.32), Vector2(0.14, -0.56), Vector2(0.12, -0.80), Vector2(0.08, -1.0)]
		_:
			way = [Vector2(0.14, -0.06), Vector2(0.22, -0.28), Vector2(0.24, -0.52), Vector2(0.24, -0.76), Vector2(0.23, -1.0)]
	var path: Array[Vector3] = [Vector3.ZERO]
	for at in way:
		path.append(Vector3(0, at.y, at.x) * float(s["tail_long"]) * h)
	return path


static func ear_at(made: Dictionary) -> Vector3:
	var size: float = made["skull_size"]
	var row: Array = Shapes.HEADS[made["head"]][1]
	var spread := 0.62 if made["head"] != &"cow" else 0.95
	var high := 0.72 if made["head"] != &"cow" else 0.40
	return (made["head_at"] as Vector3) + (made["head_along"] as Vector3) * size * 0.07 + (made["head_over"] as Vector3) * size * float(row[1]) * high + Vector3.RIGHT * size * float(row[3]) * spread


static func joints(made: Dictionary) -> Array[Vector3]:
	var spots: Array[Vector3] = []
	spots.resize(BONES)
	spots[Bone.ROOT] = made["root"]
	spots[Bone.CHEST] = made["chest_at"]
	spots[Bone.NECK] = made["neck_at"]
	spots[Bone.HEAD] = made["head_at"]
	spots[Bone.JAW] = made["jaw_at"]
	spots[Bone.EAR_R] = ear_at(made)
	spots[Bone.EAR_L] = ear_at(made) * Vector3(-1, 1, 1)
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
		Bone.TAIL2:
			return Bone.TAIL
		Bone.NECK, Bone.FL, Bone.FR:
			return Bone.CHEST
		Bone.CHEST, Bone.TAIL, Bone.BL, Bone.BR:
			return Bone.ROOT
	return bone - 1


## The turns of a leg about x that put its end at a place under the hip, all in the (z, y) plane:
## [upper, lower, cannon], each from straight up.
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

static func mesh(coat: String, fine := true) -> ArrayMesh:
	var key := coat if fine else coat + "~"
	if not _meshes.has(key):
		_meshes[key] = Hide.of(new().drawn(coat, fine))
	return _meshes[key]


## One that a thread has drawn, unless somebody could not wait for it.
static func keep(coat: String, fine: bool, rows: Array) -> void:
	var key := coat if fine else coat + "~"
	if not _meshes.has(key):
		_meshes[key] = Hide.of(rows)


func drawn(coat: String, fine: bool) -> Array:
	_plan = plan(coat)
	_coat = _toned(Shapes.COATS[coat])
	_how = _coat["how"]
	_fine = fine
	_skin.shag = _plan["shag"]
	_torso()
	_neck()
	_head()
	for side: float in [-1.0, 1.0]:
		_ear(side)
		if fine:
			_eye(side)
		_horns(side)
	_tail()
	var spots := joints(_plan)
	for i in 4:
		_leg(i, spots)
	return _skin.arrays()


## Fur is duller than it looks in a picture, red fur most of all. But the shade out there is blue, so
## brown has to start warmer than it is to end up brown.
static func _toned(coat: Dictionary) -> Dictionary:
	var out := coat.duplicate()
	for key: String in out:
		if out[key] is Color and key != "eye":
			var tint: Color = out[key]
			var strong := tint.s
			tint.s = minf(1.0, strong * lerpf(1.35, 0.88, smoothstep(0.2, 0.6, strong)))
			tint.v = minf(1.0, tint.v * (lerpf(1.22, 1.08, smoothstep(0.35, 0.6, strong)) if strong > 0.12 else 1.0))
			out[key] = tint
	return out


func _loft(rings: Array[Dictionary], sides: int, between: int, part: StringName) -> void:
	if not _fine:
		sides = maxi(5, roundi(sides * 0.55))
		between = 0
	_skin.loft(rings, sides, between, _tint.bind(part))


func _torso() -> void:
	var h: float = _plan["tall"]
	var long: float = _plan["length"]
	var deep: float = _plan["deep"]
	var wide: float = float(_plan["wide"]) * h
	var loin: float = _plan["loin"]
	var tuck: float = _plan["tuck"]
	var croup: float = _plan["croup"]
	var hump: float = _plan["hump"]
	var sag: float = _plan["sag"]
	var rump: float = _plan["meat"]
	var ruff: float = _plan["mane"]
	# [along, top, bottom, half width, how low the widest place is]
	var rows := [
		[0.500, 0.89 * croup, 0.78 * croup, 0.30 * rump, 0.0],
		[0.472, 0.94 * croup, 0.63 * croup, 0.66 * rump, 0.0],
		[0.405, 0.975 * croup, lerpf(0.60 * croup, 1.0 - deep, 0.35 + clampf((deep - 0.5) * 1.6, 0.0, 0.4)), 0.88 * rump, 0.0],
		[0.300, lerpf(1.0, croup, 0.7), 0.985 - deep * lerpf(tuck, 1.0, 0.05), 0.94 * rump, 0.0],
		[0.160, lerpf(0.975, croup, 0.25), 0.99 - deep * tuck - sag, loin, 0.08],
		[0.040, 0.965, 0.99 - deep * lerpf(tuck, 1.0, 0.45) - sag, lerpf(loin, 1.0, 0.55), 0.14],
		[-0.090, 0.970, 0.99 - deep * lerpf(tuck, 1.0, 0.88), 1.0, 0.18],
		[-0.210, 0.990, 1.0 - deep, 1.0, 0.18],
		[-0.310, 0.985, 1.005 - deep * 0.98, 0.95, 0.10],
		[-0.395, 0.945, 1.03 - deep * 0.92, 0.84, 0.0],
		[-0.455, 0.880, 1.05 - deep * 0.80, 0.62, 0.0],
		[-0.492, 0.80, 0.70, 0.30, 0.0],
	]
	var low: float = _plan["neck_low"]
	var rings: Array[Dictionary] = []
	for row: Array in rows:
		var along: float = row[0]
		var over := hump * exp(-pow((along + 0.27) / 0.17, 2.0))
		# An animal that carries its neck low has no throat to speak of: the chest ends lower.
		var drop := low * smoothstep(-0.36, -0.50, along)
		var top: float = (row[1] + over - drop) * h
		var bottom: float = (row[2] - drop * 0.6) * h
		var fluff := 1.0 + ruff * 0.22 * smoothstep(-0.12, -0.36, along)
		rings.append({"at": Vector3(0, (top + bottom) * 0.5, along * long), "wide": wide * row[3] * fluff, "high": (top - bottom) * 0.5 * lerpf(1.0, fluff, 0.35), "egg": float(row[4]) + over * 0.9, "up": Vector3.UP,
			"bone": Bone.ROOT, "other": Bone.CHEST, "share": smoothstep(0.14, -0.10, along), "shag": 0.55 + ruff * 1.2})
	# The ends close on the middle of the ring before them, or the last ones would tip over.
	for pair: Vector2i in [Vector2i(1, 2), Vector2i(0, 1), Vector2i(rings.size() - 1, rings.size() - 2)]:
		rings[pair.x]["at"].y = rings[pair.y]["at"].y + 0.008 * h
	_loft(rings, 16, 2 if _plan["shag"] > 0.0 else 1, &"body")
	if float(_plan.get("bristle", 0.0)) > 0.0:
		var crest: Array[Dictionary] = []
		for at: Vector2 in [Vector2(0.20, 0.95), Vector2(0.02, 1.0), Vector2(-0.16, 1.045), Vector2(-0.30, 1.045), Vector2(-0.42, 0.96)]:
			crest.append({"at": Vector3(0, at.y * h, at.x * long), "wide": 0.020 * h, "high": 0.050 * h, "egg": 0.5, "up": Vector3.UP, "bone": Bone.CHEST, "shag": 2.2})
		_loft(crest, 6, 2, &"bristle")
	if float(_plan.get("udder", 0.0)) > 0.0:
		_skin.ball(Vector3(0, 0.44 * h, 0.27 * long), Vector3(0.085, 0.060, 0.090) * h, Bone.ROOT, func(_way: Vector3) -> Color: return Color("B98A7B"))


func _neck() -> void:
	var h: float = _plan["tall"]
	var from: Vector3 = _plan["neck_at"]
	var to: Vector3 = _plan["head_at"]
	var way := (to - from).normalized()
	var over := Vector3(0, -way.z, way.y)  # Towards the crest.
	var ruff: float = _plan["mane"]
	var rings: Array[Dictionary] = []
	# [along, how much of the base is left, bone share]
	for row: Array in [[-0.36, 0.96, 0.0], [-0.08, 1.0, 0.0], [0.24, 0.72, 0.0], [0.52, 0.36, 0.3], [0.80, 0.10, 0.7], [1.06, 0.0, 1.0]]:
		var part: float = row[0]
		var wide := lerpf(_plan["throat"], _plan["neck_wide"], row[1]) * h
		var high := lerpf(_plan["throat_deep"], _plan["neck_deep"], row[1]) * h
		var hang := ruff * 0.30 * sin(PI * clampf(part * 0.8 + 0.25, 0.0, 1.0)) * high
		var low: bool = part < 0.1
		rings.append({"at": from.lerp(to, part) - over * (hang * 0.8 + (0.03 * h if part < 0.3 else 0.0)), "wide": wide * (1.0 + ruff * 0.16), "high": high + hang, "egg": -0.12, "up": over,
			"bone": Bone.NECK, "other": Bone.CHEST if low else Bone.HEAD, "share": (0.88 if part < -0.2 else 0.45) if low else row[2], "shag": 0.6 + ruff * 2.4})
	_loft(rings, 14, 2 if _plan["shag"] > 0.0 else 1, &"neck")
	if float(_plan.get("crest", 0.0)) > 0.0:
		# The mane of a horse: a sheet of hair that falls to one side.
		var rows: Array[Dictionary] = []
		for row: Array in [[-0.10, 0.75], [0.16, 1.0], [0.44, 0.98], [0.72, 0.82], [0.96, 0.62], [1.10, 0.28]]:
			var high := lerpf(_plan["throat_deep"], _plan["neck_deep"], clampf(1.0 - row[0] * 1.1, 0.0, 1.0)) * h
			rows.append({"at": from.lerp(to, row[0]) + over * high * 0.80 + Vector3.RIGHT * 0.030 * h, "wide": 0.030 * h * row[1], "high": 0.085 * h * row[1], "egg": 0.2, "up": (over + Vector3.LEFT * 0.42).normalized(), "bone": Bone.NECK, "other": Bone.HEAD if row[0] > 0.8 else Bone.NECK, "share": 0.5 if row[0] > 0.8 else 0.0, "shag": 1.6})
		_loft(rows, 7, 2, &"crest")
		var lock: Array[Dictionary] = []
		for row: Array in [[-0.02, 0.22, 0.05], [0.12, 0.235, 0.085], [0.26, 0.20, 0.070], [0.38, 0.165, 0.012]]:
			var size: float = _plan["skull_size"]
			lock.append({"at": to + (_plan["head_along"] as Vector3) * size * row[0] + (_plan["head_over"] as Vector3) * size * row[1], "wide": size * row[2], "high": size * 0.035, "egg": 0.0, "up": _plan["head_over"], "bone": Bone.HEAD, "shag": 1.0})
		_loft(lock, 6, 1, &"crest")


func _head() -> void:
	var size: float = _plan["skull_size"]
	var at: Vector3 = _plan["head_at"]
	var along: Vector3 = _plan["head_along"]
	var over: Vector3 = _plan["head_over"]
	var rows: Array = Shapes.HEADS[_plan["head"]]
	var woolly: bool = _plan["head"] == &"bison"
	var rings: Array[Dictionary] = []
	for row: Array in rows:
		rings.append({"at": at + along * size * row[0] + over * size * (row[1] + row[2]) * 0.5, "wide": size * row[3], "high": size * (row[1] - row[2]) * 0.5, "egg": 0.14 if row[0] > 0.1 and row[0] < 0.5 else 0.0, "up": over, "square": 0.30 if row[0] > 0.5 else 0.12, "bone": Bone.HEAD, "shag": 1.6 if woolly and row[0] < 0.45 else (0.5 if row[0] < 0.2 else 0.0)})
	_loft(rings, 14, 1, &"head")
	if _plan["head"] in Shapes.BITERS:
		var jaw: Array[Dictionary] = []
		var narrow: float = rows[-2][3]
		for row: Array in [[0.30, -0.190, 0.72, 0.070], [0.48, -0.175, 0.62, 0.062], [0.66, -0.140, 0.80, 0.044], [0.82, -0.110, 0.78, 0.034], [0.93, -0.085, 0.50, 0.022]]:
			var broad: float = narrow * row[2] if row[0] > 0.6 else float(rows[4][3]) * row[2]
			jaw.append({"at": at + along * size * row[0] + over * size * row[1], "wide": size * broad, "high": size * row[3], "egg": 0.0, "up": over, "bone": Bone.JAW})
		_loft(jaw, 8, 1, &"jaw")
		if _fine:
			# Inside: dark red, with the canines standing in it.
			var gum: Array[Dictionary] = []
			for row: Array in [[0.46, 0.70], [0.68, 0.86], [0.88, 0.70]]:
				gum.append({"at": at + along * size * row[0] - over * size * 0.100, "wide": size * narrow * row[1], "high": size * 0.016, "egg": 0.0, "up": over, "bone": Bone.JAW})
			_skin.loft(gum, 6, 0, func(_at: Vector3, _along: float, _high: float) -> Color: return MOUTH)
			for side: float in [-1.0, 1.0]:
				_spike([at + along * size * 0.90 - over * size * 0.045 + Vector3.RIGHT * side * size * narrow * 0.62, at + along * size * 0.905 - over * size * 0.130 + Vector3.RIGHT * side * size * narrow * 0.60], [size * 0.016, size * 0.004], TUSK, Bone.HEAD)
	if float(_plan.get("tusks", 0.0)) > 0.0:
		for side: float in [-1.0, 1.0]:
			var root := at + along * size * 0.80 - over * size * 0.10
			_spike([root + Vector3.RIGHT * side * size * 0.090, root + along * size * 0.03 + over * size * 0.06 + Vector3.RIGHT * side * size * 0.135, root + over * size * 0.15 + Vector3.RIGHT * side * size * 0.135], [size * 0.022, size * 0.018, size * 0.005], TUSK)
	if float(_plan.get("beard", 0.0)) > 0.0:
		var h: float = _plan["tall"]
		var chin := at + along * size * 0.56 - over * size * 0.24
		var long: float = float(_plan["beard"]) * h
		var hair: Array[Dictionary] = []
		for row: Array in [[0.10, 0.055], [-0.35, 0.060], [-0.75, 0.042], [-1.0, 0.012]]:
			hair.append({"at": chin + Vector3(0, row[0] * long, 0.02 * h), "wide": row[1] * h * 0.8, "high": row[1] * h, "egg": 0.0, "up": Vector3.BACK, "bone": Bone.HEAD, "shag": 1.8})
		_loft(hair, 7, 1, &"beard")
	if float(_plan.get("bell", 0.0)) > 0.0:
		var h: float = _plan["tall"]
		var throat := at.lerp(_plan["neck_at"], 0.12) - Vector3(0, float(_plan["throat_deep"]) * h * 0.9, 0)
		var flap: Array[Dictionary] = []
		for row: Array in [[0.2, 0.022], [-0.4, 0.024], [-0.8, 0.018], [-1.0, 0.006]]:
			flap.append({"at": throat + Vector3(0, row[0] * float(_plan["bell"]) * h, -0.01 * h), "wide": row[1] * h * 0.6, "high": row[1] * h, "egg": 0.0, "up": Vector3.BACK, "bone": Bone.HEAD, "shag": 1.0})
		_loft(flap, 6, 1, &"neck")
	var last: Array = rows[-1]
	var nose: Color = _coat.get("nose", BLACK)
	var broad: float = float(last[3])
	var middle: float = (float(last[1]) + float(last[2])) * 0.5
	if _plan["head"] == &"pig":
		_skin.ball(at + along * size * 1.0 + over * size * middle, Vector3(size * broad * 1.02, size * 0.095, size * 0.030), Bone.HEAD, func(way: Vector3) -> Color: return BLACK if absf(absf(way.x) - 0.38) < 0.16 and absf(way.y) < 0.35 and way.dot(along) > 0.5 else nose, 10, 6, along)
	elif _plan["head"] in Shapes.BITERS or _plan["head"] == &"hare":
		_skin.ball(at + along * size * 0.985 + over * size * (float(last[1]) - 0.012), Vector3(size * broad * 0.62, size * 0.036, size * 0.034), Bone.HEAD, func(_way: Vector3) -> Color: return nose, 7, 5)
	else:
		_skin.ball(at + along * size * 0.965 + over * size * (middle + 0.012), Vector3(size * broad * 0.90, size * absf(float(last[1]) - float(last[2])) * 0.46, size * 0.050), Bone.HEAD, func(way: Vector3) -> Color: return nose if way.y > -0.35 else _coat["muzzle"], 9, 6, along)


func _half_at(part: float) -> float:
	var rows: Array = Shapes.HEADS[_plan["head"]]
	for i in range(1, rows.size()):
		if part <= rows[i][0]:
			return lerpf(rows[i - 1][3], rows[i][3], (part - rows[i - 1][0]) / (rows[i][0] - rows[i - 1][0]))
	return rows[-1][3]


func _eye(side: float) -> void:
	var row: Array = Shapes.EYES[_plan["head"]]
	var size: float = _plan["skull_size"]
	var round_it: float = size * row[2]
	var at: Vector3 = (_plan["head_at"] as Vector3) + (_plan["head_along"] as Vector3) * size * row[0] + (_plan["head_over"] as Vector3) * size * row[1] + Vector3.RIGHT * side * (size * _half_at(row[0]) * 0.93 - round_it * 0.42)
	var looks: Vector3 = (Vector3.RIGHT * side + (_plan["head_along"] as Vector3) * float(row[3])).normalized()
	var sick := _how == &"blight"
	var iris: Color = _coat.get("eye", EYE)
	_skin.ball(at, Vector3.ONE * round_it, Bone.HEAD, func(way: Vector3) -> Color:
		var near := way.dot(looks)
		if sick:
			return DEAD_EYE if near > 0.35 else GORE
		return BLACK if near > 0.90 or near < 0.42 else iris, 10, 7, looks)


func _ear(side: float) -> void:
	var h: float = _plan["tall"]
	var at := ear_at(_plan) * Vector3(side, 1, 1)
	var long: float = float(_plan["ear_long"]) * h
	var wide: float = float(_plan["ear_wide"]) * h
	var path: Array[Vector3] = []
	var across := Vector3(0.45, 0, side * -0.89)
	var widths: Array[float] = [0.55, 0.95, 1.0, 0.72, 0.10]
	match _plan["ear"]:
		&"leaf":
			path = [Vector3(-0.05, -0.04, 0), Vector3(0.18, 0.22, 0.02), Vector3(0.40, 0.46, 0.05), Vector3(0.60, 0.68, 0.07), Vector3(0.74, 0.84, 0.08)]
		&"side":
			path = [Vector3(-0.08, 0.0, 0), Vector3(0.24, 0.03, 0.04), Vector3(0.52, 0.0, 0.08), Vector3(0.80, -0.08, 0.10), Vector3(1.0, -0.18, 0.12)]
			across = Vector3(0.1, 1.0, side * 0.2)
		&"small":
			path = [Vector3(-0.08, 0.0, 0), Vector3(0.24, 0.12, 0.06), Vector3(0.50, 0.20, 0.12), Vector3(0.76, 0.24, 0.18), Vector3(0.98, 0.24, 0.24)]
			across = Vector3(0.1, 1.0, side * 0.3)
		&"round":
			path = [Vector3(-0.05, -0.20, 0), Vector3(0.10, 0.18, 0.0), Vector3(0.22, 0.52, 0.0), Vector3(0.30, 0.80, 0.0), Vector3(0.33, 0.96, 0.0)]
			across = Vector3(1.0, 0, side * 0.30)
			widths = [0.85, 1.0, 1.02, 0.80, 0.34]
		&"hare":
			path = [Vector3(-0.02, -0.05, 0), Vector3(0.05, 0.24, 0.06), Vector3(0.10, 0.52, 0.14), Vector3(0.14, 0.80, 0.24), Vector3(0.16, 1.0, 0.34)]
			across = Vector3(0.75, 0, side * 0.66)
			widths = [0.55, 0.90, 1.0, 0.80, 0.14]
		&"drop":
			path = [Vector3(-0.05, 0.02, 0), Vector3(0.18, 0.06, 0.0), Vector3(0.32, -0.22, -0.03), Vector3(0.33, -0.58, -0.08), Vector3(0.26, -0.92, -0.12)]
			across = Vector3(0, 0, 1)
			widths = [0.85, 1.0, 1.08, 0.86, 0.22]
		_:
			path = [Vector3(0, -0.10, 0), Vector3(0.05, 0.22, 0.0), Vector3(0.09, 0.52, -0.02), Vector3(0.12, 0.80, -0.03), Vector3(0.13, 1.0, -0.03)]
			across = Vector3(1.0, 0, side * 0.35)
			widths = [0.95, 1.0, 0.80, 0.44, 0.06]
	var spots: Array[Vector3] = []
	for step in path:
		spots.append(at + Vector3(step.x * side, step.y, step.z) * long)
	_skin.leaf(spots, widths, wide, across.normalized(), side, Bone.EAR_L if side < 0.0 else Bone.EAR_R, func(_at: Vector3, along: float, inner: bool) -> Color:
		var outer: Color = _coat["ear"]
		if _coat.has("tip") and _plan["ear"] == &"hare" and along > 0.85:
			return _coat["tip"]
		return outer.lerp(Color("D8C3AE"), 0.45) if inner else outer, 0.24)


func _tail() -> void:
	var h: float = _plan["tall"]
	var at: Vector3 = _plan["tail_at"]
	var thick: float = float(_plan["tail_thick"]) * h
	var path: Array[Vector3] = _plan["tail_path"]
	var sizes: Array = [0.8, 1.0, 1.05, 1.0, 0.8, 0.30]
	match _plan["tail"]:
		&"brush":
			sizes = [0.55, 0.85, 1.12, 1.18, 1.0, 0.28]
		&"cat":
			sizes = [1.1, 1.0, 0.85, 0.80, 0.82, 0.45]
		&"tuft":
			sizes = [1.3, 1.0, 0.85, 0.80, 2.3, 0.7]
		&"horse":
			sizes = [0.55, 0.85, 1.15, 1.20, 0.95, 0.35]
		&"puff":
			sizes = [0.5, 0.9, 1.1, 1.05, 0.8, 0.3]
		&"short":
			sizes = [1.2, 1.35, 1.35, 1.15, 0.85, 0.2]
	var rings: Array[Dictionary] = []
	var hairy: bool = _plan["tail"] in [&"brush", &"horse", &"puff"]
	for i in path.size():
		rings.append({"at": at + path[i] + (-path[1].normalized() * 0.05 * h if i == 0 else Vector3.ZERO), "wide": thick * sizes[i], "high": thick * sizes[i] * (0.75 if _plan["tail"] == &"short" else 1.0), "egg": 0.0, "up": Vector3.UP if i < 2 else Vector3.ZERO, "bone": Bone.TAIL, "other": Bone.TAIL2, "share": clampf((i - 1.0) / 2.0, 0.0, 1.0), "shag": 1.6 if hairy else 0.0})
	_loft(rings, 8, 2 if hairy or _coat.has("tip") else 1, &"tail")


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
	var hoofed: bool = _plan["foot"] == &"hoof"
	var meat: float = _plan["meat"]
	var fur := 1.0 + float(_plan["shag"]) * 1.6
	# [place, half width, half depth, bone, share of the next]
	var rows: Array[Array] = []
	if hoofed and hind:
		rows = [
			[hip + Vector3(-side * half * 0.42, 0.10 * h, -0.035 * h), 0.040, 0.090, 0, 0.0],
			[hip + Vector3(-side * half * 0.10, 0.0, -0.015 * h), 0.078, 0.138 * meat, 0, 0.0],
			[hip.lerp(knee, 0.50) + Vector3(-side * half * 0.04, 0, 0.008 * h), 0.074, 0.126 * meat, 0, 0.0],
			[knee + Vector3(0, 0, 0.030 * h), 0.056, 0.098, 0, 0.45],
			[knee.lerp(hock, 0.45) + Vector3(0, 0, 0.012 * h), 0.040, 0.064, 1, 0.0],
			[knee.lerp(hock, 0.85), 0.026, 0.042, 1, 0.12],
			[hock + Vector3(0, 0.005 * h, 0.008 * h), 0.029, 0.047, 1, 0.5],
			[hock.lerp(foot, 0.25), 0.023, 0.032, 2, 0.0],
			[hock.lerp(foot, 0.62), 0.021, 0.028, 2, 0.0],
			[hock.lerp(foot, 0.80), 0.027, 0.033, 2, 0.0],
			[hock.lerp(foot, 0.90) + Vector3(0, 0, -0.010 * h), 0.024, 0.027, 2, 0.0],
		]
	elif hoofed:
		rows = [
			[hip + Vector3(-side * half * 0.42, 0.10 * h, 0.030 * h), 0.036, 0.080, 0, 0.0],
			[hip + Vector3(-side * half * 0.10, 0.0, 0.012 * h), 0.064, 0.118, 0, 0.0],
			[hip.lerp(knee, 0.65), 0.060, 0.100, 0, 0.0],
			[knee, 0.048, 0.072, 0, 0.5],
			[knee.lerp(hock, 0.45), 0.036, 0.048, 1, 0.0],
			[knee.lerp(hock, 0.85), 0.027, 0.034, 1, 0.12],
			[hock + Vector3(0, 0, -0.004 * h), 0.030, 0.036, 1, 0.5],
			[hock.lerp(foot, 0.25), 0.022, 0.026, 2, 0.0],
			[hock.lerp(foot, 0.62), 0.020, 0.024, 2, 0.0],
			[hock.lerp(foot, 0.80), 0.026, 0.031, 2, 0.0],
			[hock.lerp(foot, 0.90) + Vector3(0, 0, -0.010 * h), 0.023, 0.026, 2, 0.0],
		]
	elif hind:
		rows = [
			[hip + Vector3(-side * half * 0.36, 0.10 * h, -0.020 * h), 0.044, 0.095, 0, 0.0],
			[hip + Vector3(-side * half * 0.06, 0.0, -0.005 * h), 0.082, 0.165 * meat, 0, 0.0],
			[hip.lerp(knee, 0.48) + Vector3(0, 0, 0.026 * h), 0.082, 0.148 * meat * fur, 0, 0.0],
			[knee + Vector3(0, 0, 0.020 * h), 0.060, 0.092 * fur, 0, 0.45],
			[knee.lerp(hock, 0.48) + Vector3(0, 0, 0.004 * h), 0.042, 0.060, 1, 0.0],
			[knee.lerp(hock, 0.88), 0.030, 0.042, 1, 0.15],
			[hock + Vector3(0, 0, 0.006 * h), 0.031, 0.043, 1, 0.5],
			[hock.lerp(foot, 0.35), 0.029, 0.034, 2, 0.0],
			[hock.lerp(foot, 0.80), 0.031, 0.036, 2, 0.0],
		]
	else:
		rows = [
			[hip + Vector3(-side * half * 0.18, 0.15 * h, 0.045 * h), 0.050, 0.100, 0, 0.0],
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
		var size := h * lerpf(lerpf(1.0, stout, 0.22), stout, smoothstep(0.0, 4.0, k))
		rings.append({"at": row[0], "wide": row[1] * size, "high": row[2] * size, "egg": 0.0, "up": Vector3.BACK, "bone": bone + row[3], "other": mini(bone + row[3] + 1, bone + 2), "share": row[4], "shag": 0.8 if k < 4 else 0.0})
	_loft(rings, 9, 1, &"hind" if hind else &"fore")
	if hoofed:
		_hoof(foot, h * float(_plan.get("hoof", 1.0)) * lerpf(1.0, stout, 0.6), bone + 2)
	elif _fine:
		var broad := 0.052 if _plan["foot"] == &"paw" else 0.058
		var deep := 0.078 if _plan["foot"] == &"paw" else (0.115 if hind else 0.085)
		_skin.paw(foot + Vector3(0, 0, -0.022 * h - (deep - 0.078) * h), broad * h * stout, deep * h * lerpf(1.0, stout, 0.5), 0.062 * h * lerpf(1.0, stout, 0.4), bone + 2, _tint(foot, 1.0, 0.0, &"paw"), PAD)
	else:
		_skin.ball(foot + Vector3(0, 0.030 * h, -0.03 * h), Vector3(0.050 * stout, 0.034, 0.080) * h, bone + 2, func(_way: Vector3) -> Color: return _tint(foot, 1.0, 0.0, &"paw"), 6, 4)


## Two toes side by side, or for a horse only one.
func _hoof(foot: Vector3, size: float, bone: int) -> void:
	var tint := HOOF
	var cloven: bool = _plan["shape"] != "horse" and _fine
	for side: float in ([-1.0, 1.0] if cloven else [0.0]):
		var wide := 0.017 if cloven else 0.032
		var rings: Array[Dictionary] = []
		for row: Array in [[0.062, 0.80, 0.030, 0.006], [0.030, 1.0, 0.037, -0.006], [0.002, 1.10, 0.042, -0.014]]:
			rings.append({"at": foot + Vector3(side * 0.0155 * size, row[0] * size, row[3] * size), "wide": wide * row[1] * size, "high": row[2] * size, "egg": 0.0, "up": Vector3.BACK, "bone": bone})
		_skin.loft(rings, 7 if _fine else 5, 0, func(_at: Vector3, _along: float, _high: float) -> Color: return tint)


## A row of round rings that comes to a point.
func _spike(path: Array, sizes: Array, tint: Variant, bone := Bone.HEAD, sides := 6, between := 1, flat := 1.0, up := Vector3.ZERO) -> void:
	var rings: Array[Dictionary] = []
	for i in path.size():
		rings.append({"at": path[i], "wide": sizes[i], "high": float(sizes[i]) * flat, "egg": 0.0, "up": up, "bone": bone})
	_skin.loft(rings, sides if _fine else 4, between if _fine else 0, tint if tint is Callable else func(_at: Vector3, _along: float, _high: float) -> Color: return tint)


func _horns(side: float) -> void:
	var kind: StringName = _plan["horns"]
	if kind == &"":
		return
	var h: float = _plan["tall"]
	var size: float = _plan["skull_size"]
	var at: Vector3 = _plan["head_at"]
	var along: Vector3 = _plan["head_along"]
	var over: Vector3 = _plan["head_over"]
	# From between the ears and the eyes. The rest is in shares of the head: out, up and back.
	var spot := func(out: float, up: float, back: float) -> Vector3:
		return at + along * size * 0.14 + over * size * 0.21 + Vector3(out * side, up, back) * size
	var beam := func(rows: Array, sizes: Array, tint: Variant = null) -> void:
		_spike(rows.map(func(row: Array) -> Vector3: return spot.callv(row)), sizes.map(func(n: float) -> float: return n * h), tint if tint != null else func(_at: Vector3, part: float, _high: float) -> Color: return ANTLER.lerp(TINE, part * part))
	match kind:
		&"buck", &"broken":
			beam.call([[0.09, -0.04, 0.0], [0.24, 0.34, 0.24], [0.66, 0.72, 0.36], [0.92, 1.08, 0.10], [0.86, 1.38, -0.28]], [0.023, 0.019, 0.016, 0.012, 0.004])
			beam.call([[0.13, 0.10, 0.08], [0.17, 0.30, -0.02]], [0.010, 0.003])
			beam.call([[0.56, 0.62, 0.34], [0.52, 1.18, 0.30]], [0.010, 0.003])
			if kind == &"buck" or side > 0.0:
				beam.call([[0.82, 0.90, 0.26], [0.76, 1.44, 0.14]], [0.010, 0.003])
				beam.call([[0.92, 1.08, 0.10], [0.88, 1.52, -0.02]], [0.008, 0.003])
		&"elk":
			beam.call([[0.10, -0.04, 0.0], [0.42, 0.42, 0.36], [0.86, 1.00, 0.84], [1.10, 1.72, 1.22], [1.02, 2.36, 1.62], [0.80, 2.84, 2.12]], [0.024, 0.021, 0.019, 0.017, 0.012, 0.004])
			for tine: Array in [[[0.16, 0.06, 0.06], [0.24, 0.10, -0.46], [0.26, 0.42, -0.72]], [[0.26, 0.20, 0.18], [0.40, 0.32, -0.34], [0.44, 0.68, -0.58]], [[0.64, 0.72, 0.62], [0.80, 0.98, 0.20], [0.82, 1.32, 0.04]], [[0.98, 1.34, 1.02], [1.12, 1.78, 0.66], [1.10, 2.14, 0.56]], [[1.08, 2.02, 1.40], [1.20, 2.52, 1.24], [1.16, 2.86, 1.22]]]:
				beam.call(tine, [0.015, 0.011, 0.003])
		&"moose":
			spot = func(out: float, up: float, back: float) -> Vector3:
				return at + along * size * 0.14 + over * size * 0.19 + Vector3(out * side * 0.86, up * 0.66, back * 0.80 - 0.05) * size
			beam = func(rows: Array, sizes: Array, _tint_it: Variant = null) -> void:
				_spike(rows.map(func(row: Array) -> Vector3: return spot.callv(row)), sizes.map(func(n: float) -> float: return n * h * 0.85), func(_at: Vector3, part: float, _high: float) -> Color: return ANTLER.lerp(TINE, part * part))
			beam.call([[0.12, -0.06, 0.02], [0.52, 0.06, 0.10], [0.86, 0.22, 0.16]], [0.024, 0.021, 0.026])
			# The palm: a broad blade with points along its outer edge.
			var blade: Array = [spot.call(0.74, 0.14, 0.06), spot.call(1.10, 0.44, 0.24), spot.call(1.36, 0.84, 0.50), spot.call(1.46, 1.20, 0.82), spot.call(1.38, 1.44, 1.10)]
			_spike(blade, [0.026 * h, 0.075 * h, 0.092 * h, 0.074 * h, 0.024 * h], func(_at: Vector3, part: float, _high: float) -> Color: return ANTLER.lerp(TINE, part * 0.6), Bone.HEAD, 8, 1, 0.13, Vector3(side * 0.62, -0.62, 0.42).normalized())
			for tine: Array in [[[0.98, 0.34, -0.02], [1.06, 0.62, -0.44]], [[1.30, 0.62, 0.12], [1.52, 0.98, -0.18]], [[1.54, 0.98, 0.38], [1.78, 1.36, 0.20]], [[1.56, 1.24, 0.70], [1.76, 1.68, 0.64]], [[1.44, 1.38, 0.98], [1.54, 1.84, 1.04]]]:
				beam.call(tine, [0.020, 0.004])
		&"bison":
			beam.call([[0.26, -0.06, 0.02], [0.50, 0.04, 0.06], [0.64, 0.26, 0.05], [0.60, 0.50, 0.00]], [0.036, 0.029, 0.018, 0.004], HORN)
		&"cow":
			beam.call([[0.14, -0.02, 0.0], [0.38, 0.04, 0.0], [0.58, 0.20, -0.10], [0.62, 0.42, -0.20]], [0.021, 0.017, 0.012, 0.003], func(_at: Vector3, part: float, _high: float) -> Color: return Color("D7CBB2").lerp(HORN, smoothstep(0.55, 1.0, part)))
		&"prong":
			beam.call([[0.12, -0.02, -0.06], [0.20, 0.42, -0.08], [0.26, 0.84, -0.02], [0.20, 1.08, 0.18]], [0.030, 0.026, 0.017, 0.004], HORN)
			beam.call([[0.20, 0.48, -0.10], [0.24, 0.66, -0.34]], [0.018, 0.004], HORN)
		&"ewe":
			beam.call([[0.13, -0.03, 0.02], [0.20, 0.26, 0.20], [0.28, 0.32, 0.48], [0.34, 0.22, 0.70]], [0.024, 0.020, 0.013, 0.004], RAM_HORN)
		&"ram":
			var path: Array = []
			var sizes: Array = []
			# A full curl: back, down, forward and out at the end.
			for i in 9:
				var part := i / 8.0
				var turn := part * TAU * 0.92
				path.append(spot.call(0.17 + 0.26 * part + 0.08 * sin(turn * 0.5), -0.34 + 0.40 * cos(turn - 0.55), 0.26 + 0.40 * sin(turn - 0.55)))
				sizes.append(h * lerpf(0.066, 0.016, pow(part, 1.3)))
			_spike(path, sizes, func(_at: Vector3, part: float, _high: float) -> Color: return RAM_HORN.darkened(0.16 + 0.16 * sin(part * 70.0)), Bone.HEAD, 8, 2)


## Soft blots, 0 to 1, that stay where they are on the coat.
static func _spots(at: Vector3, fine: float) -> float:
	var p := at * fine
	var said := sin(p.x * 1.7 + sin(p.y * 1.3) * 1.5) + sin(p.y * 1.9 + sin(p.z * 1.1 + 1.3) * 1.6) + sin(p.z * 1.6 + sin(p.x * 1.5 + 2.1) * 1.4)
	return clampf(said / 6.0 + 0.5, 0.0, 1.0)


# The coat

## `along` is 0 to 1 from the first ring to the last (the body begins at the rump), `high` -1 at the
## bottom to 1 on top.
func _tint(at: Vector3, along: float, high: float, part: StringName) -> Color:
	var h: float = _plan["tall"]
	var up := at.y / h
	var tint := _plain(along, high, up, part)
	match _how:
		&"deer", &"fawn":
			if part == &"body" and along < 0.055 and high < 0.45 or part == &"hind" and at.z > 0.425 * float(_plan["length"]) and up > 0.56:
				tint = _coat["rump"]
			elif part == &"tail" and high < -0.1:
				tint = _coat["rump"]
			elif part == &"neck" and along > 0.62 and high < -0.45:
				tint = _coat["belly"]
			elif part == &"head" and high < -0.55 and along > 0.30:
				tint = _coat["belly"]
			if _how == &"fawn" and part in [&"body", &"hind"] and up > 0.62 and absf(high) < 0.86 and _spots(at / h, 47.0) > 0.66:
				tint = tint.lerp(Color("F1E8D6"), 0.6)
		&"elk":
			if part == &"body":
				if along < 0.10 and high > -0.5:
					tint = _coat["rump"]
				tint = tint.lerp(_coat.get("neck", _coat["side"]), smoothstep(0.76, 0.93, along) * (1.0 if high < 0.4 else 0.75))
			elif part == &"hind" and at.z > 0.405 * float(_plan["length"]) and up > 0.52:
				tint = _coat["rump"]
			elif part == &"neck" and _coat.has("neck"):
				tint = (_coat["side"] as Color).lerp(tint, smoothstep(0.10, 0.34, along))
		&"moose":
			if part in [&"fore", &"hind"]:
				tint = (_coat["side"] as Color).lerp(_coat["leg"], smoothstep(0.52, 0.38, up))
		&"bison":
			if part == &"body":
				tint = (_coat["back"] as Color).lerp(_coat["side"], smoothstep(0.4, -0.5, high)).lerp(_coat["neck"], smoothstep(0.50, 0.78, along))
			elif part == &"fore":
				tint = (_coat["neck"] as Color).lerp(_coat["leg"], smoothstep(0.55, 0.30, up))
		&"pronghorn":
			if part == &"body" and (high < -0.05 and along > 0.12 and along < 0.86 or along < 0.13 and high < 0.75):
				tint = _coat["belly"]
			elif part == &"neck" and high < 0.25 and (along > 0.20 and along < 0.34 or along > 0.50 and along < 0.64):
				tint = _coat["belly"]
			elif part == &"head":
				if high < -0.15 and along > 0.42:
					tint = _coat["belly"]
				elif high > 0.55 and along > 0.48:
					tint = _coat["muzzle"]
		&"sheep":
			if part == &"body" and (along < 0.12 and absf(high) < 0.9 or high < -0.78 and along < 0.6):
				tint = _coat["rump"]
		&"horse", &"dapple":
			if part in [&"fore", &"hind"]:
				tint = (_coat["side"] as Color).lerp(_coat["leg"], smoothstep(0.46, 0.34, up))
			if _how == &"dapple" and part in [&"body", &"hind", &"fore"] and up > 0.45:
				tint = tint.lerp(_coat["patch"], 0.65 * smoothstep(0.58, 0.70, _spots(at / h, 20.0)))
		&"pinto":
			var patch := smoothstep(0.52, 0.55, _spots(at / h + Vector3(0.3, 0.1, 0.2), 5.6))
			if part in [&"body", &"neck", &"hind", &"fore"]:
				tint = (_coat["back"] as Color).lerp(_coat["patch"], patch)
				if part in [&"hind", &"fore"]:
					tint = tint.lerp(_coat["leg"], smoothstep(0.44, 0.38, up))
			elif part == &"head" and high > 0.70 and along > 0.25:
				tint = _coat["patch"]
		&"hereford":
			if part == &"body" and high < -0.72 or part == &"neck" and (high < -0.55 or high > 0.88) or part in [&"fore", &"hind"] and up < 0.20:
				tint = _coat["belly"]
		&"holstein":
			if part in [&"body", &"neck"]:
				tint = (_coat["side"] as Color).lerp(_coat["patch"], smoothstep(0.50, 0.53, _spots(at / h + Vector3(0.0, 0.4, 0.6), 4.6)) if high > -0.8 else 0.0)
			elif part == &"head" and high > 0.80 and along > 0.12:
				tint = _coat["side"]
			elif part in [&"hind", &"fore"] and up > 0.5:
				tint = (_coat["side"] as Color).lerp(_coat["patch"], smoothstep(0.50, 0.53, _spots(at / h + Vector3(0.0, 0.4, 0.6), 4.6)))
		&"striped":
			if part == &"body" and high > -0.5:
				tint = tint.lerp(_coat["patch"], smoothstep(0.2, 0.7, sin(high * 11.0)))
		&"wolf":
			if part == &"body":
				tint = (_coat["back"] as Color).lerp(_coat["side"], smoothstep(0.62, 0.02, high + _spots(at / h, 14.0) * 0.3 - 0.15)).lerp(_coat["belly"], smoothstep(-0.55, -0.85, high))
			elif part == &"neck":
				tint = (_coat["back"] as Color).lerp(_coat["side"], smoothstep(0.75, 0.15, high)).lerp(_coat["belly"], smoothstep(-0.25, -0.65, high))
			elif part == &"head":
				tint = _coat["belly"] if high < -0.25 else (_coat["face"] as Color).lerp(_coat["back"], 0.5 * smoothstep(0.5, 0.9, high) * (1.0 - along))
			elif part in [&"fore", &"hind"]:
				tint = (_coat["side"] as Color).lerp(_coat["leg"], smoothstep(0.66, 0.48, up))
			elif part == &"tail":
				tint = (_coat["tail"] as Color).lerp(_coat["back"], smoothstep(0.80, 0.95, along))
		&"fox":
			if part in [&"fore", &"hind", &"paw"]:
				tint = (_coat["side"] as Color).lerp(_coat["leg"], smoothstep(0.52, 0.40, up))
			elif part == &"neck" and high < -0.15 or part == &"head" and high < -0.10 or part == &"body" and high < -0.70:
				tint = _coat["belly"]
			elif part == &"tail" and along > 0.84:
				tint = _coat["tip"]
		&"cougar":
			if part == &"tail" and along > 0.86:
				tint = _coat["tip"]
			elif part == &"head":
				if along > 0.68 and high < 0.55 or high < -0.45:
					tint = _coat["muzzle"]
				if along > 0.70 and along < 0.80 and absf(high) < 0.50:
					tint = _coat["ear"]
		&"raccoon":
			if part == &"tail":
				tint = _coat["tip"] if sin(along * 34.0) > 0.25 or along > 0.93 else _coat["tail"]
			elif part == &"head":
				if along > 0.42 and along < 0.64 and high > -0.55 and high < 0.80:
					tint = _coat["tip"]
				elif along > 0.34 and along < 0.42 or along >= 0.64 and high < 0.75:
					tint = _coat["muzzle"]
		&"bear":
			if part == &"head":
				tint = (_coat["face"] as Color).lerp(_coat["muzzle"], smoothstep(0.52, 0.66, along))
		&"grizzled":
			tint = tint.lerp(_coat["belly"], 0.45 * smoothstep(0.52, 0.72, _spots(at / h, 44.0))) if part in [&"body", &"neck", &"head", &"hind"] else tint
		&"blight":
			return _sick(at, along, high, up, part, tint)
	# No coat is one flat colour.
	var speck := (_spots(at / h, 31.0) - 0.5) * 0.16
	return tint.lightened(speck) if speck > 0.0 else tint.darkened(-speck)


func _plain(along: float, high: float, up: float, part: StringName) -> Color:
	match part:
		&"body":
			return (_coat["back"] as Color).lerp(_coat["side"], smoothstep(0.65, 0.05, high)).lerp(_coat["belly"], smoothstep(-0.55, -0.88, high))
		&"neck":
			var base: Color = _coat.get("neck", (_coat["back"] as Color).lerp(_coat["side"], smoothstep(0.6, 0.0, high)))
			return base.lerp(_coat["face"], smoothstep(0.80, 1.0, along))
		&"head":
			return (_coat["face"] as Color).lerp(_coat["muzzle"], smoothstep(0.66, 0.86, along))
		&"jaw":
			return _coat["muzzle"]
		&"beard":
			return (_coat["face"] as Color).darkened(0.15)
		&"bristle":
			return (_coat["leg"] as Color)
		&"crest":
			return _coat.get("crest", _coat["back"])
		&"fore", &"hind":
			return (_coat["side"] as Color).lerp(_coat["leg"], smoothstep(0.62, 0.42, up))
		&"paw":
			return _coat["leg"]
	return _coat[String(part)] if _coat.has(String(part)) else _coat["side"]


## The sick ones have gone bald in patches, the ribs show, and what they ate has dried on them.
func _sick(at: Vector3, along: float, high: float, up: float, part: StringName, tint: Color) -> Color:
	var h: float = _plan["tall"]
	var bare := smoothstep(0.60, 0.70, _spots(at / h + Vector3(0.7, 0.2, 0.1), 8.5))
	if part in [&"body", &"neck", &"hind", &"fore"] and up > 0.30:
		tint = tint.lerp(RAW.lerp(_coat["belly"], 0.35), bare * 0.8)
		tint = tint.lerp(GORE, 0.9 * smoothstep(0.80, 0.86, _spots(at / h + Vector3(0.2, 0.9, 0.4), 7.0)))
	if part == &"body" and along > 0.42 and along < 0.80 and high < 0.55 and high > -0.80:
		tint = tint.darkened(0.42 * smoothstep(0.1, 0.9, sin(at.z / h * 74.0)))
	if part == &"jaw" or part == &"head" and (along > 0.68 or high < -0.4 and along > 0.4) or part == &"neck" and high < -0.60:
		tint = tint.lerp(GORE, 0.72)
	return tint
