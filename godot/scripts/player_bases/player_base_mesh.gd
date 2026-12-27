extends RefCounted
## GL Compatibility compound meshes: unshaded or matte StandardMaterial3D, real collision.

const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")

const STEEL := Color("4A5360")
const STEEL_DARK := Color("2A3038")
const CONCRETE := Color("6A6560")
const WOOD := Color("6B4A2A")
const CORE := Color("3A424C")


static func matte(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.88
	m.metallic = 0.0
	m.metallic_specular = 0.2
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	return m


static func glow(color: Color, energy: float = 1.4) -> StandardMaterial3D:
	var m := matte(color)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


static func box_mesh(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func cyl_mesh(radius: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 10
	mesh.rings = 1
	return mesh


static func add_mesh(parent: Node3D, mesh: Mesh, at: Vector3, coat: Material) -> MeshInstance3D:
	var vis := MeshInstance3D.new()
	vis.mesh = mesh
	vis.material_override = coat
	vis.position = at
	vis.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(vis)
	return vis


static func add_solid(parent: Node3D, size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = at
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)
	return body


static func raise_core(trim: Color, accent: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "BaseCore"
	add_mesh(root, cyl_mesh(1.15, 0.28), Vector3(0, 0.14, 0), matte(CONCRETE))
	add_mesh(root, cyl_mesh(0.72, 1.35), Vector3(0, 0.9, 0), matte(CORE))
	add_mesh(root, cyl_mesh(0.78, 0.12), Vector3(0, 1.62, 0), matte(trim))
	add_mesh(root, box_mesh(Vector3(0.42, 0.42, 0.08)), Vector3(0, 1.15, 0.74), glow(accent, 1.8))
	add_solid(root, Vector3(1.5, 1.7, 1.5), Vector3(0, 0.85, 0))
	var lamp := OmniLight3D.new()
	lamp.name = "CoreLamp"
	lamp.light_color = accent
	lamp.light_energy = 1.6
	lamp.omni_range = 9.0
	lamp.shadow_enabled = false
	lamp.position = Vector3(0, 1.8, 0)
	root.add_child(lamp)
	return root


static func raise_bay_pad(index: int, trim: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "Bay%d" % index
	root.position = Catalog.bay_offset(index)
	add_mesh(root, box_mesh(Vector3(3.2, 0.12, 3.2)), Vector3(0, 0.06, 0), matte(trim.darkened(0.25)))
	add_solid(root, Vector3(3.2, 0.12, 3.2), Vector3(0, 0.06, 0))
	return root


static func raise_station(kind: String, tier: int, trim: Color, accent: Color) -> Node3D:
	var root := Node3D.new()
	root.name = kind.capitalize()
	var t := clampi(tier, 1, 3)
	match kind:
		"generator":
			add_mesh(root, box_mesh(Vector3(2.2, 1.4 + 0.15 * t, 1.5)), Vector3(0, 0.8, 0), matte(STEEL))
			add_mesh(root, cyl_mesh(0.28, 1.1), Vector3(0.7, 1.7, 0), matte(STEEL_DARK))
			add_mesh(root, box_mesh(Vector3(0.5, 0.18, 0.08)), Vector3(0, 1.15, 0.78), glow(accent, 1.5))
			add_solid(root, Vector3(2.2, 1.6, 1.5), Vector3(0, 0.8, 0))
		"turret":
			add_mesh(root, cyl_mesh(0.7, 0.35), Vector3(0, 0.2, 0), matte(CONCRETE))
			add_mesh(root, cyl_mesh(0.22, 1.3 + 0.15 * t), Vector3(0, 1.0, 0), matte(STEEL))
			add_mesh(root, box_mesh(Vector3(0.28, 0.22, 1.1 + 0.12 * t)), Vector3(0, 1.7, -0.35), matte(STEEL_DARK))
			add_mesh(root, box_mesh(Vector3(0.16, 0.1, 0.1)), Vector3(0, 1.78, 0.2), glow(accent, 1.6))
			add_solid(root, Vector3(1.4, 1.9, 1.4), Vector3(0, 0.95, 0))
		"gunsmith":
			add_mesh(root, box_mesh(Vector3(2.4, 0.12, 1.2)), Vector3(0, 0.92, 0), matte(WOOD))
			add_mesh(root, box_mesh(Vector3(2.4, 0.9, 0.12)), Vector3(0, 0.45, -0.54), matte(STEEL))
			add_mesh(root, box_mesh(Vector3(0.7, 0.08, 0.4)), Vector3(0.5, 1.02, 0.1), matte(trim))
			add_solid(root, Vector3(2.4, 1.0, 1.2), Vector3(0, 0.5, 0))
		"vault":
			add_mesh(root, box_mesh(Vector3(1.8, 1.7 + 0.1 * t, 1.4)), Vector3(0, 0.9, 0), matte(STEEL_DARK))
			add_mesh(root, box_mesh(Vector3(0.7, 0.7, 0.08)), Vector3(0, 0.95, 0.74), matte(trim))
			add_mesh(root, cyl_mesh(0.08, 0.08), Vector3(0.22, 0.95, 0.8), glow(accent, 1.2))
			add_solid(root, Vector3(1.8, 1.8, 1.4), Vector3(0, 0.9, 0))
		"garage":
			add_mesh(root, box_mesh(Vector3(4.4, 0.1, 5.2)), Vector3(0, 0.05, 0), matte(CONCRETE))
			add_mesh(root, box_mesh(Vector3(0.18, 1.6, 0.18)), Vector3(-2.0, 0.8, -2.3), matte(trim))
			add_mesh(root, box_mesh(Vector3(0.18, 1.6, 0.18)), Vector3(2.0, 0.8, -2.3), matte(trim))
			add_mesh(root, box_mesh(Vector3(4.2, 0.16, 0.18)), Vector3(0, 1.62, -2.3), glow(accent, 1.1))
			add_solid(root, Vector3(4.4, 0.12, 5.2), Vector3(0, 0.06, 0))
		_:
			add_mesh(root, box_mesh(Vector3(1.2, 1.2, 1.2)), Vector3(0, 0.6, 0), matte(STEEL))
			add_solid(root, Vector3(1.2, 1.2, 1.2), Vector3(0, 0.6, 0))
	return root


static func raise_walls(tier: int, trim: Color, accent: Color, locked: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "Perimeter"
	var t := clampi(tier, 1, 3)
	var height := 2.1 + 0.35 * t
	var thick := 0.28 + 0.06 * t
	var half := Catalog.COMPOUND
	var coat := matte(trim.darkened(0.15))
	var posts: Array[Vector3] = [
		Vector3(-half, 0, -half), Vector3(half, 0, -half), Vector3(half, 0, half), Vector3(-half, 0, half),
	]
	for i in 4:
		var a: Vector3 = posts[i]
		var b: Vector3 = posts[(i + 1) % 4]
		var mid := (a + b) * 0.5
		var along := b - a
		var length := along.length()
		var yaw := atan2(along.x, along.z)
		if i == 2:
			# South wall holds the locking gate.
			var gap := 3.4
			var wing := (length - gap) * 0.5
			_wall_piece(root, Vector3(mid.x - (gap + wing) * 0.5, height * 0.5, mid.z), Vector3(wing, height, thick), 0.0, coat)
			_wall_piece(root, Vector3(mid.x + (gap + wing) * 0.5, height * 0.5, mid.z), Vector3(wing, height, thick), 0.0, coat)
			var gate := Node3D.new()
			gate.name = "Gate"
			gate.position = Vector3(mid.x, 0, mid.z)
			add_mesh(gate, box_mesh(Vector3(gap - 0.2, height - 0.15, thick + 0.04)), Vector3(0, height * 0.5, 0), matte(STEEL_DARK if locked else STEEL))
			add_mesh(gate, box_mesh(Vector3(0.22, 0.22, 0.1)), Vector3(1.1, 1.2, thick), glow(accent if locked else Color("3DDC97"), 1.4))
			if locked:
				add_solid(gate, Vector3(gap - 0.2, height - 0.15, thick + 0.08), Vector3(0, height * 0.5, 0))
			root.add_child(gate)
		else:
			_wall_piece(root, Vector3(mid.x, height * 0.5, mid.z), Vector3(length if i % 2 == 0 else thick, height, thick if i % 2 == 0 else length), yaw if i % 2 == 1 else 0.0, coat)
	for post in posts:
		add_mesh(root, box_mesh(Vector3(0.42, height + 0.3, 0.42)), post + Vector3(0, (height + 0.3) * 0.5, 0), matte(STEEL))
		add_solid(root, Vector3(0.42, height + 0.3, 0.42), post + Vector3(0, (height + 0.3) * 0.5, 0))
	return root


static func _wall_piece(root: Node3D, at: Vector3, size: Vector3, yaw: float, coat: Material) -> void:
	var vis := add_mesh(root, box_mesh(size), at, coat)
	vis.rotation.y = yaw
	var body := add_solid(root, size, at)
	body.rotation.y = yaw


static func raise_banner(trim: Color, accent: Color, tag: String) -> Node3D:
	var root := Node3D.new()
	root.name = "ClanBanner"
	add_mesh(root, cyl_mesh(0.06, 3.4), Vector3(0, 1.7, 0), matte(STEEL))
	add_mesh(root, box_mesh(Vector3(1.4, 0.9, 0.05)), Vector3(0.75, 2.7, 0), matte(trim))
	add_mesh(root, box_mesh(Vector3(0.28, 0.28, 0.06)), Vector3(0.75, 2.7, 0.04), glow(accent, 1.3))
	root.set_meta("tag", tag)
	return root


static func raise_bunk(trim: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "RespawnBunk"
	add_mesh(root, box_mesh(Vector3(2.0, 0.35, 0.9)), Vector3(0, 0.28, 0), matte(WOOD))
	add_mesh(root, box_mesh(Vector3(1.9, 0.16, 0.8)), Vector3(0, 0.52, 0), matte(trim))
	add_solid(root, Vector3(2.0, 0.55, 0.9), Vector3(0, 0.28, 0))
	return root
