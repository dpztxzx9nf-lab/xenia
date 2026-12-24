extends Control
## The road map on the full map: every region with its name, the roads as they are driven,
## the places worth going to, the player and every buggy. North is up. The globe is far too
## small to show any of this.

const Highway := preload("res://scripts/vehicles/highway_buggies.gd")
const Regions := preload("res://scripts/world_regions.gd")
const MARGIN := 28.0
const TOP := 100.0  # Below the title and the connection line.
const TITLE := 58.0
const LAND := Rect2(-360, -1220, 1600, 2640)  # What the map covers, in the zone's space.
const PAPER := Color("16211F")
const HOME_LAND := Color("2F4A2C")
const HIGH_LAND := Color("35504A")
const DESERT_LAND := Color("8A5A38")
const HARBOR_LAND := Color("3A5558")
const INK := Color("FFF4D6")
const ROAD := Color("D9DCD6")
const WATER := Color("4FA3B5")
const HERE := Color("28C3D6")
const BUGGY := Color("F56B1A")

var zone: Node3D
var buggies: Dictionary = {}
var play_root: Node3D
var _panel := Rect2()
var _scale := 1.0
var _roads: Array = []  # [points, width]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## Everything written on the map.
func labels() -> Array[String]:
	var found: Array[String] = []
	for region in Regions.all():
		found.append(String(region["name"]))
		for poi: Dictionary in region["pois"]:
			found.append(String(poi["name"]))
	return found


func _draw() -> void:
	var room := get_viewport_rect().size
	_scale = (room.y - TOP - MARGIN * 2.0) / LAND.size.y
	_panel = Rect2(MARGIN, TOP + MARGIN - 6.0, LAND.size.x * _scale, LAND.size.y * _scale)
	draw_rect(_panel.grow(6), Color(INK, 0.9))
	draw_rect(_panel.grow(4), PAPER)
	_land()
	if _roads.is_empty() and zone:
		_survey()
	for pass_over in 2:
		for road: Array in _roads:
			var points: PackedVector2Array = road[0]
			var shown := PackedVector2Array()
			for spot in points:
				shown.append(_map(spot))
			draw_polyline(shown, ROAD if pass_over else Color(0.05, 0.07, 0.07), road[1] + (0.0 if pass_over else 3.0), true)
	for region in Regions.all():
		_name(region)
	for region in Regions.all():
		for poi: Dictionary in region["pois"]:
			_place(poi)
	for id: Variant in buggies:
		var buggy: Node3D = buggies[id]
		if is_instance_valid(buggy) and zone:
			_arrow(_flat(buggy.global_position), -buggy.global_transform.basis.z, BUGGY, 8.0)
	_player()
	_legend()


func _land() -> void:
	draw_circle(_map(Vector2.ZERO), 338.0 * _scale, HOME_LAND, true, -1.0, true)
	for region in Regions.all():
		if region["home"]:
			continue
		var area: Rect2 = region["bounds"]
		var fill := HIGH_LAND
		if region["id"] == Regions.DESERT_ID:
			fill = DESERT_LAND
		elif region["id"] == Regions.HARBOR_ID:
			fill = HARBOR_LAND
		draw_rect(Rect2(_map(area.position), area.size * _scale), fill)
		if region["id"] == Regions.HARBOR_ID:
			var sea := Rect2(area.position, Vector2(area.size.x * 0.38, area.size.y))
			draw_rect(Rect2(_map(sea.position), sea.size * _scale), WATER)
		elif region["id"] == Regions.PASS_ID:
			# Ridge marks along the edges nobody can climb.
			var y := area.position.y + 24.0
			while y < area.end.y - 40.0:
				for x: float in [area.position.x + 22.0, area.end.x - 22.0]:
					_peak(Vector2(x, y))
				y += 62.0
			var x := area.position.x + 76.0
			while x < area.end.x - 50.0:
				_peak(Vector2(x, area.position.y + 18.0))
				x += 62.0
	if zone and zone.streamer:
		for land: Node3D in zone.streamer.regions:
			if land.has_method("_gorge_middle"):
				var creek := PackedVector2Array()
				for step in 30:
					var at := lerpf(-180.0, 172.0, step / 29.0)
					creek.append(_map(Vector2(at, land._gorge_middle(at))))
				draw_polyline(creek, WATER, 3.0, true)


func _peak(spot: Vector2) -> void:
	var at := _map(spot)
	draw_colored_polygon(PackedVector2Array([at + Vector2(-8, 6), at + Vector2(0, -8), at + Vector2(8, 6)]), Color("6C7F7C"))
	draw_colored_polygon(PackedVector2Array([at + Vector2(-3, -3), at + Vector2(0, -8), at + Vector2(3, -3), at + Vector2(0, -1)]), Color("F0F5F5"))


## The roads themselves, so the map can never disagree with the ground.
func _survey() -> void:
	for road in zone.roads:
		var points := PackedVector2Array()
		var s := 0.0
		while s < road.length:
			points.append(road.at(s).origin)
			s += 10.0
		points.append(road.at(road.length if not road.closed else 0.0).origin)
		_roads.append([points, 3.4 if road.half > 4.0 else 2.2])
	for region: Node3D in zone.streamer.regions:
		var points := PackedVector2Array()
		for i in range(0, region.line.size(), 2):
			points.append(Vector2(region.line[i].x, region.line[i].z))
		_roads.append([points, 3.4])
		if "TRAIL" in region:
			var trail: PackedVector2Array = PackedVector2Array(region.TRAIL)
			if trail.size() > 1:
				_roads.append([trail, 1.4])


