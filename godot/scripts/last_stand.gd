extends "res://scripts/private_match.gd"
## A solo-only, five-wave objective variant. Network rounds keep their own scene.

const BEACON := preload("res://scripts/last_stand_beacon.gd")
const WAVE_LIMIT := 5
const RELAY_MAX := 150.0
const RELAY_DAMAGE_SCALE := 0.55
const PLAYER_AGGRO_RADIUS := 2.65
const SHORT_BREAK := 5.0
const RECORD_FILE := "user://last_stand_records.cfg"
const RELAY_BLUE := Color("74DBEA")
const RELAY_ALERT := Color("FFBD75")
const RELAY_LOW := Color("FF836C")

var relay_integrity := RELAY_MAX
var elapsed := 0.0
var cleared_waves := 0
var won := false
var _failure_reason := ""
var _best_score := 0
var _best_time_ms := 0
var _relay: BEACON
var _under_attack := 0.0
var _relay_panel: PanelContainer
var _integrity_value: Label
var _timer_value: Label
var _relay_fill: ProgressBar
var _relay_fill_style: StyleBoxFlat
var _last_fill_color := Color.TRANSPARENT


func _ready() -> void:
	Net.leave()
	var save := ConfigFile.new()
	if save.load(RECORD_FILE) == OK:
		_best_score = int(save.get_value("wins", "best_score", 0))
		_best_time_ms = int(save.get_value("wins", "fastest_ms", 0))
	super._ready()


func _make_world() -> void:
	super._make_world()
	_relay = BEACON.new()
	_relay.name = "EmergencyRelay"
	_relay.position = Vector3.UP * ARENA_Y + depot.mode_spots.get("relay", Vector3.ZERO)
	add_child(_relay)
	_relay.set_integrity(1.0)


func _initial_spawn() -> Vector3:
	return Vector3.UP * (ARENA_Y + 0.05) + depot.mode_spots.get("relay_start", Vector3(-1.35, 0.0, 5.2))


func _reset_loadout() -> void:
	super._reset_loadout()
	player.owned_weapons.assign(["m4", START_GUN])
	player.equip_weapon("m4")
	player.resupply_match_ammo()


func _begin_run() -> void:
	relay_integrity = RELAY_MAX
	elapsed = 0.0
	cleared_waves = 0
	won = false
	_under_attack = 0.0
	_failure_reason = ""
	_relay.set_integrity(1.0)
	_blasts.clear()
	_swings.clear()
	super._begin_run()


func _save_progress() -> void:
	# This solo challenge has separate records and must not change Zombies unlocks.
	pass


func _nearest_living(at: Vector3) -> Node3D:
	if not is_instance_valid(_relay):
		return super._nearest_living(at)
	# Guard the relay, but zombies still threaten a player who gets close.
	if is_instance_valid(player) and player.health > 0.0 and at.distance_squared_to(player.global_position) <= PLAYER_AGGRO_RADIUS * PLAYER_AGGRO_RADIUS:
		return player
	return _relay


func _zombie_attack(target: Node3D, damage: float) -> void:
	if phase != "active" or not is_host:
		return
	if target != _relay:
		super._zombie_attack(target, damage)
		return
	relay_integrity = clampf(relay_integrity - damage * RELAY_DAMAGE_SCALE, 0.0, RELAY_MAX)
	_under_attack = 1.15
	_relay.set_integrity(relay_integrity / RELAY_MAX)
	if relay_integrity <= 0.0:
		_failure_reason = "The relay was destroyed."
		_remaining_to_spawn = 0
		_clear_zombies()
		_sync_wave_remaining()
		phase = "over"


func _host_tick(delta: float) -> void:
	if phase == "over":
		return
	var was_active := phase == "active"
	if was_active or phase == "intermission":
		elapsed += delta
	_under_attack = maxf(0.0, _under_attack - delta)
	super._host_tick(delta)
	if phase == "over" and _failure_reason.is_empty():
		_failure_reason = "You went down."
	elif was_active and phase == "intermission":
		cleared_waves = round_number
		if cleared_waves >= WAVE_LIMIT:
			won = true
			phase = "over"
			_record_win()
			player._audio.play_cue("round")
		else:
			_wave_timer = SHORT_BREAK


func _run_score() -> int:
	return 100 * match_kills + 200 * cleared_waves + roundi(relay_integrity * 10)


func _clock_text() -> String:
	var total := floori(elapsed)
	return "%02d:%02d.%01d" % [int(total / 60.0), total % 60, floori(elapsed * 10.0) % 10]


