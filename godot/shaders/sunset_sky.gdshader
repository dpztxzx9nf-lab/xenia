shader_type sky;

uniform vec3 top_color = vec3(0.584, 0.020, 0.235);
uniform vec3 mid_color = vec3(0.882, 0.094, 0.318);
uniform vec3 coral_color = vec3(0.980, 0.267, 0.345);
uniform vec3 horizon_color = vec3(0.992, 0.361, 0.149);
uniform vec3 sun_color = vec3(0.969, 0.702, 0.090);
uniform vec3 sun_dir = vec3(0.35, 0.12, -0.92);

void sky() {
	float h = clamp(EYEDIR.y, -0.15, 1.0);
	vec3 col = mix(horizon_color, coral_color, smoothstep(-0.05, 0.18, h));
	col = mix(col, mid_color, smoothstep(0.12, 0.42, h));
	col = mix(col, top_color, smoothstep(0.38, 0.85, h));

	vec3 sun = normalize(sun_dir);
	float sun_dot = clamp(dot(EYEDIR, sun), 0.0, 1.0);
	float disc = smoothstep(0.997, 0.9992, sun_dot);
	float glow = pow(sun_dot, 24.0) * 0.55;
	col = mix(col, sun_color, glow);
	col = mix(col, sun_color, disc);

	COLOR = col;
}
