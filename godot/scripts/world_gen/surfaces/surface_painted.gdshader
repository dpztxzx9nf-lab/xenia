shader_type spatial;
// Map Kit paint with real concrete and metal in it: bunkers, storm drains and vault headhouses.

#include "res://scripts/world_gen/surfaces/surface_pbr.gdshaderinc"
#include "res://scripts/world_gen/surfaces/style_paint.gdshaderinc"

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
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = style_to_linear(COLOR.rgb);
	}
	vec3 shown = style_to_srgb(COLOR.rgb);
	COLOR.rgb = style_to_linear(kind == SURFACE_LEAVES ? style_leaf(shown, 1.0) : style_paint(shown, 0.88, 150.0, 0.75));
}

void fragment() {
	vec3 paint = COLOR.rgb;
	vec3 normal = NORMAL;
	AO = surface_open((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	AO_LIGHT_AFFECT = 0.0;
	float rough = surface(kind, spot, way, length(VERTEX), VERTEX, paint, normal);
	ALBEDO = paint;
	NORMAL = normal;
	ROUGHNESS = clamp((kind == SURFACE_STEEL ? 0.5 : 0.88) * rough, 0.1, 1.0);
	SPECULAR = kind == SURFACE_STEEL ? 0.5 : 0.2;
}

#define STYLE_SOFT leafy
#define STYLE_WANDER wander
#define STYLE_SHINE 1.0
#include "res://scripts/world_gen/surfaces/style_light.gdshaderinc"
