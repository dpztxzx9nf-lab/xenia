extends CanvasLayer
## The skill tree's screen: the three paths of two lanes, XP, unlock clicks, and a Hardware respec.
## [O] opens and closes it.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const Trees := preload("res://scripts/progression/skill_trees.gd")
const Talents := preload("res://scripts/player_bases/base_talents.gd")

const CREAM := UiKit.INK
const AMBER := UiKit.AMBER
const MUTED := UiKit.MUTED
const GOOD := UiKit.GOOD
const LOCKED := Color(1, 1, 1, 0.52)
const LINK := UiKit.LINE
const SIZE := Vector2(1480.0, 850.0)
const TOAST_LIFE := 2.6
const KEY := KEY_O
const PAD := JOY_BUTTON_MISC1

var open := false
var trees: Trees
var world: Node
var player: Node

var _dim: ColorRect
var _drawer: PanelContainer
var _xp_bar: ProgressBar
var _xp_label: Label
var _points_label: Label
var _coffee_label: Label
var _respec: Button
var _kept: Label
var _counts: Dictionary[String, Label] = {}  # How far each path has come.
var _brings: Dictionary[String, Button] = {}  # The path that is brought to a base.
var _bases: Dictionary[String, Label] = {}
var _toast: PanelContainer
var _toast_title: Label
var _toast_detail: Label
var _toast_left := 0.0
var _chime: AudioStreamPlayer
var _perk_buttons: Dictionary[String, Button] = {}
var _perk_titles: Dictionary[String, Label] = {}
var _perk_tips: Dictionary[String, Label] = {}
var _links: Dictionary[String, ColorRect] = {}  # The line down to each perk but the first ones.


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
	if open and (Boot.map_open or player != null and (player.get("dying") == true or player.get("in_match") == true)):
		close()


func _unhandled_input(event: InputEvent) -> void:
	var asked: bool = event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY \
			and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed
	if asked or event is InputEventJoypadButton and event.pressed and event.button_index == PAD:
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
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_lock_player(true)
	_refresh()
	_focus_first()


func close() -> void:
	if not open:
		return
	open = false
	_dim.visible = false
	_drawer.visible = false
	_lock_player(false)
	if _in_play() and not Boot.map_open:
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
	var hud: Variant = world.get("hud") if world != null else null
	if hud != null and hud.has_method("paused") and hud.paused():
		return false
	return true


func _in_play() -> bool:
	return player != null


## A controller needs a place to start from.
func _focus_first() -> void:
	for id in _perk_buttons:
		if trees != null and trees.can_unlock(id):
			_perk_buttons[id].grab_focus()
			return
	_perk_buttons.values()[0].grab_focus()


func _lock_player(locked: bool) -> void:
	if player != null and player.get("overlay_locked") != null:
		player.overlay_locked = locked


func _on_level(level: int, points: int) -> void:
	_toast_title.text = "Level %d" % level
	_toast_detail.text = "%d skill point%s to spend  ·  O" % [points, "" if points == 1 else "s"]
	if level - 1 <= Carry.MOST_LEVELS:
		_toast_detail.text += "\nYou can carry %s lb now" % Carry.said(Carry.limit())
	_toast.visible = true
	_toast.modulate.a = 1.0
	_toast_left = TOAST_LIFE
	_play_chime()
	_refresh()


func _refresh() -> void:
	if trees == null or not open:
		return
	var need := trees.xp_to_next()
	_xp_label.text = "Level %d   ·   %d / %d XP   ·   You can carry %s lb%s" % [trees.level, trees.xp, need, Carry.said(Carry.limit()), ", 2 more with each level" if trees.level <= Carry.MOST_LEVELS else ""]
	_points_label.text = "%d point%s to spend" % [trees.points, "" if trees.points == 1 else "s"]
	_points_label.add_theme_color_override("font_color", AMBER if trees.points > 0 else MUTED)
	var coffee := _coffee()
	_coffee_label.text = "%d coffee" % coffee
	_respec.disabled = trees.unlocked.is_empty() or coffee < Trees.RESPEC_COFFEE
	_respec.text = "Respec  ·  %d coffee" % Trees.RESPEC_COFFEE
	_xp_bar.max_value = need
	_xp_bar.value = trees.xp
	for path in _counts:
		_counts[path].text = "%d / 10" % trees.learned(path)
		_show_base(path)
	var old := trees.kept()
	_kept.visible = not old.is_empty()
	_kept.text = "Kept from the old tree: %s. They work as before, until you respec." % ", ".join(old)
	_paint_perks()


