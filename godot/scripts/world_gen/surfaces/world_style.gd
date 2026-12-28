class_name WorldStyle
extends RefCounted
## The look of the open world, for things that bring no shader of their own. The light is in
## style_light.gdshaderinc, the twelve colours in style_paint.gdshaderinc.


## One plain coat for a mesh that brings its own colours, or of `tint` where it brings none.
## The caller owns it.
static func prop(roughness := 0.88, metallic := 0.0, tint := Color.TRANSPARENT) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = load("res://scripts/world_gen/surfaces/style_prop.gdshader")
	paint.set_shader_parameter(&"roughness", roughness)
	paint.set_shader_parameter(&"metallic", metallic)
	paint.set_shader_parameter(&"painted", 1.0 if tint.a == 0.0 else 0.0)
	if tint.a > 0.0:
		paint.set_shader_parameter(&"tint", tint)
	return paint


## The same for loose things made to be spotted, such as crates and machines, which keep most of
## their own colour. For meshes that bring their own.
static func loose(roughness := 0.88, metallic := 0.0) -> ShaderMaterial:
	var paint := prop(roughness, metallic)
	paint.set_shader_parameter(&"pull", 0.4)
	return paint
