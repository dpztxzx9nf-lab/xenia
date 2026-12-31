extends "res://tools/qa_open_world.gd"
## The camps that could be claimed are gone, and what was in them is carried over once.
## godot --headless --path godot res://tools/qa_old_camps.tscn -- --no-signin
## All of it in a folder of its own, which is removed again.

const Old := preload("res://scripts/world_gen/old_camps.gd")
const Fittings := preload("res://scripts/vehicle_gear/vehicle_fittings.gd")


func _ready() -> void:
	Engine.max_fps = 0
	Old.folder = "user://qa_old_camps_%d/" % OS.get_process_id()
	Fittings.path = Old.folder + "fittings.json"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Old.folder))
	_put(Old.CAMPS, {
		"bases:local": {"farmhouse": {"tag": "WOLF", "tint": 1, "power": true}},
		"stash:local": {"weapons": range(8).map(func(_i: int) -> Dictionary: return {"weapon": "m4", "rarity": 3, "mag": 12, "reserve": 90}) + [7, {"weapon": "nonsense"}], "supplies": {"ammo": 2, "armor": 1, "meds": 4}},
		"dress:local": {"farmhouse": {"kind": "steel_wall", "slots": ["mossberg", "", "uzi", ""]}},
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
	ok("nobody else is touched", Old.found("nobody").is_empty() and Old.found("someone")["guns"].size() == 1)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(20)
	ok("ten guns are in the lockers, the racks' too", p.stash.stash.size() >= 10 and p.stash.stash.any(func(row: Dictionary) -> bool: return row["weapon"] == "uzi"), p.stash.stash.size())
	ok("with what they were worth", p.stash.stash.filter(func(row: Dictionary) -> bool: return row["weapon"] == "m4" and row["rarity"] == 3 and row["reserve"] == 90).size() == 8)
	ok("and the supplies", p.stash.supplies["ammo"] >= 4 and p.stash.supplies["armor"] >= 2 and p.stash.supplies["meds"] >= 4, p.stash.supplies)
	ok("the scrap is paid", p.trading.scrap >= DUE, p.trading.scrap)
	var truck: Node3D = p.buggies["town_hub"]
	ok("the truck keeps its armor and its rack", truck.damage_scale < 1.0 and truck.trunk.capacity == int(truck.profile["trunk"]) + 4 and p.fittings.next_for(truck)[0] == "fuel", [truck.damage_scale, truck.trunk.capacity])
	var had: int = p.trading.scrap
	ok("the tank it lacks can be bought", p.fittings.fit_next(truck) and truck.fuel_max > 100.0 and p.trading.scrap < had and p.fittings.next_for(truck).is_empty())
	ok("the lockers read all ten back", _reread() >= 10, _reread())
	ok("it happens once", Old.found("local").is_empty() and Old.carry_over("local", p.stash, p.fittings, p.trading).is_empty())
	ok("others still have theirs coming", Old.found("someone")["guns"].size() == 1)
	ok("the old file is kept as it was", FileAccess.file_exists(Old.folder + Old.CAMPS + Old.KEPT))
	ok("no camp stands in the world", p.get_node_or_null(^"ClanBases") == null and p.get("clan_bases") == null)
	p.stash.stash.clear()
	p.stash.supplies = {"ammo": 0, "armor": 0, "meds": 0}
	p.stash.save_stash()
	p.trading.scrap = 0
	p.trading.save()
	p.queue_free()
	await ticks(3)
	for file in DirAccess.get_files_at(Old.folder):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Old.folder + file))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Old.folder))
	print("%s  qa_old_camps, %d failed" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _reread() -> int:
	p.stash.load_stash()
	return p.stash.stash.size()


func _put(file: String, words: Dictionary) -> void:
	var to := FileAccess.open(Old.folder + file, FileAccess.WRITE)
	to.store_string(JSON.stringify(words))