## What a path does at the base this player lives at, and whether it is the one they bring.
func _show_base(path: String) -> void:
	var rank := trees.rank(path)
	var known := trees.learned(path)
	var title: String = Talents.TITLES[path]
	_bases[path].text = "%s %d at your base. %s." % [title, rank, Talents.words(path, rank)] if rank > 0 else "Learn %d more to bring a %s to your base." % [Trees.RANKS[0] - known, title]
	if rank > 0 and rank < 3:
		_bases[path].text += " Next at %d." % Trees.RANKS[rank]
	var brings := trees.path() == path
	_brings[path].visible = rank > 0
	_brings[path].text = "You bring this  ✓" if brings else "Bring this"
	_brings[path].add_theme_color_override("font_color", GOOD if brings else CREAM)
	_bases[path].add_theme_color_override("font_color", CREAM if brings else MUTED)


func _paint_perks() -> void:
	for id in _perk_buttons:
		var button := _perk_buttons[id]
		var owned := trees.has_perk(id)
		var ready := trees.can_unlock(id)
		# Not disabled, so that a controller can still walk over it. A press on it does nothing.
		var fill := Color(GOOD, 0.2) if owned else (Color(AMBER, 0.2) if ready else Glass.CELL_EMPTY)
		var plain := Glass.pane(fill, 14, Vector2.ZERO)
		var lit := Glass.pane(Color(fill, fill.a + (0.14 if ready else 0.04)), 14, Vector2.ZERO)
		button.add_theme_stylebox_override("normal", plain)
		button.add_theme_stylebox_override("hover", lit)
		button.add_theme_stylebox_override("pressed", lit)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if ready else Control.CURSOR_ARROW
		_perk_titles[id].text = String(trees.perk_of(id)["title"]) + ("  ✓" if owned else "")
		_perk_titles[id].add_theme_color_override("font_color", GOOD if owned else (AMBER if ready else LOCKED))
		_perk_tips[id].add_theme_color_override("font_color", CREAM if owned or ready else LOCKED)
		if _links.has(id):
			_links[id].color = GOOD if owned else (AMBER if ready else LINK)


func _coffee() -> int:
	if world == null:
		return 0
	var trading: Variant = world.get("trading")
	return trading.goods_in_reach("coffee") if trading != null else 0


