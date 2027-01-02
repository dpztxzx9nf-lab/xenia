extends "res://tools/qa_open_world.gd"
## In-world POI holdouts: generator trigger, escalating waves, cash and supply crate, and a
## clean reset after completion or when the player walks out.
## godot --headless --path godot res://tools/qa_poi_holdouts.tscn -- --no-signin

const Ground := preload("res://tools/loot_on_ground.gd")
const Holdouts := preload("res://scripts/poi_holdouts/poi_holdouts_manager.gd")
const Sites := preload("res://scripts/poi_holdouts/holdout_sites.gd")
const Loot := preload("res://scripts/poi_holdouts/holdout_loot.gd")
const Ways := preload("res://scripts/poi_holdouts/holdout_ways.gd")
const Interior := preload("res://scripts/world_gen/poi_interiors/interior_loot.gd")
const Zombie := preload("res://scripts/zombie.gd")

var hold: Holdouts


func _ready() -> void:
	Engine.max_fps = 0
	# Three times as fast, in the same steps of a sixtieth.
	Engine.time_scale = 3.0
	Engine.physics_ticks_per_second = 180
	seed(19)
	WorldStimuli.reset()
	Career.use_qa_account("qa_poi_holdouts")
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(28)
	hold = p.get_node_or_null("PoiHoldouts")
	ok("PLAY raises the POI holdouts", hold != null)
	if hold == null:
		print("DONE fails=", fails)
		get_tree().quit(1)
		return
	hold.fast = true
	put(Places.arrival(0) + Vector3.UP * 0.05)
	await ticks(24)
	_check_rules()
	await _check_trigger()
	await _check_waves()
	await _check_crate()
	await _check_exit()
	for i in hold.site_count():
		if not Sites.is_post(i):
			await _check_open(i)
	await _check_rescue()
	await _check_ledger()
	for i in range(Sites.SITES.size(), Sites.SITES.size() + Sites.posts().size()):
		await _check_post(i)
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_rules() -> void:
	ok("fourteen major POIs and five checkpoints have a holdout generator", hold.site_count() == 19 and Sites.SITES.size() == 8 and Sites.posts().size() == 5, hold.site_count())
	var nests := hold.get_children().filter(func(node: Node) -> bool: return String(node.name).begins_with("HoldoutNest")).size()
	ok("each major holdout has sandbags and a boarded barricade", nests == 14, nests)
	ok("a holdout is three to five waves", hold.waves_total >= 3 and hold.waves_total <= 5, hold.waves_total)
	ok("GL Compatibility is untouched", ProjectSettings.get_setting("rendering/renderer/rendering_method") == "gl_compatibility")
	for i in hold.site_count():
		ok("%s generator sits on the ground" % Sites.title_of(i), hold.grounded(i), hold.generator_at(i))
	ok("holdout crate loot has no salvage filler", not Loot.crate_finds(hold.dice, []).any(func(row: Array) -> bool: return row[0] == "salvage"))
	for style: StringName in Interior.FINDS:
		var junk := false
		for row: Array in Interior.FINDS[style]:
			if row[0] == "salvage":
				junk = true
		ok("%s container drops no salvage filler" % style, not junk)
	ok("a far start is refused", not hold.start(0, hold.generator_at(0) + Vector3(20, 0, 0)))


func _check_trigger() -> void:
	var at: Vector3 = hold.generator_at(0)
	p._open_ground(at + Vector3.UP * 0.12)
	put(at + Vector3(0.4, 0.12, 1.2))
	await ticks(16)
	face(p.zone.to_global(at) - p.player.global_position)
	await ticks(8)
	ok("the player left the vault for Main Town", not p.vaults.inside(), here())
	await look_for("HOLDOUT")
	ok("the idle generator offers a start", "HOLDOUT" in hold.offered() or "START HOLDOUT" in hold.offered(), [hold.offered(), here(), at])
	var cash_before: int = p.trading.hardware
	await press()
	await ticks(8)
	ok("[E] fires up the holdout generator", hold.running() and hold.phase == Holdouts.Phase.LIVE, hold.phase)
	ok("the worklight floods the POI", hold.flood_lit())
	ok("the generator hums", hold.humming())
	ok("wave 1 is live", hold.wave == 1, hold.wave)
	ok("the first wave banner is up", "WAVE 1" in hold.hud.last_banner or "HOLDOUT" in hold.hud.last_banner, hold.hud.last_banner)
	await ticks(12)
	ok("the wave and what is left of it are on the screen", hold.hud.standing().begins_with("WAVE 1 / ") and hold.hud.standing().ends_with(" LEFT"), hold.hud.standing())
	ok("and the generator asks for no key", hold.offered() == "", hold.offered())
	var beside := here()
	put(at + Vector3(16.0, 0.12, 0.0))
	await ticks(12)
	ok("they stay up away from the generator", hold.hud.standing().begins_with("WAVE 1 / "), hold.hud.standing())
	put(at + Vector3(44.0, 0.12, 0.0))
	await ticks(12)
	ok("too far off it says to turn back", hold.running() and "GO BACK" in hold.hud.standing(), [hold.hud.standing(), here()])
	put(beside)
	await ticks(12)
	ok("wave 1 raises grounded zombies", hold.pack.size() >= 3, hold.pack.size())
	ok("those zombies stay human-scale", hold.human_scale())
	ok("no boss or giant is in the wave", hold.pack.all(func(z: Variant) -> bool: return is_instance_valid(z) and int(z.kind) != Zombie.Kind.BOSS and z.scale.distance_to(Vector3.ONE) < 0.01))
	ok("cash has not paid before the wave is cleared", p.trading.hardware == cash_before, [cash_before, p.trading.hardware])


