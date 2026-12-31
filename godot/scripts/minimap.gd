extends Control

# Local corner minimap. No interaction. Follows the player and shows a nearby radius.
# Whatever is out of view but near enough to matter waits at the rim and points the way.

const News := preload("res://scripts/world_gen/world_news.gd")
const UiKit := preload("res://scripts/hud/ui_kit.gd")
const VIEW := 220.0
const LOCAL_SIZE := 90.0

const Regions := preload("res://scripts/world_regions.gd")
const FullMap := preload("res://scripts/vehicles/highway_map.gd")
const Pins := preload("res://scripts/world_gen/map_pins.gd")
const Ink := preload("res://scripts/world_gen/map_ink.gd")
const Raiders := preload("res://scripts/raiders/raider_manager.gd")
## Things within this many metres show at the rim, to say which way they are.
const SIGHT := 170.0
const FRIEND_SIGHT := 1200.0
const DRAIN_SIGHT := 160.0
const LOOK_ROOM := 25.0  # Metres further than SIGHT to look for them, for what is left behind by then.
const FADE := 25.0  # Metres over which a sign at the rim comes and goes.
const BAR := 22.0  # The name of the region, along the bottom.
const RIM := 18.0
const SCALE := VIEW / LOCAL_SIZE
const MID := Vector2(VIEW, VIEW) * 0.5
## Where the middle of a sign may be.
const INNER := Rect2(RIM, RIM, VIEW - RIM * 2.0, VIEW - RIM * 2.0 - BAR - 2.0)
const CONE_REACH := 62.0
const CONE_HALF := deg_to_rad(34.0)
const CONE_STEPS := 8
const HORDE := 2  # This many zombies of one pack, up and close together, are marked as a crowd.
const HORDE_WIDE := 20.0
## The ground is a picture of more than fits on the map. It is slid and turned under the signs, and
## only taken again when its edge comes near. Whatever moves is a sign, not a part of it.
const PICTURE := 512
const PICTURE_SIZE := 150.0  # Metres. The map's own corners are 64 m from its middle.
const PICTURE_ROOM := 9.0  # Metres to go before the next.
const PICTURE_CLIMB := 3.0
const PICTURE_AGE := 6.0  # Seconds before the next, for the time of day.
const PICTURE_LAYER := 1 << 11  # What WorldPerfCuller puts on it.
const ROADS: Array[Color] = [Color("434B57"), Color("B79A6B"), Color("A67A50")]  # By WorldRoadSplines.Kind.
const ROAD_TILE := 96.0  # As WorldRoadSplines.OWNER.

var play_root: Node3D
var zone: Node3D
var buggies: Dictionary = {}
var _cam: Camera3D
var _vp: SubViewport
var _ground: TextureRect
var _taken_at := Vector3.INF
var _taken_right := Vector3.RIGHT
var _taken_up := Vector3.UP
var _taken_age := INF
var _icons: Control
var _ink: Ink  # What the small signs are drawn on.
var _icons_age := 1.0
var _icons_at := Vector3.INF
var _icons_look := Vector3.ZERO
var _region: Label
var _place_wait := 0.0
# What stands still and is near enough to show, looked up again with the name of the region.
var _pois: Array[Dictionary] = []
var _vaults: Array[Dictionary] = []
var _drains: Array[Dictionary] = []
var _stations: Array[Dictionary] = []  # Of the pod network.
var _bases: Array[Dictionary] = []
# This frame's view of the ground: where the player is, and what is right and ahead on the map.
var _origin := Vector3.ZERO
var _right := Vector3.RIGHT
var _look := Vector3.FORWARD
var _zombies: Array[Node3D] = []  # Those that show.
var _packs: Dictionary[int, Array] = {}  # pack -> [nearest zombie, its distance, all of them]
var _roads: Array[Array] = []  # [points in metres from _road_from, width, tint]
var _road_from := Vector2.INF


