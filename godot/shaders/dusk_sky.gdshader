shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, depth_draw_never, fog_disabled;
// The last quarter hour of light: rose low in the west, violet above, first stars.
uniform vec3 sun_way = vec3(-0.9, 0.2, 0.0);
varying vec3 way;

void vertex() {
	way = normalize(VERTEX);
}

float grain(vec3 p) {
	return fract(sin(dot(p, vec3(12.99, 78.23, 37.72))) * 43758.5);
}

void fragment() {
	vec3 d = normalize(way);
	float h = clamp(d.y, 0.0, 1.0);
	float west = dot(normalize(vec3(d.x, 0.001, d.z)), normalize(vec3(sun_way.x, 0.0, sun_way.z))) * 0.5 + 0.5;
	vec3 low = mix(vec3(0.34, 0.25, 0.50), vec3(0.98, 0.50, 0.46), smoothstep(0.25, 0.95, west));
	vec3 c = mix(low, vec3(0.42, 0.26, 0.54), smoothstep(0.02, 0.26, h));
	c = mix(c, vec3(0.13, 0.11, 0.31), smoothstep(0.18, 0.80, h));
	float a = atan(d.z, d.x);
	float bank = sin(a * 3.0 + sin(h * 21.0) * 0.8) * 0.5 + sin(h * 34.0 + a * 2.0) * 0.5;
	c = mix(c, mix(vec3(0.36, 0.22, 0.46), vec3(0.96, 0.46, 0.50), west), smoothstep(0.42, 0.52, bank) * smoothstep(0.06, 0.12, h) * (1.0 - smoothstep(0.28, 0.44, h)) * 0.75);
	vec3 cell = floor(d * 130.0);
	float star = step(0.9972, grain(cell)) * smoothstep(0.32, 0.38, length(fract(d * 130.0) - 0.5) * -1.0 + 0.72);
	c += vec3(0.85, 0.82, 1.0) * star * smoothstep(0.30, 0.55, h);
	ALBEDO = pow(c, vec3(1.35));
}
