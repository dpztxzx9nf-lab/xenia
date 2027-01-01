extends Node

# Plays one supply run alone, from the crate landing to the reward, then checks the rules that
# need more than one person. Offline: godot --path godot res://tools/qa_supply_run.tscn -- --no-signin

const Ground := preload("res://tools/loot_on_ground.gd")
const Facing := preload("res://tools/qa_look.gd")
const Run := preload("res://scripts/supply_run.gd")
const Regions := preload("res://scripts/world_regions.gd")

var p
var fails := 0


func ok(what: String, good: bool, note = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func put(spot: Vector3) -> void:
	p.player.global_position = p._open_ground(spot)
	p.player.velocity = Vector3.ZERO
	p._snap_footing()


func tap(action: String, frames := 3) -> void:
	Input.action_press(action)
	await ticks(frames)
	Input.action_release(action)
	await ticks(3)


func _ready() -> void:
	Regions.live = true
	_rules()
	await _alone()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _alone() -> void:
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(20)
	if p.first_steps:
		p.first_steps.skip()  # A new player hears of no run yet.
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i].rest = 999.0
	var view = p._run_view
	put(Run.camp() + Vector3(0.0, 0.2, 0.0))  # A crate comes down near somebody who is up in the open.
	await ticks(6)
	ok("nothing to fetch on arrival", p._run.phase == Run.Phase.REST and not view._goal.visible, view._line.text)
	p._run.left = 0.0
	await ticks(12)
	ok("a run starts, with a light and a message", view._beam.visible and view._big.text == "SUPPLY RUN", view._big.text)
	ok("not far off, and it says what it pays", Run._flat(p._run.at, Run.camp()) < Run.NEAR and "HARDWARE" in view._line.text, view._line.text)
	put(preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd").HUB + Vector3(0, 0.2, 0))
	await ticks(12)
	ok("down in the hub nothing points to it", p.vaults.inside() and not view._goal.visible and not view._panel.visible)
	put(Run.camp() + Vector3(0.0, 0.2, 0.0))
	await ticks(12)
	ok("up in the open there is a waypoint", view._goal.visible and view._panel.visible, view._goal._label.text)
	var held: Vector3 = view.state["at"]
	view.state["at"] = held + Vector3(Run.FAR * 2.0, 0.0, 0.0)
	ok("one that is kilometres off is no goal, also for whoever plays alone", view._out_of_the_way())
	view.state["at"] = held
	ok("a near one is", not view._out_of_the_way())
	var site: Vector3 = Run.drop_spot(p._run.site)
	ok("the crate is well away from camp", Vector2(site.x - Run.camp().x, site.z - Run.camp().z).length() > 100.0, site)
	await tap("interact")
	ok("out of reach from camp", p._run.phase == Run.Phase.FIND)
	put(Vector3(site.x + 1.8, p.zone.height_at(site.x + 1.8, site.z) + 0.2, site.z))
	await ticks(10)
	await Facing.about(p, "PICK UP")
	ok("offers the crate up close", p._prompt.text.contains("PICK UP"), p._prompt.text)
	await tap("interact")
	await ticks(8)
	ok("picks up the crate", p._run.phase == Run.Phase.CARRY and p._run.carrier == Net.local_id and view._big.text == "YOU HAVE THE CRATE", view._line.text)
	p.player.equip_weapon("m4")
	await ticks(5)
	ok("can still hold a weapon", p.player.weapon == "m4" and view._case.visible)
	await tap("interact", 60)
	await ticks(8)
	ok("sets it down when held", p._run.phase == Run.Phase.FIND and view._big.text == "CRATE DROPPED")
	await Facing.about(p, "PICK UP")
	await tap("interact")
	ok("and takes it again", p._run.phase == Run.Phase.CARRY)
	put(Vector3(site.x + 14.0, p.zone.height_at(site.x + 14.0, site.z) + 0.2, site.z))
	await ticks(10)
	await tap("interact", 60)
	await ticks(8)
	await Facing.at(p, view._case)
	await ticks(2)
	ok("set down elsewhere, the crate is offered where it lies", p._run.phase == Run.Phase.FIND and p._prompt.text.contains("PICK UP"), p._prompt.text)
	put(Vector3(site.x + 1.8, p.zone.height_at(site.x + 1.8, site.z) + 0.2, site.z))
	await ticks(10)
	await Facing.at(p, view._cargo.global_position + Vector3.UP * 0.5)
	await ticks(2)
	ok("and not at the empty pallet", not p._prompt.text.contains("PICK UP"), p._prompt.text)
	put(Vector3(site.x + 14.0, p.zone.height_at(site.x + 14.0, site.z) + 0.2, site.z))
	await ticks(10)
	await Facing.about(p, "PICK UP")
	await tap("interact")
	ok("and is picked up there", p._run.phase == Run.Phase.CARRY)
	p.player.take_damage(500)
	await ticks(10)
	ok("falls when its carrier goes down", p._run.phase == Run.Phase.FIND, p._run.at)
	p.player.revive(50)
	await ticks(5)
	await Facing.about(p, "PICK UP")
	await tap("interact")
	var before: int = p._runs_done
	var purse := Vector2i(p.trading.hardware, p.trading.scrap)
	var pay: Vector2i = Run.pay_of(p._run.site)
	p.player._ammo["m4"]["mag"] = 1
	put(Run.gate() + Vector3(3, 0.2, 0))
	await ticks(12)
	ok("not home until it is inside the gate", p._run.phase == Run.Phase.CARRY)
	put(Run.camp() + Vector3(17, 0.2, 5))
	await ticks(12)
	ok("home and rewarded", p._run.phase == Run.Phase.REST and p._runs_done == before + 1, view._small.text)
	await ticks(60)
	ok("rewarded once", p._runs_done == before + 1)
	ok("the crate throws out what it pays, once", pay.x >= 10 and Vector2i(p.trading.hardware - purse.x + Ground.amount(p, "hardware"), p.trading.scrap - purse.y + Ground.amount(p, "scrap")) == pay, [purse, pay, p.trading.hardware, Ground.amount(p, "swap")])
	ok("with a gun, ammunition and a medkit", ["gun", "ammo", "medkit"].all(func(what: String) -> bool: return not Ground.all(p, what).is_empty()))
	# News from the dedicated server can arrive in the wrong order.
	p._last_tick = 0
	p._on_dedicated_snapshot({"tick": 100, "you": {"hp": 0, "dn": true}})
	p._on_dedicated_event({"op": "hurt", "health": 12.0, "tick": 97})
	ok("late damage does not undo going down", p.player.dying)
	p._on_dedicated_event({"op": "revived", "id": Net.local_id, "health": 50.0, "by": 9, "tick": 130})
	p._on_dedicated_snapshot({"tick": 129, "you": {"hp": 0, "dn": true}})
	ok("a late snapshot does not undo a revive", not p.player.dying and p.player.health == 50.0)
	p._on_dedicated_event({"op": "downed", "id": Net.local_id, "tick": 120})
	ok("nor does late news of going down", not p.player.dying)
	p.queue_free()


## The parts that need several people, without a network.
func _rules() -> void:
	var run := Run.new()
	var people := {1: [Vector3(0, 0, 0), true], 2: [Vector3(0, 0, 0), true], 3: [Run.camp(), true]}
	run.left = 0.0
	run.tick(0.1, people)
	var site: Vector3 = run.at
	people[1][0] = site
	people[2][0] = site + Vector3(20, 0, 0)
	ok("only one can take it", run.take(1, site) and not run.take(2, site))
	for i in 50:
		run.tick(0.1, people)
	ok("only the carrier can drop it", not run.drop(2))
	people.erase(1)
	run.tick(0.1, people)
	ok("stays in the world when its carrier leaves", run.phase == Run.Phase.FIND and run.at == site)
	people[2][0] = site
	ok("someone else carries on", run.take(2, site))
	# Someone new takes charge halfway.
	var after := Run.new()
	after.adopt(Run.unpack(JSON.parse_string(JSON.stringify(run.pack()))))
	people[2][0] = Run.camp() + Vector3(5, 0, 0)
	ok("survives a change of host", after.tick(0.1, people) and after.phase == Run.Phase.REST)
	ok("rewards the helpers, not whoever stayed in camp or left", after.crew.keys() == [2], after.crew)
	ok("ignores what it can't read", Run.unpack(null).is_empty() and Run.unpack([1, 2]).is_empty() and Run.unpack([1, 1, "a", 0, 0, 0, 0, 0, []]).is_empty())
	var sites := {}
	var last := -1
	var twice := false
	var near := true
	for i in 300:
		people = {2: [Run.drop_spot(randi() % Run.drop_count()), true]}
		after.left = 0.0
		after.phase = Run.Phase.REST
		after.tick(0.1, people)
		if after.phase == Run.Phase.REST:
			continue  # The only place there was the last one.
		near = near and Run._flat(after.at, people[2][0]) < Run.NEAR
		twice = twice or after.site == last
		last = after.site
		sites[last] = true
	ok("never the same place twice running", not twice and sites.size() == Run.drop_count(), sites.size())
	ok("always near somebody", near)
	var nobody := Run.new()
	nobody.left = 0.0
	nobody.tick(0.1, {2: [Vector3(-9000, 0, -9000), true]})
	ok("none comes down where nobody could want it", nobody.phase == Run.Phase.REST)
	nobody.left = 0.0
	nobody.tick(0.1, {2: [Run.camp(), true]})
	var first := nobody.number
	var away := {2: [Run.drop_spot(13), true]}
	for i in 60:
		nobody.tick(1.0, away)
	ok("one that everybody left behind comes down near them", nobody.phase == Run.Phase.FIND and nobody.number == first + 1 and Run._flat(nobody.at, away[2][0]) < Run.NEAR, [nobody.number, nobody.at])
	ok("a longer way pays more", Run.pay_of(10).x > Run.pay_of(0).x and Run.pay_of(10).y > Run.pay_of(0).y, [Run.pay_of(0), Run.pay_of(10)])
	for i in Run.drop_count():
		print("     pays  %s  %s" % [Run.drop_info(i)["cache"], Run.pay_of(i)])
	ok("drops cover all four regions", _regions_in_drops() == 4, _regions_in_drops())
	for i: int in [10, 14]:
		var there: Vector3 = Run.drop_spot(i)
		var back := Run.unpack([1, 1, there.x, there.y, there.z, 0, 0, i, []])
		ok("a crate at the %s stays there" % String(Run.drops()[i]["cache"]).to_lower(), not back.is_empty() and back["at"].distance_to(there) < 0.05, back.get("at", Vector3.ZERO))


func _regions_in_drops() -> int:
	var seen := {}
	for drop in Run.drops():
		seen[drop["region"]] = true
	return seen.size()
