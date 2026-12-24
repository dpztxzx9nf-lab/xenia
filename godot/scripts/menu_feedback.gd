extends Node
## UI-only interaction polish. Sound stays on the existing UI bus and input never waits for animation.
const BOUND := &"_xenia_menu_feedback_bound"
const FADE_BOUND := &"_xenia_menu_feedback_fade"
const PRESS_TWEEN := &"_xenia_menu_feedback_press"
const PRESS_BASE := &"_xenia_menu_feedback_base"
const PANEL_ALPHA := &"_xenia_menu_panel_alpha"
const PANEL_TWEEN := &"_xenia_menu_panel_tween"
static var _move_player: AudioStreamPlayer
static var _select_player: AudioStreamPlayer
static var _last_move := -1000
static var _last_select := -1000
var _scope: Control
var _panels: Array = []


static func install(scope: Control, panels: Array = []) -> void:
	if scope.get_node_or_null("MenuFeedback") != null:
		return
	var hook := Node.new()
	hook.name = "MenuFeedback"
	hook.set_script(load("res://scripts/menu_feedback.gd"))
	hook.set("_scope", scope)
	hook.set("_panels", panels)
	scope.add_child(hook)


func _ready() -> void:
	for button in _scope.find_children("*", "BaseButton", true, false):
		_bind(button as BaseButton)
	get_tree().node_added.connect(_node_added)
	_watch_panel(_scope)
	for panel in _panels:
		if is_instance_valid(panel) and panel is Control:
			_watch_panel(panel)


func _node_added(node: Node) -> void:
	if node is BaseButton and _scope.is_ancestor_of(node):
		_bind(node as BaseButton)


func _bind(button: BaseButton) -> void:
	if button.has_meta(BOUND):
		return
	button.set_meta(BOUND, true)
	button.mouse_entered.connect(_hover.bind(button))
	button.focus_entered.connect(_hover.bind(button))
	button.button_down.connect(_press.bind(button))
	if button is OptionButton:
		button.item_selected.connect(_option_selected.bind(button))


func _interactive(button: BaseButton) -> bool:
	return is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled


func _hover(button: BaseButton) -> void:
	if _interactive(button) and button.get_window().has_focus():
		_sound(false)


func _option_selected(_index: int, button: BaseButton) -> void:
	if _interactive(button) and button.get_window().has_focus():
		_sound(true)


func _press(button: BaseButton) -> void:
	if not _interactive(button):
		return
	# Animate only paint, not size, layout, hit area or focus.
	var earlier: Tween = button.get_meta(PRESS_TWEEN) if button.has_meta(PRESS_TWEEN) else null
	var baseline: Color = button.get_meta(PRESS_BASE, button.self_modulate)
	if earlier != null and earlier.is_valid():
		earlier.kill()
	else:
		baseline = button.self_modulate
	button.set_meta(PRESS_BASE, baseline)
	button.self_modulate = Color(baseline.r * 0.90, baseline.g * 0.90, baseline.b * 0.90, baseline.a)
	var tween := button.create_tween()
	tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(button, "self_modulate", baseline, 0.085)
	button.set_meta(PRESS_TWEEN, tween)
	if button.get_window().has_focus():
		_sound(true)


func _watch_panel(panel: Control) -> void:
	if panel.has_meta(FADE_BOUND):
		return
	panel.set_meta(FADE_BOUND, true)
	panel.set_meta(PANEL_ALPHA, panel.modulate.a)
	panel.visibility_changed.connect(_panel_changed.bind(panel))
	if panel.is_visible_in_tree():
		_panel_changed(panel)


func _panel_changed(panel: Control) -> void:
	var previous: Tween = panel.get_meta(PANEL_TWEEN) if panel.has_meta(PANEL_TWEEN) else null
	if previous != null and previous.is_valid():
		previous.kill()
	var alpha: float = panel.get_meta(PANEL_ALPHA, 1.0)
	panel.modulate.a = alpha
	if not panel.is_visible_in_tree():
		return
	# Near-opaque entrance, immediately interactive; no blocking curtain.
	panel.modulate.a = alpha * 0.90
	var tween := panel.create_tween()
	tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(panel, "modulate:a", alpha, 0.12)
	panel.set_meta(PANEL_TWEEN, tween)


static func confirm(scope: Control) -> void:
	if is_instance_valid(scope) and scope.is_visible_in_tree() and scope.get_window().has_focus():
		_sound(true)


static func _sound(selecting: bool) -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	var ui := AudioServer.get_bus_index("UI")
	if ui < 0 or AudioServer.is_bus_mute(ui) or AudioServer.is_bus_mute(0):
		return false
	var now := Time.get_ticks_msec()
	if selecting:
		if now - _last_select < 55:
			return false
		_last_select = now
	else:
		if now - _last_move < 90 or now - _last_select < 120:
			return false
		_last_move = now
	if is_instance_valid(WorldSfx):
		WorldSfx.play_ui(selecting)
		return true
	_ensure_audio()
	if not is_instance_valid(_select_player) or not is_instance_valid(_move_player):
		return false
	if selecting:
		_move_player.stop()
		_select_player.play()
	else:
		_move_player.play()
	return true


static func _ensure_audio() -> void:
	if is_instance_valid(_move_player) and is_instance_valid(_select_player):
		return
	# Settings already owns the UI bus and volume controls; persistent players
	# let a selection cue finish across an immediate scene change.
	_move_player = AudioStreamPlayer.new()
	_move_player.name = "MenuMoveSound"
	_move_player.bus = &"UI"
	_move_player.stream = _wave(false)
	Settings.add_child(_move_player)
	_select_player = AudioStreamPlayer.new()
	_select_player.name = "MenuSelectSound"
	_select_player.bus = &"UI"
	_select_player.stream = _wave(true)
	Settings.add_child(_select_player)


static func _wave(selecting: bool) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 24000
	var frames := 1800 if selecting else 1008
	var pcm := PackedByteArray()
	pcm.resize(frames * 2)
	var phase := 0.0
	for i in frames:
		var t := float(i) / float(wav.mix_rate)
		var u := float(i) / float(frames - 1)
		var hz := lerpf(410.0, 610.0, u) if selecting else lerpf(530.0, 430.0, u)
		phase += TAU * hz / float(wav.mix_rate)
		var envelope := smoothstep(0.0, 0.003, t) * pow(1.0 - u, 2.4)
		var gain := 2450.0 if selecting else 850.0
		var sample := gain * envelope * (0.85 * sin(phase) + 0.15 * sin(phase * 2.0))
		pcm.encode_s16(i * 2, roundi(sample))
	wav.data = pcm
	return wav
