extends RefCounted
## Puts up one physical activity as a single painted mesh and a single solid body, so a whole
## firing range or rooftop course costs one draw and one body rather than one for every plank.

const Kit := preload("res://scripts/map_kit.gd")
const MeshKit := preload("res://scripts/mmo_arenas/arena_mesh.gd")

var kit := Kit.new()
var _shapes: Array[Array] = []  # [size, Transform3D]


## A painted box. Solid ones stop feet, wheels and rounds.
func block(at: Vector3, size: Vector3, tint: Color, solid := true, turn := Basis.IDENTITY) -> void:
	kit.box(at, size, tint, turn, 0.03)
	if solid:
		_shapes.append([size, Transform3D(turn, at)])


## Something solid that is drawn by something else.
func wall(at: Vector3, size: Vector3, turn := Basis.IDENTITY) -> void:
	_shapes.append([size, Transform3D(turn, at)])


## Posts, rails and sheeting between two points, with one wall behind all of it.
func fence(from: Vector3, to: Vector3, tall: float) -> void:
	var span := to - from
	var turn := Basis(Vector3.UP, atan2(span.x, span.z))
	var middle := (from + to) * 0.5
	var posts := maxi(2, ceili(span.length() / 3.0) + 1)
	for i in posts:
		kit.box(from.lerp(to, float(i) / (posts - 1)) + Vector3.UP * tall * 0.5, Vector3(0.12, tall, 0.12), MeshKit.STEEL_DARK, turn, 0.0)
	for y: float in [0.3, tall - 0.08]:
		kit.box(middle + Vector3.UP * y, Vector3(0.09, 0.09, span.length()), MeshKit.STEEL, turn, 0.0)
	kit.box(middle + Vector3.UP * tall * 0.5, Vector3(0.03, tall - 0.2, span.length()), Color("6D7985"), turn, 0.0)
	wall(middle + Vector3.UP * tall * 0.5, Vector3(0.12, tall, span.length()), turn)


## Everything so far, under `into`. The body says what it is made of for rounds and footsteps.
func commit(into: Node3D, surface: String, shadows := true) -> void:
	kit.commit(into, Kit.painted(), [] if shadows else ["main"])
	if _shapes.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "Solids"
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta(&"surface_material", surface)
	for row in _shapes:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = row[0]
		shape.shape = box
		shape.transform = row[1]
		body.add_child(shape)
	into.add_child(body)
	_shapes.clear()


## Lettering painted on a real board: it keeps its place, and whatever stands in front hides it.
static func lettering(into: Node3D, text: String, at: Vector3, turn: Basis, tall: float, tint: Color, far: float) -> Label3D:
	var sign := Label3D.new()
	sign.text = text
	sign.font_size = 72
	sign.pixel_size = tall / 72.0
	sign.outline_size = 0
	sign.modulate = tint
	sign.double_sided = false
	sign.transform = Transform3D(turn, at)
	sign.visibility_range_end = far
	into.add_child(sign)
	return sign
