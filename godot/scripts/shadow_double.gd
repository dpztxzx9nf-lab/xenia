extends RefCounted
## The people are finely made: a hundred thousand triangles each. The sun drew every one of them
## twice more for a shadow in which none can be told apart. This gives a body a coarse copy of
## itself that only throws the shadow, on the same skeleton, and takes that off the body.

const FINEST := 16000  # Triangles. About a centimetre of error, which is one dot of the shadow map.

static var _slim: Dictionary[Mesh, ArrayMesh] = {}
static var _coat: StandardMaterial3D


static func give(body: MeshInstance3D) -> MeshInstance3D:
	if body == null or body.skin == null or body.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
		return null
	var mesh := _coarse(body.mesh as ArrayMesh)
	if mesh == null:
		return null
	if _coat == null:
		_coat = StandardMaterial3D.new()
		_coat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var double := MeshInstance3D.new()
	double.name = "ShadowDouble"
	double.mesh = mesh
	double.skin = body.skin
	double.transform = body.transform
	double.material_override = _coat
	double.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	double.extra_cull_margin = maxf(body.extra_cull_margin, 2.0)
	body.add_sibling(double)
	double.skeleton = body.skeleton
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return double


## A coarse copy of something that is not skinned, for its shadow only: nowhere further from the
## shape than `within` metres. Null if the mesh cannot be made much simpler.
static func thin(mesh: ArrayMesh, within := 0.03) -> ArrayMesh:
	if mesh == null or mesh.get_surface_count() != 1:
		return null
	if _slim.has(mesh):
		return _slim[mesh]
	_slim[mesh] = null
	var full := mesh.surface_get_arrays(0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = full[Mesh.ARRAY_VERTEX]
	arrays[Mesh.ARRAY_NORMAL] = full[Mesh.ARRAY_NORMAL]
	arrays[Mesh.ARRAY_INDEX] = full[Mesh.ARRAY_INDEX]
	if arrays[Mesh.ARRAY_INDEX] == null:
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(range((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()))
	var tool := ImporterMesh.new()
	tool.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	tool.generate_lods(60.0, 25.0, [])
	var order := PackedInt32Array()
	for level in tool.get_surface_lod_count(0):
		if tool.get_surface_lod_size(0, level) <= within:
			order = tool.get_surface_lod_indices(0, level)
	if order.is_empty():
		return null
	# Only the corners that are left.
	var from: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var place: Dictionary[int, int] = {}
	var points := PackedVector3Array()
	for i in order.size():
		var corner := order[i]
		if not place.has(corner):
			place[corner] = points.size()
			points.append(from[corner])
		order[i] = place[corner]
	var kept := []
	kept.resize(Mesh.ARRAY_MAX)
	kept[Mesh.ARRAY_VERTEX] = points
	kept[Mesh.ARRAY_INDEX] = order
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, kept)
	_slim[mesh] = made
	return made


## One of the coarser levels the mesh was imported with, with only the corners that it uses.
static func _coarse(mesh: ArrayMesh) -> ArrayMesh:
	if mesh == null or mesh.get_surface_count() != 1 or mesh.get_blend_shape_count() > 0:
		return null
	if _slim.has(mesh):
		return _slim[mesh]
	var made: ArrayMesh = null
	var surface := RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
	var wide := int(surface.get("vertex_count", 0)) > 65535
	for level: Dictionary in surface.get("lods", []):
		var bytes: PackedByteArray = level["index_data"]
		var count := bytes.size() / (4 if wide else 2)
		if count / 3 > FINEST:
			continue
		made = _pick(mesh.surface_get_arrays(0), bytes, count, wide)
		break
	_slim[mesh] = made
	return made


static func _pick(full: Array, bytes: PackedByteArray, count: int, wide: bool) -> ArrayMesh:
	var corners: PackedVector3Array = full[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = full[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = full[Mesh.ARRAY_WEIGHTS]
	var each := bones.size() / corners.size()
	var place := PackedInt32Array()
	place.resize(corners.size())
	place.fill(-1)
	var order := PackedInt32Array()
	order.resize(count)
	var points := PackedVector3Array()
	var held := PackedInt32Array()
	var pull := PackedFloat32Array()
	for i in count:
		var from := bytes.decode_u32(i * 4) if wide else bytes.decode_u16(i * 2)
		if place[from] < 0:
			place[from] = points.size()
			points.append(corners[from])
			held.append_array(bones.slice(from * each, (from + 1) * each))
			pull.append_array(weights.slice(from * each, (from + 1) * each))
		order[i] = place[from]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_BONES] = held
	arrays[Mesh.ARRAY_WEIGHTS] = pull
	arrays[Mesh.ARRAY_INDEX] = order
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if each == 8 else 0)
	return made
