shader_type spatial;
render_mode cull_back, diffuse_burley, specular_disabled;
// The flat paint of everything that grows or stands on the land, one draw for a whole tile.
// With `day` at 0 it is exactly WorldShapes.paint(). By day leaves get three clean steps of
// colour by which way a face looks, and each plant its own tone. It is all worked out per
// corner: no face shares its corners with one that looks another way, so the steps stay crisp.

// How far the sun is up, 0 to 1. WorldAtmosphere sets it.
uniform float day = 0.0;

const vec3 CROWN = vec3(1.20, 1.10, 0.86);
const vec3 BELLY = vec3(0.70, 0.84, 0.98);
const vec3 COOL = vec3(0.92, 0.90, 1.10);
const vec3 WARM = vec3(1.12, 0.98, 1.04);

void vertex() {
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	}
	// WorldShapes.toned() keeps a leaf's tone in alpha, under LEAF_TOP. Bark and stone have 1.
	float leaf = step(COLOR.a, 0.8) * day;
	vec3 tone = mix(COOL, WARM, COLOR.a / 0.75);
	tone *= mix(BELLY, mix(vec3(1.0), CROWN, smoothstep(0.52, 0.60, NORMAL.y)), smoothstep(-0.16, -0.08, NORMAL.y));
	COLOR.rgb *= mix(vec3(1.0), tone, leaf);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
