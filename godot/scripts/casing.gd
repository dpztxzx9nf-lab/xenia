extends MeshInstance3D

# Brass shell that pops out, tumbles, bounces off the floor and comes to rest on it.

const GRAVITY := 14.0
const BRASS := Color("D9A03A")
const BRASS_PISTOL := Color("E8B44E")
const HULL := Color("C4211B")
const NECKED := 6.5  # A case this many times longer than its radius is a bottlenecked rifle round.
const SIDES := 10

const LIFE := 2.6
const SHRINK := 0.25
const CLEAR := 0.001  # Metres between a case lying down and the floor.
const LOOK_AGAIN := 1.0

static var _meshes: Dictionary = {}
static var _paints: Dictionary = {}

var vel := Vector3.ZERO
var life := LIFE
## A pooled case hides when it is spent, and waits to be thrown again.
var pooled := false
var hull := false
var girth := 0.005
## What threw it, which it must not land on.
var thrower := RID()
var _bounces := 0
var _resting := false
# The floor under it: a point there and which way it faces, or zero when none is known.
var _floor_at := Vector3.ZERO
var _floor_up := Vector3.ZERO
var _looked_from := Vector3.INF
var _was_at := Vector3.INF
var _spin := _tumble()


## Brass for bullets: straight for a pistol, necked down for a rifle. A shotgun shell is a red
## plastic hull on a deep brass head. `size` draws it larger than life, for a far camera.
func shape(radius: float, length: float, shotgun: bool, size: float = 1.0) -> void:
	hull = shotgun
	girth = radius * size
	mesh = _case(radius * size, length * size, shotgun)


## Every case of one calibre shares its mesh. Surface 0 is the metal, 1 the plastic of a hull.
static func _case(radius: float, length: float, shotgun: bool) -> ArrayMesh:
	var key := Vector3(radius, length, float(shotgun))
	if _meshes.has(key):
		return _meshes[key]
	var r := radius
	var foot := -length * 0.5
	# Pairs of width and height, from the primer up: head, rim, extractor groove, wall.
	var metal: Array[Vector2] = [Vector2(0.0, foot), Vector2(r * 1.10, foot), Vector2(r * 1.10, foot + r * 0.24)]
	var made := ArrayMesh.new()
	if shotgun:
		var top := foot + length * 0.27
		metal.append_array([Vector2(r * 1.03, foot + r * 0.30), Vector2(r * 1.03, top), Vector2(r * 0.98, top)])
		_lathe(made, metal, BRASS)
		# Open and a little splayed at the end, where the crimp was.
		_lathe(made, [Vector2(r * 0.98, top), Vector2(r * 0.98, length * 0.44), Vector2(r * 1.05, length * 0.5), Vector2(r * 0.80, length * 0.5), Vector2(r * 0.76, length * 0.30), Vector2(0.0, length * 0.30)], HULL)
	else:
		metal.append_array([Vector2(r * 0.86, foot + r * 0.36), Vector2(r * 0.86, foot + r * 0.56), Vector2(r, foot + r * 0.72)])
		var mouth := r * 0.92
		if length > radius * NECKED:
			mouth = r * 0.62
			metal.append_array([Vector2(r * 0.95, length * 0.20), Vector2(mouth, length * 0.30)])
		metal.append_array([Vector2(mouth, length * 0.5), Vector2(mouth * 0.80, length * 0.5), Vector2(mouth * 0.70, length * 0.36), Vector2(0.0, length * 0.36)])
		_lathe(made, metal, BRASS if length > radius * NECKED else BRASS_PISTOL)
	_meshes[key] = made
	return made


## Turn an outline around the length of the case, with flat bands so that it catches the light.
static func _lathe(onto: ArrayMesh, line: Array[Vector2], color: Color) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for band in line.size() - 1:
		var low := line[band]
		var high := line[band + 1]
		var slope := (high - low).orthogonal().normalized() * -1.0
		for side in SIDES:
			var corners: Array[Vector3] = []
			var facing: Array[Vector3] = []
			for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var turn := TAU * (side + step.x) / SIDES
				var ring := high if step.y == 1 else low
				corners.append(Vector3(cos(turn) * ring.x, ring.y, sin(turn) * ring.x))
				facing.append(Vector3(cos(turn) * slope.x, slope.y, sin(turn) * slope.x))
			for corner: int in [0, 1, 2, 0, 2, 3]:
				tool.set_normal(facing[corner])
				tool.add_vertex(corners[corner])
	tool.commit(onto)
	onto.surface_set_material(onto.get_surface_count() - 1, _paint(color))


