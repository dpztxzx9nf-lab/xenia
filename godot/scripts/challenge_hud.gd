extends CanvasLayer
## The Timed Challenge readout: stopwatch, pace against the personal best, what is left, medal times and results.
## Flat solid panels carry the contrast, so the text needs no outline.

signal retry
signal next
signal leave

const PREFS := preload("res://scripts/hud_preferences.gd")
const RECORDS := preload("res://scripts/challenge_records.gd")
const INK := Color("131D38")
const INK_B := Color("22315A")
const TEXT := Color("FFFFFF")
const SOFT := Color("B9C6E4")
const YELLOW := Color("FFC928")
const AHEAD := Color("2FE07F")
const BEHIND := Color("FF5A4A")
const TINTS := [Color("FFC928"), Color("D3DEEA"), Color("E08A4A"), Color("5B6B93")]

var course := "steel"
var results: CenterContainer
var retry_button: Button
var _groups: Array[Control] = []
var _panels: Array[StyleBoxFlat] = []
var _fonts: Dictionary = {}
var _time: Label
var _penalty: Label
var _pace: Label
var _pace_box: StyleBoxFlat
var _best: Label
var _left: Label
var _cue: Label
var _pips: Pips
var _rows: Array[Dictionary] = []
var _lights: Pips
var _notice: Label
var _notice_left := 0.0
var _call: PanelContainer
var _card: VBoxContainer


## A medal on a ribbon, drawn flat in two tones.
class Medal extends Control:
	var rank := 3
	var size_px := 28.0

	func _init(which: int, across: float) -> void:
		rank = which
		size_px = across
		custom_minimum_size = Vector2(across, across * 1.25)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := size_px * 0.42
		var c := Vector2(size_px * 0.5, size_px * 0.80)
		var tint: Color = TINTS[rank]
		for s: float in [-1.0, 1.0]:
			draw_colored_polygon(PackedVector2Array([Vector2(c.x + s * size_px * 0.40, 0), Vector2(c.x + s * size_px * 0.10, 0), c + Vector2(-s * size_px * 0.08, -r * 0.4), c + Vector2(s * size_px * 0.24, -r * 0.4)]), Color("EE4B36") if s < 0.0 else Color("2A63D4"))
		draw_circle(c, r, tint.darkened(0.28), true, -1.0, true)
		draw_circle(c, r * 0.80, tint, true, -1.0, true)
		if rank > 2:
			return
		var star := PackedVector2Array()
		for i in 10:
			star.append(c + Vector2.UP.rotated(TAU * i / 10.0) * r * (0.56 if i % 2 == 0 else 0.25))
		draw_colored_polygon(star, tint.darkened(0.42))


## A row of round lamps: what is left on the course, or the start lights.
class Pips extends Control:
	var total := 0
	var filled := 0
	var tint := Color.WHITE
	var radius := 6.0

	func update(done: int, of: int, color: Color) -> void:
		if done == filled and of == total and color == tint:
			return
		filled = done
		total = of
		tint = color
		custom_minimum_size = Vector2(of * radius * 2.8, radius * 2.2)
		queue_redraw()

	func _draw() -> void:
		for i in total:
			draw_circle(Vector2((i * 2.8 + 1.4) * radius, radius * 1.1), radius, tint if i < filled else Color("41527F"), true, -1.0, true)


static func medal_tint(rank: int) -> Color:
	return TINTS[clampi(rank, 0, 3)]


## N, or Y on a controller, while the results are up.
static func is_next(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.pressed and not event.echo and event.keycode == KEY_N
	return event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_Y


func _ready() -> void:
	_build_clock()
	_build_left()
	_build_medals()
	_build_keys()
	# Low in the middle, clear of the arch, the crosshair and the targets.
	_call = _slab(_group(Control.PRESET_CENTER_BOTTOM, Vector2(0, -150)), INK, 14, 0.94)
	_call.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 16)
	_call.add_child(line)
	_lights = Pips.new()
	_lights.radius = 16.0
	_lights.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(_lights)
	_notice = _label(line, "", 38, YELLOW, 850)
	_call.hide()
	_build_results()
	Settings.changed.connect(_apply_settings)
	_apply_settings()


func _process(delta: float) -> void:
	if _notice_left > 0.0:
		_notice_left -= delta
		if _notice_left <= 0.0:
			_call.hide()
			_lights.hide()


# --- During a run ---------------------------------------------------------------------

func set_best(msec: int) -> void:
	_best.text = "PB  %s" % (RECORDS.clock(msec) if msec > 0 else "--.---")


## penalty names any time already added to the clock, such as misses or falls.
func show_time(msec: int, penalty := "") -> void:
	_time.text = RECORDS.clock(msec)
	_penalty.text = penalty if not penalty.is_empty() else "NO PENALTY"
	_penalty.add_theme_color_override("font_color", SOFT if penalty.is_empty() else BEHIND)
	var rank := RECORDS.medal(course, msec)
	var times: Array = RECORDS.COURSES[course]["medals"]
	for i in _rows.size():
		var row := _rows[i]
		var here := i == rank
		row["box"].bg_color = INK_B if here else Color(INK_B, 0.0)
		row["root"].modulate.a = 0.38 if i < rank else 1.0
		row["left"].text = "%.1f s LEFT" % ((int(times[i]) - msec) / 1000.0) if here else ("MISSED" if i < rank else "")


