extends Node3D

const HUD_PREFS = preload("res://scripts/hud_preferences.gd")
var _hud_left: Control
var _hud_right: Control
var _map_hud: Control
var _reticle_ink: Array[ColorRect] = []

var player: CharacterBody3D
var _health_fill: ColorRect
var _health_label: Label
var _count_label: Label
var _full_map: Control
var _corner_map: Control
var _map_hint: Label
var _hurt_screen: ColorRect
var _died_label: Label
var _crosshair: Control
var _weapon_label: Label
var _ammo_label: Label
var _hit_marker: Control
var _action_hint: Label
var _world_chat: Control
var _chat_hint: Label
var _chat_previous_mouse := Input.MOUSE_MODE_CAPTURED

# Online play
var remotes: Dictionary = {}
var _server_zombies: Dictionary = {}
var _camp_supply: Node3D
var _revive_hold := 0.0
var _revive_target := 0
# The globe's collision mesh pinches at the north pole (0, R, 0): a player there
# cannot walk, and a player placed nearby gets dragged back to the pole. Spawn a
# short way off the pole, where walking and standing apart both work.
const SPAWN_DIR := Vector3(0.044985, 0.998988, 0.0)
const SPAWN_OFFSETS := [Vector3(0.0, 0.0, 6.0), Vector3(5.0, 0.0, 4.0), Vector3(-5.0, 0.0, 4.0), Vector3(0.0, 0.0, 11.0), Vector3(7.5, 0.0, 3.0), Vector3(-7.5, 0.0, 3.0), Vector3(3.0, 0.0, 8.0)]
var _spawn_offset := Vector3.ZERO
var _face_yaw := 0.0
var _face_left := 0.0
var _net_label: Label
var _net_acc := 0.0
var _hello_acc := 0.0
var _drive_t := 0.0
var _shot_t := 0.0
var _shots_taken := 0


func _ready() -> void:
	Boot.map_open = false
	_make_world()

	player = load("res://scenes/player.tscn").instantiate()
	player.name = "Player"
	player.position = _initial_spawn()
	add_child(player)
	player.spawn_point = player.position
	player.up_direction = Boot.surface_up(player.position)
	Boot.align_to_up(player, player.up_direction)

	if not Net.using_dedicated:
		_spawn_zombies(player)

	var rig := Node3D.new()
	rig.set_script(load("res://scripts/orbit_camera.gd"))
	var cam := Camera3D.new()
	cam.name = "Camera3D"
	cam.fov = 80.0
	cam.far = 50000.0
	cam.cull_mask = 1
	cam.current = true
	rig.add_child(cam)
	rig.target = player
	player.look_yaw = rig.yaw
	player.camera_rig = rig
	add_child(rig)

	_build_hud()
	_build_minimap()
	_setup_online()
	_build_world_chat()
	if Net.using_dedicated:
		_build_camp()


func _initial_spawn() -> Vector3:
	return SPAWN_DIR * (Boot.PLANET_RADIUS + 0.05)


func _make_world() -> void:
	var world := Node3D.new()
	world.set_script(load("res://scripts/globe.gd"))
	add_child(world)


func _setup_online() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_net_label = Label.new()
	HUD_PREFS.contrast_label(_net_label)
	_net_label.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	_net_label.position = Vector2(24, 64)
	_net_label.add_theme_font_size_override("font_size", 18)
	_net_label.add_theme_color_override("font_color", Color.WHITE)
	_net_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	_net_label.add_theme_constant_override("shadow_offset_x", 1)
	_net_label.add_theme_constant_override("shadow_offset_y", 1)
	layer.add_child(_net_label)
	_update_net_label()
	if not Net.is_online():
		return
	Net.message.connect(_on_net_message)
	Net.peer_left.connect(_on_peer_left)
	player.net_shot.connect(_on_local_shot)
	player.net_swing.connect(_on_local_swing)
	if Net.using_dedicated:
		Net.snapshot.connect(_on_world_snapshot)
		Net.world_event.connect(_on_world_event)
		Net.set_look_provider(_look)
		player.manual_respawn = true
		player.match_hit = _dedicated_hit
		_send_look()
	# Later arrivals start a few steps to the side so players do not stand in one spot.
	if Net.slot > 0:
		_spawn_offset = SPAWN_OFFSETS[(Net.slot - 1) % SPAWN_OFFSETS.size()]
		_place_offset()
	_send_hello()
	if Net.drive:
		_drive_t = 0.0


