extends RefCounted
## The bodies of the birds, each in a few stiff parts for bird_rig.gd to move: the trunk with its wings
## laid on or without them, neck and head, a leg, and a wing in two pieces. Made once and shared,
## facing -z with the feet on y = 0, the colours in the vertices.

const Hide := preload("res://scripts/wildlife/dog_skin.gd")
const Wild := preload("res://scripts/wildlife/wild_body.gd")
const BLACK := Color("191719")

## Metres. `long` is breast to rump, `round` the half width of the body, `leg` how far the belly is off the
## ground, `neck` and `up` how long it is and how steeply it goes, `head` its radius, `bill` and `hook`,
## `tail` and `fan` how long and how wide it opens, `span` one wing, `deep` how broad that is, and `lean`
## how upright it stands.
const PLAIN := {"long": 0.3, "round": 0.08, "leg": 0.1, "neck": 0.08, "up": 0.7, "head": 0.028, "bill": 0.03, "hook": 0.0, "flat_bill": false, "tail": 0.12, "fan": 0.05, "tail_up": 0.0, "span": 0.34, "deep": 0.14, "fingers": false,
	"lean": 0.1, "thin": 0.5, "bald": false, "crest": 0.0, "beard": 0.0, "ring": false, "web": false}
const BIRDS := {
	"turkey": {"long": 0.52, "round": 0.150, "leg": 0.30, "neck": 0.26, "up": 1.15, "head": 0.034, "bill": 0.032, "tail": 0.36, "fan": 0.12, "tail_up": -0.10, "span": 0.62, "deep": 0.30, "fingers": true, "lean": 0.30, "thin": 0.24, "bald": true, "beard": 0.16,
		"back": Color("3B2C24"), "belly": Color("33261F"), "head_tint": Color("8D9AA3"), "wattle": Color("A33C32"), "bill_tint": Color("B7A789"), "wing": Color("5A4536"), "tip": Color("A39685"), "tail_tint": Color("5B3E2A"), "edge": Color("BF9A6B"), "leg_tint": Color("8F6F63"), "how": &"barred"},
	"turkey_hen": {"like": "turkey", "long": 0.42, "round": 0.120, "leg": 0.24, "neck": 0.21, "head": 0.028, "tail": 0.26, "span": 0.52, "deep": 0.25, "beard": 0.0,
		"back": Color("5A4636"), "belly": Color("6B5542"), "head_tint": Color("8E8A85"), "wattle": Color("8E6F68")},
	"pheasant": {"long": 0.30, "round": 0.088, "leg": 0.15, "neck": 0.12, "up": 1.0, "head": 0.028, "bill": 0.026, "tail": 0.46, "fan": 0.045, "tail_up": 0.10, "span": 0.34, "deep": 0.18, "lean": 0.20, "thin": 0.36, "ring": true,
		"back": Color("8A5A34"), "belly": Color("7C3F26"), "head_tint": Color("1F4438"), "wattle": Color("A8322B"), "bill_tint": Color("C9BC97"), "wing": Color("8F7452"), "tip": Color("6E5A45"), "tail_tint": Color("9C7A4E"), "edge": Color("4A3726"), "leg_tint": Color("77706A"), "how": &"barred"},
	"quail": {"long": 0.155, "round": 0.056, "leg": 0.065, "neck": 0.035, "up": 1.0, "head": 0.022, "bill": 0.012, "tail": 0.06, "fan": 0.03, "tail_up": -0.3, "span": 0.17, "deep": 0.10, "lean": 0.22, "thin": 0.7, "crest": 0.024,
		"back": Color("6B6A68"), "belly": Color("B5A584"), "head_tint": Color("2C2523"), "bill_tint": Color("262324"), "wing": Color("6E655A"), "tip": Color("5B544C"), "tail_tint": Color("6B6A68"), "leg_tint": Color("4B4643"), "how": &"barred"},
	"mallard": {"long": 0.36, "round": 0.098, "leg": 0.085, "neck": 0.13, "up": 1.0, "head": 0.034, "bill": 0.052, "flat_bill": true, "tail": 0.09, "fan": 0.05, "tail_up": 0.25, "span": 0.42, "deep": 0.14, "lean": 0.05, "thin": 0.42, "ring": true, "web": true,
		"back": Color("8C857B"), "belly": Color("A8A39A"), "breast": Color("543325"), "head_tint": Color("1F4A38"), "bill_tint": Color("B3A03C"), "wing": Color("847B70"), "tip": Color("5B544E"), "tail_tint": Color("D9D5CB"), "leg_tint": Color("BD6A2E"), "how": &"duck"},
	"mallard_hen": {"like": "mallard", "ring": false, "back": Color("7A6248"), "belly": Color("A28A69"), "breast": Color("86694B"), "head_tint": Color("8F7857"), "bill_tint": Color("A3713C"), "wing": Color("6F5A45"), "tail_tint": Color("A58F6F"), "how": &"barred"},
	"goose": {"long": 0.56, "round": 0.145, "leg": 0.17, "neck": 0.34, "up": 1.20, "head": 0.042, "bill": 0.050, "flat_bill": true, "tail": 0.14, "fan": 0.08, "tail_up": 0.05, "span": 0.78, "deep": 0.23, "lean": 0.10, "thin": 0.28, "web": true,
		"back": Color("6A5D50"), "belly": Color("B7AA97"), "breast": Color("B9AC99"), "neck_tint": Color("1F1C1C"), "head_tint": Color("1F1C1C"), "cheek": Color("E9E5DC"), "bill_tint": Color("1D1A1A"), "wing": Color("63574B"), "tip": Color("3E3731"), "tail_tint": Color("211E1D"), "leg_tint": Color("24201F"), "how": &"duck"},
	"gull": {"long": 0.33, "round": 0.075, "leg": 0.11, "neck": 0.08, "up": 0.75, "head": 0.034, "bill": 0.046, "hook": 0.3, "tail": 0.13, "fan": 0.055, "span": 0.62, "deep": 0.135, "lean": 0.12, "thin": 0.6, "web": true,
		"back": Color("9CA3AA"), "belly": Color("EDEBE6"), "breast": Color("EDEBE6"), "neck_tint": Color("EDEBE6"), "head_tint": Color("EFEDE8"), "bill_tint": Color("CDAA3E"), "wing": Color("9CA3AA"), "tip": Color("26262A"), "tail_tint": Color("E9E7E2"), "leg_tint": Color("C79A84"), "how": &"plain"},
	"vulture": {"long": 0.40, "round": 0.112, "leg": 0.17, "neck": 0.10, "up": 0.65, "head": 0.032, "bill": 0.044, "hook": 0.8, "tail": 0.25, "fan": 0.09, "span": 0.86, "deep": 0.27, "fingers": true, "lean": 0.55, "thin": 0.34, "bald": true,
		"back": Color("2A2322"), "belly": Color("251F1E"), "head_tint": Color("8E3E37"), "wattle": Color("8E3E37"), "bill_tint": Color("D8CBB2"), "wing": Color("2B2423"), "tip": Color("7E7975"), "tail_tint": Color("3A3230"), "leg_tint": Color("A99A92"), "how": &"plain"},
	"hawk": {"long": 0.30, "round": 0.080, "leg": 0.13, "neck": 0.05, "up": 0.8, "head": 0.036, "bill": 0.028, "hook": 1.0, "tail": 0.20, "fan": 0.09, "span": 0.60, "deep": 0.215, "fingers": true, "lean": 0.95, "thin": 0.75,
		"back": Color("5A4432"), "belly": Color("DCCDB3"), "breast": Color("B99B74"), "head_tint": Color("604935"), "bill_tint": Color("3A3634"), "wing": Color("66503C"), "tip": Color("3A2F27"), "tail_tint": Color("9A5535"), "edge": Color("3A2C24"), "leg_tint": Color("C3A24A"), "how": &"barred"},
	"eagle": {"long": 0.48, "round": 0.125, "leg": 0.20, "neck": 0.08, "up": 0.8, "head": 0.052, "bill": 0.056, "hook": 1.0, "tail": 0.28, "fan": 0.12, "span": 1.02, "deep": 0.33, "fingers": true, "lean": 0.95, "thin": 0.72,
		"back": Color("3B2A21"), "belly": Color("36271F"), "neck_tint": Color("ECE7DC"), "head_tint": Color("F0ECE2"), "bill_tint": Color("D3A838"), "wing": Color("403025"), "tip": Color("2A201B"), "tail_tint": Color("ECE7DC"), "leg_tint": Color("D0A53C"), "how": &"plain"},
}

