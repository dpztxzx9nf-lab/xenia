extends Node
## Drop-anywhere Base Core, modular bay snapping, tier upgrades, clan sharing,
## hidden map, and persistence.
## godot --headless --path godot res://tools/qa_player_bases.tscn -- --no-signin

const Bases := preload("res://scripts/player_bases/player_bases_manager.gd")
const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

const SAVE := "user://qa_player_bases.json"
const SKILL_SAVE := "user://qa_player_bases_skills.json"

var fails := 0
var p: Node3D
var bases: Bases


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _wipe() -> void:
	Save.path = SAVE
	SkillTrees.save_override = SKILL_SAVE
	for path: String in [SAVE, SKILL_SAVE]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var folder := DirAccess.open("user://")
	if folder:
		for name: String in folder.get_files():
			if name.begins_with("qa_player_bases.json.bad-"):
				DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + name))


func _ready() -> void:
	Engine.max_fps = 0
	_wipe()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(12)
	bases = p.player_bases
	ok("player bases boot into the open world", bases != null)
	ok("compounds stay off the public tunnel map", bases != null and not bases.on_tunnel_map() and bases.markers().is_empty())
	_check_surface()
	await _check_plant()
	await _check_look()
	_check_bays()
	_check_tiers()
	_check_clan()
	_check_persist()
	_check_customize()
	if p:
		p.queue_free()
	await ticks(2)
	_wipe()
	Save.path = Save.DEFAULT
	SkillTrees.save_override = ""
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _surface_spot() -> Vector3:
	var guesses: Array[Vector3] = [
		Places.stand([&"camp", 48.0, 36.0]),
		Places.stand([&"main_street", 70.0, 55.0]),
		Places.stand([&"timber_lodge", 40.0, 30.0]),
		Vector3(90.0, Places.height_at(90.0, 70.0), 70.0),
		Vector3(120.0, Places.height_at(120.0, -40.0), -40.0),
	]
	for spot in guesses:
		if bool(bases.valid_surface(spot)["ok"]):
			return spot
	return guesses[0]


func _check_surface() -> void:
	var wet := Vector3(0.0, -2.0, 4000.0)
	wet.y = Places.height_at(wet.x, wet.z)
	var dry := _surface_spot()
	ok("a dry inland pad is valid surface", bool(bases.valid_surface(dry)["ok"]), [dry, bases.valid_surface(dry)])
	var under: Vector3 = p.vaults.wake_spot(0)
	var under_check: Dictionary = bases.valid_surface(under)
	ok("tunnel floors refuse a Base Core", not bool(under_check["ok"]), under_check)
	if wet.y < Catalog.SEA_CLEAR:
		ok("open water refuses a Base Core", not bool(bases.valid_surface(wet)["ok"]), wet)
	else:
		ok("sea-level rule is armed", Catalog.SEA_CLEAR > 0.0)


func _check_plant() -> void:
	var spot := _surface_spot()
	p.player.global_position = p._open_ground(spot)
	p.player.velocity = Vector3.ZERO
	p._snap_footing()
	await ticks(6)
	ok("no compound before planting", not bases.planted())
	ok("planting on valid surface raises a Base Core", bases.plant_core(spot) and bases.planted(), bases.last_error)
	bases.rank = 5  # Older checks still fill every bay.
	ok("a second core is refused", not bases.plant_core(spot + Vector3(60, 0, 0)))
	ok("the core sits on the chosen pad", Vector2(bases.core_at().x, bases.core_at().z).distance_to(Vector2(spot.x, spot.z)) < 1.5, [bases.core_at(), spot])
	ok("the compound mesh is in the world", bases.get_node_or_null("Compound") != null)
	ok("the core is a physical solid", bases.find_children("*", "StaticBody3D", true, false).size() >= 2)


