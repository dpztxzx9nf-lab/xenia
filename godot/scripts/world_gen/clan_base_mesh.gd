extends RefCounted
## What stands in a clan base and answers to its breaker: the breaker box, the terminal, the yard
## floodlights, the lamps indoors and the banner. The live base asks this only for the look.
##
## Anything lit is drawn unshaded and lifted over white with WorldGrade.hot, because that is all
## the glow picks up. The same few materials are shared by every base, so a breaker thrown costs
## no new ones.

const Kit := preload("res://scripts/world_gen/poi_generator_mesh.gd")

const GREEN := Color("2FBF6A")
const AMBER := Color("F2A92C")
const RED := Color("D93A2F")
const WARM := Color("FFE3A3")
const DEAD := Color("2B2622")
const POLE := 5.6
const CLOTH := Vector2(2.1, 1.3)
const FLOWN := 4.55  # How high the middle of the banner flies, and where it lies when it is down.
const FURLED := 1.0
## The colours a clan can fly.
const TINTS: Array[Color] = [Color("D93A2F"), Color("F07F2A"), Color("F2B632"), Color("2F9F5B"), Color("2C84C9"), Color("8A5CC7")]

static var _paints: Dictionary[Color, StandardMaterial3D] = {}


static func lit(tint: Color, by := WorldGrade.HOT) -> StandardMaterial3D:
	return _flat(WorldGrade.hot(tint, by))


## A lamp that is off, or barely alive.
static func dull(tint: Color, by := 0.35) -> StandardMaterial3D:
	return _flat(Color(tint.r * by, tint.g * by, tint.b * by))


static func _flat(tint: Color) -> StandardMaterial3D:
	if not _paints.has(tint):
		_paints[tint] = Boot.unshaded(tint)
	return _paints[tint]


## A steel cabinet with a big throw switch and two status lights.
static func breaker() -> Node3D:
	var root := Node3D.new()
	root.name = "Breaker"
	Kit.box(root, Vector3(0, 1.3, 0), Vector3(0.86, 1.3, 0.26), Kit.SLATE)
	Kit.box(root, Vector3(0, 1.3, 0.14), Vector3(0.76, 1.18, 0.03), Kit.SLATE_DARK)
	Kit.box(root, Vector3(0, 1.98, 0.02), Vector3(0.94, 0.08, 0.36), Kit.YELLOW)
	Kit.box(root, Vector3(0, 0.34, -0.02), Vector3(0.12, 0.66, 0.12), Kit.STEEL)
	for k in 4:
		Kit.box(root, Vector3(-0.22 + k * 0.1, 0.84, 0.165), Vector3(0.07, 0.03, 0.02), Kit.YELLOW if k % 2 else Kit.RUBBER)
	var lever := Node3D.new()
	lever.name = "Lever"
	lever.position = Vector3(0.18, 1.22, 0.17)
	root.add_child(lever)
	Kit.box(lever, Vector3(0, 0.16, 0.06), Vector3(0.06, 0.36, 0.06), Kit.STEEL)
	Kit.box(lever, Vector3(0, 0.35, 0.08), Vector3(0.24, 0.09, 0.1), Kit.RED)
	for spot: Array in [["LedA", 1.7], ["LedB", 1.5]]:
		var led := Kit.ball(root, Vector3(-0.2, spot[1], 0.17), 0.055, RED)
		led.name = spot[0]
	Kit.solid(root, Vector3(0, 1.0, 0), Vector3(0.9, 2.0, 0.3))
	_words(root, "BREAKER", Vector3(0, 2.2, 0.1))
	return root


static func _words(root: Node3D, text: String, at: Vector3) -> void:
	Kit.words(root, text, at, Kit.CREAM)
	var label := root.get_child(-1) as Label3D
	label.outline_size = 8
	label.outline_modulate = Color(0, 0, 0, 0.8)


static func set_breaker(root: Node3D, on: bool) -> void:
	(root.get_node(^"LedA") as MeshInstance3D).material_override = lit(GREEN) if on else dull(RED, 0.7)
	(root.get_node(^"LedB") as MeshInstance3D).material_override = lit(AMBER) if on else dull(DEAD, 1.0)
	(root.get_node(^"Lever") as Node3D).rotation.x = 0.0 if on else PI