func _exit_tree() -> void:
	if Net.message.is_connected(_on_net_message):
		Net.message.disconnect(_on_net_message)
	if Net.peer_left.is_connected(_on_peer_left):
		Net.peer_left.disconnect(_on_peer_left)
	if Net.snapshot.is_connected(_on_world_snapshot):
		Net.snapshot.disconnect(_on_world_snapshot)
	if Net.world_event.is_connected(_on_world_event):
		Net.world_event.disconnect(_on_world_event)


func _place_offset() -> void:
	if player == null:
		return
	# Offsets are metres along the surface around the shared spawn spot.
	var east := SPAWN_DIR.cross(Vector3.FORWARD).normalized()
	var north := east.cross(SPAWN_DIR).normalized()
	var at := SPAWN_DIR * (Boot.PLANET_RADIUS + 0.05) + east * _spawn_offset.x + north * _spawn_offset.z
	var dir := at.normalized()
	player.global_position = dir * (Boot.PLANET_RADIUS + 0.05)
	player.velocity = Vector3.ZERO
	player.spawn_point = player.global_position
	player.up_direction = dir
	Boot.align_to_up(player, dir)
	# Face back toward the shared spawn spot so both players start looking at each other.
	var rig = player.camera_rig
	if rig != null and "yaw" in rig:
		var back := (SPAWN_DIR * Boot.PLANET_RADIUS - player.global_position)
		back -= dir * back.dot(dir)
		if back.length() > 0.1:
			_face_yaw = atan2(-back.x, -back.z)
			_face_left = 1.0


func _look() -> Dictionary:
	if Boot.player_skin == "drift":
		# Old clients can still show a navy/blue fallback without the Drift asset.
		return {"skin": "drift", "tint": Boot.player_tint, "female": true, "shirt": "293B59", "pants": "475973"}
	if Boot.player_skin == "pace":
		return {"skin": "pace", "female": true, "shirt": "F1F2F0", "pants": "2A303C"}
	return {"female": Boot.player_female, "shirt": Boot.player_shirt.to_html(false), "pants": Boot.player_pants.to_html(false)}


func _send_hello() -> void:
	if Net.using_dedicated:
		_send_look()
		return
	Net.send({"t": "hello", "look": _look()})


func _send_look() -> void:
	Net.send({"op": "look", "t": "look", "look": _look()})


func _dedicated_hit(_node: Node, _amount: float, _zone: int) -> bool:
	# Local shots stay responsive; the dedicated server decides damage.
	return true


func _on_peer_left() -> void:
	for id in remotes.keys():
		if not Net.peers.has(id):
			remotes[id].queue_free()
			remotes.erase(id)
	_update_net_label()


func _update_net_label() -> void:
	if _net_label == null:
		return
	if not Net.is_online():
		_net_label.text = "SOLO"
	elif Net.using_dedicated and remotes.is_empty():
		_net_label.text = "ONLINE WORLD    CAMP"
	elif remotes.is_empty():
		_net_label.text = "ONLINE WORLD    NO FRIEND YET"
	elif remotes.size() == 1:
		_net_label.text = "ONLINE WORLD    1 FRIEND HERE"
	else:
		_net_label.text = "ONLINE WORLD    %d FRIENDS HERE" % remotes.size()


func _remote_for(id: int) -> Node3D:
	if remotes.has(id) and is_instance_valid(remotes[id]):
		return remotes[id]
	var r := Node3D.new()
	r.name = "Friend%d" % id
	r.set_script(load("res://scripts/remote_player.gd"))
	add_child(r)
	r.global_position = player.global_position + Vector3(0.0, -50.0, 0.0)
	remotes[id] = r
	_update_net_label()
	return r


func _on_net_message(from: int, data: Dictionary) -> void:
	var t := String(data.get("t", ""))
	if t == "hello":
		var r := _remote_for(from)
		var look = data.get("look", {})
		if typeof(look) == TYPE_DICTIONARY:
			r.apply_look(look)
		# Answer directly so the new arrival learns our look.
		Net.send_to(from, {"t": "look", "look": _look()})
	elif t == "look":
		var r := _remote_for(from)
		var look = data.get("look", {})
		if typeof(look) == TYPE_DICTIONARY:
			r.apply_look(look)
	elif t == "state":
		_remote_for(from).push_state(data)
	elif t == "shot":
		_remote_for(from).show_shot(data)
	if Net.using_dedicated and remotes.has(from) and Net.peer_names.has(from):
		remotes[from].set_tag(String(Net.peer_names[from]), Color("FFF4D6"))


