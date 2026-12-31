extends Node
## Keeps the open world inside what a modest computer can draw.
##
## Six things, a little of them on each frame at most:
##   pieces  Every mesh of the furnished world gets an end to its sight by its size, and only the
##           large ones cast a shadow. Done once for each, as it arrives.
##   groups  Whole yards and hubs are put away once nothing in them could be made out.
##   still   The boxes that a prop is made of are drawn as one, see still_batches.gd.
##   lights  Of all the lamps in the world, the renderer is only given the nearest few.
##   dusk    Fixed lamps far off are hidden altogether, and come back long before they can shine
##           on anything in sight.
##   shadows Whatever stands too far off for its shadow to reach the ground that is shaded casts none.
##
## What a script says about its own lamp or prop is never changed close by. A lamp that is out of
## the budget is only held back from the renderer, so `visible` still says whether it is lit, for
## the zombies it draws, for its switch and for whoever shot it out.

const LIGHTS_MOST := 8
const LIGHTS_REACH := 42.0
const LIGHTS_EVERY := 0.2
const GROUPS_EVERY := 0.25
const KEPT := 0.8  # A lamp that shines already counts as this much nearer, so two never take turns.
const DARK := 0.01
## Lamps nearer than this are looked at every time, and all the others in turns, once in this many seconds.
const LAMPS_NEAR := 125.0
const LAMPS_ROUND := 0.6
const LAMPS_LEAP := 30.0  # After a jump of this many metres all of them at once.
## A lamp further off than this is hidden, and shown again once it is nearer than the other.
const LAMP_GONE := 85.0
const LAMP_BACK := 72.0
## These are asked whether they are lit from any distance.
const LAMPS_KEPT: Array[StringName] = [&"Headlamp"]

const Atmosphere := preload("res://scripts/world_gen/atmosphere/world_atmosphere.gd")
const SHADOWS_EACH_FRAME := 48
const SHADOW_LONG := 7.7  # How many times its height the longest shadow is: the sun stops at LOWEST_LIGHT.
const SHADOW_MOST := 90.0
const SHADOW_KEEP := 6.0
## A piece smaller than this throws its shadow only close by. Further off it is a smudge.
const SHADOW_SMALL := 2.3
const SHADOW_SMALL_REACH := 45.0

## The longest side of a piece, and how far off it is still drawn.
const SIGHT: Array[Vector2] = [Vector2(0.6, 45.0), Vector2(1.8, 65.0), Vector2(4.0, 110.0), Vector2(12.0, 180.0), Vector2(60.0, 260.0)]
const SMALL := 1.8  # Anything smaller throws no shadow.
const SLACK := 4.0
## Below this many metres a ball or a ring needs no more sides than this. The engine's own have 64.
const ROUND: Array[Vector2] = [Vector2(0.25, 16.0), Vector2(0.8, 24.0), Vector2(2.0, 32.0)]
## Pieces at least this long are on the corner map's picture of the ground.
const MAPPED := 4.0
const Minimap := preload("res://scripts/minimap.gd")
const Still := preload("res://scripts/world_gen/still_batches.gd")

## The furnished parts of the world. The ground, the landmarks on the horizon, people, vehicles
## and the signals of events keep the ranges they were made with.
const FURNISHED: Array[StringName] = [
	&"ClanBases", &"PoiInteriors", &"NoFakeProps", &"WorldDensity", &"BunkerVaults", &"StormDrains",
	&"SearchableWrecks", &"WorldDestruction", &"MmoArenas", &"InteractiveProps",
	&"VehicleGear", &"PoiGenerators", &"PoiExtractBeacons", &"PoiStashLockers",
	&"WorldWeaponBenches", &"LootCrates", &"Wallet", &"CoopRaids", &"FireGrid",
	&"VehicleLogistics", &"CoastalWaters", &"PoiHoldouts", &"BlackMarket",
]
## What drives about is seen this many times as far as a prop of its size.
const VEHICLES: Array[StringName] = []
const VEHICLE_SIGHT := 1.8
const VEHICLE_WHOLE := 4.0  # A train's larger pieces are seen from as far off as they always were.
## The rest of what stands still.
const GROUND: Array[StringName] = [&"Zone", &"HorizonLandmarks"]
## Never seen from above.
const BURIED: Array[StringName] = [&"BunkerVaults", &"StormDrains"]
## Under the ground, indoors or as thin as a pane: the sun never throws their shadow outdoors.
const SHADELESS: Array[StringName] = [&"BunkerVaults", &"StormDrains", &"WorldDestruction", &"WorldWeaponBenches", &"PoiStashLockers", &"LootCrates"]

