extends Node
## A fight in Main Town stays readable: what a hit, bleeding, the cold and an empty gun do to the
## screen and to the player's own body, by day, by night and in a storm.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_fight_readability.tscn -- --no-signin
## On a real display it films instead:
## xvfb-run godot --path godot --fixed-fps 60 res://tools/qa_fight_readability.tscn -- --no-signin --shots=<folder> [--only=storm]
##
## Everything it saves goes into files of its own, which it removes again. The few files whose
## place is fixed are put back as they were.

const Places := preload("res://scripts/world_gen/live_places.gd")
const HurtEdge := preload("res://scripts/hurt_edge.gd")
const Hud := preload("res://scripts/combat_hud.gd")
const ClanBases := preload("res://scripts/world_gen/clan_bases.gd")
const RunSkills := preload("res://scripts/skill_tree/run_skill_tree.gd")
const SAVES := {
	"bases": preload("res://scripts/player_bases/player_base_save.gd"),
	"run_skills": preload("res://scripts/skill_tree/run_skill_save.gd"),
	"mods": preload("res://scripts/weapon_mods/weapon_mod_save.gd"),
	"life": preload("res://scripts/wildlife/wildlife_save.gd"),
	"cash": preload("res://scripts/world_gen/wallet_save.gd"),
	"pack": preload("res://scripts/vehicles/logistics_save.gd"),
	"kits": preload("res://scripts/survival/dropped_kit_save.gd"),
	"survival": preload("res://scripts/survival/survival_save.gd"),
	"throwables": preload("res://scripts/throwables/throwables_save.gd"),
	"vaults": preload("res://scripts/world_gen/tunnel_vaults/vault_save.gd"),
	"drains": preload("res://scripts/world_gen/storm_drains/drain_save.gd"),
}
const NAME := "qa_fight_readability"
const OLD_SKILLS := "user://qa_fight_readability_old_skills.json"
const BUILDS := "user://qa_fight_readability_builds.cfg"
const FIXED: Array[String] = ["user://world_progress.cfg", "user://world_loadout.cfg"]
const SKIES := {
	"day": [11.0, WorldWeather.State.CLEAR],
	"night": [23.5, WorldWeather.State.CLEAR],
	"storm": [15.0, WorldWeather.State.THUNDERSTORM],
	"stormnight": [23.5, WorldWeather.State.THUNDERSTORM],
}

var w: Node
var p: CharacterBody3D
var shots := ""
var only := ""
var fails := 0
var _kept: Dictionary[String, PackedByteArray] = {}


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("PASS " if good else "FAIL ", what, "  ", note)


func frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func _file(id: String) -> String:
	return "user://%s_%s.json" % [NAME, id]


func _clean_up() -> void:
	var made: Array = [OLD_SKILLS, BUILDS, "user://xenia_career_%s.json" % NAME]
	made.append_array(SAVES.keys().map(_file))
	made.append(_file("clan_bases"))
	for path: String in made:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _own_saves() -> void:
	_clean_up()
	for path in FIXED:
		if FileAccess.file_exists(path):
			_kept[path] = FileAccess.get_file_as_bytes(path)
	ClanBases.save_path = _file("clan_bases")
	Career.use_qa_account(NAME)
	WeaponBuild._path = BUILDS
	WeaponBuild._load()
	for id: String in SAVES:
		SAVES[id].path = _file(id)
	RunSkills.save_override = _file("run_skills")
	SkillTrees.save_override = OLD_SKILLS


func _leave() -> void:
	w.queue_free()
	await frames(3)
	_clean_up()
	for path in FIXED:
		if _kept.has(path):
			FileAccess.open(path, FileAccess.WRITE).store_buffer(_kept[path])
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	get_tree().quit(mini(fails, 1))


