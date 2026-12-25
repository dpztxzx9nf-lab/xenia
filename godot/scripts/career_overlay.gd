extends CanvasLayer

## Career drawer, Tab hint, and the short unlock toast.

const SLATE := Color("1B212C")
const CREAM := Color("FFF3E6")
const TEAL := Color("3FD6C2")
const AMBER := Color("FFBA73")
const MUTED := Color("AEBBC9")
const INK := Color("12151C")
const TOAST_LIFE := 3.0

var open := false

var _dim: ColorRect
var _drawer: PanelContainer
var _body: VBoxContainer
var _toast: PanelContainer
var _toast_title: Label
var _toast_detail: Label
var _toast_left := 0.0
var _hint: Label
var _chime: AudioStreamPlayer
var _weapon := "m4"
var _held_tab := false
var _prior_mouse: Input.MouseMode = Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	name = "CareerOverlay"
	layer = 24
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_build_chime()
	Career.changed.connect(func() -> void: _refresh.call_deferred())
	Career.unlocked.connect(_on_unlocked)
	visible = true
	_refresh()


func _process(delta: float) -> void:
	if _toast_left > 0.0:
		_toast_left = maxf(0.0, _toast_left - delta)
		_toast.modulate.a = 1.0 if _toast_left > 0.35 else _toast_left / 0.35
		_toast.visible = _toast_left > 0.0
	_hint.visible = _held_tab and not open and _in_play()
	if open:
		_refresh_live()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and not event.echo and (event.physical_keycode == KEY_TAB or event.keycode == KEY_TAB):
		_held_tab = event.pressed
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_C and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
		if _can_hotkey():
			toggle()
			get_viewport().set_input_as_handled()
		return
	if open and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back")):
		close()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	if open:
		close()
	else:
		show_career()


func show_career() -> void:
	open = true
	_dim.visible = true
	_drawer.visible = true
	_prior_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_lock_player(true)
	_refresh()
	var close_btn := _drawer.find_child("CloseCareer", true, false)
	if close_btn is Button:
		(close_btn as Button).grab_focus()


func close() -> void:
	if not open:
		return
	open = false
	_dim.visible = false
	_drawer.visible = false
	_lock_player(false)
	if _in_play():
		Input.mouse_mode = Boot.gameplay_mouse_mode()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _can_hotkey() -> bool:
	if Career == null:
		return false
	var scene := get_tree().current_scene
	if scene == null:
		return false
	if scene.scene_file_path == "res://scenes/lobby.tscn":
		return true
	return _in_play() and not Boot.map_open


func _in_play() -> bool:
	var scene := get_tree().current_scene
	return scene != null and scene.get("player") != null


func _lock_player(locked: bool) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var body: Variant = scene.get("player")
	if body != null and body.get("overlay_locked") != null:
		body.overlay_locked = locked


func _on_unlocked(kind: String, _id: String, label: String) -> void:
	_toast_title.text = "TITLE UNLOCKED" if kind == "title" else "MASTERY UNLOCKED"
	_toast_detail.text = label
	_toast.visible = true
	_toast.modulate.a = 1.0
	_toast_left = TOAST_LIFE
	_play_chime()
	if open:
		_refresh()


