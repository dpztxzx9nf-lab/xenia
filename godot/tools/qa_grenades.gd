extends "res://tools/qa_melee_combat.gd"
## The M79, the six-shot launcher and their 40 mm grenades, fired alone with real presses in the
## open world: where they land, what they hurt, how they load and where the rounds come from.
## godot --headless --fixed-fps 60 --path godot res://tools/qa_grenades.tscn -- --no-signin

const Grenade := preload("res://scripts/grenade_round.gd")
const Crates := preload("res://scripts/world_gen/world_loot_crates.gd")


func _ready() -> void:
	seed(7)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	brawl = p.player.brawl
	await field()
	await _check_flight()
	await _check_near()
	await _check_loading()
	await _check_shared()
	await _check_found()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func spare(kind: String) -> int:
	return int(p.player._ammo[kind]["reserve"])


func flying() -> Node3D:
	for node in p.find_children("*", "Node3D", true, false):
		if node.get_script() == Grenade:
			return node
	return null


## Press once, and follow the grenade. Returns where it went off and how long it took.
func shoot() -> Array:
	attack(true)
	await ticks(2)
	attack(false)
	var round_: Node3D = null
	for i in 20:
		round_ = flying()
		if round_:
			break
		await get_tree().physics_frame
	if round_ == null:
		return []
	var at := round_.global_position
	var steps := 0
	while is_instance_valid(round_) and round_._alive and steps < 400:
		at = round_.global_position
		steps += 1
		await get_tree().physics_frame
	return [at, steps / 60.0]


func _check_flight() -> void:
	p.player.give_weapon("m79")
	await ticks(40)
	ok("the M79 is in hand", p.player.weapon == "m79" and p.player._ammo["m79"]["mag"] == 1, p.player._ammo.get("m79"))
	var zombie := dummy(25.0)
	var beside := dummy(26.6)
	var clear := dummy(38.0)
	await ticks(6)
	var full: Array = [zombie.health, beside.health, clear.health]
	var from: Vector3 = p.player.global_position
	await turn_to(zombie.global_position + Vector3.UP * 1.1)
	var went: Array = await shoot()
	ok("a grenade comes out", not went.is_empty())
	if went.is_empty():
		return
	ok("it bursts at the one aimed at, 25 m away", absf(from.distance_to(went[0]) - 25.0) < 2.5, "%.1f m in %.2f s" % [from.distance_to(went[0]), went[1]])
	ok("it is a lob, slower than a bullet", went[1] > 0.3 and went[1] < 0.8, went[1])
	await ticks(4)
	ok("the one it hits is hurt", not is_instance_valid(zombie) or zombie.dead or zombie.health < full[0])
	ok("the one beside it as well", not is_instance_valid(beside) or beside.dead or beside.health < full[1])
	ok("the one 13 m on is not", is_instance_valid(clear) and clear.health == full[2])
	ok("it is the lighter explosive", Weapons.spec("m79")["damage"] < Weapons.spec("rpg")["damage"] and Weapons.spec("m79")["splash"] < Weapons.spec("rpg")["splash"])


func _check_near() -> void:
	await field()
	p.player._ammo["m79"]["mag"] = 1
	p.player.camera_rig.pitch = -1.1
	await ticks(20)
	var before: float = p.player.health
	var went: Array = await shoot()
	ok("at the shooter's own feet it bounces first", not went.is_empty() and went[1] > 0.9, went)
	print("      own health %.1f to %.1f" % [before, p.player.health])


