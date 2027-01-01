extends Node
## Fishing in the game itself: which water has which fish, that everybody sees the same ones, how each
## kind fights, and a whole catch with the real keys from the bank of the river to the pan, the dogs
## and the Black Market.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_fishing.tscn -- --no-signin

const Facing := preload("res://tools/qa_look.gd")
const Fishing := preload("res://scripts/fishing/fishing.gd")
const Catalog := preload("res://scripts/fishing/fish_catalog.gd")
const Waters := preload("res://scripts/fishing/fish_waters.gd")
const Fight := preload("res://scripts/fishing/fish_fight.gd")
const Guest := preload("res://scripts/fishing/fish_guest.gd")
const Creel := preload("res://scripts/fishing/fish_creel.gd")
const KitSave := preload("res://scripts/survival/survival_save.gd")

const SAVES: Array[String] = ["user://qa_fishing.json", "user://qa_fishing_kit.json", "user://qa_fishing_skills.json"]

var fails := 0
var p: Node3D
var f: Fishing


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		p.player.health = maxf(p.player.health, 60.0)
		await get_tree().process_frame


func _wipe() -> void:
	for path in SAVES:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _ready() -> void:
	Engine.max_fps = 0
	_wipe()
	Creel.path = SAVES[0]
	KitSave.path = SAVES[1]
	SkillTrees.save_override = SAVES[2]
	Climate.hold(1.3)  # Summer, whatever the calendar says.
	if "--world" not in OS.get_cmdline_user_args():
		_kinds()
		_fights()
		_guests()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for id: String in ["fishing_rod"]:
		preload("res://scripts/field_gear/field_gear.gd").give(p, id, 6 if id == "road_flare" else 1)  # Nobody starts with one.
	for i in 12:
		await get_tree().physics_frame
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	f = p.fishing
	p.zone.atmosphere.set_time_of_day(8.0)
	_where()
	await _catch_one()
	await _break_off()
	await _pan()
	_market()
	await _bag()
	await _legend()
	_kept()
	p.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_wipe()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


# Without the world

func _kinds() -> void:
	ok("there are over thirty kinds", Catalog.FISH.size() > 30, Catalog.FISH.size())
	var runs: Array[float] = []
	for season in 4:
		Climate.hold(season + 0.3)
		var salmon := 0
		for i in 400:
			salmon += int(Catalog.pick(Catalog.Water.RIVER, 12.0, 0.0, i / 400.0) == "salmon")
		runs.append(salmon)
	ok("salmon run in autumn", runs[2] > runs[1] * 1.8 and runs[3] < runs[1], runs)
	Climate.hold(1.3)
	for water: int in Catalog.Water.values():
		for hour: float in [2.0, 7.0, 12.0, 19.0]:
			var kinds: Dictionary[String, bool] = {}
			for i in 200:
				kinds[Catalog.pick(water, hour, 0.0, i / 200.0)] = true
			ok("%s at %d has several" % [Catalog.WATER_NAMES[water], hour], kinds.size() >= 3 and not kinds.has(""), kinds.size())
	for id: String in Catalog.FISH:
		var row: Dictionary = Catalog.FISH[id]
		if Catalog.weigh(id, 0.0) > Catalog.weigh(id, 1.0) or absf(Catalog.weigh(id, 1.0) - row["kg"][2]) > 0.01 or not (row["likes"] as Dictionary).keys().all(func(bait: String) -> bool: return bait in Catalog.BAITS):
			ok("%s is written right" % id, false)
	ok("a trophy is worth more", Catalog.worth("pike", 17.0) > Catalog.worth("pike", 4.0) * 2)


