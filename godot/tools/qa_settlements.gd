extends "res://tools/qa_open_world.gd"
## The ranch family: what is in the barn, what they say to whom, the table, what they remember, a gun
## in hand, taking what is theirs, shooting at them, and a night when infected come.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_settlements.tscn -- --no-signin
## Add --only=trust, place, people, table, trade, gun, night, crew, chapel or parcels for one part.

const Town := preload("res://scripts/settlements/settlement_plan.gd")
const Rules := preload("res://scripts/settlements/settlement_rules.gd")
const Standing := preload("res://scripts/settlements/standing.gd")
const Life := preload("res://scripts/settlements/group_life.gd")
const Trade := preload("res://scripts/settlements/group_trade.gd")
const Bag := preload("res://scripts/trade/trade_bag.gd")
const Level := Standing.Level
const WHO := &"ranch"

var homes: Node3D
var life: Life


func _ready() -> void:
	Engine.max_fps = 0
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	Standing.path = "user://qa_standing.json"
	_wipe()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(50)
	clear_all()
	homes = p.settlements
	p.zone.atmosphere.set_time_of_day(14.0)
	for part: Array in [["trust", _trust], ["place", _place], ["people", _people], ["table", _table], ["trade", _trade], ["gun", _gun], ["night", _night], ["crew", _crew], ["chapel", _chapel], ["parcels", _parcels]]:
		if only in ["", part[0]]:
			await part[1].call()
	_wipe()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _wipe() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Standing.path))
	Standing.read_again()


func at(local: Vector3) -> Vector3:
	return Town.frame_of(0) * local


func go(local: Vector3, wait := 200) -> void:
	put(at(local) + Vector3.UP * 0.15)
	await ticks(wait)
	life = homes.lives.get(0)


func _disarm() -> void:
	if p.player.weapon != "":
		p.player._set_weapon("")


func _trust() -> void:
	ok("a stranger is a stranger", Standing.level(WHO) == Level.STRANGER and Standing.of(WHO) == 0.0)
	ok("a good deed counts", Standing.did(WHO, &"stood", 20.0) == Level.KNOWN and Standing.deeds(WHO)[-1][0] == "stood")
	Standing.set_flag(WHO, "met")
	Standing.read_again()
	ok("and is still there the next time", absf(Standing.of(WHO) - 20.0) < 0.1 and Standing.flag(WHO, "met"), Standing.of(WHO))
	Standing.did(WHO, &"shot", -80.0)
	ok("shooting at them is not forgiven", Standing.level(WHO) == Level.SHUT, Standing.of(WHO))
	Standing._row(WHO)["since"] -= 6.0 * 3600.0
	ok("but a grudge fades", Standing.of(WHO) == 0.0 and Standing.level(WHO) == Level.STRANGER, Standing.of(WHO))
	ok("nonsense about a group is thrown away", Rules.checked([[[1, 2], 0, 0, 0, 0, [], [0, 0, 0]]]).is_empty() and Rules.checked("x").is_empty() and Rules.checked([[[1, 2, 900], 0, 50, 0, 0, [4, "x"], [0, 1, 0]]]) == [[[1, 2, 100], 0, 50, 0, 0, [4], [0, 1, 0]]])
	_wipe()


func _place() -> void:
	_disarm()
	await go(Vector3(-1.2, 0, 11.0))
	ok("the family is at home", life != null and life.people.size() == 3)
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	for row: Array in [["the big gap is shut, chest high", Vector3(-1.2, 1.0, 8.0), Vector3(-1.2, 1.0, 3.0), true], ["and open over that", Vector3(-1.2, 1.5, 8.0), Vector3(-1.2, 1.5, 3.0), false], ["the table is solid", Vector3(2.6, 0.5, 4.0), Vector3(2.6, 0.5, 1.0), true]]:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p.zone.to_global(at(row[1])), p.zone.to_global(at(row[2])), 1))
		ok(row[0], hit.is_empty() != row[3], hit.get("collider"))
	_ways(0)


## Everybody can get to where they stand without going through anything.
func _ways(i: int) -> void:
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var body := CapsuleShape3D.new()
	body.radius = 0.2
	body.height = 1.3
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = body
	ask.collision_mask = 1
	ask.exclude = [p.player.get_rid()]
	var bad: Array = []
	var group := Town.GROUPS[i]
	var ways: Array = []
	for spot: String in group["spots"]:
		var from: Vector3 = group["hub"]
		for turn: Vector3 in Life.turns(i, 0, spot) + [group["spots"][spot][0]]:
			ways.append([from, turn])
			from = turn
	ways.append([group["hub"], group["round"]])
	for k in group["people"].size():
		ways.append([group["round"] if k in group["rounds"] else group["hub"], Life.stand_of(i, k, "bed")])
	for goal: Array in ways:
		for k in 21:
			var spot: Vector3 = (goal[0] as Vector3).lerp(goal[1], k / 20.0)
			ask.transform = Transform3D(Basis.IDENTITY, p.zone.to_global(Town.frame_of(i) * spot) + Vector3.UP * 0.95)
			for hit: Dictionary in space.intersect_shape(ask, 1):
				bad.append([goal, spot.snapped(Vector3.ONE * 0.1), hit["collider"].name])
	ok("the ways of %s are clear" % group["name"], bad.is_empty(), bad.slice(0, 6))


