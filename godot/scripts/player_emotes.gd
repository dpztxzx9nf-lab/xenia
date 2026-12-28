extends CanvasLayer
## Quick 4-way emote wheel for Live PLAY. B opens it; 1-4, click or stick picks
## Wave, Salute, Point or Cheer. Gestures cancel on fire, aim or sprint.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const KINDS := ["wave", "salute", "point", "cheer"]
const TITLES := {"wave": "WAVE", "salute": "SALUTE", "point": "POINT", "cheer": "CHEER"}
const KEYS := {KEY_1: "wave", KEY_2: "salute", KEY_3: "point", KEY_4: "cheer"}
const LIFE := 2.45
const COOLDOWN_MS := 350
const SLATE := UiKit.PLATE
const CREAM := UiKit.INK
const EDGE := UiKit.LINE
const AMBER := UiKit.AMBER
const MUTED := UiKit.MUTED

var world: Node
var player: CharacterBody3D
var wheel_open := false
var current := ""
var elapsed := 0.0

var _pick := "wave"
var _root: Control
var _pills: Dictionary = {}
var _rifle_was := true
var _shots_seen := 0
var _next_ok_ms := 0


func setup(host: Node, body: CharacterBody3D) -> void:
	world = host
	player = body
	name = "PlayerEmotes"
	layer = 9
	process_priority = 90
	if player:
		_shots_seen = int(player.get("shots_fired"))


func _ready() -> void:
	_build_wheel()
	_show_wheel(false)


func _unhandled_input(event: InputEvent) -> void:
	if player == null or not is_instance_valid(player):
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_B:
		if _can_open():
			_show_wheel(true)
			get_viewport().set_input_as_handled()
		return
	if not wheel_open:
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE):
		_show_wheel(false)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and KEYS.has(event.physical_keycode):
		_choose(String(KEYS[event.physical_keycode]))
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_choose(_pick)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if wheel_open:
		_aim_pick()
		_paint_wheel()
	_watch_cancel()
	if current != "":
		elapsed += delta
		if elapsed >= LIFE:
			stop(true)
		else:
			apply_to(player.humanoid if player else null, current, elapsed, 1.0)
			_hold_rifle(true)


func open_wheel() -> void:
	if _can_open():
		_show_wheel(true)


func close_wheel() -> void:
	_show_wheel(false)


func play(kind: String, send: bool = true) -> bool:
	kind = clean_kind(kind)
	if kind == "":
		return false
	if player == null or _busy_combat():
		return false
	current = kind
	elapsed = 0.0
	_show_wheel(false)
	_hold_rifle(true)
	apply_to(player.humanoid, current, elapsed, 1.0)
	if send:
		_send(kind)
	return true


func stop(send: bool = true) -> void:
	if current == "":
		_hold_rifle(false)
		return
	current = ""
	elapsed = 0.0
	_hold_rifle(false)
	if send:
		_send("")


func accept(data: Dictionary) -> bool:
	var clean := clean_packet(data)
	if clean.is_empty():
		return false
	var who := int(clean["id"])
	var kind := String(clean["k"])
	if who == _local_id():
		return true
	if world == null or not ("remotes" in world):
		return false
	var remotes: Dictionary = world.remotes
	if not remotes.has(who):
		return false
	var friend: Node = remotes[who]
	if friend.has_method("play_emote"):
		friend.play_emote(kind)
	return true


static func clean_kind(kind: String) -> String:
	return kind if kind in KINDS else ""


static func clean_packet(data: Dictionary) -> Dictionary:
	var kind := String(data.get("k", data.get("kind", "")))
	if kind != "":
		kind = clean_kind(kind)
		if kind == "":
			return {}
	return {"id": int(data.get("id", 0)), "k": kind}


