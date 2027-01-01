extends Node3D
## A taut steel cable between a vehicle bumper and a hookable body.
## Spring-damper pull, visible cable mesh, reel-in, and a clean snap when over-tensioned.

const MeshKit := preload("res://scripts/vehicle_gear/vehicle_gear_mesh.gd")
const Sounds := preload("res://scripts/vehicle_gear/vehicle_gear_sounds.gd")

const MAX_REACH := 22.0
const MIN_REST := 1.6
const SPRING := 4200.0
const DAMPER := 980.0
const MAX_FORCE := 64000.0
const SNAP_STRETCH := 8.5
const SNAP_FORCE := 78000.0
const REEL_SPEED := 2.4
const SLACK := 0.12

var tug: Node3D
var target: Node3D
var tug_local := Vector3.ZERO
var target_local := Vector3.ZERO
var rest_length := 8.0
var tension := 0.0
var attached := false
var snapped := false
var reeling := false

var _mesh: MeshInstance3D
var _hook: Node3D
var _reel_voice := 0.0


func attach(from_craft: Node3D, from_local: Vector3, to_body: Node3D, to_local: Vector3) -> bool:
	if from_craft == null or to_body == null or from_craft == to_body:
		return false
	tug = from_craft
	target = to_body
	tug_local = from_local
	target_local = to_local
	var gap := point_b().distance_to(point_a())
	if gap < 0.4 or gap > MAX_REACH + 0.4:
		return false
	rest_length = gap
	attached = true
	snapped = false
	tension = 0.0
	name = "WinchCable"
	_ensure_look()
	Sounds.play(self, "hook", point_a(), -5.0)
	_draw()
	return true


func detach(play_sound := true) -> void:
	if play_sound and attached:
		Sounds.play(self, "snap" if snapped else "hook", point_a() if tug else global_position, -7.0)
	attached = false
	reeling = false
	tension = 0.0
	if _mesh:
		_mesh.visible = false
	if _hook:
		_hook.visible = false


func point_a() -> Vector3:
	if tug == null or not is_instance_valid(tug):
		return global_position
	return tug.global_transform * tug_local


func point_b() -> Vector3:
	if target == null or not is_instance_valid(target):
		return global_position
	return target.global_transform * target_local


func length() -> float:
	return point_a().distance_to(point_b())


func reel(delta: float) -> void:
	if not attached:
		return
	reeling = true
	rest_length = maxf(MIN_REST, rest_length - REEL_SPEED * delta)
	_reel_voice -= delta
	if _reel_voice <= 0.0:
		_reel_voice = 0.45
		Sounds.play(self, "reel", point_a(), -10.0)


func tick(delta: float) -> void:
	if not attached:
		return
	if tug == null or target == null or not is_instance_valid(tug) or not is_instance_valid(target):
		detach(false)
		return
	var a := point_a()
	var b := point_b()
	var delta_pos := b - a
	var dist := delta_pos.length()
	if dist > MAX_REACH + 4.0:
		snapped = true
		detach()
		return
	if dist < 0.001:
		_draw()
		return
	var dir := delta_pos / dist
	var stretch := dist - rest_length
	var rel := _velocity_of(target) - _velocity_of(tug)
	var closing := rel.dot(dir)
	tension = 0.0
	if stretch > SLACK:
		tension = SPRING * stretch + DAMPER * maxf(closing, 0.0)
		tension = clampf(tension, 0.0, MAX_FORCE)
		if stretch > SNAP_STRETCH or tension >= SNAP_FORCE:
			snapped = true
			detach()
			return
		var pull := dir * tension
		if _ours(tug):
			_apply(tug, pull, delta)
		if _ours(target):
			_apply(target, -pull, delta)
	_draw()
	reeling = false


## Online, an empty vehicle can be pulled. One that somebody drives is pulled in their own game,
## see pull_from(), and here it holds like a post.
func _ours(body: Node3D) -> bool:
	var sync: Variant = body.get("sync")
	return sync == null or not sync.has_method("haul") or sync.haul()


## Somebody else has hooked `craft`, which is driven here. `from` is their end of the cable.
func pull_from(craft: Node3D, hook: Vector3, from: Vector3, rest: float, delta: float) -> void:
	var gap := hook.distance_to(from)
	var stretch := gap - rest
	if gap < 0.001 or stretch <= SLACK or stretch > SNAP_STRETCH:
		return
	var dir := (from - hook) / gap
	_apply(craft, dir * clampf(SPRING * stretch + DAMPER * maxf(-_velocity_of(craft).dot(dir), 0.0), 0.0, MAX_FORCE), delta)


func _apply(body: Node3D, force: Vector3, delta: float) -> void:
	if body is RigidBody3D:
		var rigid := body as RigidBody3D
		rigid.sleeping = false
		rigid.apply_central_force(force)
		return
	if body is CharacterBody3D:
		var craft := body as CharacterBody3D
		var mass := _mass_of(body)
		var shove := force / mass * delta
		craft.velocity += shove
		# Vehicle drive overwrites velocity each step, so the cable also slides a parked hull.
		craft.global_position += shove * delta
		return
	if body.has_method("apply_central_force"):
		body.apply_central_force(force)


func _velocity_of(body: Node3D) -> Vector3:
	if body is RigidBody3D:
		return (body as RigidBody3D).linear_velocity
	if body is CharacterBody3D:
		return (body as CharacterBody3D).velocity
	var held: Variant = body.get("velocity")
	return held if held is Vector3 else Vector3.ZERO


func _mass_of(body: Node3D) -> float:
	if body is RigidBody3D:
		return maxf((body as RigidBody3D).mass, 1.0)
	var profile: Variant = body.get("profile")
	if profile is Dictionary and (profile as Dictionary).has("mass"):
		return maxf(float(profile["mass"]), 80.0)
	return 400.0


func _ensure_look() -> void:
	if _mesh == null:
		_mesh = MeshKit.cable_mesh()
		_mesh.top_level = true
		add_child(_mesh)
	if _hook == null:
		_hook = MeshKit.hook()
		_hook.top_level = true
		add_child(_hook)
	_mesh.visible = true
	_hook.visible = true


func _draw() -> void:
	if _mesh:
		_lay(point_a(), point_b(), attached)


## The cable of somebody who plays elsewhere. Only seen here: their own game does the pulling.
func show_between(a: Vector3, b: Vector3) -> void:
	_ensure_look()
	_lay(a, b, true)


func _lay(a: Vector3, b: Vector3, hooked: bool) -> void:
	var gap := a.distance_to(b)
	_mesh.visible = hooked and gap > 0.05
	_hook.visible = hooked
	if not _mesh.visible:
		return
	var mid := (a + b) * 0.5
	var up := Vector3.UP
	if absf((b - a).normalized().dot(up)) > 0.96:
		up = Vector3.RIGHT
	_mesh.global_transform = Transform3D(Basis.looking_at(b - a, up), mid)
	_mesh.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	_mesh.scale = Vector3(1.0, gap, 1.0)
	_hook.global_position = b
