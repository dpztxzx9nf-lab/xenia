shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
// Falling streaks: every instance loops down its own column.
uniform vec4 tint : source_color = vec4(0.75, 0.95, 0.95, 0.20);
uniform float drop = 14.0;

void vertex() {
	float seed = INSTANCE_CUSTOM.x;
	VERTEX.y += drop * (1.0 - fract(TIME * (1.15 + seed * 0.35) + seed * 17.0));
	VERTEX.x += VERTEX.y * 0.06;
}

void fragment() {
	ALBEDO = tint.rgb;
	ALPHA = tint.a;
}