func _ready() -> void:
	custom_minimum_size = Vector2(VIEW, VIEW)
	size = Vector2(VIEW, VIEW)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var window := Control.new()
	window.clip_contents = true
	window.size = Vector2(VIEW, VIEW)
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(window)

	_vp = SubViewport.new()
	_vp.own_world_3d = false
	_vp.transparent_bg = false
	_vp.size = Vector2i(PICTURE, PICTURE)
	_vp.positional_shadow_atlas_size = 0
	# Colours as they are, at any hour and in any weather. Lit like the world, the ground came out black.
	_vp.debug_draw = Viewport.DEBUG_DRAW_UNSHADED
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)

	_ground = TextureRect.new()
	_ground.texture = _vp.get_texture()
	_ground.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ground.size = Vector2.ONE * PICTURE_SIZE * SCALE
	_ground.pivot_offset = _ground.size * 0.5
	_ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.add_child(_ground)

	_cam = Camera3D.new()
	_cam.current = true
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = PICTURE_SIZE
	_cam.near = 0.2
	_cam.far = 42.0
	_cam.cull_mask = PICTURE_LAYER
	var plain := Environment.new()
	plain.background_mode = Environment.BG_COLOR
	plain.background_color = Pins.SLATE
	_cam.environment = plain
	_vp.add_child(_cam)

	_icons = Control.new()
	_icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icons.clip_contents = true
	_icons.size = Vector2(VIEW, VIEW)
	_ink = Ink.new(_icons)
	_icons.draw.connect(_draw_icons)
	add_child(_icons)

	var bar := ColorRect.new()
	bar.color = Color(Pins.SLATE, 0.82)
	bar.position = Vector2(0, VIEW - BAR)
	bar.size = Vector2(VIEW, BAR)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)

	_region = Label.new()
	_region.position = Vector2(8, VIEW - BAR)
	_region.size = Vector2(VIEW - 74, BAR)
	_region.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_region.clip_text = true
	_region.add_theme_font_size_override("font_size", 13)
	_region.add_theme_color_override("font_color", Pins.INK)
	_region.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_region)

	var frame := Panel.new()
	var edge := StyleBoxFlat.new()
	edge.draw_center = false
	edge.set_border_width_all(2)
	edge.border_color = Pins.SLATE
	frame.add_theme_stylebox_override("panel", edge)
	frame.position = Vector2(-2, -2)
	frame.size = Vector2(VIEW + 4, VIEW + 4)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)


func _process(delta: float) -> void:
	if play_root == null or _cam == null or not is_visible_in_tree():
		return
	var player := play_root.get("player") as Node3D
	if player == null:
		return
	var up := Boot.surface_up(player.global_position)
	var ahead := (-player.global_basis.z).slide(up)
	if ahead.length() < 0.001:
		ahead = up.cross(Vector3.RIGHT)
	_look = ahead.normalized()
	_right = _look.cross(up).normalized()
	_origin = player.global_position
	_taken_age += delta
	if _taken_age > PICTURE_AGE or _origin.distance_to(_taken_at) > PICTURE_ROOM or absf((_origin - _taken_at).dot(up)) > PICTURE_CLIMB or up.dot(_taken_up) < 0.9995:
		_take_picture(up)
	_ground.position = _spot(_taken_at) - _ground.pivot_offset
	_ground.rotation = Vector2(_taken_right.dot(_right), -_taken_right.dot(_look)).angle()
	_place_wait -= delta
	if zone and _place_wait <= 0.0:
		_place_wait = 0.25
		var local: Vector3 = zone.to_local(_origin)
		_region.text = String(Regions.region_at(Vector2(local.x, local.z))["name"]).to_upper()
		_sync_roads(Vector2(local.x, local.z))
		_sync_places(Vector2(local.x, local.z))
	# Up to 60 times a second while something turns or walks, and rarely while nothing does.
	_icons_age += delta
	var still := _origin.distance_squared_to(_icons_at) < 0.0004 and _look.dot(_icons_look) > 0.999999
	if _icons_age >= (0.1 if still else 0.0155):
		_icons_age = 0.0
		_icons_at = _origin
		_icons_look = _look
		_icons.queue_redraw()


