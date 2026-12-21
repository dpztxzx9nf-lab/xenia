extends "res://scripts/play.gd"

# The owner of a code is the only peer that simulates zombies and runs rounds.
# The existing relay only routes room messages; it does not run this mode.
const ARENA_Y := Boot.PLANET_RADIUS
# At this elevation the default margin is smaller than a float position step.
const ARENA_COLLISION_MARGIN := 0.006
const MAX_ACTIVE := 18
const SPAWN_INTERVAL := 0.45
const BREAK_TIME := 4.0
const SPAWNS: Array[Vector2] = [
	Vector2(-15, -12), Vector2(-5, -14), Vector2(6, -14), Vector2(15, -11),
	Vector2(-15, 11), Vector2(-6, 14), Vector2(5, 14), Vector2(15, 11),
]
const PARTICIPANT_SPAWN: Array[Vector2] = [
	Vector2(-2.0, 3.0), Vector2(2.0, 3.0), Vector2(-5.0, 2.0), Vector2(5.0, 2.0),
	Vector2(-2.0, -2.0), Vector2(2.0, -2.0), Vector2(-5.0, -3.0), Vector2(5.0, -3.0),
]

var is_host := false
var round_number := 0
var zombies_left := 0
var match_kills := 0
var phase := "waiting"
var _host_id := 0
var _run := 0
var _next_zombie_id := 1
var _remaining_to_spawn := 0
var _wave_timer := 0.0
var _spawn_timer := 0.0
var _snapshot_clock := 0.0
var _since_host_update := 0.0
var _received_snapshot := false
var _qa_start_delay := 2.0
var _zombies: Dictionary = {}
var _life: Dictionary = {}
var _last_hit_seq: Dictionary = {}
var _hit_window: Dictionary = {}
var _hit_seq := 0
var _pause_requested := false
var _menu: PanelContainer
var _menu_title: Label
var _menu_detail: Label
var _start_button: Button
var _copy_button: Button
var _resume_button: Button
var _back_button: Button
var _round_label: Label
var _phase_label: Label


func _ready() -> void:
	is_host = not Net.is_online() or Net.private_intent == "host"
	if is_host:
		_host_id = Net.local_id
	elif not Net.peers.is_empty():
		var ids := Net.peers.keys()
		ids.sort()
		_host_id = int(ids[0])
	super._ready()
	# The depot uses a flat floor, not the open world's radial ground.
	player.flat_ground = true
	player.safe_margin = ARENA_COLLISION_MARGIN
	player.manual_respawn = true
	player.match_hit = _local_hit
	player.equip_weapon("m4")
	player.resupply_match_ammo()
	_life[Net.local_id] = player.MAX_HEALTH
	_build_match_ui()
	_refresh_match_ui()


func _initial_spawn() -> Vector3:
	var at: Vector2 = PARTICIPANT_SPAWN[clampi(Net.slot, 0, PARTICIPANT_SPAWN.size() - 1)]
	return Vector3(at.x, ARENA_Y + 0.05, at.y)


func _spawn_zombies(_p: CharacterBody3D) -> void:
	pass # Private waves spawn their own enemies, never the open world population.


func _place_offset() -> void:
	pass # _initial_spawn already separates private players on the flat arena.


func _build_minimap() -> void:
	pass # This is a small arena, not the globe.


func _make_world() -> void:
	var dock := Node3D.new()
	dock.name = "Depot"
	add_child(dock)
	dock.position.y = ARENA_Y
	var env := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color("394c5c")
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("c2d5e7")
	settings.ambient_light_energy = 0.65
	env.environment = settings
	dock.add_child(env)
	var key := DirectionalLight3D.new()
	key.light_color = Color("ffdaad")
	key.light_energy = 1.1
	key.rotation_degrees = Vector3(-48, -20, 0)
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 52.0
	dock.add_child(key)
	_box(dock, Vector3(0, -0.5, 0), Vector3(40, 1, 36), Color("69777d"), true)
	for side: int in [-1, 1]:
		_box(dock, Vector3(side * 19.5, 1.6, 0), Vector3(1, 3.2, 36), Color("373f4a"), true)
		_box(dock, Vector3(0, 1.6, side * 17.5), Vector3(40, 3.2, 1), Color("373f4a"), true)
		_box(dock, Vector3(side * 18.94, 0.48, 0), Vector3(0.09, 0.16, 35), Boot.PLAY_ORANGE)
		_box(dock, Vector3(0, 0.48, side * 16.95), Vector3(38, 0.16, 0.09), Boot.PLAY_ORANGE)
		for x: int in [-14, -5, 5, 14]:
			_box(dock, Vector3(x, 1.6, side * 16.9), Vector3(3, 2.4, 0.14), Color("535f67"))
			_box(dock, Vector3(x, 2.92, side * 16.7), Vector3(1.2, 0.15, 0.16), Color("f3ae58"))
	for i in range(-7, 8):
		_box(dock, Vector3(float(i) * 2.4, 0.012, 0), Vector3(1.15, 0.025, 0.15), Color("9ca8ab"))
	for x: int in [-14, 14]:
		for z: int in [-9, 9]:
			_box(dock, Vector3(x, 0.014, z), Vector3(3, 0.028, 1), Color("495861"))
	var room_name := Label3D.new()
	room_name.text = "DEPOT  /  01"
	room_name.position = Vector3(0, 2.67, -16.87)
	room_name.font_size = 128
	room_name.pixel_size = 0.008
	room_name.modulate = Color("ffe3bb")
	room_name.outline_size = 0
	dock.add_child(room_name)


