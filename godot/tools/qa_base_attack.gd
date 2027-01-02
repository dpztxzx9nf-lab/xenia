extends Node
## Infected that come for a base, in the player's own world: what draws them and what does not, the
## walk there, walls and machines that break, repairs, pay, and what is kept on disk.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_base_attack.tscn -- --no-signin

const Bases := preload("res://scripts/player_bases/player_bases_manager.gd")
const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Attacks := preload("res://scripts/player_bases/base_attack.gd")
const Watch := preload("res://scripts/player_bases/base_attack_watch.gd")
const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")
const Draw := preload("res://scripts/player_bases/base_draw.gd")
const PackLife := preload("res://scripts/world_gen/pack_life.gd")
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
	_check_life()
	_check_words()
	await _check_when()
	await _check_walls()
	await _check_machines()
	await _check_gate()
	await _check_wreck()
	await _check_leave()
	await _check_won()
	await _check_handed_over()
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
	ok("only real parts are parts", Catalog.is_part("w0") and Catalog.is_part("w27") and Catalog.is_part("b7") and not Catalog.is_part("w28") and Catalog.is_part("b15") and not Catalog.is_part("b16") and not Catalog.is_part("w-1") and not Catalog.is_part("w01") and not Catalog.is_part("x1") and not Catalog.is_part(3))
	var row := Rules.clean({"uid": "0123456789abcdef", "at": [0, 0, 0], "yaw": 0.0, "wear": {"w3": 100, "w5": 250, "b2": 12.0, "b16": 50, "w6": 0, "w7": "x"}})
	ok("wear from another game is checked", row["wear"] == {"w3": 100, "w5": 100, "b2": 12}, row.get("wear"))


func _check_life() -> void:
	var pack := {"count": 4}
	ok("a pack that met nobody is whole", PackLife.living(pack) == 4.0 and PackLife.wake(pack, 1) == 4)
	PackLife.settle(pack, 1)
	ok("those who died are missing there", PackLife.living(pack) == 1.0 and not PackLife.may_wake(pack), pack)
	PackLife.drift(pack, PackLife.DRIFT * 1.5)
	ok("others drift in", PackLife.living(pack) == 2.5 and PackLife.may_wake(pack) and PackLife.wake(pack, 1) == 2, pack)
	PackLife.drift(pack, 1e6)
	ok("but never more than there were", PackLife.living(pack) == 4.0)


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


func draw() -> Draw:
	return watch.attacks.draw


## Lets the base be heard for this long at once, in steps of a second. Nobody walks meanwhile.
func listen(seconds: int) -> Array:
	var gone: Array = []
	for i in seconds:
		gone.append_array(draw().listen(0, bases, 1.0, true, 14))
	return gone


func _near_packs(reach: float) -> Array:
	return range(p._packs.size()).filter(func(i: int) -> bool: return PackLife.settled(i) and Attacks._flat(p._packs[i]["at"], bases._at) < reach)


