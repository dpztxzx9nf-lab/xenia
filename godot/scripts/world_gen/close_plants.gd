class_name ClosePlants
extends Node3D
## The plants and rocks nearest the camera, in full. The tiles draw all of them with simple
## shapes, a whole tile at once; within REACH the same ones stand here with every bough and leaf,
## one crowd for each shape, and world_foliage.gdshader leaves them out of the tiles. Both go by
## the same circle, so there is never a plant twice and never one missing.
##
## It is a child of WorldTerrainStreamer, which tells it of every near tile. Only for looking at.

const Quality := preload("res://scripts/graphics_quality.gd")
const REACH := 46.0
## The camera may go this far before the crowds are gathered again.
const STEP := 4.0

var _origin: WorldOrigin
var _tiles: Dictionary[Vector3i, Dictionary] = {}  # What stands on each: shapes, roots, places, tones.
var _shown: Dictionary[Vector3i, bool] = {}
var _crowds: Dictionary[Array, MultiMeshInstance3D] = {}
var _at := Vector2.INF
var _dirty := false


func setup(streamer: Node3D, origin: WorldOrigin) -> void:
	name = "ClosePlants"
	_origin = origin
	streamer.add_child(self)
	origin.recentered.connect(func(_shift: Vector3) -> void: _gather())
	for id: StringName in PlantShapes.VARIANTS:
		if String(id).ends_with("_far"):
			continue
		for variant: int in PlantShapes.VARIANTS[id]:
			var many := MultiMesh.new()
			many.transform_format = MultiMesh.TRANSFORM_3D
			many.use_colors = true  # Without them this renderer paints the crowd black.
			many.use_custom_data = true
			many.mesh = WorldShapes.close(id, variant)
			var crowd := MultiMeshInstance3D.new()
			crowd.name = "%s%d" % [String(id).to_pascal_case(), variant]
			crowd.multimesh = many
			crowd.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			if id == &"tuft":
				crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(crowd)
			_crowds[[id, variant]] = crowd


## A near tile is there, or there anew.
func know(key: Vector3i, tile: WorldTile) -> void:
	var shapes: Array[Array] = []
	var roots := PackedVector2Array()
	var places: Array[Transform3D] = []
	var tones := PackedFloat32Array()
	for id in tile.props:
		if not PlantShapes.VARIANTS.has(id):
			continue
		for spot: Transform3D in tile.props[id]:
			var dice := PlantShapes.dice_at(tile.middle_x + spot.origin.x, tile.middle_z + spot.origin.z)
			shapes.append([id, PlantShapes.variant_at(id, dice)])
			roots.append(Vector2(spot.origin.x, spot.origin.z))
			places.append(spot)
			tones.append(float(posmod(dice, WorldShapes.TONES)) / (WorldShapes.TONES - 1))
	_tiles[key] = {"x": tile.middle_x, "z": tile.middle_z, "half": tile.size * 0.5, "shapes": shapes, "roots": roots, "places": places, "tones": tones}
	_dirty = true


func forget(key: Vector3i) -> void:
	if _tiles.erase(key):
		_shown.erase(key)
		_dirty = true


## Tiles have come or gone. Only those that can be seen count: until then an older one is drawn.
func refresh(is_shown: Callable) -> void:
	for key in _tiles:
		var shown: bool = is_shown.call(key)
		if shown != _shown.get(key, false):
			_shown[key] = shown
			_dirty = true
	if _dirty and _at.is_finite():
		_gather()


## Look from this world place. Cheap to call every frame.
func look_from(x: float, z: float) -> void:
	if _at.is_finite() and _at.distance_squared_to(Vector2(x, z)) < STEP * STEP:
		return
	_at = Vector2(x, z)
	_gather()


func _reach() -> float:
	# Looked up, not named, so that tools which run without the autoloads can still draw plants.
	var prefs := get_node_or_null("/root/Settings")
	var chosen := str(prefs.values.get("quality", "High")) if prefs != null else "High"
	var preset: Dictionary = Quality.PRESETS.get(chosen, Quality.PRESETS["High"])
	return REACH * float(preset["detail"])


func _gather() -> void:
	_dirty = false
	if not _at.is_finite():
		return
	var reach := _reach()
	var from := _origin.to_local(_at.x, 0.0, _at.y)
	var stand: Dictionary[Array, Array] = {}
	for key in _tiles:
		var tile := _tiles[key]
		var here := _at - Vector2(tile["x"], tile["z"])
		if not _shown.get(key, false) or maxf(absf(here.x), absf(here.y)) > reach + tile["half"]:
			continue
		var roots: PackedVector2Array = tile["roots"]
		var middle := _origin.to_local(tile["x"], 0.0, tile["z"])
		for i in roots.size():
			if roots[i].distance_squared_to(here) < reach * reach:
				var shape: Array = tile["shapes"][i]
				if not stand.has(shape):
					stand[shape] = [[], []]
				var place: Transform3D = tile["places"][i]
				place.origin += middle
				stand[shape][0].append(place)
				stand[shape][1].append(tile["tones"][i])
	for shape in _crowds:
		var many := _crowds[shape].multimesh
		var row: Array = stand.get(shape, [[], []])
		var count: int = row[0].size()
		if many.instance_count < count:
			many.instance_count = ceili(count / 16.0) * 16
		many.visible_instance_count = count
		_crowds[shape].visible = count > 0
		for i in count:
			many.set_instance_transform(i, row[0][i])
			many.set_instance_color(i, Color.WHITE)
			many.set_instance_custom_data(i, Color(row[1][i], 0.0, 0.0))
	WorldShapes.foliage().set_shader_parameter(&"close_from", Vector2(to_global(from).x, to_global(from).z))
	WorldShapes.foliage().set_shader_parameter(&"close_reach", reach)
