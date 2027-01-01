extends Node3D
## Every bullet of this player that is still in the air. A shot covers its first sixtieth of a
## second at once, which settles most close fights on the spot, and the rest tick by tick: slower,
## lower and weaker as it goes. What it meets on each stretch is asked of player.gd.

const FX := preload("res://scripts/combat_fx.gd")
const STREAK := preload("res://shaders/fx_tracer.gdshader")
const ROOM := 64  # Streaks drawn at once.
const EASE_OVER := 14.0  # Metres in which a streak comes from the muzzle onto the real path.
const WIDE := 4.0  # A body farther than this from the path is not asked.
const AFTER_A_BODY := 0.6  # What is left of a round that goes on through somebody.
const FORESEE := 0.05  # Seconds to a step when looking where a shot will end.

class Round:
	var at: Vector3
	var was: Vector3
	var speed: Vector3
	var gone := 0.0
	var aside: Vector3  # From its path to the muzzle, where it is drawn to start.
	var left := 1.0  # Of its punch, after what it went through,
	var spent := 0.0  # and how much cover that was.
	var passed: Array[Node] = []  # The bodies it went through.

## What one pull of the trigger sent off.
class Shell:
	var weapon := ""
	var load: Array
	var gun: Dictionary
	var breath := false
	var up: Vector3
	var muzzle: Vector3
	var age := 0.0
	var born := 0  # The physics tick it left in, and has flown already.
	var impacts := 0
	var flying: Array[Round] = []
	var ends: Array[Vector3] = []

var _player: CharacterBody3D
var _shells: Array[Shell] = []
var _bodies: Array[Node3D] = []
var _places := PackedVector3Array()
var _bodies_at := -1
var sent_late := 0  # Of the last shot, how many were still flying after the first tick. Tests read it.
var _streaks := MultiMeshInstance3D.new()


func setup(player: CharacterBody3D) -> void:
	_player = player
	name = "FlyingRounds"
	top_level = true
	# After everybody has moved, so a bullet meets them where they are seen.
	process_physics_priority = 90
	process_priority = 121
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _ready() -> void:
	global_transform = Transform3D.IDENTITY
	var paint := ShaderMaterial.new()
	paint.shader = STREAK
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = FX.Pool._ribbon(4)
	many.instance_count = ROOM
	many.visible_instance_count = 0
	_streaks.multimesh = many
	_streaks.material_override = paint
	_streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_streaks.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_streaks.hide()
	add_child(_streaks)
	set_physics_process(false)
	set_process(false)


func count() -> int:
	var all := 0
	for shell in _shells:
		all += shell.flying.size()
	return all


func clear() -> void:
	_shells.clear()
	_rest()


## The world is moved back to the middle. What hangs loose gets moved with it, but streaks are drawn
## in the world's own places, so this node has to stay at its zero.
func shift(by: Vector3) -> void:
	global_transform = Transform3D.IDENTITY
	_bodies_at = -1
	for shell in _shells:
		shell.muzzle += by
		for i in shell.ends.size():
			shell.ends[i] += by
		for one in shell.flying:
			one.at += by
			one.was += by


## Sends off one shot: a bullet, or all the pellets of a shell. `behind` is how far the camera is
## behind the shooter, which costs the round no time. Says where each one is, or will be, stopped.
func send(weapon: String, gun: Dictionary, load: Array, from: Vector3, ways: Array[Vector3], behind: float, muzzle: Vector3, breath: bool) -> Dictionary:
	var shell := Shell.new()
	shell.weapon = weapon
	shell.load = load
	shell.gun = gun
	shell.breath = breath
	shell.up = _player.up_direction
	shell.born = Engine.get_physics_frames()
	shell.muzzle = muzzle
	var lift := Rounds.lift(load)
	for way in ways:
		var one := Round.new()
		one.at = from
		one.was = muzzle
		one.speed = (way + shell.up.slide(way) * lift).normalized() * Rounds.muzzle_speed(load)
		one.aside = (muzzle - from).slide(way)
		shell.flying.append(one)
	_fly(shell, 1.0 / Engine.physics_ticks_per_second, behind)
	var ends: Array[Vector3] = shell.ends.duplicate()
	var late := shell.flying.size()
	sent_late = late
	if late > 0:
		var skip: Array[RID] = _player.shot_skips()
		for one in shell.flying:
			ends.append(_foresee(shell, one, skip))
		_shells.append(shell)
		set_physics_process(true)
		set_process(true)
	return {"ends": ends, "late": late, "shell": shell}


func _physics_process(delta: float) -> void:
	for i in range(_shells.size() - 1, -1, -1):
		var shell := _shells[i]
		if shell.born == Engine.get_physics_frames():
			continue
		_fly(shell, delta, 0.0)
		if shell.flying.is_empty():
			_shells.remove_at(i)
			_player.rounds_landed.emit(shell.muzzle, shell.ends)
	if _shells.is_empty():
		_rest()


