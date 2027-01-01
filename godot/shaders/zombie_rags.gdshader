shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/sound_normal.gdshaderinc"
// Boots, kneepads and other things worn over the body, once a limb under them is gone. As the
// ordinary paint, except that it ends where the limb does.

uniform bool camera_fade = false;
instance uniform vec4 ends = vec4(9.0);

varying vec4 along;

void vertex() {
	along = CUSTOM1;
}

void fragment() {
	NORMAL = sound_normal(NORMAL, VIEW);
	if (camera_fade) {
		vec2 px = floor(FRAGCOORD.xy);
		float grain = fract(52.9829189 * fract(dot(px, vec2(0.06711056, 0.00583715))));
		if (grain > smoothstep(0.26, 0.96, length(VERTEX))) {
			discard;
		}
	}
	vec4 left = ends - along;
	if (min(min(left.x, left.y), min(left.z, left.w)) < 0.0) {
		discard;
	}
	vec3 color = pow(COLOR.rgb, vec3(2.2));
	vec4 near = (1.0 - smoothstep(vec4(0.01), vec4(0.10), left)) * step(vec4(0.001), along);
	ALBEDO = mix(color, vec3(0.085, 0.006, 0.006), max(max(near.x, near.y), max(near.z, near.w)));
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
}

#include "res://scripts/world_gen/surfaces/style_light.gdshaderinc"
