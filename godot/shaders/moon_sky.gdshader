shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
// Clear harbour night for the Drydock: a large low moon, sparse stars and flat haze bands.
uniform vec3 zenith : source_color = vec3(0.035, 0.075, 0.17);
uniform vec3 middle : source_color = vec3(0.06, 0.24, 0.34);
uniform vec3 horizon : source_color = vec3(0.30, 0.66, 0.68);
uniform vec3 moon : source_color = vec3(0.93, 1.0, 0.92);
uniform vec3 moon_way = vec3(0.80, 0.42, 0.43);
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
	vec3 sky = mix(horizon, middle, smoothstep(0.0, 0.26, up));
	sky = mix(sky, zenith, smoothstep(0.18, 0.75, up));
	vec3 way = normalize(moon_way);
	float near = dot(d, way);
	sky += horizon * (smoothstep(0.80, 1.0, near) * 0.22 + smoothstep(0.955, 1.0, near) * 0.30);
	vec2 grid = vec2(atan(d.z, d.x) * 34.0, d.y * 46.0);
	vec2 cell = floor(grid);
	float seed = hash(cell);
	vec2 spot = fract(grid) - 0.5 - (vec2(hash(cell + 3.0), hash(cell + 7.0)) - 0.5) * 0.6;
	float star = step(0.90, seed) * smoothstep(0.075, 0.03, length(spot)) * smoothstep(0.22, 0.5, up);
	sky += vec3(0.75, 0.95, 1.0) * star * (0.4 + 0.5 * hash(cell + 1.0));
	// The moon keeps a crisp edge and three soft-edged seas.
	float disc = smoothstep(0.99690, 0.99712, near);
	vec3 side = normalize(cross(way, vec3(0.0, 1.0, 0.0)));
	vec2 face = vec2(dot(d, side), dot(d, cross(side, way))) * 26.0;
	float seas = smoothstep(0.52, 0.56, noise(face * 1.7 + 4.0));
	sky = mix(sky, moon * (1.0 - seas * 0.13), disc);
	// Long flat bands of haze cross in front of everything low down.
	float band = noise(vec2(normalize(d.xz).x * 3.1 + normalize(d.xz).y * 2.3 + TIME * 0.004, d.y * 26.0));
	sky = mix(sky, horizon * 0.82, smoothstep(0.50, 0.56, band) * smoothstep(0.34, 0.05, up) * 0.42);
	ALBEDO = sky;
}
