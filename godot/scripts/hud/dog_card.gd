extends Control
## The player's dogs, on the left while the backpack is open: who they are, where they are, and how
## they are off for health, food and water.

const Glass := preload("res://scripts/hud/glass.gd")
const Prefs := preload("res://scripts/hud_preferences.gd")
const DogPack := preload("res://scripts/wildlife/dog_pack.gd")

const WIDE := 330.0
const PAD := 22.0
const HEAD := 40.0
const ROW := 66.0
const MARGIN := 38.0
const BAR := 86.0
const LOW := 30.0
const PARTS: Array[Array] = [["Health", Glass.GREEN], ["Food", Glass.GOLD], ["Water", Glass.BLUE]]

var world: Node

var _back := ColorRect.new()
var _face := Control.new()
var _shown := 0.0
var _rows: Array[Dictionary] = []
var _wait := 0.0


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


func present(wanted: bool, delta: float) -> void:
	var animals: Variant = world.get("wildlife") if world else null
	if not wanted or not is_instance_valid(animals) or animals.pack.is_empty():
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
	_face.queue_redraw()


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
		rows.append({"name": dog.dog_name, "breed": dog.called(), "at": at, "hurt": dog.downed, "shares": [dog.health / dog.full_health, dog.food / 100.0, dog.water / 100.0]})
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
		var x := PAD + Glass.write(_face, Vector2(PAD, y + 17.0), row["name"], 17, Glass.INK, 0.0, 600, false)
		Glass.write(_face, Vector2(x + 8.0, y + 17.0), row["breed"], 14, Glass.SOFT, 0.0, 500, false)
		Glass.write(_face, Vector2(WIDE - PAD, y + 17.0), row["at"], 14, Glass.RED if row["hurt"] else Glass.SOFT, 1.0, 500, false)
		for k in PARTS.size():
			var share := clampf(row["shares"][k], 0.0, 1.0)
			var left := PAD + k * (BAR + 14.0)
			Glass.bar(_face, Rect2(left, y + 27.0, BAR, 5.0), share, PARTS[k][1] if share * 100.0 > LOW else Glass.RED)
			Glass.write(_face, Vector2(left, y + 46.0), PARTS[k][0], 12, Glass.SOFT, 0.0, 500, false)
