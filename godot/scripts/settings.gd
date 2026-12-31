extends Node

signal changed

const QUALITY := preload("res://scripts/graphics_quality.gd")
const PERF_OVERLAY := preload("res://scripts/perf_overlay.gd")
const MENU_PATH := "res://scripts/settings_menu.gd"

const BIND_ACTIONS := {
	"move_forward": "Move forward", "move_back": "Move back",
	"move_left": "Move left", "move_right": "Move right",
	"jump": "Jump", "sprint": "Sprint", "crouch": "Crouch",
	"attack": "Primary action", "weapon_aim": "Aim", "reload": "Reload", "interact": "Use / Revive",
	"weapon_next": "Next slot", "weapon_prev": "Previous slot",
	"toggle_camera_view": "Switch perspective", "swap_camera_shoulder": "Swap shoulder", "kick": "Kick / Shove",
}
const PAD_BIND_ACTIONS := {
	"jump": "Jump", "sprint": "Sprint", "crouch": "Crouch",
	"attack": "Primary action", "weapon_aim": "Aim", "reload": "Reload",
	"weapon_next": "Next slot", "weapon_prev": "Previous slot",
	"pad_context": "Map", "toggle_camera_view": "Switch perspective", "swap_camera_shoulder": "Swap shoulder (aiming)",
	"kick": "Kick / Shove",
}
## These may sit on the same key or button as the kick. On foot it kicks. In a vehicle or a menu,
## or while aiming with a controller, it does the other.
const SHARED_WITH_KICK := ["toggle_camera_view", "swap_camera_shoulder"]
const PAD_BUTTON_LABELS := {
	JOY_BUTTON_A: "A / Cross", JOY_BUTTON_B: "B / Circle", JOY_BUTTON_X: "X / Square",
	JOY_BUTTON_Y: "Y / Triangle", JOY_BUTTON_BACK: "View / Create",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_LEFT_SHOULDER: "LB / L1", JOY_BUTTON_RIGHT_SHOULDER: "RB / R1",
}
## These have a name, but nothing can be put on them.
const PAD_CROSS_LABELS := {
	JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down",
	JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right", JOY_BUTTON_START: "Menu / Options",
}
const WINDOW_MODES := ["Default", "Windowed", "Borderless", "Fullscreen"]
const RESOLUTIONS := ["Default", "1280x720", "1600x900", "1920x1080", "2560x1440"]
const FPS_CAPS := [0, 30, 60, 120, 144, 165, 240]
const Crosshair := preload("res://scripts/hud/crosshair_style.gd")
const DAMAGE_NUMBERS := ["Add up", "Each hit", "Off"]
const AUDIO_BUSES := {"master": "Master", "effects": "Effects", "music": "Music", "ui": "UI", "ambient": "Ambient"}
const LIMITS := {
	"look_sens": Vector2(0.05, 4.0), "aim_sens": Vector2(0.05, 2.0),
	"fov_first": Vector2(60, 110), "fov_third": Vector2(60, 110), "shake": Vector2(0, 1), "bob": Vector2(0, 1),
	"pad_horizontal": Vector2(0.15, 2.5), "pad_vertical": Vector2(0.15, 2.5), "pad_aim": Vector2(0.15, 1.5),
	"pad_deadzone_min": Vector2(0.03, 0.35), "pad_deadzone_max": Vector2(0.65, 1.0),
	"brightness": Vector2(0.7, 1.3), "hud_scale": Vector2(0.85, 1.25), "reticle_size": Vector2(0.6, 1.6),
	"reticle_length": Vector2(1, 20), "reticle_thickness": Vector2(1, 6), "reticle_gap": Vector2(0, 12), "reticle_dot": Vector2(0, 8), "reticle_opacity": Vector2(0.2, 1),
	"master": Vector2(0, 1), "effects": Vector2(0, 1), "music": Vector2(0, 1), "ui": Vector2(0, 1), "ambient": Vector2(0, 1),
}
const DISPLAY_KEYS := ["window_mode", "resolution"]
## Chosen outside the settings menu, so restoring the defaults leaves them alone.
const KEPT_ON_RESET := ["shoulder_framing_v2", "lobby_wallpaper_mode", "lobby_wallpaper", "lobby_wallpaper_favorites", "lobby_wallpaper_timer"]

