extends "res://scripts/throwables/thrown_body.gd"
## A rock, an empty can or a wind-up noisemaker. It falls and bounces, then rings out so
## whoever is listening walks over to look.

const Sounds := preload("res://scripts/stealth/stealth_sounds.gd")

const ROCK_RADIUS := 20.0
const CAN_RADIUS := 26.0
const TICK_RADIUS := 30.0
const TICK_EVERY := 0.55
const TICKS := 12
const BOUNCES := 3

var kind := "rock"
var spent := false
var only_shown := false  # A friend threw it, and their own game draws the infected to it.

var _bounces := 0
var _ticks_left := 0
var _tick_wait := 0.0
var _alive := 18.0


func setup(what: String) -> void:
	kind = what
	name = "Decoy"
	thick = 0.06 if what != "rock" else 0.05
	_build_mesh()


func _process(delta: float) -> void:
	if flying:
		fly(delta)
		return
	_alive -= delta
	if _ticks_left > 0:
		_tick_wait -= delta
		if _tick_wait <= 0.0:
			_tick_wait = TICK_EVERY
			_ticks_left -= 1
			_ring(TICK_RADIUS, "tick")
	if _alive <= 0.0:
		queue_free()


func met(hit: Dictionary) -> void:
	var bounce := velocity.bounce(hit["normal"]) * 0.38
	_bounces += 1
	if _bounces < BOUNCES and bounce.length() > 1.4:
		velocity = bounce
		flying = true
		global_position += hit["normal"] * (thick + 0.02)
		_impact()
		return
	flying = false
	velocity = Vector3.ZERO
	_impact()
	if kind == "noisemaker":
		_ticks_left = TICKS
		_tick_wait = 0.2
		Sounds.play("wind", global_position)


func _impact() -> void:
	if spent and kind != "noisemaker":
		return
	spent = true
	var reach := ROCK_RADIUS if kind == "rock" else (CAN_RADIUS if kind == "can" else TICK_RADIUS)
	_ring(reach, "can" if kind != "rock" else "rock")


func _ring(reach: float, cue: String) -> void:
	if not only_shown:
		WorldStimuli.decoy(global_position, reach, self)
	Sounds.play(cue, global_position)


func _build_mesh() -> void:
	var look := look_of(kind)
	var shown := MeshInstance3D.new()
	shown.mesh = look[0]
	shown.material_override = look[1]
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shown)


## Its shape and its paint, also for the hand that throws it.
static func look_of(kind: String) -> Array:
	var shape: Mesh
	var paint := StandardMaterial3D.new()
	paint.roughness = 0.78
	if kind == "can":
		var tin := CylinderMesh.new()
		tin.top_radius = 0.045
		tin.bottom_radius = 0.045
		tin.height = 0.11
		shape = tin
		paint.albedo_color = Color("C5CDD4")
		paint.metallic = 0.72
	elif kind == "noisemaker":
		var box := BoxMesh.new()
		box.size = Vector3(0.09, 0.06, 0.12)
		shape = box
		paint.albedo_color = Color("8A6232")
	else:
		var rock := SphereMesh.new()
		rock.radius = 0.055
		rock.height = 0.09
		shape = rock
		paint.albedo_color = Color("6E675C")
	return [shape, paint]
