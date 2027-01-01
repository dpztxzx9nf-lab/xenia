extends Node3D
## A part for a vehicle in this player's hands: picked up where it lay, out of a trunk or off the shelf
## of their garage. From here it goes into a trunk, onto the vehicle on a garage pad, back on the shelf
## or down on the ground, where everybody can pick it up.

const Parts := preload("res://scripts/vehicle_gear/car_parts.gd")
const Meshes := preload("res://scripts/vehicle_gear/car_part_meshes.gd")
const Aim := preload("res://scripts/aim_use.gd")
const Burden := preload("res://scripts/coop/burden.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")

const PACE := {2: 0.82, 3: 0.74, 4: 0.66}  # Of a walk, by size.
const BOLT_TIME := 1.5  # Seconds of the key.
const TAP := 0.25
const REACH := 2.6  # From the bodywork.

var hud: LootHud
var burden: Burden
var part := ""

var _world: Node
var _player: CharacterBody3D
var _shown: Node3D
var _held := -1.0
var _at: Node3D  # The vehicle that the key went down on.


static func boot(world: Node, player: CharacterBody3D) -> Node3D:
	var made := new()
	made.name = "PartCarrier"
	made._world = world
	made._player = player
	return made


func _ready() -> void:
	hud = LootHud.new()
	add_child(hud)
	hud.name = "PartHud"
	burden = Burden.new()
	burden.setup(_player)
	add_child(burden)
	burden.name = "PartBurden"
	burden.put_down.connect(put_down)
	if _fittings() and _fittings().held != "":
		# They left with it in their hands.
		var had: String = _fittings().held
		_fittings().held = ""
		_fittings().put_up(had)


func carrying() -> bool:
	return burden.busy()


## Nothing is in the way of taking one.
func hands_free() -> bool:
	return not burden.busy() and not _player.hands_full and not _player.dying and not _player.in_match


## For the others, see car_parts.gd.
func word() -> int:
	return Parts.word_of(part) if carrying() else 0


# In and out of the hands

func take(id: String) -> void:
	if not hands_free() or not Parts.known(id):
		return
	part = id
	_shown = in_hands(id)
	add_child(_shown)
	_shown.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var water: Variant = _world.get("water")
	burden.swimmer = water.swimmer if is_instance_valid(water) else null
	burden.take(_shown, Meshes.grips_of(id), PACE[int(Parts.PARTS[id]["size"])], in_hands.bind(id))
	WorldSfx.play_impact("metal", _player.global_position + Vector3.UP * 0.7)
	if _fittings():
		_fittings().hold(id)


## Out of the hands, to wherever it goes from here. Returns what it was.
func give() -> String:
	var had := part
	if burden.busy():
		burden.leave()
	part = ""
	_let_go()
	if is_instance_valid(_shown):
		_shown.queue_free()
	_shown = null
	if _fittings():
		_fittings().hold("")
	return had


## Somebody else had it first.
func lose(id: String) -> void:
	if carrying() and part == id:
		give()


func put_down() -> void:
	if not carrying():
		return
	var from := _player.global_position + Vector3.UP * 0.7 - _player.global_basis.z * 0.4
	var at := _room_ahead()
	var row := [Parts.ITEM + give(), 1]
	WorldSfx.play_impact("metal", at)
	var air := _world.get_node_or_null(^"SupplyDrops")
	if air:
		air.lay_down(row, from, at)
	else:
		_world.logistics.supplies.toss(row[0], 1, from, at)


func shelve() -> void:
	if carrying() and _fittings():
		var id := give()
		_fittings().put_up(id)
		WorldSfx.play_impact("metal", _player.global_position + Vector3.UP * 0.7)
		hud.toast("%s on the shelf" % Parts.label_of(id), LootHud.GOLD)


## It stands on its foot with its near side against the body, so that no part of it is inside them.
static func in_hands(id: String) -> Node3D:
	var held := Node3D.new()
	var shown := Meshes.make(id)
	var box := shown.mesh.get_aabb()
	shown.position = Vector3(-box.get_center().x, -box.position.y, 0.08 - box.end.z)
	held.add_child(shown)
	return held


# The key

## Only while a vehicle is aimed at, so that doors still open and small things can be picked up.
func busy() -> bool:
	return carrying() and (_held >= 0.0 or _craft_aimed() != null)


func offered() -> String:
	return hud.offered() if hud else ""


