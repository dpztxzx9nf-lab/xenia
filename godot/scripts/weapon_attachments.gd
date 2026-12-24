extends RefCounted

## Overlay modular parts on a rifle model. Stock meshes stay in place unless a
## slot replaces them, so the default M4 keeps its authored look.

const LASER := preload("res://scripts/weapon_laser.gd")
const METAL := Color("2A3036")
const METAL_LIT := Color("4A545C")
const POLY := Color("1C2126")
const TAN := Color("8A7048")
const GLASS := Color("7ED0C8")
const BRASS := Color("C4A15A")
const GREEN := Color("39FF6A")
const LENS := Color("F4F7EA")

const MUZZLE := Vector3(0.655, 0.172, 0.0)
const RAIL_Y := 0.208
const SIDE_Y := 0.146
const SIDE_Z := 0.030
const HAND_X0 := 0.255
const HAND_X1 := 0.455
const MAG_AT := Vector3(0.152, 0.030, 0.0)


static func apply(rifle: Node3D, kind: String, build: Dictionary, markers: bool = false, active: String = "") -> void:
	var model := rifle.get_node_or_null("Model") as Node3D
	if model == null:
		return
	var old := model.get_node_or_null("Attachments")
	if old:
		old.free()
	_restore_stock(model)
	if not WeaponBuild.supports(kind):
		return
	var root := Node3D.new()
	root.name = "Attachments"
	model.add_child(root)
	_fit_optic(model, root, String(build.get("optic", "red_dot")))
	_fit_muzzle(root, String(build.get("muzzle", "flash_hider")))
	_fit_grip(root, String(build.get("underbarrel", "bare")))
	_fit_side(root, String(build.get("side", "none")), int(build.get("side_slot", 1)))
	_fit_mag(model, root, String(build.get("magazine", "standard")))
	_fit_stock(root, String(build.get("stock", "standard")))
	_update_muzzle_meta(rifle, kind, String(build.get("muzzle", "flash_hider")))
	if markers:
		_markers(root, build, active)


static func magazine_node(rifle: Node3D) -> MeshInstance3D:
	var model := rifle.get_node_or_null("Model") as Node3D
	if model == null:
		return null
	var built := model.get_node_or_null("Attachments/Mag") as MeshInstance3D
	if built:
		return built
	return model.get_node_or_null("Mag") as MeshInstance3D


static func _restore_stock(model: Node3D) -> void:
	for title in ["Optic", "Glass", "Mag"]:
		var piece := model.get_node_or_null(title)
		if piece:
			piece.show()


static func _fit_optic(model: Node3D, root: Node3D, optic: String) -> void:
	if optic == "red_dot":
		return
	for title in ["Optic", "Glass"]:
		var piece := model.get_node_or_null(title)
		if piece:
			piece.hide()
	match optic:
		"iron":
			_iron(root)
		"magnifier":
			_restore_named(model, ["Optic", "Glass"])
			_magnifier(root)
		"scope":
			_scope(root)


static func _restore_named(model: Node3D, titles: Array) -> void:
	for title in titles:
		var piece := model.get_node_or_null(String(title))
		if piece:
			piece.show()


static func _fit_muzzle(root: Node3D, muzzle: String) -> void:
	if muzzle == "flash_hider":
		return
	_cyl(root, "MuzzleCollar", 0.013, 0.028, MUZZLE + Vector3(-0.006, 0.0, 0.0), METAL)
	if muzzle == "suppressor":
		_cyl(root, "Suppressor", 0.018, 0.124, MUZZLE + Vector3(0.070, 0.0, 0.0), Color("3A4148"))
		_cyl(root, "SuppressorCap", 0.016, 0.012, MUZZLE + Vector3(0.136, 0.0, 0.0), METAL_LIT)
	else:
		_cyl(root, "CompBody", 0.016, 0.036, MUZZLE + Vector3(0.022, 0.0, 0.0), METAL_LIT)
		for i in 3:
			_box(root, "CompPort%d" % i, Vector3(0.006, 0.010, 0.022), MUZZLE + Vector3(0.012 + float(i) * 0.010, 0.0, 0.0), POLY)


static func _fit_grip(root: Node3D, grip: String) -> void:
	if grip == "bare":
		return
	if grip == "angled":
		var piece := _box(root, "AngledGrip", Vector3(0.072, 0.018, 0.028), Vector3(0.338, 0.078, 0.0), POLY)
		piece.rotation.z = 0.55
		_box(root, "AngledLip", Vector3(0.018, 0.028, 0.030), Vector3(0.368, 0.062, 0.0), METAL)
	else:
		_box(root, "VertMount", Vector3(0.028, 0.016, 0.026), Vector3(0.332, 0.092, 0.0), METAL)
		_cyl_y(root, "VertGrip", 0.014, 0.072, Vector3(0.332, 0.050, 0.0), POLY)
		_cyl_y(root, "VertCap", 0.016, 0.010, Vector3(0.332, 0.012, 0.0), METAL_LIT)