func _try_unlock(id: String) -> void:
	if trees and trees.unlock(id):
		if player:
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
	_dim.color = Color(UiKit.NIGHT, 0.66)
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
	_drawer.offset_left = -SIZE.x * 0.5
	_drawer.offset_right = SIZE.x * 0.5
	_drawer.offset_top = -SIZE.y * 0.5
	_drawer.offset_bottom = SIZE.y * 0.5
	_drawer.visible = false
	_drawer.add_theme_stylebox_override("panel", Glass.pane(Color(Glass.SHEET, 0.94), 30, Vector2(26, 22)))
	add_child(_drawer)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	_drawer.add_child(body)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 28)
	body.add_child(head)
	var title := _label("Skill tree", 28, CREAM)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_points_label = _label("", 20, AMBER)
	head.add_child(_points_label)
	_coffee_label = _label("", 16, MUTED)
	head.add_child(_coffee_label)
	var close_btn := Button.new()
	close_btn.text = "Close  ·  O"
	_dress(close_btn)
	close_btn.pressed.connect(close)
	head.add_child(close_btn)

	var progress := HBoxContainer.new()
	progress.add_theme_constant_override("separation", 16)
	body.add_child(progress)
	_xp_label = _label("", 16, CREAM)
	_xp_label.custom_minimum_size.x = 560.0
	progress.add_child(_xp_label)
	_xp_bar = ProgressBar.new()
	_xp_bar.show_percentage = false
	_xp_bar.custom_minimum_size.y = 10.0
	_xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_xp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_xp_bar.add_theme_stylebox_override("background", Glass.pane(Glass.CELL, 5, Vector2.ZERO))
	_xp_bar.add_theme_stylebox_override("fill", Glass.pane(AMBER, 5, Vector2.ZERO))
	progress.add_child(_xp_bar)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 16)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(columns)
	for tree: Dictionary in Trees.TREES:
		columns.add_child(_make_branch(tree))

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 16)
	body.add_child(foot)
	_respec = Button.new()
	_respec.text = "Respec  ·  %d coffee" % Trees.RESPEC_COFFEE
	_dress(_respec)
	_respec.pressed.connect(_try_respec)
	foot.add_child(_respec)
	foot.add_child(_label("Gives back every spent point. Perks unlock from the top of each lane down. You bring one path to a base, so a second player with another one makes it stronger.", 14, MUTED))

	_kept = _label("", 14, AMBER)
	_kept.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_kept)
	body.move_child(_kept, foot.get_index())

	_toast = PanelContainer.new()
	_toast.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	# Under the list of what happened, left of the corner map.
	_toast.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_toast.offset_left = -258
	_toast.offset_right = -258
	_toast.offset_top = 190
	_toast.offset_bottom = 190
	_toast.visible = false
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.add_theme_stylebox_override("panel", Glass.pane())
	add_child(_toast)
	var toast_col := VBoxContainer.new()
	toast_col.add_theme_constant_override("separation", 2)
	_toast.add_child(toast_col)
	_toast_title = _label("Level up", 14, AMBER)
	_toast_detail = _label("", 18, CREAM)
	toast_col.add_child(_toast_title)
	toast_col.add_child(_toast_detail)


func _make_branch(tree: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", Glass.pane(Glass.CELL_EMPTY, 22, Vector2(16, 14)))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	card.add_child(col)
	var top := HBoxContainer.new()
	col.add_child(top)
	var title := _label(Glass.calm(String(tree["title"])), 20, AMBER)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var count := _label("", 16, MUTED)
	top.add_child(count)
	_counts[String(tree["id"])] = count
	col.add_child(_label(String(tree["blurb"]), 13, MUTED))
	var lanes := HBoxContainer.new()
	lanes.add_theme_constant_override("separation", 12)
	lanes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(lanes)
	for lane: Dictionary in tree["lanes"]:
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 0)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lanes.add_child(column)
		column.add_child(_label(Glass.calm(String(lane["title"])), 14, CREAM))
		var first := true
		for perk: Dictionary in lane["perks"]:
			var link := ColorRect.new()
			link.color = Color.TRANSPARENT if first else LINK
			link.custom_minimum_size = Vector2(3, 6 if first else 12)
			link.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			link.mouse_filter = Control.MOUSE_FILTER_IGNORE
			column.add_child(link)
			column.add_child(_make_perk(perk))
			if not first:
				_links[String(perk["id"])] = link
			first = false
	var id := String(tree["id"])
	var foot := HBoxContainer.new()
	foot.custom_minimum_size.y = 62.0
	foot.add_theme_constant_override("separation", 10)
	col.add_child(foot)
	_bases[id] = _label("", 13, MUTED)
	_bases[id].autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bases[id].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bases[id].size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(_bases[id])
	_brings[id] = Button.new()
	_brings[id].size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dress(_brings[id])
	_brings[id].pressed.connect(func() -> void: trees.choose(id))
	foot.add_child(_brings[id])
	return card


func _make_perk(perk: Dictionary) -> Button:
	var id := String(perk["id"])
	var button := Button.new()
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.pressed.connect(_try_unlock.bind(id))
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 1)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(col)
	var title := _label("", 16, CREAM)
	var tip := _label(String(perk["tip"]), 13, MUTED)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(title)
	col.add_child(tip)
	_perk_buttons[id] = button
	_perk_titles[id] = title
	_perk_tips[id] = tip
	return button


## A button without a frame.
func _dress(button: Button) -> void:
	for row: Array in [["normal", Glass.CELL], ["hover", Glass.CELL_ON], ["pressed", Glass.CELL_ON], ["disabled", Glass.CELL_EMPTY]]:
		button.add_theme_stylebox_override(row[0], Glass.pane(row[1], 16, Vector2(16, 6)))


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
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
