extends Node3D

# Walkable planet: green plains with hills and rocks under a clear afternoon sky.

const SOIL := Color("4F7430")
const RINGS := 96
const STONE := Color("77706A")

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


func _add_sky() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("1F7FD6")
	sky_mat.sky_horizon_color = Color("CDEBF2")
	sky_mat.sky_curve = 0.11
	sky_mat.ground_horizon_color = Color("BFE0DC")
	sky_mat.ground_curve = 0.2
	sky_mat.ground_bottom_color = Color("4F7430")
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.08
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("B9D3F2")
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 2.2
	env.fog_enabled = true
	env.fog_light_color = Color("A9CDE4")
	env.fog_density = 0.0005
	env.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)


func _add_sun() -> void:
	# Afternoon light from the south-west, running down Main Street so the road is lit and
	# anyone standing on it is drawn bright on one side and dark on the other.
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("FFF0D2")
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	sun.basis = Basis.looking_at(Vector3(0.74, -0.62, -0.36))
	add_child(sun)


func _add_planet() -> void:
	ground_body = StaticBody3D.new()
	ground_body.name = "Ground"
	add_child(ground_body)

	var mesh := SphereMesh.new()
	mesh.radius = Boot.PLANET_RADIUS
	mesh.height = Boot.PLANET_RADIUS * 2.0
	mesh.radial_segments = 192
	mesh.rings = RINGS
	var vis := MeshInstance3D.new()
	vis.mesh = mesh
	vis.material_override = Boot.matte(SOIL)
	ground_body.add_child(vis)

	var arrays := mesh.surface_get_arrays(0)
	_ground_verts = arrays[Mesh.ARRAY_VERTEX]
	_ground_indices = arrays[Mesh.ARRAY_INDEX]

	# Collision follows the drawn triangles. A perfect sphere sits above the
	# mesh faces, which made the player look like they were floating.
	var shape := CollisionShape3D.new()
	shape.shape = _solid_ground(mesh.get_faces())
	ground_body.add_child(shape)


## The sphere's triangles without the flattened ones at the poles, which have no area and
## drag anyone who touches them to the pole.
func _solid_ground(faces: PackedVector3Array) -> ConcavePolygonShape3D:
	var kept := PackedVector3Array()
	for i in range(0, faces.size(), 3):
		if (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).length() > 1.0:
			kept.append_array(faces.slice(i, i + 3))
	var ground := ConcavePolygonShape3D.new()
	ground.set_faces(kept)
	return ground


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
		_mound(dir, 2.4 + float(i % 3) * 0.4, 1.1 + float(i % 2) * 0.25, SOIL.darkened(0.12))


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
	# Only the band of triangles around this latitude can be underneath.
	var band := _ground_indices.size() / (RINGS + 1)
	var row := floori(acos(clampf(dir.y, -1.0, 1.0)) / PI * (RINGS + 1))
	var i := maxi(0, row - 1) * band
	var end := mini(_ground_indices.size(), (row + 2) * band)
	while i + 2 < end:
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
	vis.material_override = Boot.matte(STONE)
	vis.rotation_degrees.y = size * 40.0
	body.add_child(vis)

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = mesh.size
	shape.shape = box
	shape.rotation_degrees.y = vis.rotation_degrees.y
	body.add_child(shape)