## [parent, name of the group or * for each, metres]
const GROUPS: Array[Array] = [
	[^"ClanBases", "*/Yard", 130.0],
	[^"PoiGenerators", "PoiHub*", 130.0],
	[^"CoopRaids", "RaidSite*", 130.0],
]
const GROUP_KEEP := 8.0

var still: Still
## How many lamps the renderer has now.
var lights_on := 0

var _world: Node3D
var _player: Node3D
var _lights: Array[Light3D] = []
var _known: Dictionary[int, bool] = {}
var _shining: Dictionary[int, bool] = {}
var _groups: Array[Array] = []  # [node, metres]
var _fresh: Array[Node] = []
var _hidden_lamps: Dictionary[int, bool] = {}
var _near_lamps: Dictionary = {}  # Its id -> the lamp, which may be gone by now.
var _lamp := 0
var _lamps_from := Vector3.INF
var _casters: Array[GeometryInstance3D] = []
var _caster := 0
var _light_wait := 0.0
var _group_wait := 0.0


static func boot(world: Node3D, player: Node3D) -> Node:
	var made := new()
	made.name = "WorldPerfCuller"
	made._world = world
	made._player = player
	return made


func _ready() -> void:
	process_priority = 100  # After every script has had its say about its lamps.
	for node in _world.find_children("*", "VisualInstance3D", true, false):
		_take(node)
	for row: Array in GROUPS:
		_gather(row)
	still = Still.new()
	still.setup(_world)
	add_child(still)
	get_tree().node_added.connect(_on_added)
	_tick_groups()
	_tick_lights()
	_tick_shadows(_casters.size())


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_on_added):
		get_tree().node_added.disconnect(_on_added)


func _process(delta: float) -> void:
	_group_wait -= delta
	_light_wait -= delta
	if _group_wait <= 0.0:
		_group_wait = GROUPS_EVERY
		if not _fresh.is_empty():
			_take_fresh()
		_tick_groups()
	if _light_wait <= 0.0:
		_light_wait = LIGHTS_EVERY
		_share_lights()
	_tick_far_lamps(ceili(_lights.size() * delta / LAMPS_ROUND))
	_tick_shadows(SHADOWS_EACH_FRAME)


# Pieces

func _on_added(node: Node) -> void:
	if node is VisualInstance3D:
		_fresh.append(node)


func _take_fresh() -> void:
	var batch: Array = _fresh
	_fresh = []
	for node: Variant in batch:
		if is_instance_valid(node) and node.is_inside_tree() and _world.is_ancestor_of(node):
			_take(node)


func _take(node: Node) -> void:
	if node is OmniLight3D or node is SpotLight3D:
		# The player's own flashlight and muzzle flash are not the world's.
		if not node.has_meta(&"unshared") and not _known.has(node.get_instance_id()) and not _player.is_ancestor_of(node) and node.get_viewport() == _world.get_viewport():
			_known[node.get_instance_id()] = true
			node.shadow_enabled = false
			_lights.append(node)
			_near_lamps[node.get_instance_id()] = node
		return
	if node is GeometryInstance3D and node.get_viewport() == _world.get_viewport():
		_note_caster(node)
	if node is GeometryInstance3D and not node.has_meta(&"joined"):
		if node is MeshInstance3D and (node as MeshInstance3D).mesh is PrimitiveMesh:
			_round_off(node.mesh, node.get_aabb().get_longest_axis_size() * node.global_basis.get_scale().abs()[node.global_basis.get_scale().abs().max_axis_index()])
		var branch := _branch(node)
		if branch in GROUND or branch in FURNISHED and branch not in BURIED:
			_map(node)
		if branch in FURNISHED:
			_fit(node, branch)
			if still and node is MeshInstance3D:
				still.note(node, branch)
		elif branch in VEHICLES or String(branch).begins_with("Buggy_"):
			_fit_vehicle(node, branch)


## The name of the part of the world a node is in.
func _branch(node: Node) -> StringName:
	while node and node.get_parent() != _world:
		node = node.get_parent()
	return node.name if node else &""


## Puts a large piece that stands still on the corner map's picture.
func _map(piece: GeometryInstance3D) -> void:
	if piece is MeshInstance3D and piece.skin or piece is GPUParticles3D or piece is CPUParticles3D:
		return
	var long := (piece.get_aabb().size * piece.global_basis.get_scale()).abs()
	if maxf(long.x, maxf(long.y, long.z)) < MAPPED:
		return
	var above := piece.get_parent()
	while above != _world:
		if above is CharacterBody3D or above is RigidBody3D or above is AnimatableBody3D:
			return
		above = above.get_parent()
	piece.layers |= Minimap.PICTURE_LAYER


