shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, depth_draw_never, fog_disabled;
// Early desert morning: peach haze on the horizon, clean blue above, rows of small flat-bottomed cloud.
uniform vec3 sun_way = vec3(0.6, 0.5, 0.3);
varying vec3 way;

void vertex() {
	way = normalize(VERTEX);
}

void fragment() {
	vec3 d = normalize(way);
	float h = clamp(d.y, 0.0, 1.0);
	float a = atan(d.x, -d.z);
	vec3 c = mix(vec3(1.0, 0.84, 0.66), vec3(0.72, 0.84, 0.88), smoothstep(0.0, 0.22, h));
	c = mix(c, vec3(0.22, 0.52, 0.80), smoothstep(0.15, 0.85, h));
	for (int i = 0; i < 3; i++) {
		float f = float(i);
		float n = 5.0 + f * 3.0;
		float x = a * n / 3.14159 + f * 0.37;
		float id = floor(x);
		float u = fract(x) - 0.5;
		float wide = 0.26 + 0.12 * sin(id * 2.7 + f);
		float base = 0.16 + f * 0.13 + 0.03 * sin(id * 4.1);
		float dome = sqrt(max(0.0, 1.0 - (u * u) / (wide * wide))) * (0.05 + 0.02 * sin(id * 1.9)) * (0.82 + 0.18 * abs(sin(u * 22.0 + id)));
		float cloud = step(base, d.y) * smoothstep(base + dome, base + dome - 0.006, d.y) * step(abs(u), wide);
		c = mix(c, mix(vec3(0.95, 0.80, 0.72), vec3(1.0, 0.98, 0.94), smoothstep(base, base + 0.03, d.y)), cloud * step(0.3, sin(id * 7.3 + f * 2.0) * 0.5 + 0.5));
	}
	float s = dot(d, normalize(sun_way));
	c = mix(c, vec3(1.0, 0.92, 0.72), smoothstep(0.90, 1.0, s) * 0.55);
	c = mix(c, vec3(1.0, 0.98, 0.88), smoothstep(0.9972, 0.9979, s));
	ALBEDO = pow(c, vec3(1.3));
}
