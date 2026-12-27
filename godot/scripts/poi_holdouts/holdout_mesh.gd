extends RefCounted
## Grounded holdout generator, worklight mast and the unlocked supply crate.
## Flat colour, GL Compatibility: StandardMaterial3D only, no custom shaders.

const Kit := preload("res://scripts/world_gen/poi_generator_mesh.gd")

const YELLOW := Color("E2B02A")
const SLATE := Color("4B5868")
const SLATE_DARK := Color("353C48")
const STEEL := Color("AAB4BC")
const RUBBER := Color("2A2D33")
const CREAM := Color("E9E4D6")
const WARM := Color("FFE3A3")
const OLIVE := Color("4B6B3C")
const TIMBER := Color("A8713F")
const TIMBER_DARK := Color("714A2E")
const RED := Color("D93A2F")
const GREEN := Color("2FBF6A")
const GLOW := 1.55


static func generator() -> Node3D:
	var root := Node3D.new()
	root.name = "HoldoutGenerator"
	Kit.box(root, Vector3(0, 0.08, 0), Vector3(1.55, 0.16, 1.05), SLATE_DARK)
	Kit.box(root, Vector3(0, 0.52, 0), Vector3(1.28, 0.72, 0.82), YELLOW)
	Kit.box(root, Vector3(0, 0.92, 0), Vector3(1.18, 0.12, 0.74), SLATE)
	Kit.drum(root, Vector3(-0.42, 0.52, 0.0), 0.16, 0.38, STEEL)
	Kit.box(root, Vector3(0.38, 0.58, 0.36), Vector3(0.28, 0.22, 0.08), SLATE_DARK)
	var lamp := Kit.box(root, Vector3(0.38, 0.58, 0.41), Vector3(0.08, 0.08, 0.04), RED, true)
	lamp.name = "Status"
	Kit.box(root, Vector3(-0.52, 0.22, 0.38), Vector3(0.18, 0.18, 0.18), RUBBER)
	Kit.box(root, Vector3(0.52, 0.22, 0.38), Vector3(0.18, 0.18, 0.18), RUBBER)
	Kit.box(root, Vector3(-0.52, 0.22, -0.38), Vector3(0.18, 0.18, 0.18), RUBBER)
	Kit.box(root, Vector3(0.52, 0.22, -0.38), Vector3(0.18, 0.18, 0.18), RUBBER)
	# Worklight mast.
	Kit.box(root, Vector3(0.0, 1.55, -0.28), Vector3(0.08, 1.2, 0.08), STEEL)
	Kit.box(root, Vector3(0.0, 2.18, -0.18), Vector3(0.42, 0.12, 0.28), SLATE_DARK)
	var flood := Kit.box(root, Vector3(0.0, 2.12, -0.02), Vector3(0.34, 0.08, 0.08), WARM, true)
	flood.name = "Flood"
	var title := Label3D.new()
	title.name = "Title"
	title.text = "HOLDOUT"
	title.font_size = 28
	title.modulate = CREAM
	title.position = Vector3(0, 1.18, 0.44)
	title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	root.add_child(title)
	return root


static func crate() -> Node3D:
	var root := StaticBody3D.new()
	root.name = "HoldoutCrate"
	root.collision_layer = 1
	root.collision_mask = 0
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(1.18, 0.78, 0.78)
	shape.shape = block
	shape.position.y = 0.39
	root.add_child(shape)
	Kit.box(root, Vector3(0, 0.36, 0), Vector3(1.18, 0.72, 0.78), TIMBER)
	Kit.box(root, Vector3(0, 0.74, 0), Vector3(1.22, 0.08, 0.82), TIMBER_DARK)
	Kit.box(root, Vector3(0, 0.4, 0.4), Vector3(0.28, 0.18, 0.04), OLIVE)
	var mark := Kit.box(root, Vector3(0, 0.4, 0.43), Vector3(0.16, 0.16, 0.02), GREEN, true)
	mark.name = "Seal"
	var title := Label3D.new()
	title.name = "Title"
	title.text = "HIGH-IMPACT SUPPLY"
	title.font_size = 22
	title.modulate = CREAM
	title.position = Vector3(0, 1.05, 0)
	title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	root.add_child(title)
	root.set_meta(&"surface", "wood")
	root.add_to_group("loot")
	return root


static func set_running(root: Node3D, on: bool) -> void:
	if root == null:
		return
	var status := root.get_node_or_null("Status") as MeshInstance3D
	var flood := root.get_node_or_null("Flood") as MeshInstance3D
	Kit.repaint(status, GREEN if on else RED, true)
	Kit.repaint(flood, WARM, on)
	if flood:
		(flood.material_override as StandardMaterial3D).emission_energy_multiplier = GLOW if on else 0.2
