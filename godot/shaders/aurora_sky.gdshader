shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, depth_draw_never, fog_disabled;
// Midnight over the mountains: deep blue, small stars, and slow green curtains of aurora.
varying vec3 way;

void vertex() {
	way = normalize(VERTEX);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec3 d = normalize(way);
	float h = clamp(d.y, 0.0, 1.0);
	float a = atan(d.x, -d.z);
	vec3 c = mix(vec3(0.22, 0.42, 0.52), vec3(0.09, 0.17, 0.36), smoothstep(0.0, 0.30, h));
	c = mix(c, vec3(0.05, 0.07, 0.20), smoothstep(0.25, 1.0, h));
	vec2 cell = vec2(a * 34.0, d.y * 40.0);
	vec2 id = floor(cell);
	float star = step(0.955, hash(id));
	vec2 off = fract(cell) - 0.5 - (vec2(hash(id + 3.0), hash(id + 7.0)) - 0.5) * 0.6;
	c += vec3(0.85, 0.92, 1.0) * star * smoothstep(0.10, 0.03, length(off)) * smoothstep(0.08, 0.3, h) * (1.0 - smoothstep(0.75, 0.9, h));
	for (int i = 0; i < 3; i++) {
		float f = float(i);
		float base = 0.17 + f * 0.13 + 0.055 * sin(a * (2.0 + f) + f * 2.1 + TIME * 0.05) + 0.03 * sin(a * 5.0 - f + TIME * 0.08);
		float rise = (d.y - base) / (0.26 - f * 0.03);
		float curtain = smoothstep(0.0, 0.05, rise) * pow(clamp(1.0 - rise, 0.0, 1.0), 2.0);
		float folds = 0.62 + 0.38 * sin(a * (26.0 + f * 9.0) + 3.0 * sin(a * 6.0 + f + TIME * 0.10));
		float reach = 0.35 + 0.65 * smoothstep(-0.5, 0.7, cos(a - 0.5 + f * 1.3));
		vec3 tint = mix(vec3(0.20, 0.95, 0.55), vec3(0.55, 0.35, 0.90), clamp(rise * 1.5, 0.0, 1.0));
		c += tint * curtain * folds * reach * 0.62;
	}
	c = mix(c, vec3(0.13, 0.24, 0.34), smoothstep(0.0, -0.12, d.y));
	ALBEDO = pow(c, vec3(1.25));
}