static var _looks: Dictionary[String, Dictionary] = {}
static var _meshes: Dictionary[String, ArrayMesh] = {}

var _skin := Hide.new()
var _s: Dictionary


static func clear() -> void:
	_looks.clear()
	_meshes.clear()


static func known(bird: String) -> bool:
	return BIRDS.has(bird)


## The measures of one, with where its parts hang: "hip", "neck_at", "wing_at", "root" and "half".
static func plan(bird: String) -> Dictionary:
	if _looks.has(bird):
		return _looks[bird]
	var made := PLAIN.duplicate()
	if BIRDS[bird].has("like"):
		made.merge(BIRDS[BIRDS[bird]["like"]], true)
	made.merge(BIRDS[bird], true)
	made = Wild._toned(made)
	var long: float = made["long"]
	var broad: float = made["round"]
	var middle: float = float(made["leg"]) + broad * 0.95
	made["root"] = Vector3(0, middle, 0)
	made["half"] = broad
	made["hip"] = Vector3(broad * 0.45, middle - broad * 0.45, long * 0.06)
	made["wing_at"] = Vector3(broad * 0.62, broad * 0.45, -long * 0.20)
	made["neck_at"] = Vector3(0, broad * 0.30, -long * 0.40)
	made["tall"] = middle + broad
	# In the words of the four-legged ones, for whoever measures them for a shot or for the crosshair.
	made["hind"] = {"hip": Vector3(broad, middle, long * 0.42)}
	_looks[bird] = made
	return made