func _on_local_shot(from: Vector3, ends: Array) -> void:
	if not Net.is_online():
		return
	var packed: Array = []
	for e in ends.slice(0, 12):
		var v: Vector3 = e
		packed.append([snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)])
	var payload := {"t": "shot", "from": [snappedf(from.x, 0.01), snappedf(from.y, 0.01), snappedf(from.z, 0.01)], "ends": packed, "w": player.weapon}
	if Net.using_dedicated:
		var aim_dir := Vector3.FORWARD
		if packed.size() > 0:
			var end := Vector3(float(packed[0][0]), float(packed[0][1]), float(packed[0][2]))
			aim_dir = (end - from).normalized()
		payload["op"] = "shot"
		payload["dir"] = WorldNet.pack_vec3(aim_dir)
	Net.send(payload)


func _on_local_swing() -> void:
	if Net.is_online():
		if Net.using_dedicated:
			Net.send({"op": "swing", "t": "shot", "swing": true})
		else:
			Net.send({"t": "shot", "swing": true})


func _online_tick(delta: float) -> void:
	if player == null:
		return
	if _face_left > 0.0:
		_face_left -= delta
		var rig = player.camera_rig
		if rig != null and "yaw" in rig:
			rig.yaw = _face_yaw
			player.look_yaw = _face_yaw
	if Net.drive:
		_drive_tick(delta)
	if Net.shot_dir != "":
		_shot_t += delta
		_auto_shots()
	if not Net.is_online():
		return
	_hello_acc += delta
	if _hello_acc > 2.0:
		_hello_acc = 0.0
		if remotes.size() < Net.peer_count():
			_send_hello()
	_net_acc += delta
	var pose_step := 1.0 / 30.0 if Net.using_dedicated else 1.0 / 15.0
	if _net_acc >= pose_step:
		_net_acc = 0.0
		var st: Dictionary = player.net_state()
		st["t"] = "state"
		if Net.using_dedicated:
			st["op"] = "pose"
		Net.send(st)
	if Net.using_dedicated:
		_tick_camp_actions(delta)


func _process(_delta: float) -> void:
	if player == null:
		return
	_online_tick(_delta)
	if _world_chat:
		_world_chat.active = Account.signed_in and Net.is_online()
		if not _world_chat.active and _world_chat.visible:
			_world_chat.dismiss()
		_chat_hint.visible = _world_chat.active and not Boot.map_open and not _world_chat.visible
	var ratio: float = clamp(player.health / player.max_health, 0.0, 1.0)
	_health_fill.size.x = 280.0 * ratio
	_health_fill.color = Color("E11851") if player.hurt_flash > 0.0 and not HUD_PREFS.reduced_flashes() else Color("F56B1A")
	if _hurt_screen:
		var fade: float = clamp(player.hurt_flash / 0.25, 0.0, 1.0)
		_hurt_screen.color = Color(0.92, 0.12, 0.16, (0.09 if HUD_PREFS.reduced_flashes() else 0.42) * fade)
		_hurt_screen.visible = fade > 0.0
	_health_label.text = "HEALTH  %d" % int(round(player.health))
	var alive := get_tree().get_nodes_in_group("zombies").size()
	_count_label.text = "ZOMBIES  %d    KILLS  %d" % [alive, player.kills]
	if _died_label:
		_died_label.visible = player.dying
	if _crosshair:
		_crosshair.visible = not Boot.map_open and not player.chat_controls_locked
		# First-person sights replace the hip reticle; the separate hit HUD remains active.
		_crosshair.modulate.a = 0.0 if player.camera_rig.is_first_person_sight_active() else 1.0
	if _weapon_label:
		var held := String(player.weapon)
		if held == "ak":
			_weapon_label.text = "AK-47 PREVIEW"
		elif held == "m4":
			_weapon_label.text = "M4 PREVIEW"
		elif held == "scar":
			_weapon_label.text = "SCAR PREVIEW"
		elif held == "tavor":
			_weapon_label.text = "TAVOR PREVIEW"
		elif held == "rattler":
			_weapon_label.text = "RATTLER PREVIEW"
		elif held == "uzi":
			_weapon_label.text = "UZI PREVIEW"
		elif held == "rpg":
			_weapon_label.text = "RPG PREVIEW"
		elif held == "glock":
			_weapon_label.text = "GLOCK PREVIEW"
		elif held == "mpx":
			_weapon_label.text = "MPX PREVIEW"
		elif held == "m18":
			_weapon_label.text = "M18 PREVIEW"
		elif held == "hti":
			_weapon_label.text = "HTI PREVIEW"
		elif held == "m99":
			_weapon_label.text = "M99 PREVIEW"
		elif held == "xm500":
			_weapon_label.text = "XM500 PREVIEW"
		elif held == "svch":
			_weapon_label.text = "SVCH PREVIEW"
		elif held == "ballista":
			_weapon_label.text = "BALLISTA PREVIEW"
		elif held == "bolt":
			_weapon_label.text = "BOLT ACTION PREVIEW"
		elif held == "lmg_tan":
			_weapon_label.text = "TAN LMG PREVIEW"
		elif held == "lmg_black":
			_weapon_label.text = "BLACK LMG PREVIEW"
		elif held == "mossberg":
			_weapon_label.text = "MOSSBERG PREVIEW"
		elif held == "gauge12":
			_weapon_label.text = "12 GAUGE PREVIEW"
		elif held == "mac1014":
			_weapon_label.text = "MAC 1014 PREVIEW"
		elif held == "sawed_off":
			_weapon_label.text = "SAWED-OFF PREVIEW"
		elif held == "chainsaw":
			_weapon_label.text = "CHAINSAW PREVIEW"
		elif held == "deagle":
			_weapon_label.text = "DESERT EAGLE PREVIEW"
		elif held == "cal50":
			_weapon_label.text = ".50 CAL PREVIEW"
		elif held != "":
			_weapon_label.text = String(Weapons.spec(held).get("label", held)) + " PREVIEW"
		else:
			_weapon_label.text = "UNARMED"
		_weapon_label.visible = not Boot.map_open
	if _ammo_label:
		var ammo := ""
		if player.has_method("ammo_text"):
			ammo = String(player.ammo_text())
		_ammo_label.text = ammo
		_ammo_label.visible = ammo != "" and not Boot.map_open
	if _hit_marker:
		_hit_marker.visible = float(player.hit_marker) > 0.0 and not Boot.map_open
		_hit_marker.modulate = player.hit_marker_tint
	if _action_hint:
		_action_hint.text = "WHEEL SWITCH    FIRE    R RELOAD" if String(player.weapon) != "" else "WHEEL SWITCH    SWING"
		if Net.using_dedicated:
			var hint := _camp_hint()
			if hint != "":
				_action_hint.text = hint
		_action_hint.visible = not Boot.map_open


