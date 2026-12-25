shader_type spatial;
render_mode specular_disabled, cull_disabled;
// A first-person arm in its own sleeve. Matches person_body: the inside of a cuff is drawn dark.
#include "res://shaders/view_arm.gdshaderinc"
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
// Bare skin fades to the hand's plain color as it reaches the hand.
uniform vec4 skin : source_color = vec4(1.0);
varying float height;

void vertex() {
	height = VERTEX.y;
	VERTEX = bend(VERTEX, height);
	NORMAL = normalize(bend(NORMAL, height));
	TANGENT = normalize(bend(TANGENT, height));
	BINORMAL = normalize(bend(BINORMAL, height));
	MODELVIEW_MATRIX = held_place;
	MODELVIEW_NORMAL_MATRIX = mat3(held_place);
}

void fragment() {
	vec3 color = texture(albedo_map, UV).rgb;
	float plain = smoothstep(-0.075, -0.045, height) * (1.0 - smoothstep(0.10, 0.22, distance(color, skin.rgb)));
	ALBEDO = mix(color, skin.rgb, plain) * (FRONT_FACING ? SHADE : mix(0.2, SHADE, plain));
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = 1.0 - plain;
	ROUGHNESS = 0.9;
}