## `part` is one of trunk, folded, neck, leg, inner, outer.
static func mesh(bird: String, part: StringName) -> ArrayMesh:
	var key := "%s/%s" % [bird, part]
	if not _meshes.has(key):
		_meshes[key] = Hide.of(new().drawn(bird, part))
	return _meshes[key]


static func keep(bird: String, part: StringName, rows: Array) -> void:
	var key := "%s/%s" % [bird, part]
	if not _meshes.has(key):
		_meshes[key] = Hide.of(rows)


func drawn(bird: String, part: StringName) -> Array:
	_s = plan(bird)
	match part:
		&"trunk", &"folded":
			_trunk()
			if part == &"folded":
				for side: float in [-1.0, 1.0]:
					_laid(side)
		&"neck":
			_neck()
		&"leg":
			_leg()
		_:
			_wing(part == &"outer")
	# They have no bones, so they carry none.
	var rows := _skin.arrays()
	rows[Mesh.ARRAY_BONES] = null
	rows[Mesh.ARRAY_WEIGHTS] = null
	return rows


func _ring(at: Vector3, wide: float, high: float, up := Vector3.UP) -> Dictionary:
	return {"at": at, "wide": wide, "high": high, "egg": 0.0, "up": up, "bone": 0}


func _tint(which: String, other: String) -> Color:
	return _s.get(which, _s[other])


static func _specks(at: Vector3, fine: float) -> float:
	return sin(at.x * fine * 1.3 + 0.7) * sin(at.z * fine + sin(at.y * fine * 0.8)) * 0.5 + 0.5


