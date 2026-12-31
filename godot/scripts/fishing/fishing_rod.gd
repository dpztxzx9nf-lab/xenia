extends Node3D
## A travel rod with its reel, the line and whatever is tied to the end of it. It only shows what it
## is told: where the end of the line is and how hard that pulls. The rod itself may be moved
## anywhere, or a second one shown in first person: the line starts at the tip of `shown`.

const Kit := preload("res://scripts/world_gen/props/prop_kit.gd")
const ROD_COAT := preload("res://scripts/fishing/rod.gdshader")
const LINE_COAT := preload("res://scripts/fishing/line.gdshader")

const LONG := 1.95
const CORK := Color("B98A58")
const BLANK := Color("27413B")
const CALM := Color(0.92, 0.94, 0.92, 0.75)
const TIGHT := Color(1.0, 0.30, 0.20, 1.0)

static var _strip: ArrayMesh
static var _coats: Array[ShaderMaterial] = []

var rod: Node3D
var line: MeshInstance3D
var lure: Node3D  # What floats or spins at the end of the line.
var shown: Node3D  # The rod whose tip the line comes from.
var crank := 0.0
var _bait := ""


func _init() -> void:
	name = "FishingRod"
	rod = piece()
	add_child(rod)
	line = MeshInstance3D.new()
	line.name = "Line"
	line.mesh = strip()
	line.material_override = coats()[1]
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.custom_aabb = AABB(Vector3.ONE * -90.0, Vector3.ONE * 180.0)
	line.top_level = true
	line.visible = false
	add_child(line)
	lure = Node3D.new()
	lure.name = "Lure"
	lure.top_level = true
	lure.visible = false
	add_child(lure)
	shown = rod


## [rod, line], one of each for all of them.
static func coats() -> Array[ShaderMaterial]:
	if _coats.is_empty():
		for shader: Shader in [ROD_COAT, LINE_COAT]:
			var made := ShaderMaterial.new()
			made.shader = shader
			_coats.append(made)
		_coats[0].set_shader_parameter("rod_length", LONG)
	return _coats


