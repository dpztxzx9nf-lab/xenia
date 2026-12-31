shader_type spatial;
// Map Kit paint with real concrete and metal in it: bunkers, storm drains and vault headhouses.

#include "res://scripts/world_gen/surfaces/surface_pbr.gdshaderinc"
#include "res://scripts/world_gen/surfaces/style_paint.gdshaderinc"
#include "res://scripts/world_gen/surfaces/season.gdshaderinc"

varying flat int kind;
varying vec3 spot;
varying vec3 way;
varying float leafy;
varying float wander;

void vertex() {
	kind = surface_kind(COLOR.a);
	spot = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	way = NORMAL;
	leafy = kind == SURFACE_LEAVES ? 1.0 : 0.0;
	wander = 0.5;
	vec3 was = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = style_to_linear(COLOR.rgb);
	}
	vec3 shown = style_to_srgb(COLOR.rgb);
	COLOR.rgb = style_to_linear(kind == SURFACE_LEAVES ? season_leaf(style_leaf(shown, 1.0), was, fract(dot(floor(spot.xz / 7.0), vec2(0.37, 0.61)))) : style_paint(shown, 0.88, 150.0, 0.75));
}

void fragment() {
	vec3 paint = COLOR.rgb;
	vec3 normal = NORMAL;
	AO = surface_open((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	AO_LIGHT_AFFECT = 0.0;
	float rough = surface(kind, spot, way, length(VERTEX), VERTEX, paint, normal);
	if (season_here.x > 0.0 && way.y > 0.35 && (kind == SURFACE_LAWN || kind == SURFACE_EARTH || kind == SURFACE_SHINGLE || kind == SURFACE_METAL_ROOF)) {
		// Only what lies under the open sky: yards, lawns and roofs.
		float grain = surface_grain(spot.xz * 0.35) * 0.6 + surface_grain(spot.xz * 1.7) * 0.4 + 0.5;
		float grit = clamp(dot(paint, vec3(0.333)) / max(dot(COLOR.rgb, vec3(0.333)), 0.01), 0.7, 1.3);
		paint = mix(paint, SEASON_SNOW * (0.90 + 0.2 * grain) * mix(1.0, grit, 0.5), season_cover(season_here.x, grain) * 0.94);
	}
	ALBEDO = paint;
	NORMAL = normal;
	ROUGHNESS = clamp((kind == SURFACE_STEEL ? 0.5 : 0.88) * rough, 0.1, 1.0);
	SPECULAR = kind == SURFACE_STEEL ? 0.5 : 0.2;
}

#define STYLE_SOFT leafy
#define STYLE_WANDER wander
#define STYLE_SHINE 1.0
#include "res://scripts/world_gen/surfaces/style_light.gdshaderinc"
