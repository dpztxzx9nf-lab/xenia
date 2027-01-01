extends Node3D

const Beat := preload("res://scripts/beat.gd")
const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const Backing := preload("res://scripts/hud_backing.gd")
const HUD_PREFS = preload("res://scripts/hud_preferences.gd")
var _beat := Beat.new(1.0 / 60.0)
var _hud_left: Control
var _hud_right: Control
var _map_hud: Control
const DYNAMIC_RETICLE := preload("res://scripts/dynamic_reticle.gd")

var player: CharacterBody3D
var _health_fill: ColorRect
var _health_label: Label
var _plate_label: Label
var _plate_fill: ColorRect
var _count_label: Label
var _full_map: Control
var _corner_map: Control
var _map_hint: Label
var _died_label: Label
var _crosshair: Control
var _weapon_label: Label
var _ammo_label: Label
var _action_hint: Label
var _kick_key := "V"
var _world_chat: Control
var _chat_hint: Label
var _chat_told := 0.0
var _chat_previous_mouse: Input.MouseMode = Boot.gameplay_mouse_mode()

# Online play
var remotes: Dictionary = {}
# The globe's collision mesh pinches at the north pole (0, R, 0): a player there
# cannot walk, and a player placed nearby gets dragged back to the pole. Spawn a
# short way off the pole, where walking and standing apart both work.
const CHAT_HINT_FOR := 12.0  # Seconds after going online.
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
	Joining.hold_player(player)
	add_child(player)
	player.spawn_point = player.position
	player.up_direction = Boot.surface_up(player.position)
	Boot.align_to_up(player, player.up_direction)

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


func _initial_spawn() -> Vector3:
	return (Net.mmo_spawn_dir if Net.mmo_spawn_dir != Vector3.ZERO else SPAWN_DIR) * (Boot.PLANET_RADIUS + 0.05)


func _make_world() -> void:
	var world := Node3D.new()
	world.set_script(load("res://scripts/globe.gd"))
	add_child(world)


func _setup_online() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_net_label = Label.new()
	HUD_PREFS.contrast_label(_net_label, 0)
	_net_label.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	_net_label.position = Vector2(24, 64)
	_net_label.add_theme_font_size_override("font_size", 16)
	_net_label.add_theme_color_override("font_color", Glass.SOFT)
	Glass.soften(_net_label)
	layer.add_child(_net_label)
	_update_net_label()
	if not Net.is_online():
		return
	Net.message.connect(_on_net_message)
	Net.peer_left.connect(_on_peer_left)
	player.net_shot.connect(_on_local_shot)
	player.net_swing.connect(_on_local_swing)
	player.net_kick.connect(_on_local_kick)
	# Later arrivals start a few steps to the side so players do not stand in one spot.
	if Net.slot > 0 and Net.mmo_spawn_dir == Vector3.ZERO:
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
	player.reset_physics_interpolation()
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
	Net.send({"t": "hello", "look": _look()})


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
		_net_label.text = "Solo"
	elif remotes.is_empty():
		_net_label.text = "Online world   ·   no friend yet"
	elif remotes.size() == 1:
		_net_label.text = "Online world   ·   1 friend"
	else:
		_net_label.text = "Online world   ·   %d friends" % remotes.size()


func _remote_for(id: int) -> Node3D:
	if remotes.has(id) and is_instance_valid(remotes[id]):
		return remotes[id]
	var r := Node3D.new()
	r.name = "Friend%d" % id
	r.set_script(load("res://scripts/remote_player.gd"))
	add_child(r)
	r.global_position = player.global_position + Vector3(0.0, -50.0, 0.0)
	remotes[id] = r
	if get("zone") is Node3D and get("zone").has_method("is_underground"):
		var breath: CPUParticles3D = load("res://scripts/survival/breath.gd").new()
		breath.setup(r, get("zone"))
		r.add_child(breath)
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


func _on_local_shot(from: Vector3, ends: Array) -> void:
	if not Net.is_online():
		return
	var packed: Array = []
	for e in ends.slice(0, 12):
		var v: Vector3 = e
		packed.append([snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)])
	var shot := {"t": "shot", "from": [snappedf(from.x, 0.01), snappedf(from.y, 0.01), snappedf(from.z, 0.01)], "ends": packed}
	if WeaponBuild.suppressed(player.weapon):
		shot["q"] = 1
	if player.shot_hush < 1.0:
		shot["sb"] = 1  # Slower than sound, see ammo_types.gd.
	Net.send(shot)


func _on_local_swing() -> void:
	if Net.is_online():
		Net.send({"t": "shot", "swing": true, "hv": 1} if player.brawl.smashing else {"t": "shot", "swing": true})


