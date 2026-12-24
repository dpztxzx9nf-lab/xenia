shader_type spatial;
render_mode specular_disabled;
// Red desert sand. The red vertex channel is packed, pale earth where people drive and walk,
// green is scree washed down from the cliffs and blue is a dry wash. Textures only break up
// the flat colour a little, and only close by.
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cracks : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 red_sand : source_color = vec3(0.475, 0.275, 0.19);
uniform vec3 pale_sand : source_color = vec3(0.51, 0.34, 0.25);
uniform vec3 packed : source_color = vec3(0.47, 0.345, 0.27);
uniform vec3 scree : source_color = vec3(0.465, 0.25, 0.165);
uniform vec3 wash : source_color = vec3(0.56, 0.43, 0.335);

void fragment() {
	vec2 p = UV;
	float near = 1.0 - smoothstep(10.0, 70.0, -VERTEX.z);
	float fine = texture(grain, p * 0.2).g;
	float broad = texture(grain, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 0.019).g;
	float wide = texture(grain, mat2(vec2(0.3, -0.95), vec2(0.95, 0.3)) * p * 0.0047).g;
	vec3 c = mix(red_sand, pale_sand, smoothstep(0.30, 0.62, wide * 0.75 + broad * 0.35));
	c = mix(c, scree, smoothstep(0.15, 0.85, COLOR.g + (broad - 0.45) * 0.8));
	c = mix(c, wash, smoothstep(0.30, 0.75, COLOR.b + (broad - 0.45) * 0.6) * 0.8);
	c = mix(c, packed, smoothstep(0.30, 0.70, COLOR.r + (broad - 0.45) * 0.7) * 0.85);
	// Dried mud in the washes and on packed ground.
	float mud = texture(cracks, p * 0.34).r;
	c *= 1.0 - 0.11 * (1.0 - smoothstep(0.0, 0.07, mud)) * smoothstep(0.42, 0.55, broad) * near * smoothstep(0.35, 0.8, max(COLOR.b, COLOR.r * 0.7));
	c *= mix(1.0, 0.74 + fine * 0.62, 0.35 + near * 0.5);
	c *= mix(0.92, 1.08, broad);
	ALBEDO = c;
	NORMAL_MAP = texture(bumps, p * 0.2).rgb;
	NORMAL_MAP_DEPTH = 0.55 * near;
	ROUGHNESS = 1.0;
}