func _people() -> void:
	_disarm()
	await go(Vector3(2.6, 0, 3.6), 420)
	ok("June comes to the table", life.people[0].spot == "table" and life.people[0].there, life.people[0].spot)
	await turn_to(life.people[0].folk.global_position + Vector3.UP * 1.3)
	await look_for("Talk")
	ok("she can be talked to", "June" in homes.offered(), homes.offered())
	var heard := {}
	for i in 9:
		homes.talk(0, life.people[0])
		heard[life.people[0].folk.said] = true
		await ticks(3)
	ok("she says who she is first", Town.LINES[WHO]["talk"][Town.JUNE][0] in heard)
	ok("and has more to say", heard.size() >= 5, heard.keys())
	ok("they have met", Standing.flag(WHO, "met"))
	# Raiders who come by see the player as ever, and leave these people alone.
	var band: Node = get_tree().get_first_node_in_group(&"raider_manager")
	var raider: Node3D = band.enlist(band.squads[0], 0, 0, p.zone.to_global(at(Vector3(-1.2, 0, 30.0))), 0.0)
	band._threats_at = -1.0
	var seen: Variant = band.threats()
	ok("raiders near them still see the player", seen is Array and p.player in seen, seen)
	ok("and do not go for the family", seen is Array and not life.people.any(func(each: Life.Person) -> bool: return each.folk in seen))
	ok("whoever raiders look for can say if they are down", get_tree().get_nodes_in_group(&"settlers").all(func(each: Node) -> bool: return each.has_method("is_down")))
	band._put_away(band.squads[0])
	ok("the raider is gone again", not is_instance_valid(raider) or raider.is_queued_for_deletion())
	# By night.
	p.zone.atmosphere.set_time_of_day(1.0)
	homes.rules.rows[0]["rest"] = 1e9
	await go(Vector3(-1.2, 0, 24.0), 900)
	ok("at night two sleep and one keeps watch", life.people[0].spot == "bed" and life.people[1].spot.begins_with("post") and life.people[2].spot == "bed", life.people.map(func(each: Life.Person) -> Array: return [each.spot, each.there]))
	p.zone.atmosphere.set_time_of_day(14.0)


