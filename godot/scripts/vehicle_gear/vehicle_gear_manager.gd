extends Node3D
## Vehicle winch towing, what bars on the front do, and roof floodlights for the open world.
##
## [V] at a bumper, or from the cab at a hookable body within 22 m, pays out the cable.
## On a controller LB does both at the wheel: a tap for V, held for R.
## [R] or a second [V] reels or lets go. [L] cycles Off, Low Headlights, then Roof Floodlights.
## A dirt bike has neither a roof nor a bumper: no light bar and no winch.
## Parts are bolted on in a garage, see garage_screen.gd.

const Aim := preload("res://scripts/aim_use.gd")
const Winch := preload("res://scripts/vehicle_gear/winch_cable.gd")
const Ram := preload("res://scripts/vehicle_gear/ram_bar_system.gd")
const Flood := preload("res://scripts/vehicle_gear/roof_floodlight_bar.gd")
const MeshKit := preload("res://scripts/vehicle_gear/vehicle_gear_mesh.gd")
const Sounds := preload("res://scripts/vehicle_gear/vehicle_gear_sounds.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")

const WINCH_KEY := KEY_V
const REEL_KEY := KEY_R
const LIGHT_KEY := KEY_L
const PAD_WINCH := JOY_BUTTON_LEFT_SHOULDER  # At the wheel. On foot the winch is on the gadget wheel.
const PAD_TAP := 0.25  # Held longer than this it reels, and does not let go of the cable.
const BUMPER_REACH := 2.6
const TOWED_NEAR := 1.5  # A friend's cable that ends this near to the hook is on it.
const HOOK_REACH := 22.0
const ANCHOR_COUNT := 6

var world: Node
var zone: Node3D
var player: CharacterBody3D
var ram: Ram
var hud: LootHud
var listen_keys := true

var cables: Array[Winch] = []
var floods: Dictionary = {}  # instance id -> Flood
var anchors: Array[Node3D] = []
var cargo: Array[RigidBody3D] = []

var _held_v := false
var _held_r := false
var _pad_held := -1.0  # Seconds, or less than nothing while LB is up.
var _held_l := false
var _scan_wait := 0.0
var _offer_wait := 0.0
var _note := ""


static func boot(host: Node3D, place: Node3D, who: CharacterBody3D) -> Node3D:
	var made := new()
	made.setup(host, place, who)
	return made


func setup(host: Node, place: Node3D, who: CharacterBody3D) -> void:
	world = host
	zone = place
	player = who
	name = "VehicleGear"
	process_physics_priority = 80


func _ready() -> void:
	ram = Ram.new()
	ram.setup(world if world else self)
	add_child(ram)
	hud = LootHud.new()
	hud.name = "VehicleGearHud"
	add_child(hud)
	_raise_world_gear()
	_scan_vehicles()


func _physics_process(delta: float) -> void:
	_scan_wait -= delta
	if _scan_wait <= 0.0:
		_scan_wait = 0.4
		_scan_vehicles()
	_tick_cables(delta)
	_tick_towed(delta)
	ram.tick(delta)
	for id: int in floods.keys():
		var flood: Flood = floods[id]
		# A vehicle that is gone must not leave its light bar hanging in the air.
		if is_instance_valid(flood.craft):
			flood.tick()
		else:
			flood.queue_free()
			floods.erase(id)
	_offer_wait -= delta
	if _offer_wait <= 0.0:
		_offer_wait = 0.1
		_offer()


func _input(event: InputEvent) -> void:
	if not listen_keys:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode
		if key == WINCH_KEY and _use_winch():
			get_viewport().set_input_as_handled()
		elif key == LIGHT_KEY and _use_lights():
			get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.button_index == PAD_WINCH:
		var craft := _driven()
		if event.pressed and craft and has_winch(craft) and int(craft.seat_of(player)) == 0 and not (Boot.map_open or player.overlay_locked or player.chat_controls_locked):
			_pad_held = 0.0
		elif not event.pressed and _pad_held >= 0.0:
			var tapped := _pad_held < PAD_TAP
			_pad_held = -1.0
			if tapped:
				_use_winch()
		else:
			return
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _pad_held >= 0.0:
		_pad_held += delta
		if _driven() == null:
			_pad_held = -1.0
	_held_r = Input.is_physical_key_pressed(REEL_KEY) or _pad_held >= PAD_TAP
	if _held_r:
		for cable in cables:
			if cable.attached and _owns(cable):
				cable.reel(delta)


