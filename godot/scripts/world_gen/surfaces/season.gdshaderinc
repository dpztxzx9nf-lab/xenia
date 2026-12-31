// What the season does to the land and to what grows on it. seasons_paint.gd sets all of it.
// x: how much snow lies where the player is. y: autumn. z: winter. w: summer.
global uniform vec4 season_here;
// The mean of the season in degrees for valley, alpine, desert and coast, as climate.gd has it, less Climate.fresh_snow().
global uniform vec4 season_land;

const vec3 SEASON_SNOW = vec3(0.600, 0.625, 0.660);  // Linear. Dimmer than the peaks, because it fills the screen.

// Climate.snow_from(), from the shares of (valley, alpine, desert, coast) and the height.
float season_snow(vec4 land, float tall) {
	float mean = dot(land, season_land) - max(tall - 60.0, 0.0) * 0.02;
	return smoothstep(0.0, 1.0, -mean / 5.0) * (1.0 - land.z);
}

// `pattern` is noise from 0 to 1: thin snow lies in patches, and all of it closes over in the end.
float season_cover(float lies, float pattern) {
	return lies <= 0.0 ? 0.0 : smoothstep(pattern * 0.75, pattern * 0.75 + 0.25, lies);
}

// Grass, in sRGB: ochre in autumn, dry and pale in summer, dull in winter.
vec3 season_turf(vec3 c) {
	c *= mix(vec3(1.0), vec3(1.17, 0.94, 0.74), season_here.y * 0.85);
	c *= mix(vec3(1.0), vec3(1.09, 1.0, 0.84), season_here.w * 0.8);
	return mix(c, vec3(1.10, 0.98, 0.78) * dot(c, vec3(0.3, 0.59, 0.11)), season_here.z * 0.75);
}

// A leaf, in sRGB. `was` is COLOR as it comes, before the palette, which tells an oak from a pine, and
// `tone` is one number for the whole plant: some turn gold and some red, and not all together.
vec3 season_leaf(vec3 c, vec3 was, float tone) {
	float sheds = (1.0 - smoothstep(0.42, 0.52, was.b / max(was.g, 0.01))) * step(was.r, was.g);
	if (sheds <= 0.0) {
		return c;
	}
	float light = 0.45 + 1.1 * dot(c, vec3(0.3, 0.59, 0.11));
	vec3 gold = mix(vec3(0.88, 0.66, 0.24), vec3(0.76, 0.34, 0.17), smoothstep(0.25, 0.85, tone)) * light;
	float turned = smoothstep(tone * 0.5, tone * 0.5 + 0.5, season_here.y);
	c = mix(c, gold, turned * sheds);
	return mix(c, vec3(0.60, 0.49, 0.40) * light, season_here.z * sheds * 0.9);
}
