extends "res://tools/qa_open_world.gd"
## Airborne supply drops, highway convoy ambushes, and horizon distress flares.
## godot --headless --path godot res://tools/qa_supply_drops.tscn -- --no-signin

const Rules := preload("res://scripts/world_gen/supply_drops/drop_rules.gd")
const Schedule := preload("res://scripts/world_gen/supply_drops/drop_schedule.gd")
const Weekly := preload("res://scripts/world_gen/weekly_modifiers.gd")
const Drop := preload("res://scripts/world_gen/supply_drops/airborne_drop.gd")
const Meshes := preload("res://scripts/world_gen/supply_drops/supply_drop_meshes.gd")
const WorldGrade := preload("res://scripts/world_grade.gd")
const Finish := preload("res://scripts/weapon_finish.gd")

var events: Node3D


func _ready() -> void:
	Engine.max_fps = 0
	seed(11)
	WorldStimuli.reset()
	Career.use_qa_account("qa_supply_drops")
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(28)
	events = p.get_node_or_null("SupplyDrops")
	ok("PLAY raises the supply-drop events", events != null)
	if events == null:
		print("DONE fails=", fails)
		get_tree().quit(1)
		return
	events.fast = true
	_check_glow_rules()
	await _check_drop()
	await _check_flare()
	_check_clock()
	await _check_cleanup()
	await _check_convoy()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_glow_rules() -> void:
	ok("beacon glow sits above the AgX threshold", Meshes.GLOW_BEACON > 1.2 and Meshes.GLOW_BEACON > WorldGrade.GLOW_FROM, Meshes.GLOW_BEACON)
	ok("flare fire glow sits above the AgX threshold", Meshes.GLOW_FIRE > 1.2, Meshes.GLOW_FIRE)
	ok("sky flare glow sits above the AgX threshold", Meshes.GLOW_SKY > 1.2, Meshes.GLOW_SKY)
	ok("the three animated skins are named", Finish.is_skin("ember_pulse") and Finish.is_skin("cobalt_arc") and Finish.is_skin("verdant_volt"))