func _check_waves() -> void:
	var cash_before: int = p.trading.hardware
	hold.clear_wave()
	await ticks(4)
	ok("clearing wave 1 pays cash", p.trading.hardware > cash_before, [cash_before, p.trading.hardware, hold.last_hardware])
	ok("a breather follows the wave", hold.phase == Holdouts.Phase.BREAK, hold.phase)
	var waited := 0.0
	while hold.phase == Holdouts.Phase.BREAK and waited < 2.0:
		await ticks(4)
		waited += 4.0 / 60.0
	ok("wave 2 starts after the breather", hold.phase == Holdouts.Phase.LIVE and hold.wave == 2, [hold.phase, hold.wave])
	ok("wave 2 is larger than wave 1", hold.pack.size() >= 4, hold.pack.size())
	ok("later waves press with infected hounds or wolves", hold.infected.size() >= 1, hold.infected.size())
	ok("wave 2 stays human-scale", hold.human_scale())
	# Finish the remaining waves.
	while hold.phase != Holdouts.Phase.DONE and hold.wave <= hold.waves_total:
		if hold.phase == Holdouts.Phase.LIVE:
			hold.clear_wave()
		await ticks(6)
		if hold.phase == Holdouts.Phase.IDLE:
			break
	ok("the holdout finishes after the last wave", hold.phase == Holdouts.Phase.DONE, [hold.phase, hold.wave])
	ok("finishing pays a cash bonus", hold.hardware_paid >= Loot.wave_pay(1) + Loot.FINISH_PAY, hold.hardware_paid)


func _check_crate() -> void:
	ok("an unlocked supply crate stands beside the generator", hold.crate_at().is_finite(), hold.crate_at())
	var crate_gap := hold.crate_at().distance_to(hold.generator_at(hold.active if hold.active >= 0 else 0))
	ok("the crate is right beside the generator", crate_gap < 3.0, crate_gap)
	var finds: Array = hold.crate_loot
	ok("the crate holds high-impact kit", finds.any(func(row: Array) -> bool: return row[0] == "swap") and finds.any(func(row: Array) -> bool: return row[0] == "fuel_can") and finds.any(func(row: Array) -> bool: return row[0] == "barricade") and finds.any(func(row: Array) -> bool: return row[0] == "medkit") and finds.any(func(row: Array) -> bool: return row[0] == "scrap"), finds)
	ok("the crate holds no salvage filler", not finds.any(func(row: Array) -> bool: return row[0] == "salvage"), finds)
	var cash_before: int = p.trading.hardware
	var scrap_before: int = p.trading.scrap
	if hold.crate_at().is_finite():
		put(hold.crate_at() + Vector3(0.2, 0.12, 1.1))
		await ticks(12)
		await turn_to(p.zone.to_global(hold.crate_at() + Vector3.UP * 0.35))
		await press()
		await ticks(8)
	ok("opening the crate throws out cash", Ground.amount(p, "swap") > 0 and p.trading.hardware == cash_before, [cash_before, p.trading.hardware])
	ok("and scrap", Ground.amount(p, "scrap") > 0 and p.trading.scrap == scrap_before, [scrap_before, p.trading.scrap])
	ok("the holdout resets after the crate is taken", hold.phase == Holdouts.Phase.IDLE and hold.alive() == 0 and not hold.crate_at().is_finite(), [hold.phase, hold.alive()])
	ok("the worklight goes out on reset", not hold.flood_lit() and not hold.humming())


