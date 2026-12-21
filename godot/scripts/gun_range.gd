extends Node3D

const TARGET := preload("res://scripts/range_target.gd")
const PLAYER := preload("res://scenes/player.tscn")
const FLOOR_Y := Boot.PLANET_RADIUS
const SHOT_MASK := 2
const MAX_MARKS := 40
const ROUND_LENGTH := 30.0
const MODE_NAMES := {
	"standard": "STANDARD RANGE",
	"close": "CLOSE RANGE",
	"long": "LONG RANGE",
	"flick": "FLICK SWITCH",
	"track": "MOVING TARGETS",
}
const FLICK_SPOTS: Array[Vector3] = [
	Vector3(0.25, 1.55, -7.0), Vector3(-3.5, 2.25, -7.5),
	Vector3(3.6, 1.48, -8.0), Vector3(-1.4, 1.05, -7.1),
	Vector3(2.1, 2.85, -8.2), Vector3(-3.9, 1.30, -8.1),
	Vector3(0.9, 2.45, -6.8), Vector3(4.4, 2.05, -8.4),
]

var player: CharacterBody3D
var _loadout: CenterContainer
var _picker: OptionButton
var _ammo: Label
var _hit_count: Label
var _crosshair: Label
var _hits := 0
var _shots := 0
var _mode := "standard"
var _is_challenge := false
var _round_active := false
var _round_left := ROUND_LENGTH
var _count_in := 3.0
var _round_label: Label
var _start_prompt: Label
var _results: CenterContainer
var _result_stats: Label
var _retry: Button
var _challenge_target: TARGET
var _next_flick := false
var _flick_index := 0
var _marks: Array[MeshInstance3D] = []
var _mark_mesh: CylinderMesh
var _plate_mark: StandardMaterial3D
var _wall_mark: StandardMaterial3D
var _range_viewport: Viewport
var _previous_msaa := Viewport.MSAA_DISABLED


func _enter_tree() -> void:
	_range_viewport = get_viewport()
	_previous_msaa = _range_viewport.msaa_3d
	if _previous_msaa < Viewport.MSAA_4X:
		_range_viewport.msaa_3d = Viewport.MSAA_4X


func _exit_tree() -> void:
	if is_instance_valid(_range_viewport) and _previous_msaa < Viewport.MSAA_4X and _range_viewport.msaa_3d == Viewport.MSAA_4X:
		_range_viewport.msaa_3d = _previous_msaa


func _ready() -> void:
	_mode = Boot.range_mode if MODE_NAMES.has(Boot.range_mode) else "standard"
	_is_challenge = _mode in ["flick", "track"]
	Boot.map_open = _is_challenge
	_build_range()
	player = PLAYER.instantiate()
	player.practice_range = true
	# At planet height, the default margin is below one position step and the floor can trap the capsule.
	player.safe_margin = 0.012
	player.practice_challenge = _is_challenge
	player.practice_round_fired.connect(_record_shot)
	player.practice_shot = _trace_practice_shot
	player.position = Vector3(0.0, FLOOR_Y + 0.05, 1.0)
	add_child(player)
	player.equip_weapon("m4")

	var rig := Node3D.new()
	rig.set_script(preload("res://scripts/orbit_camera.gd"))
	rig.target = player
	rig.pitch = -0.05
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	camera.current = true
	rig.add_child(camera)
	player.camera_rig = rig
	add_child(rig)
	_build_ui()
	if _is_challenge:
		_crosshair.hide()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(_delta: float) -> void:
	var weapon := String(player.weapon)
	var name_text := String(Weapons.spec(weapon).get("label", "UNARMED"))
	var ammo_text: String = player.ammo_text()
	_ammo.text = "M4  /  UNLIMITED AMMO" if _is_challenge else (name_text if ammo_text.is_empty() else "%s   %s" % [name_text, ammo_text])
	_crosshair.modulate = Color("72E59A") if player.hit_marker > 0.0 else Color.WHITE


