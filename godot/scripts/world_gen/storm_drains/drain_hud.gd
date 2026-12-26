extends "res://scripts/world_gen/loot_hud.gd"
## The voice of the storm drains in the shared prompt, and the black that covers
## the climb between a street and its tunnel.

const FADE := 0.24

var _black: ColorRect
var _fade: Tween


func _init() -> void:
	super._init()
	name = "StormDrainHud"
	_black = ColorRect.new()
	_black.name = "Climb"
	_black.color = Color(0.012, 0.016, 0.018, 1.0)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.modulate.a = 0.0
	_black.visible = false
	var layer := CanvasLayer.new()
	layer.layer = 6  # Under the prompt.
	add_child(layer)
	layer.add_child(_black)


## Ends when it is as dark or as clear as asked.
func cover(on: bool) -> Signal:
	if _fade:
		_fade.kill()
	_black.visible = true
	_fade = create_tween()
	_fade.tween_property(_black, "modulate:a", 1.0 if on else 0.0, FADE).set_trans(Tween.TRANS_SINE)
	if not on:
		_fade.tween_callback(_black.hide)
	return _fade.finished


func covered() -> float:
	return _black.modulate.a if _black.visible else 0.0
