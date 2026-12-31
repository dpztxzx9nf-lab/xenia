#ifndef STYLE_LAND
#define STYLE_LAND
// Turf and bare earth at their real size, over the colour of the ground: short blades in small
// clumps, fine grit and a few pebbles. `p` is in metres and may repeat, `px` is how wide a pixel
// is there. Everything fades before it could shimmer.

float land_dice(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float land_noise(vec2 p, float seed) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(land_dice(vec3(i, seed)), land_dice(vec3(i + vec2(1.0, 0.0), seed)), f.x),
		mix(land_dice(vec3(i + vec2(0.0, 1.0), seed)), land_dice(vec3(i + vec2(1.0), seed)), f.x), f.y);
}

// The nearest of scattered points: x and y the way from it, z which one, w how far squared.
vec4 land_near(vec2 p, float seed) {
	vec2 i = floor(p);
	vec2 f = p - i;
	vec4 best = vec4(9.0);
	for (int a = -1; a < 2; a++) {
		for (int b = -1; b < 2; b++) {
			vec2 o = vec2(float(a), float(b));
			vec3 k = vec3(i + o, seed);
			vec2 d = f - o - vec2(land_dice(k), land_dice(k + 17.0));
			float l = dot(d, d);
			if (l < best.w) {
				best = vec4(d, land_dice(k + 41.0), l);
			}
		}
	}
	return best;
}

// One layer of small clumps, each with its blades leaning its own way.
float land_blades(vec2 p, float wide, float seed) {
	vec4 clump = land_near(p / wide, seed);
	float turn = clump.z * TAU;
	vec2 lean = vec2(cos(turn), sin(turn));
	vec2 at = vec2(dot(clump.xy, lean), dot(clump.xy, vec2(-lean.y, lean.x)));
	return land_noise(vec2(at.x * 2.2 + clump.z * 50.0, at.y * 11.0), floor(clump.z * 90.0)) * 0.75 + clump.z * 0.25;
}

float land_turf(vec2 p, float px) {
	float tufts = land_noise(p * 5.5, 6.0) * 0.5 + land_noise(p * 13.0, 2.0) * 0.5;
	float found = 1.0 + (tufts - 0.5) * 0.20 * (1.0 - smoothstep(0.05, 0.16, px));
	float fine = 1.0 - smoothstep(0.006, 0.030, px);
	if (fine > 0.0) {
		float blades = max(land_blades(p, 0.085, 3.0), land_blades(p.yx + 7.3, 0.060, 9.0));
		found *= 1.0 + (blades - 0.62) * 0.50 * fine;
	}
	return found;
}

float land_earth(vec2 p, float px) {
	float found = 1.0 + (land_noise(p * 7.0, 4.0) - 0.5) * 0.06 * (1.0 - smoothstep(0.04, 0.12, px));
	float fine = 1.0 - smoothstep(0.006, 0.024, px);
	if (fine > 0.0) {
		found *= 1.0 + (land_noise(p * 70.0, 1.0) + land_noise(p * 160.0, 8.0) - 1.0) * 0.16 * fine;
		vec4 stone = land_near(p / 0.17, 5.0);
		float size = stone.z > 0.88 ? 0.03 + (stone.z - 0.88) * 0.75 : 0.0;
		float here = (1.0 - smoothstep(size, size + px / 0.17 + 0.02, sqrt(stone.w))) * step(0.01, size);
		found *= 1.0 + (fract(stone.z * 91.0) - 0.55) * 0.30 * here * fine;
	}
	return found;
}
#endif