## Whoever reels all the time loses the large ones, and whoever lets go in time never does.
func _fights() -> void:
	for id: String in Catalog.FISH:
		for part: float in [0.4, 1.0]:
			var kilos := Catalog.weigh(id, part)
			var good := 0
			var longest := 0.0
			for luck in 6:
				var fight := Fight.new(id, kilos, 14.0, 1.0, false, luck)
				while fight.over == Fight.End.NONE and fight.seconds < 200.0:
					fight.step(1.0 / 60.0, fight.tension < 0.8 and fight.mood != Fight.Mood.LEAP, -fight.pull_side)
				good += 1 if fight.over == Fight.End.LANDED else 0
				longest = maxf(longest, fight.seconds)
			if good < 6 or longest > 75.0:
				ok("%s of %.1f kg can be landed" % [id, kilos], false, [good, longest])
	var clumsy := Fight.new("tuna", 60.0, 14.0, 1.0, false, 3)
	while clumsy.over == Fight.End.NONE and clumsy.seconds < 60.0:
		clumsy.step(1.0 / 60.0, true, 0.0)
	ok("a tuna breaks the line of whoever only reels", clumsy.over == Fight.End.SNAPPED)
	for id: String in Catalog.LEGENDS:
		var row: Dictionary = Catalog.LEGENDS[id]
		var fight := Fight.new(row["fish"], row["kg"], 14.0, 1.0, true, 1)
		while fight.over == Fight.End.NONE and fight.seconds < 200.0:
			fight.step(1.0 / 60.0, fight.tension < 0.8 and fight.mood != Fight.Mood.LEAP, -fight.pull_side)
		ok("%s takes a while, and can be landed" % row["name"], fight.over == Fight.End.LANDED and fight.seconds > 15.0, snappedf(fight.seconds, 0.1))


func _guests() -> void:
	for id: String in Catalog.FISH:
		var bites := 0
		for i in 12:
			var best := "worm"
			for bait: String in Catalog.BAITS:
				if Catalog.likes(id, bait) > Catalog.likes(id, best):
					best = bait
			var guest := Guest.new({"id": id}, Vector2(6, 0), best)
			var twitched := 9.0
			for k in 60 * 25:
				twitched = 0.0 if best == "fly" and twitched > 1.6 else twitched + 1.0 / 60.0
				var told := guest.tick(1.0 / 60.0, Vector2.ZERO, Fishing.DRAWS if best == "spinner" else 0.0, twitched)
				if told == Guest.Told.BITE:
					bites += 1
					break
				if told == Guest.Told.GONE:
					break
		if bites < 7:
			ok("%s takes what it likes best" % id, false, bites)


# In the world

func _where() -> void:
	var field: WorldField = p.zone.field
	for row: Array in [["the pass", Vector2(field.river_x(-4500), -4500), Catalog.Water.MOUNTAIN], ["the river", Vector2(field.river_x(1500), 1500), Catalog.Water.RIVER], ["its mouth", Vector2(field.river_x(3000), 3000), Catalog.Water.LOWER]]:
		var water := f.waters.at(row[1].x, row[1].y)
		ok("%s is %s" % [row[0], Catalog.WATER_NAMES[row[2]]], not water.is_empty() and water["kind"] == row[2], water)
	for id: String in Catalog.LEGENDS:
		var home := f.waters.lair(id)
		var water := f.waters.at(home.x, home.y)
		ok("%s has a hole with fish of its kind" % Catalog.LEGENDS[id]["name"], not water.is_empty() and water["kind"] in Catalog.FISH[Catalog.LEGENDS[id]["fish"]]["in"], [home, water])
	var spot := Vector2(field.river_x(1500), 1500)
	var others := Waters.new(p.zone)
	var mine := f.waters.near(spot, 40.0)
	var theirs := others.near(spot, 40.0)
	ok("everybody sees the same fish", mine.size() > 0 and str(mine) == str(theirs), mine.size())
	f.waters.take(mine[0]["key"])
	ok("one that is caught is gone", f.waters.near(spot, 40.0).size() == mine.size() - 1)
	var total := 0
	var bags := 0
	for i in 40:
		for fish in f.waters.near(Vector2(field.river_x(200 + i * 60), 200 + i * 60), 30.0):
			total += 1
			bags += 1 if fish["id"] == Catalog.SUNK else 0
	ok("the river is full of them", total > 160, "%d in 40 places, %d bags" % [total, bags])


