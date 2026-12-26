extends CanvasLayer
## Job Board overlay and the live contract tracker.

const TopBanners := preload("res://scripts/hud/top_banners.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Jobs := preload("res://scripts/social_hub/job_board_system.gd")

const INK := Color("FFF4D6")
const GOLD := Color("F7B317")
const CASH := Color("3DDC97")
const SCRAP := Color("D4A054")
const AMBER := Color("FFB03A")
const MUTED := Color("B4BDC8")
const PLATE := Color(0.045, 0.07, 0.10, 0.94)

var keeper: Node
var player: Node
var jobs: Jobs
var board_id := ""
var post_category := 0
var post_cash := 40

var _panel: PanelContainer
var _head: Label
var _note: Label
var _rows: VBoxContainer
var _track: Label
var _open := false
var _was_mouse := Input.MOUSE_MODE_CAPTURED
var _sig := ""


func setup(host: Node, system: Jobs, who: Node = null) -> void:
	name = "JobBoardUi"
	layer = 8
	keeper = host
	jobs = system
	player = who


func _ready() -> void:
	_track = Label.new()
	_track.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_track.position = Vector2(-280, 64)
	_track.size = Vector2(560, 28)
	_track.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_track.add_theme_font_size_override("font_size", 18)
	_track.add_theme_color_override("font_color", GOLD)
	add_child(_track)
	TopBanners.join(_track, TopBanners.Row.JOB)
	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.position = Vector2(-280, -210)
	_panel.custom_minimum_size = Vector2(560, 420)
	var skin := StyleBoxFlat.new()
	skin.bg_color = PLATE
	skin.border_color = AMBER
	skin.set_border_width_all(2)
	skin.set_content_margin_all(16)
	_panel.add_theme_stylebox_override("panel", skin)
	add_child(_panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	_panel.add_child(body)
	_head = _label(22, GOLD)
	body.add_child(_head)
	_note = _label(15, MUTED)
	body.add_child(_note)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(520, 280)
	body.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)
	_apply_settings()
	Settings.changed.connect(_apply_settings)


func _process(_delta: float) -> void:
	visible = not Boot.map_open
	if jobs:
		_track.text = jobs.hud_line()
		_track.visible = _track.text != ""
	if _open:
		_refresh_if_changed()


func ui_open() -> bool:
	return _open


func open_board(id: String, title: String) -> void:
	board_id = id
	_open = true
	_panel.visible = true
	_head.text = title.to_upper()
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_lock(true)
	_sig = ""
	_refresh()


func close() -> void:
	_open = false
	_panel.visible = false
	_sig = ""
	_lock(false)
	Input.mouse_mode = _was_mouse


func row_count() -> int:
	return _rows.get_child_count() if _rows else 0


func first_button() -> Button:
	if _rows == null:
		return null
	for child in _rows.get_children():
		if child is Button:
			return child as Button
	return null


func cycle_category() -> void:
	post_category = (post_category + 1) % Jobs.CATEGORIES.size()
	_refresh()


func bump_cash(step: int) -> void:
	post_cash = clampi(post_cash + step, Jobs.MIN_CASH, Jobs.MAX_CASH)
	_refresh()


func post_now() -> int:
	if jobs == null:
		return -1
	var id := jobs.post_contract(board_id, Jobs.CATEGORIES[post_category], post_cash)
	_refresh()
	return id


func _refresh_if_changed() -> void:
	if jobs == null or not _open:
		return
	_note.text = "Cash $ %d    Scrap %d    [E] close" % [jobs.cash_now(), jobs.scrap_now()]
	if _board_sig() != _sig:
		_refresh()


func _board_sig() -> String:
	if jobs == null:
		return ""
	var bits: PackedStringArray = [
		board_id, str(post_category), str(post_cash), str(jobs.active_id),
	]
	for row in jobs.contracts_on(board_id):
		bits.append("%s:%d:%s" % [String(row.get("key", row["id"])), int(row["state"]), String(row["claimed_by"])])
	return "|".join(bits)


func _refresh() -> void:
	if jobs == null or not _open:
		return
	_note.text = "Cash $ %d    Scrap %d    [E] close" % [jobs.cash_now(), jobs.scrap_now()]
	_sig = _board_sig()
	for child in _rows.get_children():
		child.queue_free()
	_rows.add_child(_button("POST  %s    $%d" % [Jobs.CATEGORIES[post_category].replace("_", " "), post_cash], _on_post))
	_rows.add_child(_button("CATEGORY", cycle_category))
	_rows.add_child(_button("REWARD  +$10", func() -> void: bump_cash(10)))
	_rows.add_child(_button("REWARD  -$10", func() -> void: bump_cash(-10)))
	var listed := jobs.contracts_on(board_id)
	if listed.is_empty():
		_rows.add_child(_label_row("No contracts pinned.", MUTED))
	for row in listed:
		var line := "%s    $%d  +%d Scrap    %s" % [
			String(row["title"]), int(row["cash"]), int(row["scrap"]), _state_name(int(row["state"]))]
		_rows.add_child(_label_row(line, INK))
		var id := int(row["id"])
		if int(row["state"]) == Jobs.State.OPEN:
			_rows.add_child(_button("ACCEPT", func() -> void: _on_accept(id)))
			if String(row["poster"]) == jobs._owner() and not bool(row["system"]):
				_rows.add_child(_button("CANCEL  refund $%d" % int(row["cash"]), func() -> void: _on_cancel(id)))
		elif int(row["state"]) == Jobs.State.CLAIMED and int(jobs.active_id) == id:
			_rows.add_child(_button("COMPLETE AT DROP", func() -> void: _on_complete(id)))
	var live := jobs.active()
	if not live.is_empty():
		_rows.add_child(_label_row(jobs.hud_line(), GOLD))


func _on_post() -> void:
	post_now()


func _on_accept(id: int) -> void:
	if jobs:
		jobs.accept_contract(id)
	_refresh()


func _on_cancel(id: int) -> void:
	if jobs:
		jobs.cancel_contract(id)
	_refresh()


func _on_complete(id: int) -> void:
	if jobs:
		var spot := Vector3.INF
		if player is Node3D:
			spot = (player as Node3D).global_position
		jobs.complete_contract(id, spot)
	_refresh()


func _state_name(state: int) -> String:
	match state:
		Jobs.State.OPEN:
			return "OPEN"
		Jobs.State.CLAIMED:
			return "CLAIMED"
		Jobs.State.DONE:
			return "DONE"
		_:
			return "CLOSED"


func _button(text: String, call: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(500, 32)
	button.pressed.connect(call)
	return button


func _label_row(text: String, tint: Color) -> Label:
	var line := _label(16, tint)
	line.text = text
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return line


func _label(size: int, tint: Color) -> Label:
	var line := Label.new()
	line.add_theme_font_size_override("font_size", size)
	line.add_theme_color_override("font_color", tint)
	return line


func _lock(on: bool) -> void:
	if player != null and player.get("overlay_locked") != null:
		player.overlay_locked = on


func _apply_settings() -> void:
	_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()
