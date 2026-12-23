shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
// Storm dome for the Substation: layered cloud shelves and rare, soft lightning.

uniform vec3 zenith : source_color = vec3(0.045, 0.10, 0.15);
uniform vec3 belly : source_color = vec3(0.12, 0.25, 0.29);
uniform vec3 horizon : source_color = vec3(0.42, 0.68, 0.64);
uniform vec3 bolt : source_color = vec3(0.70, 0.95, 0.90);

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
	// Project onto a flat cloud ceiling so shelves run away to the horizon.
	vec2 plane = d.xz / (up + 0.16) * 1.35 + vec2(TIME * 0.012, TIME * 0.005);
	float mass = noise(plane) * 0.58 + noise(plane * 2.3 + 7.1) * 0.28 + noise(plane * 5.1 + 3.7) * 0.14;
	// A few flat steps keep the clouds bold instead of smoky.
	float shelf = smoothstep(0.34, 0.38, mass) * 0.36 + smoothstep(0.48, 0.52, mass) * 0.34 + smoothstep(0.61, 0.65, mass) * 0.30;
	vec3 sky = mix(belly, zenith, shelf);
	sky = mix(horizon, sky, smoothstep(0.0, 0.34, up));
	float beat = floor(TIME / 9.0);
	float age = fract(TIME / 9.0) * 9.0 - hash(vec2(beat, 3.0)) * 5.0;
	float flash = step(0.0, age) * exp(-age * 2.2) * smoothstep(0.0, 0.12, age);
	float side = hash(vec2(beat, 8.0)) * 6.283;
	float near = max(dot(normalize(d.xz + 0.0001), vec2(cos(side), sin(side))), 0.0);
	sky += bolt * flash * pow(near, 5.0) * (1.0 - shelf * 0.6) * smoothstep(0.75, 0.05, up) * 0.55;
	ALBEDO = sky;
}
