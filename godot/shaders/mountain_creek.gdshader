shader_type spatial;
render_mode specular_disabled;
// Snowmelt running west down the gorge: teal glass with drifting white riffles.
varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = place.xz;
	float swell = sin(p.x * 0.45 + TIME * 1.1 + sin(p.y * 0.8) * 1.3);
	float riffle = sin(p.x * 1.7 + TIME * 2.6 + sin(p.y * 1.9 + p.x * 0.3) * 2.0) * sin(p.y * 2.3 + sin(p.x * 0.7) * 1.5);
	vec3 c = mix(vec3(0.03, 0.12, 0.13), vec3(0.06, 0.20, 0.21), smoothstep(-1.0, 1.0, swell));
	ALBEDO = mix(c, vec3(0.55, 0.66, 0.68), smoothstep(0.66, 0.98, riffle) * 0.6);
	ROUGHNESS = 0.6;
}