func _fit(piece: GeometryInstance3D, branch: StringName) -> void:
	# People and animals keep their shadows, and look after their own distance.
	if piece is GPUParticles3D or piece is CPUParticles3D or piece is MeshInstance3D and piece.skin:
		return
	var long := (piece.get_aabb().size * piece.global_basis.get_scale()).abs()
	var side := maxf(long.x, maxf(long.y, long.z))
	if side <= 0.0:
		return
	if piece.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and (side < SMALL or branch in SHADELESS or piece.get_meta(&"lod", &"") in [&"detail", &"light"]):
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# An outside wall is seen from as far off as its builder said.
	if piece.get_meta(&"lod", &"") == &"shell" or piece.visibility_range_begin > 0.0:
		return
	for row in SIGHT:
		if side < row.x:
			Settings.limit_sight(piece, row.y, SLACK)
			return


## The small parts of a vehicle go first, and the whole of it at a third of a kilometre, where it
## is a few dots wide.
func _fit_vehicle(piece: GeometryInstance3D, branch: StringName) -> void:
	if piece is not MeshInstance3D or (piece as MeshInstance3D).skin or piece.visibility_range_begin > 0.0:
		return
	var long := (piece.get_aabb().size * piece.global_basis.get_scale()).abs()
	var side := maxf(long.x, maxf(long.y, long.z))
	if side <= 0.0 or branch in VEHICLES and side > VEHICLE_WHOLE:
		return
	for row in SIGHT:
		if side < row.x:
			# Dials and knobs behind the glass need no longer reach than any other small thing.
			Settings.limit_sight(piece, row.y * (VEHICLE_SIGHT if side > SMALL else 1.0), SLACK)
			return


## The engine makes every ball of four thousand triangles, also one for the bulb of a lamp.
static func _round_off(mesh: Mesh, side: float) -> void:
	var sides := 0
	for row in ROUND:
		if side < row.x:
			sides = int(row.y)
			break
	if sides == 0:
		return
	if mesh is SphereMesh and (mesh as SphereMesh).radial_segments > sides:
		(mesh as SphereMesh).radial_segments = sides
		(mesh as SphereMesh).rings = mini((mesh as SphereMesh).rings, sides / 2)
	elif mesh is TorusMesh and (mesh as TorusMesh).rings > sides:
		(mesh as TorusMesh).rings = sides
		(mesh as TorusMesh).ring_segments = mini((mesh as TorusMesh).ring_segments, 12)
	elif mesh is CylinderMesh and (mesh as CylinderMesh).radial_segments > sides:
		(mesh as CylinderMesh).radial_segments = sides
		(mesh as CylinderMesh).rings = 1
	elif mesh is CapsuleMesh and (mesh as CapsuleMesh).radial_segments > sides:
		(mesh as CapsuleMesh).radial_segments = sides
		(mesh as CapsuleMesh).rings = mini((mesh as CapsuleMesh).rings, 6)


# Groups

func _gather(row: Array) -> void:
	var parent := _world.get_node_or_null(row[0])
	if parent == null:
		return
	var path := String(row[1]).split("/")
	var found: Array[Node] = [parent]
	for part in path:
		var next: Array[Node] = []
		for node in found:
			for child in node.get_children():
				if child is Node3D and child is not GeometryInstance3D and String(child.name).match(part):
					next.append(child)
		found = next
	for node in found:
		_groups.append([node, row[2]])


## Where the world is looked at from: the camera, and a security camera that somebody watches.
func _eyes() -> Array[Vector3]:
	var eyes: Array[Vector3] = []
	var camera := _world.get_viewport().get_camera_3d()
	eyes.append(camera.global_position if camera else _player.global_position)
	for other: Node3D in get_tree().get_nodes_in_group(&"world_eyes"):
		eyes.append(other.global_position)
	return eyes


static func _gap(eyes: Array[Vector3], at: Vector3) -> float:
	var gap := INF
	for eye in eyes:
		gap = minf(gap, eye.distance_squared_to(at))
	return gap


func _tick_groups() -> void:
	var eyes := _eyes()
	var shown := false
	for i in range(_groups.size() - 1, -1, -1):
		var node: Variant = _groups[i][0]
		if not is_instance_valid(node):
			_groups.remove_at(i)
			continue
		var far: float = _groups[i][1] + (GROUP_KEEP if node.visible else 0.0)
		var near := _gap(eyes, node.global_position) < far * far
		if near != node.visible:
			node.visible = near
			shown = shown or near
	if shown:
		_tick_lights()  # What was put away comes back with all its lamps.


# Shadows

func _note_caster(piece: GeometryInstance3D) -> void:
	# A body's coarse double and what follows a skeleton change by their own rules.
	if piece.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON or piece is MeshInstance3D and (piece as MeshInstance3D).skin \
			or piece is GPUParticles3D or piece is CPUParticles3D or _player.is_ancestor_of(piece):
		return
	_casters.append(piece)


