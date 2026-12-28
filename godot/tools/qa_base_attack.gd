extends Node
## Attacks of infected on a base, in the player's own world: when one comes and when not, the
## warning, waves that break the wall and the machines, repairs, pay, and what is kept on disk.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_base_attack.tscn -- --no-signin

const Bases := preload("res://scripts/player_bases/player_bases_manager.gd")
const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Attacks := preload("res://scripts/player_bases/base_attack.gd")
const Watch := preload("res://scripts/player_bases/base_attack_watch.gd")
const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Zombie := preload("res://scripts/zombie.gd")

const SAVE := "user://qa_base_attack.json"
const SKILL_SAVE := "user://qa_base_attack_skills.json"

var fails := 0
var p: Node3D
var bases: Bases
var watch: Watch


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		p.player.health = 100.0
		await get_tree().physics_frame


func until(done: Callable, most: int) -> bool:
	for i in most:
		if done.call():
			return true
		await ticks(1)
	return done.call()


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
	watch = bases.watch
	for pack: Dictionary in p._packs:
		pack["rest"] = 1e9
	_check_words()
	await _check_when()
	await _check_walls()
	await _check_machines()
	await _check_gate()
	await _check_wreck()
	await _check_leave()
	await _check_won()
	await _check_turret()
	_check_disk()
	p.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_wipe()
	Save.path = Save.DEFAULT
	SkillTrees.save_override = ""
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_words() -> void:
	ok("only real parts are parts", Catalog.is_part("w0") and Catalog.is_part("w27") and Catalog.is_part("b7") and not Catalog.is_part("w28") and not Catalog.is_part("b8") and not Catalog.is_part("w-1") and not Catalog.is_part("w01") and not Catalog.is_part("x1") and not Catalog.is_part(3))
	var row := Rules.clean({"uid": "0123456789abcdef", "at": [0, 0, 0], "yaw": 0.0, "wear": {"w3": 100, "w5": 250, "b2": 12.0, "b9": 50, "w6": 0, "w7": "x"}})
	ok("wear from another game is checked", row["wear"] == {"w3": 100, "w5": 100, "b2": 12}, row.get("wear"))
	ok("a bigger base draws more of them", Attacks.waves_of(2) < Attacks.waves_of(18) and Attacks.wave_of(1, 18, 1).size() > Attacks.wave_of(1, 2, 1).size() and Attacks.wave_of(1, 8, 3).size() > Attacks.wave_of(1, 8, 1).size())
	print("WAVES ", [1, 6, 7, 12, 18].map(func(worth: int) -> Array: return [worth, range(1, Attacks.waves_of(worth) + 1).map(func(n: int) -> int: return Attacks.wave_of(n, worth, 1).size())]))


func stand(spot: Vector3) -> void:
	p.player.global_position = p._open_ground(spot)
	p.player.velocity = Vector3.ZERO
	p._snap_footing()
	await ticks(4)


func _spot() -> Vector3:
	for spot: Vector3 in [Places.stand([&"camp", 160.0, 120.0]), Places.stand([&"camp", 48.0, 36.0]), Places.stand([&"main_street", 70.0, 55.0])]:
		if bases.valid_surface(spot)["ok"]:
			return spot
	return Places.stand([&"camp", 200.0, 60.0])


func _due() -> void:
	watch.wait = 0.0
	watch._asked = 0.0
	watch._home_for = 1e6
	watch.attacks._rested.clear()


func _check_when() -> void:
	var spot := _spot()
	await stand(spot)
	ok("a core stands", bases.plant_core(spot), bases.last_error)
	p.trading.add_cash(9000, "QA")
	p.trading.add_scrap(3000, "QA")
	_due()
	await ticks(20)
	ok("nobody comes for a bare core", watch.rows.is_empty())
	ok("walls and machines go up", bases.place_or_upgrade("walls", -1) and bases.place_or_upgrade("generator", 0) and bases.place_or_upgrade("vault", 4) and bases.place_or_upgrade("garage", 6), bases.last_error)
	watch.wait = Watch.FIRST
	await ticks(60)
	ok("the wait runs while the player plays", watch.wait < Watch.FIRST - 0.5, watch.wait)
	await stand(spot + Vector3(140, 0, 0))
	_due()
	watch._home_for = 0.0
	await ticks(90)
	ok("nobody comes while the owner is away", watch.rows.is_empty() and watch.wait == 0.0)
	await stand(spot + Vector3(2, 0, 5))
	_due()
	watch.attacks.warning = 1.0
	watch.attacks.between = 1.0
	await ticks(20)
	ok("one is announced once they are home", watch.rows.size() == 1 and watch.rows[0][1] == Attacks.Phase.WARN and watch.hud.standing().contains("ARRIVE"), [watch.rows, watch.hud.standing()])
	ok("and the next one is a good while off", watch.wait > Watch.LEAST - 5.0, watch.wait)