## A game from before the kick shows it as a swing.
func _on_local_kick() -> void:
	if Net.is_online():
		Net.send({"t": "shot", "swing": true, "kick": true})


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
	if _net_acc >= 1.0 / 15.0:
		_net_acc = 0.0
		var st: Dictionary = player.net_state()
		st["t"] = "state"
		_add_to_state(st)
		Net.send(st)


## For a mode that has something more to tell the others.
func _add_to_state(_st: Dictionary) -> void:
	pass


func _process(_delta: float) -> void:
	if player == null:
		return
	_online_tick(_delta)
	if _world_chat:
		_world_chat.active = Account.signed_in and Net.is_online()
		if not _world_chat.active and _world_chat.visible:
			_world_chat.dismiss()
		_chat_told = _chat_told + _delta if _world_chat.active else 0.0
		_chat_hint.visible = _world_chat.active and _chat_told < CHAT_HINT_FOR and not Boot.map_open and not _world_chat.visible
	if _crosshair:
		# A screen with a view of its own has nothing to aim at.
		_crosshair.visible = not Boot.map_open and not player.chat_controls_locked and not (player.overlay_locked and not player.camera_rig.visible)
		# First-person sights replace the hip reticle; the separate hit HUD remains active.
		_crosshair.modulate.a = 0.0 if _crosshair.ads_hidden() else 1.0
	if _beat.due(_delta) > 0.0:
		_paint_hud()


## Written once in full: every other text would lay the label out anew.
func _paint_hud() -> void:
	var ratio: float = clamp(player.health / player.max_health, 0.0, 1.0)
	_health_fill.size.x = 280.0 * ratio
	_health_fill.color = Color("E11851") if player.hurt_flash > 0.0 and not HUD_PREFS.reduced_flashes() else Color("F56B1A")
	_health_label.text = "HEALTH  %d" % int(round(player.health)) if player.world_shield <= 0.5 else "HEALTH  %d    SHIELD  %d" % [int(round(player.health)), int(round(player.world_shield))]
	_plate_label.visible = player.armor > 0.0
	_plate_label.text = "ARMOR  %d" % ceili(player.armor)
	_plate_fill.visible = player.armor > 0.0
	_plate_fill.size.x = 280.0 * clampf(player.armor / player.MAX_ARMOR, 0.0, 1.0)
	var alive := get_tree().get_nodes_in_group("zombies").size()
	_count_label.text = "ZOMBIES  %d    KILLS  %d" % [alive, player.kills]
	if _died_label:
		_died_label.visible = player.dying
	if _weapon_label:
		var held := String(player.weapon)
		var words := ""
		if held == "ak":
			words = "AK-47 PREVIEW"
		elif held == "m4":
			words = "M4 PREVIEW"
		elif held == "scar":
			words = "SCAR PREVIEW"
		elif held == "rattler":
			words = "RATTLER PREVIEW"
		elif held == "uzi":
			words = "UZI PREVIEW"
		elif held == "rpg":
			words = "RPG PREVIEW"
		elif held == "glock":
			words = "GLOCK PREVIEW"
		elif held == "mpx":
			words = "MPX PREVIEW"
		elif held == "svch":
			words = "SVCH PREVIEW"
		elif held == "bolt":
			words = "BOLT ACTION PREVIEW"
		elif held == "lmg_tan":
			words = "LMG PREVIEW"
		elif held == "mossberg":
			words = "MOSSBERG PREVIEW"
		elif held == "mac1014":
			words = "MAC 1014 PREVIEW"
		elif held == "sawed_off":
			words = "SAWED-OFF PREVIEW"
		elif held == "chainsaw":
			words = "CHAINSAW PREVIEW"
		elif held == "deagle":
			words = "DESERT EAGLE PREVIEW"
		elif held == "cal50":
			words = ".50 CAL PREVIEW"
		elif held != "":
			words = String(Weapons.spec(held).get("label", held)) + " PREVIEW"
		else:
			words = "UNARMED"
		if player.has_method("loot_rarity_of") and held != "":
			var tier: int = player.loot_rarity_of(held)
			if tier > 0:
				words += "  [%s]" % player.LootRarity.tier_name(tier)
				_tint_weapon(player.LootRarity.color_of(tier))
			else:
				_tint_weapon(Color.WHITE)
		_weapon_label.text = words
		_weapon_label.visible = not Boot.map_open
	if _ammo_label:
		var ammo := ""
		if player.has_method("ammo_text"):
			ammo = String(player.ammo_text())
		_ammo_label.text = ammo
		_ammo_label.visible = ammo != "" and not Boot.map_open
	if _action_hint:
		var swings: bool = String(player.weapon) == "" or Weapons.is_melee(player.weapon)
		var does := "TAP SWING    HOLD SMASH" if player.weapon != "" and swings else ("SWING" if swings else "FIRE    R RELOAD")
		_action_hint.text = "WHEEL SWITCH    %s    %s KICK" % [does, _kick_key]
		_action_hint.visible = not Boot.map_open


