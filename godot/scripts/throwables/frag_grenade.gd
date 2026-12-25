extends "res://scripts/throwables/thrown_body.gd"
## A fragmentation grenade. It bounces, rolls to a stop, and goes off three seconds after the
## pin came out, wherever it is by then.

signal bounced(at: Vector3, speed: float)
signal ticked(at: Vector3)
signal went_off(at: Vector3)

const Meshes := preload("res://scripts/throwables/throwables_meshes.gd")

const FUSE := 3.0
const SPEED := 14.5
const LIFT := 3.4
const KEEPS_ACROSS := 0.68  # What a bounce leaves of its speed along the surface...
const KEEPS_BACK := 0.38  # ...and away from it.
const REST := 0.9
const FIRST_GAP := 0.5  # Seconds between two ticks, at first and at the end.
const LAST_GAP := 0.09

var fuse := FUSE
var bounces := 0
var settled := false

var _tick_wait := 0.0
var _lamp: MeshInstance3D
var _glint := 0.0


func _init() -> void:
	super._init()
	name = "FragGrenade"
	thick = 0.05


func _ready() -> void:
	add_child(Meshes.shown("frag"))
	_lamp = MeshInstance3D.new()
	var dot := QuadMesh.new()
	dot.size = Vector2.ONE * 0.13
	_lamp.mesh = dot
	_lamp.material_override = Meshes.halo(Color("FF5A2A"), Meshes.LED_GLOW)
	_lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lamp.position.y = 0.085
	_lamp.visible = false
	add_child(_lamp)


## The small light on the fuse is on for a moment at every tick.
func is_blinking() -> bool:
	return _glint > 0.0


func _physics_process(delta: float) -> void:
	fuse -= delta
	_glint = maxf(0.0, _glint - delta)
	_tick_wait -= delta
	if _tick_wait <= 0.0:
		_tick_wait = lerpf(LAST_GAP, FIRST_GAP, clampf(fuse / FUSE, 0.0, 1.0))
		_glint = 0.06
		ticked.emit(global_position)
	_lamp.visible = is_blinking()
	if fuse <= 0.0:
		set_physics_process(false)
		went_off.emit(global_position)
		queue_free()
		return
	fly(delta)


func met(hit: Dictionary) -> void:
	var normal: Vector3 = hit["normal"]
	var into := velocity.project(normal)
	if into.length() > 1.0:
		bounces += 1
		bounced.emit(global_position, into.length())
	velocity = (velocity - into) * KEEPS_ACROSS - into * KEEPS_BACK
	if velocity.length() < REST and normal.y > 0.6:
		velocity = Vector3.ZERO
		flying = false
		settled = true


func lost() -> void:
	flying = false