var defaults: Dictionary = {
	"look_sens": 1.0, "aim_sens": 0.75, "invert_y": false,
	"toggle_aim": false, "toggle_crouch": false, "toggle_sprint": false, "binds": {},
	"start_first_person": false, "aim_down_sights": false, "shoulder_framing_v2": true, "fov_first": 80.0, "fov_third": 80.0, "shoulder_left": false, "shake": 1.0, "bob": 1.0,
	"window_mode": "Default", "resolution": "Default", "fps_cap": 0, "vsync": true, "brightness": 1.0, "quality": "High", "show_perf": false,
	"master": 1.0, "effects": 1.0, "music": 1.0, "ui": 1.0, "ambient": 1.0, "night_mix": false,
	"mute_master": false, "mute_effects": false, "mute_music": false, "mute_ui": false, "mute_ambient": false,
	"hud_scale": 1.0, "reticle_color": "White", "reticle_size": 1.0,
	"reticle_shape": "Cross", "reticle_length": 4.0, "reticle_thickness": 1.5, "reticle_gap": 0.0, "reticle_dot": 2.0,
	"reticle_outline": true, "reticle_opacity": 0.9, "reticle_motion": "Full", "damage_numbers": "Add up", "hit_sounds": false,
	"high_contrast": false, "hud_always": false, "reduced_flashes": false,
	"global_chat": true, "party_notifications": true, "dev_mode": false, "dev_weather": "Auto", "dev_season": "Auto",
	"lobby_wallpaper_mode": "single", "lobby_wallpaper": "highway_dusk", "lobby_wallpaper_favorites": [], "lobby_wallpaper_timer": 60,
	"pad_horizontal": 1.0, "pad_vertical": 0.8, "pad_aim": 0.65,
	"pad_deadzone_min": 0.12, "pad_deadzone_max": 0.98, "pad_curve": "Standard", "pad_invert_y": false, "pad_binds": {},
}
var values: Dictionary = {}
var _current: Dictionary = {}
var _input_defaults: Dictionary = {}
var _mutable_keys: Array[StringName] = []
var _night_effects: Dictionary = {}  # Bus name -> its Night Mix compressor
var _ui: AudioStreamPlayer
var _brightness_plane: ColorRect
var _launch_window: Dictionary
var _window_before_preview: Dictionary = {}
var _display_key := ""
var _vsync_set := -1
var _quality: Node
var _perf: CanvasLayer
var _menu_layer: CanvasLayer
var _menu_is_live := false
var _before_menu: Dictionary = {}
var _settings_path := "user://xenia-settings.cfg"


func _ready() -> void:
	if "--settings-qa" in OS.get_cmdline_user_args():
		_settings_path = "user://xenia-settings-qa.cfg"
	_launch_window = _window_state()
	for action in InputMap.get_actions():
		if not String(action).begins_with("ui_"):
			_input_defaults[action] = InputMap.action_get_events(action).duplicate()
	for key in BIND_ACTIONS:
		_mutable_keys.append(StringName(key))
	for key in PAD_BIND_ACTIONS:
		if StringName(key) not in _mutable_keys:
			_mutable_keys.append(StringName(key))
	_make_audio()
	_make_brightness()
	get_tree().node_added.connect(_route_ambience)
	if DisplayServer.get_name() != "headless":
		_quality = QUALITY.new()
		add_child(_quality)
		_perf = PERF_OVERLAY.new()
		add_child(_perf)
	var cfg := ConfigFile.new()
	var saved: Dictionary = {}
	if cfg.load(_settings_path) == OK and cfg.has_section("settings"):
		for key in cfg.get_section_keys("settings"):
			saved[key] = cfg.get_value("settings", key)
	# Legacy builds defaulted to entering first person when aiming. The new
	# shoulder-first presentation uses the existing option, not a second one.
	if not saved.get("shoulder_framing_v2",false):
		saved["aim_down_sights"]=false
		saved["shoulder_framing_v2"]=true
	# Ambience used to share the effects slider, so it starts at the level the player already chose.
	if saved.has("effects") and not saved.has("ambient"):
		saved["ambient"] = saved["effects"]
	values = _validated(saved)
	Boot.camera_first_person = bool(values["start_first_person"])
	Boot.camera_left_shoulder = bool(values["shoulder_left"])
	_current = values.duplicate(true)
	if _current["window_mode"] == "Default":
		_display_key = _display_id(_current)
	_apply_runtime(true)


