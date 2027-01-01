extends Control
## The live world on the full map: all sixteen kilometres of WorldField's core as it really
## lies, with its roads, its eight landmarks, the vehicles, and where you are and look.
## Drag moves it, the wheel zooms, a click on a landmark with a waypoint travels there and a
## click anywhere else puts the player's one waypoint there. A click on it, or a right click
## anywhere, takes it away.
##
## The list of places beside it serves both maps: with `flat` off only the list is drawn, over
## the globe of globe_map_3d.gd, which asks here for what is where.

const News := preload("res://scripts/world_gen/world_news.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Regions := preload("res://scripts/world_regions.gd")
const FieldHud := preload("res://scripts/world_gen/field_hud.gd")
const Pins := preload("res://scripts/world_gen/map_pins.gd")
const Signs := preload("res://scripts/vehicles/highway_map.gd")
const Heatmaps := preload("res://scripts/world_gen/globe_heatmaps.gd")
const Weekly := preload("res://scripts/world_gen/weekly_modifiers.gd")
const Transit := preload("res://scripts/tunnel_transit/transit_sites.gd")

const PIT_TINT := Color("FF8A70")
const HALF := WorldField.CORE
const PIXELS := 640
const STRIPS := 40
const MOST_ZOOM := 14.0
const DRAG := 6.0
const HIT := 18.0
const PIN := 10.0
const DETAIL := 6.0  # From this zoom on there is room for the vaults, the free bases and what is parked.
const CROWD := 40.0  # Pixels. What is this near to a place stands in one row under its badge.
const NEAR := 26.0  # Pixels. Vehicles closer together than this share one row of markers.
const INK := UiKit.INK
const PAPER := UiKit.WELL
const DIM := UiKit.MUTED
const HERE := Color("28C3D6")
const VEHICLE := Color("F56B1A")
const OPEN := Color("7BD6FF")
const SIDE_WIDE := 420.0
const ROW := 44.0
const LIST_AT := 154.0  # From the top of the sheet to the middle of the first place.
const UNDER_LIST := 166.0  # The legend and the keys.
const ROADS := {
	WorldRoadSplines.Kind.HIGHWAY: [Color("FFF7DC"), 3.4],
	WorldRoadSplines.Kind.GRAVEL: [Color("E3C48C"), 2.4],
	WorldRoadSplines.Kind.FIRE_ROAD: [Color("D8A36A"), 1.8],
}
const COUNTRY_NAMES: Array[Array] = [
	["Rocky Mountains", Vector2(-3700, -5300)], ["The Valley", Vector2(-3900, 300)],
	["Red Mesa Desert", Vector2(5300, 2000)], ["Kelp Bay", Vector2(500, 6300)],
]

var play_root: Node3D
var zone: Node3D
var buggies: Dictionary = {}
## Whether the flat land is shown, or only the list beside it.
var flat := true:
	set(value):
		flat = value
		if _sheet:
			_sheet.visible = flat
			queue_redraw()
		_show_heatmap_toggles()
## The place chosen on either map, and the row under the pointer.
var selected: StringName = &""
var hovered_row: StringName = &""

var _sheet: Control
var _side: Control
var _middle := Vector2.ZERO  # The world place at the middle of the map.
var _zoom := 1.0
var _pressing := false
var _dragged := false
var _from := Vector2.ZERO
var _lines: Array[Array] = []  # [points, kind]
var _task := -1

var _taken: Array[Rect2] = []  # Of the sheet, by what is already written or drawn there.
var _badges: Dictionary[StringName, Vector2] = {}  # Where each place's badge is drawn.

static var _picture: ImageTexture
static var _strips: Array[PackedByteArray] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_sheet = Control.new()
	_sheet.clip_contents = true
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.draw.connect(_draw_sheet)
	_sheet.visible = flat
	add_child(_sheet)
	_side = Control.new()
	_side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_side.set_anchors_preset(Control.PRESET_FULL_RECT)
	_side.draw.connect(_draw_side)
	add_child(_side)
	var field := Places.field()
	for line in field.roads.lines:
		var points := PackedVector2Array()
		for i in range(line["first"], line["first"] + line["count"], 3):
			points.append(Vector2(field.roads.px[i], field.roads.pz[i]))
		var last: int = line["first"] + line["count"] - 1
		points.append(Vector2(field.roads.px[last], field.roads.pz[last]))
		_lines.append([points, line["kind"]])
	if _picture == null and DisplayServer.get_name() != "headless":
		survey()
	Heatmaps.attach_toggles(self, Vector2(44, 44))
	_show_heatmap_toggles()


func _show_heatmap_toggles() -> void:
	var bar := get_node_or_null("HeatmapToggles") as Control
	if bar:
		bar.visible = flat


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_task)
		_task = -1


## Paint the land in the background, so opening the map never stalls a frame.
func survey() -> void:
	_strips.resize(STRIPS)
	_task = WorkerThreadPool.add_group_task(_paint_strip, STRIPS, 2, false, "World map")


func is_painted() -> bool:
	return _picture != null


