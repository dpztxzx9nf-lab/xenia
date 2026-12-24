shader_type spatial;
// Painted steel, concrete and timber that has stood in salt air for years. The vertex colour is
// the paint and its alpha says how weathered the piece is: dirt first, then rust that starts in
// patches and runs down the sides.
uniform sampler2D skin : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grime : source_color, filter_linear_mipmap, repeat_enable;
uniform float rough = 0.7;
uniform float shine = 0.4;
uniform float rusts = 1.0;
uniform float lift = 1.3;
varying float upright;
varying vec2 seed;

// The dirt texture stretched to run evenly from 0 to 1.
float patches(vec2 at) {
	return clamp((texture(grime, at).g - 0.61) * 7.0 + 0.5, 0.0, 1.0);
}

void vertex() {
	upright = 1.0 - abs(normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y);
	// Repeated props share a mesh, so each one reads the dirt from its own place.
	seed = fract(MODEL_MATRIX[3].xz * vec2(0.137, 0.171));
}

void fragment() {
	vec3 grain = texture(skin, UV).rgb * lift;
	float broad = patches(UV * 0.13 + seed);
	float fine = patches(UV * 0.61 + seed * 3.0);
	float run = patches(vec2(UV.x * 0.9, UV.y * 0.045) + seed);
	float mask = broad * 0.5 + fine * 0.3 + mix(0.1, run * 0.2, upright);
	float wear = COLOR.a;
	vec3 paint = COLOR.rgb * grain;
	paint *= mix(1.0, 0.68 + mask * 0.6, 0.3 + wear * 0.6);
	float start = mix(0.86, 0.46, wear);
	float rust = smoothstep(start, start + 0.07, mask) * smoothstep(0.06, 0.3, wear) * rusts;
	vec3 oxide = mix(vec3(0.27, 0.165, 0.125), vec3(0.50, 0.31, 0.20), fine);
	ALBEDO = mix(paint, oxide, rust * 0.92);
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = 0.6;
	ROUGHNESS = mix(rough, 0.95, rust);
	SPECULAR = mix(shine, 0.1, rust);
}
