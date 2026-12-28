shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
// The flat paint of everything that grows or stands on the land, one draw for a whole tile.
// With `day` at 0 it is exactly WorldShapes.paint(). By day leaves get three clean steps of
// colour by which way they look, and each plant its own tone. It is all worked out per corner.

// How far the sun is up, 0 to 1. WorldAtmosphere sets it.
uniform float day = 0.0;
// Plants whose root is this near to `close_from`, both in the scene, are drawn in full by
// close_plants.gd, whose own copy of this has `whole` at 1, and are left out of the tiles.
uniform vec2 close_from = vec2(0.0);
uniform float close_reach = 0.0;
uniform float whole = 0.0;

const vec3 CROWN = vec3(1.20, 1.10, 0.86);
const vec3 BELLY = vec3(0.70, 0.84, 0.98);
const vec3 COOL = vec3(0.92, 0.90, 1.10);
const vec3 WARM = vec3(1.12, 0.98, 1.04);

void vertex() {
	// A tile's corners have the root of their plant in UV, or 200 for what is never drawn in full.
	if (whole < 0.5 && UV.x < 100.0 && distance((MODEL_MATRIX * vec4(UV.x, 0.0, UV.y, 1.0)).xz, close_from) < close_reach) {
		VERTEX = vec3(UV.x, 0.0, UV.y);
	}
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	}
	// WorldShapes.toned() keeps a leaf's tone in alpha, under LEAF_TOP. Bark and stone have 1.
	float leaf = step(COLOR.a, 0.8) * day;
	vec3 tone = mix(COOL, WARM, mix(COLOR.a / 0.75, INSTANCE_CUSTOM.x, whole));
	tone *= mix(BELLY, mix(vec3(1.0), CROWN, smoothstep(0.52, 0.60, NORMAL.y)), smoothstep(-0.16, -0.08, NORMAL.y));
	COLOR.rgb *= mix(vec3(1.0), tone, leaf);
}

void fragment() {
	// A leaf is one sheet, lit by the crown it grows on from whichever side it is seen.
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
