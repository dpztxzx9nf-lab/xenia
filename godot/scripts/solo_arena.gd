extends "res://scripts/play.gd"

## Offline, mirrored-loadout bot duel. This scene does not join a relay.
const ROTATION := preload("res://scripts/map_rotation.gd")
const BOT := preload("res://scripts/solo_arena_bot.gd")
const SETUP := preload("res://scripts/solo_arena_setup.gd")
const BACKING := preload("res://scripts/hud_backing.gd")
const FLOOR := Boot.PLANET_RADIUS
## Duel maps that have their own script.
const OWN_MAPS: Array[String]=["arena","courier_yard","skybridge","arcade"]
const BOT_SPAWN := Vector3(0.0, FLOOR + 0.05, -9.5)
const DAMAGE_FACTOR := 18.0
const BETWEEN_ROUNDS := 3.0
const COOL := Color("84D8F2")
const WARM := Color("FFAE77")

var map_id: String="arena"
var bot: BOT
var rules := {}
var phase := "setup"
var player_score := 0
var bot_score := 0
var round_index := 0
var current_weapon := "m4"
var time_left := 0.0
var paused := false
var _break_left := 0.0
var _verdict := ""
var _setup: SETUP
var _score_label: Label
var _detail_label: Label
var _callout: Label
var _overlay: CenterContainer
var _modal_heading: Label
var _modal_detail: Label
var _resume: Button
var _rematch: Button
var _change_rules: Button
var _gallery: Button
var _base_layers: Array[CanvasLayer] = []


func _ready() -> void:
	Net.leave()
	super._ready()
	player.flat_ground = true
	player.safe_margin = 0.012
	player.manual_respawn = true
	player.damage_scale = DAMAGE_FACTOR
	player.match_hit = _hit_opponent
	for child in get_children():
		if child is CanvasLayer:
			_base_layers.append(child)
	bot = BOT.new()
	bot.name = "ArenaRival"
	bot.target = player
	bot.damage_scale = DAMAGE_FACTOR
	bot.position = BOT_SPAWN
	add_child(bot)
	_build_arena_ui()
	_show_setup()


func _initial_spawn() -> Vector3:
	return Vector3(0.0, FLOOR + 0.05, 9.5)


func _spawn_zombies(_p: CharacterBody3D) -> void:
	pass


func _build_minimap() -> void:
	pass


func _build_world_chat() -> void:
	pass


func _update_net_label() -> void:
	_net_label.text = "SOLO ARENA / " + ROTATION.map_title(map_id).to_upper()


func _make_world() -> void:
	map_id=ROTATION.selected("duel")
	if map_id in OWN_MAPS:
		add_child(load("res://scripts/duel_%s_map.gd"%map_id).new())
		return
	if map_id!="arena":
		var alternate:Node3D=load("res://scripts/duel_maps.gd").new()
		alternate.set("map_id",map_id)
		add_child(alternate)
		return
	var env := WorldEnvironment.new()
	var look := Environment.new()
	look.background_mode = Environment.BG_COLOR
	look.background_color = Color("889AAC")
	look.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	look.ambient_light_color = Color("DAE6F4")
	look.ambient_light_energy = 0.57
	WorldGrade.apply(look)
	env.environment = look
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-54, -42, 0)
	sun.light_color = Color("FFDDB6")
	sun.light_energy = 0.85
	sun.shadow_enabled = true
	add_child(sun)
	_block(Vector3(0,-0.35,0), Vector3(22,0.7,29), Color("5D6873"), true)
	_block(Vector3(0,0.006,0), Vector3(5.4,0.012,28), Color("4B5966"))
	for side: float in [-1.0, 1.0]:
		_block(Vector3(side*10.8,2.1,0), Vector3(0.45,4.2,28), Color("394653"), true)
		_block(Vector3(0,2.1,side*13.8), Vector3(22,4.2,0.45), Color("374652"), true)
		_block(Vector3(side*10.51,1.1,0), Vector3(0.09,0.09,27), Color("E9A667"))
		for i in 6:
			var z := -11.0 + float(i)*4.4
			_block(Vector3(side*10.47,2.05,z), Vector3(0.22,4.1,0.18), Color("232F3A"))
		_block(Vector3(side*3.6,1.12,0), Vector3(2.35,2.24,4.0), Color("3C5360"), true)
		_block(Vector3(side*3.6,2.27,0), Vector3(2.46,0.12,4.08), Color("DB8E56"))
		for edge: float in [-1.0, 1.0]:
			_block(Vector3(side*3.6+edge*0.93,1.12,0), Vector3(0.12,2.2,4.06), Color("283743"))
		_block(Vector3(side*7.2,0.57,side*4.1), Vector3(1.45,1.14,1.6), Color("4A616E"), true)
		_block(Vector3(side*7.2,1.15,side*4.1), Vector3(1.52,0.09,1.68), Color("B9AB88"))
		_block(Vector3(0,0.015,side*10.0), Vector3(4.0,0.02,0.12), COOL if side > 0.0 else WARM)
		_sign("ARENA  /  01", Vector3(0,2.92,side*13.52), 0.0 if side < 0.0 else PI)
	for i in 7:
		_block(Vector3(0,0.019,-9.0 + float(i)*3.0), Vector3(0.09,0.014,0.92), Color("8896A3"))


