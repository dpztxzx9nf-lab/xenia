extends CanvasLayer
## The clan roster: create a clan, invite a friend, join, set ranks, and read who is in.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const PadFocus := preload("res://scripts/hud/pad_focus.gd")
const Rules := preload("res://scripts/clans/clan_rules.gd")
const ClanTag := preload("res://scripts/player_bases/clan_tag.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

var host: Node
var _open := false
var _was_mouse := Input.MOUSE_MODE_CAPTURED
var _panel: PanelContainer
var _title: Label
var _note: Label
var _tag: LineEdit
var _name: LineEdit
var _chat: LineEdit
var _people: VBoxContainer
var _invites: VBoxContainer
var _friends: VBoxContainer
var _lines: VBoxContainer
var _stash: Label
var _make: Button
var _leave: Button
var _shown := ""


func setup(clans: Node) -> void:
	host = clans
	name = "ClanUi"
	layer = 18
	visible = false


func _ready() -> void:
	_build()
	Settings.changed.connect(_scale)
	_scale()


func is_open() -> bool:
	return _open


func open() -> void:
	if _open:
		refresh()
		return
	_open = true
	visible = true
	_shown = ""
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if host.player:
		host.player.overlay_locked = true
	refresh()
	if Controller.in_hand():
		var pad := _panel.get_node_or_null("PadFocus")
		if pad:
			pad.first()


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	if is_instance_valid(host.player):
		host.player.overlay_locked = false
	Input.mouse_mode = _was_mouse


func refresh() -> void:
	if not _open or host == null:
		return
	var mark := JSON.stringify([host.clan, host.invites, host.chat, host.why, host.nearby(), host.my_rank()])
	if mark == _shown:
		return
	_shown = mark
	var clan: Dictionary = host.clan
	var inn := not clan.is_empty()
	_title.text = "[%s]  %s" % [clan["tag"], clan["name"]] if inn else "CLAN"
	_make.visible = not inn
	_tag.visible = not inn
	_name.visible = not inn
	_leave.visible = inn
	_chat.visible = inn
	_stash.text = "Clan stash   %d hardware   %d scrap" % [int(clan.get("stash_hardware", 0)), int(clan.get("stash_scrap", 0))] if inn else "Create a clan, then invite a friend."
	_fill_invites()
	_fill_people()
	_fill_friends()
	_fill_chat()
	if host.why != "":
		_note.text = host.why
		_note.add_theme_color_override("font_color", UiKit.BAD)
	else:
		_note.text = "B or Escape closes this."
		_note.add_theme_color_override("font_color", UiKit.MUTED)


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NIGHT, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(middle)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiKit.plate(22.0))
	_panel.custom_minimum_size = Vector2(760, 560)
	middle.add_child(_panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	_panel.add_child(stack)
	_title = _label("CLAN", 28, UiKit.INK)
	stack.add_child(_title)
	_stash = _label("", 15, UiKit.AMBER)
	stack.add_child(_stash)
	var make_row := HBoxContainer.new()
	make_row.add_theme_constant_override("separation", 8)
	stack.add_child(make_row)
	_tag = LineEdit.new()
	_tag.placeholder_text = "Tag"
	_tag.max_length = ClanTag.LONGEST
	_tag.custom_minimum_size.x = 90
	make_row.add_child(_tag)
	_name = LineEdit.new()
	_name.placeholder_text = "Clan name"
	_name.max_length = Rules.NAME_LONG
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	make_row.add_child(_name)
	_make = _button("Create Clan", _create)
	make_row.add_child(_make)
	_leave = _button("Leave Clan", func() -> void: host.leave())
	stack.add_child(_leave)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 16)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(cols)
	cols.add_child(_column("ROSTER", true))
	_people = cols.get_child(-1).get_child(1)
	cols.add_child(_column("INVITES", true))
	_invites = cols.get_child(-1).get_child(1)
	cols.add_child(_column("NEARBY", true))
	_friends = cols.get_child(-1).get_child(1)
	stack.add_child(_label("CLAN CHAT", 14, UiKit.MUTED))
	_lines = VBoxContainer.new()
	_lines.custom_minimum_size.y = 90
	stack.add_child(_lines)
	var chat_row := HBoxContainer.new()
	chat_row.add_theme_constant_override("separation", 8)
	stack.add_child(chat_row)
	_chat = LineEdit.new()
	_chat.placeholder_text = "Message the clan"
	_chat.max_length = Rules.CHAT_LONG
	_chat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat.text_submitted.connect(func(_t: String) -> void: _send_chat())
	chat_row.add_child(_chat)
	chat_row.add_child(_button("Send", _send_chat))
	var stash_row := HBoxContainer.new()
	stash_row.add_theme_constant_override("separation", 8)
	stack.add_child(stash_row)
	stash_row.add_child(_button("Put 5 Hardware", func() -> void: host.put_stash(5, 0)))
	stash_row.add_child(_button("Take 5 Hardware", func() -> void: host.take_stash(5, 0)))
	stash_row.add_child(_button("Put 10 Scrap", func() -> void: host.put_stash(0, 10)))
	stash_row.add_child(_button("Take 10 Scrap", func() -> void: host.take_stash(0, 10)))
	_note = _label("", 14, UiKit.MUTED)
	stack.add_child(_note)
	stack.add_child(_button("Close", close))
	PadFocus.new().attach(_panel, close)
	preload("res://scripts/menu_feedback.gd").install(middle)