func _check_drop() -> void:
	var site: Vector3 = Places.field_site(&"main_street")
	site.x += 10.0
	site.z -= 8.0
	site.y = Places.height_at(site.x, site.z)
	WorldStimuli.darkness = 0.0
	events.force_drop(site)
	ok("the flyover starts", events.drop.phase == Drop.Phase.FLYOVER, events.drop.phase)
	ok("the HUD/radio announce the inbound drop", "AIRBORNE SUPPLY DROP" in events.announced, events.announced)
	ok("radio chatter names the drop", "AIRBORNE SUPPLY DROP" in events.radio_line, events.radio_line)
	ok("a live drop pin is on the map", events.map_spot().is_finite(), events.map_spot())
	await ticks(2)
	ok("the compass can read the live drop", p.field_hud.air_drop_at.is_finite(), p.field_hud.air_drop_at)
	var saw_plane := events.drop.get_node_or_null("Aircraft") != null
	ok("a high-altitude aircraft is on the flyover", saw_plane, saw_plane)
	var waited := 0.0
	while events.drop.phase == Drop.Phase.FLYOVER and waited < 3.0:
		await ticks(4)
		waited += 4.0 / 60.0
	ok("the crate leaves under a parachute", events.drop.phase == Drop.Phase.DESCENT, events.drop.phase)
	ok("the parachute is a real swaying canopy", events.drop.get_node_or_null("Parachute") != null)
	waited = 0.0
	while events.drop.phase == Drop.Phase.DESCENT and waited < 4.0:
		await ticks(4)
		waited += 4.0 / 60.0
	ok("the crate lands on the terrain", events.drop.phase == Drop.Phase.LANDED and events.drop.landed_thud, [events.drop.phase, events.drop.crate_local()])
	var ground := Places.height_at(events.drop.site.x, events.drop.site.z)
	ok("the landed crate sits on the ground", absf(events.drop.crate_local().y - ground) < 0.35, [events.drop.crate_local().y, ground])
	ok("daylight raises a tall smoke column", events.drop.smoke_on and events.drop.get_node_or_null("Smoke") != null and events.drop.get_node("Smoke").visible, events.drop.glow_energy())
	ok("orange smoke and a blinking beacon light", events.drop.smoke_on and events.drop.beacon_on and events.drop.glow_energy() > 1.2, events.drop.glow_energy())
	ok("landing raises WorldStimuli sound and light", events.drop.stimuli_live and WorldStimuli.count() > 0, WorldStimuli.count())
	var heard := WorldStimuli.strongest(p.zone.to_global(events.drop.site) + Vector3(12, 0, 0))
	ok("nearby zombies can be drawn to the drop", heard != null, heard.kind if heard else -1)
	ok("a contested zombie siege holds the drop", events.drop.guard_count() >= 4, events.drop.guard_count())
	WorldStimuli.darkness = 1.0
	events.drop.tick(0.05)
	ok("by night the canister burns as a flare", events.drop.night_mark and events.drop.get_node("Smoke").night, events.drop.night_mark)
	WorldStimuli.darkness = 0.0
	events.drop.tick(0.05)
	ok("daylight puts the flare out again", not events.drop.get_node("Smoke").night)
	_check_solid(events.drop.get_node("Crate"), events.drop.get_node("Smoke"), "drop")
	await _check_low_camera()
	var cash_was: int = p.trading.cash
	var scrap_was: int = p.trading.scrap
	put(events.drop.site + Vector3(0.4, 0.15, 0.6))
	await ticks(8)
	await look_for("Unlock Supply Crate")
	events.tick(true, "E", false)
	ok("[E] offers the security latch", "Unlock Supply Crate" in events.offered(), events.offered())
	events.tick(true, "E", true)
	ok("the latch starts a timed unlock", events.drop.phase == Drop.Phase.UNLOCKING, events.drop.phase)
	events.drop.tick(0.12)
	events.tick(true, "E", false)
	ok("the pry shows a progress bar", events.hud.share > 0.0, events.hud.share)
	waited = 0.0
	while events.drop.phase == Drop.Phase.UNLOCKING and waited < 2.0:
		events.drop.tick(0.1)
		events.tick(true, "E", false)
		await ticks(2)
		waited += 0.1
	ok("the crate pops open after the latch", events.drop.opened and events.drop.phase == Drop.Phase.OPENED, events.drop.phase)
	events.tick(true, "E", false)
	await ticks(4)
	# It is paid in a drawn frame, and several steps can go into one of those.
	await get_tree().process_frame
	await get_tree().process_frame
	ok("opening pays Cash", p.trading.cash > cash_was, [cash_was, p.trading.cash, events.last_reward])
	ok("opening pays Scrap", p.trading.scrap > scrap_was, [scrap_was, p.trading.scrap])
	ok("the gun lies in the crate, not in the hands", events._guns.has(&"drop_gun") and is_instance_valid(events._guns[&"drop_gun"]["node"]), events._guns)
	await look_for("Pick Up")
	events.tick(true, "E", false)
	ok("and can be aimed at in there", "Pick Up" in events.offered(), events.offered())
	events.tick(true, "E", true)
	ok("[E] takes it out", p.player.weapon == events.last_reward["drop"]["gun"] and events._guns.is_empty(), p.player.weapon)
	ok("the drop reward includes a high-tier gun", events.last_reward.get("drop", {}).get("gun", "") != "", events.last_reward.get("drop", {}))
	var granted := String(events.last_reward.get("drop", {}).get("skin", ""))
	ok("the crate can grant an animated weapon skin", granted in ["ember_pulse", "cobalt_arc", "verdant_volt"], granted)
	if granted != "":
		var gun: String = events.last_reward["drop"]["gun"]
		ok("the granted skin is owned", Career.finish_unlocked(gun, granted) or Career.finish_unlocked(String(p.player.weapon), granted), [gun, p.player.weapon, granted])