## About the middle of the body, level as it is in the air.
func _trunk() -> void:
	var long: float = _s["long"]
	var broad: float = _s["round"]
	var back: Color = _s["back"]
	var belly: Color = _s["belly"]
	var breast: Color = _tint("breast", "belly")
	var barred: bool = _s["how"] == &"barred"
	var rings: Array[Dictionary] = []
	for row: Array in [[0.56, 0.16, 0.20, 0.10], [0.46, 0.42, 0.42, 0.06], [0.28, 0.80, 0.80, 0.0], [0.04, 1.0, 1.0, -0.02], [-0.20, 0.98, 1.02, -0.02], [-0.38, 0.76, 0.84, 0.03], [-0.49, 0.42, 0.52, 0.12], [-0.54, 0.16, 0.22, 0.18]]:
		rings.append(_ring(Vector3(0, float(row[3]) * broad, float(row[0]) * long), broad * row[1], broad * row[2]))
	_skin.loft(rings, 12, 1, func(at: Vector3, along: float, high: float) -> Color:
		var tint := back.lerp(belly, smoothstep(0.15, -0.35, high)).lerp(breast, smoothstep(0.62, 0.86, along) * smoothstep(0.75, 0.2, high))
		return tint.lerp(tint.darkened(0.42), 0.55 * smoothstep(0.62, 0.8, _specks(at, 7.0 / broad))) if barred else tint)
	# The tail: a flat fan of feathers.
	var tail: float = _s["tail"]
	var fan: float = _s["fan"]
	var rise: float = _s["tail_up"]
	var edge: Color = _tint("edge", "tail_tint")
	var plume: Array[Dictionary] = []
	for row: Array in [[-0.12, 0.35], [0.25, 0.62], [0.70, 0.94], [0.92, 1.0], [1.0, 0.80]]:
		plume.append(_ring(Vector3(0, broad * 0.12 + tail * row[0] * rise, long * 0.47 + tail * float(row[0]) * cos(rise)), fan * row[1], maxf(0.004, broad * 0.10 * (1.0 - row[0] * 0.7))))
	_skin.loft(plume, 8, 0, func(_at: Vector3, along: float, _high: float) -> Color: return edge if along > 0.70 and along < 0.95 else (_s["tail_tint"] as Color).darkened(0.12 * sin(along * 60.0) if barred else 0.0))


func _laid(side: float) -> void:
	var long: float = _s["long"]
	var broad: float = _s["round"]
	var barred: bool = _s["how"] == &"barred"
	var rings: Array[Dictionary] = []
	for row: Array in [[-0.36, 0.30, 0.30, 0.62, 0.10], [-0.24, 0.62, 0.17, 0.80, 0.16], [0.02, 0.70, 0.14, 0.88, 0.20], [0.30, 0.48, 0.12, 0.66, 0.26], [0.58, 0.22, 0.08, 0.34, 0.30], [0.76, 0.05, 0.03, 0.14, 0.32]]:
		rings.append(_ring(Vector3(side * broad * row[3], broad * row[4], long * row[0]), broad * row[2], broad * row[1], Vector3(side * -0.45, 1.0, 0.0).normalized()))
	_skin.loft(rings, 8, 1, func(at: Vector3, along: float, high: float) -> Color:
		var tint := (_s["wing"] as Color).lerp(_s["tip"], smoothstep(0.62, 0.92, along))
		if _s["how"] == &"duck" and along > 0.5 and along < 0.66 and high < 0.1 and _s["head_tint"].g > _s["head_tint"].r * 1.3:
			return Color("2E4A7A")
		return tint.darkened(0.30 * smoothstep(0.55, 0.8, _specks(at, 6.0 / broad))) if barred else tint.darkened(0.10 * sin(along * 24.0)))


