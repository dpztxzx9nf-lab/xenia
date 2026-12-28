extends Node
## Draws the plain painted boxes and drums that a prop is made of as one mesh, so a prop costs one
## draw and not one for each plank.
##
## Nothing is taken out of the world. The pieces stay where they are, with their bodies, scripts and
## names, and are only put on no render layer while the joined mesh stands in for them. As soon as
## one of them is hidden, moved, painted, broken or freed, its prop is drawn piece by piece again,
## and a moment later joined anew without the one that changed.
##
## Only pieces that no script was ever given by name are joined: levers, lamps, doors, gauges and
## anything else that is meant to change have a name of their own.

const Quality := preload("res://scripts/graphics_quality.gd")

const STYLED := preload("res://scripts/world_gen/surfaces/style_prop.gdshader")
const PULL := 0.88  # How far the palette pulls on plain paint, as in style_prop.gdshader.

const WIDEST := 45.0  # A prop larger than this is joined in the parts it consists of.
const FEWEST := 2
const CELL := 24.0  # What lies about in a wide place is joined by squares of this size.
const CROWD_CELL := 40.0  # The same for what stands about in crowds.
const REJOIN := 1.0
const WATCHED_EACH_FRAME := 16
const WATCH_REACH := 60.0
const LISTED_EVERY := 0.5
const BUDGET_USEC := 1000  # What joining may take of a frame. All at once it was a stall of 50 ms and more.
## Set by world_perf_culler.gd on a piece whose shadow it holds back: what the piece casts up close.
const HELD := &"held_shadow"

## The branches of the world that are looked through.
const BRANCHES: Array[StringName] = [
	&"CampSupplies", &"PoiInteriors", &"PoiGenerators", &"PoiStashLockers", &"PoiExtractBeacons", &"WorldWeaponBenches",
	&"Wallet", &"BunkerVaults", &"SearchableWrecks", &"WorldDestruction", &"CoopRaids",
	&"VehicleGear", &"MmoArenas", &"ClanBases", &"PoiHoldouts", &"BlackMarket",
]
## Those whose parts each move, but as a whole.
const MOVING: Array[StringName] = []
## Those whose parts are a piece each, all over the world. Neighbours are joined.
const CROWDS: Array[StringName] = [&"NoFakeProps"]
## Parts that turn or slide with everything on them.
const HINGED: Array[StringName] = [&"Hinge", &"Lever", &"Wheel", &"Leaf", &"Lid"]
## What these make for themselves stands still, or moves as a whole.
const MAKERS: Array[String] = [
	"breachable_walls.gd", "breach_panel.gd", "multi_story_building.gd", "poi_room.gd", "cash_register.gd", "world_gun_range.gd",
	"world_time_trial.gd", "world_zombie_arena.gd", "bunker_view.gd", "roof_floodlight_bar.gd",
	"wood_fence.gd", "glass_pane.gd", "fort_watchtower.gd", "fort_sandbags.gd", "clan_base_generator.gd", "storm_drain_grates.gd",
]


class Batch extends RefCounted:
	var root: Node3D
	var shown: Array[MeshInstance3D] = []  # What stands in for the pieces.
	var pieces: Array[MeshInstance3D] = []
	var stands: Array[Transform3D] = []  # Where each piece is, seen from the root.
	var layers: PackedInt32Array = []
	var casts: PackedInt32Array = []
	var coats: Array[Material] = []
	var tints: PackedColorArray = []
	var reach := 0.0


static var _here: Node  # The one of the world that is up.