func _block(at: Vector3, size: Vector3, color: Color, solid := false) -> void:
	var visual := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	visual.mesh = box
	visual.material_override = Boot.matte(color)
	var world_at := at + Vector3.UP * FLOOR
	if not solid:
		visual.position = world_at
		add_child(visual)
		return
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = world_at
	var shape := CollisionShape3D.new()
	var bounds := BoxShape3D.new()
	bounds.size = size
	shape.shape = bounds
	body.add_child(shape)
	body.add_child(visual)
	add_child(body)


func _sign(value: String, at: Vector3, yaw: float) -> void:
	var label := Label3D.new()
	label.text = value
	label.position = at + Vector3.UP * FLOOR
	label.rotation.y = yaw
	label.font_size = 80
	label.pixel_size = 0.012
	label.outline_size = 0
	label.modulate = Color("A4BCC9")
	add_child(label)


func _show_setup() -> void:
	phase = "setup"
	paused = false
	_setup.show()
	_overlay.hide()
	_refresh_ui()
	_focus_setup.call_deferred()


func _focus_setup() -> void:
	if is_inside_tree() and phase == "setup":
		(_setup.find_child("StartMatch", true, false) as Button).grab_focus()


func _start_match(chosen: Dictionary) -> void:
	var style := "respawn" if chosen.get("style", "rounds") == "respawn" else "rounds"
	var targets := [3,5,10,15]
	var scores := int(chosen.get("target",5))
	var durations := [0,120,180,300] if style == "respawn" else [0,30,45,60]
	var seconds := int(chosen.get("seconds",45))
	var gun := Weapons.resolve(String(chosen.get("loadout","m4")))
	rules = {
		"style": style, "target": scores if scores in targets else 5,
		"seconds": float(seconds if seconds in durations else (180 if style == "respawn" else 45)),
		"difficulty": clampi(int(chosen.get("difficulty",1)),0,3),
		"loadout": gun if gun in ["m4","glock","random"] else "m4",
	}
	player_score = 0
	bot_score = 0
	round_index = 0
	paused = false
	_setup.hide()
	_overlay.hide()
	_begin_bout()


func _respawns() -> bool:
	return rules.get("style","rounds") == "respawn"


func _begin_bout() -> void:
	round_index += 1
	var loadout := String(rules["loadout"])
	current_weapon = ["m4","glock"].pick_random() if loadout == "random" else loadout
	time_left = float(rules["seconds"])
	_reset_player()
	bot.reset_for_round(BOT_SPAWN, current_weapon, int(rules["difficulty"]))
	phase = "countdown"
	_break_left = BETWEEN_ROUNDS
	_verdict = "GET READY"
	_refresh_ui()


func _reset_player() -> void:
	player.owned_weapons.assign([current_weapon])
	player.equip_weapon(current_weapon)
	player.resupply_match_ammo()
	player.respawn()


