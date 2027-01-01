shader_type spatial;
render_mode specular_disabled, cull_disabled;
#include "res://shaders/sound_normal.gdshaderinc"
// A first-person arm in its own sleeve. Matches person_body: the inside of a cuff is drawn dark.
#include "res://shaders/view_arm.gdshaderinc"
#include "res://shaders/view_gore.gdshaderinc"
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
// Bare skin fades to the hand's plain color as it reaches the hand.
uniform vec4 skin : source_color = vec4(1.0);
// A loose sleeve this close to the eye hides what the hands do, so it is taken in: how wide it
// is past the cuff, and the middle of the arm it is drawn in toward.
uniform float slim = 1.0;
uniform vec2 middle = vec2(0.0);
varying float height;

void vertex() {
	gore_at = VERTEX;
	height = VERTEX.y;
	VERTEX.xz = middle + (VERTEX.xz - middle) * mix(slim, mix(slim, 1.0, 0.8), smoothstep(-0.16, -0.05, height));
	VERTEX = bend(VERTEX, height);
	NORMAL = normalize(bend(NORMAL, height));
	TANGENT = normalize(bend(TANGENT, height));
	BINORMAL = normalize(bend(BINORMAL, height));
	MODELVIEW_MATRIX = held_place;
	MODELVIEW_NORMAL_MATRIX = mat3(held_place);
}

void fragment() {
	NORMAL = sound_normal(NORMAL, VIEW);
	TANGENT = sound_normal(TANGENT, vec3(0.0));
	BINORMAL = sound_normal(BINORMAL, vec3(0.0));
	vec3 color = texture(albedo_map, UV).rgb;
	float plain = smoothstep(-0.075, -0.045, height) * (1.0 - smoothstep(0.10, 0.22, distance(color, skin.rgb)));
	ALBEDO = mix(color, skin.rgb, plain) * (FRONT_FACING ? SHADE : mix(0.2, SHADE, plain));
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = 1.0 - plain;
	ROUGHNESS = 0.9;
	float smeared = gore_cover();
	ALBEDO = mix(ALBEDO, gore_color() * SHADE, smeared);
	ROUGHNESS = mix(ROUGHNESS, 0.42, smeared);
}
