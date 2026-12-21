extends Control

signal dismissed(was_chat: bool)
signal badge_changed(count: int)
signal party_attention_changed(count: int)
const POLL_SECONDS := 4.0
const MUTE_FILE := "user://chat_mutes.cfg"
const MAX_MUTES := 400
const REPORT_REASONS := ["harassment", "spam", "other"]

const GAME_LINK := "https://dl.thinkcore.io/xenia/"

var active := false
var in_world := false
var _world_opened := false
var _global_chat := false
var _chat_epoch := 0
var _party_tab: Button
var _global_tab: Button
var _global_notice: Label
var _social: Dictionary = {}
var _party_key := ""
var _chat_available := false
var _chat_unavailable := false
var _chat_snapshot: Array = []
var _chat_rows: Array = []
var _message_actions: PopupMenu
var _message_action: Dictionary = {}
var _chat_reporting := false
var _global_allowed := true
var _party_notifications := true
var _party_seen := -1
var _party_unread := false
var _attention_unavailable := false
var _muted := PackedStringArray()
var _mute_path := MUTE_FILE
var _poll_in := 0.0
var _polling := false
var _working := false
var _identity := ""
var _friends: VBoxContainer
var _roster: VBoxContainer
var _status: Label
var _chat_status: Label
var _friends_panel: PanelContainer
var _chat_panel: PanelContainer
var _name_input: LineEdit
var _chat_text: RichTextLabel
var _chat_input: LineEdit
var _send_button: Button


func _ready() -> void:
	if "--settings-qa" in OS.get_cmdline_user_args():
		_mute_path = "user://chat_mutes_qa.cfg"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.02, 0.04, 0.64)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var box := PanelContainer.new()
	_friends_panel = box
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.offset_left = -530
	box.offset_right = 530
	box.offset_top = -320
	box.offset_bottom = 320
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color("211923")
	skin.border_color = Color("76504C")
	skin.set_border_width_all(1)
	skin.set_corner_radius_all(16)
	for side in [SIDE_TOP, SIDE_BOTTOM, SIDE_LEFT, SIDE_RIGHT]:
		skin.set_content_margin(side, 24)
	box.add_theme_stylebox_override("panel", skin)
	add_child(box)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	box.add_child(col)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	col.add_child(top)
	var title := _label("FRIENDS & PARTY", 26)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	top.add_child(_button("COPY GAME LINK", _copy_link))
	top.add_child(_button("DONE", dismiss))
	col.add_child(HSeparator.new())

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 22)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(columns)
	var left := _column(columns, 0.92)
	var right := _column(columns, 1.08)
	left.add_child(_label("FRIENDS", 18))
	var add_row := HBoxContainer.new()
	left.add_child(add_row)
	_name_input = _entry("Friend’s username", 16)
	_name_input.text_submitted.connect(func(_s: String) -> void: _send_friend_request())
	add_row.add_child(_name_input)
	add_row.add_child(_button("ADD FRIEND", _send_friend_request))
	_friends = _scroll_list(left)

	right.add_child(_label("YOUR PARTY", 18))
	_roster = _scroll_list(right)

	_chat_panel = PanelContainer.new()
	_chat_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_chat_panel.offset_left = -570
	_chat_panel.offset_top = -510
	_chat_panel.offset_right = -48
	_chat_panel.offset_bottom = -106
	_chat_panel.add_theme_stylebox_override("panel", skin)
	_chat_panel.hide()
	add_child(_chat_panel)
	var chat_col := VBoxContainer.new()
	chat_col.add_theme_constant_override("separation", 10)
	_chat_panel.add_child(chat_col)
	var chat_header := HBoxContainer.new()
	chat_col.add_child(chat_header)
	var chat_title := _label("CHAT", 22)
	chat_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_header.add_child(chat_title)
	chat_header.add_child(_button("CLOSE", dismiss))
	var tabs := HBoxContainer.new()
	var channels := ButtonGroup.new()
	_party_tab = _button("Party", _select_chat.bind(false))
	_global_tab = _button("Global", _select_chat.bind(true))
	for tab: Button in [_party_tab, _global_tab]:
		tab.toggle_mode = true
		tab.button_group = channels
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(tab)
	chat_col.add_child(tabs)
	chat_col.add_child(HSeparator.new())
	_chat_text = RichTextLabel.new()
	_chat_text.bbcode_enabled = false
	_chat_text.selection_enabled = true
	_chat_text.meta_clicked.connect(_on_chat_name)
	_chat_text.scroll_following = true
	_chat_text.custom_minimum_size = Vector2(0, 140)
	_chat_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chat_text.add_theme_font_size_override("normal_font_size", 17)
	chat_col.add_child(_chat_text)
	_message_actions = PopupMenu.new()
	_message_actions.id_pressed.connect(_on_chat_action)
	add_child(_message_actions)
	var chat_row := HBoxContainer.new()
	chat_col.add_child(chat_row)
	_chat_input = _entry("Message your party", 240)
	_chat_input.text_submitted.connect(func(_s: String) -> void: _send_chat())
	chat_row.add_child(_chat_input)
	_send_button = _button("SEND", _send_chat)
	chat_row.add_child(_send_button)
	_chat_status = _label("", 15)
	_chat_status.add_theme_color_override("font_color", Color("FFD098"))
	_chat_status.custom_minimum_size.y = 22
	chat_col.add_child(_chat_status)
	_global_notice = _label("Visible to signed-in players in the lobby and open world.", 14)
	chat_col.add_child(_global_notice)

	_status = _label("", 15)
	_status.add_theme_color_override("font_color", Color("FFD098"))
	_status.custom_minimum_size.y = 26
	col.add_child(_status)
	_render_social()