func _hit_opponent(node: Node, amount: float, zone: int) -> bool:
	if phase != "active" or paused or node != bot or bot.dead or not is_finite(amount) or amount <= 0.0:
		return false
	if bot.take_hit(amount, zone):
		_confirm_arena_kill.call_deferred()
	return true


func _confirm_arena_kill() -> void:
	if is_inside_tree() and is_instance_valid(player) and player.is_inside_tree():
		player.confirm_kill()


func _process(delta: float) -> void:
	if player == null or bot == null or _setup == null:
		return
	super._process(delta)
	_count_label.hide()
	_died_label.hide()
	if _weapon_label and not player.weapon.is_empty():
		_weapon_label.text = String(Weapons.spec(player.weapon).get("label", ""))
	if not paused:
		_tick_match(delta)
	_refresh_ui()


func _tick_match(delta: float) -> void:
	match phase:
		"countdown":
			_break_left -= delta
			if _break_left <= 0.0:
				phase = "active"
		"rest":
			_break_left -= delta
			if _break_left <= 0.0:
				_begin_bout()
				# The preceding three-second intermission is the round reset.
				phase = "active"
		"active":
			var down: bool = player.health <= 0.0
			if down or bot.dead:
				if _respawns():
					_credit_eliminations(down, bot.dead)
					if phase == "result":
						return
				else:
					_finish_round(0 if down and bot.dead else (-1 if down else 1))
					return
			if float(rules["seconds"]) > 0.0:
				time_left = maxf(0.0, time_left - delta)
				if time_left <= 0.0:
					if _respawns():
						_finish_match(signi(player_score-bot_score), "Time expired")
					else:
						var difference: float = player.health - bot.health
						_finish_round(0 if absf(difference) < 0.01 else (1 if difference > 0.0 else -1))


func _credit_eliminations(player_down: bool, bot_down: bool) -> void:
	if bot_down:
		player_score += 1
	if player_down:
		bot_score += 1
	if maxi(player_score, bot_score) >= int(rules["target"]) and player_score != bot_score:
		_finish_match(signi(player_score-bot_score), "Elimination target reached")
		return
	if player_down:
		_reset_player()
	if bot_down:
		bot.reset_for_round(BOT_SPAWN, current_weapon, int(rules["difficulty"]))


func _finish_round(winner: int) -> void:
	if winner > 0:
		player_score += 1
	elif winner < 0:
		bot_score += 1
	if maxi(player_score, bot_score) >= int(rules["target"]):
		_finish_match(winner, "Round win target reached")
		return
	_verdict = "ROUND WON" if winner > 0 else ("ROUND LOST" if winner < 0 else "ROUND DRAW")
	phase = "rest"
	_break_left = BETWEEN_ROUNDS


func _finish_match(winner: int, reason: String) -> void:
	if phase != "result" and winner > 0 and FriendsRecords.standard_duel(rules):
		FriendsRecords.record(FriendsRecords.board("solo_arena", map_id), player_score - bot_score)
	phase = "result"
	_modal_heading.text = "YOU WIN" if winner > 0 else ("BOT WINS" if winner < 0 else "MATCH DRAW")
	_modal_detail.text = "%s\nYOU  %d  :  %d  BOT" % [reason, player_score, bot_score]
	_refresh_ui()
	_rematch.grab_focus()


func _refresh_ui() -> void:
	var choosing := phase == "setup"
	var playing := phase == "active" and not paused
	var modal := choosing or paused or phase == "result"
	for layer in _base_layers:
		layer.visible = not choosing
	player.match_controls_locked = not playing
	bot.enabled = playing
	Boot.map_open = modal
	var mouse := Input.MOUSE_MODE_VISIBLE if modal else Boot.gameplay_mouse_mode()
	if Input.mouse_mode != mouse:
		Input.mouse_mode = mouse
	_crosshair.visible = playing and not player.dying
	if not choosing:
		_score_label.text = "YOU  %02d    :    %02d  BOT" % [player_score, bot_score]
		var timer := "UNTIMED"
		if float(rules["seconds"]) > 0.0:
			timer = "%d:%02d" % [int(ceili(time_left) / 60.0), ceili(time_left) % 60]
		var tag := "RESPAWNS" if _respawns() else "ROUND %02d" % round_index
		_detail_label.text = "%s   /   FIRST TO %d   /   %s" % [tag, int(rules["target"]), timer]
	_score_label.visible = not choosing
	_detail_label.visible = not choosing
	_callout.visible = not paused and phase in ["countdown","rest"]
	if _callout.visible:
		_callout.text = "%s   %d" % [_verdict, maxi(1, ceili(_break_left))]
	_overlay.visible = paused or phase == "result"
	_resume.visible = paused
	_rematch.visible = phase == "result"