## Looks at the next few pieces. What is held back keeps what it was in Still.HELD.
func _tick_shadows(count: int) -> void:
	if _casters.is_empty():
		return
	var eyes := _eyes()
	for i in mini(count, _casters.size()):
		if _caster >= _casters.size():
			_caster = 0
		var piece: Variant = _casters[_caster]
		if not is_instance_valid(piece):
			# The last piece may be freed too, and a freed object can never be written into this typed array.
			var last: Variant = _casters[-1]
			if _caster < _casters.size() - 1 and is_instance_valid(last):
				_casters[_caster] = last
			_casters.pop_back()
			if _casters.is_empty():
				return
			continue
		_caster += 1
		if piece.layers == 0 or not piece.is_inside_tree():
			continue  # Joined with others: see still_batches.gd.
		var held: bool = piece.has_meta(Still.HELD)
		if not held and piece.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			continue
		var box: AABB = piece.global_transform * piece.get_aabb()
		var reach := Atmosphere.SHADOW_REACH + minf(box.size.y * SHADOW_LONG, SHADOW_MOST) + (SHADOW_KEEP if not held else 0.0)
		if box.get_longest_axis_size() < SHADOW_SMALL:
			reach = SHADOW_SMALL_REACH + (SHADOW_KEEP if not held else 0.0)
		if piece.has_meta(&"shade_within"):
			reach = minf(reach, float(piece.get_meta(&"shade_within")) + (SHADOW_KEEP if not held else 0.0))
		var gap := INF
		for eye in eyes:
			gap = minf(gap, eye.distance_to(eye.clamp(box.position, box.end)))
		if gap > reach:
			piece.set_meta(Still.HELD, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif held:
			piece.cast_shadow = piece.get_meta(Still.HELD)
			piece.remove_meta(Still.HELD)


# Lights

## All of them at once: after a jump, and when a whole yard has come back.
func _tick_lights() -> void:
	_lamp = 0
	_tick_far_lamps(_lights.size())
	_share_lights()


## A few of all the lamps there are. Those that come near are told to _share_lights().
func _tick_far_lamps(count: int) -> void:
	if _lights.is_empty():
		return
	var eyes := _eyes()
	if not eyes.is_empty():
		if eyes[0].distance_squared_to(_lamps_from) > LAMPS_LEAP * LAMPS_LEAP and _lamps_from.is_finite() and count < _lights.size():
			_lamps_from = eyes[0]
			_tick_lights()
			return
		_lamps_from = eyes[0]
	for i in mini(count, _lights.size()):
		if _lamp >= _lights.size():
			_lamp = 0
			if _lights.is_empty():
				return
		var light: Variant = _lights[_lamp]
		if not is_instance_valid(light):
			_lights.remove_at(_lamp)
			continue
		_lamp += 1
		if not light.is_inside_tree():
			continue
		var gap := _look_at_lamp(light, eyes)
		if gap < LAMPS_NEAR * LAMPS_NEAR:
			_near_lamps[light.get_instance_id()] = light
		else:
			_near_lamps.erase(light.get_instance_id())


## Puts it away far off and brings it back. How far it is, squared.
func _look_at_lamp(light: Light3D, eyes: Array[Vector3]) -> float:
	var id := light.get_instance_id()
	var gap := _gap(eyes, light.global_position)
	if _hidden_lamps.has(id) and (gap < LAMP_BACK * LAMP_BACK or light.visible):
		_hidden_lamps.erase(id)
		light.visible = true
	if not light.is_visible_in_tree():
		return gap
	if gap > LAMP_GONE * LAMP_GONE and light.name not in LAMPS_KEPT:
		_hidden_lamps[id] = true
		light.visible = false
	elif gap > LIGHTS_REACH * LIGHTS_REACH or light.light_energy <= DARK:
		_give(light, false)
	return gap


## Which of the lamps that are near the renderer gets.
func _share_lights() -> void:
	var eyes := _eyes()
	var near: Array[Array] = []
	for id: int in _near_lamps.keys():
		var light: Variant = _near_lamps[id]
		if not is_instance_valid(light):
			_near_lamps.erase(id)
			continue
		if not light.is_inside_tree():
			continue
		var gap := _look_at_lamp(light, eyes)
		if gap <= LIGHTS_REACH * LIGHTS_REACH and light.light_energy > DARK and light.is_visible_in_tree():
			near.append([gap * (KEPT if _shining.has(light.get_instance_id()) else 1.0), light])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_shining.clear()
	for i in near.size():
		var light: Light3D = near[i][1]
		_give(light, i < LIGHTS_MOST)
		if i < LIGHTS_MOST:
			_shining[light.get_instance_id()] = true
	lights_on = _shining.size()


func _give(light: Light3D, on: bool) -> void:
	RenderingServer.instance_set_visible(light.get_instance(), on)
