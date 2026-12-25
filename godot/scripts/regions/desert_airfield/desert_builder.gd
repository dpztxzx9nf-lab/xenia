extends Node3D
## Merges the region's shapes into a few meshes per square of ground, and collects its solids.
## Everything is placed through `at`, the current frame.
##
## The region keeps its own builder instead of extending the first zone's, so work on that
## zone can never break this one. A dedicated server sets `visuals` to false: every solid is
## then still placed exactly the same, but nothing is drawn or kept in memory.

const ART := "res://mockup_assets/open_world/"
const CHUNK := 90.0
const DUST := Color("B9794C")
const NEAR := 120.0  # How far off small things are still drawn.
## Metres that one repeat of each texture covers, and how rough the surface is.
const SURFACES := {
	"concrete": [3.0, 0.88], "plaster": [3.0, 0.9], "boards": [1.6, 0.92], "sheet": [2.0, 0.48],
	"metal": [2.0, 0.4], "canvas": [1.0, 0.95], "brick": [1.8, 0.9],
	"flat": [1.0, 0.88], "chrome": [1.0, 0.3], "glass": [1.0, 0.12],
}


class Batch:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var tints := PackedColorArray()
	var order := PackedInt32Array()


static var _materials: Dictionary = {}

var visuals := true
var at := Transform3D.IDENTITY
var reach := 0.0  # Pieces placed while this is set are not drawn beyond it, in metres.
var shade := true  # Off for paint and wires, whose shadows only flicker.
var dusty := 1.0  # How much sand has settled on the foot of things.
## What the solids placed now sound like underfoot: "metal", "wood" or "dirt".
var underfoot := "dirt"
var _batches: Dictionary = {}
var _bodies: Dictionary = {}


static func surface(kind: String) -> StandardMaterial3D:
	if _materials.has(kind):
		return _materials[kind]
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = SURFACES[kind][1]
	paint.metallic_specular = 0.2
	match kind:
		"glass":
			paint.metallic_specular = 0.7
		"chrome":
			paint.metallic_specular = 0.8
			paint.metallic = 0.65
			paint.albedo_color = Color(1.3, 1.3, 1.3)  # Metal scatters less, and there is no sky for it to mirror.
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


# Frames

## Run `work` with everything placed relative to a spot and a turn around the vertical.
func within(spot: Vector3, yaw: float, work: Callable) -> void:
	framed(Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), spot), work)


func framed(frame: Transform3D, work: Callable) -> void:
	var before := at
	at = at * frame
	work.call()
	at = before


## Small things that need not be seen from across the region.
func close_up(work: Callable) -> void:
	var before := reach
	reach = NEAR
	work.call()
	reach = before


# Drawing

func _batch(kind: String, spot: Vector3) -> Batch:
	var key := [kind, floori(spot.x / CHUNK), floori(spot.z / CHUNK), reach, shade]
	if not _batches.has(key):
		_batches[key] = Batch.new()
	return _batches[key]


## Sand and shade gather where things meet the ground, so nothing seems to float.
func _settled(tint: Color, height: float) -> Color:
	var low := 1.0 - smoothstep(0.0, 1.3, height)
	return tint.lerp(DUST.darkened(0.18), low * 0.42 * dusty)


