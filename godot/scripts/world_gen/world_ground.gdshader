shader_type spatial;
render_mode cull_back;
// Flat, saturated ground. COLOR is the soil by biome; rock, mesa strata, snow and sand
// are cut in per pixel by slope and altitude so their edges stay crisp at every distance.
// UV = (desert, alpine), UV2 = (wobble, coast). Heights are world heights in every space.

uniform vec3 cliff : source_color = vec3(0.47, 0.47, 0.49);
uniform vec3 cliff_dark : source_color = vec3(0.35, 0.36, 0.40);
uniform vec3 snow : source_color = vec3(0.72, 0.755, 0.805);
uniform vec3 sand : source_color = vec3(0.93, 0.80, 0.52);
uniform vec3 bluff : source_color = vec3(0.71, 0.58, 0.42);
uniform vec3 strata_a : source_color = vec3(0.78, 0.33, 0.17);
uniform vec3 strata_b : source_color = vec3(0.91, 0.52, 0.27);
uniform vec3 strata_c : source_color = vec3(0.62, 0.22, 0.14);
uniform vec3 strata_d : source_color = vec3(0.96, 0.70, 0.43);
uniform float snowline = 345.0;
// How far the sun is up, 0 to 1. WorldAtmosphere sets it; at 0 the soil is COLOR as it comes.
uniform float day = 0.0;

varying float height;
varying vec3 up;
varying vec2 place;
varying float cliffy;
varying float wander;
varying float lying;  // Snow of the season.

#include "res://scripts/world_gen/surfaces/style_paint.gdshaderinc"
#include "res://scripts/world_gen/surfaces/style_land.gdshaderinc"
#include "res://scripts/world_gen/surfaces/season.gdshaderinc"
#include "res://scripts/wildfire/wildfire.gdshaderinc"

void vertex() {
	height = VERTEX.y;
	up = NORMAL;
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	lying = season_snow(vec4(1.0 - UV.x - UV.y - UV2.y, UV.y, UV.x, UV2.y), height);
}

