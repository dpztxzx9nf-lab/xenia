extends RefCounted
## What each fish looks like, cut from a few measures: how high, how deep and how wide its body is
## from nose to tail, and which fins it has. Every mesh is one metre long with its nose at -z, so a
## fish is only scaled to its size. The colours and their pattern come from fish_catalog.gd.

const Catalog := preload("res://scripts/fishing/fish_catalog.gd")
const COAT := preload("res://scripts/fishing/fish.gdshader")
const PATTERNS: Array[String] = ["plain", "spots", "bars", "stripe", "lines", "mottled", "pale", "tiger", "rainbow", "scales", "eyespot", "scutes"]

const ROUND := 16  # Corners of a section,
const ROWS := 26  # and sections of a body.

## `body` has [along, up, down, to each side], all in lengths of the fish. `sharp` below 2 makes the
## section a diamond. Fins on the back and the belly are [from, to, height, rake, shape], where the
## shape is "sail", "spiky", "low" or "blade". `tail` is [shape, height, how deep it is cut].
const BUILDS := {
	"trout": {"body": [[0.0, 0.012, 0.012, 0.010], [0.05, 0.045, 0.042, 0.032], [0.18, 0.092, 0.092, 0.058], [0.38, 0.112, 0.115, 0.064], [0.6, 0.088, 0.088, 0.048], [0.8, 0.045, 0.045, 0.024], [0.88, 0.040, 0.040, 0.016]],
		"back": [[0.42, 0.56, 0.085, 0.05, "sail"], [0.75, 0.78, 0.035, 0.03, "low"]], "under": [[0.70, 0.80, 0.075, 0.04, "sail"]], "tail": ["cut", 0.21, 0.18], "side": [0.24, 0.10], "hip": [0.52, 0.075]},
	"salmon": {"body": [[0.0, 0.010, 0.012, 0.009], [0.06, 0.045, 0.045, 0.034], [0.2, 0.098, 0.095, 0.062], [0.4, 0.122, 0.118, 0.070], [0.62, 0.090, 0.092, 0.052], [0.82, 0.042, 0.042, 0.022], [0.89, 0.040, 0.040, 0.015]],
		"back": [[0.44, 0.56, 0.080, 0.05, "sail"], [0.76, 0.79, 0.032, 0.03, "low"]], "under": [[0.70, 0.82, 0.075, 0.04, "sail"]], "tail": ["cut", 0.23, 0.28], "side": [0.24, 0.10], "hip": [0.54, 0.07]},
	"grayling": {"body": [[0.0, 0.010, 0.010, 0.008], [0.05, 0.036, 0.036, 0.028], [0.2, 0.090, 0.082, 0.050], [0.38, 0.110, 0.100, 0.056], [0.6, 0.082, 0.080, 0.044], [0.82, 0.040, 0.040, 0.020], [0.88, 0.036, 0.036, 0.014]],
		"back": [[0.30, 0.58, 0.19, 0.10, "sail"], [0.76, 0.79, 0.03, 0.03, "low"]], "under": [[0.70, 0.79, 0.07, 0.04, "sail"]], "tail": ["fork", 0.22, 0.45], "side": [0.23, 0.09], "hip": [0.50, 0.09]},
	"bass": {"body": [[0.0, 0.014, 0.022, 0.014], [0.05, 0.055, 0.058, 0.042], [0.18, 0.118, 0.108, 0.070], [0.36, 0.150, 0.132, 0.076], [0.58, 0.115, 0.108, 0.056], [0.8, 0.055, 0.052, 0.026], [0.88, 0.048, 0.048, 0.016]],
		"back": [[0.30, 0.50, 0.075, 0.02, "spiky"], [0.52, 0.70, 0.095, 0.05, "sail"]], "under": [[0.62, 0.74, 0.085, 0.04, "sail"]], "tail": ["cut", 0.22, 0.22], "side": [0.25, 0.12], "hip": [0.32, 0.09]},
	"panfish": {"body": [[0.0, 0.016, 0.018, 0.012], [0.05, 0.070, 0.062, 0.036], [0.18, 0.165, 0.150, 0.060], [0.38, 0.225, 0.205, 0.066], [0.6, 0.170, 0.160, 0.046], [0.78, 0.070, 0.066, 0.024], [0.86, 0.056, 0.056, 0.014]],
		"back": [[0.30, 0.52, 0.090, 0.03, "spiky"], [0.52, 0.74, 0.125, 0.07, "sail"]], "under": [[0.54, 0.74, 0.115, 0.07, "sail"]], "tail": ["cut", 0.25, 0.2], "side": [0.27, 0.16], "hip": [0.34, 0.12]},
	"pike_perch": {"body": [[0.0, 0.010, 0.014, 0.012], [0.07, 0.042, 0.042, 0.036], [0.2, 0.078, 0.075, 0.056], [0.38, 0.098, 0.090, 0.060], [0.6, 0.078, 0.074, 0.046], [0.8, 0.042, 0.040, 0.024], [0.88, 0.036, 0.036, 0.015]],
		"back": [[0.28, 0.48, 0.100, 0.02, "spiky"], [0.54, 0.74, 0.080, 0.04, "sail"]], "under": [[0.60, 0.72, 0.075, 0.04, "sail"]], "tail": ["fork", 0.20, 0.35], "side": [0.24, 0.10], "hip": [0.30, 0.09]},
	"pike": {"body": [[0.0, 0.008, 0.012, 0.018], [0.08, 0.022, 0.026, 0.030], [0.17, 0.056, 0.052, 0.042], [0.4, 0.078, 0.076, 0.050], [0.66, 0.074, 0.072, 0.046], [0.82, 0.036, 0.036, 0.022], [0.88, 0.034, 0.034, 0.014]],
		"back": [[0.70, 0.82, 0.095, 0.05, "sail"]], "under": [[0.71, 0.82, 0.090, 0.05, "sail"]], "tail": ["fork", 0.21, 0.35], "side": [0.24, 0.08], "hip": [0.50, 0.08]},
	"catfish": {"body": [[0.0, 0.016, 0.020, 0.050], [0.05, 0.048, 0.042, 0.080], [0.16, 0.090, 0.072, 0.092], [0.32, 0.105, 0.100, 0.080], [0.55, 0.078, 0.080, 0.054], [0.8, 0.044, 0.044, 0.026], [0.88, 0.040, 0.040, 0.016]],
		"back": [[0.27, 0.36, 0.115, 0.05, "blade"], [0.74, 0.79, 0.045, 0.04, "low"]], "under": [[0.58, 0.80, 0.075, 0.03, "sail"]], "tail": ["fork", 0.22, 0.4], "side": [0.20, 0.13], "hip": [0.52, 0.07], "whiskers": 0.17},
	"carp": {"body": [[0.0, 0.016, 0.020, 0.018], [0.05, 0.058, 0.050, 0.044], [0.18, 0.128, 0.100, 0.072], [0.38, 0.165, 0.125, 0.084], [0.6, 0.120, 0.100, 0.064], [0.8, 0.056, 0.054, 0.030], [0.88, 0.052, 0.052, 0.018]],
		"back": [[0.36, 0.72, 0.090, 0.05, "blade"]], "under": [[0.70, 0.79, 0.085, 0.05, "sail"]], "tail": ["fork", 0.25, 0.45], "side": [0.25, 0.11], "hip": [0.42, 0.10], "whiskers": 0.035},
	"gar": {"body": [[0.0, 0.006, 0.006, 0.010], [0.10, 0.010, 0.010, 0.012], [0.19, 0.018, 0.018, 0.018], [0.26, 0.042, 0.040, 0.036], [0.5, 0.054, 0.052, 0.046], [0.78, 0.044, 0.044, 0.034], [0.90, 0.032, 0.032, 0.018]],
		"back": [[0.79, 0.86, 0.070, 0.05, "sail"]], "under": [[0.76, 0.84, 0.070, 0.05, "sail"]], "tail": ["round", 0.15, 0.0], "side": [0.29, 0.06], "hip": [0.54, 0.05]},
	"eel": {"body": [[0.0, 0.008, 0.008, 0.008], [0.04, 0.020, 0.018, 0.016], [0.14, 0.030, 0.030, 0.024], [0.4, 0.032, 0.034, 0.026], [0.7, 0.026, 0.026, 0.018], [0.92, 0.012, 0.012, 0.008], [0.98, 0.004, 0.004, 0.003]],
		"back": [[0.30, 0.985, 0.022, 0.01, "blade"]], "under": [[0.42, 0.985, 0.020, 0.01, "blade"]], "tail": ["none", 0.0, 0.0], "side": [0.15, 0.04], "hip": []},
	"sturgeon": {"body": [[0.0, 0.008, 0.006, 0.012], [0.09, 0.034, 0.018, 0.036], [0.2, 0.066, 0.050, 0.054], [0.38, 0.082, 0.066, 0.064], [0.62, 0.058, 0.048, 0.044], [0.82, 0.026, 0.024, 0.020], [0.92, 0.022, 0.016, 0.010]],
		"back": [[0.70, 0.79, 0.070, 0.06, "sail"]], "under": [[0.74, 0.80, 0.055, 0.05, "sail"]], "tail": ["shark", 0.24, 0.5], "side": [0.24, 0.11], "hip": [0.64, 0.06], "whiskers": 0.04, "sharp": 1.5},
	"flat": {"body": [[0.0, 0.010, 0.008, 0.020], [0.05, 0.022, 0.014, 0.070], [0.2, 0.040, 0.020, 0.160], [0.42, 0.046, 0.022, 0.205], [0.66, 0.034, 0.018, 0.145], [0.82, 0.018, 0.012, 0.050], [0.87, 0.014, 0.012, 0.040]],
		"back": [], "under": [], "tail": ["flat", 0.17, 0.0], "side": [], "hip": [], "skirt": 0.055, "sharp": 1.7},
	"ray": {"body": [[0.0, 0.020, 0.014, 0.060], [0.06, 0.044, 0.024, 0.120], [0.18, 0.062, 0.028, 0.300], [0.32, 0.060, 0.026, 0.560], [0.44, 0.044, 0.020, 0.360], [0.54, 0.026, 0.014, 0.120], [0.60, 0.012, 0.010, 0.020]],
		"back": [[0.56, 0.62, 0.040, 0.03, "sail"]], "under": [], "tail": ["whip", 0.0, 0.0], "side": [], "hip": [], "sharp": 1.0},
	"herring": {"body": [[0.0, 0.010, 0.012, 0.007], [0.05, 0.040, 0.042, 0.024], [0.2, 0.082, 0.098, 0.040], [0.42, 0.095, 0.125, 0.044], [0.64, 0.070, 0.084, 0.032], [0.8, 0.036, 0.036, 0.018], [0.86, 0.030, 0.030, 0.011]],
		"back": [[0.42, 0.54, 0.080, 0.06, "sail"]], "under": [[0.70, 0.80, 0.035, 0.03, "low"]], "tail": ["fork", 0.24, 0.6], "side": [0.23, 0.08], "hip": [0.50, 0.05]},
	"mackerel": {"body": [[0.0, 0.006, 0.008, 0.006], [0.06, 0.036, 0.038, 0.028], [0.22, 0.076, 0.078, 0.054], [0.42, 0.090, 0.092, 0.060], [0.64, 0.062, 0.062, 0.040], [0.82, 0.022, 0.022, 0.018], [0.89, 0.014, 0.014, 0.012]],
		"back": [[0.32, 0.45, 0.080, 0.06, "spiky"], [0.58, 0.66, 0.045, 0.04, "sail"], [0.70, 0.82, 0.018, 0.02, "spiky"]], "under": [[0.60, 0.67, 0.045, 0.04, "sail"], [0.70, 0.82, 0.018, 0.02, "spiky"]], "tail": ["fork", 0.24, 0.72], "side": [0.24, 0.08], "hip": [0.30, 0.05]},
	"cod": {"body": [[0.0, 0.014, 0.018, 0.016], [0.06, 0.058, 0.056, 0.046], [0.2, 0.108, 0.112, 0.070], [0.38, 0.118, 0.130, 0.072], [0.6, 0.078, 0.076, 0.048], [0.8, 0.034, 0.034, 0.024], [0.88, 0.028, 0.028, 0.014]],
		"back": [[0.28, 0.40, 0.095, 0.05, "sail"], [0.43, 0.59, 0.085, 0.06, "sail"], [0.63, 0.77, 0.070, 0.05, "sail"]], "under": [[0.46, 0.60, 0.075, 0.05, "sail"], [0.63, 0.76, 0.065, 0.05, "sail"]], "tail": ["cut", 0.17, 0.08], "side": [0.24, 0.10], "hip": [0.24, 0.08], "whiskers": 0.04},
	"tuna": {"body": [[0.0, 0.006, 0.008, 0.006], [0.07, 0.058, 0.055, 0.044], [0.22, 0.118, 0.115, 0.086], [0.4, 0.138, 0.136, 0.100], [0.62, 0.092, 0.092, 0.062], [0.82, 0.026, 0.026, 0.026], [0.9, 0.014, 0.014, 0.018]],
		"back": [[0.30, 0.46, 0.085, 0.07, "spiky"], [0.50, 0.57, 0.130, 0.12, "blade"], [0.62, 0.84, 0.020, 0.02, "spiky"]], "under": [[0.54, 0.61, 0.125, 0.12, "blade"], [0.64, 0.84, 0.020, 0.02, "spiky"]], "tail": ["moon", 0.34, 0.8], "side": [0.27, 0.18], "hip": [0.31, 0.06]},
	"mahi": {"body": [[0.0, 0.050, 0.020, 0.014], [0.03, 0.105, 0.040, 0.026], [0.12, 0.132, 0.075, 0.042], [0.32, 0.112, 0.092, 0.048], [0.6, 0.070, 0.066, 0.034], [0.8, 0.030, 0.030, 0.018], [0.88, 0.022, 0.022, 0.012]],
		"back": [[0.07, 0.80, 0.090, 0.05, "blade"]], "under": [[0.48, 0.80, 0.050, 0.03, "blade"]], "tail": ["moon", 0.30, 0.85], "side": [0.20, 0.13], "hip": [0.22, 0.09]},
	"shark": {"body": [[0.0, 0.006, 0.006, 0.008], [0.08, 0.046, 0.036, 0.042], [0.24, 0.092, 0.084, 0.080], [0.42, 0.102, 0.096, 0.086], [0.64, 0.064, 0.062, 0.054], [0.82, 0.028, 0.026, 0.028], [0.9, 0.018, 0.016, 0.022]],
		"back": [[0.38, 0.49, 0.135, 0.08, "sail"], [0.74, 0.77, 0.022, 0.03, "low"]], "under": [[0.75, 0.78, 0.022, 0.03, "low"]], "tail": ["shark", 0.32, 0.7], "side": [0.31, 0.20], "hip": [0.62, 0.05], "gills": true},
}

