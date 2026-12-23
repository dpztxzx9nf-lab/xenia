shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
// Harbor fog: one pale blanket, darker overhead, with soft slow banks and a dim white sun.
uniform vec3 fog : source_color = vec3(0.663, 0.729, 0.769);
uniform vec3 high : source_color = vec3(0.43, 0.53, 0.61);
uniform vec3 bank : source_color = vec3(0.76, 0.81, 0.83);
uniform vec3 sun_way = vec3(0.42, 0.74, 0.52);
varying vec3 ray;

void vertex() {
	ray = VERTEX;
}

void fragment() {
	vec3 d = normalize(ray);
	float up = max(d.y, 0.0);
	float way = atan(d.z, d.x);
	vec3 sky = mix(fog, high, smoothstep(0.10, 0.85, up));
	// Three long banks with rolling tops, each paler and lower than the one behind.
	for (int i = 0; i < 3; i++) {
		float n = float(i);
		float top = 0.42 - n * 0.12 + 0.045 * sin(way * (2.0 + n) + n * 2.1 + TIME * 0.008) + 0.025 * sin(way * (5.0 + n * 2.0) - n + TIME * 0.011);
		sky = mix(sky, mix(high, fog, 0.45 + n * 0.25), smoothstep(top + 0.02, top - 0.02, up) * 0.55);
	}
	sky = mix(sky, fog, smoothstep(0.12, 0.0, up));
	float near = dot(d, normalize(sun_way));
	sky = mix(sky, bank, smoothstep(0.90, 1.0, near) * 0.6);
	sky = mix(sky, vec3(0.95, 0.96, 0.93), smoothstep(0.9972, 0.9977, near));
	ALBEDO = sky;
}
