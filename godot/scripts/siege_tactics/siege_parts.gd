extends RefCounted
## Paint, boxes, sounds and sparks that every piece of the siege kit is made of.

const Maker := preload("res://scripts/world_gen/interactive_props/prop_sounds.gd")
const Pool := preload("res://scripts/combat_vfx_pool.gd")

const WOOD := Color("B87333")
const WOOD_DARK := Color("6E4322")
const STEEL := Color("7D8FA3")
const STEEL_DARK := Color("38434F")
const HAZARD := Color("F7B317")
const ORANGE := Color("FF7A1E")
const INK := Color("20252B")
const LED_GLOW := 2.8  # Past 1.2 it blooms.

const CUES := {
	"plank": {"long": 0.34, "db": -3.0, "reach": 60.0,
		"tones": [[0.0, 210.0, 90.0, 26.0, 0.5, 0.0], [0.01, 640.0, 380.0, 40.0, 0.2, 0.0]],
		"noises": [[0.0, 30.0, 0.9, 0.35, 0.0], [0.05, 26.0, 0.5, 0.5, 0.0]]},
	"hammer": {"long": 0.42, "db": -7.0, "reach": 34.0,
		"tones": [[0.0, 420.0, 240.0, 38.0, 0.5, 0.0], [0.2, 440.0, 250.0, 38.0, 0.5, 0.0]],
		"noises": [[0.0, 60.0, 0.6, 0.4, 0.0], [0.2, 60.0, 0.6, 0.4, 0.0]]},
	"steel": {"long": 0.8, "db": -4.0, "reach": 48.0,
		"tones": [[0.0, 190.0, 170.0, 7.0, 0.5, 0.0], [0.0, 512.0, 500.0, 9.0, 0.25, 0.0], [0.3, 260.0, 250.0, 12.0, 0.4, 0.0]],
		"noises": [[0.0, 30.0, 0.6, 0.5, 0.0], [0.3, 40.0, 0.5, 0.4, 0.0]]},
	"arm": {"long": 0.3, "db": -9.0, "reach": 24.0,
		"tones": [[0.0, 1200.0, 1200.0, 30.0, 0.35, 0.0], [0.14, 1800.0, 1800.0, 30.0, 0.35, 0.0]],
		"noises": [[0.0, 70.0, 0.4, 0.4, 0.0]]},
	"breach": {"long": 1.6, "db": 3.0, "reach": 220.0,
		"tones": [[0.0, 120.0, 30.0, 4.0, 1.0, 0.0], [0.0, 260.0, 60.0, 11.0, 0.6, 0.0]],
		"noises": [[0.0, 7.0, 1.3, 0.75, 0.0], [0.12, 4.0, 0.5, 0.9, 0.05]]},
	"rope": {"long": 0.3, "db": -11.0, "reach": 20.0,
		"tones": [[0.0, 900.0, 700.0, 30.0, 0.2, 0.0]],
		"noises": [[0.0, 14.0, 0.5, 0.55, 0.03]]},
	"zap": {"long": 0.5, "db": -3.0, "reach": 40.0,
		"tones": [[0.0, 2400.0, 180.0, 12.0, 0.4, 0.0]],
		"noises": [[0.0, 10.0, 0.7, 0.1, 0.0]]},
	"switch": {"long": 0.12, "db": -14.0, "reach": 12.0,
		"tones": [[0.0, 1500.0, 900.0, 60.0, 0.3, 0.0]],
		"noises": [[0.0, 45.0, 0.5, 0.15, 0.0]]},
}

static var _made: Dictionary[String, AudioStreamWAV] = {}


static func play(cue: String, at: Vector3) -> void:
	if WorldSfx.silent or not CUES.has(cue):
		return
	if not _made.has(cue):
		_made[cue] = Maker._make(CUES[cue])
	WorldSfx.play_made(_made[cue], at, float(CUES[cue]["db"]), float(CUES[cue]["reach"]), 8.0)


## Made before the first blast, so nothing is worked out in the middle of one.
static func warm_up() -> void:
	if WorldSfx.silent:
		return
	for cue: String in CUES:
		if not _made.has(cue):
			_made[cue] = Maker._make(CUES[cue])


static func box(into: Node3D, at: Vector3, size: Vector3, coat: Material, turn := Vector3.ZERO) -> MeshInstance3D:
	var shown := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = size
	shown.mesh = cube
	shown.material_override = coat
	shown.position = at
	shown.rotation = turn
	shown.visibility_range_end = 150.0
	into.add_child(shown)
	return shown


static func solid(into: CollisionObject3D, at: Vector3, size: Vector3) -> CollisionShape3D:
	var holder := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = size
	holder.shape = block
	holder.position = at
	into.add_child(holder)
	return holder


static func bead(into: Node3D, at: Vector3, radius: float, coat: Material) -> MeshInstance3D:
	var shown := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	ball.radial_segments = 16
	ball.rings = 8
	shown.mesh = ball
	shown.material_override = coat
	shown.position = at
	shown.visibility_range_end = 150.0
	into.add_child(shown)
	return shown


## A lamp's coat: black but for its own light, so the glow keeps its colour.
static func glow(tint: Color, power := LED_GLOW) -> StandardMaterial3D:
	var coat := StandardMaterial3D.new()
	coat.albedo_color = tint.darkened(0.7)
	coat.metallic_specular = 0.0
	coat.emission_enabled = true
	coat.emission = tint
	coat.emission_energy_multiplier = power
	return coat


static func sparks(host: Node, at: Vector3, out: Vector3, count: int) -> void:
	var pool := Pool.of(host)
	if pool == null:
		return
	for i in count:
		pool.piece(Pool.Kind.SPARK, at, (out + any_way()).normalized() * randf_range(2.0, 8.0), Color("FFE2A8") if i % 3 else Color("9FE4FF"), 0.02, randf_range(0.25, 0.6), 9.0, 0.8, 2.2)


static func chips(host: Node, at: Vector3, out: Vector3, count: int, tint: Color, dust := 4) -> void:
	var pool := Pool.of(host)
	if pool == null:
		return
	for i in count:
		pool.piece(Pool.Kind.CHIP, at + any_way() * 0.2, out * randf_range(1.0, 5.0) + any_way() * 2.0, tint.lightened(0.12 * (i % 3)), randf_range(0.015, 0.045), randf_range(0.5, 0.9), 10.0, 0.6, 2.2)
	for i in dust:
		pool.piece(Pool.Kind.PUFF, at + any_way() * 0.3, out * randf_range(0.4, 1.6) + any_way() * 0.6, tint.lightened(0.35), randf_range(0.08, 0.2), randf_range(0.35, 0.7), -0.3, 2.5)


static func any_way() -> Vector3:
	return Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).limit_length(1.0)