func _table() -> void:
	_wipe()
	_disarm()
	await go(Vector3(2.6, 0, 3.6), 420)
	homes.rules.rows[0]["stores"] = [20.0, 60.0, 50.0]
	p.survival.satchel.clear()
	p.survival.satchel.add_bandages(3)
	p.trading.scrap = 45
	await ticks(60)
	ok("they want what they are shortest of", homes.best_gift(0) == [0, "bandage"], homes.best_gift(0))
	await turn_to(p.zone.to_global(at(Vector3(2.6, 0.85, 2.5))))
	await look_for("Trade")
	ok("the table is for trading and for gifts", "Trade with The Hales" in homes.offered(), homes.offered())
	var lying: int = p.loot.loose.size()
	Input.action_press("interact")
	await ticks(90)
	Input.action_release("interact")
	await ticks(10)
	ok("one bandage is on the table now", p.survival.satchel.bandages == 2 and homes.rules.rows[0]["stores"][0] > 31.0, [p.survival.satchel.bandages, homes.rules.rows[0]["stores"]])
	ok("something comes back for it", p.loot.loose.size() > lying, p.loot.loose.size() - lying)
	ok("and they remember", Standing.of(WHO) > 3.0 and Standing.deeds(WHO)[-1][0] == "gave_medicine", Standing.of(WHO))
	homes.rules.rows[0]["stores"] = [90.0, 90.0, 90.0]
	await ticks(60)
	ok("nobody takes what they have plenty of", homes.best_gift(0)[0] == -2 and not homes.rules.give(0, 1, "scrap", homes.here()))
	homes.rules.rows[0]["stores"] = [90.0, 10.0, 90.0]
	await ticks(60)
	ok("metal is counted out", homes.leave(0, 1, "scrap") and p.trading.scrap == 25, p.trading.scrap)
	# Online, the thing is only gone once the answer is there.
	homes.rules.rows[0]["stores"] = [90.0, 10.0, 90.0]
	homes._hear(homes.rules.pack())
	p.trading.scrap = 25
	homes._me = 5
	var sent: bool = homes.leave(0, 1, "scrap")
	lying = p.loot.loose.size()
	var stood := Standing.of(WHO)
	ok("online it stays in the pack until they have it", sent and p.trading.scrap == 25 and not homes.leave(0, 1, "scrap"), p.trading.scrap)
	homes._answered(homes._gifts, false)
	ok("turned down, nothing is lost or gained", p.trading.scrap == 25 and p.loot.loose.size() == lying and Standing.of(WHO) <= stood, [p.trading.scrap, p.loot.loose.size() - lying])
	homes.leave(0, 1, "scrap")
	homes._answered(homes._gifts - 1, true)
	homes._answered(null, true)
	ok("a late answer is not for the next gift", p.trading.scrap == 25 and not homes._asked.is_empty(), homes._asked)
	homes._answered(homes._gifts, true)
	homes._answered(homes._gifts, true)
	ok("taken, it is paid once", p.trading.scrap == 5 and p.loot.loose.size() == lying + 1 and Standing.of(WHO) > stood, [p.trading.scrap, p.loot.loose.size() - lying])
	homes._me = 0
	ok("not from across the yard", not homes.rules.give(0, 1, "scrap", at(Vector3(2.6, 0, 12.0))))
	Standing.did(WHO, &"stood", 45.0)
	await go(Vector3(3.9, 0, -1.9), 60)
	await turn_to(p.zone.to_global(at(Vector3(4.7, 0.1, -1.9))))
	await look_for("Sleep")
	ok("who is trusted may sleep there", "Sleep" in homes.offered(), homes.offered())
	p.player.health = 40.0
	Input.action_press("interact")
	await ticks(75)
	Input.action_release("interact")
	await ticks(500)
	ok("and wakes up rested", p.player.health > 90.0 and not p.player.overlay_locked, p.player.health)
	Standing.did(WHO, &"stood", 40.0)
	lying = p.loot.loose.size()
	await go(Vector3(-1.2, 0, 2.6), 60)
	homes.talk(0, life.people[1])
	homes.talk(0, life.people[1])
	ok("family is given a rifle, once", p.loot.loose.size() == lying + 1 and Standing.flag(WHO, "rifle"), p.loot.loose.size() - lying)