func _box(root: Node3D, at: Vector3, size: Vector3, tint: Color, solid := false) -> void:
	var mesh := MeshInstance3D.new()
	var model := BoxMesh.new()
	model.size = size
	mesh.mesh = model
	mesh.material_override = Boot.matte(tint)
	mesh.position = at
	root.add_child(mesh)
	if solid:
		var body := StaticBody3D.new()
		body.position = at
		var shape := CollisionShape3D.new()
		var block := BoxShape3D.new()
		block.size = size
		shape.shape = block
		body.add_child(shape)
		root.add_child(body)


func _process(delta: float) -> void:
	super._process(delta)
	if player == null:
		return
	if is_host:
		if Net.auto_start and phase == "waiting":
			_qa_start_delay -= delta
			if _qa_start_delay <= 0.0:
				_start_button.pressed.emit()
		_host_tick(delta)
	elif phase != "ended":
		_since_host_update += delta
		if not Net.is_online() or not Net.peers.has(_host_id) or _since_host_update > 9.0:
			phase = "ended"
			_clear_zombies()
	_refresh_match_ui()


func _host_tick(delta: float) -> void:
	if phase == "ended":
		return
	if Net.private_intent == "host" and not Net.is_online():
		# Continue offline if the host loses access; connected guests leave gracefully.
		_host_id = Net.local_id
	_life[Net.local_id] = player.health
	for id in Net.peers:
		if not _life.has(id):
			_life[id] = player.MAX_HEALTH
	for id in _life.keys():
		if id != Net.local_id and not Net.peers.has(id):
			_life.erase(id)
			_hit_window.erase(id)
			_last_hit_seq.erase(id)
	match phase:
		"active":
			if not _anyone_alive():
				phase = "over"
				_remaining_to_spawn = 0
				_clear_zombies()
			else:
				_spawn_timer -= delta
				if _remaining_to_spawn > 0 and _zombies.size() < MAX_ACTIVE and _spawn_timer <= 0.0:
					_spawn_timer = SPAWN_INTERVAL
					_spawn_next()
				for z in _zombies.values():
					z.player = _nearest_living(z.global_position)
				if zombies_left == 0:
					phase = "intermission"
					_wave_timer = BREAK_TIME
		"intermission":
			_wave_timer -= delta
			if _wave_timer <= 0.0:
				_begin_round()
	_snapshot_clock -= delta
	if Net.is_online() and _snapshot_clock <= 0.0:
		_snapshot_clock = 0.1
		_broadcast_snapshot()


func _begin_run() -> void:
	_run += 1
	round_number = 0
	match_kills = 0
	_clear_zombies()
	player.kills = 0
	player.respawn()
	_begin_round()


func _begin_round() -> void:
	round_number += 1
	# Growth is in the total wave size; bound concurrent characters to keep
	# packets and simulation costs small even many rounds into a match.
	zombies_left = 4 + 2 * round_number
	_remaining_to_spawn = zombies_left
	phase = "active"
	_spawn_timer = 0.0
	for id in _life:
		_life[id] = player.MAX_HEALTH
	if player.dying:
		player.respawn()
	player.health = player.MAX_HEALTH
	player.resupply_match_ammo()


func _spawn_next() -> void:
	_remaining_to_spawn -= 1
	var id := _next_zombie_id
	_next_zombie_id += 1
	var at: Vector2 = SPAWNS[(id + round_number * 3) % SPAWNS.size()]
	var z := _make_zombie(id, Vector3(at.x, ARENA_Y + 0.05, at.y), false)
	z.health = 2.8 + 0.48 * float(round_number - 1)
	z.arena_speed = 2.12 + 3.5 * (1.0 - exp(-0.09 * float(round_number - 1)))
	z.player = _nearest_living(z.global_position)


