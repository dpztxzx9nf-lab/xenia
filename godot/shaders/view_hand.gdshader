shader_type spatial;
render_mode specular_disabled;
#include "res://shaders/sound_normal.gdshaderinc"
// A first-person hand with fingers that bend, in the plain skin color of the person's own
// texture. The nails and the creases at the joints are drawn from where each point lies on its
// finger, so they stay sharp this close to the eye.
#include "res://shaders/view_arm.gdshaderinc"
#include "res://shaders/view_gore.gdshaderinc"
uniform vec4 skin : source_color = vec4(1.0);
// The wrist, then four for each finger: see hand_pose.gd.
uniform mat4 joints[21];
varying vec4 finger;

void vertex() {
	gore_at = VERTEX;
	float height = VERTEX.y;
	mat4 moved = mat4(0.0);
	for (int i = 0; i < 4; i++) {
		moved += joints[int(CUSTOM0[i] + 0.5)] * CUSTOM1[i];
	}
	finger = CUSTOM2;
	// The raw edge behind the wrist goes under the skin of the arm.
	VERTEX.xz -= normalize(VERTEX.xz) * 0.005 * (1.0 - smoothstep(-0.030, -0.016, height));
	VERTEX = bend((moved * vec4(VERTEX, 1.0)).xyz, height);
	NORMAL = normalize(bend(mat3(moved) * NORMAL, height));
	MODELVIEW_MATRIX = held_place;
	MODELVIEW_NORMAL_MATRIX = mat3(held_place);
}

void fragment() {
	NORMAL = sound_normal(NORMAL, VIEW);
	vec3 color = skin.rgb;
	// Every finger's own back faces away from the palm, which is where its joints do not bend.
	float back = -finger.z;
	float along = finger.x;
	float reach = smoothstep(0.1, 0.5, along);
	// Warmer where the blood shows: the fingertips and the knuckles.
	color = mix(color, color * vec3(1.05, 0.86, 0.82), 0.55 * smoothstep(2.35, 2.9, along) + 0.30 * smoothstep(0.30, 0.0, abs(along - 0.02)) * smoothstep(0.2, 0.8, back));
	// A fold across the inside of each joint, and two faint ones over the back of it.
	float inside = smoothstep(0.1, 0.6, -back) * reach;
	float folds = 0.0;
	for (int i = 1; i < 3; i++) {
		float off = along - float(i);
		folds = max(folds, smoothstep(0.075, 0.0, abs(off)) * inside);
		folds = max(folds, 0.55 * smoothstep(0.04, 0.0, abs(abs(off + 0.01) - 0.07)) * smoothstep(0.45, 0.85, back));
	}
	color *= 1.0 - 0.24 * folds;
	// The nail: a rounded plate on the back of the last joint, with a pale tip.
	float wide = finger.w < 0.5 ? 0.0072 : (finger.w > 3.5 ? 0.0047 : 0.0058);
	vec2 plate = vec2(finger.y / wide, (along - 2.70) / 0.25);
	float edge = pow(abs(plate.x), 3.0) + pow(abs(plate.y), 3.0);
	float seen = smoothstep(0.25, 0.5, back);
	float soft = clamp(fwidth(edge), 0.02, 0.6);
	float nail = (1.0 - smoothstep(1.0 - soft, 1.0 + soft, edge)) * seen;
	float rim = smoothstep(0.55, 1.0, edge) * (1.0 - smoothstep(1.0, 1.7, edge)) * seen;
	color *= 1.0 - 0.20 * rim * (1.0 - nail);
	color = mix(color, mix(skin.rgb, vec3(0.98, 0.80, 0.76), 0.42) * mix(1.0, 1.10, smoothstep(0.55, 0.75, plate.y)), nail);
	ALBEDO = color * SHADE;
	ROUGHNESS = mix(0.9, 0.55, nail);
	float smeared = gore_cover();
	ALBEDO = mix(ALBEDO, gore_color() * SHADE, smeared);
	ROUGHNESS = mix(ROUGHNESS, 0.42, smeared);
}
