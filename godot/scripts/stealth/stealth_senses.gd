extends Node
## How much of the player the dark, the stance and nearby cover give away. Zombies already
## read `exposure` on the body; this writes that share after the clan bases have had their say.

const Stance := preload("res://scripts/stealth/stealth_stance.gd")

const STAND_SEE := 1.0
const CROUCH_SEE := 0.72
const PRONE_SEE := 0.46
const NIGHT_SEE := 0.62
const COVER_SEE := 0.7
const LIGHT_GIVE := 1.15
const COVER_REACH := 2.4

var _cover := false
var _cover_until := 0
var _cover_low := false
var _cover_at := Vector3.INF
var player: CharacterBody3D
var stance: Stance
var last := 1.0
var hidden := 1.0


func setup(body: CharacterBody3D, pose: Stance) -> void:
	player = body
	stance = pose
	name = "StealthSenses"


func tick() -> void:
	if player == null or not is_instance_valid(player):
		return
	last = factor()
	player.set_meta(&"exposure", last)


func factor() -> float:
	if player == null:
		return 1.0
	var see := STAND_SEE
	if stance:
		if stance.is_prone():
			see = PRONE_SEE
		elif stance.is_low() or player.get("net_crouching") == true:
			see = CROUCH_SEE
	var night := WorldStimuli.darkness
	var lit := _lit()
	if night > 0.05 and not lit:
		see *= lerpf(1.0, NIGHT_SEE, night)
	elif lit:
		see *= LIGHT_GIVE
	if _in_cover():
		see *= COVER_SEE
	return clampf(see, 0.28, 1.2) * unseen(lit)


## What the Stealth skills take off it. Other games hear of it with the pose.
func unseen(lit: bool) -> float:
	var share := SkillTrees.modifier("seen_mult")
	if not lit:
		share *= lerpf(1.0, SkillTrees.modifier("seen_dark_mult"), WorldStimuli.darkness)
	if player.get("net_crouching") == true or player.get("net_prone") == true:
		if player.velocity.length_squared() < 0.04:
			share *= SkillTrees.modifier("seen_still_mult")
	hidden = share
	return share


func noise_share() -> float:
	if player == null:
		return 0.0
	var given := WorldStimuli.signature(player.global_position, 18.0)
	return clampf(float(given.get("noise", 0.0)) / 18.0, 0.0, 1.0)


func _lit() -> bool:
	var spot := player.global_position + player.up_direction * 0.9
	if WorldStimuli.beam_on(spot) != null:
		return true
	var given := WorldStimuli.signature(player.global_position, 10.0)
	return float(given.get("light", 0.0)) > 0.4


## The same place still has the same cover a moment later.
func _in_cover() -> bool:
	var now := Time.get_ticks_msec()
	var low: bool = stance != null and stance.is_prone()
	if now >= _cover_until or low != _cover_low or player.global_position.distance_squared_to(_cover_at) > 0.04:
		_cover = _covered()
		_cover_until = now + 100
		_cover_low = low
		_cover_at = player.global_position
	return _cover


func _covered() -> bool:
	if player == null or not player.is_inside_tree():
		return false
	var space := player.get_world_3d().direct_space_state
	var up: Vector3 = player.up_direction
	var from := player.global_position + up * (0.35 if stance and stance.is_prone() else 0.9)
	var hits := 0
	for way: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		var query := PhysicsRayQueryParameters3D.create(from, from + way * COVER_REACH, 1)
		query.exclude = [player.get_rid()]
		if not space.intersect_ray(query).is_empty():
			hits += 1
	if hits >= 2:
		return true
	for node in player.get_tree().get_nodes_in_group("foliage"):
		if node is Node3D and (node as Node3D).global_position.distance_to(player.global_position) <= COVER_REACH:
			return true
	return false
