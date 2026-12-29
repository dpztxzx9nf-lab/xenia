extends Node3D
## Every tracer, spark, chip, puff and flash in the game, in nine MultiMeshes made once.
## Throwing one writes a single instance into a ring; the shaders fly it from there. So a
## shot adds no nodes, and nothing here runs while no effect is in the air.

const PARTICLE := preload("res://shaders/fx_particle.gdshader")
const Marks := preload("res://scripts/impact_marks.gd")
const Blood := preload("res://scripts/blood_marks.gd")
const TRACER := preload("res://shaders/fx_tracer.gdshader")
const SMOKE := preload("res://shaders/fx_smoke.gdshader")
const DROP := preload("res://shaders/fx_drop.gdshader")
const MIST := preload("res://shaders/fx_mist.gdshader")

enum Kind { SPARK, CHIP, PUFF, STAR, SMOKE, TRACER, VAPOR, DROP, MIST }
## The most of each that can be in the air. After that the oldest is replaced.
const ROOM: Array[int] = [384, 384, 256, 48, 96, 96, 16, 512, 96]
const REACH := 500.0  # Half the box the effects are drawn in, around the action.
const WARM_FRAMES := 3

# Instance colours are plain sRGB. The engine makes them linear for the shaders.
static var _pools: Dictionary = {}

## How many of each kind were ever thrown. Tests read it.
var thrown := PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
## How many bursts of each surface family this pool has drawn. Tests read it.
var routed := {"metal": 0, "wood": 0, "concrete": 0, "flesh": 0, "dirt": 0}
## Bullet holes. They stay for a while, on a clock of their own.
var marks := Marks.new()
## Blood on the ground and on walls, the same way.
var blood := Blood.new()
## Not emptied by a new scene. The one of zombie_warmup.gd is made before that is announced, and has yet to be drawn.
var stays := false
var _nodes: Array[MultiMeshInstance3D] = []
var _materials: Array[ShaderMaterial] = []
var _next := PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
var _used := PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
var _until := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
var _now := 0.0
var _middle := Vector3.INF
var _warm := WARM_FRAMES


## The pool that draws into the same view as this node, or null outside the tree.
static func of(host: Node) -> Node3D:
	if not is_instance_valid(host) or not host.is_inside_tree():
		return null
	var view := host.get_viewport()
	var key := view.get_instance_id()
	var pool: Variant = _pools.get(key)
	if is_instance_valid(pool) and not pool.is_queued_for_deletion():
		return pool
	var made := new()
	made.name = "CombatVfxPool"
	_pools[key] = made
	# The view may still be adding its own children.
	view.add_child.call_deferred(made)
	made.tree_exiting.connect(func() -> void: _pools.erase(key))
	return made


func _init() -> void:
	# The instances are flight data for the shaders, and blending them between ticks would mix two
	# effects into one.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var streak := _flat([Vector2(-1, 0), Vector2(0.35, 1), Vector2(1, 0), Vector2(0.35, -1)])
	var star := _star()
	var disc := QuadMesh.new()
	disc.size = Vector2(2, 2)
	var chip := BoxMesh.new()
	chip.size = Vector3(1.5, 0.55, 1.0)
	_add(Kind.SPARK, streak, PARTICLE, "form", 0)
	_add(Kind.CHIP, chip, PARTICLE, "form", 1)
	_add(Kind.PUFF, _ball(), PARTICLE, "form", 2)
	_add(Kind.STAR, star, PARTICLE, "form", 3)
	_add(Kind.SMOKE, disc, SMOKE, "", 0)
	_add(Kind.TRACER, _ribbon(4), TRACER, "vapor", false)
	_add(Kind.VAPOR, _ribbon(48), TRACER, "vapor", true)
	_add(Kind.DROP, disc, DROP, "", 0)
	_add(Kind.MIST, disc, MIST, "", 0)
	add_child(marks)
	add_child(blood)


