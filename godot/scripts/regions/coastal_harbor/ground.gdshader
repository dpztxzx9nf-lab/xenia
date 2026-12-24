shader_type spatial;
render_mode specular_schlick_ggx;
// Coastal ground: mossy turf, needle litter under the trees, dark basalt on anything steep, and
// wet shingle by the water. Vertex red is turf, green is wet, blue is shingle, alpha is woods.
uniform sampler2D soil_skin : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_skin : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_skin : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 turf : source_color = vec3(0.275, 0.33, 0.205);
uniform vec3 turf_dry : source_color = vec3(0.41, 0.405, 0.275);
uniform vec3 litter : source_color = vec3(0.245, 0.24, 0.175);
uniform vec3 earth : source_color = vec3(0.42, 0.36, 0.28);
uniform vec3 shingle : source_color = vec3(0.40, 0.395, 0.375);
uniform vec3 basalt : source_color = vec3(0.19, 0.205, 0.22);
uniform vec3 basalt_pale : source_color = vec3(0.29, 0.305, 0.315);
varying vec3 spot;
varying vec3 facing;

// The soil texture stretched to run evenly from 0 to 1.
float patches(vec2 at) {
	return clamp((texture(soil_skin, at).g - 0.61) * 7.0 + 0.5, 0.0, 1.0);
}

void vertex() {
	spot = VERTEX;
	facing = NORMAL;
}

void fragment() {
	vec3 n = normalize(facing);
	vec2 flat_uv = spot.xz * 0.2;
	float side = step(abs(n.x), abs(n.z));
	vec2 wall_uv = mix(spot.zy, spot.xy, side) * vec2(0.24, 0.075);
	vec3 soil = texture(soil_skin, flat_uv).rgb;
	vec3 grass = texture(turf_skin, flat_uv * 1.1).rgb;
	float broad = patches(mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * flat_uv * 0.09);
	float wide = patches(mat2(vec2(0.3, -0.95), vec2(0.95, 0.3)) * flat_uv * 0.021);
	float cracks = texture(rock_skin, wall_uv).g;
	float ledges = texture(rock_skin, wall_uv * vec2(0.31, 1.7) + 0.4).g;
	vec3 stone_flat = texture(rock_skin, flat_uv * 0.8).rgb;

	float near = 1.0 - smoothstep(20.0, 110.0, -VERTEX.z);
	vec3 meadow = mix(turf_dry, turf, smoothstep(0.2, 0.75, wide + (broad - 0.5) * 0.4));
	meadow = mix(meadow, litter, clamp(COLOR.a * 1.2, 0.0, 0.85));
	meadow *= mix(1.0, 0.12 + grass.g * 1.52, 0.35 + near * 0.4);
	vec3 bare = earth * (0.1 + soil.g * 1.48);
	float cover = smoothstep(0.3, 0.6, COLOR.r + (broad - 0.5) * 0.4);
	vec3 low = mix(bare, meadow, cover);
	vec3 stones = shingle * (-0.4 + stone_flat.g * 1.75) * (0.8 + broad * 0.4);
	low = mix(low, stones, smoothstep(0.3, 0.7, COLOR.b + (broad - 0.5) * 0.3));

	vec3 rock = mix(basalt, basalt_pale, smoothstep(0.76, 0.86, cracks * 0.6 + ledges * 0.4));
	rock *= -0.9 + cracks * 2.4;
	float steep = smoothstep(0.86, 0.68, n.y + (broad - 0.5) * 0.14);
	vec3 moss = turf * 0.62;
	rock = mix(rock, moss, smoothstep(0.42, 0.72, n.y) * smoothstep(0.35, 0.75, broad) * (1.0 - COLOR.g) * 0.75);
	vec3 tone = mix(low, rock, steep);
	tone *= mix(1.0, 0.52, COLOR.g);
	ALBEDO = tone * mix(0.86, 1.14, broad);
	NORMAL_MAP = mix(texture(turf_relief, flat_uv).rgb, texture(rock_relief, mix(flat_uv, wall_uv, steep)).rgb, max(steep, COLOR.b));
	NORMAL_MAP_DEPTH = mix(0.5, 1.1, steep) * (0.25 + 0.75 * near);
	ROUGHNESS = mix(0.96, 0.42, COLOR.g);
	SPECULAR = mix(0.15, 0.5, COLOR.g);
}
