extends RefCounted
## The builder behind every prop in the Coastal Harbor. Shapes are merged into a few textured
## meshes for each part of the map, repeated props share one mesh, and solids share a few bodies.
##
## Everything is placed through `at`, the current frame. With `drawing` off only the solids are
## made, so a headless server gets the same collision without paying for the looks. Anything
## that decides where a solid goes must therefore never depend on `drawing`.

const HERE := "res://scripts/regions/coastal_harbor/"
const ART := "res://mockup_assets/open_world/"
const CHUNK := 96.0

## [texture, metres that one repeat covers, roughness, shine, how readily it rusts, brightness]
const SURFACES := {
	"steel": ["metal", 2.4, 0.62, 0.45, 1.0, 1.28],
	"sheet": ["sheet", 2.0, 0.66, 0.35, 0.8, 1.45],
	"concrete": ["concrete", 4.0, 0.92, 0.2, 0.25, 1.32],
	"plaster": ["plaster", 3.0, 0.9, 0.2, 0.3, 1.24],
	"boards": ["boards", 1.6, 0.9, 0.2, 0.0, 1.3],
	"asphalt": ["asphalt", 4.0, 0.9, 0.3, 0.0, 1.6],
	"rock": ["plaster", 3.4, 0.86, 0.3, 0.0, 1.25],
	"needles": ["asphalt", 1.5, 0.95, 0.1, 0.0, 1.6],
	"flat": ["", 1.0, 0.8, 0.3, 0.0, 1.0],
	"glass": ["", 1.0, 0.1, 0.9, 0.0, 1.0],
	"glow": ["", 1.0, 1.0, 0.0, 0.0, 1.0],
}


class Batch:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var tints := PackedColorArray()
	var order := PackedInt32Array()

	func arrays() -> Array:
		var made := []
		made.resize(Mesh.ARRAY_MAX)
		made[Mesh.ARRAY_VERTEX] = points
		made[Mesh.ARRAY_NORMAL] = normals
		made[Mesh.ARRAY_TANGENT] = tangents
		made[Mesh.ARRAY_TEX_UV] = uvs
		made[Mesh.ARRAY_COLOR] = tints
		made[Mesh.ARRAY_INDEX] = order
		return made


static var _materials: Dictionary = {}

var root: Node3D
var drawing := true
var at := Transform3D.IDENTITY
var reach := 0.0  # Pieces placed while this is set are not drawn beyond it, in metres.
var shade := true  # Off for paint and wires, whose shadows only flicker.
var wear := 0.35  # How weathered new pieces are, from 0 to 1.
var ground := NAN  # When set, upright faces darken towards this height.
var footing := "step_dirt"  # What walking on new solids sounds like.
var also := ""  # One more group for the bodies of new solids.
var lamps := 0

var _batches: Dictionary = {}
var _bodies: Dictionary = {}
var _stamps: Dictionary = {}
var _shapes: Dictionary = {}


func _init(holder: Node3D, draw := true) -> void:
	root = holder
	drawing = draw


static func surface(kind: String) -> Material:
	if _materials.has(kind):
		return _materials[kind]
	var look: Array = SURFACES[kind]
	if look[0] == "":
		var plain := StandardMaterial3D.new()
		plain.vertex_color_use_as_albedo = true
		plain.vertex_color_is_srgb = true
		plain.roughness = look[2]
		plain.metallic_specular = look[3]
		if kind == "glow":
			plain.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_materials[kind] = plain
		return plain
	var paint := ShaderMaterial.new()
	paint.shader = load(HERE + "weathered.gdshader")
	paint.set_shader_parameter("skin", load(ART + look[0] + "_albedo.webp"))
	paint.set_shader_parameter("relief", load(ART + look[0] + "_normal.webp"))
	paint.set_shader_parameter("grime", load(ART + "soil_albedo.webp"))
	paint.set_shader_parameter("rough", look[2])
	paint.set_shader_parameter("shine", look[3])
	paint.set_shader_parameter("rusts", look[4])
	paint.set_shader_parameter("lift", look[5])
	_materials[kind] = paint
	return paint


## Runs `work` with everything placed relative to a spot and a turn around the vertical.
func within(spot: Vector3, yaw: float, work: Callable) -> void:
	inside(Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), spot), work)


func inside(place: Transform3D, work: Callable) -> void:
	var before := at
	at = at * place
	work.call()
	at = before


# Drawing

func _batch(kind: String, spot: Vector3) -> Batch:
	var key := [kind, floori(spot.x / CHUNK), floori(spot.z / CHUNK), reach, shade]
	if not _batches.has(key):
		_batches[key] = Batch.new()
	return _batches[key]


