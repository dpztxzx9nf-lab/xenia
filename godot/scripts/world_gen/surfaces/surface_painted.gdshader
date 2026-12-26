shader_type spatial;
// Map Kit paint with real concrete and metal in it: bunkers, storm drains and vault headhouses.

#include "res://scripts/world_gen/surfaces/surface_pbr.gdshaderinc"

varying flat int kind;
varying vec3 spot;
varying vec3 way;

void vertex() {
	kind = surface_kind(COLOR.a);
	spot = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	way = NORMAL;
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	}
}

void fragment() {
	vec3 paint = COLOR.rgb;
	vec3 normal = NORMAL;
	float rough = surface(kind, spot, way, length(VERTEX), VERTEX, paint, normal);
	ALBEDO = paint;
	NORMAL = normal;
	ROUGHNESS = clamp((kind == SURFACE_STEEL ? 0.5 : 0.88) * rough, 0.1, 1.0);
	SPECULAR = kind == SURFACE_STEEL ? 0.5 : 0.2;
}
