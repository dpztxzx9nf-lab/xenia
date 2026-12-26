extends RefCounted
## The NVIDIA SimReady props: where each file is, how it is turned so that its front is +z, and
## how far off it is drawn. Each file is read once; every prop in the world shares its meshes
## and coats. See ASSET-SOURCES.txt for where they are from.

const FOLDER := "res://assets/props/simready/"
## `turn` in degrees brings the front to +z. `sight` is in metres.
const MODELS: Dictionary[StringName, Dictionary] = {
	&"pallet": {"file": "pallet_wood_recycled_a05", "turn": 0.0, "sight": 80.0, "shadow": true},
	&"table": {"file": "furniture_table_coffee_low_a01", "turn": 90.0, "sight": 60.0, "shadow": false},
	&"bucket": {"file": "bucket_utility_red_a01", "turn": 0.0, "sight": 45.0, "shadow": false},
	&"crate": {"file": "crate_plywood_b02", "turn": 0.0, "sight": 90.0, "shadow": true},
	&"barrel": {"file": "warehouse_barrel_plastic_a01", "turn": 0.0, "sight": 90.0, "shadow": true},
	&"sofa": {"file": "sofa_soft_b02", "turn": -90.0, "sight": 65.0, "shadow": false},
	&"trash_can": {"file": "trashCan_wheeled_black_a01", "turn": 0.0, "sight": 80.0, "shadow": true},
	&"cabinet": {"file": "fixture_cabinet_b01", "turn": -90.0, "sight": 60.0, "shadow": false},
	&"ladder": {"file": "ladder_step_aluminium_b02", "turn": 0.0, "sight": 80.0, "shadow": true},
	&"locker": {"file": "storage_locker_double_bench_b01", "turn": 0.0, "sight": 100.0, "shadow": true},
}
const LID_FROM := 0.905  # How high the crate's lid begins.
const SMALL := 0.4  # A part smaller than this is only drawn close by, and throws no shadow.
const SMALL_SIGHT := 35.0

static var _parts: Dictionary[StringName, Array] = {}
static var _cut: Array[Mesh] = []
static var _ends: Array[Mesh] = []


## Every mesh of a model, in the space of the prop: {name, mesh, at, pivot}. `pivot` is the node
## the part hangs from, which is its hinge or its runner if it has one.
static func parts(id: StringName) -> Array:
	if _parts.has(id):
		return _parts[id]
	var found: Array[Dictionary] = []
	var root := (load(FOLDER + String(MODELS[id]["file"]) + ".glb") as PackedScene).instantiate() as Node3D
	var turn := Transform3D(Basis(Vector3.UP, deg_to_rad(MODELS[id]["turn"])), Vector3.ZERO)
	for piece: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var above := piece.get_parent() as Node3D
		var pivot := Transform3D.IDENTITY
		var node := above
		while node and node != root:
			pivot = node.transform * pivot
			node = node.get_parent() as Node3D
		pivot = turn * pivot
		found.append({"name": String(above.name), "mesh": piece.mesh, "at": pivot * piece.transform, "pivot": pivot.origin})
	root.free()
	_parts[id] = found
	return found


## Draw one part under `into`, whose place in the prop is `home`.
static func show_part(into: Node3D, id: StringName, part: Dictionary, home := Vector3.ZERO) -> MeshInstance3D:
	var model := MODELS[id]
	var shown := MeshInstance3D.new()
	shown.name = "SimReady"
	shown.mesh = part["mesh"]
	shown.transform = Transform3D(Basis.IDENTITY, -home) * (part["at"] as Transform3D)
	var small: bool = (part["mesh"] as Mesh).get_aabb().get_longest_axis_size() < SMALL and id != &"bucket"
	shown.visibility_range_end = SMALL_SIGHT if small else float(model["sight"])
	if small or not model["shadow"]:
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	into.add_child(shown)
	return shown


## Draw all of a model that never moves by itself.
static func show_all(into: Node3D, id: StringName) -> void:
	for part: Dictionary in parts(id):
		show_part(into, id, part)


## One coat for each different shader, to be drawn once before anyone sees the first prop.
static func coats() -> Array[Material]:
	var found: Dictionary[Array, Material] = {}
	for id in MODELS:
		for part: Dictionary in parts(id):
			var mesh: Mesh = part["mesh"]
			for i in mesh.get_surface_count():
				var coat := mesh.surface_get_material(i) as BaseMaterial3D
				if coat:
					# What decides which shader the engine makes for it.
					var look := [coat.transparency, coat.cull_mode, coat.normal_enabled, coat.ao_enabled, coat.emission_enabled, coat.uv1_triplanar,
						coat.vertex_color_use_as_albedo, coat.anisotropy_enabled, coat.clearcoat_enabled, coat.texture_repeat, coat.texture_filter,
						coat.roughness_texture_channel, coat.metallic_texture_channel, coat.ao_texture_channel]
					found.get_or_add(look, coat)
	return found.values()


## The plywood crate is one mesh. This is the same one in two: the box, and the lid that was
## nailed on it.
static func cut_crate() -> Array[Mesh]:
	if _cut.is_empty():
		_cut = _halves(&"crate", Vector3.UP, LID_FROM)
	return _cut


## The steel ends of the coffee table without its boards: the one at -x and the one at +x.
static func table_ends() -> Array[Mesh]:
	if _ends.is_empty():
		_ends = _halves(&"table", Vector3.RIGHT, 0.0, "wood")
	return _ends


## The first mesh of a model as two: what lies wholly past `from` along `way` is the second.
static func _halves(id: StringName, way: Vector3, from: float, without := "") -> Array[Mesh]:
	var whole: Mesh = parts(id)[0]["mesh"]
	var at: Transform3D = parts(id)[0]["at"]
	var made: Array[Mesh] = [ArrayMesh.new(), ArrayMesh.new()]
	for i in whole.get_surface_count():
		var coat := whole.surface_get_material(i)
		if without != "" and coat.resource_name.contains(without):
			continue
		var arrays := whole.surface_get_arrays(i)
		var spots: PackedVector3Array = at * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var near := PackedInt32Array()
		var past := PackedInt32Array()
		for k in range(0, order.size(), 3):
			var least := minf(spots[order[k]].dot(way), minf(spots[order[k + 1]].dot(way), spots[order[k + 2]].dot(way)))
			for corner in 3:
				if least > from:
					past.append(order[k + corner])
				else:
					near.append(order[k + corner])
		for half: Array in [[made[0], near], [made[1], past]]:
			if not (half[1] as PackedInt32Array).is_empty():
				arrays[Mesh.ARRAY_INDEX] = half[1]
				var into: ArrayMesh = half[0]
				into.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				into.surface_set_material(into.get_surface_count() - 1, coat)
	return made