func _ready() -> void:
	if not stays:
		get_tree().scene_changed.connect(clear)
		get_tree().scene_changed.connect(marks.clear)
		get_tree().scene_changed.connect(blood.clear)
	# Draw one empty instance of each, so no shader is built on the first shot.
	var camera := get_viewport().get_camera_3d()
	if camera and _middle == Vector3.INF:
		_center_on(camera.global_position)
	for kind in _nodes.size():
		_nodes[kind].multimesh.visible_instance_count = maxi(1, _used[kind])
		_nodes[kind].show()


func _add(kind: Kind, mesh: Mesh, shader: Shader, setting: String, value: Variant) -> void:
	var paint := ShaderMaterial.new()
	paint.shader = shader
	paint.set_shader_parameter("now", 0.0)
	if setting != "":
		paint.set_shader_parameter(setting, value)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = mesh
	many.instance_count = ROOM[kind]
	many.visible_instance_count = 0
	# The instances hold flight data, not places, so their own bounds mean nothing.
	many.custom_aabb = AABB(Vector3.ONE * -REACH, Vector3.ONE * REACH * 2.0)
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)
	_nodes.append(node)
	_materials.append(paint)


func _center_on(at: Vector3) -> void:
	_middle = at
	var box := AABB(at - Vector3.ONE * REACH, Vector3.ONE * REACH * 2.0)
	for node in _nodes:
		node.custom_aabb = box


func _throw(kind: Kind, from: Vector3, a: Vector3, b: Vector3, c: Vector3, color: Color, seconds: float) -> void:
	if _middle.distance_squared_to(from) > REACH * REACH * 0.09:
		_center_on(from)
	var many := _nodes[kind].multimesh
	var slot := _next[kind]
	many.set_instance_transform(slot, Transform3D(Basis(a, b, c), from))
	many.set_instance_color(slot, color)
	_next[kind] = (slot + 1) % ROOM[kind]
	thrown[kind] += 1
	if _used[kind] <= slot:
		_used[kind] = slot + 1
		many.visible_instance_count = slot + 1
	_until[kind] = maxf(_until[kind], _now + seconds)
	_nodes[kind].visible = true
	set_process(true)


## One solid piece. `stretch` draws a chip or spark out along its length.
func piece(kind: Kind, from: Vector3, velocity: Vector3, color: Color, size: float, seconds: float, gravity: float, drag: float, stretch: float = 1.0) -> void:
	var tint := color
	tint.a = stretch
	_throw(kind, from, velocity, Vector3(_now, seconds, size), Vector3(gravity, drag, randf() * TAU), tint, seconds)


## A little cloud of blood. It sinks slowly.
func mist(from: Vector3, velocity: Vector3, color: Color, size: float, seconds: float, alpha: float) -> void:
	var tint := color
	tint.a = alpha
	_throw(Kind.MIST, from, velocity, Vector3(_now, seconds, size), Vector3(1.1, 4.5, randf() * TAU), tint, seconds)


## `lift` is how fast it rises, in metres a second squared.
func smoke(from: Vector3, velocity: Vector3, color: Color, size: float, seconds: float, alpha: float, lift: float = 0.6) -> void:
	var tint := color
	tint.a = alpha
	_throw(Kind.SMOKE, from, velocity, Vector3(_now, seconds, size), Vector3(-lift, 5.0, 0.0), tint, seconds)


## A streak that crosses `flight` in `seconds`. It starts `skip` metres out from the muzzle.
func tracer(from: Vector3, flight: Vector3, color: Color, length: float, width: float, seconds: float, skip: float) -> void:
	var tint := color
	_throw(Kind.TRACER, from, flight, Vector3(_now, seconds, minf(length, flight.length())), Vector3(width, skip, seconds), tint, seconds)


func vapor(from: Vector3, flight: Vector3, color: Color, width: float, travel: float, seconds: float, skip: float) -> void:
	var tint := color
	tint.a = color.a
	_throw(Kind.VAPOR, from, flight, Vector3(_now, travel, 0.0), Vector3(width, skip, seconds), tint, seconds)