func _check_when() -> void:
	var spot := _spot()
	await stand(spot)
	ok("a core stands", bases.plant_core(spot), bases.last_error)
	bases.rank = 5  # Older checks still fill every bay.
	p.trading.add_hardware(9000, "QA")
	p.trading.add_scrap(3000, "QA")
	WorldStimuli.darkness = 0.0
	ok("a bare core gives nothing away", draw().signals(0, bases).is_empty())
	ok("walls and machines go up", bases.place_or_upgrade("walls", -1) and bases.place_or_upgrade("vault", 4) and bases.place_or_upgrade("garage", 6), bases.last_error)
	ok("walls, a vault and a garage make no noise, so nobody comes in an hour", draw().quiet(0, bases) and listen(3600).is_empty())
	ok("a generator goes up", bases.place_or_upgrade("generator", 0), bases.last_error)
	WorldStimuli.darkness = 0.0
	var given := draw().signals(0, bases)
	ok("by day it is only heard", given.keys() == [Draw.Cause.GENERATOR], given)
	WorldStimuli.darkness = 1.0
	ok("by night it is seen as well", draw().signals(0, bases).has(Draw.Cause.LIGHTS) and draw().signals(0, bases)[Draw.Cause.GENERATOR] > given[Draw.Cause.GENERATOR])
	print("PACKS within earshot by day ", _near_packs(given[Draw.Cause.GENERATOR]).map(func(i: int) -> int: return roundi(Attacks._flat(p._packs[i]["at"], bases._at))))
	bases.toggle_power()
	ok("shut down, it is neither, and nothing has power", draw().quiet(0, bases) and not bases.powered() and listen(3600).is_empty())
	bases.toggle_power()
	WorldStimuli.darkness = 0.0
	# Without a pack in earshot there would be nothing to see here.
	var pack: Dictionary = p._packs[0]
	var was: Vector3 = pack["at"]
	pack["at"] = bases._at + Vector3(100, 0, 0)
	draw().packs = p._packs
	draw().heed.clear()
	var first := 0
	var went: Array = []
	while went.is_empty() and first < 7200:
		went = listen(10)
		first += 10
	print("TIME the first set out after %.0f min of the generator" % (first / 60.0))
	ok("a generator draws them in the end", went.size() > 0 and went[0]["cause"] == Draw.Cause.GENERATOR and first > 240, [went, first])
	draw().heed.clear()
	var shots := 0
	went = []
	while went.is_empty() and shots < 7200:
		draw().noise(0, Draw.Cause.SHOTS, WorldStimuli.RIFLE_RADIUS)
		went = listen(1)
		shots += 1
	ok("shooting draws them much sooner", went.size() > 0 and went[0]["cause"] == Draw.Cause.SHOTS and shots < first / 4, shots)
	draw().heed = {0: {0: 0.6}}
	bases.toggle_power()
	draw()._noises.clear()
	listen(600)
	ok("quiet for a while, it is forgotten", draw().heed[0].is_empty(), draw().heed)
	bases.toggle_power()
	draw().set_out(0, bases, {"pack": 0, "cause": Draw.Cause.GENERATOR, "n": 3}, 3)
	ok("those who go are missing where they lived", PackLife.living(pack) == float(pack["count"]) - 3.0 and draw().coming(0) == 3 and absf(draw().groups[0]["gap"] - 100.0) < 1.0)
	bases.toggle_power()
	for i in 60:
		draw().walk(0, bases, 1.0, true)
	ok("and go home once there is nothing to hear", draw().groups.is_empty() and PackLife.living(pack) == float(pack["count"]))
	bases.toggle_power()
	pack["at"] = was
	draw().heed.clear()
	await stand(spot + Vector3(140, 0, 0))
	draw().heed = {0: {0: 5.0}}
	await ticks(90)
	ok("nobody sets out while the owner is away", draw().groups.is_empty() and watch.rows.is_empty())
	draw().heed.clear()
	await stand(spot + Vector3(2, 0, 5))
	WorldStimuli.gunshot("m4", p.player.global_position, false, p.player)
	await ticks(20)
	ok("a shot in the yard is heard", draw().signals(0, bases).has(Draw.Cause.SHOTS), draw().signals(0, bases))
	send(4, 125.0)
	await ticks(260)
	ok("one hears of them once they are near, from where and why", watch.rows.size() == 1 and watch.rows[0][1] == Attacks.Phase.WARN and watch.hud.standing().contains(" m") and watch.hud._small.text.contains("generator"), [watch.rows, watch.hud.standing(), watch.hud._big.text, watch.hud._small.text])