## On the bank of the river, with the crosshair on the water.
func _stand_at(z: float) -> void:
	var field: WorldField = p.zone.field
	var x := field.river_x(z)
	var side := x + 8.0
	while not f.waters.at(side, z).is_empty():
		side += 0.25
	side += 0.8
	p.player.global_position = p.zone.to_global(Vector3(side, field.height_at(side, z) + 0.3, z))
	p.player.velocity = Vector3.ZERO
	p.player.reset_physics_interpolation()
	await ticks(90)
	await Facing.at(p, p.zone.to_global(Vector3(side - 11.0, field.river_level(z), z)))
	await ticks(40)


func _press(action: String, down: bool) -> void:
	if down:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _tap(action: String, frames := 3) -> void:
	_press(action, true)
	await ticks(frames)
	_press(action, false)
	await ticks(2)


func _cast() -> void:
	_press("attack", true)
	await ticks(30)
	_press("attack", false)
	for i in 180:
		await ticks(1)
		if f.phase == Fishing.Phase.WAIT:
			return


## Puts a certain fish on the hook, by letting it see the bait.
func _send(id: String, kilos: float, more := {}) -> void:
	var spot := Vector2(f.lure.x, f.lure.z)
	var water := f.waters.at(spot.x, spot.y)
	var fish := {"key": "qa%d" % Time.get_ticks_usec(), "id": id, "kilos": kilos, "infected": false, "legend": "", "home": spot, "wide": 0.0, "pace": 0.1, "phase": 0.0, "level": water["level"], "deep": 0.3}
	fish.merge(more, true)
	f.guest = Guest.new(fish, spot + Vector2(1.5, 0), f.bait)


func _bite() -> bool:
	for i in 60 * 25:
		await ticks(1)
		if f.guest and f.guest.doing == Guest.Doing.BITES:
			return true
	return false


func _play(seconds := 120.0) -> int:
	for i in int(seconds * 60.0):
		if f.phase != Fishing.Phase.FIGHT:
			break
		var fight := f.fight
		_press("attack", fight.tension < 0.8 and fight.mood != Fight.Mood.LEAP)
		_press("move_right", fight.pull_side < 0.0)
		_press("move_left", fight.pull_side > 0.0)
		await ticks(1)
	for action: String in ["attack", "move_left", "move_right"]:
		_press(action, false)
	return f.phase


