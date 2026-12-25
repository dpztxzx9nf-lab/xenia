extends Node3D
## A lateral rail with one runner on a carriage. It holds a steady speed for practising
## lead, and eases through each turn instead of snapping round.

const Kit := preload("res://scripts/map_kit.gd")
const RUNNER := preload("res://scripts/range_runner.gd")
const STEEL := Color("37536B")
const STAND := Color("F0A93A")
const STOP := Color("E2553A")
const TURN := 0.97
const LIFT := 0.72

var span := 5.0
var speed := 3.0
var height := 0.6
var offset := 0.0
var ping: AudioStreamWAV
var runner: RUNNER
var _carriage: Node3D
var _wheels: Array[Node3D] = []
const WHEEL := 0.07


func _ready() -> void:
	var reach := span + 0.7
	var kit := Kit.new()
	for z: float in [-0.13, 0.13]:
		# An I-beam: web, and a wide flange above and below it.
		kit.box(Vector3(0, height - 0.02, z), Vector3(reach * 2.0, 0.11, 0.035), STEEL, Basis.IDENTITY, 0.0)
		for y: float in [-0.075, 0.035]:
			kit.box(Vector3(0, height + y, z), Vector3(reach * 2.0, 0.022, 0.085), STEEL.lightened(0.14), Basis.IDENTITY, 0.0)
	# The drive cable between the beams, and its motor and pulley at the ends.
	kit.tube(Vector3(-reach, height + 0.03, 0), Vector3(reach, height + 0.03, 0), 0.012, Color("172636"), 6)
	var motor := Vector3(-reach - 0.34, height - 0.02, 0)
	kit.box(motor, Vector3(0.50, 0.40, 0.46), STAND, Basis.IDENTITY, 0.04)
	for k in 4:
		kit.box(motor + Vector3(-0.15 + k * 0.10, 0.215, 0), Vector3(0.045, 0.05, 0.38), STEEL, Basis.IDENTITY, 0.0)
	kit.tube(motor + Vector3(0, 0, 0.23), motor + Vector3(0, 0, 0.27), 0.13, STEEL, 18)
	kit.tube(motor + Vector3(0, 0, 0.27), motor + Vector3(0, 0, 0.29), 0.05, STOP, 12)
	if motor.y > 0.30:
		kit.box(Vector3(motor.x, (motor.y - 0.2) * 0.5, 0), Vector3(0.14, motor.y - 0.2, 0.14), STEEL, Basis.IDENTITY, 0.0)
		kit.box(Vector3(motor.x, 0.03, 0), Vector3(0.44, 0.06, 0.50), STEEL, Basis.IDENTITY, 0.0)
	kit.tube(Vector3(reach + 0.16, height, -0.05), Vector3(reach + 0.16, height, 0.05), 0.15, STAND, 18)
	var legs := maxi(3, roundi(reach / 1.4))
	for i in legs + 1:
		var x := lerpf(-reach + 0.12, reach - 0.12, float(i) / legs)
		kit.box(Vector3(x, height - 0.07, 0), Vector3(0.12, 0.06, 0.44), STAND, Basis.IDENTITY, 0.0)
		for s: float in [-1.0, 1.0]:
			kit.tube(Vector3(x, height - 0.08, s * 0.12), Vector3(x, 0, s * (0.16 + height * 0.22)), 0.035, STAND, 6)
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * reach, height + 0.12, 0), Vector3(0.12, 0.32, 0.46), STOP, Basis.IDENTITY, 0.02)
	kit.commit(self, Kit.painted())

	_carriage = Node3D.new()
	_carriage.position.y = height
	add_child(_carriage)
	kit = Kit.new()
	kit.ground_shade = false
	kit.box(Vector3(0, 0.15, 0), Vector3(0.62, 0.10, 0.30), STOP, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 0.24, -0.05), Vector3(0.10, 0.20, 0.05), STEEL, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.10, 0.17), Vector3(0.66, 0.05, 0.03), STEEL, Basis.IDENTITY, 0.0)
	kit.commit(_carriage, Kit.painted())
	for x: float in [-0.2, 0.2]:
		var wheel := Node3D.new()
		wheel.position = Vector3(x, 0.04 + WHEEL, 0)
		_carriage.add_child(wheel)
		kit = Kit.new()
		kit.ground_shade = false
		kit.tube(Vector3(0, 0, -0.20), Vector3(0, 0, 0.20), WHEEL, STAND, 14)
		# A spoke across the face shows it turning.
		kit.box(Vector3(0, 0, 0.202), Vector3(WHEEL * 1.7, 0.026, 0.01), STEEL, Basis.IDENTITY, 0.0)
		kit.commit(wheel, Kit.painted(), ["main"])
		_wheels.append(wheel)
	runner = RUNNER.new()
	runner.ping = ping
	runner.position.y = LIFT
	_carriage.add_child(runner)
	runner._voice.pitch_scale = 0.86
	advance(0.0)


func advance(time: float) -> void:
	_carriage.position.x = place_at(time)
	for wheel in _wheels:
		wheel.rotation.z = -_carriage.position.x / WHEEL


func place_at(time: float) -> float:
	var turn := (time + offset) * PI * speed / (2.0 * span)
	return span * asin(TURN * sin(turn)) / asin(TURN)
