shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
// Noon over the palace: a bare, saturated blue that bleaches to hot sand at the horizon.
uniform vec3 zenith : source_color = vec3(0.07, 0.33, 0.62);
uniform vec3 middle : source_color = vec3(0.20, 0.57, 0.74);
uniform vec3 horizon : source_color = vec3(0.93, 0.85, 0.68);
uniform vec3 sun_way = vec3(-0.26, 0.93, 0.22);
varying vec3 ray;

void vertex() {
	ray = VERTEX;
}

void fragment() {
	vec3 d = normalize(ray);
	float up = max(d.y, 0.0);
	vec3 sky = mix(horizon, middle, smoothstep(0.0, 0.30, up));
	sky = mix(sky, zenith, smoothstep(0.22, 0.95, up));
	float near = dot(d, normalize(sun_way));
	// Two clean rings of glare around a small white sun.
	sky = mix(sky, vec3(0.62, 0.84, 0.88), smoothstep(0.962, 0.966, near) * 0.22);
	sky = mix(sky, vec3(0.86, 0.94, 0.90), smoothstep(0.988, 0.990, near) * 0.35);
	sky = mix(sky, vec3(1.0, 0.98, 0.88), smoothstep(0.9975, 0.9979, near));
	ALBEDO = sky;
}
