class_name WorldShapes
extends RefCounted
## The meshes of the wilderness and the roadside, with one shared material. What grows and lies
## there is drawn by plant_shapes.gd, in a few variants each; the roadside things are here. Only
## a client that draws ever asks for them.

const PINE := Color("2f7a48")
const PINE_LIGHT := Color("3f9455")
const BARK := Color("7a4f33")
const LEAF := Color("5fa838")
const LEAF_LIGHT := Color("7cc044")
const CACTUS := Color("4c8f4f")
const SAGE := Color("9aa65a")
const STONE := Color("83858c")
const RED_STONE := Color("b9532f")
const TIMBER := Color("8a6243")
const STEEL := Color("c3c9cf")
const SIGN := Color("1f8a55")
const CREAM := Color("f4efe0")

const KINDS: Array[StringName] = [&"pine", &"pine_far", &"oak", &"oak_far", &"cactus", &"bush", &"sage", &"rock", &"red_rock", &"tuft", &"pole", &"rail", &"fence", &"sign"]

const TONES := 4
const LEAF_TOP := 0.75  # The alpha of the warmest tone. Whatever is no leaf has 1.

static var _made: Dictionary[StringName, Mesh] = {}
static var _arrays: Dictionary[Array, Array] = {}
static var _paint: StandardMaterial3D
static var _close_paint: ShaderMaterial
static var _close: Dictionary[Array, ArrayMesh] = {}
static var _foliage: ShaderMaterial
static var _tones: Dictionary[Array, Array] = {}


static func paint() -> StandardMaterial3D:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.vertex_color_use_as_albedo = true
		_paint.vertex_color_is_srgb = true
		_paint.roughness = 1.0
		_paint.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return _paint


## The same paint for whole tiles of plants, with stepped leaves by day. It leaves out whatever
## close_plants.gd shows in full.
static func foliage() -> ShaderMaterial:
	if _foliage == null:
		_foliage = ShaderMaterial.new()
		_foliage.shader = load("res://scripts/world_gen/world_foliage.gdshader")
	return _foliage


static func mesh(id: StringName) -> Mesh:
	if not _made.has(id):
		if PlantShapes.VARIANTS.has(id):
			var plant := ArrayMesh.new()
			plant.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays(id))
			plant.surface_set_material(0, foliage())
			_made[id] = plant
			return plant
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_draw(tool, id)
		tool.set_material(paint())
		_made[id] = tool.commit()
	return _made[id]


## The corners, normals, colours and order of a shape, with no corner in it twice. A leaf has an
## alpha under 1. Safe on a worker thread once warm_up() has been called.
static func arrays(id: StringName, variant := 0) -> Array:
	var key := [id, variant]
	if not _arrays.has(key):
		if PlantShapes.VARIANTS.has(id):
			_arrays[key] = PlantShapes.mid(id, variant)
		else:
			var tool := SurfaceTool.new()
			tool.create_from(mesh(id), 0)
			tool.index()
			_arrays[key] = tool.commit_to_arrays()
	return _arrays[key]


## The colours of a shape for one of TONES plants, with the tone of its leaves in alpha. As safe as arrays().
static func toned(id: StringName, tone: int, variant := 0) -> PackedColorArray:
	var key := [id, variant]
	if not _tones.has(key):
		var made: Array[PackedColorArray] = []
		for k in TONES:
			var tints: PackedColorArray = arrays(id, variant)[Mesh.ARRAY_COLOR].duplicate()
			for i in tints.size():
				if tints[i].a < 1.0:
					tints[i].a = LEAF_TOP * k / (TONES - 1)
			made.append(tints)
		_tones[key] = made
	return _tones[key][tone]


## Like foliage(), for the plants that close_plants.gd draws one by one.
static func close_foliage() -> ShaderMaterial:
	if _close_paint == null:
		_close_paint = foliage().duplicate()
		_close_paint.set_shader_parameter(&"whole", 1.0)
	return _close_paint


## A plant in full, as it stands near the camera.
static func close(id: StringName, variant: int) -> ArrayMesh:
	var key := [id, variant]
	if not _close.has(key):
		var made := ArrayMesh.new()
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, PlantShapes.close(id, variant))
		made.surface_set_material(0, close_foliage())
		_close[key] = made
	return _close[key]