var batches: Array[Batch] = []
var _world: Node3D
var _batch_of: Dictionary[int, Batch] = {}
var _banned: Dictionary[int, bool] = {}
var _roots: Dictionary[int, bool] = {}  # Nodes that come and go by themselves.
var _waiting: Dictionary[int, float] = {}  # instance id -> seconds. A freed key could not be taken out.
## What is being joined a little each frame: what is still to be looked through, what was found
## fit, and then the groups that become a mesh each.
var _top: Node3D
var _unseen: Array[Node] = []
var _found: Array[MeshInstance3D] = []
var _jobs: Array[Array] = []  # [root, pieces]
var _slow := false  # Whether _join() leaves its work for later.
var _paints: Dictionary[Array, Material] = {}
var _looks: Dictionary[Material, Array] = {}
var _shapes: Dictionary[Mesh, Array] = {}
var _near: Array[Batch] = []
var _near_wait := 0.0
var _turn := 0
var _step := 0
var _over := false


func setup(world: Node3D) -> void:
	name = "StillBatches"
	_world = world
	_here = self
	for branch in CROWDS:
		_again(_world.get_node_or_null(NodePath(branch)) as Node3D)
	for branch in BRANCHES:
		var top := _world.get_node_or_null(NodePath(branch)) as Node3D
		if top and branch in MOVING:
			for part in top.get_children():
				if part is Node3D:
					join(part)
		elif top:
			join(top)


## A pane or a fence is about to look different: from now on it is drawn by itself.
static func let_go(piece: MeshInstance3D) -> void:
	if is_instance_valid(_here) and _here._batch_of.has(piece.get_instance_id()):
		_here._break(_here._batch_of[piece.get_instance_id()], piece)


## Something that hangs right under a crowd has come to stand where it belongs.
static func arrived(thing: Node3D) -> void:
	if is_instance_valid(_here) and thing.get_parent() is Node3D and thing.get_parent().name in CROWDS:
		_here._again(thing.get_parent() as Node3D)


func _again(top: Node3D) -> void:
	if top:
		_waiting[top.get_instance_id()] = REJOIN


## Begin to join what is under `top`, and do some more of it on each frame.
func _begin(top: Node3D) -> void:
	_top = top
	_unseen.assign([top])
	_found.clear()


## True as long as there is something left to do.
func _work_on() -> bool:
	var until := Time.get_ticks_usec() + BUDGET_USEC
	while Time.get_ticks_usec() < until:
		if not _jobs.is_empty():
			var job: Array = _jobs.pop_back()
			if is_instance_valid(job[0]) and (job[0] as Node3D).is_inside_tree():
				var left: Array[MeshInstance3D] = []
				for piece: Variant in job[1]:
					# It may have been broken or put away since it was found.
					if is_instance_valid(piece) and piece.is_inside_tree() and job[0].is_ancestor_of(piece) and _fits(piece, job[0]) \
							and piece.is_visible_in_tree() == job[0].is_visible_in_tree():
						left.append(piece)
				_join_now(job[0], left)
			continue
		if not is_instance_valid(_top) or not _top.is_inside_tree():
			_top = null
			_unseen.clear()
			_found.clear()
			_looks.clear()
			_shapes.clear()
			return false
		if not _unseen.is_empty():
			var node: Variant = _unseen.pop_back()
			if is_instance_valid(node):
				_unseen.append_array(node.get_children())
				if node is MeshInstance3D and node != _top and _fits(node, _top):
					_found.append(node)
			continue
		_slow = true
		_sort_out(_top, _found.filter(func(piece: Variant) -> bool: return is_instance_valid(piece) and piece.is_inside_tree()))
		_slow = false
		_found.clear()
		_top = null
	return true


## Join what can be joined under `top` now, prop by prop. For the loading screen.
func join(top: Node3D) -> void:
	var found: Array[MeshInstance3D] = []
	for node: MeshInstance3D in top.find_children("*", "MeshInstance3D", true, false):
		if _fits(node, top):
			found.append(node)
	_sort_out(top, found)
	_looks.clear()
	_shapes.clear()


func _sort_out(top: Node3D, found: Array[MeshInstance3D]) -> void:
	if top.name in CROWDS:
		_square_up(top, found.filter(func(piece: MeshInstance3D) -> bool: return piece.is_visible_in_tree()))
	elif found.size() >= FEWEST:
		_part(top, found)