func _physics_process(delta: float) -> void:
	if not _is_challenge or _results.visible:
		return
	if not _round_active:
		_count_in = maxf(0.0, _count_in - delta)
		if _count_in > 0.0:
			_start_prompt.text = str(ceili(_count_in))
			return
		_round_active = true
		Boot.map_open = false
		_start_prompt.hide()
		_crosshair.show()
		return
	_round_left = maxf(0.0, _round_left - delta)
	if _round_left <= 0.0:
		_finish_round()
		return
	if _mode == "flick" and _next_flick:
		_next_flick = false
		_flick_index = (_flick_index + 1) % FLICK_SPOTS.size()
		_challenge_target.position = Vector3.UP * FLOOR_Y + FLICK_SPOTS[_flick_index]
	elif _mode == "track":
		var elapsed := ROUND_LENGTH - _round_left
		_challenge_target.position.x = 3.65 * sin(elapsed * 1.5)
		_challenge_target.position.y = FLOOR_Y + 1.80 + 0.44 * sin(elapsed * 2.35)
	_update_round_label()


func _input(event: InputEvent) -> void:
	# Handle Tab before GUI focus navigation can consume it.
	if not _is_challenge and event is InputEventKey and event.pressed and not event.echo:
		var tab: bool = event.physical_keycode == KEY_TAB or event.keycode == KEY_TAB
		if tab and not (event.shift_pressed or event.ctrl_pressed or event.alt_pressed or event.meta_pressed):
			get_viewport().set_input_as_handled()
			_set_loadout(not _loadout.visible)
			return
	if not event.is_action_pressed("ui_cancel"):
		return
	if _loadout.visible and _picker.get_popup().visible:
		return # Let Escape close the weapon dropdown first.
	get_viewport().set_input_as_handled()
	if _loadout.visible:
		_set_loadout(false)
	else:
		_go_back()


func _record_shot() -> void:
	if _round_active:
		_shots += 1


func _accuracy() -> int:
	return roundi(100.0 * float(_hits) / float(maxi(1, _shots)))


func _update_round_label() -> void:
	_round_label.text = "%02ds    %d%% ACCURACY" % [ceili(_round_left), _accuracy()]


func _finish_round() -> void:
	_round_active = false
	Boot.map_open = true
	_crosshair.hide()
	_update_round_label()
	_result_stats.text = "%d HITS   /   %d SHOTS   /   %d%% ACCURACY" % [_hits, _shots, _accuracy()]
	_results.show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_retry.grab_focus()


func _retry_round() -> void:
	get_tree().reload_current_scene()


func _set_loadout(open: bool) -> void:
	if open:
		for i in _picker.item_count:
			if _picker.get_item_metadata(i) == player.weapon:
				_picker.select(i)
				break
	else:
		_picker.get_popup().hide()
	_loadout.visible = open
	_crosshair.visible = not open
	Boot.map_open = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED


func _go_back() -> void:
	Boot.map_open = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/range_select.tscn")


func _build_range() -> void:
	var environment := WorldEnvironment.new()
	var look := Environment.new()
	look.background_mode = Environment.BG_COLOR
	look.background_color = Color("8EA7B3")
	look.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	look.ambient_light_color = Color("F6EBDC")
	look.ambient_light_energy = 0.54
	environment.environment = look
	add_child(environment)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -34, 0)
	sun.light_energy = 0.73
	sun.shadow_enabled = true
	add_child(sun)

	var length := 36.0
	if _mode == "close" or _is_challenge:
		length = 25.0
	elif _mode == "long":
		length = 62.0
	var middle := 7.0 - length * 0.5
	var end := 7.0 - length
	var wall := Boot.matte(Color("626D77"))
	var backstop := Boot.matte(Color("36424E"))
	var floor_mat := Boot.matte(Color("626B71"))
	var trim := Boot.matte(Color("45505A"))
	var accent := Color("F3C46E")
	if _mode == "long":
		accent = Color("D4AC7A")
	elif _mode == "close":
		accent = Color("A6DEBC")
	elif _is_challenge:
		accent = Color("7DC6EC")
	var stripe := Boot.matte(accent)
	_box(Vector3(0, -0.30, middle), Vector3(22, 0.6, length), floor_mat, true)
	_box(Vector3(0, 2.4, end), Vector3(22, 4.8, 0.5), backstop, true)
	_box(Vector3(0, 0.22, end + 0.35), Vector3(21.5, 0.44, 0.2), trim)
	for side in [-1.0, 1.0]:
		_box(Vector3(side * 11, 1.9, middle), Vector3(0.5, 3.8, length), wall, true)
		_box(Vector3(side * 10.72, 0.9, middle), Vector3(0.06, 0.13, length), stripe)
		for i in ceili(length / 9.0):
			var z := 3.0 - i * 9.0
			if z > end + 1.0:
				_box(Vector3(side * 10.63, 1.9, z), Vector3(0.26, 3.8, 0.22), trim)
	_box(Vector3(0, 1.9, 7), Vector3(22, 3.8, 0.5), wall, true)
	_box(Vector3(0, 0.005, -0.8), Vector3(21.3, 0.01, 0.12), stripe)
	for x in [-6.0, -2.0, 2.0, 6.0]:
		_box(Vector3(x, 0.006, (end + 1.6) * 0.5), Vector3(0.07, 0.012, -end - 2.0), stripe)
	var ping := _make_plate_ping()
	if _is_challenge:
		var start := FLICK_SPOTS[0] if _mode == "flick" else Vector3(0, 1.80, -8.6)
		_challenge_target = _add_target(start, ping, false)
		return
	var spots: Array[Vector3] = [
		Vector3(0.65, 1.43, -5.5), Vector3(-3.9, 1.55, -9.0), Vector3(5.3, 1.63, -12.0),
		Vector3(-1.80, 2.05, -17.0), Vector3(-7.4, 1.75, -23.0), Vector3(6.25, 2.32, -25.0),
	]
	if _mode == "close":
		spots.assign([
			Vector3(0.35, 1.55, -3.8), Vector3(-2.9, 1.18, -4.5), Vector3(3.25, 1.65, -4.8),
			Vector3(-5.4, 2.2, -7.5), Vector3(5.7, 1.32, -8.0), Vector3(-0.65, 2.55, -9.8),
		])
	elif _mode == "long":
		spots.assign([
			Vector3(-1.10, 1.55, -16.0), Vector3(3.8, 1.92, -23.0), Vector3(-6.4, 2.40, -29.0),
			Vector3(6.9, 1.67, -35.5), Vector3(-3.6, 1.47, -43.0), Vector3(1.6, 2.4, -50.0),
		])
	for at in spots:
		_add_target(at, ping)