func show_pace(pace: Dictionary) -> void:
	if not pace["known"]:
		_pace.text = "PACE  --"
		_pace_box.bg_color = INK_B
		_pace.add_theme_color_override("font_color", TEXT)
		return
	var behind := int(pace["msec"]) > 0
	_pace.text = RECORDS.gap(pace["msec"]) + " s"
	_pace_box.bg_color = BEHIND if behind else AHEAD
	_pace.add_theme_color_override("font_color", INK)


func show_remaining(left: int, total: int, what: String, cue: String) -> void:
	_left.text = "%d  %s LEFT" % [left, what.trim_suffix("S") if left == 1 else what]
	_cue.text = cue
	_pips.update(total - left, total, AHEAD)


## One more red start light. All of them turn green together on go().
func count(lit: int) -> void:
	_lights.show()
	_lights.update(lit, 3, BEHIND)
	_notice.text = "READY"
	_notice_left = 0.0
	_call.show()
	_call.reset_size()


func go() -> void:
	_lights.update(3, 3, AHEAD)
	notice("GO", 0.6)


func notice(value: String, seconds: float) -> void:
	_notice.text = value
	_notice_left = seconds
	_call.show()
	_call.reset_size()


func start_over() -> void:
	results.hide()
	for group in _groups:
		group.show()


# --- Results --------------------------------------------------------------------------

## stats is a list of [name, value]; previous is the best before this run, or 0.
func finish(completed: bool, msec: int, previous: int, fastest: bool, stats: Array, bonus: String) -> void:
	for group in _groups:
		group.hide()
	for child in _card.get_children():
		_card.remove_child(child)
		child.queue_free()
	var rank := RECORDS.medal(course, msec) if completed else 3
	_label(_card, String(RECORDS.COURSES[course]["title"]) + "   /   " + ("COURSE COMPLETE" if completed else "TIME EXPIRED"), 18, SOFT, 700)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 28)
	_card.add_child(top)
	top.add_child(Medal.new(rank, 124.0))
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 0)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(words)
	_label(words, RECORDS.MEDALS[rank] + " MEDAL" if rank < 3 else "NO MEDAL", 28, TINTS[rank] if rank < 3 else SOFT, 850)
	_label(words, RECORDS.clock(msec) if completed else "--.---", 76, TEXT, 850)
	if completed and previous > 0:
		_label(words, "%s s   vs PB  %s" % [RECORDS.gap(msec - previous), RECORDS.clock(previous)], 20, AHEAD if msec < previous else BEHIND, 750)
	if fastest:
		_banner("NEW PERSONAL BEST" if previous > 0 else "FIRST PERSONAL BEST", YELLOW)
	if not bonus.is_empty():
		_banner(bonus, AHEAD)
	var cells := HBoxContainer.new()
	cells.add_theme_constant_override("separation", 8)
	_card.add_child(cells)
	for stat: Array in stats:
		var cell := _slab(cells, INK_B, 12)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pair := _column(cell, 0)
		_label(pair, stat[0], 14, SOFT, 700)
		_label(pair, stat[1], 26, TEXT, 800)
	var ladder := HBoxContainer.new()
	ladder.add_theme_constant_override("separation", 22)
	ladder.alignment = BoxContainer.ALIGNMENT_CENTER
	_card.add_child(ladder)
	for i in 3:
		var step := HBoxContainer.new()
		step.modulate.a = 1.0 if i >= rank else 0.45
		ladder.add_child(step)
		step.add_child(Medal.new(i, 24.0))
		_label(step, "%s  %.2f" % [RECORDS.MEDALS[i], int(RECORDS.COURSES[course]["medals"][i]) / 1000.0], 17, TEXT, 700)
	results.show()
	retry_button.grab_focus()


func _banner(value: String, tint: Color) -> void:
	var strip := _slab(_card, tint, 8)
	var word := _label(strip, value, 20, INK, 850)
	word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _build_results() -> void:
	results = CenterContainer.new()
	add_child(results)
	results.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var outer := _column(_slab(results, INK, 28, 1.0), 16)
	outer.custom_minimum_size.x = 560
	_card = VBoxContainer.new()
	_card.add_theme_constant_override("separation", 12)
	outer.add_child(_card)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	outer.add_child(buttons)
	var pad := _has_pad()
	retry_button = _button(buttons, "[%s]  RETRY" % _restart_key(), AHEAD, retry)
	_button(buttons, "[%s]  NEXT COURSE" % ("Y" if pad else "N"), YELLOW, next)
	_button(buttons, "[%s]  LOCAL GAMES" % ("B" if pad else "ESC"), SOFT, leave)
	results.hide()


# --- Building -------------------------------------------------------------------------