## A place is refused for what stands in it, and a base on a slope stands on that slope.
func _check_look() -> void:
	var roads: WorldRoadSplines = Places.field().roads
	var at := bases.core_at()
	bases._planted = false
	bases._raise()
	await ticks(3)
	var k := 0
	for i in roads.px.size():
		if Vector2(roads.px[i], roads.pz[i]).distance_to(Vector2(at.x, at.z)) < Vector2(roads.px[k], roads.pz[k]).distance_to(Vector2(at.x, at.z)):
			k = i
	var beside := Vector3(roads.px[k], roads.py[k], roads.pz[k]) + roads.side(k) * (roads.half[k] + 9.0)
	ok("walls that would cross a road are refused", bases._measure_site(beside, 0.0).contains("road"), bases._measure_site(beside, 0.0))
	var hut := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(4, 3, 4)
	hut.add_child(shape)
	p.zone.add_child(hut)
	hut.position = at + Vector3(9, 1.5, 0)
	await ticks(3)
	ok("a building inside the walls is refused", bases._measure_site(at, 0.0) != "", bases._measure_site(at, 0.0))
	hut.free()
	await ticks(3)
	ok("and the same place is free without it", bases._measure_site(at, 0.0) == "", bases._measure_site(at, 0.0))
	bases._planted = true
	bases._at = at
	# On a slope, from land that has one.
	var slope := Vector3.INF
	for x in range(-600, 600, 40):
		for z in range(-700, 700, 40):
			var spot := Vector3(x, Places.height_at(x, z), z)
			if spot.y > 3.0 and slope == Vector3.INF and bases._slope(x, z) > 0.45 and bases._measure_site(spot, 0.0) == "":
				slope = spot
	ok("there is a slope that a base fits on", slope.is_finite())
	if slope.is_finite():
		bases._at = slope
		bases.walls_tier = 1
		bases._raise()
		var sunk := 0
		for i in Catalog.BAYS:
			var pad := bases.bay_spot(i)
			sunk += 1 if pad.y < Places.height_at(pad.x, pad.z) - 0.05 or pad.y > Places.height_at(pad.x, pad.z) + 1.8 else 0
		ok("every pad stands on the ground there", sunk == 0, sunk)
		var gate: Node3D = bases._root.get_node(^"Perimeter/Gate")
		var shut := (gate.get_node(^"Right") as Node3D).position.x
		bases.gate_locked = false
		bases._raise()
		await get_tree().create_timer(1.0).timeout
		ok("an open gate stands open", (bases._root.get_node(^"Perimeter/Gate/Right") as Node3D).position.x > shut + 1.5, shut)
		bases.gate_locked = true
	var tile := WorldTile.new(0, floori(-520.0 / 96.0), floori(-300.0 / 96.0))
	tile.measure(Places.field(), false, true)
	var trees := func(it: WorldTile) -> int: return it.props.get(&"pine", []).size() + it.props.get(&"oak", []).size()
	var bare := WorldTile.new(0, tile.ix, tile.iz)
	bare.bare = [[tile.middle_x, tile.middle_z, Catalog.COMPOUND, 0.4]]
	bare.measure(Places.field(), false, true)
	ok("no tree stands inside the walls", trees.call(bare) < trees.call(tile), [trees.call(tile), trees.call(bare)])
	bases._at = at
	bases.walls_tier = 0
	bases._raise()


func _fund() -> void:
	if p.trading:
		p.trading.add_hardware(4000, "QA")
		p.trading.add_scrap(800, "QA")


func _check_bays() -> void:
	_fund()
	ok("walls snap to the compound ring", bases.place_or_upgrade("walls", -1) and bases.walls_tier == 1, bases.last_error)
	var gen_bay := bases.snap_bay_for("generator")
	ok("a free bay is offered for the generator", gen_bay >= 0, gen_bay)
	ok("the generator snaps into that bay", bases.place_or_upgrade("generator", gen_bay) and String(bases.bay_of(gen_bay).get("kind", "")) == "generator", bases.last_error)
	ok("the same station cannot take a second bay", not bases.place_or_upgrade("generator", bases.snap_bay_for("turret")))
	var turret_bay := bases.snap_bay_for("turret")
	ok("the turret nest snaps to its own bay", bases.place_or_upgrade("turret", turret_bay), bases.last_error)
	ok("gunsmith, vault and garage each take a bay",
		bases.place_or_upgrade("gunsmith", bases.snap_bay_for("gunsmith"))
		and bases.place_or_upgrade("vault", bases.snap_bay_for("vault"))
		and bases.place_or_upgrade("garage", bases.snap_bay_for("garage")),
		bases.last_error)
	ok("taken bays keep their station", String(bases.bay_of(gen_bay).get("kind", "")) == "generator")
	ok("the rig powers the compound", bases.powered())
	ok("a turret nest reports damage and range", bases.turret_damage() > 0.0 and bases.turret_range() > 0.0, [bases.turret_damage(), bases.turret_range()])


