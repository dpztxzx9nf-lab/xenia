extends "res://scripts/world_gen/loot_hud.gd"
## The voice of the bunkers in the shared prompt, and the clock of a breach.

const TopBanners := preload("res://scripts/hud/top_banners.gd")

var _breach: PanelContainer
var _clock: Label
var _bar: ProgressBar


func _init() -> void:
	super._init()
	name = "BunkerHud"
	var layer := CanvasLayer.new()
	layer.layer = 7
	add_child(layer)
	var top := Control.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	layer.add_child(top)
	_breach = _plate(Color("FF6A3D"))
	_breach.visible = false
	top.add_child(_breach)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 5)
	_breach.add_child(stack)
	_clock = _label(stack, 22, INK)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	HUD_PREFS.contrast_label(_clock)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.step = 0.0
	_bar.custom_minimum_size = Vector2(300, 7)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(1, 1, 1, 0.14)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("FFA431")
	_bar.add_theme_stylebox_override("background", back)
	_bar.add_theme_stylebox_override("fill", fill)
	stack.add_child(_bar)
	_breach.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_breach.position = Vector2(0, 176)
	TopBanners.join(top, TopBanners.Row.VAULT, false)


## Less than 0 seconds puts it away.
func show_breach(left: float, whole: float, inside: bool) -> void:
	_breach.visible = left >= 0.0
	if left < 0.0:
		return
	_clock.text = "VAULT BREACH  0:%02d   %s" % [ceili(left), "HOLD THE CORRIDOR" if inside else "GET BACK INSIDE"]
	_bar.value = 1.0 - left / maxf(whole, 0.1)


func breach_text() -> String:
	return _clock.text if _breach.visible else ""
