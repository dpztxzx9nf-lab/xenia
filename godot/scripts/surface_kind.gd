extends RefCounted
## What a shot struck: "metal", "wood", "concrete", "dirt", "grass" or "flesh". Most level
## geometry says nothing about itself, so this asks in order: metadata, groups, the physics
## material, names, the drawn material, and last of all which way the face points.

const KINDS: Array[String] = ["metal", "wood", "concrete", "dirt", "grass", "flesh"]
const META: Array[StringName] = [&"surface", &"surface_type", &"surface_material"]
const GROUPS := {
	&"step_metal": "metal", &"step_wood": "wood", &"step_dirt": "dirt", &"step_grass": "grass",
	&"range_targets": "metal", &"barrels": "metal", &"zone_trunks": "wood", &"zombies": "flesh",
}
## Whole words only: "environment" is not iron.
const WORDS := {
	"metal": "metal", "steel": "metal", "iron": "metal", "armor": "metal", "armour": "metal",
	"rail": "metal", "railing": "metal", "pipe": "metal", "tin": "metal", "barrel": "metal",
	"drum": "metal", "container": "metal", "girder": "metal", "gong": "metal", "plate": "metal",
	"vehicle": "metal", "car": "metal", "truck": "metal", "buggy": "metal", "locker": "metal",
	"wood": "wood", "wooden": "wood", "timber": "wood", "plank": "wood", "crate": "wood",
	"pallet": "wood", "tree": "wood", "trunk": "wood", "log": "wood", "fence": "wood",
	"concrete": "concrete", "stone": "concrete", "brick": "concrete", "rock": "concrete",
	"cement": "concrete", "plaster": "concrete", "marble": "concrete", "tile": "concrete", "asphalt": "concrete",
	"dirt": "dirt", "soil": "dirt", "earth": "dirt", "sand": "dirt", "mud": "dirt", "gravel": "dirt",
	"rangefloor": "dirt", "ground": "dirt", "terrain": "dirt",
	"grass": "grass", "turf": "grass", "lawn": "grass", "hedge": "grass",
	"flesh": "flesh", "zombie": "flesh",
}


static func read(collider: Object, normal: Vector3 = Vector3.ZERO, up: Vector3 = Vector3.UP) -> String:
	if is_instance_valid(collider) and collider is Node:
		var node := collider as Node
		# The body and what holds it. Further out is the map, whose name covers everything.
		for step in 2:
			var found := _declared(node)
			if found == "":
				found = _word(String(node.name))
			if found != "":
				return found
			node = node.get_parent()
			if node == null or node is Window:
				break
		var drawn := _drawn(collider as Node)
		if drawn != "":
			return drawn
	return "dirt" if normal.dot(up) > 0.72 else "concrete"


static func _declared(node: Node) -> String:
	for key in META:
		if node.has_meta(key):
			var said := String(str(node.get_meta(key))).to_lower()
			var found: String = said if said in KINDS else _word(said)
			if found != "":
				return found
	for group: StringName in GROUPS:
		if node.is_in_group(group):
			return GROUPS[group]
	var feel: Variant = node.get("physics_material_override")
	if feel is PhysicsMaterial:
		return _resource_word(feel)
	return ""


static func _drawn(body: Node) -> String:
	for child in body.get_children():
		if not child is MeshInstance3D:
			continue
		var skin: Material = child.material_override
		if skin == null and child.mesh and child.mesh.get_surface_count() > 0:
			skin = child.get_active_material(0)
		if skin == null:
			continue
		var found := _resource_word(skin)
		if found != "":
			return found
		if skin is BaseMaterial3D and skin.metallic >= 0.5:
			return "metal"
	return ""


static func _resource_word(from: Resource) -> String:
	var found := _word(from.resource_name)
	return found if found != "" else _word(from.resource_path.get_file().get_basename())


static func _word(text: String) -> String:
	if text.is_empty() or text.begins_with("@"):
		return ""
	for part in text.to_snake_case().replace("-", "_").replace(" ", "_").split("_", false):
		var word := part.rstrip("0123456789")
		if WORDS.has(word):
			return WORDS[word]
		if WORDS.has(word.trim_suffix("s")):
			return WORDS[word.trim_suffix("s")]
	return ""
