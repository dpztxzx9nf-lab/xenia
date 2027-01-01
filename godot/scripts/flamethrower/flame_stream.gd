extends Node3D
## What comes out of a flamethrower: a rope of solid flame that is fast and thin at the nozzle, and
## slows, swells and rises further out. One for each player who has one. Only what is seen and heard.

const Cell := preload("res://scripts/fire_grid/fire_cell.gd")
const Pool := preload("res://scripts/combat_vfx_pool.gd")

const REACH := 8.0  # Metres, on the level.
const MOST := 48
const EVERY := 0.018
const LIFE := 0.52
const SPEED := 25.0
const DRAG := 2.6
const RISES := 5.0
const WANDER := 0.055
const THIN := 0.15
const WIDE := 1.75
const LIGHT := 5.0
const LIGHT_REACH := 11.0

var burning := false

var _outer := MultiMeshInstance3D.new()
var _inner := MultiMeshInstance3D.new()
var _light := OmniLight3D.new()
var _voice: Node
var _spots := PackedVector3Array()
var _ways := PackedVector3Array()
var _ages := PackedFloat32Array()
var _ends := PackedFloat32Array()
var _next := 0
var _owed := 0.0
var _clock := 0.0
var _live := false

static var _roar: AudioStreamWAV


## `mine` is this game's own player, who hears it from no direction.
func _init(mine := false) -> void:
	name = "FlameStream"
	_voice = AudioStreamPlayer.new() if mine else AudioStreamPlayer3D.new()


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_spots.resize(MOST)
	_ways.resize(MOST)
	_ages.resize(MOST)
	_ends.resize(MOST)
	_ages.fill(LIFE)
	_ends.fill(1.0)
	for row: Array in [[_outer, "flame"], [_inner, "core"]]:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = Cell.tongue()
		many.instance_count = MOST + 1  # The last one never leaves the nozzle.
		many.custom_aabb = AABB(Vector3.ONE * -14.0, Vector3.ONE * 28.0)
		var shown: MultiMeshInstance3D = row[0]
		shown.multimesh = many
		shown.material_override = Cell.coat(row[1])
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shown.visible = false
		add_child(shown)
	_light.light_color = Color("FF8E36")
	_light.omni_range = LIGHT_REACH
	_light.omni_attenuation = 1.1
	_light.shadow_enabled = false
	_light.visible = false
	add_child(_light)
	if _roar == null:
		_roar = load("res://audio/weapons/flamethrower_loop.wav") as AudioStreamWAV
		if _roar:
			_roar.loop_mode = AudioStreamWAV.LOOP_FORWARD
			_roar.loop_end = int(_roar.get_length() * _roar.mix_rate)
	if not WorldSfx.silent:
		_voice.stream = _roar
		_voice.bus = WorldSfx.effects_bus()
		_voice.volume_db = -5.0
		if _voice is AudioStreamPlayer3D:
			_voice.unit_size = 9.0
			_voice.max_distance = 120.0
		add_child(_voice)
	else:
		_voice.free()


func is_live() -> bool:
	return _live


## Every drawn frame: whether it is on, where the nozzle is, which way it points, and how far away the
## first solid thing is.
func feed(delta: float, on: bool, from: Vector3, way: Vector3, blocked := INF) -> void:
	if on != burning:
		burning = on
		if is_instance_valid(_voice) and _voice.is_inside_tree():
			if on:
				_voice.play(randf() * 0.8)
			else:
				_voice.stop()
		if on:
			_owed = EVERY
			_live = true
	if not _live:
		return
	_clock += delta
	global_transform = Transform3D(Basis.IDENTITY, from)
	if on:
		_owed += delta
		while _owed >= EVERY:
			_owed -= EVERY
			_spots[_next] = from + way * 0.02
			_ways[_next] = (way + Vector3(randf_range(-WANDER, WANDER), randf_range(-WANDER, WANDER), randf_range(-WANDER, WANDER))).normalized() * SPEED * randf_range(0.88, 1.08)
			_ages[_next] = _owed
			_ends[_next] = blocked
			_spots[_next] += _ways[_next] * _owed
			_next = (_next + 1) % MOST
	_live = on
	for i in MOST:
		var age := _ages[i]
		if age >= LIFE:
			_hide(i)
			continue
		_live = true
		age += delta
		_ages[i] = age
		var speed := _ways[i]
		speed *= exp(-DRAG * delta)
		speed.y += RISES * delta * smoothstep(0.12, LIFE, age)
		if _ends[i] < 9.0 and (_spots[i] - from).dot(way) > _ends[i] - 0.25:
			# It spreads out over whatever it meets.
			speed = speed.slide(way) + Vector3(randf_range(-1, 1), randf_range(0.0, 1.0), randf_range(-1, 1)) * 40.0 * delta
		_ways[i] = speed
		_spots[i] += speed * delta
		var share := age / LIFE
		var size := lerpf(THIN, WIDE, pow(share, 0.75)) * (1.0 - smoothstep(0.72, 1.0, share)) * (1.0 + 0.16 * sin(_clock * 31.0 + i * 2.3))
		var along := speed.normalized() if speed.length() > 0.5 else Vector3.UP
		# Late flames stand up, early ones lie along the jet.
		along = along.lerp(Vector3.UP, 0.55 * smoothstep(0.45, 1.0, share)).normalized()
		var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
		var long := size * lerpf(3.8, 1.25, sqrt(share))
		var at := _spots[i] - from - along * long * 0.4
		_outer.multimesh.set_instance_transform(i, Transform3D(Basis(side * size, along * long, side.cross(along) * size), at))
		var core := size * lerpf(0.72, 0.42, share)
		_inner.multimesh.set_instance_transform(i, Transform3D(Basis(side * core, along * long * 0.8, side.cross(along) * core), at + along * long * 0.03))
	if on:
		var up := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
		var wide := THIN * (0.95 + 0.20 * sin(_clock * 43.0))
		var out := minf(0.72 + 0.12 * sin(_clock * 29.0), maxf(blocked, 0.2))
		_outer.multimesh.set_instance_transform(MOST, Transform3D(Basis(up * wide, way * out, up.cross(way) * wide), way * -0.03))
		_inner.multimesh.set_instance_transform(MOST, Transform3D(Basis(up * wide * 0.66, way * out * 0.9, up.cross(way) * wide * 0.66), way * -0.02))
	else:
		_hide(MOST)
	_outer.visible = _live
	_inner.visible = _live
	_light.visible = _live
	_light.position = way * minf(3.0, blocked * 0.6)
	_light.light_energy = LIGHT * (0.85 + 0.15 * sin(_clock * 37.0)) * (1.0 if on else 0.45)


func _hide(i: int) -> void:
	_outer.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0005), Vector3.ZERO))
	_inner.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0005), Vector3.ZERO))