// Repeats every 1024 metres, which is how far the floating origin jumps, so nothing slides.
float patches(vec2 p, float cells) {
	p *= cells / 1024.0;
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	vec4 at = mod(vec4(i, i + 1.0), cells);
	vec4 h = fract(vec4(at.xz, at.xz) * 0.1031 + at.yyww * 0.11369 + 0.137);
	h = fract(h * (h + 33.33) * 17.17);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

// Sunlit soil: deeper and cleaner than by moonlight, in broad flat strokes of a cooler and a
// warmer tone. The small strokes are only there close by, before they could shimmer.
vec3 sunlit(vec3 c, float far) {
	c *= mix(vec3(0.54), vec3(1.0), c);
	float green = c.g - c.r;
	// The picture grade adds a lot of colour. Hold some back, or the grass turns neon. Bare soil keeps more.
	c = mix(vec3(dot(c, vec3(0.30, 0.55, 0.15))) * vec3(1.0, 1.0, 0.86), c, mix(0.90, 0.68, smoothstep(-0.10, 0.06, green)));
	float broad = patches(place, 32.0) * 0.65 + patches(place + 211.0, 128.0) * 0.35;
	broad += (patches(place + 77.0, 512.0) - 0.5) * 0.12 * (1.0 - smoothstep(30.0, 110.0, far));
	// Grass turns bluer in the cool strokes, and thin turf creeps over the gravel round the towns.
	// Desert sand would only turn to mud, so it just deepens.
	vec3 cool = mix(vec3(0.92, 0.86, 0.84), vec3(0.64, 0.93, 0.74), smoothstep(-0.28, -0.14, green));
	cool = mix(cool, vec3(0.80, 0.90, 0.92), smoothstep(-0.05, 0.05, green));
	vec3 tone = mix(cool, vec3(1.0), smoothstep(0.22, 0.56, broad));
	return c * mix(tone, vec3(1.10, 1.07, 0.94), smoothstep(0.44, 0.78, broad));
}

vec3 strata(float h) {
	float band = fract(h / 48.0) * 48.0;
	float soft = clamp(fwidth(h) * 0.5, 0.05, 6.0);
	vec3 c = mix(strata_c, strata_a, smoothstep(8.0 - soft, 8.0 + soft, band));
	c = mix(c, strata_d, smoothstep(17.0 - soft, 17.0 + soft, band));
	c = mix(c, strata_a, smoothstep(21.0 - soft, 21.0 + soft, band));
	c = mix(c, strata_b, smoothstep(33.0 - soft, 33.0 + soft, band));
	return mix(c, strata_c, smoothstep(44.0 - soft, 44.0 + soft, band));
}

void fragment() {
	vec3 n = normalize(up);
	float wobble = UV2.x;
	float steep = 1.0 - n.y;
	vec3 c = COLOR.rgb;
	if (day > 0.0) {
		c = mix(c, sunlit(c, -VERTEX.z), day);
	}
	// Bare rock where nothing can hold on.
	float rock = smoothstep(0.17, 0.2, steep + wobble * 0.05 + UV.y * 0.035);
	vec3 stone = mix(cliff, cliff_dark, smoothstep(0.30, 0.33, steep + wobble * 0.08));
	stone = mix(stone, bluff, step(0.5, UV2.y));
	c = mix(c, stone, rock * (1.0 - smoothstep(0.45, 0.55, UV.x)));
	float mesa = smoothstep(0.45, 0.55, UV.x) * smoothstep(0.035, 0.05, steep + wobble * 0.01);
	vec3 bands = strata(height + wobble * 5.0);
	// Eyes see little red by moonlight. At full colour the cliffs glowed in the dark.
	vec3 dim = mix(vec3(dot(bands, vec3(0.30, 0.55, 0.15))) * vec3(1.04, 0.88, 0.84), bands, 0.45) * 0.66;
	c = mix(c, mix(dim, bands, day), mesa);
	float white = smoothstep(-4.0, 4.0, height - snowline + wobble * 45.0 - steep * 130.0 + 14.0);
	white *= smoothstep(0.4, 0.5, UV.y) * (1.0 - smoothstep(0.30, 0.34, steep));
	float lain = 0.0;
	if (lying > 0.0) {
		float drift = patches(place, 128.0) * 0.55 + patches(place + 91.0, 512.0) * 0.45;
		float fresh = season_cover(lying, drift) * (1.0 - smoothstep(0.26, 0.36, steep + wobble * 0.05));
		c = mix(c, SEASON_SNOW * (0.88 + 0.24 * drift), fresh);
		lain = fresh;
	}
	c = mix(c, snow * (0.90 + 0.16 * patches(place, 512.0)), white);  // With soft drifts.
	white = max(white, lain);
	float beach = 1.0 - smoothstep(3.0, 3.5, height + wobble * 0.8);
	c = mix(c, sand, beach * smoothstep(0.1, 0.2, UV2.y));
	c = style_to_srgb(c);
	float leafy = smoothstep(0.0, 0.05, c.g - c.r) * (1.0 - white);  // Snow is no grass, though it is bluer than it is red.
	float light = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 earth = leafy < 1.0 ? mix(style_paint(c, 0.88, 45.0, 1.0), c, white) : c;
	c = mix(earth, mix(c, vec3(0.96, 1.08, 0.56) * (0.30 + 0.52 * light), 0.87), leafy);
	c = mix(c, season_turf(c), leafy);
	float px = max(length(fwidth(place)) * 0.7, 0.0008);
	float level = smoothstep(0.70, 0.86, n.y);
	if (px < 0.16 && level > 0.0) {
		// Half the floating origin's jump, so nothing slides and the numbers stay small.
		vec2 at = place - floor(place / 512.0) * 512.0;
		c *= mix(1.0, mix(land_earth(at, px), land_turf(at, px), leafy), level * (1.0 - 0.6 * white));
	}
	float age = wildfire_age(place);
	if (age > -2.0) {
		// Black where grass was, grey ash in between, and what still glows. Rock only gets sooty.
		float ragged = patches(place, 512.0) * 0.6 + patches(place + 53.0, 256.0) * 0.4;
		float burnt = wildfire_char(age, ragged) * mix(0.45, 1.0, leafy) * (1.0 - white) * (1.0 - rock * 0.6);
		vec3 ash = mix(vec3(0.20, 0.18, 0.17), vec3(0.44, 0.42, 0.40), smoothstep(0.42, 0.85, patches(place + 131.0, 512.0) * 0.6 + patches(place * 4.0, 1024.0) * 0.4));
		c = mix(c, ash * (0.75 + 0.5 * light), burnt * 0.94);
		// Fine sparks near by, which run together into a faint glow further off.
		float sparks = mix(patches(place * 7.0, 1024.0) * 0.7 + patches(place, 512.0) * 0.3, 0.74, smoothstep(12.0, 40.0, -VERTEX.z));
		EMISSION = vec3(1.0, 0.20, 0.02) * 1.1 * burnt * wildfire_ember(age, sparks);
	}
	c = style_to_linear(clamp(c, 0.0, 1.0));
	ALBEDO = mix(style_moonlit(c, day), c, mesa);  // The cliffs are dimmed already.
	ROUGHNESS = 1.0;
	// Cliffs are lit like the clouds.
	cliffy = 1.0 - smoothstep(0.72, 0.84, n.y);
	wander = cliffy > 0.0 ? patches(place + height, 512.0) : 0.5;
}

#define STYLE_SOFT cliffy
#define STYLE_WANDER wander
#include "res://scripts/world_gen/surfaces/style_light.gdshaderinc"
