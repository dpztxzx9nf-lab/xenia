extends RefCounted
## How a base greenhouse is put together: a painted frame on a timber skirt, raised beds down both
## sides of an aisle, lamps over them, the light switch by the door, the rainwater barrel at the
## corner and the prep bench at the far end. The door looks at -z.
##
## This is only the look and the measures. greenhouse_unit.gd keeps what is alive in it.

const Kit := preload("res://scripts/map_kit.gd")
const Props := preload("res://scripts/world_gen/poi_generator_mesh.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")

const HALF := 2.6
const SKIRT := 0.42
const EAVE := 2.1
const RIDGE := 3.2
const DOOR := 0.75  # Half the width of the way in.
const BAR := 0.09
const BED := Vector3(1.2, 0.44, 1.4)
## In the order that the tiers add them.
const BEDS: Array[Vector2] = [Vector2(-1.85, -1.55), Vector2(1.85, -1.55), Vector2(-1.85, 0.0), Vector2(1.85, 0.0), Vector2(-1.85, 1.55), Vector2(1.85, 1.55)]
const LAMP_Y := 2.0
const SWITCH := Vector3(0.98, 1.28, -2.48)
const BARREL := Vector3(1.5, 0.0, -3.1)
const BENCH := Vector3(0.0, 0.0, 2.2)
const BARREL_LOW := 0.14
const BARREL_FULL := 0.92

const GROW_TINT := Color("FFD9A0")
## Over the 1.15 from which world_grade.gd lets things glow, and well short of white-out.
const GROW_GLOW := 1.7
const SOIL_DRY := Color("8A6A4A")
const SOIL_WET := Color("3A281C")
const WATER := Color("3F6F7C")

static var _lamp_on: StandardMaterial3D
static var _lamp_off: StandardMaterial3D


static func lamp_paint(on: bool) -> StandardMaterial3D:
	if _lamp_on == null:
		_lamp_on = Boot.matte(GROW_TINT.darkened(0.4))
		_lamp_on.emission_enabled = true
		_lamp_on.emission = GROW_TINT
		_lamp_on.emission_energy_multiplier = GROW_GLOW
		_lamp_off = Boot.matte(Color("5B5852"))
	return _lamp_on if on else _lamp_off


