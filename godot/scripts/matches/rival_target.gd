extends Node3D
## What this player's shots and blades meet on somebody they are up against. It hangs from the
## other player's body, so it is wherever that is drawn.

const Zombie := preload("res://scripts/zombie.gd")
const HEAD := 0.17
const REACH := 400.0

var id := 0
var arena_id := -1  # No zombie of anybody's.
## Nobody to hit: the round is not on, or they are out of it already.
var dead := true


func _init() -> void:
	name = "RivalTarget"
	add_to_group(&"rivals")


func body() -> Node3D:
	return get_parent().get("humanoid") if get_parent() else null


## They crouch, crawl and slide, and the middle of them with it.
func aim_center() -> Vector3:
	return (global_position + _head()) * 0.5 + Vector3.UP * 0.12


func _head() -> Vector3:
	var shown := body()
	return shown.head_position() if is_instance_valid(shown) and shown.has_method("head_position") else global_position + Vector3.UP * 1.62


## Which part a shot along this line touches, or -1. Where the looks have a skin of their own to
## ask, only what can be seen counts. The plain looks go by the head and the line down from it.
func zone_on_ray(from: Vector3, dir: Vector3, radius: float) -> int:
	var head := _head()
	var to_head := head - from
	var on_head := (to_head - dir * to_head.dot(dir)).length() <= HEAD + radius * 0.06
	var shown := body()
	if is_instance_valid(shown) and shown.get("_has_skin_mesh") == true:
		var met: Dictionary = shown.intersect_skin(from, from + dir * REACH)
		if met.is_empty() and radius < 0.9:  # A blade is wider than a bullet.
			return -1
		return Zombie.Zone.HEAD if on_head else Zombie.Zone.BODY
	if on_head:
		return Zombie.Zone.HEAD
	var low := global_position + Vector3.UP * 0.12
	var span := head - low
	var gap := from - low
	var across := span.dot(dir)
	var size := span.length_squared() - across * across
	var t := 0.5 if size < 0.0001 else clampf((span.dot(gap) - across * dir.dot(gap)) / size, 0.0, 1.0)
	var to_spot := low + span * t - from
	if (to_spot - dir * to_spot.dot(dir)).length() > radius * 0.58:
		return -1
	return Zombie.Zone.LEGS if t < 0.4 else Zombie.Zone.BODY


## Their health is the referee's, see matches_manager.gd.
func take_hit(_amount: float, _zone := 0) -> bool:
	return false
