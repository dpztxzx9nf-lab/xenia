class_name WorldFieldProps
extends Node3D
## Dresses the open world: the big sign at every way into a place, lamps and warning lights
## that come up with the dusk, and what stands about beside the roads.
##
## WorldPropLayout decides where, once, on a worker thread. Here it is cut into squares that
## are raised around the camera and struck behind it, one MultiMesh for each kind of thing.
## Like the other streamers, this node stays at the stage's origin and WorldOrigin decides
## where its squares sit. It is only for looking at: like the trees and the fences, nothing
## here is solid, and a dedicated server never makes one.

const LOOK_EVERY := 0.25
const REAL_LIGHTS := 3
const REAL_REACH := 60.0
const SODIUM := Color("ff9f33")
const POOL_WIDE := 19.0
const HALO_WIDE := 4.4
const BEACON_WIDE := 2.2
## Squares: [size, metres from its edge at which one goes up, and how much later it comes down].
const NEAR := [192.0, 240.0, 60.0]
const TALL := [384.0, 900.0, 120.0]
const SIGN_REACH := 2400.0
const BEACON_REACH := 5500.0
const RAISES := 2  # squares a look, so that travelling never stutters
const NOWHERE := Transform3D(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
const DARK_BULB := Color("8d8672")

## How far the lamps are up, from 0 by day to 1 at night.
var power := -1.0

var _origin: WorldOrigin
var _atmosphere: WorldAtmosphere
var _layout: WorldPropLayout
var _built: Dictionary[StringName, PoiBuilder] = {}
var _task := -1
var _wait := 0.0
var _meshes: Dictionary[StringName, Mesh] = {}
var _squares: Array[Dictionary] = []
var _where: Dictionary[Array, Array] = {}  # [kind, number] of a near thing: its square and place in it.
var _out: Dictionary[Array, bool] = {}
var _lights: Array[OmniLight3D] = []
var _lamp_bulb: StandardMaterial3D
var _beacon_bulb: StandardMaterial3D
var _wire_paint: StandardMaterial3D
var _pool_paint: ShaderMaterial
var _halo_paint: ShaderMaterial
var _beacon_paint: ShaderMaterial


func setup(stage: Node3D, field: WorldField, origin: WorldOrigin, atmosphere: WorldAtmosphere) -> void:
	name = "Props"
	stage.add_child(self)
	_layout = WorldPropLayout.new(field)
	if DisplayServer.get_name() == "headless":
		# Nothing to look at, but roadside_live.gd still wants to know what stands where.
		_task = WorkerThreadPool.add_task(_layout.work_out)
		set_process(false)
		return
	_origin = origin
	_atmosphere = atmosphere
	origin.recentered.connect(_on_recentered)
	_lamp_bulb = _bulb_paint()
	_beacon_bulb = _bulb_paint()
	_wire_paint = WorldShapes.paint().duplicate()
	_wire_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_pool_paint = _glow_paint("lamp_glow")
	_halo_paint = _glow_paint("lamp_glow")
	_halo_paint.set_shader_parameter("facing", true)
	for paint in [_pool_paint, _halo_paint]:
		paint.set_shader_parameter("tint", SODIUM)
	_beacon_paint = _glow_paint("prop_beacon")
	for i in REAL_LIGHTS:
		var light := OmniLight3D.new()
		light.light_color = SODIUM
		light.omni_range = 15.0
		light.visible = false
		add_child(light)
		_lights.append(light)
	_task = WorkerThreadPool.add_task(_work.bind(field))


func _work(field: WorldField) -> void:
	_built = WorldPropShapes.work_out(field)
	_layout.work_out()


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


static func _bulb_paint() -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	return paint


static func _glow_paint(named: String) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = load("res://scripts/world_gen/%s.gdshader" % named)
	return paint


## What stands where, once that has been worked out, and null until then.
func layout() -> WorldPropLayout:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return null
		if _origin:
			_collect()
		else:
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
	return _layout


## Leave out one of the `near` things, or put it back: the real one stands there instead.
func leave_out(kind: StringName, number: int, out: bool) -> void:
	var key := [kind, number]
	if out:
		_out[key] = true
	else:
		_out.erase(key)
	if not _where.has(key):
		return
	var square: Dictionary = _squares[_where[key][0]]
	if square["node"]:
		var crowd := (square["node"] as Node).get_node(String(kind).to_pascal_case()) as MultiMeshInstance3D
		var index: int = _where[key][1]
		var place: Transform3D = square["things"][kind][index]
		crowd.multimesh.set_instance_transform(index, NOWHERE if out else Transform3D(place.basis, place.origin - square["middle"]))


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = LOOK_EVERY
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		_collect()
	_look(RAISES)


## Everything in sight now: a loading screen or a screenshot.
func flush() -> void:
	if _origin == null:
		return
	if _task >= 0:
		_collect()
	_look(_squares.size())


func _collect() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	for kind in _built:
		_meshes[kind] = WorldPropShapes.mesh_of(_built[kind])
	_built.clear()
	_meshes[&"pole"] = WorldShapes.mesh(&"pole")
	_meshes[WorldPropLayout.RAIL] = WorldShapes.mesh(&"rail")
	var pool := PlaneMesh.new()
	pool.size = Vector2.ONE * POOL_WIDE
	_meshes[&"pool"] = pool
	var halo := QuadMesh.new()
	halo.size = Vector2.ONE * HALO_WIDE
	_meshes[&"halo"] = halo
	_cut(_layout.near, NEAR)
	var tall := _layout.tall.duplicate()
	for kind: StringName in [&"lamp", &"timber_lamp"]:
		tall[StringName(kind + "_bulb")] = tall[kind]
	tall[&"pool"] = _layout.pools
	tall[&"halo"] = _layout.halos
	tall[&"wires"] = _layout.wires
	_cut(tall, TALL)
	for id in _layout.signs:
		_raise_signs(id)
	_raise_beacons()


# Squares

func _cut(crowds: Dictionary, how: Array) -> void:
	var found: Dictionary[Vector2i, Dictionary] = {}
	var homes: Dictionary[Array, Array] = {}
	for kind: StringName in crowds:
		for number: int in crowds[kind].size():
			var thing: Variant = crowds[kind][number]
			var spot: Vector3 = (thing[0] if kind == &"wires" else thing).origin
			var key := Vector2i(floori(spot.x / how[0]), floori(spot.z / how[0]))
			if not found.has(key):
				found[key] = {}
			if not found[key].has(kind):
				found[key][kind] = []
			homes[[kind, number]] = [key, found[key][kind].size()]
			found[key][kind].append(thing)
	if how == NEAR:
		var order: Dictionary[Vector2i, int] = {}
		for key in found:
			order[key] = _squares.size() + order.size()
		for home in homes:
			_where[home] = [order[homes[home][0]], homes[home][1]]
	for key in found:
		_squares.append({"things": found[key], "how": how, "node": null,
			"middle": Vector3((key.x + 0.5) * how[0], 0.0, (key.y + 0.5) * how[0])})


func _look(most: int) -> void:
	_set_power(_atmosphere.get_light_trigger_factor())
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var here := _origin.local_to_world(to_local(camera.global_position))
	var due: Array[Dictionary] = []
	for square in _squares:
		var how: Array = square["how"]
		var middle: Vector3 = square["middle"]
		var gap := Vector2(maxf(absf(here.x - middle.x) - how[0] * 0.5, 0.0), maxf(absf(here.z - middle.z) - how[0] * 0.5, 0.0)).length()
		if square["node"] == null and gap < how[1]:
			square["gap"] = gap
			due.append(square)
		elif square["node"] != null and gap > how[1] + how[2]:
			square["node"].queue_free()
			square["node"] = null
	due.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["gap"] < b["gap"])
	for square in due.slice(0, most):
		_raise(square)
	_light_nearest(here)


