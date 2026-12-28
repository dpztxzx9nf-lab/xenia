shader_type spatial;
render_mode cull_disabled;
// UV = (metres right of the middle, metres along). COLOR.r: 0 asphalt, 1 dirt.
// COLOR.g: half the paved width / 10.

#include "res://scripts/world_gen/road_wet.gdshaderinc"
#include "res://scripts/world_gen/surfaces/surface_pbr.gdshaderinc"
#include "res://scripts/world_gen/surfaces/style_land.gdshaderinc"

uniform vec3 asphalt : source_color = vec3(0.252, 0.238, 0.310);
uniform vec3 gravel : source_color = vec3(0.637, 0.525, 0.388);
uniform vec3 dirt : source_color = vec3(0.710, 0.551, 0.369);
uniform vec3 rut : source_color = vec3(0.555, 0.436, 0.309);
uniform vec3 white : source_color = vec3(0.991, 0.937, 0.862);
uniform vec3 yellow : source_color = vec3(0.921, 0.674, 0.305);

float stripe(float x, float at, float wide) {
	float soft = max(fwidth(x), 0.01);
	return (1.0 - smoothstep(wide - soft, wide + soft, abs(x - at))) * min(wide / soft, 1.0);
}

void fragment() {
	float x = UV.x;
	float edge = COLOR.g * 10.0;
	float dash = step(fract(UV.y / 12.0), 0.45);
	float tarmac = step(abs(x), edge) * (1.0 - step(0.5, COLOR.r));
	// The stones of the asphalt lie under the markings, which only wear a little with them.
	vec3 grit = vec3(1.0);
	vec3 normal = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float rough = surface(tarmac > 0.5 ? SURFACE_ASPHALT : SURFACE_PLAIN, vec3(UV.x, 0.0, UV.y), vec3(0.0, 1.0, 0.0), length(VERTEX), VERTEX, grit, normal);
	vec3 worn = mix(vec3(1.0), grit, 0.4);
	vec3 paved = mix(asphalt * grit, white * worn, stripe(abs(x), edge - 0.45, 0.09));
	paved = mix(paved, yellow * worn, stripe(x, 0.0, 0.1) * dash);
	vec3 track = mix(dirt, rut, stripe(abs(x), 1.15, 0.38));
	vec3 c = mix(paved, track, step(0.5, COLOR.r));
	c = mix(c, gravel, step(edge, abs(x)) * (1.0 - step(0.5, COLOR.r)));
	float px = max(length(fwidth(UV)) * 0.7, 0.0008);
	if (tarmac < 0.5 && px < 0.12) {
		c *= land_earth(UV, px);
	}
	NORMAL = normal;
	// Tarmac has a dull sheen under a low sun. Dirt and gravel have none.
	float pool = puddles(UV) * tarmac;
	ALBEDO = c * (1.0 - wet * mix(0.12, mix(0.26, 0.4, pool), tarmac));
	ROUGHNESS = mix(1.0, min(tarmac_roughness * rough, 1.0) * (1.0 - 0.4 * pool), tarmac);
	SPECULAR = tarmac_specular * tarmac;
	EMISSION = wet_sheen(dot(NORMAL, VIEW), pool) * tarmac;
}

#define STYLE_SHINE 0.6
#include "res://scripts/world_gen/surfaces/style_light.gdshaderinc"