func _trade() -> void:
	_wipe()
	_disarm()
	await go(Vector3(2.6, 0, 3.6), 420)
	homes.rules.rows[0]["stores"] = [20.0, 60.0, 90.0]
	p.survival.satchel.clear()
	p.survival.satchel.add_bandages(6)
	p.trading.sold = {}
	p.trading.scrap = 100
	await ticks(60)
	var ui: Node = p.trading.market.ui
	await turn_to(p.zone.to_global(at(Vector3(2.6, 0.85, 2.5))))
	await look_for("Trade")
	Input.action_press("interact")
	await ticks(4)
	Input.action_release("interact")
	await ticks(4)
	ok("a short press opens the trade", ui.is_open() and p.survival.satchel.bandages == 6, [ui.is_open(), homes.offered()])
	if not ui.is_open():
		return
	var table: RefCounted = ui.table
	ok("with what they say they need", table.trader.line == Town.LINES[WHO]["need"]["medicine"], table.trader.line)
	ok("what they are short of is worth more, and what they have plenty of less", table.trader.want("med:bandage", "meds") > 1.3 and table.trader.want("meat:raw", "food") < 0.7 and table.trader.want("scrap", "metal") == 1.0, table.trader.wants)
	var rows: Array = table.shelf()
	ok("corn is there for anybody", rows.any(func(row: Dictionary) -> bool: return row["id"] == "food:corn" and row["why"] == ""), rows.map(func(row: Dictionary) -> String: return row["id"]))
	ok("a medkit only for those they trust", rows.any(func(row: Dictionary) -> bool: return row["id"] == "pack:medkit" and row["why"] != ""))
	var stranger: float = table.asks("food:corn")
	table.want("food:corn", 2)
	table.put("med:bandage", 4)
	var before := Standing.of(WHO)
	ok("it is struck", table.is_fair() and table.strike(), table.hitch())
	ok("both sides have it", p.survival.satchel.bandages == 2 and p.survival.satchel.count("corn") == 2, [p.survival.satchel.bandages, p.survival.satchel.count("corn")])
	ok("the bandages are in their store", homes.rules.rows[0]["stores"][0] > 60.0, homes.rules.rows[0]["stores"])
	ok("they think better of it, but not as of a gift", Standing.of(WHO) - before > 2.0 and Standing.of(WHO) - before <= 5.0 and Standing.deeds(WHO)[-1][0] == "traded", Standing.of(WHO) - before)
	var left: Array = table.shelf().filter(func(row: Dictionary) -> bool: return row["id"] == "food:corn")
	ok("and it is gone from their shelf", left.is_empty() or left[0]["n"] <= 8, left)
	Standing.did(WHO, &"stood", 50.0)
	ok("a friend is asked less, and may have the medkit", table.asks("food:corn") <= stranger and table.shelf().any(func(row: Dictionary) -> bool: return row["id"] == "pack:medkit" and row["why"] == ""), [stranger, table.asks("food:corn")])
	homes.rules.rows[0]["stores"] = [95.0, 60.0, 20.0]
	homes._hear(homes.rules.pack())
	await ticks(3)
	ok("an open trade goes by what they have now", table.trader.want("med:bandage", "meds") < 0.7 and table.trader.want("meat:raw", "food") > 1.3 and "Gives little for bandages" in ui._wants.text, [table.trader.wants, ui._wants.text])
	for each in life.people:
		each.folk.down = true
	homes._mind_trade()
	ok("with nobody on their feet it is off", not ui.is_open() and homes._deal == null)
	for each in life.people:
		each.folk.down = false
	ok("and may be opened again", homes.trade(0) and ui.is_open())
	homes._foes[0] = [p.player]
	homes._mind_trade()
	ok("when infected come it is off", not ui.is_open())
	homes._foes[0] = []
	Standing.did(WHO, &"shot", -200.0)
	await ticks(10)
	ok("nobody trades with somebody they want gone", not homes.may_trade(0) and not homes.trade(0))
	_wipe()
	for i in Town.GROUPS.size():
		for id: String in Trade.shelf(i, [], {}).map(func(row: Dictionary) -> String: return row["id"]) + Trade.wants(i, [0.0, 0.0, 0.0]).keys():
			ok("%s is something that is traded" % id, id == "fish" or Bag.CATEGORIES.has(id) or not Bag.describe(id).is_empty())
	ok("every fish and every 20 scrap counts", str(Trade.for_stores(0, {"fish:3": 1, "scrap": 50, "hardware": 9})) == str([[2, "fish", 1], [1, "scrap", 2]]), Trade.for_stores(0, {"fish:3": 1, "scrap": 50, "hardware": 9}))


func _gun() -> void:
	_wipe()
	await go(Vector3(-1.2, 0, 13.0), 120)
	p.player._set_weapon("glock")
	await ticks(200)
	ok("a stranger with a gun out is told to stop", homes._halted.get(0) == true and life.people[1].folk.said in Town.LINES[WHO]["halt"] and life.people[1].spot == "post0", [homes._halted, life.people[1].folk.said, p.player.weapon])
	await ticks(240)
	ok("with a rifle on them", life.people[1].folk._gun == Town.GROUPS[0]["gun"])
	_disarm()
	await ticks(60)
	ok("put away, all is well", homes._halted.get(0) == false and life.people[1].folk.said in Town.LINES[WHO]["eased"], life.people[1].folk.said)
	var box: Node3D = null
	for each: Node3D in p.no_fake.containers:
		if homes._ours.has(each.get_instance_id()) and not each.looted:
			box = each
	ok("what stands in their yard is theirs", box != null, homes._ours.size())
	box.searched.emit(box)
	ok("taking it is stealing", Standing.of(WHO) < -10.0 and Standing.deeds(WHO)[-1][0] == "stole", Standing.of(WHO))
	# Shots go by the body as it is held, not by where it stands.
	for each: Life.Person in life.people:
		var bones: Skeleton3D = each.folk.humanoid._dst
		var head := Life.joint(bones, "Head")
		var aside := each.folk.global_basis.x * 3.0
		var k := life.people.find(each)
		ok("through the head of %s is a hit" % each.folk.person["name"], life.struck(head + aside, head - aside) == k, each.spot)
		ok("a hand above it is not", life.struck(head + aside + Vector3.UP * 0.35, head - aside + Vector3.UP * 0.35) == -1, [each.spot, head.y - each.folk.global_position.y])
	# A shot at Cole.
	var cole: Life.Person = life.people[1]
	var chest := cole.folk.global_position + Vector3.UP * 1.3
	var from: Vector3 = p.player.global_position + Vector3.UP * 1.5
	p.player.rounds_landed.emit(from, [chest + Vector3.UP * 2.5])
	ok("a shot past them hits nobody", Standing.deeds(WHO)[-1][0] == "stole")
	p.player.rounds_landed.emit(from, [from + (chest - from) * 1.3])
	await ticks(40)
	ok("a shot at one of them does", Standing.level(WHO) == Level.SHUT and cole.folk.down, [Standing.of(WHO), cole.folk.down])
	homes.rules.rows[0]["downs"][1] = 0.4
	await ticks(90)
	ok("he is up again after a while", not cole.folk.down)
	homes.talk(0, life.people[0])
	ok("and they want nothing to do with them", life.people[0].folk.said in Town.LINES[WHO]["shut"], life.people[0].folk.said)