func _spawn_zombies(p: CharacterBody3D) -> void:
	var spots: Array[Vector3] = [
		Vector3(0.04, 0.995, -0.08),
		Vector3(-0.07, 0.994, -0.06),
		Vector3(0.03, 0.993, 0.09),
	]
	for i in 96:
		var y := 1.0 - (float(i) / 95.0) * 2.0
		var r := sqrt(max(0.0, 1.0 - y * y))
		var theta := PI * (3.0 - sqrt(5.0)) * float(i) + 0.6
		var dir := Vector3(cos(theta) * r, y, sin(theta) * r)
		if dir.y > 0.96:
			continue
		spots.append(dir)
	for i in spots.size():
		var z := CharacterBody3D.new()
		z.name = "Zombie%d" % i
		z.set_script(load("res://scripts/zombie.gd"))
		z.position = spots[i].normalized() * (Boot.PLANET_RADIUS + 0.05)
		add_child(z)
		z.player = p


func _build_world_chat() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 9
	add_child(layer)
	_chat_hint = Label.new()
	HUD_PREFS.contrast_label(_chat_hint)
	_chat_hint.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	_chat_hint.text = "T  CHAT"
	_chat_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_chat_hint.add_theme_font_size_override("font_size", 16)
	_chat_hint.add_theme_color_override("font_shadow_color", Color.BLACK)
	_chat_hint.add_theme_constant_override("shadow_offset_y", 2)
	_chat_hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_chat_hint.offset_left = -165
	_chat_hint.offset_right = -48
	_chat_hint.offset_top = -132
	_chat_hint.offset_bottom = -104
	_chat_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chat_hint.hide()
	layer.add_child(_chat_hint)
	_world_chat = preload("res://scripts/lobby_party.gd").new()
	_world_chat.in_world = true
	layer.add_child(_world_chat)
	_world_chat.dismissed.connect(func(_was_chat: bool) -> void:
		player.chat_controls_locked = false
		Input.mouse_mode = _chat_previous_mouse
	)


