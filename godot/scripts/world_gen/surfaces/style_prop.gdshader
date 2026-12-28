shader_type spatial;
// Props and small things with one plain coat, in the world's light and palette. See world_style.gd.

#include "res://scripts/world_gen/surfaces/style_paint.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0);
uniform float painted = 0.0;  // 1 where the mesh brings its own colours.
uniform float roughness = 0.88;
uniform float metallic = 0.0;
uniform float pull = 0.88;  // How far the palette pulls. Loose things keep more of their own colour.

void vertex() {
	vec3 c = mix(tint.rgb, OUTPUT_IS_SRGB ? COLOR.rgb : style_to_linear(COLOR.rgb), painted);
	COLOR.rgb = style_to_linear(style_paint(style_to_srgb(c), pull, 45.0, 0.75));
}

void fragment() {
	ALBEDO = COLOR.rgb * (1.0 + 0.5 * metallic);
	ROUGHNESS = roughness;
	METALLIC = metallic * 0.6;
}

#define STYLE_SHINE 0.8
#include "res://scripts/world_gen/surfaces/style_light.gdshaderinc"