func _check_exit() -> void:
	var at: Vector3 = hold.generator_at(1)
	p._open_ground(at + Vector3.UP * 0.12)
	put(at + Vector3(0.3, 0.12, 1.1))
	await ticks(12)
	ok("a second POI generator can start", hold.start(1, hold.generator_at(1)) and hold.running(), hold.phase)
	ok("the second holdout raises a wave", hold.alive() > 0, hold.alive())
	put(at + Vector3(80, 0.12, 0))
	await ticks(10)
	ok("walking out of the POI resets the holdout", hold.phase == Holdouts.Phase.IDLE and hold.alive() == 0, [hold.phase, hold.alive()])
	ok("exit leaves no crate behind", not hold.crate_at().is_finite())
	ok("exit quiets the generator", not hold.flood_lit() and not hold.humming())


## A place with buildings round the generator: nobody of any wave comes in inside one, and all of
## them can walk to it.
func _check_open(i: int) -> void:
	var title := Sites.title_of(i)
	var at := hold.generator_at(i)
	p._open_ground(at + Vector3.UP * 0.12)
	put(at + Vector3(0.4, 0.12, 1.3))
	await ticks(20)
	hold.rest.rows.clear()  # It was held before in this check. See qa_going_out.gd for the rests.
	put(at + Vector3(1.4, 0.12, 1.5))
	await ticks(40)
	await turn_to(p.zone.to_global(at + Vector3.UP * 0.6))
	ok("%s: the key is the generator's from its far corner too" % title, hold.offered() != "", hold.offered())
	ok("%s: the holdout starts" % title, hold.start(i, at), hold.phase)
	while hold.running():
		if hold.phase == Holdouts.Phase.LIVE:
			var walled := (hold.pack + hold.infected).filter(func(body: Node3D) -> bool: return not _in_open(body)).map(func(body: Node3D) -> Vector3: return p.zone.to_local(body.global_position) - at)
			ok("%s: nobody of wave %d starts in a building" % [title, hold.wave], walled.is_empty(), walled)
			if hold.wave == 4:
				await _let_in(title)
			hold.clear_wave()
		await ticks(6)
	ok("%s: it is held" % title, hold.phase == Holdouts.Phase.DONE, [hold.phase, hold.wave])
	hold.reset()
	await ticks(4)


## Under the sky, with nothing solid in its body.
func _in_open(body: Node3D) -> bool:
	return Ways._ground(p.zone.to_local(body.global_position), p.zone).is_finite()


## One that ends up in the ground or inside a wall comes in again.
func _check_rescue() -> void:
	var at := hold.generator_at(0)
	p._open_ground(at + Vector3.UP * 0.12)
	put(at + Vector3(0.4, 0.12, 1.3))
	await ticks(20)
	hold.rest.rows.clear()  # It was held before in this check. See qa_going_out.gd for the rests.
	hold.start(0, at)
	await ticks(4)
	var lost: Node3D = hold.pack[0]
	lost.set_physics_process(false)
	lost.global_position = p.zone.to_global(at + Vector3(6.0, -4.0, 6.0))
	var health: float = lost.health
	var seconds := 0.0
	while lost.global_position.y < p.zone.to_global(at).y - 1.0 and seconds < 20.0:
		p.player.health = 100.0
		await ticks(6)
		seconds += 0.1
	ok("one that nobody can get at comes in again", _in_open(lost) and seconds < 14.0, [seconds, p.zone.to_local(lost.global_position) - at])
	ok("not beside the player, and no healthier", lost.global_position.distance_to(p.player.global_position) >= Ways.NOT_AT and lost.health == health, lost.global_position.distance_to(p.player.global_position))
	lost.set_physics_process(true)


## Playing alone, a kill in a wave is worth what any other is, and there are rounds between waves.
func _check_ledger() -> void:
	p.player.take_weapon("glock")
	p.player._ammo["glock"] = {"mag": 0, "reserve": 0}
	var scrap: int = p.trading.scrap
	var career: int = Career.zombie_kills
	var kills: int = p.player.kills
	var skill: float = p.skill_trees.practice.get("shooting", 0.0) + p.skill_trees.practice.get("brawling", 0.0)
	var count := hold.pack.size()
	for zombie: Node3D in hold.pack.duplicate():
		p.player.match_hit.call(zombie, 60.0, Zombie.Zone.BODY)
	await ticks(4)
	ok("solo kills pay scrap", p.trading.scrap >= scrap + count * 2, p.trading.scrap - scrap)
	ok("and count for the career", Career.zombie_kills == career + count and p.player.kills >= kills + count, Career.zombie_kills - career)
	ok("and are practice", p.skill_trees.practice.get("shooting", 0.0) + p.skill_trees.practice.get("brawling", 0.0) > skill)
	ok("a cleared wave brings pistol rounds", p.player._ammo["glock"]["reserve"] == 51, p.player._ammo["glock"])
	hold.reset()
	p.player._ammo["glock"] = {"mag": 0, "reserve": 0}
	p.player.health = 0.0
	p.player.dying = true
	p._go_home()
	ok("who dies with an empty gun wakes up with a loaded pistol", p.player.weapon == "glock" and p.player._ammo["glock"]["mag"] == p.player.mag_capacity("glock") and p.player._ammo["glock"]["reserve"] >= 51, p.player._ammo["glock"])
	await ticks(10)