func _input(event: InputEvent) -> void:
	if Boot.map_open or (_world_chat and _world_chat.visible):
		Controller.consume_gameplay_button(event)
	var back := event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back")
	if _world_chat and _world_chat.visible:
		if back:
			_world_chat.dismiss()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pad_context"):
		_set_map_open(not Boot.map_open)
		get_viewport().set_input_as_handled()
	elif Boot.map_open and back:
		_set_map_open(false)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _world_chat and _world_chat.visible:
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_T:
		if _world_chat and _world_chat.active and not Boot.map_open:
			_chat_previous_mouse = Input.mouse_mode
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			player.chat_controls_locked = true
			_world_chat.open_chat()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_TAB:
		_set_map_open(not Boot.map_open)
		get_viewport().set_input_as_handled()
	elif Net.using_dedicated and event.is_action_pressed("interact"):
		_try_camp_interact()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") and Boot.map_open:
		_set_map_open(false)
		get_viewport().set_input_as_handled()


func _set_map_open(open: bool) -> void:
	Boot.map_open = open
	if _full_map:
		_full_map.visible = open
	if _corner_map:
		_corner_map.visible = not open
	if _map_hint:
		_map_hint.visible = not open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED


func _build_minimap() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	var map := Control.new()
	map.set_script(load("res://scripts/minimap.gd"))
	map.play_root = self
	_map_hud = HUD_PREFS.anchored_group(layer, Control.PRESET_TOP_RIGHT, Vector2(-24, 24))
	_map_hud.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	map.position = Vector2(-220, 0)
	_map_hud.add_child(map)
	_corner_map = map
	var hint := Label.new()
	hint.text = "%s  MAP" % Settings.pad_binding_label("pad_context", Settings.values).to_upper() if not Input.get_connected_joypads().is_empty() else "TAB  MAP"
	_map_hint = hint
	hint.position = Vector2(-220, 224)
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color.WHITE)
	HUD_PREFS.contrast_label(hint)
	_map_hud.add_child(hint)

	_full_map = Control.new()
	_full_map.set_script(load("res://scripts/full_map.gd"))
	_full_map.play_root = self
	_full_map.visible = false
	_full_map.size = Vector2(1600, 900)
	layer.add_child(_full_map)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	_hurt_screen = ColorRect.new()
	_hurt_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hurt_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hurt_screen.color = Color(0.92, 0.12, 0.16, 0.0)
	_hurt_screen.visible = false
	layer.add_child(_hurt_screen)

	_died_label = Label.new()
	_died_label.text = "You died"
	_died_label.visible = false
	_died_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_died_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_died_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_died_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_died_label.add_theme_font_size_override("font_size", 72)
	_died_label.add_theme_color_override("font_color", Color.WHITE)
	layer.add_child(_died_label)

	_crosshair = Control.new()
	_crosshair.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.offset_left = -18
	_crosshair.offset_top = -18
	_crosshair.offset_right = 18
	_crosshair.offset_bottom = 18
	_crosshair.pivot_offset = Vector2(18, 18)
	layer.add_child(_crosshair)
	_crosshair_bar(Vector2(16, 0), Vector2(4, 12))
	_crosshair_bar(Vector2(0, 16), Vector2(12, 4))
	_crosshair_bar(Vector2(16, 24), Vector2(4, 12))
	_crosshair_bar(Vector2(24, 16), Vector2(12, 4))

	_hud_left = HUD_PREFS.anchored_group(layer, Control.PRESET_BOTTOM_LEFT, Vector2(36, -24))
	_hud_right = HUD_PREFS.anchored_group(layer, Control.PRESET_BOTTOM_RIGHT, Vector2(-36, -24))
	_health_label = Label.new()
	_health_label.position = Vector2(0, -116)
	_health_label.add_theme_font_size_override("font_size", 20)
	_health_label.add_theme_color_override("font_color", Color.WHITE)
	_hud_left.add_child(_health_label)

	var bar_bg := ColorRect.new()
	bar_bg.position = Vector2(0, -84)
	bar_bg.size = Vector2(280, 18)
	bar_bg.color = Color(0.08, 0.05, 0.06, 0.85)
	_hud_left.add_child(bar_bg)

	_health_fill = ColorRect.new()
	_health_fill.position = Vector2(0, -84)
	_health_fill.size = Vector2(280, 18)
	_health_fill.color = Color("F56B1A")
	_hud_left.add_child(_health_fill)

	_count_label = Label.new()
	_count_label.position = Vector2(0, -56)
	_count_label.add_theme_font_size_override("font_size", 18)
	_count_label.add_theme_color_override("font_color", Color.WHITE)
	_hud_left.add_child(_count_label)

	_action_hint = Label.new()
	_action_hint.text = "LEFT CLICK  -  SWING"
	_action_hint.position = Vector2(-400, -56)
	_action_hint.size.x = 400
	_action_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_action_hint.add_theme_font_size_override("font_size", 16)
	_action_hint.add_theme_color_override("font_color", Color.WHITE)
	_hud_right.add_child(_action_hint)

	_weapon_label = Label.new()
	_weapon_label.text = "UNARMED"
	_weapon_label.position = Vector2(0, -28)
	_weapon_label.add_theme_font_size_override("font_size", 16)
	_weapon_label.add_theme_color_override("font_color", Color.WHITE)
	_hud_left.add_child(_weapon_label)

	_ammo_label = Label.new()
	_ammo_label.text = ""
	_ammo_label.position = Vector2(-280, -28)
	_ammo_label.size.x = 280
	_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo_label.add_theme_font_size_override("font_size", 22)
	_ammo_label.add_theme_color_override("font_color", Color.WHITE)
	_ammo_label.visible = false
	_hud_right.add_child(_ammo_label)

	_hit_marker = Control.new()
	_hit_marker.set_anchors_preset(Control.PRESET_CENTER)
	_hit_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit_marker.offset_left = -16
	_hit_marker.offset_top = -16
	_hit_marker.offset_right = 16
	_hit_marker.offset_bottom = 16
	_hit_marker.visible = false
	layer.add_child(_hit_marker)
	_hit_mark_bar(Vector2(4, 4), Vector2(8, 3), 0.7)
	_hit_mark_bar(Vector2(20, 4), Vector2(8, 3), -0.7)
	_hit_mark_bar(Vector2(4, 25), Vector2(8, 3), -0.7)
	_hit_mark_bar(Vector2(20, 25), Vector2(8, 3), 0.7)
	Settings.changed.connect(_apply_hud_settings)
	_apply_hud_settings()


