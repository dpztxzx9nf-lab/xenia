extends "res://tools/qa_open_world.gd"
## Airborne supply drops, highway convoy ambushes, and horizon distress flares.
## godot --headless --path godot res://tools/qa_supply_drops.tscn -- --no-signin

const Ground := preload("res://tools/loot_on_ground.gd")
const Rules := preload("res://scripts/world_gen/supply_drops/drop_rules.gd")
const Schedule := preload("res://scripts/world_gen/supply_drops/drop_schedule.gd")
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
	await _check_shared_loot()
	_check_late_world()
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
	await ticks(8)  # They come one after the other.
	ok("a contested zombie siege holds the drop", events.drop.guard_count() >= 4, events.drop.guard_count())
	WorldStimuli.darkness = 1.0
	events.drop.tick(0.05)
	ok("by night the canister burns as a flare", events.drop.night_mark and events.drop.get_node("Smoke").night, events.drop.night_mark)
	WorldStimuli.darkness = 0.0
	events.drop.tick(0.05)
	ok("daylight puts the flare out again", not events.drop.get_node("Smoke").night)
	_check_solid(events.drop.get_node("Crate"), events.drop.get_node("Smoke"), "drop")
	await _check_low_camera()
	var cash_was: int = p.trading.hardware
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
	ok("nothing goes into the pockets by itself", p.trading.hardware == cash_was and p.trading.scrap == scrap_was, [cash_was, p.trading.hardware, scrap_was, p.trading.scrap])
	ok("the cash and the scrap come out of it", Ground.amount(p, "swap") >= 100 and Ground.amount(p, "scrap") >= 45, [Ground.amount(p, "swap"), Ground.amount(p, "scrap")])
	ok("so do ammunition, a medkit, a plate and a skin", ["ammo", "medkit", "armor", "skin"].all(func(what: String) -> bool: return Ground.amount(p, what) > 0), events.last_reward["drop"])
	await ticks(100)
	ok("all of it lies on the ground", Ground.badly_placed(p).is_empty(), Ground.badly_placed(p))
	ok("standing still picks up nothing", p.trading.hardware == cash_was, p.trading.hardware)
	var lies: Node3D = Ground.all(p, "gun")[0]
	ok("the gun is a good one", lies.rarity >= 2, lies.rarity)
	var beyond: Vector3 = p.zone.to_local(lies.global_position)
	put(beyond + (beyond - events.drop.site).slide(Vector3.UP).normalized() * 1.2 + Vector3.DOWN * 0.4)
	await ticks(8)
	await turn_to(lies.global_position)
	ok("the gun waits for the key", "Pick Up" in p.loot.hud.offered(), [p.loot.hud.offered(), p._prompt.text, events.offered(), lies.global_position, p.player.global_position, lies.is_ready()])
	var kind: String = lies.weapon
	p.loot.tick(true, "E", true)
	await ticks(2)
	ok("and is then in the hands", p.player.weapon == kind, [kind, p.player.weapon])
	var bundle: Node3D = Ground.all(p, "swap")[0]
	var worth := Ground.worth_of(bundle)
	cash_was = p.trading.all_worth()
	var before := Ground.amount(p, "swap")
	put(p.zone.to_local(bundle.global_position) + Vector3(0, 0.1, 3.0))
	await ticks(8)
	put(p.zone.to_local(bundle.global_position) + Vector3(0, 0.1, 0.2))
	await ticks(10)
	ok("what people trade in is worth what it says, once it is picked up", p.trading.all_worth() > cash_was and p.trading.all_worth() - cash_was == before - Ground.amount(p, "swap") and worth > 0, [worth, p.trading.all_worth() - cash_was])
	Ground.clear(p)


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


## What the world says lies there is drawn, asked for, and only given to one.
func _check_shared_loot() -> void:
	Ground.clear(p)
	var here: Vector3 = p.zone.to_local(p.player.global_position)
	var pile := Rules.Loot.new()
	pile.spill([["swap", 180], ["gun", 1, "ak", 4]], here + Vector3(0, 0.9, -2.0), here)
	pile.flush(func(words: Dictionary) -> void: events._hear_loot(JSON.parse_string(JSON.stringify(words))))
	ok("everything the world tells of is there to be seen", Ground.amount(p, "swap") >= 90 and Ground.all(p, "gun").size() == 1, [events._things.size(), Ground.amount(p, "swap")])
	await ticks(80)
	var gun: Node3D = Ground.all(p, "gun")[0]
	var id: int = events._things.keys().filter(func(one: int) -> bool: return events._things[one]["node"] == gun)[0]
	var held: String = p.player.weapon
	ok("taking it only asks", not p.loot.take(gun) and is_instance_valid(gun) and p.player.weapon == held and events._things[id]["asked"] > 0.0)
	events._hear_loot({"do": "gone", "ids": [id], "by": Net.local_id})
	ok("and it is theirs once the world says so", p.player.weapon == "ak" and not events._things.has(id), p.player.weapon)
	var was: int = p.trading.hardware
	var bundle: int = events._things.keys()[0]
	var lay: int = p.loot.loose.filter(func(one: Variant) -> bool: return is_instance_valid(one)).size()
	events._hear_loot({"do": "gone", "ids": [bundle], "by": Net.local_id + 7})
	await ticks(20)
	ok("what somebody else picks up is gone, and pays nobody here", p.trading.hardware == was and p.loot.loose.filter(func(one: Variant) -> bool: return is_instance_valid(one) and not one.is_queued_for_deletion()).size() == lay - 1, [was, p.trading.hardware])
	for junk: Variant in [null, "x", [], [[1, 2]], [["a", [0, 0, 0], [0, 0, 0], 0, ["swap", 5]]], [[9, [0, 0, 0], [0, 0, 0], 0, ["rubbish", 5]]]]:
		events._hear_loot({"do": "spill", "things": junk})
		events._hear_loot({"do": "gone", "ids": junk, "by": junk})
	events._hear_loot({"do": "gone", "but": []})
	await ticks(2)
	ok("and a new world starts with nothing of the old", events._things.is_empty() and Ground.amount(p, "swap") == 0, events._things)