## A piece that was made after the world was: its prop is joined once it has been left alone a while.
func note(piece: Node, branch: StringName) -> void:
	if branch in CROWDS:
		_again(_world.get_node_or_null(NodePath(branch)) as Node3D)
	if branch not in BRANCHES or not String(piece.name).begins_with("@"):
		return
	var top := _world.get_node(NodePath(branch)) as Node3D
	var prop := piece.get_parent() as Node3D
	while prop and prop != top and prop.get_parent() != top:
		prop = prop.get_parent() as Node3D
	if prop and prop is not CharacterBody3D:  # The zombies of a holdout stand among its props.
		_waiting[prop.get_instance_id()] = REJOIN


func _exit_tree() -> void:
	_over = true


func _process(delta: float) -> void:
	for id: int in _waiting.keys():
		var root := instance_from_id(id) as Node3D
		if root == null:
			_waiting.erase(id)
			continue
		_waiting[id] -= delta
		if _waiting[id] <= 0.0:
			if _top == null and _jobs.is_empty():
				_waiting.erase(id)
				_begin(root)
	if _top != null or not _jobs.is_empty():
		_work_on()
	_near_wait -= delta
	if _near_wait <= 0.0:
		_near_wait = LISTED_EVERY
		_list_near()
	for i in WATCHED_EACH_FRAME:
		if _turn >= _near.size():
			_turn = 0
			if _near.is_empty():
				return
		var batch := _near[_turn]
		if _step >= batch.pieces.size() or batch.shown.is_empty():
			_step = 0
			_turn += 1
			continue
		if _changed(batch, _step):
			_break(batch, batch.pieces[_step])
		_step += 1


## The origin of the scene moved, and some props are carried along piece by piece.
func realign() -> void:
	for batch in batches:
		if is_instance_valid(batch.root) and is_instance_valid(batch.pieces[0]):
			var stand := batch.root.global_transform.affine_inverse() * batch.pieces[0].global_transform * batch.stands[0].affine_inverse()
			for shown in batch.shown:
				shown.transform = stand
				shown.reset_physics_interpolation()
			for i in batch.stands.size():
				batch.stands[i] = stand * batch.stands[i]


## How many pieces are drawn by a joined mesh just now.
func joined() -> int:
	return _batch_of.size()


# What may be joined

func _fits(piece: MeshInstance3D, top: Node3D) -> bool:
	if _banned.has(piece.get_instance_id()) or _batch_of.has(piece.get_instance_id()):
		return false
	if not String(piece.name).begins_with("@") or not piece.visible or piece.layers == 0 or piece.get_child_count() > 0 or piece.get_script() != null:
		return false
	if piece.mesh == null or piece.skin != null or piece.mesh.get_surface_count() != 1 or piece.top_level or piece.visibility_range_begin > 0.0 or piece.transparency > 0.0 or piece.material_overlay != null:
		return false
	if piece.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY or piece.global_basis.determinant() <= 0.0:
		return false
	if _look(piece.get_active_material(0)).is_empty():
		return false
	var above := piece.get_parent()
	while above != top.get_parent():
		var script := above.get_script() as Script
		if above != top and script != null and script.resource_path.get_file() not in MAKERS:
			return false
		above = above.get_parent()
	return true