func _rest() -> void:
	set_physics_process(false)
	set_process(false)
	_streaks.multimesh.visible_instance_count = 0
	_streaks.hide()


func _fly(shell: Shell, delta: float, behind: float) -> void:
	shell.age += delta
	var met: Array[Dictionary] = []
	for i in range(shell.flying.size() - 1, -1, -1):
		var one := shell.flying[i]
		var speed := one.speed.length()
		var pull := -one.speed * (Rounds.slowing(shell.load, speed) / speed) - shell.up * (Rounds.GRAVITY * Rounds.DROP)
		var step := one.speed * delta + pull * (0.5 * delta * delta)
		var way := step.normalized()
		var along := step.length() + behind
		one.speed += pull * delta
		if behind > 0.0 or _may_meet(one.at, way, along):
			var power := Rounds.power(shell.load, speed)
			var hit: Dictionary = _player.round_path(shell, one, way, along, power)
			while hit.has("through"):
				met.append(hit)
				one.passed.append(hit["through"])
				one.left *= AFTER_A_BODY
				var on := maxf(0.0, (hit["position"] - one.at).dot(way))
				one.at += way * on
				one.gone += on
				along -= on
				behind = maxf(0.0, behind - on)
				hit = _player.round_path(shell, one, way, along, power) if along > 0.01 else {}
			if not hit.is_empty():
				shell.ends.append(hit["position"])
				shell.flying.remove_at(i)
				met.append(hit)
				continue
		one.was = one.at if one.gone > 0.0 else one.at + way * behind
		one.at += way * along
		one.gone += along - behind
		if shell.age >= Rounds.LONGEST or one.speed.length_squared() < pow(Rounds.muzzle_speed(shell.load), 2.0) * Rounds.SPENT:
			shell.ends.append(one.at)
			shell.flying.remove_at(i)
	if not met.is_empty():
		_player.rounds_met(shell, met)


## One cheap look ahead. Most of what is in the air is near nothing at all.
func _may_meet(from: Vector3, way: Vector3, along: float) -> bool:
	if not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * along, 1)).is_empty():
		return true
	if _bodies_at != Engine.get_physics_frames():
		_bodies_at = Engine.get_physics_frames()
		_places.clear()
		for node: Node3D in _player.combat_targets():
			_places.append(node.global_position)
	for place in _places:
		var gap := place - from
		var on := gap.dot(way)
		if on > -WIDE and on < along + WIDE and gap.length_squared() - on * on < WIDE * WIDE:
			return true
	return false


## Where the world will stop it, for everybody who has to be told at once.
func _foresee(shell: Shell, one: Round, skip: Array[RID]) -> Vector3:
	var space := get_world_3d().direct_space_state
	var at := one.at
	var speed := one.speed
	var age := shell.age
	while age < Rounds.LONGEST:
		var fast := speed.length()
		var pull := -speed * (Rounds.slowing(shell.load, fast) / fast) - shell.up * (Rounds.GRAVITY * Rounds.DROP)
		var to := at + speed * FORESEE + pull * (0.5 * FORESEE * FORESEE)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, to, 1, skip))
		if not hit.is_empty():
			return hit["position"]
		at = to
		speed += pull * FORESEE
		age += FORESEE
		if speed.length_squared() < pow(Rounds.muzzle_speed(shell.load), 2.0) * Rounds.SPENT:
			break
	return at


## The streaks, between the last tick and this one like everybody else.
func _process(_delta: float) -> void:
	var many := _streaks.multimesh
	var part := Engine.get_physics_interpolation_fraction()
	var shown := 0
	for shell in _shells:
		var look: Dictionary = FX.TRACERS[FX.tracer_class(shell.weapon)]
		for one in shell.flying:
			if shown >= ROOM:
				break
			var step := one.at - one.was
			var head := one.was + step * part
			var gone := one.gone - step.length() * (1.0 - part)
			var long := minf(look["length"], gone * 0.7)
			if long < 0.2:
				continue
			var way := step.normalized()
			var tip := head + one.aside * (1.0 - smoothstep(0.0, EASE_OVER, gone))
			var tail := head - way * long + one.aside * (1.0 - smoothstep(0.0, EASE_OVER, gone - long))
			many.set_instance_transform(shown, Transform3D(Basis(tip - tail, Vector3(0.0, 1000.0, tip.distance_to(tail)), Vector3(look["width"], 0.0, 1000.0)), tail))
			many.set_instance_color(shown, look["color"])
			shown += 1
	many.visible_instance_count = shown
	_streaks.visible = shown > 0
	var camera := get_viewport().get_camera_3d()
	if camera and shown > 0:
		_streaks.custom_aabb = AABB(camera.global_position - Vector3.ONE * 1500.0, Vector3.ONE * 3000.0)