func get_value(key: String) -> Variant:
	if key == "dev_mode" and not DevMode.owner_session():
		return false
	return _current.get(key, defaults.get(key))


func preview(draft: Dictionary) -> void:
	var next := _validated(draft)
	if _display_id(next) != _display_id(values) and _window_before_preview.is_empty():
		_window_before_preview = _window_state()
	_current = next
	_apply_runtime(true)


## Lets the player see and hear a change before saving it. The window and the bindings wait for Apply.
func preview_live(draft: Dictionary) -> void:
	var next := _validated(draft)
	for key: String in DISPLAY_KEYS + ["binds", "pad_binds"]:
		next[key] = values[key]
	_current = next
	_apply_runtime(true, false)


func commit(draft: Dictionary) -> bool:
	var next := _validated(draft)
	if not _save(next):
		restore()
		return false
	if values["start_first_person"] != next["start_first_person"]:
		Boot.camera_first_person = bool(next["start_first_person"])
	if values["shoulder_left"] != next["shoulder_left"]:
		Boot.camera_left_shoulder = bool(next["shoulder_left"])
	values = next
	_current = next.duplicate(true)
	_window_before_preview.clear()
	_apply_runtime(true)
	return true


## Save choices made outside the settings menu, such as the lobby wallpaper. Nothing else is reapplied.
func remember(changes: Dictionary) -> bool:
	var draft := values.duplicate(true)
	draft.merge(changes, true)
	values = _validated(draft)
	for key in changes:
		_current[key] = values[key]
	return _save(values)


func restore_defaults() -> bool:
	var fresh := defaults.duplicate(true)
	for key: String in KEPT_ON_RESET:
		fresh[key] = values[key]
	return commit(fresh)


func _save(data: Dictionary) -> bool:
	var cfg := ConfigFile.new()
	for key in data:
		cfg.set_value("settings", key, data[key])
	return cfg.save(_settings_path) == OK


func restore() -> void:
	_current = values.duplicate(true)
	if not _window_before_preview.is_empty():
		_apply_window_state(_window_before_preview)
		_display_key = _display_id(_current)
	_window_before_preview.clear()
	_apply_runtime(true)


func preview_brightness(value: float) -> void:
	_set_brightness(clampf(value, 0.7, 1.3))