func cable_of(craft: Node3D) -> Winch:
	for cable in cables:
		if cable.attached and cable.tug == craft:
			return cable
	return null


## Both ends of a cable that is out and its length at rest, for the games of the others, or [].
func told() -> Array:
	var mine: Winch = null
	var near := INF
	for cable in cables:
		if cable.attached and is_instance_valid(cable.tug) and is_instance_valid(cable.target):
			# With several out, the one they are at.
			var far := cable.point_a().distance_squared_to(player.global_position) if player else 0.0
			if mine == null or far < near:
				mine = cable
				near = far
	if mine == null:
		return []
	var ends: Array = []
	for end: Vector3 in [mine.point_a(), mine.point_b()]:
		ends.append_array([snappedf(end.x, 0.01), snappedf(end.y, 0.01), snappedf(end.z, 0.01)])
	ends.append(snappedf(mine.rest_length, 0.01))
	return ends


func flood_of(craft: Node3D) -> Flood:
	if craft == null:
		return null
	return floods.get(craft.get_instance_id())


func attach_winch(craft: Node3D, target: Node3D, rear := false) -> Winch:
	if craft == null or target == null or not has_winch(craft):
		return null
	var had := cable_of(craft)
	if had:
		had.detach()
	var cable := Winch.new()
	add_child(cable)
	var from := bumper_local(craft, rear)
	var to := hook_local(target)
	if not cable.attach(craft, from, target, to):
		cable.queue_free()
		return null
	cables.append(cable)
	return cable


func detach_winch(craft: Node3D) -> void:
	var cable := cable_of(craft)
	if cable:
		cable.detach()


func cycle_lights(craft: Node3D) -> int:
	var flood := flood_of(craft)
	if flood == null:
		_fit_flood(craft)
		flood = flood_of(craft)
	if flood == null:
		return 0
	return int(flood.cycle())


## A dirt bike has nowhere to bolt a winch. It can still be towed.
func has_winch(craft: Node3D) -> bool:
	var profile: Variant = craft.get("profile") if craft else null
	return not (profile is Dictionary and (profile as Dictionary).get("two_wheeled") == true)


func bumper_local(craft: Node3D, rear: bool) -> Vector3:
	var nose := 2.1
	var tail := 2.0
	var profile: Variant = craft.get("profile")
	if profile is Dictionary:
		nose = float((profile as Dictionary).get("nose", nose))
		tail = float((profile as Dictionary).get("tail", tail))
	return Vector3(0, 0.48, tail if rear else -nose)


func hook_local(body: Node3D) -> Vector3:
	if body.is_in_group("vehicles"):
		return bumper_local(body, true)
	return Vector3(0, 0.7, 0)


func near_bumper(craft: Node3D, at: Vector3) -> bool:
	var front: Vector3 = craft.global_transform * bumper_local(craft, false)
	var back: Vector3 = craft.global_transform * bumper_local(craft, true)
	return at.distance_to(front) <= BUMPER_REACH or at.distance_to(back) <= BUMPER_REACH


func find_hook(from: Vector3, skip: Node3D, reach: float) -> Node3D:
	var best: Node3D = null
	var gap := reach
	for body: Node3D in _hookables():
		if body == skip or not is_instance_valid(body):
			continue
		var far := from.distance_to(body.global_position)
		if far < gap:
			gap = far
			best = body
	return best


func _scan_vehicles() -> void:
	for craft: Node3D in get_tree().get_nodes_in_group("vehicles"):
		_fit_flood(craft)
		_fit_drum(craft)


func _fit_flood(craft: Node3D) -> void:
	var id := craft.get_instance_id()
	if floods.has(id) and is_instance_valid(floods[id]):
		return
	var flood := Flood.new()
	add_child(flood)
	flood.setup(craft)
	floods[id] = flood