## Nothing around a crate can be seen through, and the smoke stands clear of it.
func _check_solid(crate: Node3D, smoke: Node3D, what: String) -> void:
	var clear := []
	for node: Node in crate.find_children("*", "MeshInstance3D", true, false) + smoke.find_children("*", "GeometryInstance3D", true, false):
		var coat: Material = (node as GeometryInstance3D).material_override
		if coat is BaseMaterial3D and coat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			clear.append(node.name)
		elif coat is ShaderMaterial and ("ALPHA" in coat.shader.code or "blend_" in coat.shader.code):
			clear.append(node.name)
	ok("the %s and its smoke are solid all through" % what, clear.is_empty(), clear)
	var gap := Vector2(smoke.position.x - crate.position.x, smoke.position.z - crate.position.z)
	ok("the smoke stands beside the %s, not around it" % what, absf(gap.x) > Meshes.CRATE_SIZE.x * 0.5 + 0.3 or absf(gap.y) > Meshes.CRATE_SIZE.z * 0.5 + 0.3, gap)


## Lying down with the crate behind and in front: neither view ends up inside of it.
func _check_low_camera() -> void:
	var rig: Node3D = p.player.camera_rig
	var was: bool = rig.first_person
	var site: Vector3 = events.drop.site
	var inside := []
	for view: bool in [true, false]:
		rig.set_first_person(view)
		for way: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
			for near: float in [1.05, 2.2]:
				put(site + way * near + Vector3.UP * 0.05)
				p.player.stealth.enter_prone()
				for turn: Vector3 in [way, -way]:
					face(turn)
					await ticks(14)
					var eye: Vector3 = (events.drop.get_node("Crate") as Node3D).to_local(rig.camera.global_position)
					var half := Meshes.CRATE_SIZE * 0.5
					if absf(eye.x) < half.x and absf(eye.z) < half.z and eye.y < Meshes.CRATE_SIZE.y:
						inside.append([view, way, near, eye])
				p.player.stealth.try_stand()
				await ticks(4)
	rig.set_first_person(was)
	await ticks(20)
	ok("the view never ends up inside the crate, lying down beside it", inside.is_empty(), inside)


func _check_flare() -> void:
	var site: Vector3 = Places.field_site(&"camp")
	site.x += 16.0
	site.z -= 11.0
	site.y = Places.height_at(site.x, site.z)
	events.force_flare(site, false)
	ok("a horizon scavenger flare is live", events.flare.live, events.flare.site)
	ok("the radio names the flare", "FLARE" in events.radio_line, events.radio_line)
	ok("the sky streak glows past 1.2", events.flare.glow_energy() > 1.2, events.flare.glow_energy())
	ok("the flare pin is on the compass", events.flare_map_spot().is_finite(), events.flare_map_spot())
	await ticks(2)
	ok("the compass can read the live flare", p.field_hud.flare_at.is_finite(), p.field_hud.flare_at)
	ok("the flare marks a loot stash", events.flare.kind == "stash" and events.flare.get_node_or_null("Crate") != null)
	_check_solid(events.flare.get_node("Crate"), events.flare.get_node("Smoke"), "stash")
	ok("the star burns high over the stash, not through it", events.flare.get_node("SkyFlare").position.y - site.y > 60.0, events.flare.get_node("SkyFlare").position.y - site.y)
	ok("the flare draws zombies with WorldStimuli", events.flare.stimuli_live and WorldStimuli.count() > 0, WorldStimuli.count())
	var cash_was: int = p.trading.cash
	put(events.flare.site + Vector3(0.3, 0.15, 0.4))
	await ticks(8)
	await look_for("Search Distress Stash")
	events.tick(true, "E", false)
	ok("[E] offers the distress stash", "Search Distress Stash" in events.offered(), events.offered())
	events.tick(true, "E", true)
	ok("opening the flare stash pays Cash", events.flare.stash_open and p.trading.cash > cash_was, [cash_was, p.trading.cash])
	events.force_flare(site + Vector3(22, 0, 8), true)
	ok("a distress flare can mark a zombie cluster", events.flare.kind == "cluster" and events.flare.guard_count() >= 3, events.flare.guard_count())


