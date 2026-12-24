shader_type spatial;
render_mode specular_disabled;
// A sun-bleached desert highway. UV is in metres: x across from the middle, y along. The red
// vertex channel is 1 where passing is forbidden; green and blue drop the left and right edge
// line where something joins. Lines are drawn here rather than as meshes, so they stay sharp.
uniform float paved = 5.3;
uniform float edge = 3.75;  // The white line's place. 0 for none.
uniform float middle_line = 1.0;
uniform vec3 asphalt : source_color = vec3(0.35, 0.33, 0.32);
uniform vec3 sand : source_color = vec3(0.49, 0.345, 0.26);
uniform vec3 white : source_color = vec3(0.80, 0.77, 0.70);
uniform vec3 yellow : source_color = vec3(0.80, 0.55, 0.12);
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cracks : filter_linear_mipmap_anisotropic, repeat_enable;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// How much of a pixel a line covers. Far away it fades instead of breaking up.
float stripe(float off, float half_wide, float pixel) {
	float wide = max(half_wide, pixel * 0.5);
	return clamp((wide - abs(off)) / max(pixel, 0.0001) + 0.5, 0.0, 1.0) * half_wide / wide;
}

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float du = fwidth(u);
	float dv = fwidth(v);
	float calm = 1.0 - smoothstep(0.3, 2.5, dv);
	float rough = texture(grain, UV * 0.25).g;
	float broad = texture(grain, UV * vec2(0.05, 0.021)).g;
	float crack = texture(cracks, UV * vec2(0.10, 0.075)).r;

	vec3 road = asphalt * (0.95 + 0.10 * hash(vec2(floor(v / 13.0), step(0.0, u))) * calm);
	road *= 0.78 + rough * 0.5;
	// Paler wheel tracks, and a dark oil line down each lane.
	float lane = abs(abs(u) - 1.9);
	road *= 1.0 + 0.09 * (1.0 - smoothstep(0.1, 0.55, abs(lane - 0.85)));
	road *= 1.0 - 0.08 * (1.0 - smoothstep(0.0, 0.5, lane));
	// Cracks, sealed with tar here and there.
	road *= 1.0 - 0.24 * (1.0 - smoothstep(0.0, 0.032, crack)) * calm * smoothstep(0.44, 0.56, broad);
	vec2 cell = vec2(floor(v / 19.0), step(0.0, u));
	vec2 spot = vec2(abs(u) - 1.9 - (hash(cell + 3.0) - 0.5), fract(v / 19.0) * 19.0 - 9.0);
	vec2 size = vec2(0.7 + hash(cell + 5.0) * 0.8, 1.0 + hash(cell + 9.0) * 2.4);
	road *= 1.0 - 0.17 * step(0.80, hash(cell)) * step(abs(spot.x), size.x) * step(abs(spot.y), size.y) * calm;

	float worn = smoothstep(0.18, 0.42, rough * 0.6 + broad * 0.55);
	float gap = 1.0 - stripe(mod(v, 12.0) - 2.0, 2.0, dv);
	float middle = mix(stripe(u, 0.075, du) * (1.0 - gap), stripe(abs(u) - 0.17, 0.065, du), step(0.5, COLOR.r));
	road = mix(road, yellow, middle * middle_line * (0.55 + 0.4 * worn));
	float side = 1.0 - mix(COLOR.g, COLOR.b, step(0.0, u));
	road = mix(road, white, stripe(abs(u) - edge, 0.07, du) * step(0.1, edge) * side * (0.5 + 0.4 * worn));

	// Sand creeps in from both sides in uneven tongues.
	vec3 dust = sand * (0.78 + rough * 0.45);
	float drift = paved - abs(u) - broad * 1.5 + rough * 0.7;
	float cover = 1.0 - smoothstep(-0.15, 0.75, drift);
	float film = (1.0 - smoothstep(0.2, 2.8, drift)) * 0.32 + 0.04;
	road = mix(road, dust, film);
	float on = clamp((paved - abs(u)) / max(du, 0.0001) + 0.5, 0.0, 1.0);
	ALBEDO = mix(dust, road, on * (1.0 - cover));
	ROUGHNESS = 1.0;
}
