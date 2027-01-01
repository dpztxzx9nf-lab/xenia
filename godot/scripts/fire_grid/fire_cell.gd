extends Node3D
## One square of ground on fire: solid, glowing tongues of flame that lean with the wind, embers
## that rise off them, and the black patch that is left. fire_spread_manager.gd lights it, says
## how fast it burns, and puts it away.

enum State { BURNING, CHARRED }

const PropMeshes := preload("res://scripts/world_gen/interactive_props/prop_meshes.gd")

const SIZE := 2.5  # Metres from one cell to the next.
const REACH := 1.7  # Who is this near to the middle is in the fire.
const TONGUES := 6
const CORES := 6
const EMBERS := 7
const FLAME_GLOW := 1.3
const CORE_GLOW := 1.6
const EMBER_GLOW := 1.8
const FLAME := Color("FF2A00")
const CORE := Color("FFA200")
const EMBER := Color("FF6A00")
const GROW_TIME := 0.7
const LOW_FROM := 0.45  # It shrinks over this last share of its fuel.
const SEEN_FROM := 320.0
const EMBER_LIFE := 1.5

var key := Vector2i.ZERO
var state := State.BURNING
## Seconds it still burns in dry weather, and what it started with.
var fuel := 0.0
var fuel_full := 1.0
## How keenly it lights its neighbours. Each one it lights is a little less keen.
var vigor := 1.0
var intensity := 1.0
var age := 0.0
var charred_for := 0.0
var source_kind := "generic"

var flames := MultiMeshInstance3D.new()
var cores := MultiMeshInstance3D.new()
var embers := MultiMeshInstance3D.new()
var char_mark := MeshInstance3D.new()

var _spots := PackedVector3Array()
var _sizes := PackedFloat32Array()
var _built := false

static var _tongue: ArrayMesh
static var _coats: Dictionary[String, StandardMaterial3D] = {}
static var _scorch: Material


func _init() -> void:
	name = "FireCell"


## Set this square alight. `up` is the way the ground faces.
func light(where: Vector2i, seconds: float, keen: float, strong: float, source: String, up := Vector3.UP) -> void:
	_build()
	key = where
	fuel = seconds
	fuel_full = maxf(seconds, 0.1)
	vigor = keen
	intensity = strong
	source_kind = source
	age = 0.0
	charred_for = 0.0
	state = State.BURNING
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(where)
	var turn := dice.randf() * TAU
	_spots.clear()
	_sizes.clear()
	for i in TONGUES:
		var far := 0.0 if i == 0 else dice.randf_range(0.5, 1.15)
		var spot := Vector3.FORWARD.rotated(Vector3.UP, turn + TAU * i / (TONGUES - 1)) * far
		# On a slope the outer tongues follow the ground.
		spot.y = -(up.x * spot.x + up.z * spot.z) / maxf(up.y, 0.4)
		_spots.append(spot)
		_sizes.append(dice.randf_range(1.15, 1.5) if i == 0 else dice.randf_range(0.6, 1.0))
	var side := up.cross(Vector3.BACK).normalized()
	char_mark.basis = Basis(side, up, side.cross(up)).rotated(up, turn)
	char_mark.position = up * 0.04
	for part: Node3D in [flames, cores, embers]:
		part.visible = true
	draw(Vector3.ZERO)


## 0 to 1: how high it burns.
func strength() -> float:
	if state != State.BURNING:
		return 0.0
	return clampf(age / GROW_TIME, 0.0, 1.0) * clampf(fuel / (fuel_full * LOW_FROM), 0.0, 1.0)


func is_burning() -> bool:
	return state == State.BURNING


## Burn for a while. `drain` is 1 when dry and more in the rain. True if this was the last of it.
func burn(delta: float, drain: float) -> bool:
	if state != State.BURNING:
		charred_for += delta
		return false
	age += delta
	fuel -= delta * drain
	if fuel > 0.0:
		return false
	go_out()
	return true


## Nothing is left but the black patch.
func go_out() -> void:
	state = State.CHARRED
	fuel = 0.0
	charred_for = 0.0
	flames.visible = false
	cores.visible = false
	embers.visible = false
	char_mark.scale = Vector3.ONE


## The black patch closes up over the end of its time. `left` goes from 1 to 0.
func fade_char(left: float) -> void:
	char_mark.scale = Vector3.ONE * clampf(left, 0.01, 1.0)


