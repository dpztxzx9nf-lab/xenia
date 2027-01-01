extends Node
## Default tactical finish and the three animated skins, on every live weapon.
## godot --headless --path godot res://tools/qa_weapon_finishes.tscn -- --no-signin --weapon-build-qa

const Rifle := preload("res://scripts/rifle_mockup.gd")
const Finish := preload("res://scripts/weapon_finish.gd")
const SHADER := preload("res://shaders/weapon.gdshader")

const SKINS: Array[String] = ["standard", "ember_pulse", "cobalt_arc", "verdant_volt"]

var fails := 0


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func _ready() -> void:
	_wipe_builds()
	ok("weapon shader loads", SHADER != null and SHADER.code.contains("instance uniform int skin"))
	ok("four live skins are named", Finish.skin_id("standard") == 0 and Finish.skin_id("ember_pulse") == 1
		and Finish.skin_id("cobalt_arc") == 2 and Finish.skin_id("verdant_volt") == 3)
	_check_unlocks()
	_check_arsenal()
	_check_switch()
	_check_persist()
	_wipe_builds()
	_wipe_career()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _wipe_builds() -> void:
	WeaponBuild.reload_saved()
	for kind: String in Weapons.ORDER:
		if kind.is_empty():
			continue
		if WeaponBuild.supports(kind):
			WeaponBuild.apply_part(kind, "finish", "standard")
		elif WeaponBuild.can_finish(kind):
			WeaponBuild.apply_finish(kind, "standard")


func _wipe_career() -> void:
	Career.use_qa_account("qa_weapon_finishes")
	var path := Career.save_path()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Career.reload()


func _check_unlocks() -> void:
	_wipe_career()
	ok("Default Tactical is open on a fresh gun", Career.finish_unlocked("m4", "standard"))
	ok("Ember Pulse starts locked", not Career.finish_unlocked("m4", "ember_pulse"))
	ok("Cobalt Arc starts locked", not Career.finish_unlocked("m4", "cobalt_arc"))
	ok("Verdant Volt starts locked", not Career.finish_unlocked("m4", "verdant_volt"))
	ok("locked Ember Pulse cannot be saved", not WeaponBuild.apply_finish("m4", "ember_pulse"))
	for i in 25:
		Career.note_kill("m4", false)
	ok("Ember Pulse unlocks at 25", Career.finish_unlocked("m4", "ember_pulse"))
	for i in 35:
		Career.note_kill("m4", false)
	ok("Cobalt Arc unlocks at 60", Career.finish_unlocked("m4", "cobalt_arc"))
	for i in 40:
		Career.note_kill("m4", false)
	ok("Verdant Volt unlocks at 100", Career.finish_unlocked("m4", "verdant_volt"))
	ok("another gun stays locked", not Career.finish_unlocked("ak", "ember_pulse"))


func _check_arsenal() -> void:
	var holder := Node3D.new()
	add_child(holder)
	var live := 0
	for kind: String in Weapons.ORDER:
		if kind.is_empty():
			continue
		live += 1
		var gun := Rifle.new()
		holder.add_child(gun)
		gun.use_saved_build = true
		var baseline := {}
		for finish: String in SKINS:
			if finish != "standard":
				for i in 100:
					Career.note_kill(kind, false)
			gun.preview_spec = _preview(kind, finish)
			gun.show_kind(kind)
			var stats := _measure(gun)
			ok("%s %s builds" % [kind, finish], stats["meshes"] > 0 and stats["tris"] > 0, stats)
			ok("%s %s uses the weapon shader" % [kind, finish], stats["shaded"] == stats["meshes"], stats)
			ok("%s %s carries skin %d" % [kind, finish, Finish.skin_id(finish)], stats["skin"] == Finish.skin_id(finish), stats)
			ok("%s %s stays on one surface" % [kind, finish], stats["surfaces"] == stats["meshes"], stats)
			if finish == "standard":
				baseline = stats
			else:
				ok("%s %s keeps triangle count" % [kind, finish], stats["tris"] == baseline["tris"], [baseline["tris"], stats["tris"]])
				ok("%s %s keeps mesh count" % [kind, finish], stats["meshes"] == baseline["meshes"], [baseline["meshes"], stats["meshes"]])
				ok("%s %s adds no surfaces" % [kind, finish], stats["surfaces"] == baseline["surfaces"], [baseline["surfaces"], stats["surfaces"]])
		gun.free()
	ok("every live weapon was checked", live == Weapons.ORDER.size() - 1, live)
	holder.queue_free()


