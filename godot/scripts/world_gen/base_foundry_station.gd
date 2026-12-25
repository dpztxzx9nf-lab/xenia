extends Node3D
## The foundry as it stands in a clan base: a workbench, a press and a furnace side by side on one
## slab, with their front to +z. Every tier is drawn anew from the same plan and is a bigger thing
## than the last one. While it runs the embers glow, the light flickers, the press goes up and down
## and sparks and smoke come off it. base_foundry.gd says when; this is only the look and the roar.

const Kit := preload("res://scripts/world_gen/poi_generator_mesh.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Tier := PoiBuilder.Tier

const NAMES: Array[String] = ["SCRAP BENCH", "HYDRAULIC PRESS", "REINFORCED SMELTER"]
## AgX bleaches a very bright orange, and glow does so to anything thin. So the bed of the fire is
## a deep ember that stays orange, and small hearts in it are over the glow threshold.
const EMBER := Color("983400")
const HEART := Color("FF4A0C")
const COLD := Color("2A211D")
const LIGHT := Color("FF7A34")
## How hard the embers glow while it runs. The picture's glow starts at WorldGrade.GLOW_FROM.
const GLOW_LEAST := 1.5
const GLOW_MOST := 2.3
const LIGHT_ENERGY: Array[float] = [1.8, 2.4, 3.2]
const SPARKS: Array[int] = [10, 18, 30]
const SEEN := 260.0
const DETAIL_SEEN := 120.0
const HEARD_FROM := 48.0
const PRESS_HIGH := 1.72
const PRESS_LOW := 1.3

static var _roar: AudioStreamWAV
static var _smoke_coat: StandardMaterial3D
static var _spark_coat: StandardMaterial3D

var tier := 0
var running := false
var embers: Array[MeshInstance3D] = []
var light: OmniLight3D
var sparks: CPUParticles3D
var smoke: Array[CPUParticles3D] = []
var piston: Node3D

var _coat: StandardMaterial3D  # One for all the embers of this one, as they flicker together,
var _heart: StandardMaterial3D  # and one for the hearts of them.
var _rig: Node3D
var _voice: AudioStreamPlayer3D
var _shapes: Array[Array] = []  # [shape, first tier, last tier]
var _seconds := 0.0


func _init() -> void:
	name = "Foundry"
	_coat = _make_coat(EMBER)
	_heart = _make_coat(HEART)
	# One body for good, so that only shapes change with the tier.
	var body := StaticBody3D.new()
	body.name = "Solid"
	body.set_meta(&"surface", "metal")
	add_child(body)
	for row: Array in [
		[Vector3(-1.38, 0.5, 0), Vector3(1.3, 1.0, 0.84), 1, 3],
		[Vector3(-0.05, 0.45, -0.05), Vector3(1.0, 0.9, 0.9), 1, 1],
		[Vector3(-0.05, 1.35, -0.05), Vector3(1.16, 2.7, 0.84), 2, 3],
		[Vector3(1.25, 0.47, -0.05), Vector3(1.36, 0.94, 1.16), 1, 1],
		[Vector3(1.25, 1.25, -0.05), Vector3(1.4, 2.5, 1.2), 2, 2],
		[Vector3(1.25, 1.5, 0), Vector3(1.66, 3.0, 1.66), 3, 3],
		[Vector3(0.4, 0.22, 0.78), Vector3(1.5, 0.44, 0.4), 3, 3],
	]:
		var shape := CollisionShape3D.new()
		var block := BoxShape3D.new()
		block.size = row[1]
		shape.shape = block
		shape.position = row[0]
		body.add_child(shape)
		_shapes.append([shape, row[2], row[3]])


func _ready() -> void:
	if _roar == null:
		_roar = _make_roar()
	_voice = AudioStreamPlayer3D.new()
	_voice.stream = _roar
	_voice.bus = WorldSfx.effects_bus()
	_voice.max_distance = HEARD_FROM
	_voice.unit_size = 6.0
	_voice.volume_db = -11.0
	_voice.position = Vector3(1.25, 1.0, 0)
	add_child(_voice)


static func _make_coat(tint: Color) -> StandardMaterial3D:
	var coat := Boot.matte(COLD)
	coat.metallic_specular = 0.0
	coat.emission_enabled = true
	coat.emission = tint
	coat.emission_energy_multiplier = 0.0
	return coat


func _burn(energy: float) -> void:
	for coat: StandardMaterial3D in [_coat, _heart]:
		coat.albedo_color = Color.BLACK if energy > 0.0 else COLD  # Lit, only by itself.
		coat.emission_energy_multiplier = energy


## Where the heat is, in the scene.
func hearth() -> Vector3:
	return global_transform * Vector3(1.25, 0.8, 1.1)


## Draw it as this tier. Does nothing when it already is.
func set_tier(to: int) -> void:
	to = clampi(to, 1, NAMES.size())
	if to == tier:
		return
	tier = to
	if _rig:
		remove_child(_rig)
		_rig.queue_free()
	embers.clear()
	smoke.clear()
	piston = null
	_rig = Node3D.new()
	_rig.name = "Tier%d" % tier
	add_child(_rig)
	var b := PoiBuilder.new(null, {"x": 0.0, "z": 0.0, "height": 0.0})
	_draw(b)
	for part: int in [PoiBuilder.DRAW_SHELL, PoiBuilder.DRAW_DETAIL]:
		var drawn := PoiStreamer._make_tier(b, part)
		for piece in drawn.get_children():
			if piece is MeshInstance3D:
				piece.visibility_range_end = SEEN if part == PoiBuilder.DRAW_SHELL else DETAIL_SEEN
		_rig.add_child(drawn)
	for row in _shapes:
		(row[0] as CollisionShape3D).disabled = tier < int(row[1]) or tier > int(row[2])
	_fit()
	Kit.words(_rig, NAMES[tier - 1], Vector3(-0.9, [1.95, 3.05, 3.3][tier - 1], 0.2), Kit.CREAM)
	var sign := _rig.get_child(-1) as Label3D
	sign.outline_size = 8
	sign.outline_modulate = Color(0, 0, 0, 0.8)
	_show()


## At once, both ways: a furnace that is shut down is dark in the same moment.
func run(on: bool) -> void:
	if on == running:
		return
	running = on
	_show()
	if _voice:
		if on:
			_voice.play()
		else:
			_voice.stop()


func roaring() -> bool:
	return _voice != null and _voice.playing


## How hard the embers glow right now. 0 while it is cold.
func glow() -> float:
	return _coat.emission_energy_multiplier


func _show() -> void:
	_burn(lerpf(GLOW_LEAST, GLOW_MOST, 0.5) if running else 0.0)
	if light:
		light.visible = running
		light.light_energy = LIGHT_ENERGY[tier - 1] if running else 0.0
	if sparks:
		sparks.emitting = running
		sparks.visible = running
	for puff in smoke:
		puff.emitting = running
		puff.visible = running
	if piston and not running:
		piston.position.y = PRESS_HIGH


## Every frame while someone is near enough to see it.
func animate(delta: float) -> void:
	if not running:
		return
	_seconds += delta
	# Three slow waves that never line up, for a fire that never repeats itself.
	var lick := 0.5 + 0.5 * (0.5 * sin(_seconds * 7.3) + 0.3 * sin(_seconds * 12.9 + 1.0) + 0.2 * sin(_seconds * 23.7))
	_burn(lerpf(GLOW_LEAST, GLOW_MOST, lick))
	light.light_energy = LIGHT_ENERGY[tier - 1] * lerpf(0.75, 1.2, lick)
	if piston:
		# Down hard, a moment on the billet, and slowly up again.
		var turn := fposmod(_seconds * (0.4 if tier == 2 else 0.6), 1.0)
		var down := smoothstep(0.0, 0.16, turn) - smoothstep(0.34, 0.9, turn)
		piston.position.y = lerpf(PRESS_HIGH, PRESS_LOW, down)


# The parts that move or glow

func _fit() -> void:
	match tier:
		1:
			_ember(Vector3(1.25, 0.9, 0.0), Vector3(0.9, 0.08, 0.66))
			for spot: Vector3 in [Vector3(1.0, 0.96, 0.12), Vector3(1.42, 0.97, -0.08), Vector3(1.24, 0.98, 0.18)]:
				_ember(spot, Vector3(0.16, 0.1, 0.13), _heart)
		2:
			_ember(Vector3(1.25, 0.78, 0.545), Vector3(0.74, 0.36, 0.05))
			_ember(Vector3(1.25, 0.64, 0.56), Vector3(0.7, 0.07, 0.05), _heart)
			_ember(Vector3(-0.05, 1.0, 0.0), Vector3(0.34, 0.08, 0.26))
		3:
			_ember(Vector3(1.25, 0.92, 0.79), Vector3(0.66, 0.46, 0.08))
			_ember(Vector3(1.25, 0.75, 0.81), Vector3(0.64, 0.09, 0.08), _heart)
			_ember(Vector3(-0.05, 1.0, 0.0), Vector3(0.34, 0.08, 0.26))
			_ember(Vector3(0.72, 0.395, 0.82), Vector3(0.86, 0.03, 0.15))  # In the trough.
			var melt := Kit.drum(_rig, Vector3(0.02, 0.43, 0.82), 0.19, 0.03, EMBER)
			melt.name = "Crucible"
			melt.material_override = _coat
			embers.append(melt)
	light = OmniLight3D.new()
	light.name = "Glow"
	light.light_color = LIGHT
	light.omni_range = [5.5, 7.0, 9.0][tier - 1]
	light.position = Vector3(1.2, 1.3, 1.25)
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 90.0
	light.distance_fade_length = 30.0
	_rig.add_child(light)
	sparks = _make_sparks(SPARKS[tier - 1])
	sparks.position = Vector3(1.25, 1.0 if tier < 3 else 1.1, [0.0, 0.6, 0.85][tier - 1])
	_rig.add_child(sparks)
	for spot in _vents():
		var puff := _make_smoke()
		puff.position = spot
		_rig.add_child(puff)
		smoke.append(puff)
	if tier >= 2:
		piston = Node3D.new()
		piston.name = "Piston"
		piston.position.y = PRESS_HIGH
		_rig.add_child(piston)
		Kit.drum(piston, Vector3(-0.05, 0.36, 0), 0.09, 0.72, Kit.STEEL)
		Kit.box(piston, Vector3(-0.05, -0.08, 0), Vector3(0.5, 0.2, 0.44), Kit.SLATE)
		Kit.box(piston, Vector3(-0.05, -0.2, 0), Vector3(0.42, 0.06, 0.36), Kit.STEEL)


func _vents() -> Array[Vector3]:
	match tier:
		1:
			return [Vector3(1.25, 3.0, -0.4)]
		2:
			return [Vector3(1.25, 3.5, -0.5)]
	return [Vector3(0.62, 4.4, -0.72), Vector3(1.88, 4.4, -0.72)]


func _ember(at: Vector3, size: Vector3, coat := _coat) -> void:
	var piece := Kit.box(_rig, at, size, EMBER)
	piece.name = "Ember%d" % embers.size()
	piece.material_override = coat
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	embers.append(piece)


## All in its own space, so nothing is left behind when the floating origin moves.
static func _make_sparks(amount: int) -> CPUParticles3D:
	if _spark_coat == null:
		_spark_coat = Boot.unshaded(WorldGrade.hot(Color("FFA040"), 2.0))
	var made := CPUParticles3D.new()
	made.name = "Sparks"
	made.emitting = false
	made.local_coords = true
	made.amount = amount
	made.lifetime = 0.9
	made.randomness = 0.6
	made.direction = Vector3(0, 1, 0.5)
	made.spread = 34.0
	made.gravity = Vector3(0, -3.6, 0)
	made.initial_velocity_min = 1.4
	made.initial_velocity_max = 3.4
	made.scale_amount_min = 0.5
	made.scale_amount_max = 1.2
	made.scale_amount_curve = _curve(1.0, 0.0)
	var speck := BoxMesh.new()
	speck.size = Vector3.ONE * 0.03
	speck.material = _spark_coat
	made.mesh = speck
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.visibility_range_end = DETAIL_SEEN
	return made


static func _make_smoke() -> CPUParticles3D:
	if _smoke_coat == null:
		_smoke_coat = Boot.unshaded(Color(0.36, 0.34, 0.33, 0.42))
		_smoke_coat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var made := CPUParticles3D.new()
	made.name = "Smoke"
	made.emitting = false
	made.local_coords = true
	made.amount = 12
	made.lifetime = 2.6
	made.randomness = 0.3
	made.direction = Vector3.UP
	made.spread = 10.0
	made.gravity = Vector3(0.25, 0.3, 0.0)
	made.initial_velocity_min = 0.6
	made.initial_velocity_max = 1.1
	made.scale_amount_min = 0.7
	made.scale_amount_max = 1.3
	made.scale_amount_curve = _curve(0.35, 1.0, 0.0)
	var puff := SphereMesh.new()
	puff.radius = 0.24
	puff.height = 0.48
	puff.radial_segments = 8
	puff.rings = 4
	puff.material = _smoke_coat
	made.mesh = puff
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.visibility_range_end = SEEN
	return made


static func _curve(from: float, to: float, last := -1.0) -> Curve:
	var made := Curve.new()
	made.add_point(Vector2(0, from))
	made.add_point(Vector2(0.65 if last >= 0.0 else 1.0, to))
	if last >= 0.0:
		made.add_point(Vector2(1, last))
	return made


# The parts that stand still

func _draw(b: PoiBuilder) -> void:
	b.group(&"Foundry")
	b.box(Vector3(0, -0.12, 0.03), Vector3(4.5, 0.44, 2.3), P.CONCRETE_DARK)
	b.push(0, 0.1, 0)
	_draw_bench(b)
	if tier == 1:
		_draw_anvil(b)
		_draw_forge(b)
	else:
		_draw_press(b)
		if tier == 2:
			_draw_furnace(b)
		else:
			_draw_smelter(b)
	b.pop()


## Steel bench, vise and a rack of tools. It gains a drawer block and a parts bin with the tiers.
func _draw_bench(b: PoiBuilder) -> void:
	b.push(-1.38, 0, 0)
	b.box(Vector3(0, 0.88, 0), Vector3(1.3, 0.09, 0.82), P.STEEL_DARK)
	for x: float in [-0.56, 0.56]:
		for z: float in [-0.33, 0.33]:
			b.box(Vector3(x, 0.42, z), Vector3(0.09, 0.84, 0.09), P.SLATE)
	b.box(Vector3(0, 0.24, 0), Vector3(1.14, 0.05, 0.68), P.TIMBER_DARK)
	b.box(Vector3(0, 1.32, -0.39), Vector3(1.26, 0.74, 0.05), P.RUST if tier == 1 else P.SLATE)
	var was := b.use(Tier.DETAIL)
	# The vise.
	b.box(Vector3(-0.4, 0.97, 0.24), Vector3(0.2, 0.09, 0.26), P.NAVY)
	b.box(Vector3(-0.4, 1.08, 0.17), Vector3(0.24, 0.15, 0.07), P.NAVY)
	b.box(Vector3(-0.4, 1.08, 0.31), Vector3(0.24, 0.15, 0.07), P.NAVY)
	b.pipe(Vector3(-0.4, 1.04, 0.34), Vector3(-0.4, 1.04, 0.5), 0.022, P.STEEL)
	b.pipe(Vector3(-0.5, 1.04, 0.48), Vector3(-0.3, 1.04, 0.48), 0.014, P.STEEL)
	# Hammer, tongs, saw and spanner on the rack.
	for k in 4:
		var x := -0.45 + k * 0.29
		b.box(Vector3(x, 1.3, -0.35), Vector3(0.035, 0.36, 0.03), P.TIMBER if k % 2 == 0 else P.STEEL)
		b.box(Vector3(x, 1.49, -0.34), Vector3([0.17, 0.07, 0.12, 0.1][k], 0.07, 0.05), P.STEEL)
	# Cut plate and pipe, waiting.
	b.box(Vector3(0.28, 0.94, 0.1), Vector3(0.42, 0.03, 0.34), P.RUST, Basis(Vector3.UP, 0.3))
	b.box(Vector3(0.24, 0.97, 0.08), Vector3(0.3, 0.03, 0.26), P.STEEL, Basis(Vector3.UP, -0.2))
	for k in 3:
		b.pipe(Vector3(-0.5, 0.31 + 0.01 * k, -0.16 + k * 0.13), Vector3(0.44, 0.31, -0.18 + k * 0.13), 0.045, P.RUST if k % 2 else P.STEEL_DARK)
	if tier >= 2:
		for k in 3:
			b.box(Vector3(0.3, 0.74 - k * 0.2, 0.3), Vector3(0.52, 0.17, 0.2), P.RED)
			b.box(Vector3(0.3, 0.74 - k * 0.2, 0.41), Vector3(0.2, 0.03, 0.02), P.STEEL)
	if tier >= 3:
		b.box(Vector3(0, 1.72, -0.36), Vector3(1.3, 0.09, 0.14), P.MUSTARD)
	b.use(was)
	b.pop()


## Where the press will go: an anvil on a stump, and scrap.
func _draw_anvil(b: PoiBuilder) -> void:
	b.push(-0.05, 0, 0)
	b.turned([Vector2(0, 0), Vector2(0.27, 0), Vector2(0.24, 0.52), Vector2(0, 0.52)], 10, [P.TIMBER_DARK, P.TIMBER_DARK, P.TIMBER_LIGHT])
	b.box(Vector3(0, 0.57, 0), Vector3(0.34, 0.1, 0.22), P.CHARCOAL)
	b.box(Vector3(0, 0.67, 0), Vector3(0.18, 0.12, 0.15), P.CHARCOAL)
	b.box(Vector3(0, 0.78, 0), Vector3(0.44, 0.12, 0.2), P.STEEL_DARK)
	b.bar(Vector3(0.2, 0.79, 0), Vector3(0.42, 0.81, 0), 0.1, 0.07, P.STEEL_DARK)
	var was := b.use(Tier.DETAIL)
	b.box(Vector3(-0.3, 0.1, -0.32), Vector3(0.5, 0.05, 0.3), P.RUST, Basis.from_euler(Vector3(0.3, 0.5, 0.2)))
	b.box(Vector3(0.24, 0.12, -0.34), Vector3(0.36, 0.2, 0.24), P.STEEL_DARK, Basis.from_euler(Vector3(0.1, -0.4, 0.3)))
	b.use(was)
	b.pop()


## Tier 1: a brick charcoal forge under a sheet-iron hood.
func _draw_forge(b: PoiBuilder) -> void:
	b.push(1.25, 0, -0.05)
	b.box(Vector3(0, 0.36, 0), Vector3(1.3, 0.72, 1.1), P.BRICK)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * 0.57, 0.78, 0), Vector3(0.16, 0.14, 1.1), P.BRICK_DARK)
		b.box(Vector3(0, 0.78, side * 0.46), Vector3(1.0, 0.14, 0.18), P.BRICK_DARK)
		b.box(Vector3(side * 0.56, 1.2, -0.46), Vector3(0.07, 0.8, 0.07), P.CHARCOAL)
	b.hull(PoiBuilder.corners_of(Rect2(-0.66, -0.55, 1.32, 0.86), 1.58, Rect2(-0.17, -0.52, 0.34, 0.34), 2.05), P.STEEL_DARK, false)
	b.pipe(Vector3(0, 2.0, -0.35), Vector3(0, 2.85, -0.35), 0.13, P.CHARCOAL, 10)
	var was := b.use(Tier.DETAIL)
	for row in 3:
		for k in 4:
			b.box(Vector3(-0.48 + k * 0.32 + (row % 2) * 0.08, 0.14 + row * 0.22, 0.555), Vector3(0.27, 0.15, 0.03), P.BRICK_DARK if (k + row) % 3 else P.BRICK.lightened(0.1))
	b.bar(Vector3(-0.5, 0.9, 0.5), Vector3(0.1, 0.9, 0.2), 0.03, 0.03, P.STEEL)
	b.box(Vector3(0.58, 0.18, 0.72), Vector3(0.36, 0.36, 0.26), P.CHARCOAL, Basis(Vector3.UP, 0.2))
	b.use(was)
	b.pop()