static func server_accept(rec: Dictionary, data: Dictionary, now_ms: int) -> Dictionary:
	if rec.get("downed", false):
		return {}
	var clean := clean_packet(data)
	if clean.is_empty():
		return {}
	if String(clean["k"]) != "" and now_ms < int(rec.get("emote_ok", 0)):
		return {}
	if String(clean["k"]) != "":
		rec["emote_ok"] = now_ms + COOLDOWN_MS
	rec["emote"] = String(clean["k"])
	clean["id"] = int(rec.get("id", 0))
	clean["op"] = "ow_emote"
	clean["t"] = "ow_emote"
	return clean


static func apply_to(humanoid: Node3D, kind: String, time: float, weight: float) -> void:
	if humanoid == null or kind == "" or weight <= 0.001:
		return
	var skel := _skeleton(humanoid)
	if skel == null:
		return
	var w := clampf(weight, 0.0, 1.0) * _ease(time)
	match kind:
		"wave":
			_raise_arm(skel, "r", -1.35 * w, 0.15 * w, 0.55 * w)
			_bend(skel, "lowerarm_r", 0.85 * w + sin(time * 11.0) * 0.38 * w)
			_twist(skel, "hand_r", sin(time * 11.0) * 0.45 * w)
		"salute":
			_raise_arm(skel, "r", -1.55 * w, -0.55 * w, 0.15 * w)
			_bend(skel, "lowerarm_r", 1.55 * w)
			_twist(skel, "hand_r", -0.2 * w)
		"point":
			_raise_arm(skel, "r", -1.15 * w, 0.05 * w, 1.15 * w)
			_bend(skel, "lowerarm_r", 0.12 * w)
		"cheer":
			var bounce := sin(time * 8.0) * 0.12 * w
			_raise_arm(skel, "l", -1.45 * w + bounce, 0.35 * w, 0.2 * w)
			_raise_arm(skel, "r", -1.45 * w + bounce, -0.35 * w, 0.2 * w)
			_bend(skel, "lowerarm_l", 0.25 * w)
			_bend(skel, "lowerarm_r", 0.25 * w)
		_:
			pass
	_nudge(skel, "spine_03", Vector3.RIGHT, -0.08 * w)


static func _skeleton(humanoid: Node3D) -> Skeleton3D:
	var held = humanoid.get("_dst")
	if held is Skeleton3D:
		return held
	var found := humanoid.find_children("*", "Skeleton3D", true, false)
	return found[0] as Skeleton3D if not found.is_empty() else null


static func _ease(time: float) -> float:
	if time < 0.16:
		return smoothstep(0.0, 0.16, time)
	if time > LIFE - 0.22:
		return smoothstep(0.0, 0.22, LIFE - time)
	return 1.0


static func _raise_arm(skel: Skeleton3D, side: String, pitch: float, yaw: float, reach: float) -> void:
	_nudge(skel, "clavicle_%s" % side, Vector3.FORWARD, yaw * 0.35)
	_nudge(skel, "upperarm_%s" % side, Vector3.RIGHT, pitch)
	_nudge(skel, "upperarm_%s" % side, Vector3.UP, yaw)
	_nudge(skel, "upperarm_%s" % side, Vector3.FORWARD, reach * 0.25)


static func _bend(skel: Skeleton3D, bone: String, angle: float) -> void:
	_nudge(skel, bone, Vector3.RIGHT, angle)


static func _twist(skel: Skeleton3D, bone: String, angle: float) -> void:
	_nudge(skel, bone, Vector3.UP, angle)


static func _nudge(skel: Skeleton3D, bone: String, axis: Vector3, angle: float) -> void:
	var idx := skel.find_bone(bone)
	if idx < 0 or absf(angle) < 0.0001:
		return
	var extra := Quaternion(axis.normalized(), angle)
	skel.set_bone_pose_rotation(idx, (skel.get_bone_pose_rotation(idx) * extra).normalized())


func _choose(kind: String) -> void:
	play(kind, true)


func _show_wheel(on: bool) -> void:
	wheel_open = on
	if _root:
		_root.visible = on
	if player:
		player.set("overlay_locked", on)
	if on:
		_pick = "wave"
		_paint_wheel()


