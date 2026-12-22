shader_type spatial;
render_mode cull_disabled;
// Torn clothes and hair. Holes are cut out of the albedo alpha.

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_map : filter_linear_mipmap_anisotropic;
uniform vec3 tint = vec3(1.0);
// Lifts the painted colors to match the brightness of the arena.
uniform float exposure = 1.4;

void fragment() {
	vec4 cloth = texture(albedo_map, UV);
	vec3 detail = texture(detail_map, UV).rgb;
	// The inside of a garment is in shadow.
	ALBEDO = cloth.rgb * tint * exposure * (FRONT_FACING ? 1.0 : 0.45);
	ALPHA = cloth.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	NORMAL_MAP = vec3(detail.rg, 1.0);
	ROUGHNESS = detail.b;
	SPECULAR = 0.25;
}