## A rod that points along -z from the hand that holds it, with its crank on a node of its own.
static func piece() -> Node3D:
	var whole := Node3D.new()
	whole.name = "Rod"
	var stick := Kit.piece(&"fishing_rod", func(kit: Kit) -> void:
		kit.ground_shade = false
		var ahead := Basis(Vector3.RIGHT, -PI * 0.5)
		# Cork behind the reel and before it, with a rubber cap.
		kit.turned([Vector2(0.0, -0.30), Vector2(0.017, -0.295), Vector2(0.018, -0.27), Vector2(0.013, -0.265)], Kit.INK, Vector3.ZERO, ahead, 10)
		kit.turned([Vector2(0.0135, -0.265), Vector2(0.0125, -0.15), Vector2(0.0145, -0.05), Vector2(0.0135, 0.02), Vector2(0.010, 0.045)], CORK, Vector3.ZERO, ahead, 10)
		kit.turned([Vector2(0.010, 0.045), Vector2(0.0115, 0.05), Vector2(0.0115, 0.13), Vector2(0.009, 0.135)], Kit.INK, Vector3.ZERO, ahead, 10)
		kit.turned([Vector2(0.009, 0.135), Vector2(0.0145, 0.15), Vector2(0.012, 0.24), Vector2(0.006, 0.255)], CORK, Vector3.ZERO, ahead, 10)
		# The blank in short pieces, since it has to bend.
		for i in 14:
			var a := lerpf(0.24, LONG, i / 14.0)
			var b := lerpf(0.24, LONG, (i + 1) / 14.0)
			kit.turned([Vector2(lerpf(0.0075, 0.0026, i / 14.0), a), Vector2(lerpf(0.0075, 0.0026, (i + 1) / 14.0), b)], BLANK if i != 5 else Kit.BRASS, Vector3.ZERO, ahead, 6)
		# The rings that the line runs through hang below it.
		for i in 6:
			var z := lerpf(0.42, LONG, sqrt(i / 5.0))
			var wide := lerpf(0.017, 0.005, i / 5.0)
			kit.hoop(Vector3(0, -wide - 0.004, -z), wide, 0.0014, Kit.PALE, Basis(Vector3.RIGHT, PI * 0.5), 10)
		# The reel: a foot, a body and a spool that looks forward.
		kit.rod([Vector3(0, -0.012, -0.085), Vector3(0, -0.055, -0.085)], 0.006, Kit.DARK, 6)
		kit.turned([Vector2(0.0, -0.028), Vector2(0.020, -0.022), Vector2(0.023, 0.01), Vector2(0.019, 0.02)], Kit.DARK, Vector3(0, -0.068, -0.085), ahead, 12)
		kit.turned([Vector2(0.024, 0.022), Vector2(0.026, 0.026), Vector2(0.019, 0.030), Vector2(0.019, 0.056), Vector2(0.026, 0.060), Vector2(0.024, 0.066), Vector2(0.0, 0.068)], Kit.STEEL, Vector3(0, -0.068, -0.085), ahead, 14), 110.0)
	stick.material_override = coats()[0]
	stick.name = "Stick"
	whole.add_child(stick)
	var handle := Kit.piece(&"fishing_crank", func(kit: Kit) -> void:
		kit.ground_shade = false
		kit.rod([Vector3(0.055, 0, 0), Vector3(0.012, 0, 0), Vector3(0.012, 0.042, 0)], 0.004, Kit.STEEL, 6)
		kit.turned([Vector2(0.0, 0.0), Vector2(0.009, 0.004), Vector2(0.010, 0.022), Vector2(0.0, 0.028)], Kit.INK, Vector3(0.014, 0.042, 0), Basis(Vector3.BACK, PI * 0.5), 8), 40.0)
	handle.name = "Crank"
	handle.position = Vector3(-0.065, -0.062, -0.085)
	whole.add_child(handle)
	return whole


static func strip() -> ArrayMesh:
	if _strip == null:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 20:
			for spot: Vector2 in [Vector2(i, -1), Vector2(i, 1), Vector2(i + 1, 1), Vector2(i, -1), Vector2(i + 1, 1), Vector2(i + 1, -1)]:
				tool.set_uv(Vector2(spot.x / 20.0, spot.y))
				tool.add_vertex(Vector3(0, 0, -spot.x / 20.0))
		_strip = tool.commit()
	return _strip


## Ties on another bait.
func tie(bait: String) -> void:
	if bait == _bait:
		return
	_bait = bait
	for old in lure.get_children():
		old.queue_free()
	lure.add_child(bait_piece(bait))


func bait_is() -> String:
	return _bait


