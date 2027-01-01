extends "res://tools/qa_open_world.gd"
## Doors, windows, fences and containers of the open world, played alone: doors open, shut,
## hold and are beaten down, sealed ones look sealed, glass and fences break to shots, swings
## and vehicles, containers are searched once, and the key never does two things.
## godot --headless --path godot res://tools/qa_no_fake_props.tscn -- --no-signin
## Add --part=places, joined, doors, glass, fences, containers or priority to run one part of it.

const Ground := preload("res://tools/loot_on_ground.gd")
const NoFake := preload("res://scripts/world_gen/no_fake_props/no_fake_props.gd")
const Door := preload("res://scripts/world_gen/no_fake_props/hinged_door.gd")
const Pane := preload("res://scripts/world_gen/no_fake_props/glass_pane.gd")
const Fence := preload("res://scripts/world_gen/no_fake_props/wood_fence.gd")
const Searchable := preload("res://scripts/world_gen/no_fake_props/loot_container.gd")
const Sounds := preload("res://scripts/world_gen/no_fake_props/break_sounds.gd")
const PoiKits := preload("res://scripts/world_gen/poi/poi_kits.gd")
const Pool := preload("res://scripts/combat_vfx_pool.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")

var n: NoFake


func _ready() -> void:
	Engine.max_fps = 0
	seed(11)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	n = p.no_fake
	n.dice.seed = 4
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(20)
	if _part("places"):
		_check_places()
	if _part("joined"):
		await _check_joined()
	if _part("doors"):
		await _check_doors()
	if _part("glass"):
		await _check_glass()
	if _part("fences"):
		await _check_fences()
	if _part("containers"):
		await _check_containers()
	if _part("priority"):
		await _check_priority()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


## The plain pieces of the sweep are drawn together with their neighbours, whatever their coat.
func _check_joined() -> void:
	var still: Node = p._culler.still
	put(n.fences[1].spot + Vector3(4, 0.4, 6))
	await until(func() -> bool: return n.fences.slice(0, 6).all(func(one: Fence) -> bool: return one.grounded), 5.0)
	await ticks(90)
	await until(func() -> bool: return still._waiting.is_empty() and still._top == null and still._jobs.is_empty(), 30.0)
	var fences := 0
	var joined := 0
	for fence: Fence in n.fences:
		if fence.grounded and fence._shown.visible:
			fences += 1
			joined += int(still._batch_of.has(fence._shown.get_instance_id()))
	print("joined pieces=", still.joined(), " batches=", still.batches.size(), " fences=", fences, " joined fences=", joined)
	ok("Fence sections are drawn joined with their neighbours", fences > 0 and joined > fences / 2, "%d of %d" % [joined, fences])


