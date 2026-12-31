shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// A clump of flames in a wildfire. Nothing is moved on the processor: each clump knows when the fire
// gets to it and burns up, flickers and dies by that.
// INSTANCE_CUSTOM: the second it catches fire (or less than 0 for one that always burns), its size, and two random numbers.
// UV2: how far this tongue is out of step, and its random number.

#include "res://scripts/wildfire/wildfire.gdshaderinc"

varying float high;
varying float heat;
varying float own;

void vertex() {
	float age = INSTANCE_CUSTOM.x < 0.0 ? 15.0 : wildfire_at.z - INSTANCE_CUSTOM.x + INSTANCE_CUSTOM.z * 6.0;
	float life = smoothstep(-1.0, 5.0, age) * (1.0 - smoothstep(24.0, 42.0, age)) * wildfire_way.z;
	float beat = TIME * (5.0 + UV2.y * 4.0) + INSTANCE_CUSTOM.z * 50.0 + UV2.x * 20.0;
	float lick = 0.78 + 0.22 * sin(beat) + 0.14 * sin(beat * 2.3 + 1.0);
	high = VERTEX.y;
	heat = life;
	own = UV2.y;
	float size = INSTANCE_CUSTOM.y * life;
	vec3 at = VERTEX * vec3(mix(1.15, 0.9, high), lick, mix(1.15, 0.9, high)) * size;
	// The tips lean with the wind and wander.
	at.xz += (wildfire_way.xy * 0.34 + vec2(sin(beat * 0.7), cos(beat * 0.6)) * 0.09) * high * high * size;
	VERTEX = at;
}

void fragment() {
	vec3 root = vec3(1.0, 0.62, 0.16) * 1.7;
	vec3 body = vec3(1.0, 0.27, 0.03) * 1.35;
	vec3 tip = vec3(0.62, 0.06, 0.01) * 1.1;
	vec3 c = mix(root, body, smoothstep(0.08, 0.42 + own * 0.15, high));
	ALBEDO = mix(c, tip, smoothstep(0.55, 1.0, high));
}