func _input(event: InputEvent) -> void:
	if phase == "setup":
		return # Native setup controls own their Back/Accept behavior.
	if paused or phase == "result":
		Controller.consume_gameplay_button(event)
	var back := event.is_action_pressed("ui_cancel") or ((paused or phase == "result") and event.is_action_pressed("pad_back"))
	if not back or event.is_echo():
		return
	get_viewport().set_input_as_handled()
	if phase == "result":
		_show_setup()
	else:
		paused = not paused
		if paused:
			_modal_heading.text = "PAUSED"
			_modal_detail.text = "Your match is on hold."
		_refresh_ui()
		if paused:
			_resume.grab_focus()


func _unhandled_input(_event: InputEvent) -> void:
	pass


func _leave_gallery() -> void:
	Boot.map_open = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/range_select.tscn")


func _build_arena_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 8
	add_child(layer)
	_score_label = _hud_text("Score",30,COOL,Control.PRESET_CENTER_TOP,23)
	_detail_label = _hud_text("MatchClock",16,Color("E0EAF0"),Control.PRESET_CENTER_TOP,65)
	_callout = _hud_text("RoundCallout",32,WARM,Control.PRESET_CENTER,-117)
	for label in [_score_label,_detail_label,_callout]:
		layer.add_child(label)
		label.set_anchors_preset(Control.PRESET_CENTER if label == _callout else Control.PRESET_CENTER_TOP)
		label.offset_left = -355
		label.offset_right = 355
		label.offset_top = -117 if label == _callout else (23 if label == _score_label else 65)
	BACKING.behind([_score_label,_detail_label],false,Vector2(12,8),400.0)
	BACKING.behind([_net_label])
	BACKING.behind([_health_label,_health_fill],true,Vector2(10,5),280.0)
	BACKING.behind([_weapon_label])
	BACKING.behind([_ammo_label,_action_hint])
	_setup = SETUP.new()
	layer.add_child(_setup)
	_setup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_setup.start_requested.connect(_start_match)
	_setup.back_requested.connect(_leave_gallery)

	_overlay = CenterContainer.new()
	layer.add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color("242B37")
	skin.set_corner_radius_all(12)
	skin.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel",skin)
	_overlay.add_child(panel)
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.x = 360
	stack.add_theme_constant_override("separation",12)
	panel.add_child(stack)
	_modal_heading = Label.new()
	_modal_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_modal_heading.add_theme_font_size_override("font_size",29)
	stack.add_child(_modal_heading)
	_modal_detail = Label.new()
	_modal_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(_modal_detail)
	_resume = _button(stack,"RESUME",func() -> void:
		paused = false
		_refresh_ui())
	Settings.add_pause_button(_resume)
	_rematch = _button(stack,"REMATCH",func() -> void: _start_match(rules))
	_change_rules = _button(stack,"MATCH SETUP",_show_setup)
	_gallery = _button(stack,"BACK TO LOCAL GAMES",_leave_gallery)


func _hud_text(id: String, size: int, color: Color, _anchor: int, _y: int) -> Label:
	var caption := Label.new()
	caption.name = id
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.add_theme_font_size_override("font_size",size)
	caption.add_theme_color_override("font_color",color)
	HUD_PREFS.contrast_label(caption)
	return caption


func _button(parent: VBoxContainer, title: String, action: Callable) -> Button:
	var control := Button.new()
	control.text = title
	control.custom_minimum_size.y = 42
	control.pressed.connect(action)
	parent.add_child(control)
	return control