func _clear_infected() -> void:
	for id: int in p._zombies.keys():
		p._retire(p._zombies[id])
		p._zombies.erase(id)


func _night() -> void:
	_wipe()
	_disarm()
	_clear_infected()
	await go(Vector3(2.6, 0, 3.6), 200)
	p.zone.atmosphere.set_time_of_day(23.0)
	homes.rules.rows[0]["stores"] = [50.0, 50.0, 50.0]
	homes.rules.rows[0]["rest"] = 0.0
	await ticks(90)
	ok("infected come at night", homes.rules.rows[0]["trouble"] and homes.told[0][1] == 1)
	var most := 0
	var least := 100.0
	var dead: int = p._deaths.size()
	var took := 0
	for i in 60 * 200:
		await ticks(1)
		took = i
		p.player.health = p.player.max_health
		most = maxi(most, homes.rules.rows[0]["out"].size())
		least = minf(least, homes.rules.rows[0]["wall"])
		if i == 1200:
			print("      after 20 s: wall ", homes.rules.rows[0]["wall"], " out ", homes.rules.rows[0]["out"].size(), " foes ", homes.rules.rows[0]["foes"].size(), " ", life.people.map(func(each: Life.Person) -> Array: return [each.spot, each.there, each.folk._gun]))
		if not homes.rules.rows[0]["trouble"]:
			break
	var row: Dictionary = homes.rules.rows[0]
	print("      left alone it took ", took / 60, " s, most out ", most, ", wall down to ", least, ", won ", row["won"], ", lost ", row["lost"])
	ok("they were at the planks", least < 80.0 and most >= 4, [least, most])
	ok("left alone they lose part of what they have", row["lost"] == 1 and row["stores"][0] < 30.0, [row["won"], row["lost"], row["stores"]])
	await ticks(30)
	ok("and remember who only watched", Standing.deeds(WHO).size() > 0 and Standing.deeds(WHO)[-1][0] == "watched", Standing.deeds(WHO))
	_clear_infected()
	homes.rules.start(0)
	for i in 60 * 60:
		await ticks(1)
		if i % 90 == 0 and i > 300:
			for id: int in homes.rules.rows[0]["out"]:
				if p._zombies.has(id):
					p._zombies[id].take_hit(99.0)
					p._retire(p._zombies[id])
					p._zombies.erase(id)
					p.player.kills += 1
					break
		if not homes.rules.rows[0]["trouble"]:
			break
	await ticks(40)
	ok("with help the barn holds", homes.rules.rows[0]["won"] == 1, [homes.rules.rows[0]["won"], homes.rules.rows[0]["lost"]])
	ok("and that is not forgotten", Standing.deeds(WHO)[-1][0] == "stood" and Standing.of(WHO) > 10.0, [Standing.deeds(WHO), Standing.of(WHO)])
	homes.rules.start(0)
	await ticks(300)
	await go(Vector3(300, 0, 300), 120)
	ok("with nobody near, nothing goes on there", not homes.rules.rows[0]["trouble"] and homes.rules.rows[0]["stand"] == null and homes.lives.is_empty(), homes.rules.rows[0]["trouble"])


