extends "res://scripts/throwables/thrown_body.gd"
## A brick of plastic explosive that sticks to the first thing it meets and stays with it: a wall,
## a door as it swings, a fuel barrel, a car as it drives. It waits for the remote. If what it
## is on breaks or goes away, it drops and sticks again; on a drum that blows up, it blows up too.

signal stuck(charge: Node3D)
signal beeped(at: Vector3)
## It goes off now.
signal went_off(charge: Node3D)

const Meshes := preload("res://scripts/throwables/throwables_meshes.gd")
const Door := preload("res://scripts/world_gen/no_fake_props/hinged_door.gd")

const SPEED := 8.0
const LIFT := 1.6
const BLINK := 0.9
const LIT := 0.16
const BEEP := 2.7  # Every third blink.

var planted := false
## Which way the surface it is on faces.
var normal := Vector3.UP
## What it is on, or null for the ground.
var target: Node3D
## Seconds until it goes off, once the remote was pressed. Below zero before that.
var countdown := -1.0
var led: MeshInstance3D
var gone := false

var _hold: Node3D  # The part of the target that it moves with.
var _seat := Transform3D.IDENTITY  # Its own place on that.
var _held := false
var _clock := 0.0
var _beep_wait := 0.4


func _init() -> void:
	super._init()
	name = "C4Charge"
	thick = 0.012


func _ready() -> void:
	add_child(Meshes.shown("c4"))
	led = MeshInstance3D.new()
	var bead := SphereMesh.new()
	bead.radius = 0.011
	bead.height = 0.022
	bead.radial_segments = 8
	bead.rings = 4
	led.mesh = bead
	led.material_override = Meshes.hot(Color("FF2418"), Meshes.LED_GLOW)
	led.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	led.position = Vector3(0.0, 0.086, 0.0)
	var shine := MeshInstance3D.new()
	var dot := QuadMesh.new()
	dot.size = Vector2.ONE * 0.2
	shine.mesh = dot
	shine.material_override = Meshes.halo(Color("FF2418"), Meshes.LED_GLOW)
	shine.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shine.position.y = 0.02
	led.add_child(shine)
	led.visible = false
	add_child(led)


func met(hit: Dictionary) -> void:
	flying = false
	planted = true
	normal = (hit["normal"] as Vector3).normalized()
	var along := velocity.slide(normal)
	if along.length() < 0.05:
		along = normal.cross(Vector3.RIGHT if absf(normal.x) < 0.9 else Vector3.BACK)
	var side := along.normalized().cross(normal).normalized()
	global_transform = Transform3D(Basis(side, normal, side.cross(normal)), hit["position"] + normal * 0.004)
	target = hit.get("collider") as Node3D
	_hold = _part_of(target)
	_held = _hold != null
	if _held:
		_seat = _hold.global_transform.affine_inverse() * global_transform
	velocity = Vector3.ZERO
	stuck.emit(self)


## A door's leaf turns while its frame stays. Anything else moves as one.
func _part_of(what: Node3D) -> Node3D:
	if what is not Door:
		return what
	var best: Node3D = null
	for leaf: Node3D in (what as Door)._leaves:
		var middle: Vector3 = leaf.global_transform * leaf.get_aabb().get_center()
		if best == null or middle.distance_to(global_position) < (best.global_transform * (best as MeshInstance3D).get_aabb().get_center()).distance_to(global_position):
			best = leaf
	return best


## Set it off after this many seconds.
func detonate(after := 0.0) -> void:
	if not gone and countdown < 0.0:
		countdown = maxf(after, 0.0)


func _physics_process(delta: float) -> void:
	if countdown >= 0.0:
		countdown -= delta
		if countdown <= 0.0:
			go_off()
			return
	if flying:
		fly(delta)
		return
	if not _held:
		return
	if not is_instance_valid(_hold) or not is_instance_valid(target) or not _hold.is_inside_tree() or _let_go():
		_drop()
	elif target.is_in_group("barrels") or target.get("dead") != true:
		global_transform = (_hold.global_transform * _seat).orthonormalized()
		normal = global_basis.y
	else:
		# The drum it was on has just burst under it, or the body it was on has fallen.
		if target is StaticBody3D:
			go_off()
		else:
			_drop()


func _let_go() -> bool:
	return target.get("broken") == true or target is Door and (target as Door).state == Door.State.BROKEN


func _drop() -> void:
	planted = false
	target = null
	_hold = null
	_held = false
	aloft = 0.0
	velocity = normal * 0.6 if normal.is_finite() else Vector3.ZERO
	flying = true


func go_off() -> void:
	if gone:
		return
	gone = true
	set_physics_process(false)
	went_off.emit(self)
	queue_free()


func lost() -> void:
	gone = true
	queue_free()


func _process(delta: float) -> void:
	_clock += delta
	led.visible = planted and (fmod(_clock, BLINK) < LIT or countdown >= 0.0)
	if not planted:
		return
	_beep_wait -= delta
	if _beep_wait <= 0.0:
		_beep_wait = BEEP
		beeped.emit(global_position)