func _tone(tint: Color, height: float, upright: bool) -> Color:
	if upright and not is_nan(ground):
		tint = tint.darkened(0.3 * (1.0 - smoothstep(0.0, 1.3, height - ground)))
	return Color(tint.r, tint.g, tint.b, wear)


## Four corners, counter-clockwise from the lower left as seen from the front.
func quad(kind: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	if not drawing:
		return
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
	if kind == "boards" and a.distance_to(d) > a.distance_to(b) * 2.5:
		# Grain runs the length of a post or an upright plank.
		var across := right
		right = rise
		rise = -across
	var into := _batch(kind, (a + c) * 0.5)
	var first := into.points.size()
	var scale_uv: float = 1.0 / SURFACES[kind][1]
	var upright := absf(face.y) < 0.5
	for corner: Vector3 in [a, b, c, d]:
		into.points.append(corner)
		into.normals.append(face)
		into.tangents.append_array([right.x, right.y, right.z, 1.0])
		into.uvs.append(Vector2(corner.dot(right), -corner.dot(rise)) * scale_uv)
		into.tints.append(_tone(tint, corner.y, upright))
	into.order.append_array([first, first + 2, first + 1, first, first + 3, first + 2])


## A solid with four corners below and four above, both counter-clockwise from above and
## starting at the front left.
func hull(kind: String, low: Array[Vector3], high: Array[Vector3], tint: Color, under := true) -> void:
	if not drawing:
		return
	for i in 4:
		var j := (i + 1) % 4
		quad(kind, low[i], low[j], high[j], high[i], tint)
	quad(kind, high[0], high[1], high[2], high[3], tint)
	if under:
		quad(kind, low[3], low[2], low[1], low[0], tint.darkened(0.25))


static func ring(middle: Vector3, width: float, depth: float) -> Array[Vector3]:
	var x := width * 0.5
	var z := depth * 0.5
	return [middle + Vector3(-x, 0, z), middle + Vector3(x, 0, z), middle + Vector3(x, 0, -z), middle + Vector3(-x, 0, -z)]


func box(kind: String, middle: Vector3, size: Vector3, tint: Color, solid_too := false) -> void:
	if drawing:
		var drop := Vector3(0, size.y * 0.5, 0)
		hull(kind, ring(middle - drop, size.x, size.z), ring(middle + drop, size.x, size.z), tint)
	if solid_too:
		solid(middle, size)


## A box with every edge cut back, so it catches the light like something made of thick steel
## or poured concrete.
func bevel(kind: String, middle: Vector3, size: Vector3, tint: Color, edge := 0.05, solid_too := false) -> void:
	if solid_too:
		solid(middle, size)
	if not drawing:
		return
	var half := size * 0.5
	edge = minf(edge, minf(half.x, minf(half.y, half.z)) * 0.6)
	var rings: Array = []
	for level: Array in [[-half.y, edge], [-half.y + edge, 0.0], [half.y - edge, 0.0], [half.y, edge]]:
		var x: float = half.x - level[1]
		var z: float = half.z - level[1]
		var cut: float = edge if level[1] == 0.0 else edge * 0.5
		var spots: Array[Vector3] = []
		for p: Vector2 in [Vector2(-x, z - cut), Vector2(-x + cut, z), Vector2(x - cut, z), Vector2(x, z - cut), Vector2(x, -z + cut), Vector2(x - cut, -z), Vector2(-x + cut, -z), Vector2(-x, -z + cut)]:
			spots.append(middle + Vector3(p.x, level[0], p.y))
		rings.append(spots)
	for step in 3:
		for i in 8:
			var j := (i + 1) % 8
			var worn := step != 1 or i % 2 == 0
			quad(kind, rings[step][i], rings[step][j], rings[step + 1][j], rings[step + 1][i], tint.lightened(0.1) if worn else tint)
	for cap: Array in [[rings[3], [0, 1, 2, 3], [0, 3, 4, 7], [7, 4, 5, 6]], [rings[0], [3, 2, 1, 0], [7, 4, 3, 0], [6, 5, 4, 7]]]:
		for face: Array in [cap[1], cap[2], cap[3]]:
			quad(kind, cap[0][face[0]], cap[0][face[1]], cap[0][face[2]], cap[0][face[3]], tint)


## A box turned about its own middle, in degrees.
func turned(kind: String, middle: Vector3, size: Vector3, turn: Vector3, tint: Color, solid_too := false) -> void:
	inside(Transform3D(Basis.from_euler(turn * (PI / 180.0)), middle), box.bind(kind, Vector3.ZERO, size, tint, solid_too))


## A straight square bar between two points.
func beam(kind: String, from: Vector3, to: Vector3, wide: float, deep: float, tint: Color) -> void:
	if not drawing:
		return
	inside(_along(from, to), box.bind(kind, Vector3.ZERO, Vector3(wide, deep, from.distance_to(to)), tint))


## A frame halfway between two points with Z along the line and Y as upright as it can be.
static func _along(from: Vector3, to: Vector3) -> Transform3D:
	var z := (to - from).normalized()
	var x := (Vector3.UP if absf(z.y) < 0.97 else Vector3.BACK).cross(z).normalized()
	return Transform3D(Basis(x, z.cross(x), z), (from + to) * 0.5)


## A round bar or a cone between two points.
func rod(kind: String, from: Vector3, to: Vector3, thick: float, thin: float, tint: Color, sides := 8, capped := true) -> void:
	if not drawing:
		return
	from = at * from
	to = at * to
	var along := (to - from).normalized()
	var side := along.cross(Vector3.RIGHT if absf(along.x) < 0.8 else Vector3.UP).normalized()
	var other := along.cross(side)
	var into := _batch(kind, (from + to) * 0.5)
	var first := into.points.size()
	var scale_uv: float = 1.0 / SURFACES[kind][1]
	var tall := from.distance_to(to)
	for i in sides + 1:
		var turn := TAU * i / sides
		var out := side * cos(turn) + other * sin(turn)
		var sweep := -side * sin(turn) + other * cos(turn)
		for end in 2:
			var spot := (to if end else from) + out * (thin if end else thick)
			into.points.append(spot)
			into.normals.append(out)
			into.tangents.append_array([sweep.x, sweep.y, sweep.z, -1.0])
			into.uvs.append(Vector2(turn * thick, -(tall if end else 0.0)) * scale_uv)
			into.tints.append(_tone(tint, spot.y, absf(along.y) > 0.5))
	for i in sides:
		var a := first + i * 2
		into.order.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
	if not capped:
		return
	for end in 2:
		var centre := into.points.size()
		into.points.append(to if end else from)
		for i in sides:
			into.points.append(into.points[first + i * 2 + end])
		for i in sides + 1:
			into.normals.append(along if end else -along)
			into.tangents.append_array([side.x, side.y, side.z, 1.0])
			into.uvs.append(Vector2(i, 0) * 0.02)
			into.tints.append(_tone(tint, 1e6, false))
		for i in sides:
			var a := centre + 1 + i
			var b := centre + 1 + (i + 1) % sides
			into.order.append_array([centre, b, a] if end else [centre, a, b])


## A cable that hangs between two points.
func cable(from: Vector3, to: Vector3, sag: float, thick: float, tint: Color, steps := 8) -> void:
	var before := from
	for i in steps:
		var t := (i + 1.0) / steps
		var next := from.lerp(to, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		rod("flat", before, next, thick, thick, tint, 4, false)
		before = next


## A round, upright shape from [radius, height] steps, lowest first. Repeat a step for an edge.
func lathe(kind: String, foot: Vector3, steps: Array[Vector2], tint: Color, sides := 16, tints: Array = []) -> void:
	if not drawing:
		return
	var rows: Array[PackedVector3Array] = []
	for s in steps:
		var row := PackedVector3Array()
		for i in sides + 1:
			var turn := TAU * i / sides
			row.append(foot + Vector3(sin(turn) * s.x, s.y, cos(turn) * s.x))
		rows.append(row)
	for i in rows.size() - 1:
		if steps[i].distance_squared_to(steps[i + 1]) > 0.000001:
			var tone: Color = tints[i] if i < tints.size() else tint
			skin(kind, [rows[i], rows[i + 1]], [tone], true)


## Joins matching rows of points into one skin. A strip of colour runs between each pair of
## neighbouring points, or between each pair of rows when `by_row` is set.
func skin(kind: String, rows: Array[PackedVector3Array], tints: Array, by_row := false) -> void:
	if not drawing:
		return
	var wide := rows[0].size()
	var points: Array[PackedVector3Array] = []
	for row in rows:
		var moved := PackedVector3Array()
		for p in row:
			moved.append(at * p)
		points.append(moved)
	var normals: Array[PackedVector3Array] = []
	for j in rows.size():
		var line := PackedVector3Array()
		line.resize(wide)
		normals.append(line)
	for j in rows.size() - 1:
		for i in wide - 1:
			var face := (points[j][i + 1] - points[j][i]).cross(points[j + 1][i] - points[j][i]) + (points[j + 1][i] - points[j + 1][i + 1]).cross(points[j][i + 1] - points[j + 1][i + 1])
			for spot: Vector2i in [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i, j + 1), Vector2i(i + 1, j + 1)]:
				normals[spot.y][spot.x] += face
	if rows[0][0].is_equal_approx(rows[0][-1]) and rows[-1][0].is_equal_approx(rows[-1][-1]):
		for line in normals:
			line[0] += line[-1]
			line[-1] = line[0]
	var scale_uv: float = 1.0 / SURFACES[kind][1]
	var into := _batch(kind, points[0][0].lerp(points[-1][-1], 0.5))
	var along := 0.0
	for j in rows.size() - 1:
		var next := along + points[j][wide / 2].distance_to(points[j + 1][wide / 2])
		var across := 0.0
		for i in wide - 1:
			var step := across + points[j][i].distance_to(points[j][i + 1])
			var tint: Color = tints[(j if by_row else i) % tints.size()]
			var first := into.points.size()
			var sweep := (points[j][i + 1] - points[j][i]).normalized()
			for corner: Array in [[i, j, across, along], [i + 1, j, step, along], [i + 1, j + 1, step, next], [i, j + 1, across, next]]:
				var spot := points[corner[1]][corner[0]]
				var normal := normals[corner[1]][corner[0]].normalized()
				into.points.append(spot)
				into.normals.append(normal)
				into.tangents.append_array([sweep.x, sweep.y, sweep.z, 1.0])
				into.uvs.append(Vector2(corner[2], -corner[3]) * scale_uv)
				into.tints.append(_tone(tint, spot.y, absf(normal.y) < 0.5))
			into.order.append_array([first, first + 2, first + 1, first, first + 3, first + 2])
			across = step
		along = next


## A fan of triangles that closes off a ring of points. They must run counter-clockwise as seen.
func fan(kind: String, spots: PackedVector3Array, tint: Color) -> void:
	if not drawing:
		return
	var middle := Vector3.ZERO
	for p in spots:
		middle += p / spots.size()
	for i in spots.size():
		quad(kind, middle, spots[i], spots[(i + 1) % spots.size()], middle, tint)


func words(text: String, spot: Vector3, height: float, tint: Color, yaw := 0.0, pitch := 0.0, seen := 110.0) -> void:
	if not drawing:
		return
	var sign_text := Label3D.new()
	sign_text.text = text
	sign_text.font_size = 96
	sign_text.pixel_size = height / 96.0
	sign_text.modulate = tint
	sign_text.outline_size = 0
	sign_text.shaded = true
	sign_text.double_sided = false
	sign_text.transform = at * Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.RIGHT, deg_to_rad(pitch)), spot)
	sign_text.visibility_range_end = seen
	root.add_child(sign_text)


