shader_type spatial;
// Dead skin, eyes, teeth and shoes. The detail map holds the normal in red and
// green and the roughness in blue, so wet wounds and eyes catch the light.

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_map : filter_linear_mipmap_anisotropic;
uniform vec3 tint = vec3(1.0);
// Lifts the painted colors to match the brightness of the arena.
uniform float exposure = 1.4;

void fragment() {
	vec3 detail = texture(detail_map, UV).rgb;
	ALBEDO = texture(albedo_map, UV).rgb * tint * exposure;
	NORMAL_MAP = vec3(detail.rg, 1.0);
	ROUGHNESS = detail.b;
	SPECULAR = 0.42;
}
