extends Node3D

# Sunset sky, cream clouds, and a solid orange ground patch.

const GROUND_SIZE := 48.0
const GROUND_THICK := 1.2

var ground_body: StaticBody3D


func _ready() -> void:
	_add_sky()
	_add_sun()
	_add_clouds()
	_add_ground()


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
	sun.rotation_degrees = Vector3(-18.0, 140.0, 0.0)
	add_child(sun)


func _add_clouds() -> void:
	var cream := Boot.unshaded(Boot.CLOUD)
	var spots := [
		Vector3(-18.0, 9.5, -22.0),
		Vector3(-8.0, 11.0, -26.0),
		Vector3(10.0, 10.2, -24.0),
		Vector3(20.0, 9.0, -18.0),
		Vector3(4.0, 12.0, -30.0),
		Vector3(-24.0, 8.8, -12.0),
	]
	for i in spots.size():
		var cloud := Node3D.new()
		cloud.position = spots[i]
		add_child(cloud)
		_puff(cloud, cream, Vector3.ZERO, Vector3(4.2, 1.5, 2.4))
		_puff(cloud, cream, Vector3(2.2, 0.2, 0.3), Vector3(2.8, 1.2, 1.8))
		_puff(cloud, cream, Vector3(-2.0, 0.1, -0.2), Vector3(2.6, 1.1, 1.7))
		cloud.rotation_degrees.y = float(i) * 18.0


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


func _add_ground() -> void:
	ground_body = StaticBody3D.new()
	ground_body.name = "Ground"
	ground_body.position = Vector3(0.0, -GROUND_THICK * 0.5, 0.0)
	add_child(ground_body)

	var mesh := BoxMesh.new()
	mesh.size = Vector3(GROUND_SIZE, GROUND_THICK, GROUND_SIZE)
	var vis := MeshInstance3D.new()
	vis.mesh = mesh
	vis.material_override = Boot.matte(Boot.GROUND)
	ground_body.add_child(vis)

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = mesh.size
	shape.shape = box
	ground_body.add_child(shape)