## The crew on the quay in Gull Cove: the same rules at another place.
func _crew() -> void:
	_wipe()
	_disarm()
	p.zone.atmosphere.set_time_of_day(14.0)
	var frame := Town.frame_of(1)
	put(frame * Vector3(2.6, 0.2, 4.0))
	await ticks(600)
	var crew: Life = homes.lives.get(1)
	ok("the crew is on the quay", crew != null and crew.people.size() == 3)
	if crew == null:
		return
	_ways(1)
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	for row: Array in [["boxes shut off the quay, chest high", Vector3(-1.2, 1.0, 9.0), Vector3(-1.2, 1.0, 5.9), true], ["and open over that", Vector3(1.3, 1.5, 9.0), Vector3(1.3, 1.5, 3.0), false], ["the side is open", Vector3(7.0, 0.9, 4.6), Vector3(3.9, 0.9, 4.6), false], ["the way to the float is free", Vector3(0.0, 1.0, 3.0), Vector3(0.0, 1.0, -8.0), false]]:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p.zone.to_global(frame * (row[1] as Vector3)), p.zone.to_global(frame * (row[2] as Vector3)), 1))
		ok(row[0], hit.is_empty() != row[3], hit.get("collider"))
	ok("one stands on the stones there", absf(homes.here().y - frame.origin.y) < 0.3, homes.here().y - frame.origin.y)
	ok("Hester comes to the table", crew.people[0].spot == "table" and crew.people[0].there, crew.people[0].spot)
	homes.rules.rows[1]["stores"] = [10.0, 50.0, 60.0]
	p.survival.satchel.clear()
	p.survival.satchel.add("corn", 2)
	await ticks(60)
	ok("they want what grows", homes.best_gift(1) == [0, "corn"], homes.best_gift(1))
	var lying: int = p.loot.loose.size()
	ok("corn for fish", homes.leave(1, 0, "corn") and p.survival.satchel.count("corn") == 1 and p.loot.loose.size() > lying, p.loot.loose.size() - lying)
	ok("they remember, and the Hales know nothing of it", Standing.of(&"crew") > 2.0 and Standing.of(WHO) == 0.0, [Standing.of(&"crew"), Standing.of(WHO)])
	for who: int in Town.GROUPS[1]["people"]:
		_wipe()
		homes.talk(1, crew.find(who))
		ok("%s says who they are" % crew.find(who).folk.person["name"], crew.find(who).folk.said == Town.LINES[&"crew"]["talk"][who][0], crew.find(who).folk.said)
	# A line that a mission puts an end to.
	var line: String = Town.UNTIL.keys()[0]
	ok("what is only true for a while is still one of her lines", line in Town.LINES[&"crew"]["talk"][Town.HESTER] and homes._still_true(line), line)
	var until: int = Town.UNTIL[line]
	if until < p.stories.Plan.MISSIONS.size():
		var had: Dictionary = p.stories.steps.duplicate()
		p.stories.steps[until] = p.stories.Plan.count_of(until)
		ok("and no longer after that mission", not homes._still_true(line))
		p.stories.steps.assign(had)
	for group: Dictionary in Town.GROUPS:
		var said: Dictionary = Town.LINES[group["id"]]
		ok("%s have words for all of it" % group["name"], said.keys().size() == Town.LINES[WHO].keys().size() and group["stores"].all(func(row: Dictionary) -> bool: return said["need"].has(row["id"]) and said["recall"].has("gave_%s" % row["id"])) and group["people"].all(func(who: int) -> bool: return said["talk"].has(who) and said["night"].has(who)))
	p.zone.atmosphere.set_time_of_day(23.0)
	put(frame * Vector3(0.0, 0.2, 2.6))
	await ticks(120)
	homes.rules.start(1, 1)
	var most := 0
	var least := 100.0
	for i in 60 * 110:
		await ticks(1)
		p.player.health = p.player.max_health
		most = maxi(most, homes.rules.rows[1]["foes"].size())
		least = minf(least, homes.rules.rows[1]["wall"])
		if not homes.rules.rows[1]["trouble"]:
			break
	ok("infected come along the quay", most >= 3 and least < 100.0, [most, least, homes.rules.rows[1]["won"], homes.rules.rows[1]["lost"]])
	ok("and it ends", not homes.rules.rows[1]["trouble"], homes.rules.rows[1]["left"])


