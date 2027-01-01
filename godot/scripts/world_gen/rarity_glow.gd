extends RefCounted
## A gun that lies in the world glows in the colour of its condition: along its own outline, and in a
## soft light behind it. The outline is drawn by the gun's own shader and costs nothing more; the
## light is one flat sheet, shared by every gun of a tier.

const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Beam := preload("res://scripts/world_gen/loot_beam.gd")

## How strong the outline is and how solid the light behind it, by tier.
const EDGE: Array[float] = [0.55, 0.60, 0.95, 1.1, 1.25, 1.25]
const LIGHT: Array[float] = [0.46, 0.46, 0.62, 0.70, 0.78, 0.78]
const LOOK := "
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled;

uniform vec4 tint : source_color;
uniform float strength;

void vertex() {
	// It faces the camera, a hand's breadth behind the gun, which so stays in front of it.
	vec4 middle = MODELVIEW_MATRIX[3];
	middle.xyz += normalize(middle.xyz) * 0.22;
	float size = length(MODEL_MATRIX[0].xyz);
	POSITION = PROJECTION_MATRIX * vec4(middle.xyz + vec3(VERTEX.xy * vec2(size, size * 0.8), 0.0), 1.0);
}

void fragment() {
	float out_by = min(length(UV - 0.5) * 2.0, 1.0);
	float near = 1.0 - out_by;
	ALBEDO = tint.rgb * (1.0 + 0.35 * near * near);
	ALPHA = strength * near * near * (3.0 - 2.0 * near) * (0.92 + 0.08 * sin(TIME * 1.9));
}
"

static var _shader: Shader
static var _coats: Dictionary[int, ShaderMaterial] = {}
static var _sheet: QuadMesh


## The outline, on every part of a weapon model.
static func dress(gun: Node3D, tier: int) -> void:
	var colour := Color(Rarity.color_of(tier), EDGE[Rarity.clamp_tier(tier)])
	for part: MeshInstance3D in gun.find_children("*", "MeshInstance3D", true, false):
		part.set_instance_shader_parameter(&"rarity", colour)


## The light behind something `long` metres from end to end.
static func light(tier: int, long: float) -> MeshInstance3D:
	tier = Rarity.clamp_tier(tier)
	if _sheet == null:
		_sheet = QuadMesh.new()
	if not _coats.has(tier):
		if _shader == null:
			_shader = Shader.new()
			_shader.code = LOOK
		var coat := ShaderMaterial.new()
		coat.shader = _shader
		coat.set_shader_parameter(&"tint", Beam.lit(tier, Beam.RING_HDR[tier]))
		coat.set_shader_parameter(&"strength", LIGHT[tier])
		_coats[tier] = coat
	var shown := MeshInstance3D.new()
	shown.name = "RarityLight"
	shown.mesh = _sheet
	shown.material_override = _coats[tier]
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shown.scale = Vector3.ONE * clampf(long * 1.5, 0.95, 1.65)
	shown.visibility_range_end = Beam.CULL
	return shown


static func clear() -> void:
	_coats.clear()
	_shader = null
	_sheet = null