## A world that answers after this game gave up on it still takes what somebody lays down.
func _check_late_world() -> void:
	var was: Array = [Net.using_dedicated, events._knows, events._hush, events._lays, events._takes]
	Net.using_dedicated = true
	events._knows = false
	events._hush = 0.0
	events._lays = false
	events._takes = false
	events.accept(1, {"do": "world", "lays": true, "takes": true, "rows": []})
	ok("a late answer still says what that world can do", events._knows and events._lays and events._takes, [events._lays, events._takes])
	events.accept(1, {"do": "world", "lays": true, "rows": []})
	ok("and later news does not take it back", events._takes)
	Net.using_dedicated = was[0]
	events._knows = was[1]
	events._hush = was[2]
	events._lays = was[3]
	events._takes = was[4]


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
	var cash_was: int = p.trading.hardware
	put(events.flare.site + Vector3(0.3, 0.15, 0.4))
	await ticks(8)
	await look_for("Search Distress Stash")
	events.tick(true, "E", false)
	ok("[E] offers the distress stash", "Search Distress Stash" in events.offered(), events.offered())
	events.tick(true, "E", true)
	ok("the flare stash throws out Cash", events.flare.stash_open and Ground.amount(p, "swap") >= 35 and p.trading.hardware == cash_was, Ground.amount(p, "swap"))
	Ground.clear(p)
	events.force_flare(site + Vector3(22, 0, 8), true)
	await ticks(8)  # They come one after the other.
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
	var told := [[0, 14, 130.0, 1, 3, [], 210.0], [1, 6, 50.0, 5, 0, [], 95.0]]
	rules.adopt(told + [[9, 1, 1, 1, 1, [], 1], [2, 1, 1, 1, 1, []], "x"])
	ok("a new keeper of the world carries on from the last, until the same moment", rules.pack() == told, rules.pack())
	events._raise_shared(Schedule.Kind.FLARE, [2, 4, 50.0, 0, 0, [], 70.0])
	ok("a flare seen late burns on as long as for the others", absf(events.flare.life_left - 20.0) < 0.5, events.flare.life_left)
	events._put_down()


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
	await ticks(8)  # They come one after the other.
	ok("a guard pack of real zombies holds the site", events.convoy.guard_count() >= 4, events.convoy.guard_count())
	ok("the wreckage draws zombies with WorldStimuli", events.convoy.stimuli_live and WorldStimuli.count() > 0, WorldStimuli.count())
	ok("the convoy pin is live", events.convoy_map_spot().is_finite(), events.convoy_map_spot())
	await ticks(2)
	ok("the compass can read the live convoy", p.field_hud.convoy_at.is_finite(), p.field_hud.convoy_at)
	var blown: bool = events.convoy.blow_barrel(0)
	ok("a red fuel barrel explodes", blown and events.convoy.barrels[0].dead, events.convoy.barrels[0].dead)
	var cash_was: int = p.trading.hardware
	Ground.clear(p)
	put(_beside(Vector3(2.2, 0, 1.7)))
	await ticks(8)
	await look_for("Search Armored Truck")
	events.tick(true, "E", false)
	ok("[E] offers a truck search", "Search Armored Truck" in events.offered() or "Open Cargo Doors" in events.offered(), events.offered())
	if "Search Armored Truck" in events.offered():
		events.tick(true, "E", true)
		ok("the truck throws out Cash", events.convoy.truck_searched and Ground.amount(p, "swap") >= 20 and p.trading.hardware == cash_was, Ground.amount(p, "swap"))
	else:
		put(_beside(Vector3(2.2, 0, 1.8)))
		await ticks(6)
		events.tick(true, "E", true)
		ok("searching the truck pays out", events.convoy.truck_searched, events.offered())
	put(events.convoy.wreck_local() + Vector3(0.3, 0.2, 0.4))
	await ticks(8)
	await look_for("Search Escort Wreck")
	events.tick(true, "E", true)
	ok("the overturned escort is searchable", events.convoy.wreck_searched, events.offered())
	Ground.clear(p)
	put(events.convoy.cargo_local() + Vector3(0.2, 0.15, -0.3))
	await ticks(8)
	await look_for("Open Cargo Doors")
	events.tick(true, "E", false)
	ok("[E] offers the rear cargo doors", "Open Cargo Doors" in events.offered(), events.offered())
	events.tick(true, "E", true)
	ok("the cargo doors let out Cash and Scrap", events.convoy.cargo_open and Ground.amount(p, "swap") >= 150 and Ground.amount(p, "scrap") >= 70, [Ground.amount(p, "swap"), Ground.amount(p, "scrap")])
	ok("and a gun", Ground.amount(p, "gun") == 1, events.last_reward["cargo"])
	await ticks(100)
	ok("that lie on the road", Ground.badly_placed(p).is_empty(), Ground.badly_placed(p))
	p.queue_free()
	await ticks(2)
