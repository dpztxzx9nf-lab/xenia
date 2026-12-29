extends Node
## Welded front ram bar: visible steel wedge, harder rams, less front-end damage.

const BasePart := preload("res://scripts/player_bases/base_part.gd")
const MeshKit := preload("res://scripts/vehicle_gear/vehicle_gear_mesh.gd")
const Sounds := preload("res://scripts/vehicle_gear/vehicle_gear_sounds.gd")

const RAM_GAIN := 1.55
const FRONT_KEEP := 0.35  # 65% of front-end crash damage is cut.
const FIELD_COST := 22
const GARAGE_COST := 18
const HIT_GAP := 0.45

var world: Node
var _fitted: Dictionary = {}  # instance id -> true
var _health: Dictionary = {}
var _crash_wait: Dictionary = {}
var _sparks: Dictionary = {}


func setup(host: Node) -> void:
	world = host
	name = "RamBarSystem"


func fitted(craft: Node3D) -> bool:
	return craft != null and is_instance_valid(craft) and (_fitted.get(craft.get_instance_id(), false) or craft.get_meta(&"ram_bar", false) == true)


func install(craft: Node3D) -> bool:
	if craft == null or not is_instance_valid(craft) or fitted(craft):
		return false
	var hub := _hub_of(craft)
	if hub == null:
		return false
	var old := hub.get_node_or_null(^"RamBar")
	if old:
		hub.remove_child(old)
		old.free()
	var nose := _nose_of(craft)
	var half := _half_of(craft)
	var bar := MeshKit.crash_bars() if _on_two(craft) else MeshKit.ram_bar(nose, half)
	bar.name = "RamBar"
	hub.add_child(bar)
	var sparks := MeshKit.sparks()
	sparks.position = Vector3(0, 0.42, -nose - 0.2)
	hub.add_child(sparks)
	_sparks[craft.get_instance_id()] = sparks
	_fitted[craft.get_instance_id()] = true
	craft.set_meta(&"ram_bar", true)
	var had := float(craft.get("ram_power")) if craft.get("ram_power") != null else 1.0
	craft.set_meta(&"ram_bar_base", had)
	craft.set("ram_power", had * RAM_GAIN)
	_health[craft.get_instance_id()] = float(craft.get("health")) if craft.get("health") != null else 100.0
	if not craft.is_connected("crashed", _on_crashed):
		craft.crashed.connect(_on_crashed.bind(craft))
	Sounds.play(self, "weld", craft.global_position, -5.0)
	return true


func uninstall(craft: Node3D) -> void:
	if craft == null or not is_instance_valid(craft):
		return
	var hub := _hub_of(craft)
	if hub:
		var bar := hub.get_node_or_null(^"RamBar")
		if bar:
			bar.queue_free()
	_fitted.erase(craft.get_instance_id())
	craft.set_meta(&"ram_bar", false)
	if craft.has_meta(&"ram_bar_base"):
		craft.set("ram_power", float(craft.get_meta(&"ram_bar_base")))


func mesh_of(craft: Node3D) -> Node3D:
	var hub := _hub_of(craft)
	return hub.get_node_or_null(^"RamBar") as Node3D if hub else null


func ram_power_of(craft: Node3D) -> float:
	return float(craft.get("ram_power")) if craft != null and craft.get("ram_power") != null else 1.0


func front_scale(craft: Node3D) -> float:
	return FRONT_KEEP if fitted(craft) else 1.0


func tick(_delta: float) -> void:
	for craft: Node3D in get_tree().get_nodes_in_group("vehicles"):
		if not fitted(craft):
			continue
		_watch_front(craft)
		if craft is CharacterBody3D:
			_ram_breakables(craft as CharacterBody3D)


func _watch_front(craft: Node3D) -> void:
	var id := craft.get_instance_id()
	var now := float(craft.get("health")) if craft.get("health") != null else 100.0
	var had: float = float(_health.get(id, now))
	_health[id] = now
	if now >= had - 0.05:
		return
	if not _is_frontal(craft):
		return
	var lost := had - now
	var refund := lost * (1.0 - FRONT_KEEP)
	var cap := float(craft.get("health_max")) if craft.get("health_max") != null else 100.0
	craft.set("health", minf(cap, now + refund))
	_health[id] = float(craft.get("health"))
	_burst(craft)


func _on_crashed(speed: float, craft: Node3D) -> void:
	if not fitted(craft) or speed < 3.0:
		return
	_burst(craft)


func _burst(craft: Node3D) -> void:
	var id := craft.get_instance_id()
	var wait := float(_crash_wait.get(id, 0.0))
	var now := Time.get_ticks_msec() * 0.001
	if now < wait:
		return
	_crash_wait[id] = now + HIT_GAP
	Sounds.play(self, "crunch", craft.global_position - craft.global_basis.z * _nose_of(craft), -4.0)
	var sparks: Variant = _sparks.get(id)
	if is_instance_valid(sparks):  # They go with the old body when the class changes.
		sparks.restart()
		sparks.emitting = true


func _ram_breakables(craft: CharacterBody3D) -> void:
	if craft.velocity.length() < 4.0:
		return
	var nose := -craft.global_basis.z
	if craft.velocity.dot(nose) < 3.2:
		return
	var reach := _nose_of(craft) + 0.7
	for thing: Node3D in get_tree().get_nodes_in_group(&"breakable"):
		if thing is BasePart or thing.global_position.distance_to(craft.global_position) > reach + 2.4:
			continue
		var local: Vector3 = craft.global_transform.affine_inverse() * thing.global_position
		if local.z > -0.2 or absf(local.x) > _half_of(craft) + 0.8:
			continue
		if thing.has_method("strike"):
			thing.strike(thing.global_position, craft.velocity, 10.0 * RAM_GAIN, &"ram")
			_burst(craft)


func _is_frontal(craft: Node3D) -> bool:
	var vel: Vector3 = craft.velocity if craft is CharacterBody3D else Vector3.ZERO
	if vel.length() < 1.2:
		return true
	return vel.normalized().dot(-craft.global_basis.z) > 0.35


func _hub_of(craft: Node3D) -> Node3D:
	var model: Variant = craft.get("model")
	if model is Node3D and (model as Node3D).get("hub") is Node3D:
		return (model as Node3D).hub
	return craft.get_node_or_null(^"Hub") as Node3D


func _on_two(craft: Node3D) -> bool:
	var profile: Variant = craft.get("profile")
	return profile is Dictionary and (profile as Dictionary).get("two_wheeled") == true


func _nose_of(craft: Node3D) -> float:
	var profile: Variant = craft.get("profile")
	if profile is Dictionary:
		return float((profile as Dictionary).get("nose", 2.1))
	return 2.1


func _half_of(craft: Node3D) -> float:
	var profile: Variant = craft.get("profile")
	if profile is Dictionary:
		return float((profile as Dictionary).get("half_width", 0.9))
	return 0.9
