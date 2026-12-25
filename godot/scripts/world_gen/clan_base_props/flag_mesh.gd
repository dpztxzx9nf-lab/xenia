extends RefCounted
## A tall compound flagpole and the wall banners of a clan base. Cloth flutters in the wind.
## Emblems are Shield, Wolf, Compass, Lightning, Crown and Anchor, drawn as flat V1 shapes.

const Kit := preload("res://scripts/world_gen/poi_generator_mesh.gd")
const Look := preload("res://scripts/world_gen/clan_base_mesh.gd")

const POLE := 8.4
const CLOTH := Vector2(2.4, 1.5)
const FLOWN := 7.15
const FURLED := 1.15
const WALL := Vector2(1.15, 1.55)
const CREAM := Color("E9E4D6")
const STEEL := Color("AAB4BC")
const SLATE := Color("353C48")
const GOLD := Color("F2B632")

const EMBLEMS: Array[String] = ["shield", "wolf", "compass", "lightning", "crown", "anchor"]
const EMBLEM_NAMES := {
	"shield": "Shield",
	"wolf": "Wolf",
	"compass": "Compass",
	"lightning": "Lightning",
	"crown": "Crown",
	"anchor": "Anchor",
}
## Saturated V1 colours a clan can fly, beside the six already on the terminal.
const COLORS: Array[Color] = [
	Color("D93A2F"), Color("F07F2A"), Color("F2B632"), Color("2F9F5B"),
	Color("2C84C9"), Color("8A5CC7"), Color("E8453C"), Color("1AA6B8"),
]


static func emblem_ok(id: String) -> bool:
	return id in EMBLEMS


static func emblem_name(id: String) -> String:
	return String(EMBLEM_NAMES.get(id, "Shield"))


static func color_ok(tint: Color) -> bool:
	for row in COLORS:
		if row.is_equal_approx(tint):
			return true
	return false


static func nearest_color(tint: Color) -> Color:
	var best := COLORS[0]
	var gap := 99.0
	for row in COLORS:
		var far := absf(row.r - tint.r) + absf(row.g - tint.g) + absf(row.b - tint.b)
		if far < gap:
			gap = far
			best = row
	return best


static func flagpole() -> Node3D:
	var root := Node3D.new()
	root.name = "Flagpole"
	Kit.box(root, Vector3(0, 0.12, 0), Vector3(0.92, 0.24, 0.92), SLATE)
	Kit.drum(root, Vector3(0, POLE * 0.5, 0), 0.07, POLE, STEEL)
	Kit.ball(root, Vector3(0, POLE + 0.08, 0), 0.13, GOLD)
	Kit.solid(root, Vector3(0, POLE * 0.5, 0), Vector3(0.22, POLE, 0.22))
	var cloth := Node3D.new()
	cloth.name = "Cloth"
	cloth.position.y = FURLED
	cloth.visible = false
	root.add_child(cloth)
	var sheet := MeshInstance3D.new()
	sheet.name = "Sheet"
	sheet.position.x = 0.08
	cloth.add_child(sheet)
	for side: float in [-1.0, 1.0]:
		var words := Label3D.new()
		words.name = "TagFront" if side > 0.0 else "TagBack"
		words.font_size = 84
		words.pixel_size = 0.006
		words.modulate = CREAM
		words.outline_size = 10
		words.outline_modulate = Color(0.08, 0.07, 0.06, 0.8)
		words.position = Vector3(0.08 + CLOTH.x * 0.58, 0, side * 0.03)
		words.rotation.y = 0.0 if side > 0.0 else PI
		words.visibility_range_end = 110.0
		cloth.add_child(words)
	_words(root, "FLAG", Vector3(0, 0.42, 0.5))
	return root


