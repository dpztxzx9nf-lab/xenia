extends "res://tools/qa_open_world.gd"
## Highway POI interactives: a searched wreck pops its lids and drops its cue, a running
## generator hums into WorldStimuli, and a stash locker keeps its door open once used.
## godot --headless --path godot res://tools/qa_poi_interactives.tscn -- --no-signin

const Wrecks := preload("res://scripts/world_gen/searchable_wrecks.gd")
const Gens := preload("res://scripts/world_gen/poi_generators.gd")
const MeshKit := preload("res://scripts/world_gen/poi_generator_mesh.gd")
const Roadside := preload("res://scripts/world_gen/world_roadside.gd")

var wrecks: Wrecks


func _ready() -> void:
	Engine.max_fps = 0
	seed(9)
	WorldStimuli.reset()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	wrecks = p.wrecks
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(24)
	await _check_wreck()
	await _check_generator()
	await _check_locker()
	_check_roadside()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func visit_wreck(wreck: Dictionary, off := 1.7) -> void:
	put(wreck["spot"] + Basis(Vector3.UP, wreck["yaw"]) * Vector3(0, 0.1, off))
	for i in 90:
		if wreck["grounded"]:
			break
		await get_tree().physics_frame
	if wreck["grounded"]:
		p.player.global_position = wrecks.to_global(wreck["node"].transform * Vector3(0, 0.08, off))
		p.player.velocity = Vector3.ZERO
		p._snap_footing()
	face(wrecks.global_basis * Basis(Vector3.UP, wreck["yaw"]) * Vector3.FORWARD)
	await ticks(12)
	await get_tree().process_frame


func _check_wreck() -> void:
	ok("PLAY raises searchable wrecks", wrecks != null and wrecks.wrecks.size() > 0, wrecks.wrecks.size() if wrecks else 0)
	if wrecks == null or wrecks.wrecks.is_empty():
		return
	var wreck: Dictionary = wrecks.wrecks[0]
	await visit_wreck(wreck)
	ok("an unsearched wreck finds its floor", wreck["grounded"] and wreck["node"].visible)
	ok("and still looks wrecked before it is searched", wreck["hood"].rotation.x < deg_to_rad(-20.0), rad_to_deg(wreck["hood"].rotation.x))
	ok("and shows a live cue while it still holds supplies", wrecks.cue_lit(wreck) or wreck["steam"].visible, [wrecks.cue_lit(wreck), wreck["steam"].visible])
	await turn_to(wreck["node"])
	ok("the prompt uses the shared [E] Search Wreck line", wrecks.offered().begins_with("[") and wrecks.offered().ends_with("] Search Wreck"), wrecks.offered())
	wreck["find"] = Wrecks.Find.AMMO
	p.player.equip_weapon("m4")
	p.player._ammo["m4"]["reserve"] = 20
	ok("searching awards ammo", wrecks.search(wreck) and int(p.player._ammo["m4"]["reserve"]) > 20, p.player._ammo["m4"])
	await get_tree().create_timer(0.4).timeout
	ok("the hood and trunk pop open once looted", wrecks.lids_open(wreck), [rad_to_deg(wreck["hood"].rotation.x), rad_to_deg(wreck["trunk"].rotation.x)])
	ok("and the unsearched cue shuts off", not wrecks.cue_lit(wreck) and not wreck["steam"].visible and not wreck["spark"].visible)
	wrecks._refill(wreck)
	wreck["find"] = Wrecks.Find.MEDKIT
	var bag_before := 0
	if p.survival and p.survival.satchel:
		bag_before = int(p.survival.satchel.bandages)
	p.player.health = 40.0
	ok("a medkit find grants a bandage or a heal", wrecks.search(wreck) and (
		(p.survival and p.survival.satchel and int(p.survival.satchel.bandages) > bag_before) or p.player.health > 40.0
	), [p.player.health, p.survival.satchel.bandages if p.survival and p.survival.satchel else -1, wrecks.hud.toasts()])
	wrecks._refill(wreck)
	wreck["find"] = Wrecks.Find.SCRAP
	var scrap_before := int(p.trading.scrap) if p.trading else 0
	ok("a scrap find pays grounded scrap", wrecks.search(wreck) and (p.trading == null or int(p.trading.scrap) > scrap_before), [scrap_before, p.trading.scrap if p.trading else "none", wrecks.hud.toasts()])
	wrecks._refill(wreck)