func _make_zombie(id: int, at: Vector3, mirror: bool) -> CharacterBody3D:
	var z := CharacterBody3D.new()
	z.name = "Zombie%d" % id
	z.set_script(load("res://scripts/zombie.gd"))
	z.arena_id = id
	z.safe_margin = ARENA_COLLISION_MARGIN
	z.replica = mirror
	z.position = at
	z.target_position = at
	z.arena_attack = _zombie_attack if not mirror else Callable()
	add_child(z)
	_zombies[id] = z
	return z


func _nearest_living(at: Vector3) -> Node3D:
	var best: Node3D = player if player.health > 0.0 else null
	var best_dist := INF if best == null else best.global_position.distance_squared_to(at)
	for id in remotes:
		var r: Node3D = remotes[id]
		if not r.got_state or float(_life.get(id, 0)) <= 0.0:
			continue
		var d := r.global_position.distance_squared_to(at)
		if d < best_dist:
			best_dist = d
			best = r
	return best


func _anyone_alive() -> bool:
	if player.health > 0.0:
		return true
	for id in remotes:
		if remotes[id].got_state and float(_life.get(id, 0)) > 0.0:
			return true
	return false


func _zombie_attack(target: Node3D, damage: float) -> void:
	if not is_host or phase != "active":
		return
	if target == player:
		player.take_damage(damage)
	else:
		for id in remotes:
			if remotes[id] == target:
				_life[id] = maxf(0.0, float(_life.get(id, 0)) - damage)
				break


func _local_hit(node: Node, amount: float) -> bool:
	if phase != "active" or player.dying or not is_instance_valid(node):
		return false
	var id: int = node.arena_id
	if not _zombies.has(id):
		return false
	if is_host:
		return _host_hit(id, amount)
	_hit_seq += 1
	Net.send_to(_host_id, {"t": "zr_hit", "run": _run, "round": round_number, "id": id, "n": _hit_seq, "d": clampf(amount, 0.0, 6.0)})
	return true


func _host_hit(id: int, amount: float) -> bool:
	if phase != "active" or not _zombies.has(id) or not is_finite(amount) or amount <= 0.0:
		return false
	var z: CharacterBody3D = _zombies[id]
	if z.take_hit(clampf(amount, 0.0, 6.0)):
		_zombies.erase(id)
		zombies_left -= 1
		match_kills += 1
	return true


func _accept_guest_hit(from: int, data: Dictionary) -> void:
	if phase != "active" or int(data.get("run", -1)) != _run or int(data.get("round", -1)) != round_number:
		return
	if not remotes.has(from) or not remotes[from].got_state or float(_life.get(from, 0)) <= 0.0:
		return
	var id := int(data.get("id", -1))
	var seq := int(data.get("n", 0))
	if not _zombies.has(id) or _invalid_damage(data.get("d")) or seq <= int(_last_hit_seq.get(from, 0)):
		return
	var now := Time.get_ticks_msec()
	var hits: Array = _hit_window.get(from, [now, 0])
	if now - int(hits[0]) > 1000:
		hits = [now, 0]
	if int(hits[1]) >= 36:
		return
	hits[1] += 1
	_hit_window[from] = hits
	_last_hit_seq[from] = seq
	_host_hit(id, float(data["d"]))


func _invalid_damage(value: Variant) -> bool:
	return typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)) or float(value) <= 0.0 or float(value) > 6.0


func _clear_zombies() -> void:
	for z in _zombies.values():
		z.remove_from_group("zombies")
		z.queue_free()
	_zombies.clear()


func _broadcast_snapshot() -> void:
	var packed: Array = []
	for id in _zombies:
		var z: CharacterBody3D = _zombies[id]
		var p := z.global_position
		var pace := z.get_real_velocity().slide(Vector3.UP).length()
		packed.append([id, snappedf(p.x, 0.01), snappedf(p.y - ARENA_Y, 0.01), snappedf(p.z, 0.01), snappedf(z.rotation.y, 0.01), snappedf(pace, 0.1), snappedf(z.health, 0.01)])
	var health := {}
	for id in _life:
		health[str(id)] = _life[id]
	var st := {"t": "zr_state", "run": _run, "round": round_number, "left": zombies_left, "kills": match_kills, "phase": phase, "wait": ceili(_wave_timer), "life": health, "z": packed}
	Net.send(st)


