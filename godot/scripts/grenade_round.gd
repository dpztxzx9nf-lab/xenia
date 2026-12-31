extends "res://scripts/rocket.gd"
## A 40 mm grenade out of the M79 or the six-shot launcher. It is lobbed: slower than a bullet, with a
## drop that has to be judged. It bursts on whatever it meets, once it is far enough away to be safe.
## Closer than that it bounces, and goes off a moment later.
## Every game works out the same path from the same start, so all that travels is where it was fired.

const MUZZLE_SPEED := 58.0
const DROP := 9.8
const ARMED_AT := 5.0  # Metres.
const FUSE := 1.1  # Seconds that it lies there after it bounced too soon.
const REACH := 0.62  # How near a body it bursts.
const ZERO := 40.0  # Up to here it lands where the sight points. Further out it has to be aimed higher.
const PUFFS := 1.5  # Metres between puffs of its thin trail.

var _speed := Vector3.ZERO
var _fuse := -1.0
var _spin := 0.0


## Which way to send it from `from` so that it comes down at `to`.
static func lobbed(from: Vector3, to: Vector3) -> Vector3:
	var way := to - from
	var up := Boot.surface_up(from)
	var time := maxf(way.length(), 0.5) / MUZZLE_SPEED
	return (way + up * 0.5 * DROP * time * time).normalized()


func launch(from: Vector3, dir: Vector3, owner_player: Node, round_damage: float, round_splash: float, round_range: float) -> void:
	_dir = dir.normalized()
	_speed = _dir * MUZZLE_SPEED
	global_position = from
	shooter = owner_player
	damage = round_damage
	splash = round_splash
	max_range = round_range
	_build()
	_face()


func launch_remote(from: Vector3, dir: Vector3, watching: Node) -> void:
	witness = watching
	var gun: Dictionary = Weapons.spec("m79")
	launch(from, dir, null, 0.0, float(gun["splash"]), float(gun["range"]))


func _build() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	var body := MeshInstance3D.new()
	body.mesh = load("res://mockup_assets/weapons/m79_round.res")
	body.material_override = preload("res://scripts/rifle_mockup.gd").material_for("m79")
	# The mesh lies along X in the barrel. Turn it to Y and put its middle here.
	body.transform = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(-0.151, -0.0516, 0.0))
	_visual.add_child(body)


func _physics_process(delta: float) -> void:
	if not _alive:
		return
	if _fuse >= 0.0:
		_fuse -= delta
		if _fuse < 0.0:
			_explode()
			return
	var up := Boot.surface_up(global_position)
	_speed -= up * DROP * delta
	var step := _speed * delta
	var next := global_position + step
	_traveled += step.length()
	_dir = _speed.normalized() if _speed.length() > 0.1 else _dir
	var wall := _wall_ahead(next)
	if not wall.is_empty():
		if _traveled >= ARMED_AT and _fuse < 0.0:
			global_position = wall["position"] - _dir * 0.1
			_explode()
			return
		_bounce(wall)
		return
	if _fuse < 0.0 and _traveled >= ARMED_AT:
		var met := _body_between(global_position, next)
		if met.is_finite():
			global_position = met
			_explode()
			return
		if _traveled >= max_range * 2.0 or _hits_ground(next):
			global_position = next
			_explode()
			return
	global_position = next
	_trail_wait -= step.length()
	if _trail_wait <= 0.0 and _traveled > 2.0 and _fuse < 0.0:
		_drop_trail()
		_trail_wait = PUFFS
	_face()


func _bounce(wall: Dictionary) -> void:
	if _fuse < 0.0:
		_fuse = FUSE
	global_position = wall["position"] + wall["normal"] * 0.05
	_speed = _speed.bounce(wall["normal"]) * 0.22
	if _speed.length() < 0.8:
		_speed = Vector3.ZERO


## The nearest place on this step at which it meets somebody, or infinity. It is fast enough to be
## past a body within one step.
func _body_between(from: Vector3, to: Vector3) -> Vector3:
	var local := _local_player()
	if local == null:
		return Vector3.INF
	var best := Vector3.INF
	for node: Node3D in local.combat_targets():
		if not is_instance_valid(node) or node.get("dead"):
			continue
		var aim: Vector3 = local.combat_target_center(node)
		if absf(aim.x - from.x) > 3.0 or absf(aim.z - from.z) > 3.0:
			continue
		var at := Geometry3D.get_closest_point_to_segment(aim, from, to)
		if at.distance_to(aim) <= REACH and from.distance_squared_to(at) < from.distance_squared_to(best):
			best = at
	return best


func _aim_visual() -> void:
	if _visual == null:
		return
	_spin += 0.5
	var cam := get_viewport().get_camera_3d()
	var dist := cam.global_position.distance_to(global_position) if cam else 8.0
	# It grows a little with distance, so that it can be followed all the way.
	_visual.global_transform = Transform3D((global_basis * Basis(Vector3.UP, _spin)).scaled(Vector3.ONE * clampf(0.9 + dist * 0.05, 1.0, 3.5)), global_position)