func _check_generator() -> void:
	ok("PLAY raises the POI generators", p.poi_gens != null and p.poi_gens.views.size() == Gens.SITES.size(), p.poi_gens.views.size() if p.poi_gens else 0)
	if p.poi_gens == null or p.poi_gens.views.is_empty():
		return
	var i := 1
	var air: Vector3 = p.poi_gens.generator_at(i)
	p.player.global_position = p._open_ground(air + Vector3(0.4, 0.12, 0.2))
	p.player.velocity = Vector3.ZERO
	await ticks(8)
	var view: Node3D = p.poi_gens.views[i]
	var body := view.get_node(^"Generator") as Node3D
	ok("the diesel set carries a flywheel", body.get_node_or_null(^"Flywheel") != null)
	ok("an idle set is silent to WorldStimuli", not p.poi_gens.humming(i) and not p.poi_gens.powered(i))
	ok("standing at the set starts it", p.poi_gens.start(i, p.poi_gens.generator_at(i)) and p.poi_gens.powered(i))
	p.poi_gens.present(0.5)
	await ticks(4)
	p.poi_gens.present(0.5)
	ok("a running set hums into WorldStimuli", p.poi_gens.humming(i), WorldStimuli._sounds.size())
	var fly := body.get_node(^"Flywheel") as Node3D
	var spun := fly.rotation.x
	p.poi_gens.present(0.2)
	ok("and the flywheel turns while it runs", not is_equal_approx(fly.rotation.x, spun) or absf(fly.rotation.x) > 0.01, fly.rotation.x)
	ok("exhaust stays visible while powered", (body.get_node(^"Exhaust/Puff0") as MeshInstance3D).visible)
	var hums := view.find_children("Hum", "AudioStreamPlayer3D", false, false)
	ok("one hum voice lives on the hub", hums.size() == 1, hums.size())
	await get_tree().create_timer(1.3).timeout
	ok("the same set shuts down by hand", p.poi_gens.stop(i, p.poi_gens.generator_at(i)) and not p.poi_gens.powered(i))
	p.poi_gens.present(0.2)
	ok("stopping hushes WorldStimuli", not p.poi_gens.humming(i))
	ok("and parks the flywheel", is_equal_approx(fly.rotation.x, 0.0) and body.position == Vector3.ZERO, [fly.rotation.x, body.position])
	ok("restarting does not add a second hum voice", p.poi_gens.start(i, p.poi_gens.generator_at(i)) and view.find_children("Hum", "AudioStreamPlayer3D", false, false).size() == 1)
	p.poi_gens.present(0.5)
	ok("the restarted set hums again", p.poi_gens.humming(i))
	MeshKit.set_motion(body, true, 1.0)


func _check_locker() -> void:
	ok("PLAY raises the stash lockers", p.stash != null and p.stash.locker_count() > 0, p.stash.locker_count() if p.stash else 0)
	if p.stash == null or p.stash.lockers.is_empty():
		return
	p.stash.stash_path = "user://qa_poi_interactives_stash.json"
	p.stash.owner_name = "qa_poi"
	p.stash.stash.clear()
	p.stash.save_stash()
	var locker: Dictionary = p.stash.lockers[0]
	var gen: int = p.poi_gens.index_of(locker["pad"]) if p.poi_gens else -1
	if gen >= 0 and not p.poi_gens.powered(gen):
		p.poi_gens.start(gen, p.poi_gens.generator_at(gen))
	p.player.global_position = p.stash.to_global(locker["spot"] + Vector3(0, 0.1, 1.4))
	p.player.velocity = Vector3.ZERO
	await ticks(10)
	ok("the fresh locker still shows its lamp", locker["lamp"] != null and locker["lamp"].visible)
	p.stash.open_locker(0)
	await get_tree().create_timer(0.5).timeout
	ok("opening swings the metal door", p.stash.ui_open() and locker["open"] and absf(locker["door"].rotation.y) > 1.0, locker["door"].rotation.y)
	p.stash.close_ui()
	await get_tree().create_timer(0.5).timeout
	ok("the door stays open after the locker is searched", p.stash.door_open(0) and locker["searched"], [locker["open"], locker["door"].rotation.y])
	ok("and the fresh-loot lamp stays off", locker["lamp"] != null and not locker["lamp"].visible)
	if FileAccess.file_exists(p.stash.stash_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p.stash.stash_path))


func _check_roadside() -> void:
	ok("roadside kinds stay rails, fences, signs and wires", Roadside.KINDS == [&"rail", &"fence", &"sign", &"wires"])
	ok("each roadside kind has a cull distance", Roadside.seen_from(&"rail") > 0.0 and Roadside.seen_from(&"fence") > 0.0 and Roadside.seen_from(&"sign") > 0.0)
	ok("roadside dressing never names a vehicle", not Roadside.roadside_kind(&"car") and not Roadside.roadside_kind(&"truck") and not Roadside.KINDS.has(&"wreck"))
	var text := FileAccess.get_file_as_string("res://scripts/world_gen/world_roadside.gd")
	ok("the roadside script adds no texture files", not text.contains(".png") and not text.contains(".jpg") and not text.contains(".webp"))