func _apply_snapshot(data: Dictionary) -> void:
	var rows: Variant = data.get("z")
	var health: Variant = data.get("life")
	var next_phase := String(data.get("phase", ""))
	if typeof(rows) != TYPE_ARRAY or rows.size() > MAX_ACTIVE or typeof(health) != TYPE_DICTIONARY:
		return
	if next_phase not in ["waiting", "active", "intermission", "over"]:
		return
	var incoming_run := int(data.get("run", -1))
	var incoming_round := int(data.get("round", -1))
	if incoming_run < _run or incoming_round < 0 or (incoming_run == _run and incoming_round < round_number):
		return
	_since_host_update = 0.0
	_received_snapshot = true
	var new_round := incoming_run != _run or incoming_round != round_number
	if incoming_run != _run:
		_clear_zombies()
		player.respawn()
	_run = incoming_run
	round_number = incoming_round
	phase = next_phase
	zombies_left = maxi(0, int(data.get("left", 0)))
	match_kills = maxi(0, int(data.get("kills", 0)))
	_wave_timer = float(data.get("wait", 0))
	if new_round:
		if player.dying:
			player.respawn()
		player.resupply_match_ammo()
	var local_health := clampf(float(health.get(str(Net.local_id), player.health)), 0.0, player.MAX_HEALTH)
	if local_health < player.health:
		player.take_damage(player.health - local_health)
	elif local_health > player.health:
		player.health = local_health
	var seen := {}
	for row in rows:
		if typeof(row) != TYPE_ARRAY or row.size() != 7:
			continue
		var numeric := true
		for v in row:
			if typeof(v) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(v)):
				numeric = false
				break
		if not numeric:
			continue
		var id := int(row[0])
		var at := Vector3(clampf(float(row[1]), -20, 20), ARENA_Y + clampf(float(row[2]), -1, 6), clampf(float(row[3]), -18, 18))
		var z: CharacterBody3D = _zombies.get(id)
		if not is_instance_valid(z):
			z = _make_zombie(id, at, true)
		z.target_position = at
		z.target_yaw = float(row[4])
		z.target_speed = clampf(float(row[5]), 0, 12)
		z.health = float(row[6])
		seen[id] = true
	for id in _zombies.keys():
		if not seen.has(id):
			var z: CharacterBody3D = _zombies[id]
			if phase == "active" or phase == "intermission":
				z._die()
			else:
				z.remove_from_group("zombies")
				z.queue_free()
			_zombies.erase(id)


func _on_net_message(from: int, data: Dictionary) -> void:
	if not Net.peers.has(from) or phase == "ended":
		return
	match String(data.get("t", "")):
		"zr_state":
			if not is_host and from == _host_id:
				_apply_snapshot(data)
		"zr_hit":
			if is_host:
				_accept_guest_hit(from, data)
		"zr_retry":
			if is_host and phase == "over":
				_begin_run()
		_:
			super._on_net_message(from, data)


func _update_net_label() -> void:
	if _net_label == null:
		return
	if Net.is_online():
		_net_label.text = "PRIVATE ZOMBIES    ROOM %s    /    %d FRIEND(S)    /    ESC MENU" % [Net.world, Net.peer_count()]
	else:
		_net_label.text = "PRIVATE ZOMBIES    SOLO    /    ESC MENU"


func _request_retry() -> void:
	if is_host and phase in ["waiting", "over"]:
		_pause_requested = false
		_begin_run()
	elif not is_host and phase == "over":
		Net.send_to(_host_id, {"t": "zr_retry"})


func _leave_match() -> void:
	Net.leave()
	Boot.map_open = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/lobby.tscn")


func _input(event: InputEvent) -> void:
	if _menu and _menu.visible:
		Controller.consume_gameplay_button(event)
	var modal_back := _menu and _menu.visible and event.is_action_pressed("pad_back")
	if event.is_action_pressed("ui_cancel") or modal_back:
		if phase == "active" or phase == "intermission":
			if not modal_back or _pause_requested:
				_pause_requested = not _pause_requested
				_refresh_match_ui()
		else:
			_leave_match()
		get_viewport().set_input_as_handled()


func _unhandled_input(_event: InputEvent) -> void:
	pass # No globe map toggle in a private arena.


