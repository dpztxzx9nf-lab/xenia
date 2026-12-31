shader_type spatial;
render_mode cull_disabled;
// The flat paint of everything that grows or stands on the land, one draw for a whole tile.
// With `day` at 0 it is WorldShapes.paint() by moonlight. By day leaves get three clean steps of
// colour by which way they look, and each plant its own tone. It is all worked out per corner.

// How far the sun is up, 0 to 1. WorldAtmosphere sets it.
uniform float day = 0.0;
// Plants whose root is this near to `close_from`, both in the scene, are drawn in full by
// close_plants.gd, whose own copy of this has `whole` at 1, and are left out of the tiles.
uniform vec2 close_from = vec2(0.0);
uniform float close_reach = 0.0;
uniform float whole = 0.0;

#include "res://scripts/world_gen/surfaces/style_paint.gdshaderinc"
#include "res://scripts/world_gen/surfaces/season.gdshaderinc"
#include "res://scripts/wildfire/wildfire.gdshaderinc"

varying float soft;
varying float wander;
varying vec3 at;
varying float bark;

const vec3 CROWN = vec3(1.20, 1.10, 0.86);
const vec3 BELLY = vec3(0.70, 0.84, 0.98);
const vec3 COOL = vec3(0.92, 0.90, 1.10);
const vec3 WARM = vec3(1.12, 0.98, 1.04);

void vertex() {
	// A tile's corners have the root of their plant in UV, or 200 for what is never drawn in full.
	if (whole < 0.5 && UV.x < 100.0 && distance((MODEL_MATRIX * vec4(UV.x, 0.0, UV.y, 1.0)).xz, close_from) < close_reach) {
		VERTEX = vec3(UV.x, 0.0, UV.y);
	}
	vec3 was = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = style_to_linear(COLOR.rgb);
	}
	// WorldShapes.toned() keeps a leaf's tone in alpha, under LEAF_TOP. Bark and stone have 1.
	float leaf = step(COLOR.a, 0.8) * day;
	float own = mix(COLOR.a / 0.75, INSTANCE_CUSTOM.x, whole);
	bool grows = COLOR.a <= 0.8;
	vec3 tone = mix(COOL, WARM, own);
	tone *= mix(BELLY, mix(vec3(1.0), CROWN, smoothstep(0.52, 0.60, NORMAL.y)), smoothstep(-0.16, -0.08, NORMAL.y));
	COLOR.rgb *= mix(vec3(1.0), tone, leaf);
	vec3 c = style_to_srgb(COLOR.rgb);
	float grey = max(abs(c.r - c.g), abs(c.b - c.g));
	bark = step(0.10, abs(c.r - c.b)) * step(c.g, c.r);
	if (grey < 0.10) {
		// Bare stone: flat facets in a neutral grey.
		c = vec3(1.0, 0.99, 0.99) * dot(c, vec3(0.3, 0.59, 0.11)) * (0.90 + dot(MODEL_NORMAL_MATRIX * NORMAL, vec3(0.10, 0.16, 0.06)));
	} else {
		c = style_leaf(style_paint(c, 0.88, 45.0, 1.0), 0.8);
		if (grows) {
			c = season_leaf(c, was, own);
		}
	}
	c = style_to_linear(c);
	// Snow lies on whatever looks up, and hangs in the tops of the pines.
	float up = normalize(MODEL_NORMAL_MATRIX * NORMAL).y;
	c = mix(c, SEASON_SNOW * mix(0.86, 1.0, own), season_here.x * smoothstep(0.30, 0.62, up) * (grows ? 0.88 : 0.95));
	float age = wildfire_age((MODEL_MATRIX * vec4(VERTEX, 1.0)).xz);
	if (age > 0.0) {
		// Scorched brown at first, then black, some of it more than the rest.
		float burnt = wildfire_char(age, own) * (grey < 0.10 ? 0.5 : 1.0);
		vec3 coal = mix(vec3(0.115, 0.055, 0.025), vec3(0.038, 0.033, 0.031), smoothstep(8.0, 50.0, age));
		c = mix(c, coal * mix(0.8, 1.7, own), burnt);
	}
	COLOR.rgb = style_moonlit(c, day);
	soft = 1.0;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	at -= floor(at / 256.0) * 256.0;
}

void fragment() {
	// A leaf is one sheet, lit by the crown it grows on from whichever side it is seen.
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALBEDO = COLOR.rgb;
	// Broad enough that the edge of the shade bends and never speckles.
	wander = 0.5 + 0.5 * sin(at.x * 1.7 + sin(at.y * 2.3)) * sin(at.z * 1.9 + at.y);
	ROUGHNESS = 1.0;
}

#define STYLE_SOFT soft
#define STYLE_WANDER wander
#include "res://scripts/world_gen/surfaces/style_light.gdshaderinc"
