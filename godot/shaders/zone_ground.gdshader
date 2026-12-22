shader_type spatial;
render_mode specular_disabled;
// Dry grass over bare soil. The red vertex channel says how much grass grows, and the
// grass texture's own brightness breaks up the border between the two.
uniform sampler2D soil_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 soil_tint : source_color = vec3(0.60, 0.53, 0.46);
uniform vec3 grass_tint : source_color = vec3(0.65, 0.56, 0.48);

void fragment() {
	vec3 soil = texture(soil_albedo, UV).rgb;
	vec3 grass = texture(grass_albedo, UV).rgb;
	// Larger, turned readings hide the repeat from far away.
	float broad = texture(soil_albedo, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * UV * 0.083).g * 1.5;
	float wide = texture(soil_albedo, mat2(vec2(0.3, -0.95), vec2(0.95, 0.3)) * UV * 0.019).g * 1.5;
	float far = smoothstep(25.0, 110.0, -VERTEX.z);
	soil = mix(soil, vec3(0.335, 0.265, 0.182), far * 0.75);
	grass = mix(grass, vec3(0.315, 0.300, 0.155), far * 0.75);
	float cover = smoothstep(0.35, 0.65, COLOR.r + (grass.g - 0.35) * 0.9 + (broad - 0.5) * 0.5);
	ALBEDO = mix(soil * soil_tint, grass * grass_tint, cover) * mix(0.72, 1.14, broad) * mix(0.72, 1.16, wide);
	NORMAL_MAP = mix(texture(soil_normal, UV).rgb, texture(grass_normal, UV).rgb, cover);
	ROUGHNESS = 1.0;
}