func _build_match_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 7
	add_child(layer)
	_round_label = Label.new()
	_round_label.position = Vector2(24, 24)
	_round_label.add_theme_font_size_override("font_size", 30)
	_round_label.modulate = Color("ffda9d")
	layer.add_child(_round_label)
	_phase_label = Label.new()
	_phase_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_phase_label.offset_left = -250
	_phase_label.offset_right = 250
	_phase_label.offset_top = 31
	_phase_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_phase_label.add_theme_font_size_override("font_size", 26)
	layer.add_child(_phase_label)
	_menu = PanelContainer.new()
	_menu.set_anchors_preset(Control.PRESET_CENTER)
	_menu.offset_left = -225
	_menu.offset_right = 225
	_menu.offset_top = -167
	_menu.offset_bottom = 167
	var style := StyleBoxFlat.new()
	style.bg_color = Boot.PANEL
	style.set_corner_radius_all(12)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 18
	style.content_margin_bottom = 18
	_menu.add_theme_stylebox_override("panel", style)
	layer.add_child(_menu)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 11)
	_menu.add_child(rows)
	_menu_title = Label.new()
	_menu_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu_title.add_theme_font_size_override("font_size", 29)
	rows.add_child(_menu_title)
	_menu_detail = Label.new()
	_menu_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_menu_detail)
	_start_button = _button(rows, "START ROUND 1", _request_retry)
	_copy_button = _button(rows, "COPY ROOM CODE", func() -> void: DisplayServer.clipboard_set(Net.world))
	_resume_button = _button(rows, "RESUME", func() -> void:
		_pause_requested = false
		_refresh_match_ui())
	_back_button = _button(rows, "BACK TO LOBBY", _leave_match)
	Settings.changed.connect(_apply_private_hud_settings)
	_apply_private_hud_settings()


func _apply_private_hud_settings() -> void:
	var size_factor := HUD_PREFS.hud_scale()
	_round_label.scale = Vector2.ONE * size_factor
	_phase_label.pivot_offset = Vector2(_phase_label.size.x * 0.5, 0.0)
	_phase_label.scale = Vector2.ONE * size_factor
	for label: Label in [_round_label, _phase_label, _menu_title, _menu_detail]:
		HUD_PREFS.contrast_label(label)


func _button(rows: VBoxContainer, title: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size.y = 44
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(action)
	rows.add_child(b)
	return b


func _refresh_match_ui() -> void:
	if _menu == null:
		return
	_update_net_label()
	_round_label.text = "ROUND %d" % round_number if round_number > 0 else "DEPOT"
	_count_label.text = "ZOMBIES LEFT  %d    TEAM KILLS  %d" % [zombies_left, match_kills]
	_phase_label.text = "ROUND CLEAR  /  NEXT IN %d" % maxi(0, ceili(_wave_timer)) if phase == "intermission" else ""
	_died_label.hide()
	var playing := phase == "active" or phase == "intermission"
	var show_menu: bool = not playing or _pause_requested or player.dying
	if _menu.visible != show_menu or (show_menu and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if show_menu else Input.MOUSE_MODE_CAPTURED
	_menu.visible = show_menu
	player.match_controls_locked = show_menu
	_crosshair.visible = not show_menu
	if not show_menu:
		return
	_copy_button.visible = Net.is_online() and phase != "ended"
	_resume_button.visible = playing and _pause_requested and not player.dying
	_start_button.visible = (phase == "waiting" and is_host) or phase == "over"
	_start_button.text = "PLAY AGAIN" if phase == "over" else "START ROUND 1"
	var focus := get_viewport().gui_get_focus_owner()
	if not is_instance_valid(focus) or not _menu.is_ancestor_of(focus):
		var first := _resume_button if _resume_button.visible else (_start_button if _start_button.visible else _back_button)
		first.grab_focus()
	if phase == "ended":
		_menu_title.text = "MATCH ENDED"
		_menu_detail.text = "The host disconnected or did not respond."
	elif phase == "over":
		_menu_title.text = "GAME OVER"
		_menu_detail.text = "Round %d  /  %d team kills" % [round_number, match_kills]
	elif phase == "waiting":
		_menu_title.text = "DEPOT  /  ZOMBIE ROUNDS"
		if Net.is_online():
			_menu_detail.text = "Room %s. Share the code with a friend." % Net.world if is_host else ("Waiting for the host to start." if _received_snapshot else "Connecting to host...")
		else:
			_menu_detail.text = "Survive escalating waves. Ammo refills between rounds."
	elif player.dying:
		_menu_title.text = "YOU ARE DOWN"
		_menu_detail.text = "Surviving teammates can clear the round and bring you back."
	else:
		_menu_title.text = "MATCH MENU"
		_menu_detail.text = "This match continues while the menu is open."
