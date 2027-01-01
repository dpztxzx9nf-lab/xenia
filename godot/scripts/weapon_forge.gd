extends RefCounted

## Weapons whose models are built in code instead of loaded from a file. They are indexed like
## the modelled ones, so finishes and cuts treat both the same.

const Kit := preload("res://scripts/forge_kit.gd")
const Hand := preload("res://scripts/forge_melee.gd")
const Guns := preload("res://scripts/forge_guns.gd")

static var _made := {}


static func has(file: String) -> bool:
	return _maker(file).is_valid()


static func mesh(file: String) -> ArrayMesh:
	if not _made.has(file):
		var m := Kit.new()
		_maker(file).call(m)
		var tool := SurfaceTool.new()
		tool.create_from(m.commit(), 0)
		tool.index()
		_made[file] = tool.commit()
	return _made[file]


static func _maker(file: String) -> Callable:
	match file:
		"combat_knife": return Hand.combat_knife
		"camp_hatchet": return Hand.camp_hatchet
		"crowbar": return Hand.crowbar
		"baseball_bat": return Hand.baseball_bat
		"iron_club": return Hand.iron_club
		"machete": return Hand.machete
		"fire_axe": return Hand.fire_axe
		"sledgehammer": return Hand.sledgehammer
		"katana": return Hand.katana
		"spear": return Hand.spear
		"shovel": return Hand.shovel
		"riot_shield": return Hand.riot_shield
		"riot_shield_pane": return Hand.riot_shield_pane
		"revolver": return Guns.revolver
		"revolver_cylinder": return Guns.cylinder
		"revolver_crane": return Guns.crane
		"revolver_cases": return Guns.cases
		"revolver_loader": return Guns.loader
		"revolver_hammer": return Guns.hammer
		"revolver_trigger": return Guns.trigger
		"crossbow": return Guns.crossbow
		"crossbow_limb_r": return Guns.limb.bind(1.0)
		"crossbow_limb_l": return Guns.limb.bind(-1.0)
		"crossbow_cord_r", "crossbow_cord_l": return Guns.cord
		"crossbow_round": return Guns.bolt
		"flamethrower": return Guns.flamethrower
		"flamethrower_mag", "propane_bottle": return Guns.bottle
	return Callable()
