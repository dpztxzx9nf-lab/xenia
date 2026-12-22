extends Node3D

## Builds solid, textured pieces and merges them into a few meshes, so a whole street
## costs a handful of draw calls. Everything is placed through `at`, the current frame.

const ART := "res://mockup_assets/open_world/"
const CHUNK := 48.0
## Metres that one repeat of each texture covers, and how shiny the surface is.
const SURFACES := {
	"asphalt": [4.0, 0.95], "concrete": [3.0, 0.92], "plaster": [3.0, 0.95], "brick": [1.8, 0.95],
	"boards": [1.6, 0.9], "sheet": [2.0, 0.62], "metal": [2.0, 0.5], "soil": [5.0, 1.0], "canvas": [1.0, 0.95],
	"flat": [1.0, 0.85], "glass": [1.0, 0.12], "glow": [1.0, 1.0],
}


class Batch:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var tints := PackedColorArray()
	var order := PackedInt32Array()


static var _materials: Dictionary = {}

var at := Transform3D.IDENTITY
var _batches: Dictionary = {}
var _bodies: Dictionary = {}


static func surface(kind: String) -> StandardMaterial3D:
	if _materials.has(kind):
		return _materials[kind]
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = SURFACES[kind][1]
	paint.metallic_specular = 0.25
	match kind:
		"glass":
			paint.metallic_specular = 0.8
		"glow":
			paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		"flat":
			pass
		_:
			paint.albedo_texture = load(ART + kind + "_albedo.webp")
			paint.normal_enabled = true
			paint.normal_texture = load(ART + kind + "_normal.webp")
			paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_materials[kind] = paint
	return paint


## Run `work` with everything placed relative to a spot and a turn around the vertical.
func within(spot: Vector3, yaw: float, work: Callable) -> void:
	var before := at
	at = at * Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), spot)
	work.call()
	at = before


func _batch(kind: String, spot: Vector3) -> Batch:
	var key := [kind, floori(spot.x / CHUNK), floori(spot.z / CHUNK)]
	if not _batches.has(key):
		_batches[key] = Batch.new()
	return _batches[key]