func tick(is_free: bool, key: String, pressed: bool) -> void:
	if not is_free or not carrying():
		_let_go()
		hud.offer("", "")
		return
	var craft := _craft_aimed()
	if craft == null or craft != _at:
		_let_go()
	if craft == null:
		hud.offer(key, "Put Down", LootHud.GOLD, "%s   ·   Bolt it on at a garage, or load it in a trunk" % Parts.label_of(part))
		if pressed:
			put_down()
		return
	var bases: Variant = _world.get("player_bases")
	if is_instance_valid(bases) and bases.on_garage(craft):
		_tick_bolting(craft, key, pressed)
		return
	_offer_trunk(craft, key)
	if pressed:
		load_into(craft)


func _tick_bolting(craft: Node3D, key: String, pressed: bool) -> void:
	var why: String = _fittings().why_not(craft, part)
	if why != "":
		_let_go()
		if _room_in(craft):
			hud.offer(key, "Load %s in Trunk" % Parts.label_of(part), LootHud.GOLD, why)
			if pressed:
				load_into(craft)
		else:
			hud.offer(key, why, Color("9AA7B8"))
		return
	hud.offer(key, "Hold to Bolt On %s" % Parts.label_of(part), LootHud.GOLD, Parts.words_of(part) + ("   ·   Tap to load it in the trunk" if _room_in(craft) else ""))
	if pressed:
		_held = 0.0
		_at = craft
		return
	if _held < 0.0:
		return
	if not Input.is_action_pressed("interact"):
		var tapped := _held < TAP
		_let_go()
		if tapped and _room_in(craft):
			load_into(craft)
		return
	_held += get_process_delta_time()
	hud.progress(clampf((_held - TAP) / (BOLT_TIME - TAP), 0.0, 1.0) if _held > TAP else -1.0)
	if _held >= BOLT_TIME:
		bolt_on(craft)


func bolt_on(craft: Node3D) -> void:
	var id := part
	if carrying() and _fittings().bolt_on(craft, id):
		give()
		hud.toast("%s bolted on   ·   %s" % [Parts.label_of(id), Parts.words_of(id)], LootHud.GOLD)


func _offer_trunk(craft: Node3D, key: String) -> void:
	var size: int = Parts.PARTS[part]["size"]
	var room := "%d of %d slots used, this takes %d" % [craft.trunk.used(), craft.trunk.capacity, size]
	if _world.logistics._locked(craft):
		hud.offer(key, "Trunk Locked", Color("9AA7B8"))
	elif _room_in(craft):
		hud.offer(key, "Load %s in Trunk" % Parts.label_of(part), LootHud.GOLD, room)
	else:
		hud.offer(key, "Trunk Too Full", Color("9AA7B8"), room)


func _room_in(craft: Node3D) -> bool:
	return not _world.logistics._locked(craft) and craft.trunk.room_for({"id": Parts.ITEM + part, "n": 1}) > 0


func load_into(craft: Node3D) -> bool:
	if not carrying() or not _room_in(craft):
		return false
	craft.trunk.add(Parts.ITEM + part)
	var id := give()
	WorldSfx.play_impact("metal", craft.global_position + Vector3.UP * 0.8)
	hud.toast("%s in the trunk" % Parts.label_of(id), LootHud.GOLD)
	_world.logistics._changed()
	return true


func _let_go() -> void:
	if _held >= 0.0:
		hud.progress(-1.0)
	_held = -1.0
	_at = null


## The vehicle within reach that they look at, if it stands still.
func _craft_aimed() -> Node3D:
	var logistics: Variant = _world.get("logistics")
	if not is_instance_valid(logistics):
		return null
	var best: Node3D = null
	var least := INF
	for craft: Node3D in logistics.vehicles().values():
		if craft.global_position.distance_squared_to(_player.global_position) > 400.0 or not logistics._can_reach(craft):
			continue
		var look := Aim.at_craft(craft, _player)
		if look and look.score < least:
			least = look.score
			best = craft
	return best


func _fittings() -> Node:
	var found: Variant = _world.get("fittings")
	return found if is_instance_valid(found) else null


## On the ground in front of the player, or as far that way as it gets before something is in the way.
func _room_ahead() -> Vector3:
	var space := get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = 0.3
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = 1
	query.exclude = [_player.get_rid()]
	query.transform.origin = _player.global_position + Vector3.UP * 0.75
	query.motion = -_player.global_basis.z.slide(Vector3.UP).normalized() * 1.0
	var spot := _player.global_position + query.motion * space.cast_motion(query)[0]
	var ray := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 1.0, spot + Vector3.DOWN * 6.0, 1, [_player.get_rid()])
	var under := space.intersect_ray(ray)
	return under["position"] if not under.is_empty() else _player.global_position