## A desk with a screen, a keyboard and the clan's mark on its front.
static func terminal() -> Node3D:
	var root := Node3D.new()
	root.name = "Terminal"
	Kit.box(root, Vector3(0, 0.45, 0), Vector3(1.06, 0.9, 0.56), Kit.SLATE)
	Kit.box(root, Vector3(0, 0.92, 0.02), Vector3(1.16, 0.06, 0.64), Kit.SLATE_DARK)
	Kit.box(root, Vector3(0, 1.28, -0.08), Vector3(0.78, 0.58, 0.16), Kit.SLATE_DARK)
	var screen := Kit.box(root, Vector3(0, 1.28, 0.005), Vector3(0.68, 0.46, 0.02), DEAD)
	screen.name = "Screen"
	Kit.box(root, Vector3(0, 0.96, 0.18), Vector3(0.5, 0.03, 0.18), Kit.RUBBER)
	var mark := Kit.box(root, Vector3(0, 0.5, 0.29), Vector3(0.34, 0.34, 0.02), Kit.STEEL)
	mark.name = "Mark"
	mark.rotation.z = PI * 0.25
	var led := Kit.ball(root, Vector3(0.45, 1.0, 0.24), 0.035, RED)
	led.name = "Led"
	Kit.solid(root, Vector3(0, 0.78, 0), Vector3(1.1, 1.56, 0.58))
	_words(root, "CLAN TERMINAL", Vector3(0, 1.84, 0.1))
	return root


## The terminal keeps a battery, so it can still be read, dimly, in a blackout.
static func set_terminal(root: Node3D, on: bool, claimed: bool, tint: Color) -> void:
	(root.get_node(^"Screen") as MeshInstance3D).material_override = lit(tint.lerp(Color.WHITE, 0.2), 1.5) if on else dull(tint if claimed else AMBER, 0.4)
	(root.get_node(^"Led") as MeshInstance3D).material_override = lit(GREEN) if on else dull(RED, 0.7)
	(root.get_node(^"Mark") as MeshInstance3D).material_override = Boot.matte(tint if claimed else Kit.STEEL)


## A pole with two lamp heads. It looks along its own -z and down.
static func floodlight() -> Node3D:
	var root := Node3D.new()
	root.name = "Floodlight"
	Kit.box(root, Vector3(0, 0.06, 0), Vector3(0.6, 0.24, 0.6), Kit.SLATE_DARK)
	Kit.box(root, Vector3(0, POLE * 0.5, 0), Vector3(0.16, POLE, 0.16), Kit.SLATE)
	Kit.box(root, Vector3(0, POLE, 0), Vector3(1.3, 0.12, 0.14), Kit.SLATE_DARK)
	var heads := Node3D.new()
	heads.name = "Heads"
	heads.position = Vector3(0, POLE + 0.2, -0.05)
	heads.rotation.x = deg_to_rad(-36.0)
	root.add_child(heads)
	for x: float in [-0.4, 0.4]:
		Kit.box(heads, Vector3(x, 0, 0), Vector3(0.6, 0.42, 0.2), Kit.YELLOW)
		var lens := Kit.box(heads, Vector3(x, 0, -0.12), Vector3(0.5, 0.32, 0.05), DEAD)
		lens.name = "LensA" if x < 0.0 else "LensB"
	var beam := SpotLight3D.new()
	beam.name = "Beam"
	beam.light_color = WARM
	beam.spot_range = 24.0
	beam.spot_angle = 52.0
	beam.position.z = -0.3
	beam.shadow_enabled = false
	beam.visible = false
	heads.add_child(beam)
	Kit.solid(root, Vector3(0, POLE * 0.5, 0), Vector3(0.24, POLE, 0.24))
	return root


static func set_floodlight(root: Node3D, on: bool, night: float, near: bool) -> void:
	var paint := lit(WARM, 1.8) if on else dull(DEAD, 1.0)
	(root.get_node(^"Heads/LensA") as MeshInstance3D).material_override = paint
	(root.get_node(^"Heads/LensB") as MeshInstance3D).material_override = paint
	var beam := root.get_node(^"Heads/Beam") as SpotLight3D
	beam.visible = on and near and night > 0.02
	beam.light_energy = 6.0 * night if beam.visible else 0.0


