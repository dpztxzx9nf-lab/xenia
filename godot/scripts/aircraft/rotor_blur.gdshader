shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// A rotor turning too fast to see: a thin veil, soft streaks where the blades pass, and the
// painted tips drawn out into a ring.

uniform float amount = 0.0;
uniform float turn = 0.0;
uniform float blades = 4.0;
uniform vec4 tint : source_color = vec4(0.10, 0.11, 0.13, 1.0);
uniform vec4 tips : source_color = vec4(0.97, 0.70, 0.09, 1.0);

void fragment() {
	vec2 spot = UV * 2.0 - 1.0;
	float r = length(spot);
	float streak = pow(abs(cos((atan(spot.y, spot.x) + turn) * blades * 0.5)), 10.0);
	float disc = smoothstep(1.0, 0.985, r) * smoothstep(0.05, 0.16, r);
	float ring = smoothstep(0.945, 0.955, r) * smoothstep(1.0, 0.985, r);
	ALBEDO = mix(tint.rgb, tips.rgb, ring);
	ALPHA = amount * disc * (0.15 + 0.20 * streak + 0.12 * ring);
}
