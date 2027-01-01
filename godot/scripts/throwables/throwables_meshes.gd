extends RefCounted
## What the gadgets look like: one small painted mesh each, and the coats that glow.

const Kit := preload("res://scripts/map_kit.gd")

## Everything here is over WorldGrade.GLOW_FROM, so the picture grade gives it a halo.
const FLAME_GLOW := 2.6
const FLASH_GLOW := 4.0
const LED_GLOW := 3.4
const FLARE_GLOW := 5.0

const GLASS := Color("3F6B3A")
const LABEL := Color("D8C79A")
const RAG := Color("C9BBA0")
const OLIVE := Color("4E5A2E")
const OLIVE_DARK := Color("363F21")
const STEEL := Color("9AA2A8")
const DARK := Color("22252A")
const CLAY := Color("C9B98C")
const TAPE := Color("2B2E33")
const WIRE_RED := Color("B3261E")
const WIRE_BLUE := Color("2C5FA8")
const WOOD := Color("8A6238")
const FLARE_RED := Color("C5281F")

const BRICK := Vector3(0.24, 0.07, 0.15)
const STAKE := 0.52

static var _made: Dictionary[String, Mesh] = {}
static var _paint: StandardMaterial3D
static var _flame: ImageTexture
static var _soft: GradientTexture2D


static func paint() -> StandardMaterial3D:
	if _paint == null:
		_paint = Kit.painted()
		_paint.roughness = 0.55
		_paint.metallic_specular = 0.4
	return _paint


static func mesh_of(id: String) -> Mesh:
	if not _made.has(id):
		var kit := Kit.new()
		kit.ground_shade = false
		match id:
			"molotov": _bottle(kit)
			"frag": _frag(kit)
			"smoke": _smoke(kit)
			"c4": _brick(kit)
			"stake": _stake(kit)
			_: _bundle(kit)
		var holder := Node3D.new()
		_made[id] = kit.commit(holder, null)["main"].mesh
		holder.free()
	return _made[id]


static func shown(id: String) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh_of(id)
	piece.material_override = paint()
	return piece


## The bottle's neck is along +y, and its rag ends at y = 0.21.
static func _bottle(kit: Kit) -> void:
	kit.tube(Vector3(0, -0.13, 0), Vector3(0, 0.04, 0), 0.043, GLASS, 12)
	kit.tube(Vector3(0, 0.04, 0), Vector3(0, 0.09, 0), 0.043, GLASS, 12, 0.017)
	kit.tube(Vector3(0, 0.09, 0), Vector3(0, 0.15, 0), 0.017, GLASS.lightened(0.12), 10)
	kit.tube(Vector3(0, -0.085, 0), Vector3(0, 0.0, 0), 0.0445, LABEL, 12)
	kit.tube(Vector3(0, 0.12, 0), Vector3(0, 0.17, 0), 0.023, RAG, 8)
	kit.tube(Vector3(0, 0.16, 0), Vector3(0.015, 0.21, 0), 0.019, RAG.darkened(0.35), 8, 0.012)


static func _frag(kit: Kit) -> void:
	kit.tube(Vector3(0, -0.055, 0), Vector3(0, -0.025, 0), 0.028, OLIVE, 12, 0.044)
	kit.tube(Vector3(0, -0.025, 0), Vector3(0, 0.02, 0), 0.044, OLIVE, 12)
	kit.tube(Vector3(0, 0.02, 0), Vector3(0, 0.05, 0), 0.044, OLIVE, 12, 0.022)
	for y: float in [-0.022, 0.0, 0.02]:
		kit.tube(Vector3(0, y - 0.003, 0), Vector3(0, y + 0.003, 0), 0.0465, OLIVE_DARK, 12)
	kit.tube(Vector3(0, 0.05, 0), Vector3(0, 0.078, 0), 0.016, STEEL, 8)
	kit.box(Vector3(0.024, 0.052, 0), Vector3(0.05, 0.009, 0.016), STEEL, Basis(Vector3.BACK, -0.3), 0.0)
	kit.box(Vector3(0.05, 0.012, 0), Vector3(0.008, 0.075, 0.016), STEEL, Basis(Vector3.BACK, 0.08), 0.0)


## A plain can with its spoon down the side, holes in the lid and a band that says what is in it.
static func _smoke(kit: Kit) -> void:
	var grey := Color("59605F")
	kit.tube(Vector3(0, -0.072, 0), Vector3(0, -0.066, 0), 0.034, DARK, 14)
	kit.tube(Vector3(0, -0.066, 0), Vector3(0, 0.052, 0), 0.032, grey, 14)
	kit.tube(Vector3(0, 0.014, 0), Vector3(0, 0.034, 0), 0.0328, Color("D9DEE0"), 14)
	kit.tube(Vector3(0, 0.052, 0), Vector3(0, 0.060, 0), 0.034, DARK, 14, 0.024)
	kit.tube(Vector3(0, 0.060, 0), Vector3(0, 0.084, 0), 0.013, STEEL, 8)
	for i in 4:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 4.0 + 0.78)
		kit.tube(way * 0.019 + Vector3.UP * 0.056, way * 0.019 + Vector3.UP * 0.0615, 0.0045, Color("0E1012"), 6)
	kit.box(Vector3(0.020, 0.080, 0), Vector3(0.044, 0.007, 0.014), STEEL, Basis(Vector3.BACK, -0.3), 0.0)
	kit.box(Vector3(0.040, 0.030, 0), Vector3(0.006, 0.095, 0.014), STEEL, Basis(Vector3.BACK, 0.06), 0.0)
	for i in 8:
		var a := TAU * i / 8.0
		var b := TAU * (i + 1) / 8.0
		kit.tube(Vector3(-0.022 + cos(a) * 0.012, 0.074 + sin(a) * 0.012, 0), Vector3(-0.022 + cos(b) * 0.012, 0.074 + sin(b) * 0.012, 0), 0.0016, STEEL, 5)