## What a coat of paint is like but for its colour. Empty for anything that is not plain paint.
func _look(coat: Material) -> Array:
	if _looks.has(coat):
		return _looks[coat]
	var look: Array = []
	var plain := coat as StandardMaterial3D
	if plain and plain.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL and (plain.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED or plain.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and plain.vertex_color_use_as_albedo) \
			and plain.blend_mode == BaseMaterial3D.BLEND_MODE_MIX and plain.next_pass == null and plain.albedo_texture == null \
			and plain.metallic_texture == null and plain.roughness_texture == null and plain.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED \
			and not plain.emission_enabled and not plain.normal_enabled and not plain.rim_enabled and not plain.clearcoat_enabled \
			and not plain.anisotropy_enabled and not plain.ao_enabled and not plain.heightmap_enabled and not plain.subsurf_scatter_enabled \
			and not plain.backlight_enabled and not plain.detail_enabled and not plain.grow and not plain.fixed_size and not plain.no_depth_test \
			and not plain.disable_fog and not plain.disable_receive_shadows and not plain.proximity_fade_enabled and not plain.disable_ambient_light \
			and plain.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_DISABLED \
			and (not plain.vertex_color_use_as_albedo or plain.vertex_color_is_srgb and plain.albedo_color == Color.WHITE):
		look = [plain.metallic, plain.metallic_specular, plain.roughness, plain.cull_mode, plain.transparency, PULL]
	var styled := coat as ShaderMaterial
	if styled and styled.shader == STYLED and styled.next_pass == null:
		look = [_value(styled, &"metallic", 0.0), 0.5, _value(styled, &"roughness", 0.88), BaseMaterial3D.CULL_BACK, BaseMaterial3D.TRANSPARENCY_DISABLED, _value(styled, &"pull", PULL)]
	_looks[coat] = look
	return look


static func _value(coat: ShaderMaterial, key: StringName, otherwise: Variant) -> Variant:
	var value: Variant = coat.get_shader_parameter(key)
	return otherwise if value == null else value


## Whether the colours are those of the mesh and not one for all of it.
static func _in_colors(coat: Material) -> bool:
	if coat is ShaderMaterial:
		return _value(coat, &"painted", 0.0) > 0.5
	return (coat as StandardMaterial3D).vertex_color_use_as_albedo


static func _tint(coat: Material) -> Color:
	if coat is ShaderMaterial:
		return _value(coat, &"tint", Color.WHITE)
	return (coat as StandardMaterial3D).albedo_color


## Joins the pieces under one root if they stand close enough together, or else goes on below it.
func _part(root: Node3D, found: Array[MeshInstance3D]) -> void:
	if found.size() < FEWEST:
		return
	var box := AABB(found[0].global_position, Vector3.ZERO)
	var away: Dictionary[Node3D, Array] = {}
	var together: Array[MeshInstance3D] = []
	for piece in found:
		box = box.merge(piece.global_transform * piece.get_aabb())
		# What comes and goes or moves by itself is a prop of its own.
		var own: Node3D = null
		var above := piece.get_parent() as Node3D
		while above != root:
			if not above.visible or _roots.has(above.get_instance_id()) or above.name in HINGED or above is AnimatableBody3D or above is RigidBody3D or above is CharacterBody3D:
				own = above
			above = above.get_parent() as Node3D
		if own:
			away.get_or_add(own, []).append(piece)
		else:
			together.append(piece)
	if box.get_longest_axis_size() <= WIDEST:
		_join(root, together)
	else:
		var flat: Array[MeshInstance3D] = []
		for piece in together:
			var below: Node3D = piece
			while below.get_parent() != root:
				below = below.get_parent() as Node3D
			if below != piece:
				away.get_or_add(below, []).append(piece)
			else:
				flat.append(piece)
		_square_up(root, flat)
	for next in away:
		var rest: Array[MeshInstance3D] = []
		rest.assign(away[next])
		_part(next, rest)


## Joins pieces that have nothing in common but where they are.
func _square_up(root: Node3D, found: Array[MeshInstance3D]) -> void:
	var home := root.global_transform.affine_inverse()
	var cells: Dictionary[Vector3i, Array] = {}
	var wide := CROWD_CELL if root.name in CROWDS else CELL
	for piece in found:
		cells.get_or_add(Vector3i((home * piece.global_position / wide).floor()), []).append(piece)
	for cell in cells:
		var close: Array[MeshInstance3D] = []
		close.assign(cells[cell])
		_join(root, close)


