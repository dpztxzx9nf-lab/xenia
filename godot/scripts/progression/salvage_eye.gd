extends Node3D
## Soft pulse on nearby unlooted crates, wrecks, and searchable containers.
## Only runs while Salvage Eye is unlocked.

const Trees := preload("res://scripts/progression/skill_trees.gd")

const RANGE := 18.0
const PULSE := 1.15

var world: Node
var player: Node3D

var _lamps: Dictionary = {}  # instance id -> OmniLight3D
var _clock := 0.0


func setup(host: Node, who: Node3D) -> void:
	world = host
	player = who
	name = "SalvageEye"


func _process(delta: float) -> void:
	_clock += delta
	if player == null or world == null or Trees.modifier("salvage_eye") < 0.5:
		_clear()
		return
	var keep: Dictionary = {}
	_mark_crates(keep)
	_mark_wrecks(keep)
	_mark_boxes(keep)
	for id: int in _lamps.keys():
		if not keep.has(id):
			var lamp: OmniLight3D = _lamps[id]
			if is_instance_valid(lamp):
				lamp.queue_free()
			_lamps.erase(id)
	var wave := 0.35 + 0.45 * (0.5 + 0.5 * sin(_clock * TAU / PULSE))
	for lamp: OmniLight3D in _lamps.values():
		if is_instance_valid(lamp):
			lamp.light_energy = wave


func _mark_crates(keep: Dictionary) -> void:
	var loot: Variant = world.get("loot")
	if loot == null:
		return
	for crate in loot.crates:
		if crate == null or crate.is_open:
			continue
		_offer(crate, keep)


func _mark_wrecks(keep: Dictionary) -> void:
	var wrecks: Variant = world.get("wrecks")
	if wrecks == null:
		return
	for wreck: Dictionary in wrecks.wrecks:
		var node: Node3D = wreck.get("node")
		if node == null or bool(wreck.get("searched", false)):
			continue
		_offer(node, keep)


func _mark_boxes(keep: Dictionary) -> void:
	var fake: Variant = world.get("no_fake")
	if fake == null:
		return
	var rooms: Node = world.get_node_or_null(^"PoiInteriors")
	for box in fake.containers + (rooms.boxes() if rooms else []):
		if box == null or bool(box.looted):
			continue
		_offer(box, keep)


func _offer(node: Node3D, keep: Dictionary) -> void:
	if player.global_position.distance_to(node.global_position) > RANGE:
		return
	var id := node.get_instance_id()
	keep[id] = true
	if _lamps.has(id) and is_instance_valid(_lamps[id]):
		return
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("7EE0C8")
	lamp.light_energy = 0.4
	lamp.omni_range = 2.4
	lamp.shadow_enabled = false
	node.add_child(lamp)
	lamp.position = Vector3(0.0, 0.8, 0.0)
	_lamps[id] = lamp


func _clear() -> void:
	for lamp: OmniLight3D in _lamps.values():
		if is_instance_valid(lamp):
			lamp.queue_free()
	_lamps.clear()