func open() -> void:
	_chat_panel.hide()
	_friends_panel.show()
	show()
	_poll_in = 0.0
	_status.text = "Connecting…" if _social.is_empty() else ""
	_render_social()
	_name_input.grab_focus()


func open_chat() -> void:
	_friends_panel.hide()
	_chat_panel.show()
	show()
	_select_chat(_global_chat or in_world and not _world_opened)
	_world_opened = true


func _select_chat(global_channel: bool) -> void:
	_message_actions.hide()
	_global_chat = global_channel and _global_allowed
	_chat_epoch += 1
	_chat_status.text = ""
	_chat_input.clear()
	_chat_available = false
	_chat_unavailable = false
	_chat_snapshot.clear()
	_poll_in = 0.0
	_render_chat()
	_chat_input.grab_focus()


func dismiss() -> void:
	var was_chat := _chat_panel.visible
	_message_actions.hide()
	_chat_epoch += 1
	hide()
	_chat_input.clear()
	_chat_snapshot.clear()
	_chat_available = false
	_render_chat()
	dismissed.emit(was_chat)


func _process(delta: float) -> void:
	var global_allowed := bool(Settings.get_value("global_chat"))
	var party_notifications := bool(Settings.get_value("party_notifications"))
	if global_allowed != _global_allowed:
		_global_allowed = global_allowed
		if not _global_allowed and _global_chat:
			_select_chat(false)
		else:
			_render_chat()
	if party_notifications != _party_notifications:
		_party_notifications = party_notifications
		_attention_unavailable = false
		_party_seen = -1
		_party_unread = false
		_poll_in = 0.0
		_emit_attention()
	var identity := Account.account_id if Account.signed_in else ""
	if identity != _identity:
		_identity = identity
		_attention_unavailable = false
		_message_actions.hide()
		_chat_rows.clear()
		_chat_epoch += 1
		_party_seen = -1
		_party_unread = false
		_load_mutes()
		_chat_snapshot.clear()
		_chat_input.clear()
		_chat_status.text = ""
		_chat_available = false
		_chat_unavailable = false
		_social.clear()
		_poll_in = 0.0
		_render_social()
		if identity.is_empty() and visible:
			dismiss()
	if not active or _identity.is_empty() or _polling or _working or (in_world and not visible):
		return
	_poll_in -= delta
	if _poll_in <= 0.0:
		_poll_in = POLL_SECONDS if visible else 9.0
		_poll()


func _poll() -> void:
	_polling = true
	var identity := _identity
	await _refresh(identity)
	_polling = false


