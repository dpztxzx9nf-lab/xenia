extends Node3D
## Raises the enterable two-storey town buildings, the storm-drain grates and the
## distance LOD streamer. This node lies over the zone, so a place in here is a place
## in world metres.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Sites := preload("res://scripts/world_gen/poi_interiors/poi_interior_sites.gd")
const Building := preload("res://scripts/world_gen/poi_interiors/multi_story_building.gd")
const Drains := preload("res://scripts/world_gen/poi_interiors/storm_drain_grates.gd")
const Lod := preload("res://scripts/world_gen/poi_interiors/world_lod_streamer.gd")
const Door := preload("res://scripts/world_gen/no_fake_props/hinged_door.gd")
const Searchable := preload("res://scripts/world_gen/no_fake_props/loot_container.gd")
const Ladder := preload("res://scripts/world_gen/climbable_ladder.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const LootCrates := preload("res://scripts/world_gen/world_loot_crates.gd")

const SEARCH_REACH := 2.1
const STREAM_EVERY := 0.2

var buildings: Array[Building] = []
var drains: Drains
var lod: Lod
var hud: LootHud
var loot: LootCrates

var _zone: Node3D
var _player: CharacterBody3D
var _offered: Node3D
var _stream_wait := 0.0
var dice := RandomNumberGenerator.new()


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
	for building in buildings:
		lod.watch_building(building)
		for pane in building.panes:
			pane.shattered.connect(_on_pane_shattered)
		for door in building.doors:
			door.opened.connect(func(which: Door) -> void: WorldStimuli.sound(WorldStimuli.Kind.TOOLS, which.aim_center(), 10.0, which))
	if lod and _player:
		lod.stream(_player.global_position)


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()
	for building in buildings:
		building.force_update_transform()
	if drains:
		drains.force_update_transform()


func _process(delta: float) -> void:
	_stream_wait -= delta
	if _stream_wait <= 0.0 and lod and _player:
		_stream_wait = STREAM_EVERY
		lod.stream(_player.global_position)


## Every frame. `free` says that nothing else wants the key just now.
func tick(free: bool, key: String, pressed: bool) -> void:
	if _player and _player.traversal:
		hud.offer(_jump_name(), "Let Go")
		return
	var target := _in_reach() if free else null
	if target == null:
		hud.offer("", "")
		_offered = null
		return
	hud.offer(key, words_for(target))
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
	if target is Searchable:
		return "Search " + (target as Searchable).title()
	if target is Ladder:
		return (target as Ladder).title()
	if target.has_method("flip"):
		return "Turn Light Off" if target.get("on") else "Turn Light On"
	if drains:
		return drains.words_for(target as StaticBody3D)
	return "Use"


func use(target: Node3D) -> void:
	if target is Door:
		if target.state == Door.State.OPEN:
			target.close()
		else:
			target.open(_player.global_position)
	elif target is Searchable:
		_search(target as Searchable)
	elif target is Ladder:
		(target as Ladder).attach(_player)
	elif target.has_method("flip"):
		target.flip()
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
		building.setup(row[0], at, deg_to_rad(row[3]), row[4], row[5], row[6])
		add_child(building)
		buildings.append(building)


func _in_reach() -> Node3D:
	if _player == null:
		return null
	var at := _player.global_position
	var ahead := Basis(Vector3.UP, float(_player.look_yaw)) * Vector3.FORWARD
	var best: Node3D = null
	var best_score := INF
	for building in buildings:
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
		for box in building.containers:
			if box.looted or not box.grounded:
				continue
			var out: Vector3 = box.global_position - at
			if absf(out.y) > 1.8:
				continue
			var gap := Vector2(out.x, out.z).length()
			var score := gap - _facing(ahead, at, box.global_position)
			if gap < SEARCH_REACH and score < best_score:
				best_score = score
				best = box
		for lamp in building.lights:
			if lamp.get("broken"):
				continue
			var gap: float = lamp.gap_to(at)
			if gap == INF:
				continue
			var score := gap - _facing(ahead, at, lamp.global_position)
			if score < best_score:
				best_score = score
				best = lamp
		if building.ladder:
			var gap := building.ladder.gap_to(_player)
			if gap < best_score:
				best_score = gap
				best = building.ladder
	if drains:
		var drain := drains.nearest(at)
		if drain:
			var gap := Vector2(drain.global_position.x - at.x, drain.global_position.z - at.z).length()
			var score := gap - _facing(ahead, at, drain.global_position)
			if score < best_score:
				best = drain
	return best


func _search(box: Searchable) -> void:
	if not box.search():
		return
	hud.toast("Searched %s" % box.title(), Color("9AA7B8"))
	if loot == null:
		return
	var pickup := Pickup.new()
	loot.add_child(pickup)
	var mouth: Vector3 = box.to_global(Searchable.MOUTHS[box.kind])
	var lands: Vector3 = box.global_position + box.global_basis.z * 0.8
	pickup.setup(Pickup.Kind.AMMO, "", mouth, lands + Vector3.UP * Pickup.HOVER, Pickup.HOVER, box.yaw, -1)
	loot.loose.append(pickup)


func _on_pane_shattered(pane: StaticBody3D, at: Vector3, _way: Vector3) -> void:
	WorldStimuli.crash(at, 38.0, pane)


static func _facing(ahead: Vector3, from: Vector3, to: Vector3) -> float:
	var way := (to - from).slide(Vector3.UP)
	return ahead.dot(way.normalized()) if way.length() > 0.1 else 0.0


static func _jump_name() -> String:
	if not Input.get_connected_joypads().is_empty():
		return Settings.pad_binding_label("jump", Settings.values)
	return Settings.binding_label("jump", Settings.values)
