extends Node3D
## The tunnel round a pod that is under way: the same rings as at the back of every bay, reaching
## on into the dark. The pod drives into it and out of it for real. In between the pod keeps its
## place in the world and the rings come past it instead, since the stops are kilometres apart.
## It lies in the space of the bay that the pod is leaving or coming to.

const Build := preload("res://scripts/tunnel_transit/transit_build.gd")
const Sites := preload("res://scripts/tunnel_transit/transit_sites.gd")

const RINGS := 50
const LAMP_EVERY := Build.LAMP_EVERY  # Between the lights that sweep through the pod.
const LAMPS := 4

var speed := 0.0
## 1 while the pod goes away from the platform, -1 while it comes to one.
var way := 1.0
## Where the pod is along the bay.
var pod_at := 0.0
## How far the rings have come since they lay as they do in a bay.
var gone := 0.0

var _count := 0

var _tube: Node3D
var _lamps: Array[OmniLight3D] = []
var _between := false


func _init() -> void:
	name = "TransitRide"
	# It moves every frame and never with the steps.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _ready() -> void:
	_tube = Node3D.new()
	add_child(_tube)
	Build.tunnel(_tube, RINGS)
	for k in LAMPS:
		var lamp := OmniLight3D.new()
		lamp.light_color = Color("D8F2F5")
		# Soft, for it is a flicker inside the pod. Only the tunnel moves for whoever wants no flashes.
		lamp.light_energy = 0.0 if bool(Settings.get_value("reduced_flashes")) else 0.45
		lamp.omni_range = 12.0
		lamp.shadow_enabled = false
		add_child(lamp)
		_lamps.append(lamp)
	_place()


## Stand it at a bay. Whether the pod is between stops, where nothing is behind it either.
func lie_at(bay: Transform3D, between: bool) -> void:
	transform = bay
	_between = between
	_place()


## How far a lamp is past where one hangs in the bay, if one has come by since the last time that
## anybody asked, or else -1.
func just_whole() -> float:
	var count := floori(gone / LAMP_EVERY)
	var one := count != _count
	_count = count
	return fposmod(gone, LAMP_EVERY) if one else -1.0


func _process(delta: float) -> void:
	if _between:
		gone += speed * delta
	_place()


func _place() -> void:
	if _tube == null:
		return
	# Whole numbers of lamps, so that it looks the same before and after.
	var slip := -way * fposmod(gone, LAMP_EVERY) if _between else 0.0
	_tube.position.z = slip - (LAMP_EVERY * 7.0 if _between else 0.0)
	var first := floorf(pod_at / LAMP_EVERY)
	for k in LAMPS:
		_lamps[k].position = Vector3(0, Sites.TUBE_RISE + 1.5, Build.FIRST + (first + k - 1) * LAMP_EVERY + slip)
		_lamps[k].visible = _between or _lamps[k].position.z > 1.0