func _refresh(identity: String) -> void:
	if not in_world or not _global_chat:
		var result: Dictionary = await Account.social_request("social", {"place": "world" if in_world else "menu"})
		if identity != Account.account_id or not Account.signed_in:
			return
		if not result["ok"]:
			_social.clear()
			_render_social()
			if visible and not _global_chat:
				var feedback := _chat_status if _chat_panel.visible else _status
				feedback.text = _error(result)
		else:
			if _status.text == "Connecting." or _status.text == _error({"body": {}}):
				_status.text = ""
			var state: Dictionary = result["body"]
			state.erase("t")
			# An unchanged heartbeat shouldn't rebuild rows or steal focus.
			if state != _social:
				_social = state
				_render_social()
	if visible and _chat_panel.visible and (_global_chat or not _party_key.is_empty()) and not _chat_unavailable:
		var epoch := _chat_epoch
		var key := _party_key
		var chat: Dictionary = await Account.social_request(_chat_route())
		if identity != Account.account_id or not Account.signed_in or epoch != _chat_epoch \
				or not visible or not _chat_panel.visible or (not _global_chat and key != _party_key):
			return
		_chat_available = chat["ok"]
		_chat_unavailable = int(chat["status"]) == 404
		_chat_reporting = _chat_available and chat["body"].get("reporting", false) == true
		_chat_snapshot = chat["body"].get("messages", []) if _chat_available else []
		if _chat_available and not _global_chat:
			_party_unread = false
			for row in _chat_snapshot:
				if row is Dictionary:
					_party_seen = maxi(_party_seen, int(row.get("id", 0)))
			_emit_attention()
		_render_chat()
	if _party_notifications and not _attention_unavailable and not _party_key.is_empty() and not _chat_unavailable and not (visible and _chat_panel.visible and not _global_chat):
		var scope := _party_key
		var attention: Dictionary = await Account.social_request("party/chat", {"attention": true})
		if identity != Account.account_id or not Account.signed_in or scope != _party_key or not _party_notifications:
			return
		_attention_unavailable = int(attention["status"]) == 404
		if attention["ok"]:
			var latest := int(attention["body"].get("latest", 0))
			if _party_seen < 0:
				_party_seen = latest
			elif latest > _party_seen:
				_party_unread = true
			_emit_attention()


func _chat_route() -> String:
	return "chat/global" if _global_chat else "party/chat"


func _render_social() -> void:
	var invites: Array = _social.get("invites", [])
	var incoming: Array = _social.get("incoming", [])
	_emit_attention()
	var party: Dictionary = _party()
	var key := String(party.get("leader", ""))
	if key != _party_key:
		_party_key = key
		_party_seen = -1
		_party_unread = false
		_emit_attention()
		if not _global_chat:
			_chat_epoch += 1
			_chat_available = false
			_chat_unavailable = false
			_chat_snapshot.clear()
			_chat_input.clear()
	_render_chat()
	if not visible or not _friends_panel.visible:
		return

	_clear_rows(_friends)
	_clear_rows(_roster)
	var members: Array = party.get("members", [])
	var invited: Array = party.get("invited", [])
	var member_ids: Array = []
	for member in members:
		member_ids.append(member.get("id"))
		var suffix := "  ·  LEADER" if member.get("leader", false) else ""
		if not member.get("online", false):
			suffix += "  ·  AWAY"
		elif member.get("place", "") == "world":
			suffix += "  ·  IN GAME"
		_roster.add_child(_label(String(member["name"]) + suffix, 17))
	if members.is_empty():
		_roster.add_child(_label(Account.player_name + "  ·  YOU", 17))
		_roster.add_child(_label("Invite an online friend to start a party.", 15))
	else:
		_roster.add_child(_button("LEAVE PARTY", _perform.bind("party/leave", {}, "Left the party.")))

	for invitation in invites:
		var leader := String(invitation["leader"])
		_row(_friends, String(invitation["name"]) + "  ·  PARTY INVITE", [
			_button("JOIN", _perform.bind("party/accept", {"leader": leader}, "Joined the party.")),
			_button("DECLINE", _perform.bind("party/decline", {"leader": leader}, "Invite declined."))
		])
	for request in incoming:
		var id := String(request["id"])
		_row(_friends, String(request["name"]) + "  ·  FRIEND REQUEST", [
			_button("ACCEPT", _perform.bind("friends/accept", {"id": id}, "Friend added.")),
			_button("DECLINE", _perform.bind("friends/decline", {"id": id}, "Request declined."))
		])
	for friend in _social.get("friends", []):
		var id := String(friend["id"])
		var online: bool = friend.get("online", false)
		var state := "IN GAME" if friend.get("place", "") == "world" else ("ONLINE" if online else "OFFLINE")
		var action := "IN PARTY" if id in member_ids else ("INVITED" if id in invited else "INVITE")
		var button := _button(action, _perform.bind("party/invite", {"id": id}, "Party invite sent."))
		button.disabled = not online or id in member_ids or id in invited or members.size() >= 4 \
				or (not _party_key.is_empty() and _party_key != _identity)
		_row(_friends, String(friend["name"]) + "  ·  " + state, [button])
	for request in _social.get("outgoing", []):
		_friends.add_child(_label(String(request["name"]) + "  ·  REQUEST SENT", 15))
	if _friends.get_child_count() == 0:
		_friends.add_child(_label("Add a friend by their Xenia username.", 16))


