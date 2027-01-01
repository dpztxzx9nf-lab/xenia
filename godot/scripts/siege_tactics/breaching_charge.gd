extends Node3D
## A frame of explosive that sticks to a barricade, a soft wall or a shut door and waits for the
## remote. It blinks green and amber. All its force goes forward, through what it is on, and
## siege_tactics_manager.gd settles what that does.
##
## +z looks back at whoever planted it.

signal went_off(charge: Node3D)
## What it was on is no longer there.
signal lost(charge: Node3D)

const Parts := preload("res://scripts/siege_tactics/siege_parts.gd")

const GREEN := Color("34FF62")
const AMBER := Color("FFB020")
const BLINK := 0.45
const SIDE := 0.62

## What it is on: a plank barricade, a soft wall, a reinforcement or a door.
var target: Node3D
var countdown := -1.0
var gone := false
var only_shown := false  # A friend's. Their own game says what becomes of it.
var led: MeshInstance3D

var _coats: Array[StandardMaterial3D] = []
var _clock := 0.0


func setup(on: Node3D) -> void:
	name = "BreachingCharge"
	target = on
	add_to_group(&"breaching_charges")
	var strip := Boot.matte(Parts.INK)
	var tape := Boot.matte(Parts.ORANGE)
	for way: float in [-1.0, 1.0]:
		Parts.box(self, Vector3(way * SIDE * 0.5, 0, 0.025), Vector3(0.08, SIDE + 0.08, 0.05), strip)
		Parts.box(self, Vector3(0, way * SIDE * 0.5, 0.025), Vector3(SIDE, 0.08, 0.05), strip)
		Parts.box(self, Vector3(way * SIDE * 0.5, 0, 0.052), Vector3(0.09, 0.12, 0.012), tape)
	Parts.box(self, Vector3(0, 0, 0.02), Vector3(SIDE, 0.05, 0.03), strip, Vector3(0, 0, PI * 0.25))
	Parts.box(self, Vector3(0, 0, 0.02), Vector3(SIDE, 0.05, 0.03), strip, Vector3(0, 0, -PI * 0.25))
	Parts.box(self, Vector3(0, 0, 0.05), Vector3(0.22, 0.15, 0.08), tape)
	Parts.box(self, Vector3(0.08, 0.14, 0.05), Vector3(0.012, 0.16, 0.012), strip)
	_coats = [Parts.glow(GREEN), Parts.glow(AMBER)]
	led = Parts.bead(self, Vector3(-0.05, 0.03, 0.095), 0.022, _coats[0])
	led.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Which way it blows.
func ahead() -> Vector3:
	return -global_basis.z


func detonate(after := 0.0) -> void:
	if not gone and countdown < 0.0:
		countdown = maxf(after, 0.0)


func take_down() -> void:
	gone = true
	queue_free()


func _process(delta: float) -> void:
	_clock += delta
	var pace := BLINK if countdown < 0.0 else 0.06
	led.material_override = _coats[int(_clock / pace) % 2]


func _physics_process(delta: float) -> void:
	if gone or only_shown:
		return
	if countdown >= 0.0:
		countdown -= delta
		if countdown <= 0.0:
			gone = true
			went_off.emit(self)
			queue_free()
	elif not _held():
		gone = true
		lost.emit(self)
		queue_free()


func _held() -> bool:
	if not is_instance_valid(target) or target.is_queued_for_deletion() or target.get("gone") == true:
		return false
	return target is not CollisionObject3D or (target as CollisionObject3D).collision_layer != 0
