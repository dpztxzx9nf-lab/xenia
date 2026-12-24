shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;
// Flat bands of water by depth. UV.x is the depth in metres.

uniform vec3 foam : source_color = vec3(0.92, 0.98, 0.97);
uniform vec3 shallow : source_color = vec3(0.24, 0.74, 0.74);
uniform vec3 middle : source_color = vec3(0.09, 0.53, 0.67);
uniform vec3 deep : source_color = vec3(0.05, 0.36, 0.56);

void fragment() {
	float depth = UV.x;
	float soft = clamp(fwidth(depth), 0.02, 3.0);
	float lap = 0.45 + 0.18 * sin(TIME * 0.9);
	vec3 c = mix(foam, shallow, smoothstep(lap - soft * 0.5, lap + soft * 0.5, depth));
	c = mix(c, middle, smoothstep(3.6 - soft, 3.6 + soft, depth));
	c = mix(c, deep, smoothstep(14.0 - soft, 14.0 + soft, depth));
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
