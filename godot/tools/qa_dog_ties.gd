extends "res://tools/qa_dog_pack.gd"
## What passes between a player and their dogs: a hand on them, being sent, learning from it, a stick,
## lying close, standing over somebody who is down, bandages, names, and what friends see of it all.
## godot --headless --path godot res://tools/qa_dog_ties.tscn -- --no-signin

const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")


func _ready() -> void:
	Engine.max_fps = 0
	_clean_up()
	Climate.hold(1.4)  # A mild day, whatever the date.
	Career.use_qa_account("qa_wildlife_dogs")
	Save.path = FILES[0]
	TradeSave.path = FILES[1]
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for id: String in ["fishing_rod"]:
		preload("res://scripts/field_gear/field_gear.gd").give(p, id, 6 if id == "road_flare" else 1)  # Nobody starts with one.
	await ticks(10)
	w = p.get_node("Wildlife")
	p.zone.atmosphere.day_length_seconds = 1.0e9
	p.zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	p.zone.atmosphere.set_time_of_day(12.0)
	clear_all()
	w._loose = false
	for row in Spawns.herds_near(Vector2(700, -900), 1500.0):
		if Places.field().slope_at(row["spot"].x, row["spot"].y) < 0.12:
			meadow = on_land(Vector3(row["spot"].x, 0, row["spot"].y))
			break
	await _check_hand()
	await _check_scout()
	await _check_attack()
	await _check_fetch()
	await _check_stick()
	await _check_fishing()
	await _check_close()
	await _check_bandage()
	await _check_names_and_saves()
	_check_net()
	p.queue_free()
	await ticks(3)
	_clean_up()
	print("%s  qa_dog_ties  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func fresh(breed: String, off := Vector3(2, 0, 0), soul := 7) -> Dog:
	await begin()
	w.crew.stick_again = 1.0e9
	if is_instance_valid(w.crew.stick):
		w.crew.stick.free()
	w.crew.stick = null
	w.crew.still = 0.0
	return own(breed, off, soul)


func _check_hand() -> void:
	var dog: Dog = await fresh("lab", Vector3(1.2, 0, 0))
	dog.bond = 0.8
	live(1.0)
	await _look_at_dog()
	var bond := dog.bond
	Input.action_press("interact")
	await both(2)
	var poses := {}
	var knelt := false
	var touched := INF
	var until := Time.get_ticks_msec() + 5200
	while Time.get_ticks_msec() < until:
		await both(1)
		poses[dog.pose] = true
		knelt = knelt or p.player.net_crouching
		var at: Vector3 = p.player.humanoid.actions.touch
		if at.is_finite():
			touched = minf(touched, at.distance_to(dog.global_transform * dog.rig.coat_at(0.0)))
	ok("while the key is held the hand stays on it, down on one knee", w.crew.hands.busy() and w.crew.hands.strokes > 2.0 and knelt, [w.crew.hands.strokes, knelt])
	ok("the hand is on the dog", touched < 0.12, touched)
	ok("it leans in, and then rolls over", poses.has(Dog.Pose.LEAN) and poses.has(Dog.Pose.BELLY), poses.keys())
	ok("friends are told of the gesture", p.player.humanoid.actions.net().get("ac") == "pet", p.player.humanoid.actions.net())
	Input.action_release("interact")
	await both(30)
	ok("letting go ends it, and the player stands up", not w.crew.hands.busy() and not p.player.kneeling and not p.player.net_crouching and p.player.humanoid.actions.kind != "pet")
	ok("they are closer for it, and it was told nothing else", dog.bond > bond and dog.order == Dog.Order.FOLLOW)
	live(2.0)
	ok("and it gets up again", dog.pose != Dog.Pose.BELLY and absf(dog.rig.rotation.z) < 0.3, dog.rig.rotation.z)


func _check_scout() -> void:
	var dog: Dog = await fresh("shepherd")
	live(1.0)
	var goal := on_land(w.here + Vector3(22, 0, 0))
	ok("one can be sent to a place", w.crew.errands.send_to(&"go", null, goal) and dog.errand == &"go")
	live(0.3)
	ok("a new one looks back first", dog.position.distance_to(w.here) < 4.0 and absf(dog.rig.tilt_head) > 0.1, dog.rig.tilt_head)
	var there := live(12.0, func() -> bool: return dog.position.distance_to(goal) < 1.5)
	ok("then it goes there", there > 0.0, [there, dog.position.distance_to(goal)])
	live(14.0, func() -> bool: return dog.order == Dog.Order.STAY)
	ok("noses about and waits there", dog.order == Dog.Order.STAY and dog.posted and dog.position.distance_to(goal) < 6.0, [dog.order, dog.position.distance_to(goal)])
	ok("it says that nothing is there", "ALL CLEAR" in w.cue.words, w.cue.words)
	ok("and has learned from it", dog.skills[&"go"] > 0.02, dog.skills)
	var knew := dog.skills[&"go"]
	await stand_at(dog.position + Vector3(1.2, 0, 0), dog.position)
	dog.stroked(0.6, true)
	ok("a hand on it right after that is praise", dog.skills[&"go"] > knew + 0.03, dog.skills)
	dog.let_go()
	live(0.3)
	await stroll(Vector3(1, 0, 0), 2.5, 7.0)
	ok("once its person walks on it comes along", dog.order == Dog.Order.FOLLOW and dog.position.distance_to(w.here) < 8.0, dog.position.distance_to(w.here))
	var far := on_land(w.here + Vector3(80, 0, 0))
	w.crew.errands.send_to(&"go", null, far)
	ok("it goes no further than it has learned to", dog.errand_at.distance_to(w.here) < dog.reach_of(&"go") + 4.0, dog.errand_at.distance_to(w.here))
	w.crew.whistle()
	ok("the whistle calls it back", dog.errand == &"" and dog.order == Dog.Order.FOLLOW)
	# One that lies in wait where it is sent.
	var foe := infected(w.here + Vector3(20, 0, 0))
	await both(2)
	w.crew.errands.send_to(&"go", null, on_land(w.here + Vector3(20, 0, 2)))
	var turned := live(12.0, func() -> bool: return dog.errand == &"")
	ok("it does not run into one that is awake, and warns", turned > 0.0 and dog.barks > 0 and dog.position.distance_to(w.to_local(foe.global_position)) > 1.5, [turned, dog.barks])
	clear_infected()


func _check_attack() -> void:
	var dog: Dog = await fresh("rottweiler")
	live(0.6)
	var foe := infected(w.here + Vector3(17, 0, 0))
	await both(2)
	await turn_to(foe.global_position + Vector3.UP * 0.9)
	var aimed: Array = w.crew.errands.aimed()
	ok("looked at, an infected is what is meant", aimed.size() == 3 and aimed[0] == &"get" and aimed[1] == foe, aimed)
	live(2.0)
	ok("by itself it lets one that far off be", dog.position.distance_to(w.here) < 6.0, dog.position.distance_to(w.here))
	var before := dog.bites
	w.crew.errands.send()
	var bitten := live(12.0, func() -> bool: return dog.bites > before)
	ok("sent, it goes in and bites", bitten > 0.0, bitten)
	live(30.0, func() -> bool: return not is_instance_valid(foe) or foe.dead)
	ok("until it is down", not is_instance_valid(foe) or foe.dead or dog.downed, [dog.health, dog.downed])
	live(0.5)
	ok("and comes back wiser", dog.errand == &"" and (dog.skills[&"get"] > 0.02 or dog.downed), dog.skills)
	clear_infected()
	await begin()
	var small := own("greyhound", Vector3(2, 0, 0))
	small.nature["bold"] = 0.05
	small.bond = 0.1
	small.health = small.full_health * 0.4
	infected(w.here + Vector3(14, 0, 0))
	await both(2)
	w.crew.errands.send_to(&"get", w.dog_foes()[0], w.to_local(w.dog_foes()[0].global_position))
	live(3.0)
	ok("a frightened one will not go in alone", small.errand == &"" and small.position.distance_to(w.here) < 9.0, small.position.distance_to(w.here))
	clear_infected()


func _check_fetch() -> void:
	var dog: Dog = await fresh("lab")
	live(0.6)
	var Spill := preload("res://scripts/world_gen/loot_spill.gd")
	var at: Vector3 = p.zone.to_global(on_land(w.here + Vector3(12, 0, 0)))
	var cash: float = p.trading.hardware
	var thing: Node3D = Spill.put(p, ["hardware", 37], at + Vector3.UP * 0.3, at)
	thing.age = 5.0
	await both(3)
	ok("small loot can be brought", thing in w.crew.errands.light_things())
	w.crew.errands.send_to(&"fetch", thing, w.to_local(thing.global_position))
	var took := live(12.0, func() -> bool: return dog.cargo == thing)
	ok("it runs and takes it in its mouth", took > 0.0 and dog.mouth_full(), took)
	live(0.5)
	ok("where it is seen by all", dog.cargo == thing and thing.global_position.distance_to(dog.global_transform * dog.rig.mouth()) < 0.3)
	live(12.0, func() -> bool: return dog.cargo == null)
	ok("and lays it down before its person", dog.cargo == null and dog.errand == &"" and dog.skills[&"fetch"] > 0.02, dog.skills)
	for i in 300:  # A busy machine takes longer over it.
		if p.trading.hardware != cash:
			break
		await both(1)
	ok("who has it then", p.trading.hardware == cash + 37, [cash, p.trading.hardware])
	var other: Node3D = Spill.put(p, ["hardware", 5], at + Vector3.UP * 0.3, at)
	other.age = 5.0
	await both(2)
	w.crew.errands.send_to(&"fetch", other, w.to_local(other.global_position))
	live(12.0, func() -> bool: return dog.cargo == other)
	dog.mauled(900.0, w.player.global_position)
	ok("one that goes down drops it, and nothing is lost", is_instance_valid(other) and dog.cargo == null and other.is_processing() and not other.has_meta(&"dog"))
	other.queue_free()
	# Two of them after one thing.
	for game: bool in [true, false]:
		dog = await fresh("lab")
		var mate := own("greyhound", Vector3(-2, 0, 0))
		var prize: Node3D
		if game:
			prize = w.add_rabbit(on_land(w.here + Vector3(10, 0, 0)))
			prize.hit_from = p.player.global_position
			prize.take_hit(5.0)
		else:
			prize = Spill.put(p, ["hardware", 5], at + Vector3.UP * 0.3, at)
			prize.age = 5.0
		await both(2)
		for one: Dog in [dog, mate]:
			one.send(&"fetch", prize, w.to_local(prize.global_position))
		var most := [0]
		live(14.0, func() -> bool:
			var bearers := [dog, mate].filter(func(one: Dog) -> bool: return is_instance_valid(one.cargo) or is_instance_valid(one.carries)).size()
			most[0] = maxi(most[0], bearers)
			return false)
		ok("two sent for one %s do not both carry it" % ("rabbit" if game else "find"), most[0] == 1 and dog.cargo == null and mate.cargo == null and dog.errand == &"" and mate.errand == &"", most[0])
		if is_instance_valid(prize):
			prize.queue_free()


func _check_stick() -> void:
	var dog: Dog = await fresh("lab")
	live(1.0)
	w.crew.stick_again = 0.0
	w.crew.quiet_for = 60.0
	var found := live(25.0, func() -> bool: return dog.has_stick())
	ok("in a quiet moment it finds a stick", found > 0.0, found)
	live(15.0, func() -> bool: return is_instance_valid(w.crew.stick) and w.crew.stick.by == null)
	var stick: Node3D = w.crew.stick
	ok("and lays it at its person's feet", is_instance_valid(stick) and stick.free_to_take() and stick.position.distance_to(w.here) < 2.3, stick.position.distance_to(w.here) if is_instance_valid(stick) else -1.0)
	live(1.0)
	ok("where it waits, all eagerness", dog.doing == &"wait_throw" and dog.rig.wag > 0.9, dog.doing)
	await both(2)
	await turn_to(stick.global_position)
	await look_for("Throw the Stick")
	ok("the key throws it", "Throw the Stick" in w.offered(), w.offered())
	var from := stick.position
	await press()
	var flew := live(5.0, func() -> bool: return stick.thrown == 1 and not stick.flying)
	ok("a good way", flew > 0.0 and stick.position.distance_to(from) > 8.0, [flew, stick.position.distance_to(from)])
	var back := live(20.0, func() -> bool: return stick.by == null and stick.position.distance_to(w.here) < 2.5)
	ok("a labrador brings it back", back > 0.0, [back, dog.doing, stick.position.distance_to(w.here)])
	# The others do as they are.
	for row: Array in [["husky", &"chew"], ["terrier", &"tease"]]:
		var one: Dog = await fresh(row[0])
		one.nature["lively"] = 0.9
		live(0.5)
		w.crew.take_stick(one)
		one._take_up(row[1], 1.45)
		var seen := {}
		live(24.0, func() -> bool:
			seen[one.pose] = true
			return not one.has_stick())
		ok("a %s may %s with it, and gives it up in the end" % row, not one.has_stick() and seen.has(Dog.Pose.CHEW if row[1] == &"chew" else Dog.Pose.BOW), [seen.keys(), one.doing])


## With a fish on the line it comes to look, barks when the fish jumps, and smells what is landed.
func _check_fishing() -> void:
	var dog: Dog = await fresh("lab", Vector3(5, 0, 3))
	var rod: Node3D = p.fishing
	live(1.0)
	ok("without a fish the line is nothing to a dog", dog.doing != &"angle", dog.doing)
	rod.set_process(false)
	var way: Vector3 = w.player_view()
	rod.lure = p.zone.to_local(w.to_global(w.here + way * 12.0))
	rod.fight = rod.Fight.new("rainbow_trout", 1.2, 12.0)
	rod.fight.mood = rod.Fight.Mood.RUN
	rod.phase = rod.Phase.FIGHT
	var came := live(6.0, func() -> bool: return dog.doing == &"angle" and dog.speed < 0.1 and dog.position.distance_to(w.here) < 2.6)
	ok("a fish on the line brings it to the water", came > 0.0, [came, dog.doing, dog.position.distance_to(w.here)])
	live(0.6)
	ok("where it looks at the fish", dog.forward().dot(way) > 0.7, dog.forward().dot(way))
	var barks := dog.barks
	rod.fight.mood = rod.Fight.Mood.LEAP
	live(3.5)
	ok("and barks when that jumps", dog.barks > barks, dog.barks - barks)
	rod.fight = null
	rod.phase = rod.Phase.SHOW
	rod._body = MeshInstance3D.new()
	rod._stage.add_child(rod._body)
	rod._body.position = p.zone.to_local(w.to_global(w.here + way * 1.5 + way.cross(Vector3.UP) * 1.2))
	live(4.0)
	ok("one that lies on the ground is smelled", dog.pose == Dog.Pose.TRACK and dog.flat_gap(w.to_local(rod._body.global_position)) < 1.3, [dog.pose, dog.flat_gap(w.to_local(rod._body.global_position))])
	rod._body.position += Vector3.UP * 1.6
	live(1.5)
	ok("one held up is begged for", dog.pose == Dog.Pose.BEG, dog.pose)
	ok("from its place beside its person", dog.position.distance_to(w.here) < 2.6, dog.position.distance_to(w.here))
	rod._body.free()
	rod.phase = rod.Phase.AWAY
	live(1.0)
	ok("and then it is over", dog.doing != &"angle", dog.doing)
	await _check_waiting(rod, way)
	await _check_kinds_of_catch(rod, way)
	rod.phase = rod.Phase.AWAY
	rod._hooked = {}
	rod.set_process(true)


## Before the bite, at it, and after the one that got away.
func _check_waiting(rod: Node3D, way: Vector3) -> void:
	var dog: Dog = await fresh("pointer", Vector3(5, 0, 3))
	way = w.player_view()
	rod.lure = p.zone.to_local(w.to_global(w.here + way * 10.0))
	rod.guest = null
	rod.phase = rod.Phase.WAIT
	var sat := live(14.0, func() -> bool: return dog.doing == &"wait_bite" and dog.pose == Dog.Pose.SIT)
	ok("while the line is out it sits down by the water", sat > 0.0 and dog.position.distance_to(w.here) < 2.6, [sat, dog.doing, dog.pose, dog.position.distance_to(w.here)])
	live(45.0)
	ok("and lies down when nothing comes", dog.pose == Dog.Pose.LIE and dog.doing == &"wait_bite", [dog.pose, dog.doing])
	rod.guest = rod.Guest.new({"id": "rainbow_trout", "kilos": 1.2, "key": "qa"}, Vector2(rod.lure.x, rod.lure.z), "worm")
	rod.guest.doing = rod.Guest.Doing.LOOKS
	live(0.2)
	ok("its ears go up for a fish at the bait", dog.rig.ears > 0.8, dog.rig.ears)
	rod.guest.doing = rod.Guest.Doing.BITES
	live(0.4)
	ok("a pointer points at the bite", dog.pose == Dog.Pose.POINT, dog.pose)
	rod.guest = null
	rod.fight = rod.Fight.new("rainbow_trout", 1.2, 10.0)
	rod.phase = rod.Phase.FIGHT
	live(3.0)
	ok("then it watches the fight", dog.doing == &"angle", dog.doing)
	rod.fight = null
	rod.phase = rod.Phase.READY
	live(1.0)
	ok("it looks for one that got away", w.crew.lost > 0.0 and dog.forward().dot(way) > 0.6, [w.crew.lost, dog.forward().dot(way)])
	live(2.6)
	ok("and then at its person, with its ears down", dog.doing == &"angle" and dog.rig.ears < 0.0, [dog.doing, dog.rig.ears])
	live(3.0)
	ok("between two casts it stays where it is", dog.doing == &"wait_bite", dog.doing)
	live(16.0)
	ok("but not once nobody fishes any more", dog.doing != &"wait_bite", dog.doing)
	w.crew.fishing = 5.0
	rod.phase = rod.Phase.AWAY
	live(0.8)
	ok("nor with the rod put away", dog.doing != &"wait_bite", dog.doing)


func _check_kinds_of_catch(rod: Node3D, _way: Vector3) -> void:
	for sick: bool in [true, false]:
		var dog: Dog = await fresh("lab", Vector3(3, 0, 2))
		var way: Vector3 = w.player_view()
		dog.nature["lively"] = 0.8
		rod.lure = p.zone.to_local(w.to_global(w.here + way * 8.0))
		rod._hooked = {"id": "muskie", "kilos": 14.0, "infected": sick, "key": "qa", "legend": "", "level": 0.0}
		rod.fight = rod.Fight.new("muskie", 14.0, 8.0)
		rod.fight.mood = rod.Fight.Mood.RUN
		rod.phase = rod.Phase.FIGHT
		live(4.0)
		var bond: float = dog.bond
		var barks := dog.barks
		rod.fight = null
		rod._body = MeshInstance3D.new()
		rod._stage.add_child(rod._body)
		var at: Vector3 = w.here + way * 1.6 + way.cross(Vector3.UP) * 1.2
		at.y = on_land(at).y
		rod._body.position = p.zone.to_local(w.to_global(at))
		rod.phase = rod.Phase.SHOW
		live(2.4)
		var bowed := dog.pose == Dog.Pose.BOW
		var barked := dog.barks > barks
		live(4.0)
		if sick:
			ok("an infected fish is kept away from", dog.flat_gap(at) > 1.5 and dog.pose == Dog.Pose.GUARD, [dog.flat_gap(at), dog.pose])
		else:
			ok("a huge one is barked at first, and then smelled", bowed and barked and dog.pose == Dog.Pose.TRACK and dog.flat_gap(at) < 1.4, [bowed, barked, dog.pose, dog.flat_gap(at)])
			ok("a fish landed together brings them closer", dog.bond > bond, dog.bond - bond)
		rod._body.free()
		rod.phase = rod.Phase.AWAY


func _check_close() -> void:
	var dog: Dog = await fresh("mutt")
	p.zone.atmosphere.set_time_of_day(1.0)
	live(2.0)
	ok("one that has only just stopped has no dog on them", w.crew.warmth() == 0.0)
	var beside := live(40.0, func() -> bool: return w.crew.warmth() > 0.0)
	live(2.0)
	ok("at night it lies down against somebody who sits still", beside > 0.0 and dog.pose in [Dog.Pose.BESIDE, Dog.Pose.SLEEP] and dog.position.distance_to(w.here) < 1.1, [beside, dog.pose, dog.position.distance_to(w.here)])
	p.zone.atmosphere.set_time_of_day(12.0)
	Climate.hold(3.4)
	dog = await fresh("lab")
	var close := live(40.0, func() -> bool: return w.crew.warmth() > 0.0)
	ok("on a winter's day as well, but later", close > 14.0, [close, w.crew.cold])
	w.crew.stick_again = 0.0
	ok("a stick is still worth getting up for", live(20.0, func() -> bool: return dog.doing == &"find_stick") > 0.0, dog.doing)
	Climate.hold(1.4)
	await begin()
	dog = own("shepherd", Vector3(6, 0, 0))
	live(1.0)
	p.player.health = 12.0
	var over := live(8.0, func() -> bool: return dog.doing == &"stand_over" and dog.position.distance_to(w.here) < 1.3)
	var said := dog.barks
	live(6.0)
	ok("it stands over them when they are badly hurt, and calls", over > 0.0 and dog.barks > said and dog.pose == Dog.Pose.GUARD, [over, dog.barks - said, dog.pose])
	p.player.health = 100.0
	live(2.0)
	ok("and lets them be when they are not", dog.doing != &"stand_over", dog.doing)


func _check_bandage() -> void:
	var dog: Dog = await fresh("collie", Vector3(1.3, 0, 0))
	dog.health = dog.full_health * 0.4
	dog._hurt_wait = 1000.0
	p.survival.satchel.bandages = 1
	await _look_at_dog()
	await look_for("Bandage")
	ok("a hurt one can be bandaged", "Bandage %s" % dog.dog_name in w.offered(), w.offered())
	var had := dog.health
	await press()
	ok("which takes a bandage and helps", p.survival.satchel.bandages == 0 and dog.health > had + 40.0, [had, dog.health])


func _check_names_and_saves() -> void:
	var dog: Dog = await fresh("terrier")
	dog.dog_name = Breeds.clean_name("  Sir  Barks<b>-a-Lot the 3rd ")
	ok("a name of one's own is tidied up", dog.dog_name == "Sir Barksb-a-L", dog.dog_name)
	dog.skills[&"get"] = 0.62
	var kept: Dictionary = JSON.parse_string(JSON.stringify(w.pack_state()))
	w.load_state(kept)
	await both(2)
	ok("name and lessons are kept", w.companion.dog_name == "Sir Barksb-a-L" and is_equal_approx(w.companion.skills[&"get"], 0.62), [w.companion.dog_name, w.companion.skills])
	kept["dogs"][0]["name"] = 7
	kept["dogs"][0]["skills"] = {"get": "much", "fetch": 1.0e30, "go": -4}
	w.load_state(kept)
	await both(2)
	ok("a spoilt file does no harm", w.companion.dog_name == Dog.NAMES["terrier"][0] and w.companion.skills[&"get"] == 0.0 and w.companion.skills[&"fetch"] == 1.0 and w.companion.skills[&"go"] == 0.0, w.companion.skills)
	var card: DogCard = p.hud.kit.dogs if p.hud.get("kit") else null
	ok("the list of dogs is there to name them", card != null)
	if card:
		p.hud.kit._open_pack()
		await both(20)
		card._names[0].pressed.emit()
		await both(20)
		ok("the backpack stays open meanwhile", p.hud.kit.is_open() and p.hud.kit.visible and card.typing() and card._field.is_visible_in_tree())
		ok("a click on a name writes a new one, and the game hears no keys", card.typing() and p.player.chat_controls_locked)
		card._field.text = "Waffles"
		card._name_it(true)
		ok("which it answers to from then on", w.companion.dog_name == "Waffles" and not card.typing() and not p.player.chat_controls_locked, w.companion.dog_name)
		await both(3)
		p.hud.kit._close_pack()


func _check_net() -> void:
	var rec := {"id": 4}
	var row := ["lab:yellow", 1.0, 0.0, 2.0, 0.0, 0.0, 17, 16, 0]
	var packet := DogNet.server_accept(rec, {"d": [row], "st": [1, 2, 3, 0.5], "ask": [9, 0, 1, 2, 3, 0, 5]}, 1000)
	ok("the server passes on a stick and an ask", packet.get("st") == [1, 2, 3, 0.5] and packet.get("ask") == [9, 0, 1, 2, 3, 0, 5], packet)
	packet = DogNet.server_accept(rec, {"d": [row], "st": ["a", 2, 3, 0], "ask": [1, 2]}, 9000)
	ok("and no nonsense", not packet.has("st") and not packet.has("ask") and packet["d"].size() == 1, packet)
