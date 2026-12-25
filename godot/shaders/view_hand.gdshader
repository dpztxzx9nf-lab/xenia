shader_type spatial;
render_mode specular_disabled;
// A first-person hand, in the plain skin color of the person's own texture.
#include "res://shaders/view_arm.gdshaderinc"
uniform vec4 skin : source_color = vec4(1.0);

void vertex() {
	float height = VERTEX.y;
	// The raw edge behind the wrist goes under the skin of the arm.
	VERTEX.xz -= normalize(VERTEX.xz) * 0.005 * (1.0 - smoothstep(-0.030, -0.016, height));
	VERTEX = bend(VERTEX, height);
	NORMAL = normalize(bend(NORMAL, height));
	MODELVIEW_MATRIX = held_place;
	MODELVIEW_NORMAL_MATRIX = mat3(held_place);
}

void fragment() {
	ALBEDO = skin.rgb * SHADE;
	ROUGHNESS = 0.9;
}