static func lamp() -> Node3D:
	var root := Node3D.new()
	root.name = "Lamp"
	Kit.box(root, Vector3(0, 0.16, 0), Vector3(0.04, 0.32, 0.04), Kit.RUBBER)
	Kit.box(root, Vector3(0, 0.02, 0), Vector3(1.1, 0.08, 0.3), Kit.SLATE)
	var tube := Kit.box(root, Vector3(0, -0.05, 0), Vector3(0.98, 0.06, 0.18), DEAD)
	tube.name = "Tube"
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = WARM
	light.omni_range = 6.5
	light.position.y = -0.4
	light.shadow_enabled = false
	light.visible = false
	root.add_child(light)
	return root


static func set_lamp(root: Node3D, on: bool, night: float, near: bool) -> void:
	(root.get_node(^"Tube") as MeshInstance3D).material_override = lit(WARM, 1.7) if on else dull(DEAD, 1.0)
	var light := root.get_node(^"Light") as OmniLight3D
	light.visible = on and near
	light.light_energy = 0.7 + 1.1 * night if light.visible else 0.0


# The banner

## A pole with a weathered cloth that can be run up it. The cloth hangs from "Cloth".
static func banner() -> Node3D:
	var root := Node3D.new()
	root.name = "Banner"
	Kit.box(root, Vector3(0, 0.1, 0), Vector3(0.7, 0.4, 0.7), Kit.SLATE_DARK)
	Kit.drum(root, Vector3(0, 2.7, 0), 0.055, 5.4, Kit.STEEL)
	Kit.ball(root, Vector3(0, 5.45, 0), 0.11, Kit.YELLOW)
	Kit.solid(root, Vector3(0, 2.7, 0), Vector3(0.2, 5.4, 0.2))
	var cloth := Node3D.new()
	cloth.name = "Cloth"
	cloth.position.y = FURLED
	cloth.visible = false
	root.add_child(cloth)
	var sheet := MeshInstance3D.new()
	sheet.name = "Sheet"
	sheet.position.x = 0.07
	cloth.add_child(sheet)
	for side: float in [-1.0, 1.0]:
		var words := Label3D.new()
		words.name = "TagFront" if side > 0.0 else "TagBack"
		words.font_size = 96
		words.pixel_size = 0.0058
		words.outline_size = 14
		words.modulate = Kit.CREAM
		words.outline_modulate = Color(0.08, 0.07, 0.06, 0.8)
		words.position = Vector3(0.07 + CLOTH.x * 0.57, 0, side * 0.03)
		words.rotation.y = 0.0 if side > 0.0 else PI
		words.visibility_range_end = 90.0
		cloth.add_child(words)
	return root


## Dress the cloth in a clan's colours: its tag over a field with the emblem at the hoist.
static func dress_banner(root: Node3D, tag: String, tint: Color, emblem := "shield", second := Color(0, 0, 0, 0)) -> void:
	var dye := second if second.a > 0.0 else tint.lightened(0.18)
	(root.get_node(^"Cloth/Sheet") as MeshInstance3D).mesh = _cloth(tint, emblem, dye)
	(root.get_node(^"Cloth/Sheet") as MeshInstance3D).material_override = _weave()
	for side: String in ["TagFront", "TagBack"]:
		var words := root.get_node("Cloth/" + side) as Label3D
		words.text = tag
		# It has to end before the torn edge does, whatever the letters.
		var wide := ThemeDB.fallback_font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, words.font_size).x
		words.pixel_size = minf(0.0058, CLOTH.x * 0.46 / maxf(wide, 1.0))


static func _weave() -> StandardMaterial3D:
	var paint := Boot.matte(Color.WHITE)
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	return paint