func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0.04, 0.05, 0.07, 0.55)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.visible = false
	_dim.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			close()
	)
	add_child(_dim)

	_drawer = PanelContainer.new()
	_drawer.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_drawer.offset_left = -520
	_drawer.offset_right = 0
	_drawer.offset_top = 0
	_drawer.offset_bottom = 0
	_drawer.visible = false
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("161B24")
	panel.border_color = Color("3A4658")
	panel.border_width_left = 2
	panel.content_margin_left = 28
	panel.content_margin_right = 28
	panel.content_margin_top = 24
	panel.content_margin_bottom = 24
	_drawer.add_theme_stylebox_override("panel", panel)
	add_child(_drawer)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_drawer.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 12)
	scroll.add_child(_body)

	_toast = PanelContainer.new()
	_toast.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_toast.offset_left = -360
	_toast.offset_right = -24
	_toast.offset_top = 24
	_toast.offset_bottom = 96
	_toast.visible = false
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var toast_style := StyleBoxFlat.new()
	toast_style.bg_color = Color("1C2430")
	toast_style.border_color = AMBER
	toast_style.set_border_width_all(1)
	toast_style.corner_radius_top_left = 8
	toast_style.corner_radius_top_right = 8
	toast_style.corner_radius_bottom_left = 8
	toast_style.corner_radius_bottom_right = 8
	toast_style.content_margin_left = 16
	toast_style.content_margin_right = 16
	toast_style.content_margin_top = 10
	toast_style.content_margin_bottom = 10
	_toast.add_theme_stylebox_override("panel", toast_style)
	add_child(_toast)
	var toast_col := VBoxContainer.new()
	toast_col.add_theme_constant_override("separation", 2)
	_toast.add_child(toast_col)
	_toast_title = _label("MASTERY UNLOCKED", 12, AMBER, 700)
	_toast_detail = _label("", 18, CREAM, 750)
	toast_col.add_child(_toast_title)
	toast_col.add_child(_toast_detail)

	_hint = _label("C  CAREER", 13, MUTED, 650)
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_hint.offset_left = -140
	_hint.offset_right = -28
	_hint.offset_top = -48
	_hint.offset_bottom = -24
	_hint.visible = false
	add_child(_hint)


func _refresh() -> void:
	if _body == null:
		return
	for child in _body.get_children():
		_body.remove_child(child)
		child.free()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	_body.add_child(head)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(titles)
	titles.add_child(_label("CAREER", 28, CREAM, 800))
	var who := Career.account
	var worn := Career.equipped_title_label()
	titles.add_child(_label(who.to_upper() if worn == "" else "%s  ·  %s" % [who.to_upper(), worn.to_upper()], 14, TEAL, 650))
	var close_btn := _button("CLOSE", close)
	close_btn.name = "CloseCareer"
	head.add_child(close_btn)

	_body.add_child(_label("SERVICE RECORD", 13, MUTED, 700))
	_stat("Zombie kills", str(Career.zombie_kills))
	_stat("Headshot kills", str(Career.headshot_kills))
	_stat("Supply crates looted", str(Career.loot_crates))
	_stat("Wrecks searched", str(Career.wrecks_looted))
	_stat("Night survival", _clock(Career.night_seconds))
	_stat("Public events", str(Career.events_completed))
	_stat("On foot", _meters(Career.foot_m))
	_stat("Driven", _meters(Career.driven_m))
	_stat("Flown", _meters(Career.flown_m))

	_body.add_child(_label("TITLES", 13, MUTED, 700))
	_body.add_child(_label("Earned in play. Equip one to wear it.", 13, MUTED, 500))
	var title_row := HFlowContainer.new()
	title_row.add_theme_constant_override("h_separation", 8)
	title_row.add_theme_constant_override("v_separation", 8)
	_body.add_child(title_row)
	var none := _button("NONE", Career.equip_title.bind(""))
	none.disabled = Career.equipped_title == ""
	title_row.add_child(none)
	for title in Career.TITLES:
		var id := String(title["id"])
		var unlocked: bool = Career.title_unlocked(id)
		var chip := _button(String(title["label"]).to_upper(), Career.equip_title.bind(id))
		chip.disabled = not unlocked or Career.equipped_title == id
		chip.tooltip_text = _title_progress(title)
		title_row.add_child(chip)
		if not unlocked:
			_body.add_child(_bar(_title_progress(title), Career.progress_of(title)))

	_body.add_child(_label("WEAPON MASTERY", 13, MUTED, 700))
	var guns := HFlowContainer.new()
	guns.add_theme_constant_override("h_separation", 6)
	guns.add_theme_constant_override("v_separation", 6)
	_body.add_child(guns)
	for kind: String in Weapons.ORDER:
		if kind == "":
			continue
		if Career.weapon_kills(kind) <= 0 and kind != _weapon:
			continue
		var pick := _button(kind.to_upper(), _pick_weapon.bind(kind))
		pick.disabled = kind == _weapon
		guns.add_child(pick)
	if Career.weapon_kills(_weapon) <= 0 and guns.get_child_count() == 0:
		guns.add_child(_label("No weapon kills yet.", 14, MUTED, 500))

	var kills: int = Career.weapon_kills(_weapon)
	var heads: int = Career.weapon_headshots(_weapon)
	_body.add_child(_label("%s    %d KILLS    %d HEADSHOTS" % [_weapon.to_upper(), kills, heads], 16, CREAM, 700))
	var nxt: Dictionary = Career.next_tier(_weapon)
	var goal := 150 if nxt.is_empty() else int(nxt["kills"])
	var next_label := "MASTERED" if nxt.is_empty() else "NEXT  %s  %d" % [String(nxt["label"]).to_upper(), goal]
	_body.add_child(_bar(next_label, Vector2(float(kills), float(goal))))
	for tier in Career.TIERS:
		var finish := String(tier["id"])
		var ready: bool = Career.finish_unlocked(_weapon, finish)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		_body.add_child(line)
		var mark := _label("%s  ·  %d kills" % [String(tier["label"]), int(tier["kills"])], 14, CREAM if ready else MUTED, 600)
		mark.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(mark)
		var wear := _button("EQUIP", Career.equip_finish.bind(_weapon, finish))
		wear.disabled = not ready
		line.add_child(wear)


