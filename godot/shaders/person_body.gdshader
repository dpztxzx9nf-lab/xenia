shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/sound_normal.gdshaderinc"
// Matte outfit and skin. The inside of the shorts and sleeves shows when a knee
// or arm comes up, so back faces are drawn, dark like the inside of clothing.
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;

void fragment() {
	NORMAL = sound_normal(NORMAL, VIEW);
	TANGENT = sound_normal(TANGENT, vec3(0.0));
	BINORMAL = sound_normal(BINORMAL, vec3(0.0));
	ALBEDO = texture(albedo_map, UV).rgb * (FRONT_FACING ? 1.0 : 0.2);
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = 0.6;
	ROUGHNESS = 0.9;
}

#define STYLE_FROM 0.12
#define STYLE_TO 0.27
#define STYLE_RIM 0.9
#include "res://scripts/world_gen/surfaces/style_light.gdshaderinc"