static func bait_piece(bait: String) -> Node3D:
	match bait:
		"spinner":
			return Kit.piece(&"bait_spinner", func(kit: Kit) -> void:
				kit.ground_shade = false
				kit.rod([Vector3(0, 0, -0.05), Vector3(0, 0, 0.05)], 0.002, Kit.STEEL, 5)
				kit.turned([Vector2(0.0, -0.022), Vector2(0.015, -0.006), Vector2(0.017, 0.006), Vector2(0.0, 0.026)], Kit.BRASS, Vector3(0, 0.012, -0.012), Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(1, 1, 0.25)), 10)
				kit.turned([Vector2(0.0, 0.0), Vector2(0.006, 0.004), Vector2(0.006, 0.02), Vector2(0.0, 0.024)], Kit.SIGNAL, Vector3(0, 0, 0.02), Basis(Vector3.RIGHT, PI * 0.5), 8)
				_hook(kit, Vector3(0, 0, 0.05)), 60.0)
		"fly":
			return Kit.piece(&"bait_fly", func(kit: Kit) -> void:
				kit.ground_shade = false
				kit.turned([Vector2(0.0, -0.014), Vector2(0.004, -0.008), Vector2(0.005, 0.006), Vector2(0.0, 0.014)], Color("4A3A26"), Vector3(0, 0.004, 0), Basis(Vector3.RIGHT, PI * 0.5), 7)
				for i in 7:
					var out := Vector3(sin(i * 0.9 - 2.7), 0.75 + 0.2 * cos(i * 2.1), 0.25 + 0.3 * cos(i * 1.7)).normalized()
					kit.rod([Vector3(0, 0.004, -0.006), Vector3(0, 0.004, -0.006) + out * 0.028], 0.0014, Color("D9B27A") if i % 2 else Color("E9E1CC"), 4)
				_hook(kit, Vector3(0, 0.002, 0.012)), 60.0)
	# A float, which stands in the water over a worm or a small fish.
	return Kit.piece(&"bait_float", func(kit: Kit) -> void:
		kit.ground_shade = false
		kit.turned([Vector2(0.0, -0.07), Vector2(0.004, -0.065), Vector2(0.012, -0.035), Vector2(0.026, -0.008), Vector2(0.027, 0.0)], Kit.PALE, Vector3.ZERO, Basis.IDENTITY, 12)
		kit.turned([Vector2(0.027, 0.0), Vector2(0.024, 0.014), Vector2(0.010, 0.034), Vector2(0.005, 0.04), Vector2(0.005, 0.085), Vector2(0.0, 0.09)], Kit.SIGNAL, Vector3.ZERO, Basis.IDENTITY, 12), 90.0)


static func _hook(kit: Kit, at: Vector3) -> void:
	var bent: Array[Vector3] = []
	for i in 7:
		var turn := lerpf(0.0, 3.6, i / 6.0)
		bent.append(at + Vector3(0, -0.008 + 0.008 * cos(turn), 0.012 + 0.009 * sin(turn)))
	kit.rod([at, at + Vector3(0, 0, 0.012)], 0.0012, Kit.DARK, 4)
	kit.rod(bent, 0.0012, Kit.DARK, 4)


# Showing

## Where the line leaves the rod, in the scene.
func tip() -> Vector3:
	if not is_instance_valid(shown):
		return global_position
	return shown.global_transform * (Vector3(0, -0.008, -LONG) + (shown.get_meta(&"pull", Vector3.ZERO) as Vector3))


## Bends the rod towards a place in the scene, 0 to 1 and a little over.
func bend(towards: Vector3, amount: float) -> void:
	for one: Node3D in [rod, shown]:
		if not is_instance_valid(one):
			continue
		var way := (one.global_transform.affine_inverse() * towards - Vector3(0, 0, -LONG)).normalized()
		var across := Vector3(way.x, way.y, 0)
		amount = clampf(amount, 0.0, 1.15)
		var pull := across * LONG * 0.50 * amount + Vector3.BACK * LONG * 0.24 * amount * amount * across.length()
		one.set_meta(&"pull", pull)
		(one.get_node("Stick") as MeshInstance3D).set_instance_shader_parameter(&"pull", pull)


func wind(turn: float) -> void:
	crank = turn
	for one: Node3D in [rod, shown]:
		if is_instance_valid(one):
			(one.get_node("Crank") as Node3D).rotation.x = turn


## The line runs from the tip to a place in the scene. `tension` colours it from where it is too much.
func string_to(end: Vector3, sag: float, tension := 0.0) -> void:
	var from := tip()
	line.visible = true
	line.global_transform = Transform3D(Basis.IDENTITY, from)
	line.set_instance_shader_parameter(&"to", end - from)
	line.set_instance_shader_parameter(&"sag", sag)
	line.set_instance_shader_parameter(&"tint", CALM.lerp(TIGHT, smoothstep(0.72, 0.95, tension)))


## The bait hangs from the tip, and the line is wound in.
func hang(clock: float) -> void:
	var from := tip()
	var end := from + Vector3(sin(clock * 1.7) * 0.02, -0.34, cos(clock * 1.3) * 0.02)
	string_to(end, 0.0)
	lure.visible = true
	lure.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5) if _bait == "spinner" else Basis.IDENTITY, end)
