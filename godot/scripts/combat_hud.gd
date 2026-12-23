extends Control

## Shared by the range and live play. Draw in reticle space without spawning labels or tweens.
const Prefs = preload("res://scripts/hud_preferences.gd")
const LIFE := 0.46
const INK := Color("17141D")
var _player: CharacterBody3D
var _numbers: Array[Dictionary] = []


func _init(player: CharacterBody3D) -> void:
	_player = player
	player.hit_damage.connect(_on_damage)
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_CENTER)
	hide()


func _on_damage(amount: float, tint: Color) -> void:
	if _numbers.size() == 3:
		_numbers.pop_back()
	_numbers.push_front({"text": "%.2f" % amount, "color": tint, "age": 0.0})


func _process(delta: float) -> void:
	for number in _numbers:
		number.age += delta
	while not _numbers.is_empty() and _numbers.back().age >= LIFE:
		_numbers.pop_back()
	visible = not (Boot.map_open or _player.dying or _player.chat_controls_locked or _player.match_controls_locked) \
			and (_player.hit_marker > 0.0 or not _numbers.is_empty() or _player.reload_phase() >= 0.0)
	if visible:
		queue_redraw()


func _draw() -> void:
	var quiet := Prefs.reduced_flashes()
	var left: float = _player.hit_marker
	if left > 0.0:
		var tint: Color = _player.hit_marker_tint
		tint.a = smoothstep(0.0, 0.08, left) * (0.65 if quiet else 1.0)
		var gap := 10.0 if quiet else 9.0 + 5.0 * smoothstep(0.07, 0.14, left)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * Prefs.reticle_scale())
		for corner in [Vector2.ONE, -Vector2.ONE, Vector2(1, -1), Vector2(-1, 1)]:
			var ray: Vector2 = corner.normalized()
			draw_line(ray * gap, ray * (gap + 10.0), Color(INK, tint.a), 5.0)
			draw_line(ray * gap, ray * (gap + 10.0), tint, 2.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * Prefs.hud_scale())
	var phase: float = _player.reload_phase()
	if phase >= 0.0:
		draw_rect(Rect2(-34, 40, 68, 6), INK)
		draw_rect(Rect2(-33, 41, 66 * phase, 4), Prefs.reticle_color())
	for i in _numbers.size():
		var number := _numbers[i]
		var age: float = number.age / LIFE
		var color: Color = number.color
		color.a = 1.0 - smoothstep(0.55, 1.0, age)
		var pos := Vector2(38, -12 - i * 23 - (0.0 if quiet else 12.0 * age))
		var font := get_theme_default_font()
		draw_string_outline(font, pos, number.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, 5, Color(INK, color.a))
		draw_string(font, pos, number.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, color)