func _ready() -> void:
	if get_tree().current_scene == self:
		get_tree().root.add_child.call_deferred(get_script().new())
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	_own_saves()
	RenderingServer.render_loop_enabled = false  # Needs --fixed-fps. Only the pictures are drawn.
	Boot.player_skin = "imani"
	get_tree().change_scene_to_file("res://scenes/play.tscn")
	while get_tree().current_scene == null or get_tree().current_scene.get("_corner_map") == null:
		await get_tree().process_frame
	w = get_tree().current_scene
	p = w.player
	for view: SubViewport in w._corner_map.find_children("*", "SubViewport", true, false):
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	await frames(20)
	for i in w._packs.size():
		w._send_to_sleep(i)
		w._packs[i].rest = 9999.0
	p.global_position = w._open_ground(Places.stand([&"main_street", 8.0, -22.0]) + Vector3.UP * 0.2)
	p.velocity = Vector3.ZERO
	w._snap_footing()
	p.equip_weapon("m4")
	await frames(60)
	if shots == "":
		await _check()
		print("%s  qa_fight_readability, %d failed" % ["PASS" if fails == 0 else "FAIL", fails])
		await _leave()
		return
	for sky: String in SKIES:
		if only != "" and only != sky:
			continue
		w.zone.atmosphere.set_time_of_day(SKIES[sky][0])
		w.zone.atmosphere.climate.force_state(SKIES[sky][1], 0.0)
		for first: bool in [false, true]:
			p.camera_rig.set_first_person(first)
			await _film("%s_%s" % [sky, "first" if first else "third"], sky.begins_with("storm"))
	await _leave()


func _first(kind: Script) -> Node:
	for at: Node in w.find_children("*", "", true, false):
		if at.get_script() == kind:
			return at
	return null


func _check() -> void:
	var calm: Variant = Settings.get_value("reduced_flashes")
	Settings._current["reduced_flashes"] = false  # Only for this run; nothing is saved.
	var edge: CanvasLayer = _first(HurtEdge)
	var ahead: Vector3 = (-p.camera_rig.camera.global_basis.z).slide(Vector3.UP).normalized()
	w.survival.chill = 0.0
	p.armor = 0.0
	p.health = 100.0
	ok("nothing is drawn while nothing is wrong", edge.strength == 0.0 and not edge._rect.visible and not edge.is_processing())
	ok("the edge lies under the HUD", edge.layer < 1 and w.survival.hud._edge.layer < 1)
	var body: Array[Node] = p.humanoid._skin_root.find_children("*", "MeshInstance3D", true, false)
	var before := body.map(func(mesh: MeshInstance3D) -> Material: return mesh.material_override)
	var way := {}
	for side: String in ["ahead", "behind", "right"]:
		var off: Vector3 = {"ahead": ahead, "behind": -ahead, "right": ahead.cross(Vector3.UP)}[side]
		p.note_attacker(p.global_position + off * 2.0)
		p.take_damage(12.0)
		await frames(2)
		way[side] = edge._toward
		ok("a hit from %s shows" % side, edge.strength > 0.4 and edge._rect.visible and edge._tint == HurtEdge.RED, edge.strength)
	ok("each side of the screen answers for its own side", way["ahead"].dot(Vector2.UP) > 0.9 and way["behind"].dot(Vector2.DOWN) > 0.9 and way["right"].dot(Vector2.RIGHT) > 0.9, way)
	ok("the body keeps its own colours", body.map(func(mesh: MeshInstance3D) -> Material: return mesh.material_override) == before)
	ok("and its outline warms", body.any(func(mesh: MeshInstance3D) -> bool: return mesh.material_overlay != null))
	await frames(60)
	ok("all of it is gone within a second", edge.strength == 0.0 and not edge._rect.visible and body.all(func(mesh: MeshInstance3D) -> bool: return mesh.material_overlay == null))
	await frames(60)
	p.take_damage(8.0)
	await frames(2)
	ok("a hit from nowhere is all round", edge.strength > 0.4 and edge._toward == Vector2.ZERO)
	var open: float = edge.strength
	await frames(60)
	Settings._current["reduced_flashes"] = true
	p.take_damage(8.0)
	await frames(2)
	ok("reduced flashes softens it and leaves the body alone", edge.strength > 0.0 and edge.strength < open * 0.6 and body.all(func(mesh: MeshInstance3D) -> bool: return mesh.material_overlay == null), edge.strength)
	Settings._current["reduced_flashes"] = false
	await frames(60)
	p.armor = 50.0
	p.take_damage(12.0)
	await frames(2)
	ok("what armor stops is blue", edge.strength > 0.0 and edge._tint == HurtEdge.BLUE)
	p.armor = 0.0
	await frames(60)
	w.survival.chill = 1.0
	await frames(3)
	ok("full chill frosts the edge only", w.survival.hud.frost_alpha() > 0.3 and w.survival.hud._edge._rect.visible, w.survival.hud.frost_alpha())
	w.survival.chill = 0.0
	w.survival.bleeding = false
	await frames(60)
	ok("and it clears when warm", not w.survival.hud._edge._rect.visible)
	var hud: Control = _first(Hud)
	ok("a loaded gun asks for nothing", p.empty_gun() == "")
	p._ammo["m4"]["mag"] = 0
	await frames(2)
	ok("an empty gun asks for a reload, by its key", p.empty_gun() == "reload" and hud.visible and Hud._reload_key() == "R", Hud._reload_key())
	p._ammo["m4"]["reserve"] = 0
	ok("or says that there is no ammo", p.empty_gun() == "none")
	p._ammo["m4"] = {"mag": 0, "reserve": 90}
	p._start_reload()
	ok("and is quiet while reloading", p.empty_gun() == "")
	ok("damage reads as whole numbers", Weapons.damage_words(0.95) == "95" and Weapons.damage_words(1.9) == "190" and Weapons.damage_words(0.001) == "1")
	Settings._current["reduced_flashes"] = calm


