extends Node
## The Gunsmith's inspect view: orbit, weapon switching, live skins, the exploded view with its
## callouts, the numbers panel, and closing it again.
## godot --headless --path godot res://tools/qa_gunsmith_inspect.tscn -- --no-signin --weapon-build-qa

const STUDIO := preload("res://scenes/gunsmith.tscn")
const Finish := preload("res://scripts/weapon_finish.gd")
const SHADER := preload("res://shaders/weapon.gdshader")
const SKINS: Array[String] = ["standard", "ember_pulse", "cobalt_arc", "verdant_volt"]
const STEP := 1.0 / 60.0

var fails := 0
var studio: Node3D


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func _ready() -> void:
	if "--weapon-build-qa" not in OS.get_cmdline_user_args():
		print("FAIL run this with --weapon-build-qa, so that it leaves the real builds alone")
		get_tree().quit(1)
		return
	_wipe()
	# The first visit fills the shared mesh and shader caches, so leaks are counted from the second.
	await _open()
	await _close()
	var before := _counts()
	await _open()
	_check_open()
	_check_orbit()
	_check_cycle()
	_check_locks()
	_check_skins()
	_check_drafts()
	_check_tiles()
	_check_explode()
	_check_arsenal()
	await _close()
	var after := _counts()
	ok("closing leaves no orphan nodes", after[0] <= before[0], [before[0], after[0]])
	ok("closing leaves no nodes in the tree", after[1] <= before[1], [before[1], after[1]])
	_wipe()
	Boot.map_open = false
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _wipe() -> void:
	WeaponBuild.reload_saved()
	WeaponBuild.bench = WeaponBuild.PRIMARY
	for kind in WeaponBuild.weapons():
		for category: String in WeaponBuild.slots(kind):
			WeaponBuild.apply_part(kind, category, String(WeaponBuild.defaults(kind)[category]))
	Career.use_qa_account("qa_gunsmith_inspect")
	var path := Career.save_path()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Career.reload()


func _open() -> void:
	studio = STUDIO.instantiate()
	add_child(studio)
	studio.set_process(false)  # Time is stepped by hand here.
	await get_tree().process_frame


func _close() -> void:
	studio.queue_free()
	studio = null
	for i in 3:
		await get_tree().process_frame


func _counts() -> Array[int]:
	return [int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), get_tree().get_node_count()]


func _run(seconds: float) -> void:
	for i in ceili(seconds / STEP):
		studio._process(STEP)


func _press(path: String) -> void:
	(studio.get_node("HUD/Root/" + path) as Button).pressed.emit()


func _check_open() -> void:
	ok("the studio opens on the M4", studio._kind == "m4" and studio._model.get_node_or_null("Model/Body") != null)
	ok("it has a spotlight", studio.get_node_or_null("Spotlight") is SpotLight3D)
	ok("callouts start hidden", not studio._callouts.visible and studio._callouts.shown().is_empty())
	for skin in SKINS:
		ok("%s has its own button" % skin, studio._skins.get_node_or_null(skin) is Button)
	for finish in WeaponBuild.finish_ids():
		ok("%s can still be picked" % finish, studio._skins.has_node(finish) or studio._swatches.has_node(finish))


func _check_orbit() -> void:
	_run(1.0)
	studio._dragging = true
	var from: Vector3 = studio._camera.position
	var sides := {}
	var drag := InputEventMouseMotion.new()
	drag.relative = Vector2(-20.0, 0.0)
	for i in ceili(TAU / 0.14):
		studio._input(drag)
		_run(STEP)
		sides[int(fposmod(studio._yaw, TAU) / (TAU / 8.0))] = true
	studio._dragging = false
	_run(1.0)
	ok("a drag turns all the way round", sides.size() == 8, sides.keys())
	ok("and comes back to where it began", from.distance_to(studio._camera.position) < 0.15, from.distance_to(studio._camera.position))
	ok("the turn settles where it was dragged", is_equal_approx(snappedf(studio._yaw, 0.001), snappedf(studio._yaw_goal, 0.001)))
	var far: float = studio._camera.position.distance_to(studio._look)
	studio._zoom_goal = studio.ZOOM_MAX
	_run(1.0)
	ok("zooming in comes closer", studio._camera.position.distance_to(studio._look) < far * 0.5)
	studio._reset_view()