func attackers() -> Array:
	return p._zombies.values().filter(func(each: Node3D) -> bool: return is_instance_valid(each) and each.siege != null and not each.dead)


func inside(each: Node3D) -> bool:
	return bases.walls_in(p.zone.to_local(each.global_position))


func kill_all() -> void:
	for each: Node3D in attackers():
		p._land_hit(0, each.arena_id, 6.0, Zombie.Zone.BODY)
		p._land_hit(0, each.arena_id, 6.0, Zombie.Zone.BODY)
		p._land_hit(0, each.arena_id, 6.0, Zombie.Zone.BODY)


func _check_walls() -> void:
	ok("the first wave comes", await until(func() -> bool: return attackers().size() >= 3, 600), attackers().size())
	ok("from outside", not attackers().any(inside))
	var from := Engine.get_physics_frames()
	ok("they beat at the wall", await until(func() -> bool: return bases.wear.keys().any(func(part: String) -> bool: return part.begins_with("w")), 3000), bases.wear)
	var began := Engine.get_physics_frames()
	ok("nobody is inside before something breaks", not attackers().any(inside))
	ok("a section breaks in the end", await until(func() -> bool: return not bases.gaps().is_empty(), 9000), bases.wear)
	print("TIME walk %.0f s, then %.0f s until the wall broke" % [(began - from) / 60.0, (Engine.get_physics_frames() - began) / 60.0])
	ok("and they come in through it", await until(func() -> bool: return attackers().any(inside), 1800), bases.gaps().size())


func _check_machines() -> void:
	# They would all go for a player who is within their reach.
	await stand(bases._at + Vector3(38, 0, 0))
	ok("then a machine breaks", await until(func() -> bool: return not bases.works("generator") or not bases.works("vault") or not bases.works("garage"), 9000), bases.wear)
	await stand(bases._at + Vector3(2, 0, 5))
	for i in 3:
		bases.suffer([["b0", 400.0], ["b0", 400.0]])
	ok("a broken generator powers nothing and the rig stands still", not bases.powered())
	bases.rig_cash = 5.0
	await ticks(30)
	ok("what was in the rig is still there", bases.rig_cash == 5.0 and bases.tier_of("generator") == 1)
	kill_all()
	await ticks(2)
	kill_all()
	ok("the next wave follows", await until(func() -> bool: kill_all(); return not watch.rows.is_empty() and watch.rows[0][2] >= 2, 1200), watch.rows)
	ok("there is no repairing right beside one", await until(func() -> bool: return attackers().size() > 0, 300) and watch.crowded(p.zone.to_local(attackers()[0].global_position)))
	bases.builder.show_builder()
	var shut: bool = bases.builder._mend.disabled and watch.fighting(bases)
	await until(func() -> bool: kill_all(); return not watch.fighting(bases), 2400)
	await ticks(3)
	ok("an open builder offers repairs as soon as the wave is over", shut and bases.builder.open and not watch.fighting(bases) and not bases.builder._mend.disabled, bases.builder._mend.text)
	bases.builder.close()
	await until(func() -> bool: kill_all(); return watch.rows.is_empty(), 2400)
	var cash := int(p.trading.cash)
	var price := bases.mend_price("b0")
	ok("repairs cost half of what was paid at most", price.x > 0 and price.x <= ceili(bases.priced_cash("generator", 1) * 0.5) and bases.mend("b0") and int(p.trading.cash) == cash - price.x, price)
	ok("and the generator runs again", bases.powered())
	var all := bases.mend_price()
	ok("everything at once", bases.mend() and bases.wear.is_empty() and bases.gaps().is_empty(), all)
	await stand(bases._at + Vector3(2, 0, 5))
	bases.suffer([["w5", 9999.0], ["w5", 9999.0]])
	ok("one that is up to a whole blow at a time", bases.stage_of("w5") >= 1, bases.wear)
	bases.mend()


func _begin() -> void:
	watch.attacks.rows.clear()
	watch._spread()
	_due()
	await until(func() -> bool: return not watch.rows.is_empty() and watch.rows[0][1] == Attacks.Phase.LIVE, 600)


func _check_gate() -> void:
	bases.gate_locked = false
	bases._raise()
	await stand(bases._at + Vector3(2, 0, 5))
	await _begin()
	# Those that come in by the gate side.
	watch.attacks.rows[0]["side"] = atan2(cos(bases._yaw), sin(bases._yaw))
	ok("an open gate lets them in", await until(func() -> bool: return attackers().any(inside), 3000), bases.wear)
	await until(func() -> bool: kill_all(); return watch.rows.is_empty(), 2400)
	for i in 4:
		bases.suffer([["w%d" % Catalog.GATE, 400.0]])
	bases.toggle_gate()
	ok("a broken gate cannot be shut", not bases.gate_locked and bases.last_error.contains("Repair"), bases.last_error)
	bases.mend()
	bases.toggle_gate()
	ok("once it is repaired it can", bases.gate_locked)


