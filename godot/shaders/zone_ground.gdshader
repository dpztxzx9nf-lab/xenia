shader_type spatial;
render_mode specular_disabled;
// Bright meadow grass over warm bare earth. The red vertex channel says how much grass
// grows, green how fresh it is and blue how deep in the woods it is. The textures only
// break up the flat color a little, and only close by.
uniform sampler2D soil_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 soil_color : source_color = vec3(0.50, 0.40, 0.27);
uniform vec3 grass_fresh : source_color = vec3(0.27, 0.42, 0.15);
uniform vec3 grass_dry : source_color = vec3(0.38, 0.45, 0.17);
uniform vec3 woods : source_color = vec3(0.20, 0.33, 0.14);

void fragment() {
	vec3 soil = texture(soil_albedo, UV).rgb;
	vec3 grass = texture(grass_albedo, UV).rgb;
	// Larger, turned readings hide the repeat from far away.
	float broad = texture(soil_albedo, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * UV * 0.083).g * 1.5;
	float wide = texture(soil_albedo, mat2(vec2(0.3, -0.95), vec2(0.95, 0.3)) * UV * 0.019).g * 1.5;
	float near = 1.0 - smoothstep(12.0, 70.0, -VERTEX.z);
	float cover = smoothstep(0.35, 0.65, COLOR.r + (grass.g - 0.35) * 0.9 + (broad - 0.5) * 0.5);
	vec3 meadow = mix(grass_dry, grass_fresh, smoothstep(0.35, 0.62, COLOR.g + (wide - 0.5) * 0.25));
	meadow = mix(meadow, woods, smoothstep(0.25, 0.9, COLOR.b) * 0.8);
	meadow *= mix(1.0, 0.72 + grass.g * 0.8, near * 0.55);
	vec3 earth = soil_color * mix(1.0, 0.66 + soil.g * 0.8, near * 0.55);
	ALBEDO = mix(earth, meadow, cover) * mix(0.90, 1.08, broad) * mix(0.92, 1.06, wide);
	NORMAL_MAP = mix(texture(soil_normal, UV).rgb, texture(grass_normal, UV).rgb, cover);
	NORMAL_MAP_DEPTH = 0.45 * near;
	ROUGHNESS = 1.0;
}