func _raise(square: Dictionary) -> void:
	var node := _holder(square["middle"], "Square")
	square["node"] = node
	for kind: StringName in square["things"]:
		var things: Array = square["things"][kind]
		if kind == &"wires":
			var strung: Array[Array] = []
			for pair: Array in things:
				strung.append(pair.map(func(pole: Transform3D) -> Transform3D: return Transform3D(pole.basis, pole.origin - square["middle"])))
			var wires := MeshInstance3D.new()
			wires.mesh = WorldRoadside.wire_mesh(strung)
			wires.material_override = _wire_paint
			wires.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(wires)
			continue
		var crowd := _crowd(_meshes[kind], things, square["middle"])
		crowd.name = String(kind).to_pascal_case()
		var paint: Material = {&"pool": _pool_paint, &"halo": _halo_paint, &"lamp_bulb": _lamp_bulb, &"timber_lamp_bulb": _lamp_bulb}.get(kind)
		if paint:
			crowd.material_override = paint
			crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if kind == &"pool" or kind == &"halo":
			crowd.add_to_group(&"night_glow")
			crowd.visible = power > 0.02
		node.add_child(crowd)
	for key: Array in _out:
		if _where.has(key) and is_same(_squares[_where[key][0]], square):
			leave_out(key[0], key[1], true)


static func _crowd(mesh: Mesh, things: Array, middle: Vector3) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = things.size()
	for i in things.size():
		var place: Transform3D = things[i]
		many.set_instance_transform(i, Transform3D(place.basis, place.origin - middle))
	var crowd := MultiMeshInstance3D.new()
	crowd.multimesh = many
	return crowd