func _emit_attention() -> void:
	var invites: Array = _social.get("invites", [])
	var incoming: Array = _social.get("incoming", [])
	var count := invites.size() + int(_party_unread) if _party_notifications else 0
	badge_changed.emit(incoming.size() + count)
	party_attention_changed.emit(count)


func _render_chat() -> void:
	_global_tab.visible = _global_allowed
	_party_tab.set_pressed_no_signal(not _global_chat)
	_global_tab.set_pressed_no_signal(_global_chat)
	_global_notice.visible = _global_chat
	_chat_input.placeholder_text = "Message everyone online" if _global_chat else "Message your party"
	_chat_input.accessibility_name = _chat_input.placeholder_text
	_chat_input.editable = _chat_available
	_send_button.disabled = not _chat_available or _working
	var hint := ""
	if _party_key.is_empty() and not _global_chat:
		hint = "Join a party to chat."
	elif _chat_unavailable:
		hint = ("Global" if _global_chat else "Party") + " chat isn't enabled on this server yet."
	elif not _chat_available:
		hint = "Connecting to global chat." if _global_chat else "Connecting to party chat."
	elif _chat_snapshot.is_empty():
		hint = "No messages yet." if _global_chat else "Only people in your party can read this chat."
	var rows: Array = [hint] if not hint.is_empty() else []
	if hint.is_empty():
		for message in _chat_snapshot:
			if message is Dictionary:
				rows.append({
					"name": str(message.get("name", "Player")),
					"text": str(message.get("text", "")),
					"key": str(message.get("sender_key", "")),
					"id": int(message.get("id", 0)),
					"own": bool(message.get("own", false)),
					"muted": str(message.get("sender_key", "")) in _muted,
				})
	if rows == _chat_rows:
		return
	_chat_rows = rows
	_message_actions.hide()
	_chat_text.clear()
	for i in rows.size():
		if i > 0:
			_chat_text.add_text("\n")
		var row: Variant = rows[i]
		if row is String:
			_chat_text.add_text(row)
			continue
		var actionable: bool = not row["own"] and (not row["key"].is_empty() or (_chat_reporting and row["id"] > 0))
		if actionable:
			_chat_text.push_meta(i)
		_chat_text.add_text(row["name"])
		if actionable:
			_chat_text.pop()
		_chat_text.add_text(": " + ("[muted]" if row["muted"] else row["text"]))


func _load_mutes() -> void:
	_muted.clear()
	if _identity.is_empty():
		return
	var config := ConfigFile.new()
	if config.load(_mute_path) == OK:
		var saved: Variant = config.get_value("muted", _identity, PackedStringArray())
		if saved is PackedStringArray:
			_muted = saved


func _on_chat_name(index: Variant) -> void:
	if not visible or not _chat_panel.visible or not index is int or index < 0 or index >= _chat_rows.size():
		return
	_message_action = _chat_rows[index].duplicate()
	_message_actions.clear()
	var key := str(_message_action["key"])
	if not key.is_empty():
		_message_actions.add_item("Unmute player" if key in _muted else "Mute player", 1)
	_message_actions.add_separator("Report message to moderators")
	for i in REPORT_REASONS.size():
		_message_actions.add_item(REPORT_REASONS[i].capitalize(), 10 + i)
		_message_actions.set_item_disabled(_message_actions.item_count - 1, not _chat_reporting or _message_action["id"] < 1)
	_message_actions.popup(Rect2i(Vector2i(get_global_mouse_position()), Vector2i.ZERO))