# Joining

func _join(root: Node3D, found: Array[MeshInstance3D]) -> void:
	if found.size() < FEWEST:
		return
	if _slow:
		_jobs.append([root, found])
	else:
		_join_now(root, found)


## What a piece casts when it is near enough to.
static func _casts(piece: GeometryInstance3D) -> GeometryInstance3D.ShadowCastingSetting:
	return piece.get_meta(HELD, piece.cast_shadow)


func _join_now(root: Node3D, found: Array[MeshInstance3D]) -> void:
	if found.size() < FEWEST:
		return
	var sorts: Dictionary[Array, Array] = {}
	for piece in found:
		var look := _look(piece.get_active_material(0))
		# Painted with the colours of its corners or in one colour: the joined mesh is the same.
		sorts.get_or_add([look, _casts(piece), piece.layers, piece.visibility_range_end <= 0.0], []).append(piece)
	var batch := Batch.new()
	batch.root = root
	var home := root.global_transform.affine_inverse()
	for sort in sorts:
		if sorts[sort].size() >= FEWEST:
			_merge(batch, home, sort, sorts[sort])
	if batch.pieces.is_empty():
		return
	batches.append(batch)
	for piece in batch.pieces:
		_batch_of[piece.get_instance_id()] = batch
		piece.layers = 0
		piece.remove_meta(HELD)
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # The joined mesh throws it.
		piece.visibility_changed.connect(_on_seen.bind(piece))
		piece.tree_exiting.connect(_on_gone.bind(piece))


func _merge(batch: Batch, home: Transform3D, sort: Array, found: Array) -> void:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var order := PackedInt32Array()
	var far := 0.0
	for piece: MeshInstance3D in found:
		var shape := _shape(piece.mesh)
		var stand := home * piece.global_transform
		var first := points.size()
		points.append_array(stand * (shape[0] as PackedVector3Array))
		normals.append_array(Transform3D(stand.basis.inverse().transposed(), Vector3.ZERO) * (shape[1] as PackedVector3Array))
		var coat := piece.get_active_material(0)
		var tint := _tint(coat)
		if _in_colors(coat) and shape[3] is PackedColorArray:
			colors.append_array(shape[3])
		else:
			var flat := PackedColorArray()
			flat.resize((shape[0] as PackedVector3Array).size())
			flat.fill(tint)
			colors.append_array(flat)
		for i: int in shape[2]:
			order.append(first + i)
		far = maxf(far, (piece.get_meta(Quality.BASE, Vector2(0.0, piece.visibility_range_end)) as Vector2).y)
		batch.pieces.append(piece)
		batch.stands.append(stand)
		batch.layers.append(piece.layers)
		batch.casts.append(_casts(piece))
		batch.coats.append(coat)
		batch.tints.append(tint)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _paint(sort[0]))
	var shown := MeshInstance3D.new()
	shown.name = "Joined"
	shown.mesh = mesh
	shown.cast_shadow = sort[1]
	shown.layers = sort[2]
	shown.set_meta(&"joined", true)
	batch.reach = maxf(batch.reach, mesh.get_aabb().size.length() * 0.5)
	if not sort[3]:
		Settings.limit_sight(shown, far + mesh.get_aabb().size.length() * 0.5)
	batch.shown.append(shown)
	batch.root.add_child(shown)


func _paint(look: Array) -> Material:
	if not _paints.has(look):
		if look[4] == BaseMaterial3D.TRANSPARENCY_DISABLED and look[3] == BaseMaterial3D.CULL_BACK:
			var styled := WorldStyle.prop(look[2], look[0])
			styled.set_shader_parameter(&"pull", look[5])
			_paints[look] = styled
			return styled
		var paint := StandardMaterial3D.new()
		paint.vertex_color_use_as_albedo = true
		paint.vertex_color_is_srgb = true
		paint.metallic = look[0]
		paint.metallic_specular = look[1]
		paint.roughness = look[2]
		paint.cull_mode = look[3]
		paint.transparency = look[4]
		_paints[look] = paint
	return _paints[look]


