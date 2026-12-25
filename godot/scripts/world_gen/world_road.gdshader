shader_type spatial;
render_mode cull_disabled, diffuse_lambert;
// UV = (metres right of the middle, metres along). COLOR.r: 0 asphalt, 1 dirt.
// COLOR.g: half the paved width / 10.

#include "res://scripts/world_gen/road_wet.gdshaderinc"

uniform vec3 asphalt : source_color = vec3(0.25, 0.26, 0.29);
uniform vec3 gravel : source_color = vec3(0.60, 0.53, 0.42);
uniform vec3 dirt : source_color = vec3(0.72, 0.55, 0.36);
uniform vec3 rut : source_color = vec3(0.59, 0.43, 0.28);
uniform vec3 white : source_color = vec3(0.95, 0.94, 0.90);
uniform vec3 yellow : source_color = vec3(0.98, 0.76, 0.16);

float stripe(float x, float at, float wide) {
	float soft = max(fwidth(x), 0.01);
	return (1.0 - smoothstep(wide - soft, wide + soft, abs(x - at))) * min(wide / soft, 1.0);
}

void fragment() {
	float x = UV.x;
	float edge = COLOR.g * 10.0;
	float dash = step(fract(UV.y / 12.0), 0.45);
	vec3 paved = mix(asphalt, white, stripe(abs(x), edge - 0.45, 0.09));
	paved = mix(paved, yellow, stripe(x, 0.0, 0.1) * dash);
	vec3 track = mix(dirt, rut, stripe(abs(x), 1.15, 0.38));
	vec3 c = mix(paved, track, step(0.5, COLOR.r));
	c = mix(c, gravel, step(edge, abs(x)) * (1.0 - step(0.5, COLOR.r)));
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	// Tarmac has a dull sheen under a low sun. Dirt and gravel have none.
	float tarmac = step(abs(x), edge) * (1.0 - step(0.5, COLOR.r));
	float pool = puddles(UV) * tarmac;
	ALBEDO = c * (1.0 - wet * mix(0.12, mix(0.26, 0.4, pool), tarmac));
	ROUGHNESS = mix(1.0, tarmac_roughness * (1.0 - 0.4 * pool), tarmac);
	SPECULAR = tarmac_specular * tarmac;
	EMISSION = wet_sheen(dot(NORMAL, VIEW), pool) * tarmac;
}