## A node that stands at a world place, wherever the floating origin is.
func _holder(middle: Vector3, named: String) -> Node3D:
	var node := Node3D.new()
	node.name = named
	node.set_meta(&"middle", middle)
	node.position = _origin.world_to_local(middle)
	add_child(node, true)
	return node


func _on_recentered(_shift: Vector3) -> void:
	for node: Node in get_children():
		if node.has_meta(&"middle"):
			(node as Node3D).position = _origin.world_to_local(node.get_meta(&"middle"))
			(node as Node3D).reset_physics_interpolation()
	for light in _lights:
		light.visible = false
	# The lights find their lamps again now, not at the next look.
	_wait = 0.0


# What is always up

func _raise_signs(id: StringName) -> void:
	for place: Transform3D in _layout.signs[id]:
		var node := _holder(place.origin, "Sign" + String(id).to_pascal_case())
		var board := MeshInstance3D.new()
		board.mesh = _meshes[id]
		board.basis = place.basis
		board.visibility_range_end = SIGN_REACH
		node.add_child(board)


func _raise_beacons() -> void:
	var glow := QuadMesh.new()
	glow.size = Vector2.ONE * BEACON_WIDE
	var pads: Dictionary[StringName, Array] = {}
	for beacon in _layout.beacons:
		if not pads.has(beacon["pad"]):
			pads[beacon["pad"]] = []
		pads[beacon["pad"]].append(beacon)
	for pad in pads:
		var rows := pads[pad]
		var middle: Vector3 = rows[0]["at"]
		var node := _holder(middle, "Beacons" + String(pad).to_pascal_case())
		_beacon_crowd(node, _meshes[&"beacon"], rows.filter(func(row: Dictionary) -> bool: return row["fitting"]), middle, null)
		_beacon_crowd(node, _meshes[&"beacon_bulb"], rows.filter(func(row: Dictionary) -> bool: return row["fitting"]), middle, _beacon_bulb)
		var halos := _beacon_crowd(node, glow, rows, middle, _beacon_paint, 0.35)
		halos.add_to_group(&"night_glow")
		halos.visible = false
		# The shader makes them larger than their mesh.
		halos.custom_aabb = AABB(Vector3(-160, -60, -160), Vector3(320, 120, 320))


func _beacon_crowd(node: Node3D, mesh: Mesh, rows: Array, middle: Vector3, paint: Material, up := 0.0) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = paint != null
	many.use_custom_data = paint == _beacon_paint
	many.mesh = mesh
	many.instance_count = rows.size()
	for i in rows.size():
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, rows[i]["at"] - middle + Vector3.UP * (up if rows[i]["fitting"] else 0.0)))
		if many.use_colors:
			many.set_instance_color(i, rows[i]["tint"])
		if many.use_custom_data:
			many.set_instance_custom_data(i, Color(i * 1.9 + middle.x, 0, 0))
	var crowd := MultiMeshInstance3D.new()
	crowd.multimesh = many
	crowd.material_override = paint
	crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crowd.visibility_range_end = BEACON_REACH if paint == _beacon_paint else 900.0
	node.add_child(crowd)
	return crowd


# After dark

func _set_power(now: float) -> void:
	if is_equal_approx(now, power):
		return
	var were_lit := power > 0.02
	power = now
	_lamp_bulb.albedo_color = DARK_BULB.lerp(WorldGrade.hot(Color("ffc05c")), power)
	_beacon_bulb.albedo_color = WorldGrade.hot(Color.WHITE, lerpf(0.55, WorldGrade.HOT, power))
	_pool_paint.set_shader_parameter("power", power * 0.8)
	_halo_paint.set_shader_parameter("power", power * 1.4)
	_beacon_paint.set_shader_parameter("power", power)
	if were_lit != (power > 0.02):
		get_tree().set_group(&"night_glow", &"visible", power > 0.02)


## Lamps are many and real lights are few: they go to the lamps nearest the camera.
func _light_nearest(here: Vector3) -> void:
	var close: Array[Vector3] = []
	if power > 0.02:
		for head in _layout.heads:
			if head.distance_squared_to(here) < REAL_REACH * REAL_REACH:
				close.append(head)
		close.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(here) < b.distance_squared_to(here))
	for i in _lights.size():
		_lights[i].visible = i < close.size()
		if i < close.size():
			_lights[i].position = _origin.world_to_local(close[i]) + Vector3.DOWN * 0.4
			_lights[i].light_energy = 2.2 * power * (1.0 - smoothstep(REAL_REACH * 0.55, REAL_REACH, close[i].distance_to(here)))
