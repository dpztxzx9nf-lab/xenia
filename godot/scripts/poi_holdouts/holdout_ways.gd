extends RefCounted
## Where a holdout's infected can really come in, and which of them nobody can get at any more.
##
## holdout_sites.gd says where they should come from. It knows nothing of walls, and the infected
## walk straight at people, so each spot is tried against what is solid there. A wave sets out well
## away and out of sight where it can, behind a building or round a corner, and walks in. One of these also
## watches a wave: an infected that no survivor has had in sight for a while, inside a wall or
## stuck behind a building, comes in again somewhere open. So a wave can always be finished.

const Sites := preload("res://scripts/poi_holdouts/holdout_sites.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

const LANE_END := 1.9  # Metres short of the generator, which is solid itself.
const BODY := Vector2(0.45, 1.3)  # The room one needs: how wide to each side, and how tall.
const OFF_GROUND := 0.38  # Low enough to step over is not in the way.
const APART := 1.3
const NOT_AT := 7.0  # From a survivor. Nobody comes back right beside one.
const TURNS := 24
const RINGS: Array[float] = [0.0, 3.0, 6.0, -2.0, 9.0]
const SKY := 40.0
const OUT_OF_SIGHT := 12.0  # Seconds before one is brought back.
const AT_A_DOOR := 0.3  # How fast that counts for one that is breaking its way in.
const SIGHT := 45.0
const LOOK_EVERY := 0.5
const AFAR: Array[float] = [31.0, 26.0, 21.0, 17.0]  # Inside HOLD_RANGE, or they would turn back.
const CORNERS: Array[float] = [15.0, 10.0]
const BEARINGS := 20
const REACHED := 1.8  # Metres from its corner. Then it goes for people.
const TURNS_ON := 6.0  # Somebody this near is worth more than a corner.
const HEADWAY := 0.25  # Metres nearer its corner at each look, or it is held up.
const HELD_UP := 3.0  # Seconds of that, and it goes for people from where it is.

var _routes: Array = []  # [where one sets out, the corner it comes round or Vector3.INF].
var _routes_of := -1
var _coming: Dictionary[int, Vector2] = {}  # Instance -> how far to its corner, and how long held up.
var _hidden: Dictionary[int, float] = {}  # Instance -> how long nobody has seen it.
var _tries := 0
var _wait := 0.0


## The best place to come in near `wanted`, in world metres: open ground under the sky with a
## clear way to the generator, and to `prey` if there is one. `taken` are the others in the wave
## and `clear_of` the survivors, all in world metres too.
static func open(i: int, wanted: Vector3, zone: Node3D, taken: Array = [], clear_of: Array = [], prey := Vector3.INF) -> Vector3:
	var stand := Sites.stand_of(i)
	var spots: Array[Vector3] = [wanted]
	if Sites.is_post(i):
		for n in Sites.POST_WAYS.size():
			spots.append(Sites.way_in(i, n, Sites.POST_WAYS.size()))
	var out := Vector2(wanted.x - stand.x, wanted.z - stand.z)
	for more in RINGS:
		for n in TURNS:
			var turned := out.rotated(TAU / TURNS * ceilf(n * 0.5) * (1.0 if n % 2 else -1.0))
			turned += turned.normalized() * more
			spots.append(stand + Vector3(turned.x, 0.0, turned.y))
	var second := Vector3.INF
	var third := Vector3.INF
	for k in spots.size():
		var spot := spots[k]
		if taken.any(func(other: Vector3) -> bool: return _flat(other, spot) < APART) or clear_of.any(func(other: Vector3) -> bool: return _flat(other, spot) < NOT_AT):
			continue
		spot = _ground(spot, zone)
		if not spot.is_finite():
			continue
		# A checkpoint's own ways in go round its walls. They were laid out by hand.
		var known := Sites.is_post(i) and k <= Sites.POST_WAYS.size()
		if not known and not _lane(spot, stand, LANE_END, zone):
			third = spot if third == Vector3.INF else third
			continue
		if not prey.is_finite() or _lane(spot, prey, 1.4, zone):
			return spot
		second = spot if second == Vector3.INF else second
	return second if second.is_finite() else third if third.is_finite() else wanted


## Where the `n`th of `total` sets out, and the corner that it comes round first, or Vector3.INF if
## it can walk straight in. Nobody in `people` sees it there if that can be helped. All in world metres.
## `straight` is for an animal, which knows no corners and has to see somebody from there.
func from_afar(i: int, n: int, total: int, zone: Node3D, taken: Array, people: Array, straight := INF) -> Array:
	var wanted := Sites.way_in(i, n, total)
	# The ways round a checkpoint's walls were laid out by hand.
	if not Sites.is_post(i):
		var stand := Sites.stand_of(i)
		if _routes_of != i:
			_routes = lay_routes(stand, zone)
			_routes_of = i
		var mine := _routes if straight == INF else _routes.filter(func(route: Array) -> bool: return not route[1].is_finite() and _flat(route[0], stand) < straight)
		var best := pick(mine, stand, Vector2(wanted.x - stand.x, wanted.z - stand.z).angle(), zone, taken, people)
		if not best.is_empty():
			return best
	return [open(i, wanted, zone, taken), Vector3.INF]


## Of those routes the best for one that is to come from `side`, or nothing if all are taken.
static func pick(routes: Array, stand: Vector3, side: float, zone: Node3D, taken: Array, people: Array) -> Array:
	var best: Array = []
	var least := INF
	for route: Array in routes:
		var spot: Vector3 = route[0]
		if taken.any(func(other: Vector3) -> bool: return _flat(other, spot) < APART * 1.5) or people.any(func(other: Vector3) -> bool: return _flat(other, spot) < NOT_AT * 1.7):
			continue
		var off := absf(angle_difference(side, Vector2(spot.x - stand.x, spot.z - stand.z).angle()))
		var cost := off * 4.0 + (AFAR[0] - _flat(spot, stand)) * 0.3
		if cost < least and people.any(func(other: Vector3) -> bool: return _in_view(other, spot, zone)):
			cost += 25.0
		if cost < least:
			least = cost
			best = route
	return best


## Every way in from further off: open ground that leads straight to `stand`, or to a corner
## that does.
static func lay_routes(stand: Vector3, zone: Node3D, afar := AFAR) -> Array:
	var corners: Array[Vector3] = []
	for far in CORNERS:
		for k in BEARINGS:
			var spot := _ground(_out(stand, k, far), zone)
			if spot.is_finite() and _lane(spot, stand, LANE_END, zone):
				corners.append(spot)
	var routes: Array = []
	for far: float in afar:
		for k in BEARINGS:
			var spot := _ground(_out(stand, k, far), zone)
			if not spot.is_finite():
				continue
			if _lane(spot, stand, LANE_END, zone):
				routes.append([spot, Vector3.INF])
				continue
			var near := corners.filter(func(corner: Vector3) -> bool: return _flat(corner, spot) < far)
			near.sort_custom(func(a: Vector3, b: Vector3) -> bool: return _flat(a, spot) < _flat(b, spot))
			for corner: Vector3 in near.slice(0, 5):
				if _lane(spot, corner, 0.0, zone):
					routes.append([spot, corner])
					break
	return routes


static func _out(stand: Vector3, k: int, far: float) -> Vector3:
	var way := Vector2.from_angle(TAU * k / BEARINGS) * far
	return stand + Vector3(way.x, 0.0, way.y)


static func _in_view(person: Vector3, spot: Vector3, zone: Node3D) -> bool:
	return zone.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(zone.to_global(person + Vector3.UP * 1.7), zone.to_global(spot + Vector3.UP * 1.5), 1)).is_empty()


