shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/sound_normal.gdshaderinc"
// One surface for a whole zombie: dead skin, worn cloth, leather and hair. The paint
// map holds color, and in alpha what each point is, so it can be tinted by itself: 1.0 is a
// jacket, 0.8 trousers, 0.6 a shirt, 0.4 skin, 0.2 hair and 0 anything left alone. The relief map holds the
// folds, wrinkles and pores in red and green, the roughness in blue and in alpha where there is
// anything at all.

uniform sampler2D paint_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief_map : filter_linear_mipmap_anisotropic;
uniform bool camera_fade = false;
// Less than 1 while one has this player in its hands and has to be seen.
global uniform float near_fade;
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
// How far each limb still goes: left arm, right arm, left leg, right leg. Below 0 this is the
// piece that came off, which starts there instead, and `tip` is where that one ends.
instance uniform vec4 ends = vec4(9.0);
instance uniform float tip = 9.0;
// Where it was hit, in the resting body, and how wide each wound is. The newest replaces the oldest.
instance uniform vec4 wound_a = vec4(0.0);
instance uniform vec4 wound_b = vec4(0.0);
instance uniform vec4 wound_c = vec4(0.0);
instance uniform vec4 wound_d = vec4(0.0);
instance uniform vec4 wound_e = vec4(0.0);
instance uniform vec4 wound_f = vec4(0.0);
// 1 in the open world, see weapon.gdshader. Without it they are black shapes on their shadow side.
global uniform float style_lift;

varying vec3 rest_at;
varying vec4 along;

void vertex() {
	rest_at = CUSTOM0.xyz;
	along = CUSTOM1;
}

float speck(vec2 at) {
	return fract(sin(dot(at, vec2(127.1, 311.7))) * 43758.5453);
}

float blotch(vec2 at) {
	vec2 cell = floor(at);
	vec2 t = smoothstep(0.0, 1.0, fract(at));
	return mix(mix(speck(cell), speck(cell + vec2(1.0, 0.0)), t.x), mix(speck(cell + vec2(0.0, 1.0)), speck(cell + vec2(1.0, 1.0)), t.x), t.y);
}

float lump(vec3 at) {
	return blotch(at.xy + at.z * 1.7) * 0.6 + blotch(at.zy * 2.3 + at.x * 1.3) * 0.4;
}

// One hole: x is the torn hole itself, y the raw rim and z the blood that soaked in round it and
// ran down from there. An arm hangs, so on it the blood runs toward the hand.
vec3 wound(vec4 at, float rough, float fine) {
	if (at.w <= 0.0) {
		return vec3(0.0);
	}
	vec3 off = rest_at - at.xyz;
	float reach = length(off);
	if (reach > at.w * 9.0) {
		return vec3(0.0);
	}
	vec3 down = max(along.x, along.y) > 0.02 ? vec3(sign(at.x), 0.0, 0.0) : vec3(0.0, -1.0, 0.0);
	float fall = dot(off, down);
	float beside = length(off - down * fall);
	float edge = reach * (0.70 + 0.60 * fine);
	float runs = beside * (0.75 + 1.1 * rough) + max(fall, 0.0) * 0.22 + max(-fall, 0.0) * 0.9;
	return vec3(1.0 - smoothstep(at.w * 0.50, at.w * 0.62, edge),
			1.0 - smoothstep(at.w * 0.95, at.w * 1.15, edge),
			1.0 - smoothstep(at.w * 1.35, at.w * 1.75, runs));
}

// How surely the mask means this one part.
float part(float mask, float code) {
	return 1.0 - smoothstep(0.05, 0.10, abs(mask - code));
}

