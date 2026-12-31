shader_type spatial;
// A fishing rod: painted like every prop, and bent by what pulls at its tip. See fishing_rod.gd.

#include "res://scripts/world_gen/surfaces/style_paint.gdshaderinc"

instance uniform vec3 pull = vec3(0.0);  // Where the tip is, from where it would be.
uniform float rod_length = 1.95;

void vertex() {
	float t = clamp(-VERTEX.z / rod_length, 0.0, 1.0);
	VERTEX += pull * t * t;
	vec3 c = OUTPUT_IS_SRGB ? COLOR.rgb : style_to_linear(COLOR.rgb);
	COLOR.rgb = style_to_linear(style_paint(style_to_srgb(c), 0.7, 45.0, 0.75));
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.55;
}

#define STYLE_SHINE 0.8
#include "res://scripts/world_gen/surfaces/style_light.gdshaderinc"