## Two columns, a crown with the cylinder in it, and a bed for the billet.
func _draw_press(b: PoiBuilder) -> void:
	b.push(-0.05, 0, 0)
	var steel := P.MUSTARD if tier == 2 else P.SLATE
	b.box(Vector3(0, 0.12, 0), Vector3(1.14, 0.24, 0.84), P.CHARCOAL)
	b.box(Vector3(0, 0.52, 0), Vector3(0.66, 0.62, 0.56), P.SLATE)
	b.box(Vector3(0, 0.82, 0), Vector3(0.8, 0.09, 0.62), P.STEEL)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * 0.47, 1.25, 0), Vector3(0.18, 2.3, 0.4), steel)
	b.box(Vector3(0, 2.36, 0), Vector3(1.16, 0.36, 0.52), steel)
	b.turned([Vector2(0, 0), Vector2(0.2, 0), Vector2(0.2, 0.5), Vector2(0.13, 0.62), Vector2(0, 0.62)], 12, [P.STEEL_DARK], Vector3(0, 2.05, 0))
	b.turned([Vector2(0, 0), Vector2(0.16, 0), Vector2(0.16, 0.34), Vector2(0, 0.38)], 12, [P.RED], Vector3(0, 2.52, 0))
	var was := b.use(Tier.DETAIL)
	for side: float in [-1.0, 1.0]:
		for k in 5:
			b.box(Vector3(side * 0.47, 0.5 + k * 0.42, 0.21), Vector3(0.06, 0.06, 0.03), P.CHARCOAL)
		b.box(Vector3(side * 0.34, 2.36, 0.27), Vector3(0.14, 0.24, 0.02), P.CHARCOAL, Basis(Vector3.BACK, 0.5))
	b.box(Vector3(0, 2.36, 0.27), Vector3(0.14, 0.24, 0.02), P.CHARCOAL, Basis(Vector3.BACK, 0.5))
	# The hose down to its pump, and a gauge.
	b.pipe(Vector3(0.16, 2.7, -0.1), Vector3(0.64, 2.5, -0.3), 0.03, P.RUBBER)
	b.pipe(Vector3(0.64, 2.5, -0.3), Vector3(0.62, 0.3, -0.34), 0.03, P.RUBBER)
	b.turned([Vector2(0, 0), Vector2(0.09, 0), Vector2(0.09, 0.04), Vector2(0, 0.04)], 12, [P.WHITE], Vector3(-0.47, 1.62, 0.21), Basis(Vector3.RIGHT, PI * 0.5))
	b.use(was)
	b.pop()