func _catch_one() -> void:
	await _stand_at(1500.0)
	p.player._set_weapon("glock")
	await ticks(20)
	ok("the key says it", f.offered().contains("Fish Here"), [Facing.said(p), f.may_fish(), f.aimed_water(), f._stand, p.zone.to_local(p.player.global_position), p.player.is_on_floor()])
	p.player.camera_rig.yaw += PI
	await ticks(30)
	ok("and not with the back to the water", not f.offered().contains("Fish Here"), f.offered())
	p.player.camera_rig.yaw -= PI
	await ticks(30)
	await _tap("interact")
	ok("the rod is out and the gun is away", f.phase == Fishing.Phase.READY and p.player.weapon == "" and f.told().size() == 11, [f.phase, p.player.weapon])
	await ticks(30)
	var hand: Vector3 = p.player.humanoid._bone_pos("hand_r")
	ok("it is in the right hand", f.rod.rod.global_position.distance_to(hand) < 0.22, f.rod.rod.global_position.distance_to(hand))
	var left: Vector3 = p.player.humanoid._bone_pos("hand_l")
	ok("and the left hand is on the crank", (f.rod.rod.global_transform * Vector3(-0.09, -0.06, -0.085)).distance_to(left) < 0.25, (f.rod.rod.global_transform * Vector3(-0.09, -0.06, -0.085)).distance_to(left))
	await _cast()
	ok("the bait is in the water", f.phase == Fishing.Phase.WAIT and not f.waters.at(f.lure.x, f.lure.z).is_empty(), f.lure)
	var waited := 0
	for i in 60 * 60:
		if f.guest and f.guest.doing == Guest.Doing.BITES:
			break
		waited += 1
		await ticks(1)
	ok("something bites within a minute, with nobody's help", f.guest != null and f.guest.doing == Guest.Doing.BITES, "%.1f s" % (waited / 60.0))
	await _tap("attack")
	ok("a press sets the hook", f.phase == Fishing.Phase.FIGHT)
	await _play()
	ok("and it is landed", f.phase == Fishing.Phase.SHOW and f.creel.fish.size() == 1 and f.hud.catch_shown(), f.creel.fish)
	await ticks(60)
	await _tap("attack")
	ok("another press goes on", f.phase == Fishing.Phase.READY)
	await ticks(10)
	await _tap("reload")
	ok("the reload key changes the bait", f.bait == "spinner", f.bait)
	var kick := InputEventAction.new()
	kick.action = "kick"
	kick.pressed = true
	Input.parse_input_event(kick)
	await ticks(4)
	ok("the kick key opens the log, and does not kick", f.log_view.is_open() and p.player.brawl.kicks == 0, [f.log_view.is_open(), p.player.brawl.kicks])
	await ticks(5)
	f.log_view.close()
	await ticks(5)


func _break_off() -> void:
	await _cast()
	await _send("salmon", 14.0)
	_press("attack", true)  # A spinner only works on the move, and that hooks by itself.
	for i in 60 * 12:
		await ticks(1)
		if f.phase != Fishing.Phase.WAIT:
			break
	ok("a moving spinner hooks what hits it", f.phase == Fishing.Phase.FIGHT, f.phase)
	f.fight = Fight.new("tuna", 60.0, 14.0, 1.0, false, 3)
	for i in 60 * 20:
		await ticks(1)
		if f.phase != Fishing.Phase.FIGHT:
			break
	_press("attack", false)
	ok("reeling against a giant breaks the line", f.phase == Fishing.Phase.READY and f.creel.fish.size() == 1, f.phase)
	await ticks(5)
	p.player._set_weapon("glock")
	await ticks(4)
	ok("drawing a gun puts the rod away", f.phase == Fishing.Phase.AWAY and p.player.weapon == "glock" and not p.player.hands_full and f.told().is_empty(), [f.phase, p.player.weapon, p.player.hands_full])
	await _stand_at(1500.0)
	f.take_out()
	await ticks(4)
	f.stow()
	await ticks(4)
	ok("putting it away gives the gun back", p.player.weapon == "glock" and not p.player.faces_view, p.player.weapon)


func _pan() -> void:
	var kit: Node = p.survival
	f.creel.fish.clear()
	f.creel.fillets = 0
	ok("no fish, no fish to cook", kit.satchel.count("fish") == 0)
	f.creel.land("walleye", 4.0)
	f.creel.land("perch" if Catalog.known("perch") else "yellow_perch", 0.3)
	f.creel.land("channel_cat", 3.0, true)
	var meals: int = kit.satchel.count("fish")
	ok("each counts by its size, and an infected one does not", meals == Catalog.meals(4.0) + Catalog.meals(0.3), meals)
	ok("the pan knows it", kit.next_dish() == "grilled_fish", kit.next_dish())
	kit.grant("potato", 1)
	ok("and prefers it with potatoes", kit.next_dish() == "fish_potatoes" and kit.cook("fish_potatoes") and kit.satchel.count("fish_potatoes") == 1)
	ok("which takes one meal off", kit.satchel.count("fish") == meals - 1)
	ok("a dog gets raw fish", kit.dog_food() == "fish" and kit.give_food() > 10.0 and kit.satchel.count("fish") == meals - 2)
	kit.give_back("fish")
	ok("and what was not eaten comes back", kit.satchel.count("fish") == meals - 1)
	while kit.satchel.count("fish") > 0:
		kit.cook("grilled_fish")
	ok("all of it can be cooked, and the infected one is left", kit.satchel.count("grilled_fish") == meals - 1 and f.creel.fish.size() == 1, f.creel.fish)
	kit.needs.food = 30.0
	kit.eat("grilled_fish")
	ok("it fills", kit.needs.food > 70.0, kit.needs.food)
	await ticks(2)


