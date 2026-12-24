shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// A riot visor: clear plate under scuffs, spatter and cracks.

uniform sampler2D paint_map : source_color, filter_linear_mipmap_anisotropic;
uniform bool camera_fade = false;

void fragment() {
	vec4 paint = texture(paint_map, UV);
	float glance = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);
	ALBEDO = paint.rgb * 0.8;
	ALPHA = clamp(paint.a + glance * 0.25, 0.0, 1.0) * (camera_fade ? smoothstep(0.26, 0.96, length(VERTEX)) : 1.0);
	ROUGHNESS = 0.34;
	SPECULAR = 0.5;
}
