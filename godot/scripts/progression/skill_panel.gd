extends CanvasLayer
## Skills drawer: three playstyle columns, XP, unlock clicks, and a Cash respec.
## [K] opens and closes it, except while the squad radio is using K as a callout.

const Trees := preload("res://scripts/progression/skill_trees.gd")

const SLATE := Color("1B212C")
const CREAM := Color("FFF3E6")
const TEAL := Color("3FD6C2")
const AMBER := Color("FFBA73")
const MUTED := Color("AEBBC9")
const INK := Color("12151C")
const GOOD := Color("6FE07F")
const TOAST_LIFE := 2.6
const KEY := KEY_K

var open := false
var trees: Trees
var world: Node
var player: Node

var _dim: ColorRect
var _drawer: PanelContainer
var _xp_fill: ColorRect
var _xp_label: Label
var _points_label: Label
var _cash_label: Label
var _respec: Button
var _columns: HBoxContainer
var _toast: PanelContainer
var _toast_title: Label
var _toast_detail: Label
var _toast_left := 0.0
var _hint: Label
var _chime: AudioStreamPlayer
var _prior_mouse: Input.MouseMode = Input.MOUSE_MODE_VISIBLE
var _perk_buttons: Dictionary = {}


func setup(host: Node, skills: Trees, who: Node) -> void:
	world = host
	trees = skills
	player = who


func _ready() -> void:
	name = "SkillPanel"
	layer = 26
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_build_chime()
	if trees:
		trees.changed.connect(_refresh)
		trees.leveled_up.connect(_on_level)
	_refresh()


func _process(delta: float) -> void:
	if _toast_left > 0.0:
		_toast_left = maxf(0.0, _toast_left - delta)
		_toast.modulate.a = 1.0 if _toast_left > 0.35 else _toast_left / 0.35
		_toast.visible = _toast_left > 0.0
	_hint.visible = not open and _in_play() and not Boot.map_open


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY \
			and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
		if _radio_holds_k() and not open:
			return
		if _can_hotkey() or open:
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
		show_skills()


func show_skills() -> void:
	open = true
	_dim.visible = true
	_drawer.visible = true
	_prior_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_lock_player(true)
	_refresh()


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


func ui_open() -> bool:
	return open


func _can_hotkey() -> bool:
	if trees == null or not _in_play() or Boot.map_open:
		return false
	if player != null and (player.get("dying") == true or player.get("chat_controls_locked") == true or player.get("overlay_locked") == true):
		return false
	return true


func _in_play() -> bool:
	return player != null


func _radio_holds_k() -> bool:
	if world == null:
		return false
	var radio: Variant = world.get("radio")
	return radio != null and radio.get("powered") == true and int(radio.get("channel")) == 3


func _lock_player(locked: bool) -> void:
	if player != null and player.get("overlay_locked") != null:
		player.overlay_locked = locked


func _on_level(level: int, points: int) -> void:
	_toast_title.text = "LEVEL %d" % level
	_toast_detail.text = "+1 Skill Point    ·    %d ready" % points
	_toast.visible = true
	_toast.modulate.a = 1.0
	_toast_left = TOAST_LIFE
	_play_chime()
	_refresh()


func _refresh() -> void:
	if trees == null:
		return
	var need := trees.xp_to_next()
	_xp_label.text = "LEVEL %d    %d / %d XP" % [trees.level, trees.xp, need]
	_points_label.text = "SKILL POINTS  %d" % trees.points
	var cash := _cash()
	_cash_label.text = "CASH  $%d" % cash
	_respec.disabled = trees.unlocked.is_empty() or cash < Trees.RESPEC_CASH
	_respec.text = "RESPEC   $%d" % Trees.RESPEC_CASH
	if _xp_fill:
		var width := 420.0 * clampf(float(trees.xp) / float(maxi(need, 1)), 0.0, 1.0)
		_xp_fill.offset_right = width
	_paint_perks()


func _paint_perks() -> void:
	for id: String in _perk_buttons:
		var button: Button = _perk_buttons[id]
		var owned := trees.has_perk(id)
		var ready := trees.can_unlock(id)
		button.disabled = owned or not ready
		if owned:
			button.text = "%s   UNLOCKED" % String(trees.perk_of(id)["title"]).to_upper()
			button.modulate = GOOD
		elif ready:
			button.text = "UNLOCK  %s" % String(trees.perk_of(id)["title"]).to_upper()
			button.modulate = CREAM
		else:
			button.text = String(trees.perk_of(id)["title"]).to_upper()
			button.modulate = MUTED


func _cash() -> int:
	if world == null:
		return 0
	var trading: Variant = world.get("trading")
	return int(trading.cash) if trading != null else 0


func _try_unlock(id: String) -> void:
	if trees and trees.unlock(id):
		if player and trees.has_method("apply_to_player"):
			trees.apply_to_player(player)
		_refresh()