func _validated(draft: Dictionary) -> Dictionary:
	var next := defaults.duplicate(true)
	for key in defaults:
		if not draft.has(key):
			continue
		var raw: Variant = draft[key]
		if key in LIMITS and (raw is float or raw is int) and is_finite(float(raw)):
			var bounds: Vector2 = LIMITS[key]
			next[key] = clampf(float(raw), bounds.x, bounds.y)
		elif defaults[key] is bool and raw is bool:
			next[key] = raw
	# Keep a saved owner preference across boot, before the account session is restored.
	if Account.signed_in and not DevMode.owner_session():
		next["dev_mode"] = false
	for key in ["window_mode", "resolution", "fps_cap", "reticle_shape", "reticle_motion", "damage_numbers", "pad_curve", "quality", "lobby_wallpaper_mode", "lobby_wallpaper_timer", "dev_weather", "dev_season"]:
		var choices: Array = {
			"window_mode": WINDOW_MODES, "resolution": RESOLUTIONS,
			"fps_cap": FPS_CAPS, "reticle_shape": Crosshair.SHAPES, "reticle_motion": Crosshair.MOTIONS, "damage_numbers": DAMAGE_NUMBERS, "pad_curve": ["Standard", "Linear"], "quality": QUALITY.LEVELS,
			"lobby_wallpaper_mode": ["single", "rotate_favorites"], "lobby_wallpaper_timer": [0, 45, 60],
			"dev_weather": DevMode.weather_choices(), "dev_season": DevMode.season_choices(),
		}[key]
		if draft.get(key) in choices:
			next[key] = draft[key]
	if Crosshair.is_color(draft.get("reticle_color")):
		next["reticle_color"] = draft["reticle_color"]
	# lobby_wallpapers.gd knows which wallpapers exist; an unknown one falls back there.
	if draft.get("lobby_wallpaper") is String:
		next["lobby_wallpaper"] = draft["lobby_wallpaper"]
	if draft.get("lobby_wallpaper_favorites") is Array:
		for id: Variant in draft["lobby_wallpaper_favorites"]:
			if id is String and id not in next["lobby_wallpaper_favorites"]:
				next["lobby_wallpaper_favorites"].append(id)
	var binds: Variant = draft.get("binds")
	if binds is Dictionary:
		var clean: Dictionary = next["binds"]
		for action in BIND_ACTIONS:
			var token: Variant = binds.get(action)
			if token is String and _event_for(token) != null:
				clean[action] = token
		# Resolve against the complete set so a valid new pairing can reuse a
		# key another action was already moved off. Re-check restored defaults.
		var stable := false
		while not stable:
			stable = true
			for action in clean.keys():
				if not _binding_issue(action, clean[action], next).is_empty():
					clean.erase(action)
					stable = false
	var requested_pad: Variant = draft.get("pad_binds")
	if requested_pad is Dictionary:
		var clean_pad: Dictionary = next["pad_binds"]
		for action in PAD_BIND_ACTIONS:
			var token: Variant = requested_pad.get(action)
			if token is String and _pad_event_for(token) != null:
				clean_pad[action] = token
		var stable := false
		while not stable:
			stable = true
			for action in clean_pad.keys():
				if not _pad_binding_issue(action, clean_pad[action], next).is_empty():
					clean_pad.erase(action)
					stable = false
	return next


func _display_id(data: Dictionary) -> String:
	return "%s:%s" % [data["window_mode"], data["resolution"]]


func _window_state() -> Dictionary:
	return {"mode": DisplayServer.window_get_mode(), "size": DisplayServer.window_get_size(),
		"position": DisplayServer.window_get_position(),
		"borderless": DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_BORDERLESS)}


func _apply_window_state(state: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, state["borderless"])
	DisplayServer.window_set_size(state["size"])
	DisplayServer.window_set_position(state["position"])
	DisplayServer.window_set_mode(state["mode"])


func _apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _vsync_set != int(_current["vsync"]):
		_vsync_set = int(_current["vsync"])
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if _current["vsync"] else DisplayServer.VSYNC_DISABLED)
	var key := _display_id(_current)
	if key == _display_key:
		return
	_display_key = key
	match String(_current["window_mode"]):
		"Default":
			_apply_window_state(_launch_window)
		"Borderless":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		"Fullscreen":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		"Windowed":
			var usable := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
			var size := Vector2i(1600, 900)
			var dimensions := String(_current["resolution"]).split("x")
			if dimensions.size() == 2:
				size = Vector2i(int(dimensions[0]), int(dimensions[1]))
			size = size.min(Vector2i(maxi(640, usable.size.x - 36), maxi(360, usable.size.y - 80)))
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_size(size)
			DisplayServer.window_set_position(usable.position + (usable.size - size) / 2)


func _apply_runtime(apply_display: bool, apply_binds := true) -> void:
	if apply_display:
		_apply_display()
		Engine.max_fps = int(_current["fps_cap"])
	for key: String in AUDIO_BUSES:
		var index := _bus(AUDIO_BUSES[key])
		var amount := float(_current[key])
		AudioServer.set_bus_mute(index, amount <= 0.001 or bool(_current["mute_" + key]))
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(amount, 0.001)))
	for label: String in _night_effects:
		AudioServer.set_bus_effect_enabled(_bus(label), _night_effects[label], _current["night_mix"])
	_set_brightness(float(_current["brightness"]))
	if _quality:
		_quality.apply(String(_current["quality"]))
	if _perf and _perf.visible != bool(_current["show_perf"]):
		_perf.set_shown(bool(_current["show_perf"]))
	if apply_binds:
		_apply_bindings()
	changed.emit()


