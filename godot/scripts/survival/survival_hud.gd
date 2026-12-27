extends CanvasLayer
## Active food-buff badges, the bandage wrap bar, the crimson bleed pulse and the chill frost.

var kit: Node

var _badges: HBoxContainer
var _pills: Array[Label] = []
var _wrap_back: ColorRect
var _wrap_fill: ColorRect
var _wrap_label: Label
var _bleed: ColorRect
var _frost: ColorRect
var _hint: Label
var _pulse := 0.0


func setup(owner: Node) -> void:
	kit = owner
	name = "SurvivalHud"
	layer = 8


func _ready() -> void:
	_bleed = _edge(Color(0.62, 0.05, 0.08, 0.0))
	_frost = _edge(Color(0.72, 0.86, 0.98, 0.0))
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
	_wrap_label.add_theme_color_override("font_color", Color("FFF4D6"))
	_wrap_label.visible = false
	add_child(_wrap_label)
	_hint = Label.new()
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.offset_left = -320.0
	_hint.offset_right = 320.0
	_hint.offset_top = -52.0
	_hint.offset_bottom = -28.0
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 13)
	_hint.add_theme_color_override("font_color", Color("D7E4C8"))
	add_child(_hint)


func _process(delta: float) -> void:
	if kit == null:
		return
	_pulse += delta
	_paint_badges()
	_paint_wrap()
	_paint_bleed()
	_paint_frost()
	_hint.text = kit.hint_words()


func badge_count() -> int:
	var n := 0
	for pill in _pills:
		if pill.visible:
			n += 1
	return n


func wrap_visible() -> bool:
	return _wrap_back != null and _wrap_back.visible


func bleed_alpha() -> float:
	return _bleed.color.a if _bleed else 0.0


func frost_alpha() -> float:
	return _frost.color.a if _frost else 0.0


func _paint_badges() -> void:
	var rows: Array = kit.badge_rows()
	if kit.bleeding:
		rows.append({"label": "BLEEDING", "left": 0.0, "tint": Color("E24B4B"), "bleed": true})
	if kit.chill > 0.18:
		rows.append({"label": "CHILL  %d%%" % roundi(kit.chill * 100.0), "left": 0.0, "tint": Color("B9D7F2"), "chill": true})
	while _pills.size() < rows.size():
		var pill := Label.new()
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_theme_font_size_override("font_size", 13)
		_badges.add_child(pill)
		_pills.append(pill)
	for i in _pills.size():
		var pill := _pills[i]
		if i >= rows.size():
			pill.visible = false
			continue
		var row: Dictionary = rows[i]
		pill.visible = true
		if row.get("bleed", false) or row.get("chill", false):
			pill.text = String(row["label"])
		else:
			pill.text = "%s  %ds" % [row["label"], ceili(float(row["left"]))]
		# Even the same colour again would lay the label out anew.
		if not pill.has_theme_color_override("font_color") or pill.get_theme_color("font_color") != row["tint"]:
			pill.add_theme_color_override("font_color", row["tint"])


func _paint_wrap() -> void:
	var wrapping: bool = kit.wrap_left > 0.0
	_wrap_back.visible = wrapping
	_wrap_label.visible = wrapping
	if wrapping:
		var share: float = clampf(1.0 - kit.wrap_left / kit.WRAP_TIME, 0.0, 1.0)
		_wrap_fill.anchor_right = share
		_wrap_fill.offset_right = 0.0
		_wrap_label.text = "FIELD BANDAGE"


func _paint_bleed() -> void:
	if kit.bleeding:
		_bleed.color.a = 0.16 + 0.10 * (0.5 + 0.5 * sin(_pulse * 5.2))
	else:
		_bleed.color.a = move_toward(_bleed.color.a, 0.0, 0.08)
	_bleed.visible = _bleed.color.a > 0.0  # A clear sheet over the whole screen still takes time.


func _paint_frost() -> void:
	_frost.color.a = clampf(kit.chill * 0.38, 0.0, 0.38)
	_frost.visible = _frost.color.a > 0.0


func _edge(tint: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = tint
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(rect)
	return rect