## Playing alone, the clock says which one comes, and one that nobody opens makes room for the next.
func _check_clock() -> void:
	events.fast = false
	ok("the clock says which drop it is", events._slot(Schedule.Kind.DROP, 3) == events._slot(Schedule.Kind.DROP, 8))
	events.expire_live()
	events.force_convoy()
	ok("what nobody opens is gone when the next is due", events._convoy_life <= Schedule.until_next(Schedule.Kind.CONVOY, events._world_seconds()) + 0.1, events._convoy_life)
	events.expire_live()
	events.fast = true
	var rules := Rules.new()
	rules.setup(p, p.zone, events._world_seconds)
	rules.adopt([[0, 14, 30.0, 1, 3, []], [1, 6, 50.0, 5, 0, []], [9, 1, 1, 1, 1, []], "x"])
	ok("a new keeper of the world carries on from the last", rules.pack() == [[0, 14, 30.0, 1, 3, []], [1, 6, 50.0, 5, 0, []]], rules.pack())
	# Taken over late, or come upon late: it still ends when it would have.
	Weekly.override_for_qa(&"storm_front")  # A week with the usual time between them.
	var clock := [Schedule.FIRST[0] + 14 * Schedule.pace(0) + 130.0]
	rules.setup(p, p.zone, func() -> float: return clock[0])
	rules.adopt([[0, 14, 130.0, 0, 0, []]])
	ok("a drop taken over late keeps its time", is_equal_approx(rules.rows[0]["ends"], Schedule.DOWN[0] + Schedule.LIFE[0]), rules.rows[0]["ends"])
	Weekly.override_for_qa(&"high_traffic")
	var seconds: float = p.zone.atmosphere._seconds
	p.zone.atmosphere._seconds = Schedule.FIRST[2] + 4 * Schedule.pace(2) + 50.0
	events.fast = false
	events._raise_shared(Schedule.Kind.FLARE, [2, 4, 50.0, 0, 0, []])
	ok("a flare seen late burns on as long as for the others", absf(events.flare.life_left - (Schedule.LIFE[2] - 50.0)) < 0.5, events.flare.life_left)
	events._put_down()
	events.fast = true
	p.zone.atmosphere._seconds = seconds
	Weekly.release_override()


## A place by the truck, on the ground, however the truck is turned.
func _beside(off: Vector3) -> Vector3:
	var at: Vector3 = events.convoy.site + Basis(Vector3.UP, events.convoy.yaw) * off
	return Vector3(at.x, Places.height_at(at.x, at.z) + 0.15, at.z)


func _check_cleanup() -> void:
	var before: int = events.live_count()
	ok("live events stay capped", before <= 3, before)
	events.expire_live()
	ok("expired crates, convoys and flares clear", events.live_count() == 0 and events.drop.phase == Drop.Phase.IDLE and not events.flare.live, events.live_count())
	ok("the drop pin leaves the compass", not events.map_spot().is_finite() and not events.flare_map_spot().is_finite())
	ok("cleared drop guards do not linger", events.drop.guard_count() == 0, events.drop.guard_count())
	ok("cleared flare guards do not linger", events.flare.guard_count() == 0, events.flare.guard_count())
	var kids := 0
	for child in events.drop.get_children():
		if child.name != "AudioStreamPlayer3D" and not (child is AudioStreamPlayer3D):
			kids += 1
	ok("the drop node keeps only its voice after cleanup", kids == 0, kids)


