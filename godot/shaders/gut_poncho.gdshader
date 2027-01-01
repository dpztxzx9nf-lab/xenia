shader_type spatial;
render_mode cull_disabled;
// A cheap rain poncho with the insides of the infected rubbed all over it. COLOR.r is how much blood
// lies there, COLOR.g is 1 on the lengths of gut hung over it. See survival/gut_poncho.gd.
uniform vec4 cloth : source_color = vec4(0.33, 0.37, 0.26, 1.0);
uniform vec4 blood : source_color = vec4(0.20, 0.012, 0.014, 1.0);
uniform vec4 dried : source_color = vec4(0.085, 0.022, 0.016, 1.0);
uniform vec4 gut : source_color = vec4(0.40, 0.17, 0.145, 1.0);
varying vec3 rest;

float dice(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float cloud(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(dice(i), dice(i + vec3(1, 0, 0)), f.x), mix(dice(i + vec3(0, 1, 0)), dice(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(dice(i + vec3(0, 0, 1)), dice(i + vec3(1, 0, 1)), f.x), mix(dice(i + vec3(0, 1, 1)), dice(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	rest = VERTEX;
}

void fragment() {
	// Handfuls wiped downward: stretched along the way they ran.
	float big = cloud(rest * vec3(13.0, 5.0, 13.0));
	float fine = cloud(rest * vec3(52.0, 15.0, 52.0));
	float cover = smoothstep(0.50, 0.60, big * 0.62 + fine * 0.38 + (COLOR.r - 0.5) * 0.62);
	float wet = cover * smoothstep(0.35, 0.75, fine * 0.5 + big * 0.5 + 0.12);
	vec3 color = cloth.rgb * mix(0.72, 1.06, fine);
	color = mix(color, mix(dried.rgb, blood.rgb, wet), cover);
	vec3 flesh = mix(gut.rgb, blood.rgb * 1.3, smoothstep(0.45, 0.8, fine));
	color = mix(color, flesh, COLOR.g);
	ALBEDO = color * (FRONT_FACING ? 1.0 : 0.35);
	ROUGHNESS = mix(mix(0.62, 0.9, cover), 0.28, max(wet, COLOR.g));
	SPECULAR = 0.5;
}

#define STYLE_FROM 0.12
#define STYLE_TO 0.27
#define STYLE_RIM 0.5
#include "res://scripts/world_gen/surfaces/style_light.gdshaderinc"
