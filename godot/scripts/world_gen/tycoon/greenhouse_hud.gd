extends CanvasLayer
## The prep bench on the screen, and a small plate with the satchel for whoever stands in a
## greenhouse or has a tonic in them. base_greenhouse.gd says what the rows are and does the work.

const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")

const GREEN := Color("8FD18A")
const GOLD := Color("F7B317")
const INK := Color("FFF4D6")
const MUTED := Color("B4BDC8")

var keeper: Node3D
## The press that closed the bench is not also for what is behind it.
var took := false

var _panel: PanelContainer
var _head: Label
var _satchel: Label
var _rows: VBoxContainer
var _note: Label
var _plate: PanelContainer
var _chip: Label
var _shown: Array[Dictionary] = []
var _was_mouse := Input.MOUSE_MODE_CAPTURED


func _init() -> void:
	name = "GreenhouseHud"
	layer = 8


func _ready() -> void:
	_plate = LootHud._plate(GREEN)
	_plate.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_plate.offset_left = 18.0
	_plate.offset_top = 90.0
	_plate.visible = false
	add_child(_plate)
	_chip = LootHud._label(_plate, 14, INK)
	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.custom_minimum_size = Vector2(600, 0)
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color(0.045, 0.07, 0.10, 0.94)
	skin.set_corner_radius_all(8)
	skin.set_content_margin_all(16)
	skin.border_color = GREEN
	skin.set_border_width_all(1)
	_panel.add_theme_stylebox_override("panel", skin)
	add_child(_panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	_panel.add_child(body)
	_head = LootHud._label(body, 20, GREEN)
	_satchel = LootHud._label(body, 14, INK)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 6)
	body.add_child(_rows)
	_note = LootHud._label(body, 14, MUTED)
	_apply_settings()
	Settings.changed.connect(_apply_settings)


func _process(_delta: float) -> void:
	visible = not Boot.map_open


func is_open() -> bool:
	return _panel.visible


func open(title: String) -> void:
	_head.text = title
	_note.text = "1-%d choose    E or ESC close" % keeper.bench_rows().size()
	_shown = []
	_panel.visible = true
	refresh()
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	keeper.player.overlay_locked = true


func close() -> void:
	if not is_open():
		return
	_panel.visible = false
	keeper.player.overlay_locked = false
	Input.mouse_mode = _was_mouse


## Only what changed is made again, or a click would lose the button under it.
func refresh() -> void:
	if not is_open():
		return
	var satchel: RefCounted = keeper.satchel
	_satchel.text = "Seeds    %s\nCrops    %s" % [satchel.words(satchel.seeds), satchel.words(satchel.crops)]
	var rows: Array[Dictionary] = keeper.bench_rows()
	if rows == _shown:
		return
	_shown = rows
	while _rows.get_child_count() < rows.size():
		var row := Button.new()
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.pressed.connect(choose.bind(_rows.get_child_count()))
		_rows.add_child(row)
	for i in _rows.get_child_count():
		var row := _rows.get_child(i) as Button
		row.visible = i < rows.size()
		if row.visible:
			row.text = "%d   %s" % [i + 1, rows[i]["line"]]
			row.disabled = rows[i]["off"]
	var held := get_viewport().gui_get_focus_owner()
	if held == null or not _rows.is_ancestor_of(held) or (held as Button).disabled:
		for row: Button in _rows.get_children():
			if row.visible and not row.disabled:
				row.grab_focus()
				break


func choose(i: int) -> void:
	if is_open() and i < _shown.size() and not _shown[i]["off"]:
		_note.text = keeper.use_bench(_shown[i]["id"])
		refresh()


func show_chip(words: String) -> void:
	_plate.visible = words != "" and not is_open()
	if _chip.text != words:
		_chip.text = words
		_plate.reset_size()


func said() -> String:
	return _chip.text if _plate.visible else ""


func _input(event: InputEvent) -> void:
	if not is_open() or not event.is_pressed() or event.is_echo():
		return
	# On a controller the interact button is also "up", so there it moves through the list.
	var key := event.is_action_pressed("interact") and event is not InputEventJoypadButton
	if key or event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back"):
		took = key
		close()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var n := int(event.physical_keycode) - KEY_1
		if n >= 0 and n < _shown.size():
			choose(n)
			get_viewport().set_input_as_handled()


func _apply_settings() -> void:
	_plate.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	for label: Label in [_head, _satchel, _note, _chip]:
		HUD_PREFS.contrast_label(label)