func _check_cycle() -> void:
	var list := WeaponBuild.weapons()
	var seen: Array[String] = []
	for i in list.size():
		_press("Bar/NextWeapon")
		_run(STEP)
		seen.append(studio._kind)
		var gun := Weapons.spec(studio._kind)
		var values: Dictionary = studio._stat_rows
		if (values["RANGE"][0] as Label).text != "%d M" % roundi(Rounds.reach(studio._kind) if Rounds.shoots(studio._kind) else float(gun["range"])) or (values["MAGAZINE"][0] as Label).text != str(gun["mag"]):
			ok("%s shows its own numbers" % studio._kind, false)
	seen.sort()
	list.sort()
	ok("next goes through all %d weapons" % list.size(), seen == list and studio._kind == "m4", studio._kind)
	_press("Bar/PrevWeapon")
	ok("previous goes back the other way", studio._kind == WeaponBuild.weapons()[posmod(WeaponBuild.weapons().find("m4") - 1, list.size())], studio._kind)
	_press("Bar/NextWeapon")
	ok("the M4's fire rate is the game's", (studio._stat_rows["FIRE RATE"][0] as Label).text == "%d RPM" % roundi(Weapons.spec("m4")["rpm"]))


func _check_locks() -> void:
	(studio._skins.get_node("ember_pulse") as Button).pressed.emit()
	ok("a locked skin is shown on the weapon", _skins_worn() == [1], _skins_worn())
	ok("a locked skin is not saved", WeaponBuild.finish_of("m4") == "standard" and not WeaponBuild.unsaved())
	studio._step_weapon(1)
	studio._step_weapon(-1)
	ok("the look at it ends with the weapon", _skins_worn() == [0], _skins_worn())
	for i in 100:
		Career.note_kill("m4", false)


func _check_skins() -> void:
	for skin: String in ["ember_pulse", "cobalt_arc", "verdant_volt", "standard"]:
		(studio._skins.get_node(skin) as Button).pressed.emit()
		_run(STEP)
		ok("%s is worn at once" % skin, _skins_worn() == [Finish.skin_id(skin)], _skins_worn())
		ok("%s is saved at once" % skin, WeaponBuild.finish_of("m4") == skin and not WeaponBuild.unsaved(), WeaponBuild.finish_of("m4"))
		WeaponBuild.reload_saved()
		ok("%s is in the saved file" % skin, WeaponBuild.finish_of("m4") == skin, WeaponBuild.finish_of("m4"))


## A skin saves itself alone. Other changes wait for the save button.
func _check_drafts() -> void:
	studio._select_category("muzzle")
	studio._pick_part("suppressor")
	(studio._skins.get_node("ember_pulse") as Button).pressed.emit()
	ok("equipping a skin keeps an unsaved part on the bench", WeaponBuild.working("m4")["muzzle"] == "suppressor" and WeaponBuild.unsaved("m4"))
	ok("and does not save that part", WeaponBuild.part_id("m4", "muzzle") == "flash_hider" and WeaponBuild.finish_of("m4") == "ember_pulse")
	studio._save()
	ok("the save button saves both", WeaponBuild.part_id("m4", "muzzle") == "suppressor" and WeaponBuild.finish_of("m4") == "ember_pulse")
	studio._pick_part("flash_hider")
	studio._save()


## Every place of every weapon has a tile with a line to it, and a shelf with all its parts.
func _check_tiles() -> void:
	var short: Array[String] = []
	var astray: Array[String] = []
	for kind in WeaponBuild.weapons():
		studio._show_weapon(kind)
		_run(0.1)
		for category: String in WeaponBuild.slots(kind):
			if category == "finish":
				continue
			if studio._slots.tile(category) == null or not studio._middle().has_point(studio._slots._places[category]["spot"]):
				astray.append("%s %s" % [kind, category])
			studio._select_category(category)
			if studio._shelf.cards().size() != WeaponBuild.parts(kind, category).size() or studio._shelf.card(String(WeaponBuild.working(kind)[category])) == null:
				short.append("%s %s" % [kind, category])
			studio._close_shelf()
	ok("every place has a tile and a spot on the weapon", astray.is_empty(), astray)
	ok("its shelf holds every part that fits", short.is_empty(), short)
	studio._show_weapon("m4")
	studio._select_category("muzzle")
	var kick := (studio._stat_rows["KICK"][0] as Label).text
	studio._shelf.looked.emit("brake")
	ok("looking at a part shows what it would change", (studio._stat_rows["KICK"][0] as Label).text != kick)
	studio._shelf.looked.emit("")
	ok("and looking away puts the numbers back", (studio._stat_rows["KICK"][0] as Label).text == kick)
	studio._select_category("muzzle")
	ok("the same tile again puts the shelf away", not studio._shelf.visible)


