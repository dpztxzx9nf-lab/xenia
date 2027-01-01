extends CanvasLayer
## Hunger and thirst once they are low, active food-buff badges, the bandage wrap bar, and the edge of the screen while bleeding or cold.

const Beat := preload("res://scripts/beat.gd")
const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const ScreenEdge := preload("res://scripts/screen_edge.gd")
const Prefs := preload("res://scripts/hud_preferences.gd")
const BLOOD := Color(0.58, 0.02, 0.05)
const FEVER := Color(0.42, 0.20, 0.08)
const WOUNDS: Array[Color] = [Color("D8D2C2"), Color("F2B65C"), Color("FF7466")]  # By how bad it is.
const HEAT := Color(1.0, 0.62, 0.24)
const FROST := Color(0.80, 0.91, 1.0)
const FOOT := 46.0  # Clear of the bottom of the screen, at a HUD scale of 1.
const DRIVING := 78.0  # Above the row of car keys.

var _beat := Beat.new(1.0 / 60.0)
var kit: Node

var _badges: HBoxContainer
var _pills: Array[Label] = []
var _wrap_back: ColorRect
var _wrap_fill: ColorRect
var _wrap_label: Label
var _edge: ScreenEdge
var _bleed := 0.0  # How strong each is now. Blood is the more urgent, so it hides the frost.
var _frost := 0.0
var _hint: Label
var _pulse := 0.0
var _driving := false


func setup(owner: Node) -> void:
	kit = owner
	name = "SurvivalHud"
	layer = 8
	add_to_group("survival_hud")


func _ready() -> void:
	_edge = ScreenEdge.new(0.74)
	add_child(_edge)
	_badges = HBoxContainer.new()
	_badges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badges.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_badges.offset_left = -280.0
	_badges.offset_right = 280.0
	_badges.offset_top = -118.0
	_badges.offset_bottom = -86.0
	_badges.alignment = BoxContainer.ALIGNMENT_CENTER
	_badges.add_theme_constant_override("separation", 8)
	add_child(_badges)
	_wrap_back = ColorRect.new()
	_wrap_back.color = Color(0.08, 0.08, 0.1, 0.72)
	_wrap_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wrap_back.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_wrap_back.offset_left = -140.0
	_wrap_back.offset_right = 140.0
	_wrap_back.offset_top = -78.0
	_wrap_back.offset_bottom = -62.0
	_wrap_back.visible = false
	add_child(_wrap_back)
	_wrap_fill = ColorRect.new()
	_wrap_fill.color = Color("E8D7B0")
	_wrap_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wrap_fill.anchor_left = 0.0
	_wrap_fill.anchor_top = 0.0
	_wrap_fill.anchor_right = 0.0
	_wrap_fill.anchor_bottom = 1.0
	_wrap_back.add_child(_wrap_fill)
	_wrap_label = Label.new()
	_wrap_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wrap_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_wrap_label.offset_left = -140.0
	_wrap_label.offset_right = 140.0
	_wrap_label.offset_top = -98.0
	_wrap_label.offset_bottom = -78.0
	_wrap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wrap_label.add_theme_font_size_override("font_size", 14)
	_wrap_label.add_theme_color_override("font_color", UiKit.INK)
	_wrap_label.visible = false
	add_child(_wrap_label)
	_hint = Label.new()
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.offset_top = -46.0
	_hint.offset_bottom = -20.0
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 14)
	_hint.add_theme_color_override("font_color", UiKit.INK)
	_hint.add_theme_stylebox_override("normal", Glass.pane(Glass.PANE, 13, Vector2(12, 3)))
	_hint.visible = false
	add_child(_hint)
	Settings.changed.connect(_fit)
	_fit()


func _fit() -> void:
	var over := (DRIVING if _driving else FOOT) * Prefs.hud_scale()
	_badges.offset_top = -over - 32.0
	_badges.offset_bottom = -over - 4.0
	_wrap_back.offset_top = -over - 54.0
	_wrap_back.offset_bottom = -over - 38.0
	_wrap_label.offset_top = -over - 76.0
	_wrap_label.offset_bottom = -over - 56.0