## Only the vault still runs, and a wreck stands right between it and an attacker.
func _check_wreck() -> void:
	await stand(bases._at + Vector3(26, 0, 0))
	await _begin()
	await until(func() -> bool: return not attackers().is_empty(), 600)
	bases.wear = {"b0": 100.0, "b6": 100.0}
	bases._show_wear()
	var one: CharacterBody3D = attackers()[0]
	watch.attacks.rows[0]["due"].clear()
	for each: Node3D in attackers():
		if each != one:
			for i in 3:
				p._land_hit(0, each.arena_id, 6.0, Zombie.Zone.BODY)
	var core: Vector3 = bases.core_at()
	var spot: Vector3 = core + (bases.bay_spot(0) - core).slide(Vector3.UP).normalized() * 10.2
	spot.y = Places.height_at(spot.x, spot.z) + 0.05
	one.global_position = p.zone.to_global(spot)
	one.velocity = Vector3.ZERO
	await ticks(30)
	var behind: bool = inside(one) and one.siege == bases
	var from := Engine.get_physics_frames()
	var got_by: bool = await until(func() -> bool: return bases.wear.has("b4"), 1500)
	ok("an attacker walks round a wreck to what still runs", behind and got_by, [behind, bases.wear, p.zone.to_local(one.global_position) - core])
	print("TIME round the wreck %.0f s" % ((Engine.get_physics_frames() - from) / 60.0))
	await until(func() -> bool: kill_all(); return watch.rows.is_empty(), 2400)
	bases.mend()


func _check_leave() -> void:
	await _begin()
	await until(func() -> bool: return attackers().size() >= 3, 600)
	var here := attackers().size()
	watch.take_over()
	ok("whoever takes over the world carries on with it", attackers().size() == here and watch.attacks.rows[0]["held"].size() == here and watch.attacks.left_of(0) == watch.rows[0][4], here)
	await stand(bases._at + Vector3(150, 0, 0))
	ok("they give up once nobody is home", await until(func() -> bool: return watch.attacks.rows.is_empty(), 1800))
	ok("and are gone", attackers().is_empty())
	var kept := bases.wear.duplicate()
	await ticks(300)
	ok("nothing more happens to the base", bases.wear == kept)
	bases.mend()


func _check_won() -> void:
	await stand(bases._at + Vector3(2, 0, 5))
	await _begin()
	var cash := int(p.trading.cash)
	watch.paid = Vector2i.ZERO
	await until(func() -> bool: kill_all(); return watch.rows.is_empty(), 3600)
	ok("holding out pays", watch.paid == Vector2i(Watch.PAY_WAVE, Watch.PAY_SCRAP) * Attacks.waves_of(bases.worth()) and int(p.trading.cash) >= cash + watch.paid.x, [watch.paid, int(p.trading.cash) - cash])
	_due()
	watch.attacks._rested[0] = 100.0
	await ticks(20)
	ok("two never come right after each other", watch.rows.is_empty())


func _check_turret() -> void:
	ok("a turret goes up", bases.place_or_upgrade("turret", 2), bases.last_error)
	await _begin()
	watch.attacks.rows[0]["side"] = -bases._yaw  # The side of bay 2. It does not reach across the yard.
	var met := {}
	var done := await until(func() -> bool:
		for each: Node3D in attackers():
			met[each.arena_id] = true
		return watch.rows.is_empty() or watch.rows[0][1] == Attacks.Phase.BREAK, 6000)
	ok("a turret alone can hold off a small first wave, and leaves no dead on the books", done and p._zombies.values().all(func(each: Variant) -> bool: return is_instance_valid(each) and not each.dead), [met.size(), bases.wear])
	await until(func() -> bool: kill_all(); return watch.rows.is_empty(), 3600)


func _check_disk() -> void:
	bases.suffer([["w9", 200.0], ["b4", 100.0]])
	watch.wait = 333.0
	bases.save_state()
	var was := bases._packed_wear()
	bases.wear = {}
	watch.wait = 0.0
	bases.load_state()
	ok("damage and the wait are kept on disk", bases._packed_wear() == was and was.size() >= 2 and watch.wait == 333.0, [was, watch.wait])
	var told: String = JSON.stringify(bases.pack())
	for i in Catalog.SECTIONS:
		bases.wear["w%d" % i] = 100.0
	for i in Rules.MOST_CREW:
		bases.crew["%016x" % i] = "Sixteen Letters."
	ok("the fullest base still fits in one message", JSON.stringify(bases.pack()).length() < 3000, [told.length(), JSON.stringify(bases.pack()).length()])