func _check_convoy() -> void:
	events.force_convoy()
	ok("the convoy ambush is live", events.convoy.live, events.convoy.site)
	ok("the armored truck is a real body", events.convoy.truck != null and events.convoy.truck.get_node_or_null("Solid") != null)
	ok("the escort is a wreck, never an intact car", events.convoy.wreck != null and events.convoy.wreck.rotation_degrees.z > 40.0, events.convoy.wreck.rotation_degrees if events.convoy.wreck else Vector3.ZERO)
	ok("burning road flares are planted", events.convoy.flares.size() >= 3, events.convoy.flares.size())
	ok("flare fire glows past 1.2", events.convoy.flare_energy() > 1.2, events.convoy.flare_energy())
	ok("red fuel barrels stand at the wreck", events.convoy.barrels.size() >= 2 and events.convoy.barrels[0].grounded, events.convoy.barrels.size())
	ok("a guard pack of real zombies holds the site", events.convoy.guard_count() >= 4, events.convoy.guard_count())
	ok("the wreckage draws zombies with WorldStimuli", events.convoy.stimuli_live and WorldStimuli.count() > 0, WorldStimuli.count())
	ok("the convoy pin is live", events.convoy_map_spot().is_finite(), events.convoy_map_spot())
	await ticks(2)
	ok("the compass can read the live convoy", p.field_hud.convoy_at.is_finite(), p.field_hud.convoy_at)
	var blown: bool = events.convoy.blow_barrel(0)
	ok("a red fuel barrel explodes", blown and events.convoy.barrels[0].dead, events.convoy.barrels[0].dead)
	var cash_was: int = p.trading.cash
	var scrap_was: int = p.trading.scrap
	put(_beside(Vector3(2.2, 0, 1.7)))
	await ticks(8)
	await look_for("Search Armored Truck")
	events.tick(true, "E", false)
	ok("[E] offers a truck search", "Search Armored Truck" in events.offered() or "Open Cargo Doors" in events.offered(), events.offered())
	if "Search Armored Truck" in events.offered():
		events.tick(true, "E", true)
		ok("searching the truck pays out", events.convoy.truck_searched and p.trading.cash > cash_was, [cash_was, p.trading.cash])
	else:
		put(_beside(Vector3(2.2, 0, 1.8)))
		await ticks(6)
		events.tick(true, "E", true)
		ok("searching the truck pays out", events.convoy.truck_searched, events.offered())
	cash_was = p.trading.cash
	put(events.convoy.wreck_local() + Vector3(0.3, 0.2, 0.4))
	await ticks(8)
	await look_for("Search Escort Wreck")
	events.tick(true, "E", true)
	ok("the overturned escort is searchable", events.convoy.wreck_searched, events.offered())
	cash_was = p.trading.cash
	scrap_was = p.trading.scrap
	put(events.convoy.cargo_local() + Vector3(0.2, 0.15, -0.3))
	await ticks(8)
	await look_for("Open Cargo Doors")
	events.tick(true, "E", false)
	ok("[E] offers the rear cargo doors", "Open Cargo Doors" in events.offered(), events.offered())
	events.tick(true, "E", true)
	ok("opening the cargo doors pays Cash and Scrap", events.convoy.cargo_open and p.trading.cash > cash_was and p.trading.scrap > scrap_was, [cash_was, p.trading.cash, scrap_was, p.trading.scrap])
	await ticks(4)
	await look_for("Pick Up")
	var haul: Dictionary = events.last_reward["cargo"]
	ok("the gun lies by the open doors", "Pick Up" in events.offered() and events._guns.has(&"cargo_gun"), events.offered())
	events.tick(true, "E", true)
	ok("and is taken from there", p.player.weapon == haul["gun"] and p.player.loot_rarity_of(haul["gun"]) >= haul["tier"] and events._guns.is_empty(), [p.player.weapon, haul])
	ok("the cargo haul includes a weapon", events.last_reward.get("cargo", {}).get("gun", "") != "", events.last_reward.get("cargo", {}))
	p.queue_free()
	await ticks(2)