static var _meshes: Dictionary[String, Mesh] = {}
static var _coats: Dictionary[String, ShaderMaterial] = {}


## A fish of this kind and weight, to be put wherever. Its middle is at the origin.
static func fish(id: String, kilos: float, infected := false) -> MeshInstance3D:
	var made := MeshInstance3D.new()
	made.name = "Fish"
	made.mesh = mesh(id)
	made.material_override = coat(id, infected)
	made.scale = Vector3.ONE * Catalog.length_of(id, kilos)
	made.visibility_range_end = 90.0
	return made


## How it moves: how hard and how fast it beats its tail, and how it bends to one side.
static func move(made: MeshInstance3D, swim: float, beat := 9.0, curl := 0.0) -> void:
	made.set_instance_shader_parameter(&"swim", swim)
	made.set_instance_shader_parameter(&"beat", beat)
	made.set_instance_shader_parameter(&"curl", curl)


static func coat(id: String, infected := false) -> ShaderMaterial:
	var key := id + ("!" if infected else "")
	if not _coats.has(key):
		var row: Dictionary = Catalog.FISH[id]
		var paint: Array = row["coat"]
		var made := ShaderMaterial.new()
		made.shader = COAT
		for i in 5:
			made.set_shader_parameter(["back", "flank", "belly", "marks", "fins"][i], Color(paint[i]))
		made.set_shader_parameter("pattern", PATTERNS.find(paint[5]))
		made.set_shader_parameter("sick", 1.0 if infected else 0.0)
		made.set_shader_parameter("ratio", 0.5 / maxf(_tallest(row["build"]) * float(row["deep"]), 0.03))
		_coats[key] = made
	return _coats[key]


