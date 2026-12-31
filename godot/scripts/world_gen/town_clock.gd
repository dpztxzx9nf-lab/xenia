extends Node3D
## The hands of the clock on Main Town's hall, one pair for each side of the tower. They tell the
## time of the world, so whoever looks up knows how long it is until dark. poi_kit_town.gd draws
## the dials.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Style := preload("res://scripts/world_gen/surfaces/world_style.gd")
const HALL := [&"main_street", -37.0, -2.0]
const YAW := 90.0
const DIAL := Vector3(0, 13.3, 1.5)  # The middle of the tower at the height of its dials.
const OUT := 2.29  # From there to the hands.
const SEEN := 420.0
const HOUR := Vector3(0.12, 0.74, 0.04)
const MINUTE := Vector3(0.08, 0.98, 0.04)

var _zone: Node3D
var _hours: Array[Node3D] = []
var _minutes: Array[Node3D] = []
var _wait := 0.0


func setup(zone: Node3D) -> void:
	name = "TownClock"
	_zone = zone
	zone.add_child(self)
	position = Places.stand(HALL) + Basis(Vector3.UP, deg_to_rad(YAW)) * DIAL
	var paint := Style.prop(0.9, 0.0, Color("2b2f36"))
	for k in 4:
		var side := Node3D.new()
		side.rotation.y = deg_to_rad(YAW + k * 90.0)
		add_child(side)
		_hours.append(_hand(side, HOUR, OUT, paint))
		_minutes.append(_hand(side, MINUTE, OUT + 0.03, paint))
	_turn()


func _hand(side: Node3D, size: Vector3, out: float, paint: Material) -> Node3D:
	var axle := Node3D.new()
	axle.position.z = out
	side.add_child(axle)
	var piece := MeshInstance3D.new()
	piece.mesh = BoxMesh.new()
	piece.mesh.size = size
	piece.material_override = paint
	piece.position.y = size.y * 0.5 - 0.1  # A little of it reaches past the axle.
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.visibility_range_end = SEEN
	axle.add_child(piece)
	return axle


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = 1.0
		_turn()


func _turn() -> void:
	var hour: float = _zone.atmosphere.time_of_day
	for hand in _hours:
		hand.rotation.z = -TAU * fmod(hour, 12.0) / 12.0
	for hand in _minutes:
		hand.rotation.z = -TAU * fmod(hour, 1.0)
