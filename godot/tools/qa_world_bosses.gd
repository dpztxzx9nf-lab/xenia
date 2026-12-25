extends Node
## Armored raider convoys and grounded regional world bosses.
## godot --headless --path godot res://tools/qa_world_bosses.tscn -- --no-signin

const Manager := preload("res://scripts/world_bosses/world_boss_manager.gd")
const Boss := preload("res://scripts/world_bosses/regional_boss.gd")
const Meshes := preload("res://scripts/world_bosses/boss_mesh.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const WorldGrade := preload("res://scripts/world_grade.gd")
const Milestones := preload("res://scripts/world_gen/clan_base_props/milestone_cosmetics.gd")

var fails := 0
var zone: Node3D
var player: CharacterBody3D
var purse: Purse
var bosses: Manager


class Dummy extends CharacterBody3D:
	var health := 100.0
	var dying := false

	func take_damage(amount: float) -> void:
		health = maxf(health - amount, 0.0)

	func note_attacker(_at: Vector3) -> void:
		pass


class Purse extends Node:
	var cash := 0
	var scrap := 0

	func add_cash(amount: int, _why := "") -> int:
		cash += amount
		return cash

	func add_scrap(amount: int, _why := "") -> int:
		scrap += amount
		return scrap


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["PASS" if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func _ready() -> void:
	Engine.max_fps = 0
	WorldStimuli.reset()
	Milestones.reset_for_qa()
	_build_stage()
	await ticks(4)
	_check_glow()
	await _check_convoy()
	await _check_bosses()
	await _check_broadcast()
	print("DONE fails=", fails)
	get_tree().quit(0 if fails == 0 else 1)


func _build_stage() -> void:
	zone = Node3D.new()
	zone.name = "Zone"
	add_child(zone)
	player = Dummy.new()
	player.name = "Player"
	add_child(player)
	purse = Purse.new()
	purse.name = "Trading"
	add_child(purse)
	bosses = Manager.new()
	bosses.setup(self, zone, player, purse)
	bosses.fast = true
	add_child(bosses)


func _check_glow() -> void:
	ok("floodlight glow sits above the AgX cut", Meshes.GLOW_FLOOD > 1.2 and Meshes.GLOW_FLOOD > WorldGrade.GLOW_FROM, Meshes.GLOW_FLOOD)
	ok("weak-point vent glow sits above 1.2", Meshes.GLOW_VENT > 1.2, Meshes.GLOW_VENT)
	ok("engine pod glow sits above 1.2", Meshes.GLOW_ENGINE > 1.2, Meshes.GLOW_ENGINE)
	ok("tracer glow sits above 1.2", Meshes.GLOW_TRACER > 1.2, Meshes.GLOW_TRACER)


func _check_convoy() -> void:
	var route := bosses.highway_route(&"valley_highway")
	ok("a highway route has rolling waypoints", route.size() >= 2, route.size())
	bosses.force_convoy(route, &"valley_highway")
	await ticks(3)
	var rig = bosses.convoy
	ok("the armored convoy is live on the highway", rig.live and rig.rig != null, rig.live)
	ok("lead and tail escorts roll with the gun-truck", rig.lead != null and rig.tail != null)
	ok("the gun-truck stays at vehicle scale", rig.scale_ok(), Meshes.mesh_bounds(rig.rig).size if rig.rig else Vector3.ZERO)
	ok("floodlights glow past 1.2", rig.glow_energy() > 1.2, rig.glow_energy())
	var start: Vector3 = rig.rig_local()
	await ticks(18)
	var moved: Vector3 = rig.rig_local()
	ok("the convoy moves along its waypoints", start.distance_to(moved) > 1.2, [start, moved])
	ok("the rolling convoy emits WorldStimuli", rig.stimuli_live and WorldStimuli.count() > 0, WorldStimuli.count())
	var heard := WorldStimuli.strongest(rig.rig_scene() + Vector3(18, 0, 0))
	ok("engine roar and gunfire can draw nearby zombies", heard != null, heard.kind if heard else -1)
	var cruise: float = rig.speed
	rig.hit_part("tire0", 40.0)
	ok("shooting an armored tire slows the rig", rig.speed < cruise and rig.tires_left < 6, [cruise, rig.speed, rig.tires_left])
	rig.hit_part("tire1", 40.0)
	rig.hit_part("tire2", 40.0)
	rig.hit_part("tire3", 40.0)
	ok("enough tire hits cripple or immobilize the rig", rig.speed < cruise * 0.6, [rig.speed, rig.tires_left, rig.phase_name()])
	var hull_was: float = rig.health
	rig.hit_part("hull", 8.0)
	var hull_dealt: float = hull_was - rig.health
	hull_was = rig.health
	rig.hit_part("radiator", 8.0)
	var rad_dealt: float = hull_was - rig.health
	ok("the glowing radiator takes bonus crit damage", rad_dealt > hull_dealt * 1.8 and rig.last_mult >= 2.3, [hull_dealt, rad_dealt, rig.last_mult])
	ok("radiator hits start smoke", rig.smoking, rig.smoking)
	rig.hit_part("radiator", 80.0)
	if not rig.disabled:
		rig.hit_part("hull", 400.0)
	await ticks(2)
	ok("disabling the convoy blows the rear vault doors", rig.disabled and rig.vault_open, [rig.disabled, rig.vault_open])
	ok("a searchable Military Vault Crate drops", rig.loot != null and not rig.loot.searched, rig.loot)
	var cash_was: int = purse.cash
	var scrap_was: int = purse.scrap
	player.global_position = rig.loot.global_position + Vector3(0.3, 0.1, 0.2)
	var haul: Dictionary = bosses.search_near(player.global_position)
	ok("[E] search pays Cash and Scrap", not haul.is_empty() and purse.cash > cash_was and purse.scrap > scrap_was, [cash_was, purse.cash, scrap_was, purse.scrap, haul])
	ok("the vault crate is a military haul", String(haul.get("kind", "")) == "vault" and int(haul.get("cash", 0)) > 0, haul)
	var boss_wait_was: float = bosses._boss_wait
	bosses._retire_spent(bosses.RETIRE_AFTER + 0.1)
	ok("a looted convoy retires so another can roll later", not rig.live, rig.live)
	ok("retiring a convoy leaves the boss timer alone", is_equal_approx(bosses._boss_wait, boss_wait_was), [boss_wait_was, bosses._boss_wait])
	bosses.force_convoy(route, &"valley_highway")
	await ticks(2)
	ok("a later armored convoy can spawn after the last one retires", bosses.convoy.live and bosses.convoy.rig != null, bosses.convoy.live)
	bosses.convoy.clear()


func _check_bosses() -> void:
	var kinds: Array = [Boss.Kind.CAPTAIN, Boss.Kind.BASTION, Boss.Kind.VALKYRIE]
	var names: Array[String] = ["Ironclad Raider Captain", "Bastion Rig", "Valkyrie"]
	for i in 3:
		var site := Places.field_site([&"main_street", &"airfield", &"kelp_bay_port"][i])
		player.global_position = site + Vector3(6, 0.2, 4)
		var boss: Boss = bosses.force_boss(i, site)
		await ticks(3)
		ok("%s spawns cleanly" % names[i], boss.live and boss.body != null and not boss.dead, boss.title())
		ok("%s stays inside realistic scale bounds" % names[i], boss.scale_ok(), Meshes.mesh_bounds(boss.body).size if boss.body else Vector3.ZERO)
		ok("%s weak-point glow sits above 1.2" % names[i], boss.glow_energy() > 1.2, boss.glow_energy())
		if kinds[i] == Boss.Kind.VALKYRIE:
			ok("Valkyrie shots leave the airborne gun, not the ground root", boss.muzzle().y > boss.scene_at().y + 12.0, [boss.muzzle(), boss.scene_at()])
		var hull_was: float = boss.health
		boss.hit_part("hull", 10.0)
		var hull_dealt: float = hull_was - boss.health
		hull_was = boss.health
		var weak := "vents" if kinds[i] == Boss.Kind.CAPTAIN else ("manifold" if kinds[i] == Boss.Kind.BASTION else "engine_l")
		boss.hit_part(weak, 10.0)
		var weak_dealt: float = hull_was - boss.health
		ok("%s weak point multiplies damage" % names[i], weak_dealt > hull_dealt * 1.8 and boss.last_mult >= 2.3, [hull_dealt, weak_dealt, boss.last_mult])
		boss.hit_part("hull", boss.max_health * 0.4)
		ok("%s enters a later combat phase" % names[i], boss.phase >= 2, [boss.phase, boss.phase_name(), boss.health])
		var state: Dictionary = bosses.event_state()
		ok("%s broadcasts event state" % names[i], state.get("live", false) and String(state.get("radio", "")) != "", state.get("radio", ""))
		player.health = 100.0
		player.global_position = boss.scene_at() + Vector3(7.0, 0.2, 3.0)
		await ticks(70)
		ok("%s gunfire damages a player in the open" % names[i], player.health < 100.0, player.health)
		boss.hit_part(weak, 400.0)
		await ticks(2)
		ok("%s defeat drops a reward crate" % names[i], boss.dead and boss.loot != null, [boss.dead, boss.loot])
		var crate: Node3D = boss.loot
		if i == 0:
			bosses._retire_spent(bosses.RETIRE_AFTER + 0.1)
			ok("an unsearched boss crate stays on the map after the wreck retires", not bosses.map_spots().is_empty(), bosses.map_spots())
		var cash_was: int = purse.cash
		var scrap_was: int = purse.scrap
		player.global_position = crate.global_position + Vector3(0.2, 0.1, 0.2)
		var haul: Dictionary = bosses.search_near(player.global_position)
		ok("%s crate awards Cash and Scrap" % names[i], purse.cash > cash_was and purse.scrap > scrap_was, [cash_was, purse.cash, scrap_was, purse.scrap, haul])
	ok("bringing down a world boss unlocks the trophy hook", Milestones.is_unlocked("world_boss"), Milestones.unlocked)


func _check_broadcast() -> void:
	# PLAY is heavy; keep the rest of the checks on the dummy stage first.
	bosses.force_convoy()
	await ticks(2)
	var state: Dictionary = bosses.event_state()
	ok("event state lists the live convoy", state.get("live", false) and state.get("events", []).size() >= 1, state.get("events", []).size())
	ok("the globe map has a live marker", not bosses.map_spots().is_empty() and bosses.map_spot().is_finite(), bosses.map_spots())
	var alerts: Array = bosses.radio_alerts(player.global_position)
	ok("shortwave distress lists the convoy or boss", alerts.size() >= 1 and String(alerts[0].get("title", "")) != "", alerts)
	ok("radio line is filled for the distress channel", bosses.radio_line != "", bosses.radio_line)
	var play: Node = load("res://scenes/play.tscn").instantiate()
	add_child(play)
	await ticks(24)
	var live: Node = play.get_node_or_null("WorldBosses")
	ok("PLAY raises the world-boss manager", live != null)
	if live:
		ok("PLAY manager can read highway routes", live.highway_route(&"valley_highway").size() >= 2)
		if play.get("radio"):
			play.radio.power_on(1)
			live.force_convoy()
			await ticks(4)
			var line: String = play.radio.distress_broadcast()
			ok("distress channel names the armored convoy", "ARMORED" in line or "CONVOY" in line, line)
	play.queue_free()
	await ticks(2)