func lamp(spot: Vector3, tint: Color, energy: float, far: float) -> void:
	lamps += 1
	if not drawing:
		return
	var light := OmniLight3D.new()
	light.light_color = tint
	light.light_energy = energy
	light.omni_range = far
	light.position = at * spot
	light.distance_fade_enabled = true
	light.distance_fade_begin = 60.0
	light.distance_fade_length = 20.0
	root.add_child(light)


# Repeated props

## Draws `work` once into a mesh of its own, to be repeated with stamp().
func template(work: Callable) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if not drawing:
		return mesh
	var kept := [_batches, at, reach, shade, ground]
	_batches = {}
	at = Transform3D.IDENTITY
	reach = 0.0
	shade = true
	ground = NAN
	work.call()
	var whole: Dictionary = {}
	for key: Array in _batches:
		var from: Batch = _batches[key]
		if not whole.has(key[0]):
			whole[key[0]] = from
			continue
		var into: Batch = whole[key[0]]
		var first := into.points.size()
		into.points.append_array(from.points)
		into.normals.append_array(from.normals)
		into.tangents.append_array(from.tangents)
		into.uvs.append_array(from.uvs)
		into.tints.append_array(from.tints)
		for i in from.order:
			into.order.append(first + i)
	for kind: String in whole:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, whole[kind].arrays())
		mesh.surface_set_material(mesh.get_surface_count() - 1, surface(kind))
	_batches = kept[0]
	at = kept[1]
	reach = kept[2]
	shade = kept[3]
	ground = kept[4]
	return mesh