## Four corners, counter-clockwise from the lower left as seen from the front.
func quad(kind: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	a = at * a
	b = at * b
	c = at * c
	d = at * d
	var right := b - a
	if right.length_squared() < 0.000001:
		right = c - d
	right = right.normalized()
	var face := right.cross((d - a) if (d - a).length_squared() > 0.000001 else (c - b)).normalized()
	var rise := face.cross(right)
	var into := _batch(kind, (a + c) * 0.5)
	var first := into.points.size()
	var scale_uv: float = 1.0 / SURFACES[kind][0]
	# World-aligned coordinates keep courses of brick and boards level across pieces.
	for corner: Vector3 in [a, b, c, d]:
		into.points.append(corner)
		into.normals.append(face)
		into.tangents.append_array([right.x, right.y, right.z, 1.0])
		into.uvs.append(Vector2(corner.dot(right), -corner.dot(rise)) * scale_uv)
		into.tints.append(tint)
	into.order.append_array([first, first + 2, first + 1, first, first + 3, first + 2])


## A solid with four corners below and four above, both counter-clockwise from above,
## starting at the front left. Boxes, roofs and car bodies are all made from this.
func hull(kind: String, low: Array[Vector3], high: Array[Vector3], tint: Color, under := false) -> void:
	for i in 4:
		var j := (i + 1) % 4
		quad(kind, low[i], low[j], high[j], high[i], tint)
	quad(kind, high[0], high[1], high[2], high[3], tint)
	if under:
		quad(kind, low[3], low[2], low[1], low[0], tint)


static func ring(middle: Vector3, width: float, depth: float) -> Array[Vector3]:
	var x := width * 0.5
	var z := depth * 0.5
	return [middle + Vector3(-x, 0, z), middle + Vector3(x, 0, z), middle + Vector3(x, 0, -z), middle + Vector3(-x, 0, -z)]


func box(kind: String, middle: Vector3, size: Vector3, tint: Color, solid_too := false) -> void:
	var drop := Vector3(0, size.y * 0.5, 0)
	hull(kind, ring(middle - drop, size.x, size.z), ring(middle + drop, size.x, size.z), tint, middle.y - drop.y > 0.3)
	if solid_too:
		solid(middle, size)


## A box turned about its own middle.
func turned(kind: String, middle: Vector3, size: Vector3, turn: Vector3, tint: Color, solid_too := false) -> void:
	var before := at
	at = at * Transform3D(Basis.from_euler(turn * (PI / 180.0)), middle)
	var half := Vector3(0, size.y * 0.5, 0)
	hull(kind, ring(-half, size.x, size.z), ring(half, size.x, size.z), tint, true)
	if solid_too:
		solid(Vector3.ZERO, size)
	at = before


## Sides that lean in towards the top.
func taper(kind: String, foot: Vector3, low: Vector2, high: Vector2, height: float, tint: Color, shift := Vector2.ZERO) -> void:
	hull(kind, ring(foot, low.x, low.y), ring(foot + Vector3(shift.x, height, shift.y), high.x, high.y), tint, true)


func rod(kind: String, from: Vector3, to: Vector3, thick: float, thin: float, tint: Color, sides := 8, capped := true) -> void:
	from = at * from
	to = at * to
	var along := (to - from).normalized()
	var side := along.cross(Vector3.RIGHT if absf(along.x) < 0.8 else Vector3.UP).normalized()
	var other := along.cross(side)
	var into := _batch(kind, (from + to) * 0.5)
	var first := into.points.size()
	var scale_uv: float = 1.0 / SURFACES[kind][0]
	for i in sides + 1:
		var turn := TAU * i / sides
		var out := side * cos(turn) + other * sin(turn)
		var sweep := -side * sin(turn) + other * cos(turn)
		for end in 2:
			into.points.append((to if end else from) + out * (thin if end else thick))
			into.normals.append(out)
			into.tangents.append_array([sweep.x, sweep.y, sweep.z, -1.0])
			into.uvs.append(Vector2(turn * thick, -(from.distance_to(to) if end else 0.0)) * scale_uv)
			into.tints.append(tint)
	for i in sides:
		var a := first + i * 2
		into.order.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
	if not capped:
		return
	for end in 2:
		var centre := into.points.size()
		var out := along if end else -along
		into.points.append(to if end else from)
		for i in sides:
			into.points.append(into.points[first + i * 2 + end])
		for i in sides + 1:
			into.normals.append(out)
			into.tangents.append_array([side.x, side.y, side.z, 1.0])
			into.uvs.append(Vector2.ZERO)
			into.tints.append(tint)
		for i in sides:
			var a := centre + 1 + i
			var b := centre + 1 + (i + 1) % sides
			into.order.append_array([centre, b, a] if end else [centre, a, b])


func solid(middle: Vector3, size: Vector3) -> void:
	var where := at * Transform3D(Basis.IDENTITY, middle)
	var key := Vector2i(floori(where.origin.x / CHUNK), floori(where.origin.z / CHUNK))
	if not _bodies.has(key):
		var body := StaticBody3D.new()
		add_child(body)
		_bodies[key] = body
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = size
	shape.shape = block
	shape.transform = where
	_bodies[key].add_child(shape)


func words(text: String, spot: Vector3, height: float, tint: Color, yaw := 0.0) -> void:
	var sign_text := Label3D.new()
	sign_text.text = text
	sign_text.font_size = 96
	sign_text.pixel_size = height / 96.0
	sign_text.modulate = tint
	sign_text.outline_size = 0
	sign_text.shaded = true
	sign_text.double_sided = false
	sign_text.transform = at * Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), spot)
	sign_text.visibility_range_end = 90.0
	add_child(sign_text)


## Turn everything placed so far into meshes.
func finish() -> void:
	for key in _batches:
		var from: Batch = _batches[key]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = from.points
		arrays[Mesh.ARRAY_NORMAL] = from.normals
		arrays[Mesh.ARRAY_TANGENT] = from.tangents
		arrays[Mesh.ARRAY_TEX_UV] = from.uvs
		arrays[Mesh.ARRAY_COLOR] = from.tints
		arrays[Mesh.ARRAY_INDEX] = from.order
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var piece := MeshInstance3D.new()
		piece.mesh = mesh
		piece.material_override = surface(key[0])
		if key[0] in ["glow", "glass"]:
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(piece)
	_batches.clear()
