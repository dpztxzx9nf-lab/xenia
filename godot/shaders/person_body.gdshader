shader_type spatial;
render_mode specular_disabled, cull_disabled;
// Matte outfit and skin. The inside of the shorts and sleeves shows when a knee
// or arm comes up, so back faces are drawn, dark like the inside of clothing.
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;

void fragment() {
	ALBEDO = texture(albedo_map, UV).rgb * (FRONT_FACING ? 1.0 : 0.2);
	NORMAL_MAP = texture(normal_map, UV).rgb;
	ROUGHNESS = 0.9;
}