static func _fit_side(root: Node3D, side: String, slot: int) -> void:
	if side == "none":
		return
	var at := _side_slot_pos(slot)
	_box(root, "SideMount", Vector3(0.034, 0.018, 0.012), at + Vector3(0.0, 0.0, -0.004), METAL)
	if side == "laser":
		_box(root, "LaserBody", Vector3(0.052, 0.022, 0.020), at + Vector3(0.010, 0.0, 0.012), POLY)
		_cyl(root, "LaserLens", 0.007, 0.010, at + Vector3(0.040, 0.0, 0.012), GREEN)
		var laser := Node3D.new()
		laser.name = "Laser"
		laser.set_script(LASER)
		laser.position = at + Vector3(0.048, 0.0, 0.012)
		root.add_child(laser)
	else:
		_cyl(root, "LightBody", 0.013, 0.046, at + Vector3(0.016, 0.0, 0.014), Color("2C3338"))
		_cyl(root, "LightLens", 0.011, 0.008, at + Vector3(0.042, 0.0, 0.014), LENS)
		var lamp := SpotLight3D.new()
		lamp.name = "Flashlight"
		lamp.light_color = Color("FFF4D2")
		lamp.light_energy = 3.4
		lamp.spot_range = 18.0
		lamp.spot_angle = 28.0
		lamp.shadow_enabled = false
		lamp.position = at + Vector3(0.048, 0.0, 0.014)
		lamp.rotation.y = -PI * 0.5
		root.add_child(lamp)


static func _fit_mag(model: Node3D, root: Node3D, magazine: String) -> void:
	if magazine == "standard":
		return
	var stock := model.get_node_or_null("Mag")
	if stock:
		stock.hide()
	var holder := Node3D.new()
	holder.name = "Mag"
	root.add_child(holder)
	var tall := 0.148 if magazine == "window" else 0.198
	var body_color := Color(0.22, 0.28, 0.26, 0.42) if magazine == "window" else POLY
	var body := _box(holder, "MagBody", Vector3(0.078, tall, 0.024), MAG_AT + Vector3(0.0, 0.074 - tall * 0.5, 0.0), body_color)
	if magazine == "window":
		var mat := body.material_override as StandardMaterial3D
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.35, 0.55, 0.48, 0.38)
		for i in 5:
			_cyl_y(holder, "Round%d" % i, 0.0044, 0.042, MAG_AT + Vector3(-0.018 + float(i) * 0.009, 0.028, 0.0), BRASS)
	_box(holder, "MagBase", Vector3(0.082, 0.012, 0.028), MAG_AT + Vector3(0.0, 0.074 - tall, 0.0), METAL)


static func _fit_stock(root: Node3D, stock: String) -> void:
	if stock != "tactical":
		return
	_box(root, "TacStock", Vector3(0.118, 0.052, 0.036), Vector3(-0.198, 0.128, 0.0), TAN)
	_box(root, "TacPad", Vector3(0.018, 0.070, 0.040), Vector3(-0.262, 0.122, 0.0), POLY)
	_box(root, "TacCheek", Vector3(0.070, 0.016, 0.028), Vector3(-0.176, 0.160, 0.0), Color("6E5938"))
	_box(root, "TacGrip", Vector3(0.028, 0.078, 0.026), Vector3(-0.006, -0.028, 0.0), Color("3A332C"))


static func _iron(root: Node3D) -> void:
	_box(root, "RearSight", Vector3(0.018, 0.028, 0.026), Vector3(0.078, 0.222, 0.0), METAL)
	_box(root, "RearEarL", Vector3(0.008, 0.018, 0.006), Vector3(0.078, 0.236, 0.010), METAL_LIT)
	_box(root, "RearEarR", Vector3(0.008, 0.018, 0.006), Vector3(0.078, 0.236, -0.010), METAL_LIT)
	_box(root, "FrontSight", Vector3(0.010, 0.034, 0.008), Vector3(0.548, 0.224, 0.0), METAL)
	_box(root, "FrontPost", Vector3(0.004, 0.016, 0.004), Vector3(0.548, 0.236, 0.0), Color("E8C56A"))


static func _magnifier(root: Node3D) -> void:
	_cyl(root, "MagTube", 0.016, 0.046, Vector3(0.042, 0.237, 0.0), METAL)
	_cyl(root, "MagGlass", 0.013, 0.006, Vector3(0.018, 0.237, 0.0), GLASS)
	_box(root, "MagMount", Vector3(0.028, 0.016, 0.022), Vector3(0.042, 0.214, 0.0), METAL_LIT)


