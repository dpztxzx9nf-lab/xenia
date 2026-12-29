extends Node3D
## A burning signal canister: colored smoke by day, and by night a flare that lights the smoke from
## below. It stands on the ground beside what it marks, never around it. Without its canister it is the
## smoke of something that burns.

const SHADER := preload("res://shaders/signal_smoke.gdshader")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Meshes := preload("res://scripts/world_gen/supply_drops/supply_drop_meshes.gd")

const PUFFS := 96
const RISE := 5.0  # Seconds until the column stands.
const FIRE := Color("FF3A1A")
const LEAN := 1.6  # Metres that the top drifts for each metre a second of wind,
const LEAN_MOST := 22.0
const LEAN_LEAST := Vector2(5.0, 2.5)  # and in still air.

var tall := 80.0
var share := 0.0
var night := false

var _paint := ShaderMaterial.new()
var _column := MultiMeshInstance3D.new()
var _ember: MeshInstance3D
var _light := OmniLight3D.new()
var _age := 0.0
var _reach := 9.0

static var _quad: QuadMesh


func setup(tint: Color, height := 80.0, wide := 3.4, wind := Vector3.ZERO, canned := true) -> void:
	tall = height
	var drift := Vector2(wind.x, wind.z) * LEAN + LEAN_LEAST
	drift = drift.limit_length(minf(LEAN_MOST, height * 0.35))
	if _quad == null:
		_quad = QuadMesh.new()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _quad
	many.instance_count = PUFFS
	for i in PUFFS:
		many.set_instance_transform(i, Transform3D.IDENTITY)
	_paint.shader = SHADER
	for row: Array in [[&"tint", tint], [&"fire", FIRE], [&"tall", height], [&"wide", wide], [&"lean", drift], [&"count", float(PUFFS)], [&"seconds", 12.0 + height * 0.17], [&"share", 0.0]]:
		_paint.set_shader_parameter(row[0], row[1])
	_column.name = "Column"
	_column.multimesh = many
	_column.material_override = _paint
	_column.position.y = 0.24
	_column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var side := wide * 2.0 + 3.0
	_column.custom_aabb = AABB(Vector3(minf(drift.x, 0.0) - side, -1.0, minf(drift.y, 0.0) - side), Vector3(absf(drift.x) + side * 2.0, height + side, absf(drift.y) + side * 2.0))
	add_child(_column)
	if canned:
		add_child(Meshes.canister())
	_ember = Meshes.cyl(0.036, 0.05, FIRE, true, Meshes.GLOW_FIRE)
	_ember.name = "Ember"
	_ember.position.y = 0.245
	_ember.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ember)
	_light.light_color = FIRE
	_light.omni_range = _reach
	_light.shadow_enabled = false
	_light.position.y = 0.7
	add_child(_light)
	set_night(false)


## Dark enough for the flare to do the work.
func set_night(on: bool) -> void:
	night = on
	_ember.visible = on
	_light.visible = on


func tick(delta: float) -> void:
	_age += delta
	if share < 1.0:
		share = minf(share + delta / RISE, 1.0)
		_paint.set_shader_parameter(&"share", ease(share, 0.6))
	var burn := 0.0
	if night:
		# It gutters a little. With flashes turned down it burns evenly.
		burn = 1.0 if HUD_PREFS.reduced_flashes() else 0.86 + 0.1 * sin(_age * 11.0) + 0.06 * sin(_age * 23.0 + 1.0)
		_light.light_energy = 3.0 * burn
	_paint.set_shader_parameter(&"flare", burn * 1.7)


func stand_at_once() -> void:
	share = 1.0
	_paint.set_shader_parameter(&"share", 1.0)


func glow_energy() -> float:
	return Meshes.GLOW_FIRE if night else 0.0
