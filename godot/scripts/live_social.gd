extends CanvasLayer
## Live PLAY social HUD: a fading event feed and the hold-Tab world scoreboard.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const FEED_MAX := 5
const FEED_LIFE := 6.0
const FEED_FADE := 1.15
const SLATE := UiKit.PLATE
const CREAM := UiKit.INK
const LIVE := UiKit.GOOD
const AMBER := UiKit.AMBER
const MUTED := UiKit.MUTED
const CORAL := Color("FF7A66")
const INK := Color("16141A")

var board_open := false

var _feed_box: VBoxContainer
var _feed_rows: Array[Label] = []
var _events: Array[Dictionary] = []
var _board: PanelContainer
var _board_body: VBoxContainer
var _board_rows: VBoxContainer
var _empty: Label
var _map_open := false


func _ready() -> void:
	name = "LiveSocial"
	layer = 8
	_build_feed()
	_build_board()
	Settings.changed.connect(_layout)
	_layout()


func _process(delta: float) -> void:
	_map_open = Boot.map_open
	visible = not _map_open
	if not visible:
		board_open = false
		_board.visible = false
		return
	_age_feed(delta)
	_layout_feed()
	_board.visible = board_open


func set_board_held(held: bool) -> void:
	board_open = held and not Boot.map_open
	_board.visible = board_open and visible


func push(text: String, tint: Color = CREAM) -> void:
	var line := text.strip_edges()
	if line == "":
		return
	_events.push_front({"text": line, "tint": tint, "left": FEED_LIFE})
	while _events.size() > FEED_MAX:
		_events.pop_back()
	_paint_feed()


func push_kind(kind: String, data: Dictionary) -> void:
	match kind:
		"join":
			push("%s joined the world" % _who(data), LIVE)
		"leave":
			push("%s left the world" % _who(data), MUTED)
		"drop":
			var poi := String(data.get("poi", "")).strip_edges()
			var where := (" at %s" % poi) if poi != "" else ""
			push("%s claimed a supply drop%s" % [_who(data), where], AMBER)
		"hotspot":
			var poi := String(data.get("poi", "A hotspot")).strip_edges()
			push("%s cleared" % poi, LIVE)
		"kill":
			_push_kill(_who(data), "raider" if data.get("what") == "raider" else "zombie")
		"down":
			var by := String(data.get("by", "")).strip_edges()
			push("%s was taken down by %s" % [_who(data), by] if by != "" else "%s went down" % _who(data), CORAL)
		_:
			var text := String(data.get("text", "")).strip_edges()
			if text != "":
				push(text, CREAM)


## A run of kills by the same person is one line that counts.
func _push_kill(who: String, what: String) -> void:
	var count := 1
	for event in _events:
		if String(event.get("killer", "")) == who and event["what"] == what:
			count += int(event["count"])
			_events.erase(event)
			break
	push("%s eliminated a %s" % [who, what] if count == 1 else "%s eliminated %d %ss" % [who, count, what], CREAM)
	_events[0]["killer"] = who
	_events[0]["what"] = what
	_events[0]["count"] = count


func feed_count() -> int:
	return _events.size()


func feed_texts() -> PackedStringArray:
	var lines := PackedStringArray()
	for event in _events:
		lines.append(String(event["text"]))
	return lines


func show_rows(rows: Array) -> void:
	for child in _board_rows.get_children():
		child.queue_free()
	var ordered: Array = rows.duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa := int(a.get("score", 0))
		var sb := int(b.get("score", 0))
		if sa != sb:
			return sa > sb
		return String(a.get("name", "")) < String(b.get("name", ""))
	)
	_empty.visible = ordered.is_empty()
	for row in ordered:
		if typeof(row) != TYPE_DICTIONARY:
			continue
		_board_rows.add_child(_board_line(row))


func row_count() -> int:
	return _board_rows.get_child_count()


func _who(data: Dictionary) -> String:
	var title := String(data.get("name", "")).strip_edges()
	return title if title != "" else "A survivor"


func _age_feed(delta: float) -> void:
	for event in _events:
		event["left"] = float(event["left"]) - delta
	var kept: Array[Dictionary] = []
	for event in _events:
		if float(event["left"]) > 0.0:
			kept.append(event)
	if kept.size() != _events.size():
		_events = kept
	_paint_feed()


func _paint_feed() -> void:
	for i in FEED_MAX:
		var row := _feed_rows[i]
		if i >= _events.size():
			row.visible = false
			continue
		var event: Dictionary = _events[i]
		var left := float(event["left"])
		row.visible = true
		row.text = String(event["text"])
		row.add_theme_color_override("font_color", event["tint"])
		row.modulate.a = 1.0 if left > FEED_FADE else clampf(left / FEED_FADE, 0.0, 1.0)


