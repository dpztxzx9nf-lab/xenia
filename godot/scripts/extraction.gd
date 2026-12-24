extends "res://scripts/private_match.gd"
## Solo Depot scavenger challenge. Extraction records never touch Zombie Rounds.

const LIMIT := 105.0
const HOLD_SECONDS := 1.6
const EXIT_RADIUS := 1.85
const PICKUP_RADIUS := 0.88
const EXIT_SPOT := Vector3(-3.2, 0.0, 12.8)
const LOOT := [
	[Vector3(-4.1, 0, 5.7), 120], [Vector3(1.2, 0, -3.9), 160],
	[Vector3(-13.1, 0, -5.0), 220], [Vector3(12.0, 0, 2.7), 280],
	[Vector3(15.0, 0, -12.2), 350], [Vector3(-17.4, 3.0, -15.5), 440],
]
const FILE := "user://extraction_records.cfg"
const MINT := Color("73E7C1")
const AMBER := Color("FFD17B")
const MUTED := Color("BED0DB")

var remaining := LIMIT
var collected := 0
var cargo_value := 0
var hold_time := 0.0
var extracted := false
var result_score := 0
var _best := 0
var _reason := ""
var _pickups: Array[Node3D] = []
var _status: Label
var _directive: Label
var _panel: PanelContainer
var _exit_ink: StandardMaterial3D
var _exit_label: Label3D
var _exit_at := Vector3.ZERO


func _ready() -> void:
	Net.leave()
	var config := ConfigFile.new()
	if config.load(FILE) == OK:
		_best = int(config.get_value("runs", "high_score", 0))
	super._ready()


func _initial_spawn() -> Vector3:
	return Vector3.UP * (ARENA_Y + 0.05) + depot.mode_spots.get("exit_start", Vector3(-3.15, 0.0, 10.25))


func _make_world() -> void:
	super._make_world()
	_exit_at = depot.mode_spots.get("exit", EXIT_SPOT) + Vector3.UP * ARENA_Y
	var spots: Array = depot.mode_spots.get("loot", LOOT.map(func(entry: Array) -> Vector3: return entry[0]))
	for i in LOOT.size():
		var node := Node3D.new()
		node.name = "Supply%02d" % (i + 1)
		node.position = spots[i] + Vector3.UP * ARENA_Y
		add_child(node)
		_pickups.append(node)
		var gold := _paint(AMBER, true)
		_ring(node, 0.7, 0.055, gold)
		_box(node, Vector3(0.53, 0.35, 0.45), Vector3.UP * 0.23, _paint(Color("B78A36")))
		_box(node, Vector3(0.54, 0.08, 0.46), Vector3.UP * 0.385, _paint(Color("514330")))
		_box(node, Vector3(0.1, 0.055, 0.46), Vector3.UP * 0.435, gold)
		_world_label(node, "+%d SUPPLIES" % LOOT[i][1], Vector3.UP * 0.82, AMBER)
	var landing := Node3D.new()
	landing.name = "ExtractionPad"
	landing.position = _exit_at
	add_child(landing)
	_exit_ink = _paint(MUTED, true)
	_ring(landing, EXIT_RADIUS, 0.075, _exit_ink)
	for x: float in [-1.56, 1.56]:
		_box(landing, Vector3(0.09, 1.85, 0.10), Vector3(x, 0.95, 0), _paint(Color("334857")))
		_box(landing, Vector3(0.07, 1.55, 0.04), Vector3(x, 1.02, 0.066), _exit_ink)
	_exit_label = _world_label(landing, "EXIT / CARGO REQUIRED", Vector3.UP * 2.12, MUTED)


func _reset_loadout() -> void:
	super._reset_loadout()
	player.owned_weapons.assign(["m4", START_GUN])
	player.equip_weapon("m4")
	player.resupply_match_ammo()


func _begin_run() -> void:
	remaining = LIMIT
	collected = 0
	cargo_value = 0
	hold_time = 0.0
	extracted = false
	result_score = 0
	_reason = ""
	_blasts.clear()
	_swings.clear()
	for pickup in _pickups:
		pickup.show()
	_exit_ink.albedo_color = MUTED
	_exit_label.text = "EXIT / CARGO REQUIRED"
	_exit_label.modulate = MUTED
	super._begin_run()
	depot.open_door(0)
	depot.open_door(1)
	_remaining_to_spawn = 0
	_sync_wave_remaining()
	_spawn_timer = 1.0


func _save_progress() -> void:
	pass


func _pick_kind() -> int:
	var roll := randf()
	if remaining < 50.0 and roll < 0.10:
		return Zombie.Kind.BRUTE
	if remaining < 83.0 and roll > 0.72:
		return Zombie.Kind.RUNNER
	return Zombie.Kind.WALKER


