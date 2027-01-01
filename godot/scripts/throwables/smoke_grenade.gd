extends "res://scripts/throwables/frag_grenade.gd"
## A smoke grenade. It bounces and rolls as a frag does, pops soon after, and then lies there and
## smokes until it is spent.

const Cloud := preload("res://scripts/throwables/smoke_cloud.gd")

const DELAY := 1.5
const LIES := 30.0  # Seconds that the empty can stays.

var popped := false
var viewer: Node3D
var _cloud: Cloud


func _init() -> void:
	super._init()
	name = "SmokeGrenade"
	fuse = DELAY


func _ready() -> void:
	add_child(Meshes.shown("smoke"))


func _physics_process(delta: float) -> void:
	fuse -= delta
	if not popped and fuse <= 0.0:
		went_off.emit(global_position)
		pop(global_position)
	elif fuse < -LIES:
		queue_free()
	if not settled:
		fly(delta)


## It begins to smoke here.
func pop(at: Vector3) -> void:
	if popped:
		return
	popped = true
	fuse = minf(fuse, 0.0)
	flying = false
	settled = true
	global_position = at
	var cloud := Cloud.new()
	cloud.viewer = viewer
	# In its place before it is added, because it tells WorldStimuli then where it stands.
	var around := get_parent() as Node3D
	cloud.position = (around.global_transform.affine_inverse() if around else Transform3D.IDENTITY) * (at + Vector3.DOWN * thick)
	add_sibling(cloud)
	_cloud = cloud


## Its owner says that it lies here, after it went off on its own where it landed in this game.
func put_right(at: Vector3) -> void:
	global_position = at
	if is_instance_valid(_cloud):
		_cloud.global_position = at + Vector3.DOWN * thick
		_cloud.hides.at = _cloud.global_position