static func _paint(color: Color) -> StandardMaterial3D:
	if not _paints.has(color):
		var paint: StandardMaterial3D = Boot.matte(color)
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		if color != HULL:
			# Polished, with a little warmth of its own so that it still reads as brass at dusk.
			paint.metallic = 0.45
			paint.metallic_specular = 0.7
			paint.roughness = 0.30
			paint.emission_enabled = true
			paint.emission = color
			paint.emission_energy_multiplier = 0.30
		_paints[color] = paint
	return _paints[color]


## Throw a pooled case again, as good as new. The caller then places it and gives it speed.
func again() -> void:
	life = LIFE
	_bounces = 0
	_resting = false
	_floor_up = Vector3.ZERO
	_looked_from = Vector3.INF
	_was_at = Vector3.INF
	_spin = _tumble()
	show()
	set_physics_process(true)


## Place it at the port and send it off. A long case turns over slower than a short one.
func throw(from: Transform3D, speed: Vector3) -> void:
	global_transform = from
	vel = speed
	_spin *= clampf(0.026 / maxf(girth * 4.0, 0.001), 0.62, 1.15)
	# It was lying somewhere else a moment ago, and must not be drawn on its way from there.
	reset_physics_interpolation()


## End over end, with some roll and a little twist: two to five turns a second.
static func _tumble() -> Vector3:
	return Vector3(randf_range(22.0, 38.0) * (1.0 if randf() < 0.75 else -1.0), randf_range(-6.0, 6.0), randf_range(10.0, 20.0))


func put_away() -> void:
	hide()
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		if pooled:
			put_away()
		else:
			queue_free()
		return
	if life < SHRINK:
		# It shrinks away at the end instead of blinking out.
		scale = Vector3.ONE * maxf(life / SHRINK, 0.01)
	if _resting:
		return
	if _was_at != Vector3.INF and not global_position.is_equal_approx(_was_at):
		# The open world moved its origin, and the floor went with it.
		_floor_at += global_position - _was_at
		_looked_from += global_position - _was_at
	var up := Boot.surface_up(global_position)
	vel -= up * GRAVITY * delta
	global_position += vel * delta
	rotate_object_local(Vector3.RIGHT, delta * _spin.x)
	rotate_object_local(Vector3.UP, delta * _spin.y)
	rotate_object_local(Vector3.FORWARD, delta * _spin.z)
	# One look down lasts until it lands or has flown on for a while, not one every tick.
	if _looked_from == Vector3.INF or _looked_from.distance_squared_to(global_position) > LOOK_AGAIN * LOOK_AGAIN:
		_find_floor(up)
	if _floor_up != Vector3.ZERO and (global_position - _floor_at).dot(_floor_up) <= girth + CLEAR and vel.dot(_floor_up) < 0.0:
		_land(up)
	_was_at = global_position


func _find_floor(up: Vector3) -> void:
	_looked_from = global_position
	_floor_up = Vector3.ZERO
	var world := get_world_3d()
	if world == null:
		return
	var query := PhysicsRayQueryParameters3D.create(global_position + up * 0.25, global_position - up * 4.0, 1)
	if thrower.is_valid():
		query.exclude = [thrower]
	var hit := world.direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		_floor_at = hit["position"]
		_floor_up = hit["normal"]
	elif up.is_equal_approx(Vector3.UP):
		# Some flat floors have no body of their own.
		_floor_at = Vector3(global_position.x, 0.0, global_position.z)
		_floor_up = Vector3.UP if global_position.y > -0.2 else Vector3.ZERO


func _land(up: Vector3) -> void:
	# It may have rolled past an edge since it last looked.
	_find_floor(up)
	var above := (global_position - _floor_at).dot(_floor_up)
	if _floor_up == Vector3.ZERO or above > girth + CLEAR + 0.02:
		return
	global_position += _floor_up * (girth + CLEAR - above)
	# Three hops at most, each lower than the last, then it lies where it stopped.
	var falling := -vel.dot(_floor_up)
	_bounces += 1
	if _bounces <= 2 and falling > 0.6:
		# It rings as it lands and once more, softer, off the first hop.
		WorldSfx.play_shell(global_position, hull, girth, _bounces > 1)
	_resting = _bounces > 3 or falling < 0.7
	vel = (vel + _floor_up * falling) * 0.55 + _floor_up * falling * 0.40
	_spin *= Vector3(-0.7, 1.4, -0.6)
	if _resting:
		# On its side, the way it was already pointing.
		var along := global_basis.y.slide(_floor_up)
		along = along.normalized() if along.length() > 0.01 else _floor_up.cross(Vector3.RIGHT).normalized()
		global_basis = Basis(along.cross(_floor_up), along, _floor_up)
