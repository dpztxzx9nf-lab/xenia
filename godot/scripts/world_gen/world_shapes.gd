class_name WorldShapes
extends RefCounted
## Bold little meshes for the wilderness and the roadside: a few turned profiles and
## boxes, flat colours, one shared material. Only a client that draws ever asks for them.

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

## What grows green, and so changes with the daylight. See world_foliage.gdshader.
const LEAVES: Array[Color] = [PINE, PINE_LIGHT, LEAF, LEAF_LIGHT, CACTUS, SAGE]
const TONES := 4
const LEAF_TOP := 0.75  # The alpha of the warmest tone. Whatever is no leaf has 1.

static var _made: Dictionary[StringName, Mesh] = {}
static var _arrays: Dictionary[StringName, Array] = {}
static var _paint: StandardMaterial3D
static var _foliage: ShaderMaterial
static var _tones: Dictionary[StringName, Array] = {}


static func paint() -> StandardMaterial3D:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.vertex_color_use_as_albedo = true
		_paint.vertex_color_is_srgb = true
		_paint.roughness = 1.0
		_paint.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return _paint


## The same paint for whole tiles of plants, with stepped leaves by day.
static func foliage() -> ShaderMaterial:
	if _foliage == null:
		_foliage = ShaderMaterial.new()
		_foliage.shader = load("res://scripts/world_gen/world_foliage.gdshader")
	return _foliage


static func mesh(id: StringName) -> Mesh:
	if not _made.has(id):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_draw(tool, id)
		tool.set_material(paint())
		_made[id] = tool.commit()
	return _made[id]


## The corners, normals, colours and order of a shape, with no corner in it twice. Safe on a worker
## thread once warm_up() has been called.
static func arrays(id: StringName) -> Array:
	if not _arrays.has(id):
		var tool := SurfaceTool.new()
		tool.create_from(mesh(id), 0)
		tool.index()
		_arrays[id] = tool.commit_to_arrays()
	return _arrays[id]


## The colours of a shape for one of TONES plants, with the tone of its leaves in alpha. As safe as arrays().
static func toned(id: StringName, tone: int) -> PackedColorArray:
	if not _tones.has(id):
		var leaves: Array[int] = []
		for leaf in LEAVES:
			leaves.append(leaf.to_rgba32())
		var made: Array[PackedColorArray] = []
		for k in TONES:
			var tints: PackedColorArray = arrays(id)[Mesh.ARRAY_COLOR].duplicate()
			for i in tints.size():
				if tints[i].to_rgba32() in leaves:
					tints[i].a = LEAF_TOP * k / (TONES - 1)
			made.append(tints)
		_tones[id] = made
	return _tones[id][tone]


static func warm_up() -> void:
	for id in KINDS:
		toned(id, 0)


## Let go of the shared meshes, so nothing outlives the renderer at exit.
static func clear() -> void:
	_made.clear()
	_arrays.clear()
	_tones.clear()
	_paint = null
	_foliage = null


static func _draw(tool: SurfaceTool, id: StringName) -> void:
	match id:
		&"pine":
			_turn(tool, [Vector2(0.28, -0.6), Vector2(0.2, 2.4)], 5, BARK)
			_turn(tool, [Vector2(0.4, 1.5), Vector2(2.3, 1.7), Vector2(0.6, 5.0)], 7, PINE)
			_turn(tool, [Vector2(0.4, 3.9), Vector2(1.75, 4.1), Vector2(0.4, 7.2)], 7, PINE)
			_turn(tool, [Vector2(0.3, 6.2), Vector2(1.2, 6.4), Vector2(0.0, 9.6)], 7, PINE_LIGHT)
		&"pine_far":
			_turn(tool, [Vector2(2.3, 0.6), Vector2(1.2, 5.0), Vector2(0.0, 9.6)], 5, PINE)
		&"oak":
			_turn(tool, [Vector2(0.4, -0.6), Vector2(0.24, 2.8)], 5, BARK)
			_turn(tool, [Vector2(0, 1.9), Vector2(2.1, 2.6), Vector2(2.7, 4.0), Vector2(1.9, 5.4), Vector2(0, 6.1)], 7, LEAF)
			_turn(tool, [Vector2(0, 4.4), Vector2(1.5, 5.0), Vector2(1.4, 6.3), Vector2(0, 7.0)], 6, LEAF_LIGHT, Vector3(0.7, 0, 0.4))
		&"oak_far":
			_turn(tool, [Vector2(0, 0.8), Vector2(2.6, 3.4), Vector2(1.6, 5.9), Vector2(0, 6.8)], 5, LEAF)
		&"cactus":
			_turn(tool, [Vector2(0.34, -0.4), Vector2(0.38, 4.2), Vector2(0.0, 4.7)], 6, CACTUS)
			_turn(tool, [Vector2(0.2, 2.2), Vector2(0.24, 3.6), Vector2(0.0, 3.9)], 5, CACTUS, Vector3(1.0, 0, 0))
			_turn(tool, [Vector2(0.2, 1.6), Vector2(0.24, 2.8), Vector2(0.0, 3.1)], 5, CACTUS, Vector3(-0.95, 0, 0))
			_box(tool, Vector3(0.55, 2.25, 0), Vector3(1.0, 0.34, 0.34), CACTUS)
			_box(tool, Vector3(-0.55, 1.65, 0), Vector3(0.95, 0.34, 0.34), CACTUS)
		&"bush":
			_turn(tool, [Vector2(0.5, -0.2), Vector2(0.95, 0.45), Vector2(0.55, 1.0), Vector2(0, 1.15)], 6, LEAF)
		&"sage":
			_turn(tool, [Vector2(0.25, -0.2), Vector2(0.8, 0.5), Vector2(0.5, 0.8), Vector2(0, 0.85)], 6, SAGE)
		&"rock":
			_turn(tool, [Vector2(1.0, -0.5), Vector2(1.15, 0.3), Vector2(0.7, 0.95), Vector2(0, 1.1)], 5, STONE)
		&"red_rock":
			_turn(tool, [Vector2(1.1, -0.5), Vector2(1.0, 0.6), Vector2(0.8, 1.2), Vector2(0, 1.3)], 5, RED_STONE)
		&"tuft":
			for k in 3:
				_turn(tool, [Vector2(0.09, -0.1), Vector2(0.0, 0.55 + 0.1 * k)], 3, LEAF_LIGHT, Vector3(0.16 * (k - 1), 0, 0.12 * (k % 2)))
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