## Two hoppers side by side that feed whatever stands below them.
func _draw_hoppers(b: PoiBuilder, low: float, z: float) -> void:
	for side: float in [-1.0, 1.0]:
		var x := side * 0.34
		b.hull(PoiBuilder.corners_of(Rect2(x - 0.1, z - 0.1, 0.2, 0.2), low, Rect2(x - 0.31, z - 0.31, 0.62, 0.62), low + 0.52), P.TEAL if tier == 2 else P.STEEL_DARK, false)
		b.box(Vector3(x, low + 0.56, z), Vector3(0.68, 0.08, 0.68), P.CHARCOAL)
		b.box(Vector3(x, low - 0.1, z), Vector3(0.2, 0.3, 0.2), P.STEEL_DARK)
		var was := b.use(Tier.DETAIL)
		for k in 3:
			b.box(Vector3(x - 0.14 + k * 0.14, low + 0.64, z + 0.1 - k * 0.1), Vector3(0.24, 0.09, 0.16), [P.RUST, P.STEEL, P.STEEL_DARK][k], Basis.from_euler(Vector3(0.4 * k, 0.7 * k, 0.3)))
		b.use(was)


## Tier 2: a steel-cased furnace with a mouth, fed by the two hoppers.
func _draw_furnace(b: PoiBuilder) -> void:
	b.push(1.25, 0, -0.05)
	b.box(Vector3(0, 0.76, 0), Vector3(1.34, 1.52, 1.1), P.SLATE)
	b.box(Vector3(0, 0.1, 0), Vector3(1.42, 0.2, 1.18), P.BRICK_DARK)
	b.box(Vector3(0, 1.56, 0), Vector3(1.42, 0.1, 1.18), P.CHARCOAL)
	_draw_hoppers(b, 1.8, 0.14)
	b.pipe(Vector3(0, 1.5, -0.45), Vector3(0, 3.35, -0.45), 0.15, P.STEEL_DARK, 10)
	b.pipe(Vector3(0, 3.2, -0.45), Vector3(0, 3.34, -0.45), 0.2, P.CHARCOAL, 10)
	_draw_mouth(b, 0.68, 0.56, 0.42, 0.24)
	b.pop()


