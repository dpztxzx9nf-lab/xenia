extends RefCounted

## Settings shared by both combat modes and the Gun Range.
const COLORS := {
	"White": Color.WHITE, "Cyan": Color("65F3FF"), "Amber": Color("FFD060"),
	"Magenta": Color("FF84DA"), "Green": Color("9CFA63")
}


static func hud_scale() -> float:
	return float(Settings.get_value("hud_scale"))


static func reticle_scale() -> float:
	return float(Settings.get_value("reticle_size"))


static func reticle_color() -> Color:
	return COLORS.get(String(Settings.get_value("reticle_color")), Color.WHITE)


static func reduced_flashes() -> bool:
	return bool(Settings.get_value("reduced_flashes"))


static func contrast_label(label: Label) -> void:
	if not is_instance_valid(label):
		return
	if Settings.get_value("high_contrast"):
		label.add_theme_color_override("font_outline_color", Color("16141A"))
		label.add_theme_constant_override("outline_size", 8)
	else:
		label.remove_theme_color_override("font_outline_color")
		label.remove_theme_constant_override("outline_size")


static func anchored_group(layer: CanvasLayer, preset: Control.LayoutPreset, offset: Vector2) -> Control:
	var group := Control.new()
	group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(group)
	group.set_anchors_and_offsets_preset(preset)
	group.offset_left = offset.x
	group.offset_top = offset.y
	group.offset_right = offset.x
	group.offset_bottom = offset.y
	return group
