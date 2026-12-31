extends Control
## The player's dogs, on the left while the backpack is open: who they are, where they are, and how
## they are off for health, food and water, and how well each knows what it can be told. A click on a
## name gives the dog another one.

const Glass := preload("res://scripts/hud/glass.gd")
const Prefs := preload("res://scripts/hud_preferences.gd")
const DogPack := preload("res://scripts/wildlife/dog_pack.gd")

const WIDE := 330.0
const PAD := 22.0
const HEAD := 40.0
const ROW := 86.0
const MARGIN := 38.0
const BAR := 86.0
const LOW := 30.0
const Breeds := preload("res://scripts/wildlife/dog_breeds.gd")
const KNOWS: Array[Array] = [[&"go", "Scout"], [&"get", "Attack"], [&"fetch", "Fetch"]]
const DOTS := 4
const PARTS: Array[Array] = [["Health", Glass.GREEN], ["Food", Glass.GOLD], ["Water", Glass.BLUE]]

var world: Node

var _back := ColorRect.new()
var _face := Control.new()
var _shown := 0.0
var _rows: Array[Dictionary] = []
var _wait := 0.0
var _names: Array[Button] = []
var _field: LineEdit
var _naming: Node3D
var _locked := false


func setup(host: Node) -> void:
	world = host
	name = "DogCard"
	visible = false
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_back.material = Glass.frost(Glass.PANE, 24.0)
	_back.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_back)
	_face.mouse_filter = MOUSE_FILTER_IGNORE
	_face.set_anchors_preset(PRESET_FULL_RECT)
	_face.draw.connect(_draw_face)
	add_child(_face)
	_field = LineEdit.new()
	_field.max_length = Breeds.LONGEST
	_field.hide()
	_field.add_theme_font_size_override("font_size", 17)
	_field.text_submitted.connect(func(_what: String) -> void: _name_it(true))
	_field.focus_exited.connect(func() -> void: _name_it(true))
	add_child(_field)


func present(wanted: bool, delta: float) -> void:
	var animals: Variant = world.get("wildlife") if world else null
	if not wanted or not is_instance_valid(animals) or animals.pack.is_empty():
		_name_it(false)
		visible = false
		_shown = 0.0
		return
	_shown = minf(1.0, _shown + delta * 6.0) if not Prefs.reduced_flashes() else 1.0
	_wait -= delta
	if not visible or _wait <= 0.0:
		_wait = 0.25
		_rows = rows_of(animals)
	visible = true
	var by := _size_now()
	_back.size = Vector2(WIDE, tall())
	_back.scale = Vector2.ONE * by
	_back.position = _origin()
	(_back.material as ShaderMaterial).set_shader_parameter("size", _back.size)
	modulate.a = _shown
	_place_names(by)
	_face.queue_redraw()


## Whoever writes a name has the keys.
func typing() -> bool:
	return is_instance_valid(_naming)


func _place_names(by: float) -> void:
	while _names.size() < _rows.size():
		var button := Button.new()
		button.flat = true
		button.focus_mode = Control.FOCUS_NONE
		button.tooltip_text = "Rename"
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		button.pressed.connect(_start_naming.bind(_names.size()))
		add_child(button)
		move_child(button, _field.get_index())
		_names.append(button)
	for i in _names.size():
		_names[i].visible = i < _rows.size() and not typing()
		if i < _rows.size():
			_names[i].position = _origin() + Vector2(PAD - 6.0, PAD + HEAD + i * ROW - 4.0) * by
			_names[i].size = Vector2(150.0, 28.0) * by
	if typing():
		_field.scale = Vector2.ONE * by


func _start_naming(i: int) -> void:
	if i >= _rows.size() or not is_instance_valid(_rows[i]["dog"]):
		return
	_naming = _rows[i]["dog"]
	_field.position = _names[i].position
	_field.size = Vector2(190.0, 30.0)
	_field.text = _naming.dog_name
	_field.show()
	_field.grab_focus()
	_field.select_all()
	_locked = not world.player.chat_controls_locked
	world.player.chat_controls_locked = true