static func wall_banner() -> Node3D:
	var root := Node3D.new()
	root.name = "WallBanner"
	Kit.box(root, Vector3(0, 2.35, 0.04), Vector3(1.28, 0.08, 0.08), STEEL)
	var cloth := Node3D.new()
	cloth.name = "Cloth"
	cloth.position = Vector3(0, 1.52, 0.06)
	cloth.visible = false
	root.add_child(cloth)
	var sheet := MeshInstance3D.new()
	sheet.name = "Sheet"
	cloth.add_child(sheet)
	return root


static func dress(root: Node3D, tag: String, primary: Color, secondary: Color, emblem: String) -> void:
	var cloth := root.get_node_or_null(^"Cloth") as Node3D
	if cloth == null:
		return
	var sheet := cloth.get_node_or_null(^"Sheet") as MeshInstance3D
	if sheet:
		var wide := CLOTH if root.name == "Flagpole" or root.is_in_group(&"clan_flagpole") else WALL
		if root.name == "WallBanner":
			wide = WALL
		elif root.name == "Flagpole":
			wide = CLOTH
		sheet.mesh = cloth_mesh(wide, primary, secondary, emblem)
		sheet.material_override = Look._weave()
	for side: String in ["TagFront", "TagBack"]:
		var words := cloth.get_node_or_null(side) as Label3D
		if words == null:
			continue
		words.text = tag
		var span := ThemeDB.fallback_font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, words.font_size).x
		words.pixel_size = minf(0.006, CLOTH.x * 0.42 / maxf(span, 1.0))


static func hoist(root: Node3D, up: bool) -> void:
	var cloth := root.get_node_or_null(^"Cloth") as Node3D
	if cloth == null:
		return
	cloth.visible = up
	if root.name == "Flagpole":
		cloth.position.y = FLOWN if up else FURLED


static func wave(root: Node3D, seconds: float) -> void:
	var cloth := root.get_node_or_null(^"Cloth") as Node3D
	if cloth == null or not cloth.visible:
		return
	cloth.rotation.y = 0.18 * sin(seconds * 1.65) + 0.08 * sin(seconds * 4.1)
	cloth.rotation.z = 0.03 * sin(seconds * 2.7)
	cloth.rotation.x = 0.04 * sin(seconds * 3.3)


static func cloth_mesh(size: Vector2, primary: Color, secondary: Color, emblem: String) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 8
	for k in rows:
		var top := size.y * (0.5 - float(k) / rows)
		var foot := size.y * (0.5 - float(k + 1) / rows)
		var fade := 0.08 - 0.03 * float(k)
		var shade := primary.lightened(fade) if fade >= 0.0 else primary.darkened(-fade)
		_quad(tool, Vector2(0, foot), Vector2(size.x, top), shade)
	_quad(tool, Vector2(0, -size.y * 0.5), Vector2(0.12, size.y * 0.5), CREAM.darkened(0.12))
	_quad(tool, Vector2(size.x - 0.18, -size.y * 0.5), Vector2(size.x, size.y * 0.5), secondary)
	_emblem(tool, Vector3(size.x * 0.34, 0.02, 0.012), emblem, CREAM)
	_emblem(tool, Vector3(size.x * 0.34, 0.02, -0.012), emblem, CREAM)
	return tool.commit()