## The bus with this name, made now if nothing has made it yet.
func _bus(label: String) -> int:
	var index := AudioServer.get_bus_index(label)
	if index < 0:
		index = AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(index, label)
	return index


## Background beds ask for the Effects bus. Move them to their own bus as they join the scene.
func _route_ambience(node: Node) -> void:
	if not (node is AudioStreamPlayer or node is AudioStreamPlayer3D):
		return
	var parent := node.get_parent()
	var looping: bool = node is AudioStreamPlayer and node.autoplay
	if node.name == &"FieldAmbience" or looping or (parent and parent.name == &"RegionAmbience"):
		_bus("Ambient")
		node.bus = &"Ambient"


func _make_audio() -> void:
	for label: String in AUDIO_BUSES.values():
		_bus(label)
	for label in ["Effects", "Ambient"]:
		var index := _bus(label)
		var compressor := AudioEffectCompressor.new()
		compressor.threshold = -23.0
		compressor.ratio = 3.8
		compressor.attack_us = 2500.0
		compressor.release_ms = 130.0
		compressor.gain = 0.0
		_night_effects[label] = AudioServer.get_bus_effect_count(index)
		AudioServer.add_bus_effect(index, compressor)
		AudioServer.set_bus_effect_enabled(index, _night_effects[label], false)
	if DisplayServer.get_name() == "headless":
		return
	_ui = AudioStreamPlayer.new()
	_ui.bus = &"UI"
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = 22050
	var pcm := PackedByteArray()
	var frames := 1320
	pcm.resize(frames * 2)
	for i in frames:
		var t := float(i) / float(wave.mix_rate)
		var envelope := minf(1.0, float(i) / 50.0) * pow(1.0 - float(i) / frames, 2.8)
		pcm.encode_s16(i * 2, int(2300.0 * envelope * (0.75 * sin(TAU * 520.0 * t) + 0.25 * sin(TAU * 780.0 * t))))
	wave.data = pcm
	_ui.stream = wave
	add_child(_ui)


func play_ui() -> void:
	if _ui:
		_ui.play()


func _make_brightness() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	_brightness_plane = ColorRect.new()
	_brightness_plane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_brightness_plane.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_nearest;
uniform float brightness = 1.0;
void fragment() {
	vec3 scene = texture(scene_color, SCREEN_UV).rgb;
	COLOR = vec4(pow(clamp(scene, vec3(0.0), vec3(1.0)), vec3(1.0 / brightness)), 1.0);
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	_brightness_plane.material = material
	_brightness_plane.hide()
	layer.add_child(_brightness_plane)


func _set_brightness(amount: float) -> void:
	if _brightness_plane:
		_brightness_plane.visible = not is_equal_approx(amount, 1.0)
		_brightness_plane.material.set_shader_parameter(&"brightness", amount)


func _token_for(e: InputEvent) -> String:
	if e is InputEventKey:
		var key: int = e.physical_keycode if e.physical_keycode != 0 else e.keycode
		if not key:
			return ""
		return "key:%d" % key
	if e is InputEventMouseButton and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT,
			MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN,
			MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]:
		return "mouse:%d" % e.button_index
	return ""


func _event_for(token: String) -> InputEvent:
	var parts := token.split(":")
	if parts.size() != 2 or not parts[1].is_valid_int():
		return null
	var code := int(parts[1])
	if parts[0] == "key" and code > 0 and code < 0x800000 and not OS.get_keycode_string(code).is_empty():
		var e := InputEventKey.new()
		e.physical_keycode = code
		return e
	if parts[0] == "mouse" and code in [1, 2, 3, 4, 5, 8, 9]:
		var e := InputEventMouseButton.new()
		e.button_index = code
		return e
	return null


static func _may_share(action: String, other: String) -> bool:
	return action == "kick" and other in SHARED_WITH_KICK or other == "kick" and action in SHARED_WITH_KICK


