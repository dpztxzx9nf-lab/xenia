extends RefCounted

## Copies of the weapon models with a Gunsmith finish on them, or with the pieces that a
## fitted part replaces taken off. The originals are shared by everyone and never change.

const Forge := preload("res://scripts/weapon_forge.gd")
const FOLDER := "res://mockup_assets/weapons/"
const KEEP := 24

# The vertex colour of each finish. Alpha is the kind of surface (see weapon.gdshader).
const PAINT := {
	"fde": {"body": Color(0.520, 0.405, 0.262), "trim": Color(0.415, 0.318, 0.205)},
	"od": {"body": Color(0.205, 0.245, 0.120), "trim": Color(0.158, 0.188, 0.095)},
	"black": {"body": Color(0.056, 0.058, 0.064), "trim": Color(0.044, 0.046, 0.050), "steel": Color(0.105, 0.107, 0.113)},
	# The SCAR's own tan, for parts fitted to it unpainted.
	"desert": {"body": Color(0.545, 0.471, 0.345), "trim": Color(0.530, 0.450, 0.340)},
	"silver": {"body": Color(0.640, 0.650, 0.670), "steel": Color(0.560, 0.565, 0.575)},
	# Whole-metal finishes: the metal takes the colour, and the plastic and wood go dark.
	"steel": {"body": Color(0.205, 0.216, 0.235), "trim": Color(0.070, 0.074, 0.082), "steel": Color(0.340, 0.350, 0.370), "metal": 2},
	"cobalt": {"body": Color(0.016, 0.092, 0.255), "trim": Color(0.040, 0.050, 0.078), "steel": Color(0.300, 0.330, 0.390), "metal": 1},
	"prisma": {"body": Color(0.300, 0.300, 0.340), "trim": Color(0.050, 0.048, 0.066), "steel": Color(0.300, 0.300, 0.340), "metal": 8},
	# Weapon mastery finishes, unlocked by kills on that gun.
	"bronze": {"body": Color(0.420, 0.250, 0.120), "trim": Color(0.280, 0.160, 0.080), "steel": Color(0.520, 0.340, 0.180), "metal": 2},
	"tactical_black": {"body": Color(0.048, 0.050, 0.054), "trim": Color(0.036, 0.038, 0.042), "steel": Color(0.090, 0.092, 0.098)},
	"titanium": {"body": Color(0.560, 0.575, 0.590), "trim": Color(0.220, 0.226, 0.234), "steel": Color(0.620, 0.630, 0.645), "metal": 2},
	"desert_gold": {"body": Color(0.620, 0.500, 0.240), "trim": Color(0.380, 0.300, 0.140), "steel": Color(0.700, 0.580, 0.280), "metal": 2},
}
# Animated skins keep the factory mesh. The weapon shader paints them from `skin`.
const SKINS := {
	"ember_pulse": 1,
	"cobalt_arc": 2,
	"verdant_volt": 3,
}
const SKIN_CHIP := {
	"ember_pulse": Color(0.92, 0.42, 0.10),
	"cobalt_arc": Color(0.18, 0.62, 0.95),
	"verdant_volt": Color(0.18, 0.78, 0.32),
}
const POLYMER := 0
const COATED := 1
const STEEL := 2
const STIPPLE := 3
const WOOD := 4
# Anodised metal whose colour turns with the angle it is seen from.
const PRISMA := 8

static var _made := {}
static var _order: Array[String] = []


## This model file with a finish, and without any triangle that lies inside one of the
## `cuts` boxes. Paint leaves out whatever is inside the `bare` ones.
static func dressed(file: String, look: String, finish: String, cuts: Array, bare: Array = []) -> Mesh:
	var source: Mesh = Forge.mesh(file) if Forge.has(file) else load(FOLDER + file + ".res")
	if source == null or (cuts.is_empty() and not PAINT.has(finish)):
		return source
	var key := "%s|%s|%s|%s" % [file, look, finish, cuts]
	if _made.has(key):
		_order.erase(key)
		_order.append(key)
		return _made[key]
	var mesh := ArrayMesh.new()
	for i in source.get_surface_count():
		var arrays := source.surface_get_arrays(i)
		if not cuts.is_empty():
			arrays[Mesh.ARRAY_INDEX] = _without(arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_INDEX], cuts)
		if PAINT.has(finish):
			var before: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			var after := painted(before, look, finish)
			if not bare.is_empty():
				var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				for v in points.size():
					for box: AABB in bare:
						if box.has_point(points[v]):
							after[v] = before[v]
			arrays[Mesh.ARRAY_COLOR] = after
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_made[key] = mesh
	_order.append(key)
	if _order.size() > KEEP:
		_made.erase(_order.pop_front())
	return mesh


static func _without(points: PackedVector3Array, index: PackedInt32Array, cuts: Array) -> PackedInt32Array:
	var gone := PackedByteArray()
	gone.resize(points.size())
	for v in points.size():
		for c in cuts.size():
			var at := points[v]
			var low: Vector3 = (cuts[c] as AABB).position
			var high: Vector3 = (cuts[c] as AABB).end
			if at.x >= low.x and at.x <= high.x and at.y >= low.y and at.y <= high.y and at.z >= low.z and at.z <= high.z:
				gone[v] = gone[v] | (1 << c)
	var kept := PackedInt32Array()
	for i in range(0, index.size(), 3):
		if (gone[index[i]] & gone[index[i + 1]] & gone[index[i + 2]]) == 0:
			kept.append(index[i])
			kept.append(index[i + 1])
			kept.append(index[i + 2])
	return kept


