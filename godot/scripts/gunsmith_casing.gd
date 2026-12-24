extends "res://scripts/casing.gd"

## A spent case on the Gunsmith's studio floor. The studio is not on the planet and has no
## physics bodies, so it lands on the flat floor at Y = 0.

const REST := 5.0


func _ready() -> void:
	life = REST


## The same case in a darker, shinier brass, because here it is seen from close up.
func shape(radius: float, length: float, shotgun: bool) -> void:
	super(radius, length, shotgun)
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color("A87A34")
	brass.metallic = 0.35
	brass.roughness = 0.38
	for piece: MeshInstance3D in [self, get_child(0)]:
		if piece != self or not shotgun:
			piece.material_override = brass


func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	# It shrinks away at the end instead of blinking out.
	scale = Vector3.ONE * clampf(life / 0.25, 0.01, 1.0)
	if _resting:
		return
	vel.y -= GRAVITY * delta
	position += vel * delta
	var turn := basis.orthonormalized()
	turn = turn * Basis(Vector3.RIGHT, delta * _spin.x) * Basis(Vector3.UP, delta * _spin.y) * Basis(Vector3.FORWARD, delta * _spin.z)
	basis = turn.scaled(scale)
	var lying := _radius()
	if position.y > lying or vel.y > 0.0:
		return
	position.y = lying
	if not _clinked:
		_clinked = true
		WorldSfx.play_shell(global_position)
	_bounces += 1
	var hit := -vel.y
	_resting = _bounces > 3 or hit < 0.45
	vel = Vector3(vel.x * 0.55, hit * 0.36, vel.z * 0.55)
	_spin *= Vector3(-0.7, 1.4, -0.6)
	if _resting:
		# A case comes to rest on its side.
		var along := basis.y
		along.y = 0.0
		along = along.normalized() if along.length() > 0.01 else Vector3.RIGHT
		basis = Basis(along.cross(Vector3.UP), along, Vector3.UP)


func _radius() -> float:
	return (mesh as CylinderMesh).bottom_radius if mesh is CylinderMesh else 0.005