## Lies flat with its back to -y, which goes against whatever it sticks to.
static func _brick(kit: Kit) -> void:
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(0, 0.03, side * 0.038), Vector3(BRICK.x, 0.055, 0.07), CLAY, Basis.IDENTITY, 0.008)
	for x: float in [-0.075, 0.075]:
		kit.box(Vector3(x, 0.03, 0), Vector3(0.026, 0.062, 0.156), TAPE, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.068, 0), Vector3(0.085, 0.024, 0.06), DARK, Basis.IDENTITY, 0.004)
	kit.tube(Vector3(0.035, 0.075, -0.02), Vector3(0.05, 0.17, -0.025), 0.0035, DARK, 6)
	kit.tube(Vector3(-0.04, 0.072, 0.012), Vector3(-0.1, 0.06, 0.04), 0.004, WIRE_RED, 6)
	kit.tube(Vector3(-0.04, 0.072, -0.012), Vector3(-0.1, 0.06, -0.04), 0.004, WIRE_BLUE, 6)


## Stands on y = 0, with a flare strapped to it.
static func _stake(kit: Kit) -> void:
	kit.tube(Vector3(0, -0.12, 0), Vector3(0, STAKE - 0.03, 0), 0.02, WOOD, 8)
	kit.tube(Vector3(0, STAKE - 0.03, 0), Vector3(0, STAKE, 0), 0.026, WOOD.lightened(0.12), 8, 0.02)
	kit.tube(Vector3(0, 0.30, 0), Vector3(0, 0.34, 0), 0.026, STEEL, 8)
	kit.tube(Vector3(0, 0.2, 0.04), Vector3(0, 0.46, 0.04), 0.018, FLARE_RED, 8)
	kit.tube(Vector3(0, 0.46, 0.04), Vector3(0, 0.485, 0.04), 0.013, DARK, 8)


## As it is carried: two stakes and a coil.
static func _bundle(kit: Kit) -> void:
	for x: float in [-0.04, 0.04]:
		kit.tube(Vector3(x, -0.2, 0), Vector3(-x * 0.5, 0.2, 0), 0.018, WOOD, 8)
	kit.tube(Vector3(0, -0.05, 0), Vector3(0, 0.05, 0), 0.062, STEEL, 12)
	kit.tube(Vector3(0.0, -0.08, 0.07), Vector3(0.0, 0.14, 0.07), 0.02, FLARE_RED, 8)


# Light

## Nothing but its own light, `power` times over.
static func hot(tint: Color, power: float) -> StandardMaterial3D:
	var coat := StandardMaterial3D.new()
	coat.albedo_color = Color.BLACK
	coat.roughness = 1.0
	coat.metallic_specular = 0.0
	coat.emission_enabled = true
	coat.emission = tint
	coat.emission_energy_multiplier = power
	return coat


## A soft disc of light that faces the camera.
static func halo(tint: Color, power: float) -> StandardMaterial3D:
	var coat := hot(tint, power)
	coat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	coat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	coat.billboard_keep_scale = true
	coat.disable_receive_shadows = true
	coat.albedo_texture = _disc()
	return coat


## Tongues of fire that stand upright and turn to the camera.
static func flame() -> StandardMaterial3D:
	var coat := hot(Color.WHITE, FLAME_GLOW)
	coat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	coat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	coat.billboard_keep_scale = true
	coat.disable_receive_shadows = true
	coat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if _flame == null:
		_flame = _tongue()
	coat.albedo_texture = _flame
	coat.texture_repeat = false  # Or its hot foot shows again as a line over the tip.
	coat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	coat.emission_texture = _flame
	return coat


## A drop of fire: pale yellow at its foot, orange above, red and thin at the tip.
static func _tongue() -> ImageTexture:
	var wide := 32
	var tall := 64
	var picture := Image.create_empty(wide, tall, false, Image.FORMAT_RGBA8)
	for y in tall:
		var up := 1.0 - (y + 0.5) / tall
		var half := 0.92 * pow(minf(up * 5.0, 1.0), 0.6) * pow(1.0 - up, 0.75)
		for x in wide:
			var out := absf((x + 0.5) / wide * 2.0 - 1.0 - 0.16 * sin(up * 7.0) * up)
			var body := clampf(1.0 - out / maxf(half, 0.001), 0.0, 1.0)
			var heat := clampf(body * 1.25 * (1.0 - up * 0.75), 0.0, 1.0)
			var tint := Color("C9280A").lerp(Color("FF7A14"), smoothstep(0.0, 0.4, heat)).lerp(Color("FFE08A"), smoothstep(0.45, 0.95, heat))
			tint.a = smoothstep(0.0, 0.45, body) * (1.0 - smoothstep(0.7, 1.0, up))
			picture.set_pixel(x, y, tint)
	picture.generate_mipmaps()
	return ImageTexture.create_from_image(picture)


static func _disc() -> GradientTexture2D:
	if _soft == null:
		var fall := Gradient.new()
		fall.offsets = PackedFloat32Array([0.0, 0.15, 0.5, 1.0])
		fall.colors = PackedColorArray([Color(0, 0, 0, 1), Color(0, 0, 0, 0.7), Color(0, 0, 0, 0.18), Color(0, 0, 0, 0)])
		_soft = GradientTexture2D.new()
		_soft.gradient = fall
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.width = 64
		_soft.height = 64
	return _soft
