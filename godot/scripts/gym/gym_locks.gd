extends Node3D
## Three locks on a board, to get the feel of picking right on: a simple one, a good one and a safe.
## Picks never run out in here, and each lock shuts again after a moment.

const LockWork := preload("res://scripts/locks/lock_work.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Padlock := preload("res://scripts/world_gen/no_fake_props/padlock.gd")
const Safe := preload("res://scripts/world_gen/cash_register.gd")
const Breaks := preload("res://scripts/world_gen/no_fake_props/break_sounds.gd")

const REACH := 2.2
const SHUTS := 2.0  # Seconds after it was opened.
const APART := 1.3


class Hasp extends StaticBody3D:
	var lock: Padlock
	var looted := false

	func title() -> String:
		return "Padlock"

	func locked() -> bool:
		return not looted

	func open_it() -> void:
		looted = true
		lock.visible = false

	func shut() -> void:
		looted = false
		lock.visible = true


var locks: LockWork
var prompt := LootHud.new()
var boxes: Array[Node3D] = []
var _player: CharacterBody3D
var _at: Node3D
var _shut_left: Dictionary[Node3D, float] = {}


func setup(gym: Node, player: CharacterBody3D) -> void:
	name = "GymLocks"
	_player = player
	locks = LockWork.boot(gym, player)


func _ready() -> void:
	add_child(prompt)
	get_parent().add_child.call_deferred(locks)
	for i in 2:
		var hasp := Hasp.new()
		var hit := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.3, 0.3, 0.06)
		hit.shape = shape
		hasp.add_child(hit)
		hasp.position = Vector3((i - 1) * APART, 1.25, 0.03)
		hasp.lock = Padlock.new()
		hasp.lock.hard = i + 1
		hasp.lock.opens = open.bind(hasp)
		hasp.lock.position.z = 0.03
		hasp.add_child(hasp.lock)
		add_child(hasp)
		boxes.append(hasp)
	var safe := Safe.new()
	safe.setup(Safe.Kind.SAFE, &"", &"", Vector3(APART, 1.0, 0.13), 0.0, 0.0, 0)
	safe.ground(safe.position)
	add_child(safe)
	boxes.append(safe)


func open(box: Node3D) -> void:
	if box is Hasp:
		box.open_it()
	else:
		box.crack()
	_shut_left[box] = SHUTS


func _process(delta: float) -> void:
	for box: Node3D in _shut_left.keys():
		_shut_left[box] -= delta
		if _shut_left[box] <= 0.0:
			_shut_left.erase(box)
			box.shut()
	if not locks.is_inside_tree():
		return
	if not locks.busy(self):
		_at = _aimed()
	if _at == null:
		locks.rest(self)
		prompt.offer("", "")
		return
	if locks.tick(self, prompt, LockWork._name_of("interact", Controller.in_hand()), Input.is_action_just_pressed("interact"), _at, delta, _play):
		open(_at)
		prompt.offer("", "")


func _aimed() -> Node3D:
	var camera := get_viewport().get_camera_3d()
	if camera == null or _player.overlay_locked or _player.traversal:
		return null
	var best: Node3D = null
	var least := 0.9  # Metres beside the line of sight.
	for box in boxes:
		if not box.locked():
			continue
		var at: Vector3 = box.lock.face().origin
		if at.distance_to(_player.global_position + Vector3.UP * 1.2) > REACH:
			continue
		var on := at - camera.global_position
		var ahead := -camera.global_basis.z
		var off := (on - ahead * on.dot(ahead)).length()
		if on.dot(ahead) > 0.0 and off < least:
			least = off
			best = box
	return best


func _play(cue: String, at: Vector3) -> void:
	WorldSfx.play_made(Breaks.cue(cue), at, -6.0, 45.0, 7.0)
