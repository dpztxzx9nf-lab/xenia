shader_type spatial;
render_mode cull_disabled;
// One matte surface for a whole zombie. The paint map holds color, with the cloth
// that may be tinted in alpha. The relief map holds the folds in red and green and
// the glow of the eyes in blue.

uniform sampler2D paint_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief_map : filter_linear_mipmap_anisotropic;
uniform vec3 cloth_tint = vec3(1.0);
uniform bool camera_fade = false;
uniform float eye_glow = 1.6;
// Rises for a moment when a shot lands.
instance uniform float flash : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	// Let the camera see past a zombie that is right against the lens.
	if (camera_fade) {
		vec2 px = floor(FRAGCOORD.xy);
		float grain = fract(52.9829189 * fract(dot(px, vec2(0.06711056, 0.00583715))));
		if (grain > smoothstep(0.26, 0.96, length(VERTEX))) {
			discard;
		}
	}
	vec4 paint = texture(paint_map, UV);
	vec3 relief = texture(relief_map, UV).rgb;
	vec3 color = paint.rgb * mix(vec3(1.0), cloth_tint, paint.a);
	// The inside of a torn sleeve or hem is in shadow.
	color *= FRONT_FACING ? 1.0 : 0.3;
	ALBEDO = mix(color, vec3(1.0, 0.93, 0.80), flash * 0.8);
	NORMAL_MAP = vec3(relief.rg, 1.0);
	ROUGHNESS = 0.9;
	SPECULAR = 0.12;
	EMISSION = paint.rgb * relief.b * eye_glow + vec3(1.0, 0.86, 0.66) * flash * 0.35;
}
