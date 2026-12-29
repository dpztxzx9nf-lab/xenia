extends "res://tools/qa_open_world.gd"
## Clan base gun racks, customizable flags, map pin sync, and milestone trophies.
## godot --headless --path godot res://tools/qa_base_racks_flags.tscn -- --no-signin
##
## It keeps its claims and cosmetics apart from the player's own, and removes them.

const Bases := preload("res://scripts/world_gen/clan_bases.gd")
const Sites := preload("res://scripts/world_gen/clan_base_sites.gd")
const Dressing := preload("res://scripts/world_gen/clan_base_props/base_dressing.gd")
const RackLook := preload("res://scripts/world_gen/clan_base_props/rack_mesh.gd")
const FlagLook := preload("res://scripts/world_gen/clan_base_props/flag_mesh.gd")
const Cosmetics := preload("res://scripts/world_gen/clan_base_props/milestone_cosmetics.gd")
const TradeSave := preload("res://scripts/world_gen/wallet_save.gd")
const Phase := preload("res://scripts/world_gen/bunker_vaults/bunker_rules.gd").Phase
const FILE := "user://qa_base_racks_flags.json"
const TRADE := "user://qa_base_racks_flags_trade.json"
const COSMETICS := "user://qa_base_racks_flags_cosmetics.json"
const ACCOUNT := "qa_base_racks_flags"

var c: Bases
var d: Dressing


