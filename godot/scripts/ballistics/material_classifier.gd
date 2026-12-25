class_name MaterialClassifier
extends RefCounted
## What a bullet struck, as one of eight cover materials. Asks in order: `surface_material`
## metadata, group tags, older surface metadata, names, the drawn skin, then which way the
## face points. Glass panes still say "metal" for footsteps, so the pane group wins first.

enum Surface { GLASS, WOOD, DRYWALL, SHEET_METAL, CONCRETE, REINFORCED_STEEL, DIRT, FLESH }

const NAMES: Array[String] = [
	"GLASS", "WOOD", "DRYWALL", "SHEET_METAL", "CONCRETE", "REINFORCED_STEEL", "DIRT", "FLESH",
]
const META: Array[StringName] = [&"surface_material", &"surface", &"surface_type"]
const GROUPS := {
	&"glass_panes": Surface.GLASS,
	&"zombies": Surface.FLESH,
	&"raiders": Surface.FLESH,
	&"step_wood": Surface.WOOD,
	&"zone_trunks": Surface.WOOD,
	&"step_metal": Surface.SHEET_METAL,
	&"range_targets": Surface.SHEET_METAL,
	&"barrels": Surface.SHEET_METAL,
	&"step_dirt": Surface.DIRT,
	&"step_grass": Surface.DIRT,
}
## Whole words only, so "environment" is never iron.
const WORDS := {
	"glass": Surface.GLASS, "pane": Surface.GLASS, "window": Surface.GLASS, "glazing": Surface.GLASS,
	"wood": Surface.WOOD, "wooden": Surface.WOOD, "timber": Surface.WOOD, "plank": Surface.WOOD,
	"crate": Surface.WOOD, "pallet": Surface.WOOD, "tree": Surface.WOOD, "trunk": Surface.WOOD,
	"log": Surface.WOOD, "fence": Surface.WOOD, "door": Surface.WOOD,
	"drywall": Surface.DRYWALL, "plaster": Surface.DRYWALL, "gypsum": Surface.DRYWALL,
	"sheetrock": Surface.DRYWALL, "partition": Surface.DRYWALL,
	"metal": Surface.SHEET_METAL, "steel": Surface.SHEET_METAL, "iron": Surface.SHEET_METAL,
	"tin": Surface.SHEET_METAL, "sheet": Surface.SHEET_METAL, "plate": Surface.SHEET_METAL,
	"pipe": Surface.SHEET_METAL, "rail": Surface.SHEET_METAL, "barrel": Surface.SHEET_METAL,
	"drum": Surface.SHEET_METAL, "locker": Surface.SHEET_METAL, "car": Surface.SHEET_METAL,
	"truck": Surface.SHEET_METAL, "vehicle": Surface.SHEET_METAL, "buggy": Surface.SHEET_METAL,
	"container": Surface.SHEET_METAL, "girder": Surface.SHEET_METAL,
	"concrete": Surface.CONCRETE, "stone": Surface.CONCRETE, "brick": Surface.CONCRETE,
	"rock": Surface.CONCRETE, "cement": Surface.CONCRETE, "marble": Surface.CONCRETE,
	"tile": Surface.CONCRETE, "asphalt": Surface.CONCRETE,
	"reinforced": Surface.REINFORCED_STEEL, "armor": Surface.REINFORCED_STEEL,
	"armour": Surface.REINFORCED_STEEL, "vault": Surface.REINFORCED_STEEL, "safe": Surface.REINFORCED_STEEL,
	"dirt": Surface.DIRT, "soil": Surface.DIRT, "earth": Surface.DIRT, "sand": Surface.DIRT,
	"mud": Surface.DIRT, "gravel": Surface.DIRT, "ground": Surface.DIRT, "terrain": Surface.DIRT,
	"grass": Surface.DIRT, "turf": Surface.DIRT, "lawn": Surface.DIRT,
	"flesh": Surface.FLESH, "zombie": Surface.FLESH, "raider": Surface.FLESH, "body": Surface.FLESH,
}

## Penetration cost is `resist * thickness`. Rifle budget sits above thin sheet metal and
## below thick plate. `keep` is the share of damage that leaves the far side.
const STATS := {
	Surface.GLASS: {"resist": 0.35, "thickness": 0.06, "keep": 0.92, "scatter": 0.012, "penetrable": true, "ricochet": false},
	Surface.WOOD: {"resist": 1.15, "thickness": 0.08, "keep": 0.78, "scatter": 0.028, "penetrable": true, "ricochet": false},
	Surface.DRYWALL: {"resist": 0.85, "thickness": 0.12, "keep": 0.84, "scatter": 0.022, "penetrable": true, "ricochet": false},
	Surface.SHEET_METAL: {"resist": 6.20, "thickness": 0.035, "keep": 0.68, "scatter": 0.040, "penetrable": true, "ricochet": true},
	Surface.CONCRETE: {"resist": 22.0, "thickness": 0.40, "keep": 0.0, "scatter": 0.0, "penetrable": false, "ricochet": false},
	Surface.REINFORCED_STEEL: {"resist": 48.0, "thickness": 0.22, "keep": 0.0, "scatter": 0.0, "penetrable": false, "ricochet": true},
	Surface.DIRT: {"resist": 18.0, "thickness": 0.50, "keep": 0.0, "scatter": 0.0, "penetrable": false, "ricochet": false},
	Surface.FLESH: {"resist": 3.40, "thickness": 0.28, "keep": 0.55, "scatter": 0.018, "penetrable": false, "ricochet": false},
}


