extends Node3D
## The grenades, bottles, charges, tripwires and decoys of friends, as this player sees and hears them.
## Nothing here does any harm: what they do is reckoned in the game of whoever threw them.

const Shared := preload("res://scripts/coop/shared_throws.gd")
const Molotov := preload("res://scripts/throwables/molotov_cocktail.gd")
const Fire := preload("res://scripts/throwables/fire_patch.gd")
const Frag := preload("res://scripts/throwables/frag_grenade.gd")
const Charge := preload("res://scripts/throwables/c4_charge.gd")
const Decoy := preload("res://scripts/stealth/stealth_decoy_body.gd")
const Tripwire := preload("res://scripts/throwables/tripwire_flare.gd")

const What := Shared.What
const MOST := 24  # Things of one friend at once. The oldest goes first.
const MOST_FIRES := 6
const LATE := 0.6  # Seconds that a grenade waits for word of where it went off.

var fires: Array[Fire] = []

var _gadgets: Node3D  # throwables_manager.gd
var _things: Dictionary[int, Dictionary] = {}  # Friend -> number of the thing -> the thing.


func setup(gadgets: Node3D) -> void:
	name = "FriendsThrows"
	_gadgets = gadgets


## `at` is a place in the scene, and `data` went through SharedThrows.checked(). `body` is the friend's.
func show_it(from: int, body: CollisionObject3D, data: Dictionary, at: Vector3) -> void:
	var way := WorldNet.vec3(data["v"])
	var id := int(data["n"])
	var had: Node3D = _thing(from, id)
	match int(data["w"]):
		What.FRAG:
			var frag := Frag.new()
			frag.fuse += LATE
			frag.ticked.connect(func(spot: Vector3) -> void: _gadgets._play("tick", spot))
			frag.bounced.connect(func(spot: Vector3, speed: float) -> void: _gadgets._play("clink", spot, linear_to_db(clampf(speed / 7.0, 0.15, 1.0))))
			_fly(from, id, frag, body, at, way)
		What.SMOKE:
			var can: Node3D = _gadgets.new_smoke()
			can.fuse += LATE
			_fly(from, id, can, body, at, way)
		What.SMOKED:
			if had == null or not had.has_method("pop"):
				had = _gadgets.new_smoke()
				_keep(from, id, had)
			if had.popped:
				had.put_right(at)
			else:
				had.pop(at)
			_gadgets._play("smoke", at)
		What.BOTTLE:
			_fly(from, id, Molotov.new(), body, at, way)
		What.CHARGE:
			_fly(from, id, _charge(), body, at, way)
		What.WIRE:
			if _string(from, id, at, way):
				_gadgets._play("plant", at)
		What.ROCK, What.CAN, What.NOISEMAKER:
			var decoy := Decoy.new()
			decoy.only_shown = true
			decoy.setup(Shared.DECOYS[int(data["w"])])
			_fly(from, id, decoy, body, at, way)
		What.BOLT:
			get_tree().call_group(&"storm_hazards", &"strike_too", at)
		What.BURST:
			_drop(had)
			_gadgets.show_blast(at, _gadgets.FRAG_BLAST["radius"], "bang")
		What.BLAST:
			_drop(had)
			_gadgets.show_blast(at, _gadgets.C4_BLAST["radius"])
		What.BROKE:
			_drop(had)
			var side := way.normalized() if way.length() > 0.1 else Vector3.UP
			_gadgets.show_shatter(at, side)
			_burn(_gadgets.floor_under(at, side))
		What.KINDLED:
			_burn(at)
		What.STUCK:
			var brick: Charge = had if had is Charge else _charge()
			if brick != had:
				# It was thrown out of sight of here.
				_keep(from, id, brick)
				brick.launch(at, Vector3.ZERO, _gadgets._ground_at)
			_stick(brick, at, way.normalized() if way.length() > 0.1 else Vector3.UP)
		What.TRIPPED:
			# Whoever came after it was strung sees it now for the first time.
			var trap: Tripwire = had if had is Tripwire else _string(from, id, at - way * 0.5, way)
			if trap:
				trap.trip()
				_gadgets._play("snap", at)
				_gadgets._play("pop", at)


func _charge() -> Charge:
	var charge := Charge.new()
	charge.beeped.connect(func(spot: Vector3) -> void: _gadgets._play("beep", spot))
	return charge


func _string(from: int, id: int, at: Vector3, way: Vector3) -> Tripwire:
	if way.length() < 0.5 or way.length() > 8.0:
		return null
	var trap := Tripwire.new()
	trap.only_shown = true
	_keep(from, id, trap)
	trap.stretch(at, at + way)
	return trap


## They went away, and what they left lying with them.
func forget(from: int) -> void:
	for thing: Variant in _things.get(from, {}).values():
		_drop(thing)
	_things.erase(from)


## `friends` are those who are here.
func look_after(friends: Variant) -> void:
	for from: int in _things.keys():
		if friends is not Dictionary or not friends.has(from):
			forget(from)


func wires() -> Array[Tripwire]:
	var found: Array[Tripwire] = []
	for mine: Dictionary in _things.values():
		for thing: Variant in mine.values():
			if is_instance_valid(thing) and thing is Tripwire and not thing.is_queued_for_deletion():
				found.append(thing)
	return found


func count_of(from: int) -> int:
	return _things.get(from, {}).values().filter(func(thing: Variant) -> bool: return is_instance_valid(thing) and not thing.is_queued_for_deletion()).size()


func _thing(from: int, id: int) -> Node3D:
	var thing: Variant = _things.get(from, {}).get(id)
	return thing if is_instance_valid(thing) and not thing.is_queued_for_deletion() else null


func _keep(from: int, id: int, thing: Node3D) -> void:
	var mine: Dictionary = _things.get_or_add(from, {})
	_drop(mine.get(id))
	for old: int in mine.keys():
		if not is_instance_valid(mine[old]):
			mine.erase(old)
	while mine.size() >= MOST:
		_drop(mine[mine.keys()[0]])
		mine.erase(mine.keys()[0])
	mine[id] = thing
	add_child(thing)


func _drop(thing: Variant) -> void:
	if is_instance_valid(thing):
		thing.queue_free()


func _fly(from: int, id: int, thing: Node3D, body: CollisionObject3D, at: Vector3, way: Vector3) -> void:
	_keep(from, id, thing)
	var skip: Array[RID] = []
	if body:
		skip.append(body.get_rid())
	thing.launch(at, way, _gadgets._ground_at, skip)
	WorldSfx.play_3d("melee_swing_light", at, -14.0, 20.0)


## Where it really sits, whatever its own flight here came to.
func _stick(charge: Charge, at: Vector3, normal: Vector3) -> void:
	var ray := PhysicsRayQueryParameters3D.create(at + normal * 0.25, at - normal * 0.25, 1 | 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	charge.met({"position": at, "normal": normal, "collider": hit.get("collider")})
	_gadgets._play("stick", at)


func _burn(at: Vector3) -> void:
	fires = fires.filter(func(old: Variant) -> bool: return is_instance_valid(old) and old.is_burning())
	if fires.size() >= MOST_FIRES:
		fires.pop_front().douse()
	var fire := Fire.new()
	fire.only_shown = true
	fire.rain = _gadgets.rain
	fire.scorched.connect(_gadgets._lick)
	add_child(fire)
	fire.light_up(at)
	fires.append(fire)