## Move the flames on. `wind` is in metres a second.
func draw(wind: Vector3) -> void:
	if not _built or state != State.BURNING:
		return
	var high := strength() * lerpf(0.75, 1.2, clampf(intensity, 0.0, 1.0))
	var lean := wind.limit_length(12.0) * 0.075
	for i in TONGUES:
		var lick := 1.0 + 0.2 * sin(age * (7.0 + i % 4) + i * 1.9) + 0.1 * sin(age * 19.0 + i * 3.1)
		flames.multimesh.set_instance_transform(i, _lick(_spots[i], maxf(_sizes[i] * high, 0.001), lick, lean, 1.0))
		if i < CORES:
			cores.multimesh.set_instance_transform(i, _lick(_spots[i] + lean * 0.05, maxf(_sizes[i] * high, 0.001), lick, lean, 0.56))
	for i in EMBERS:
		var life := fposmod(age / EMBER_LIFE + float(i) / EMBERS, 1.0)
		var from := _spots[i % TONGUES]
		var at := from + Vector3.UP * (0.5 + 2.7 * life) + wind.limit_length(12.0) * 0.32 * life * life + Vector3(sin(age * 3.0 + i * 2.1), 0, cos(age * 2.6 + i)) * 0.22 * life
		var size := maxf(0.075 * (1.0 - life) * minf(high * 1.6, 1.0), 0.0005)
		embers.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3(0.6, 0.8, 0.0), age * 5.0 + i).scaled(Vector3.ONE * size), at))
	char_mark.scale = Vector3.ONE * lerpf(0.35, 1.0, clampf(age / 3.0, 0.0, 1.0))


static func _lick(at: Vector3, size: float, lick: float, lean: Vector3, share: float) -> Transform3D:
	var wide := size * share * (1.2 - 0.2 * lick)
	var tall := size * lick * (share + 0.12 * float(share < 1.0))
	return Transform3D(Basis(Vector3(wide, 0, 0), Vector3(lean.x * tall, tall, lean.z * tall), Vector3(0, 0, wide)), at)


func _build() -> void:
	if _built:
		return
	_built = true
	if _scorch == null:
		_scorch = PropMeshes.scorch()
	var spark := BoxMesh.new()
	spark.size = Vector3.ONE
	for row: Array in [[flames, tongue(), TONGUES, "flame"], [cores, tongue(), CORES, "core"], [embers, spark, EMBERS, "ember"]]:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = row[1]
		many.instance_count = row[2]
		many.custom_aabb = AABB(Vector3(-3.5, -1.5, -3.5), Vector3(7, 7, 7))
		var shown: MultiMeshInstance3D = row[0]
		shown.multimesh = many
		shown.material_override = coat(row[3])
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shown.visibility_range_end = SEEN_FROM if row[0] != embers else SEEN_FROM * 0.3
		add_child(shown)
	var sheet := PlaneMesh.new()
	sheet.size = Vector2.ONE * SIZE * 1.75
	char_mark.mesh = sheet
	char_mark.material_override = _scorch
	char_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	char_mark.visibility_range_end = SEEN_FROM
	add_child(char_mark)


## The shared glowing paints: "flame", "core" and "ember". Black under its own light, so that
## the sun does not wash the colour out.
static func coat(what: String) -> StandardMaterial3D:
	if not _coats.has(what):
		var row: Array = {"flame": [FLAME, FLAME_GLOW], "core": [CORE, CORE_GLOW], "ember": [EMBER, EMBER_GLOW]}[what]
		_coats[what] = hot(row[0], row[1])
		if what == "flame":
			# Only the far wall of the flame is drawn, so the hot heart shows inside it.
			_coats[what].cull_mode = BaseMaterial3D.CULL_FRONT
	return _coats[what]


static func hot(tint: Color, energy: float) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color.BLACK
	paint.metallic_specular = 0.0
	paint.roughness = 1.0
	paint.emission_enabled = true
	paint.emission = tint
	paint.emission_energy_multiplier = energy
	return paint


## The shape of every flame.
static func tongue() -> ArrayMesh:
	if _tongue == null:
		_tongue = _lathe()
	return _tongue


## A teardrop one metre tall with its foot on the ground.
static func _lathe() -> ArrayMesh:
	const RINGS: Array[Vector2] = [Vector2(0.17, 0.0), Vector2(0.3, 0.2), Vector2(0.22, 0.5), Vector2(0.09, 0.8), Vector2(0.0, 1.0)]
	const SIDES := 7
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in RINGS.size() - 1:
		for k in SIDES:
			var a := Vector2.from_angle(TAU * k / SIDES)
			var b := Vector2.from_angle(TAU * (k + 1) / SIDES)
			var low := RINGS[r]
			var high := RINGS[r + 1]
			var corners: Array[Vector3] = [Vector3(a.x * low.x, low.y, a.y * low.x), Vector3(a.x * high.x, high.y, a.y * high.x), Vector3(b.x * high.x, high.y, b.y * high.x), Vector3(b.x * low.x, low.y, b.y * low.x)]
			for i: int in [0, 2, 1, 0, 3, 2]:
				tool.set_normal(Vector3(corners[i].x, 0.15, corners[i].z).normalized())
				tool.add_vertex(corners[i])
	return tool.commit()
