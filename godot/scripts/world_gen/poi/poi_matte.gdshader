shader_type spatial;
// The flat paint of every landmark, one draw for a whole place. Bare steel is told by its own
// cool grey, as in poi_materials.gd, and gets a brushed shine. Asphalt is told the same way, and
// shines when it is wet. Everything else stays matte.

#include "res://scripts/world_gen/road_wet.gdshaderinc"
#include "res://scripts/world_gen/surfaces/surface_pbr.gdshaderinc"

varying flat float steel;
varying flat float tarmac;
varying vec3 place;
varying flat int kind;
varying vec3 spot;
varying vec3 way;

void vertex() {
	vec3 c = COLOR.rgb;
	float cool = c.b - c.r;
	float even = abs(c.g - (c.r + c.b) * 0.5);
	steel = step(0.055, cool) * step(cool, 0.105) * step(even, 0.02) * step(0.42, c.b) * step(c.b, 0.86);
	// PoiMaterials.ASPHALT, lying flat.
	tarmac = step(distance(c, vec3(0.251, 0.263, 0.294)), 0.012) * step(0.8, (MODEL_NORMAL_MATRIX * NORMAL).y);
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	kind = surface_kind(COLOR.a);
	// In the space of the mesh, so that nothing slides when the floating origin moves.
	spot = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	way = NORMAL;
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	}
}

void fragment() {
	vec3 paint = COLOR.rgb;
	vec3 normal = NORMAL;
	float rough = surface(kind, spot, way, length(VERTEX), VERTEX, paint, normal);
	NORMAL = normal;
	METALLIC = 0.65 * steel;
	// Metal scatters less light, and there is no sky here for it to mirror instead.
	ALBEDO = paint * (1.0 + METALLIC);
	ROUGHNESS = clamp(mix(0.88, 0.4, steel) * rough, 0.1, 1.0);
	SPECULAR = mix(0.2, 0.5, steel);
	if (tarmac > 0.5 && wet > 0.0) {
		float pool = puddles(place.xz);
		ALBEDO *= 1.0 - wet * mix(0.26, 0.4, pool);
		ROUGHNESS = min(ROUGHNESS, tarmac_roughness * (1.0 - 0.4 * pool));
		SPECULAR = max(SPECULAR, tarmac_specular);
		EMISSION = wet_sheen(dot(NORMAL, VIEW), pool);
	}
}
