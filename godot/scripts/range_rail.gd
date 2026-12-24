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


func _ready() -> void:
	var reach := span + 0.7
	var kit := Kit.new()
	for z: float in [-0.13, 0.13]:
		kit.box(Vector3(0, height, z), Vector3(reach * 2.0, 0.09, 0.06), STEEL, Basis.IDENTITY, 0.0)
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
	for x: float in [-0.2, 0.2]:
		kit.tube(Vector3(x, 0.09, -0.18), Vector3(x, 0.09, 0.18), 0.07, STAND, 12)
	kit.commit(_carriage, Kit.painted())
	runner = RUNNER.new()
	runner.ping = ping
	runner.position.y = LIFT
	_carriage.add_child(runner)
	runner._voice.pitch_scale = 0.86
	advance(0.0)


func advance(time: float) -> void:
	_carriage.position.x = place_at(time)


func place_at(time: float) -> float:
	var turn := (time + offset) * PI * speed / (2.0 * span)
	return span * asin(TURN * sin(turn)) / asin(TURN)