func _process(delta: float) -> void:
	if kit == null:
		return
	delta = _beat.due(delta)
	if delta <= 0.0:
		return
	_pulse += delta
	if _driving != _at_the_wheel():
		_driving = not _driving
		_fit()
	_paint_badges()
	_paint_wrap()
	_paint_edge(delta)
	var words: String = kit.hint_words()
	if words != _hint.text:
		_hint.text = words
		_hint.visible = words != ""
		_hint.reset_size()


func _at_the_wheel() -> bool:
	return kit.world != null and kit.world.has_method("_riding") and kit.world._riding()


## Seconds under a minute, minutes and seconds above.
static func _clock_words(left: float) -> String:
	var whole := ceili(left)
	return "%d:%02d" % [whole / 60, whole % 60] if whole >= 60 else "%ds" % whole


func badge_count() -> int:
	var n := 0
	for pill in _pills:
		if pill.visible:
			n += 1
	return n


## Where its row of pills begins on the screen, halfway up, or INF without any.
func row_start() -> Vector2:
	for pill in _pills:
		if pill.visible:
			var box := pill.get_global_rect()
			return Vector2(box.position.x, box.get_center().y)
	return Vector2.INF


func wrap_visible() -> bool:
	return _wrap_back != null and _wrap_back.visible


func bleed_alpha() -> float:
	return _bleed


func frost_alpha() -> float:
	return _frost


func _paint_badges() -> void:
	var rows: Array = kit.need_rows() + kit.badge_rows()
	for wound: Array in kit.wound_rows():
		rows.append({"label": wound[0], "left": 0.0, "tint": WOUNDS[wound[1]], "bleed": true})
	var feels: String = kit.body_words()
	if feels != "":
		rows.append({"label": feels, "left": 0.0, "tint": Color("B9D7F2") if kit.chill >= kit.body.heat else Color("F2B65C"), "chill": true})
	while _pills.size() < rows.size():
		var pill := Label.new()
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_theme_font_size_override("font_size", 15)
		pill.add_theme_stylebox_override("normal", Glass.pane(Glass.PANE, 15, Vector2(14, 5)))
		_badges.add_child(pill)
		_pills.append(pill)
	for i in _pills.size():
		var pill := _pills[i]
		if i >= rows.size():
			pill.visible = false
			continue
		var row: Dictionary = rows[i]
		pill.visible = true
		if row.get("bleed", false) or row.get("chill", false) or row.get("need", false):
			pill.text = Glass.calm(row["label"])
		else:
			pill.text = "%s  %s" % [Glass.calm(row["label"]), _clock_words(float(row["left"]))]
		# Even the same colour again would lay the label out anew.
		if not pill.has_theme_color_override("font_color") or pill.get_theme_color("font_color") != row["tint"]:
			pill.add_theme_color_override("font_color", row["tint"])


func _paint_wrap() -> void:
	var wrapping: bool = kit.wrap_left > 0.0
	_wrap_back.visible = wrapping
	_wrap_label.visible = wrapping
	if wrapping:
		var share: float = clampf(1.0 - kit.wrap_left / kit.aid_time, 0.0, 1.0)
		_wrap_fill.anchor_right = share
		_wrap_fill.offset_right = 0.0
		_wrap_label.text = kit.AID_WORDS.get(kit.aid, "")


func _paint_edge(delta: float) -> void:
	if kit.bleeding:
		_bleed = 0.38 if Prefs.reduced_flashes() else 0.38 + 0.10 * sin(_pulse * 5.2)
	else:
		_bleed = move_toward(_bleed, 0.0, delta * 1.5)
	_frost = smoothstep(0.12, 1.0, kit.chill) * 0.55
	if _bleed > 0.0:
		_edge.show_edge(BLOOD, _bleed)
	elif kit.fever() > 0.0:
		_edge.show_edge(FEVER, kit.fever() * (0.42 if Prefs.reduced_flashes() else 0.42 + 0.08 * sin(_pulse * 2.6)))
	elif kit.body.heat > kit.chill:
		_edge.show_edge(HEAT, smoothstep(0.45, 1.0, kit.body.heat) * 0.22)
	else:
		_edge.show_edge(FROST, _frost)
