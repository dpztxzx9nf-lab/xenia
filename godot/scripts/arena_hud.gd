extends CanvasLayer

## Zombie rounds display: round, points, prompts, revive progress and boss health.

const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const GOLD := Color("FFC23D")

var _round: Label
var _phase: Label
var _points: Label
var _gain: Label
var _team: Label
var _prompt: Label
var _hold_back: ColorRect
var _hold_fill: ColorRect
var _boss_box: Control
var _boss_fill: ColorRect
var _shown_points := -1
var _gain_total := 0
var _gain_left := 0.0


func _ready() -> void:
	layer = 7
	_round = _label(30, Color("FFDA9D"), Vector2(24, 24))
	_points = _label(34, GOLD, Vector2(24, 86))
	_gain = _label(24, GOLD, Vector2(150, 94))
	_team = _label(17, Color("D8D4CF"), Vector2(24, 134))
	_phase = _centered(26, Control.PRESET_CENTER_TOP, 31)
	_prompt = _centered(22, Control.PRESET_CENTER, 92)
	_hold_back = ColorRect.new()
	_hold_back.color = Color(0.05, 0.05, 0.07, 0.7)
	_hold_back.set_anchors_preset(Control.PRESET_CENTER)
	_hold_back.offset_left = -110
	_hold_back.offset_right = 110
	_hold_back.offset_top = 130
	_hold_back.offset_bottom = 140
	add_child(_hold_back)
	_hold_fill = ColorRect.new()
	_hold_fill.color = Color("7BD66B")
	_hold_fill.size = Vector2(0, 10)
	_hold_back.add_child(_hold_fill)
	_boss_box = Control.new()
	_boss_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_boss_box.offset_top = 74
	add_child(_boss_box)
	var title := Label.new()
	title.text = "THE FOREMAN"
	title.add_theme_font_size_override("font_size", 18)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(-220, -2)
	title.size = Vector2(440, 24)
	_boss_box.add_child(title)
	HUD_PREFS.contrast_label(title)
	var back := ColorRect.new()
	back.color = Color(0.05, 0.05, 0.07, 0.75)
	back.position = Vector2(-220, 26)
	back.size = Vector2(440, 14)
	_boss_box.add_child(back)
	_boss_fill = ColorRect.new()
	_boss_fill.color = Color("C22A22")
	_boss_fill.position = Vector2(-218, 28)
	_boss_box.add_child(_boss_fill)
	set_boss(-1.0)
	set_hold(-1.0)
	Settings.changed.connect(_apply_settings)
	_apply_settings()


func _apply_settings() -> void:
	var size_factor := HUD_PREFS.hud_scale()
	for label: Label in [_round, _points, _gain, _team, _phase, _prompt]:
		label.pivot_offset = Vector2(label.size.x * 0.5, 0.0) if label == _phase or label == _prompt else -label.position + Vector2(24, 24)
		label.scale = Vector2.ONE * size_factor
		HUD_PREFS.contrast_label(label)


func set_round(text: String) -> void:
	_round.text = text


func set_phase(text: String) -> void:
	_phase.text = text


func set_prompt(text: String) -> void:
	_prompt.text = text


func set_team(text: String) -> void:
	_team.text = text


func set_hold(amount: float) -> void:
	_hold_back.visible = amount >= 0.0
	_hold_fill.size.x = 220.0 * clampf(amount, 0.0, 1.0)


func set_boss(amount: float) -> void:
	_boss_box.visible = amount >= 0.0
	_boss_fill.size = Vector2(436.0 * clampf(amount, 0.0, 1.0), 10)


func set_points(value: int) -> void:
	if value == _shown_points:
		return
	if _shown_points >= 0 and value > _shown_points:
		_gain_total = value - _shown_points + (_gain_total if _gain_left > 0.0 else 0)
		_gain_left = 1.1
		_gain.text = "+%d" % _gain_total
	_shown_points = value
	_points.text = str(value)
	_gain.position.x = 40.0 + _points.get_theme_font("font").get_string_size(_points.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x


func restart() -> void:
	_shown_points = -1
	_gain_left = 0.0


func _process(delta: float) -> void:
	_gain_left = maxf(0.0, _gain_left - delta)
	_gain.modulate.a = clampf(_gain_left / 0.4, 0.0, 1.0)


func _label(font_size: int, tint: Color, at: Vector2) -> Label:
	var label := Label.new()
	label.position = at
	label.add_theme_font_size_override("font_size", font_size)
	label.modulate = tint
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


func _centered(font_size: int, anchor: Control.LayoutPreset, top: float) -> Label:
	var label := _label(font_size, Color.WHITE, Vector2.ZERO)
	label.set_anchors_preset(anchor)
	label.offset_left = -330
	label.offset_right = 330
	label.offset_top = top
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label
