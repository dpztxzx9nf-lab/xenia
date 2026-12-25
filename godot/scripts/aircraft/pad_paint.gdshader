shader_type spatial;
render_mode shadows_disabled;
// Paint lying on a floor. It is drawn a thousandth nearer to the eye than it is, which moves
// nothing on the screen but keeps it from flickering against the floor in the distance.

void vertex() {
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	}
	mat4 nearer = mat4(1.0);
	nearer[0][0] = 0.999;
	nearer[1][1] = 0.999;
	nearer[2][2] = 0.999;
	MODELVIEW_MATRIX = nearer * MODELVIEW_MATRIX;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.15;
}
