extends Node3D
## The light of a tier of condition over a weapon that was found, or a plain one over anything else: a soft shaft that fades as it rises, and a
## pool on the ground. The better, the taller and the stronger.
## Plain materials that every light of a tier shares, and nothing that runs each frame, so a field
## of them stays cheap.

const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Grade := preload("res://scripts/world_grade.gd")

const CULL := 78.0
const HEIGHT: Array[float] = [1.5, 2.3, 3.2, 4.4, 5.8, 5.8]
const WIDTH: Array[float] = [0.26, 0.32, 0.38, 0.46, 0.54, 0.54]
## For what has no condition: ammunition is grey, armor and medkits are green.
const PLAIN: Array[Color] = [Color("B4BDC8"), Color("3ECF6E")]
const PLAIN_FAINT := 0.5  # Ammunition shows this much less than a gun that is beat up.
const ALPHA: Array[float] = [0.34, 0.40, 0.52, 0.62, 0.72, 0.72]
## Brightest HDR channel of each shaft. Common stays under the glow cut of the picture, and each
## tier above it is a little further over.
const GLOW_HDR: Array[float] = [0.78, 1.22, 1.34, 1.50, 1.72, 1.72]
const RING_HDR: Array[float] = [0.70, 1.17, 1.20, 1.25, 1.30, 1.30]

var tier := Rarity.Tier.COMMON
var plain := false
var _pillar: MeshInstance3D
var _ring: MeshInstance3D

static var _pillars: Dictionary[int, StandardMaterial3D] = {}
static var _rings: Dictionary[int, StandardMaterial3D] = {}


## The shaft starts `over` metres up, so that it stands over a small thing and not through it.
func setup(what: int, over := 0.0, is_plain := false) -> void:
	tier = Rarity.clamp_tier(what)
	plain = is_plain
	name = "LootBeam"
	var sheet := QuadMesh.new()
	sheet.size = Vector2(WIDTH[tier], maxf(HEIGHT[tier] - over, 0.4))
	_pillar = _show(sheet, _pillar_paint(tier, plain), over + sheet.size.y * 0.5)
	var pool := PlaneMesh.new()
	pool.size = Vector2.ONE * (1.3 + 0.14 * tier)
	_ring = _show(pool, _ring_paint_of(tier, plain), 0.04)


func _show(mesh: Mesh, paint: Material, high: float) -> MeshInstance3D:
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.material_override = paint
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shown.position.y = high
	shown.visibility_range_end = CULL
	add_child(shown)
	return shown


func tint() -> Color:
	return colour_of(tier, plain)


static func colour_of(what: int, is_plain: bool) -> Color:
	return PLAIN[mini(what, 1)] if is_plain else Rarity.color_of(what)


## Brightest HDR channel of the shaft, for glow checks.
func pillar_hdr() -> float:
	return hdr_of(_pillar.material_override)


func ring_hdr() -> float:
	return hdr_of(_ring.material_override)


## The colour of a tier with its brightest channel at `peak`.
static func lit(what: int, peak: float, is_plain := false) -> Color:
	var colour := colour_of(what, is_plain)
	var lift := peak / maxf(colour.r, maxf(colour.g, colour.b))
	return Color(colour.r * lift, colour.g * lift, colour.b * lift)


static func hdr_of(paint: StandardMaterial3D) -> float:
	return maxf(paint.albedo_color.r, maxf(paint.albedo_color.g, paint.albedo_color.b))


static func glow_cut() -> float:
	return Grade.GLOW_FROM


static func _coat(shape: Texture2D, tint_now: Color) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.albedo_texture = shape
	paint.albedo_color = tint_now
	return paint


static func _pillar_paint(what: int, is_plain: bool) -> StandardMaterial3D:
	var key := what + (100 if is_plain else 0)
	if not _pillars.has(key):
		# Soft to both sides, clear at the top, and gone again at the very foot.
		var picture := Image.create(32, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			var up := 1.0 - (y + 0.5) / 64.0
			for x in 32:
				var aside := absf((x + 0.5) / 16.0 - 1.0)
				picture.set_pixel(x, y, Color(1, 1, 1, pow(1.0 - aside, 2.2) * pow(1.0 - up, 1.6) * smoothstep(0.0, 0.12, up)))
		var paint := _coat(ImageTexture.create_from_image(picture), Color(lit(what, GLOW_HDR[what], is_plain), ALPHA[what] * (PLAIN_FAINT if is_plain and what == 0 else 1.0)))
		paint.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		paint.billboard_keep_scale = true
		_pillars[key] = paint
	return _pillars[key]


static func _ring_paint_of(what: int, is_plain: bool) -> StandardMaterial3D:
	var key := what + (100 if is_plain else 0)
	if not _rings.has(key):
		_rings[key] = _coat(soft_disc(), Color(lit(what, RING_HDR[what], is_plain), minf(ALPHA[what] * (PLAIN_FAINT if is_plain and what == 0 else 1.1), 1.0)))
	return _rings[key]


## White in the middle and clear at the rim, without an edge anywhere.
static func soft_disc() -> GradientTexture2D:
	var fade := Gradient.new()
	fade.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	fade.offsets = PackedFloat32Array([0.0, 0.35, 0.7, 1.0])
	fade.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0.0)])
	var disc := GradientTexture2D.new()
	disc.width = 64
	disc.height = 64
	disc.gradient = fade
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(0.5, 0.5)
	disc.fill_to = Vector2(1.0, 0.5)
	return disc


static func clear() -> void:
	_pillars.clear()
	_rings.clear()
