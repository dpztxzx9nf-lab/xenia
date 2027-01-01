extends Node3D

## One crossbow bolt in flight. It leaves along the player's aim and drops as it goes, so a
## long shot has to be held high. The hit is worked out along the real path; the bolt itself
## starts at the weapon and eases onto that path.

const Forge := preload("res://scripts/weapon_forge.gd")
const Attachments := preload("res://scripts/weapon_attachments.gd")
const Guns := preload("res://scripts/forge_guns.gd")
const DROP := 9.8
# The sights are set for this distance.
const ZERO := 15.0
const EASE_OVER := 14.0
const SINK := 0.11
const STUCK_FOR := 9.0
const MAX_STUCK := 12
# Middle of the bolt in the crossbow's own space, and half its length.
const MIDDLE := Vector3(0.271, Guns.GROOVE, 0.0)
const HALF := 0.209

# An arrow (arrow.gd) has others.
var kind := "crossbow"
var speed := 68.0
var power := 1.0  # Of its damage.
var middle := MIDDLE
var half := HALF
var breath := false  # Loosed in one breath, see the skill tree.
var _shooter: CharacterBody3D
var _from: Vector3
var _velocity: Vector3
var _up: Vector3
var _reach := 90.0
var _gone := 0.0
var _aside := Vector3.ZERO
var _bolt := MeshInstance3D.new()
var _streak := MeshInstance3D.new()

static var _stuck: Array[Node3D] = []


## `from` and `dir` are the player's aim, and `tip` is the end of the crossbow.
func launch(shooter: CharacterBody3D, from: Vector3, dir: Vector3, tip: Vector3, reach: float) -> void:
	_shooter = shooter
	_reach = reach
	_set_off(from, dir, tip)
	_advance(1.0 / Engine.physics_ticks_per_second)


## Another player's bolt. It only has to be seen; their game settles what it hit.
func launch_remote(tip: Vector3, end: Vector3) -> void:
	_reach = tip.distance_to(end)
	_set_off(tip, (end - tip).normalized(), tip)


func _set_off(from: Vector3, dir: Vector3, tip: Vector3) -> void:
	_from = from
	_up = Boot.surface_up(from) if _shooter == null else _shooter.up_direction
	_velocity = dir * speed
	if _shooter:
		_velocity += _up * (DROP * ZERO / (2.0 * speed))
	_aside = tip - from
	_aside -= dir * _aside.dot(dir)
	_bolt.mesh = _shape()
	_bolt.material_override = _paint()
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolt.position = -middle
	add_child(_bolt)
	var line := BoxMesh.new()
	line.size = Vector3(1.5, 0.010, 0.010)
	_streak.mesh = line
	var pale := Boot.unshaded(Color(0.96, 0.95, 0.88, 0.26))
	pale.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_streak.material_override = pale
	_streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_streak.position = Vector3(-half - 0.75, 0.0, 0.0)
	add_child(_streak)
	_draw_at(from, dir)


func _paint() -> Material:
	return Attachments.material()


func _shape() -> Mesh:
	return Forge.mesh("crossbow_round")


func _physics_process(delta: float) -> void:
	_advance(delta)


func _advance(delta: float) -> void:
	if _shooter:
		_velocity -= _up * DROP * delta
	var step := _velocity * delta
	var along := step.length()
	var dir := step / along
	along = minf(along, _reach - _gone)
	if is_instance_valid(_shooter):
		var hit: Dictionary = _shooter.bolt_path(_from, dir, along, kind, power, breath)
		if not hit.is_empty():
			_land(hit, dir)
			return
	elif _shooter:
		queue_free()
		return
	_gone += along
	_from += dir * along
	if _gone >= _reach - 0.01:
		queue_free()
		return
	_draw_at(_from, dir)


func _draw_at(at: Vector3, dir: Vector3) -> void:
	var side := dir.cross(_up)
	side = side.normalized() if side.length() > 0.001 else dir.cross(Vector3.RIGHT).normalized()
	global_transform = Transform3D(Basis(dir, side.cross(dir), side), at + _aside * (1.0 - smoothstep(0.0, EASE_OVER, _gone)))
	_streak.visible = _gone > 2.0


func _land(hit: Dictionary, dir: Vector3) -> void:
	set_physics_process(false)
	var holder := hit.get("holder") as Node3D
	if not hit.get("sticks", false):
		queue_free()
		return
	_aside = Vector3.ZERO
	_draw_at(hit["position"] - dir * (half - SINK), dir)
	_streak.hide()
	if holder:
		reparent(holder)
	_stuck = _stuck.filter(is_instance_valid)
	_stuck.append(self)
	if _stuck.size() > MAX_STUCK:
		(_stuck.pop_front() as Node3D).queue_free()
	var fade := create_tween()
	fade.tween_interval(STUCK_FOR if holder == null else 1.6)
	fade.tween_property(_bolt, "scale", Vector3.ONE * 0.02, 0.25)
	fade.tween_callback(queue_free)
