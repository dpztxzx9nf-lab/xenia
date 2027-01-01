extends "res://tools/qa_open_world.gd"
## The camps that could be claimed are gone, and what was in them is carried over once.
## godot --headless --path godot res://tools/qa_old_camps.tscn -- --no-signin
## All of it in a folder of its own, which is removed again.

const Old := preload("res://scripts/world_gen/old_camps.gd")
const Sheet := preload("res://scripts/hud/backpack_sheet.gd")
const Tactical := preload("res://scripts/hud/tactical_hud.gd")
const Lockers := preload("res://scripts/world_gen/poi_stash_locker.gd")
const Parts := preload("res://scripts/vehicle_gear/car_parts.gd")
const Fittings := preload("res://scripts/vehicle_gear/vehicle_fittings.gd")


func _ready() -> void:
	Engine.max_fps = 0
	Old.folder = "user://qa_old_camps_%d/" % OS.get_process_id()
	Fittings.path = Old.folder + "fittings.json"
	Lockers.first_path = Old.folder + "stash.json"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Old.folder))
	_put(Old.CAMPS, {
		"bases:local": {"farmhouse": {"tag": "WOLF", "tint": 1, "power": true}},
		"stash:local": {"weapons": range(8).map(func(_i: int) -> Dictionary: return {"weapon": "m4", "rarity": 3, "mag": 12, "reserve": 90}) + [7, {"weapon": "nonsense"}], "supplies": {"ammo": 2, "armor": 1, "meds": 4}},
		"dress:local": {"farmhouse": {"kind": "steel_wall", "slots": ["mossberg", "", "uzi", "machete"]}},
		"power:local": {"farmhouse": {"solar": 2, "wind": 0, "battery": 1, "charge": 12.0}},
		"garage:stash:local": {"bays": {"farmhouse": {"level": 3}}, "vehicles": {"town_hub": {"armor": true, "fuel": false, "trunk": true}}},
		"stash:someone": {"weapons": [{"weapon": "uzi", "rarity": 1, "mag": 1, "reserve": 1}]},
	})
	_put(Old.FOUNDRY, {"version": 1, "owners": {"local": {"farmhouse": {"tier": 3, "salvage": 20, "line": [{"id": "ingot", "left": 3.0}], "tray": [{"id": "steel", "n": 2}, {"id": "ingot", "n": 1}, {"id": "ammo", "n": 60, "weapon": "m4"}, {"id": "armor", "n": 1}]}}}})
	_put(Old.WALLS, {"version": 1, "owners": {"local": {"farmhouse": {"walls": {"a": {"tier": 3, "hp": 5}, "b": {"tier": 1}}, "wires": {"x": true, "y": false}}}}})
	# Solar 74, cells 24, bay 135, rack 36, walls 124 and 18, wire 10; foundry 420, 20, 26, 16 and 45.
	const DUE := 74 + 24 + 135 + 36 + 124 + 18 + 10 + 420 + 20 + 26 + 16 + 45
	var got := Old.found("local")
	ok("all that was built comes back as scrap", got["scrap"] == DUE, [got["scrap"], DUE])
	# As if the file of the lockers were locked.
	var stuck := Lockers.new()
	stuck.stash_path = Old.folder + "stuck.json"
	_put("stuck.json", {})
	Old.can_write = func(path: String) -> bool: return path != stuck.stash_path
	ok("nothing is moved while the lockers cannot be saved", Old.carry_over("local", stuck, null, null).is_empty() and not Old.found("local").is_empty())
	Old.can_write = Old._can_write
	stuck.free()
	ok("nobody else is touched", Old.found("nobody").is_empty() and Old.found("someone")["guns"].size() == 1)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(20)
	ok("ten guns are in the lockers, the racks' too", p.stash.stash.size() >= 10 and p.stash.stash.any(func(row: Dictionary) -> bool: return row["weapon"] == "uzi"), p.stash.stash.size())
	ok("with what they were worth", p.stash.stash.filter(func(row: Dictionary) -> bool: return row["weapon"] == "m4" and row["rarity"] == 3 and row["reserve"] == 90).size() == 8)
	ok("and the supplies", p.stash.supplies["ammo"] >= 4 and p.stash.supplies["armor"] >= 2 and p.stash.supplies["meds"] >= 4, p.stash.supplies)
	ok("the scrap is paid", p.trading.scrap >= DUE, p.trading.scrap)
	var truck: Node3D = p.buggies["town_hub"]
	ok("the truck keeps its armor and its rack", truck.damage_scale < 1.0 and truck.trunk.capacity == int(truck.profile["trunk"]) + 4 and Parts.at(truck.parts, "tank") == "", [truck.damage_scale, truck.trunk.capacity])
	ok("the tank it lacks can be bolted on", p.fittings.bolt_on(truck, "long_tank") and truck.fuel_max > 100.0)
	await _check_scrap()
	var bird: Node3D = p.aircraft.helicopters.values()[0]
	var stood := bird.global_transform
	var pad: Vector3 = p.zone.to_local(bird.global_position) + Vector3(8, 0, 0)
	ok("a helicopter beside the garage pad is served there", bird.grounded and p.player_bases._vehicle_on_pad(pad) == bird and p.fittings.why_not(bird, "steel_plates") == "")
	ok("but not one farther off", p.player_bases._vehicle_on_pad(pad + Vector3(8, 0, 0)) == null and bird.global_transform.is_equal_approx(stood))
	ok("the lockers read all ten back", _reread() >= 10, _reread())
	var blade: Array = range(p.stash.stash.size()).filter(func(k: int) -> bool: return p.stash.stash[k]["weapon"] == "machete")
	ok("the machete off the rack is there as well, and can be taken out", blade.size() == 1 and p.stash.withdraw(blade[0]) and p.player.weapon == "machete" and _reread() == 10, blade)
	ok("it happens once", Old.found("local").is_empty() and Old.carry_over("local", p.stash, p.fittings, p.trading).is_empty())
	ok("others still have theirs coming", Old.found("someone")["guns"].size() == 1)
	ok("the old file is kept as it was", FileAccess.file_exists(Old.folder + Old.CAMPS + Old.KEPT))
	ok("no camp stands in the world", p.get_node_or_null(^"ClanBases") == null and p.get("clan_bases") == null)
	p.trading.scrap = 0
	p.trading.save()
	p.queue_free()
	await ticks(3)
	for file in DirAccess.get_files_at(Old.folder):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Old.folder + file))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Old.folder))
	print("%s  qa_old_camps, %d failed" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


## Raw salvage and steel are broken up from the backpack, with no smelter for it any more.
func _check_scrap() -> void:
	p.trading.spend_scrap(p.trading.scrap - 5)  # Room in the pouch.
	var hud: Node = p.find_children("*", "", true, false).filter(func(node: Node) -> bool: return node.get_script() == Tactical)[0]
	var bag: RefCounted = hud.bag
	p.trading.scrap = 0  # With all that can be carried, nothing is broken up.
	for id: String in ["steel", "salvage"]:
		p.logistics.pack.add(id, 2)
		bag.sync()
		var had: int = p.trading.scrap
		var sheet: Control = hud.sheet
		sheet.refresh()
		var cell: int = range(sheet._cells.size()).filter(func(k: int) -> bool: return sheet._cells[k]["kind"] == Sheet.Kind.PACK and sheet._item(k).get("id", "") == id)[0]
		ok("%s says what can be done with it" % id, sheet.use_words(cell) == "Break up", sheet.use_words(cell))
		sheet.use(cell)
		ok("and becomes scrap", p.trading.scrap > had, p.trading.scrap - had)
	await ticks(2)


func _reread() -> int:
	p.stash.load_stash()
	return p.stash.stash.size()


func _put(file: String, words: Dictionary) -> void:
	var to := FileAccess.open(Old.folder + file, FileAccess.WRITE)
	to.store_string(JSON.stringify(words))
