extends Node3D
## A clean vertical light pillar and a ground ring for a dropped pickup.
## GL Compatibility safe: unshaded StandardMaterial3D only, no custom shaders.
## Far beams hide themselves so a field of crates stays cheap.

const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Grade := preload("res://scripts/world_grade.gd")

const CULL := 78.0
const HEIGHT := [2.4, 3.1, 4.0, 5.0, 6.2]
const WIDTH := [0.045, 0.055, 0.07, 0.085, 0.10]
const ALPHA := [0.18, 0.28, 0.40, 0.52, 0.64]
## Brightest HDR channel of each pillar. Common stays under the AgX glow cut;
## uncommon and rare sit just over it, epic richer, legendary radiant.
const GLOW_HDR := [0.78, 1.22, 1.34, 1.50, 1.72]
const RING_HDR := [0.42, 1.18, 1.28, 1.42, 1.60]

var tier := Rarity.Tier.COMMON
var _pillar: MeshInstance3D
var _ring: MeshInstance3D
var _paint: StandardMaterial3D
var _ring_paint: StandardMaterial3D
var _age := 0.0

static var _pillars: Dictionary[int, StandardMaterial3D] = {}
static var _rings: Dictionary[int, StandardMaterial3D] = {}


## The pillar starts `over` metres up, so that it stands over a small thing and not through it.
func setup(what: int, over := 0.0) -> void:
	tier = Rarity.clamp_tier(what)
	name = "LootBeam"
	_paint = _pillar_paint(tier)
	_ring_paint = _ring_paint_of(tier)
	_pillar = MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = WIDTH[tier] * 0.35
	tube.bottom_radius = WIDTH[tier]
	tube.height = HEIGHT[tier] - over
	tube.radial_segments = 10
	tube.rings = 1
	_pillar.mesh = tube
	_pillar.material_override = _paint
	_pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pillar.position.y = (HEIGHT[tier] + over) * 0.5
	_pillar.visibility_range_end = CULL
	add_child(_pillar)
	_ring = MeshInstance3D.new()
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(1.35 + 0.12 * float(tier), 1.35 + 0.12 * float(tier))
	_ring.mesh = sheet
	_ring.material_override = _ring_paint
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.position.y = 0.04
	_ring.visibility_range_end = CULL
	add_child(_ring)


func tint() -> Color:
	return Rarity.color_of(tier)


## Brightest HDR channel of the pillar emission, for glow checks.
func pillar_hdr() -> float:
	return hdr_of(_paint)


func ring_hdr() -> float:
	return hdr_of(_ring_paint)


static func emission_of(what: int, ring := false) -> Color:
	var tier := Rarity.clamp_tier(what)
	var colour := Rarity.color_of(tier)
	var peak := maxf(colour.r, maxf(colour.g, colour.b))
	var target: float = RING_HDR[tier] if ring else GLOW_HDR[tier]
	var lift := target / maxf(peak, 0.001)
	return Color(colour.r * lift, colour.g * lift, colour.b * lift)


static func hdr_of(paint: StandardMaterial3D) -> float:
	if paint == null or not paint.emission_enabled:
		return 0.0
	var lit := paint.emission * paint.emission_energy_multiplier
	return maxf(lit.r, maxf(lit.g, lit.b))


static func glow_cut() -> float:
	return Grade.GLOW_FROM


func _process(delta: float) -> void:
	_age += delta
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam:
		var gap := global_position.distance_to(cam.global_position)
		visible = gap < CULL
		if not visible:
			return
	var pulse := 0.92 + 0.08 * sin(_age * (2.2 + 0.3 * float(tier)))
	if _pillar:
		_pillar.scale = Vector3(pulse, 1.0, pulse)
	if _ring:
		_ring.scale = Vector3.ONE * (0.96 + 0.04 * sin(_age * 3.0))


static func _pillar_paint(what: int) -> StandardMaterial3D:
	if not _pillars.has(what):
		var colour := Rarity.color_of(what)
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		paint.albedo_color = Color(colour, ALPHA[what])
		paint.emission_enabled = true
		paint.emission = emission_of(what)
		paint.emission_energy_multiplier = 1.0
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		paint.disable_receive_shadows = true
		_pillars[what] = paint
	return _pillars[what]


static func _ring_paint_of(what: int) -> StandardMaterial3D:
	if not _rings.has(what):
		var colour := Rarity.color_of(what)
		var fade := Gradient.new()
		fade.offsets = PackedFloat32Array([0.0, 0.55, 0.72, 0.86, 1.0])
		fade.colors = PackedColorArray([
			Color(colour, 0.0), Color(colour, 0.08), Color(colour, 0.55), Color(colour, 0.18), Color(colour, 0.0),
		])
		var spread := GradientTexture2D.new()
		spread.width = 64
		spread.height = 64
		spread.gradient = fade
		spread.fill = GradientTexture2D.FILL_RADIAL
		spread.fill_from = Vector2(0.5, 0.5)
		spread.fill_to = Vector2(1.0, 0.5)
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow.albedo_texture = spread
		glow.albedo_color = Color(1, 1, 1, 0.92)
		glow.emission_enabled = true
		glow.emission = emission_of(what, true)
		glow.emission_energy_multiplier = 1.0
		glow.cull_mode = BaseMaterial3D.CULL_DISABLED
		_rings[what] = glow
	return _rings[what]


static func clear() -> void:
	_pillars.clear()
	_rings.clear()