func _record_win() -> void:
	var save := ConfigFile.new()
	save.load(RECORD_FILE)
	var score := _run_score()
	FriendsRecords.record(FriendsRecords.board("last_stand", map_id), score)
	var ms := roundi(elapsed * 1000.0)
	_best_score = maxi(score, _best_score)
	_best_time_ms = ms if _best_time_ms <= 0 else mini(ms, _best_time_ms)
	save.set_value("wins", "best_score", _best_score)
	save.set_value("wins", "fastest_ms", _best_time_ms)
	save.set_value("wins", "count", int(save.get_value("wins", "count", 0)) + 1)
	save.save(RECORD_FILE)


func _leave_match() -> void:
	Net.leave()
	Boot.map_open = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/range_select.tscn")


func _update_net_label() -> void:
	_net_label.text = "LAST STAND  /  %s  /  ESC MENU" % ROTATION.map_title(map_id).to_upper()


func _build_match_ui() -> void:
	super._build_match_ui()
	var layer := CanvasLayer.new()
	layer.layer = 7
	add_child(layer)
	_relay_panel = PanelContainer.new()
	_relay_panel.name = "RelayStatus"
	_relay_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_relay_panel)
	_relay_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_relay_panel.offset_left = -302
	_relay_panel.offset_right = -28
	_relay_panel.offset_top = 26
	var panel_style := _relay_box(Color(0.055, 0.074, 0.102, 0.91))
	panel_style.set_content_margin_all(12)
	_relay_panel.add_theme_stylebox_override("panel", panel_style)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 5)
	_relay_panel.add_child(stack)
	_integrity_value = _relay_label(20, RELAY_BLUE)
	stack.add_child(_integrity_value)
	_relay_fill = ProgressBar.new()
	_relay_fill.custom_minimum_size.y = 9
	_relay_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_relay_fill.show_percentage = false
	_relay_fill.add_theme_stylebox_override("background", _relay_box(Color("303947")))
	_relay_fill_style = _relay_box(RELAY_BLUE)
	_relay_fill.add_theme_stylebox_override("fill", _relay_fill_style)
	stack.add_child(_relay_fill)
	_timer_value = _relay_label(15, Color("D7E3ED"))
	stack.add_child(_timer_value)
	Settings.changed.connect(_apply_relay_hud)
	_apply_relay_hud()


func _relay_box(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(5)
	return style


func _relay_label(points: int, ink: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", ink)
	HUD_PREFS.contrast_label(label)
	return label


func _apply_relay_hud() -> void:
	_relay_panel.pivot_offset = Vector2(_relay_panel.size.x, 0)
	_relay_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()


func _phase_text() -> String:
	if phase == "intermission":
		return "WAVE CLEAR  /  NEXT IN %d" % maxi(0, ceili(_wave_timer))
	return ""


func _refresh_match_ui() -> void:
	super._refresh_match_ui()
	if _relay_panel == null:
		return
	_hud.set_round("WAVE %d / %d" % [round_number, WAVE_LIMIT] if round_number > 0 else "LAST STAND")
	var percent := clampf(100.0 * relay_integrity / RELAY_MAX, 0.0, 100.0)
	_relay_fill.value = percent
	var tint := RELAY_LOW if percent < 30.0 else (RELAY_ALERT if _under_attack > 0.0 else RELAY_BLUE)
	if tint != _last_fill_color:
		_last_fill_color = tint
		_relay_fill_style.bg_color = tint
		_integrity_value.add_theme_color_override("font_color", tint)
	_integrity_value.text = "RELAY INTEGRITY   %d%%" % ceili(percent)
	_timer_value.text = "%s    %s" % [_clock_text(), "UNDER ATTACK" if _under_attack > 0.0 else "DEFEND THE RELAY"]
	_back_button.text = "BACK TO LOCAL GAMES"
	if phase == "waiting":
		_menu_title.text = "LAST STAND"
		_menu_detail.text = "Defend the emergency relay for five waves.\nZombies go for the relay unless you get close."
		_start_button.text = "START DEFENSE"
	elif phase == "over":
		_menu_title.text = "RELAY SECURED" if won else "DEFENSE FAILED"
		var summary := "All five waves cleared." if won else _failure_reason
		_menu_detail.text = "%s\nWaves %d/%d   /   %d kills\nTime %s   /   Score %d" % [summary, cleared_waves, WAVE_LIMIT, match_kills, _clock_text(), _run_score()]
		if won:
			_menu_detail.text += "\nBest score %d   /   Fastest %.1fs" % [_best_score, float(_best_time_ms) / 1000.0]
		_start_button.text = "PLAY AGAIN"

