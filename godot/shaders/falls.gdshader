shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Falling water: long strands sliding down, brighter at the lip and the foot. COLOR.r is across, COLOR.g is down.
void fragment() {
	float u = COLOR.r;
	float v = COLOR.g;
	float strands = sin(u * 46.0 + sin(v * 5.0) * 0.8) * 0.5 + 0.5;
	float slip = sin(v * 26.0 - TIME * 5.5 + sin(u * 31.0) * 3.0) * 0.5 + 0.5;
	vec3 c = mix(vec3(0.42, 0.78, 0.80), vec3(0.93, 0.99, 0.97), strands * 0.5 + slip * 0.5);
	c = mix(c, vec3(1.0), smoothstep(0.82, 1.0, v) * 0.7 + smoothstep(0.08, 0.0, v) * 0.6);
	ALBEDO = pow(c, vec3(1.2));
}