func _check_explode() -> void:
	_run(1.0)
	var home := _places()
	_press("Bar/Explode")
	_run(STEP * 8)
	var part_way: float = studio._explode.amount()
	ok("the pieces ease apart", part_way > 0.0 and part_way < 0.5, part_way)
	_run(1.5)
	ok("the pieces are apart", studio._explode.progress == 1.0 and _moved(home) >= 5, _moved(home))
	ok("the pieces keep the skin", _skins_worn() == [1], _skins_worn())
	var names: Dictionary = studio._callouts.shown()
	ok("the callouts name the pieces", studio._callouts.visible and names.has_all(["stock", "receiver", "mag", "front", "muzzle"]), names)
	ok("every line ends on its piece", _loose_ends() == 0, _loose_ends())
	ok("every callout is in the open part of the screen", _astray() == 0, _astray())
	ok("no two callouts overlap", _overlaps() == 0, _overlaps())
	_press("Bar/Explode")
	_run(1.5)
	ok("it is back together", studio._explode.progress == 0.0)
	ok("every offset is exactly zero", _moved(home) == 0 and _places() == home)
	ok("the callouts are hidden", not studio._callouts.visible and studio._callouts.shown().is_empty())
	var whole := true
	for mesh: MeshInstance3D in studio._explode._whole:
		whole = whole and mesh.visible
	for piece: MeshInstance3D in studio._explode._pieces:
		whole = whole and not piece.visible
	ok("the uncut model is back", whole)


func _check_arsenal() -> void:
	for kind in WeaponBuild.weapons():
		studio._show_weapon(kind)
		_run(0.1)
		var home := _places()
		studio._toggle_explode()
		_run(1.2)
		var names: Dictionary = studio._callouts.shown()
		ok("%s comes apart with names" % kind, _moved(home) >= 2 and names.size() >= 3 and _overlaps() == 0 and _astray() == 0, [names.values(), _overlaps(), _astray()])
		studio._toggle_explode()
		_run(1.2)
		ok("%s goes back exactly" % kind, _places() == home and not studio._callouts.visible)


## Where every piece that moves is now.
func _places() -> Dictionary:
	var made := {}
	for mover: Array in studio._explode._movers:
		if not String(mover[0].name).ends_with("Piece"):
			made[mover[0]] = (mover[0] as Node3D).position
		elif (mover[0] as Node3D).position != Vector3.ZERO:
			made[mover[0]] = (mover[0] as Node3D).position
	return made


func _moved(home: Dictionary) -> int:
	var count := 0
	var now := _places()
	for node: Node3D in now:
		if now[node] != home.get(node, Vector3.ZERO):
			count += 1
	return count


func _loose_ends() -> int:
	var count := 0
	for row: Array in studio._callouts._rows.values():
		var points: PackedVector3Array = (row[1] as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		count += int(row[3] not in points)
	return count


## Labels that are off the screen or under a panel, which they would be if the camera's view of
## the pieces were wrong.
func _astray() -> int:
	var count := 0
	for row: Array in studio._callouts._rows.values():
		var label := row[0] as Label
		var end: Vector2 = studio._callouts._ends[String(label.name)][1] if label.visible else studio._callouts.area.get_center()
		count += int(not studio._callouts.area.encloses(Rect2(label.position, label.size)) or not studio._callouts.area.grow(40.0).has_point(end))
	return count


func _overlaps() -> int:
	var boxes: Array[Rect2] = []
	for row: Array in studio._callouts._rows.values():
		if (row[0] as Label).visible:
			boxes.append(Rect2((row[0] as Label).position, (row[0] as Label).get_combined_minimum_size()))
	var count := 0
	for i in boxes.size():
		for j in i:
			count += int(boxes[i].intersects(boxes[j]))
	return count


func _skins_worn() -> Array:
	var seen := {}
	for mesh: MeshInstance3D in studio._model.find_children("*", "MeshInstance3D", true, false):
		var paint := mesh.material_override as ShaderMaterial
		if mesh.is_visible_in_tree() and paint and paint.shader == SHADER:
			var look: Variant = mesh.get_instance_shader_parameter("skin")
			seen[int(look) if look != null else 0] = true
	return seen.keys()