func _can_open() -> bool:
	if player == null:
		return false
	if Boot.map_open or player.chat_controls_locked or player.match_controls_locked or player.dying or player.overlay_locked:
		return false
	if world and world.get("social") and world.social and world.social.board_open:
		return false
	return true


func _busy_combat() -> bool:
	if player == null:
		return true
	if player.dying or player.health <= 0.0:
		return true
	if player.is_aiming() or player.net_sprinting:
		return true
	if Input.is_action_pressed("attack"):
		return true
	return false


func _watch_cancel() -> void:
	if player == null:
		return
	var shots := int(player.get("shots_fired"))
	var fired := shots > _shots_seen
	_shots_seen = shots
	if current == "":
		return
	if fired or _busy_combat() or Boot.map_open or player.dying:
		stop(true)


func _hold_rifle(on: bool) -> void:
	if player == null or player.humanoid == null:
		return
	var rifle = player.humanoid.get("_rifle")
	if rifle == null:
		return
	if on:
		_rifle_was = rifle.visible
		rifle.visible = false
	else:
		rifle.visible = _rifle_was and String(player.weapon) != ""


func _send(kind: String) -> void:
	if Time.get_ticks_msec() < _next_ok_ms and kind != "":
		return
	_next_ok_ms = Time.get_ticks_msec() + COOLDOWN_MS
	if not Net.is_online():
		return
	Net.send({"op": "ow_emote", "t": "ow_emote", "k": kind})


func _local_id() -> int:
	return Net.local_id if Net.is_online() else 0


func _aim_pick() -> void:
	var center := get_viewport().get_visible_rect().size * 0.5
	var mouse := get_viewport().get_mouse_position()
	var offset := mouse - center
	if offset.length() < 28.0:
		return
	if absf(offset.x) > absf(offset.y):
		_pick = "point" if offset.x > 0.0 else "salute"
	else:
		_pick = "wave" if offset.y < 0.0 else "cheer"


func _build_wheel() -> void:
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(UiKit.PLATE, 0.18)
	_root.add_child(dim)
	var hint := Label.new()
	hint.text = "EMOTE    1-4  OR  CLICK    ESC CLOSES"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.add_theme_font_size_override("font_size", 15)
	hint.add_theme_color_override("font_color", MUTED)
	hint.set_anchors_preset(Control.PRESET_CENTER)
	hint.offset_left = -220
	hint.offset_right = 220
	hint.offset_top = 106
	hint.offset_bottom = 130
	_root.add_child(hint)
	_pills["wave"] = _pill("1   WAVE", Vector2(0, -78))
	_pills["salute"] = _pill("2   SALUTE", Vector2(-132, 0))
	_pills["point"] = _pill("3   POINT", Vector2(132, 0))
	_pills["cheer"] = _pill("4   CHEER", Vector2(0, 78))


func _pill(text: String, at: Vector2) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.set_anchors_preset(Control.PRESET_CENTER)
	pill.offset_left = at.x - 70
	pill.offset_right = at.x + 70
	pill.offset_top = at.y - 18
	pill.offset_bottom = at.y + 18
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color(SLATE, 0.88)
	skin.border_color = Color(EDGE, 0.35)
	skin.set_border_width_all(1)
	skin.set_corner_radius_all(14)
	skin.content_margin_left = 12
	skin.content_margin_right = 12
	skin.content_margin_top = 6
	skin.content_margin_bottom = 6
	pill.add_theme_stylebox_override("panel", skin)
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", CREAM)
	pill.add_child(label)
	_root.add_child(pill)
	return pill


func _paint_wheel() -> void:
	for kind: String in _pills:
		var pill: PanelContainer = _pills[kind]
		var skin := pill.get_theme_stylebox("panel") as StyleBoxFlat
		if skin == null:
			continue
		var on := kind == _pick
		skin.border_color = Color(AMBER if on else EDGE, 0.9 if on else 0.35)
		skin.bg_color = Color(SLATE.lightened(0.08) if on else SLATE, 0.94)
		var label := pill.get_child(0) as Label
		if label:
			label.add_theme_color_override("font_color", AMBER if on else CREAM)