func _check_switch() -> void:
	var gun := Rifle.new()
	add_child(gun)
	gun.use_saved_build = true
	var order: Array[String] = ["m4", "glock", "ak", "rpg", "combat_knife", "chainsaw", "m4"]
	var last := ""
	for kind: String in order:
		gun.preview_spec = _preview(kind, "ember_pulse")
		gun.show_kind(kind)
		var stats := _measure(gun)
		ok("switch to %s keeps Ember Pulse" % kind, stats["skin"] == 1 and stats["meshes"] > 0, stats)
		last = kind
	ok("weapon switching finished on the M4", last == "m4")
	gun.preview_spec = _preview("m4", "standard")
	gun.show_kind("m4")
	ok("switching back restores Default Tactical", _measure(gun)["skin"] == 0)
	gun.free()


func _check_persist() -> void:
	ok("M4 saves Ember Pulse", WeaponBuild.apply_finish("m4", "ember_pulse") and WeaponBuild.finish_of("m4") == "ember_pulse")
	ok("knife saves Cobalt Arc", WeaponBuild.apply_finish("combat_knife", "cobalt_arc") and WeaponBuild.finish_of("combat_knife") == "cobalt_arc")
	WeaponBuild.reload_saved()
	ok("reload keeps the M4 skin", WeaponBuild.finish_of("m4") == "ember_pulse", WeaponBuild.finish_of("m4"))
	ok("reload keeps the knife skin", WeaponBuild.finish_of("combat_knife") == "cobalt_arc", WeaponBuild.finish_of("combat_knife"))
	ok("an older save without a skin stays Default Tactical", WeaponBuild.finish_of("glock") == "standard")
	var gun := Rifle.new()
	add_child(gun)
	gun.use_saved_build = true
	gun.preview_spec = {}
	gun.show_kind("m4")
	ok("saved M4 skin reaches the model", _measure(gun)["skin"] == 1)
	gun.show_kind("combat_knife")
	ok("saved knife skin reaches the model", _measure(gun)["skin"] == 2)
	gun.free()


func _preview(kind: String, finish: String) -> Dictionary:
	if WeaponBuild.supports(kind):
		var build: Dictionary = WeaponBuild.defaults(kind)
		build["finish"] = finish
		return build
	return {"finish": finish}


func _measure(gun: Node3D) -> Dictionary:
	var meshes := 0
	var shaded := 0
	var surfaces := 0
	var tris := 0
	var skin := -1
	var skins := {}
	for piece: MeshInstance3D in gun.find_children("*", "MeshInstance3D", true, false):
		if piece.mesh == null:
			continue
		var paint := piece.material_override as ShaderMaterial
		if paint == null or paint.shader != SHADER:
			continue
		meshes += 1
		shaded += 1
		surfaces += piece.mesh.get_surface_count()
		for s in piece.mesh.get_surface_count():
			var arrays := piece.mesh.surface_get_arrays(s)
			var indices := PackedInt32Array()
			if arrays[Mesh.ARRAY_INDEX] != null:
				indices = arrays[Mesh.ARRAY_INDEX]
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			tris += indices.size() / 3 if indices.size() > 0 else verts.size() / 3
		var look: Variant = piece.get_instance_shader_parameter("skin")
		skins[int(look) if look != null else 0] = true
		skin = int(look) if look != null else 0
	if skins.size() > 1:
		skin = -2
	return {"meshes": meshes, "shaded": shaded, "surfaces": surfaces, "tris": tris, "skin": skin}