static func mesh(id: String) -> Mesh:
	var row: Dictionary = Catalog.FISH[id]
	var key := "%s %.2f" % [row["build"], row["deep"]]
	if not _meshes.has(key):
		_meshes[key] = _cut(BUILDS[row["build"]], row["deep"])
	return _meshes[key]


## Half of how high it is at most, or of how wide if that is more.
static func _tallest(build: String) -> float:
	var most := 0.0
	for row: Array in BUILDS[build]["body"]:
		most = maxf(most, maxf((float(row[1]) + float(row[2])) * 0.5, float(row[3])))
	return most


## How wide it looks from above, as a share of its length.
static func across(id: String) -> float:
	var most := 0.0
	for row: Array in BUILDS[Catalog.FISH[id]["build"]]["body"]:
		most = maxf(most, float(row[3]))
	return most * 2.0


# Cutting

static func _at(rows: Array, t: float) -> Vector3:
	var i := 0
	while i < rows.size() - 2 and t > rows[i + 1][0]:
		i += 1
	var part := clampf((t - float(rows[i][0])) / (float(rows[i + 1][0]) - float(rows[i][0])), 0.0, 1.0)
	var out := Vector3.ZERO
	for k in 3:
		var before: float = rows[maxi(i - 1, 0)][k + 1]
		var after: float = rows[mini(i + 2, rows.size() - 1)][k + 1]
		out[k] = maxf(cubic_interpolate(rows[i][k + 1], rows[i + 1][k + 1], before, after, part), 0.002)
	return out