## Places one copy of a repeated prop. Copies beyond `seen` metres swap to the `far` mesh, or
## disappear when there is none.
func stamp(title: String, mesh: Mesh, place: Transform3D, tint: Color, seen := 0.0, far: Mesh = null, shadows := true) -> void:
	if not drawing:
		return
	var where := at * place
	var key := [title, floori(where.origin.x / CHUNK), floori(where.origin.z / CHUNK)]
	if not _stamps.has(key):
		_stamps[key] = {"mesh": mesh, "far": far, "seen": seen, "shadows": shadows, "places": [], "tints": []}
	_stamps[key]["places"].append(where)
	_stamps[key]["tints"].append(Color(tint.r, tint.g, tint.b, tint.a))


# Solids

func solid(middle: Vector3, size: Vector3) -> void:
	var key := ["box", size]
	if not _shapes.has(key):
		_shapes[key] = BoxShape3D.new()
		_shapes[key].size = size
	add_shape(_shapes[key], Transform3D(Basis.IDENTITY, middle))


## A solid box along the line between two points, such as a rail or a ramp.
func solid_beam(from: Vector3, to: Vector3, wide: float, deep: float) -> void:
	var before := at
	at = at * _along(from, to)
	solid(Vector3.ZERO, Vector3(wide, deep, from.distance_to(to)))
	at = before


