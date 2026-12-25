shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

// One flat, bold colour with just enough shade to look round, by day and by night alike.

uniform vec3 tint : source_color = vec3(1.0);

void fragment() {
	float side = dot(normalize(NORMAL), normalize(vec3(-0.45, 0.65, 0.6)));
	ALBEDO = tint * mix(0.42, 1.0, smoothstep(-0.5, 0.55, side)) + vec3(smoothstep(0.93, 0.97, side) * 0.45);
}