func _fit_drum(craft: Node3D) -> void:
	var hub := _hub_of(craft)
	if hub == null or not has_winch(craft) or hub.get_node_or_null(^"WinchDrum"):
		return
	var drum := MeshKit.winch_drum()
	drum.position = bumper_local(craft, false) + Vector3(0, 0.12, 0.18)
	hub.add_child(drum)


func _tick_cables(delta: float) -> void:
	var keep: Array[Winch] = []
	for cable in cables:
		if not is_instance_valid(cable):
			continue
		cable.tick(delta)
		if cable.attached:
			keep.append(cable)
		else:
			cable.queue_free()
	cables = keep


## A friend's cable on the vehicle that is driven here pulls at it here.
func _tick_towed(delta: float) -> void:
	var friends: Variant = world.get("remotes") if world else null
	if not friends is Dictionary or friends.is_empty():
		return
	var craft := _driven()
	if craft == null or craft.get("following") == true:
		return
	var hook: Vector3 = craft.global_transform * hook_local(craft)
	for friend: Node3D in friends.values():
		var told: Array = friend.winch_told() if friend.has_method("winch_told") else []
		if not told.is_empty() and told[2] > 0.0 and hook.distance_to(told[1]) < TOWED_NEAR + (craft.velocity as Vector3).length() * 0.3:
			friend.winch_shown().pull_from(craft, hook, told[0], told[2], delta)
			return


func _use_winch() -> bool:
	var craft := _driven()
	if craft:
		if not has_winch(craft):
			return false
		var cable := cable_of(craft)
		if cable:
			cable.detach()
			_toast("WINCH RELEASED")
			return true
		var aim := _aim_point(craft)
		var target := find_hook(aim, craft, HOOK_REACH)
		if target == null:
			target = find_hook(craft.global_position, craft, HOOK_REACH)
		if target:
			if attach_winch(craft, target, false):
				_toast("WINCH ATTACHED")
				return true
		return false
	if player == null:
		return false
	var near := _vehicle_near_bumper(player.global_position)
	if near == null:
		return false
	var cable := cable_of(near)
	if cable:
		cable.detach()
		_toast("WINCH RELEASED")
		return true
	var target := find_hook(near.global_position, near, HOOK_REACH)
	if target and attach_winch(near, target, _at_rear(near, player.global_position)):
		_toast("WINCH ATTACHED")
		return true
	_toast("NO HOOK IN REACH")
	return true


func _use_lights() -> bool:
	var craft := _driven()
	if craft == null:
		return false
	var mode := cycle_lights(craft)
	var roof: bool = flood_of(craft).has_bar()
	match mode:
		Flood.Mode.LOW:
			_toast("HEADLIGHTS LOW")
		Flood.Mode.FLOOD:
			_toast("ROOF FLOODLIGHTS" if roof else "HIGH BEAM")
		_:
			_toast("LIGHTS OFF")
	return true


func _offer() -> void:
	if hud == null:
		return
	if player == null:
		hud.offer("", "")
		return
	var craft := _driven()
	if craft:
		var cable := cable_of(craft)
		if cable:
			hud.offer(Controller.either("R", "Hold LB"), "Reel winch    %s  release    %.0f m" % [Controller.either("V", "Tap"), cable.length()])
			return
		var target := find_hook(craft.global_position, craft, HOOK_REACH) if has_winch(craft) else null
		if target:
			hud.offer(Controller.either("V", "LB"), "Winch to %s" % _label_of(target))
			return
		hud.offer(Controller.either("L", "D-pad right"), "Lights  ·  Off / Low / %s" % ("Flood" if has_winch(craft) else "High"))
		return
	var near := _vehicle_near_bumper(player.global_position)
	if near and cable_of(near):
		hud.offer(Controller.either("V", "Hold D-pad left"), "Release winch")
		return
	if near and find_hook(near.global_position, near, HOOK_REACH):
		hud.offer(Controller.either("V", "Hold D-pad left"), "Attach winch")
	else:
		hud.offer("", "")


func _driven() -> Node3D:
	if player == null:
		return null
	for craft: Node3D in get_tree().get_nodes_in_group("vehicles"):
		if craft.has_method("seat_of") and int(craft.seat_of(player)) >= 0:
			return craft
		if craft.has_method("local_seat") and int(craft.local_seat()) >= 0 and player.get("riding") == craft:
			return craft
	return null


