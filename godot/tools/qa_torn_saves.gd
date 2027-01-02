extends Node
## A save that cannot be read is moved aside. The next write must not replace those words.
## godot --headless --path godot res://tools/qa_torn_saves.tscn -- --no-signin

const Hideouts := preload("res://scripts/hideouts/hideout_save.gd")
const Survival := preload("res://scripts/survival/survival_save.gd")
const Kits := preload("res://scripts/survival/dropped_kit_save.gd")
const Drains := preload("res://scripts/world_gen/storm_drains/drain_save.gd")
const Vaults := preload("res://scripts/world_gen/tunnel_vaults/vault_save.gd")
const Pack := preload("res://scripts/vehicles/logistics_save.gd")
const Gadgets := preload("res://scripts/throwables/throwables_save.gd")
const Mods := preload("res://scripts/weapon_mods/weapon_mod_save.gd")
const Stock := preload("res://scripts/world_gen/stock/world_stock.gd")
const Rivals := preload("res://scripts/matches/rival_book.gd")
const Milestones := preload("res://scripts/milestone_cosmetics.gd")
const Stash := preload("res://scripts/world_gen/poi_stash_locker.gd")

var fails := 0


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func _ready() -> void:
	_check_hideouts()
	_check_survival()
	_check_kits()
	_check_drains()
	_check_vaults()
	_check_pack()
	_check_gadgets()
	_check_mods()
	_check_clan()
	_check_career()
	_check_skills()
	_check_steps()
	_check_milestones()
	_check_fittings()
	_check_stock()
	_check_rivals()
	_check_stash()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _torn(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{not a save")
	file.close()


func _kept(path: String) -> String:
	var folder := DirAccess.open("user://")
	var stem := path.get_file() + ".bad-"
	if folder == null:
		return ""
	for name: String in folder.get_files():
		if name.begins_with(stem):
			return name
	return ""


func _clean(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var kept := _kept(path)
	if kept != "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + kept))


func _still_kept(what: String, path: String) -> void:
	var kept := _kept(path)
	ok(what + " is kept", kept != "" and FileAccess.get_file_as_string("user://" + kept) == "{not a save", kept)
	ok(what + " is not written back", not FileAccess.file_exists(path) or FileAccess.get_file_as_string(path) != "{not a save")
	_clean(path)


func _check_hideouts() -> void:
	var path := "user://qa_torn_hideouts.json"
	_clean(path)
	Hideouts.path = path
	Hideouts.write("local", {"lookout": {"mine": true}})
	_torn(path)
	Hideouts.read("local")
	Hideouts.write("local", {"lookout": {"mine": false}})
	_still_kept("a torn hideout save", path)
	Hideouts.path = "user://xenia_hideouts.json"


func _check_survival() -> void:
	var path := "user://qa_torn_survival.json"
	_clean(path)
	Survival.path = path
	Survival.write({"food": 3})
	_torn(path)
	Survival.read()
	Survival.write({"food": 1})
	_still_kept("a torn survival save", path)
	Survival.path = Survival.PATH


func _check_kits() -> void:
	var path := "user://qa_torn_kits.json"
	_clean(path)
	Kits.path = path
	Kits.write({"kits": [], "next": 2})
	_torn(path)
	Kits.read()
	Kits.write({"kits": [], "next": 1})
	_still_kept("a torn dropped-kit save", path)
	Kits.path = Kits.PATH


func _check_drains() -> void:
	var path := "user://qa_torn_drains.json"
	_clean(path)
	Drains.path = path
	Drains.write(["mouth"], true)
	_torn(path)
	Drains.read()
	Drains.write([], false)
	_still_kept("a torn storm-drain save", path)
	Drains.path = Drains.PATH


func _check_vaults() -> void:
	var path := "user://qa_torn_vaults.json"
	_clean(path)
	Vaults.path = path
	Vaults.write(Vector3(1, 2, 3))
	_torn(path)
	Vaults.read()
	Vaults.write(Vector3(4, 5, 6))
	_still_kept("a torn camp save", path)
	Vaults.path = Vaults.SAVE


func _check_pack() -> void:
	var path := "user://qa_torn_pack.json"
	_clean(path)
	Pack.path = path
	Pack.write("local", {"pack": []})
	_torn(path)
	Pack.read("local")
	Pack.write("local", {"pack": [1]})
	_still_kept("a torn vehicle save", path)
	Pack.path = Pack.PATH


func _check_gadgets() -> void:
	var path := "user://qa_torn_gadgets.json"
	_clean(path)
	Gadgets.path = path
	Gadgets.write("local", {"frag": 1}, "frag")
	_torn(path)
	Gadgets.read("local")
	Gadgets.write("local", {"frag": 0}, "frag")
	_still_kept("a torn gadget save", path)
	Gadgets.path = Gadgets.PATH


func _check_mods() -> void:
	var path := "user://qa_torn_mods.json"
	_clean(path)
	Mods.path = path
	Mods.write("local", [], {}, {})
	_torn(path)
	Mods.read("local")
	Mods.write("local", ["battery_coil"], {}, {})
	_still_kept("a torn weapon-mod save", path)
	Mods.path = Mods.PATH


func _check_clan() -> void:
	var path := "user://qa_torn_clan.json"
	_clean(path)
	ClanPass.path = path
	ClanPass._secret = ""
	ClanPass._from = ""
	var before := ClanPass.secret()
	_torn(path)
	ClanPass._secret = ""
	ClanPass._from = ""
	var after := ClanPass.secret()
	ok("a torn clan pass does not keep the old secret", after != before and after.length() >= 32, after.length())
	_still_kept("a torn clan pass", path)
	ClanPass.path = ClanPass.DEFAULT
	ClanPass._secret = ""
	ClanPass._from = ""


func _check_career() -> void:
	Career.use_qa_account("qa_torn_career")
	var path := Career.save_path()
	_clean(path)
	Career.zombie_kills = 9
	Career.save()
	_torn(path)
	Career.reload()
	Career.save()
	_still_kept("a torn career save", path)
	Career.use_qa_account("")


func _check_skills() -> void:
	var path := "user://qa_torn_skills.json"
	_clean(path)
	var trees := SkillTrees.new()
	SkillTrees.save_override = path
	trees.use_qa_account("qa_torn_skills")
	trees.save()
	_torn(path)
	trees.reload()
	trees.save()
	_still_kept("a torn skill save", path)
	trees.free()
	SkillTrees.save_override = ""


func _check_steps() -> void:
	var path := "user://qa_torn_steps.json"
	_clean(path)
	var Steps := load("res://scripts/hud/first_steps.gd")
	Steps.path = path
	Steps._all()
	_torn(path)
	Steps._all()
	var made: Node = Steps.new()
	made.step = 1
	made._keep()
	made.free()
	_still_kept("a torn first-steps save", path)
	Steps.path = Steps.SAVE


func _check_milestones() -> void:
	var path := "user://qa_torn_milestones.json"
	_clean(path)
	Milestones.path = path
	Milestones.reset_for_qa()
	Milestones.path = path
	Milestones._loaded = false
	Milestones.load_saved()
	Milestones.save()
	_torn(path)
	Milestones._loaded = false
	Milestones.load_saved()
	Milestones.save()
	_still_kept("a torn milestone save", path)
	# Reset while the QA path is still selected. The helper deletes whatever path is current.
	Milestones.reset_for_qa()
	Milestones.path = Milestones.PATH


func _check_fittings() -> void:
	var path := "user://qa_torn_fittings.json"
	_clean(path)
	var Fittings := load("res://scripts/vehicle_gear/vehicle_fittings.gd")
	Fittings.path = path
	var made: Node = Fittings.new()
	made._who = "local"
	made.save()
	_torn(path)
	made.save()
	_still_kept("a torn vehicle-fittings save", path)
	made.free()
	Fittings.path = Fittings.PATH


func _check_stock() -> void:
	var path := "user://qa_torn_stock.json"
	_clean(path)
	var stock: RefCounted = Stock.new()
	stock.path = path
	stock._changed = true
	stock.save()
	_torn(path)
	stock.load_all(0.0)
	stock._changed = true
	stock.save()
	_still_kept("a torn container save", path)


func _check_rivals() -> void:
	var path := "user://qa_torn_rivals.json"
	_clean(path)
	Rivals.path = path
	var book: RefCounted = Rivals.new()
	book.note("a".repeat(16), "Rival", true)
	_torn(path)
	book = Rivals.new()
	book.note("b".repeat(16), "Other", false)
	_still_kept("a torn rival book", path)
	Rivals.path = Rivals.DEFAULT


func _check_stash() -> void:
	var path := "user://qa_torn_stash.json"
	_clean(path)
	var locker: Node3D = Stash.new()
	locker.stash_path = path
	locker.owner_name = "local"
	locker.save_stash()
	_torn(path)
	locker.load_stash()
	locker.save_stash()
	_still_kept("a torn stash save", path)
	locker.free()