## Four corners, counter-clockwise from the lower left as seen from the front.
func quad(kind: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	if not visuals:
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
	if kind == "boards" and a.distance_to(b) < 0.6 and a.distance_to(d) > a.distance_to(b) * 2.5:
		# Grain runs the length of a post or an upright plank.
		var across := right
		right = rise
		rise = -across
	var into := _batch(kind, (a + c) * 0.5)
	var first := into.points.size()
	var scale_uv: float = 1.0 / SURFACES[kind][0]
	var upright := absf(face.y) < 0.5
	if face.y < -0.5:
		tint = tint.darkened(0.2)
	for corner: Vector3 in [a, b, c, d]:
		into.points.append(corner)
		into.normals.append(face)
		into.tangents.append_array([right.x, right.y, right.z, 1.0])
		into.uvs.append(Vector2(corner.dot(right), -corner.dot(rise)) * scale_uv)
		into.tints.append(_settled(tint, corner.y) if upright else tint)
	into.order.append_array([first, first + 2, first + 1, first, first + 3, first + 2])


## A quad that shows on both sides, such as cloth or a torn sheet.
func sheet(kind: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	quad(kind, a, b, c, d, tint)
	quad(kind, b, a, d, c, tint.darkened(0.12))


## A solid with four corners below and four above, both counter-clockwise from above,
## starting at the front left.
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


## A box turned about its own middle, in degrees.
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
	if not visuals:
		return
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
			var spot := (to if end else from) + out * (thin if end else thick)
			into.points.append(spot)
			into.normals.append(out)
			var place := Vector2(turn * thick, -(from.distance_to(to) if end else 0.0))
			if kind == "boards":
				# Grain runs the length of a pole.
				into.tangents.append_array([along.x, along.y, along.z, -1.0])
				into.uvs.append(Vector2(-place.y, place.x) * scale_uv)
			else:
				into.tangents.append_array([sweep.x, sweep.y, sweep.z, -1.0])
				into.uvs.append(place * scale_uv)
			into.tints.append(_settled(tint, spot.y))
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


## A run of thin rods, such as a wire or a rail.
func wire(kind: String, points: Array, thick: float, tint: Color, sides := 5) -> void:
	for i in points.size() - 1:
		rod(kind, points[i], points[i + 1], thick, thick, tint, sides, false)


## A round, smoothly shaded shape from [radius, height] steps, lowest first.
func lathe(kind: String, foot: Vector3, steps: Array[Vector2], tint: Color, sides := 10) -> void:
	var rings: Array[PackedVector3Array] = []
	for s in steps:
		var loop := PackedVector3Array()
		for i in sides:
			var turn := TAU * i / sides
			loop.append(foot + Vector3(-sin(turn) * s.x, s.y, -cos(turn) * s.x))
		rings.append(loop)
	loft(kind, rings, tint)


## An upright, rounded-square loop around the x axis, for car bodies and fuselages.
## A `square` of 2 is an ellipse; higher is boxier.
static func oval(x: float, middle_y: float, half_wide: float, half_high: float, square := 2.0, points := 14) -> PackedVector3Array:
	var loop := PackedVector3Array()
	for i in points:
		var turn := TAU * (i + 0.5) / points
		var c := cos(turn)
		var s := sin(turn)
		loop.append(Vector3(x, middle_y + signf(s) * pow(absf(s), 2.0 / square) * half_high, signf(c) * pow(absf(c), 2.0 / square) * half_wide))
	return loop


## Skins a row of closed loops with smooth shading. `wear` from 0 to 1 lets rust through.
func loft(kind: String, rings: Array[PackedVector3Array], tint: Color, capped := false, wear := 0.0, rust := Color("8A4B2C")) -> void:
	if not visuals:
		return
	var count := rings[0].size()
	var rows := rings.size()
	var normals := PackedVector3Array()
	normals.resize(rows * count)
	var middles := PackedVector3Array()
	for loop in rings:
		var sum := Vector3.ZERO
		for p in loop:
			sum += p
		middles.append(sum / count)
	var outward := 1.0
	var votes := 0.0
	for r in rows - 1:
		for i in count:
			var j := (i + 1) % count
			var face := (rings[r + 1][i] - rings[r][j]).cross(rings[r + 1][j] - rings[r][i])
			votes += face.dot((rings[r][i] + rings[r + 1][j]) * 0.5 - (middles[r] + middles[r + 1]) * 0.5)
			for corner: int in [r * count + i, r * count + j, (r + 1) * count + i, (r + 1) * count + j]:
				normals[corner] += face
	if votes < 0.0:
		outward = -1.0
	var into := _batch(kind, at * ((middles[0] + middles[-1]) * 0.5))
	var first := into.points.size()
	var scale_uv: float = 1.0 / SURFACES[kind][0]
	for r in rows:
		var around := 0.0
		# One extra column, so the texture does not run backwards across the seam.
		for i in count + 1:
			var k := i % count
			var spot := at * rings[r][k]
			var normal := (at.basis * normals[r * count + k] * outward).normalized()
			if i > 0:
				around += rings[r][k].distance_to(rings[r][i - 1])
			var sweep := (at.basis * (rings[r][(k + 1) % count] - rings[r][k]))
			sweep = sweep.slide(normal).normalized() if sweep.length_squared() > 0.000001 else at.basis.x
			into.points.append(spot)
			into.normals.append(normal)
			into.tangents.append_array([sweep.x, sweep.y, sweep.z, 1.0])
			into.uvs.append(Vector2(around, middles[r].distance_to(middles[0])) * scale_uv)
			var coat := tint
			if wear > 0.0:
				var blot := fposmod(sin((r * 12.9898 + k * 78.233)) * 43758.5453, 1.0)
				coat = tint.lerp(rust, smoothstep(1.0 - wear, 1.0, blot) * 0.85)
			into.tints.append(_settled(coat, spot.y))
	for r in rows - 1:
		for i in count:
			var a := first + r * (count + 1) + i
			var b := a + count + 1
			into.order.append_array([a, b, a + 1, b, b + 1, a + 1] if outward < 0.0 else [a, a + 1, b, b, a + 1, b + 1])
	if not capped:
		return
	for end in 2:
		var loop: PackedVector3Array = rings[-1] if end else rings[0]
		var out := (middles[-1] - middles[-2] if end else middles[0] - middles[1]).normalized()
		for i in count:
			var a := loop[i]
			var b := loop[(i + 1) % count]
			var m := middles[-1] if end else middles[0]
			if (a - m).cross(b - m).dot(out) > 0.0:
				quad(kind, m, a, b, b, tint)
			else:
				quad(kind, m, b, a, a, tint)


# Solids

func solid(middle: Vector3, size: Vector3) -> void:
	var block := BoxShape3D.new()
	block.size = size
	add_solid(block, Transform3D(Basis.IDENTITY, middle))


func solid_turned(middle: Vector3, size: Vector3, turn: Vector3) -> void:
	var block := BoxShape3D.new()
	block.size = size
	add_solid(block, Transform3D(Basis.from_euler(turn * (PI / 180.0)), middle))


## A round upright solid.
func column(foot: Vector3, radius: float, tall: float) -> void:
	var post := CylinderShape3D.new()
	post.radius = radius
	post.height = tall
	add_solid(post, Transform3D(Basis.IDENTITY, foot + Vector3(0, tall * 0.5, 0)))


## A ramp under a flight of steps, from the front of the lowest to the edge of the top one.
func slope(low: Vector3, high: Vector3, wide: float, thick := 0.3) -> void:
	var run := high - low
	var frame := Basis.looking_at(run.normalized(), Vector3.UP)
	var block := BoxShape3D.new()
	block.size = Vector3(wide, thick, run.length())
	add_solid(block, Transform3D(frame, (low + high) * 0.5 - frame.y * thick * 0.5))


func add_solid(block: Shape3D, place: Transform3D) -> void:
	var where := at * place
	var key := [underfoot, floori(where.origin.x / CHUNK), floori(where.origin.z / CHUNK)]
	if not _bodies.has(key):
		var body := StaticBody3D.new()
		body.name = "Solid_%s_%d_%d" % key
		if underfoot != "dirt":
			body.add_to_group("step_" + underfoot)
		add_child(body)
		_bodies[key] = body
	var shape := CollisionShape3D.new()
	shape.shape = block
	shape.transform = where
	_bodies[key].add_child(shape)


# Lettering

func words(text: String, spot: Vector3, height: float, tint: Color, yaw := 0.0, seen := 170.0) -> void:
	if not visuals:
		return
	var sign_text := Label3D.new()
	sign_text.text = text
	sign_text.font_size = 96
	sign_text.pixel_size = height / 96.0
	sign_text.modulate = tint
	sign_text.outline_size = 0
	sign_text.shaded = true
	sign_text.double_sided = false
	sign_text.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sign_text.transform = at * Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), spot)
	sign_text.visibility_range_end = seen
	add_child(sign_text)


## Turns everything placed so far into meshes.
func finish() -> void:
	for key: Array in _batches:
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
		piece.name = "Merged_%s_%d_%d" % [key[0], key[1], key[2]]
		piece.mesh = mesh
		piece.material_override = surface(key[0])
		piece.visibility_range_end = key[3]
		if key[0] == "glass" or not key[4]:
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(piece)
	_batches.clear()