func _part(which: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return arg == "--part=" + which
	return true


func until(what: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if what.call():
			return true
		await get_tree().physics_frame
	return what.call()


func frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## A press as a keyboard makes it, heard by everything that listens.
func press() -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = "interact"
		event.pressed = down
		Input.parse_input_event(event)
		await frames(2)


## Stand at a place in a prop's own frame and look at the prop.
func stand(thing: Node3D, x: float, z: float) -> void:
	put(n.to_local(thing.global_transform * Vector3(x, 0.25, z)))
	face((thing.global_position - p.player.global_position).slide(Vector3.UP))
	p.player.camera_rig.pitch = 0.0
	await ticks(8)
	await frames(2)


func near(list: Array, at: Vector3) -> Node3D:
	var best: Node3D = null
	for thing: Node3D in list:
		if best == null or n.to_local(thing.global_position).distance_to(at) < n.to_local(best.global_position).distance_to(at):
			best = thing
	return best


## Fire the gun in hand along this line, through the player's own aiming and hit code.
func shoot(from: Vector3, at: Vector3, weapon := "m4") -> Node:
	p.player.equip_weapon(weapon)
	var gun := Weapons.spec(weapon)
	var dir := (at - from).normalized()
	var best: Node = p.player._pick_combat_target(from, dir, float(gun["range"]), float(gun["aim"]))
	p.player._shot_end(best, from, dir, float(gun["range"]))
	return best


func _chips() -> int:
	return Pool.of(p).thrown[Pool.Kind.CHIP]


func swing(weapon := "crowbar") -> void:
	p.player.equip_weapon(weapon)
	p.player._strike()


## What a ray between two places in a prop's frame meets.
func meets(thing: Node3D, from: Vector3, to: Vector3) -> Object:
	var ray := PhysicsRayQueryParameters3D.create(thing.global_transform * from, thing.global_transform * to, 1)
	ray.exclude = [p.player.get_rid()]
	return p.get_world_3d().direct_space_state.intersect_ray(ray).get("collider")


## What a zombie standing there would go after.
func heard(at: Vector3, by: Node3D) -> bool:
	var found := WorldStimuli.strongest(at)
	return found != null and found.kind == WorldStimuli.Kind.CRASH and found.source == by.get_instance_id()


func walker(id: int, at: Vector3, after := true) -> CharacterBody3D:
	p._packs[0].left = 1
	var zombie: CharacterBody3D = p._make_zombie(id, at, false, 0, false, 0)
	zombie._chasing = after
	if after:
		zombie.wits.told(p.player)
	return zombie


# Where they are

func _check_places() -> void:
	var seen := {}
	for id in PoiKits.SITES:
		var built := PoiKits.build(p.zone.field, p.zone.field.poi(id))
		var counts := {&"door": 0, &"pane": 0, &"boards": 0, &"steel": 0}
		for row in built.openings:
			if row["kind"] == &"sealed":
				counts[row["seal"]] += 1
				_check_seal(id, built, row)
			elif row["kind"] != &"ajar":
				counts[row["kind"]] += 1
		seen[id] = counts
	for id: StringName in [&"main_street", &"airfield", &"kelp_bay_port", &"timber_lodge", &"fire_lookout"]:
		ok("%s has doors that open" % id, seen[id][&"door"] > 0, seen[id])
	for id: StringName in [&"main_street", &"airfield", &"kelp_bay_port", &"desert_rose_motel"]:
		ok("%s has glass that breaks and doors that are sealed" % id, seen[id][&"pane"] > 0 and seen[id][&"boards"] + seen[id][&"steel"] > 0, seen[id])
	ok("every sealed door shows its planks or its plate, and is solid", _bad_seals.is_empty(), _bad_seals)
	ok("some are boarded and some are welded", _seals[&"boards"] >= 10 and _seals[&"steel"] >= 5, _seals)
	for kind: int in Searchable.Kind.values():
		var pads := {}
		for container in n.containers:
			if container.kind == kind:
				pads[container.pad] = true
		ok("%ss stand in three places or more" % Searchable.TITLES[kind], pads.size() >= 3, pads.keys())
	var fenced := {}
	for fence in n.fences:
		fenced[fence.pad] = true
	ok("fences stand in five places or more", fenced.size() >= 5, fenced.keys())
	ok("no fence stands on a road", n.fences.all(func(fence: Fence) -> bool: return p.zone.field.roads.gap_at(fence.spot.x, fence.spot.z) > 0.5))
	for cue: String in Sounds.CUES:
		var made: AudioStreamWAV = Sounds.cue(cue)
		ok("there is a sound for %s" % cue, made != null and made.get_length() > 0.04 and made.get_length() < 2.5, made.get_length())


var _bad_seals: PackedStringArray = []
var _seals := {&"boards": 0, &"steel": 0}

func _check_seal(id: StringName, built: PoiBuilder, row: Dictionary) -> void:
	_seals[row["seal"]] += 1
	if row.get("live", false):
		return  # The live world hangs the boards or the plate.
	var into: Transform3D = (row["xf"] as Transform3D).affine_inverse()
	var size: Vector2 = row["size"]
	# Corners of planks and plate that stand proud of the door, by how high they are.
	var rows := {}
	for key in built.bins:
		var bin: Variant = built.bins[key]
		for vertex: Vector3 in bin.spots:
			var at := into * vertex
			if absf(at.x) < size.x * 0.5 + 0.4 and at.z > 0.12 and at.z < 0.3 and at.y > 0.2 and at.y < size.y + 0.2:
				rows[int(at.y / size.y * 4.0)] = true
	var middle: Vector3 = (row["xf"] as Transform3D) * Vector3(0, 1.0, -0.12)
	var solid := built.solids.any(func(one: Dictionary) -> bool:
		if not one.has("size"):
			return false
		var inside: Vector3 = (one["xf"] as Transform3D).affine_inverse() * middle
		return AABB(-one["size"] * 0.5, one["size"]).grow(0.06).has_point(inside))
	if rows.size() < 3 or not solid:
		_bad_seals.append("%s %s rows %d solid %s" % [id, row["xf"].origin, rows.size(), solid])


# Doors

func _check_doors() -> void:
	put(town(-16.0, -43.6, 0.4))
	await until(func() -> bool: return not n.doors.is_empty() and n._built.get(&"main_street", 0) >= p.zone.pois.openings[&"main_street"].size(), 5.0)
	var door: Door = near(n.doors, town(-18.4, -43.6, 0.0))
	await stand(door, 0.0, 1.4)
	var keyed := "[%s]" % p._key_name()
	ok("a shut door says so", n.offered() == keyed + " Open Door", n.offered())
	ok("and stops whoever walks into it", meets(door, Vector3(0, 1, 1), Vector3(0, 1, -1)) == door and door.swung() < 0.01)
	Input.action_press("move_forward")
	await ticks(40)
	Input.action_release("move_forward")
	ok("the player cannot walk through it", door.to_local(p.player.global_position).z > 0.2, door.to_local(p.player.global_position))
	await press()
	await ticks(4)
	var early := door.swung()
	ok("it opens on the key", door.state == Door.State.OPEN)
	await ticks(30)
	ok("it swings smoothly, wide open", early > 0.01 and early < 1.6 and door.swung() > 1.6, [early, door.swung()])
	ok("away from whoever opened it", (door._leaves[0].global_transform * door._leaves[0].mesh.get_aabb().get_center() - door.global_position).dot(door.global_basis.z) < -0.2)
	await stand(door, 0.0, 1.3)
	await look_for("Close Door")  # Its leaf: who looks through the doorway wants to walk through.
	ok("an open one says how to shut it", n.offered() == keyed + " Close Door", n.offered())
	Input.action_press("move_forward")
	await until(func() -> bool: return door.to_local(p.player.global_position).z < -1.0, 2.0)
	Input.action_release("move_forward")
	ok("the player walks in through it", door.to_local(p.player.global_position).z < -0.9, door.to_local(p.player.global_position))
	await stand(door, 0.0, -1.4)
	await look_for("Close Door")
	await press()
	await ticks(35)
	ok("it shuts on the key", door.state == Door.State.SHUT and door.swung() < 0.02 and meets(door, Vector3(0, 1, 1), Vector3(0, 1, -1)) == door)
	# A zombie outside, the player inside.
	var blows := [0]
	door.bashed.connect(func(_door: Door, _at: Vector3) -> void: blows[0] += 1)
	door.health = Door.HEALTH * 0.35
	await stand(door, 0.0, -3.0)
	WorldStimuli.reset()
	var zombie := walker(9101, door.global_transform * Vector3(0.3, 0.1, 3.0))
	await until(func() -> bool: return blows[0] > 0, 8.0)
	ok("a zombie bashes the door", blows[0] > 0 and door.health < Door.HEALTH * 0.35 and door.state == Door.State.SHUT, [blows[0], door.health])
	ok("which holds it out", door.to_local(zombie.global_position).z > 0.2, door.to_local(zombie.global_position))
	ok("and can be heard", heard(door.global_position + Vector3(5, 0, 0), door))
	await until(func() -> bool: return door.state == Door.State.BROKEN, 12.0)
	ok("until it bursts open", door.state == Door.State.BROKEN and door.collision_layer == 0 and not door.is_in_group("breakable"), door.health)
	ok("in pieces", n.debris.count() >= 5, n.debris.count())
	ok("with nothing left to open", n.offered() == "", n.offered())
	await until(func() -> bool: return door.to_local(zombie.global_position).z < -0.3, 6.0)
	ok("and the zombie comes in", door.to_local(zombie.global_position).z < -0.3, door.to_local(zombie.global_position))
	clear_all()
	zombie.queue_free()
	door.mend()
	await ticks(3)
	ok("a door hung again is whole", door.state == Door.State.SHUT and door.health == Door.HEALTH and meets(door, Vector3(0, 1, 1), Vector3(0, 1, -1)) == door)
	# By hand.
	await stand(door, 0.0, 1.3)
	swing()
	ok("a swing hurts it", door.health < Door.HEALTH, door.health)
	var shots := 0
	while door.state == Door.State.SHUT and shots < 20:
		shoot(door.global_transform * Vector3(0, 1.4, 4), door.aim_center())
		shots += 1
	ok("shots bring it down, though not at once", door.state == Door.State.BROKEN and shots >= 3, shots)
	door.mend()


# Glass

func _check_glass() -> void:
	put(town(-16.0, -43.6, 0.4))
	await until(func() -> bool: return n.panes.filter(func(one: Pane) -> bool: return one.group == &"ShopRow").size() >= 8, 5.0)
	var shop: Array = n.panes.filter(func(one: Pane) -> bool: return one.group == &"ShopRow" and one.size.x > 1.5 and one.basis.z.x > 0.9 and one.position.y - town(-16, -43.6).y < 1.4)
	ok("shop fronts have large panes", shop.size() >= 2, shop.size())
	var pane: Pane = near(shop, town(-18.4, -46.0, 0.8))
	await stand(pane, 0.0, 2.2)
	var up := pane.size.y * 0.5
	ok("a whole pane is in the way", meets(pane, Vector3(0, up, 1), Vector3(0, up, -0.1)) == pane)
	WorldStimuli.reset()
	var thrown := _chips()
	var bits := n.debris.count()
	var idle := walker(9102, pane.global_transform * Vector3(9.0, 0.1, 9.0), false)
	idle.set_physics_process(false)
	# Somebody in there is hit by the same shot.
	var behind := walker(9103, pane.global_transform * Vector3(0, -pane.position.y + n.to_local(pane.global_position).y - 0.6, -1.4), false)
	behind.set_physics_process(false)
	await ticks(2)
	var chest: Vector3 = behind.aim_center()
	var from: Vector3 = pane.global_transform * Vector3(0, up, 3.0)
	var hit := shoot(from, chest)
	ok("a bullet shatters it", pane.broken and pane.collision_layer == 0 and not pane.is_in_group("breakable"))
	ok("and goes on to whoever is behind", hit == behind, hit)
	ok("shards fly", _chips() - thrown >= 15 and n.debris.count() - bits >= 5, [_chips() - thrown, n.debris.count() - bits])
	await ticks(2)
	ok("nothing is left in the way", meets(pane, Vector3(0, up, 1), Vector3(0, up, -0.1)) != pane)
	ok("only teeth of it are left to see", pane._shown.mesh == pane._teeth and pane._teeth != pane._whole)
	ok("zombies near hear it", heard(idle.global_position, pane))
	ok("zombies far away do not", not heard(pane.global_position + Vector3(70, 0, 0), pane))
	idle.notice_range = 0.5  # Its ears, not its eyes.
	idle.set_physics_process(true)
	ok("and one of them comes to look", await until(func() -> bool: return idle._lure_left > 0.0 and idle._lure.distance_to(pane.global_position) < 4.0, 3.0), idle._lure_left)
	idle.queue_free()
	behind.queue_free()
	p._zombies.clear()
	var other: Pane = near(shop.filter(func(one: Pane) -> bool: return not one.broken), town(-18.4, -46.0, 0.8))
	await stand(other, 0.0, 1.3)
	WorldStimuli.reset()
	swing()
	ok("a swing shatters one too", other.broken and other.collision_layer == 0 and heard(other.global_position, other))
	pane.mend()
	await ticks(2)
	ok("a new pane is whole", not pane.broken and meets(pane, Vector3(0, up, 1), Vector3(0, up, -0.1)) == pane)


# Fences

func _check_fences() -> void:
	var fence: Fence = n.fences[1]
	put(fence.spot + Vector3(4, 0.4, 6))
	await until(func() -> bool: return n.fences.slice(0, 6).all(func(one: Fence) -> bool: return one.grounded), 5.0)
	for one: Fence in n.fences.slice(0, 6):
		for end in one.ends:
			var floor_at := n.floor_under(end)
			if floor_at.is_empty() or absf(n.to_local(floor_at["position"]).y - end.y) > 0.05:
				ok("a fence stands on the ground", false, [one.name, end])
	ok("fences stand on the ground", fence.grounded and fence.visible)
	var tall := fence.tall()
	ok("one is in the way", meets(fence, Vector3(0, tall * 0.5, 1), Vector3(0, tall * 0.5, -1)) == fence)
	var bits := n.debris.count()
	await stand(fence, 0.0, 3.5)
	WorldStimuli.reset()
	shoot(fence.global_transform * Vector3(0, 1.4, 5), fence.aim_center(), "uzi")
	ok("one light round does not fell it", not fence.broken and fence.health < Fence.HEALTH, fence.health)
	shoot(fence.global_transform * Vector3(0, 1.4, 5), fence.aim_center(), "svch")
	ok("a heavy one does", fence.broken and fence.collision_layer == 0)
	var flying: Array = n.debris._pieces.slice(-7)
	# A bullet throws the planks near it, the ones at the ends only drop.
	var thrown := flying.filter(func(piece: RigidBody3D) -> bool: return piece.linear_velocity.length() > 1.0).size()
	ok("planks fly", n.debris.count() - bits >= 7 and thrown >= 4, [n.debris.count() - bits, thrown])
	var plank: RigidBody3D = flying[0]
	var began := plank.global_transform
	await ticks(20)
	ok("and tumble", plank.global_position.distance_to(began.origin) > 0.4 and not plank.global_basis.is_equal_approx(began.basis), plank.global_position.distance_to(began.origin))
	ok("nothing is left in the way", meets(fence, Vector3(0, tall * 0.5, 1), Vector3(0, tall * 0.5, -1)) != fence)
	ok("and it can be heard", heard(fence.global_position + Vector3(8, 0, 0), fence))
	ok("the next length still stands", not n.fences[2].broken)
	var struck: Fence = n.fences[4]
	await stand(struck, 0.0, 1.3)
	WorldStimuli.reset()
	swing()
	ok("a swing splinters one", struck.broken and struck.collision_layer == 0 and heard(struck.global_position, struck), struck.health)
	# A vehicle, along the ground and square on.
	var rammed: Fence = n.fences[0]
	var buggy: Node3D = p.buggies["crossroads"]
	put(n.to_local(rammed.global_transform * Vector3(5, 0.4, -7)))
	buggy.global_transform = Transform3D(rammed.global_basis.orthonormalized().rotated(Vector3.UP, PI), rammed.global_transform * Vector3(0, 0.3, -7.0))
	buggy.settle()
	await ticks(5)
	WorldStimuli.reset()
	buggy.handbrake = false
	buggy.velocity = rammed.global_basis.z * 14.0
	var slowest := 99.0
	for i in 60:
		await get_tree().physics_frame
		if rammed.to_local(buggy.global_position).z < 1.0:
			slowest = minf(slowest, buggy.velocity.length())
	ok("a vehicle goes through one", rammed.broken and rammed.to_local(buggy.global_position).z > 1.0, rammed.to_local(buggy.global_position))
	ok("without stopping dead", slowest > 6.0, slowest)
	ok("and that is heard as well", heard(rammed.global_position, rammed) or WorldStimuli.count() > 0)
	n.blast(n.fences[7].aim_center() + Vector3(1, 0, 0), 4.0)
	ok("a fuel barrel's blast takes them down", n.fences[7].broken)


# Containers

func _check_containers() -> void:
	# The till on the same counter as a toolbox goes first until it is empty.
	for till in p.trading.registers:
		Ground.fill(p, till, 0.0)
	for kind: int in Searchable.Kind.values():
		var container: Searchable = n.containers.filter(func(one: Searchable) -> bool: return one.kind == kind and one.pad == &"main_street")[0]
		var title: String = Searchable.TITLES[kind]
		put(container.spot + Basis(Vector3.UP, container.yaw) * Vector3(0, 0.3, 1.2))
		await until(func() -> bool: return container.grounded, 5.0)
		await stand(container, 0.0, Searchable.SIZES[kind].z * 0.5 + 0.8)
		ok("a %s stands on something" % title, container.grounded and container.visible and not n.floor_under(container.position).is_empty())
		await turn_to(container)
		ok("%s: the key searches it" % title, n.offered() == "[%s] Search %s" % [p._key_name(), title], n.offered())
		ok("%s: it is shut" % title, container.swung() < 0.01)
		var before: int = p.loot.loose.size()
		await press()
		var fell: Array = p.loot.loose.slice(before)
		ok("%s: something drops out" % title, container.looted and fell.size() in range(1, 6), fell.size())
		await ticks(45)
		ok("%s: it stands open" % title, container.swung() > 1.5, container.swung())
		for pickup: Variant in fell:
			if not is_instance_valid(pickup):
				continue  # Walked over and taken already.
			var under := n.floor_under(n.to_local(pickup.global_position))
			ok("%s: the find lies on the floor" % title, not under.is_empty() and pickup.global_position.y - under["position"].y < 1.0, under.get("position"))
		ok("%s: an empty one offers nothing" % title, n.offered() == "", n.offered())
		before = p.loot.loose.size()
		await press()
		ok("%s: and gives nothing more" % title, not n.search(container) and p.loot.loose.size() <= before)
		await ticks(30)
		ok("%s: it is still open" % title, container.swung() > 1.5, container.swung())
	var kinds := {}
	for i in 60:
		for found in n.roll(i % 3 as Searchable.Kind):
			kinds[found[0]] = true
			if found[0] == Pickup.Kind.WEAPON and (found[1] == "" or found[2] < 0):
				ok("a weapon has a name and a rarity", false, found)
	ok("ammunition, medkits, armor and weapons turn up", kinds.size() == 4, kinds.keys())


# One key

func _check_priority() -> void:
	# A door, with one thing after another beside it that has the key first.
	put(town(-16.0, -43.6, 0.4))
	await until(func() -> bool: return not n.doors.is_empty(), 5.0)
	var door: Door = near(n.doors, town(-18.4, -43.6, 0.0))
	await stand(door, 0.0, 1.3)
	await look_for("] Open Door")
	ok("alone, the door has the key", n.offered().ends_with("] Open Door"), n.offered())
	n.tick(false, "E", true)
	ok("while something else wants it, the door does not", n.offered() == "" and door.state == Door.State.SHUT)
	n.tick(true, "E", true)
	ok("nor in the moment it lets go", door.state == Door.State.SHUT)
	var crate: Node3D = p.loot.crates[0]
	var crate_was := crate.global_transform
	var wreck: Dictionary = p.wrecks.wrecks[0]
	# A vehicle at the door.
	var buggy: Node3D = p.buggies["crossroads"]
	var parked := buggy.global_transform
	buggy.global_transform = Transform3D(door.global_basis.orthonormalized(), door.global_transform * Vector3(2.0, 0.2, 1.9))
	buggy.settle()
	await stand(door, 0.4, 1.5)
	await turn_to(buggy)
	ok("the vehicle beside the door has the key when it is aimed at", buggy.seat_in_reach(p.player) >= 0 and n.offered() == "", [buggy.seat_in_reach(p.player), n.offered()])
	await turn_to(door)
	ok("and the door when that is", buggy.seat_in_reach(p.player) < 0 and n.offered().ends_with("] Open Door"), [buggy.seat_in_reach(p.player), n.offered()])
	buggy.global_transform = parked
	buggy.settle()
	await ticks(5)
	# A loot crate, a wreck and the stash, each with one of ours set down beside it.
	var ours: Searchable = n.containers.filter(func(one: Searchable) -> bool: return not one.looted)[0]
	var home := ours.transform
	await _beside(ours, n.to_local(crate_was.origin), Vector3(0, 0, 1.2), "a loot crate", func() -> String: return p.loot.hud.offered(), crate)
	ok("the crate stayed shut to ours", not ours.looted)
	await _beside(ours, wreck["spot"], Basis(Vector3.UP, wreck["yaw"]) * Vector3(0, 0, 1.7), "a junk wreck", func() -> String: return p.wrecks.offered(), wreck["node"])
	var both := ours.looted
	await turn_to(wreck["node"])
	await press()
	ok("one press searches the wreck and leaves the locker", wreck["searched"] and not ours.looted and not both)
	ours.transform = home


## Set ours down next to something else that has a use for the key, stand between them, and turn to each.
func _beside(ours: Searchable, at: Vector3, off: Vector3, title: String, theirs: Callable, their: Node3D) -> void:
	put(at + off + Vector3.UP * 0.3)
	await ticks(20)
	ours.transform = Transform3D(Basis.IDENTITY, n.to_local(p.player.global_position) + off.normalized() * 1.3)
	ours.grounded = true
	ours.visible = true
	n._hand[2].forget()  # It was moved by hand.
	await ticks(10)
	await turn_to(their)
	ok("%s has the key when it is aimed at, with a locker right behind" % title, theirs.call() != "" and n.offered() == "", [theirs.call(), n.offered()])
	await turn_to(ours)
	ok("and the locker has it when that is", n.offered() != "" and theirs.call() == "", [theirs.call(), n.offered()])
