shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled, fog_disabled;

// Laid over a body for a moment when it is hit: its outline warms, its own colours stay.
uniform vec4 tint : source_color = vec4(0.95, 0.12, 0.08, 1.0);
uniform float strength = 0.0;

void fragment() {
	float rim = 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	ALBEDO = tint.rgb;
	ALPHA = strength * (0.10 + 0.90 * rim * rim);
}
