extends Node3D
## Raises the enterable two-storey town buildings, the storm-drain grates and the
## distance LOD streamer, and furnishes those buildings and the open shells of the kits: the
## gas stations, the diner and the warehouses. This node lies over the zone, so a place in
## here is a place in world metres.
##
## It looks after all of it: the key, what is found, which lights may shine, and what a blow
## overhead meets. Doors and glass of the kits belong to no_fake_props.gd, which also makes
## the noise and the splinters for the ones in here.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Sites := preload("res://scripts/world_gen/poi_interiors/poi_interior_sites.gd")
const Building := preload("res://scripts/world_gen/poi_interiors/multi_story_building.gd")
const Drains := preload("res://scripts/world_gen/poi_interiors/storm_drain_grates.gd")
const Lod := preload("res://scripts/world_gen/poi_interiors/world_lod_streamer.gd")
const Door := preload("res://scripts/world_gen/no_fake_props/hinged_door.gd")
const Room := preload("res://scripts/world_gen/poi_interiors/poi_room.gd")
const Plans := preload("res://scripts/world_gen/poi_interiors/room_plans.gd")
const Loot := preload("res://scripts/world_gen/poi_interiors/interior_loot.gd")
const Switch := preload("res://scripts/world_gen/poi_interiors/light_switch.gd")
const Ladder := preload("res://scripts/world_gen/climbable_ladder.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const LootCrates := preload("res://scripts/world_gen/world_loot_crates.gd")

const PowerFeed := preload("res://scripts/world_gen/poi_power_feed.gd")
const NearBy := preload("res://scripts/world_gen/near_by.gd")

const SEARCH_REACH := 2.1
const STREAM_EVERY := 0.2
const NEAR := 38.0  # The department store is 58 metres long. From the middle of a place: nothing in it is in reach from further off.
## What stands in an open shell of the kits is put away from this far off, and back once nearer than
## the other. Nothing of it but the boards over the openings can be made out from outside by then.
const ROOM_GONE := 90.0
const ROOM_BACK := 78.0
const FAR_TURNS := 5  # Rooms too far off to shine hear of their power in turns, a fifth of them at a time.
const LIVE := 130.0  # Rooms further off than this tell nobody of their light.
## Real lights inside, all places together. The rest of the lit ones only look it.
const REAL_LIGHTS := 5
const SHINE_FULL := 20.0
const SHINE_END := 34.0
const MEND_EVERY := 1.0
## A swing with the eyes raised this far reaches a ceiling this high over the feet.
const LOOK_UP := 0.35
const OVERHEAD := 3.45
const OVERHEAD_WIDE := 1.5

var buildings: Array[Building] = []
## Every furnished inside: one for each building, and one for each shell of the kits.
var rooms: Array[Room] = []
var drains: Drains
var lod: Lod
var hud: LootHud
var loot: LootCrates

var _zone: Node3D
var _player: CharacterBody3D
var _offered: Node3D
var _stream_wait := 0.0
var _mend_wait := 0.0
var _no_fake: Node3D
var dice := RandomNumberGenerator.new()
var _feed: PowerFeed
var _was_busy := false
var _away: Dictionary[Room, bool] = {}
var _live_rooms := NearBy.new(LIVE)
var _near_rooms := NearBy.new(NEAR)
var _near_buildings := NearBy.new(NEAR)
var _dark_rooms: Dictionary[Room, bool] = {}  # Too far off to shine, and told so.
var _far_turn := 0


static func boot(zone: Node3D, player: CharacterBody3D, crates: LootCrates) -> Node3D:
	var made := new()
	made.setup(zone, player, crates)
	return made


func setup(zone: Node3D, player: CharacterBody3D, crates: LootCrates) -> void:
	name = "PoiInteriors"
	_zone = zone
	_player = player
	loot = crates
	dice.randomize()


func _ready() -> void:
	if _zone:
		global_transform = _zone.global_transform
	hud = LootHud.new()
	add_child(hud)
	hud.name = "InteriorHud"
	lod = Lod.new()
	lod.setup(_player)
	add_child(lod)
	_raise_buildings()
	drains = Drains.new()
	add_child(drains)
	drains.build(lod)
	_raise_shells()
	_no_fake = get_parent().get("no_fake")
	for building in buildings:
		lod.watch_building(building)
		for pane in building.panes:
			pane.shattered.connect(_on_pane_shattered)
		for door in building.doors:
			_wire_door(door)
	for room in rooms:
		_wire_room(room)
		# The sun does not shine in here, so nothing inside throws a shadow of it.
		for piece: GeometryInstance3D in room.find_children("*", "GeometryInstance3D", true, false):
			if not room.barriers.any(func(board: Node3D) -> bool: return board.is_ancestor_of(piece)):
				piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _no_fake:
		_no_fake.rival = _rival
	var gens: Variant = get_parent().get("poi_gens")
	if gens:
		_feed = gens.feed
		_feed.flooded.connect(_on_flooded)
	if _player.has_signal(&"net_swing"):
		_player.net_swing.connect(_on_swing)
	if lod and _player:
		lod.stream(_player.global_position)
		_put_away_rooms()


func _wire_door(door: Door) -> void:
	door.opened.connect(func(which: Door) -> void:
		WorldStimuli.sound(WorldStimuli.Kind.TOOLS, which.aim_center(), 10.0, which)
		_play("door_open", which.aim_center()))
	door.shut.connect(func(which: Door) -> void: _play("door_shut", which.aim_center()))
	if _no_fake:
		door.bashed.connect(_no_fake._on_door_bashed)
		door.burst.connect(_no_fake._on_door_burst)


func _wire_room(room: Room) -> void:
	for circuit in room.circuits:
		circuit.flipped.connect(func(_on: bool) -> void: _play("switch", _player.global_position + Vector3.UP * 1.3))
		for fixture in circuit.fixtures:
			fixture.burst.connect(func(_which: Room.Fixture, at: Vector3) -> void: _play("bulb", at))
	if _no_fake == null:
		return
	for barrier in room.barriers:
		barrier.knocked.connect(func(_which: Node3D, at: Vector3) -> void: _play("knock", at))
		barrier.splintered.connect(_no_fake._on_fence_splintered)


func _play(cue: String, at: Vector3) -> void:
	if _no_fake:
		_no_fake._play(cue, at)


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()
	for building in buildings:
		building.force_update_transform()
	for room in rooms:
		room.settle()
	if drains:
		drains.force_update_transform()


func _process(delta: float) -> void:
	_stream_wait -= delta
	if _stream_wait <= 0.0 and lod and _player:
		_stream_wait = STREAM_EVERY
		lod.stream(_player.global_position)
		_put_away_rooms()
		_share_light()
	elif _player and _feed and (_feed.busy() or _was_busy):
		_share_light()
	_was_busy = _feed != null and _feed.busy()


## The rooms of the two-storey buildings go with their other insides, see world_lod_streamer.gd.
func _put_away_rooms() -> void:
	for room in rooms:
		if room.get_parent() != self:
			continue
		var was: bool = _away.get(room, false)
		var gone := room.global_position.distance_to(_player.global_position) > (ROOM_BACK if was else ROOM_GONE)
		if gone == was:
			continue
		_away[room] = gone
		for part in room.get_children():
			if part is Node3D and part is not Room.Barrier:
				(part as Node3D).visible = not gone


## The main breaker was thrown home. Whatever the wall switches said, the place lights up.
func _on_flooded(id: StringName) -> void:
	for room in rooms:
		if room.pad == id:
			for circuit in room.circuits:
				circuit.on = true
				circuit.refresh()


func _physics_process(delta: float) -> void:
	if _player == null:
		return
	for room: Room in _live_rooms.of(rooms, _player.global_position):
		if room.global_position.distance_to(_player.global_position) < LIVE:
			for circuit in room.circuits:
				circuit.tick(delta)
	_mend_wait -= delta
	if _mend_wait <= 0.0:
		_mend_wait = MEND_EVERY
		_mend(MEND_EVERY)


## Let the nearest few lit lights shine for real, less and less with distance, so that none is
## ever seen to go out.
func _share_light() -> void:
	var here := _player.global_position
	var lit: Array[Array] = []
	_far_turn = (_far_turn + 1) % FAR_TURNS
	for i in rooms.size():
		var room := rooms[i]
		var near := room.global_position.distance_to(here) < SHINE_END + NEAR
		if not near and _dark_rooms.has(room) and i % FAR_TURNS != _far_turn:
			continue
		if near:
			_dark_rooms.erase(room)
		else:
			_dark_rooms[room] = true
		var fed := _has_power(room)
		for circuit in room.circuits:
			circuit.set_powered(fed)
			for fixture in circuit.fixtures:
				if _feed:
					fixture.feed(_feed.share(room.pad, fixture.get_index() + circuit.get_index() * 7))
				var gap := fixture.global_position.distance_to(here) if near and fixture.lit else INF
				if gap < SHINE_END:
					lit.append([gap, fixture])
				else:
					fixture.shine(0.0)
	lit.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in lit.size():
		lit[i][1].shine(1.0 - smoothstep(SHINE_FULL, SHINE_END, lit[i][0]) if i < REAL_LIGHTS else 0.0)


## A town whose power is out has none in here either, as with its other lamps.
func _has_power(room: Room) -> bool:
	if _feed and not _feed.live(room.pad):
		return false
	if _feed and _feed.backed(room.pad):
		return true
	var lamps: Variant = get_parent().get("night_lights")
	return lamps == null or lamps._is_fed(room.global_position)


## What was broken is put back after a while, and only while nobody is near to see it.
func _mend(step: float) -> void:
	if _no_fake == null:
		return
	for room in rooms:
		for list: Array in [room.barriers, room.fixtures()]:
			for thing: Node3D in list:
				if thing.broken:
					_wear_on(thing, step)
		for circuit in room.circuits:
			circuit.settle()
	for building in buildings:
		for pane in building.panes:
			if pane.broken:
				_wear_on(pane, step)
		for door in building.doors:
			if door.state == Door.State.BROKEN:
				_wear_on(door, step)


func _wear_on(thing: Node3D, step: float) -> void:
	thing.left -= step
	if thing.left <= 0.0:
		if _no_fake._nobody_near(thing.global_position):
			thing.mend()
		else:
			thing.left = 5.0


## A ceiling is over the reach of what a level swing meets, so a blow with the eyes raised looks
## for a light up there by itself.
func _on_swing() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or -camera.global_basis.z.y < LOOK_UP:
		return
	var feet := _player.global_position
	for room in rooms:
		if room.global_position.distance_to(feet) > NEAR:
			continue
		for fixture in room.fixtures():
			var gap := fixture.aim_center() - feet
			if not fixture.broken and gap.y > 1.0 and gap.y < OVERHEAD and Vector2(gap.x, gap.z).length() < OVERHEAD_WIDE:
				fixture.strike(fixture.aim_center(), Vector3.UP, 1.0, &"melee")
				return


## Every frame. `free` says that nothing else wants the key just now.
func tick(free: bool, key: String, pressed: bool) -> void:
	if _player and _player.traversal:
		hud.offer(_jump_name(), "Let Go")
		return
	var target := _in_reach() if free else null
	if target == null:
		if free:
			for building in buildings:
				if building.ladder and building.ladder.try_walk_up(_player):
					hud.offer(_jump_name(), "Let Go")
					_offered = building.ladder
					return
		hud.offer("", "")
		_offered = null
		return
	hud.offer(key, words_for(target))
	if target is Ladder and (target as Ladder).try_walk_up(_player):
		hud.offer(_jump_name(), "Let Go")
		_offered = target
		return
	if pressed and target == _offered:
		use(target)
		hud.offer("", "")
		_offered = null
		return
	_offered = target


func offered() -> String:
	return hud.offered() if hud else ""


func words_for(target: Node3D) -> String:
	if target is Door:
		return "Close Door" if target.state == Door.State.OPEN else "Open Door"
	if target is Room.Box:
		return "Search " + (target as Room.Box).title()
	if target is Ladder:
		return (target as Ladder).title()
	if target is Switch:
		return (target as Switch).words()
	if drains:
		return drains.words_for(target as StaticBody3D)
	return "Use"


func use(target: Node3D) -> void:
	if target is Door:
		if target.state == Door.State.OPEN:
			if _no_fake == null or not _no_fake._someone_under(target):
				target.close()
		else:
			target.open(_player.global_position)
	elif target is Room.Box:
		search(target as Room.Box)
	elif target is Ladder:
		(target as Ladder).attach(_player)
	elif target is Switch:
		(target as Switch).flip()
	elif drains:
		drains.use(target as StaticBody3D)


func building_named(title: String) -> Building:
	for building in buildings:
		if building.title == title:
			return building
	return buildings[0] if not buildings.is_empty() else null


func _raise_buildings() -> void:
	for row in Sites.BUILDINGS:
		var building := Building.new()
		var at: Vector3 = Places.stand([row[0], row[1], row[2]])
		building.setup(row[0], at, deg_to_rad(row[3]), row[4], row[5], row[6], row[7])
		add_child(building)
		buildings.append(building)
		rooms.append(building.room)


## The gas stations, the diner and the warehouses. Their walls come and go with the distance,
## so what is inside them stands by the numbers and not by what is under it.
func _raise_shells() -> void:
	for row in Plans.shells():
		var ground: Dictionary = Places.field().poi(row[0])
		var room := Room.new()
		room.setup(row[5], row[0])
		var foot: float = Places.QUAY_TOP + 1.0 if is_nan(row[4]) else float(ground["height"]) + float(row[4])
		room.position = Vector3(ground["x"] + row[1], foot, ground["z"] + row[2])
		room.rotation.y = deg_to_rad(row[3])
		add_child(room)
		rooms.append(room)
		var fake: Variant = get_parent().get("no_fake")
		if fake:
			for circuit in room.circuits:
				circuit.watch([fake.panes, fake.doors, fake.boarded])


## A charge took a piece this wide out of an inside wall.
func wall_opened(at: Vector3, wide: float) -> void:
	for tick in 2:  # What is left of the wall has to be standing again.
		await get_tree().physics_frame
	for room in rooms:
		if room.global_position.distance_to(at) < NEAR:
			room.let_down(at, wide)


## Everything there is to search in here.
func boxes() -> Array[Room.Box]:
	var all: Array[Room.Box] = []
	for room in rooms:
		all.append_array(room.boxes)
	return all


func _in_reach() -> Node3D:
	if _player == null:
		return null
	var ahead := Basis(Vector3.UP, float(_player.look_yaw)) * Vector3.FORWARD
	return _best(_player.global_position, ahead)[0]


## For no_fake_props.gd, which is asked first and has doors right beside the switches in here.
func _rival(at: Vector3, ahead: Vector3) -> float:
	return _best(at, ahead)[1]


## [thing, score]: what the key is for here, and how well it suits. Less is better.
func _best(at: Vector3, ahead: Vector3) -> Array:
	var best: Node3D = null
	var best_score := INF
	for building: Building in _near_buildings.of(buildings, at):
		if building.global_position.distance_to(at) > NEAR:
			continue
		for door in building.doors:
			if door.state == Door.State.BROKEN or door.is_moving():
				continue
			var gap := door.gap_to(at)
			if gap > Door.REACH or (door.state == Door.State.OPEN and door.is_under(at)):
				continue
			var score := gap - _facing(ahead, at, door.global_position)
			if score < best_score:
				best_score = score
				best = door
		if building.ladder:
			var gap := building.ladder.gap_to(_player)
			if gap < best_score:
				best_score = gap
				best = building.ladder
	for room: Room in _near_rooms.of(rooms, at):
		if room.global_position.distance_to(at) > NEAR:
			continue
		for box in room.boxes:
			if box.looted or absf(box.global_position.y - at.y) > 1.8:
				continue
			var gap := _flat_gap(box.global_position, at)
			var score := gap - _facing(ahead, at, box.global_position)
			if gap < SEARCH_REACH and score < best_score and _in_sight(room.global_transform * box.mouth(), box):
				best_score = score
				best = box
		for circuit in room.circuits:
			for switch in circuit.switches:
				if absf(switch.global_position.y - at.y - 1.2) > 1.2:
					continue
				var gap := _flat_gap(switch.global_position, at)
				var score := gap - _facing(ahead, at, switch.global_position)
				if gap < Switch.REACH and score < best_score and _in_sight(switch.global_transform * Vector3(0, 0, 0.12)):
					best_score = score
					best = switch
	if drains:
		var drain := drains.nearest(at)
		if drain:
			var score := _flat_gap(drain.global_position, at) - _facing(ahead, at, drain.global_position)
			if score < best_score:
				best_score = score
				best = drain
	return [best, best_score]


static func _flat_gap(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Not through a wall. People in the way do not hide it.
func _in_sight(spot: Vector3, but: CollisionObject3D = null) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(_player.global_position + Vector3.UP * 1.5, spot, 1)
	var skip: Array[RID] = [_player.get_rid()]
	if but:
		skip.append(but.get_rid())
	ray.exclude = skip
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or hit["collider"] is not StaticBody3D


## Open it for good and hand over what is in it. False if it was empty.
func search(box: Room.Box) -> bool:
	if not box.search():
		return false
	_play(box.cue(), box.global_position + Vector3.UP * 0.6)
	Loot.give(Loot.roll(box.style, dice), get_parent(), _player, _drop_gun.bind(box))
	return true


## On the floor in front, to be picked up or left like any other.
func _drop_gun(box: Room.Box) -> void:
	if loot == null:
		return
	var atmosphere: Variant = _zone.get("atmosphere") if _zone else null
	var gun := Loot.pick_gun(_player, dice, atmosphere != null and atmosphere.is_night(), to_local(box.global_position))
	loot.drop_weapon(to_local(box.global_transform * Vector3(0, 0, box.size_of().z * 0.5 + 0.7)), gun[0], gun[1])


func _on_pane_shattered(pane: StaticBody3D, at: Vector3, way: Vector3) -> void:
	if _no_fake:
		_no_fake._on_pane_shattered(pane, at, way)
	else:
		WorldStimuli.crash(at, 38.0, pane)


static func _facing(ahead: Vector3, from: Vector3, to: Vector3) -> float:
	var way := (to - from).slide(Vector3.UP)
	return ahead.dot(way.normalized()) if way.length() > 0.1 else 0.0


static func _jump_name() -> String:
	if not Input.get_connected_joypads().is_empty():
		return Settings.pad_binding_label("jump", Settings.values)
	return Settings.binding_label("jump", Settings.values)