# The kick came later than the bindings some players had already saved. Whatever they put on its
# key, or on the new one for the view, stays theirs alone.
func _is_taken(action: String, event: InputEvent, custom: Dictionary, is_pad: bool) -> bool:
	if action not in ["kick", "toggle_camera_view"]:
		return false
	var token := _pad_token_for(event) if is_pad else _token_for(event)
	return custom.keys().any(func(other: String) -> bool: return other != action and custom[other] == token and not _may_share(action, other))


func _binding_issue(action: String, token: String, draft: Dictionary) -> String:
	var e := _event_for(token)
	if e == null:
		return "Use a key or mouse button."
	if e is InputEventKey and e.physical_keycode in [KEY_ESCAPE, KEY_TAB, KEY_M, KEY_T, KEY_ENTER, KEY_KP_ENTER, KEY_F2, KEY_F4, KEY_F10]:
		return "That key is reserved for menus or chat."
	if e is InputEventMouseButton and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] \
			and action not in ["weapon_next", "weapon_prev"]:
		return "Use a key or mouse button for this action."
	var custom: Dictionary = draft.get("binds", {})
	for other in _input_defaults:
		if String(other) == action or _may_share(action, String(other)):
			continue
		if custom.has(String(other)):
			if custom[String(other)] == token:
				return "Already used by %s." % BIND_ACTIONS.get(String(other), String(other).replace("_", " ").capitalize())
		else:
			for event: InputEvent in _input_defaults[other]:
				if _token_for(event) == token:
					return "Already used by %s." % BIND_ACTIONS.get(String(other), String(other).replace("_", " ").capitalize())
	return ""


func capture_binding(action: String, event: InputEvent, draft: Dictionary) -> String:
	if not BIND_ACTIONS.has(action):
		return "That action cannot be rebound."
	if event is InputEventWithModifiers and (event.alt_pressed or event.meta_pressed \
			or (event.ctrl_pressed and not (event is InputEventKey and event.physical_keycode == KEY_CTRL)) \
			or (event.shift_pressed and not (event is InputEventKey and event.physical_keycode == KEY_SHIFT))):
		return "Use a single key or mouse button."
	var token := _token_for(event)
	var error := _binding_issue(action, token, draft)
	if error.is_empty():
		var bindings: Dictionary = draft.get("binds", {})
		bindings[action] = token
		draft["binds"] = bindings
	return error


## The HUD asks for the same few keys many times a frame, and looking one up in the keyboard's
## layout is slow. An answer is kept for a second, or until the key is bound anew.
var _labels: Dictionary[String, Array] = {}  # action -> [bound to, until when, words]


func binding_label(action: String, draft: Dictionary) -> String:
	var bound := String((draft.get("binds", {}) as Dictionary).get(action, ""))
	var known: Array = _labels.get(action, [])
	if not known.is_empty() and known[0] == bound and Time.get_ticks_msec() < int(known[1]):
		return known[2]
	var words := _binding_words(action, draft)
	_labels[action] = [bound, Time.get_ticks_msec() + 1000, words]
	return words


func _binding_words(action: String, draft: Dictionary) -> String:
	var bindings: Dictionary = draft.get("binds", {})
	var list: Array = [_event_for(String(bindings[action]))] if bindings.has(action) else _input_defaults.get(action, [])
	var names: PackedStringArray = []
	for e in list:
		if e is InputEventKey:
			var code: int = e.keycode
			if e.physical_keycode != KEY_NONE:
				code = e.physical_keycode if DisplayServer.get_name() == "headless" else DisplayServer.keyboard_get_keycode_from_physical(e.physical_keycode)
			var word := OS.get_keycode_string(code)
			if word != "" and word not in names:  # Some actions list one key twice, by place and by letter.
				names.append(word)
		elif e is InputEventMouseButton:
			names.append({1: "Left Mouse", 2: "Right Mouse", 3: "Middle Mouse",
				4: "Wheel Up", 5: "Wheel Down", 8: "Mouse 4", 9: "Mouse 5"}.get(int(e.button_index), "Mouse"))
	return " / ".join(names)


func _pad_token_for(event: InputEvent) -> String:
	if event is InputEventJoypadButton and PAD_BUTTON_LABELS.has(event.button_index):
		return "button:%d" % event.button_index
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT] and event.axis_value >= 0.65:
		return "trigger:%d" % event.axis
	return ""