static func _cut(plan: Dictionary, deep: float) -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: Array = plan["body"]
	var end: float = rows[-1][0]
	_body(tool, rows, end, deep, plan.get("sharp", 2.0))
	for fin: Array in plan["back"]:
		_fin(tool, rows, fin, deep, 1.0)
	for fin: Array in plan["under"]:
		_fin(tool, rows, fin, deep, -1.0)
	_tail(tool, plan["tail"], end, _at(rows, end) * Vector3(deep, deep, 1.0))
	if plan["side"]:
		_paddles(tool, rows, plan["side"][0], plan["side"][1], deep, 0.35, 0.55)
	if plan["hip"]:
		_paddles(tool, rows, plan["hip"][0], plan["hip"][1], deep, 0.88, 1.05)
	if plan.has("skirt"):
		_skirt(tool, rows, plan["skirt"])
	if plan.has("whiskers"):
		_whiskers(tool, rows, plan["whiskers"])
	_eyes(tool, rows, deep, plan)
	return tool.commit()


static func _body(tool: SurfaceTool, rows: Array, end: float, deep: float, sharp: float) -> void:
	var rings: Array[PackedVector3Array] = []
	for i in ROWS + 1:
		var t := end * pow(float(i) / ROWS, 1.18)
		var size := _at(rows, t)
		var ring := PackedVector3Array()
		for k in ROUND + 1:
			var turn := TAU * k / ROUND
			var x := sin(turn)
			var y := cos(turn)
			var bent := Vector2(signf(x) * pow(absf(x), 2.0 / sharp), signf(y) * pow(absf(y), 2.0 / sharp))
			ring.append(Vector3(bent.x * size.z, bent.y * (size.x if y > 0.0 else size.y) * deep, t - 0.5))
		rings.append(ring)
	for i in ROWS:
		for k in ROUND:
			var spots := [[i, k], [i + 1, k + 1], [i, k + 1], [i, k], [i + 1, k], [i + 1, k + 1]]
			for spot: Array in spots:
				var a: int = spot[0]
				var b: int = spot[1]
				var here := rings[a][b]
				var along := rings[mini(a + 1, ROWS)][b] - rings[maxi(a - 1, 0)][b]
				var round_ := rings[a][(b + 1) % ROUND] - rings[a][(b - 1 + ROUND) % ROUND]
				_put(tool, here, along.cross(round_).normalized() * -1.0, Vector2(here.z + 0.5, _down(b)), Color(0, 0, 0))
	# The nose is closed with a cap.
	for k in ROUND:
		for spot: Vector3 in [rings[0][k + 1], rings[0][k], Vector3(0, (rings[0][0].y + rings[0][ROUND / 2].y) * 0.5, -0.504)]:
			_put(tool, spot, Vector3.FORWARD, Vector2(0.0, 0.5), Color(0, 0, 0))


