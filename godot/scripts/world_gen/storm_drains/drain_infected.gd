extends RefCounted
## The infected under the ground: people of ordinary size who stand in the dark stretches
## until a light, a noise or somebody close by stirs them.
##
## Used only by whichever side runs the zombies: the keeper's open_world.gd or
## dedicated_server.gd. Both make them, count them and send them round as any other.

const Sites := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const Flood := preload("res://scripts/world_gen/storm_drains/flood.gd")
const Plan := preload("res://scripts/world_gen/storm_drains/drain_plan.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Variants := preload("res://scripts/zombie_variants.gd")

const MOST := 34  # As MAX_ACTIVE in both games.
const THINK_EVERY := 0.2
const RISE_AT := 80.0
const TOO_NEAR := 12.0  # Nobody sees one appear.
const RETIRE_AFTER := 8.0  # Seconds without anyone down here.
## A flood washes those who stand here out of the nearest mouth, if anybody is about to see them come.
const WASHED_AT := 0.8  # Metres over the walkways.
const SEEN_FROM := 140.0
const AT_MOUTH := 3  # As many as that at one mouth,
const APART := 1.3
const NOT_BESIDE := 9.0  # and none of them right beside somebody.
const RETURN_AFTER := 300.0  # Until somebody else stands where one was killed.

var host: Node
var zone: Node3D
## Makes one: (spot in the scene, kind, state, yaw, pack) -> the zombie.
var make: Callable
## Post -> the zombie that stands or stood there.
var held: Dictionary[int, Node] = {}
## Post -> seconds until it is taken again.
var rest: Dictionary[int, float] = {}

var _ids: Dictionary[int, int] = {}
var _packs := PackedInt32Array()  # Which pack each post belongs to.
var _nav := RID()
var _regions: Dictionary[StringName, RID] = {}
var washed_out := 0
var _outside: Dictionary[int, Node] = {}  # Post -> whoever a flood washed out of it, while they are up.
var _washed: Dictionary[StringName, Dictionary] = {}  # Flooded area -> mouth -> how many have come out of it.
var _by_mouth: Dictionary[int, Array] = {}
var _wait := 0.0
var _empty_for := 0.0


func setup(owner: Node, live_zone: Node3D, maker: Callable) -> void:
	host = owner
	zone = live_zone
	make = maker
	# A zombie always belongs to a pack. These join the nearest one.
	var packs := Places.packs()
	for k in Plan.POSTS.size():
		var post := Sites.post_of(k).origin
		var best := 0
		for n in Places.PACKS.size():
			if _gap(packs[n], post) < _gap(packs[best], post):
				best = n
		_packs.append(best)
	_nav = NavigationServer3D.map_create()
	for area in Sites.areas():
		var mesh := Sites.walkways(area)
		NavigationServer3D.map_set_cell_size(_nav, mesh.cell_size)
		NavigationServer3D.map_set_cell_height(_nav, mesh.cell_height)
		var region := NavigationServer3D.region_create()
		NavigationServer3D.region_set_navigation_mesh(region, mesh)
		NavigationServer3D.region_set_map(region, _nav)
		_regions[area] = region
	NavigationServer3D.map_set_active(_nav, true)
	moved()


static func _gap(pack: Array, post: Vector3) -> float:
	return Vector2(pack[0] - post.x, pack[2] - post.z).length()


func clear() -> void:
	for region: RID in _regions.values():
		NavigationServer3D.free_rid(region)
	_regions.clear()
	if _nav.is_valid():
		NavigationServer3D.free_rid(_nav)
		_nav = RID()


## The world has been moved to keep the player near its origin.
func moved() -> void:
	for area in _regions:
		NavigationServer3D.region_set_transform(_regions[area], zone.global_transform * Transform3D(Basis.IDENTITY, Sites.areas()[area]["origin"]))


func nav_map() -> RID:
	return _nav


## Somebody else runs the world now.
func forget() -> void:
	held.clear()
	_outside.clear()
	_ids.clear()


## Take over those that already stand here from whoever ran the world before.
func adopt() -> void:
	forget()
	for id: int in host._zombies:
		var zombie: CharacterBody3D = host._zombies[id]
		var spot: Vector3 = zone.to_local(zombie.global_position)
		if not Sites.inside(spot):
			continue
		var best := -1
		for k in Plan.POSTS.size():
			if not held.has(k) and (best < 0 or Sites.post_of(k).origin.distance_to(spot) < Sites.post_of(best).origin.distance_to(spot)):
				best = k
		if best >= 0:
			_keep(best, id, zombie)


func _keep(k: int, id: int, zombie: CharacterBody3D) -> void:
	held[k] = zombie
	_ids[k] = id
	zombie.home = zone.to_global(Sites.post_of(k).origin)
	zombie.home_range = 9.0
	zombie.nav_map = _nav
	zombie.nav_area = Rect2()


func tick(delta: float, bodies: Array[Node3D]) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = THINK_EVERY
	for k: int in rest.keys():
		rest[k] -= THINK_EVERY
		if rest[k] <= 0.0:
			rest.erase(k)
	for k: int in held.keys():
		if host._zombies.has(_ids[k]):
			continue
		# Shot, or only put away with its pack? The dead stay away for a while.
		var body: Variant = held[k]
		if is_instance_valid(body) and body.dead:
			rest[k] = RETURN_AFTER
		held.erase(k)
		_ids.erase(k)
	for k: int in _outside.keys():
		var out: Variant = _outside[k]
		if is_instance_valid(out) and not out.dead and host._zombies.get(out.arena_id) == out:
			continue
		if is_instance_valid(out) and out.dead:
			rest[k] = RETURN_AFTER
		_outside.erase(k)
	_wash(bodies)
	var below: Array[Vector3] = []
	for body in bodies:
		var spot: Vector3 = zone.to_local(body.global_position)
		if Sites.inside(spot):
			below.append(spot)
	if below.is_empty():
		_empty_for += THINK_EVERY
		if _empty_for >= RETIRE_AFTER:
			_retire()
		return
	_empty_for = 0.0
	# One at a time, so that nobody sees a slow frame.
	for k in Plan.POSTS.size():
		if held.has(k) or _outside.has(k) or rest.has(k) or host._zombies.size() >= MOST:
			continue
		if Flood.deep(_area_of(k)) > WASHED_AT * 0.5:
			continue
		var post := Sites.post_of(k)
		var gap := INF
		for spot in below:
			gap = minf(gap, post.origin.distance_to(spot))
		if gap > TOO_NEAR and gap < RISE_AT:
			var zombie: CharacterBody3D = make.call(zone.to_global(post.origin), Zombie.Kind.WALKER, Variants.first_state(Variants.LURKER), post.basis.get_euler().y, _packs[k])
			host._packs[_packs[k]]["left"] += 1
			_keep(k, zombie.arena_id, zombie)
			return


static func _area_of(k: int) -> StringName:
	return Sites.area_of(Plan.POSTS[k][0])


# The posts of a flooded area stay empty while the water is up. Whoever stood there comes out of
# the mouth nearest to them, one each time so that nobody sees a slow frame.
func _wash(bodies: Array[Node3D]) -> void:
	for area in Sites.areas():
		if not Sites.areas()[area]["wet"]:
			continue
		var over := Flood.deep(area)
		if over < WASHED_AT:
			if over < 0.0:
				_washed.erase(area)
			continue
		if not _washed.has(area):
			_washed[area] = {}
		if host._zombies.size() >= MOST:
			return
		for i: int in Sites.areas()[area]["ways"]:
			var way := Sites.ways()[i]
			if way["kind"] != &"mouth" or int(_washed[area].get(i, 0)) >= mini(AT_MOUTH, _posts_by(i).size()):
				continue
			var street: Transform3D = way["street"]
			var n := int(_washed[area].get(i, 0))
			var spot := street * Vector3((n - 1) * APART, 0.1, 1.5 + 0.8 * n)
			var gap := INF
			for body in bodies:
				gap = minf(gap, spot.distance_to(zone.to_local(body.global_position)))
			if gap > SEEN_FROM or gap < NOT_BESIDE:
				continue
			_washed[area][i] = n + 1
			var post: int = _posts_by(i)[n]
			if rest.has(post) or _outside.has(post):
				continue  # Nobody stands there now.
			if held.has(post):
				# Whoever is up already is the one who comes out, unless somebody has them in sight.
				var up: Node3D = held[post]
				if bodies.any(func(body: Node3D) -> bool: return body.global_position.distance_to(up.global_position) < 40.0):
					continue
				_put_away(post)
			spot.y = maxf(spot.y, Places.height_at(spot.x, spot.z) + 0.1)
			var pack := _packs[post]
			var zombie: CharacterBody3D = make.call(zone.to_global(spot), Zombie.Kind.WALKER, Variants.first_state(Variants.PLAIN), street.basis.get_euler().y, pack)
			host._packs[pack]["left"] += 1
			zombie.home = zone.to_global(spot)
			zombie.home_range = 25.0
			_outside[post] = zombie
			washed_out += 1
			return


## The posts that a flood empties through this mouth: those of its area it is the nearest one to.
func _posts_by(i: int) -> Array:
	if not _by_mouth.has(i):
		var found: Array[int] = []
		for k in Plan.POSTS.size():
			if _area_of(k) != Sites.ways()[i]["area"]:
				continue
			var post := Sites.post_of(k).origin
			var best := -1
			for j: int in Sites.areas()[_area_of(k)]["ways"]:
				if Sites.ways()[j]["kind"] == &"mouth" and (best < 0 or post.distance_to(Sites.ways()[j]["street"].origin) < post.distance_to(Sites.ways()[best]["street"].origin)):
					best = j
			if best == i:
				found.append(k)
		_by_mouth[i] = found
	return _by_mouth[i]


func _retire() -> void:
	for k: int in held.keys():
		_put_away(k)


func _put_away(k: int) -> void:
	var gone: Node = host._zombies.get(_ids[k])
	if gone:
		host._zombies.erase(_ids[k])
		host._packs[_packs[k]]["left"] = maxi(0, int(host._packs[_packs[k]]["left"]) - 1)
		gone.remove_from_group("zombies")
		gone.queue_free()
	held.erase(k)
	_ids.erase(k)