func _film(named: String, cold: bool) -> void:
	var foes: Array = []
	var ahead: Vector3 = (-p.camera_rig.camera.global_basis.z).slide(Vector3.UP).normalized()
	var right := ahead.cross(Vector3.UP)
	for i in 4:
		var way: Vector3 = [ahead * 2.6 + right * 0.9, ahead * 6.0 - right * 1.5, ahead * 9.0 + right * 2.0, ahead * 14.0 - right * 0.4][i]
		var foe: CharacterBody3D = w._make_zombie(9000 + i, p.global_position + way, true, i % 2, false, 0, 0, atan2(way.x, way.z))
		foe.target_yaw = foe.rotation.y
		foes.append(foe)
	w.survival.chill = 1.0 if cold else 0.0
	w.survival.bleeding = false
	p.health = 100.0
	p.armor = 0.0
	await frames(50)
	await shot(named + "_calm")
	p.note_attacker(foes[0].global_position)
	p.take_damage(12.0)
	await frames(2)
	await shot(named + "_hit")
	await frames(60)
	p.note_attacker(p.global_position - ahead * 2.0 - right * 2.0)
	p.take_damage(12.0)
	await frames(2)
	await shot(named + "_behind")
	await frames(60)
	w.survival.bleeding = true
	p._ammo["m4"]["mag"] = 0
	p.hit_damage.emit(0.95, Color.WHITE)
	p.hit_damage.emit(1.90, Color("FFC23D"))
	await frames(4)
	await shot(named + "_bleed_empty")
	p._ammo["m4"]["mag"] = 30
	for foe: Node in foes:
		w._zombies.erase(int(foe.arena_id))
		foe.queue_free()
	w.survival.bleeding = false
	await frames(90)


func shot(named: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	get_tree().paused = true
	RenderingServer.render_loop_enabled = true
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(shots.path_join(named + ".jpg"), 0.92)
	RenderingServer.render_loop_enabled = false
	get_tree().paused = false
	print("shot ", named)
