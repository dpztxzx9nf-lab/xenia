extends Node
## Moving a base: the whole of it goes to the new place, on disk too, and until that is confirmed
## nothing about it changes.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_base_move.tscn -- --no-signin

const Facing := preload("res://tools/qa_look.gd")
const Bases := preload("res://scripts/player_bases/player_bases_manager.gd")
const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Attacks := preload("res://scripts/player_bases/base_attack.gd")
const Stations := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Zombie := preload("res://scripts/zombie.gd")

const SAVE := "user://qa_base_move.json"
const SKILL_SAVE := "user://qa_base_move_skills.json"
const BAYS := {"0": ["vault", 2], "1": ["garage", 3], "2": ["generator", 2], "4": ["turret", 1], "6": ["gunsmith", 1], "8": ["home", 3], "9": ["tower", 2], "11": ["tower", 1]}

var fails := 0
var p: Node3D
var bases: Bases
var old := Vector3.ZERO
var new := Vector3.ZERO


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


func _ready() -> void:
	Engine.max_fps = 0
	_wipe()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(12)
	bases = p.player_bases
	await _build()
	await _start_and_cancel()
	await _refused()
	await _vehicle()
	await _attacked()
	await _move()
	await _nudge()
	_disk()
	_guest()
	p.queue_free()
	await ticks(2)
	_wipe()
	Save.path = Save.DEFAULT
	SkillTrees.save_override = ""
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func stand(spot: Vector3) -> void:
	p.player.global_position = p._open_ground(Vector3(spot.x, Places.height_at(spot.x, spot.z), spot.z)) + Vector3.UP * 0.1
	p.player.velocity = Vector3.ZERO
	p._snap_footing()
	await ticks(8)


func here() -> Vector3:
	return p.zone.to_local(p.player.global_position)


## Everything about the base but where it is, with what the rig has made since left out.
func holds() -> Dictionary:
	bases.save_state()
	var told := Save.read()
	for part: String in ["at", "yaw", "rig_hardware", "rig_scrap", "rig_minutes", "stir"]:
		told.erase(part)
	return told


func _build() -> void:
	var fit: Array[Vector3] = []
	for x in range(60, 700, 30):
		for z in range(-300, 300, 30):
			var spot := Vector3(x, Places.height_at(x, z), z)
			if fit.size() < 2 and (fit.is_empty() or spot.distance_to(fit[0]) > 150.0) and bool(bases.valid_surface(spot)["ok"]):
				await stand(spot)
				if bool(bases.valid_surface(spot)["ok"]):
					fit.append(spot)
	old = fit[0]
	new = fit[1]
	await stand(old)
	ok("a base stands", bases.plant_core(old), bases.last_error)
	bases.rank = 5  # Older checks still fill every bay.
	for key: String in BAYS:
		bases._bays[key] = {"kind": BAYS[key][0], "tier": BAYS[key][1]}
	bases.walls_tier = 2
	bases.wear = {"w3": 100.0, "b4": 40.0}
	bases.stash_hardware = 321
	bases.stash_scrap = 45
	bases.rig_hardware = 12.5
	bases.rig_scrap = 3.25
	bases.clan_tag = "WOLF"
	bases.shared = true
	bases.banner = true
	bases.trim_i = 2
	bases.accent_i = 1
	bases.gate_locked = false
	bases.shut_down = true
	bases.crew = {ClanPass.uid_of("somebody else's secret of some length"): "Bo"}
	bases._raise()
	bases.save_state()
	await ticks(3)


