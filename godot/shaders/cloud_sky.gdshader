shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, depth_draw_never, fog_disabled;
// Above the weather: a sea of pink-topped cloud below the horizon, clear turquoise overhead.
uniform vec3 sun_way = vec3(-0.6, 0.5, 0.6);
varying vec3 way;

void vertex() {
	way = normalize(VERTEX);
}

float puff(vec2 p) {
	float v = sin(p.x * 1.3 + sin(p.y * 0.9) * 1.6) + sin(p.y * 1.7 - sin(p.x * 0.7) * 1.4);
	v += 0.6 * sin(p.x * 3.1 + p.y * 1.9) + 0.4 * sin(p.y * 4.7 - p.x * 2.3);
	return v * 0.25 + 0.5;
}

void fragment() {
	vec3 d = normalize(way);
	float a = atan(d.z, d.x);
	vec3 c = mix(vec3(0.99, 0.86, 0.80), vec3(0.55, 0.86, 0.86), smoothstep(0.0, 0.24, d.y));
	c = mix(c, vec3(0.10, 0.55, 0.68), smoothstep(0.18, 0.95, d.y));
	// Heaped clouds standing on the horizon.
	float top = 0.055 + 0.05 * sin(a * 3.0) * sin(a * 7.0 + 1.0) + 0.028 * abs(sin(a * 13.0)) + 0.012 * abs(sin(a * 31.0));
	float bank = smoothstep(top + 0.006, top - 0.006, d.y);
	c = mix(c, mix(vec3(0.93, 0.68, 0.70), vec3(1.0, 0.93, 0.88), clamp(d.y / max(top, 0.01), 0.0, 1.0)), bank * step(0.0, d.y));
	if (d.y < 0.0) {
		vec2 p = d.xz / max(-d.y, 0.02) * 1.6;
		float near = smoothstep(0.03, 0.30, -d.y);
		float v = puff(p) ;
		vec3 sea = mix(vec3(0.80, 0.62, 0.72), vec3(1.0, 0.92, 0.88), smoothstep(0.30, 0.62, v));
		sea = mix(sea, vec3(0.44, 0.60, 0.72), (1.0 - smoothstep(0.10, 0.26, v)) * 0.8);
		c = mix(vec3(0.95, 0.78, 0.77), sea, near);
	}
	float s = dot(d, normalize(sun_way));
	c = mix(c, vec3(1.0, 0.95, 0.80), smoothstep(0.93, 1.0, s) * 0.5);
	c = mix(c, vec3(1.0, 0.98, 0.90), smoothstep(0.9970, 0.9978, s));
	ALBEDO = pow(c, vec3(1.3));
}
