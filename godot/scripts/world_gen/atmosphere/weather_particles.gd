class_name WeatherParticles
extends MeshInstance3D
## One kind of falling or drifting weather, all of it in one small mesh and one draw call.
## The shader keeps it around whichever camera is looking, so there is nothing to emit,
## simulate or follow. Only a client that draws ever makes one.

enum Kind { SNOW, RAIN, DUST, SPINDRIFT }

## Pieces, metres along the box, fall, share of the wind, half width, half length, sway, opacity.
const MAKE: Array[Dictionary] = [
	{"named": "Snow", "count": 2500, "box": 32.0, "fall": 1.5, "wind": 0.35, "size": Vector2(0.05, 0.05), "sway": 0.35, "alpha": 0.95},
	{"named": "Rain", "count": 2200, "box": 32.0, "fall": 21.0, "wind": 0.6, "size": Vector2(0.008, 0.55), "sway": 0.0, "alpha": 0.5},
	{"named": "Dust", "count": 450, "box": 32.0, "fall": 0.12, "wind": 0.45, "size": Vector2(0.022, 0.022), "sway": 0.5, "alpha": 0.7},
	# Snow that a blizzard drives along the ground rather than lets fall.
	{"named": "Spindrift", "count": 2500, "box": 16.0, "fall": 2.6, "wind": 0.85, "size": Vector2(0.016, 0.22), "sway": 0.25, "alpha": 0.85},
]
## The slowest whole number of boxes after which every speed in the shader lines up again.
const WRAP := 4.0
const HIDDEN := 0.004
const Quality := preload("res://scripts/graphics_quality.gd")

var kind := Kind.SNOW

var _paint := ShaderMaterial.new()
var _drift := Vector3.ZERO
var _phase := 0.0


func _init(what: Kind) -> void:
	kind = what
	var make := MAKE[kind]
	name = make["named"]
	top_level = true
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader places it, so the box it is culled by must be everywhere.
	custom_aabb = AABB(Vector3.ONE * -50000.0, Vector3.ONE * 100000.0)
	mesh = _scatter(make["count"], 7100 + kind)
	_paint.shader = load("res://scripts/world_gen/atmosphere/weather_particles.gdshader")
	_paint.set_shader_parameter("box", make["box"])
	_paint.set_shader_parameter("size", make["size"])
	_paint.set_shader_parameter("sway", make["sway"])
	_paint.set_shader_parameter("streak", 1.0 if kind == Kind.RAIN or kind == Kind.SPINDRIFT else 0.0)
	material_override = _paint


## Move it on and show this much of it, 0 to 1. `cover` is WeatherCover's map: nothing falls below it.
func advance(delta: float, amount: float, wind: Vector3, tint: Color, cover: Texture2D = null) -> void:
	if kind == Kind.RAIN or kind == Kind.SPINDRIFT:
		amount *= rain_share(String(Settings.get_value("quality")))
	visible = amount > HIDDEN
	if not visible:
		return
	var make := MAKE[kind]
	var velocity: Vector3 = wind * make["wind"] + Vector3.DOWN * make["fall"]
	var wrap: float = make["box"] * WRAP
	_drift = (_drift + velocity * delta).posmod(wrap)
	_phase = fposmod(_phase + delta * 1.3, TAU)
	tint.a = make["alpha"]
	_paint.set_shader_parameter("drift", _drift)
	_paint.set_shader_parameter("velocity", velocity)
	_paint.set_shader_parameter("sway_phase", _phase)
	_paint.set_shader_parameter("amount", amount)
	_paint.set_shader_parameter("tint", tint)
	_paint.set_shader_parameter("covered", cover != null)
	_paint.set_shader_parameter("cover", cover)


## How much of the rain each graphics preset draws.
static func rain_share(quality: String) -> float:
	return float(Quality.PRESETS.get(quality, Quality.PRESETS["High"])["rain"])


static func _scatter(count: int, dice: int) -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = dice
	var seeds := PackedVector3Array()
	var corners := PackedVector2Array()
	var extras := PackedVector2Array()
	var order := PackedInt32Array()
	for i in count:
		var spot := Vector3(random.randf(), random.randf(), random.randf())
		# Ranks are even, so half the amount is exactly half the pieces.
		var extra := Vector2((i + 0.5) / count, random.randf())
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			seeds.append(spot)
			corners.append(corner)
			extras.append(extra)
		for k: int in [0, 1, 2, 0, 2, 3]:
			order.append(i * 4 + k)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = seeds
	arrays[Mesh.ARRAY_TEX_UV] = corners
	arrays[Mesh.ARRAY_TEX_UV2] = extras
	arrays[Mesh.ARRAY_INDEX] = order
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return made
