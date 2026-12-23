shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, depth_draw_never, fog_disabled;
// First light over a runway: a gold band on the horizon under long, high streaks.
uniform vec3 sun_way = vec3(0.9, 0.3, 0.1);
varying vec3 way;

void vertex() {
	way = normalize(VERTEX);
}

float soft(vec2 p) {
	return sin(p.x + sin(p.y * 1.7) * 1.3) * 0.5 + sin(p.x * 2.3 - p.y * 1.1) * 0.3;
}

void fragment() {
	vec3 d = normalize(way);
	float h = clamp(d.y, 0.0, 1.0);
	float near = max(dot(d, normalize(sun_way)), 0.0);
	vec3 c = mix(vec3(1.00, 0.80, 0.50), vec3(0.98, 0.66, 0.52), smoothstep(0.0, 0.10, h));
	c = mix(c, vec3(0.62, 0.72, 0.76), smoothstep(0.06, 0.26, h));
	c = mix(c, vec3(0.20, 0.42, 0.56), smoothstep(0.22, 0.85, h));
	float a = atan(d.z, d.x);
	float streak = soft(vec2(a * 5.0, h * 46.0));
	c = mix(c, vec3(1.0, 0.84, 0.68), smoothstep(0.30, 0.62, streak) * smoothstep(0.05, 0.14, h) * (1.0 - smoothstep(0.30, 0.60, h)) * 0.62);
	c += vec3(0.42, 0.26, 0.10) * pow(near, 14.0);
	c = mix(c, vec3(1.0, 0.96, 0.82), smoothstep(0.9975, 0.9985, near));
	ALBEDO = pow(c, vec3(1.25));
}