func _take_picture(up: Vector3) -> void:
	_taken_at = _origin
	_taken_right = _right
	_taken_up = up
	_taken_age = 0.0
	_cam.global_position = _origin + up * 28.0
	_cam.look_at(_origin, _look)
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


# Where things go

## A world place on the map, whether or not it is in view.
func _spot(at: Vector3) -> Vector2:
	var gap := at - _origin
	return MID + Vector2(gap.dot(_right), -gap.dot(_look)) * SCALE


## The same way as `spot` from the player, but no further than the rim.
static func to_rim(spot: Vector2) -> Vector2:
	var way := spot - MID
	var room := 1.0
	if way.x != 0.0:
		room = minf(room, ((INNER.end.x if way.x > 0.0 else INNER.position.x) - MID.x) / way.x)
	if way.y != 0.0:
		room = minf(room, ((INNER.end.y if way.y > 0.0 else INNER.position.y) - MID.y) / way.y)
	return MID + way * room


## Puts what is drawn next at `spot`, or at the rim with an arrowhead pointing on to it.
## False if it is further than `sight` metres and should not be drawn.
func _place_sign(spot: Vector2, sight: float, reach: float, tint: Color) -> bool:
	var far := (spot - MID).length() / SCALE
	if far >= sight:
		return false
	var at := to_rim(spot)
	var size := clampf((sight - far) / FADE, 0.0, 1.0)
	var out := spot.distance_to(at)
	if out > 0.5:
		# The arrowhead grows as the thing leaves the view, so nothing pops.
		size *= lerpf(1.0, 0.85, minf(out / 20.0, 1.0))
		var way := (spot - at).normalized()
		_ink.draw_set_transform(at, 0.0, Vector2.ONE * size)
		Pins.chevron(_ink, way * reach, way, 4.5 * minf(out / 12.0, 1.0), tint)
	_ink.draw_set_transform(at, 0.0, Vector2.ONE * size)
	return true


func _heading_on_map(node: Node3D) -> Vector2:
	var nose := -node.global_basis.z
	var way := Vector2(nose.dot(_right), -nose.dot(_look))
	return way.normalized() if way.length() > 0.001 else Vector2.UP


# What there is to show

func _sync_zombies(player: Node3D) -> void:
	_zombies.clear()
	_packs.clear()
	for body: Node in get_tree().get_nodes_in_group("zombies"):
		var zombie := body as Node3D
		# Nobody can tell a sleeper from a body, and raiders only show when they shoot.
		if zombie == null or zombie.get("asleep") == true or zombie.is_in_group("raiders"):
			continue
		var far := player.global_position.distance_to(zombie.global_position)
		if far > SIGHT:
			continue
		_zombies.append(zombie)
		var number := int(zombie.get_meta("pack", -1))
		if number < 0:
			continue
		var pack: Array = _packs.get_or_add(number, [zombie, far, []])
		if far < pack[1]:
			pack[0] = zombie
			pack[1] = far
		pack[2].append(zombie)


## The landmarks, bunkers, drains and bases near by. To list them all takes longer than to draw them.
func _sync_places(here: Vector2) -> void:
	_pois.clear()
	for region in Regions.all():
		for poi: Dictionary in region["pois"]:
			if here.distance_to(poi["at"]) < SIGHT + LOOK_ROOM:
				_pois.append(poi)
	var bunkers: Variant = play_root.get("bunkers")
	_vaults = _near_rows(bunkers.map_rows(), here) if bunkers else _none()
	var drains := play_root.get_node_or_null(^"StormDrains")
	_drains = _near_rows(drains.map_rows(), here) if drains else _none()
	var pods := play_root.get_node_or_null(^"TunnelTransit")
	_stations = _near_rows(pods.map_rows(), here) if pods else _none()
	var hideouts: Variant = play_root.get("hideouts")
	_bases = _near_rows(hideouts.markers(), here) if hideouts else _none()


