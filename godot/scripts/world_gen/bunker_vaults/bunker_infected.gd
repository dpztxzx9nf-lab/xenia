extends RefCounted
## The infected of the bunkers: the sleepers down in the dark, those the alarm calls in from
## above, and the way each of them finds down the stairs and up again.
##
## Used only by whichever side runs the zombies: the keeper's open_world.gd or
## dedicated_server.gd. Both make them, count them and send them round as any other.

const Sites := preload("res://scripts/world_gen/bunker_vaults/bunker_sites.gd")
const Rules := preload("res://scripts/world_gen/bunker_vaults/bunker_rules.gd")
const Build := preload("res://scripts/world_gen/bunker_vaults/bunker_build.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Variants := preload("res://scripts/zombie_variants.gd")

const MOST := 34  # As MAX_ACTIVE in both games.
const RISE_AT := 75.0
const RETIRE_AT := 170.0
const WAVES: Array[float] = [2.0, 9.0, 16.0, 23.0]  # Seconds into a breach.
const WAVE_SIZE := 3
const WAVE_FROM := Vector2(18.0, 28.0)
const THINK_EVERY := 0.2

## Where they lie, on the floor of a bunker's own space: [x, z, yaw degrees].
const BEDS: Array[Array] = [
	[-1.05, 18.6, 10.0], [3.0, 17.4, 200.0], [0.95, 24.4, 95.0],
	[-3.7, 28.9, 40.0], [3.5, 33.0, 160.0], [-3.4, 32.6, 250.0],
]

var host: Node
var zone: Node3D
var rules: Rules
## Makes one: (spot in the scene, kind, state, yaw, pack) -> the zombie.
var make: Callable

var sleepers: Array[Dictionary] = []  # For each bunker, id -> zombie.
var _packs: PackedInt32Array = []
var _nav := RID()
var _regions: Array[RID] = []
var _mesh: NavigationMesh
var _waves: PackedInt32Array = []
var _due: PackedInt32Array = []
var _wait := 0.0
var _led: Dictionary = {}  # Those that follow the bunker's own paths, by id.


func setup(owner: Node, live_zone: Node3D, the_rules: Rules, maker: Callable) -> void:
	host = owner
	zone = live_zone
	rules = the_rules
	make = maker
	var packs := Places.packs()
	for i in Sites.SITES.size():
		sleepers.append({})
		_waves.append(0)
		_due.append(0)
		var top := Sites.frame_of(i).origin
		var best := 0
		# A zombie always belongs to a pack. These join the nearest one.
		for k in Places.PACKS.size():
			if Vector2(packs[k][0] - top.x, packs[k][2] - top.z).length() < Vector2(packs[best][0] - top.x, packs[best][2] - top.z).length():
				best = k
		_packs.append(best)
	_mesh = Build.walkways()
	_nav = NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(_nav, _mesh.cell_size)
	NavigationServer3D.map_set_cell_height(_nav, _mesh.cell_height)
	NavigationServer3D.map_set_active(_nav, true)
	for i in Sites.SITES.size():
		var region := NavigationServer3D.region_create()
		NavigationServer3D.region_set_navigation_mesh(region, _mesh)
		NavigationServer3D.region_set_map(region, _nav)
		_regions.append(region)
	moved()


func clear() -> void:
	for region in _regions:
		NavigationServer3D.free_rid(region)
	_regions.clear()
	if _nav.is_valid():
		NavigationServer3D.free_rid(_nav)
		_nav = RID()


## The world has been moved to keep the player near its origin.
func moved() -> void:
	for i in _regions.size():
		NavigationServer3D.region_set_transform(_regions[i], zone.global_transform * Sites.frame_of(i))


func nav_map() -> RID:
	return _nav


## Somebody else runs the world now.
func forget() -> void:
	for held in sleepers:
		held.clear()
	_led.clear()
	_waves.fill(0)
	_due.fill(0)


## Take over those that already lie in the bunkers from whoever ran the world before.
func adopt() -> void:
	forget()
	for id: int in host._zombies:
		var zombie: CharacterBody3D = host._zombies[id]
		var i := Sites.inside(zone.to_local(zombie.global_position))
		if i >= 0:
			_keep(i, id, zombie)


func _keep(i: int, id: int, zombie: CharacterBody3D) -> void:
	sleepers[i][id] = zombie
	zombie.home = zone.to_global(Sites.frame_of(i) * Vector3(0, -Sites.DEPTH, 25.0))
	zombie.home_range = 4.0


func tick(delta: float, bodies: Array[Node3D]) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = THINK_EVERY
	for i in sleepers.size():
		_tend(i, bodies)
	for i in sleepers.size():
		_call_in(i, bodies.size())
	_lead()


# Sleepers

func _tend(i: int, bodies: Array[Node3D]) -> void:
	var middle: Vector3 = zone.to_global(Sites.frame_of(i) * Sites.MIDDLE)
	var gap := INF
	for body in bodies:
		gap = minf(gap, body.global_position.distance_to(middle))
	var held := sleepers[i]
	for id: int in held.keys():
		if host._zombies.has(id):
			if gap > RETIRE_AT:
				var gone: Node = host._zombies[id]
				host._zombies.erase(id)
				host._packs[_packs[i]]["left"] = maxi(0, int(host._packs[_packs[i]]["left"]) - 1)
				gone.remove_from_group("zombies")
				gone.queue_free()
				held.erase(id)
			continue
		# Shot, or only put away with its pack? The dead are counted off, the others return.
		var body: Variant = held[id]
		if is_instance_valid(body) and body.dead:
			rules.rows[i]["infected"] = maxi(0, int(rules.rows[i]["infected"]) - 1)
		held.erase(id)
	if gap < RISE_AT and int(rules.rows[i]["phase"]) < Rules.Phase.OPEN and held.size() < int(rules.rows[i]["infected"]) and host._zombies.size() < MOST:
		_lay_down(i)


# One at a time, so that nobody sees a slow frame.
func _lay_down(i: int) -> void:
	var frame: Transform3D = zone.global_transform * Sites.frame_of(i)
	for bed in BEDS:
		var spot := frame * Vector3(bed[0], -Sites.DEPTH + 0.03, bed[1])
		if sleepers[i].values().any(func(other: Variant) -> bool: return is_instance_valid(other) and other.global_position.distance_to(spot) < 1.2):
			continue
		var zombie: CharacterBody3D = make.call(spot, Zombie.Kind.WALKER, Variants.first_state(Variants.LURKER), frame.basis.get_euler().y + deg_to_rad(bed[2]), _packs[i])
		host._packs[_packs[i]]["left"] += 1
		_keep(i, zombie.arena_id, zombie)
		return


# The alarm

## How far into its breach a bunker is has to be told to those above.
func _call_in(i: int, people: int) -> void:
	var row := rules.rows[i]
	if row["phase"] != Rules.Phase.BREACHING:
		_waves[i] = 0
		_due[i] = 0
		return
	var into := rules.breach_time - float(row["left"])
	var pace := rules.breach_time / Rules.BREACH
	while _waves[i] < WAVES.size() and into >= WAVES[_waves[i]] * pace:
		_waves[i] += 1
		_due[i] += WAVE_SIZE + maxi(0, people - 1)
	if _due[i] > 0 and host._zombies.size() < MOST:
		_due[i] -= 1
		_come_running(i, _due[i] % 3 == 0)


func _come_running(i: int, fast: bool) -> void:
	var frame := Sites.frame_of(i)
	var space := host.get_viewport().find_world_3d().direct_space_state
	for attempt in 10:
		var way := Vector2.from_angle(randf() * TAU) * randf_range(WAVE_FROM.x, WAVE_FROM.y)
		var spot := frame * Vector3(way.x, 0, way.y)
		spot.y = Places.height_at(spot.x, spot.z)
		var at := zone.to_global(spot)
		if not zone.is_solid(spot.x, spot.z) or zone.in_camp(at):
			continue
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 25.0, at + Vector3.DOWN * 3.0, 1))
		# Open ground only, not a roof, a car or somebody's head.
		if hit.is_empty() or absf(hit["position"].y - at.y) > 0.3 or hit["collider"] is not StaticBody3D:
			continue
		var zombie: CharacterBody3D = make.call(hit["position"] + Vector3.UP * 0.05, Zombie.Kind.RUNNER if fast else Zombie.Kind.WALKER, 0, randf() * TAU, _packs[i])
		host._packs[_packs[i]]["left"] += 1
		zombie._lure = zone.to_global(frame * (Rules.PANEL * Vector3(1, 0, 1) + Vector3(0, -Sites.DEPTH, -1.0)))
		zombie._lure_left = Zombie.LURE_KEEP
		return


# The way down

## Anyone who is in a bunker, or after something in one, keeps to its floors and its stairs.
## Everybody else walks as they always do.
func _lead() -> void:
	for id: int in _led.keys():
		if not host._zombies.has(id):
			_led.erase(id)
	for id: int in host._zombies:
		var zombie: CharacterBody3D = host._zombies[id]
		var goal := Vector3.INF
		if zombie._lure_left > 0.0:
			goal = zombie._lure
		elif is_instance_valid(zombie.player):
			goal = zombie.player.global_position
		var guided: bool = not zombie.asleep and (_below(zombie.global_position) or goal.is_finite() and _below(goal))
		if guided == _led.has(id):
			continue
		zombie.nav_map = _nav if guided else zone.nav_map
		zombie._path = PackedVector3Array()
		zombie._path_at = 0
		zombie._path_t = 0.0
		if guided:
			zombie.nav_area = Rect2()
			_led[id] = true
		else:
			_led.erase(id)


func _below(at: Vector3) -> bool:
	return Sites.inside(zone.to_local(at)) >= 0