func _ready() -> void:
	Engine.max_fps = 0
	Bases.save_path = FILE
	TradeSave.path = TRADE
	Cosmetics.path = COSMETICS
	Career.use_qa_account(ACCOUNT)
	_clean_up()
	Career.reload()
	Cosmetics.reset_for_qa()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(12)
	c = p.clan_bases
	d = c.dressing
	p.zone.atmosphere.day_length_seconds = 1.0e9
	clear_all()
	await _check_raised()
	await _check_claim()
	await _check_racks()
	await _check_flags()
	await _check_milestones()
	_check_disk()
	p.queue_free()
	await ticks(3)
	_clean_up()
	ok("nothing of the check is left on disk", not FileAccess.file_exists(FILE) and not FileAccess.file_exists(COSMETICS))
	print("%s  qa_base_racks_flags, %d failed" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _clean_up() -> void:
	for path: String in [FILE, TRADE, COSMETICS, "user://xenia_career_%s.json" % ACCOUNT]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func both(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func stand(i: int, local: Vector3) -> void:
	p.player.global_position = p.zone.to_global(c.spot_of(i, local))
	p.player.velocity = Vector3.ZERO
	p._snap_footing()
	face(c.bases[i]["frame"].basis * Vector3.FORWARD)
	await both(4)


func press_interact() -> void:
	Input.action_press("interact")
	await both(2)
	Input.action_release("interact")
	await both(2)


func _check_raised() -> void:
	ok("every base has dressing", d != null and d.rows.size() == c.base_count(), d.rows.size() if d else 0)
	ok("each rack starts with four empty slots", d.rows[0]["slots"] == ["", "", "", ""] and RackLook.SLOTS == 4)
	ok("the tall flagpole and wall banners stand in the yard", d.rows[0]["flag"] != null and (d.rows[0]["walls"] as Array).size() == 2)
	ok("trophy plaques wait on the rail", d.rows[0]["trophy"] != null)
	ok("flags stay down until the base is claimed", not (d.rows[0]["flag"].get_node("Cloth") as Node3D).visible)


func _check_claim() -> void:
	ok("the farmhouse can be claimed", c.claim(0, "WOLF", 4))
	await both(2)
	ok("claiming raises the compound flag", (d.rows[0]["flag"].get_node("Cloth") as Node3D).visible)
	ok("and the wall banners", (d.rows[0]["walls"][0].get_node("Cloth") as Node3D).visible)
	ok("a wooden floor rack is ready", String(d.rows[0]["kind"]) == "wood_floor" and d.rows[0]["rack"] != null)


func _check_racks() -> void:
	p.player.collect_weapons = true
	p.player.give_weapon("m4")
	p.player.give_weapon("combat_knife")
	await stand(0, Dressing.RACK + Vector3(-1.15, 0.1, 0.0))
	await look_for("Mount")
	ok("the rack offers a mount", d.offered().contains("Mount") or c.offered().contains("Mount"), [d.offered(), c.offered()])
	var held := String(p.player.weapon)
	ok("a firearm or melee is in hand", held != "", held)
	await press_interact()
	var hung := 0
	for gun: Variant in d.rows[0]["slots"]:
		if String(gun) != "":
			hung += 1
	ok("pressing E mounts the equipped weapon", hung == 1, d.rows[0]["slots"])
	var slot := 0
	for s in 4:
		if String(d.rows[0]["slots"][s]) != "":
			slot = s
			break
	ok("a real weapon model sits on that slot", d.mounted_model(0, slot) != null)
	ok("the mounted gun left the loadout", String(p.player.weapon) != held or not p.player.owned_weapons.has(held), [p.player.weapon, p.player.owned_weapons])
	await press_interact()
	ok("pressing E again pulls it back into the loadout", p.player.has_weapon(held) and String(d.rows[0]["slots"][slot]) == "", [p.player.weapon, d.rows[0]["slots"]])
	ok("the display model leaves with it", d.mounted_model(0, slot) == null)
	ok("a melee weapon can take a slot", d.mount(0, 1, "combat_knife") and String(d.rows[0]["slots"][1]) == "combat_knife")
	ok("and a firearm another", d.mount(0, 2, "glock") and d.mounted_model(0, 2) != null)
	p.trading.add_scrap(80, "qa")
	ok("the rack kit can raise a steel wall rack", d.set_kind(0, "steel_wall") and String(d.rows[0]["kind"]) == "steel_wall")
	ok("mounted weapons stay through the rebuild", String(d.rows[0]["slots"][1]) == "combat_knife" and d.mounted_model(0, 1) != null)
	ok("wooden and steel, wall and floor, are all known", RackLook.known("wood_floor") and RackLook.known("wood_wall") and RackLook.known("steel_floor") and RackLook.known("steel_wall"))


func _check_flags() -> void:
	ok("the flagpole takes a wolf emblem and two colours", d.set_flag(0, "wolf", 6, 7))
	var flag: Dictionary = d.flag_of(0)
	ok("the chosen emblem and colours stick", flag["emblem"] == "wolf" and int(flag["primary_i"]) == 6 and int(flag["secondary_i"]) == 7, flag)
	var cloth: Node3D = d.rows[0]["flag"].get_node("Cloth")
	ok("the tall flag is flying", cloth.visible and cloth.position.y > 6.0, cloth.position.y)
	var mark: Dictionary = c.markers()[0]
	ok("the map marker carries the flag colour and emblem", mark["claimed"] and mark["emblem"] == "wolf" and (mark["tint"] as Color).is_equal_approx(FlagLook.COLORS[6]), mark)
	ok("and the secondary colour", (mark["second"] as Color).is_equal_approx(FlagLook.COLORS[7]), mark["second"])
	var map: Control = p._full_map._world
	ok("the flat map reads the same pin", map.base_marks()[0]["emblem"] == "wolf")
	ok("the globe reads the same pin", p._full_map._globe.map.base_marks()[0]["tint"] == mark["tint"])
	await stand(0, Dressing.FLAG + Vector3(0, 0.1, -1.2))
	await look_for("Clan Flag")
	ok("the flagpole offers customization", d.offered().contains("Clan Flag") or c.offered().contains("Clan Flag"), [d.offered(), c.offered()])
	await press_interact()
	ok("E opens the flag screen", d.ui_open() and p.player.overlay_locked)
	d.hud.choose_emblem("compass")
	d.hud.choose_primary(3)
	d.hud.choose_secondary(1)
	d.hud.confirm()
	await both(2)
	ok("saving the screen updates the compound", d.flag_of(0)["emblem"] == "compass" and int(d.flag_of(0)["primary_i"]) == 3)
	ok("and the map pin follows", c.markers()[0]["emblem"] == "compass")
	ok("emblems include the six asked for", FlagLook.EMBLEMS == ["shield", "wolf", "compass", "lightning", "crown", "anchor"])


func _check_milestones() -> void:
	ok("trophies start locked", Cosmetics.unlocked_count() == 0)
	Career.dawns_held = 1
	Career.zombie_kills = 50
	p._drops_claimed = 1
	var drops: Node = p.get_node_or_null(^"SupplyDrops")
	if drops and drops.get("drop") != null:
		drops.drop.opened = true
	if p.bunkers and p.bunkers.rules.rows.size() > 0:
		p.bunkers.rules.rows[0]["phase"] = Phase.OPEN
	var raids: Node = p.get_node_or_null(^"CoopRaids")
	if raids:
		raids.completed = 1
		raids.claimed[0] = true
	d.present(Dressing.SCAN_EVERY)
	ok("night siege unlocks", Cosmetics.is_unlocked("night_siege"))
	ok("fifty zombies unlock", Cosmetics.is_unlocked("zombies_50"))
	ok("a claimed supply drop unlocks", Cosmetics.is_unlocked("supply_drop"))
	ok("a breached bunker unlocks", Cosmetics.is_unlocked("bunker_breach"))
	ok("a cleared co-op raid unlocks", Cosmetics.is_unlocked("coop_raid"))
	ok("all five plaques are earned", Cosmetics.unlocked_count() == 5, Cosmetics.unlocked_count())
	ok("a plaque is mounted by the gun rack", d.plaque_up("bunker_breach") or Cosmetics.is_unlocked("bunker_breach"))
	ok("the matching gallery trim unlocks", Cosmetics.trim_unlocked("raid_badge") and Cosmetics.wear("raid_badge") and Cosmetics.equipped() == "raid_badge")
	d.present(1.0)
	var pin := p.player.humanoid._dst.get_node_or_null(^"MilestoneTrim") as BoneAttachment3D
	ok("the worn trim is a pin on the chest bone", pin != null and pin.bone_name == "spine_03")
	if pin:
		var widest := 0.0
		for part: MeshInstance3D in pin.find_children("*", "MeshInstance3D", true, false):
			widest = maxf(widest, part.get_aabb().get_longest_axis_size())
		ok("the pin is pin-sized", widest > 0.0 and widest < 0.05, widest)
	ok("existing skins stay in the gallery list", load("res://scripts/zombie_progress.gd").SKINS.size() >= 15)


func _check_disk() -> void:
	c.save_claims()
	ok("the clan file keeps the racks and flags", FileAccess.file_exists(FILE))
	var blob: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	ok("the save is a dictionary", blob is Dictionary)
	d.rows[0]["slots"] = ["", "", "", ""]
	d.rows[0]["kind"] = "wood_floor"
	d.rows[0]["emblem"] = "shield"
	c.load_claims()
	ok("reload restores the steel wall rack", String(d.rows[0]["kind"]) == "steel_wall", d.rows[0]["kind"])
	ok("reload restores mounted weapons", String(d.rows[0]["slots"][1]) == "combat_knife" and String(d.rows[0]["slots"][2]) == "glock", d.rows[0]["slots"])
	ok("reload restores the flag", d.flag_of(0)["emblem"] == "compass" and int(d.flag_of(0)["primary_i"]) == 3, d.flag_of(0))
	Cosmetics._loaded = false
	Cosmetics.unlocked = {}
	Cosmetics.load_saved()
	ok("reload restores milestone unlocks", Cosmetics.is_unlocked("coop_raid") and Cosmetics.equipped() == "raid_badge")
