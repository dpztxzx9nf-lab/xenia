extends RefCounted
## Milestone trophy plaques for a clan compound. Each plaque is a flat V1 plate on a short rail.

const Kit := preload("res://scripts/world_gen/poi_generator_mesh.gd")

const WOOD := Color("714A2E")
const PLATE := Color("C4B48A")
const GOLD := Color("F2B632")
const SLATE := Color("353C48")
const CREAM := Color("E9E4D6")
const LOCKED := Color("4B5868")


static func rail() -> Node3D:
	var root := Node3D.new()
	root.name = "TrophyRail"
	Kit.box(root, Vector3(0, 1.35, 0.04), Vector3(2.15, 1.15, 0.08), WOOD)
	Kit.box(root, Vector3(0, 1.92, 0.06), Vector3(2.22, 0.08, 0.12), SLATE)
	Kit.solid(root, Vector3(0, 1.35, 0.06), Vector3(2.2, 1.2, 0.16))
	_words(root, "TROPHIES", Vector3(0, 2.12, 0.1))
	return root


static func plaque(id: String, title: String, unlocked: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "Plaque_" + id
	var face := GOLD if unlocked else LOCKED
	Kit.box(root, Vector3.ZERO, Vector3(0.38, 0.46, 0.05), face)
	Kit.box(root, Vector3(0, 0, 0.03), Vector3(0.3, 0.28, 0.02), PLATE if unlocked else SLATE)
	var words := Label3D.new()
	words.name = "Title"
	words.text = title if unlocked else "LOCKED"
	words.font_size = 28
	words.pixel_size = 0.0042
	words.modulate = SLATE if unlocked else CREAM
	words.position = Vector3(0, -0.02, 0.05)
	words.visibility_range_end = 18.0
	root.add_child(words)
	return root


static func badge_mesh(tint: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "MilestoneTrim"
	Kit.box(root, Vector3(0, 0, 0), Vector3(0.16, 0.16, 0.04), tint)
	Kit.box(root, Vector3(0, 0, 0.025), Vector3(0.1, 0.1, 0.02), GOLD)
	return root


static func _words(root: Node3D, text: String, at: Vector3) -> void:
	Kit.words(root, text, at, CREAM)
	var label := root.get_child(-1) as Label3D
	label.outline_size = 8
	label.outline_modulate = Color(0, 0, 0, 0.8)
