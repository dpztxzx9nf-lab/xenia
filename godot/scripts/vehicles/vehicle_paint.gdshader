shader_type spatial;
// Flat, matte vertex colour for vehicles.

// Seen from the driver's seat: the exact place in front of the camera. The world is so large
// that going through world positions shifts each point by a millimetre or two, which would
// make a dashboard this close to the eye shimmer.
uniform bool held = false;
uniform mat4 held_place = mat4(1.0);
// Backlight for the dials.
uniform float lit = 0.0;
uniform vec4 tint : source_color = vec4(1.0);

void vertex() {
	if (held) {
		MODELVIEW_MATRIX = held_place;
		MODELVIEW_NORMAL_MATRIX = mat3(held_place);
	}
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	}
}

void fragment() {
	ALBEDO = COLOR.rgb * tint.rgb;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	EMISSION = COLOR.rgb * lit * 0.45;
}
