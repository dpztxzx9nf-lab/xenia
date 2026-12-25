extends MeshInstance3D

# Brass shell that pops out, tumbles, bounces off the floor and comes to rest on it.

const GRAVITY := 14.0
const BRASS := Color("D9A03A")

const LIFE := 2.6
const SHRINK := 0.25
const REST_HEIGHT := 0.008
const LOOK_AGAIN := 1.0

static var _meshes: Dictionary = {}
static var _paints: Dictionary = {}

var vel := Vector3.ZERO
var life := LIFE
## A pooled case hides when it is spent, and waits to be thrown again.
var pooled := false
var _clinked := false
var _bounces := 0
var _resting := false
# The floor under it: a point there and which way it faces, or zero when none is known.
var _floor_at := Vector3.ZERO
var _floor_up := Vector3.ZERO
var _looked_from := Vector3.INF
var _was_at := Vector3.INF
var _spin := Vector3(randf_range(11.0, 19.0), randf_range(-3.0, 3.0), randf_range(6.0, 13.0))


## Brass for bullets. A shotgun shell is a red plastic tube on a short brass base.
func shape(radius: float, length: float, shotgun: bool) -> void:
	mesh = _tube(radius if shotgun else radius * 0.80, radius, length)
	material_override = _paint(Color("C4211B") if shotgun else BRASS)
	# A deep brass head on a shotgun shell, or the thin rim at the foot of a cartridge.
	var base: MeshInstance3D
	if get_child_count() > 0:
		base = get_child(0)
	else:
		base = MeshInstance3D.new()
		add_child(base)
	base.mesh = _tube(radius * (1.06 if shotgun else 1.14), radius * (1.10 if shotgun else 1.14), length * (0.26 if shotgun else 0.07))
	base.material_override = _paint(BRASS)
	base.position.y = -length * (0.38 if shotgun else 0.47)


## Every case of one calibre shares its meshes.
static func _tube(top: float, bottom: float, height: float) -> CylinderMesh:
	var key := Vector3(top, bottom, height)
	if not _meshes.has(key):
		var tube := CylinderMesh.new()
		tube.top_radius = top
		tube.bottom_radius = bottom
		tube.height = height
		tube.radial_segments = 10
		tube.rings = 1
		_meshes[key] = tube
	return _meshes[key]


static func _paint(color: Color) -> StandardMaterial3D:
	if not _paints.has(color):
		_paints[color] = Boot.matte(color)
	return _paints[color]


## Throw a pooled case again, as good as new. The caller then places it and gives it speed.
func again() -> void:
	life = LIFE
	_clinked = false
	_bounces = 0
	_resting = false
	_floor_up = Vector3.ZERO
	_looked_from = Vector3.INF
	_was_at = Vector3.INF
	_spin = Vector3(randf_range(11.0, 19.0), randf_range(-3.0, 3.0), randf_range(6.0, 13.0))
	show()
	set_physics_process(true)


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
	if _floor_up != Vector3.ZERO and (global_position - _floor_at).dot(_floor_up) <= REST_HEIGHT and vel.dot(_floor_up) < 0.0:
		_land(up)
	_was_at = global_position


func _find_floor(up: Vector3) -> void:
	_looked_from = global_position
	_floor_up = Vector3.ZERO
	var world := get_world_3d()
	if world == null:
		return
	var query := PhysicsRayQueryParameters3D.create(global_position + up * 0.25, global_position - up * 4.0, 1)
	if get_parent() is CollisionObject3D:
		query.exclude = [(get_parent() as CollisionObject3D).get_rid()]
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
	if _floor_up == Vector3.ZERO or above > REST_HEIGHT + 0.02:
		return
	global_position += _floor_up * (REST_HEIGHT - above)
	if not _clinked:
		_clinked = true
		WorldSfx.play_shell(global_position)
	# Three hops at most, each lower than the last, then it lies where it stopped.
	var falling := -vel.dot(_floor_up)
	_bounces += 1
	_resting = _bounces > 3 or falling < 0.7
	vel = (vel + _floor_up * falling) * 0.55 + _floor_up * falling * 0.40
	_spin *= Vector3(-0.7, 1.4, -0.6)
	if _resting:
		# On its side, the way it was already pointing.
		var along := global_basis.y.slide(_floor_up)
		along = along.normalized() if along.length() > 0.01 else _floor_up.cross(Vector3.RIGHT).normalized()
		global_basis = Basis(along.cross(_floor_up), along, _floor_up)
