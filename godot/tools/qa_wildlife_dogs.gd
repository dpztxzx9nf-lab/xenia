extends "res://tools/qa_open_world.gd"
## Deer, wolves, crows and the dogs, in the live world: grazing and bolting, hunting and cooking,
## wolves that stalk, shy from fire and fight the infected, crows that go up at a shot, and a stray
## that is won over, follows, stays, warns, fights, goes down, gets up and is kept on disk.
## godot --headless --path godot res://tools/qa_wildlife_dogs.tscn -- --no-signin
##
## Everything it saves goes into files of its own, which it removes again.

const Wildlife := preload("res://scripts/wildlife/wildlife_manager.gd")
const Builder := preload("res://scripts/wildlife/wildlife_mesh_builder.gd")
const DogBody := preload("res://scripts/wildlife/dog_body.gd")
const Breeds := preload("res://scripts/wildlife/dog_breeds.gd")
const Audio := preload("res://scripts/wildlife/wildlife_audio.gd")
const Spawns := preload("res://scripts/wildlife/wildlife_spawns.gd")
const Save := preload("res://scripts/wildlife/wildlife_save.gd")
const TradeSave := preload("res://scripts/world_gen/wallet_save.gd")
const Deer := Wildlife.Deer
const Wolf := Wildlife.Wolf
const Bird := Wildlife.Bird
const Dog := Wildlife.Dog
const Zombie := preload("res://scripts/zombie.gd")
const FILES: Array[String] = ["user://qa_wildlife.json", "user://qa_wildlife_trade.json", "user://xenia_career_qa_wildlife_dogs.json"]
const STEP := 1.0 / 30.0