func _build_clock() -> void:
	var slab := _slab(_group(Control.PRESET_CENTER_TOP, Vector2(0, 20)), INK, 14, 0.94)
	slab.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	slab.add_child(row)
	var left := _column(row, -6)
	_time = _label(left, "00.000", 62, TEXT, 850)
	# Wide enough for a minute, so the digits never push the pace box around.
	_time.custom_minimum_size.x = 248
	_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_penalty = _label(left, "NO PENALTY", 15, SOFT, 700)
	_penalty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var right := _column(row, 6)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	var chip := _slab(right, INK_B, 8)
	_pace_box = chip.get_theme_stylebox("panel")
	_pace = _label(chip, "PACE  --", 30, TEXT, 850)
	_pace.custom_minimum_size.x = 144
	_pace.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_best = _label(right, "PB  --.---", 18, SOFT, 700)
	_best.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _build_left() -> void:
	var stack := _column(_slab(_group(Control.PRESET_TOP_LEFT, Vector2(28, 20)), INK, 14, 0.94), 3)
	_label(stack, RECORDS.COURSES[course]["title"], 17, YELLOW, 800)
	_left = _label(stack, "", 32, TEXT, 850)
	_left.custom_minimum_size.x = 226
	_pips = Pips.new()
	_pips.radius = 7.0
	stack.add_child(_pips)
	_cue = _label(stack, "", 18, SOFT, 750)


func _build_medals() -> void:
	var slab := _slab(_group(Control.PRESET_TOP_RIGHT, Vector2(-28, 20)), INK, 8, 0.94)
	slab.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var stack := _column(slab, 2)
	for i in 3:
		var line := _slab(stack, INK_B, 5)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		line.add_child(row)
		row.add_child(Medal.new(i, 24.0))
		var name_label := _label(row, RECORDS.MEDALS[i], 17, TINTS[i], 800)
		name_label.custom_minimum_size.x = 80
		var time := _label(row, "%.2f" % (int(RECORDS.COURSES[course]["medals"][i]) / 1000.0), 20, TEXT, 800)
		time.custom_minimum_size.x = 56
		time.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var left := _label(row, "", 14, SOFT, 700)
		left.custom_minimum_size.x = 84
		left.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_rows.append({"root": row, "box": line.get_theme_stylebox("panel"), "left": left})


func _build_keys() -> void:
	var slab := _slab(_group(Control.PRESET_BOTTOM_LEFT, Vector2(28, -20)), INK, 10, 0.94)
	slab.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	slab.add_child(row)
	_label(row, "[%s] QUICK RESTART" % _restart_key(), 18, YELLOW, 800)
	_label(row, "[%s] LOCAL GAMES" % ("MENU" if _has_pad() else "ESC"), 18, SOFT, 700)


func _has_pad() -> bool:
	return not Input.get_connected_joypads().is_empty()


func _restart_key() -> String:
	var names := Settings.pad_binding_label("reload", Settings.values) if _has_pad() else Settings.binding_label("reload", Settings.values)
	# An action can have several keys. The first is enough here.
	return names.get_slice(" / ", 0).to_upper()


func _group(preset: Control.LayoutPreset, offset: Vector2) -> Control:
	var group := PREFS.anchored_group(self, preset, offset)
	_groups.append(group)
	return group


func _slab(parent: Control, color: Color, pad: int, alpha := 1.0) -> PanelContainer:
	var slab := PanelContainer.new()
	slab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(color, alpha)
	box.set_corner_radius_all(8)
	box.set_content_margin_all(pad)
	box.content_margin_top = pad * 0.6
	box.content_margin_bottom = pad * 0.6
	slab.add_theme_stylebox_override("panel", box)
	parent.add_child(slab)
	if alpha < 1.0:
		_panels.append(box)
	return slab


func _column(parent: Control, gap: int) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", gap)
	parent.add_child(column)
	return column


func _label(parent: Control, value: String, size: int, color: Color, weight: int) -> Label:
	if not _fonts.has(weight):
		var font := SystemFont.new()
		font.font_names = PackedStringArray(["Segoe UI", "Noto Sans"])
		font.font_weight = weight
		_fonts[weight] = font
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _fonts[weight])
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _button(parent: Control, value: String, tint: Color, pressed: Signal) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = 48
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_override("font", _fonts[850])
	button.add_theme_font_size_override("font_size", 17)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, INK)
	for state in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.set_corner_radius_all(8)
		box.set_content_margin_all(12)
		box.bg_color = {"hover": tint.lightened(0.25), "pressed": tint.darkened(0.15)}.get(state, tint)
		if state == "focus":
			# A bar under the chosen button, clear without framing it.
			box.draw_center = false
			box.border_color = TEXT
			box.border_width_bottom = 5
		button.add_theme_stylebox_override(state, box)
	button.pressed.connect(func() -> void: pressed.emit())
	parent.add_child(button)
	return button


func _apply_settings() -> void:
	for group in _groups:
		group.scale = Vector2.ONE * PREFS.hud_scale()
	for box in _panels:
		box.bg_color.a = 1.0 if Settings.get_value("high_contrast") else 0.94
