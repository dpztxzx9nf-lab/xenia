shader_type spatial;
render_mode cull_disabled;
// The leaves of the trees that stand at a landmark: the same paint as poi_matte.gdshader, seen from
// both sides, so that each leaf is drawn once and not twice.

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
	// The engine turns the normal of a back round. A leaf is lit as its tree is, from either side.
	vec3 normal = FRONT_FACING ? NORMAL : -NORMAL;
	float rough = surface(kind, spot, way, length(VERTEX), VERTEX, paint, normal);
	NORMAL = normal;
	ALBEDO = mix(paint, SEASON_SNOW, season_here.x * smoothstep(0.30, 0.62, way.y) * leafy * 0.88);
	ROUGHNESS = clamp(0.88 * rough, 0.1, 1.0);
	SPECULAR = 0.2;
}

#define STYLE_SOFT leafy
#define STYLE_WANDER wander
#define STYLE_SHINE 1.0
#include "res://scripts/world_gen/surfaces/style_light.gdshaderinc"
