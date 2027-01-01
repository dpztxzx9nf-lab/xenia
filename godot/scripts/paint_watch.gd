extends Node
## Readies the paints of what loads later, a place or a stretch of land, for lamplight and torchlight.
##
## The Compatibility renderer has a shader of its own for whether a lamp and whether a torch reaches a
## piece, and builds it when it is first drawn. When the street lamps of a town came on, that was some
## thirty of them within one frame. Here each new kind of paint is drawn in every light as soon as it
## is in the world, one light to a frame, on a speck in front of the player that is too small to see.
##
## Words in the world have paints that only the engine gets to see, another for each way to set them up.
## So here they stand for themselves, as a list of what makes the difference: see words().

const SPECK := 0.002  # Metres. Much less than a pixel, that far away.
const AHEAD := 60.0  # Metres in front of the eyes, out of reach of the lamps round about.
const EACH_FRAME := 40  # Pieces looked at.
## Whether the lamp and the torch are on, for each frame a paint is drawn.
const MIXES: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]

## The properties of a plain paint that make a shader of its own, in the order of kind().
const PLAIN: Array[StringName] = [&"shading_mode", &"transparency", &"blend_mode", &"cull_mode", &"billboard_mode", &"specular_mode", &"texture_filter",
	&"vertex_color_use_as_albedo", &"vertex_color_is_srgb", &"emission_enabled", &"normal_enabled", &"rim_enabled", &"clearcoat_enabled",
	&"no_depth_test", &"fixed_size", &"disable_receive_shadows", &"uv1_triplanar", &"grow", &"distance_fade_mode"]

## With `-- --late-paints` a debug build prints each paint that was not ready when play began, for later_paints.gd.
static var tells := OS.is_debug_build() and "--late-paints" in OS.get_cmdline_user_args()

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
	if node is MeshInstance3D or node is Label3D or is_crowd(node):
		_new.append(node.get_instance_id())


## Notes a paint. True if no other of its kind was seen before.
func note(coat: Variant, crowd: bool) -> bool:
	if coat == null:
		return false
	if coat is Material:
		var id: int = coat.get_instance_id() * (-1 if crowd else 1)
		if _looked.has(id):
			return false
		_looked[id] = true
	var key := [crowd] + kind(coat)
	if key.size() == 1 or _known.has(key):
		return false
	_known[key] = true
	return true


## What decides which shader a paint needs. Two of the same colours are two kinds only if that differs.
static func kind(coat: Variant) -> Array:
	if coat is Array:
		return coat
	if coat is ShaderMaterial:
		return [(coat as ShaderMaterial).shader]
	var plain := coat as BaseMaterial3D
	if plain == null:
		return []
	var row := []
	for what in PLAIN:
		row.append(plain.get(what))
	row.append(plain.next_pass != null)
	return row


## A paint of this kind, which looks like nothing much but needs the same shader.
static func like(row: Array) -> StandardMaterial3D:
	var made := StandardMaterial3D.new()
	for i in PLAIN.size():
		made.set(PLAIN[i], row[i])
	return made


## The paints of a piece, and whether it stands for a crowd, whose shaders are others again.
static func paints(piece: Node) -> Array:
	var found := []
	if piece is Label3D:
		if piece.material_override == null:
			found.append(words(piece.billboard, piece.no_depth_test, piece.shaded, piece.double_sided, piece.alpha_cut, piece.fixed_size, piece.texture_filter))
	elif piece is MeshInstance3D and piece.mesh:
		for i: int in piece.mesh.get_surface_count():
			found.append(piece.get_active_material(i))
	elif piece is MultiMeshInstance3D and piece.multimesh and piece.multimesh.mesh:
		var mesh: Mesh = piece.multimesh.mesh
		for i in mesh.get_surface_count():
			found.append(piece.material_override if piece.material_override else mesh.surface_get_material(i))
	elif piece is CPUParticles3D and piece.mesh:
		for i: int in piece.mesh.get_surface_count():
			found.append(piece.material_override if piece.material_override else piece.mesh.surface_get_material(i))
	elif piece is GPUParticles3D and piece.draw_pass_1:
		for i: int in piece.draw_pass_1.get_surface_count():
			found.append(piece.material_override if piece.material_override else piece.draw_pass_1.surface_get_material(i))
	return found


## Whether it is drawn as many at once: a crowd of the same thing, or sparks, smoke and dust.
static func is_crowd(piece: Node) -> bool:
	return piece is MultiMeshInstance3D or piece is CPUParticles3D or piece is GPUParticles3D


## The paint of words that are set up like this.
static func words(billboard := BaseMaterial3D.BILLBOARD_DISABLED, through_walls := false, shaded := false, both_sides := true,
		cut := Label3D.ALPHA_CUT_DISABLED, fixed_size := false, filter := BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS) -> Array:
	return [&"words", billboard, through_walls, shaded, both_sides, cut, fixed_size, filter]


## A speck in this paint.
static func speck(coat: Variant, crowd: bool) -> GeometryInstance3D:
	if coat is Array:
		var letter := Label3D.new()
		letter.text = "."
		letter.font_size = 8
		letter.pixel_size = SPECK / 8.0 / (AHEAD if coat[6] else 1.0)
		letter.billboard = coat[1]
		letter.no_depth_test = coat[2]
		letter.shaded = coat[3]
		letter.double_sided = coat[4]
		letter.alpha_cut = coat[5]
		letter.fixed_size = coat[6]
		letter.texture_filter = coat[7]
		return letter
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
		var crowd := is_crowd(piece)
		for coat in paints(piece):
			if note(coat, crowd):
				_due.append([coat, crowd])
				if tells:
					print("LATE ", [crowd, coat.shader.resource_path if coat is ShaderMaterial else kind(coat)], "  of ", piece.get_path())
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
