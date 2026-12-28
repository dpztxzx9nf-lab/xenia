extends RefCounted
## Where a holdout's infected can really come in, and which of them nobody can get at any more.
##
## holdout_sites.gd says where they should come from. It knows nothing of walls, and the infected
## walk straight at people, so each spot is tried against what is solid there. One of these also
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
	_wait = 0.0


## Brings back whoever in `wave` nobody can get at. `people` are the survivors, in world metres.
func tend(delta: float, i: int, wave: Array, people: Array, zone: Node3D) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	var step := LOOK_EVERY - _wait
	_wait = LOOK_EVERY
	var near := people.filter(func(spot: Vector3) -> bool: return _flat(spot, Sites.stand_of(i)) < SIGHT)
	if near.is_empty():
		return
	for body: Node3D in wave:
		var id := body.get_instance_id()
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