## [corners, normals, order, colours] of a mesh.
func _shape(mesh: Mesh) -> Array:
	if not _shapes.has(mesh):
		var arrays := mesh.surface_get_arrays(0)
		var order: Variant = arrays[Mesh.ARRAY_INDEX]
		if not order is PackedInt32Array or (order as PackedInt32Array).is_empty():
			order = PackedInt32Array(range((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()))
		_shapes[mesh] = [arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_NORMAL], order, arrays[Mesh.ARRAY_COLOR]]
	return _shapes[mesh]


# Coming apart

func _changed(batch: Batch, i: int) -> bool:
	var piece := batch.pieces[i]
	if not is_instance_valid(piece) or not is_instance_valid(batch.root):
		return true
	var coat := piece.get_active_material(0)
	return coat != batch.coats[i] or _tint(coat) != batch.tints[i] \
			or not (batch.root.global_transform * batch.stands[i]).is_equal_approx(piece.global_transform)


func _on_seen(piece: MeshInstance3D) -> void:
	var batch: Batch = _batch_of.get(piece.get_instance_id())
	if batch == null or piece.is_visible_in_tree() == batch.root.is_visible_in_tree():
		return
	if not piece.visible:
		_break(batch, piece)
		return
	# Not the piece but something above it went away: from now on that is a prop of its own.
	var above := piece.get_parent() as Node3D
	while above and above != batch.root:
		if not above.visible:
			_roots[above.get_instance_id()] = true
		above = above.get_parent() as Node3D
	_break(batch, null)


func _on_gone(piece: MeshInstance3D) -> void:
	var batch: Batch = _batch_of.get(piece.get_instance_id())
	if _over or batch == null:
		return
	if batch.root.is_inside_tree() and not batch.root.is_queued_for_deletion():
		_break(batch, piece)
		return
	# All of it goes.
	_batch_of.erase(piece.get_instance_id())
	batches.erase(batch)
	_near.erase(batch)


## Draws every piece by itself again. `why` is the one that changed.
func _break(batch: Batch, why: MeshInstance3D) -> void:
	for shown in batch.shown:
		if is_instance_valid(shown):
			shown.visible = false
			shown.queue_free()
	batch.shown.clear()
	for i in batch.pieces.size():
		var piece := batch.pieces[i]
		if not is_instance_valid(piece):
			continue
		if why and _changed(batch, i):
			_banned[piece.get_instance_id()] = true  # The spokes of a wheel all turn at once.
		_batch_of.erase(piece.get_instance_id())
		piece.visibility_changed.disconnect(_on_seen)
		piece.tree_exiting.disconnect(_on_gone)
		piece.layers = batch.layers[i]
		piece.cast_shadow = batch.casts[i] as GeometryInstance3D.ShadowCastingSetting
	batches.erase(batch)
	_near.erase(batch)
	if is_instance_valid(why):
		_banned[why.get_instance_id()] = true
	if is_instance_valid(batch.root) and batch.root.is_inside_tree():
		_waiting[batch.root.get_instance_id()] = REJOIN


func _list_near() -> void:
	_near.clear()
	var camera := _world.get_viewport().get_camera_3d()
	if camera == null:
		return
	var here := camera.global_position
	for i in range(batches.size() - 1, -1, -1):
		var batch := batches[i]
		if not is_instance_valid(batch.root):
			batches.remove_at(i)
			continue
		var far := WATCH_REACH + batch.reach
		if batch.shown[0].global_position.distance_squared_to(here) < far * far and batch.root.is_visible_in_tree():
			_near.append(batch)
