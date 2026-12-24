shader_type spatial;
render_mode unshaded, shadows_disabled;
// Cold grey-green Pacific under an overcast sky. Vertex red is depth, 0 at the waterline to 1 in
// deep water. Green is the distance to the nearest shore, rock or hull, 0 to 1 over 30 m.
uniform vec3 deep : source_color = vec3(0.135, 0.235, 0.265);
uniform vec3 shallow : source_color = vec3(0.30, 0.42, 0.40);
uniform vec3 sky_low : source_color = vec3(0.735, 0.775, 0.79);
uniform vec3 sky_high : source_color = vec3(0.47, 0.545, 0.595);
uniform vec3 foam : source_color = vec3(0.87, 0.90, 0.90);
uniform vec3 sun_way = vec3(-0.5, 0.6, 0.35);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.86);
varying vec3 spot;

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

float swell(vec2 p, float calm) {
	float t = TIME;
	float h = noise(vec2(p.x * 0.052 + t * 0.16, p.y * 0.020)) * 2.3;
	h += noise(mat2(vec2(0.86, 0.5), vec2(-0.5, 0.86)) * p * vec2(0.17, 0.09) + vec2(t * 0.30, 0.0)) * 0.85;
	h += noise(p * vec2(0.46, 0.33) + vec2(t * 0.55, -t * 0.2)) * 0.34 * calm;
	h += noise(p * vec2(1.35, 1.05) + vec2(t * 0.8, t * 0.5)) * 0.10 * calm * calm;
	return h;
}

void vertex() {
	spot = VERTEX;
}

void fragment() {
	vec2 p = spot.xz;
	float far = -VERTEX.z;
	float calm = 1.0 - smoothstep(40.0, 320.0, far);
	float step_size = 0.25 + far * 0.004;
	float here = swell(p, calm);
	vec3 n = normalize(vec3(here - swell(p + vec2(step_size, 0.0), calm), step_size * 2.2, here - swell(p + vec2(0.0, step_size), calm)));
	n = normalize(mix(n, vec3(0.0, 1.0, 0.0), 0.35 + 0.45 * smoothstep(60.0, 700.0, far)));
	vec3 look = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	float edge_on = clamp(1.0 - dot(-look, n), 0.0, 1.0);
	float mirror = 0.03 + 0.80 * pow(edge_on, 4.2);
	vec3 bounce = reflect(look, n);
	vec3 above = mix(sky_low, sky_high, smoothstep(0.02, 0.55, abs(bounce.y)));
	float depth = smoothstep(0.0, 0.75, COLOR.r);
	vec3 water = mix(shallow, deep, depth) * (0.80 + 0.13 * here);
	water = mix(water, above, mirror);
	water += sun_color * pow(max(dot(bounce, normalize(sun_way)), 0.0), 90.0) * 0.35;
	// Surf: lines of foam that roll in and break up, then a lacy edge at the waterline.
	float off = COLOR.g * 30.0;
	float lace = noise(p * 0.55 + vec2(TIME * 0.12, 0.0)) * 0.6 + noise(p * 1.7 - vec2(0.0, TIME * 0.16)) * 0.4;
	float roll = sin(off * 0.62 + TIME * 0.75 + noise(p * 0.07) * 7.0);
	float surf = smoothstep(0.55, 1.0, roll) * (1.0 - smoothstep(6.0, 22.0, off)) * smoothstep(0.34, 0.62, lace);
	surf = max(surf, (1.0 - smoothstep(0.4, 3.4 + sin(TIME * 0.6 + p.y * 0.12) * 1.1, off)) * smoothstep(0.26, 0.55, lace));
	float caps = smoothstep(0.80, 0.90, noise(p * vec2(0.13, 0.05) + vec2(TIME * 0.09, 0.0))) * smoothstep(0.52, 0.75, lace) * 0.55;
	ALBEDO = mix(water, foam, clamp(max(surf * 0.9, caps * (1.0 - smoothstep(90.0, 320.0, far))), 0.0, 1.0));
}
