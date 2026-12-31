shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// The smoke that a wildfire's front sends up, one soft puff an instance, moved here alone.
// INSTANCE_CUSTOM: where on its way it is, its size, how thick, and a random number.

#include "res://scripts/wildfire/wildfire.gdshaderinc"

uniform vec3 smoke : source_color = vec3(0.30, 0.27, 0.25);
uniform vec3 lit : source_color = vec3(1.0, 0.36, 0.08);
uniform float light = 1.0; // Of the day.
uniform float glow = 0.0; // How far the fire lights it from below.

varying float up;
varying float thick;
varying float dice;

void vertex() {
	float rise = fract(INSTANCE_CUSTOM.x + TIME * 0.022);
	up = rise;
	dice = INSTANCE_CUSTOM.w;
	vec3 root = MODEL_MATRIX[3].xyz;
	float tall = pow(rise, 0.8) * 150.0;
	root.y += 4.0 + tall;
	root.xz += wildfire_way.xy * rise * (60.0 + 190.0 * rise);
	root.xz += vec2(sin(dice * 40.0 + rise * 5.0), cos(dice * 70.0 + rise * 4.0)) * (4.0 + rise * 16.0);
	float size = INSTANCE_CUSTOM.y * (20.0 + 85.0 * rise);
	float turn = dice * 6.28 + rise * (dice - 0.5) * 3.0;
	vec2 corner = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy * size;
	float near = distance(root, CAMERA_POSITION_WORLD);
	// Nobody has a sheet of it in the face.
	thick = INSTANCE_CUSTOM.z * smoothstep(0.0, 0.08, rise) * (1.0 - smoothstep(0.45, 1.0, rise)) * smoothstep(size * 0.7, size * 1.6, near);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(root + INV_VIEW_MATRIX[0].xyz * corner.x + INV_VIEW_MATRIX[1].xyz * corner.y, 1.0);
	UV = VERTEX.xy * 2.0;
}

void fragment() {
	// Billows: a round puff that three rows of soft waves have eaten into.
	vec2 at = UV * 3.1 + dice * 37.0;
	float lumps = sin(at.x + 1.3 * sin(at.y * 1.1 + dice * 9.0)) * sin(at.y * 1.2 + 1.1 * sin(at.x * 0.9)) + 0.5 * sin(at.x * 2.3 + at.y * 1.7) * sin(at.y * 2.6 - at.x);
	float shape = smoothstep(0.0, 0.75, 1.0 - length(UV) + 0.16 * lumps - 0.1) * (1.0 - smoothstep(0.8, 1.0, length(UV)));
	vec3 c = smoke * mix(0.75, 1.15, dice) * (1.0 + 0.25 * lumps - 0.2 * UV.y) * light;
	ALBEDO = mix(c, lit, glow * (1.0 - smoothstep(0.0, 0.28, up)));
	ALPHA = shape * thick;
}