## Those in the church of Silver Gulch: pews across the porch, an open door, and a soft spot for
## whoever wants to make up for something.
func _chapel() -> void:
	_wipe()
	_disarm()
	p.zone.atmosphere.set_time_of_day(14.0)
	var frame := Town.frame_of(2)
	put(frame * Vector3(2.9, 0.2, 7.1))
	await ticks(600)
	var life: Life = homes.lives.get(2)
	ok("three people live in the church", life != null and life.people.size() == 3)
	if life == null:
		return
	_ways(2)
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	for row: Array in [["pews shut off the porch, chest high", Vector3(-1.2, 0.9, 13.0), Vector3(-1.2, 0.9, 10.2), true], ["and open over that", Vector3(0.0, 1.45, 13.0), Vector3(0.0, 1.45, 4.0), false], ["the right end is open", Vector3(4.3, 0.9, 13.0), Vector3(4.3, 0.9, 9.4), false], ["so is the front door", Vector3(0.0, 0.9, 10.0), Vector3(0.0, 0.9, 5.0), false], ["the back is nailed shut", Vector3(3.2, 1.0, -11.0), Vector3(3.2, 1.0, -8.0), true]]:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p.zone.to_global(frame * (row[1] as Vector3)), p.zone.to_global(frame * (row[2] as Vector3)), 1))
		ok(row[0], hit.is_empty() != row[3], hit.get("collider"))
	ok("one stands on the boards there", absf(homes.here().y - frame.origin.y) < 0.2, homes.here().y - frame.origin.y)
	ok("Lucille comes to the table", life.people[0].spot == "table" and life.people[0].there, life.people[0].spot)
	homes.rules.rows[2]["stores"] = [70.0, 10.0, 60.0]
	p.trading.goods.clear()
	p.trading.goods["batteries"] = 2
	p.trading.goods["soap"] = 1
	await ticks(60)
	ok("they are short of light", homes.best_gift(2) == [1, "batteries"], homes.best_gift(2))
	ok("a battery goes on the table", homes.leave(2, 1, "batteries") and p.trading.goods["batteries"] == 1 and homes.rules.rows[2]["stores"][1] > 18.0, [p.trading.goods, homes.rules.rows[2]["stores"]])
	ok("and soap", homes.leave(2, 2, "soap") and not p.trading.goods.has("soap"), p.trading.goods)
	var gift := Standing.of(&"chapel")
	ok("they remember", gift > 2.0 and Standing.deeds(&"chapel")[-1][0] == "gave_sick", [gift, Standing.deeds(&"chapel")])
	_wipe()
	Standing.did(&"chapel", &"shot", -60.0)
	ok("who shot at them is not welcome", Standing.level(&"chapel") == Standing.Level.SHUT)
	homes.leave(2, 1, "batteries")
	homes.rules.rows[2]["stores"] = [70.0, 50.0, 10.0]
	p.survival.satchel.bandages = 1
	await ticks(60)
	var low := Standing.of(&"chapel")
	homes.leave(2, 2, "bandage")
	ok("making up for it goes twice as fast here", Standing.of(&"chapel") - low > 8.0, Standing.of(&"chapel") - low)
	for who: int in Town.GROUPS[2]["people"]:
		_wipe()
		homes.talk(2, life.find(who))
		ok("%s says who they are" % life.find(who).folk.person["name"], life.find(who).folk.said == Town.LINES[&"chapel"]["talk"][who][0], life.find(who).folk.said)
	for ends: Array in [["pulpit", "post0"], ["post1", "candles"], ["candles", "stove"]]:
		var each: Life.Person = life.people[2]
		each.spot = ends[0]
		each.folk.position = frame * (Town.GROUPS[2]["spots"][ends[0]][0] as Vector3)
		var made := Life.turns(2, 2, ends[0]).size() + Life.turns(2, 2, ends[1]).size() + 2
		each.way.clear()
		life._send_to(2, each, ends[1])
		ok("from %s to %s by the aisle" % ends, each.way.size() == made, each.way.size())
	p.zone.atmosphere.set_time_of_day(23.0)
	put(frame * Vector3(0.0, 0.2, 6.0))
	await ticks(120)
	homes.rules.start(2, 1)
	var most := 0
	var least := 100.0
	for i in 60 * 110:
		await ticks(1)
		p.player.health = p.player.max_health
		most = maxi(most, homes.rules.rows[2]["foes"].size())
		least = minf(least, homes.rules.rows[2]["wall"])
		if not homes.rules.rows[2]["trouble"]:
			break
	ok("infected come up the street", most >= 3 and least < 100.0, [most, least, homes.rules.rows[2]["won"], homes.rules.rows[2]["lost"]])
	ok("and it ends", not homes.rules.rows[2]["trouble"], homes.rules.rows[2]["left"])