func _check_loading() -> void:
	await field()
	for row: Array in [["m79", 1, 0], ["mgl", 6, 2]]:
		var kind: String = row[0]
		p.player.give_weapon(kind)
		await ticks(40)
		p.player._ammo[kind] = {"mag": row[2], "reserve": 9}
		await ticks(2)
		var cases: int = p.player._next_casing
		p.player._start_reload()
		var long: float = p.player.reload_time()
		ok("%s starts to load" % kind, p.player.reload_phase() >= 0.0, long)
		var done: bool = await until(func() -> bool: return p.player._ammo[kind]["mag"] == row[1], long + 1.0)
		await ticks(6)
		ok("%s is full again" % kind, done and spare(kind) == 9 - (row[1] - row[2]), p.player._ammo[kind])
		ok("%s threw out what was fired" % kind, posmod(p.player._next_casing - cases, p.player._casings.size()) == row[1] - row[2], posmod(p.player._next_casing - cases, p.player._casings.size()))
	ok("it hangs open for a moment after the last one", p.player.reload_phase() > 0.0)
	await until(func() -> bool: return p.player.reload_phase() < 0.0, 3.0)
	p.player.camera_rig.pitch = 0.1
	var shots := 0
	for i in 6:
		shots += 0 if (await shoot()).is_empty() else 1
		await ticks(30)
	ok("the six-shot fires six", shots == 6 and p.player._ammo["mgl"]["mag"] == 0, [shots, p.player._ammo["mgl"]])


func _check_shared() -> void:
	p.player._reload_left = 0.0
	ok("both launchers are carried", "m79" in p.player.owned_weapons and "mgl" in p.player.owned_weapons, p.player.owned_weapons)
	await ticks(200)
	p.player._ammo["mgl"]["reserve"] = 7
	await ticks(3)
	ok("they feed from one pouch", spare("m79") == 7 and spare("mgl") == 7, [spare("m79"), spare("mgl")])
	p.player.add_rounds("m79", 3)
	await ticks(3)
	ok("a find counts once for both", spare("m79") == 10 and spare("mgl") == 10, [spare("m79"), spare("mgl")])
	ok("one put away takes no rounds along", p.player.spare_with("m79") == 0)
	p.player.drop_weapon("m79")
	await ticks(3)
	ok("the other keeps them", spare("mgl") == 10, spare("mgl"))
	ok("and now they go with it", p.player.spare_with("mgl") == 10)


func _check_found() -> void:
	var loot: Node = p.loot
	var spill: GDScript = load("res://scripts/world_gen/loot_spill.gd")
	var at: Vector3 = p.player.global_position + Vector3(1.2, 0.3, 0.0)
	var made: Variant = spill.put(p, ["40mm", 2], at, at)
	await ticks(10)
	var lies: Node3D = null
	for node in loot.get_children():
		if node.get_script() == Pickup and node.which == "m79" and node.kind == Pickup.Kind.AMMO:
			lies = node
	ok("grenades lie about as grenades", lies != null, made)
	if lies == null:
		return
	ok("a launcher takes them in", loot.take(lies) and spare("mgl") == 12, p.player._ammo.get("mgl"))
	await ticks(3)
	p.player.drop_weapon("mgl")
	await ticks(3)
	ok("no launcher is carried now", p.player.gun_for("40mm") == "")
	var says: String = loot._take_own_kind("40mm", 3)
	ok("without one they go to the backpack", "backpack" in says, says)
	await _check_boot()
	ok("other rounds never turn into rockets or grenades", Crates.ammo_name("mgl") == "40mm Grenades")


## Grenades put in a vehicle come out for whichever launcher is carried, and a launcher found while its
## round is already shared does not get its first grenade for nothing.
func _check_boot() -> void:
	var boot: RefCounted = load("res://scripts/vehicles/vehicle_trunk.gd").new()
	boot.put({"id": "ammo", "n": 4, "weapon": "m79"})
	var kit: Node = p.find_children("*", "", true, false).filter(func(node: Node) -> bool: return node.has_method("stow_weapon"))[0]
	ok("without a launcher they stay in the vehicle", not kit._take_ammo(boot, 0) and boot.slots.size() == 1)
	p.player.take_weapon("mgl", 0)
	await ticks(3)
	p.player._ammo["mgl"]["reserve"] = 2
	await ticks(3)
	ok("the six-shot launcher takes them out", kit._take_ammo(boot, 0) and boot.slots.is_empty() and spare("mgl") == 6, spare("mgl"))
	await ticks(3)
	p.player.take_weapon("m79", 0)
	p.player._ammo["m79"]["reserve"] = 6
	await ticks(3)
	p.player._ammo["m79"]["reserve"] = 5
	await ticks(3)
	ok("the first grenade out of a new launcher counts", spare("m79") == 5 and spare("mgl") == 5, [spare("m79"), spare("mgl")])