static func warm_up() -> void:
	for id in KINDS:
		for variant: int in PlantShapes.VARIANTS.get(id, 1):
			toned(id, 0, variant)


## Let go of the shared meshes, so nothing outlives the renderer at exit.
static func clear() -> void:
	_made.clear()
	_arrays.clear()
	_tones.clear()
	_paint = null
	_foliage = null
	_close_paint = null
	_close.clear()


static func _draw(tool: SurfaceTool, id: StringName) -> void:
	match id:
		&"pole":
			_turn(tool, [Vector2(0.17, -1.0), Vector2(0.13, 9.0)], 6, TIMBER)
			_box(tool, Vector3(0, 8.3, 0), Vector3(2.4, 0.16, 0.16), TIMBER)
			for x: float in [-1.05, 0.0, 1.05]:
				_box(tool, Vector3(x, 8.5, 0), Vector3(0.1, 0.24, 0.1), CREAM)
		&"rail":
			# One step of guardrail, along z.
			_box(tool, Vector3(0, 0.66, 0), Vector3(0.09, 0.34, 1.0), STEEL)
			_box(tool, Vector3(0.1, 0.2, 0), Vector3(0.14, 1.3, 0.02), TIMBER)
			_box(tool, Vector3(0.1, 0.2, 0.49), Vector3(0.14, 1.3, 0.02), TIMBER)
		&"fence":
			_box(tool, Vector3(0, 0.45, 0), Vector3(0.14, 1.7, 0.018), TIMBER)
			_box(tool, Vector3(0, 0.5, 0), Vector3(0.06, 0.13, 1.0), CREAM)
			_box(tool, Vector3(0, 1.05, 0), Vector3(0.06, 0.13, 1.0), CREAM)
		&"sign":
			for x: float in [-0.9, 0.9]:
				_box(tool, Vector3(x, 1.0, 0), Vector3(0.12, 3.6, 0.12), STEEL)
			_box(tool, Vector3(0, 2.7, 0.08), Vector3(3.0, 1.5, 0.08), CREAM)
			_box(tool, Vector3(0, 2.7, 0.11), Vector3(2.8, 1.3, 0.08), SIGN)
			_box(tool, Vector3(-0.2, 2.95, 0.15), Vector3(1.8, 0.2, 0.04), CREAM)
			_box(tool, Vector3(-0.45, 2.5, 0.15), Vector3(1.3, 0.2, 0.04), CREAM)


## A profile of (radius, height) turned around y.
static func _turn(tool: SurfaceTool, profile: Array[Vector2], sides: int, tint: Color, at := Vector3.ZERO) -> void:
	for i in profile.size() - 1:
		var a := profile[i]
		var b := profile[i + 1]
		for k in sides:
			var from := TAU * k / sides
			var to := TAU * (k + 1) / sides
			var spots: Array[Vector3] = [
				Vector3(cos(from) * a.x, a.y, sin(from) * a.x), Vector3(cos(from) * b.x, b.y, sin(from) * b.x),
				Vector3(cos(to) * b.x, b.y, sin(to) * b.x), Vector3(cos(to) * a.x, a.y, sin(to) * a.x)]
			_face(tool, spots, tint, at)


static func _box(tool: SurfaceTool, at: Vector3, size: Vector3, tint: Color) -> void:
	for axis in 3:
		for way: float in [-1.0, 1.0]:
			var out := Vector3.ZERO
			out[axis] = way * 0.5
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 0.5
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = 0.5 * way
			_face(tool, [(out - u - v) * size, (out + u - v) * size, (out + u + v) * size, (out - u + v) * size], tint, at)


## Four corners, anticlockwise from outside. Godot's front faces wind the other way.
static func _face(tool: SurfaceTool, spots: Array[Vector3], tint: Color, at: Vector3) -> void:
	var normal := (spots[1] - spots[0]).cross(spots[2] - spots[0])
	if normal.length_squared() < 1e-9:
		normal = (spots[2] - spots[0]).cross(spots[3] - spots[0])
	normal = normal.normalized()
	for k: int in [0, 2, 1, 0, 3, 2]:
		tool.set_color(tint)
		tool.set_normal(normal)
		tool.add_vertex(spots[k] + at)
