extends Node3D
## The marks that lead to a place without a pin: bits of orange tape, each in sight of the last, see
## `trail` in story_plan.gd, and arrows of chalk on the walls under the ground, see `chalk`. They hang there for everybody, whatever they have done so far. Only the
## ones near the player are made.

const Plan := preload("res://scripts/missions/story_plan.gd")
const Kit := preload("res://scripts/map_kit.gd")
const Camps := preload("res://scripts/missions/camp_props.gd")
const Dens := preload("res://scripts/missions/den_props.gd")

const SEEN := 150.0
const FAR := 190.0
const CHALK_SEEN := 45.0
const CHALK_HIGH := 1.05  # As high as a boy of eight reaches.

static var _mesh: ArrayMesh
static var _paint: Material

var marks: Dictionary[int, MeshInstance3D] = {}

var arrows: Array[MeshInstance3D] = []

var _spots: Array[Vector3] = []
var _walls: Array[Array] = []  # [where and how it is turned, which way it points].


func _ready() -> void:
	name = "StoryTrail"
	for row in Plan.MISSIONS:
		for step: Dictionary in row["steps"]:
			for spot: Vector2 in step.get("trail", []):
				_spots.append(Vector3(spot.x, Plan.Places.height_at(spot.x, spot.y), spot.y))
			for row_of: Array in step.get("chalk", []):
				_walls.append([Plan.frame_of([&"room", row_of[0], row_of[1], row_of[2]]).translated(Vector3.UP * CHALK_HIGH), row_of[3]])
	arrows.resize(_walls.size())


func _exit_tree() -> void:
	_mesh = null
	_paint = null
	Dens.clear()


func mind(here: Vector3) -> void:
	for i in _walls.size():
		var gap := here.distance_to((_walls[i][0] as Transform3D).origin)
		if arrows[i] and gap > CHALK_SEEN * 1.5:
			arrows[i].queue_free()
			arrows[i] = null
		elif arrows[i] == null and gap < CHALK_SEEN:
			arrows[i] = Dens.chalk_arrow(_walls[i][1])
			arrows[i].transform = (_walls[i][0] as Transform3D) * arrows[i].transform
			add_child(arrows[i])
	for i in _spots.size():
		var gap := here.distance_to(_spots[i])
		if marks.has(i):
			if gap > FAR:
				marks[i].queue_free()
				marks.erase(i)
		elif gap < SEEN:
			_hang(i)


func _hang(i: int) -> void:
	if _mesh == null:
		_paint = WorldStyle.loose(0.7, 0.0)
		var kit := Kit.new()
		kit.ground_shade = false
		Camps.tie_mark(kit)
		var holder := Node3D.new()
		_mesh = kit.commit(holder, null)["main"].mesh
		holder.free()
	var mark := MeshInstance3D.new()
	mark.mesh = _mesh
	mark.material_override = _paint
	mark.position = _spots[i]
	mark.rotation.y = i * 2.3
	mark.visibility_range_end = FAR
	add_child(mark)
	marks[i] = mark