## So many are on their way, and this near.
func send(many: int, gap: float, side := 0.7) -> void:
	draw().packs = p._packs
	draw().set_out(0, bases, {"pack": 0, "cause": Draw.Cause.GENERATOR, "n": 0}, many)
	draw().groups[-1]["gap"] = gap
	draw().groups[-1]["side"] = side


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
	ok("they come", await until(func() -> bool: return attackers().size() >= 4, 2400), attackers().size())
	var gaps: Array = attackers().map(func(each: Node3D) -> int: return roundi(Attacks._flat(p.zone.to_local(each.global_position), bases._at)))
	ok("walking in from far off", gaps.max() > 60, gaps)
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
	bases.rig_hardware = 5.0
	await ticks(30)
	ok("what was in the rig is still there", bases.rig_hardware == 5.0 and bases.tier_of("generator") == 1)
	kill_all()
	await ticks(2)
	kill_all()
	send(4, 88.0)
	await ticks(20)
	ok("more can follow", await until(func() -> bool: return attackers().size() >= 3, 1200), watch.rows)
	ok("there is no repairing right beside one", await until(func() -> bool: return attackers().size() > 0, 300) and watch.crowded(p.zone.to_local(attackers()[0].global_position)))
	await until(func() -> bool: return watch.fighting(bases), 3000)
	bases.builder.show_builder()
	var shut: bool = bases.builder._mend.disabled and watch.fighting(bases)
	await until(func() -> bool: kill_all(); return not watch.fighting(bases), 2400)
	await ticks(3)
	ok("an open builder offers repairs as soon as the wave is over", shut and bases.builder.open and not watch.fighting(bases) and not bases.builder._mend.disabled, bases.builder._mend.text)
	bases.builder.close()
	await until(func() -> bool: kill_all(); return watch.rows.is_empty(), 2400)
	var cash := int(p.trading.hardware)
	var price := bases.mend_price("b0")
	ok("repairs cost half of what was paid at most", price.x > 0 and price.x <= ceili(bases.priced_hardware("generator", 1) * 0.5) and bases.mend("b0") and int(p.trading.hardware) == cash - price.x, price)
	ok("and the generator runs again", bases.powered())
	var all := bases.mend_price()
	ok("everything at once", bases.mend() and bases.wear.is_empty() and bases.gaps().is_empty(), all)
	await stand(bases._at + Vector3(2, 0, 5))
	bases.suffer([["w5", 9999.0], ["w5", 9999.0]])
	ok("one that is up to a whole blow at a time", bases.stage_of("w5") >= 1, bases.wear)
	bases.mend()


func _begin(side := 0.7) -> void:
	await until(func() -> bool: kill_all(); return watch.rows.is_empty(), 2400)
	draw().groups.clear()
	draw().heed.clear()
	send(4, 85.0, side)
	await until(func() -> bool: return attackers().size() >= 4, 1200)


func _check_gate() -> void:
	bases.gate_locked = false
	bases._raise()
	await stand(bases._at + Vector3(2, 0, 5))
	await _begin(atan2(cos(bases._yaw), sin(bases._yaw)))  # By the gate side.
	ok("an open gate lets them in", await until(func() -> bool: return attackers().any(inside), 4500), bases.wear)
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
	ok("and are like any other infected again", attackers().is_empty())
	ok("which are put away with nobody near", await until(func() -> bool: return watch.attacks._strays.is_empty(), 300) and p._zombies.is_empty(), p._zombies.size())
	var kept := bases.wear.duplicate()
	await ticks(300)
	ok("nothing more happens to the base", bases.wear == kept)
	bases.mend()


func _check_won() -> void:
	await stand(bases._at + Vector3(2, 0, 5))
	await _begin()
	var cash := int(p.trading.hardware)
	watch.paid = Vector2i.ZERO
	await until(func() -> bool: kill_all(); return watch.rows.is_empty(), 3600)
	ok("holding out pays for each that came", watch.paid == Vector2i(roundi(Watch.PAY.x * 4), roundi(Watch.PAY.y * 4)) and int(p.trading.hardware) >= cash + watch.paid.x, [watch.paid, int(p.trading.hardware) - cash])
	bases.mend()  # A hole from before would let them in to whoever is there.
	await _begin()
	bases.toggle_power()
	draw()._noises.clear()
	p.player.global_position = p._open_ground(bases._at + Vector3(2, 0, 2))
	ok("they lose interest in a base that falls silent before they are at it", await until(func() -> bool: return attackers().is_empty() and watch.attacks.rows.is_empty(), int((Attacks.LOSES_IT + 12.0) * 60.0)) and watch.hud._big.text == "THEY LOST INTEREST", [watch.rows, watch.hud._big.text])
	bases.toggle_power()
	for id: int in p._zombies.keys():
		p._land_hit(0, id, 40.0, Zombie.Zone.BODY)
	bases.mend()
	# A section that has taken a beating draws them, though the way to it is longer.
	var core: Vector3 = bases.core_at()
	var weak: Vector3 = bases.part_spot("w1") + Catalog.section_out(1).rotated(Vector3.UP, bases._yaw) * 6.0
	bases.wear = {"w1": 60.0}
	var to: Vector3 = p.zone.to_local(watch.attacks._weak_spot(bases, weak + (core - bases.part_spot("w1")).slide(Vector3.UP).normalized().rotated(Vector3.UP, PI * 0.5) * 4.0, false))
	ok("they go for a section that gives way", Attacks._flat(to, bases.part_spot("w1")) < 2.0, to - core)
	bases.wear = {}
	ok("and straight on if the wall is sound", not watch.attacks._weak_spot(bases, weak, false).is_finite())


