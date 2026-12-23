shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
// Clear pale morning for Crossover: cream at the horizon, powder blue above, long flat combed clouds.
uniform vec3 zenith : source_color = vec3(0.36, 0.60, 0.80);
uniform vec3 middle : source_color = vec3(0.62, 0.80, 0.88);
uniform vec3 horizon : source_color = vec3(0.98, 0.93, 0.80);
uniform vec3 cloud : source_color = vec3(1.0, 0.98, 0.93);
uniform vec3 sun_way = vec3(-0.72, 0.55, -0.42);
varying vec3 ray;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	ray = VERTEX;
}

void fragment() {
	vec3 d = normalize(ray);
	float up = max(d.y, 0.0);
	vec3 sky = mix(horizon, middle, smoothstep(0.0, 0.22, up));
	sky = mix(sky, zenith, smoothstep(0.16, 0.85, up));
	float near = dot(d, normalize(sun_way));
	sky = mix(sky, cloud, smoothstep(0.86, 1.0, near) * 0.35);
	// Clouds on a flat ceiling, stretched along one wind and cut to clean shapes.
	vec2 ceiling = d.xz / (up + 0.16);
	vec2 wind = vec2(ceiling.x * 0.80 + ceiling.y * 0.60, ceiling.y * 0.80 - ceiling.x * 0.60);
	wind.x += TIME * 0.006;
	float comb = noise(vec2(wind.x * 0.55, wind.y * 3.4)) * 0.62 + noise(vec2(wind.x * 1.5, wind.y * 8.0) + 9.0) * 0.38;
	float veil = smoothstep(0.03, 0.16, up);
	sky = mix(sky, cloud, smoothstep(0.53, 0.56, comb) * veil * 0.55);
	sky = mix(sky, cloud, smoothstep(0.66, 0.68, comb) * veil * 0.6);
	sky = mix(sky, vec3(1.0, 0.97, 0.86), smoothstep(0.99815, 0.9984, near));
	ALBEDO = sky;
}
