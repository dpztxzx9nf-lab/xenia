extends Node3D
## The grapple of somebody who plays elsewhere: the arm up, the cable, the hook in the wall and the
## winch that hums. Without it they would be seen to fly up a house by themselves.

const Winch := preload("res://scripts/grapple_winch.gd")
const Box := preload("res://scripts/audio/sound_box.gd")

var gear: Array[Node3D] = []

var _flown := 0.0
var _pulls := false
var _voice: AudioStreamPlayer3D
var _motor: AudioStreamPlayer3D


func _ready() -> void:
	gear = Winch.make_gear(self)
	_voice = _speaker(-5.0)
	_motor = _speaker(-9.0)
	_motor.stream = Box.loop("grapple_loop")
	put_away()


func _speaker(db: float) -> AudioStreamPlayer3D:
	var voice := AudioStreamPlayer3D.new()
	voice.bus = WorldSfx.effects_bus()
	voice.volume_db = db
	voice.max_distance = 60.0
	voice.unit_size = 9.0
	add_child(voice)
	return voice


## Whether `told` is what told() in grapple_winch.gd makes.
static func is_told(told: Variant) -> bool:
	return told is Array and told.size() == 4 and told.all(func(part: Variant) -> bool: return (part is float or part is int) and is_finite(part))


func put_away() -> void:
	if visible and _pulls:
		_say("grapple_release")
	visible = false
	_pulls = false
	_motor.stop()


## After the body has been posed.
func reel(delta: float, body: Node3D, rig: Node3D, end: Vector3, pulls: bool) -> void:
	var up := body.global_basis.y.normalized()
	if not visible:
		visible = true
		_flown = 0.0
		_say("grapple_launch")
	_flown += Winch.HOOK_SPEED * delta
	if pulls and not _pulls:
		_say("grapple_bite")
		if not WorldSfx.silent:
			_motor.play()
	_pulls = pulls
	Winch.reach_out(rig, body.global_transform, up, end)
	Winch.stretch(gear, Winch.left_hand(rig, body.global_transform, up), end, INF if pulls else _flown, up, body.global_basis.z)


func _say(what: String) -> void:
	if not WorldSfx.silent:
		_voice.stream = Box.take(what)
		_voice.play()