func _try_respec() -> void:
	if trees == null or world == null:
		return
	var trading: Variant = world.get("trading")
	if trees.respec(trading):
		if player:
			trees.apply_to_player(player)
		_refresh()


func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0.04, 0.05, 0.07, 0.58)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.visible = false
	_dim.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			close()
	)
	add_child(_dim)

	_drawer = PanelContainer.new()
	_drawer.set_anchors_preset(Control.PRESET_CENTER)
	_drawer.offset_left = -620
	_drawer.offset_right = 620
	_drawer.offset_top = -340
	_drawer.offset_bottom = 340
	_drawer.visible = false
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("161B24")
	panel.border_color = Color("3A4658")
	panel.set_border_width_all(2)
	panel.content_margin_left = 28
	panel.content_margin_right = 28
	panel.content_margin_top = 22
	panel.content_margin_bottom = 22
	_drawer.add_theme_stylebox_override("panel", panel)
	add_child(_drawer)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	_drawer.add_child(body)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	body.add_child(head)
	var title := _label("SKILLS", 26, CREAM, 800)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_points_label = _label("SKILL POINTS  0", 16, AMBER, 700)
	head.add_child(_points_label)
	_cash_label = _label("CASH  $0", 16, TEAL, 700)
	head.add_child(_cash_label)
	var close_btn := Button.new()
	close_btn.text = "CLOSE  [K]"
	close_btn.pressed.connect(close)
	head.add_child(close_btn)

	_xp_label = _label("LEVEL 1    0 / 60 XP", 14, MUTED, 650)
	body.add_child(_xp_label)
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(420, 10)
	body.add_child(bar)
	var back := ColorRect.new()
	back.color = Color("2A3342")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.add_child(back)
	_xp_fill = ColorRect.new()
	_xp_fill.color = TEAL
	_xp_fill.offset_right = 0
	_xp_fill.offset_bottom = 10
	bar.add_child(_xp_fill)

	_columns = HBoxContainer.new()
	_columns.add_theme_constant_override("separation", 16)
	_columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_columns)
	for tree: Dictionary in Trees.TREES:
		_columns.add_child(_make_column(tree))

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	body.add_child(foot)
	_respec = Button.new()
	_respec.text = "RESPEC   $%d" % Trees.RESPEC_CASH
	_respec.pressed.connect(_try_respec)
	foot.add_child(_respec)
	var note := _label("Refunds every spent point. Perks unlock in order down each column.", 13, MUTED, 600)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(note)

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
	toast_style.set_corner_radius_all(8)
	toast_style.content_margin_left = 16
	toast_style.content_margin_right = 16
	toast_style.content_margin_top = 10
	toast_style.content_margin_bottom = 10
	_toast.add_theme_stylebox_override("panel", toast_style)
	add_child(_toast)
	var toast_col := VBoxContainer.new()
	toast_col.add_theme_constant_override("separation", 2)
	_toast.add_child(toast_col)
	_toast_title = _label("LEVEL UP", 12, AMBER, 700)
	_toast_detail = _label("", 18, CREAM, 750)
	toast_col.add_child(_toast_title)
	toast_col.add_child(_toast_detail)

	_hint = _label("K  SKILLS", 13, MUTED, 650)
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_hint.offset_left = -140
	_hint.offset_right = -28
	_hint.offset_top = -72
	_hint.offset_bottom = -48
	_hint.visible = false
	add_child(_hint)


func _make_column(tree: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = SLATE
	style.border_color = Color("3A4658")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	card.add_theme_stylebox_override("panel", style)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	card.add_child(col)
	col.add_child(_label(String(tree["title"]), 18, TEAL, 800))
	col.add_child(_label(String(tree["blurb"]), 12, MUTED, 600))
	for perk: Dictionary in tree["perks"]:
		var id := String(perk["id"])
		var button := Button.new()
		button.text = String(perk["title"]).to_upper()
		button.tooltip_text = String(perk["tip"])
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(_try_unlock.bind(id))
		col.add_child(button)
		var tip := _label(String(perk["tip"]), 12, MUTED, 550)
		tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(tip)
		_perk_buttons[id] = button
	return card


func _label(text: String, size: int, color: Color, weight: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("font_weight", weight)
	return label


func _build_chime() -> void:
	_chime = AudioStreamPlayer.new()
	_chime.bus = &"Effects" if AudioServer.get_bus_index("Effects") >= 0 else &"Master"
	_chime.stream = _make_chime()
	add_child(_chime)


func _play_chime() -> void:
	if _chime:
		_chime.play()


func _make_chime() -> AudioStreamWAV:
	var rate := 22050
	var samples := int(rate * 0.28)
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in samples:
		var t := float(i) / float(rate)
		var env := exp(-t * 9.0)
		var wave := sin(TAU * 660.0 * t) * 0.45 + sin(TAU * 990.0 * t) * 0.22
		var sample := int(clampf(wave * env, -1.0, 1.0) * 32767.0)
		data[i * 2] = sample & 0xFF
		data[i * 2 + 1] = (sample >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	return stream