func _apply_hud_settings() -> void:
	var size_factor := HUD_PREFS.hud_scale()
	for group: Control in [_hud_left, _hud_right, _map_hud, _net_label, _chat_hint]:
		if is_instance_valid(group):
			group.scale = Vector2.ONE * size_factor
	_crosshair.scale = Vector2.ONE * HUD_PREFS.reticle_scale()
	for bar in _reticle_ink:
		bar.color = HUD_PREFS.reticle_color()
	for label: Label in [_health_label, _count_label, _action_hint, _weapon_label, _ammo_label, _died_label, _net_label, _chat_hint, _map_hint]:
		HUD_PREFS.contrast_label(label)


func _hit_mark_bar(pos: Vector2, size: Vector2, angle: float) -> void:
	var bar := ColorRect.new()
	bar.position = pos
	bar.size = size
	bar.pivot_offset = size * 0.5
	bar.rotation = angle
	bar.color = Color.WHITE
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit_marker.add_child(bar)


func _crosshair_bar(pos: Vector2, size: Vector2) -> void:
	var outline := ColorRect.new()
	outline.position = pos - Vector2(1, 1)
	outline.size = size + Vector2(2, 2)
	outline.color = Color(0.08, 0.05, 0.06, 0.9)
	outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.add_child(outline)
	var bar := ColorRect.new()
	bar.position = pos
	bar.size = size
	bar.color = Color.WHITE
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.add_child(bar)
	_reticle_ink.append(bar)


# Automated check used by the builders: moves, picks a gun and fires, then saves screenshots.
func _start_drive() -> void:
	_drive_t = 0.0


func _drive_tick(delta: float) -> void:
	_drive_t += delta
	var t := _drive_t
	if Net.label != "b":
		if t > 1.0 and t < 1.1:
			player.equip_weapon("m4")
		if t > 2.0 and t < 3.6:
			Input.action_press("move_left")
		else:
			Input.action_release("move_left")
		if t > 4.2 and t < 4.3:
			Input.action_press("attack")
		if t > 4.45:
			Input.action_release("attack")
		if t > 5.2 and t < 6.4:
			Input.action_press("move_back")
		else:
			Input.action_release("move_back")
	else:
		if t > 1.0 and t < 1.1:
			player.equip_weapon("glock")
		if t > 2.0 and t < 3.4:
			Input.action_press("move_right")
		else:
			Input.action_release("move_right")
		if t > 4.8 and t < 4.9:
			Input.action_press("attack")
		if t > 4.95:
			Input.action_release("attack")