static func _none() -> Array[Dictionary]:
	return []


static func _near_rows(rows: Array[Dictionary], here: Vector2) -> Array[Dictionary]:
	return rows.filter(func(row: Dictionary) -> bool: return here.distance_to(row["at"]) < SIGHT + LOOK_ROOM)


## The roads near by, worked out again only when the player has gone some way.
func _sync_roads(here: Vector2) -> void:
	var tile := (here / ROAD_TILE).floor() * ROAD_TILE
	if tile == _road_from or not Boot.flat_world:
		return
	_road_from = tile
	_roads.clear()
	var roads: WorldRoadSplines = zone.field.roads
	var near := Rect2(tile, Vector2.ONE * ROAD_TILE).grow(LOCAL_SIZE)
	for line in roads.lines:
		var points := PackedVector2Array()
		var last: int = line["first"] + line["count"] - 1
		for i in range(line["first"], last + 1):
			var at := Vector2(roads.px[i], roads.pz[i])
			var inside := near.has_point(at)
			if inside:
				points.append(at - tile)
			if points.size() > 1 and (not inside or i == last):
				_roads.append([points, roads.half[i] * 2.0 * SCALE, ROADS[line["kind"]]])
			if not inside:
				points = PackedVector2Array()


# Drawing

func _draw_icons() -> void:
	if play_root == null:
		return
	var player := play_root.get("player") as Node3D
	if player == null:
		return
	_sync_zombies(player)
	_draw_roads()
	_draw_hordes()
	_ink.flush()
	_draw_cone()
	if zone:
		var here := zone.to_local(_origin)
		for poi in _pois:
			var place: Vector2 = poi["at"]
			if _place_sign(_spot(zone.to_global(Vector3(place.x, here.y, place.y))), SIGHT, 15.0, poi["tint"]):
				FullMap.badge(_ink, poi["icon"], Vector2.ZERO, poi["tint"])
	_ink.draw_set_transform(Vector2.ZERO)
	if play_root.get("_drop_view") and zone:
		var drop: Vector2 = play_root._drop_view.drop_map_spot()
		if drop.is_finite():
			var here := zone.to_local(_origin)
			var spot := _spot(zone.to_global(Vector3(drop.x, here.y, drop.y)))
			if _place_sign(spot, SIGHT, 12.0, Pins.DROP):
				_ink.draw_circle(Vector2.ZERO, 6.0, Pins.DROP, true, -1.0, true)
				_ink.draw_circle(Vector2.ZERO, 6.0, Pins.INK, false, 1.4, true)
			_ink.draw_set_transform(Vector2.ZERO)
	if zone:
		var here := zone.to_local(_origin)
		for row in News.rows():
			if _place_sign(_spot(zone.to_global(Vector3(row["at"].x, here.y, row["at"].z))), SIGHT, 12.0, row["tint"]):
				_ink.draw_circle(Vector2.ZERO, 6.0, row["tint"], true, -1.0, true)
				_ink.draw_circle(Vector2.ZERO, 6.0, Pins.INK, false, 1.4, true)
			_ink.draw_set_transform(Vector2.ZERO)
	if play_root.get("extract_beacons") and zone:
		var lifts: Array = play_root.extract_beacons.map_spots()
		var here := zone.to_local(_origin)
		for drop: Vector2 in lifts:
			var spot := _spot(zone.to_global(Vector3(drop.x, here.y, drop.y)))
			if _place_sign(spot, SIGHT, 12.0, Pins.EXTRACT):
				_ink.draw_circle(Vector2.ZERO, 6.0, Pins.EXTRACT, true, -1.0, true)
				_ink.draw_circle(Vector2.ZERO, 6.0, Pins.INK, false, 1.4, true)
			_ink.draw_set_transform(Vector2.ZERO)
	if play_root.get("dropped_kits") and zone:
		var kits: Array = play_root.dropped_kits.map_rows()
		var here := zone.to_local(_origin)
		for row: Dictionary in kits:
			var tint: Color = row["tint"]
			var spot := _spot(zone.to_global(Vector3(row["at"].x, here.y, row["at"].y)))
			if _place_sign(spot, FRIEND_SIGHT, 12.0, tint):
				_ink.draw_circle(Vector2.ZERO, 6.0, tint, true, -1.0, true)
				_ink.draw_circle(Vector2.ZERO, 6.0, Pins.INK, false, 1.4, true)
			_ink.draw_set_transform(Vector2.ZERO)
	if zone and not _vaults.is_empty():
		var here := zone.to_local(_origin)
		for vault in _vaults:
			if _place_sign(_spot(zone.to_global(Vector3(vault["at"].x, here.y, vault["at"].y))), SIGHT, 12.0, vault["tint"]):
				Pins.hatch(_ink, Vector2.ZERO, 5.0, vault["tint"])
			_ink.draw_set_transform(Vector2.ZERO)
	if zone and not _drains.is_empty():
		var here := zone.to_local(_origin)
		for row in _drains:
			# Those further off are not shown at the rim: there are too many of them.
			if Vector2(here.x, here.z).distance_to(row["at"]) < DRAIN_SIGHT and _place_sign(_spot(zone.to_global(Vector3(row["at"].x, here.y, row["at"].y))), SIGHT, 10.0, row["tint"]):
				Pins.drain(_ink, Vector2.ZERO, 4.5, row["tint"])
			_ink.draw_set_transform(Vector2.ZERO)
	if zone and not _stations.is_empty():
		var here := zone.to_local(_origin)
		for row in _stations:
			if _place_sign(_spot(zone.to_global(Vector3(row["at"].x, here.y, row["at"].y))), SIGHT, 12.0, row["tint"]):
				Pins.station(_ink, Vector2.ZERO, 6.0, row["tint"])
			_ink.draw_set_transform(Vector2.ZERO)
	if zone and not _bases.is_empty():
		var here := zone.to_local(_origin)
		for row in _bases:
			var spot := _spot(zone.to_global(Vector3(row["at"].x, here.y, row["at"].y)))
			if _place_sign(spot, SIGHT, 12.0, row["tint"]):
				Pins.base_sign(_ink, Vector2.ZERO, 7.0, row)
				if row["claimed"]:
					var font := get_theme_default_font()
					var wide := font.get_string_size(row["tag"], HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
					_ink.draw_string(font, Vector2(-wide * 0.5, 19), row["tag"], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Pins.INK)
			_ink.draw_set_transform(Vector2.ZERO)
	for buggy: Variant in buggies.values():
		if is_instance_valid(buggy) and buggy.local_seat() < 0 and _place_sign(_spot(buggy.global_position), SIGHT, 12.0, Pins.VEHICLE):
			_draw_vehicle(_heading_on_map(buggy))
	_ink.draw_set_transform(Vector2.ZERO)
	for zombie in _zombies:
		if is_instance_valid(zombie):
			var at := _spot(zombie.global_position)
			_ink.draw_circle(at, 4.6, Pins.SLATE, true, -1.0, true)
			_ink.draw_circle(at, 3.2, Pins.ZOMBIE, true, -1.0, true)
	var friends: Variant = play_root.get("remotes")
	if friends is Dictionary:
		for friend: Variant in friends.values():
			if is_instance_valid(friend) and friend.got_state and not friend.tag_hidden:
				var tint := Pins.DOWN if friend.is_down() else Pins.FRIEND
				if _place_sign(_spot(friend.global_position), FRIEND_SIGHT, 12.0, tint):
					_draw_friend(_heading_on_map(friend), friend.is_down(), tint)
	_draw_pings()
	_draw_player()
	_draw_waypoint()
	_ink.flush()


func _draw_pings() -> void:
	if play_root == null:
		return
	var pings: Variant = play_root.get("live_pings")
	if pings == null or not pings.has_method("listed_marks"):
		return
	for row in pings.listed_marks() + Raiders.marks(play_root):
		var kind := String(row.get("kind", "move"))
		var tint := Color("F4F7FA")
		match kind:
			"hostile", "danger":
				tint = Color("FF3B3B")
			"loot":
				tint = UiKit.AMBER
			"vehicle":
				tint = Color("3FD6FF")
			"objective":
				tint = Color("5CDB6A")
		if row.get("tint") is Color:
			tint = row["tint"]
		if _place_sign(_spot(row["at"]), FRIEND_SIGHT, 12.0, tint):
			if kind == "hostile" or kind == "danger":
				Pins.diamond(_ink, Vector2.ZERO, 5.5, tint)
			else:
				_ink.draw_circle(Vector2.ZERO, 5.0, tint, true, -1.0, true)
		_ink.draw_set_transform(Vector2.ZERO)


func _draw_roads() -> void:
	if zone == null or _roads.is_empty():
		return
	var start: Vector3 = zone.to_global(Vector3(_road_from.x, zone.to_local(_origin).y, _road_from.y))
	var east: Vector3 = zone.global_basis.x
	var south: Vector3 = zone.global_basis.z
	var lay := Transform2D(Vector2(east.dot(_right), -east.dot(_look)) * SCALE, Vector2(south.dot(_right), -south.dot(_look)) * SCALE, _spot(start))
	# Every edge first, so that junctions are left open.
	for road in _roads:
		_icons.draw_polyline(lay * (road[0] as PackedVector2Array), Pins.INK, road[1] + 3.0, true)
	for road in _roads:
		_icons.draw_polyline(lay * (road[0] as PackedVector2Array), road[2], road[1], true)


func _draw_hordes() -> void:
	for pack: Array in _packs.values():
		# Around the nearest one, as stragglers may be anywhere.
		if not is_instance_valid(pack[0]):
			continue
		var first: Vector3 = pack[0].global_position
		var sum := Vector3.ZERO
		var count := 0
		var reach := 0.0
		for zombie: Variant in pack[2]:
			if is_instance_valid(zombie) and zombie.global_position.distance_to(first) < HORDE_WIDE:
				sum += zombie.global_position
				count += 1
				reach = maxf(reach, zombie.global_position.distance_to(first))
		if count < HORDE:
			continue
		var spot := _spot(sum / count)
		var wide := clampf(reach * 0.7 + 4.0, 8.0, HORDE_WIDE) * SCALE
		_ink.draw_set_transform(Vector2.ZERO)
		_ink.draw_circle(spot, wide, Color(Pins.ZOMBIE, 0.2), true, -1.0, true)
		_ink.draw_circle(spot, wide, Color(Pins.ZOMBIE, 0.8), false, 1.5, true)
		# In view the zombies themselves say it.
		if not INNER.has_point(spot) and _place_sign(spot, SIGHT, 13.0, Pins.ZOMBIE):
			_ink.draw_circle(Vector2.ZERO, 9.0, Pins.SLATE, true, -1.0, true)
			_ink.draw_circle(Vector2.ZERO, 9.0, Pins.ZOMBIE, false, 1.8, true)
			_draw_skull()
	_ink.draw_set_transform(Vector2.ZERO)


func _draw_skull() -> void:
	_ink.draw_circle(Vector2(0, -1.2), 4.6, Pins.ZOMBIE, true, -1.0, true)
	_ink.draw_rect(Rect2(-2.6, 1.6, 5.2, 3.6), Pins.ZOMBIE)
	for side: float in [-1.0, 1.0]:
		_ink.draw_circle(Vector2(side * 1.8, -1.0), 1.3, Pins.SLATE, true, -1.0, true)


## A car from above, nose first.
func _draw_vehicle(way: Vector2) -> void:
	var side := way.orthogonal()
	for step in 2:
		var grow := 1.8 if step == 0 else 0.0
		var nose := way * (8.0 + grow)
		var tail := -way * (7.0 + grow)
		var wide := side * (4.4 + grow)
		Pins.solid(_ink, PackedVector2Array([nose - wide * 0.6, nose + wide * 0.6, way * 4.0 + wide, tail + wide, tail - wide, way * 4.0 - wide]), Pins.SLATE if step == 0 else Pins.VEHICLE)
	_ink.draw_line(way * 2.2 - side * 2.8, way * 2.2 + side * 2.8, Pins.SLATE, 2.4)
	_ink.draw_line(-way * 4.2 - side * 2.6, -way * 4.2 + side * 2.6, Pins.SLATE, 1.6)


func _draw_friend(way: Vector2, down: bool, tint: Color) -> void:
	if not down:
		Pins.chevron(_ink, way * 6.5, way, 4.0, tint)
	_ink.draw_circle(Vector2.ZERO, 7.0, Pins.SLATE, true, -1.0, true)
	_ink.draw_circle(Vector2.ZERO, 5.2, tint, true, -1.0, true)
	if down:
		_ink.draw_line(Vector2(-3, 0), Vector2(3, 0), Pins.INK, 2.0)
		_ink.draw_line(Vector2(0, -3), Vector2(0, 3), Pins.INK, 2.0)


## What the camera sees, which on foot need not be the way the body faces.
func _draw_cone() -> void:
	var camera := play_root.get_viewport().get_camera_3d()
	var way := _heading_on_map(camera) if camera else Vector2.UP
	var fan := PackedVector2Array([MID])
	var tints := PackedColorArray([Color(Pins.HERE, 0.6)])
	for i in CONE_STEPS + 1:
		fan.append(MID + way.rotated(lerpf(-CONE_HALF, CONE_HALF, float(i) / CONE_STEPS)) * CONE_REACH)
		tints.append(Color(Pins.HERE, 0.1))
	_icons.draw_polygon(fan, tints)
	_icons.draw_polyline_colors(PackedVector2Array([fan[1], MID, fan[-1]]), PackedColorArray([Color(Pins.INK, 0.15), Color(Pins.INK, 0.85), Color(Pins.INK, 0.15)]), 1.4, true)


func _draw_player() -> void:
	_ink.draw_set_transform(MID)
	for step in 2:
		var size := 1.0 if step else 1.3
		Pins.solid(_ink, PackedVector2Array([Vector2(0, -10) * size, Vector2(7.5, 7.5) * size, Vector2(0, 3.5), Vector2(-7.5, 7.5) * size]), Pins.HERE if step else Pins.INK)
	_ink.draw_set_transform(Vector2.ZERO)


func _draw_waypoint() -> void:
	if not Pins.has_waypoint():
		return
	var mark := Pins.waypoint()
	var spot := Vector2.ZERO
	var far := 0.0
	if Boot.flat_world:
		if zone == null:
			return
		var here := zone.to_local(_origin)
		spot = _spot(zone.to_global(Vector3(mark.x, here.y, mark.z)))
		far = Vector2(mark.x - here.x, mark.z - here.z).length()
	else:
		spot = _spot(mark * Boot.PLANET_RADIUS)
		far = mark.angle_to(_origin - Boot.PLANET_CENTER) * Boot.PLANET_RADIUS
	var at := to_rim(spot)
	_place_sign(spot, INF, 13.0, Pins.GOLD)
	if spot.distance_to(at) > 0.5:
		_ink.draw_circle(Vector2.ZERO, 10.0, Pins.SLATE, true, -1.0, true)
		_ink.draw_circle(Vector2.ZERO, 10.0, Pins.GOLD, false, 2.0, true)
		Pins.diamond(_ink, Vector2.ZERO, 5.0, Pins.GOLD)
	else:
		Pins.pin(_ink, Vector2.ZERO, 7.0)
	_ink.draw_set_transform(Vector2.ZERO)
	# The distance goes on the inner side of the sign.
	var foot := at + Vector2(0, 21.0 if at.y < MID.y else (-21.0 if spot != at else -32.0))
	Pins.plate(_ink, get_theme_default_font(), foot, Pins.metres(far), 13, Rect2(3, 3, VIEW - 6.0, VIEW - BAR - 6.0))
