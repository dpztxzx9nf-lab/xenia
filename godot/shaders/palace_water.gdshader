shader_type spatial;
render_mode specular_disabled;
// Clear fountain water over blue tile, with a slow net of light.
varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = place.xz * 2.2;
	float a = sin(p.x * 1.7 + sin(p.y * 1.3 + TIME * 0.9) * 1.2 + TIME * 0.5);
	float b = sin(p.y * 1.9 + sin(p.x * 1.1 - TIME * 0.7) * 1.2);
	float net = smoothstep(0.80, 0.92, 1.0 - abs(a * b));
	ALBEDO = mix(vec3(0.035, 0.30, 0.33), vec3(0.22, 0.58, 0.56), net * 0.7);
	ROUGHNESS = 1.0;
}
