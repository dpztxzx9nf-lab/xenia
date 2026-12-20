shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 tint : source_color = vec4(1.0);
uniform bool mag_removed = false;
varying vec3 model_point;

void vertex() {
	model_point = VERTEX;
}

void fragment() {
	// Hide only the baked silhouette of the magazine while the separate
	// animation prop is out. Coordinates belong to this one preview mesh.
	if (mag_removed && model_point.x > -0.749 && model_point.x < -0.578 && model_point.y < -0.031) {
		discard;
	}
	ALBEDO = tint.rgb;
}