func _column(title: String, grow: bool) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if grow:
		box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_label(title, 13, UiKit.MUTED))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	box.add_child(list)
	return box


func _fill_people() -> void:
	_clear(_people)
	var clan: Dictionary = host.clan
	if clan.is_empty():
		_people.add_child(_label("Nobody yet.", 14, UiKit.FAINT))
		return
	var mine: String = host.my_rank()
	for uid: String in clan["members"]:
		var row: Dictionary = clan["members"][uid]
		var line := HBoxContainer.new()
		var words := _label("%s   %s" % [row["name"], Rules.rank_words(row["rank"])], 15, UiKit.INK)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(words)
		if Rules.may_rank(mine) and uid != clan["id"]:
			var next := "officer" if row["rank"] == "member" else "member"
			line.add_child(_button("Make %s" % Rules.rank_words(next), host.set_rank.bind(uid, next)))
		if Rules.may_kick(mine, row["rank"]) and uid != host.uid():
			line.add_child(_button("Remove", host.kick.bind(uid)))
		_people.add_child(line)


func _fill_invites() -> void:
	_clear(_invites)
	if host.invites.is_empty():
		_invites.add_child(_label("No invites.", 14, UiKit.FAINT))
		return
	for row: Dictionary in host.invites:
		var line := HBoxContainer.new()
		var words := _label("%s  [%s]  from %s" % [row["name"], row["tag"], row["from"]], 14, UiKit.INK)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.add_child(words)
		line.add_child(_button("Join", host.accept.bind(row["id"])))
		line.add_child(_button("No", host.decline.bind(row["id"])))
		_invites.add_child(line)


func _fill_friends() -> void:
	_clear(_friends)
	var near: Array = host.nearby()
	if near.is_empty():
		_friends.add_child(_label("No second player nearby.", 14, UiKit.FAINT))
		return
	for row: Dictionary in near:
		var line := HBoxContainer.new()
		var words := _label(String(row["name"]), 15, UiKit.INK)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(words)
		if host.clan.is_empty() or not Rules.may_invite(host.my_rank()):
			line.add_child(_label("—", 14, UiKit.FAINT))
		else:
			line.add_child(_button("Invite Friend", host.invite.bind(int(row["peer"]))))
		_friends.add_child(line)


func _fill_chat() -> void:
	_clear(_lines)
	if host.chat.is_empty():
		_lines.add_child(_label("No clan messages yet.", 14, UiKit.FAINT))
		return
	for row: Dictionary in host.chat.slice(maxi(0, host.chat.size() - 6)):
		_lines.add_child(_label("[%s] %s: %s" % [row.get("tag", ""), row["name"], row["text"]], 14, UiKit.INK))


func _create() -> void:
	host.create(_tag.text, _name.text)


func _send_chat() -> void:
	host.say(_chat.text)
	_chat.text = ""


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event.is_action_pressed("ui_cancel") or event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


func _scale() -> void:
	_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()


func _clear(box: Node) -> void:
	for child in box.get_children():
		child.queue_free()


func _label(text: String, size: int, tint: Color) -> Label:
	var made := Label.new()
	made.text = text
	made.add_theme_font_override("font", UiKit.font(600))
	made.add_theme_font_size_override("font_size", size)
	made.add_theme_color_override("font_color", tint)
	return made


func _button(text: String, cb: Callable) -> Button:
	var made := Button.new()
	made.text = text
	made.pressed.connect(cb)
	return made
