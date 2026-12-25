extends StaticBody3D
## The diesel set in the yard of a clan base. While it runs it hums, shakes and smokes, and every
## zombie in earshot can walk up and beat on it: it is in the group "breakable" for as long as it
## runs. Enough of that trips the breaker, and throwing the breaker again puts it right.
##
## The clan's own shots and swings do it no harm.

signal tripped

const Kit := preload("res://scripts/world_gen/poi_generator_mesh.gd")

const HEALTH := 260.0
const PER_RAM := 9.0
const HEARD_FROM := 60.0

static var _drone: AudioStreamWAV

## Its width, for whoever asks how broad a breakable thing is.
var size := Vector2(1.72, 1.24)
var running := false
var health := HEALTH

var _set: Node3D
var _hum: AudioStreamPlayer3D
var _seconds := 0.0


func _init() -> void:
	name = "Generator"
	set_meta(&"surface", "metal")
	_set = Kit.generator()
	add_child(_set)
	for body in _set.get_children():
		if body is StaticBody3D:
			body.free()  # This is the body.
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(1.7, 1.24, 1.08)
	shape.shape = block
	shape.position.y = 0.62
	add_child(shape)


func _ready() -> void:
	Kit.set_beacon(_set, false)
	if _drone == null:
		_drone = _make_drone()
	_hum = AudioStreamPlayer3D.new()
	_hum.stream = _drone
	_hum.bus = WorldSfx.effects_bus()
	_hum.max_distance = HEARD_FROM
	_hum.unit_size = 8.0
	_hum.volume_db = -12.0
	_hum.position.y = 0.8
	add_child(_hum)


## At once, both ways: nothing runs down.
func run(on: bool) -> void:
	if on:
		health = HEALTH * SkillTrees.modifier("fort_hp_mult")
	if on == running:
		return
	running = on
	Kit.set_beacon(_set, on)
	Kit.set_fuel(_set, 1.0 if on else 0.0)
	Kit.set_exhaust(_set, on, _seconds)
	_set.position = Vector3.ZERO
	if on:
		add_to_group(&"breakable")
	else:
		remove_from_group(&"breakable")
	if _hum:
		if on:
			_hum.play()
		else:
			_hum.stop()


func humming() -> bool:
	return _hum != null and _hum.playing


func smoking() -> bool:
	return (_set.get_node(^"Exhaust/Puff0") as Node3D).visible


func shaken() -> float:
	return _set.position.length()


## Every frame while someone is near enough to see it.
func animate(delta: float) -> void:
	if not running:
		return
	_seconds += delta
	Kit.set_exhaust(_set, true, _seconds)
	_set.position = Vector3(sin(_seconds * 71.0) * 0.007, absf(sin(_seconds * 53.0)) * 0.006, cos(_seconds * 63.0) * 0.005)


func aim_center() -> Vector3:
	return global_transform * Vector3(0, 0.7, 0)


## Shots and swings glance off. A vehicle or an explosion does not.
func strike(_at: Vector3, _way: Vector3, amount: float, blow: StringName) -> void:
	if blow == &"ram" or blow == &"blast":
		hurt(amount * PER_RAM)


## What a zombie calls, as it does for a barricade.
func hurt(amount: float, _way := Vector3.ZERO, at := Vector3.INF) -> void:
	if not running or not is_finite(amount) or amount <= 0.0:
		return
	health -= amount
	WorldSfx.play_3d("gunsmith_snap", at if at.is_finite() else aim_center(), -4.0, 40.0, 8.0)
	if health <= 0.0:
		health = 0.0
		tripped.emit()


## Two seconds of a slow diesel that joins up with itself: every tone fits whole turns into it.
static func _make_drone() -> AudioStreamWAV:
	var rate := 22050
	var samples := rate * 2
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in samples:
		var t := float(i) / rate
		var beat := 0.72 + 0.28 * sin(TAU * 12.0 * t)
		var wave := (sin(TAU * 48.0 * t) * 0.5 + sin(TAU * 96.5 * t) * 0.22 + sin(TAU * 145.0 * t) * 0.12 + sin(TAU * 381.0 * t) * 0.04) * beat
		data.encode_s16(i * 2, int(clampf(wave, -1.0, 1.0) * 22000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = samples
	return wav