func _add_target(at: Vector3, ping: AudioStreamWAV, stand: bool = true) -> TARGET:
	var target := TARGET.new()
	target.position = at + Vector3.UP * FLOOR_Y
	target.ping = ping
	target.show_stand = stand
	target.struck.connect(_record_hit)
	add_child(target)
	return target


func _box(at: Vector3, size: Vector3, material: Material, solid: bool = false) -> void:
	var mesh := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	mesh.mesh = shape
	mesh.material_override = material
	var world_at := at + Vector3.UP * FLOOR_Y
	if not solid:
		mesh.position = world_at
		add_child(mesh)
		return
	var body := StaticBody3D.new()
	body.position = world_at
	body.collision_layer = 1 | SHOT_MASK
	var collision := CollisionShape3D.new()
	var bounds := BoxShape3D.new()
	bounds.size = size
	collision.shape = bounds
	body.add_child(collision)
	body.add_child(mesh)
	add_child(body)


func _trace_practice_shot(from: Vector3, direction: Vector3, reach: float, amount: float) -> Dictionary:
	var to := from + direction * reach
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, SHOT_MASK))
	if hit.is_empty():
		return {"position": to, "hit": false}
	var at: Vector3 = hit["position"]
	var normal: Vector3 = hit["normal"]
	var target := hit["collider"] as TARGET
	if target:
		target.take_hit(amount)
	_add_impact_mark(at, normal, target)
	return {"position": at, "hit": target != null}


func _add_impact_mark(at: Vector3, normal: Vector3, target: TARGET) -> void:
	if _mark_mesh == null:
		_mark_mesh = CylinderMesh.new()
		_mark_mesh.top_radius = 0.055
		_mark_mesh.bottom_radius = 0.055
		_mark_mesh.height = 0.008
		_mark_mesh.radial_segments = 9
		_plate_mark = Boot.unshaded(Color("F8D996"))
		_wall_mark = Boot.matte(Color("202833"))
	if _marks.size() >= MAX_MARKS:
		_marks.pop_front().queue_free()
	var mark := MeshInstance3D.new()
	mark.mesh = _mark_mesh
	mark.material_override = _plate_mark if target else _wall_mark
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if target:
		target.place_impact(mark, at, normal)
	else:
		mark.position = at + normal * 0.012
		mark.quaternion = Quaternion(Vector3.UP, normal)
		add_child(mark)
	_marks.append(mark)
	var fade := mark.create_tween()
	fade.tween_interval(0.30 if target else 4.0)
	fade.tween_property(mark, "scale", Vector3(0.04, 0.04, 0.04), 0.20)
	fade.tween_callback(_remove_mark.bind(mark))