func _refresh_live() -> void:
	pass


func _pick_weapon(kind: String) -> void:
	_weapon = kind
	_refresh()


func _stat(name: String, value: String) -> void:
	var row := HBoxContainer.new()
	_body.add_child(row)
	var left := _label(name, 15, MUTED, 500)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	row.add_child(_label(value, 15, CREAM, 700))


func _bar(caption: String, span: Vector2) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.add_child(_label(caption, 12, MUTED, 600))
	var back := ColorRect.new()
	back.color = Color("2A3342")
	back.custom_minimum_size = Vector2(0, 8)
	box.add_child(back)
	var fill := ColorRect.new()
	fill.color = TEAL
	fill.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	var ratio := 0.0 if span.y <= 0.0 else clampf(span.x / span.y, 0.0, 1.0)
	fill.anchor_right = ratio
	fill.offset_right = 0
	back.add_child(fill)
	return box


func _title_progress(title: Dictionary) -> String:
	var bar: Vector2 = Career.progress_of(title)
	if String(title.get("need", "")) == "night":
		return "%s  %s / %s" % [title["label"], _clock(bar.x), _clock(bar.y)]
	if String(title.get("need", "")) == "driven":
		return "%s  %s / %s" % [title["label"], _meters(bar.x), _meters(bar.y)]
	return "%s  %d / %d" % [title["label"], int(bar.x), int(bar.y)]


func _label(text: String, size: int, color: Color, weight: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_override("font", _font(weight))
	return label


func _button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 34)
	button.add_theme_font_override("font", _font(650))
	button.add_theme_font_size_override("font_size", 13)
	button.pressed.connect(callback)
	return button


func _font(weight: int) -> Font:
	var font := SystemFont.new()
	font.font_weight = weight
	return font


func _meters(value: float) -> String:
	if value >= 1000.0:
		return "%.1f km" % (value / 1000.0)
	return "%d m" % int(round(value))


func _clock(seconds: float) -> String:
	var whole := int(seconds)
	return "%d:%02d" % [whole / 60, whole % 60]


func _build_chime() -> void:
	_chime = AudioStreamPlayer.new()
	_chime.bus = "Master"
	add_child(_chime)
	var rate := 22050
	var samples := int(rate * 0.28)
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in samples:
		var t := float(i) / float(rate)
		var env := clampf(1.0 - t / 0.28, 0.0, 1.0)
		env *= env
		var wave := sin(TAU * 880.0 * t) * 0.28 + sin(TAU * 1320.0 * t) * 0.16
		var s := int(clampf(wave * env, -1.0, 1.0) * 32767.0)
		data[i * 2] = s & 255
		data[i * 2 + 1] = (s >> 8) & 255
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	_chime.stream = stream


func _play_chime() -> void:
	if _chime and not WorldSfx.silent:
		_chime.play()