func _check_tiers() -> void:
	_fund()
	var gen_bay := bases.snap_bay_for("generator")
	ok("generator tiers up in the same bay", bases.place_or_upgrade("generator", gen_bay) and bases.tier_of("generator") == 2, [bases.tier_of("generator"), bases.last_error])
	ok("walls tier up on the ring", bases.place_or_upgrade("walls", -1) and bases.walls_tier == 2, bases.walls_tier)
	ok("tier 2 walls have more HP than tier 1", bases.wall_hp() > Catalog.tier_stat("walls", "hp", 1), bases.wall_hp())
	ok("gate lock toggles", bases.gate_locked)
	bases.toggle_gate()
	ok("the locking gate can open", not bases.gate_locked)


func _check_clan() -> void:
	bases.set_clan("WOLF")
	bases.shared = false
	bases.use_qa_player("local", "")
	ok("the owner can build, stash, and respawn", bool(bases.permissions_for("local", "")["build"]) and bases.has_bunk())
	var stranger: Dictionary = bases.permissions_for("raider", "FOX")
	ok("a stranger has no compound rights", not bool(stranger["build"]) and not bool(stranger["storage"]) and not bool(stranger["respawn"]), stranger)
	bases.toggle_share()
	var mate: Dictionary = bases.permissions_for("mate", "WOLF")
	ok("a clanmate shares build, storage, turret and bunk", bool(mate["build"]) and bool(mate["storage"]) and bool(mate["turret"]) and bool(mate["respawn"]), mate)
	bases.use_qa_player("mate", "WOLF")
	ok("shared clan permission lets a mate build", bases.can_build())
	bases.use_qa_player("local", "WOLF")


func _check_persist() -> void:
	bases.stash_hardware = 75
	bases.stash_scrap = 22
	bases.banner = true
	bases.save_state()
	ok("the save file is written", FileAccess.file_exists(SAVE))
	var before_bays := bases._bays.duplicate(true)
	var before_at := bases.core_at()
	var before_walls := bases.walls_tier
	bases._planted = false
	bases._bays.clear()
	bases.walls_tier = 0
	bases.stash_hardware = 0
	bases.load_state()
	ok("layout restores the core pad", bases.planted() and bases.core_at().distance_to(before_at) < 0.05, [bases.core_at(), before_at])
	ok("layout restores walls and bays", bases.walls_tier == before_walls and bases._bays.size() == before_bays.size(), [bases.walls_tier, bases._bays])
	ok("vault stash survives the round trip", bases.stash_hardware == 75 and bases.stash_scrap == 22, [bases.stash_hardware, bases.stash_scrap])
	ok("clan share survives the round trip", bases.clan_tag == "WOLF" and bases.shared and bases.banner)
	_check_unreadable()


## A torn file is moved aside. The next save must not write over those words.
func _check_unreadable() -> void:
	bases.save_state()
	var torn := "{not a base"
	var file := FileAccess.open(SAVE, FileAccess.WRITE)
	file.store_string(torn)
	file.close()
	bases.load_state()
	bases.save_state()
	var kept := ""
	var folder := DirAccess.open("user://")
	if folder:
		for name: String in folder.get_files():
			if name.begins_with("qa_player_bases.json.bad-"):
				kept = name
	ok("a save that cannot be read is kept", kept != "" and FileAccess.get_file_as_string("user://" + kept) == torn, kept)
	ok("and the torn words are not written back", not FileAccess.file_exists(SAVE) or FileAccess.get_file_as_string(SAVE) != torn)
	if kept != "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + kept))
	bases.load_state()


func _check_customize() -> void:
	var trim := bases.trim_i
	bases.cycle_trim()
	ok("trim color cycles", bases.trim_i != trim or Catalog.TRIM.size() == 1)
	var accent := bases.accent_i
	bases.cycle_accent()
	ok("accent light cycles", bases.accent_i != accent or Catalog.ACCENT.size() == 1)
	ok("GL Compatibility stays on", ProjectSettings.get_setting("rendering/renderer/rendering_method") == "gl_compatibility")
