extends Node
## What a vehicle's lamps and engine do to the world around it. The lamps themselves are in
## vehicle_model.gd and the switch in drivable_buggy.gd. This turns them on for a driver who
## gets in after dark, and tells WorldStimuli about the beams and the noise of the engine.
##
## It works for a vehicle that someone else drives as well, so whichever game runs the zombies
## knows about every vehicle.

const ENGINE_EVERY := 0.5
const SPREAD := deg_to_rad(35.0)  # The two lamps and the little they turn outwards, as one cone.
const LOW := 0.05  # Idling at the kerb is too quiet to draw anyone.

const HAZE_LONG := 9.0
const HAZE := 0.30

var buggy: Node3D

var _engine_wait := 0.0
var _haze: Array[MeshInstance3D] = []
var _driven := false
var _greet := false  # A driver has sat down, and their game has yet to look at the hour.


func _ready() -> void:
	name = "VehicleHeadlights"
	buggy.seated.connect(func(_player: Node3D, seat: int) -> void:
		_greet = _greet or seat == 0 and buggy.local_seat() == 0)


func _exit_tree() -> void:
	WorldStimuli.end_beam(get_instance_id())


func _physics_process(delta: float) -> void:
	if _greet and not buggy.following:
		_greet = false
		if after_dark():
			buggy.set_lights(true)
	var driven: bool = buggy.occupant(0) != null
	_engine_wait -= delta
	# Nobody at the wheel gives off nothing, so half a second is soon enough to look again.
	if not driven and not _driven and _engine_wait > 0.0:
		return
	_driven = driven
	_hang_haze()
	_shine(driven)
	if _engine_wait <= 0.0:
		_engine_wait = ENGINE_EVERY
		var effort := maxf(buggy.throttle, buggy.top_speed_share())
		var moving: bool = absf(buggy.speed) > 1.2 or buggy.throttle > 0.12
		if driven and buggy.engine == buggy.Engine_.ON and effort > LOW and moving:
			WorldStimuli.engine(buggy.global_position, effort, buggy, buggy.noise)


## True after dark. A map can say so itself; otherwise the world's own night is used.
func after_dark() -> bool:
	if buggy.is_dark.is_valid():
		return bool(buggy.is_dark.call())
	return WorldStimuli.darkness >= 0.45


## The beams show faintly in the night air. From behind the wheel they would only be a veil.
func _hang_haze() -> void:
	if _haze.is_empty() or not is_instance_valid(_haze[0]):
		_haze.clear()
		for lamp: SpotLight3D in buggy.model._beams:
			var haze := TacticalFlashlight.make_haze(0.07, 1.5, HAZE_LONG, HAZE)
			lamp.add_child(haze)
			_haze.append(haze)
	var inside: bool = buggy.view != null and buggy.local_seat() >= 0 and buggy.view.first_person
	for haze in _haze:
		haze.visible = not inside


# Parked vehicles keep their lamps lit all night, and nobody comes to look at those.
func _shine(driven: bool) -> void:
	var lamps: Array[SpotLight3D] = buggy.model._beams
	if not driven or not buggy.lights_on or lamps.is_empty():
		WorldStimuli.end_beam(get_instance_id())
		return
	var from := Vector3.ZERO
	var ahead := Vector3.ZERO
	for lamp in lamps:
		from += lamp.global_position / lamps.size()
		ahead -= lamp.global_basis.z
	var skip: Array[RID] = [buggy.get_rid()]
	WorldStimuli.beam(get_instance_id(), from, ahead, lamps[0].spot_range, SPREAD, skip)