## A checkpoint: it stands on the yard with room round it, the key starts it, every wave gets in
## to it from outside, and its crate can be opened.
func _check_post(i: int) -> void:
	var title := Sites.title_of(i)
	var at: Vector3 = hold.generator_at(i)
	var turn := Basis(Vector3.UP, Sites.yaw_of(i))
	put(at + turn * Vector3(0.0, 0.15, -1.6))
	await ticks(20)
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	for spot: Vector3 in [at, Sites.crate_of(i)]:
		var down := PhysicsRayQueryParameters3D.create(p.zone.to_global(spot + Vector3.UP * 0.6), p.zone.to_global(spot + Vector3.DOWN * 0.6), 1)
		var hit := space.intersect_ray(down)
		ok("%s: it stands on the yard" % title, not hit.is_empty() and absf(p.zone.to_local(hit["position"]).y - spot.y) < 0.06, hit.get("position"))
	ok("%s: nothing stands in it" % title, _room(at, Vector3(1.6, 1.6, 1.1), turn) and _room(Sites.crate_of(i), Vector3(1.56, 1.0, 1.1), turn))
	for n in Sites.POST_WAYS.size():
		ok("%s: way in %d is open" % [title, n], _room(Sites.way_in(i, n, 8), Vector3(0.7, 1.4, 0.7), turn))
	face(p.zone.to_global(at) - p.player.global_position)
	await ticks(6)
	await look_for("START HOLDOUT GENERATOR")
	ok("%s: the key is for the generator" % title, hold.offered().ends_with("START HOLDOUT GENERATOR"), hold.offered())
	await press()
	ok("%s: and starts it" % title, hold.running() and hold.active == i and hold.flood_lit(), hold.phase)
	while hold.running():
		if hold.phase == Holdouts.Phase.LIVE and hold.wave in [1, 4]:
			await _let_in(title)
		if hold.phase == Holdouts.Phase.LIVE:
			hold.clear_wave()
		await ticks(6)
	ok("%s: it is held after four waves" % title, hold.phase == Holdouts.Phase.DONE, [hold.phase, hold.wave])
	ok("%s: the crate has army kit" % title, hold.crate_loot.any(func(row: Array) -> bool: return row[0] == "armor") and hold.crate_loot.any(func(row: Array) -> bool: return row[0] == "ammo"), hold.crate_loot)
	put(hold.crate_at() + turn * Vector3(0.0, 0.15, -1.3))
	await ticks(10)
	Ground.clear(p)
	await turn_to(p.zone.to_global(hold.crate_at() + Vector3.UP * 0.35))
	await press()
	await ticks(6)
	ok("%s: the crate opens and it is quiet again" % title, Ground.amount(p, "swap") > 0 and hold.phase == Holdouts.Phase.IDLE, [hold.phase, Ground.amount(p, "swap")])


## Waits for the whole wave to get to somebody at the generator.
func _let_in(title: String) -> void:
	var came := {}
	var all: Array = hold.pack + hold.infected
	for step in 45 * 60:
		p.player.health = 100.0
		for zombie: Variant in all:
			if is_instance_valid(zombie) and not zombie.dead and zombie.global_position.distance_to(p.player.global_position) < 3.4:
				came[zombie] = true
		if came.size() == all.size():
			break
		await get_tree().physics_frame
	var lost := all.filter(func(zombie: Variant) -> bool: return is_instance_valid(zombie) and not came.has(zombie)).map(func(zombie: Node3D) -> Vector3: return Basis(Vector3.UP, -Sites.yaw_of(hold.active)) * (p.zone.to_local(zombie.global_position) - hold.generator_at(hold.active)) + Sites.POST_AT)
	ok("%s: all of wave %d gets in" % [title, hold.wave], came.size() == all.size(), lost)


## Nothing solid in a box that stands on this spot.
func _room(at: Vector3, size: Vector3, turn: Basis) -> bool:
	var box := BoxShape3D.new()
	box.size = size
	var look := PhysicsShapeQueryParameters3D.new()
	look.shape = box
	look.collision_mask = 1
	look.exclude = [p.player.get_rid()]
	for view: Node3D in hold.views:  # The generator itself may stand there.
		look.exclude += [(view.get_node(^"Solid") as StaticBody3D).get_rid()]
	look.transform = Transform3D(turn, p.zone.to_global(at + Vector3.UP * (size.y * 0.5 + 0.35)))
	return p.get_world_3d().direct_space_state.intersect_shape(look, 1).is_empty()


func press() -> void:
	Input.action_press("interact")
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release("interact")
	await get_tree().process_frame
	await ticks(2)