## Count a surface burst without adding a node. The pieces themselves still go through piece().
func note_surface(family: String) -> void:
	if routed.has(family):
		routed[family] = int(routed[family]) + 1
	else:
		routed["dirt"] = int(routed["dirt"]) + 1


## True while every MultiMesh still has the room it was made with.
func rooms_hold() -> bool:
	if _nodes.size() != ROOM.size():
		return false
	for kind in _nodes.size():
		if _nodes[kind].multimesh.instance_count != ROOM[kind]:
			return false
	return true


func clear() -> void:
	_now = 0.0
	for kind in _nodes.size():
		_next[kind] = 0
		_used[kind] = 0
		_until[kind] = 0.0
		_nodes[kind].multimesh.visible_instance_count = 0
		_nodes[kind].hide()


func _process(delta: float) -> void:
	_now += delta
	_warm = maxi(0, _warm - 1)
	var busy := _warm > 0
	for kind in _nodes.size():
		var live := _until[kind] > _now
		busy = busy or live
		if live:
			_materials[kind].set_shader_parameter("now", _now)
		elif _warm == 0 and _nodes[kind].visible:
			_nodes[kind].hide()
			_nodes[kind].multimesh.visible_instance_count = 0
			_used[kind] = 0
			_next[kind] = 0
	if not busy:
		# Start the clock again while nothing is flying, so it always stays exact.
		clear()
		set_process(false)


## A flat convex shape. UV.x runs from its tail to its head.
static func _flat(rim: Array[Vector2]) -> ArrayMesh:
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1, rim.size() - 1):
		for corner: Vector2 in [rim[0], rim[i], rim[i + 1]]:
			made.set_uv(Vector2((corner.x + 1.0) * 0.5, (corner.y + 1.0) * 0.5))
			made.add_vertex(Vector3(corner.x, corner.y, 0.0))
	return made.commit()


## Eight points, long and short by turns. UV.x runs from the middle to the tips.
static func _star() -> ArrayMesh:
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		var far := 1.0 if i % 2 == 0 else 0.55
		var tip := Vector2.from_angle(TAU * i / 8.0) * far
		var left := Vector2.from_angle(TAU * (i - 0.5) / 8.0) * 0.30
		var right := Vector2.from_angle(TAU * (i + 0.5) / 8.0) * 0.30
		for corner: Vector2 in [Vector2.ZERO, left, tip, Vector2.ZERO, tip, right]:
			made.set_uv(Vector2(corner.length(), 0.0))
			made.add_vertex(Vector3(corner.x, corner.y, 0.0))
	return made.commit()


## A strip one unit long. The shader places both of its edges.
static func _ribbon(parts: int) -> ArrayMesh:
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in parts:
		var a := float(i) / parts
		var b := float(i + 1) / parts
		for corner: Vector2 in [Vector2(a, 0), Vector2(b, 0), Vector2(b, 1), Vector2(a, 0), Vector2(b, 1), Vector2(a, 1)]:
			made.set_uv(corner)
			made.add_vertex(Vector3(corner.x, corner.y * 2.0 - 1.0, 0.0))
	return made.commit()


## Twenty flat faces: a dust puff with clean facets.
static func _ball() -> ArrayMesh:
	var g := (1.0 + sqrt(5.0)) * 0.5
	var points: Array[Vector3] = [
		Vector3(-1, g, 0), Vector3(1, g, 0), Vector3(-1, -g, 0), Vector3(1, -g, 0),
		Vector3(0, -1, g), Vector3(0, 1, g), Vector3(0, -1, -g), Vector3(0, 1, -g),
		Vector3(g, 0, -1), Vector3(g, 0, 1), Vector3(-g, 0, -1), Vector3(-g, 0, 1),
	]
	var faces := [
		0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1,
	]
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, faces.size(), 3):
		var a := points[faces[i]].normalized()
		var b := points[faces[i + 1]].normalized()
		var c := points[faces[i + 2]].normalized()
		made.set_normal((a + b + c).normalized())
		for corner: Vector3 in [a, b, c]:
			made.add_vertex(corner)
	return made.commit()
