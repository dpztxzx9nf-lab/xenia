shader_type spatial;
// The flat paint of every landmark, one draw for a whole place. Bare steel is told by its own
// cool grey, as in poi_materials.gd, and gets a brushed shine. Asphalt is told the same way, and
// shines when it is wet. Everything else stays matte.

#include "res://scripts/world_gen/road_wet.gdshaderinc"
#include "res://scripts/world_gen/surfaces/surface_pbr.gdshaderinc"
#include "res://scripts/world_gen/surfaces/style_paint.gdshaderinc"
#include "res://scripts/world_gen/surfaces/season.gdshaderinc"

varying flat float steel;
varying flat float tarmac;
varying vec3 place;
varying flat int kind;
varying flat float walked;
varying vec3 spot;
varying vec3 way;
varying float leafy;
varying float wander;

void vertex() {
	vec3 c = COLOR.rgb;
	float cool = c.b - c.r;
	float even = abs(c.g - (c.r + c.b) * 0.5);
	steel = step(0.055, cool) * step(cool, 0.105) * step(even, 0.02) * step(0.42, c.b) * step(c.b, 0.86);
	// PoiMaterials.ASPHALT, lying flat.
	tarmac = step(distance(c, vec3(0.239, 0.247, 0.278)), 0.012) * step(0.8, (MODEL_NORMAL_MATRIX * NORMAL).y);
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	kind = surface_kind(COLOR.a);
	// Pavements and streets keep a part of their snow, between the steps.
	walked = kind == SURFACE_PAVED ? 0.62 : kind == SURFACE_STREET ? 0.5 : 0.0;
	kind = kind == SURFACE_PAVED ? SURFACE_SLABS : kind == SURFACE_STREET ? SURFACE_ASPHALT : kind;
	if (kind == SURFACE_EARTH) {
		steel = 0.0;
	}
	// In the space of the mesh, so that nothing slides when the floating origin moves.
	spot = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	way = NORMAL;
	leafy = kind == SURFACE_LEAVES ? 1.0 : 0.0;
	wander = 0.5;
	vec3 was = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = style_to_linear(COLOR.rgb);
	}
	vec3 shown = style_to_srgb(COLOR.rgb);
	bool icy = kind == SURFACE_EARTH && cool > 0.0;  // Trodden snow, which the palette would turn to sand.
	if (kind == SURFACE_LAWN) {
		// The green of the land around it, as in world_ground.gdshader.
		COLOR.rgb = style_to_linear(season_turf(mix(shown, vec3(0.96, 1.08, 0.56) * (0.30 + 0.52 * dot(shown, vec3(0.3, 0.59, 0.11))), 0.87)));
	} else {
		COLOR.rgb = style_to_linear(kind == SURFACE_LEAVES ? season_leaf(style_leaf(shown, 1.0), was, fract(dot(floor(spot.xz / 7.0), vec2(0.37, 0.61)))) : style_paint(shown, steel > 0.5 ? 0.30 : icy ? 0.0 : 0.88, 150.0, 0.75));
	}
}

void fragment() {
	vec3 paint = COLOR.rgb;
	vec3 normal = NORMAL;
	AO = surface_open((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	AO_LIGHT_AFFECT = 0.0;
	float rough = surface(kind, spot, way, length(VERTEX), VERTEX, paint, normal);
	if (season_here.x > 0.0 && way.y > 0.35 && (kind == SURFACE_LAWN || kind == SURFACE_EARTH || kind == SURFACE_SHINGLE || kind == SURFACE_METAL_ROOF || walked > 0.0)) {
		// Only what lies under the open sky: yards, lawns and roofs.
		float grain = surface_grain(spot.xz * 0.35) * 0.6 + surface_grain(spot.xz * 1.7) * 0.4 + 0.5;
		float grit = clamp(dot(paint, vec3(0.333)) / max(dot(COLOR.rgb, vec3(0.333)), 0.01), 0.7, 1.3);
		paint = mix(paint, SEASON_SNOW * (0.90 + 0.2 * grain) * mix(1.0, grit, 0.5), season_cover(season_here.x, grain) * (walked > 0.0 ? walked * (0.55 + 0.9 * grain) : 0.94));
	}
	NORMAL = normal;
	METALLIC = 0.65 * steel;
	// Metal scatters less light, and there is no sky here for it to mirror instead.
	ALBEDO = paint * (1.0 + METALLIC);
	if (steel > 0.5) {
		// So it is given a bright sky, a dark line of land and pale ground to mirror.
		float up = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).y;
		float land = exp(-pow((up - 0.02) * 11.0, 2.0));
		ALBEDO *= mix(vec3(0.86, 0.80, 0.76), vec3(1.10, 1.20, 1.30), smoothstep(0.0, 0.16, up)) * (1.0 - 0.42 * land);
	}
	ROUGHNESS = clamp(mix(0.88, 0.4, steel) * rough, 0.1, 1.0);
	SPECULAR = mix(0.2, 0.5, steel);
	if (tarmac > 0.5 && wet > 0.0) {
		float pool = puddles(place.xz);
		ALBEDO *= 1.0 - wet * mix(0.26, 0.4, pool);
		ROUGHNESS = min(ROUGHNESS, tarmac_roughness * (1.0 - 0.4 * pool));
		SPECULAR = max(SPECULAR, tarmac_specular);
		EMISSION = wet_sheen(dot(NORMAL, VIEW), pool);
	}
}

#define STYLE_SOFT leafy
#define STYLE_WANDER wander
#define STYLE_SHINE 1.0
#include "res://scripts/world_gen/surfaces/style_light.gdshaderinc"
