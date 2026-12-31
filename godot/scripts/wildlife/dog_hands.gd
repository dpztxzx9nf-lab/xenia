extends RefCounted
## A hand on a dog. The player goes down on one knee and strokes it for as long as the key is held,
## and the dog comes in under the hand, leans on it, and rolls over when it trusts them.
## Works for a dog of theirs, for a stray and for the dog of a friend, whose own game is told.

const DogNet := preload("res://scripts/wildlife/dog_net.gd")
const NEAR := 1.35  # From here on the hand is on it.
const FAR := 3.2
const STROKE := 1.5  # Seconds from its crown to its back and round again.

var life: Node3D
## The one under the hand: a companion_dog.gd, or a guest of dog_guests.gd.
var dog: Node3D
var strokes := 0.0  # Seconds that the hand has been on it.

var _clock := 0.0
var _down := false  # On one knee, also when the dog is gone all at once, with a friend who has left.


func _init(manager: Node3D) -> void:
	life = manager


func busy() -> bool:
	return _down


func begin(one: Node3D) -> void:
	dog = one
	_down = true
	strokes = 0.0
	_clock = 0.0
	life.player.kneeling = true
	life.player.act("pet")
	if not is_guest():
		one.pet()


func is_guest() -> bool:
	return is_instance_valid(dog) and not dog.has_method("stroked")


func end() -> void:
	if is_instance_valid(dog) and not is_guest():
		dog.let_go()
		life.save()
	dog = null
	_down = false
	var player: CharacterBody3D = life.player
	player.kneeling = false
	_reach(Vector3.INF)
	if player.humanoid and player.humanoid.actions:
		player.humanoid.actions.cancel("pet")


## Once a frame while the key is down.
func tick(delta: float) -> void:
	var player: CharacterBody3D = life.player
	var gap: float = dog.position.distance_to(life.here) if is_instance_valid(dog) else INF
	if gap > FAR or player.dying or player.is_aiming() or Input.is_action_pressed("attack") or dog.get("downed") == true or is_instance_valid(dog.get("foe")) or life.riding():
		end()
		return
	_clock += delta
	if gap > NEAR:
		_reach(Vector3.INF)
		if not is_guest():
			dog.stroked(delta, false)
		return
	strokes += delta
	if is_guest():
		life.guests.ask(DogNet.Ask.PET, dog.owner_id, dog.position)
	else:
		dog.stroked(delta, true)
	if player.humanoid and player.humanoid.actions and player.humanoid.actions.kind != "pet" and fmod(_clock, 0.5) < delta:
		player.act("pet")
	_reach(under_hand(dog, _clock))


## Where a hand that strokes it is after so many seconds, in the scene.
static func under_hand(one: Node3D, clock: float) -> Vector3:
	var part := fposmod(clock / STROKE, 1.0)
	# Down along the coat, and back a little above it.
	var along := smoothstep(0.0, 0.68, part) if part < 0.68 else 1.0 - smoothstep(0.68, 1.0, part)
	var over := sin(PI * clampf((part - 0.68) / 0.32, 0.0, 1.0)) * 0.05 if part > 0.68 else 0.0
	return one.global_transform * (one.rig.coat_at(along)) + Vector3.UP * over


func _reach(at: Vector3) -> void:
	var player: CharacterBody3D = life.player
	if player.humanoid and player.humanoid.actions:
		player.humanoid.actions.touch = at
	var view: Variant = player.camera_rig._view_preview if player.camera_rig else null
	if is_instance_valid(view):
		view.touch = at
