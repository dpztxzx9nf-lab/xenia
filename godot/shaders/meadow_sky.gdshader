shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, depth_draw_never, fog_disabled;
// Clear aqua afternoon with tall, flat-bottomed clouds standing round the horizon.
uniform vec3 sun_way = vec3(-0.6, 0.6, -0.4);
varying vec3 way;

void vertex() {
	way = normalize(VERTEX);
}

float puff(float a, float h, float n, float seed, float tall) {
	float cell = floor(a * n);
	float x = fract(a * n) - 0.5;
	float r = fract(sin(cell * 91.7 + seed) * 4375.5);
	float base = 0.05 + r * 0.05;
	float top = 0.0;
	for (int i = 0; i < 4; i++) {
		float k = float(i);
		float s = fract(sin((cell + k * 7.3) * 37.1 + seed) * 951.3);
		float cx = (k - 1.5) * 0.19 + (s - 0.5) * 0.08;
		float w = 0.13 + s * 0.07;
		float d = (x - cx) / w;
		top = max(top, sqrt(max(0.0, 1.0 - d * d)) * tall * (0.45 + 0.55 * s) * (1.0 - abs(k - 1.5) * 0.22));
	}
	return step(0.35, r) * smoothstep(0.0, 0.006, h - base) * smoothstep(0.0, 0.006, base + top - h) * (0.55 + 0.45 * clamp((h - base) / max(tall, 0.01) * 1.8, 0.0, 1.0));
}

void fragment() {
	vec3 d = normalize(way);
	float h = clamp(d.y, 0.0, 1.0);
	float a = atan(d.z, d.x) / 6.2831853 + 0.5;
	vec3 c = mix(vec3(0.74, 0.93, 0.88), vec3(0.30, 0.74, 0.86), smoothstep(0.0, 0.30, h));
	c = mix(c, vec3(0.10, 0.46, 0.76), smoothstep(0.22, 0.95, h));
	float far = puff(a, h, 11.0, 3.0, 0.15);
	c = mix(c, mix(vec3(0.60, 0.80, 0.86), vec3(0.93, 0.98, 0.96), far), step(0.01, far));
	float near = puff(a + 0.03, h, 6.0, 8.0, 0.30);
	c = mix(c, mix(vec3(0.62, 0.78, 0.88), vec3(1.0, 1.0, 0.97), near), step(0.01, near));
	float s = dot(d, normalize(sun_way));
	c = mix(c, vec3(1.0, 0.98, 0.84), smoothstep(0.9965, 0.9975, s));
	c += vec3(0.25, 0.22, 0.10) * pow(max(s, 0.0), 24.0) * 0.5;
	ALBEDO = pow(c, vec3(1.3));
}