# On the relay another player's game may take over while they are still walking.
func _check_handed_over() -> void:
	await stand(bases._at + Vector3(2, 0, 5))
	await until(func() -> bool: kill_all(); return watch.rows.is_empty(), 2400)
	watch.attacks.forget()
	# Too far off yet for anybody to have been warned.
	send(4, 200.0)
	watch.walking = JSON.parse_string(JSON.stringify(draw().told()))
	watch.take_over()
	ok("those nobody was warned of are not lost to a new host", draw().coming(0) == 4 and watch.attacks.rows.is_empty() and watch.walking == [], draw().groups)
	watch.attacks.forget()
	# And if the base went with its owner, they are back where they lived.
	var home: Dictionary = p._packs[3]
	PackLife.take(home, 2)
	var living := PackLife.living(home)
	watch.attacks.adopt([], [[99, 3, 0, 4, 2, 200, 0.0]])
	ok("nor are those whose base is gone", draw().groups.is_empty() and PackLife.living(home) == living + 2.0, [living, PackLife.living(home)])
	send(4, 112.0)
	draw().groups[-1].merge({"pack": 3, "took": 2}, true)
	await until(func() -> bool: return not watch.attacks.rows.is_empty(), 300)
	var told: Array = JSON.parse_string(JSON.stringify([watch.attacks.pack(), draw().told()]))
	var gap := float(draw().groups[-1]["gap"])
	watch.attacks.adopt(told[0], told[1])
	ok("whoever takes over keeps those on their way", draw().groups.size() == 1 and draw().groups[0]["n"] == 4 and draw().groups[0]["pack"] == 3 and draw().groups[0]["took"] == 2 and absf(draw().groups[0]["gap"] - gap) < 6.0 and watch.attacks.rows.size() == 1, [told, draw().groups])
	ok("and they still arrive", await until(func() -> bool: return attackers().size() >= 4, int(60.0 * 60.0)), attackers().size())
	await until(func() -> bool: kill_all(); return watch.rows.is_empty(), 3600)
	var pack := {"count": 8, "gone": 5.5, "woke": 3, "had": 2.5}
	var heir := {"count": 8}
	PackLife.unpack(heir, JSON.parse_string(JSON.stringify(PackLife.packed(pack))))
	ok("and how many are left in a pack", PackLife.living(heir) == 2.5 and heir["woke"] == 3 and heir["had"] == 2.5, heir)


func _check_turret() -> void:
	ok("a turret goes up", bases.place_or_upgrade("turret", 2), bases.last_error)
	await _begin(-bases._yaw)  # The side of bay 2. It does not reach across the yard.
	var met := {}
	var done := await until(func() -> bool:
		for each: Node3D in attackers():
			met[each.arena_id] = true
		return watch.rows.is_empty(), 9000)
	ok("a turret alone can hold off a few of them, and leaves no dead on the books", done and p._zombies.values().all(func(each: Variant) -> bool: return is_instance_valid(each) and not each.dead), [met.size(), bases.wear])
	await until(func() -> bool: kill_all(); return watch.rows.is_empty(), 3600)


func _check_disk() -> void:
	bases.suffer([["w9", 200.0], ["b4", 100.0]])
	bases.shut_down = true
	bases.save_state()
	var was := bases._packed_wear()
	bases.wear = {}
	bases.shut_down = false
	bases.load_state()
	ok("damage and the switch are kept on disk", bases._packed_wear() == was and was.size() >= 2 and bases.shut_down, was)
	var told: String = JSON.stringify(bases.pack())
	for i in Catalog.SECTIONS:
		bases.wear["w%d" % i] = 100.0
	for i in Rules.MOST_CREW:
		bases.crew["%016x" % i] = "Sixteen Letters."
	ok("the fullest base still fits in one message", JSON.stringify(bases.pack()).length() < 3000, [told.length(), JSON.stringify(bases.pack()).length()])
