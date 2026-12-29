extends CanvasLayer
## Bottom-left squad plates: ally name, health, downed warning and distance. This player's own
## health has its bar right below, so they get no plate.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Waypoint := preload("res://scripts/supply_run_view.gd").Waypoint
const PLATE := Vector2(240.0, 46.0)
const GAP := 8.0
const LEFT := 18.0  # In line with the plate of the health bar.
const TALL := 280.0
## From the bottom of the screen to the top of the health block in play.gd, at the normal size.
const HEALTH_TOP := 116.0
const HEALTH_FOOT := 24.0
const MORE := 18.0
const COLUMNS := 2
const READ_EVERY := 0.1
const INK := UiKit.INK
const SLATE := Color(UiKit.PLATE, 0.82)
const LIVE := UiKit.GOOD
const DOWN := UiKit.BAD
const LOW := UiKit.AMBER

var world: Node
var player: Node3D
var _root: Control
var _plates: Array[Dictionary] = []
var _wait := 0.0
var _drawn: Array = []


func setup(host: Node, body: Node3D) -> void:
	world = host
	player = body
	name = "SquadHud"
	layer = 4


func _ready() -> void:
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_root.offset_left = LEFT
	_root.offset_right = LEFT + PLATE.x
	_root.pivot_offset = Vector2(0.0, TALL)  # Grows up and away from the health bar.
	_root.draw.connect(_draw_plates)
	_root.set_meta(Waypoint.HUD_BLOCK, covers)
	_root.add_to_group(Waypoint.HUD_BLOCK)
	add_child(_root)
	_apply_settings()
	if Settings.changed.is_connected(_apply_settings) == false:
		Settings.changed.connect(_apply_settings)


## Every frame. The plates are read a few times a second, and drawn again only when they differ.
func tick(delta: float) -> void:
	visible = not Boot.map_open and not _plates.is_empty()
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = READ_EVERY
	var before := _drawn
	_read()
	if _drawn != before:
		_root.queue_redraw()


## Now, whatever has changed.
func refresh() -> void:
	_read()
	if _root:
		_root.queue_redraw()


func _read() -> void:
	_plates = plates().slice(1)
	visible = not Boot.map_open and not _plates.is_empty()
	if _root == null:
		return
	_place()
	# All that shows: names, health to a pixel of the bar, metres, and the room there is.
	var shown: Array = [_root.offset_bottom, _root.scale.y, _root.get_viewport_rect().size.y]
	for row in _plates:
		shown.append_array([row["id"], row["name"], roundi(float(row["hp"]) * 1.5), row["downed"], roundi(float(row["gap"])), float(row["gap"]) > 0.5])
	_drawn = shown


## Stand clear of the health block and of whatever gear is shown over it.
func _place() -> void:
	var screen := _root.get_viewport_rect().size.y
	var top := HEALTH_FOOT + HEALTH_TOP * HUD_PREFS.hud_scale()
	for pill: Control in get_tree().get_nodes_in_group(&"above_health"):
		if pill.is_visible_in_tree():
			top = maxf(top, screen - pill.get_global_rect().position.y)
	_root.offset_bottom = -top - GAP
	_root.offset_top = _root.offset_bottom - TALL


## Plates to a column, from the left edge.
func _rows(spare := 0.0) -> int:
	var room := (_root.get_viewport_rect().size.y * 0.5 + _root.offset_bottom) / _root.scale.y
	return maxi(1, floori((room - spare + GAP) / (PLATE.y + GAP)))


## In a crowd: the downed, then the nearest.
func _fitting() -> Array[Dictionary]:
	if _plates.size() <= _rows() * COLUMNS:
		return _plates
	var allies := _plates.duplicate()
	allies.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["gap"] < b["gap"] if a["downed"] == b["downed"] else a["downed"])
	return allies.slice(0, _rows(MORE) * COLUMNS)


## Everyone, this player first.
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
		if body.get("got_state") != true or body.get("tag_hidden") == true:
			continue  # Nobody is told where the one they are up against is.
		var title := "ALLY"
		if world.has_method("_survivor_name"):
			title = String(world._survivor_name(id))
		elif body.get("label"):
			title = String(body.label.text)
		var hp := 100.0
		if body.has_method("health_now"):
			hp = float(body.health_now())
		var downed: bool = body.has_method("is_down") and body.is_down()
		# Both as they are drawn: in a pod the last step is many metres from the next.
		var gap := (player.get_global_transform_interpolated().origin if player.is_inside_tree() else player.global_position).distance_to(body.global_position)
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
	var shown := _fitting()
	var crowded := shown.size() < _plates.size()
	var rows := _rows(MORE if crowded else 0.0)
	for i in shown.size():
		_draw_plate(font, plate_at(i, rows), shown[i])
	if crowded:
		_root.draw_string(font, plate_at(rows - 1, rows) - Vector2(-2.0, GAP), "+%d MORE" % (_plates.size() - shown.size()), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)


## Up from the health bar, then up again beside that.
func plate_at(index: int, rows: int) -> Vector2:
	return Vector2(floori(index / float(rows)) * (PLATE.x + GAP), _root.size.y - PLATE.y - (index % rows) * (PLATE.y + GAP))


## The part of the screen the plates take.
func covers() -> Rect2:
	var all := Rect2()
	var shown := _fitting().size()
	var rows := _rows(MORE if shown < _plates.size() else 0.0)
	for i in shown:
		var plate := Rect2(plate_at(i, rows), PLATE)
		all = plate if i == 0 else all.merge(plate)
	return _root.get_global_transform() * all


func _draw_plate(font: Font, at: Vector2, row: Dictionary) -> void:
	var downed: bool = row["downed"]
	var back := StyleBoxFlat.new()
	back.bg_color = SLATE
	back.set_corner_radius_all(6)
	back.border_width_left = 3
	back.border_color = DOWN if downed else LIVE
	_root.draw_style_box(back, Rect2(at, PLATE))
	var title := String(row["name"]).to_upper()
	if title == "":
		title = "ALLY"
	_root.draw_string(font, at + Vector2(12.0, 18.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, DOWN if downed else INK)
	var hp := float(row["hp"])
	var bar := Rect2(at + Vector2(12.0, 26.0), Vector2(148.0, 8.0))
	_root.draw_rect(bar, Color(0.12, 0.14, 0.16, 0.95))
	var fill := DOWN if downed else (LOW if hp < 35.0 else LIVE)
	_root.draw_rect(Rect2(bar.position, Vector2(bar.size.x * (0.08 if downed else hp / 100.0), bar.size.y)), fill)
	var note := "DOWN" if downed else ("%dm" % int(round(float(row["gap"]))) if float(row["gap"]) > 0.5 else "HERE")
	_root.draw_string(font, at + Vector2(166.0, 34.0), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, DOWN if downed else INK)
