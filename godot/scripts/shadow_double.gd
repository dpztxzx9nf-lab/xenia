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
