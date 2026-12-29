shader_type spatial;
render_mode cull_disabled;
// Torn meat and broken bone, where a limb came off. The color is painted on its points.

void fragment() {
	ALBEDO = COLOR.rgb * (FRONT_FACING ? 1.0 : 0.6);
	ROUGHNESS = 0.30;
	SPECULAR = 0.55;
}

#define STYLE_FROM -0.05
#define STYLE_TO 0.20
#define STYLE_SHINE 1.2
#include "res://scripts/world_gen/surfaces/style_light.gdshaderinc"