var w: Wildlife
var meadow := Vector3.ZERO  # Open country, in world metres.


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
	p.zone.atmosphere.set_time_of_day(9.5)
	clear_all()
	_check_bodies()
	_check_places()
	await _check_deer()
	await _check_wolves()
	await _check_crows()
	await _check_befriending()
	await _check_orders()
	await _check_radar()
	await _check_fighting()
	await _check_downed()
	await _check_origin()
	await _check_disk()
	p.queue_free()
	await ticks(3)
	_clean_up()
	ok("nothing of the check is left on disk", FILES.all(func(path: String) -> bool: return not FileAccess.file_exists(path)))
	print("%s  qa_wildlife_dogs  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _clean_up() -> void:
	for path in FILES:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Physics steps, each with a frame that has seen it.
func both(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


## Let the animals live on for a while, at once. Says at which second something was first so.
func live(seconds: float, until := Callable()) -> float:
	var gone := 0.0
	while gone < seconds:
		WorldStimuli.skip(STEP)
		w.advance(STEP)
		gone += STEP
		if until.is_valid() and until.call():
			return gone
	return gone if not until.is_valid() else -1.0


func quiet() -> void:
	WorldStimuli._sounds.clear()
	WorldStimuli._lures.clear()


func press(hold := 0.0) -> void:
	Input.action_press("interact")
	await both(2)
	var until := Time.get_ticks_msec() + hold * 1000.0
	while Time.get_ticks_msec() < until:
		await both(1)
	Input.action_release("interact")
	await both(3)


## The key held down for as long as the knife takes.
func cut_up() -> void:
	Input.action_press("interact")
	await both(2)
	for i in 1200:
		if w.hunt.cutting == null:
			break
		await both(1)
	Input.action_release("interact")
	await both(3)


func on_land(at: Vector3) -> Vector3:
	return Vector3(at.x, Places.height_at(at.x, at.z), at.z)


## Put the player down somewhere, looking at a place.
func stand_at(at: Vector3, towards: Vector3) -> void:
	put(on_land(at) + Vector3.UP * 0.1)
	face(((towards - at) * Vector3(1, 0, 1)).normalized())
	await both(4)


func infected(at: Vector3) -> Zombie:
	var id: int = p._next_id
	p._next_id += 1
	p._packs[0]["left"] += 1
	var zombie: Zombie = p._make_zombie(id, p.zone.to_global(on_land(at) + Vector3.UP * 0.05), false, Zombie.Kind.WALKER, false, 0)
	zombie.notice_range = 0.1  # It minds its own business until somebody bothers it.
	return zombie


func clear_infected() -> void:
	for id: int in p._zombies.keys():
		p._retire(p._zombies[id])
	p._zombies.clear()


# What they are made of

func _check_bodies() -> void:
	var sizes := {}
	var fine := true
	for coat: String in Wildlife.Shapes.COATS:
		var box := Builder.Wild.mesh(coat).get_aabb()
		sizes[coat] = box.size.snappedf(0.01)
		fine = fine and absf(box.position.y) < 0.03 and Builder.Wild.mesh(coat).get_faces().size() / 3 < 6000 and Builder.Wild.mesh(coat, false).get_faces().size() / 3 < 1800
	ok("every body stands on its feet and is light to draw", fine, sizes)
	ok("deer and wolves have the sizes of real ones", sizes["doe"].y > 1.2 and sizes["doe"].y < 1.7 and sizes["wolf"].z < 2.1 and sizes["wolf"].y < 1.25)
	var withers := {}
	for breed: String in Breeds.BREEDS:
		withers[breed] = DogBody.plan(breed)["tall"]
		for fur: String in DogBody.COATS[breed]:
			var box := DogBody.mesh(breed, fur).get_aabb()
			if absf(box.position.y) > 0.03 or DogBody.mesh(breed, fur).get_faces().size() / 3 > 6000:
				ok("%s %s stands on its feet and is light to draw" % [breed, fur], false, [box, DogBody.mesh(breed, fur).get_faces().size() / 3])
	ok("dogs have the sizes of real ones", withers["terrier"] < 0.4 and withers["greyhound"] > 0.65 and withers["collie"] < withers["shepherd"] and withers.values().all(func(tall: float) -> bool: return tall > 0.25 and tall < 0.8), withers)
	ok("all of it is flat paint for the Compatibility renderer", Builder.paint() == Builder.paint() and Builder.paint().get_shader_parameter(&"painted") == 1.0 and Builder.paint().next_pass == null)
	var heard := Audio.CUES.keys().all(func(cue: String) -> bool: return Audio.cue(cue).get_length() > 0.05)
	ok("barks, howls, caws and the rest all have a sound", heard, Audio.CUES.keys())


func _check_places() -> void:
	var field := Places.field()
	var coats := {}
	for row in Spawns.STRAYS:
		coats[row[0]] = true
		var pad := field.poi(row[1])
		var at := Vector2(row[2], row[3])
		var spot := Places.flat([row[1], row[2], row[3]])
		var good := field.roads.gap_at(spot.x, spot.y) > 5.0 and field.slope_at(spot.x, spot.y) < 0.32 and Places.height_at(spot.x, spot.y) > 1.2
		for solid: Dictionary in PoiKits.build(field, pad).solids:
			if solid.has("points"):
				good = good and not Array(solid["points"]).any(func(corner: Vector3) -> bool: return Vector2(corner.x, corner.z).distance_to(at) < 1.2)
				continue
			var size: Vector3 = solid.get("size", Vector3.ONE * float(solid.get("radius", 0.5)) * 2.0)
			var into: Vector3 = (solid["xf"] as Transform3D).affine_inverse() * Vector3(at.x, (solid["xf"] as Transform3D).origin.y, at.y)
			good = good and not (absf(into.x) < size.x * 0.5 + 0.8 and absf(into.z) < size.z * 0.5 + 0.8)
		if not good:
			ok("the stray %s at %s stands clear" % [row[0], row[1]], false, row)
	ok("strays of every breed wait on open ground", coats.size() == Breeds.BREEDS.size(), coats.keys())
	# The same meadows every time, all of them off the roads and dry.
	var herds := Spawns.herds_near(Vector2(700, -900), 1500.0)
	var again := Spawns.herds_near(Vector2(700, -900), 1500.0)
	ok("herds are where they were, and on good ground", herds.size() > 8 and str(herds) == str(again) and herds.all(func(row: Dictionary) -> bool: return field.roads.gap_at(row["spot"].x, row["spot"].y) >= 24.0 and Places.height_at(row["spot"].x, row["spot"].y) > 2.4), herds.size())
	var packs := Spawns.packs_near(Vector2(0, -1800), 3000.0)
	ok("wolves live far from every place", packs.size() > 2 and packs.all(func(row: Dictionary) -> bool: return field.pads.all(func(pad: Dictionary) -> bool: return Vector2(pad["x"], pad["z"]).distance_to(row["spot"]) > pad["inner"] + 300.0)), packs.size())


# 1. Deer

func _check_deer() -> void:
	# The meadow of a herd, seen from a way off.
	var row: Dictionary = {}
	for one in Spawns.herds_near(Vector2(700, -900), 1500.0):
		if one["count"] >= 2 and Places.field().slope_at(one["spot"].x, one["spot"].y) < 0.12:
			row = one
			break
	meadow = on_land(Vector3(row["spot"].x, 0, row["spot"].y))
	await stand_at(meadow + Vector3(60, 0, 0), meadow)
	quiet()
	live(4.0)
	ok("a herd is up in its meadow", w.deer.size() >= 2, w.deer.size())
	w._loose = false
	for other in w.deer + w.wolves:
		other.queue_free()
	await both(2)
	quiet()
	var doe := w.add_deer(meadow)
	var buck := w.add_deer(on_land(meadow + Vector3(5, 0, 3)), true)
	var grazing := live(30.0, func() -> bool: return doe.mood == Deer.Mood.GRAZE and doe.wild.graze > 0.5 and doe.rig.mouth().y < 0.32)
	ok("it grazes with its head in the grass", grazing > 0.0, doe.rig.mouth())
	ok("and stands on the ground", absf(doe.position.y - Places.height_at(doe.position.x, doe.position.z)) < 0.25, doe.position)
	var noises := WorldStimuli.count()
	WorldStimuli.footstep(p.zone.to_global(meadow + Vector3(9, 0, 0)), false, false, self)
	live(0.4)
	ok("footsteps make it look up", doe.mood == Deer.Mood.ALERT and doe.rig.neck > 0.0, [noises, Deer.Mood.keys()[doe.mood]])
	quiet()
	var from := meadow + Vector3(40, 0, 0)
	var gap := doe.position.distance_to(from)
	WorldStimuli.gunshot("m4", p.zone.to_global(from), false, self)
	live(3.0)
	ok("a shot sends it bolting", doe.mood == Deer.Mood.BOLT and doe.speed > 8.0 and doe.rig.tail > 0.9, doe.speed)
	ok("away from where it came from", doe.position.distance_to(from) > gap + 12.0, [gap, doe.position.distance_to(from)])
	var lowest := INF
	var highest := -INF
	for i in 30:
		w.advance(STEP)
		lowest = minf(lowest, doe.rig.foot_height(0))
		highest = maxf(highest, doe.rig.foot_height(0))
	ok("its feet leave the ground and come down on it", highest > 0.12 and lowest < 0.08 and lowest > -0.10, [lowest, highest])
	quiet()
	WorldStimuli.engine(p.zone.to_global(buck.position + Vector3(20, 0, 0)), 1.0, self)
	buck.mood = Deer.Mood.GRAZE
	live(0.5)
	ok("an engine does too", buck.mood == Deer.Mood.BOLT)
	quiet()
	# Hunting, by the same road as every shot of the player's.
	buck.mood = Deer.Mood.GRAZE
	await stand_at(buck.position + Vector3(14, 0, 0), buck.position)
	var eye: Vector3 = p.player.global_position + Vector3.UP * 1.5
	var aim: Vector3 = (buck.aim_center() - eye).normalized()
	ok("the player's weapons find it", buck in p.player.combat_targets() and p.player._pick_combat_target(eye, aim, 80.0, 0.5) == buck)
	ok("and miss when aimed past it", p.player._pick_combat_target(eye, aim.rotated(Vector3.UP, 0.4), 80.0, 0.5) != buck)
	var shots := 0
	while not buck.dead and shots < 12:
		shots += 1
		p.player._hurt_combat_target(buck, 1.0, Zombie.Zone.BODY)
	var lamps := p.find_children("CeilingLight*", "StaticBody3D", true, false)
	ok("no ceiling lamp is taken for a target", lamps.all(func(lamp: Node) -> bool: return lamp not in p.player.combat_targets()), lamps.size())
	ok("a few rifle rounds bring it down", buck.dead and shots >= 2 and shots <= 4 and buck not in p.player.combat_targets(), shots)
	live(2.0)
	ok("it lies on its side", absf(buck.rig.rotation.z) > 1.3)
	var scrap: int = p.trading.scrap
	await stand_at(buck.position + Vector3(1.4, 0, 0), buck.position)
	await look_for("Dress the Deer")
	ok("there is a prompt to dress it", "Dress the Deer" in w.offered(), w.offered())
	await cut_up()
	ok("that yields venison, a hide and its Scrap", w.raw_meat == 4 and w.hides == 1 and p.trading.scrap == scrap + 14, [w.raw_meat, w.hides, p.trading.scrap - scrap])
	await press()
	ok("but only once", w.raw_meat == 4)
	# Meat goes on the fire.
	var fire: Node3D = p.forts.qa_place("fire", p.zone.to_global(on_land(meadow + Vector3(30, 0, 30))))
	if fire == null:
		fire = p.forts._spawn("fire", 990, p.forts._local_id(), p.zone.to_global(on_land(meadow + Vector3(30, 0, 30))), 0.0, 1.0)
	await stand_at(p.zone.to_local(fire.global_position) + Vector3(1.6, 0, 0), p.zone.to_local(fire.global_position))
	await turn_to(fire)
	ok("a campfire offers to cook it", "COOK VENISON" in p._prompt.text, p._prompt.text)
	await press()
	ok("and it is cooked", w.raw_meat == 0 and w.cooked_meat == 4 and is_instance_valid(fire), [w.raw_meat, w.cooked_meat])
	await get_tree().create_timer(0.4).timeout
	p.player.health = 40.0
	await both(2)
	await press()
	ok("eating it gives health back", p.player.health >= 74.0 and w.cooked_meat == 3, p.player.health)
	p.player.health = p.player.max_health
	p.forts._pack(int(fire.get("fort_id")))
	doe.queue_free()
	await both(2)


# 2. Wolves

func _check_wolves() -> void:
	quiet()
	var den := on_land(meadow + Vector3(0, 0, 12))
	await stand_at(meadow + Vector3(26, 0, 12), den)
	var wolf := w.add_wolf(den)
	var closest := [INF]
	var low := [false]
	live(4.0, func() -> bool:
		closest[0] = minf(closest[0], wolf.position.distance_to(w.here))
		low[0] = low[0] or wolf.mood == Wolf.Mood.STALK and wolf.rig.crouch > 0.3
		return false)
	ok("it stalks the player, low and at a distance", wolf.prey == p.player and low[0] and closest[0] > 9.0, [Wolf.Mood.keys()[wolf.mood], closest[0]])
	# With a fire beside the player it will not come in, however long they look away.
	var fire: Node3D = p.forts._spawn("fire", 991, p.forts._local_id(), p.zone.to_global(on_land(w.here + Vector3(2, 0, 0))), 0.0, 1.0)
	await both(2)
	face(Vector3.RIGHT)
	await both(2)
	wolf.position = on_land(w.here + Vector3(-9, 0, 0))
	closest[0] = INF
	live(3.0)
	live(25.0, func() -> bool:
		closest[0] = minf(closest[0], wolf.position.distance_to(p.zone.to_local(fire.global_position)))
		return false)
	ok("a campfire holds it off", wolf.bites == 0 and closest[0] > 11.0 and p.player.health >= p.player.max_health, [wolf.bites, closest[0]])
	p.forts._pack(int(fire.get("fort_id")))
	await both(2)
	WorldStimuli.lure(77, p.zone.to_global(wolf.position + Vector3(4, 0, 0)), 60.0, 20.0)
	w._fire_wait = 0.0
	var by := wolf.position + Vector3(4, 0, 0)
	live(3.0)
	ok("and so does a flare", wolf.position.distance_to(by) > 9.0, wolf.position.distance_to(by))
	quiet()
	# Careless, with nothing burning: it comes for their back.
	face(w.here - wolf.position)
	await both(2)
	var bitten := live(30.0, func() -> bool: return wolf.bites > 0)
	ok("a careless player gets bitten", bitten > 0.0 and p.player.health < p.player.max_health and p.player.health > 0.0, [bitten, p.player.health])
	p.player.health = p.player.max_health
	wolf.queue_free()
	await both(2)
	# And it goes for the infected just the same.
	await stand_at(meadow + Vector3(70, 0, 12), den)
	var zombie := infected(den + Vector3(6, 0, 0))
	await both(3)
	var hunter := w.add_wolf(den)
	var id := zombie.arena_id
	var before: int = p._packs[0]["left"]
	live(20.0, func() -> bool: return hunter.bites > 0)
	ok("it fights a zombie nearby", hunter.bites > 0 and zombie.health < zombie.full_health, [hunter.bites, zombie.health])
	ok("which turns on it", zombie._lure_left > 0.0 or zombie.dead)
	hunter.health = 99.0
	live(40.0, func() -> bool: return not is_instance_valid(zombie) or zombie.dead)
	ok("and can kill it, which its pack is told", (not is_instance_valid(zombie) or zombie.dead) and not p._zombies.has(id) and p._packs[0]["left"] == before - 1, p._packs[0]["left"])
	hunter.health = 3.4
	hunter.hit_from = p.player.global_position
	p.player._hurt_combat_target(hunter, 2.4, Zombie.Zone.BODY)
	live(0.3)
	ok("badly hurt, it runs", hunter.mood == Wolf.Mood.FLEE and not hunter.dead)
	hunter.queue_free()
	clear_infected()
	await both(2)


# 3. Crows

func _check_crows() -> void:
	quiet()
	w._loose = true
	w._perches.clear()  # Earlier parts of this check looked here already.
	await stand_at(Places.stand([&"main_street", 100.0, 500.0]), Vector3.ZERO)
	live(10.0)
	var tops := 0
	for flock in w.flocks:
		tops += flock["birds"].size()
	ok("crows sit along the roads and fences", w.flocks.size() >= 3 and tops >= 6, [w.flocks.size(), tops])
	w._loose = false
	for flock in w.flocks:
		for bird in flock["birds"]:
			bird.queue_free()
	w.flocks.clear()
	var post := on_land(w.here + Vector3(24, 0, 0)) + Vector3.UP * 1.3
	var flock := w.add_flock(&"check", [post, post + Vector3(0, 0, 2), post + Vector3(0, 0, 4)] as Array[Vector3])
	var birds: Array = flock["birds"]
	live(2.0)
	ok("they stay put while it is quiet", birds.all(func(bird: Bird) -> bool: return bird.mood == Bird.Mood.PERCHED and bird.position == bird.perch))
	WorldStimuli.gunshot("m4", p.player.global_position, false, p.player)
	live(1.6)
	var up := birds.all(func(bird: Bird) -> bool: return bird.airborne() and bird.position.y > bird.perch.y + 2.0)
	ok("a shot sends all of them up", up, birds.map(func(bird: Bird) -> float: return snappedf(bird.position.y - bird.perch.y, 0.1)))
	var least := INF
	var most := -INF
	for i in 20:
		w.advance(STEP)
		least = minf(least, birds[0].wing_angle())
		most = maxf(most, birds[0].wing_angle())
	ok("with beating wings", most - least > 0.8, [least, most])
	ok("away from the shot", birds.all(func(bird: Bird) -> bool: return bird.position.distance_to(w.here) > bird.perch.distance_to(w.here)))
	quiet()
	live(14.0)
	ok("they are gone for a while", birds.all(func(bird: Bird) -> bool: return bird.mood == Bird.Mood.GONE and not bird.visible))
	live(110.0)
	ok("and come back to the same perch", birds.all(func(bird: Bird) -> bool: return bird.mood == Bird.Mood.PERCHED and bird.visible and bird.position.distance_to(bird.perch) < 0.05))
	for bird in birds:
		bird.queue_free()
	w.flocks.clear()


# 4. A stray

func _check_befriending() -> void:
	quiet()
	clear_infected()
	w.raw_meat = 0
	w.cooked_meat = 0
	w._loose = true
	var spot := Spawns.stray_spot(1)
	await stand_at(spot + Vector3(1.5, 0, 0), spot)
	live(1.5)
	w._loose = false
	var found := w.strays.filter(func(one: Dog) -> bool: return one.site == 1)
	ok("a stray waits by the camp", found.size() == 1 and found[0].coat == "lab" and found[0].order == Dog.Order.STRAY and not found[0].rig.collared(), found.size())
	var looks := {}
	for breed: String in Breeds.BREEDS:
		looks[DogBody.mesh(breed, "")] = DogBody.mesh(breed, "").get_aabb().size
	ok("every breed has a body of its own", looks.size() == 10, looks.values())
	clear_infected()
	await both(3)
	await look_for("Pet the Stray Labrador")
	ok("the key offers to pet it", "Pet the Stray Labrador" in w.offered(), w.offered())
	var dog: Dog = found[0]
	await press()
	ok("a pat earns some trust, and no more", dog.trust > 0.2 and dog.trust < 1.0 and w.companion == null and dog.rig.wag > 0.9, dog.trust)
	w.raw_meat = 2
	live(2.0)
	await both(3)
	await look_for("Feed the Stray Labrador")
	ok("with meat it can be fed", "Feed the Stray Labrador" in w.offered(), w.offered())
	await press()
	ok("which wins it over", w.companion == dog and dog.order == Dog.Order.FOLLOW and w.raw_meat == 1 and dog.rig.collared() and dog not in w.strays, dog.dog_name)
	w.raw_meat = 0


# 5. Follow, stay and a pat

func _check_orders() -> void:
	var dog := w.companion
	quiet()
	var from := on_land(meadow)
	await stand_at(from, from + Vector3(1, 0, 0))
	live(3.0)
	ok("it is there after a long jump", dog.position.distance_to(w.here) < 12.0, dog.position.distance_to(w.here))
	var fastest := 0.0
	var worst := 0.0
	for i in 60:
		var at := on_land(from + Vector3(0.35 * i, 0, 3.0 * sin(i * 0.12)))
		p.player.global_position = p.zone.to_global(at)
		for k in 3:
			w.advance(STEP)
			fastest = maxf(fastest, dog.speed)
			worst = maxf(worst, absf(dog.position.y - Places.height_at(dog.position.x, dog.position.z)))
	ok("it runs after its person", dog.position.distance_to(w.here) < 8.0 and fastest > 2.5, [dog.position.distance_to(w.here), fastest])
	ok("over the ground, not through it", worst < 0.3, worst)
	p.player.velocity = Vector3.ZERO
	p._snap_footing()
	await both(3)
	live(9.0)
	ok("and sits down beside them", dog.position.distance_to(w.here) < 4.2 and dog.speed < 0.1 and dog.rig.sit == 1.0, [dog.position.distance_to(w.here), dog.speed])
	await _look_at_dog()
	ok("looked at, it can be told to stay", "%s: Stay" % dog.dog_name in w.offered(), w.offered())
	await press()
	ok("a tap makes it stay", dog.order == Dog.Order.STAY, dog.order)
	var left_at := dog.position
	await stand_at(w.here + Vector3(20, 0, 0), left_at)
	live(5.0)
	ok("and it does", dog.position.distance_to(left_at) < 0.5, dog.position.distance_to(left_at))
	await _look_at_dog()
	ok("now the key calls it along", "%s: Follow" % dog.dog_name in w.offered(), w.offered())
	var pets := dog.pets
	await press(0.7)
	ok("holding the key pets it instead", dog.pets == pets + 1 and dog.order == Dog.Order.STAY and dog.rig.wag > 0.9, [dog.pets, dog.order])
	live(3.0)
	await _look_at_dog()
	await press()
	ok("and a tap brings it along again", dog.order == Dog.Order.FOLLOW)


func _look_at_dog() -> void:
	await stand_at(w.companion.position + Vector3(1.3, 0, 0), w.companion.position)
	await turn_to(w.companion.global_transform * w.companion.bulk().get_center())


# 6. The living radar

func _check_radar() -> void:
	var dog := w.companion
	quiet()
	clear_infected()
	live(3.0)
	var barks := dog.barks
	var cues := w.cue.shown_times
	# Behind the player, out of their sight and too far off to fight.
	var view := w.player_view()
	var hidden := infected(w.here - view * 17.0)
	await both(3)
	live(2.5)
	var at: Vector3 = p.zone.to_local(hidden.global_position)
	ok("it barks at one that hides nearby", dog.barks > barks and dog.foe == hidden, dog.barks - barks)
	var way := ((at - dog.position) * Vector3(1, 0, 1)).normalized()
	ok("and faces it", dog.forward().dot(way) > 0.9, dog.forward().dot(way))
	w.cue.present(0.0, w.here, w.player_view())
	ok("a mark on the screen points the same way", w.cue.shown_times > cues and w.cue.showing() and absf(absf(w.cue.bearing) - PI) < 0.5 and "INFECTED" in w.cue.words, [w.cue.bearing, w.cue._label.text])
	face(-view)
	await both(2)
	w.cue.present(0.0, w.here, w.player_view())
	ok("and turns as the player does", absf(w.cue.bearing) < 0.5, w.cue.bearing)
	var said := dog.barks
	live(20.0)
	ok("it does not go on for ever", dog.barks - said <= Dog.BARKS_EACH, dog.barks - said)
	clear_infected()
	await both(2)


func _check_fighting() -> void:
	var dog := w.companion
	quiet()
	live(1.0)
	dog.health = Dog.HEALTH
	var bites := dog.bites
	var zombie := infected(w.here + Vector3(5, 0, 0))
	await both(3)
	live(6.0, func() -> bool: return dog.bites > bites)
	ok("it flies at one that comes close", dog.bites > bites and zombie.health < zombie.full_health, [dog.bites - bites, zombie.health])
	ok("and draws it off its person", zombie._lure_left > 0.0 and zombie._lure.distance_to(dog.global_position) < 3.0, zombie._lure_left)
	clear_infected()
	await both(2)


# 7. Down, and up again

func _check_downed() -> void:
	var dog := w.companion
	quiet()
	live(2.0)
	dog.mauled(60.0, p.player.global_position)
	ok("one heavy blow only hurts it", not dog.downed and dog.health < Dog.HEALTH, dog.health)
	dog.mauled(500.0, p.player.global_position)
	dog.mauled(500.0, p.player.global_position)
	live(2.0)
	await both(3)
	ok("more puts it down, and never kills it", dog.downed and not dog.dead and is_instance_valid(dog) and not dog.is_queued_for_deletion() and w.companion == dog)
	ok("it lies on its side", absf(dog.rig.rotation.z) > 1.2, dog.rig.rotation.z)
	ok("and the screen says where", "IS DOWN" in w.cue.words, w.cue.words)
	await _look_at_dog()
	ok("there is a prompt to help it", "Help %s Up" % dog.dog_name in w.offered(), w.offered())
	await press()
	ok("the key gets it back on its feet", not dog.downed and dog.health == Dog.REVIVED and dog.order == Dog.Order.FOLLOW, dog.health)
	live(3.0)
	ok("standing", absf(dog.rig.rotation.z) < 0.1, dog.rig.rotation.z)
	dog.mauled(500.0, p.player.global_position)
	live(Dog.COMES_ROUND + 1.0)
	ok("left alone it comes round by itself", not dog.downed)


## The floating origin moves under all of them, and nobody notices.
func _check_origin() -> void:
	var dog := w.companion
	var stone := w.add_deer(on_land(meadow + Vector3(50, 0, 0)))
	var was := stone.position
	var frame: Vector3 = p.zone.frame
	put(on_land(meadow + Vector3(1400, 0, 300)))
	await both(3)
	ok("moving the origin leaves everybody where they were", p.zone.frame != frame and w.position.distance_to(p.zone.position) < 0.01 and stone.position.distance_to(was) < 3.0, p.zone.frame)
	live(2.0)
	ok("and the dog has caught up", dog.position.distance_to(w.here) < 14.0, dog.position.distance_to(w.here))
	stone.queue_free()


# 8. On disk

func _check_disk() -> void:
	var dog := w.companion
	dog.health = 72.0
	if dog.order == Dog.Order.FOLLOW:
		dog.toggle_order()
	w.raw_meat = 3
	var name_was := dog.dog_name
	var stood := dog.position
	ok("it is written down", w.save() and FileAccess.file_exists(FILES[0]))
	w.load_state({})
	await both(2)
	ok("without a file there is no dog", w.companion == null and not is_instance_valid(dog))
	w.restore()
	var back := w.companion
	ok("the same dog is back", back != null and back.dog_name == name_was and back.coat == "lab" and back.site == 1 and back.rig.collared(), name_was)
	ok("as it was", back.order == Dog.Order.STAY and absf(back.health - 72.0) < 0.2 and back.position.distance_to(stood) < 1.0 and w.raw_meat == 3, [back.order, back.health])
	back.mauled(500.0, Vector3.ZERO)
	w.restore()
	ok("one that is down is still down", w.companion.downed and not w.companion.dead)
	w.revive_dog()
	# A whole new session, from the file alone.
	w.save()
	p.queue_free()
	await ticks(3)
	WorldStimuli.reset()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(10)
	w = p.get_node("Wildlife")
	ok("the next session begins with it at the player's side", w.companion != null and w.companion.dog_name == name_was and w.companion.position.distance_to(w.here) < 30.0)
	ok("on the same floor, down in the vault hub", p.vaults.inside() and absf(w.companion.position.y - w.here.y) < 1.0, [w.companion.position, w.here])
	if w.companion.order == Dog.Order.STAY:
		w.companion.toggle_order()
	await ticks(90)
	ok("and it stays down there with them", absf(w.companion.position.y - w.here.y) < 1.0 and w.companion.position.distance_to(w.here) < 14.0, [w.companion.position, w.here])
	var file := FileAccess.open(FILES[0], FileAccess.WRITE)
	file.store_string("{\"owners\": {\"local\": {\"dog\": {\"coat\": \"lab\", \"name\": 5, \"at\": [\"x\"], \"health\": \"no\", \"site\": 900}, \"raw\": -4}}}")
	file.close()
	w.restore()
	ok("a spoilt file does no harm", w.companion != null and w.companion.dog_name == Dog.NAMES["lab"][0] and w.companion.health == Dog.HEALTH and w.raw_meat == 0)
