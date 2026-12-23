shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Falling water ribbon: bold streaks sliding down.
uniform vec3 water : source_color = vec3(0.55, 0.88, 0.90);
uniform float speed = 2.4;

float hash(float n) {
	return fract(sin(n * 91.7) * 4375.5);
}

void fragment() {
	float lane = floor(UV.x * 7.0);
	float run = fract(UV.y * (1.2 + hash(lane)) - TIME * speed * (0.7 + 0.5 * hash(lane + 4.0)) + hash(lane + 2.0));
	float edge = smoothstep(0.0, 0.18, UV.x) * smoothstep(1.0, 0.82, UV.x);
	ALBEDO = water * (0.62 + 0.38 * step(0.5, run));
	ALPHA = edge * (0.30 + 0.42 * smoothstep(0.35, 0.5, run) * smoothstep(1.0, 0.85, run));
}