func _start_and_cancel() -> void:
	var held := holds()
	var file := FileAccess.get_file_as_string(SAVE)
	bases.start_placing()
	ok("a base that stands can be moved", bases.placing and bases.place_words() == "MOVE BASE")
	await stand(new)
	bases.tick(true, "E", false)
	bases._show_preview()
	ok("the outline shows at the new place", bases.preview.visible)
	await Facing.about(p, "Move Your Base Here")
	ok("and the key is offered", bases.offered().contains("Move Your Base Here"), bases.offered())
	ok("the base is still where it was", bases.core_at().distance_to(old) < 0.1 and is_instance_valid(bases._root))
	bases.stop_placing()
	await ticks(2)
	ok("cancelling changes nothing", not bases.placing and holds() == held and FileAccess.get_file_as_string(SAVE) == file and bases.core_at().distance_to(old) < 0.1)


func _refused() -> void:
	var held := holds()
	bases.placing = true
	var station: Vector3 = Vector3.INF
	for x in range(-800, 800, 10):
		for z in range(-800, 800, 10):
			if not station.is_finite() and Stations.stairs_near(Vector3(x, Places.height_at(x, z), z), 20.0) >= 0:
				station = Vector3(x, Places.height_at(x, z), z)
	bases.placing = false
	ok("a pod station keeps its distance", station.is_finite() and not bases.move_core(station), [station, bases.last_error])
	ok("so does the open sea", not bases.move_core(Vector3(0, -2, 4000)), bases.last_error)
	ok("a refused move leaves the base alone", bases.core_at().distance_to(old) < 0.1 and holds() == held)


func _vehicle() -> void:
	var craft: Node3D = p.buggies.values()[0]
	var was := craft.global_transform
	await stand(new)
	craft.global_position = p.zone.to_global(new + Vector3(6, 0.6, 0))
	await ticks(3)
	ok("a base does not come down on a parked vehicle", not bases.move_core(new) and bases.last_error.contains("vehicle"), bases.last_error)
	craft.global_transform = was
	# One in the garage of the old place.
	await stand(old + Vector3(0, 0, 18).rotated(Vector3.UP, bases._yaw))
	craft.global_position = p.zone.to_global(bases._garage_pad() + Vector3.UP * 0.5)
	craft.velocity = Vector3.ZERO
	craft.settle()
	await ticks(90)
	ok("a vehicle is parked in the garage", bases._vehicle_on_pad(bases._garage_pad()) == craft and craft.is_parked(), p.zone.to_local(craft.global_position).y - bases._garage_pad().y)


func _attacked() -> void:
	await stand(new)
	var held := holds()
	var attacks: Attacks = bases.watch.attacks
	attacks.rows[0] = Attacks._row(0, 0.0, 60.0)
	attacks.rows[0]["due"] = [[Zombie.Kind.WALKER, 0.0]]
	bases.watch._hear(attacks.pack())
	ok("nothing moves while infected come for it", not bases.move_core(new) and bases.last_error.contains("infected"), bases.last_error)
	bases.start_placing()
	ok("or is even begun", not bases.placing)
	ok("and the base is untouched", bases.core_at().distance_to(old) < 0.1 and holds() == held)
	attacks.rows.clear()
	bases.watch._hear([])


