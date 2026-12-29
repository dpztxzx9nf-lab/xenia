extends Node3D
## Where a base would stand, drawn on the ground before it is planted: the line of the walls with
## the gate left open, the bays, the corners and the core. Green if it can go there, red if not.

const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Ground := preload("res://scripts/player_bases/player_base_ground.gd")
const Look := preload("res://scripts/player_bases/player_base_mesh.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

const GOOD := Color("3DDC97")
const BAD := Color("FF5A4A")
const CURTAIN := 1.5  # How high the line of the walls glows.
const STEPS := 14  # Along each side.

var _vis: MeshInstance3D
var _shown := []


func _init() -> void:
	name = "BasePreview"
	visible = false


func _ready() -> void:
	_vis = MeshInstance3D.new()
	_vis.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_vis.material_override = paint
	add_child(_vis)


func present(at: Vector3, yaw: float, good: bool) -> void:
	show()
	var now := [at.snappedf(0.1), snappedf(yaw, 0.02), good]
	if now == _shown:
		return
	_shown = now
	position = at
	rotation.y = yaw
	_vis.mesh = _draw(Ground.new(Places.field(), at, yaw), GOOD if good else BAD)


func _draw(ground: Ground, tint: Color) -> ArrayMesh:
	var spots := PackedVector3Array()
	var tints := PackedColorArray()
	var half := Catalog.COMPOUND
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI * 0.5)
		for k in STEPS:
			var ends: Array[Vector3] = []
			for n in 2:
				var at := turn * Vector3(lerpf(-half, half, float(k + n) / STEPS), 0, half)
				at.y = ground.height(at.x, at.z) + 0.05
				ends.append(at)
			var gate := side == 0 and absf(k + 0.5 - STEPS * 0.5) < 1.0
			_strip(spots, tints, ends, turn * Vector3(0, 0, -0.22), tint, 0.95)
			if not gate:
				_wall(spots, tints, ends, tint)
	for i in Catalog.BAYS:
		_square(spots, tints, ground, Catalog.bay_offset(i), Catalog.pad_half("", i).x, Catalog.bay_turn(i), tint)
	_square(spots, tints, ground, Vector3.ZERO, 0.9, PI * 0.25, tint)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = spots
	arrays[Mesh.ARRAY_COLOR] = tints
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _square(spots: PackedVector3Array, tints: PackedColorArray, ground: Ground, middle: Vector3, half: float, turn: float, tint: Color) -> void:
	var corners: Array[Vector3] = []
	for way: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var at := middle + Vector3(way.x * half, 0, way.y * half).rotated(Vector3.UP, turn)
		at.y = ground.height(at.x, at.z) + 0.07
		corners.append(at)
	_quad(spots, tints, corners, [0.2, 0.2, 0.2, 0.2], tint)
	for k in 4:
		var a := corners[k]
		var b := corners[(k + 1) % 4]
		_strip(spots, tints, [a, b] as Array[Vector3], (middle - (a + b) * 0.5).slide(Vector3.UP).normalized() * 0.1, tint, 0.9)


func _strip(spots: PackedVector3Array, tints: PackedColorArray, ends: Array[Vector3], wide: Vector3, tint: Color, strong: float) -> void:
	_quad(spots, tints, [ends[0], ends[1], ends[1] + wide, ends[0] + wide], [strong, strong, strong, strong], tint)


func _wall(spots: PackedVector3Array, tints: PackedColorArray, ends: Array[Vector3], tint: Color) -> void:
	_quad(spots, tints, [ends[0], ends[1], ends[1] + Vector3.UP * CURTAIN, ends[0] + Vector3.UP * CURTAIN], [0.5, 0.5, 0.0, 0.0], tint)


func _quad(spots: PackedVector3Array, tints: PackedColorArray, corners: Array[Vector3], strong: Array, tint: Color) -> void:
	for k: int in [0, 1, 2, 0, 2, 3]:
		spots.append(corners[k])
		tints.append(Color(tint, strong[k]))
