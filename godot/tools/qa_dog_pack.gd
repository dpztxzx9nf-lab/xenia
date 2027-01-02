extends "res://tools/qa_wildlife_dogs.gd"
## A whole pack of dogs in the live world: how many may be kept and how many walk along, what each
## breed does of its own accord and why, how they help each other, their food and water, their home
## at the base, saves from before there were packs, and the dogs of friends.
## godot --headless --path godot res://tools/qa_dog_pack.tscn -- --no-signin

const DogNet := preload("res://scripts/wildlife/dog_net.gd")
const DogPack := preload("res://scripts/wildlife/dog_pack.gd")
const DogCard := preload("res://scripts/hud/dog_card.gd")
const Remote := preload("res://scripts/remote_player.gd")


class Bowl extends Node3D:
	var left := {&"water": 100.0, &"food": 100.0}

	func holds(what: StringName) -> float:
		return left[what]

	func take(what: StringName, amount: float) -> float:
		var got := minf(amount, left[what])
		left[what] -= got
		return got


func _ready() -> void:
	Engine.max_fps = 0
	_clean_up()
	Climate.hold(1.4)  # A mild day, whatever the date.
	Career.use_qa_account("qa_wildlife_dogs")
	Save.path = FILES[0]
	TradeSave.path = FILES[1]
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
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
	_check_natures()
	await _check_keeping()
	await _check_walking()
	await _check_floors()
	await _check_whistle()
	await _check_jobs()
	await _check_care()
	await _check_needs()
	await _check_weather()
	await _check_fights()
	await _check_home()
	await _check_saves()
	await _check_friends()
	p.queue_free()
	await ticks(3)
	_clean_up()
	print("%s  qa_dog_pack  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func begin() -> void:
	w.load_state({})
	quiet()
	clear_infected()
	for herd: Array in [w.deer, w.rabbits, w.boars, w.carcasses, w.strays, w.wolves]:
		for one: Variant in herd:
			if is_instance_valid(one):
				one.queue_free()
		herd.clear()
	w.crew._tracks.clear()
	w.crew._sniffed.clear()
	await stand_at(meadow, meadow + Vector3(1, 0, 0))
	p.player.velocity = Vector3.ZERO


## A dog of the player's, a little way off.
func own(breed: String, off := Vector3(2, 0, 2), soul := 7) -> Dog:
	var dog := Dog.new()
	dog.soul = soul
	dog.order = Dog.Order.FOLLOW
	dog.setup(w, breed, on_land(w.here + off), 0.0)
	dog.dog_name = Breeds.name_for(breed, soul, w.crew.names())
	dog.bond = 0.6
	w.add_child(dog)
	w._take_on(dog)
	return dog


## Walk the player over the ground while the animals live on.
func stroll(way: Vector3, pace: float, seconds: float, each := Callable()) -> void:
	var gone := 0.0
	while gone < seconds:
		var at := on_land(w.here + way * pace * STEP)
		p.player.global_position = p.zone.to_global(at)
		WorldStimuli.skip(STEP)
		w.advance(STEP)
		gone += STEP
		if each.is_valid():
			each.call()


func _check_natures() -> void:
	var same := Breeds.nature("collie", 5) == Breeds.nature("collie", 5)
	ok("a dog keeps its nature, and another of its breed has its own", same and Breeds.nature("collie", 5) != Breeds.nature("collie", 6))
	var said := {}
	for breed: String in Breeds.BREEDS:
		said[breed] = Breeds.character(Breeds.nature(breed, 7))
	ok("which can be told in two words", said.values().all(func(words: String) -> bool: return words.count(",") == 1), said)
	var names := []
	for i in 4:
		names.append(Breeds.name_for("lab", 1, names))
	ok("no two in a pack share a name", names[0] != names[1] and names[1] != names[2] and names[2] != names[3], names)


func _check_keeping() -> void:
	await begin()
	w.raw_meat = 12
	var kept := 0
	for i in 9:
		var stray := w.add_stray(i)
		stray.position = on_land(w.here + Vector3(1.4, 0, 0))
		stray.home = stray.position
		await stand_at(meadow, stray.position)
		await turn_to(stray.global_transform * stray.bulk().get_center())
		await look_for("the Stray")
		var words := w.offered()
		await press()
		if stray in w.pack:
			kept += 1
			stray.position = on_land(w.here + Vector3(-9 - i, 0, 4))
		elif i < 8:
			ok("stray %d can be won over" % i, false, words)
	ok("eight dogs can be kept, and a ninth cannot", kept == DogPack.MOST and w.pack.size() == DogPack.MOST, kept)
	ok("four of them walk along", w.crew.along().size() == DogPack.ALONG, w.crew.along().size())
	ok("each with a name of its own", w.crew.names().all(func(one: String) -> bool: return w.crew.names().count(one) == 1), w.crew.names())
	ok("which costs eight pieces of meat", w.raw_meat == 4, w.raw_meat)
	var waits: Dog = w.pack.filter(func(dog: Dog) -> bool: return dog.order == Dog.Order.STAY)[0]
	await stand_at(waits.position + Vector3(1.3, 0, 0), waits.position)
	await turn_to(waits.global_transform * waits.bulk().get_center())
	await press()
	ok("a fifth has to wait its turn", waits.order == Dog.Order.STAY and w.crew.along().size() == DogPack.ALONG)
	w.raw_meat = 0


func _check_walking() -> void:
	await begin()
	var dogs: Array[Dog] = [own("shepherd", Vector3(2, 0, 2)), own("husky", Vector3(-2, 0, 2)), own("collie", Vector3(2, 0, -2)), own("terrier", Vector3(-2, 0, -2))]
	var closest := [INF]
	var in_step := [0, 0]
	stroll(Vector3(1, 0, 0), 4.5, 9.0, func() -> void:
		for a in dogs.size():
			for b in range(a + 1, dogs.size()):
				closest[0] = minf(closest[0], dogs[a].position.distance_to(dogs[b].position))
			in_step[0] += int(dogs[a].position.distance_to(w.here) < 9.0)
			in_step[1] += 1)
	ok("they keep up with somebody who runs", in_step[0] > in_step[1] * 0.9, in_step)
	ok("without running into one another", closest[0] > 0.3, closest[0])
	var ahead: float = (dogs[2].position - w.here).x
	ok("the herder goes ahead, the guard at their side", ahead > 1.5 and absf(dogs[0].position.x - w.here.x) < 3.0, [ahead, dogs[0].position - w.here])
	live(12.0)
	ok("and all of them settle when their person stands", dogs.all(func(dog: Dog) -> bool: return dog.position.distance_to(w.here) < 17.0), dogs.map(func(dog: Dog) -> String: return "%s %s" % [dog.doing, dog.pose]))
	# Creeping, they come in behind and hold their tongues.
	p.player.net_crouching = true
	stroll(Vector3(1, 0, 0), 1.6, 6.0, func() -> void: p.player.net_crouching = true)
	var before := dogs.map(func(dog: Dog) -> bool: return dog.position.x < w.here.x + 1.2)
	ok("when they creep, the dogs come in behind", before.count(true) >= 3, dogs.map(func(dog: Dog) -> Vector3: return (dog.position - w.here).snappedf(0.1)))
	ok("and a clever one keeps quiet", dogs[2].hushed())
	p.player.net_crouching = false


## A cellar under the meadow, with no way down but a ladder.
func _check_floors() -> void:
	await begin()
	var dogs: Array[Dog] = [own("shepherd"), own("mutt", Vector3(-2, 0, 1))]
	var cellar := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(30, 0.4, 30)
	cellar.add_child(shape)
	w.add_child(cellar)
	var up := w.here
	var down := up + Vector3.DOWN * 9.0
	cellar.position = down + Vector3.DOWN * 0.2
	await ticks(3)
	var levels := func() -> Array: return dogs.map(func(dog: Dog) -> float: return snappedf(dog.position.y - w.here.y, 0.1))
	p.player.global_position = p.zone.to_global(down)
	live(1.0)
	ok("nobody appears at once beside whoever climbs down", levels.call().all(func(off: float) -> bool: return off > 5.0), levels.call())
	live(6.0)
	ok("they find their way down after them", levels.call().all(func(off: float) -> bool: return absf(off) < 1.5), levels.call())
	p.player.global_position = p.zone.to_global(up)
	live(7.0)
	ok("and up again", levels.call().all(func(off: float) -> bool: return absf(off) < 1.5), levels.call())
	cellar.position = up + Vector3.UP * 7.8
	await ticks(3)
	p.player.global_position = p.zone.to_global(up + Vector3.UP * 8.0)
	live(9.0)
	ok("a ladder to a roof they leave alone, and wait below", levels.call().all(func(off: float) -> bool: return off < -5.0), levels.call())
	cellar.free()


func _check_whistle() -> void:
	await begin()
	var dogs: Array[Dog] = [own("lab"), own("mutt", Vector3(-2, 0, 1)), own("husky", Vector3(1, 0, -3))]
	ok("a whistle makes them all stay", w.crew.whistle_words()[1])
	w.crew.whistle()
	ok("all of them", dogs.all(func(dog: Dog) -> bool: return dog.order == Dog.Order.STAY))
	await stand_at(meadow + Vector3(40, 0, 0), meadow)
	live(2.0)
	w.crew.whistle()
	live(8.0)
	ok("and another brings them in from afar", dogs.all(func(dog: Dog) -> bool: return dog.order == Dog.Order.FOLLOW and dog.position.distance_to(w.here) < 12.0), dogs.map(func(dog: Dog) -> float: return dog.position.distance_to(w.here)))
	var wheel: Node = p.hud.wheel
	wheel._read_states()
	ok("it hangs on the gadget wheel", "whistle" in wheel.ORDER and wheel._states["whistle"][1])
	var rows := DogCard.rows_of(w)
	ok("the backpack lists them all", rows.size() == 3 and rows.all(func(row: Dictionary) -> bool: return row["at"] == "With you"), rows)


func _check_jobs() -> void:
	# The retriever.
	await begin()
	var lab := own("lab")
	live(3.0)
	var rabbit := w.add_rabbit(on_land(w.here + Vector3(18, 0, 6)))
	rabbit.hit_from = p.player.global_position
	rabbit.take_hit(5.0)
	var brought := live(25.0, func() -> bool: return rabbit.brought)
	ok("a labrador fetches a rabbit that was shot", brought > 0.0 and rabbit.position.distance_to(w.here) < 3.0, [brought, rabbit.position.distance_to(w.here), lab.doing])
	await both(2)
	await stand_at(rabbit.position + Vector3(1.1, 0, 0), rabbit.position)
	await look_for("Dress the")
	ok("where it can be dressed", "Dress the" in w.offered(), w.offered())
	# The courser.
	await begin()
	var hound := own("greyhound")
	live(1.0)
	var fast := w.add_rabbit(on_land(w.here + Vector3(16, 0, 0)))
	var top := [0.0]
	var caught := live(20.0, func() -> bool:
		top[0] = maxf(top[0], hound.speed)
		return not is_instance_valid(fast) or fast.dead)
	ok("a greyhound runs one down by itself", caught > 0.0 and top[0] > 11.0, [caught, top[0], hound.wind])
	# The tracker.
	await begin()
	var nose := own("bloodhound")
	var deer := w.add_deer(on_land(w.here + Vector3(70, 0, 0)))
	live(6.0)
	ok("a bloodhound takes up a scent that is far off", nose.doing == &"track" and nose.mark == deer, nose.doing)
	ok("and waits for its person to follow", nose.position.distance_to(w.here) < 16.0 and nose.position.x > w.here.x + 3.0, nose.position - w.here)
	ok("the screen names the game", "DEER" in w.cue.words, w.cue.words)
	# The pointer.
	await begin()
	var pointer := own("pointer")
	w.add_deer(on_land(w.here + Vector3(33, 0, 0)))
	live(4.0)
	ok("a pointer freezes at game, one paw up", pointer.pose == Dog.Pose.POINT and pointer.speed < 0.1 and pointer.barks == 0, [pointer.doing, pointer.pose])
	# The lookout hears what a labrador does not.
	await begin()
	var small := own("terrier")
	var big := own("lab", Vector3(-2, 0, 0))
	infected(w.here + Vector3(40, 0, 0))
	await both(3)
	live(1.5)
	ok("a terrier hears one that the labrador misses", is_instance_valid(small.foe) and not is_instance_valid(big.foe) and small.barks > 0)
	# Nothing of the sort happens in an empty meadow.
	await begin()
	var calm := own("greyhound")
	live(6.0)
	ok("and with nothing about, nobody hunts", calm.doing not in [&"hunt", &"track", &"point", &"fetch"], calm.doing)


func _check_care() -> void:
	await begin()
	var hurt := own("collie", Vector3(3, 0, 0))
	var mate := own("shepherd", Vector3(-3, 0, 0))
	live(2.0)
	hurt.mauled(500.0, p.player.global_position)
	live(5.0)
	ok("one goes to stand by a mate that is down", mate.doing == &"tend" and mate.position.distance_to(hurt.position) < 2.0, [mate.doing, mate.position.distance_to(hurt.position)])
	await stand_at(hurt.position + Vector3(1.2, 0, 0), hurt.position)
	ok("the key helps the one that is down", "Help %s Up" % hurt.dog_name in w.offered(), w.offered())
	await press()
	ok("and it gets up", not hurt.downed)
	# Two that like to play, with nothing to fear.
	await begin()
	var one := own("terrier", Vector3(2, 0, 2))
	var two := own("collie", Vector3(-2, 0, 2))
	w.crew.quiet_for = 60.0
	var played := live(25.0, func() -> bool: return one.doing == &"play" and two.doing == &"play" and (one.pose == Dog.Pose.BOW or two.pose == Dog.Pose.BOW))
	ok("two lively ones play while it is safe", played > 0.0, [one.doing, two.doing])
	infected(w.here + Vector3(9, 0, 0))
	await both(3)
	live(1.0)
	ok("and stop at once when it is not", one.doing != &"play" and two.doing != &"play", [one.doing, two.doing])
	# A long halt sends them to sleep.
	await begin()
	var tired := own("greyhound", Vector3(2, 0, 0))
	tired.wind = 0.1
	live(20.0)
	ok("a tired one lies down to sleep", tired.doing == &"rest" and tired.pose in [Dog.Pose.LIE, Dog.Pose.SLEEP], [tired.doing, tired.pose])


func _check_needs() -> void:
	await begin()
	var dog := own("rottweiler", Vector3(2, 0, 0))
	ok("a big dog eats more than a mutt", dog.appetite > Breeds.BREEDS["mutt"]["eats"])
	var bowl := Bowl.new()
	w.add_child(bowl)
	bowl.position = on_land(w.here + Vector3(7, 0, 0))
	bowl.add_to_group(&"dog_bowls")
	dog.water = 20.0
	dog.food = 25.0
	ok("empty, it bites and runs with less", dog.strength() < 0.95 and dog.needs_words() == "Thirsty", [dog.strength(), dog.needs_words()])
	live(30.0, func() -> bool: return dog.water > 95.0 and dog.food > 95.0)
	ok("it finds a bowl and helps itself", dog.water > 95.0 and dog.food > 95.0 and bowl.left[&"water"] < 30.0, [dog.water, dog.food, bowl.left])
	bowl.queue_free()
	dog.water = 0.0
	dog.food = 0.0
	live(20.0)
	ok("hunger never kills it", not dog.downed and dog.health == dog.full_health)
	await begin()
	var small := own("terrier", Vector3(2, 0, 0))
	var large := own("rottweiler", Vector3(-2, 0, 0))
	small.food = 90.0
	large.food = 90.0
	await stroll(Vector3.FORWARD, 0.0, 60.0)
	ok("they get hungry as time goes by, a large dog sooner", small.food < 90.0 and large.food < small.food, [small.food, large.food])
	large.water = 10.0
	large.food = 10.0
	p.survival.satchel.add("bottled_water", 1)
	w.raw_meat = 1
	ok("a dog in need is offered what you carry", w._can_give(large) == "water", w._can_give(large))
	w.give(large)
	large._eating = 0.0
	w.give(large)
	ok("and takes water and raw meat from your hand", large.water > 30.0 and large.food > 40.0 and w.raw_meat == 0 and p.survival.satchel.count("bottled_water") == 0, [large.water, large.food, w.raw_meat])


func _check_weather() -> void:
	await begin()
	var thin := own("greyhound", Vector3(2, 0, 0))
	var thick := own("husky", Vector3(-2, 0, 0))
	live(1.0)
	w.crew.cold = 0.7
	ok("a greyhound feels the cold where a husky does not", thin.chill() > 0.35 and thick.chill() < 0.0, [thin.chill(), thick.chill()])
	thin.wet = 0.8
	w.crew.rain = 0.0
	var shaken := live(6.0, func() -> bool: return thin.doing == &"shake")
	live(0.3)
	ok("a wet dog shakes itself dry", shaken > 0.0 and thin.wet < 0.05, thin.wet)
	thick.wind = 0.1
	live(0.2)
	ok("one out of breath pants", thick.rig.pant > 0.5, thick.rig.pant)


func _check_fights() -> void:
	await begin()
	var bold := own("rottweiler", Vector3(2, 0, 0))
	var foe := infected(w.here + Vector3(5, 0, 0))
	foe.health = 50.0
	await both(3)
	live(6.0, func() -> bool: return bold.bites > 0)
	ok("a rottweiler's bite stops one where it stands", bold.bites > 0 and foe._stunned > 0.3, [bold.bites, foe._stunned])
	bold.health = bold.full_health * 0.2
	ok("badly hurt and alone, it no longer dares", bold.courage() < Breeds.BREEDS["rottweiler"]["bold"] * 0.6 + 0.2 and not bold._fights(foe), bold.courage())
	await begin()
	var herder := own("collie", Vector3(2, 0, 0))
	var held := infected(w.here + Vector3(7, 0, 0))
	held.health = 50.0
	await both(3)
	var beyond := [false]
	live(8.0, func() -> bool:
		beyond[0] = beyond[0] or herder.position.distance_to(w.here) > p.zone.to_local(held.global_position).distance_to(w.here) + 0.8
		return false)
	ok("a collie gets round behind one to turn it", beyond[0] and held._lure_left > 0.0, beyond)
	await begin()
	var guard := own("shepherd", Vector3(2, 0, 0))
	var other := own("mutt", Vector3(-2, 0, 0))
	var target := infected(w.here + Vector3(5, 0, 0))
	target.health = 80.0
	await both(3)
	live(3.0)
	ok("two on one come from two sides", w.crew.side_of(target, guard).dot(w.crew.side_of(target, other)) < 0.0 and guard.bites > 0 and other.bites > 0, [guard.bites, other.bites])
	guard.fights = 40
	guard._learn()
	ok("one that has lived through fights is harder to hit", guard.dodges > other.dodges + 0.1, [guard.dodges, other.dodges])
	guard.mauled(20.0, p.player.global_position)
	ok("and remembers where it was hurt", guard.scares.size() == 1)


func _check_home() -> void:
	await begin()
	var base: Node3D = p.player_bases
	var planted: bool = base.plant_core(w.here + Vector3(0, 0, 0)) or base.planted()
	base.rank = 5  # Older checks still fill every bay.
	ok("a base for the check", planted, base.last_error)
	if not planted:
		return
	await both(6)
	var at: Vector3 = base._at
	await stand_at(at + Vector3(4, 0, 9), at)
	var dog := own("shepherd", Vector3(1, 0, 1))
	live(1.0)
	dog.toggle_order()
	ok("told to stay in its own yard, a dog is at home", dog.order == Dog.Order.HOME, dog.order)
	live(12.0)
	ok("and keeps to the yard", base.at_home(dog.position), dog.position - at)
	var bed: Vector3 = w.crew.bed_of(dog)
	var row := dog.pack_state()
	ok("which is written down", row["order"] == "home" and base.at_home(bed))
	# The base moves away, and the dog with it.
	base._at = on_land(at + Vector3(300, 0, 0))
	live(1.0)
	ok("it moves with the base", dog.position.distance_to(base._at) < 20.0, dog.position.distance_to(base._at))
	base._at = at
	live(1.0)
	# One that was left behind somewhere goes home by itself.
	var lost := own("mutt", Vector3(2, 0, 0))
	lost.set_order(Dog.Order.STAY)
	put(on_land(at + Vector3(260, 0, 0)) + Vector3.UP * 0.1)
	await both(3)
	live(Dog.WAITS_FOR + 2.0)
	ok("one left behind finds its way home", lost.order == Dog.Order.HOME and base.at_home(lost.position), [lost.order, lost.position - at])
	base.wipe()
	await both(3)


func _check_saves() -> void:
	await begin()
	# From before there were packs.
	w.load_state({"dog": {"coat": "husky", "name": "Juniper", "order": "follow", "health": 64.0, "downed": false, "site": 2, "at": [0, 0, 0]}, "raw": 2})
	var old := w.companion
	ok("the dog somebody already has is still theirs", w.pack.size() == 1 and old.dog_name == "Juniper" and old.coat == "husky" and old.order == Dog.Order.FOLLOW and absf(old.health - 64.0) < 0.1 and w.raw_meat == 2)
	ok("with a nature of its own, the same every time", old.soul == hash(["husky", 2]) & 0xFFFFFF and old.food == 100.0)
	var second := own("bloodhound", Vector3(2, 0, 0), 99)
	second.fur = "black"
	second.food = 41.0
	second.water = 52.0
	second.fights = 12
	second.scares = [[Vector3(10, 0, 20), 0.6, false]]
	second.hurt_by_kind = {0: 3}
	second.set_order(Dog.Order.STAY)
	var state: Dictionary = JSON.parse_string(JSON.stringify(w.pack_state()))
	ok("an older game still finds its one dog", state["dog"]["name"] == "Juniper" and state["dogs"].size() == 2)
	w.load_state(state)
	await both(2)
	var back: Dog = w.pack[1]
	ok("every dog comes back as it was", w.pack.size() == 2 and back.fur == "black" and back.soul == 99 and absf(back.food - 41.0) < 0.1 and absf(back.water - 52.0) < 0.1 and back.fights == 12 and back.order == Dog.Order.STAY and back.nature == Breeds.nature("bloodhound", 99))
	ok("and remembers", back.scares.size() == 1 and back.hurt_by_kind == ({0: 3} as Dictionary[int, int]), [back.scares, back.hurt_by_kind])
	var crowd := []
	for i in 30:
		crowd.append({"coat": "lab", "name": 4, "scares": [["x"], 5], "knows": "no", "soul": -5, "fur": 7})
	w.load_state({"dogs": crowd + [{"coat": "dragon"}]})
	ok("a spoilt file does no harm", w.pack.size() == DogPack.MOST and w.crew.along().size() == DogPack.ALONG, w.pack.size())


func _check_friends() -> void:
	await begin()
	var mine := own("collie", Vector3(2, 0, 1))
	own("lab", Vector3(-2, 0, 1))
	live(1.0)
	var rows: Array = JSON.parse_string(JSON.stringify(w.guests.rows_of_mine()))
	ok("a game tells the others of its dogs in few words", rows.size() == 2 and JSON.stringify(rows).length() < 300, JSON.stringify(rows).length())
	var friend := Remote.new()
	p.add_child(friend)
	friend.global_position = p.player.global_position + Vector3(3, 0, 0)
	friend.got_state = true
	p.remotes[77] = friend
	w.guests.accept(77, {"d": rows})
	ok("a friend's dogs are drawn", w.guests.shown[77].size() == 2 and w.guests.shown[77][0].looks.begins_with("collie") or w.guests.shown[77][0].looks.begins_with("lab"))
	var seen: Node3D = w.guests.shown[77][0]
	rows[0][1] += 1.0
	rows[1][1] += 1.0
	for row: Array in rows:
		row[5] = 0.0  # One that walks is drawn further along than it was told.
	w.guests.accept(77, {"d": rows})
	for i in 30:
		w.guests.tick(STEP)
	ok("and move as told, in the same bodies", w.guests.shown[77][0] == seen and absf(seen.position.x - rows[0][1]) < 1.2, seen.position)
	var junk := [["lab", 1, 2], ["wyrm:x", 0, 0, 0, 0, 0, 0, 0, 0], ["lab:a", INF, 0, 0, 0, 0, 0, 0, 0], "no", 4]
	ok("nonsense is not drawn", DogNet.clean(junk).is_empty() and DogNet.clean("no").is_empty())
	var rec := {"id": 5}
	var first := DogNet.server_accept(rec, {"d": rows}, 1000)
	ok("the server passes them on, and not too often", first["id"] == 5 and first["d"].size() == 2 and DogNet.server_accept(rec, {"d": rows}, 1050).is_empty() and not DogNet.server_accept(rec, {"d": rows}, 1200).is_empty())
	for i in 120:
		w.guests.tick(STEP)
	ok("and they are gone when nothing more is heard", not w.guests.shown.has(77))
	p.remotes.erase(77)
	friend.queue_free()
	ok("own dogs are never drawn twice", mine in w.pack and w.guests.count() == 0)
