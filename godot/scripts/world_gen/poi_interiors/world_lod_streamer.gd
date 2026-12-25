extends Node
## Distance visibility for the town interiors. Exterior shells stay crisp from afar;
## interior partitions, furniture, lights and trim fade out past mid-range so GL
## Compatibility keeps a steady frame as the places fill in.

const DETAIL_END := 108.0
const DETAIL_MARGIN := 16.0
const LIGHT_END := 86.0
const SHELL_END := 0.0  # 0 keeps a mesh drawn for as far as the camera sees.
const HIDE_DETAIL := 168.0
const SHOW_DETAIL := 148.0

var buildings: Array[Node3D] = []
var drains: Array[Node3D] = []

var _player: Node3D
var _hidden: Dictionary[Node3D, bool] = {}


func setup(player: Node3D) -> void:
	name = "WorldLodStreamer"
	_player = player


func watch_building(building: Node3D) -> void:
	buildings.append(building)
	_paint(building)


func watch_drain(drain: Node3D) -> void:
	drains.append(drain)
	_paint(drain)


## Walk every mesh under `root` and give interior pieces a mid-range fade.
func _paint(root: Node3D) -> void:
	for piece: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var kind: StringName = piece.get_meta(&"lod", &"shell")
		if kind == &"detail":
			mark_detail(piece)
		elif kind == &"light":
			mark_light(piece)
		else:
			mark_shell(piece)


static func mark_detail(piece: GeometryInstance3D) -> void:
	piece.set_meta(&"lod", &"detail")
	piece.visibility_range_end = DETAIL_END
	piece.visibility_range_end_margin = DETAIL_MARGIN
	piece.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


static func mark_light(piece: GeometryInstance3D) -> void:
	piece.set_meta(&"lod", &"light")
	piece.visibility_range_end = LIGHT_END
	piece.visibility_range_end_margin = 12.0
	piece.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


static func mark_shell(piece: GeometryInstance3D) -> void:
	piece.set_meta(&"lod", &"shell")
	piece.visibility_range_end = SHELL_END
	piece.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


## Called from the interiors manager. Hides interior detail past mid-range, with a
## margin so a player walking the line does not flicker.
func stream(at: Vector3) -> void:
	if _player == null:
		return
	for building in buildings:
		if not is_instance_valid(building):
			continue
		var gap := building.global_position.distance_to(at)
		var hide := gap > (SHOW_DETAIL if _hidden.get(building, false) else HIDE_DETAIL)
		if hide == _hidden.get(building, false):
			continue
		_hidden[building] = hide
		if building.has_method("set_detail_live"):
			building.set_detail_live(not hide)


func detail_hidden(building: Node3D) -> bool:
	return _hidden.get(building, false)


func configured_detail_end() -> float:
	return DETAIL_END