func _pad_event_for(token: String) -> InputEvent:
	var parts := token.split(":")
	if parts.size() != 2 or not parts[1].is_valid_int():
		return null
	var code := int(parts[1])
	if parts[0] == "button" and PAD_BUTTON_LABELS.has(code):
		var event := InputEventJoypadButton.new()
		event.device = -1
		event.button_index = code
		return event
	if parts[0] == "trigger" and code in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		var event := InputEventJoypadMotion.new()
		event.device = -1
		event.axis = code
		event.axis_value = 1.0
		return event
	return null


func _pad_binding_issue(action: String, token: String, draft: Dictionary) -> String:
	if _pad_event_for(token) == null:
		return "Press a controller button or pull a trigger. Menu and D-pad stay reserved."
	if action == "pad_context" and token in ["button:%d" % JOY_BUTTON_A, "button:%d" % JOY_BUTTON_B]:
		return "Pick a button other than A or B so you can still navigate menus."
	var custom: Dictionary = draft.get("pad_binds", {})
	for other in PAD_BIND_ACTIONS:
		if other == action or _may_share(action, other):
			continue
		if custom.has(other):
			if custom[other] == token:
				return "Already used by %s." % PAD_BIND_ACTIONS[other]
		else:
			for event: InputEvent in _input_defaults.get(other, []):
				if _pad_token_for(event) == token:
					return "Already used by %s." % PAD_BIND_ACTIONS[other]
	return ""


func plan_pad_binding_swap(action: String, event: InputEvent, draft: Dictionary) -> Dictionary:
	if not PAD_BIND_ACTIONS.has(action):
		return {}
	var token := _pad_token_for(event)
	var custom: Dictionary = draft.get("pad_binds", {})
	var prior := _assigned_pad_token(action, custom)
	if token.is_empty() or prior.is_empty() or token == prior:
		return {}
	for other: String in PAD_BIND_ACTIONS:
		if other == action or _assigned_pad_token(other, custom) != token:
			continue
		var swapped := custom.duplicate()
		swapped[action] = token
		swapped[other] = prior
		var candidate := {"pad_binds": swapped}
		var issue := _pad_binding_issue(action, token, candidate)
		if issue.is_empty():
			issue = _pad_binding_issue(other, prior, candidate)
		if not issue.is_empty():
			return {"issue": "%s: %s" % [PAD_BIND_ACTIONS[other], issue]}
		return {"bindings": swapped, "other": other}
	return {}


func _assigned_pad_token(action: String, bindings: Dictionary) -> String:
	if bindings.has(action):
		return String(bindings[action])
	for event: InputEvent in _input_defaults.get(action, []):
		var token := _pad_token_for(event)
		if not token.is_empty():
			return token
	return ""


func capture_pad_binding(action: String, event: InputEvent, draft: Dictionary) -> String:
	if not PAD_BIND_ACTIONS.has(action):
		return "That controller action cannot be rebound."
	var token := _pad_token_for(event)
	var issue := _pad_binding_issue(action, token, draft)
	if issue.is_empty():
		var bindings: Dictionary = draft.get("pad_binds", {})
		bindings[action] = token
		draft["pad_binds"] = bindings
	return issue


func pad_binding_label(action: String, draft: Dictionary) -> String:
	var custom: Dictionary = draft.get("pad_binds", {})
	var events: Array = [_pad_event_for(String(custom[action]))] if custom.has(action) else _input_defaults.get(action, [])
	var names: PackedStringArray = []
	for event in events:
		if event is InputEventJoypadButton and PAD_BUTTON_LABELS.has(event.button_index):
			names.append(PAD_BUTTON_LABELS[event.button_index])
		elif event is InputEventJoypadButton and PAD_CROSS_LABELS.has(event.button_index):
			names.append(PAD_CROSS_LABELS[event.button_index])
		elif event is InputEventJoypadMotion:
			if event.axis == JOY_AXIS_TRIGGER_LEFT:
				names.append("LT / L2")
			elif event.axis == JOY_AXIS_TRIGGER_RIGHT:
				names.append("RT / R2")
	return " / ".join(names) if not names.is_empty() else "Unbound"