func _remove_mark(mark: MeshInstance3D) -> void:
	_marks.erase(mark)
	mark.queue_free()


func _make_plate_ping() -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var pcm := PackedByteArray()
	var count := int(0.23 * wav.mix_rate)
	pcm.resize(count * 2)
	for i in count:
		var t := float(i) / float(wav.mix_rate)
		var attack := minf(t * 2100.0, 1.0)
		var strike := sin(TAU * 2690.0 * t) * exp(-t * 66.0)
		var ring := sin(TAU * 1420.0 * t) * exp(-t * 21.0)
		var overtone := sin(TAU * 2143.0 * t) * exp(-t * 34.0)
		var tick := sin(TAU * 3940.0 * t) * exp(-t * 180.0)
		var sample := attack * (strike * 0.31 + ring * 0.27 + overtone * 0.18 + tick * 0.12)
		pcm.encode_s16(i * 2, int(sample * 32767.0))
	wav.data = pcm
	return wav


func _record_hit() -> void:
	if _is_challenge and not _round_active:
		return
	_hits += 1
	if _mode == "flick":
		_next_flick = true
	_hit_count.text = "HITS  %d" % _hits


func _build_ui() -> void:
	var hud := CanvasLayer.new()
	add_child(hud)
	var title := _label(MODE_NAMES[_mode], 34)
	title.position = Vector2(38, 28)
	hud.add_child(title)
	_hit_count = _label("HITS  0", 20)
	_hit_count.position = Vector2(40, 75)
	hud.add_child(_hit_count)

	if _is_challenge:
		_round_label = _label("30s    0% ACCURACY", 20)
		_round_label.position = Vector2(40, 108)
		hud.add_child(_round_label)
	_crosshair = _label("+", 25)
	_crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hud.add_child(_crosshair)
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)

	var footer := VBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(footer)
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	footer.offset_left = 40
	footer.offset_top = -90
	_ammo = _label("", 24)
	footer.add_child(_ammo)
	footer.add_child(_label("ESC  RANGES" if _is_challenge else "TAB  LOADOUT     ESC  RANGES", 17))

	_loadout = CenterContainer.new()
	hud.add_child(_loadout)
	_loadout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Boot.PANEL
	style.set_corner_radius_all(8)
	style.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", style)
	_loadout.add_child(panel)
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 320
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	col.add_child(_label("RANGE LOADOUT", 24))
	_picker = OptionButton.new()
	for kind in Weapons.ORDER:
		var label_text := String(Weapons.spec(kind).get("label", "UNARMED"))
		_picker.add_item(label_text)
		_picker.set_item_metadata(_picker.item_count - 1, kind)
	_picker.get_popup().max_size = Vector2i(0, 420)
	_picker.item_selected.connect(func(index: int) -> void: player.equip_weapon(_picker.get_item_metadata(index)))
	col.add_child(_picker)
	col.add_child(_label("Click to fire  ·  R to reload  ·  Wheel to switch", 14))
	_add_button(col, "RESUPPLY", func() -> void: player.resupply_practice_ammo())
	_add_button(col, "RESUME PRACTICE", _set_loadout.bind(false))
	_add_button(col, "BACK TO RANGES", _go_back)
	_loadout.hide()

	if _is_challenge:
		_start_prompt = _label("3", 72)
		hud.add_child(_start_prompt)
		_start_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_start_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
		_build_results(hud)


func _build_results(hud: CanvasLayer) -> void:
	_results = CenterContainer.new()
	hud.add_child(_results)
	_results.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Boot.PANEL
	style.set_corner_radius_all(8)
	style.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", style)
	_results.add_child(panel)
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 360
	col.add_theme_constant_override("separation", 13)
	panel.add_child(col)
	col.add_child(_label("ROUND COMPLETE", 27))
	_result_stats = _label("", 17)
	col.add_child(_result_stats)
	_retry = _add_button(col, "RETRY CHALLENGE", _retry_round)
	_add_button(col, "BACK TO RANGES", _go_back)
	_results.hide()


func _label(value: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_shadow_color", Color(0.03, 0.04, 0.05, 0.85))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	return label


func _add_button(parent: VBoxContainer, value: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = 38
	button.pressed.connect(action)
	parent.add_child(button)
	return button
