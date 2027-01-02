extends "res://tools/qa_open_world.gd"
## What the weapon attachments really do, in the live world: a shot through a suppressor that a
## zombie does not hear, sound and light that go with it, a laser and a light with a switch,
## optics that aim closer and quicker, and magazines that look longer, hold more and load slower.
## godot --headless --path godot res://tools/qa_attachment_impact.tscn -- --no-signin

const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")
const Meshes := preload("res://scripts/weapon_mods/weapon_mod_meshes.gd")
const Attachments := preload("res://scripts/weapon_attachments.gd")
const RailSwitch := preload("res://scripts/weapon_mods/rail_switch.gd")
const Rifle := preload("res://scripts/rifle_mockup.gd")
const ModSave := preload("res://scripts/weapon_mods/weapon_mod_save.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const Zombie := preload("res://scripts/zombie.gd")
const FILES: Array[String] = ["user://qa_impact_mods.json", "user://qa_impact_builds.cfg", "user://xenia_career_qa_attachment_impact.json"]

var mods: Node3D


## Put one part on the gun as it is in the world, whatever was in that place before.
func _fit(kind: String, category: String, part: String) -> void:
	var left := GunParts.on(kind).filter(func(other: String) -> bool: return GunParts.place_of(other) != category)
	WeaponBuild.set_field(kind, left + [part])


func _ready() -> void:
	Engine.max_fps = 0
	_clean_up()
	Career.use_qa_account("qa_attachment_impact")
	ModSave.path = FILES[0]
	WeaponBuild._path = FILES[1]
	WeaponBuild._load()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(20)
	mods = p.get_node(^"WeaponMods")
	clear_all()
	p.get_node("Wildlife")._loose = false
	put(runway(0.0))
	p.player.equip_weapon("m4")
	await ticks(10)
	_check_radius()
	await _check_hearing()
	await _check_rail()
	await _check_optics()
	_check_magazines()
	_check_shapes()
	p.free()
	ok("the parts stay in the open world, and the switch is back on", Registry.fitted.is_empty() and RailSwitch.on)
	_clean_up()
	ok("nothing of the check is left on disk", FILES.all(func(path: String) -> bool: return not FileAccess.file_exists(path)))
	print("%s  qa_attachment_impact  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _clean_up() -> void:
	for path in FILES:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Open, level and nowhere near a camp, where shots are not heard at all.
func runway(x: float) -> Vector3:
	return Places.stand([&"airfield", x, -170.0]) + Vector3.UP * 0.15


func bare(kind := "m4") -> void:
	mods.equipped.erase(kind)
	mods.crafted.erase(kind)
	mods._show()
	_fit(kind, "muzzle", "flash_hider")
	_fit(kind, "side", "none")
	_fit(kind, "magazine", "standard")
	_fit(kind, "optic", String(WeaponBuild.defaults(kind)["optic"]))


## One real shot, and how far it carries.
func shot() -> float:
	WorldStimuli._sounds.clear()
	WorldStimuli._lures.clear()
	p.player.resupply_world_ammo()
	p.player._shoot(Weapons.spec("m4"))
	var loudest := 0.0
	for noise: WorldStimuli.Stimulus in WorldStimuli._sounds:
		if noise.kind == WorldStimuli.Kind.GUNSHOT:
			loudest = maxf(loudest, noise.radius)
	return loudest


func _check_radius() -> void:
	bare()
	var loud := shot()
	_fit("m4", "muzzle", "suppressor")
	var quiet := shot()
	mods.grant_built("m4", Registry.CAN)
	var hushed := shot()
	ok("a suppressor cuts how far a real shot carries by 60%", is_equal_approx(quiet, loud * 0.4) and loud > 50.0, [loud, quiet])
	ok("and a suppressor canister by 80%", loud > 0.0 and is_equal_approx(hushed, loud * 0.2), [loud, hushed])
	ok("the stat on the bench says the same", is_equal_approx(WeaponBuild.stimuli_scale("m4"), hushed / loud), WeaponBuild.stimuli_scale("m4"))
	ok("the flash is small", WeaponBuild.flash_scale("m4") < 0.2)


## A zombie that sees nobody, further off than the suppressed shot carries.
func _check_hearing() -> void:
	bare()
	var heard: Array[bool] = []
	for muzzle: String in ["flash_hider", "suppressor"]:
		_fit("m4", "muzzle", muzzle)
		# Nothing of the last shot may still be in the air.
		WorldStimuli._sounds.clear()
		WorldStimuli._lures.clear()
		var id: int = p._next_id
		p._next_id += 1
		p._packs[0]["left"] += 1
		var zombie: Zombie = p._make_zombie(id, p.zone.to_global(runway(42.0)), false, Zombie.Kind.WALKER, false, 0)
		zombie.notice_range = 0.1
		await ticks(20)
		WorldStimuli._sounds.clear()
		WorldStimuli._lures.clear()
		shot()
		var drawn := false
		for i in 120:
			await ticks(1)
			# A shot it hears now sends it after the shooter. A lure is the older way it set off.
			drawn = drawn or zombie._chasing or zombie._lure_left > 0.0 and zombie._lure.distance_to(p.player.global_position) < 6.0
		heard.append(drawn)
		print("     ", muzzle, ": sets off for the shot ", drawn)
		p._retire(zombie)
		p._zombies.erase(id)
	ok("a zombie 42 m off sets off for the open muzzle, and not for the suppressor", heard == ([true, false] as Array[bool]), heard)


func devices(who := "*") -> Array[Node]:
	return get_tree().get_nodes_in_group(RailSwitch.GROUP).filter(func(one: Node) -> bool: return p.player.is_ancestor_of(one) and (who == "*" or one.name == who))


func key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await ticks(2)


func _check_rail() -> void:
	bare()
	_fit("m4", "side", "laser")
	await ticks(3)
	var hip := WeaponBuild.spread_scale("m4")
	ok("a laser is on the weapon, switched on, and steadies the hip", devices("Laser").size() >= 1 and devices("Laser")[0].visible and hip < 1.0, [devices().size(), hip])
	_fit("m4", "side", "light")
	await ticks(3)
	var lamps := devices("Flashlight")
	ok("a weapon light is a real light that reaches across a dark room", lamps.size() >= 1 and lamps[0] is SpotLight3D and lamps[0].spot_range >= 25.0 and lamps[0].light_energy >= 4.0 and not lamps[0].shadow_enabled, lamps.size())
	var along: Vector3 = -(lamps[0] as SpotLight3D).global_basis.z
	ok("it shines the way the barrel points", along.dot((lamps[0].get_parent() as Node3D).global_basis.x.normalized()) > 0.99, along)
	mods.grant_built("m4", Registry.RAIL)
	await ticks(3)
	ok("the pair from the Black Market has both", devices("Laser").size() >= 1 and devices("Flashlight").size() >= 1 and is_equal_approx(WeaponBuild.spread_scale("m4"), hip))
	await key(KEY_BRACKETLEFT)
	ok("[ switches both off", not RailSwitch.on and devices().all(func(one: Node) -> bool: return not one.visible) and not Variants.lamp_lit(p.player), devices().size())
	p.player.equip_weapon("ak")
	await ticks(3)
	p.player.equip_weapon("m4")
	await ticks(3)
	ok("and they stay off through a change of weapon", devices().size() >= 2 and devices().all(func(one: Node) -> bool: return not one.visible))
	p.player.overlay_locked = true
	await key(KEY_BRACKETLEFT)
	ok("not while a menu is open", not RailSwitch.on)
	p.player.overlay_locked = false
	await key(KEY_BRACKETLEFT)
	ok("[ switches them on again, and sleepers see the light", RailSwitch.on and devices().all(func(one: Node) -> bool: return one.visible) and Variants.lamp_lit(p.player))
	await key(KEY_O)
	ok("O opens the skill tree and leaves the switch alone", RailSwitch.on and p.skill_panel.open)
	await key(KEY_O)
	bare()
	await ticks(3)
	await key(KEY_BRACKETLEFT)
	ok("with nothing on the rail the key does nothing", RailSwitch.on)


func _check_optics() -> void:
	bare()
	var factory := WeaponSights.zoom("m4")
	_fit("m4", "optic", "red_dot")
	ok("a red dot is a clean dot with a light zoom", WeaponSights.gun("m4")["mark"][0] == "dot" and WeaponSights.zoom("m4") > 1.2 and not WeaponSights.scoped("m4"), [factory, WeaponSights.zoom("m4")])
	_fit("m4", "optic", "scope")
	var slow := WeaponSights.raise_time("m4")
	mods.grant_built("m4", Registry.ACOG)
	var sight := WeaponSights.gun("m4")
	ok("an ACOG zooms 3.5 times through a lit horseshoe", is_equal_approx(WeaponSights.zoom("m4"), 3.5) and sight["scope"] == "horseshoe" and WeaponSights.SCOPES.has(sight["scope"]), WeaponSights.zoom("m4"))
	ok("and comes up faster than the long scope", WeaponSights.raise_time("m4") < slow, [WeaponSights.raise_time("m4"), slow])
	var fov := WeaponSights.zoomed(75.0, WeaponSights.zoom("m4"))
	ok("the view narrows to match", fov > 20.0 and fov < 28.0, fov)
	# Through the player's own eye. The scope only magnifies there.
	p.player.camera_rig.set_first_person(true)
	await ticks(40)
	var wide: float = p.player.camera_rig.camera.fov
	Input.action_press("weapon_aim")
	await ticks(90)
	var near: float = p.player.camera_rig.camera.fov
	ok("aiming in first person looks through it, that much closer", p.player.camera_rig._view_preview.in_scope() and absf(near - WeaponSights.zoomed(wide, 3.5)) < 1.5, [wide, near])
	Input.action_release("weapon_aim")
	await ticks(40)
	ok("and letting go gives the wide view back", absf(p.player.camera_rig.camera.fov - wide) < 1.0, p.player.camera_rig.camera.fov)
	ok("shots go where it points", WeaponSights.spread_scale("m4", 1.0) == 0.0)


func _check_magazines() -> void:
	bare()
	var base := int(Weapons.spec("m4")["mag"])
	ok("a standard magazine is as it was", WeaponBuild.mag_size("m4", base) == base and WeaponBuild.reload_scale("m4") == 1.0)
	_fit("m4", "magazine", "extended")
	var size := WeaponBuild.mag_size("m4", base)
	var load_time := WeaponBuild.reload_scale("m4")
	ok("an extended one holds more and loads a little slower", size == 42 and load_time > 1.0 and load_time < 1.1, [size, load_time])
	mods.grant_built("m4", Registry.LONG_MAG)
	ok("the long one more again, and slower again", WeaponBuild.mag_size("m4", base) == 48 and WeaponBuild.reload_scale("m4") > load_time and p.player.mag_capacity("m4") == 48, [WeaponBuild.mag_size("m4", base), WeaponBuild.reload_scale("m4")])


func shown(kind: String, ids: Array) -> Node3D:
	Registry.fitted = {kind: ids}
	WeaponBuild.mods_changed()
	var rifle := Rifle.new()
	rifle.use_saved_build = true
	add_child(rifle)
	rifle.show_kind(kind)
	return rifle


## Every part on every weapon it fits: there, additive, and the weapon under it untouched.
func _check_shapes() -> void:
	bare()
	var bad: Array[String] = []
	var tried := 0
	for kind in WeaponBuild.weapons():
		var plain := shown(kind, [])
		var body := plain.get_node(^"Model/Body") as MeshInstance3D
		var points: int = body.mesh.surface_get_array_len(0)
		for id in Registry.MARKET:
			if not Registry.fits(kind, id):
				continue
			tried += 1
			var made := shown(kind, [id])
			var node := made.find_child(Meshes.NODES[id], true, false) as MeshInstance3D
			var now: int = (made.get_node(^"Model/Body") as MeshInstance3D).mesh.surface_get_array_len(0)
			# Only what the ordinary part of the same place replaces may be gone.
			var cut := Attachments.cuts(kind, WeaponBuild.worn(kind)).size() > 0
			if node == null or node.mesh == null or node.mesh.get_surface_count() == 0 or (now != points and not cut):
				bad.append("%s/%s" % [kind, id])
			if id == Registry.LONG_MAG and node:
				var short := WeaponBuild.Attachments._extension(Registry.Sockets.of(kind)["mag"], float(Registry.Sockets.of(kind)["scale"]))
				if node.mesh.get_aabb().size.y < short.get_aabb().size.y * 1.2:
					bad.append("%s/%s is no longer" % [kind, id])
			if id == Registry.ACOG and made.find_child("Optic", true, false) != null:
				bad.append("%s has two scopes" % kind)
			made.free()
		plain.free()
	Registry.fitted = mods.equipped
	WeaponBuild.mods_changed()
	ok("every part shows on every weapon it fits, and the weapon keeps its shape", bad.is_empty() and tried > 25, [tried, bad])