func _on_chat_action(id: int) -> void:
	if _message_action.is_empty():
		return
	if id == 1:
		var key := str(_message_action["key"])
		var next := _muted.duplicate()
		if key in next:
			next.remove_at(next.find(key))
		elif next.size() < MAX_MUTES:
			next.append(key)
		else:
			_chat_status.text = "Mute list full. Unmute a player first."
			return
		var config := ConfigFile.new()
		var loaded := config.load(_mute_path)
		if loaded != OK and loaded != ERR_FILE_NOT_FOUND:
			_chat_status.text = "Couldn't open your mute list."
			return
		config.set_value("muted", _identity, next)
		if config.save(_mute_path) != OK:
			_chat_status.text = "Couldn't save your mute list."
			return
		_muted = next
		_render_chat()
	elif id >= 10 and id < 10 + REPORT_REASONS.size() and _chat_reporting:
		await _perform(_chat_route(), {"report": {"id": _message_action["id"], "reason": REPORT_REASONS[id - 10]}}, "Report queued for review.")


func _party() -> Dictionary:
	var value: Variant = _social.get("party")
	return value if value is Dictionary else {}


func _send_friend_request() -> void:
	var name := _name_input.text.strip_edges()
	if name.length() < 3:
		_status.text = "Enter your friend’s Xenia username."
		return
	await _perform("friends/add", {"name": name}, "Friend request sent.")


func _send_chat() -> void:
	var text := _chat_input.text.strip_edges()
	if not _chat_available or text.is_empty():
		return
	await _perform(_chat_route(), {"text": text}, "")


func _perform(action: String, fields: Dictionary, success: String) -> void:
	if _working or not Account.signed_in:
		return
	_working = true
	var is_chat := action == "party/chat" or action == "chat/global"
	var epoch := _chat_epoch
	var identity := Account.account_id
	_render_chat()
	while _polling:
		await get_tree().process_frame
	if not Account.signed_in or identity != Account.account_id or (is_chat and epoch != _chat_epoch):
		_working = false
		_render_chat()
		return
	var result: Dictionary = await Account.social_request(action, fields)
	if identity == Account.account_id and Account.signed_in and (not is_chat or epoch == _chat_epoch):
		if result["ok"]:
			if action == "friends/add":
				_name_input.clear()
				if result["body"].get("friends", false):
					success = "Friend added."
			elif is_chat and fields.has("text"):
				_chat_input.clear()
			var feedback := _chat_status if is_chat else _status
			feedback.text = success
			await _refresh(identity)
		else:
			var feedback := _chat_status if is_chat else _status
			feedback.text = _error(result)
	_working = false
	_poll_in = POLL_SECONDS if epoch == _chat_epoch else 0.0
	_render_chat()


func _error(result: Dictionary) -> String:
	match str(result["body"].get("error", "")):
		"signin": return "Sign in again to use friends and parties."
		"no_player": return "No player found with that username."
		"self": return "That’s your own username."
		"offline": return "That friend is offline."
		"no_invite": return "That invite expired."
		"no_request": return "That friend request is no longer pending."
		"not_leader": return "Only the party leader can invite."
		"party_full": return "That party is full."
		"slow_down": return "Too many requests. Wait a moment and try again."
		"no_party": return "You’re no longer in that party."
		"message_bad": return "Enter a message of up to 240 characters."
		"report_bad": return "Choose a valid message and reason."
		"report_unavailable": return "Report not queued. It may have expired or the queue is full."
	return "Couldn’t reach friends and party services. Try again."


func _copy_link() -> void:
	DisplayServer.clipboard_set(GAME_LINK)
	_status.text = "Game download link copied."


func _column(parent: Control, ratio: float) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_stretch_ratio = ratio
	col.add_theme_constant_override("separation", 10)
	parent.add_child(col)
	return col


func _scroll_list(parent: Control, height: float = 0.0) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = height
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 7)
	scroll.add_child(list)
	return list


func _row(parent: Control, text: String, actions: Array[Button]) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var title := _label(text, 16)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(title)
	for button in actions:
		row.add_child(button)


func _clear_rows(parent: Control) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color("FCE9D5"))
	return label


func _entry(placeholder: String, limit: int) -> LineEdit:
	var entry := LineEdit.new()
	entry.placeholder_text = placeholder
	entry.accessibility_name = placeholder
	entry.custom_minimum_size.y = 42
	entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entry.max_length = limit
	return entry


func _button(text: String, clicked: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(96, 36)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(clicked)
	return button
