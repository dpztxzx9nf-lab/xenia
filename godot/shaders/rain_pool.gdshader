shader_type spatial;
render_mode specular_schlick_ggx;
// Shallow standing water: dark, glossy, picking up the sky at low angles, with drop rings.
uniform vec3 deep : source_color = vec3(0.13, 0.22, 0.24);
uniform vec3 sky : source_color = vec3(0.40, 0.62, 0.60);
uniform float rings = 1.0;
varying vec2 ground;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	ground = VERTEX.xz;
}

void fragment() {
	vec2 cell = floor(ground * 1.6);
	vec2 spot = fract(ground * 1.6) - 0.5;
	float beat = TIME * 1.1 + hash(cell) * 7.0;
	vec2 off = vec2(hash(cell + floor(beat)), hash(cell + floor(beat) + 9.0)) * 0.4 - 0.2;
	float wide = fract(beat) * 0.42;
	float dist = length(spot - off);
	float ring = smoothstep(0.035, 0.0, abs(dist - wide)) * (1.0 - fract(beat)) * rings;
	float glance = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	ALBEDO = mix(deep, sky * 0.6, glance * 0.7);
	EMISSION = sky * (0.10 + glance * 0.42 + ring * 0.22);
	ROUGHNESS = 0.16;
	SPECULAR = 0.75;
}