static func name_of(surface: int) -> String:
	return NAMES[surface] if surface >= 0 and surface < NAMES.size() else "CONCRETE"


static func parse(text: String) -> int:
	var said := text.strip_edges().to_upper().replace("-", "_").replace(" ", "_")
	var at := NAMES.find(said)
	if at >= 0:
		return at
	return _word(text)


static func stats(surface: int) -> Dictionary:
	return STATS.get(surface, STATS[Surface.CONCRETE])


static func read(collider: Object, normal: Vector3 = Vector3.ZERO, up: Vector3 = Vector3.UP) -> int:
	if is_instance_valid(collider) and collider is Node:
		var node := collider as Node
		if node.is_in_group(&"glass_panes"):
			return Surface.GLASS
		if node.is_in_group(&"zombies") or node.is_in_group(&"raiders"):
			return Surface.FLESH
		for _step in 2:
			var found := _declared(node)
			if found < 0:
				found = _word(String(node.name))
			if found >= 0:
				return found
			node = node.get_parent()
			if node == null or node is Window:
				break
		var drawn := _drawn(collider as Node)
		if drawn >= 0:
			return drawn
	if normal.dot(up) > 0.72:
		return Surface.DIRT
	return Surface.CONCRETE


static func _declared(node: Node) -> int:
	if node.has_meta(&"surface_material"):
		var named := parse(str(node.get_meta(&"surface_material")))
		if named >= 0:
			return named
	for group: StringName in GROUPS:
		if node.is_in_group(group):
			return int(GROUPS[group])
	for key in META:
		if key == &"surface_material" or not node.has_meta(key):
			continue
		var found := parse(str(node.get_meta(key)))
		if found >= 0:
			# Older glass tagged itself as metal for footsteps.
			if found == Surface.SHEET_METAL and node.is_in_group(&"glass_panes"):
				return Surface.GLASS
			return found
	var feel: Variant = node.get("physics_material_override")
	if feel is PhysicsMaterial:
		return _resource_word(feel)
	return -1


static func _drawn(body: Node) -> int:
	for child in body.get_children():
		if not child is MeshInstance3D:
			continue
		var skin: Material = child.material_override
		if skin == null and child.mesh and child.mesh.get_surface_count() > 0:
			skin = child.get_active_material(0)
		if skin == null:
			continue
		var found := _resource_word(skin)
		if found >= 0:
			return found
		if skin is BaseMaterial3D:
			var paint := skin as BaseMaterial3D
			if paint.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and paint.albedo_color.a < 0.55:
				return Surface.GLASS
			if paint.metallic >= 0.55:
				return Surface.SHEET_METAL
			var tint := _color(paint.albedo_color)
			if tint >= 0:
				return tint
	return -1


static func _color(tint: Color) -> int:
	if tint.a < 0.55:
		return Surface.GLASS
	if tint.r > 0.45 and tint.g > 0.28 and tint.g < 0.62 and tint.b < 0.32:
		return Surface.WOOD
	if tint.r > 0.72 and tint.g > 0.68 and tint.b > 0.62:
		return Surface.DRYWALL
	if tint.v < 0.28 and tint.s < 0.25:
		return Surface.CONCRETE
	if tint.g > tint.r + 0.08 and tint.g > tint.b:
		return Surface.DIRT
	return -1


static func _resource_word(from: Resource) -> int:
	var found := _word(from.resource_name)
	return found if found >= 0 else _word(from.resource_path.get_file().get_basename())


static func _word(text: String) -> int:
	if text.is_empty() or text.begins_with("@"):
		return -1
	var said := text.to_snake_case().replace("-", "_").replace(" ", "_")
	if said.contains("reinforced") or said.contains("armour_plate") or said.contains("armor_plate"):
		return Surface.REINFORCED_STEEL
	if said.contains("sheet_metal") or said.contains("sheetmetal"):
		return Surface.SHEET_METAL
	if said.contains("drywall") or said.contains("sheetrock"):
		return Surface.DRYWALL
	for part in said.split("_", false):
		var word := part.rstrip("0123456789")
		if WORDS.has(word):
			return int(WORDS[word])
		if WORDS.has(word.trim_suffix("s")):
			return int(WORDS[word.trim_suffix("s")])
	return -1
