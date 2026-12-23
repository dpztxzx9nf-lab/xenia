shader_type spatial;
render_mode unshaded, shadows_disabled;
// Molten iron: slow bright veins under drifting plates of darker crust.
varying vec3 spot;

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float blob(vec2 p) {
	return sin(p.x * 1.7 + sin(p.y * 2.3) * 0.8) * sin(p.y * 2.1 + sin(p.x * 1.1) * 0.9);
}

void fragment() {
	vec2 p = spot.xz;
	p.x -= TIME * 0.35;
	float a = blob(p) + 0.5 * blob(p * 2.3 + vec2(TIME * 0.11, 3.1));
	vec3 hot = mix(vec3(1.0, 0.30, 0.03), vec3(1.0, 0.72, 0.24), smoothstep(-0.2, 0.5, a));
	vec3 crust = vec3(0.34, 0.07, 0.03);
	ALBEDO = mix(hot, crust, smoothstep(0.62, 0.74, a) * 0.85);
}