func _layout() -> void:
	var scale := HUD_PREFS.hud_scale()
	_feed_box.scale = Vector2.ONE * scale
	_board.scale = Vector2.ONE * scale
	_layout_feed()


func _layout_feed() -> void:
	var top := 16.0
	if bool(Settings.get_value("show_perf")):
		top = 36.0
	_feed_box.offset_top = top
	_feed_box.offset_bottom = top + 148.0
	_feed_box.offset_left = -640
	_feed_box.offset_right = -258


func _build_feed() -> void:
	_feed_box = VBoxContainer.new()
	_feed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_feed_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_feed_box.offset_left = -640
	_feed_box.offset_right = -258
	_feed_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	_feed_box.add_theme_constant_override("separation", 3)
	add_child(_feed_box)
	for i in FEED_MAX:
		var row := Label.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_theme_font_size_override("font_size", 16)
		row.add_theme_color_override("font_color", CREAM)
		row.add_theme_stylebox_override("normal", UiKit.box(Color(UiKit.PLATE, 0.72), Color.TRANSPARENT, 0, UiKit.ROUND, Vector2(10, 3)))
		row.size_flags_horizontal = Control.SIZE_SHRINK_END
		row.visible = false
		_feed_box.add_child(row)
		_feed_rows.append(row)


func _build_board() -> void:
	_board = PanelContainer.new()
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.set_anchors_preset(Control.PRESET_CENTER)
	_board.offset_left = -340
	_board.offset_right = 340
	_board.offset_top = -210
	_board.offset_bottom = 210
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color(SLATE, 0.82)
	skin.border_color = Color(LIVE, 0.38)
	skin.set_border_width_all(1)
	skin.set_corner_radius_all(12)
	skin.content_margin_left = 22
	skin.content_margin_right = 22
	skin.content_margin_top = 16
	skin.content_margin_bottom = 16
	_board.add_theme_stylebox_override("panel", skin)
	_board.visible = false
	add_child(_board)
	_board_body = VBoxContainer.new()
	_board_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board_body.add_theme_constant_override("separation", 8)
	_board.add_child(_board_body)
	var title := _label("LIVE WORLD", 20, AMBER, HORIZONTAL_ALIGNMENT_CENTER)
	_board_body.add_child(title)
	_board_body.add_child(_header())
	_board_rows = VBoxContainer.new()
	_board_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board_rows.add_theme_constant_override("separation", 4)
	_board_body.add_child(_board_rows)
	_empty = _label("No survivors in the world", 15, MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_board_body.add_child(_empty)


func _header() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	row.add_child(_col("SURVIVOR", 220, MUTED, HORIZONTAL_ALIGNMENT_LEFT))
	row.add_child(_col("SCORE", 70, MUTED, HORIZONTAL_ALIGNMENT_RIGHT))
	row.add_child(_col("ZOMBIES", 80, MUTED, HORIZONTAL_ALIGNMENT_RIGHT))
	row.add_child(_col("DROPS", 70, MUTED, HORIZONTAL_ALIGNMENT_RIGHT))
	row.add_child(_col("PING", 70, MUTED, HORIZONTAL_ALIGNMENT_RIGHT))
	return row


func _board_line(row: Dictionary) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 10)
	var you := bool(row.get("you", false))
	var ink := LIVE if you else CREAM
	var title := String(row.get("name", "Survivor"))
	if you:
		title += "  ·  YOU"
	line.add_child(_col(title, 220, ink, HORIZONTAL_ALIGNMENT_LEFT))
	line.add_child(_col(str(int(row.get("score", 0))), 70, ink, HORIZONTAL_ALIGNMENT_RIGHT))
	line.add_child(_col(str(int(row.get("zombies", 0))), 80, ink, HORIZONTAL_ALIGNMENT_RIGHT))
	line.add_child(_col(str(int(row.get("drops", 0))), 70, ink, HORIZONTAL_ALIGNMENT_RIGHT))
	var ping := int(row.get("ping", -1))
	var ping_ink := MUTED if ping < 0 else (LIVE if ping < 80 else (AMBER if ping < 160 else CORAL))
	line.add_child(_col("--" if ping < 0 else str(ping), 70, ping_ink, HORIZONTAL_ALIGNMENT_RIGHT))
	return line


func _col(text: String, width: float, tint: Color, align: int) -> Label:
	var label := _label(text, 16, tint, align)
	label.custom_minimum_size.x = width
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL if width >= 200.0 else Control.SIZE_FILL
	return label


func _label(text: String, size: int, tint: Color, align: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	HUD_PREFS.contrast_label(label, 5)
	return label
