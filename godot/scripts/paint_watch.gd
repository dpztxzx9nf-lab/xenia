extends Node
## Readies the paints of what loads later, a place or a stretch of land, for lamplight and torchlight.
##
## The Compatibility renderer has a shader of its own for whether a lamp and whether a torch reaches a
## piece, and builds it when it is first drawn. When the street lamps of a town came on, that was some
## thirty of them within one frame. Here each new kind of paint is drawn in every light as soon as it
## is in the world, one light to a frame, on a speck in front of the player that is too small to see.

const SPECK := 0.002  # Metres. Much less than a pixel, that far away.
const AHEAD := 60.0  # Metres in front of the eyes, out of reach of the lamps round about.
const EACH_FRAME := 40  # Pieces looked at.
## Whether the lamp and the torch are on, for each frame a paint is drawn.
const MIXES: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]

var world: Viewport  # Only what is seen there counts, not the small pictures of the menus.
var _known: Dictionary[Array, bool] = {}
var _looked: Dictionary[int, bool] = {}  # Paints by their ids, once for alone and once for crowds.
var _new: Array[int] = []  # The ids of pieces that were not looked at yet.
var _due: Array[Array] = []  # Pairs of a paint and whether it is of a crowd.
var _stand: Node3D
var _step := 0


func _ready() -> void:
	world = get_viewport()
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	if is_instance_valid(_stand):
		_stand.queue_free()


func _on_node_added(node: Node) -> void:
	if node is MeshInstance3D or node is MultiMeshInstance3D:
		_new.append(node.get_instance_id())


## Notes a paint. True if no other of its kind was seen before.
func note(coat: Material, crowd: bool) -> bool:
	if coat == null:
		return false
	var id := coat.get_instance_id() * (-1 if crowd else 1)
	if _looked.has(id):
		return false
	_looked[id] = true
	var key := [crowd] + kind(coat)
	if key.size() == 1 or _known.has(key):
		return false
	_known[key] = true
	return true


## What decides which shader a paint needs. Two of the same colours are two kinds only if that differs.
static func kind(coat: Material) -> Array:
	if coat is ShaderMaterial:
		return [(coat as ShaderMaterial).shader]
	var plain := coat as BaseMaterial3D
	if plain == null:
		return []
	return [plain.shading_mode, plain.transparency, plain.blend_mode, plain.cull_mode, plain.billboard_mode, plain.specular_mode, plain.texture_filter,
		plain.vertex_color_use_as_albedo, plain.vertex_color_is_srgb, plain.emission_enabled, plain.normal_enabled, plain.rim_enabled, plain.clearcoat_enabled,
		plain.no_depth_test, plain.fixed_size, plain.disable_receive_shadows, plain.uv1_triplanar, plain.grow, plain.distance_fade_mode, plain.next_pass != null]


## The paints of a piece, and whether it stands for a crowd, whose shaders are others again.
static func paints(piece: Node) -> Array[Material]:
	var found: Array[Material] = []
	if piece is MeshInstance3D and piece.mesh:
		for i: int in piece.mesh.get_surface_count():
			found.append(piece.get_active_material(i))
	elif piece is MultiMeshInstance3D and piece.multimesh and piece.multimesh.mesh:
		var mesh: Mesh = piece.multimesh.mesh
		for i in mesh.get_surface_count():
			found.append(piece.material_override if piece.material_override else mesh.surface_get_material(i))
	return found


## A speck in this paint.
static func speck(coat: Material, crowd: bool) -> GeometryInstance3D:
	var box := BoxMesh.new()
	box.size = Vector3.ONE * SPECK
	var twin: GeometryInstance3D
	if crowd:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = box
		many.instance_count = 2
		for i in 2:
			many.set_instance_transform(i, Transform3D.IDENTITY)
		twin = MultiMeshInstance3D.new()
		twin.multimesh = many
	else:
		twin = MeshInstance3D.new()
		twin.mesh = box
	twin.material_override = coat
	return twin


func _process(_delta: float) -> void:
	for i in mini(EACH_FRAME, _new.size()):
		var piece := instance_from_id(_new.pop_back()) as Node
		if piece == null or not piece.is_inside_tree() or piece.get_viewport() != world:
			continue
		var crowd := piece is MultiMeshInstance3D
		for coat in paints(piece):
			if note(coat, crowd):
				_due.append([coat, crowd])
	if is_instance_valid(_stand):
		_stand.queue_free()
	_stand = null
	if not _due.is_empty():
		_show(_due[0], MIXES[_step])
		_step += 1
		if _step == MIXES.size():
			_step = 0
			_due.pop_front()


## A light that goes out still counts for whatever it reached, so every mix gets a speck of its own.
func _show(paint: Array, lit: Vector2i) -> void:
	var camera := world.get_camera_3d()
	if camera == null:
		return
	_stand = Node3D.new()
	_stand.name = "PaintSpeck"
	_stand.position.z = -AHEAD
	_stand.add_child(speck(paint[0], paint[1]))
	if lit.x == 1:
		var lamp := OmniLight3D.new()
		lamp.omni_range = 0.05
		lamp.light_energy = 0.0
		_stand.add_child(lamp)
	if lit.y == 1:
		var torch := SpotLight3D.new()
		torch.spot_range = 0.1
		torch.spot_angle = 60.0
		torch.position.z = 0.05
		torch.light_energy = 0.0
		_stand.add_child(torch)
	camera.add_child(_stand)
