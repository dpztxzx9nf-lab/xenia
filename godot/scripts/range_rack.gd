extends Node3D
## A row of knockdown plates on a steel beam, with a run timer and its own reset paddle.
## The first plate down starts the clock; the last one stops it and the rack stands itself up.

signal progressed(down: int, total: int, elapsed: float, split: float)
signal reset

const Kit := preload("res://scripts/map_kit.gd")
const PLATE := preload("res://scripts/range_rack_plate.gd")
const BUTTON := preload("res://scripts/range_button.gd")
const GAP := 0.78
const BEAM_TOP := 0.86
const STEEL := Color("37536B")
const STAND := Color("F0A93A")
const REST_TIME := 1.8

var count := 6
var ping: AudioStreamWAV
var plates: Array[PLATE] = []
var button: BUTTON
## Runs only while practice does, so an open menu never costs time.
var _clock := 0.0
var _started := 0.0
var _last := 0.0
var _down := 0
var _rest := -1.0


func _ready() -> void:
	var half := (count - 1) * GAP * 0.5
	var kit := Kit.new()
	kit.box(Vector3(0.35, BEAM_TOP - 0.09, 0), Vector3(half * 2.0 + 1.7, 0.18, 0.16), STEEL, Basis.IDENTITY, 0.02)
	for x: float in [-half - 0.25, half + 0.45]:
		for s: float in [-1.0, 1.0]:
			kit.tube(Vector3(x, BEAM_TOP - 0.12, 0), Vector3(x, 0, s * 0.48), 0.045, STAND, 6)
		kit.box(Vector3(x, 0.03, 0), Vector3(0.18, 0.06, 1.16), STEEL, Basis.IDENTITY, 0.0)
	for i in count:
		var x := i * GAP - half
		kit.box(Vector3(x, BEAM_TOP + 0.03, -0.01), Vector3(0.24, 0.07, 0.10), STAND, Basis.IDENTITY, 0.0)
	kit.box(Vector3(half + 0.86, BEAM_TOP + 0.05, 0), Vector3(0.07, 0.14, 0.07), STAND, Basis.IDENTITY, 0.0)
	kit.commit(self, Kit.painted())
	_solid_beam(half)

	for i in count:
		var plate := PLATE.new()
		plate.ping = ping
		plate.position = Vector3(i * GAP - half, BEAM_TOP + 0.05 + PLATE.SIZE + 0.10, 0)
		plate.struck.connect(_on_plate_down)
		add_child(plate)
		plate._voice.pitch_scale = 1.12 + 0.035 * i
		plates.append(plate)
	button = BUTTON.new()
	button.ping = ping
	button.position = Vector3(half + 0.86, BEAM_TOP + 0.12 + BUTTON.SIZE, 0)
	button.struck.connect(stand_up)
	add_child(button)
	button._voice.pitch_scale = 0.72


func _solid_beam(half: float) -> void:
	var body := StaticBody3D.new()
	body.name = "RangeSteel"
	body.collision_layer = 3
	body.collision_mask = 0
	body.position = Vector3(0.35, BEAM_TOP * 0.5, 0)
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(half * 2.0 + 1.7, BEAM_TOP, 0.16)
	collision.shape = box
	body.add_child(collision)
	add_child(body)


func advance(delta: float) -> void:
	_clock += delta
	if _rest >= 0.0:
		_rest -= delta
		if _rest < 0.0:
			stand_up()


func _on_plate_down() -> void:
	if _down == 0:
		_started = _clock
		_last = _clock
	_down += 1
	progressed.emit(_down, count, _clock - _started, _clock - _last)
	_last = _clock
	if _down == count:
		_rest = REST_TIME


func stand_up() -> void:
	_rest = -1.0
	_down = 0
	for i in plates.size():
		plates[i].stand_up(0.045 * i)
	reset.emit()