func _name_it(keep: bool) -> void:
	if _naming == null:
		return
	var dog := _naming
	_naming = null
	if _locked:
		world.player.chat_controls_locked = false
	_field.hide()
	_field.release_focus()
	var given := Breeds.clean_name(_field.text)
	if keep and is_instance_valid(dog) and given != "" and given != dog.dog_name:
		dog.dog_name = given
		dog.changed.emit()
	_wait = 0.0


## True when a key was for the name that is being written.
func take_key(event: InputEvent) -> bool:
	if not typing():
		return false
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		_name_it(false)
		get_viewport().set_input_as_handled()
	return true


static func rows_of(animals: Node3D) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for dog: Node3D in animals.pack:
		var gap := roundi(dog.position.distance_to(animals.here))
		var at := "With you"
		if dog.downed:
			at = "Down, %d m" % gap
		elif dog.order == dog.Order.HOME:
			at = "At your base"
		elif dog.order == dog.Order.STAY:
			at = "Waits, %s" % ("%d m" % gap if gap < 1000 else "%.1f km" % (gap / 1000.0))
		elif dog.errand != &"":
			at = {&"get": "Attacking", &"fetch": "Fetching", &"go": "Scouting"}[dog.errand]
		rows.append({"dog": dog, "knows": dog.skills, "name": dog.dog_name, "breed": dog.called(), "at": at, "hurt": dog.downed, "shares": [dog.health / dog.full_health, dog.food / 100.0, dog.water / 100.0]})
	return rows


func tall() -> float:
	return PAD * 2.0 + HEAD + _rows.size() * ROW - 10.0


func _size_now() -> float:
	return minf(Prefs.hud_scale(), (size.y - 24.0) / tall()) if size.y > 0.0 else 1.0


func _origin() -> Vector2:
	return Vector2(MARGIN * _size_now() - (1.0 - _shown) * 40.0, (size.y - tall() * _size_now()) * 0.5).round()


func _draw_face() -> void:
	if _rows.is_empty():
		return
	_face.draw_set_transform(_origin(), 0.0, Vector2.ONE * _size_now())
	Glass.write(_face, Vector2(PAD, PAD + 18.0), "Your dogs", 22, Glass.INK, 0.0, 700, false)
	Glass.write(_face, Vector2(WIDE - PAD, PAD + 18.0), "%d of %d" % [_rows.size(), DogPack.MOST], 15, Glass.SOFT, 1.0, 500, false)
	for i in _rows.size():
		var row := _rows[i]
		var y := PAD + HEAD + i * ROW
		var x := PAD + Glass.write(_face, Vector2(PAD, y + 17.0), "" if is_instance_valid(_naming) and row["dog"] == _naming else row["name"], 17, Glass.INK, 0.0, 600, false)
		Glass.write(_face, Vector2(x + 8.0, y + 17.0), row["breed"], 14, Glass.SOFT, 0.0, 500, false)
		Glass.write(_face, Vector2(WIDE - PAD, y + 17.0), row["at"], 14, Glass.RED if row["hurt"] else Glass.SOFT, 1.0, 500, false)
		for k in PARTS.size():
			var share := clampf(row["shares"][k], 0.0, 1.0)
			var left := PAD + k * (BAR + 14.0)
			Glass.bar(_face, Rect2(left, y + 27.0, BAR, 5.0), share, PARTS[k][1] if share * 100.0 > LOW else Glass.RED)
			Glass.write(_face, Vector2(left, y + 46.0), PARTS[k][0], 12, Glass.SOFT, 0.0, 500, false)
			var wide := Glass.write(_face, Vector2(left, y + 65.0), KNOWS[k][1], 12, Glass.SOFT, 0.0, 500, false)
			var known := ceili(float(row["knows"][KNOWS[k][0]]) * DOTS - 0.05)
			for n in DOTS:
				_face.draw_circle(Vector2(left + wide + 9.0 + n * 7.5, y + 61.0), 2.4, Glass.INK if n < known else Glass.FAINT, true, -1.0, true)