## Strips of cloth, each sun-bleached or stained a little differently, with a torn fly end.
static func _cloth(tint: Color, emblem := "shield", second := Color("F2B632")) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 7
	var torn: Array[float] = [0.0, 0.2, 0.05, 0.34, 0.12, 0.26, 0.02]
	var faded: Array[float] = [0.1, 0.0, -0.05, 0.06, -0.09, 0.03, -0.16]
	for k in rows:
		var top := CLOTH.y * (0.5 - float(k) / rows)
		var foot := CLOTH.y * (0.5 - float(k + 1) / rows)
		var end := CLOTH.x - torn[k]
		var shade := tint.lightened(faded[k]) if faded[k] >= 0.0 else tint.darkened(-faded[k])
		_quad(tool, Vector2(0, foot), Vector2(end, top), shade, 0.0)
	# Hoist band, fly stripe and emblem.
	_quad(tool, Vector2(0, -CLOTH.y * 0.5), Vector2(0.1, CLOTH.y * 0.5), Kit.CREAM.darkened(0.15), 0.004)
	_quad(tool, Vector2(CLOTH.x - 0.22, -CLOTH.y * 0.5), Vector2(CLOTH.x - 0.08, CLOTH.y * 0.5), second, 0.003)
	_banner_emblem(tool, emblem)
	return tool.commit()


static func _banner_emblem(tool: SurfaceTool, emblem: String) -> void:
	for side: float in [-1.0, 1.0]:
		var middle := Vector3(0.42, 0, side * 0.012)
		match emblem:
			"wolf":
				_fan(tool, middle, side, [Vector2(0.0, 0.22), Vector2(-0.16, -0.14), Vector2(0.16, -0.14)])
			"compass":
				_fan(tool, middle, side, [Vector2(0.0, 0.24), Vector2(-0.07, 0.0), Vector2(0.07, 0.0)])
				_fan(tool, middle, side, [Vector2(0.0, -0.24), Vector2(0.07, 0.0), Vector2(-0.07, 0.0)])
			"lightning":
				_fan(tool, middle, side, [Vector2(0.05, 0.24), Vector2(-0.1, 0.02), Vector2(0.06, 0.02)])
				_fan(tool, middle, side, [Vector2(-0.05, -0.24), Vector2(0.1, -0.02), Vector2(-0.06, -0.02)])
			"crown":
				_fan(tool, middle, side, [Vector2(-0.16, -0.04), Vector2(0.0, 0.2), Vector2(0.16, -0.04)])
				_fan(tool, middle, side, [Vector2(-0.18, -0.16), Vector2(-0.18, -0.04), Vector2(0.18, -0.04)])
			"anchor":
				_fan(tool, middle, side, [Vector2(-0.04, 0.18), Vector2(0.04, 0.18), Vector2(0.04, -0.16)])
				_fan(tool, middle, side, [Vector2(-0.16, -0.06), Vector2(0.0, -0.2), Vector2(0.16, -0.06)])
			_:
				for turn in 4:
					for part: Vector2 in [Vector2(turn, 0), Vector2(turn + 1, 0), Vector2.INF]:
						tool.set_color(Kit.CREAM if turn % 2 else Kit.CREAM.darkened(0.12))
						tool.set_normal(Vector3(0, 0, side))
						tool.add_vertex(middle if part == Vector2.INF else middle + Vector3(cos(part.x * PI * 0.5) * 0.2, sin(part.x * PI * 0.5) * 0.3, 0))


static func _fan(tool: SurfaceTool, middle: Vector3, side: float, pts: Array) -> void:
	for spot: Vector2 in pts:
		tool.set_color(Kit.CREAM)
		tool.set_normal(Vector3(0, 0, side))
		tool.add_vertex(middle + Vector3(spot.x, spot.y, 0))


static func _quad(tool: SurfaceTool, low: Vector2, high: Vector2, tint: Color, out: float) -> void:
	for side: float in ([-1.0, 1.0] if out > 0.0 else [1.0]):
		for spot: Vector2 in [low, Vector2(high.x, low.y), high, low, high, Vector2(low.x, high.y)]:
			tool.set_color(tint)
			tool.set_normal(Vector3(0, 0, side))
			tool.add_vertex(Vector3(spot.x, spot.y, side * out))


## Let the wind have it.
static func wave_banner(root: Node3D, seconds: float) -> void:
	var cloth := root.get_node(^"Cloth") as Node3D
	cloth.rotation.y = 0.16 * sin(seconds * 1.7) + 0.07 * sin(seconds * 4.3)
	cloth.rotation.z = 0.025 * sin(seconds * 2.9)
