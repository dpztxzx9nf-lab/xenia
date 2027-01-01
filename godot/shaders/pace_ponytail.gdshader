shader_type spatial;
render_mode specular_disabled;
#include "res://shaders/sound_normal.gdshaderinc"
// The tail bends away from the hair tie, more the closer a point is to the tip.
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec3 bend = vec3(0.0);
uniform float tie_height = 1.735;
uniform float tail_length = 0.34;

void vertex() {
	float t = clamp((tie_height - VERTEX.y) / tail_length, 0.0, 1.0);
	VERTEX += bend * t * t;
}

void fragment() {
	NORMAL = sound_normal(NORMAL, VIEW);
	TANGENT = sound_normal(TANGENT, vec3(0.0));
	BINORMAL = sound_normal(BINORMAL, vec3(0.0));
	ALBEDO = texture(albedo_map, UV).rgb;
	NORMAL_MAP = texture(normal_map, UV).rgb;
	ROUGHNESS = 0.9;
}