func _apply_bindings() -> void:
	var keys: Dictionary = _current["binds"]
	var pad: Dictionary = _current["pad_binds"]
	for action in _mutable_keys:
		Input.action_release(action)
		InputMap.action_erase_events(action)
		var name := String(action)
		for event: InputEvent in _input_defaults.get(action, []):
			var is_pad := event is InputEventJoypadMotion or event is InputEventJoypadButton
			if _is_taken(name, event, pad if is_pad else keys, is_pad):
				continue
			if (is_pad and not pad.has(name)) or (not is_pad and not keys.has(name)):
				InputMap.action_add_event(action, event)
		if keys.has(name):
			var event := _event_for(keys[name])
			if event != null:
				InputMap.action_add_event(action, event)
		if pad.has(name):
			var event := _pad_event_for(pad[name])
			if event != null:
				InputMap.action_add_event(action, event)


# --- Settings during play ---------------------------------------------------------------

func menu_open() -> bool:
	return is_instance_valid(_menu_layer)


## Adds a Settings button under a pause menu's Resume button, and shows it whenever Resume shows.
func add_pause_button(resume: Button) -> Button:
	var button := Button.new()
	button.text = "SETTINGS"
	button.custom_minimum_size = resume.custom_minimum_size
	button.visible = resume.visible
	button.add_theme_font_size_override("font_size", resume.get_theme_font_size("font_size"))
	resume.add_sibling(button)
	resume.visibility_changed.connect(func() -> void: button.visible = resume.visible)
	button.pressed.connect(open_menu.bind(button))
	button.add_to_group(&"pause_settings")
	return button


## Opens the settings over the running scene. Without a pause menu behind it, the player's
## controls are held the same way the full map holds them.
func open_menu(return_focus: Control = null) -> void:
	var scene := get_tree().current_scene
	if menu_open() or scene == null:
		return
	_menu_is_live = return_focus == null
	_before_menu = {"mouse": Input.mouse_mode, "map": Boot.map_open}
	_menu_layer = CanvasLayer.new()
	_menu_layer.layer = 30
	_menu_layer.add_to_group(&"over_the_hud")  # See hud_curtain.gd.
	_menu_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	var menu: Control = load(MENU_PATH).new()
	menu.in_game = true
	_menu_layer.add_child(menu)
	# Last in the scene, so it hears input before the game does.
	scene.add_child(_menu_layer)
	preload("res://scripts/world_gen/weekly_modifiers.gd").show_pause_badge(_menu_layer)
	menu.dismissed.connect(_close_menu.bind(return_focus))
	_hold_controls()
	menu.open()


## Closes the settings as its own button does, so unsaved changes are still asked about.
func close_menu() -> void:
	if menu_open():
		_menu_layer.get_child(0).request_close()


func _close_menu(return_focus: Control) -> void:
	_menu_layer.queue_free()
	_menu_layer = null
	if _menu_is_live:
		_menu_is_live = false
		Boot.map_open = _before_menu["map"]
		Input.mouse_mode = _before_menu["mouse"]
	elif is_instance_valid(return_focus) and return_focus.is_visible_in_tree():
		return_focus.grab_focus()


func _hold_controls() -> void:
	if _menu_is_live:
		Boot.map_open = true
		if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(_delta: float) -> void:
	# A respawn can take the pointer back while the settings are open.
	if menu_open():
		_hold_controls()
	elif _menu_is_live:
		# The scene ended with the settings still open.
		_menu_is_live = false
		Boot.map_open = false


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F10):
		return
	var scene := get_tree().current_scene
	if scene == null or menu_open() or scene.scene_file_path == "res://scenes/lobby.tscn":
		return
	get_viewport().set_input_as_handled()
	# Modes with a pause menu open settings from there, and a timed run is never interrupted.
	for button: Button in get_tree().get_nodes_in_group(&"pause_settings"):
		if button.is_visible_in_tree():
			open_menu(button)
		return
	if scene.get("_round_active") != true:
		open_menu()


## See graphics_quality.gd.
func limit_sight(piece: GeometryInstance3D, far: float, slack := 0.0) -> void:
	if _quality:
		_quality.limit_sight(piece, far, slack)