func column(foot: Vector3, radius: float, tall: float) -> void:
	var key := ["column", radius, tall]
	if not _shapes.has(key):
		_shapes[key] = CylinderShape3D.new()
		_shapes[key].radius = radius
		_shapes[key].height = tall
	add_shape(_shapes[key], Transform3D(Basis.IDENTITY, foot + Vector3(0, tall * 0.5, 0)))


## A solid with the given corners. It must bulge outwards everywhere.
func convex(corners: PackedVector3Array) -> void:
	var block := ConvexPolygonShape3D.new()
	block.points = corners
	add_shape(block, Transform3D.IDENTITY)


## Loose triangles, three points each, in the region's own space.
func surface_solid_at(faces: PackedVector3Array, spot: Vector3) -> void:
	var sheet := ConcavePolygonShape3D.new()
	sheet.set_faces(faces)
	var shape := CollisionShape3D.new()
	shape.shape = sheet
	body_for(spot).add_child(shape)


func add_shape(block: Shape3D, place: Transform3D) -> void:
	var where := at * place
	var body := body_for(where.origin)
	var shape := CollisionShape3D.new()
	shape.shape = block
	shape.transform = where
	body.add_child(shape)


func body_for(spot: Vector3) -> StaticBody3D:
	var key := [footing, floori(spot.x / CHUNK), floori(spot.z / CHUNK), also]
	if not _bodies.has(key):
		var body := StaticBody3D.new()
		body.name = "Solid_%s%s_%d_%d" % [footing.trim_prefix("step_"), also, key[1], key[2]]
		body.add_to_group(footing)
		if also != "":
			body.add_to_group(also)
		root.add_child(body)
		_bodies[key] = body
	return _bodies[key]


## Turns everything placed so far into nodes.
func finish() -> void:
	for key: Array in _batches:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _batches[key].arrays())
		var piece := MeshInstance3D.new()
		piece.name = "Merged_%s_%d_%d" % [key[0], key[1], key[2]]
		piece.mesh = mesh
		piece.material_override = surface(key[0])
		piece.visibility_range_end = key[3]
		if key[0] in ["glow", "glass"] or not key[4]:
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(piece)
	_batches.clear()
	for key: Array in _stamps:
		var from: Dictionary = _stamps[key]
		var middle := Vector3((key[1] + 0.5) * CHUNK, 0, (key[2] + 0.5) * CHUNK)
		for far: bool in [false, true]:
			var mesh: Mesh = from["far"] if far else from["mesh"]
			if mesh == null or mesh.get_surface_count() == 0:
				continue
			var many := MultiMesh.new()
			many.transform_format = MultiMesh.TRANSFORM_3D
			many.use_colors = true
			many.mesh = mesh
			many.instance_count = from["places"].size()
			for i in many.instance_count:
				var where: Transform3D = from["places"][i]
				many.set_instance_transform(i, Transform3D(where.basis, where.origin - middle))
				many.set_instance_color(i, from["tints"][i])
			var field := MultiMeshInstance3D.new()
			field.name = "%s_%s_%d_%d" % [key[0], "far" if far else "near", key[1], key[2]]
			field.multimesh = many
			field.position = middle
			# The distance is measured to the middle of a chunk, so near and far must match.
			field.custom_aabb = AABB(Vector3(-0.5, 0, -0.5) * (CHUNK + 24.0) - Vector3(0, 40, 0), Vector3(CHUNK + 24.0, 110, CHUNK + 24.0))
			if far:
				field.visibility_range_begin = from["seen"]
			else:
				field.visibility_range_end = from["seen"]
			if far or not from["shadows"]:
				field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(field)
	_stamps.clear()