func _name(region: Dictionary) -> void:
	_text(_map(region["label_at"]), String(region["name"]).to_upper(), 17, INK, true)


func _place(poi: Dictionary) -> void:
	var at := _map(poi["at"])
	var tint: Color = poi["tint"]
	badge(self, poi["icon"], at, tint)
	# Names go on whichever side has room.
	var wide := get_theme_default_font().get_string_size(poi["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var right := at.x + 16.0 + wide < _panel.end.x - 4.0
	_text(at + Vector2(16.0 if right else -16.0 - wide, 5.0), poi["name"], 13, tint.lightened(0.25), false)


## The round sign for a place, here and on the corner map.
static func badge(on: CanvasItem, kind: String, at: Vector2, tint: Color) -> void:
	on.draw_circle(at, 11.0, PAPER, true, -1.0, true)
	on.draw_circle(at, 11.0, tint, false, 2.0, true)
	match kind:
		"tent":
			on.draw_colored_polygon(PackedVector2Array([at + Vector2(-6, 5), at + Vector2(0, -6), at + Vector2(6, 5)]), tint)
			on.draw_colored_polygon(PackedVector2Array([at + Vector2(-2, 5), at + Vector2(0, 0), at + Vector2(2, 5)]), PAPER)
		"house":
			on.draw_colored_polygon(PackedVector2Array([at + Vector2(-7, 0), at + Vector2(0, -6), at + Vector2(7, 0)]), tint)
			on.draw_rect(Rect2(at + Vector2(-5, 0), Vector2(10, 5)), tint)
			on.draw_rect(Rect2(at + Vector2(-1.5, 1.5), Vector2(3, 3.5)), PAPER)
		"pump":
			on.draw_rect(Rect2(at + Vector2(-4, -5), Vector2(6, 10)), tint)
			on.draw_rect(Rect2(at + Vector2(-2.5, -3.5), Vector2(3, 3)), PAPER)
			on.draw_polyline(PackedVector2Array([at + Vector2(2, -2), at + Vector2(5, 0), at + Vector2(5, 4)]), tint, 1.6)
		"bridge":
			on.draw_line(at + Vector2(-8, -2), at + Vector2(8, -2), tint, 2.4)
			on.draw_arc(at + Vector2(0, 5), 6.0, PI, TAU, 14, tint, 2.0, true)
		"tower":
			on.draw_rect(Rect2(at + Vector2(-4, -6), Vector2(8, 5)), tint)
			for side: float in [-1.0, 1.0]:
				on.draw_line(at + Vector2(side * 3, -1), at + Vector2(side * 5, 7), tint, 1.8)
			on.draw_line(at + Vector2(-4, 3), at + Vector2(4, 3), tint, 1.4)


func _text(at: Vector2, text: String, size_px: int, tint: Color, centred: bool) -> void:
	var font := get_theme_default_font()
	if centred:
		at.x -= font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x * 0.5
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 5, Color(0.03, 0.05, 0.05, 0.9))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, tint)


func _player() -> void:
	var player: Variant = play_root.get("player") if play_root else null
	if not is_instance_valid(player) or zone == null:
		return
	var spot := _flat(player.global_position)
	var at := _map(spot)
	draw_circle(at, 15.0, Color(HERE, 0.28), true, -1.0, true)
	_arrow(spot, -player.global_transform.basis.z, HERE, 10.0)
	var title := "YOU ARE IN  %s" % String(Regions.region_at(spot)["name"]).to_upper()
	_text(Vector2(_panel.position.x, TITLE), title, 20, INK, false)


func _legend() -> void:
	var at := Vector2(_panel.position.x + 14.0, _panel.end.y - 14.0)
	_marker(at, Vector2.UP, BUGGY, 8.0)
	_text(at + Vector2(14, 5), "BUGGY", 13, INK, false)
	_marker(at + Vector2(82, 0), Vector2.UP, HERE, 8.0)
	_text(at + Vector2(96, 5), "YOU", 13, INK, false)


func _arrow(spot: Vector2, nose: Vector3, tint: Color, size_px: float) -> void:
	var way := Vector2(nose.x, nose.z)
	_marker(_map(spot), way.normalized() if way.length() > 0.001 else Vector2.UP, tint, size_px)


func _marker(at: Vector2, way: Vector2, tint: Color, size_px: float) -> void:
	var side := way.orthogonal()
	var shape := PackedVector2Array([at + way * size_px, at - way * size_px * 0.7 + side * size_px * 0.6, at - way * size_px * 0.7 - side * size_px * 0.6])
	draw_colored_polygon(shape, tint)
	shape.append(shape[0])
	draw_polyline(shape, INK, 1.4, true)


func _flat(at: Vector3) -> Vector2:
	var local: Vector3 = zone.to_local(at)
	return Vector2(local.x, local.z)


func _map(spot: Vector2) -> Vector2:
	return _panel.position + (spot - LAND.position) * _scale