func _process(_delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_group_task_completed(_task):
		WorkerThreadPool.wait_for_group_task_completion(_task)
		_task = -1
		var bytes := PackedByteArray()
		for strip in _strips:
			bytes.append_array(strip)
		_strips.clear()
		_picture = ImageTexture.create_from_image(Image.create_from_data(PIXELS, PIXELS, false, Image.FORMAT_RGB8, bytes))
	if not is_visible_in_tree():
		return
	var room := get_viewport_rect().size
	var side := minf(room.y - 64.0, room.x - SIDE_WIDE)
	var place := Rect2(32.0, (room.y - side) * 0.5, side, side)
	if place != Rect2(_sheet.position, _sheet.size):
		_sheet.position = place.position
		_sheet.size = place.size
		queue_redraw()
	_sheet.queue_redraw()
	_side.queue_redraw()


# The land

static func _paint_strip(strip: int) -> void:
	var rows := PIXELS / STRIPS
	var bytes := PackedByteArray()
	bytes.resize(PIXELS * rows * 3)
	var field := Places.field()
	var step := HALF * 2.0 / PIXELS
	# One row and one column more, to see which way the ground leans.
	var wide := PIXELS + 1
	var heights := PackedFloat32Array()
	heights.resize(wide * (rows + 1))
	for j in rows + 1:
		for i in wide:
			heights[j * wide + i] = field.graded_at(-HALF + i * step, -HALF + (strip * rows + j) * step)
	for j in rows:
		var z := -HALF + (strip * rows + j) * step
		for i in PIXELS:
			var x := -HALF + i * step
			var h := heights[j * wide + i]
			var lean := (heights[j * wide + i + 1] - h) + (heights[(j + 1) * wide + i] - h)
			var tint := tint_of(field.biome_weights(x, z), h, lean / step)
			if h > 0.0 and WorldField.has_river(z) and absf(x - field.river_x(z)) < step * 0.9:
				tint = Color("4FA9C6")
			var at := (j * PIXELS + i) * 3
			bytes[at] = tint.r8
			bytes[at + 1] = tint.g8
			bytes[at + 2] = tint.b8
	_strips[strip] = bytes


static func tint_of(weights: Vector4, h: float, lean: float) -> Color:
	if h <= WorldField.SEA:
		return Color("4AA7C4").lerp(Color("1F5E88"), smoothstep(0.0, -28.0, h))
	var high := Color("5F9A55").lerp(Color("8A8F86"), smoothstep(190.0, WorldField.TREELINE, h))
	high = high.lerp(Color("F1F5F6"), smoothstep(WorldField.SNOWLINE - 25.0, WorldField.SNOWLINE + 15.0, h))
	var dry := Color("E29A5C").lerp(Color("B7603A"), smoothstep(70.0, 200.0, h))
	var low := Color("86B955").lerp(Color("A9B862"), smoothstep(40.0, 120.0, h))
	var shore := Color("E6D3A0").lerp(Color("93B45C"), smoothstep(2.0, 14.0, h))
	var tint := low * weights.x + high * weights.y + dry * weights.z + shore * weights.w
	# Lit from the north-west, as maps are.
	var lit := clampf(1.0 + lean * 0.95, 0.62, 1.28)
	return Color(minf(tint.r * lit, 1.0), minf(tint.g * lit, 1.0), minf(tint.b * lit, 1.0))


# Finding things

func scale_now() -> float:
	return _sheet.size.x / (HALF * 2.0) * _zoom


## Where a world place is on the sheet.
func place_on(spot: Vector2) -> Vector2:
	return _sheet.size * 0.5 + (spot - _middle) * scale_now()


func world_at(screen: Vector2) -> Vector2:
	return _middle + (screen - _sheet.position - _sheet.size * 0.5) / scale_now()


## The waypoint under the pointer, or nothing.
func hit_id(screen: Vector2) -> String:
	for point in Regions.waypoints():
		if place_on(Places.flat([point["spot"][0], 0.0, 0.0])).distance_to(screen - _sheet.position) < HIT:
			return point["id"]
	return ""


## The place whose row in the list is under the pointer, or nothing.
func row_at(screen: Vector2) -> StringName:
	var index := 0
	for id in Places.PLACES:
		if _row(index).has_point(screen):
			return id
		index += 1
	return &""


## Bring a place to the middle of the flat map.
func show_place(id: StringName) -> void:
	_middle = Places.flat([id, 0.0, 0.0])
	_zoom = maxf(_zoom, DETAIL)
	_keep_inside()


## The left edge of the list's words.
func side_x() -> float:
	return _sheet.position.x + _sheet.size.x + 34.0 if flat else get_viewport_rect().size.x - SIDE_WIDE + 34.0


func _row(index: int) -> Rect2:
	var x := side_x()
	var tall := _row_tall()
	return Rect2(x - 12.0, _sheet.position.y + LIST_AT - tall * 0.5 - 1.0 + index * tall, get_viewport_rect().size.x - x - 8.0, tall - 4.0)


## Lower when the screen has no room for every place and what is written under them.
func _row_tall() -> float:
	var room := get_viewport_rect().size.y - _sheet.position.y * 2.0 - LIST_AT - UNDER_LIST
	return clampf(room / Places.PLACES.size(), 24.0, ROW)


## Everything written on the map.
func labels() -> Array[String]:
	var found: Array[String] = []
	for id in Places.PLACES:
		found.append(String(Places.PLACES[id]["name"]))
	return found


func handle(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom_at(event.position, 1.25 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_from = event.position
				_dragged = false
			elif _pressing and not _dragged:
				_click(event.position, false)
			_pressing = event.pressed
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_click(event.position, true)
	elif event is InputEventMouseMotion and _pressing:
		_dragged = _dragged or event.position.distance_to(_from) > DRAG
		if _dragged:
			_middle -= event.relative / scale_now()
			_keep_inside()


func _zoom_at(screen: Vector2, by: float) -> void:
	var under := world_at(screen)
	_zoom = clampf(_zoom * by, 1.0, MOST_ZOOM)
	_middle += under - world_at(screen)
	_keep_inside()


## Moves what is looked at by so many pixels.
func push(by: Vector2) -> void:
	_middle += by / scale_now()
	_keep_inside()


func _keep_inside() -> void:
	var room := HALF * (1.0 - 1.0 / _zoom)
	_middle = _middle.clamp(Vector2(-room, -room), Vector2(room, room))


func _click(screen: Vector2, remove_only: bool) -> void:
	if not Rect2(_sheet.position, _sheet.size).has_point(screen):
		return
	if remove_only:
		Pins.clear_waypoint()
		return
	var way := hit_id(screen)
	if way != "" and is_open(way):
		play_root.fast_travel(way)
		return
	if _on_pin(screen - _sheet.position):
		Pins.clear_waypoint()
		return
	var spot := world_at(screen).clampf(-HALF, HALF)
	# A place that has a station is marked at the way down to its pod.
	for row in station_rows():
		if place_on(row["at"]).distance_to(screen - _sheet.position) < 14.0:
			spot = row["at"]
	Pins.set_waypoint(Vector3(spot.x, Places.height_at(spot.x, spot.y), spot.y))


## On the pin as it is drawn, from its head down to its point.
func _on_pin(at: Vector2) -> bool:
	if not Pins.has_waypoint():
		return false
	var tip := place_on(Vector2(Pins.waypoint().x, Pins.waypoint().z))
	return Geometry2D.get_closest_point_to_segment(at, tip, tip + Vector2(0, -PIN * 2.0)).distance_to(at) < PIN + 3.0


# Drawing

func _draw() -> void:
	if not flat:
		return
	draw_rect(get_viewport_rect(), UiKit.PLATE)
	draw_rect(Rect2(_sheet.position, _sheet.size).grow(5), Color(INK, 0.85))


func _draw_sheet() -> void:
	var land := Rect2(place_on(Vector2(-HALF, -HALF)), Vector2.ONE * HALF * 2.0 * scale_now())
	_sheet.draw_rect(Rect2(Vector2.ZERO, _sheet.size), PAPER)
	if _picture:
		_sheet.draw_texture_rect(_picture, land, false)
	else:
		_text(_sheet, _sheet.size * 0.5, "DRAWING THE MAP", 20, DIM, true)
	Heatmaps.draw_flat(self)
	for k in range(-3, 4):
		var line := k * 2000.0
		_sheet.draw_line(place_on(Vector2(line, -HALF)), place_on(Vector2(line, HALF)), Color(0, 0, 0, 0.1), 1.0)
		_sheet.draw_line(place_on(Vector2(-HALF, line)), place_on(Vector2(HALF, line)), Color(0, 0, 0, 0.1), 1.0)
	for pass_over in 2:
		for row in _lines:
			var shown := PackedVector2Array()
			for spot: Vector2 in row[0]:
				shown.append(place_on(spot))
			var look: Array = ROADS[row[1]]
			_sheet.draw_polyline(shown, look[0] if pass_over else Color(0.16, 0.14, 0.13, 0.85), look[1] + (0.0 if pass_over else 2.6), true)
	var me := player_spot()
	_draw_hotspots()
	_taken.clear()
	_keep_clear()
	_draw_places(me)
	_draw_bases()
	_draw_vaults()
	_draw_stations()
	_draw_drains()
	_draw_vehicles()
	_draw_events()
	_draw_pings()
	_draw_country()
	if me.is_finite():
		var at := place_on(me)
		var nose: Vector3 = player_nose()
		_sheet.draw_circle(at, 19.0, Color(HERE, 0.28), true, -1.0, true)
		_sheet.draw_circle(at, 19.0, Color(HERE, 0.9), false, 1.6, true)
		_marker(_sheet, at, Vector2(nose.x, nose.z), HERE, 12.0)
	_draw_waypoint(me)
	# North, and how far a stretch of it is.
	var corner := Vector2(_sheet.size.x - 34.0, 42.0)
	_marker(_sheet, corner, Vector2.UP, INK, 11.0)
	_text(_sheet, corner + Vector2(0, 26), "N", 16, INK, true)
	var metres := 2000.0 if _zoom < 3.0 else (500.0 if _zoom < 9.0 else 100.0)
	var foot := Vector2(18.0, _sheet.size.y - 18.0)
	_sheet.draw_line(foot, foot + Vector2(metres * scale_now(), 0), INK, 3.0)
	_text(_sheet, foot + Vector2(0, -8), "%d KM" % roundi(metres / 1000.0) if metres >= 1000.0 else "%d M" % roundi(metres), 13, INK, false)


func _draw_hotspots() -> void:
	for spot in hotspots():
		var at := place_on(spot)
		var radius := maxf(18.0, 90.0 * scale_now())
		_sheet.draw_circle(at, radius, Color("C4453A", 0.22), true, -1.0, true)
		_sheet.draw_circle(at, radius, Color("C4453A", 0.82), false, 2.2, true)


func _draw_pings() -> void:
	for row in ping_spots():
		var at := place_on(row[0])
		var kind := String(row[1])
		var tint := Color("F4F7FA")
		match kind:
			"hostile", "danger":
				tint = Color("FF3B3B")
			"loot":
				tint = Color("F7B317")
			"vehicle":
				tint = Color("3FD6FF")
			"objective":
				tint = Color("5CDB6A")
		if row.size() > 2 and row[2] is Color:
			tint = row[2]
		_sheet.draw_circle(at, 8.0, Color("141B22"), true, -1.0, true)
		_sheet.draw_circle(at, 5.5, tint, true, -1.0, true)


func _draw_vaults() -> void:
	if _zoom < DETAIL:
		return
	for row in vault_rows():
		var at := place_on(row["at"])
		Pins.hatch(_sheet, at, 9.0, row["tint"])
		_taken.append(Rect2(at, Vector2.ZERO).grow(9.0))
		_write(at, "%s  ·  %s" % [String(row["name"]).to_upper(), row["status"]], 13, (row["tint"] as Color).lightened(0.4), 15.0)


## Up close all of them, and from afar those that no landmark stands for.
func _draw_stations() -> void:
	var rows := station_rows()
	for i in rows.size():
		var alone := not Transit.is_landmark(i)
		if _zoom < DETAIL and not alone:
			continue
		var at := place_on(rows[i]["at"])
		Pins.station(_sheet, at, 7.0, rows[i]["tint"])
		_taken.append(Rect2(at, Vector2.ZERO).grow(9.0))
		_write(at, "%s  ·  BAY %02d" % [String(rows[i]["name"]).to_upper() if alone else "PODS", i + 1], 13, (rows[i]["tint"] as Color).lightened(0.3), 14.0)


func _draw_drains() -> void:
	# There are several at a landmark, so they wait until there is room for them.
	var size_px := clampf(_zoom * 1.1, 2.6, 7.5)
	for row in drain_rows():
		var at := place_on(row["at"])
		Pins.drain(_sheet, at, size_px, row["tint"])
		if _zoom >= 8.0:
			_text(_sheet, at + Vector2(13, 5), "STORM DRAIN", 12, row["tint"], false)


func _draw_bases() -> void:
	var font := get_theme_default_font()
	for row in base_marks():
		if not row["claimed"] and _zoom < DETAIL:
			continue
		var spot := place_on(row["at"])
		var at := spot
		if _zoom <= DETAIL:
			at = _sign_at(row)
			_sheet.draw_line(spot, at, Color(row["tint"], 0.8), 1.5, true)
		_taken.append(Rect2(at, Vector2.ZERO).grow(8.0))
		Pins.base_sign(_sheet, at, 8.0 if row["claimed"] else 6.0, row)
		if not row["claimed"] and _zoom <= DETAIL:
			continue
		var lines: Array[Array] = [[row["name"], 13, (row["tint"] as Color).lightened(0.35)], [row["status"], 12, INK if row["claimed"] else DIM]]
		var wides := lines.map(func(line: Array) -> float: return font.get_string_size(line[0], HORIZONTAL_ALIGNMENT_LEFT, -1, line[1]).x)
		var most: float = wides.max()
		# To the left of it, or else to the right or under it, where nothing is written.
		var from := Vector2(-14.0 - most, 2.0)
		for way: Vector2 in [from, Vector2(14.0, 2.0), Vector2(-most * 0.5, 24.0), Vector2(-most * 0.5, -26.0)]:
			var box := Rect2(at + way - Vector2(3, 12), Vector2(most + 6, 30))
			if not _taken.any(func(other: Rect2) -> bool: return other.intersects(box)):
				from = way
				break
		_taken.append(Rect2(at + from - Vector2(3, 12), Vector2(most + 6, 30)))
		for i in 2:
			var in_by := most - float(wides[i]) if from.x < -14.0 - most * 0.9 else 0.0
			_text(_sheet, at + from + Vector2(in_by, i * 14.0), lines[i][0], lines[i][1], lines[i][2], false)


## A base stands beside the place it belongs to. From afar it steps aside, down and to the left.
func _sign_at(row: Dictionary) -> Vector2:
	return place_on(row["at"]) + (Vector2(-26, 24) if _zoom <= DETAIL else Vector2.ZERO)


## The badges first, so that no name is written over one, and then each name on a side with room.
func _draw_places(me: Vector2) -> void:
	_badges.clear()
	if me.is_finite():
		_taken.append(Rect2(place_on(me), Vector2.ZERO).grow(19.0))
	for id in Places.PLACES:
		var at := place_on(Places.flat([id, 0.0, 0.0]))
		# Step aside for the player's own marker.
		if me.is_finite() and place_on(me).distance_to(at) < 30.0:
			_sheet.draw_line(at, at + Vector2(-34, -20), Color(INK, 0.8), 1.5, true)
			at += Vector2(-34, -20)
		_badges[id] = at
		_taken.append(Rect2(at, Vector2.ZERO).grow(16.0))
	for id in Places.PLACES:
		var look := Places.PLACES[id]
		var at := _badges[id]
		var way := waypoint_at(id)
		if way != "" and Transit.at_place(id) >= 0 and not station_rows().is_empty():
			_sheet.draw_circle(at, 15.0, Pins.VAULT, false, 2.4, true)
		elif way != "":
			_sheet.draw_circle(at, 15.0, OPEN if is_open(way) else Color(DIM, 0.8), false, 2.4, true)
		Signs.badge(_sheet, look["icon"], at, look["tint"])
	# The one somebody is going to is named first, and always.
	var order: Array = Places.PLACES.keys().filter(_is_goal)
	order.append_array(Places.PLACES.keys().filter(func(id: StringName) -> bool: return not _is_goal(id)))
	for id: StringName in order:
		_write(_badges[id], String(Places.PLACES[id]["name"]).to_upper(), 15, INK, 22.0, _is_goal(id))
	# It is in Main Town, so it only gets a mark of its own once the two lie apart.
	var pit := place_on(Places.flat(Places.PIT))
	if pit.distance_to(place_on(Places.flat([Places.PIT[0], 0.0, 0.0]))) > 44.0 and Rect2(Vector2.ZERO, _sheet.size).has_point(pit):
		Signs.badge(_sheet, "house", pit, PIT_TINT)
		_taken.append(Rect2(pit, Vector2.ZERO).grow(16.0))
		_write(pit, "The Pit", 13, PIT_TINT.lightened(0.3), 20.0)


func _is_goal(id: StringName) -> bool:
	return Pins.has_waypoint() and Places.flat([id, 0.0, 0.0]).distance_to(Vector2(Pins.waypoint().x, Pins.waypoint().z)) < 60.0


## Where marks are drawn after the names, which no name is written over.
func _keep_clear() -> void:
	var side_by_side: Dictionary[StringName, int] = {}
	for row in event_rows():
		var at := place_on(row["at"])
		var near := _place_near(at) if _zoom < DETAIL else &""
		if near != &"":
			# Under the badge of that place, as _draw_events lays them out.
			at = place_on(Places.flat([near, 0.0, 0.0])) + Vector2(17.0 * side_by_side.get(near, 0), 27)
			side_by_side[near] = side_by_side.get(near, 0) + 1
		_taken.append(Rect2(at, Vector2.ZERO).grow(9.0))
	for row in ping_spots():
		_taken.append(Rect2(place_on(row[0]), Vector2.ZERO).grow(8.0))
	for row in base_marks():
		if row["claimed"] or _zoom >= DETAIL:
			_taken.append(Rect2(_sign_at(row), Vector2.ZERO).grow(8.0))


## The names of the regions go where the places leave room, close to their middle.
func _draw_country() -> void:
	for row in COUNTRY_NAMES:
		var wide := get_theme_default_font().get_string_size(row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
		for step: int in [0, -1, 1, -2, 2, -3, 3, -4, 4]:
			var at := place_on(row[1]) + Vector2(0, step * 22.0)
			var box := Rect2(at - Vector2(wide * 0.5 + 6, 20), Vector2(wide + 12, 26))
			if not _taken.any(func(other: Rect2) -> bool: return other.intersects(box)):
				_taken.append(box)
				_text(_sheet, at, row[0], 19, Color(INK, 0.92), true)
				break


## Beside `at`, on the first side where nothing is written yet: right, left, over it, under it or
## at one of its corners.
## With no room anywhere it is left out, unless it `must` be there. False if it was.
func _write(at: Vector2, text: String, size_px: int, tint: Color, off: float, must := false) -> bool:
	text = Glass.calm(text)
	var wide := get_theme_default_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	var up := size_px * 0.36
	var room := Rect2(Vector2.ZERO, _sheet.size)
	var first := Vector2(off, up)
	for from: Vector2 in [first, Vector2(-off - wide, up), Vector2(-wide * 0.5, -off), Vector2(-wide * 0.5, off + size_px),
			Vector2(off * 0.6, -off * 0.7), Vector2(off * 0.6, off * 0.7 + size_px), Vector2(-off * 0.6 - wide, -off * 0.7), Vector2(-off * 0.6 - wide, off * 0.7 + size_px)]:
		var box := Rect2(at + from - Vector2(3, size_px - 1), Vector2(wide + 6, size_px + 2))
		if room.encloses(box) and not _taken.any(func(other: Rect2) -> bool: return other.intersects(box)):
			_taken.append(box)
			_text(_sheet, at + from, text, size_px, tint, false)
			return true
	if must:
		_taken.append(Rect2(at + first - Vector2(3, size_px - 1), Vector2(wide + 6, size_px + 2)))
		_text(_sheet, at + first, text, size_px, tint, false)
	return must


func _place_near(at: Vector2) -> StringName:
	for id in Places.PLACES:
		if place_on(Places.flat([id, 0.0, 0.0])).distance_to(at) < CROWD:
			return id
	return &""


## Everything going on now, what matters most first: {at, word, tint, mine}.
func event_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var kits := kit_rows()
	for row in kits:
		if row["mine"]:
			rows.append({"at": row["at"], "word": "%s  ·  %s" % [row["name"], row["note"]], "tint": row["tint"], "mine": true})
	for row in News.rows():
		rows.append({"at": Vector2(row["at"].x, row["at"].z), "word": News.words(row), "tint": row["tint"]})
	for spot in raid_spots():
		rows.append({"at": spot, "word": "RAID", "tint": Pins.RAID})
	for spot in extract_spots():
		rows.append({"at": spot, "word": "EXTRACT", "tint": Pins.EXTRACT})
	for row: Array in [[air_drop_spot(), "SUPPLY DROP", "FF8A2A"], [drop_spot(), "DROP", "FF8A2A"], [convoy_spot(), "CONVOY", "E23A3A"], [flare_spot(), "FLARE", "FF3A1A"]]:
		if (row[0] as Vector2).is_finite():
			rows.append({"at": row[0], "word": row[1], "tint": Color(row[2])})
	for row in kits:
		if not row["mine"]:
			rows.append({"at": row["at"], "word": "KIT", "tint": row["tint"]})
	return rows


## At a place they stand side by side under its badge, so that none covers another.
func _draw_events() -> void:
	for id in News.lines:
		for row: Array in News.lines[id]:
			_sheet.draw_line(place_on(row[0]), place_on(row[1]), Color(0.03, 0.08, 0.08, 0.62), 5.0, true)
			_sheet.draw_dashed_line(place_on(row[0]), place_on(row[1]), row[2], 2.6, 10.0, true, true)
			_sheet.draw_circle(place_on(row[0]), 4.5, row[2], true, -1.0, true)
	var groups: Dictionary[StringName, Array] = {}
	for row in event_rows():
		var at := place_on(row["at"])
		var near := _place_near(at) if _zoom < DETAIL else &""
		if near != &"":
			groups.get_or_add(near, []).append(row)
			continue
		_dot(at, row["tint"])
		_write(at, row["word"], 15 if row.has("mine") else 13, (row["tint"] as Color).lightened(0.4), 14.0, row.has("mine"))
	for id in groups:
		var foot := _badges[id] + Vector2(0, 27)
		var words: PackedStringArray = []
		for i in groups[id].size():
			var row: Dictionary = groups[id][i]
			_dot(foot + Vector2(i * 17.0, 0), row["tint"])
			if row["word"] not in words:
				words.append(row["word"])
		_write(foot + Vector2((groups[id].size() - 1) * 17.0, 0), "  ·  ".join(words), 13, INK, 13.0)


func _dot(at: Vector2, tint: Color) -> void:
	_sheet.draw_circle(at, 9.5, PAPER, true, -1.0, true)
	_sheet.draw_circle(at, 6.5, tint, true, -1.0, true)
	_taken.append(Rect2(at, Vector2.ZERO).grow(9.0))


func _draw_waypoint(me: Vector2) -> void:
	if not Pins.has_waypoint():
		return
	var spot := Vector2(Pins.waypoint().x, Pins.waypoint().z)
	var tip := place_on(spot)
	if not Rect2(Vector2.ZERO, _sheet.size).grow(PIN).has_point(tip):
		return
	_sheet.draw_circle(tip, 5.0, Color(Pins.GOLD, 0.9), false, 2.0, true)
	Pins.pin(_sheet, tip, PIN)
	if not me.is_finite():
		return
	# Beside the pin, on the side with room.
	var side := -1.0 if tip.x > _sheet.size.x - 110.0 else 1.0
	Pins.plate(_sheet, get_theme_default_font(), tip + Vector2(side * 46.0, -PIN * 2.0), Pins.metres(me.distance_to(spot)), 16, Rect2(Vector2.ZERO, _sheet.size).grow(-4.0))


func _draw_vehicles() -> void:
	var rows: Array[Array] = []
	for buggy: Variant in buggies.values():
		if not is_instance_valid(buggy) or zone == null:
			continue
		var local: Vector3 = zone.to_local(buggy.global_position)
		var at := place_on(Vector2(local.x, local.z))
		var home: Array = []
		for row in rows:
			if (row[0] as Vector2).distance_to(at) < NEAR:
				home = row
				break
		if home.is_empty():
			home = [at, []]
			rows.append(home)
		(home[1] as Array).append(buggy)
	for row in rows:
		var parked: Array = row[1]
		if _zoom < DETAIL and _place_near(row[0]) != &"":
			continue
		if parked.size() == 1:
			var nose: Vector3 = -parked[0].global_basis.z
			_marker(_sheet, row[0], Vector2(nose.x, nose.z), VEHICLE, 9.0)
			continue
		var foot: Vector2 = row[0] + Vector2(-(parked.size() - 1) * 7.0, 32.0)
		for i in parked.size():
			_marker(_sheet, foot + Vector2(i * 14.0, 0), Vector2.UP, VEHICLE, 7.5)


func _draw_side() -> void:
	var x := side_x()
	if not flat:
		_side.draw_rect(Rect2(x - 34.0, 0.0, SIDE_WIDE, get_viewport_rect().size.y), Color(UiKit.PLATE, 0.97))
	var index := 0
	for id in Places.PLACES:
		if id == selected or id == hovered_row:
			_side.draw_rect(_row(index), Color(INK, 0.14 if id == selected else 0.07))
		index += 1
	var y := _sheet.position.y + 26.0
	_text(_side, Vector2(x, y), "OPEN WORLD", 30 if flat else 26, INK, false)
	_text(_side, Vector2(x, y + 32), Weekly.badge_text(), 13, Weekly.tint_now(), false)
	var me := player_spot()
	if me.is_finite():
		_text(_side, Vector2(x, y + 58), Places.title_at(me.x, me.y), 19, HERE, false)
	if zone:
		_text(_side, Vector2(x, y + 82), FieldHud.clock_text(zone.atmosphere.time_of_day), 19, Color("BFE3EA"), false)
	y = _sheet.position.y + LIST_AT
	for id in Places.PLACES:
		var look := Places.PLACES[id]
		Signs.badge(_side, look["icon"], Vector2(x + 12, y), look["tint"])
		_text(_side, Vector2(x + 34, y + 1), Places.map_name(id), 17, INK, false)
		var way := waypoint_at(id)
		_text(_side, Vector2(x + 34, y + 19), place_note(id), 13, OPEN if way != "" and is_open(way) else DIM, false)
		y += _row_tall()
	y += 16.0
	_marker(_side, Vector2(x + 12, y), Vector2.UP, HERE, 10.0)
	_text(_side, Vector2(x + 34, y + 5), "You", 15, INK, false)
	_marker(_side, Vector2(x + 112, y), Vector2.UP, VEHICLE, 9.0)
	_text(_side, Vector2(x + 132, y + 5), "Vehicle", 15, INK, false)
	Pins.pin(_side, Vector2(x + 224, y + 10), 6.5)
	var far := ""
	if Pins.has_waypoint() and me.is_finite():
		far = "  " + Pins.metres(me.distance_to(Vector2(Pins.waypoint().x, Pins.waypoint().z)))
	_text(_side, Vector2(x + 240, y + 5), "Waypoint" + far, 15, Pins.GOLD if far != "" else INK, false)
	# On their own line, so a waypoint distance never runs into them.
	_side.draw_circle(Vector2(x + 12, y + 28), 6.0, Color("FF8A2A"), true, -1.0, true)
	_text(_side, Vector2(x + 26, y + 33), "Drop", 15, INK, false)
	_side.draw_circle(Vector2(x + 82, y + 28), 7.0, Color("C4453A"), false, 2.0, true)
	_text(_side, Vector2(x + 96, y + 33), "Hotspot", 15, INK, false)
	Pins.hatch(_side, Vector2(x + 168, y + 28), 6.0, Color("F2776B"))
	_text(_side, Vector2(x + 184, y + 33), "Bunker vault", 15, INK, false)
	var drains: Node = play_root.get_node_or_null(^"StormDrains") if play_root else null
	if drains:
		var shown: bool = drains.pins_shown
		Pins.drain(_side, Vector2(x + 12, y + 53), 6.0, drains.TINT if shown else DIM)
		_text(_side, Vector2(x + 26, y + 58), "Ways underground found  %d / %d      %s  %s" % [drains.found.size(), drains.total(), Controller.either("Z", "LB"), "Hide" if shown else "Show"], 15, INK if shown else DIM, false)
		y += 25.0
	if flat and _zoom < DETAIL:
		_text(_side, Vector2(x, y + 58), "Zoom in for vaults and parked vehicles", 14, DIM, false)
	var foot := get_viewport_rect().size.y - _sheet.position.y
	if Controller.in_hand():
		_text(_side, Vector2(x, foot - 48), "Stick to %s   ·   RT and LT to zoom   ·   Y for the %s" % (["move", "globe"] if flat else ["spin", "flat map"]), 14, DIM, false)
		_text(_side, Vector2(x, foot - 26), "A for a waypoint   ·   X clears it   ·   D-pad for places", 14, DIM, false)
		_text(_side, Vector2(x, foot - 4), "B to close", 14, DIM, false)
		return
	_text(_side, Vector2(x, foot - 48), "Drag to %s   ·   Wheel to zoom   ·   G for the %s" % (["move", "globe"] if flat else ["spin", "flat map"]), 14, DIM, false)
	_text(_side, Vector2(x, foot - 26), "Click for a waypoint   ·   Right click to clear it", 14, DIM, false)
	_text(_side, Vector2(x, foot - 4), "M or Esc to close", 14, DIM, false)


## How far a place is, and which bay of the Vault Hub has the pod to it.
func place_note(id: StringName) -> String:
	var note := ""
	var me := player_spot()
	if me.is_finite():
		var gap := me.distance_to(Places.flat([id, 0.0, 0.0]))
		note = "HERE" if gap < 150.0 else "%.1f km" % (gap / 1000.0)
	if not station_rows().is_empty():
		var bay := Transit.at_place(id)
		return note + ("    POD BAY %02d" % (bay + 1) if bay >= 0 else "")
	var way := waypoint_at(id)
	if way != "":
		note += ("    CLICK TO TRAVEL" if id == selected else "    TRAVEL") if is_open(way) else "    WAYPOINT LOCKED"
	return note


## The stations of the pod network: {at, name, tint}. None on a server without them.
func station_rows() -> Array[Dictionary]:
	var pods: Node = play_root.get_node_or_null(^"TunnelTransit") if play_root else null
	return pods.map_rows() if pods else ([] as Array[Dictionary])


func hotspots() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	if play_root and play_root.has_method("_hotspot_map_spots"):
		spots = play_root._hotspot_map_spots()
	return spots


## Where the supply drop is, or Vector2.INF.
func drop_spot() -> Vector2:
	if play_root and play_root.get("_drop_view"):
		return play_root._drop_view.drop_map_spot()
	return Vector2.INF


## Where the live airborne supply drop is, or Vector2.INF.
func air_drop_spot() -> Vector2:
	if play_root:
		var drops: Node = play_root.get_node_or_null("SupplyDrops")
		if drops and drops.has_method("map_spot"):
			return drops.map_spot()
	return Vector2.INF


## Where the live highway convoy ambush is, or Vector2.INF.
func convoy_spot() -> Vector2:
	if play_root:
		var drops: Node = play_root.get_node_or_null("SupplyDrops")
		if drops and drops.has_method("convoy_map_spot"):
			return drops.convoy_map_spot()
	return Vector2.INF


## Where the live horizon distress flare is, or Vector2.INF.
func flare_spot() -> Vector2:
	if play_root:
		var drops: Node = play_root.get_node_or_null("SupplyDrops")
		if drops and drops.has_method("flare_map_spot"):
			return drops.flare_map_spot()
	return Vector2.INF


## Squad pings as [world xz, kind].
func ping_spots() -> Array:
	var spots: Array = []
	if play_root == null or zone == null:
		return spots
	var pings: Variant = play_root.get("live_pings")
	if pings == null or not pings.has_method("listed_marks"):
		return spots
	for row in pings.listed_marks():
		var local: Vector3 = zone.to_local(row["at"])
		spots.append([Vector2(local.x, local.z), String(row.get("kind", "move")), row.get("tint", Color("F4F7FA"))])
	return spots


## Raid sites, as world x and z. Live raids are the ones the compass also marks.
func raid_spots() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	if play_root == null:
		return spots
	var raids: Node = play_root.get_node_or_null(^"CoopRaids")
	if raids and raids.has_method("map_spots"):
		spots = raids.map_spots()
	return spots


## Dropped tactical packs still inside their twenty-minute clock.
func kit_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if play_root and play_root.get("dropped_kits"):
		rows = play_root.dropped_kits.map_rows()
	return rows


## Active extraction beacons, as world x and z.
func extract_spots() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	if play_root and play_root.get("extract_beacons"):
		spots = play_root.extract_beacons.map_spots()
	return spots


## The entrances of the bunker vaults: {at, name, status, tint, phase}.
func vault_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if play_root and play_root.get("bunkers"):
		rows = play_root.bunkers.map_rows()
	return rows


func toggle_drains() -> void:
	var drains: Node = play_root.get_node_or_null(^"StormDrains") if play_root else null
	if drains:
		drains.toggle_pins()


## The storm-drain entrances this player has found: {at, name, id, tint}.
func drain_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var drains: Node = play_root.get_node_or_null(^"StormDrains") if play_root else null
	if drains:
		rows = drains.map_rows()
	return rows


## Every hideout, as hideouts.gd describes them.
func base_marks() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if play_root and play_root.get("hideouts"):
		found = play_root.hideouts.markers()
	return found


func vehicle_spots() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	for buggy: Variant in buggies.values():
		if zone and is_instance_valid(buggy):
			var local: Vector3 = zone.to_local(buggy.global_position)
			spots.append(Vector2(local.x, local.z))
	return spots


func player_spot() -> Vector2:
	var who: Variant = play_root.get("player") if play_root else null
	if zone == null or not is_instance_valid(who):
		return Vector2.INF
	var local: Vector3 = zone.to_local(who.global_position)
	return Vector2(local.x, local.z)


func player_nose() -> Vector3:
	return -(play_root.player as Node3D).global_basis.z


static func waypoint_at(id: StringName) -> String:
	for point in Places.WAYPOINTS:
		if point["spot"][0] == id:
			return point["id"]
	return ""


func is_open(way: String) -> bool:
	return play_root != null and play_root.has_method("can_travel") and play_root.can_travel(way)


func _text(on: Control, at: Vector2, text: String, size_px: int, tint: Color, centred: bool) -> void:
	text = Glass.calm(text)
	var font := get_theme_default_font()
	if centred:
		at.x -= font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x * 0.5
	on.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 5, Color(0.03, 0.05, 0.05, 0.85 * tint.a))
	on.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, tint)


static func _marker(on: Control, at: Vector2, way: Vector2, tint: Color, size_px: float) -> void:
	way = way.normalized() if way.length() > 0.001 else Vector2.UP
	var side := way.orthogonal()
	var shape := PackedVector2Array([at + way * size_px, at - way * size_px * 0.7 + side * size_px * 0.6, at - way * size_px * 0.7 - side * size_px * 0.6])
	on.draw_colored_polygon(shape, tint)
	shape.append(shape[0])
	on.draw_polyline(shape, INK, 1.4, true)