static func painted(colors: PackedColorArray, look: String, finish: String) -> PackedColorArray:
	var made := colors.duplicate()
	var seen := {}
	for i in made.size():
		var ink := made[i]
		var known: Variant = seen.get(ink)
		if known == null:
			known = tint(ink, look, finish)
			seen[ink] = known
		made[i] = known
	return made


## What one colour of the model becomes. `look` is how the weapon is built: "metal" for a
## coated receiver, "wood" for wooden furniture, "light" for a pale receiver with dark parts,
## and "frame" for one where paint goes on the plastic and the slide or receiver stays dark.
static func tint(ink: Color, look: String, finish: String) -> Color:
	var paint: Dictionary = PAINT[finish]
	var kind := int(ink.a * 16.0)
	if kind == POLYMER and fposmod(ink.a * 16.0, 1.0) > 0.75:
		if paint.has("metal"):
			return _with(paint["steel"], STEEL)
		return _with(paint["trim" if paint.has("trim") else "steel"], COATED)  # the sculpted parts' bright trim
	var bright := maxf(ink.r, maxf(ink.g, ink.b))
	var vivid := bright - minf(ink.r, minf(ink.g, ink.b))
	if kind == STEEL:
		if paint.has("metal") and vivid < 0.10:
			return _with(paint["steel"], PRISMA if int(paint["metal"]) == PRISMA else STEEL)
		# Cartridges and brass beads keep their own colour.
		return _with(paint["steel"], STEEL) if paint.has("steel") and vivid < 0.10 else ink
	if kind > WOOD:
		return ink
	if kind != WOOD and (vivid > 0.30 or bright > 0.80 or bright < 0.10):
		return ink  # sight dots, safety marks and dark recesses
	var pale := kind != WOOD and bright > 0.40
	if paint.has("metal"):
		if kind == COATED or pale:
			return _with(paint["body"], int(paint["metal"]))
		return _with(paint["trim"], STIPPLE if kind == STIPPLE else POLYMER)
	if finish == "silver":
		if kind == COATED:
			return _with(paint["body"], STEEL)
		return Color(0.149, 0.161, 0.165, ink.a) if pale else ink
	if finish == "black":
		return _with(paint["body" if kind in [COATED, WOOD] else "trim"], POLYMER if kind == WOOD else kind)
	match look:
		"wood":
			return _with(paint["body"], POLYMER) if kind == WOOD else ink
		"light":
			return _with(paint["body"], kind) if pale else (_with(paint["trim"], kind) if kind == POLYMER else ink)
		"frame":
			return _with(paint["body"], kind) if kind == POLYMER else (_with(paint["trim"], kind) if kind == STIPPLE else ink)
	if kind == STIPPLE:
		return ink
	return _with(paint["body" if kind == COATED else "trim"], kind)


## The picture of a finish for its button: one flat colour, or a sweep of them for Prisma.
static func chip(finish: String, size: Vector2i) -> Texture2D:
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	# A little darker than the paint, which is how it looks on a shaded weapon.
	var flat := Color("3A4048")
	if PAINT.has(finish):
		flat = ((PAINT[finish]["body"] as Color) * 0.62).linear_to_srgb()
	elif SKIN_CHIP.has(finish):
		flat = Color(0.08, 0.085, 0.09)
	flat.a = 1.0
	for x in size.x:
		for y in size.y:
			var t := (float(x) / size.x + float(y) / size.y) * 0.5
			var ink := flat * (1.12 - 0.30 * t)
			if finish == "prisma":
				# The same sweep the weapon shader runs through.
				ink = Color.from_hsv(fposmod(0.50 + 0.42 * t, 1.0), 0.72, 0.80)
			elif finish == "standard" and x + size.y - y > (size.x + size.y) / 2:
				ink = ink.darkened(0.45)
			elif SKIN_CHIP.has(finish):
				var glow: Color = SKIN_CHIP[finish]
				var vein := absf(sin((float(x) * 0.28 + float(y) * 0.11)))
				ink = flat.lerp(glow, smoothstep(0.62, 0.96, vein) * 0.85)
			image.set_pixel(x, y, ink)
	return ImageTexture.create_from_image(image)


static func skin_id(finish: String) -> int:
	return int(SKINS.get(finish, 0))


static func is_skin(finish: String) -> bool:
	return SKINS.has(finish)


## Put the chosen skin on every weapon-shader piece under this model. Geometry stays as it is.
static func dress_skin(root: Node, finish: String) -> void:
	if root == null:
		return
	var look := skin_id(finish)
	var shader: Shader = preload("res://shaders/weapon.gdshader")
	for piece: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var paint := piece.material_override as ShaderMaterial
		if paint == null or paint.shader != shader:
			continue
		piece.set_instance_shader_parameter("skin", look)


static func _with(color: Color, kind: int) -> Color:
	return Color(color.r, color.g, color.b, (kind + 0.5) / 16.0)
