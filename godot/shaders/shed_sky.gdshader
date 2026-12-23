shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
// City night above the Depot's glass roof: violet dark, sodium glow low down, slow chimney smoke.
uniform vec3 zenith : source_color = vec3(0.10, 0.07, 0.19);
uniform vec3 middle : source_color = vec3(0.25, 0.14, 0.33);
uniform vec3 horizon : source_color = vec3(0.92, 0.47, 0.20);
uniform vec3 smoke : source_color = vec3(0.42, 0.24, 0.36);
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
	vec3 sky = mix(horizon, middle, smoothstep(0.0, 0.34, up));
	sky = mix(sky, zenith, smoothstep(0.25, 0.85, up));
	vec2 flow = d.xz / (up + 0.35) * 1.5 + vec2(TIME * 0.012, TIME * 0.004);
	float cloud = noise(flow) * 0.65 + noise(flow * 2.3 + 7.0) * 0.35;
	sky = mix(sky, smoke, smoothstep(0.50, 0.54, cloud) * smoothstep(0.05, 0.3, up) * 0.55);
	sky = mix(sky, smoke * 1.35, smoothstep(0.64, 0.67, cloud) * smoothstep(0.05, 0.3, up) * 0.45);
	ALBEDO = sky;
}