func _host_tick(delta: float) -> void:
	if phase != "active":
		return
	_life[Net.local_id] = player.health
	if player.health <= 0.0:
		_finish_extraction(false, "You went down. Unsecured supplies were lost.")
		return
	remaining = maxf(remaining - delta, 0.0)
	if remaining <= 0.0:
		_finish_extraction(false, "The extraction window closed. Unsecured supplies were lost.")
		return
	_tick_blasts(delta)
	for i in _pickups.size():
		var pickup := _pickups[i]
		if pickup.visible and _inside(pickup.global_position, PICKUP_RADIUS):
			pickup.hide()
			WorldSfx.play_pickup(pickup.global_position)
			collected += 1
			cargo_value += int(LOOT[i][1])
			_exit_ink.albedo_color = MINT
			_exit_label.text = "EXTRACT"
			_exit_label.modulate = MINT
	if cargo_value > 0 and _inside(_exit_at, EXIT_RADIUS):
		hold_time += delta
		if hold_time >= HOLD_SECONDS:
			_finish_extraction(true, "Supplies secured.")
			return
	else:
		hold_time = 0.0
	_spawn_timer -= delta
	var cap := 4 if remaining > 80.0 else (6 if remaining > 45.0 else 8)
	if _spawn_timer <= 0.0 and _zombies.size() < cap:
		_remaining_to_spawn = 1
		_spawn_next()
		_spawn_timer = 1.7 if remaining > 80.0 else 1.0
	_free_stuck(delta)


func _inside(at: Vector3, radius: float) -> bool:
	var offset := player.global_position - at
	return absf(offset.y) <= 1.1 and Vector2(offset.x, offset.z).length_squared() <= radius * radius


func _finish_extraction(success: bool, reason: String) -> void:
	if phase != "active":
		return
	extracted = success
	_reason = reason
	phase = "over"
	_remaining_to_spawn = 0
	_clear_zombies()
	_sync_wave_remaining()
	if success:
		result_score = cargo_value + floori(remaining)
		FriendsRecords.record(FriendsRecords.board("extraction", map_id), result_score)
		_best = maxi(_best, result_score)
		var config := ConfigFile.new()
		config.load(FILE)
		config.set_value("runs", "high_score", _best)
		config.save(FILE)
		player._audio.play_cue("round")


func _leave_match() -> void:
	Net.leave()
	Boot.map_open = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/range_select.tscn")


func _update_net_label() -> void:
	_net_label.text = "%s  /  SOLO  /  ESC MENU" % ROTATION.map_title(map_id).to_upper()


func _phase_text() -> String:
	if phase == "active" and hold_time > 0.0:
		return "EXTRACTING  %d%%   /   STAY IN THE RING" % clampi(floori(100.0 * hold_time / HOLD_SECONDS), 0, 100)
	return ""


func _build_match_ui() -> void:
	super._build_match_ui()
	var layer := CanvasLayer.new()
	layer.layer = 7
	add_child(layer)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_panel)
	_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_panel.offset_left = -359
	_panel.offset_right = -28
	_panel.offset_top = 26
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.08, 0.11, 0.92)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", style)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(lines)
	_status = _hud_label(20, MINT)
	_directive = _hud_label(15, MUTED)
	lines.add_child(_status)
	lines.add_child(_directive)
	Settings.changed.connect(_scale_extraction_hud)
	_scale_extraction_hud()


func _scale_extraction_hud() -> void:
	_panel.pivot_offset = Vector2(_panel.size.x, 0)
	_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()


func _refresh_match_ui() -> void:
	super._refresh_match_ui()
	if _panel == null:
		return
	var seconds := ceili(remaining)
	_hud.set_round("EXTRACTION")
	_status.text = "%d/%d SUPPLIES    %d:%02d" % [collected, LOOT.size(), int(seconds / 60.0), seconds % 60]
	_directive.text = "Collect supplies marked in gold" if collected == 0 else "%d cargo   /   Extract or keep searching" % cargo_value
	_back_button.text = "BACK TO LOCAL GAMES"
	if phase == "waiting":
		_menu_title.text = "EXTRACTION"
		_menu_detail.text = "Grab at least one supply crate. Return to the marked exit and stay in the ring to extract.\nYou have 1:45. More cargo is worth more, but a failed extract earns no score."
		_start_button.text = "START RUN"
	elif phase == "over":
		_menu_title.text = "EXTRACTED" if extracted else "EXTRACTION FAILED"
		_menu_detail.text = _reason + ("\n%d supplies   /   Score %d   /   Best %d" % [collected, result_score, _best] if extracted else "\nScore 0")
		_start_button.text = "PLAY AGAIN"


func _hud_label(size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	HUD_PREFS.contrast_label(label)
	return label


func _paint(color: Color, flat: bool = false) -> StandardMaterial3D:
	var ink := StandardMaterial3D.new()
	ink.albedo_color = color
	ink.roughness = 0.86
	if flat:
		ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return ink


func _put(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	model.mesh = mesh
	model.position = at
	model.material_override = material
	parent.add_child(model)
	return model


func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_put(parent, mesh, at, material)


func _ring(parent: Node3D, radius: float, width: float, material: Material) -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - width
	mesh.outer_radius = radius
	mesh.rings = 34
	mesh.ring_segments = 6
	var model := _put(parent, mesh, Vector3.UP * 0.04, material)
	model.scale.y = 0.15
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _world_label(parent: Node3D, title: String, at: Vector3, color: Color) -> Label3D:
	var label := Label3D.new()
	label.position = at
	label.text = title
	label.font_size = 47
	label.pixel_size = 0.004
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = color
	label.outline_size = 8
	label.outline_modulate = Color("17262B")
	parent.add_child(label)
	return label