## 0 at the back and 1 at the belly, on both sides.
static func _down(k: int) -> float:
	var part := float(k) / ROUND
	return part * 2.0 if part <= 0.5 else 2.0 - part * 2.0


static func _put(tool: SurfaceTool, at: Vector3, out: Vector3, uv: Vector2, part: Color) -> void:
	tool.set_normal(out if out.is_finite() and out != Vector3.ZERO else Vector3.UP)
	tool.set_uv(uv)
	tool.set_color(part)
	tool.add_vertex(at)


const FIN := Color(1, 0, 0)


## A web between two edges that have the same number of points.
static func _web(tool: SurfaceTool, foot: PackedVector3Array, tip: PackedVector3Array, out: Vector3) -> void:
	for i in foot.size() - 1:
		var u := float(i) / (foot.size() - 1)
		var v := float(i + 1) / (foot.size() - 1)
		for spot: Array in [[foot[i], u, 0.0], [tip[i], u, 1.0], [tip[i + 1], v, 1.0], [foot[i], u, 0.0], [tip[i + 1], v, 1.0], [foot[i + 1], v, 0.0]]:
			# The rays run from the foot to the tip, so the stripes go by how far along the foot they are.
			_put(tool, spot[0], out, Vector2(float(spot[2]), float(spot[1])), FIN)


