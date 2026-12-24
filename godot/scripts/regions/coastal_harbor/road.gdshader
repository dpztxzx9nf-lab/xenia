shader_type spatial;
// Coast highway: worn, damp asphalt with its painted lines and gravel verges. UV is in metres,
// x across from the middle and y along. The lines are drawn here, not as meshes, so they stay
// sharp and steady at speed. The red vertex channel is 1 where passing is forbidden.
uniform sampler2D skin : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grime : source_color, filter_linear_mipmap, repeat_enable;
uniform float paved = 5.3;
uniform float edge = 3.75;  // The white line's place. 0 for none.
uniform vec3 asphalt : source_color = vec3(0.29, 0.31, 0.34);
uniform vec3 gravel : source_color = vec3(0.45, 0.42, 0.36);
uniform vec3 turf : source_color = vec3(0.335, 0.365, 0.225);
uniform vec3 white : source_color = vec3(0.87, 0.86, 0.81);
uniform vec3 yellow : source_color = vec3(0.90, 0.63, 0.10);

// The dirt texture stretched to run evenly from 0 to 1.
float patches(vec2 at) {
	return clamp((texture(grime, at).g - 0.61) * 7.0 + 0.5, 0.0, 1.0);
}

float stripe(float off, float half_wide, float pixel) {
	float wide = max(half_wide, pixel * 0.5);
	return clamp((wide - abs(off)) / max(pixel, 0.0001) + 0.5, 0.0, 1.0) * half_wide / wide;
}

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float du = fwidth(u);
	float dv = fwidth(v);
	vec3 grain = texture(skin, UV * 0.25).rgb * 1.58;
	float broad = patches(UV * vec2(0.11, 0.021));
	float fine = patches(UV * 0.31);
	vec3 road = asphalt * grain * (0.86 + broad * 0.24);
	float track = abs(abs(abs(u) - 1.88) - 0.82);
	road *= 1.0 + 0.10 * (1.0 - smoothstep(0.1, 0.55, track));
	road *= 1.0 - 0.13 * (1.0 - smoothstep(0.1, 0.7, abs(abs(u) - 1.88)));
	float worn = smoothstep(0.1, 0.5, fine) * 0.35 + 0.65;
	float gap = 1.0 - stripe(mod(v, 12.0) - 2.0, 2.0, dv);
	float middle = mix(stripe(u, 0.07, du) * (1.0 - gap), stripe(abs(u) - 0.16, 0.06, du), step(0.5, COLOR.r)) * step(0.1, edge);
	road = mix(road, yellow * (0.7 + grain * 0.35), middle * worn);
	road = mix(road, white * (0.7 + grain * 0.35), stripe(abs(u) - edge, 0.07, du) * step(0.1, edge) * worn);
	vec3 stones = gravel * (-0.2 + texture(skin, UV * 0.9).g * 1.9) * (0.8 + fine * 0.35);
	// Grass creeps in from the outside, so the verge has no straight edge against the ground.
	float creep = smoothstep(paved + 0.75, paved + 1.75, abs(u) + (patches(UV * 0.55) - 0.5) * 1.3 + (broad - 0.5) * 0.5);
	stones = mix(stones, turf * (0.45 + texture(skin, UV * 1.3).g * 0.85), creep);
	float ragged = paved + (fine - 0.5) * 0.3;
	float on = clamp((ragged - abs(u)) / max(du, 0.02) + 0.5, 0.0, 1.0);
	// Damp patches in the wheel tracks.
	float damp = smoothstep(0.62, 0.9, broad + (fine - 0.5) * 0.25) * on;
	ALBEDO = mix(stones, road * mix(1.0, 0.72, damp), on);
	NORMAL_MAP = texture(relief, UV * 0.25).rgb;
	NORMAL_MAP_DEPTH = 0.45 * (1.0 - damp * 0.7);
	ROUGHNESS = mix(0.95, 0.38, damp);
	SPECULAR = mix(0.2, 0.5, damp);
}