func _move() -> void:
	await stand(new)
	var held := holds()
	var rig := bases.rig_hardware
	var rows: Attacks = bases.watch.attacks
	rows.draw.groups.append({"whose": 0, "pack": 1, "cause": 0, "n": 3, "took": 3, "gap": 200.0, "side": 0.0, "lost": 0.0})
	var cash := int(p.trading.hardware)
	var roaming: Node3D = p.raise_held(new + Vector3(4, 0.1, 5), Zombie.Kind.WALKER, 0)
	bases.start_placing()
	bases.tick(true, "E", true)
	Input.action_press("interact")
	for i in 90:
		await get_tree().process_frame
		bases.tick(true, "E", false)
		if not bases.placing:
			break
	Input.action_release("interact")
	ok("holding the key moves it", not bases.placing and bases.core_at().distance_to(new) < 1.0, [bases.core_at(), new, bases.last_error])
	ok("with everything it holds", holds() == held)
	ok("and what the rig has made", bases.rig_hardware >= rig and rig > 0.0)
	ok("for nothing", int(p.trading.hardware) == cash)
	await ticks(20)
	ok("nothing solid is left at the old place", bases.find_children("Compound*", "", false, false).size() == 1 and bases._root.position.distance_to(bases.core_at()) < 0.01)
	ok("it faces where its owner looked", absf(angle_difference(bases._yaw, p.player.look_yaw)) < 0.1)
	var off := bases._off(p.player, bases.core_at(), bases._yaw)
	ok("its owner stands beside the core, on the ground", Vector2(off.x, off.z).length() > 1.5 and Vector2(off.x, off.z).length() < 6.0 and absf(off.y) < 1.5, off)
	ok("the bed came along", bases.walls_in(bases.bunk_spot()) and bases.bunk_spot().distance_to(old) > 100.0, bases.bunk_spot() - bases.core_at())
	ok("infected who roamed here are outside", not is_instance_valid(roaming) or not bases.walls_in(p.zone.to_local(roaming.global_position)))
	ok("those on their way to the old place turn back", rows.draw.coming(0) == 0)
	if is_instance_valid(roaming):
		p._zombies.erase(roaming.arena_id)
		roaming.free()
	await stand(old + Vector3(0, 0, 18))
	await ticks(90)
	var craft: Node3D = p.buggies.values()[0]
	var spot: Vector3 = p.zone.to_local(craft.global_position)
	ok("the vehicle still stands where the garage was, on the ground", Vector2(spot.x - old.x, spot.z - old.z).length() < 14.0 and absf(spot.y - Places.height_at(spot.x, spot.z)) < 0.15, spot.y - Places.height_at(spot.x, spot.z))


func _nudge() -> void:
	var was := bases.core_at()
	var held := holds()
	await stand(was + Vector3(4.5, 0, 0).rotated(Vector3.UP, bases._yaw))
	p.player.look_yaw += 0.5
	ok("it can move by a few steps, into its own old walls", bases.move_core(), bases.last_error)
	ok("and is whole", holds() == held and bases.core_at().distance_to(was) > 2.0)
	await ticks(20)
	var off := bases._off(p.player, bases.core_at(), bases._yaw)
	ok("its owner is not stuck in it", not bases._hits_solid(off) and absf(off.y) < 1.5, off)


func _disk() -> void:
	var at := bases.core_at()
	var yaw := bases._yaw
	var held := holds()
	bases._bays = {}
	bases.stash_hardware = 0
	bases.crew = {}
	bases.load_state()
	ok("the game finds it at the new place next time", bases.core_at().distance_to(at) < 0.05 and absf(bases._yaw - yaw) < 0.001 and holds() == held)


## A friend's base moves in this game too.
func _guest() -> void:
	var row := bases.pack()
	row["uid"] = ClanPass.uid_of("a friend's secret that is long enough")
	row["owner"] = "Ann"
	row["at"] = WorldNet.pack_vec3(bases.core_at() + Vector3(80, 0, 0))
	bases._follow_guest(7, Bases.Rules.clean(row))
	# Without a frame between: this game is on its own, and would forget them.
	var guest: Node3D = bases.guests[7]
	ok("a friend's base stands", guest._planted and guest._root != null)
	var to := bases.core_at() + Vector3(0, 0, 90)
	row["at"] = WorldNet.pack_vec3(to)
	bases._follow_guest(7, Bases.Rules.clean(row))
	ok("and stands elsewhere once they have moved it", guest._root.position.distance_to(to) < 0.1)
	ok("a base cannot move onto theirs", not bases.move_core(to + Vector3(10, 0, 0)) and bases.last_error.contains("Ann"), bases.last_error)
	ok("with its ladders", not guest._ladders.is_empty())
	guest.stand(false)
	ok("nothing to climb is left when it goes out of sight", guest._ladders.is_empty())
	bases._forget_guest(7)