static func _fin(tool: SurfaceTool, rows: Array, fin: Array, deep: float, up: float) -> void:
	var foot := PackedVector3Array()
	var tip := PackedVector3Array()
	var steps := 14
	for i in steps + 1:
		var u := float(i) / steps
		var t := lerpf(fin[0], fin[1], u)
		var size := _at(rows, t)
		var skin := (size.x if up > 0.0 else size.y) * deep * 0.94
		var high := float(fin[2])
		match String(fin[4]):
			"sail":
				high *= pow(sin(PI * clampf(u * 0.62 + 0.14, 0.0, 1.0)), 0.8) * (1.0 - u * 0.55)
			"spiky":
				high *= sin(PI * clampf(u * 0.8 + 0.16, 0.0, 1.0)) * (0.72 if i % 2 else 1.0)
			"low":
				high *= sin(PI * clampf(u * 0.7 + 0.2, 0.0, 1.0))
			"blade":
				high *= (1.0 - 0.62 * smoothstep(0.0, 0.5, u)) * smoothstep(-0.12, 0.08, u)
		foot.append(Vector3(0, up * skin, t - 0.5))
		tip.append(Vector3(0, up * (skin + high), t - 0.5 + float(fin[3]) * high / maxf(float(fin[2]), 0.001)))
	_web(tool, foot, tip, Vector3.RIGHT)


static func _tail(tool: SurfaceTool, plan: Array, end: float, root: Vector3) -> void:
	var kind: String = plan[0]
	var high: float = plan[1]
	var cut: float = plan[2]
	var z := end - 0.5
	if kind == "none":
		return
	if kind == "whip":
		var foot := PackedVector3Array()
		var tip := PackedVector3Array()
		for i in 9:
			var u := i / 8.0
			foot.append(Vector3(0, 0.010 * (1.0 - u), lerpf(z - 0.03, 0.62, u)))
			tip.append(Vector3(0, -0.010 * (1.0 - u), lerpf(z - 0.03, 0.62, u)))
		_web(tool, foot, tip, Vector3.RIGHT)
		return
	var foot := PackedVector3Array()
	var tip := PackedVector3Array()
	var steps := 16
	for i in steps + 1:
		var v := lerpf(1.0, -1.0, float(i) / steps)
		var long := 0.5 - z
		match kind:
			"cut":
				long *= 1.0 - cut * (1.0 - v * v)
			"fork":
				long *= 1.0 - cut * (1.0 - absf(v))
			"moon":
				long *= 1.0 - cut * pow(1.0 - absf(v), 0.55)
			"round", "flat":
				long *= 0.72 + 0.28 * sqrt(maxf(1.0 - v * v, 0.0))
			"shark":
				long *= (1.0 - cut * (1.0 - absf(v))) if v > 0.0 else (0.86 - cut * (1.0 - absf(v)))
		var tall := v * high * 0.5 * (1.0 if kind != "shark" or v > 0.0 else 0.72)
		var low := v * root.x * 0.95
		foot.append(Vector3(0, low, z - 0.01) if kind != "flat" else Vector3(v * root.z * 0.95, 0, z - 0.01))
		tip.append(Vector3(0, tall, z + long) if kind != "flat" else Vector3(tall, 0, z + long))
	_web(tool, foot, tip, Vector3.UP if kind == "flat" else Vector3.RIGHT)