func _auto_shots() -> void:
	var marks := [1.5, 3.8, 4.32, 5.0, 7.0]
	if _shots_taken >= marks.size():
		if _shot_t > 8.0:
			get_tree().quit()
		return
	if _shot_t >= marks[_shots_taken]:
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var name := "%s-%d.png" % [Net.label if Net.label != "" else "solo", _shots_taken]
		img.save_png(Net.shot_dir.path_join(name))
		_shots_taken += 1


func _build_camp() -> void:
	var camp := Node3D.new()
	camp.name = "Camp"
	add_child(camp)
	_camp_supply = StaticBody3D.new()
	_camp_supply.name = "SupplyTable"
	_camp_supply.position = WorldNet.supply_point()
	camp.add_child(_camp_supply)
	Boot.align_to_up(_camp_supply, Boot.surface_up(_camp_supply.position))
	var top := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.6, 0.12, 0.8)
	top.mesh = box
	top.material_override = Boot.matte(Color("C9843A"))
	top.position = Vector3(0.0, 0.86, 0.0)
	_camp_supply.add_child(top)
	for x in [-0.68, 0.68]:
		for z in [-0.28, 0.28]:
			var leg := MeshInstance3D.new()
			var leg_mesh := BoxMesh.new()
			leg_mesh.size = Vector3(0.1, 0.8, 0.1)
			leg.mesh = leg_mesh
			leg.material_override = Boot.matte(Color("7B4742"))
			leg.position = Vector3(float(x), 0.4, float(z))
			_camp_supply.add_child(leg)
	var shape := CollisionShape3D.new()
	var body := BoxShape3D.new()
	body.size = Vector3(1.6, 0.9, 0.8)
	shape.shape = body
	shape.position = Vector3(0.0, 0.45, 0.0)
	_camp_supply.add_child(shape)
	_add_street_markers(camp)
	var fire := MeshInstance3D.new()
	var pit := CylinderMesh.new()
	pit.top_radius = 0.55
	pit.bottom_radius = 0.7
	pit.height = 0.28
	fire.mesh = pit
	fire.material_override = Boot.matte(Color("912A0B"))
	fire.position = WorldNet.spawn_point(0)
	camp.add_child(fire)
	Boot.align_to_up(fire, Boot.surface_up(fire.position))


func _add_street_markers(camp: Node3D) -> void:
	var origin := WorldNet.spawn_point(0)
	var up := Boot.surface_up(origin)
	var east := up.cross(Vector3.FORWARD)
	if east.length() < 0.001:
		east = up.cross(Vector3.RIGHT)
	east = east.normalized()
	var north := east.cross(up).normalized()
	for i in 8:
		var along := WorldNet.CAMP_RADIUS + 4.0 + float(i) * 5.0
		for side in [-1.0, 1.0]:
			var at: Vector3 = (origin + north * along + east * float(side) * 5.4).normalized() * (Boot.PLANET_RADIUS + 0.05)
			var post := MeshInstance3D.new()
			var mesh := BoxMesh.new()
			mesh.size = Vector3(0.18, 1.4, 0.18)
			post.mesh = mesh
			post.material_override = Boot.matte(Color("D44E12"))
			post.position = at
			camp.add_child(post)
			Boot.align_to_up(post, Boot.surface_up(at))


func _on_world_snapshot(data: Dictionary) -> void:
	var you = data.get("you", {})
	if typeof(you) == TYPE_DICTIONARY and player:
		player.health = float(you.get("hp", player.health))
		player.kills = int(you.get("kills", player.kills))
		var downed := bool(you.get("dn", false))
		if downed and not player.dying:
			player.take_damage(player.health)
		elif not downed and player.dying:
			player.revive(player.health)
	var seen_players := {}
	var rows = data.get("players", [])
	if typeof(rows) == TYPE_ARRAY:
		for row in rows:
			if typeof(row) != TYPE_DICTIONARY:
				continue
			var id := int(row.get("id", 0))
			if id == Net.local_id:
				continue
			seen_players[id] = true
			var remote := _remote_for(id)
			remote.push_state(row)
			if Net.peer_names.has(id):
				remote.set_tag(String(Net.peer_names[id]), Color("FFF4D6"))
	for id in remotes.keys():
		if not seen_players.has(id) and not Net.peers.has(id):
			remotes[id].queue_free()
			remotes.erase(id)
	_sync_server_zombies(data.get("zombies", []))
	_update_net_label()