func _owns(cable: Winch) -> bool:
	var craft := _driven()
	if craft and cable.tug == craft:
		return true
	return player != null and cable.tug != null and near_bumper(cable.tug, player.global_position)


## What the winch of the vehicle beside the player would do now, or "".
func bumper_words() -> String:
	var near := _vehicle_near_bumper(player.global_position) if player and _driven() == null else null
	if near == null:
		return ""
	if cable_of(near):
		return "Let go to release the cable"
	return "Let go to hook it up" if find_hook(near.global_position, near, HOOK_REACH) else ""


func _vehicle_near_bumper(at: Vector3) -> Node3D:
	var best: Node3D = null
	var gap := BUMPER_REACH
	for craft: Node3D in get_tree().get_nodes_in_group("vehicles"):
		if has_winch(craft) and near_bumper(craft, at):
			var far := at.distance_to(craft.global_position)
			if far < gap + 2.0:
				gap = far
				best = craft
	return best


func _at_rear(craft: Node3D, at: Vector3) -> bool:
	var front: Vector3 = craft.global_transform * bumper_local(craft, false)
	var back: Vector3 = craft.global_transform * bumper_local(craft, true)
	return at.distance_to(back) < at.distance_to(front)


func _aim_point(craft: Node3D) -> Vector3:
	if player == null:
		return craft.global_position
	var cam := player.get_viewport().get_camera_3d() if player.get_viewport() else null
	if cam:
		return cam.global_position - cam.global_basis.z * 8.0
	return craft.global_position - craft.global_basis.z * 8.0


func _hookables() -> Array[Node3D]:
	var found: Array[Node3D] = []
	for craft: Node3D in get_tree().get_nodes_in_group("vehicles"):
		found.append(craft)
	for node: Node in get_tree().get_nodes_in_group("hookable"):
		if node is Node3D:
			found.append(node)
	for node: Node in get_tree().get_nodes_in_group("winch_anchor"):
		if node is Node3D and not found.has(node):
			found.append(node)
	for node: Node in get_tree().get_nodes_in_group("salvage_cargo"):
		if node is Node3D and not found.has(node):
			found.append(node)
	if world:
		var loot: Variant = world.get("loot")
		if loot != null and loot.get("crates") is Array:
			for crate: Variant in loot.crates:
				if crate is Node3D:
					found.append(crate)
	return found


func _raise_world_gear() -> void:
	if zone == null:
		return
	var spots: Array[Vector3] = [
		Vector3(18, 0, -42), Vector3(-12, 0, -48.4), Vector3(42, 0, 12),
		Vector3(-14, 0, 36), Vector3(14, 0, 58), Vector3(-48, 0, -8),
	]
	for i in mini(ANCHOR_COUNT, spots.size()):
		var anchor := MeshKit.winch_anchor()
		add_child(anchor)
		anchor.global_position = _ground(spots[i])
		anchors.append(anchor)
	for i in 3:
		var crate := MeshKit.salvage_crate()
		add_child(crate)
		crate.global_position = _ground(spots[i] + Vector3(3.2, 0.2, 2.4))
		cargo.append(crate)


## Where a spot of the zone meets the ground, in the world. The zone measures its heights in its own metres.
func _ground(local: Vector3) -> Vector3:
	if zone == null:
		return local
	var at := local
	if zone.has_method("height_at"):
		at.y = float(zone.height_at(local.x, local.z)) + 0.05
	return zone.to_global(at)


func _hub_of(craft: Node3D) -> Node3D:
	var model: Variant = craft.get("model")
	if model is Node3D and (model as Node3D).get("hub") is Node3D:
		return (model as Node3D).hub
	return craft.get_node_or_null(^"Hub") as Node3D


func _label_of(body: Node3D) -> String:
	if body.is_in_group("vehicles"):
		return "vehicle"
	if body.is_in_group("winch_anchor"):
		return "anchor"
	if body.is_in_group("salvage_cargo"):
		return "cargo"
	return "hook"


func _toast(words: String) -> void:
	_note = words
	if hud:
		hud.toast(words, Color("F7B317"))
