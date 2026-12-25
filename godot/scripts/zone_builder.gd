extends Node3D

## Builds solid, textured pieces and merges them into a few meshes, so a whole street
## costs a handful of draw calls. Everything is placed through `at`, the current frame.

const ART := "res://mockup_assets/open_world/"
const CHUNK := 64.0
const FOOT_SHADE := 0.22
## Metres that one repeat of each texture covers, and how shiny the surface is.
const SURFACES := {
	"asphalt": [4.0, 0.84], "concrete": [3.0, 0.86], "plaster": [3.0, 0.9], "brick": [1.8, 0.9],
	"boards": [1.6, 0.9], "sheet": [2.0, 0.45], "metal": [2.0, 0.38], "soil": [5.0, 1.0], "canvas": [1.0, 0.95],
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
var reach := 0.0  # Pieces placed while this is set are not drawn beyond it, in metres.
var shade := true  # Off for paint on the ground and wires, whose shadows only flicker.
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
			if kind == "metal":
				paint.metallic = 0.65
				paint.albedo_color = Color(1.3, 1.3, 1.3)  # Metal scatters less, and there is no sky for it to mirror.
	_materials[kind] = paint
	return paint


## Run `work` with everything placed relative to a spot and a turn around the vertical.
func within(spot: Vector3, yaw: float, work: Callable) -> void:
	var before := at
	at = at * Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), spot)
	work.call()
	at = before


func _batch(kind: String, spot: Vector3) -> Batch:
	var key := [kind, floori(spot.x / CHUNK), floori(spot.z / CHUNK), reach, shade]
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
	if kind == "boards" and a.distance_to(b) < 0.6 and a.distance_to(d) > a.distance_to(b) * 2.5:
		# Grain runs the length of a post or an upright plank.
		var across := right
		right = rise
		rise = -across
	var into := _batch(kind, (a + c) * 0.5)
	var first := into.points.size()
	var scale_uv: float = 1.0 / SURFACES[kind][0]
	var upright := absf(face.y) < 0.5 and kind != "glow"
	if face.y < -0.5:
		tint = tint.darkened(0.25)
	# World-aligned coordinates keep courses of brick and boards level across pieces.
	for corner: Vector3 in [a, b, c, d]:
		into.points.append(corner)
		into.normals.append(face)
		into.tangents.append_array([right.x, right.y, right.z, 1.0])
		into.uvs.append(Vector2(corner.dot(right), -corner.dot(rise)) * scale_uv)
		# A little shade where things meet the ground, so nothing seems to float.
		into.tints.append(tint.darkened(FOOT_SHADE * (1.0 - smoothstep(0.0, 1.4, corner.y))) if upright else tint)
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


## A box with its upper and lower edges cut back, so they catch the light.
func bevel(kind: String, middle: Vector3, size: Vector3, tint: Color, edge := 0.04, solid_too := false) -> void:
	var half := size.y * 0.5
	var full := Vector2(size.x, size.z)
	var cut := full - Vector2.ONE * edge * 2.0
	var levels := [[-half, cut], [-half + edge, full], [half - edge, full], [half, cut]]
	var rings: Array = []
	for level: Array in levels:
		rings.append(ring(middle + Vector3(0, level[0], 0), level[1].x, level[1].y))
	for step in 3:
		for i in 4:
			var j := (i + 1) % 4
			quad(kind, rings[step][i], rings[step][j], rings[step + 1][j], rings[step + 1][i], tint.lightened(0.08) if step == 2 else tint)
	quad(kind, rings[3][0], rings[3][1], rings[3][2], rings[3][3], tint)
	if solid_too:
		solid(middle, size)