## From where it leaves the body.
func _neck() -> void:
	var long: float = _s["neck"]
	var up: float = _s["up"]
	var broad: float = _s["round"]
	var head: float = _s["head"]
	var bald: bool = _s["bald"]
	var way := Vector3(0, sin(up), -cos(up))
	var over := Vector3(0, cos(up), sin(up))
	var to := way * long
	var base: Color = _tint("neck_tint", "back") if _s["how"] != &"duck" or _s.has("neck_tint") else _s["head_tint"]
	var face: Color = _s["head_tint"]
	var thin: float = _s["thin"]
	var rings: Array[Dictionary] = []
	for row: Array in [[-0.30, 0.74], [0.0, 0.64], [0.35, lerpf(0.60, thin, 0.7)], [0.72, thin]]:
		rings.append(_ring(way * long * row[0] - over * broad * 0.05, maxf(broad * row[1] * 0.9, head * 0.72), maxf(broad * row[1], head * 0.80), over))
	rings.append(_ring(to, head * 0.95, head * 1.0, over))
	_skin.loft(rings, 10, 1, func(_at: Vector3, along: float, high: float) -> Color:
		if _s["ring"] and along > 0.66 and along < 0.78:
			return Color("E9E5DB")
		var tint := base.lerp(face, smoothstep(0.42, 0.58, along) if bald else smoothstep(0.62, 0.72, along))
		if bald and _s.has("wattle") and along > 0.55 and high < 0.0:
			tint = _s["wattle"]
		return tint)
	var skull: Array[Dictionary] = []
	for row: Array in [[0.95, 0.40, 0.0], [0.55, 0.88, 0.10], [0.0, 1.05, 0.14], [-0.55, 0.92, 0.08], [-0.95, 0.58, -0.04], [-1.15, 0.36, -0.10]]:
		skull.append(_ring(to + Vector3(0, head * (0.15 + row[2]), head * row[0]), head * row[1] * 0.92, head * row[1]))
	_skin.loft(skull, 9, 1, func(_at: Vector3, along: float, high: float) -> Color:
		if _s.has("cheek") and along > 0.25 and along < 0.62 and high < 0.05:
			return _s["cheek"]
		if _s["head_tint"] != _s.get("wattle", BLACK) and _s.has("wattle") and not bald and along > 0.5 and along < 0.8 and absf(high) < 0.6:
			return _s["wattle"]
		return face)
	var bill: float = _s["bill"]
	var tip: Color = _s["bill_tint"]
	var hook: float = _s["hook"]
	var mouth := to + Vector3(0, head * 0.04, -head * 1.0)
	var beak: Array[Dictionary] = []
	if _s["flat_bill"]:
		for row: Array in [[0.0, 0.52, 0.42, 0.0], [0.5, 0.42, 0.20, -0.14], [0.9, 0.46, 0.14, -0.20], [1.0, 0.30, 0.10, -0.20]]:
			beak.append(_ring(mouth + Vector3(0, bill * row[3], -bill * row[0]), head * row[1], head * row[2]))
	else:
		for row: Array in [[0.0, 0.42, 0.46, 0.0], [0.5, 0.28, 0.36, -0.02 - hook * 0.05], [0.85, 0.16, 0.24, -0.06 - hook * 0.22], [1.0, 0.05, 0.08, -0.10 - hook * 0.50]]:
			beak.append(_ring(mouth + Vector3(0, bill * row[3], -bill * row[0]), head * row[1], head * row[2]))
	_skin.loft(beak, 7, 0, func(_at: Vector3, _along: float, _high: float) -> Color: return tip)
	for side: float in [-1.0, 1.0]:
		_skin.ball(to + Vector3(side * head * 0.80, head * 0.32, -head * 0.42), Vector3.ONE * head * 0.20, 0, func(_way: Vector3) -> Color: return BLACK, 6, 4)
	if _s["crest"] > 0.0:
		var plume: float = _s["crest"]
		var top := to + Vector3(0, head * 1.05, -head * 0.5)
		_skin.loft([_ring(top, 0.003, 0.003, Vector3.BACK), _ring(top + Vector3(0, plume * 0.6, 0), 0.004, 0.005, Vector3.BACK), _ring(top + Vector3(0, plume, -plume * 0.45), 0.006, 0.008, Vector3.BACK)] as Array[Dictionary], 5, 0, func(_at: Vector3, _along: float, _high: float) -> Color: return BLACK)
	if _s["beard"] > 0.0:
		var hang: float = _s["beard"]
		var from := Vector3(0, -broad * 0.55, -broad * 0.50)
		_skin.loft([_ring(from, 0.012, 0.012, Vector3.BACK), _ring(from + Vector3(0, -hang * 0.6, -0.03), 0.010, 0.010, Vector3.BACK), _ring(from + Vector3(0, -hang, -0.02), 0.004, 0.004, Vector3.BACK)] as Array[Dictionary], 5, 0, func(_at: Vector3, _along: float, _high: float) -> Color: return BLACK)