## Everything that never changes, as one mesh and one body.
static func shell(trim: Color, timber: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "Shell"
	var kit := Kit.new()
	kit.ground_shade = false
	var body := StaticBody3D.new()
	body.name = "Frame"
	body.set_meta(&"surface", "wood")
	_draw_skirt(kit, body, timber)
	_draw_frame(kit, body, trim)
	_draw_bench(kit, body)
	_draw_barrel(kit, body, trim)
	var drawn: MeshInstance3D = kit.commit(root, Kit.painted())["main"]
	drawn.visibility_range_end = 400.0
	root.add_child(body)
	_words(root, "GROW LIGHTS", SWITCH + Vector3(0, 0.34, 0.06))
	# Read from an arm's length, so it is painted on the switch itself.
	var plaque := root.get_child(-1) as Label3D
	plaque.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	plaque.pixel_size = 0.0012
	plaque.position = SWITCH + Vector3(0, -0.1, 0.05)
	_words(root, "RAINWATER", BARREL + Vector3(0, 1.75, 0))
	_words(root, "PREP BENCH", BENCH + Vector3(0, 1.5, -0.1))
	return root


static func _words(root: Node3D, text: String, at: Vector3) -> void:
	Props.words(root, text, at, Props.CREAM)
	var label := root.get_child(-1) as Label3D
	label.font_size = 26
	label.outline_size = 6
	label.outline_modulate = Color(0, 0, 0, 0.8)
	label.visibility_range_end = 9.0


static func _block(body: StaticBody3D, at: Vector3, size: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = size
	shape.shape = block
	shape.position = at
	body.add_child(shape)


## Set a little into the ground, as nothing in a yard is quite level.
static func _draw_skirt(kit: Kit, body: StaticBody3D, timber: Color) -> void:
	var long := HALF * 2.0 + 0.16
	var walls: Array[Array] = [
		[Vector3(-HALF, 0, 0), Vector3(0.16, 0, long)], [Vector3(HALF, 0, 0), Vector3(0.16, 0, long)],
		[Vector3(0, 0, HALF), Vector3(long, 0, 0.16)],
	]
	var side := HALF - DOOR
	for way: float in [-1.0, 1.0]:
		walls.append([Vector3(way * (DOOR + side * 0.5), 0, -HALF), Vector3(side + 0.08, 0, 0.16)])
	for wall in walls:
		var at: Vector3 = wall[0]
		var size: Vector3 = wall[1]
		_block(body, at + Vector3.UP * SKIRT * 0.5, size + Vector3.UP * SKIRT)
		for k in 2:
			kit.box(at + Vector3.UP * (SKIRT * (k + 0.5) * 0.5), size + Vector3.UP * (SKIRT * 0.5 - 0.015), timber.darkened(0.08 * k), Basis.IDENTITY, 0.02)
		kit.box(at + Vector3.DOWN * 0.15, size + Vector3.UP * 0.3, timber.darkened(0.3))


static func _draw_frame(kit: Kit, body: StaticBody3D, trim: Color) -> void:
	var post := func(x: float, z: float) -> void: kit.box(Vector3(x, (SKIRT + EAVE) * 0.5, z), Vector3(BAR, EAVE - SKIRT, BAR), trim, Basis.IDENTITY, 0.015)
	var bar := func(a: Vector3, b: Vector3) -> void: kit.tube(a, b, BAR * 0.5, trim, 6)
	for x: float in [-HALF, HALF]:
		for k in 4:
			var z := lerpf(-HALF, HALF, k / 3.0)
			post.call(x, z)
			bar.call(Vector3(x, EAVE, z), Vector3(0, RIDGE, z))
		bar.call(Vector3(x, EAVE, -HALF - 0.1), Vector3(x, EAVE, HALF + 0.1))
		# The gutter that feeds the barrel.
		kit.box(Vector3(x + signf(x) * 0.09, EAVE - 0.03, 0), Vector3(0.11, 0.07, HALF * 2.0 + 0.24), P.STEEL_DARK)
	bar.call(Vector3(0, RIDGE, -HALF - 0.1), Vector3(0, RIDGE, HALF + 0.1))
	post.call(0.0, HALF)
	for x: float in [-DOOR, DOOR]:
		post.call(x, -HALF)
	for z: float in [-HALF, HALF]:
		bar.call(Vector3(-HALF, EAVE, z), Vector3(HALF, EAVE, z))
		# Boarded gables, slat over slat.
		for k in 4:
			var low := lerpf(EAVE, RIDGE, k / 4.0) + 0.04
			var wide := HALF * 2.0 * (1.0 - (k + 0.55) / 4.0)
			kit.box(Vector3(0, low + 0.12, z), Vector3(wide, 0.23, 0.04), trim.darkened(0.1 + 0.05 * (k % 2)))
		var gable := CollisionShape3D.new()
		var hull := ConvexPolygonShape3D.new()
		var points := PackedVector3Array()
		for deep: float in [-0.03, 0.03]:
			points.append_array([Vector3(-HALF, EAVE, z + deep), Vector3(HALF, EAVE, z + deep), Vector3(0, RIDGE, z + deep)])
		hull.points = points
		gable.shape = hull
		body.add_child(gable)
	# The rails that the lamps hang from.
	for x: float in [-1.85, 1.85]:
		kit.tube(Vector3(x, LAMP_Y + 0.2, -HALF), Vector3(x, LAMP_Y + 0.2, HALF), 0.02, P.STEEL_DARK, 5)
	kit.box(SWITCH, Vector3(0.2, 0.3, 0.09), P.SLATE)
	kit.tube(SWITCH + Vector3(0, 0.15, 0), Vector3(SWITCH.x, EAVE, SWITCH.z), 0.012, P.RUBBER, 5)


static func _draw_bench(kit: Kit, body: StaticBody3D) -> void:
	var top := BENCH + Vector3.UP * 0.88
	kit.box(top, Vector3(1.7, 0.07, 0.62), P.TIMBER_LIGHT)
	kit.box(BENCH + Vector3.UP * 0.3, Vector3(1.55, 0.04, 0.5), P.TIMBER)
	for x: float in [-0.76, 0.76]:
		for z: float in [-0.24, 0.24]:
			kit.box(BENCH + Vector3(x, 0.43, z), Vector3(0.08, 0.86, 0.08), P.TIMBER_DARK)
	_block(body, BENCH + Vector3.UP * 0.46, Vector3(1.7, 0.92, 0.62))
	# A mortar, a rack of bottles, and pots on the shelf below.
	kit.tube(top + Vector3(-0.5, 0.03, -0.05), top + Vector3(-0.5, 0.15, -0.05), 0.06, P.STONE, 9, 0.1)
	kit.tube(top + Vector3(-0.48, 0.1, -0.05), top + Vector3(-0.38, 0.27, -0.08), 0.018, P.STONE_LIGHT, 6)
	kit.box(top + Vector3(0.45, 0.06, 0.12), Vector3(0.5, 0.05, 0.14), P.TIMBER_DARK)
	for k in 4:
		var foot := top + Vector3(0.27 + k * 0.12, 0.08, 0.12)
		kit.tube(foot, foot + Vector3.UP * 0.13, 0.035, [P.BRICK, P.SAGE][k % 2], 7)
		kit.tube(foot + Vector3.UP * 0.13, foot + Vector3.UP * 0.18, 0.014, P.CREAM, 6)
	for k in 3:
		var foot := BENCH + Vector3(-0.45 + k * 0.4, 0.32, 0)
		kit.tube(foot, foot + Vector3.UP * 0.18, 0.08, P.BRICK, 9, 0.11)


static func _draw_barrel(kit: Kit, body: StaticBody3D, trim: Color) -> void:
	var sides := 12
	for k in sides:
		var way := TAU * (k + 0.5) / sides
		var out := Vector3(cos(way), 0, sin(way))
		kit.box(BARREL + out * 0.36 + Vector3.UP * 0.5, Vector3(0.05, 1.0, 0.2), P.TIMBER.darkened(0.07 * (k % 3)), Basis(Vector3.UP, -way))
	for y: float in [0.16, 0.5, 0.84]:
		for k in sides:
			var way := TAU * (k + 0.5) / sides
			kit.box(BARREL + Vector3(cos(way), 0, sin(way)) * 0.392 + Vector3.UP * y, Vector3(0.014, 0.06, 0.216), P.STEEL_DARK, Basis(Vector3.UP, -way))
	kit.plate(_ring(0.34, sides), 0.02, 0.06, P.TIMBER_DARK, false)
	_block(body, BARREL + Vector3.UP * 0.5, Vector3(0.72, 1.0, 0.72))
	# Down from the gutter, over the rim.
	var spout := Vector3(HALF + 0.09, EAVE - 0.05, -HALF - 0.08)
	kit.tube(spout, spout + Vector3.DOWN * 0.45, 0.035, trim.darkened(0.15), 7)
	kit.tube(spout + Vector3.DOWN * 0.45, BARREL + Vector3(0.12, 1.08, 0.08), 0.035, trim.darkened(0.15), 7)
	# The hand pump on the well pipe beside it.
	var pump := BARREL + Vector3(-0.52, 0, 0)
	kit.tube(pump + Vector3.DOWN * 0.2, pump + Vector3.UP * 1.15, 0.05, P.GREEN, 8)
	kit.tube(pump + Vector3.UP * 1.0, pump + Vector3(0.24, 1.03, 0), 0.028, P.GREEN, 7)
	kit.box(pump + Vector3(0, 1.18, 0), Vector3(0.14, 0.08, 0.14), P.GREEN.darkened(0.15))


static func _ring(reach: float, sides: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for k in sides:
		points.append(Vector2(BARREL.x, BARREL.z) + Vector2.from_angle(TAU * k / sides) * reach)
	return points


## [where it stands, its size, whether it is overhead] for every pane. Each stands on y = 0 in its
## own space and looks outwards along +z.
static func panes() -> Array[Array]:
	var found: Array[Array] = []
	var tall := EAVE - SKIRT - BAR * 0.5
	var bay := HALF * 2.0 / 3.0
	for way: float in [-1.0, 1.0]:
		for k in 3:
			var z := (k - 1) * bay
			found.append([Transform3D(Basis(Vector3.UP, way * PI * 0.5), Vector3(way * HALF, SKIRT, z)), Vector2(bay - BAR, tall), false])
	for way: float in [-1.0, 1.0]:
		found.append([Transform3D(Basis.IDENTITY, Vector3(way * HALF * 0.5, SKIRT, HALF)), Vector2(HALF - BAR, tall), false])
	for way: float in [-1.0, 1.0]:
		found.append([Transform3D(Basis(Vector3.UP, PI), Vector3(way * (HALF + DOOR) * 0.5, SKIRT, -HALF)), Vector2(HALF - DOOR - BAR, tall), false])
	var slope := Vector2(HALF, RIDGE - EAVE)
	for way: float in [-1.0, 1.0]:
		var up := Vector3(-way * slope.x, slope.y, 0).normalized()
		var out := Vector3(way * slope.y, slope.x, 0).normalized()
		for k in 3:
			var foot := Vector3(way * HALF, EAVE + 0.03, (k - 1) * bay) + up * 0.06
			found.append([Transform3D(Basis(up.cross(out), up, out), foot), Vector2(bay - BAR, slope.length() - 0.12), true])
	return found


## A raised bed: boards round it, and the soil by itself as "Soil", since that darkens with water.
static func bed() -> Node3D:
	var root := Node3D.new()
	root.name = "Bed"
	var kit := Kit.new()
	kit.ground_shade = false
	for way: float in [-1.0, 1.0]:
		for k in 2:
			var tint := P.TIMBER.darkened(0.1 * k)
			var y := BED.y * (k + 0.5) * 0.5
			kit.box(Vector3(way * (BED.x * 0.5 - 0.03), y, 0), Vector3(0.06, BED.y * 0.5 - 0.012, BED.z), tint)
			kit.box(Vector3(0, y, way * (BED.z * 0.5 - 0.03)), Vector3(BED.x - 0.12, BED.y * 0.5 - 0.012, 0.06), tint.darkened(0.06))
		for end: float in [-1.0, 1.0]:
			kit.box(Vector3(way * (BED.x * 0.5 - 0.09), BED.y * 0.5 - 0.05, end * (BED.z * 0.5 - 0.09)), Vector3(0.07, BED.y + 0.16, 0.07), P.TIMBER_DARK)
	kit.commit(root, Kit.painted())["main"].visibility_range_end = 120.0
	var earth := Kit.new()
	earth.ground_shade = false
	var top := BED.y - 0.07
	# Raked into five ridges.
	for k in 5:
		var z := (k - 2) * 0.25
		var across := BED.x * 0.5 - 0.06
		for way: float in [-1.0, 1.0]:
			earth.quad(Vector3(-across, top, z + way * 0.126), Vector3(across, top, z + way * 0.126), Vector3(across, top + 0.05, z), Vector3(-across, top + 0.05, z), Vector3(0, 1, way * 0.4), Color.WHITE if k % 2 else Color(0.93, 0.93, 0.93))
	var soil: MeshInstance3D = earth.commit(root, Kit.painted())["main"]
	soil.name = "Soil"
	soil.visibility_range_end = 120.0
	var crop := MeshInstance3D.new()
	crop.name = "Crop"
	crop.position.y = top + 0.04
	crop.visibility_range_end = 120.0
	root.add_child(crop)
	var body := StaticBody3D.new()
	body.name = "Body"
	body.set_meta(&"surface", "wood")
	_block(body, Vector3.UP * BED.y * 0.5, BED)
	root.add_child(body)
	return root


## Dry soil is pale and dull, watered soil dark with a faint sheen.
static func wet_soil(paint: StandardMaterial3D, water: float) -> void:
	paint.albedo_color = SOIL_DRY.lerp(SOIL_WET, smoothstep(0.0, 0.7, water))
	paint.roughness = lerpf(0.95, 0.5, water)


## One lamp over a bed: a hood on two wires, and the tubes as "Tube".
static func lamp() -> Node3D:
	var root := Node3D.new()
	root.name = "GrowLamp"
	var kit := Kit.new()
	kit.ground_shade = false
	kit.box(Vector3.ZERO, Vector3(0.42, 0.06, 1.15), P.SLATE)
	for z: float in [-0.45, 0.45]:
		kit.tube(Vector3(0, 0.03, z), Vector3(0, 0.2, z), 0.008, P.RUBBER, 4)
	kit.commit(root, Kit.painted())["main"].visibility_range_end = 120.0
	var tubes := Kit.new()
	tubes.ground_shade = false
	for x: float in [-0.11, 0.11]:
		tubes.box(Vector3(x, -0.045, 0), Vector3(0.09, 0.035, 1.05), Color.WHITE)
	var tube: MeshInstance3D = tubes.commit(root, null)["main"]
	tube.name = "Tube"
	tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tube.visibility_range_end = 220.0
	return root


## The lever and the light of the switch. Up is on.
static func lever() -> Node3D:
	var root := Node3D.new()
	root.name = "Lever"
	root.position = SWITCH + Vector3(-0.03, 0, 0.05)
	Props.box(root, Vector3(0, 0.05, 0.02), Vector3(0.05, 0.12, 0.04), P.RED)
	return root


static func water_disc() -> MeshInstance3D:
	var disc := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.34
	mesh.bottom_radius = 0.34
	mesh.height = 0.02
	mesh.radial_segments = 14
	disc.mesh = mesh
	disc.name = "Water"
	disc.position = BARREL + Vector3.UP * BARREL_LOW
	var paint := Boot.matte(WATER)
	paint.roughness = 0.12
	paint.metallic_specular = 0.6
	disc.material_override = paint
	disc.visibility_range_end = 60.0
	return disc


static func pump_handle() -> Node3D:
	var root := Node3D.new()
	root.name = "PumpHandle"
	root.position = BARREL + Vector3(-0.52, 1.2, 0)
	Props.box(root, Vector3(-0.2, 0.02, 0), Vector3(0.46, 0.04, 0.05), Props.STEEL)
	return root