func _market() -> void:
	var market: Node = p.get_node("BlackMarket")
	f.creel.fish.clear()
	f.creel.land("pike", 6.0)
	f.creel.land("bluegill", 0.2)
	var worth := f.creel.worth(0)
	var table: RefCounted = market.table_with(market.trader_of(market.stalls[0]))
	ok("each fish has its own line", table.bag.rows().any(func(row: Dictionary) -> bool: return row["label"].begins_with("Northern Pike") and row["worth"] == worth))
	var before: int = p.trading.hardware
	table.put("fish:0", 1)
	table.want("hardware", 1)
	ok("and is taken for something else", table.strike() and p.trading.hardware == before + 1 and f.creel.fish.size() == 1, [worth, table.hitch()])
	for i in 20:
		f.creel.land("bluegill", 0.1 + i * 0.05)
	ok("the creel is never overfull, and keeps the best", f.creel.fish.size() == Creel.ROOM and f.creel.fish.any(func(fish: Dictionary) -> bool: return fish["kg"] > 1.0))


func _bag() -> void:
	await _stand_at(1500.0)
	f.take_out()
	await ticks(20)
	await _cast()
	var loot: Node = p.loot
	var before: int = loot._all_pickups().size()
	f.guest = Guest.new({"key": "qa_bag", "id": Catalog.SUNK, "kilos": 6.0, "infected": false, "legend": "", "home": Vector2(f.lure.x, f.lure.z), "level": f.lure.y, "deep": 0.3}, Vector2(f.lure.x, f.lure.z), "worm")
	f._set_hook()
	await _play(40.0)
	await ticks(20)
	ok("a sunken bag spills what it holds", f.phase == Fishing.Phase.READY and loot._all_pickups().size() > before, [f.phase, loot._all_pickups().size() - before])
	f.stow()


func _legend() -> void:
	p.zone.atmosphere.set_time_of_day(22.0)
	ok("a legend is home at its hours", not f.waters.legend("ferryman").is_empty() and f.waters.legend("long_tom").is_empty())
	await _stand_at(2060.0)
	f.take_out()
	await ticks(20)
	await _cast()
	var great := f.waters.legend("ferryman")
	f.guest = Guest.new(great, Vector2(f.lure.x, f.lure.z), "live")
	f._set_hook()
	await _play()
	ok("The Ferryman comes ashore", f.phase == Fishing.Phase.SHOW and f.creel.legends.has("ferryman") and f._laid.is_finite(), f.phase)
	ok("and is not met again at once", f.waters.legend("ferryman").is_empty())
	await ticks(60)
	f.stow()


func _kept() -> void:
	f.creel.save()
	var again := Creel.new()
	ok("all of it is kept", again.fish.size() == f.creel.fish.size() and again.log.size() == f.creel.log.size() and again.legends.has("ferryman"), [again.fish.size(), again.log.size()])
	var file := FileAccess.open(Creel.path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"owners": {f.creel.owner: {"fish": [{"id": "pike", "kg": 1e9}, {"id": "whale"}, 7], "log": {"pike": {"n": -4, "best": "x"}, "no": {}}, "legends": {"x": 1}, "fillets": "many"}}}))
	file.close()
	var odd := Creel.new()
	ok("a file that somebody wrote in does no harm", odd.fish.size() == 1 and odd.fish[0]["kg"] < 40.0 and odd.log.size() == 1 and odd.legends.is_empty(), odd.fish)