## From the hip down. The knee is the bend that everybody takes for one.
func _leg() -> void:
	var down: float = (_s["hip"] as Vector3).y
	var broad: float = _s["round"]
	var thin := maxf(0.0035, broad * 0.075)
	var tint: Color = _s["leg_tint"]
	var knee := Vector3(0, -down * 0.50, broad * 0.22)
	var foot := Vector3(0, -down + 0.004, 0)
	_skin.loft([_ring(Vector3(0, broad * 0.15, 0), broad * 0.26, broad * 0.40, Vector3.BACK), _ring(Vector3(0, -down * 0.22, broad * 0.10), broad * 0.22, broad * 0.30, Vector3.BACK), _ring(knee, thin * 1.5, thin * 1.6, Vector3.BACK)] as Array[Dictionary], 7, 0, func(_at: Vector3, along: float, _high: float) -> Color: return (_s["belly"] as Color).lerp(tint, smoothstep(0.7, 1.0, along)))
	_skin.loft([_ring(knee, thin * 1.3, thin * 1.3, Vector3.BACK), _ring(foot + Vector3(0, thin, 0), thin, thin, Vector3.BACK)] as Array[Dictionary], 5, 0, func(_at: Vector3, _along: float, _high: float) -> Color: return tint)
	var toe := maxf(0.020, broad * 0.50)
	for turn: float in [-0.5, 0.0, 0.5, PI]:
		var way := Vector3(sin(turn), 0, -cos(turn)) * toe * (0.45 if turn > 2.0 else 1.0)
		_skin.loft([_ring(foot + Vector3(0, thin, 0), thin, thin), _ring(foot + way + Vector3(0, thin * 0.4, 0), thin * 0.6, thin * 0.5)] as Array[Dictionary], 4, 0, func(_at: Vector3, _along: float, _high: float) -> Color: return tint)
	if _s["web"]:
		_skin.loft([_ring(foot + Vector3(0, thin * 0.5, 0), thin, thin * 0.4), _ring(foot + Vector3(0, thin * 0.4, -toe * 0.8), toe * 0.42, thin * 0.3)] as Array[Dictionary], 6, 0, func(_at: Vector3, _along: float, _high: float) -> Color: return tint.darkened(0.1))


## From the shoulder or the wrist out along +x. A soaring bird has its last feathers spread like fingers.
func _wing(last: bool) -> void:
	var span: float = float(_s["span"]) * (0.54 if last else 0.46)
	var deep: float = _s["deep"]
	var thick := deep * 0.055
	var rows: Array = [[-0.04, 0.80, 0.30], [0.35, 0.98, 0.42], [0.75, 1.0, 0.46], [1.02, 0.98, 0.44]] if not last else ([[-0.02, 0.98, 0.44], [0.35, 0.88, 0.40], [0.62, 0.66, 0.30]] if _s["fingers"] else [[-0.02, 0.98, 0.44], [0.35, 0.80, 0.42], [0.70, 0.50, 0.40], [0.94, 0.22, 0.40], [1.0, 0.06, 0.40]])
	var rings: Array[Dictionary] = []
	for row: Array in rows:
		# The front edge is all but straight; the feathers behind it are not.
		rings.append(_ring(Vector3(span * row[0], 0, deep * (float(row[2]) - 0.28)), thick * (1.1 - 0.5 * float(row[0]) if last else 1.2), deep * float(row[1]) * 0.5, Vector3.BACK))
	_skin.loft(rings, 8, 0, func(at: Vector3, along: float, high: float) -> Color:
		var tint: Color = (_s["wing"] as Color).lerp(_s["tip"], smoothstep(-0.1, 0.8, high) * 0.8 if not last else clampf(smoothstep(-0.2, 0.7, high) + along * (1.0 if not _s["fingers"] else 0.4), 0.0, 1.0))
		return tint.darkened(0.14 * maxf(0.0, sin(at.x / deep * 26.0)) * smoothstep(-0.2, 0.4, high)))
	if last and _s["fingers"]:
		for i in 5:
			var part := i / 4.0
			var from := Vector3(span * 0.56, 0, deep * lerpf(-0.20, 0.26, part))
			var way := Vector3(span * lerpf(0.44, 0.24, part), 0, deep * lerpf(-0.02, 0.34, part))
			_skin.loft([_ring(from, thick * 0.6, deep * 0.075, Vector3.BACK), _ring(from + way * 0.6, thick * 0.5, deep * 0.070, Vector3.BACK), _ring(from + way, thick * 0.2, deep * 0.020, Vector3.BACK)] as Array[Dictionary], 5, 0, func(_at: Vector3, _along: float, _high: float) -> Color: return (_s["tip"] as Color).darkened(0.25))