static func _emblem(tool: SurfaceTool, middle: Vector3, emblem: String, tint: Color) -> void:
	var side := 1.0 if middle.z >= 0.0 else -1.0
	match emblem:
		"wolf":
			_tri(tool, middle, Vector2(0.0, 0.22), Vector2(-0.18, -0.16), Vector2(0.18, -0.16), tint, side)
			_tri(tool, middle, Vector2(-0.16, 0.2), Vector2(-0.26, 0.02), Vector2(-0.08, 0.06), tint, side)
			_tri(tool, middle, Vector2(0.16, 0.2), Vector2(0.08, 0.06), Vector2(0.26, 0.02), tint, side)
		"compass":
			_tri(tool, middle, Vector2(0.0, 0.24), Vector2(-0.08, 0.0), Vector2(0.08, 0.0), tint, side)
			_tri(tool, middle, Vector2(0.0, -0.24), Vector2(0.08, 0.0), Vector2(-0.08, 0.0), tint.darkened(0.12), side)
			_tri(tool, middle, Vector2(0.24, 0.0), Vector2(0.0, 0.08), Vector2(0.0, -0.08), tint, side)
			_tri(tool, middle, Vector2(-0.24, 0.0), Vector2(0.0, -0.08), Vector2(0.0, 0.08), tint.darkened(0.12), side)
		"lightning":
			_tri(tool, middle, Vector2(0.04, 0.26), Vector2(-0.12, 0.02), Vector2(0.06, 0.02), tint, side)
			_tri(tool, middle, Vector2(-0.04, -0.26), Vector2(0.12, -0.02), Vector2(-0.06, -0.02), tint, side)
		"crown":
			_tri(tool, middle, Vector2(-0.2, -0.08), Vector2(-0.2, 0.06), Vector2(-0.08, -0.02), tint, side)
			_tri(tool, middle, Vector2(-0.08, -0.02), Vector2(0.0, 0.2), Vector2(0.08, -0.02), tint, side)
			_tri(tool, middle, Vector2(0.08, -0.02), Vector2(0.2, 0.06), Vector2(0.2, -0.08), tint, side)
			_quad_at(tool, middle, Vector2(-0.22, -0.16), Vector2(0.22, -0.06), tint, side)
		"anchor":
			_quad_at(tool, middle, Vector2(-0.04, -0.18), Vector2(0.04, 0.16), tint, side)
			_quad_at(tool, middle, Vector2(-0.16, 0.1), Vector2(0.16, 0.18), tint, side)
			_tri(tool, middle, Vector2(-0.2, -0.08), Vector2(-0.04, -0.2), Vector2(-0.04, -0.04), tint, side)
			_tri(tool, middle, Vector2(0.2, -0.08), Vector2(0.04, -0.04), Vector2(0.04, -0.2), tint, side)
		_:
			_tri(tool, middle, Vector2(0.0, 0.22), Vector2(-0.18, 0.08), Vector2(0.18, 0.08), tint, side)
			_quad_at(tool, middle, Vector2(-0.18, -0.08), Vector2(0.18, 0.08), tint, side)
			_tri(tool, middle, Vector2(-0.18, -0.08), Vector2(0.0, -0.24), Vector2(0.18, -0.08), tint, side)


static func _quad(tool: SurfaceTool, low: Vector2, high: Vector2, tint: Color) -> void:
	for side: float in [-1.0, 1.0]:
		for spot: Vector2 in [low, Vector2(high.x, low.y), high, low, high, Vector2(low.x, high.y)]:
			tool.set_color(tint)
			tool.set_normal(Vector3(0, 0, side))
			tool.add_vertex(Vector3(spot.x, spot.y, side * 0.004))


static func _quad_at(tool: SurfaceTool, middle: Vector3, low: Vector2, high: Vector2, tint: Color, side: float) -> void:
	for spot: Vector2 in [low, Vector2(high.x, low.y), high, low, high, Vector2(low.x, high.y)]:
		tool.set_color(tint)
		tool.set_normal(Vector3(0, 0, side))
		tool.add_vertex(middle + Vector3(spot.x, spot.y, 0))


static func _tri(tool: SurfaceTool, middle: Vector3, a: Vector2, b: Vector2, c: Vector2, tint: Color, side: float) -> void:
	for spot: Vector2 in [a, b, c]:
		tool.set_color(tint)
		tool.set_normal(Vector3(0, 0, side))
		tool.add_vertex(middle + Vector3(spot.x, spot.y, 0))


static func _words(root: Node3D, text: String, at: Vector3) -> void:
	Kit.words(root, text, at, CREAM)
	var label := root.get_child(-1) as Label3D
	label.outline_size = 8
	label.outline_modulate = Color(0, 0, 0, 0.8)
