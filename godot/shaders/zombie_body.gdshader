shader_type spatial;
render_mode cull_disabled;
// One surface for a whole zombie: dead skin, worn cloth, leather and hair. The paint
// map holds color, and in alpha what each point is, so it can be tinted by itself: 1.0 is a
// jacket, 0.8 trousers, 0.6 a shirt, 0.4 skin, 0.2 hair and 0 anything left alone. The relief map holds the
// folds, wrinkles and pores in red and green, and the roughness in blue.

uniform sampler2D paint_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief_map : filter_linear_mipmap_anisotropic;
uniform bool camera_fade = false;
// Rises for a moment when a shot lands.
instance uniform float flash : hint_range(0.0, 1.0) = 0.0;
// Where on the body it landed.
instance uniform vec3 struck = vec3(0.0);
// Set once for each zombie from its shared number.
instance uniform vec3 coat_tint = vec3(1.0);
instance uniform vec3 pants_tint = vec3(1.0);
instance uniform vec3 shirt_tint = vec3(1.0);
instance uniform vec3 skin_tint = vec3(1.0);
instance uniform vec3 hair_tint = vec3(1.0);
instance uniform float grime : hint_range(0.0, 1.0) = 0.0;
// How far blood has settled under the skin.
instance uniform float bruise : hint_range(0.0, 1.0) = 0.0;
// Blood soaked into the trousers.
instance uniform float leg_wound : hint_range(0.0, 1.0) = 0.0;

varying vec3 skin_at;

void vertex() {
	skin_at = VERTEX;
}

float speck(vec2 at) {
	return fract(sin(dot(at, vec2(127.1, 311.7))) * 43758.5453);
}

float blotch(vec2 at) {
	vec2 cell = floor(at);
	vec2 t = smoothstep(0.0, 1.0, fract(at));
	return mix(mix(speck(cell), speck(cell + vec2(1.0, 0.0)), t.x), mix(speck(cell + vec2(0.0, 1.0)), speck(cell + vec2(1.0, 1.0)), t.x), t.y);
}

// How surely the mask means this one part.
float part(float mask, float code) {
	return 1.0 - smoothstep(0.05, 0.10, abs(mask - code));
}

void fragment() {
	// Let the camera see past a zombie that is right against the lens.
	if (camera_fade) {
		vec2 px = floor(FRAGCOORD.xy);
		float grain = fract(52.9829189 * fract(dot(px, vec2(0.06711056, 0.00583715))));
		if (grain > smoothstep(0.26, 0.96, length(VERTEX))) {
			discard;
		}
	}
	vec4 paint = texture(paint_map, UV);
	vec3 relief = texture(relief_map, UV).rgb;
	float cloth = smoothstep(0.45, 0.55, paint.a);
	vec3 color = paint.rgb;
	color *= mix(vec3(1.0), coat_tint, part(paint.a, 1.0));
	color *= mix(vec3(1.0), pants_tint, part(paint.a, 0.8));
	color *= mix(vec3(1.0), shirt_tint, part(paint.a, 0.6));
	color *= mix(vec3(1.0), skin_tint, part(paint.a, 0.4));
	if (bruise > 0.0) {
		float pooled = smoothstep(0.50, 0.78, blotch(UV * 11.0) * 0.65 + blotch(UV * 29.0) * 0.35);
		float gray = dot(color, vec3(0.3, 0.6, 0.1));
		color = mix(color, gray * vec3(0.88, 0.69, 0.76), pooled * bruise * part(paint.a, 0.4));
	}
	color *= mix(vec3(1.0), hair_tint, part(paint.a, 0.2));
	// Some have been out in the dirt for longer.
	color = mix(color, vec3(0.115, 0.090, 0.062) * (0.35 + 2.6 * dot(color, vec3(0.3, 0.6, 0.1))), grime * cloth);
	float soaked = 0.0;
	if (leg_wound > 0.0) {
		float spread = blotch(UV * 17.0) * 0.6 + blotch(UV * 47.0) * 0.4;
		soaked = leg_wound * part(paint.a, 0.8) * smoothstep(0.34, 0.60, spread);
		color = mix(color, vec3(0.060, 0.010, 0.007) * (0.6 + 1.6 * relief.r), soaked * 0.92);
	}
	// The inside of a torn sleeve or hem is in shadow.
	color *= FRONT_FACING ? 1.0 : 0.3;
	vec3 off = skin_at - struck;
	float lit = flash * (0.20 + 0.50 * exp(-dot(off, off) * 45.0));
	ALBEDO = mix(color, vec3(0.80, 0.72, 0.62), lit);
	NORMAL_MAP = vec3(relief.rg, 1.0);
	NORMAL_MAP_DEPTH = 0.6;
	// Cloth is dry and dull, skin keeps a faint sheen and eyes a wet one. Fully rough
	// marks the inside of the mouth, which must not mirror the sky.
	ROUGHNESS = mix(relief.b, 0.55, soaked);
	SPECULAR = mix(0.30, 0.12, cloth) * (1.0 - smoothstep(0.92, 0.99, relief.b));
	EMISSION = vec3(0.9, 0.76, 0.58) * lit * 0.30;
}

#define STYLE_FROM 0.12
#define STYLE_TO 0.27
#define STYLE_RIM 0.9
#include "res://scripts/world_gen/surfaces/style_light.gdshaderinc"
