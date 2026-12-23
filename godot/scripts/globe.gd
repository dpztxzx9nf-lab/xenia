extends Node3D

# Walkable planet: orange sphere, hills and rocks, sunset sky.

var ground_body: StaticBody3D
var dedicated := false
var _ground_verts := PackedVector3Array()
var _ground_indices := PackedInt32Array()


func _ready() -> void:
	if not dedicated:
		_add_sky()
		_add_sun()
	_add_planet()
	_add_hills()
	_add_rocks()
	if not dedicated:
		_add_clouds()


func _add_sky() -> void:
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sunset_sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("FD5C26")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)


func _add_sun() -> void:
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("FCC951")
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-28.0, 140.0, 0.0)
	add_child(sun)


func _add_planet() -> void:
	ground_body = StaticBody3D.new()
	ground_body.name = "Ground"
	add_child(ground_body)

	var mesh := SphereMesh.new()
	mesh.radius = Boot.PLANET_RADIUS
	mesh.height = Boot.PLANET_RADIUS * 2.0
	mesh.radial_segments = 192
	mesh.rings = 96
	var vis := MeshInstance3D.new()
	vis.mesh = mesh
	vis.material_override = Boot.matte(Boot.GROUND)
	ground_body.add_child(vis)

	var arrays := mesh.surface_get_arrays(0)
	_ground_verts = arrays[Mesh.ARRAY_VERTEX]
	_ground_indices = arrays[Mesh.ARRAY_INDEX]

	# Collision follows the drawn triangles. A perfect sphere sits above the
	# mesh faces, which made the player look like they were floating.
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	ground_body.add_child(shape)


func _spread_dir(i: int, n: int, twist: float) -> Vector3:
	var y := 1.0 - (float(i) / float(maxi(n - 1, 1))) * 2.0
	var r := sqrt(max(0.0, 1.0 - y * y))
	var theta := PI * (3.0 - sqrt(5.0)) * float(i) + twist
	return Vector3(cos(theta) * r, y, sin(theta) * r)


func _add_hills() -> void:
	for i in 140:
		var dir := _spread_dir(i, 140, 0.4)
		if dir.y > 0.97:
			continue
		_mound(dir, 2.4 + float(i % 3) * 0.4, 1.1 + float(i % 2) * 0.25, Boot.HILL)


func _add_rocks() -> void:
	for i in 160:
		var dir := _spread_dir(i, 160, 1.7)
		if dir.y > 0.98:
			continue
		_rock(dir, 0.7 + float(i % 3) * 0.18)


func _drawn_ground(dir: Vector3) -> Vector3:
	var from := dir * (Boot.PLANET_RADIUS + 8.0)
	var to := dir * (Boot.PLANET_RADIUS - 12.0)
	var ray := to - from
	var i := 0
	while i + 2 < _ground_indices.size():
		var hit = _ray_triangle(from, ray, _ground_verts[_ground_indices[i]], _ground_verts[_ground_indices[i + 1]], _ground_verts[_ground_indices[i + 2]])
		if hit != null:
			return hit
		i += 3
	return dir * Boot.PLANET_RADIUS


func _ray_triangle(from: Vector3, ray: Vector3, a: Vector3, b: Vector3, c: Vector3):
	var edge1 := b - a
	var edge2 := c - a
	var p := ray.cross(edge2)
	var det := edge1.dot(p)
	if abs(det) < 0.0000001:
		return null
	var inv := 1.0 / det
	var tvec := from - a
	var u := tvec.dot(p) * inv
	if u < 0.0 or u > 1.0:
		return null
	var q := tvec.cross(edge1)
	var v := ray.dot(q) * inv
	if v < 0.0 or u + v > 1.0:
		return null
	var t := edge2.dot(q) * inv
	if t < 0.0 or t > 1.0:
		return null
	return from + ray * t


func _mound(dir: Vector3, radius: float, height: float, color: Color) -> void:
	var body := StaticBody3D.new()
	var up := dir
	body.position = _drawn_ground(dir) + dir * (height * 0.15)
	add_child(body)
	Boot.align_to_up(body, up)

	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	var vis := MeshInstance3D.new()
	vis.mesh = mesh
	vis.material_override = Boot.matte(color)
	vis.scale = Vector3(1.0, height / radius, 1.0)
	body.add_child(vis)

	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	shape.scale = vis.scale
	body.add_child(shape)


func _rock(dir: Vector3, size: float) -> void:
	var body := StaticBody3D.new()
	body.position = _drawn_ground(dir) + dir * (size * 0.35)
	add_child(body)
	Boot.align_to_up(body, dir)

	var mesh := BoxMesh.new()
	mesh.size = Vector3(size * 1.3, size, size * 0.9)
	var vis := MeshInstance3D.new()
	vis.mesh = mesh
	vis.material_override = Boot.matte(Boot.ROCK)
	vis.rotation_degrees.y = size * 40.0
	body.add_child(vis)

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = mesh.size
	shape.shape = box
	shape.rotation_degrees.y = vis.rotation_degrees.y
	body.add_child(shape)


func _add_clouds() -> void:
	var cream := Boot.unshaded(Boot.CLOUD)
	for i in 48:
		var cloud := Node3D.new()
		cloud.position = _spread_dir(i, 48, 0.9) * (Boot.PLANET_RADIUS + 28.0)
		add_child(cloud)
		_puff(cloud, cream, Vector3.ZERO, Vector3(10.0, 3.4, 6.0))
		_puff(cloud, cream, Vector3(5.0, 0.4, 0.6), Vector3(6.5, 2.6, 4.2))
		_puff(cloud, cream, Vector3(-4.4, 0.3, -0.4), Vector3(6.0, 2.4, 4.0))
		cloud.rotation_degrees.y = float(i) * 22.0


func _puff(parent: Node3D, mat: Material, pos: Vector3, size: Vector3) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 16
	mesh.rings = 8
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	inst.scale = size
	parent.add_child(inst)