func _sync_server_zombies(rows) -> void:
	if typeof(rows) != TYPE_ARRAY:
		return
	var seen := {}
	for row in rows:
		if typeof(row) != TYPE_DICTIONARY:
			continue
		var id := int(row.get("id", -1))
		seen[id] = true
		var z: CharacterBody3D = _server_zombies.get(id)
		if z == null or not is_instance_valid(z):
			z = CharacterBody3D.new()
			z.name = "Zombie%d" % id
			z.set_script(load("res://scripts/zombie.gd"))
			z.replica = true
			z.player = player
			add_child(z)
			z.global_position = WorldNet.vec3(row.get("p"))
			_server_zombies[id] = z
		z.target_position = WorldNet.vec3(row.get("p"))
		z.target_speed = float(row.get("s", 0.0))
		if bool(row.get("cr", false)) and not z.crawling:
			z.set_crawling()
		if bool(row.get("dead", false)) and not z.dead:
			z.take_hit(99.0, 0)
		elif not bool(row.get("dead", false)) and z.dead:
			z.queue_free()
			_server_zombies.erase(id)
	for id in _server_zombies.keys():
		if not seen.has(id):
			if is_instance_valid(_server_zombies[id]):
				_server_zombies[id].queue_free()
			_server_zombies.erase(id)


func _on_world_event(data: Dictionary) -> void:
	var op := String(data.get("op", ""))
	match op:
		"welcome":
			if player and data.has("spawn"):
				player.global_position = WorldNet.vec3(data.get("spawn"))
				player.spawn_point = player.global_position
		"hurt":
			if player:
				player.health = float(data.get("health", player.health))
				player.hurt_flash = 0.25
		"health", "supply":
			if player:
				player.health = float(data.get("health", player.health))
				if op == "supply":
					player.resupply_world_ammo()
		"downed":
			var id := int(data.get("id", 0))
			if id == Net.local_id and player and not player.dying:
				player.take_damage(player.health)
		"revived":
			var id := int(data.get("id", 0))
			if id == Net.local_id and player:
				player.revive(float(data.get("health", 40.0)))
		"respawn":
			if player:
				player.revive(float(data.get("health", 100.0)))
				player.global_position = WorldNet.vec3(data.get("p"))
				player.spawn_point = WorldNet.spawn_point(Net.slot)
		"correct":
			if player:
				player.global_position = WorldNet.vec3(data.get("p"))
		"zhit":
			var zid := int(data.get("id", -1))
			if _server_zombies.has(zid) and is_instance_valid(_server_zombies[zid]):
				_server_zombies[zid].show_hit(int(data.get("zone", 0)))
		"kill":
			if player:
				player.kills = int(data.get("kills", player.kills))
				player.confirm_kill()


func _camp_hint() -> String:
	if player == null:
		return ""
	if _downed_friend_near() > 0:
		return "HOLD E    REVIVE"
	if _camp_supply and WorldNet.surface_gap(player.global_position, _camp_supply.global_position) <= WorldNet.SUPPLY_RANGE:
		return "E    SUPPLY TABLE"
	if WorldNet.in_safe_zone(player.global_position):
		return "CAMP    SAFE ZONE"
	return ""


func _downed_friend_near() -> int:
	if player == null or player.dying:
		return 0
	for id in remotes.keys():
		var remote: Node3D = remotes[id]
		if not is_instance_valid(remote):
			continue
		if remote._buf.is_empty():
			continue
		if remote._buf[-1].get("dn", false) != true:
			continue
		if WorldNet.surface_gap(player.global_position, remote.global_position) <= WorldNet.REVIVE_RANGE:
			return int(id)
	return 0


func _tick_camp_actions(delta: float) -> void:
	if player == null or player.dying:
		_revive_hold = 0.0
		_revive_target = 0
		return
	var friend := _downed_friend_near()
	if friend > 0 and Input.is_action_pressed("interact"):
		if _revive_target != friend:
			_revive_target = friend
			_revive_hold = 0.0
		_revive_hold += delta
		if _revive_hold >= WorldNet.REVIVE_TIME:
			Net.send({"op": "revive", "id": friend})
			_revive_hold = 0.0
	else:
		_revive_hold = 0.0
		_revive_target = 0


func _try_camp_interact() -> void:
	if player == null or player.dying:
		return
	if _downed_friend_near() > 0:
		return
	if _camp_supply and WorldNet.surface_gap(player.global_position, _camp_supply.global_position) <= WorldNet.SUPPLY_RANGE:
		Net.send({"op": "supply"})
		player.resupply_world_ammo()

