extends CanvasLayer
## Bottom-left squad plates: ally name, health, downed warning and distance.

const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const PLATE := Vector2(228.0, 46.0)
const GAP := 8.0
const INK := Color("FFF4D6")
const SLATE := Color(0.07, 0.09, 0.12, 0.82)
const TEAL := Color("3FD6C2")
const DOWN := Color("FF5A4A")
const LOW := Color("FFBA73")

var world: Node
var player: Node3D
var _root: Control
var _plates: Array[Dictionary] = []


func setup(host: Node, body: Node3D) -> void:
	world = host
	player = body
	name = "SquadHud"
	layer = 4


func _ready() -> void:
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_root.offset_left = 22.0
	_root.offset_bottom = -22.0
	_root.offset_top = -280.0
	_root.offset_right = 260.0
	_root.draw.connect(_draw_plates)
	add_child(_root)
	_apply_settings()
	if Settings.changed.is_connected(_apply_settings) == false:
		Settings.changed.connect(_apply_settings)


func refresh() -> void:
	_plates = plates()
	visible = not Boot.map_open and not _plates.is_empty()
	if _root:
		_root.queue_redraw()


func plates() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if player == null or not is_instance_valid(player):
		return rows
	rows.append(_row_of(0, _self_name(), player, player.get("health"), player.get("dying") == true, 0.0))
	if world == null:
		return rows
	var friends: Variant = world.get("remotes")
	if not (friends is Dictionary):
		return rows
	for id: int in friends:
		var body: Node3D = friends[id]
		if not is_instance_valid(body):
			continue
		if body.get("got_state") != true:
			continue
		var title := "ALLY"
		if world.has_method("_survivor_name"):
			title = String(world._survivor_name(id))
		elif body.get("label"):
			title = String(body.label.text)
		var hp := 100.0
		if body.has_method("health_now"):
			hp = float(body.health_now())
		var downed: bool = body.has_method("is_down") and body.is_down()
		var gap := player.global_position.distance_to(body.global_position)
		rows.append(_row_of(id, title, body, hp, downed, gap))
	return rows


func _row_of(id: int, title: String, _body: Node3D, hp: Variant, downed: bool, gap: float) -> Dictionary:
	return {
		"id": id,
		"name": title.strip_edges().substr(0, 16),
		"hp": clampf(float(hp) if hp != null else 0.0, 0.0, 100.0),
		"downed": downed,
		"gap": gap,
	}


func _self_name() -> String:
	if world and world.has_method("_local_title"):
		return String(world._local_title())
	return "YOU"


func _apply_settings() -> void:
	if _root:
		_root.scale = Vector2.ONE * HUD_PREFS.hud_scale()


func _draw_plates() -> void:
	if _root == null:
		return
	var font := _root.get_theme_default_font()
	var y := _root.size.y - PLATE.y
	for row in _plates:
		_draw_plate(font, Vector2(0.0, y), row)
		y -= PLATE.y + GAP


func _draw_plate(font: Font, at: Vector2, row: Dictionary) -> void:
	var downed: bool = row["downed"]
	var back := StyleBoxFlat.new()
	back.bg_color = SLATE
	back.set_corner_radius_all(6)
	back.border_width_left = 3
	back.border_color = DOWN if downed else TEAL
	_root.draw_style_box(back, Rect2(at, PLATE))
	var title := String(row["name"]).to_upper()
	if title == "":
		title = "ALLY"
	_root.draw_string(font, at + Vector2(12.0, 18.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, DOWN if downed else INK)
	var hp := float(row["hp"])
	var bar := Rect2(at + Vector2(12.0, 26.0), Vector2(148.0, 8.0))
	_root.draw_rect(bar, Color(0.12, 0.14, 0.16, 0.95))
	var fill := DOWN if downed else (LOW if hp < 35.0 else TEAL)
	_root.draw_rect(Rect2(bar.position, Vector2(bar.size.x * (0.08 if downed else hp / 100.0), bar.size.y)), fill)
	var note := "DOWN" if downed else ("%dm" % int(round(float(row["gap"]))) if float(row["gap"]) > 0.5 else "YOU")
	_root.draw_string(font, at + Vector2(166.0, 34.0), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, DOWN if downed else INK)