## A long body from cross-sections, back to front. Each is
## [x, floor, half width there, waist, half width there, top, half width there].
func shell(kind: String, sections: Array, tint: Color) -> void:
	for i in sections.size() - 1:
		var a: Array = sections[i]
		var b: Array = sections[i + 1]
		for level in 2:
			var y := 1 + level * 2
			for side: float in [-1.0, 1.0]:
				var corners := [
					Vector3(a[0], a[y], side * a[y + 1]), Vector3(b[0], b[y], side * b[y + 1]),
					Vector3(b[0], b[y + 2], side * b[y + 3]), Vector3(a[0], a[y + 2], side * a[y + 3]),
				]
				if side > 0.0:
					quad(kind, corners[0], corners[1], corners[2], corners[3], tint)
				else:
					quad(kind, corners[1], corners[0], corners[3], corners[2], tint)
		quad(kind, Vector3(a[0], a[5], a[6]), Vector3(b[0], b[5], b[6]), Vector3(b[0], b[5], -b[6]), Vector3(a[0], a[5], -a[6]), tint)
	for end: float in [-1.0, 1.0]:
		var s: Array = sections[-1] if end > 0.0 else sections[0]
		for level in 2:
			var y := 1 + level * 2
			quad(kind, Vector3(s[0], s[y], end * s[y + 1]), Vector3(s[0], s[y], -end * s[y + 1]), Vector3(s[0], s[y + 2], -end * s[y + 3]), Vector3(s[0], s[y + 2], end * s[y + 3]), tint)


## A round, smoothly shaded shape from [radius, height] steps, lowest first.
func lathe(kind: String, foot: Vector3, steps: Array[Vector2], tint: Color, sides := 10) -> void:
	var into := _batch(kind, at * foot)
	var first := into.points.size()
	var scale_uv: float = 1.0 / SURFACES[kind][0]
	for s in steps.size():
		var slope := steps[mini(s + 1, steps.size() - 1)] - steps[maxi(s - 1, 0)]
		for i in sides + 1:
			var turn := TAU * i / sides
			var out := Vector3(-sin(turn), 0, -cos(turn))
			var spot := at * (foot + out * steps[s].x + Vector3(0, steps[s].y, 0))
			var sweep := at.basis * Vector3(-cos(turn), 0, sin(turn))
			into.points.append(spot)
			into.normals.append((at.basis * (out * slope.y - Vector3(0, slope.x, 0))).normalized())
			into.tangents.append_array([sweep.x, sweep.y, sweep.z, -1.0])
			into.uvs.append(Vector2(turn * steps[0].x, -steps[s].y) * scale_uv)
			into.tints.append(tint.darkened(FOOT_SHADE * (1.0 - smoothstep(0.0, 1.4, spot.y))))
	for s in steps.size() - 1:
		for i in sides:
			var a := first + s * (sides + 1) + i
			var b := a + sides + 1
			into.order.append_array([a, b, a + 1, b, b + 1, a + 1])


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
			var spot := Vector2(turn * thick, -(from.distance_to(to) if end else 0.0))
			if kind == "boards":
				# Grain runs the length of a pole.
				into.tangents.append_array([along.x, along.y, along.z, -1.0])
				into.uvs.append(Vector2(-spot.y, spot.x) * scale_uv)
			else:
				into.tangents.append_array([sweep.x, sweep.y, sweep.z, -1.0])
				into.uvs.append(spot * scale_uv)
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
	var block := BoxShape3D.new()
	block.size = size
	_add_solid(block, middle)


## A round upright solid.
func column(foot: Vector3, radius: float, tall: float) -> void:
	var post := CylinderShape3D.new()
	post.radius = radius
	post.height = tall
	_add_solid(post, foot + Vector3(0, tall * 0.5, 0))


func _add_solid(block: Shape3D, middle: Vector3) -> void:
	var where := at * Transform3D(Basis.IDENTITY, middle)
	var key := Vector2i(floori(where.origin.x / CHUNK), floori(where.origin.z / CHUNK))
	if not _bodies.has(key):
		var body := StaticBody3D.new()
		add_child(body)
		_bodies[key] = body
	var shape := CollisionShape3D.new()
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
		piece.visibility_range_end = key[3]
		if key[0] in ["glow", "glass"] or not key[4]:
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(piece)
	_batches.clear()