void fragment() {
	NORMAL = sound_normal(NORMAL, VIEW);
	TANGENT = sound_normal(TANGENT, vec3(0.0));
	BINORMAL = sound_normal(BINORMAL, vec3(0.0));
	// Let the camera see past a zombie that is right against the lens.
	if (camera_fade) {
		vec2 px = floor(FRAGCOORD.xy);
		float grain = fract(52.9829189 * fract(dot(px, vec2(0.06711056, 0.00583715))));
		if (grain > smoothstep(0.26 * near_fade, 0.96 * near_fade, length(VERTEX))) {
			discard;
		}
	}
	// Most have not been hit yet, and cost nothing here.
	bool cut_off = min(min(ends.x, ends.y), min(ends.z, ends.w)) < 1.5;
	bool hit = wound_a.w > 0.0;
	float fine = 0.5;
	float rough = 0.5;
	if (cut_off || hit) {
		fine = lump(rest_at * 95.0);
		rough = lump(rest_at * 34.0);
	}
	float drenched = 0.0;
	if (cut_off) {
		// Torn, not sawn.
		vec4 torn = along + (rough * 0.7 + fine * 0.3 - 0.5) * 0.055;
		vec4 left = ends - torn;
		vec4 start = torn + ends;
		vec4 off = mix(left, start, vec4(lessThan(ends, vec4(0.0))));
		if (min(min(off.x, off.y), min(off.z, off.w)) < 0.0) {
			discard;
		}
		vec4 near = (1.0 - smoothstep(vec4(0.015), vec4(0.13), off + (rough - 0.5) * 0.10)) * step(vec4(0.001), along) * step(ends, vec4(1.5));
		drenched = max(max(near.x, near.y), max(near.z, near.w));
		float most = max(max(torn.x, torn.y), max(torn.z, torn.w));
		if (most > tip) {
			discard;
		}
		drenched = max(drenched, 1.0 - smoothstep(0.015, 0.13, tip - most));
	}
	vec4 paint = texture(paint_map, UV);
	vec4 folds = texture(relief_map, UV);
	// Rips, frayed hems and the gaps between strands of hair.
	if (folds.a < 0.42) {
		discard;
	}
	vec3 relief = folds.rgb;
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
	color = mix(color, color * 1.55 + 0.012, style_lift);
	float soaked = 0.0;
	if (leg_wound > 0.0) {
		float spread = blotch(UV * 17.0) * 0.6 + blotch(UV * 47.0) * 0.4;
		soaked = leg_wound * part(paint.a, 0.8) * smoothstep(0.34, 0.60, spread);
		color = mix(color, vec3(0.060, 0.010, 0.007) * (0.6 + 1.6 * relief.r), soaked * 0.92);
	}
	vec3 hurt = vec3(0.0, 0.0, drenched);
	if (hit) {
		hurt = max(hurt, wound(wound_a, rough, fine));
		hurt = max(hurt, wound(wound_b, rough, fine));
		hurt = max(hurt, wound(wound_c, rough, fine));
		hurt = max(hurt, wound(wound_d, rough, fine));
		hurt = max(hurt, wound(wound_e, rough, fine));
		hurt = max(hurt, wound(wound_f, rough, fine));
	}
	float wet = max(soaked, hurt.z);
	color = mix(color, mix(vec3(0.085, 0.006, 0.006), vec3(0.16, 0.012, 0.010), relief.r * (1.0 - cloth * 0.6)), hurt.z * 0.94);
	color = mix(color, mix(vec3(0.20, 0.018, 0.014), vec3(0.36, 0.070, 0.045), fine), hurt.y);
	color = mix(color, vec3(0.018, 0.002, 0.002), hurt.x);
	// The inside of a torn sleeve or hem is in shadow.
	color *= FRONT_FACING ? 1.0 : 0.3;
	ALBEDO = color;
	NORMAL_MAP = vec3(relief.rg, 1.0);
	NORMAL_MAP_DEPTH = 0.6;
	// Cloth is dry and dull, skin keeps a faint sheen and eyes a wet one. Fully rough
	// marks the inside of the mouth, which must not mirror the sky.
	ROUGHNESS = mix(relief.b, 0.42, wet);
	SPECULAR = mix(0.30, 0.12, cloth) * (1.0 - smoothstep(0.92, 0.99, relief.b));
}

#define STYLE_FROM 0.12
#define STYLE_TO 0.27
#define STYLE_RIM 0.9
#include "res://scripts/world_gen/surfaces/style_light.gdshaderinc"
