extends StaticBody3D
## A camera dome on a wall or a ceiling. The CCTV pad looks through it and turns it. Its red lamp
## is lit for as long as somebody is watching. One good shot ends it.
##
## Its own -z is the way it was put up to look.

signal destroyed(camera: StaticBody3D)

enum State { LIVE, DESTROYED, OUTAGE }

const Parts := preload("res://scripts/siege_tactics/siege_parts.gd")

const RED := Color("FF2418")
const PAN_MOST := deg_to_rad(80.0)
const TILT_LEAST := deg_to_rad(-65.0)
const TILT_MOST := deg_to_rad(20.0)
const TURN := deg_to_rad(48.0)
const HEALTH := 0.6
const SIZZLE := 2.4

## The rams in no_fake_props.gd ask every breakable thing how wide it is.
var size := Vector2(0.3, 0.3)
var label := "CAM 01"
var pan := 0.0
var tilt := deg_to_rad(-22.0)
var dead := false
var broken := false
var viewed := false
## The whole grid, and the breaker of the clan base it stands in.
var grid_powered := true
var base_powered := true
var on_ceiling := false
var led: MeshInstance3D

var _health := HEALTH
var _turret: Node3D
var _head: Node3D
var _lit: StandardMaterial3D
var _unlit: StandardMaterial3D
var _sizzle := 0.0


func setup(title: String, ceiling: bool) -> void:
	name = "SecurityCamera"
	label = title
	on_ceiling = ceiling
	collision_layer = 1
	collision_mask = 0
	set_meta(&"surface", "metal")
	add_to_group(&"breakable")
	add_to_group(&"security_cameras")
	Parts.solid(self, Vector3.ZERO, Vector3(0.28, 0.28, 0.28))
	var white := Boot.matte(Color("F2EFE6"))
	var dark := Boot.matte(Parts.INK)
	if ceiling:
		Parts.box(self, Vector3(0, 0.15, 0), Vector3(0.3, 0.05, 0.3), white)
	else:
		Parts.box(self, Vector3(0, 0.05, 0.17), Vector3(0.24, 0.3, 0.05), white)
		Parts.box(self, Vector3(0, 0.12, 0.08), Vector3(0.08, 0.06, 0.2), white)
	Parts.box(self, Vector3(0, 0.1, 0), Vector3(0.22, 0.06, 0.22), white)
	_turret = Node3D.new()
	add_child(_turret)
	_head = Node3D.new()
	_turret.add_child(_head)
	Parts.bead(_head, Vector3.ZERO, 0.12, dark)
	Parts.box(_head, Vector3(0, 0, -0.1), Vector3(0.11, 0.09, 0.1), white)
	Parts.bead(_head, Vector3(0, 0, -0.145), 0.035, Boot.matte(Color("2C5FA8")))
	_lit = Parts.glow(RED)
	_unlit = Boot.matte(Color("4A1210"))
	led = Parts.bead(_head, Vector3(0.04, 0.03, -0.152), 0.013, _unlit)
	led.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	set_process(false)
	_pose()


func state() -> State:
	if dead:
		return State.DESTROYED
	return State.LIVE if grid_powered and base_powered else State.OUTAGE


func set_grid_powered(powered: bool) -> void:
	grid_powered = powered
	_show_led()


func set_base_powered(powered: bool) -> void:
	if base_powered != powered:
		base_powered = powered
		_show_led()


func set_viewed(on: bool) -> void:
	viewed = on
	_show_led()


func led_glow() -> float:
	return _lit.emission_energy_multiplier if led.material_override == _lit else 0.0


## Turn it: x to the right and y up, each from -1 to 1. Without power it stays put.
func look(way: Vector2, delta: float) -> void:
	if state() != State.LIVE:
		return
	pan = clampf(pan - way.x * TURN * delta, -PAN_MOST, PAN_MOST)
	tilt = clampf(tilt + way.y * TURN * delta, TILT_LEAST, TILT_MOST)
	_pose()


## Where the picture is taken from.
func lens() -> Transform3D:
	return (_head.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.2))).orthonormalized()


func aim_center() -> Vector3:
	return global_position


func strike(_at: Vector3, way: Vector3, amount: float, blow: StringName) -> void:
	if dead or not is_finite(amount) or amount <= 0.0:
		return
	_health -= amount * (3.0 if blow == &"melee" else 1.0)
	if _health <= 0.0:
		_die(way)


func hurt(amount: float, way := Vector3.ZERO, at := Vector3.INF) -> void:
	strike(at, way, amount * 0.05, &"bite")


func _die(way: Vector3) -> void:
	dead = true
	broken = true
	remove_from_group(&"breakable")
	_show_led()
	# It hangs off its mount by the wires.
	_head.rotation = Vector3(deg_to_rad(-72.0), 0.0, 0.5)
	_head.position = Vector3(0.02, -0.07, 0.0)
	Parts.play("zap", global_position)
	Parts.sparks(get_parent(), global_position, -way.normalized(), 26)
	WorldStimuli.crash(global_position, 14.0, self)
	_sizzle = SIZZLE
	set_process(true)
	destroyed.emit(self)


func _process(delta: float) -> void:
	var before := int(_sizzle / 0.3)
	_sizzle -= delta
	if int(_sizzle / 0.3) != before:
		Parts.sparks(get_parent(), _head.global_position, Vector3.DOWN, 5)
	if _sizzle <= 0.0:
		set_process(false)


func _pose() -> void:
	_turret.rotation.y = pan
	_head.rotation.x = tilt


func _show_led() -> void:
	led.material_override = _lit if viewed and state() == State.LIVE else _unlit


func take_down() -> void:
	collision_layer = 0
	queue_free()