## A pair of fins on the sides. `down` says how far round the body they sit, and `droop` how they hang.
static func _paddles(tool: SurfaceTool, rows: Array, t: float, size: float, deep: float, down: float, droop: float) -> void:
	var body := _at(rows, t)
	for way: float in [-1.0, 1.0]:
		var turn := lerpf(0.0, PI, 0.28 + down * 0.6)
		var root := Vector3(sin(turn) * body.z * way * 0.92, cos(turn) * body.y * deep * 0.92, t - 0.5)
		var out := Vector3(way * cos(droop), -sin(droop), 0.95).normalized()
		var foot := PackedVector3Array()
		var tip := PackedVector3Array()
		for i in 8:
			var u := i / 7.0
			foot.append(root + Vector3(0, -size * 0.12 * (u - 0.5), size * 0.38 * u))
			tip.append(root + out * size * (1.0 - 0.45 * u) + Vector3(0, -size * 0.10 * u, size * 0.42 * u))
		_web(tool, foot, tip, Vector3(way * 0.8, 0.6, 0).normalized())


## The fins of a flatfish go all the way round it.
static func _skirt(tool: SurfaceTool, rows: Array, wide: float) -> void:
	for way: float in [-1.0, 1.0]:
		var foot := PackedVector3Array()
		var tip := PackedVector3Array()
		for i in 25:
			var u := i / 24.0
			var t := lerpf(0.09, 0.80, u)
			var side := _at(rows, t).z * 0.95
			foot.append(Vector3(way * side, 0.006, t - 0.5))
			tip.append(Vector3(way * (side + wide * pow(sin(PI * clampf(u * 0.96 + 0.02, 0.0, 1.0)), 0.6)), 0.0, t - 0.49))
		_web(tool, foot, tip, Vector3.UP)


static func _whiskers(tool: SurfaceTool, rows: Array, long: float) -> void:
	var size := _at(rows, 0.03)
	for way: float in [-1.0, 1.0]:
		for i in 2:
			var root := Vector3(way * size.z * (0.8 - i * 0.4), -size.y * (0.1 + i * 0.7), -0.475)
			var end := root + Vector3(way * (0.7 - i * 0.35), -0.35 - i * 0.3, 0.65).normalized() * long * (1.0 - i * 0.4)
			_web(tool, PackedVector3Array([root, root.lerp(end, 0.5) + Vector3(0, 0.12 * long, 0), end]),
				PackedVector3Array([root + Vector3(0, 0.006, 0), root.lerp(end, 0.5) + Vector3(0, 0.12 * long + 0.004, 0), end + Vector3(0, 0.001, 0)]), Vector3.RIGHT)


static func _eyes(tool: SurfaceTool, rows: Array, deep: float, plan: Dictionary) -> void:
	var flat: bool = plan.has("skirt")
	var t := 0.105 if not plan.has("whiskers") or plan["whiskers"] > 0.1 else 0.10
	if rows[1][0] >= 0.10:
		t = 0.23  # Behind a long beak.
	var size := _at(rows, t)
	var girth := clampf((size.x + size.y) * deep * 0.5 * 0.30, 0.008, 0.021)
	for way: float in [-1.0, 1.0]:
		var at := Vector3(way * size.z * 0.86, size.x * deep * 0.40, t - 0.5)
		var out := Vector3(way, 0.22, -0.12).normalized()
		if flat:
			at = Vector3(0.012 + way * 0.030, size.x * 0.92, t - 0.5 + way * 0.012)
			out = Vector3(way * 0.2, 1, -0.1).normalized()
		_ball(tool, at, girth, Color(0, 1, 0), out)
		_ball(tool, at + out * girth * 0.52, girth * 0.60, Color(0, 0, 1), out)


static func _ball(tool: SurfaceTool, at: Vector3, girth: float, part: Color, _out: Vector3) -> void:
	for i in 6:
		for k in 8:
			var spots := [[i, k], [i, k + 1], [i + 1, k + 1], [i, k], [i + 1, k + 1], [i + 1, k]]
			for spot: Array in spots:
				var up := PI * float(spot[0]) / 6.0
				var turn := TAU * float(spot[1]) / 8.0
				var way := Vector3(sin(up) * cos(turn), cos(up), sin(up) * sin(turn))
				_put(tool, at + way * girth, way, Vector2(0.1, 0.4), part)
