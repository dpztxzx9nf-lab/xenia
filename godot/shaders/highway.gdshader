shader_type spatial;
render_mode specular_disabled;
// A paved road with its painted lines and gravel verges. UV is in metres: x across from the
// middle, y along. The red vertex channel is 1 where passing is forbidden. The lines are
// drawn here rather than as meshes, so they stay sharp and steady down a long straight.
uniform float paved = 5.3;
uniform float edge = 3.75;  // The white line's place. 0 for none.
uniform vec3 asphalt : source_color = vec3(0.35, 0.37, 0.41);
uniform vec3 gravel : source_color = vec3(0.70, 0.60, 0.45);
uniform vec3 white : source_color = vec3(0.96, 0.95, 0.90);
uniform vec3 yellow : source_color = vec3(0.97, 0.70, 0.09);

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
	// Laid in lengths, one lane at a time, with paler wheel tracks.
	vec3 road = asphalt * (0.97 + 0.06 * hash(vec2(floor(v / 11.0), step(0.0, u))) * calm);
	float track = abs(abs(abs(u) - 1.9) - 0.85);
	road *= 1.0 + 0.05 * (1.0 - smoothstep(0.1, 0.5, track));
	road *= 1.0 - 0.16 * stripe(fract(v / 11.0) * 11.0 - 0.1, 0.03, dv);
	// A tar-sealed repair here and there.
	vec2 cell = vec2(floor(v / 17.0), step(0.0, u));
	vec2 spot = vec2(abs(u) - 1.9 - (hash(cell + 3.0) - 0.5), fract(v / 17.0) * 17.0 - 8.0);
	vec2 size = vec2(0.6 + hash(cell + 5.0) * 0.8, 0.8 + hash(cell + 9.0) * 2.0);
	float mend = step(0.86, hash(cell)) * step(abs(spot.x), size.x) * step(abs(spot.y), size.y);
	road *= 1.0 - 0.10 * mend * calm;

	float gap = 1.0 - stripe(mod(v, 12.0) - 2.0, 2.0, dv);
	float middle = mix(stripe(u, 0.07, du) * (1.0 - gap), stripe(abs(u) - 0.16, 0.06, du), step(0.5, COLOR.r));
	road = mix(road, yellow, middle);
	road = mix(road, white, stripe(abs(u) - edge, 0.06, du) * step(0.1, edge));

	vec3 stones = gravel * (0.96 + 0.08 * hash(floor(vec2(u, v) * 5.0)) * calm);
	float on = clamp((paved - abs(u)) / max(du, 0.0001) + 0.5, 0.0, 1.0);
	ALBEDO = mix(stones, road, on);
	ROUGHNESS = 1.0;
}
