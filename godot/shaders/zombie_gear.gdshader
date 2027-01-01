shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/sound_normal.gdshaderinc"
// Protective gear on a zombie: cloth, webbing, scuffed shell and worn steel in one paint
// map. Its alpha says where the piece gives way first. The relief map is laid out as on
// the bodies: folds in red and green, roughness in blue.

uniform sampler2D paint_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief_map : filter_linear_mipmap_anisotropic;
uniform bool camera_fade = false;
// Less than 1 while one has this player in its hands and has to be seen.
global uniform float near_fade;
// What shows where the outside is torn or split: pale fibers, or the shell's own core.
uniform vec3 inside_color : source_color = vec3(0.60, 0.54, 0.40);
// 0 whole, 1 about to come apart.
instance uniform float damage : hint_range(0.0, 1.0) = 0.0;
instance uniform float grime : hint_range(0.0, 1.0) = 0.0;
// Where each limb now ends, as in zombie_body.gdshader.
instance uniform vec4 ends = vec4(9.0);

varying vec4 along;

void vertex() {
	along = CUSTOM1;
}

void fragment() {
	NORMAL = sound_normal(NORMAL, VIEW);
	TANGENT = sound_normal(TANGENT, vec3(0.0));
	BINORMAL = sound_normal(BINORMAL, vec3(0.0));
	if (camera_fade) {
		vec2 px = floor(FRAGCOORD.xy);
		float grain = fract(52.9829189 * fract(dot(px, vec2(0.06711056, 0.00583715))));
		if (grain > smoothstep(0.26 * near_fade, 0.96 * near_fade, length(VERTEX))) {
			discard;
		}
	}
	vec4 paint = texture(paint_map, UV);
	vec3 relief = texture(relief_map, UV).rgb;
	float gone = damage * (1.0 - smoothstep(damage * 0.85 - 0.06, damage * 0.85 + 0.06, paint.a));
	float lip = damage * (1.0 - smoothstep(damage * 0.85 + 0.02, damage * 0.85 + 0.20, paint.a)) * (1.0 - gone);
	vec3 color = mix(paint.rgb, vec3(0.115, 0.090, 0.062) * 0.6, grime * 0.6);
	color = mix(color, inside_color * (0.35 + 0.8 * relief.r), gone * 0.95);
	color *= 1.0 - lip * 0.6;
	color *= FRONT_FACING ? 1.0 : 0.35;
	if (min(min(ends.x, ends.y), min(ends.z, ends.w)) < 1.5) {
		vec4 left = ends - along + (relief.r - 0.5) * 0.03;
		if (min(min(left.x, left.y), min(left.z, left.w)) < 0.0) {
			discard;
		}
		vec4 near = (1.0 - smoothstep(vec4(0.01), vec4(0.10), left)) * step(vec4(0.001), along);
		color = mix(color, vec3(0.085, 0.006, 0.006), max(max(near.x, near.y), max(near.z, near.w)) * 0.9);
	}
	ALBEDO = color;
	NORMAL_MAP = vec3(relief.rg, 1.0);
	NORMAL_MAP_DEPTH = 0.6;
	ROUGHNESS = mix(relief.b, 0.95, gone);
	SPECULAR = mix(0.42, 0.10, smoothstep(0.5, 0.9, relief.b));
}

#define STYLE_FROM 0.12
#define STYLE_TO 0.27
#define STYLE_RIM 0.9
#include "res://scripts/world_gen/surfaces/style_light.gdshaderinc"
