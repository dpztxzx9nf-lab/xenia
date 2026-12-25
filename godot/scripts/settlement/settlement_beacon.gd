extends Node3D
## What a held compound gets for its people: three double bunks behind the house, and a shortwave
## set beside the garage pad. Put on the air, the set tells everyone that there is a safe haven here. That is
## real radio noise for WorldStimuli, so infected come to it as to any other, and raiders grow
## curious wherever on their routes they hear it. A blackout takes it off the air at once.

const Sites := preload("res://scripts/world_gen/clan_base_sites.gd")
const Looks := preload("res://scripts/settlement/settlement_mesh.gd")
const Sounds := preload("res://scripts/settlement/settlement_sounds.gd")

const BUNKS := 3
const BEDS := BUNKS * 2
## In the yard's own space.
const BUNK_Z := -8.2
const BUNK_X: Array[float] = [-3.4, 0.0, 3.4]
const SET_AT := Vector3(4.75, 0.0, 0.02)
const NOISE := 70.0  # How far the noise of it carries to ears.
const HEARD_BY_SETS := 650.0  # How far other people's sets pick it up.
const PULSE := 1.0
const CARRIER_EVERY := 7.0
const LAMP := Color("FFCF7A")

var manager: Node3D
var base := -1
var on_air := false
var bunks: Array[Node3D] = []
var radio: Node3D

var _pulse_in := 0.0
var _voice_in := 0.0
var _lit := false
var _blink := false
var _bodies: Array[StaticBody3D] = []


func setup(host: Node3D, i: int) -> void:
	manager = host
	base = i
	name = "Haven%d" % i


func _ready() -> void:
	place()
	for i in BUNKS:
		var bed := Looks.bunk(i)
		add_child(bed)
		bed.position = Vector3(BUNK_X[i], 0, BUNK_Z)
		bed.rotation.y = PI * 0.5
		bunks.append(bed)
	radio = Looks.radio_set()
	add_child(radio)
	radio.position = SET_AT
	for body in find_children("*", "StaticBody3D", true, false):
		_bodies.append(body)
	_paint(true)


func _exit_tree() -> void:
	WorldStimuli.silence(self)


## The yard is where the scene has it.
func place() -> void:
	global_transform = manager.clan.global_transform * (manager.clan.bases[base]["frame"] as Transform3D)
	force_update_transform()
	for body in _bodies:
		body.force_update_transform()


## Where to stand to work the set, in the scene.
func desk() -> Vector3:
	return global_transform * (SET_AT + Vector3(0, 0, 0.95))


func powered() -> bool:
	return manager.clan.powered(base)


## True if that is what it is now.
func broadcast(on: bool) -> bool:
	if on and not powered():
		return false
	if on == on_air:
		return true
	on_air = on
	_pulse_in = 0.0
	_voice_in = 1.5
	Sounds.play("on_air" if on else "off_air", radio.global_position + Vector3.UP)
	if not on:
		WorldStimuli.silence(self)
	_paint(true)
	return true


func tick(delta: float) -> void:
	if on_air and not powered():
		broadcast(false)
		manager.toast("The beacon went dead with the power", Looks.RED)
	_paint()
	if not on_air:
		return
	_pulse_in -= delta
	if _pulse_in <= 0.0:
		_pulse_in = PULSE
		_blink = not _blink
		var mast := radio.global_position + Vector3.UP * 2.0
		WorldStimuli.radio(mast, NOISE, self)
		get_tree().call_group(&"raider_manager", &"hear_broadcast", get_instance_id(), mast, HEARD_BY_SETS, PULSE)
	_voice_in -= delta
	if _voice_in <= 0.0:
		_voice_in = CARRIER_EVERY
		Sounds.play("carrier", radio.global_position + Vector3.UP)


func _paint(anyway := false) -> void:
	var lit := powered()
	if lit != _lit or anyway:
		_lit = lit
		for bed in bunks:
			Looks.set_lamp(bed, lit, LAMP)
	Looks.set_lamp(radio, on_air and _blink, Looks.RED)