## The frame round a furnace mouth.
func _draw_mouth(b: PoiBuilder, y: float, z: float, half_wide: float, half_tall: float) -> void:
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * half_wide, y, z), Vector3(0.12, half_tall * 2.0 + 0.12, 0.14), P.CHARCOAL)
		b.box(Vector3(0, y + side * half_tall, z), Vector3(half_wide * 2.0, 0.12, 0.14), P.CHARCOAL)
	for k in 3:
		b.box(Vector3((k - 1) * half_wide * 0.5, y, z + 0.05), Vector3(0.035, half_tall * 2.0, 0.035), P.CHARCOAL)


## Tier 3: an armored blast furnace with a dome, two stacks, a slag trough and a crucible.
func _draw_smelter(b: PoiBuilder) -> void:
	b.push(1.25, 0, 0)
	b.turned([Vector2(0, 0), Vector2(0.86, 0), Vector2(0.86, 0.22), Vector2(0.78, 0.22), Vector2(0.78, 1.3), Vector2(0.72, 1.62), Vector2(0.56, 1.92), Vector2(0.3, 2.12), Vector2(0, 2.18)], 16,
		[P.CONCRETE_DARK, P.BRICK_DARK, P.CHARCOAL, P.SLATE, P.SLATE, P.STEEL_DARK, P.STEEL_DARK, P.STEEL_DARK])
	for y: float in [0.34, 1.3]:
		b.turned([Vector2(0.78, y - 0.07), Vector2(0.83, y - 0.07), Vector2(0.83, y + 0.07), Vector2(0.78, y + 0.07)], 16, [P.MUSTARD if y > 1.0 else P.STEEL_DARK])
	# Plates of armor on its flanks.
	for turn: float in [-1.15, 1.15]:
		b.box(Basis(Vector3.UP, turn) * Vector3(0, 0.82, 0.79), Vector3(0.62, 0.78, 0.07), P.STEEL_DARK, Basis(Vector3.UP, turn))
	_draw_mouth(b, 0.82, 0.78, 0.38, 0.28)
	_draw_hoppers(b, 2.24, 0.1)
	for side: float in [-1.0, 1.0]:
		var x := side * 0.63
		b.pipe(Vector3(x, 0.9, -0.72), Vector3(x, 4.2, -0.72), 0.15, P.STEEL_DARK, 10)
		b.pipe(Vector3(x, 4.05, -0.72), Vector3(x, 4.24, -0.72), 0.21, P.MUSTARD, 10)
		b.pipe(Vector3(x, 2.2, -0.72), Vector3(x, 2.32, -0.72), 0.19, P.CHARCOAL, 10)
		b.pipe(Vector3(side * 0.4, 1.3, -0.4), Vector3(x, 1.3, -0.72), 0.13, P.CHARCOAL, 8)
	var was := b.use(Tier.DETAIL)
	for k in 16:
		var turn := TAU * (k + 0.5) / 16.0
		b.box(Basis(Vector3.UP, turn) * Vector3(0, 1.3, 0.84), Vector3(0.05, 0.05, 0.03), P.CHARCOAL, Basis(Vector3.UP, turn))
	b.use(was)
	b.pop()
	# The trough runs from below the mouth to the crucible in front of the press.
	b.box(Vector3(0.74, 0.2, 0.82), Vector3(0.98, 0.14, 0.3), P.CHARCOAL)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(0.74, 0.29, 0.82 + side * 0.125), Vector3(0.98, 0.09, 0.06), P.STEEL_DARK)
	for x: float in [0.36, 1.1]:
		b.box(Vector3(x, 0.07, 0.82), Vector3(0.1, 0.14, 0.24), P.BRICK_DARK)
	b.turned([Vector2(0, 0), Vector2(0.17, 0), Vector2(0.24, 0.36), Vector2(0.19, 0.36), Vector2(0.17, 0.28), Vector2(0, 0.28)], 14, [P.CHARCOAL, P.STEEL_DARK, P.STEEL, P.CHARCOAL, P.CHARCOAL], Vector3(0.02, 0, 0.82))


## Two seconds of fire under a blower that joins up with itself: every tone fits whole turns into it.
static func _make_roar() -> AudioStreamWAV:
	var rate := 11025
	var samples := rate * 2
	var data := PackedByteArray()
	data.resize(samples * 2)
	var tones: Array[Vector3] = []  # Hertz, how loud, and where it starts.
	for k in 9:
		tones.append(Vector3([41.0, 58.5, 83.0, 117.5, 151.0, 203.5, 268.0, 341.5, 455.0][k], 0.26 / (1.0 + k * 0.34), k * 1.7))
	for i in samples:
		var t := float(i) / rate
		var wave := 0.0
		for tone in tones:
			wave += sin(TAU * tone.x * t + tone.z + 1.4 * sin(TAU * t * (1.0 + fposmod(tone.z, 3.0) - fposmod(fposmod(tone.z, 3.0), 0.5)))) * tone.y
		data.encode_s16(i * 2, int(clampf(wave, -1.0, 1.0) * 21000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = samples
	return wav