## What they send to each other: the corn from the farm to the church, alone.
func _parcels() -> void:
	const Parcels := preload("res://scripts/settlements/parcels.gd")
	const Item := preload("res://scripts/vehicles/vehicle_trunk.gd")
	const Sheet := preload("res://scripts/hud/backpack_sheet.gd")
	_wipe()
	_disarm()
	var pack: RefCounted = p.logistics.pack
	for n in Parcels.LOADS.size():
		var row: Dictionary = Parcels.LOADS[n]
		ok("%s is a thing with a name, a picture and somewhere to go" % row["item"], Item.ITEMS.has(row["item"]) and Sheet.ABOUT.has(row["item"]) and Sheet.USES.has(row["item"]) and ResourceLoader.exists("res://assets/icons/items/%s.png" % row["item"]))
		ok("and they have a use for it", Town.GROUPS[Parcels.to_of(n)]["stores"][Parcels._store_of(n)]["takes"].has(row["what"]) and Parcels.from_of(n) >= 0)
	pack.slots.clear()
	p.zone.atmosphere.set_time_of_day(14.0)
	put(at(Vector3(2.6, 0.2, 3.9)))
	await ticks(420)
	var june: Life.Person = homes.lives[0].find(Town.JUNE)
	june.said = 0
	ok("a stranger is not asked", not homes.parcels.offer(0, june, "E", false))
	Standing.did(WHO, &"gave_food", 20.0)
	ok("somebody they know is", homes.parcels.offer(0, june, "E", false) and "ask" in homes.prompt.offered() or homes.parcels.is_ready(0), homes.prompt.offered())
	homes.parcels.offer(0, june, "E", true)
	ok("she asks", june.folk.said == Parcels.LOADS[0]["ask"], june.folk.said)
	homes.parcels.offer(0, june, "E", false)
	ok("and holds it out", "Take the Sack of Corn" in homes.prompt.offered(), homes.prompt.offered())
	homes.parcels.offer(0, june, "E", true)
	ok("it is in the pack", pack.count("town_corn") == 1 and Standing.errand(WHO)["sent"] > 0.0)
	ok("and the church is on the map", homes.News.knows(&"parcel:town_corn"))
	ok("there is only one of it", not homes.parcels.is_ready(0) and not homes.parcels.take(0, june))
	ok("it is not for the farm", homes.parcels.brought(0) == -1)
	Standing.read_again()
	# Lost on the way, somebody else brings it: it is the thing that counts.
	pack.slots.clear()
	homes.parcels.look()
	ok("without it there is no marker", not homes.News.knows(&"parcel:town_corn"))
	pack.add("town_corn")
	put(Town.frame_of(2) * Vector3(2.9, 0.2, 7.1))
	await ticks(600)
	homes.rules.rows[2]["stores"] = [10.0, 50.0, 50.0]
	await ticks(40)
	var trust := [Standing.of(WHO), Standing.of(&"chapel")]
	ok("at the table it can be handed over", homes.parcels.offer_table(2, "E", false) and "Hand Over the Sack of Corn" in homes.prompt.offered(), homes.prompt.offered())
	var lying: int = p.loot.loose.size()
	ok("so it is", homes.parcels.hand_over(0) and pack.count("town_corn") == 0 and not homes.parcels.hand_over(0))
	ok("they eat of it", homes.rules.rows[2]["stores"][0] > 48.0, homes.rules.rows[2]["stores"])
	ok("something comes back", p.loot.loose.size() > lying)
	ok("both think better of who carried it", Standing.of(WHO) > trust[0] and Standing.of(&"chapel") > trust[1], [trust, Standing.of(WHO), Standing.of(&"chapel")])
	ok("there is no more for a while", not homes.parcels.is_ready(0) and Standing.errand(WHO)["next"] > Parcels.now() + 2000.0)
	# The church sends water, and it is opened on the way.
	Standing.did(&"chapel", &"gave_sick", 20.0)
	var lucille: Life.Person = homes.lives[2].find(Town.LUCILLE)
	ok("the church sends water", homes.parcels.take(2, lucille) and pack.count("town_water") == 1)
	var before := Standing.of(&"chapel")
	lying = p.loot.loose.size()
	ok("it can be opened", homes.parcels.open("town_water") and pack.count("town_water") == 0 and p.loot.loose.size() > lying and not homes.parcels.open("town_water"))
	ok("and they hear of it", Standing.of(&"chapel") < before - 10.0 and Standing.deeds(&"chapel")[-1][0] == "opened" and not Parcels.recalls(2, "opened").is_empty(), Standing.of(&"chapel") - before)
	# Fish does not keep.
	_wipe()
	pack.put({"id": "town_fish", "n": 1, "since": Parcels.now() - 3000.0})
	p.logistics.pack.load_rows(JSON.parse_string(JSON.stringify(pack.pack_rows())))
	ok("when it was sent is saved with it", absf(pack.slots[0]["since"] - Parcels.now() + 3000.0) < 30.0, pack.slots)
	var box: Node3D = p.logistics.supplies.leave("town_fish", 1, p.player.global_position)
	box.since = pack.slots[0]["since"]
	pack.slots.clear()
	ok("and stays with it on the ground", p.logistics.collect(box) and pack.slots[0].get("since", 0.0) == box.since, pack.slots)
	put(at(Vector3(2.6, 0.2, 3.9)))
	await ticks(420)
	homes.rules.rows[0]["stores"] = [50.0, 50.0, 10.0]
	ok("late fish is not worth much, whoever brings it", homes.parcels.hand_over(1) and homes.rules.rows[0]["stores"][2] < 30.0 and Standing.of(WHO) < 2.0, [homes.rules.rows[0]["stores"], Standing.of(WHO)])
	_wipe()
	Standing.did(&"crew", &"gave_water", 20.0)
	Standing.set_errand(&"crew", Parcels.now() - 4000.0, 0.0)
	ok("after an hour they stop waiting for word", not homes.parcels.is_ready(1))
	pack.slots.clear()