## Sends one that has just been raised on its way.
static func set_out(zombie: Node3D, corner: Vector3, zone: Node3D) -> void:
	zombie._chasing = true  # From out there it might not have noticed anybody yet.
	zombie.way_by = zone.to_global(corner) if corner.is_finite() else Vector3.INF


## Open ground with room to stand and nothing overhead, or Vector3.INF.
static func _ground(at: Vector3, zone: Node3D) -> Vector3:
	var floor_y := Places.height_at(at.x, at.z)
	var space := zone.get_world_3d().direct_space_state
	var down := PhysicsRayQueryParameters3D.create(zone.to_global(Vector3(at.x, floor_y + SKY, at.z)), zone.to_global(Vector3(at.x, floor_y - 1.0, at.z)), 1)
	var hit := space.intersect_ray(down)
	if hit.is_empty() or absf(zone.to_local(hit["position"]).y - floor_y) > 0.3:
		return Vector3.INF
	var spot := Vector3(at.x, zone.to_local(hit["position"]).y + 0.05, at.z)
	return spot if space.intersect_shape(_body_at(spot, zone), 1).is_empty() else Vector3.INF


## Whether one can walk straight from `from` to within `short` of `to`.
static func _lane(from: Vector3, to: Vector3, short: float, zone: Node3D) -> bool:
	var way := to - from
	var long := way.length()
	if long <= short:
		return true
	var query := _body_at(from, zone)
	query.motion = zone.global_basis * (way * ((long - short) / long))
	return zone.get_world_3d().direct_space_state.cast_motion(query)[0] > 0.99


