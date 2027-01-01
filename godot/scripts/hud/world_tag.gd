extends RefCounted
## The small floating name over a thing in the world, such as a stash or a breaker. All of them
## have one size and one look, are only there for somebody who is near, and fade as they go.

const UiKit := preload("res://scripts/hud/ui_kit.gd")

const LETTER := 0.0032  # Metres to a pixel of the font, so that capitals are 10 cm tall.
const FONT := 44
const NEAR := 13.0
const FADE := 3.0


static func over(into: Node3D, words: String, at: Vector3, tint := UiKit.INK) -> Label3D:
	var tag := Label3D.new()
	tag.text = words
	tag.position = at
	tag.modulate = tint
	dress(tag)
	into.add_child(tag)
	return tag


static func dress(tag: Label3D) -> void:
	tag.font = UiKit.far_font()  # Stays whole when it is small.
	tag.font_size = FONT
	tag.pixel_size = LETTER
	tag.outline_size = 12
	tag.outline_modulate = Color(UiKit.PLATE, 0.85)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.visibility_range_end = NEAR
	tag.visibility_range_end_margin = FADE
	tag.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