static func _scope(root: Node3D) -> void:
	_cyl(root, "ScopeTube", 0.018, 0.168, Vector3(0.168, 0.248, 0.0), Color("2B3136"))
	_cyl(root, "ScopeBell", 0.024, 0.036, Vector3(0.262, 0.248, 0.0), METAL)
	_cyl(root, "ScopeEye", 0.020, 0.028, Vector3(0.072, 0.248, 0.0), METAL_LIT)
	_cyl(root, "ScopeLens", 0.016, 0.006, Vector3(0.282, 0.248, 0.0), GLASS)
	_box(root, "ScopeMountA", Vector3(0.022, 0.028, 0.024), Vector3(0.118, 0.220, 0.0), METAL)
	_box(root, "ScopeMountB", Vector3(0.022, 0.028, 0.024), Vector3(0.214, 0.220, 0.0), METAL)
	_cyl_y(root, "ScopeTurret", 0.010, 0.018, Vector3(0.168, 0.272, 0.0), METAL_LIT)


static func _markers(root: Node3D, build: Dictionary, active: String) -> void:
	for i in WeaponBuild.TOP_SLOTS:
		var x := lerpf(0.070, 0.250, float(i) / float(WeaponBuild.TOP_SLOTS - 1))
		_dot(root, "TopSlot%d" % i, Vector3(x, 0.198, 0.0), active == "optic")
	for i in WeaponBuild.SIDE_SLOTS:
		var chosen := String(build.get("side", "none")) != "none" and i == int(build.get("side_slot", 1))
		_dot(root, "SideSlot%d" % i, _side_slot_pos(i) + Vector3(0.0, 0.0, 0.010), active == "side" or chosen)
	var mark_at := Vector3(0.150, 0.250, 0.0)
	match active:
		"muzzle":
			mark_at = MUZZLE + Vector3(0.070, 0.028, 0.0)
		"underbarrel":
			mark_at = Vector3(0.332, 0.040, 0.0)
		"side":
			mark_at = _side_slot_pos(int(build.get("side_slot", 1))) + Vector3(0.0, 0.030, 0.028)
		"magazine":
			mark_at = Vector3(0.152, -0.020, 0.0)
		"stock":
			mark_at = Vector3(-0.210, 0.180, 0.0)
		"optic":
			mark_at = Vector3(0.130, 0.275, 0.0)
	_bracket(root, mark_at)


static func _side_slot_pos(slot: int) -> Vector3:
	var t := float(clampi(slot, 0, WeaponBuild.SIDE_SLOTS - 1)) / float(WeaponBuild.SIDE_SLOTS - 1)
	return Vector3(lerpf(HAND_X0, HAND_X1, t), SIDE_Y, SIDE_Z)


static func _update_muzzle_meta(rifle: Node3D, kind: String, muzzle: String) -> void:
	if not rifle.has_meta("muzzle_local"):
		return
	var tip: Vector3 = rifle.get_meta("muzzle_local")
	var extra := 0.0
	if muzzle == "suppressor":
		extra = 0.128
	elif muzzle == "compensator":
		extra = 0.028
	rifle.set_meta("muzzle_local", Vector3(tip.x + extra, tip.y, tip.z))


static func _dot(root: Node3D, title: String, at: Vector3, hot: bool) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.0075 if hot else 0.0055
	mesh.height = mesh.radius * 2.0
	mesh.radial_segments = 10
	mesh.rings = 6
	var piece := MeshInstance3D.new()
	piece.name = title
	piece.mesh = mesh
	piece.position = at
	piece.material_override = Boot.unshaded(Color("5CFF86") if hot else GREEN)
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(piece)


static func _bracket(root: Node3D, at: Vector3) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = 0.018
	ring.outer_radius = 0.024
	ring.rings = 12
	ring.ring_segments = 10
	var piece := MeshInstance3D.new()
	piece.name = "ActiveMarker"
	piece.mesh = ring
	piece.position = at
	piece.rotation.x = PI * 0.5
	piece.material_override = Boot.unshaded(Color("FFE08A"))
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(piece)


static func _box(parent: Node3D, title: String, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh(parent, title, mesh, at, color)


static func _cyl(parent: Node3D, title: String, radius: float, length: float, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 12
	var piece := _mesh(parent, title, mesh, at, color)
	piece.rotation.z = PI * 0.5
	return piece


static func _cyl_y(parent: Node3D, title: String, radius: float, length: float, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 12
	return _mesh(parent, title, mesh, at, color)


static func _mesh(parent: Node3D, title: String, mesh: Mesh, at: Vector3, color: Color) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = title
	piece.mesh = mesh
	piece.position = at
	piece.material_override = Boot.matte(color)
	parent.add_child(piece)
	return piece