static func _body_at(spot: Vector3, zone: Node3D) -> PhysicsShapeQueryParameters3D:
	var shape := CapsuleShape3D.new()
	shape.radius = BODY.x
	shape.height = BODY.y
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1
	query.transform = zone.global_transform * Transform3D(Basis.IDENTITY, spot + Vector3.UP * (OFF_GROUND + BODY.y * 0.5))
	return query


func forget() -> void:
	_hidden.clear()
	_coming.clear()
	_routes_of = -1  # A door may be open by now, or a car in the way.
	_wait = 0.0


## Brings back whoever in `wave` nobody can get at. `people` are the survivors, in world metres.
func tend(delta: float, i: int, wave: Array, people: Array, zone: Node3D) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	var step := LOOK_EVERY - _wait
	_wait = LOOK_EVERY
	_guide(wave, step, people, zone)
	var near := people.filter(func(spot: Vector3) -> bool: return _flat(spot, Sites.stand_of(i)) < SIGHT)
	if near.is_empty():
		return
	for body: Node3D in wave:
		var id := body.get_instance_id()
		if _coming.has(id):
			continue  # Nobody is meant to see it yet.
		if near.any(func(spot: Vector3) -> bool: return _sees(zone.to_global(spot), body)):
			_hidden.erase(id)
			continue
		var busy: bool = body.has_method("_blocking_barricade") and body._blocking_barricade() != null
		_hidden[id] = _hidden.get(id, 0.0) + step * (AT_A_DOOR if busy else 1.0)
		if _hidden[id] < OUT_OF_SIGHT:
			continue
		_hidden.erase(id)
		_tries += 1
		var others := wave.filter(func(other: Node3D) -> bool: return other != body).map(func(other: Node3D) -> Vector3: return zone.to_local(other.global_position))
		# From another side each time, in case that one leads to the same wall.
		body.global_position = zone.to_global(open(i, Sites.way_in(i, _tries, 7), zone, others, near, near[_tries % near.size()]))
		if "velocity" in body:
			body.velocity = Vector3.ZERO
		body.reset_physics_interpolation()
		return  # One at a time.


## For a wave that has nobody to bring back, only to lead round its corners.
func lead(delta: float, wave: Array, people: Array, zone: Node3D) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_guide(wave, LOOK_EVERY - _wait, people, zone)
		_wait = LOOK_EVERY


func _guide(wave: Array, step: float, people: Array, zone: Node3D) -> void:
	for body: Node3D in wave:
		_come_round(body, step, people, zone)


# On the way to its corner. It turns to people once it is there, or gets no further, or meets one.
func _come_round(body: Node3D, step: float, people: Array, zone: Node3D) -> void:
	if not "way_by" in body or not body.way_by.is_finite():
		return
	var id := body.get_instance_id()
	var spot := zone.to_local(body.global_position)
	var gap := _flat(spot, zone.to_local(body.way_by))
	var was: Vector2 = _coming.get(id, Vector2(INF, 0.0))
	var held := 0.0 if was.x - gap > HEADWAY else was.y + step
	_coming[id] = Vector2(gap, held)
	if gap < REACHED or held > HELD_UP or people.any(func(other: Vector3) -> bool: return _flat(other, spot) < TURNS_ON):
		body.way_by = Vector3.INF
		_coming.erase(id)
		_hidden[id] = held


## From where somebody stands, over whatever is solid.
static func _sees(feet: Vector3, body: Node3D) -> bool:
	var eye := feet + Vector3.UP * 1.55
	var middle: Vector3 = body.aim_center()
	if eye.distance_to(middle) > SIGHT:
		return false
	var space := body.get_world_3d().direct_space_state
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, middle, 1)).is_empty() or space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, middle + Vector3.UP * 0.55, 1)).is_empty()


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