## Setting a theme colour lays the label out again, even when it is the one it has.
func _tint_weapon(tint: Color) -> void:
	if _weapon_label.get_theme_color("font_color") != tint:
		_weapon_label.add_theme_color_override("font_color", tint)


## What this player is holding, here or in their own game.
func _weapon_of(id: int) -> String:
	if id == Net.local_id:
		return String(player.weapon)
	var other: Node = remotes.get(id)
	return String(other.get("_weapon")) if other else ""


func _spawn_zombies(_p: CharacterBody3D) -> void:
	pass # Each mode brings its own zombies.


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
	if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_M or event.keycode == KEY_M) and not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed or event.shift_pressed):
		_set_map_open(not Boot.map_open)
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
	if _net_label:
		_net_label.visible = not open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Boot.gameplay_mouse_mode()


func _name_map_key() -> void:
	_map_hint.text = "%s  MAP" % Settings.pad_binding_label("pad_context", Settings.values).to_upper() if Controller.in_hand() else "M  MAP"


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
	_map_hint = hint
	_name_map_key()
	Controller.hand_changed.connect(_name_map_key)
	# At the end of the line with the name of the region.
	hint.size = Vector2(80, 22)
	hint.position = Vector2(-88, 198)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", preload("res://scripts/hud/ui_kit.gd").AMBER)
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

	_died_label = Label.new()
	_died_label.text = "YOU DIED"
	_died_label.visible = false
	_died_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_died_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_died_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_died_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_died_label.add_theme_font_size_override("font_size", 32)
	_died_label.add_theme_color_override("font_color", UiKit.INK)
	_died_label.offset_bottom = -300.0  # Over the body, not on it.
	layer.add_child(_died_label)
	Backing.behind([_died_label], false, Vector2(26, 12))

	_crosshair = DYNAMIC_RETICLE.new()
	_crosshair.player = player
	layer.add_child(_crosshair)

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

	# Only while there is any: a blue strip along the top of the health bar.
	_plate_fill = ColorRect.new()
	_plate_fill.position = Vector2(0, -84)
	_plate_fill.size = Vector2(280, 6)
	_plate_fill.color = Color("35B6FF")
	_plate_fill.visible = false
	_hud_left.add_child(_plate_fill)
	_plate_label = Label.new()
	_plate_label.position = Vector2(130, -116)
	_plate_label.size.x = 150
	_plate_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_plate_label.add_theme_font_size_override("font_size", 20)
	_plate_label.add_theme_color_override("font_color", Color("8AD6FF"))
	_plate_label.visible = false
	_hud_left.add_child(_plate_label)

	_count_label = Label.new()
	_count_label.position = Vector2(0, -56)
	_count_label.add_theme_font_size_override("font_size", 18)
	_count_label.add_theme_color_override("font_color", Color.WHITE)
	_hud_left.add_child(_count_label)

	_action_hint = Label.new()
	_action_hint.text = "LEFT CLICK  -  SWING"
	_action_hint.position = Vector2(-640, -56)
	_action_hint.size.x = 640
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

	var combat := preload("res://scripts/combat_hud.gd").new(player)
	layer.add_child(combat)
	add_child(preload("res://scripts/hurt_edge.gd").new(player, combat))
	layer.add_child(preload("res://scripts/stamina_bar.gd").new(player))
	Settings.changed.connect(_apply_hud_settings)
	_apply_hud_settings()


func _apply_hud_settings() -> void:
	_kick_key = Settings.binding_label("kick", Settings.values).to_upper()
	var size_factor := HUD_PREFS.hud_scale()
	for group: Control in [_hud_left, _hud_right, _map_hud, _net_label, _chat_hint]:
		if is_instance_valid(group):
			group.scale = Vector2.ONE * size_factor
	# Over everything about the weapon, at any size.
	if is_instance_valid(_chat_hint):
		_chat_hint.pivot_offset = Vector2(117, 28)
		_chat_hint.offset_top = -64 - 190 * size_factor
		_chat_hint.offset_bottom = -36 - 190 * size_factor
	for label: Label in [_health_label, _plate_label, _count_label, _action_hint, _weapon_label, _ammo_label, _died_label, _net_label, _chat_hint, _map_hint]:
		HUD_PREFS.contrast_label(label)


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
