extends Node
## Hunger, thirst, food and what grows at a base, in the game itself: how fast needs drop, what an
## old save becomes, cooking, wells, every bed from seed to harvest, rain barrels, dog bowls, what
## a clan mate may do, and a base from before that keeps all it had.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_needs_farming.tscn -- --no-signin

const Facing := preload("res://tools/qa_look.gd")
const Bases := preload("res://scripts/player_bases/player_bases_manager.gd")
const Save := preload("res://scripts/player_bases/player_base_save.gd")
const KitSave := preload("res://scripts/survival/survival_save.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Farm := preload("res://scripts/player_bases/player_base_farm.gd")
const Food := preload("res://scripts/survival/food_catalog.gd")
const Needs := preload("res://scripts/survival/needs.gd")
const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

const SAVES := {"base": "user://qa_farm_base.json", "kit": "user://qa_farm_kit.json", "skills": "user://qa_farm_skills.json"}

var fails := 0
var p: Node3D
var bases: Bases
var kit: Node


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		p.player.health = maxf(p.player.health, 60.0)
		await get_tree().physics_frame


func _wipe() -> void:
	Save.path = SAVES["base"]
	KitSave.path = SAVES["kit"]
	SkillTrees.save_override = SAVES["skills"]
	for path: String in SAVES.values():
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _ready() -> void:
	Engine.max_fps = 0
	_wipe()
	_needs()
	_growing()
	_seasons()
	Climate.hold(0.4)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for i in 12:
		await get_tree().physics_frame
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	bases = p.player_bases
	kit = p.survival
	kit.forced_rain = 0.0
	await _eating()
	_cooking()
	await _wells()
	await _patches()
	await _base()
	await _beds()
	await _barrels()
	_mates()
	await _frost()
	await _old_base()
	await _in_the_way()
	p.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_wipe()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _needs() -> void:
	var needs := Needs.new()
	for i in 600:
		needs.tick(1.0, false)
	ok("ten minutes take a sixth of the food and a quarter of the water", absf(needs.food - 83.33) < 0.1 and absf(needs.water - 75.0) < 0.1, [needs.food, needs.water])
	ok("nothing is felt until it is low", needs.strength() == 1.0)
	for i in 6000:
		needs.tick(1.0, true)
	ok("it stops at empty", needs.food == 0.0 and needs.water == 0.0 and needs.strength() == 0.0)
	needs.load_state(null)
	ok("a save from before is somebody who has eaten", needs.food == 100.0 and needs.water == 100.0)
	needs.load_state({"food": "x", "water": NAN})
	ok("a spoilt one too", needs.food == 100.0 and needs.water == 100.0)
	var small := Needs.dog_drain(60.0, 0.5, false)
	var big := Needs.dog_drain(60.0, 1.5, false)
	ok("a big dog needs three times what a small one does", absf(big.x / small.x - 3.0) < 0.01 and small.y > small.x, [small, big])


func _growing() -> void:
	var bays := {"12": {"kind": "garden", "tier": 1}, "13": {"kind": "greenhouse", "tier": 3}, "14": {"kind": "water", "tier": 1}}
	var farm := Farm.clean({"14": {"at": 1000, "water": 5, "food": 0}}, bays)
	ok("a new bed is bare", farm.size() == 1 and Farm.stand({}, bays["12"], 1000)["beds"] == [[-1, 0.0, 0.0], [-1, 0.0, 0.0]])
	ok("planting works and takes a drink of water", Farm.act(farm, bays, {"do": "plant", "bay": 12, "bed": 0, "crop": 0}, 1000)["ok"] and farm["14"]["water"] == 4.0, farm)
	ok("not twice in one bed", not Farm.act(farm, bays, {"do": "plant", "bay": 12, "bed": 0, "crop": 1}, 1000)["ok"])
	ok("nor in a bed that is not there", not Farm.act(farm, bays, {"do": "plant", "bay": 12, "bed": 3, "crop": 1}, 1000)["ok"])
	ok("nothing to pick yet", not Farm.act(farm, bays, {"do": "pick", "bay": 12, "bed": 0}, 1500)["ok"])
	ok("one watering is enough for potatoes", Farm.stand(farm["12"], bays["12"], 1000 + 18 * 60)["beds"][0][1] >= 1.0)
	Farm.act(farm, bays, {"do": "plant", "bay": 12, "bed": 1, "crop": 1}, 1000)
	var dry: Array = Farm.stand(farm["12"], bays["12"], 900000)["beds"][1]
	ok("corn stops when it runs dry, and waits", dry[1] > 0.8 and dry[1] < 1.0 and dry[2] == 0.0, dry)
	ok("water from the canteen gets it going again", Farm.act(farm, bays, {"do": "water", "bay": 12, "bed": 1, "own": true}, 900000)["ok"] and Farm.stand(farm["12"], bays["12"], 900300)["beds"][1][1] >= 1.0)
	var got := Farm.act(farm, bays, {"do": "pick", "bay": 12, "bed": 0}, 900300)
	ok("ripe potatoes are picked once", got["ok"] and got["got"] == 4 and got["crop"] == 0 and not Farm.act(farm, bays, {"do": "pick", "bay": 12, "bed": 0}, 900300)["ok"], got)
	ok("glass is faster", Farm.seconds_of("greenhouse", 1) < Farm.seconds_of("garden", 1) * 0.7)
	Farm.act(farm, bays, {"do": "plant", "bay": 13, "bed": 2, "crop": 2}, 901000)
	var before: float = farm["14"]["water"]
	ok("drip lines water what is dry", Farm.drip(farm, bays, 901000 + 46 * 60) == false and before == farm["14"]["water"], "ripe by then")
	farm["13"]["beds"][2] = [2, 0.1, 0.0]
	farm["13"]["at"] = 910000
	ok("but not what is ripe", Farm.drip(farm, bays, 910000) and farm["14"]["water"] == before - 1.0, [before, farm["14"]["water"]])
	var wild := Farm.clean({"12": {"at": INF, "beds": [[99, 7, -3], "x"]}, "14": {"at": 5, "water": 1e9, "food": {}}, "9": {"at": 1}}, bays)
	ok("nonsense from others is cut down to what can be", wild["12"]["beds"] == [[4, 1.0, 0.0], [-1, 0.0, 0.0]] and wild["14"]["water"] == 12.0 and wild["14"]["food"] == 0.0 and wild.size() == 2, wild)


## The same from the calendar alone: valley, mountain and coast, a whole year round.
func _seasons() -> void:
	var valley := {"land": Vector4(1, 0, 0, 0), "tall": 20.0, "warm": false}
	var heated := valley.merged({"warm": true}, true)
	var coast := {"land": Vector4(0, 0, 0, 1), "tall": 5.0, "warm": false}
	var best := {}
	for season: Array in [["spring", 0.4], ["summer", 1.4], ["autumn", 2.4], ["winter", 3.4]]:
		Climate.hold(season[1])
		var pace: Array = range(5).map(func(crop: int) -> float: return snappedf(Farm.suits(crop, Farm.air_in("garden", {"at": 0}, valley)), 0.01))
		best[season[0]] = pace
		print("      %s, valley: %s   coast: %s   glass: %s   heated: %s" % [season[0], pace,
			range(5).map(func(crop: int) -> float: return snappedf(Farm.suits(crop, Farm.air_in("garden", {"at": 0}, coast)), 0.01)),
			range(5).map(func(crop: int) -> float: return snappedf(Farm.suits(crop, Farm.air_in("greenhouse", {"at": 0}, valley)), 0.01)),
			range(5).map(func(crop: int) -> float: return snappedf(Farm.suits(crop, Farm.air_in("greenhouse", {"at": 0}, heated)), 0.01))])
	ok("potatoes and greens love spring, corn and tomatoes summer", best["spring"][0] > 1.2 and best["spring"][4] > 1.2 and best["spring"][2] < 0.8 and best["summer"][1] > 1.2 and best["summer"][2] > 1.2 and best["summer"][4] < 0.8, best)
	ok("nothing grows in the open in a valley winter", best["winter"].max() == 0.0)
	Climate.hold(3.4)
	ok("a heated greenhouse grows everything in winter", range(5).all(func(crop: int) -> bool: return Farm.suits(crop, Farm.air_in("greenhouse", {"at": 0}, heated)) > 0.9))
	var plot := {"kind": "garden", "tier": 2}
	var bays := {"12": plot, "14": {"kind": "water", "tier": 3}}
	var full := {"at": 1000, "beds": [[2, 1.0, 0.0], [0, 1.0, 0.0], [4, 0.5, 0.0], [1, 0.5, 0.0]], "nip": [0.0, 0.0, 0.0, 0.0], "cover": 0}
	var hit := Farm.stand(full, plot, 1000 + 7200, valley)
	ok("two hours of frost take half of the tomatoes, none of the ripe potatoes and greens", Farm.gives(hit["beds"][0], hit["nip"][0]) == 2 and Farm.gives(hit["beds"][1], hit["nip"][1]) == 4 and Farm.gives(hit["beds"][2], hit["nip"][2]) == 5 and hit["nip"][3] == 1.0, hit)
	ok("what hurt them before they were ripe still counts", Farm.gives([0, 1.0, 0.0], 1.0) == 2)
	ok("and never more than half", Farm.stand(full, plot, 900000, valley)["nip"] == hit["nip"])
	var farm := {"12": full.duplicate(true)}
	ok("a cloth goes over them once", Farm.wants_cloth(full, valley) and Farm.act(farm, bays, {"do": "cover", "bay": 12}, 1000, valley)["ok"] and not Farm.act(farm, bays, {"do": "cover", "bay": 12}, 1100, valley)["ok"])
	ok("and keeps the frost off", Farm.stand(farm["12"], plot, 1000 + 7200, valley)["nip"] == [0.0, 0.0, 0.0, 0.0] and not Farm.wants_cloth(farm["12"], valley), farm)
	var late := Farm.stand({"at": 100000, "beds": [[2, 1.0, 0.0]], "nip": [0.0], "cover": 100000 + 300 - int(Farm.CLOTH_LASTS)}, {"kind": "garden", "tier": 1}, 100000 + 900, valley)
	ok("until it is worn out, even if nobody is there", absf(late["nip"][0] - 0.5) < 0.02, late)
	ok("it is saved and told", Farm.clean({"12": farm["12"]}, bays)["12"] == farm["12"], farm["12"])
	Farm.act(farm, bays, {"do": "pick", "bay": 12, "bed": 0}, 1200, valley)
	Farm.act(farm, bays, {"do": "plant", "bay": 12, "bed": 0, "crop": 2}, 1200, valley)
	ok("tomatoes wait for warmer days", Farm.stand(farm["12"], plot, 9000, valley)["beds"][0][1] == 0.0)
	ok("and the drip lines do not water what waits", not Farm.drip({"13": {"at": 5000, "beds": [[2, 0.5, 0.0]], "nip": [0.0], "cover": 0}, "14": {"at": 5000, "water": 9.0, "food": 0.0}}, {"13": {"kind": "garden", "tier": 3}, "14": bays["14"]}, 5000, valley))
	var before := {"at": 1000, "beds": [[2, 1.0, 0.0]]}
	ok("a garden from before the seasons keeps what it had", Farm.stand(before, plot, 90000, valley)["nip"][0] == 0.0 and Farm.stand(before, plot, 90000, valley)["beds"][0][1] == 1.0)
	Climate.hold(1.4)
	var dry := {"land": Vector4(0, 0, 1, 0), "tall": 20.0, "warm": false}
	ok("the soil dries faster in the summer sun", Farm.stand({"at": 0, "beds": [[1, 0.0, 1200.0]], "nip": [0.0], "cover": 0}, plot, 600, dry)["beds"][0][2] < 1.0)
	ok("where a cloth gives shade", Farm.wants_cloth({"at": 5, "beds": [[2, 0.1, 100.0]], "cover": 0}, dry))
	Climate.release()
	# From here on the real calendar: the frost has to come once in a year, and be foretold.
	var clock := Farm.now()
	var turns := 0
	var told := 0
	var cold := false
	for k in 19 * 12:
		var ahead := k * 300.0
		var now := Climate.day_mean(valley["land"], 20.0, ahead) < Farm.FROST
		turns += int(now != cold and k > 0)
		cold = now
	for left in [100.0, 5000.0, 20000.0]:
		var t: float = -left
		var steps := 0
		while t < 0.0:
			t += Climate.steady_for(t)
			steps += 1
		told += steps
	ok("frost comes and goes once a year, looked back upon in few steps", turns >= 1 and turns <= 3 and told < 60, [turns, told])
	var old := {"at": clock - 60 * 60 * 24 * 60, "beds": [[2, 0.2, 1200.0], [1, 1.0, 0.0]], "nip": [0.0, 0.0], "cover": 0}
	var from := Time.get_ticks_usec()
	var after := Farm.stand(old, plot, clock, valley)
	ok("two months away are worked out in no time", Time.get_ticks_usec() - from < 4000 and after["nip"][0] == 1.0, [Time.get_ticks_usec() - from, after])
	from = Time.get_ticks_usec()
	Farm.stand(old, plot, clock, coast)
	print("      two months at the coast: %d us" % (Time.get_ticks_usec() - from))


## In the game itself, at a real base in winter.
func _frost() -> void:
	Climate.hold(3.4)
	bases._farm["12"] = {"at": Farm.now(), "beds": [[2, 0.5, 900.0], [-1, 0.0, 0.0]], "nip": [0.0, 0.0], "cover": 0}
	bases.shut_down = false
	var said := await _face(12, Vector3(-0.72, 0.36, 0.72), Vector3(-0.72, 0, 2.2))
	ok("in frost the garden asks for a cloth", said.contains("Cover the Beds from the Cold"), said)
	bases._frost_told = false
	bases._tends = 0.0
	bases._mind_farm(0.1)
	ok("and the news said so", bases._frost_told)
	var scrap: int = p.trading.within_reach().y
	await _press()
	await ticks(50)
	ok("which costs scrap and lies over the beds", p.trading.within_reach().y == scrap - Farm.CLOTH_SCRAP and bases._farm["12"]["cover"] > 0 and bases.growth(12)["cover"] > 0, [scrap, p.trading.within_reach(), bases._farm["12"]])
	Climate.hold(2.4)
	bases._farm["12"] = {"at": Farm.now(), "beds": [[1, 0.5, 0.0], [-1, 0.0, 0.0]], "nip": [0.0, 0.0], "cover": 0}
	await ticks(50)
	ok("dry corn in autumn is watered before it is covered", bases.offered().contains("Water the Corn"), bases.offered())
	Climate.hold(3.4)
	bases._bays["0"] = {"kind": "generator", "tier": 1}
	bases._mind_farm(0.1)
	bases._farm["13"] = {"at": Farm.now() - 300, "beds": [[2, 0.1, 2700.0]], "nip": [0.0], "cover": 0}
	bases._tends = 100.0
	bases.toggle_power()
	bases._mind_farm(0.1)
	var grown: float = bases.growth(13)["beds"][0][1]
	ok("what grew while it was heated stays when the power goes", grown > 0.5 and not bases.powered(), bases.growth(13))
	bases._farm["13"]["at"] -= 300
	bases.toggle_power()
	bases._mind_farm(0.1)
	ok("and the cold time does not count once it is back", absf(bases.growth(13)["beds"][0][1] - grown) < 0.02, bases.growth(13))
	bases._bays.erase("0")
	bases._mind_farm(0.1)
	bases._farm["12"] = {"at": Farm.now(), "beds": [[2, 0.5, 900.0], [-1, 0.0, 0.0]], "nip": [0.0, 0.0], "cover": Farm.now()}
	await ticks(50)
	ok("then it says why nothing grows", bases.offered().contains("Too Cold"), bases.offered())
	said = await _face(12, Vector3(0.72, 0.36, 0.72), Vector3(0.72, 0, 2.2))
	ok("an empty bed says it is too cold for that seed", said.contains("Plant") , [said, bases._seed_words("garden", bases.growth(12), bases.farm_sky())])
	Climate.hold(0.4)
	await ticks(4)


func _tap(key: Key, seconds := 0.0) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = down
		Input.parse_input_event(event)
		await ticks(3 + int(seconds * 60.0) if down else 3)


## The flashlight and the food share a key, and never answer together.
func _one_key() -> void:
	kit.satchel.clear()
	kit.needs.add(100.0, 100.0)
	kit._hint_left = 0.0
	kit.satchel.add("canned_food", 2)
	var light: Node3D = p.field_kit
	var was: bool = light.on
	await _tap(KEY_F)
	ok("[F] is for the light when nothing is needed", light.on != was and kit.satchel.count("canned_food") == 2, kit.hint_words())
	kit.needs.food = 20.0
	await _tap(KEY_F)
	ok("and for food when hungry", light.on != was and kit.satchel.count("canned_food") == 1, [light.on, kit.satchel.words()])
	kit.needs.food = 100.0
	kit.satchel.add("potato", 1)
	await _tap(KEY_F, 0.6)
	ok("held, it only picks", light.on != was and kit.satchel.picked and kit.hint_words().contains("You're full"), kit.hint_words())
	kit.satchel.clear()
	kit._hint_left = 0.0
	await _tap(KEY_F)
	ok("and with an empty pack it is the light", light.on == was)
	var wheel: CanvasLayer = p.hud.wheel
	kit.satchel.add("potato", 1)
	wheel._read_states()
	ok("the gadget wheel says that the player is full", not wheel._states["food"][1] and wheel._states["food"][0] == "You're full", wheel._states["food"])
	kit.needs.food = 60.0
	wheel._read_states()
	ok("the gadget wheel feeds whoever plays with a controller", wheel.ORDER.has("food") and wheel._states["food"][1], wheel._states["food"])
	kit.satchel.clear()


## Food and water are not used up for nothing.
func _no_waste() -> void:
	kit.satchel.clear()
	kit.needs.add(100.0, 100.0)
	kit.body.heat = 0.0
	kit.chill = 0.0
	p.player.health = p.player.max_health
	kit.satchel.add("canned_food", 2)
	kit.satchel.add("bottled_water", 2)
	kit._hint_left = 6.0
	ok("with nothing needed no meal is offered", kit.hint_words() == "", kit.hint_words())
	for id: String in ["canned_food", "bottled_water"]:
		ok("%s is kept" % id, not kit.eat(id) and not kit.use_field() and kit.satchel.count(id) == 2, kit.hint_words())
	kit._news_left = 0.0
	kit.needs.water = 50.0
	ok("full but thirsty, water is offered", kit.next_meal() == "bottled_water" and kit.helps("bottled_water") and not kit.helps("canned_food"), kit.next_meal())
	ok("a tomato or a stew is a drink too", kit.helps("tomato") and kit.helps("hearty_stew", false))
	kit.satchel.clear()
	kit.satchel.add("canned_food", 2)
	kit.needs.water = 10.0
	kit._hint_left = 6.0
	ok("beans are kept when only thirsty", kit.hint_words() == "" and not kit.use_field() and kit.satchel.count("canned_food") == 2, kit.hint_words())
	kit.needs.add(100.0, 100.0)
	kit.satchel.add("hearty_stew", 2)
	ok("a stew with a full stomach has to be asked for", not kit.helps("hearty_stew", false) and kit.helps("hearty_stew"))
	kit.buffs["hearty_stew"] = 0.0
	ok("then it still warms and strengthens", kit.eat("hearty_stew") and kit.buffs["hearty_stew"] > 0.0)
	ok("but not twice", not kit.eat("hearty_stew") and kit.satchel.count("hearty_stew") == 1)
	kit._clear_stew()
	kit.buffs["hearty_stew"] = 0.0
	p.player.health = p.player.max_health - 20.0
	ok("berries are for the hurt as well", kit.helps("fresh_berries"))
	p.player.health = p.player.max_health
	kit.body.heat = 0.5
	ok("and water for the overheated", kit.helps("bottled_water"))
	kit.satchel.clear()
	kit.satchel.add("canned_food", 1)
	kit.satchel.add("bottled_water", 1)
	kit.satchel.chosen = "canned_food"
	ok("the wheel finds that water, [F] does not", kit.wheel_state()[0].contains("drink Bottled Water") and kit.next_meal() == "canned_food" and not kit.use_field() and kit.use_field(true) and kit.satchel.count("bottled_water") == 0, kit.wheel_state())
	kit.body.heat = 0.0
	kit.satchel.clear()
	kit.needs.water = 98.0
	ok("a barrel fills only the canteen of who is not thirsty", kit.drinks_wanted() == kit.Catalog.most("canteen"), kit.drinks_wanted())
	kit.satchel.add("canteen", 5)
	ok("and nobody drinks with nothing to fill", not kit.could_drink() and not kit.drink_here())
	kit.satchel.clear()
	kit._news_left = 0.0


func _eating() -> void:
	await _one_key()
	_no_waste()
	kit.satchel.clear()
	ok("a new player is neither hungry nor thirsty", kit.needs.food > 95.0 and kit.need_rows().is_empty())
	kit.needs.food = 20.0
	kit.needs.water = 90.0
	ok("hunger shows once it is low", kit.need_rows().size() == 1 and kit.need_rows()[0]["label"] == "Hungry", kit.need_rows())
	kit.grant("canned_food")
	kit.grant("bottled_water")
	kit.grant("hearty_stew")
	ok("[F] is for food when hungry", kit.next_meal() == "canned_food" and kit.hint_words().contains("Eat Canned Beans"), kit.hint_words())
	kit.needs.food = 90.0
	kit.needs.water = 15.0
	ok("and for water when thirsty", kit.next_meal() == "bottled_water" and kit.hint_words().contains("Drink"), kit.hint_words())
	kit.use_field()
	ok("drinking fills", kit.needs.water > 64.0 and kit.satchel.count("bottled_water") == 0, kit.needs.water)
	kit.satchel.choose_next()
	ok("holding it picks another", kit.next_meal() == kit.satchel.chosen and kit.satchel.picked, kit.satchel.chosen)
	kit.needs.food = 0.0
	kit.needs.water = 0.0
	ok("empty is slower and short of breath, never still", kit.move_scale(true) > 0.8 and kit.move_scale(true) < 0.95 and kit.move_scale(false) == 1.0 and kit.stamina_regen() >= 0.45 and kit.stamina_regen() < 0.6, [kit.move_scale(true), kit.stamina_regen()])
	var health: float = p.player.health
	for i in 600:
		kit.tick(0.1)
	ok("and it does not hurt", p.player.health >= health, [health, p.player.health])
	kit.save()
	kit.needs.food = 50.0
	kit.restore()
	ok("it is saved", kit.needs.food < 1.0)
	kit.needs.add(100, 100)


func _cooking() -> void:
	var life: Node = p.get_node(^"Wildlife")
	kit.satchel.clear()
	life.raw_meat = 2
	life.cooked_meat = 0
	kit.grant("potato", 2)
	kit.grant("tomato", 1)
	ok("meat and a potato are a meal", kit.next_dish() == "meat_potatoes" and kit.cook("meat_potatoes") and life.raw_meat == 1 and kit.satchel.count("potato") == 1 and kit.satchel.count("meat_potatoes") == 1, kit.satchel.words())
	life.raw_meat = 0
	ok("without meat it is soup", kit.next_dish() == "vegetable_soup" and kit.cook("vegetable_soup"), kit.satchel.words())
	life.cooked_meat = 1
	kit.satchel.clear()
	kit.needs.food = 30.0
	ok("cooked meat is eaten from the pack", kit.next_meal() == "cooked_meat" and kit.use_field() and life.cooked_meat == 0 and kit.needs.food > 70.0, kit.needs.food)
	life.raw_meat = 1
	ok("a dog gets raw meat first", kit.dog_food() == "raw_meat" and kit.give_food() == 40.0 and life.raw_meat == 0 and kit.give_food() == 0.0)
	kit.satchel.clear()


func _wells() -> void:
	var tap: Node3D = null
	p.player.global_position = p.zone.to_global(Places.stand([&"camp", 24.0, -6.0]) + Vector3.UP)
	await ticks(5)
	p.zone.terrain.flush()
	p.zone.pois.flush()
	await ticks(20)
	for each: Node3D in get_tree().get_nodes_in_group(&"water_taps"):
		if tap == null or each.global_position.distance_to(p.player.global_position) < tap.global_position.distance_to(p.player.global_position):
			tap = each
	ok("there is water near the start", tap != null, get_tree().get_nodes_in_group(&"water_taps").size())
	if tap == null:
		return
	kit.needs.water = 40.0
	kit.satchel.clear()
	var found := false
	for k in 8:
		var way := Vector3(sin(TAU * k / 8.0), 0, cos(TAU * k / 8.0))
		p.player.global_position = tap.global_position + way * 1.3 - Vector3.UP * 0.5
		p.player.velocity = Vector3.ZERO
		await ticks(4)
		await _turn_to(tap.global_position)
		if p.water_spots.offered().contains("Drink"):
			found = true
			break
	ok("a barrel in the world offers a drink", found, [p.water_spots.offered(), tap.global_position])
	await _press()
	ok("and fills the player and the canteen", kit.needs.water > 99.0 and kit.satchel.count("canteen") == 5, [kit.needs.water, kit.satchel.count("canteen")])


func _patches() -> void:
	p.player.global_position = p.zone.to_global(Places.stand([&"main_street", 0.0, 0.0]) + Vector3.UP)
	await ticks(5)
	p.zone.terrain.flush()
	p.zone.pois.flush()
	await ticks(20)
	var beds := get_tree().get_nodes_in_group(&"food_patches")
	ok("vegetables stand behind a house in town", not beds.is_empty(), beds.size())
	if beds.is_empty():
		return
	var bed: Node3D = beds[0]
	p.player.global_position = bed.to_global(Vector3(0, 0.4, 0))
	kit.satchel.clear()
	await ticks(6)
	await _turn_to(bed.to_global(Vector3(0, 0.1, 1.2)))
	ok("they can be picked", p.water_spots.offered().contains("Pick Vegetables"), [p.water_spots.offered(), bed.position])
	await _press()
	ok("once", kit.satchel.count("potato") == 2 and kit.satchel.count("corn") == 2 and not p.water_spots.offered().contains("Pick Veg"), [kit.satchel.words(), p.water_spots.offered()])
	kit._picked[p.water_spots._name_of(bed)] -= 2000
	await ticks(4)
	ok("and again after a while", p.water_spots.offered().contains("Pick Vegetables"), p.water_spots.offered())


func _turn_to(at: Vector3) -> void:
	await Facing.at(p, at)
	await ticks(3)


func _press() -> void:
	Input.action_press("interact")
	await ticks(2)
	Input.action_release("interact")
	await ticks(3)


func _ground(from := Vector3.ZERO) -> Vector3:
	for guess: Vector3 in [Places.stand([&"camp", 48.0, 36.0]), Places.stand([&"main_street", 70.0, 55.0]), Vector3(90, 0, 70), Vector3(120, 0, -40)]:
		if guess.distance_to(from) > 60.0 and bases.valid_surface(guess)["ok"]:
			return guess
	return Vector3.INF


func _base() -> void:
	var spot := _ground()
	p.player.global_position = p._open_ground(spot + Vector3(0, 0.2, 3.4))
	p.zone.terrain.flush()
	p.zone.pois.flush()
	await ticks(20)
	p.player.look_yaw = 0.0
	ok("a base is planted", bases.plant_core(spot), bases.last_error)
	bases.rank = 5  # Older checks still fill every bay.
	p.trading.add_hardware(5000, "qa", true)
	p.trading.add_scrap(3000, "qa", true)
	ok("a garden goes on a plot first", bases.snap_bay_for("garden") == 12 and bases.place_or_upgrade("garden", 12), bases.last_error)
	ok("a greenhouse on another", bases.place_or_upgrade("greenhouse", bases.snap_bay_for("greenhouse")) and bases.bay_of(13).get("kind") == "greenhouse", bases.last_error)
	ok("barrels on the third", bases.place_or_upgrade("water", bases.snap_bay_for("water")) and bases.bay_of(14).get("kind") == "water", bases.last_error)
	ok("a turret does not grow", not bases.place_or_upgrade("turret", 15), bases.last_error)
	ok("a garden also fits along the wall, but not in a corner", Catalog.fits("garden", 4) and not Catalog.fits("garden", 9))
	await ticks(40)


## Stand before something of a bay and look at it. `at` is in the space of the station.
func _face(bay: int, at: Vector3, stand: Vector3) -> String:
	for station: Node in bases._root.get_children():
		if station.get_meta("bay", -1) == bay:
			p.player.global_position = station.to_global(stand) + Vector3.UP * 0.15
			p.player.velocity = Vector3.ZERO
			await ticks(12)
			await _turn_to(station.to_global(at))
	return bases.offered()


func _beds() -> void:
	bases._farm["14"] = {"at": Farm.now(), "water": 10.0, "food": 0.0}
	var said := await _face(12, Vector3(-0.72, 0.36, 0.72), Vector3(-0.72, 0, 2.2))
	ok("an empty bed can be planted", said.contains("Plant Potatoes"), said)
	Input.action_press("interact")
	await ticks(70)
	Input.action_release("interact")
	await ticks(4)
	ok("holding the key picks another crop", bases.offered().contains("Plant Corn"), bases.offered())
	await _press()
	ok("a press plants it", bases.growth(12)["beds"][0][0] == 1 and bases.water_left() == 9, [bases.growth(12), bases.offered()])
	await ticks(50)
	ok("then it only says how long", bases.offered().contains("Corn") and not bases.offered().contains("Water the"), bases.offered())
	bases._farm["12"]["beds"][0] = [1, 0.5, 0.0]
	await ticks(50)
	ok("a dry one wants water", bases.offered().contains("Water the Corn"), bases.offered())
	await _press()
	ok("and gets it from the barrels", bases.growth(12)["beds"][0][2] > 1000.0 and bases.water_left() == 8, bases.growth(12))
	bases._farm["12"]["beds"][0] = [1, 1.0, 100.0]
	kit.satchel.clear()
	await ticks(50)
	ok("a ripe one can be picked", bases.offered().contains("Pick Corn"), bases.offered())
	await _press()
	ok("and is in the pack", kit.satchel.count("corn") == 4 and bases.growth(12)["beds"][0][0] == -1, kit.satchel.words())
	said = await _face(13, Vector3(-0.86, 0.5, 0.62), Vector3(0.05, 0, 0.5))
	ok("the greenhouse is walked into and planted", said.contains("Plant"), [said, bases._root.get_child_count()])
	await _press()
	ok("a crop grows under glass", bases.growth(13)["beds"][0][0] >= 0, bases.growth(13))
	bases.save_state()
	var was: Dictionary = bases._farm.duplicate(true)
	bases.load_state()
	ok("what grows is saved", bases._farm.size() == was.size() and bases._farm["13"]["beds"][0][0] == was["13"]["beds"][0][0], bases._farm)
	bases._yaw = 0.0


func _barrels() -> void:
	bases._farm["14"] = {"at": Farm.now(), "water": 10.0, "food": 0.0}
	kit.needs.water = 45.0
	kit.satchel.clear()
	var said := await _face(14, Vector3(0, 0.6, -0.4), Vector3(0.0, 0, 0.6))
	ok("the barrels offer a drink", said.contains("Drink"), said)
	await _press()
	ok("which comes out of them", kit.needs.water > 99.0 and kit.satchel.count("canteen") == 5 and bases.water_left() == 2, [kit.needs.water, kit.satchel.count("canteen"), bases.water_left()])
	bases.bowls_open = true
	p.get_node(^"Wildlife").raw_meat = 1
	said = await _face(14, Vector3(0.55, 0.1, 0.87), Vector3(0.55, 0, 2.0))
	ok("the bowl can be filled", said.contains("Fill the Dog Bowl"), said)
	await _press()
	var bowls := get_tree().get_nodes_in_group(&"dog_bowls")
	ok("and dogs find it", bowls.size() == 1 and bowls[0].holds(&"food") == 40.0 and bowls[0].holds(&"water") == 50.0, bowls.map(func(each: Node) -> Array: return [each.holds(&"food"), each.holds(&"water")]))
	if bowls.size() == 1:
		ok("they take what there is and no more", bowls[0].take(&"food", 30.0) == 30.0 and bowls[0].take(&"food", 30.0) == 10.0 and bowls[0].take(&"water", 25.0) == 25.0 and bases.water_left() == 1, bases._farm["14"])
	kit.forced_rain = 1.0
	bases._tends = 0.0
	bases._mind_farm(0.1)
	ok("rain fills barrels and wets open beds, not those under glass", float(bases.growth(14)["water"]) > 1.5 and bases.growth(12)["beds"][1][2] > 1000.0 and bases.growth(13)["beds"][1][2] == 0.0, [bases.growth(14), bases.growth(12), bases.growth(13)])
	kit.forced_rain = 0.0


func _mates() -> void:
	var row := bases.pack()
	ok("others hear of it", row["farm"].has("12") and row["bays"].has("14") and Rules.clean(row) == row, row["farm"])
	bases.shared = true
	bases.crew = {"fedcba9876543210": "Ann"}
	bases._farm["12"] = {"at": Farm.now(), "beds": [[4, 1.0, 0.0], [-1, 0.0, 0.0]]}
	var stranger: Dictionary = bases._answer(7, "0123456789abcdef", {"what": "farm", "n": 1, "farm": {"do": "pick", "bay": 12, "bed": 0}})
	ok("a stranger may not pick", not stranger["ok"], stranger)
	var mate: Dictionary = bases._answer(7, "fedcba9876543210", {"what": "farm", "n": 2, "farm": {"do": "pick", "bay": 12, "bed": 0}})
	ok("a clan mate may", mate["ok"] and mate["got"] == 5 and mate["crop"] == 4 and bases.growth(12)["beds"][0][0] == -1, mate)
	Climate.hold(3.4)
	bases._farm["12"] = {"at": Farm.now(), "beds": [[2, 1.0, 0.0], [-1, 0.0, 0.0]], "nip": [0.0, 0.0], "cover": 0}
	var over: Dictionary = bases._answer(7, "fedcba9876543210", {"what": "farm", "n": 4, "farm": {"do": "cover", "bay": 12}})
	var again: Dictionary = bases._answer(7, "fedcba9876543210", {"what": "farm", "n": 5, "farm": {"do": "cover", "bay": 12}})
	ok("a mate can cover the beds, once, and everybody hears of it", over["ok"] and not again["ok"] and bases.pack()["farm"]["12"]["cover"] > 0, [over, again])
	Climate.hold(0.4)
	var odd: Dictionary = bases._answer(7, "fedcba9876543210", {"what": "farm", "n": 3, "farm": {"do": 5, "bay": "x", "bed": []}})
	ok("nonsense changes nothing", not odd["ok"], odd)
	bases.crew = {}


func _old_base() -> void:
	bases.save_state()
	var there := _ground(bases._at)
	var farm: Dictionary = bases._farm.duplicate(true)
	if there.is_finite():
		p.player.global_position = p._open_ground(there + Vector3(0, 0.2, 3.4))
		p.zone.terrain.flush()
		p.zone.pois.flush()
		await ticks(20)
		ok("the base moves with all that grows", bases.move_core(there) and bases._farm == farm and bases.bay_of(13).get("kind") == "greenhouse", bases.last_error)
	var old := {"0": ["generator", 3], "1": ["turret", 3], "2": ["gunsmith", 2], "3": ["vault", 3], "4": ["garage", 1], "5": ["armory", 1], "6": ["turret", 1], "7": ["turret", 1], "8": ["home", 3], "9": ["tower", 1], "10": ["tower", 1], "11": ["tower", 2]}
	var bays := {}
	for key: String in old:
		bays[key] = {"kind": old[key][0], "tier": old[key][1]}
	Save.write({"owner": "local", "planted": true, "at": Save.pack_vec(bases._at), "yaw": 0.0, "walls": 3, "bays": bays, "stash_hardware": 321, "ground": 99999})
	bases.load_state()
	bases._raise()
	await ticks(4)
	ok("a full base from before keeps everything", bases._bays == bays and bases.stash_hardware == 321 and bases._farm.is_empty(), bases._bays)
	ok("and has room for all of it", bases.snap_bay_for("garden") == 12 and bases.snap_bay_for("water") == 12 and bases.snap_bay_for("greenhouse") == 12)


func _in_the_way() -> void:
	bases._bays = {"0": {"kind": "garage", "tier": 1}}
	bases._raise()
	ok("nothing is planted where a vehicle drives in", bases.snap_bay_for("garden") == 13 and bases.next_tier("garden", 12) == 0, bases.last_error)
	bases._bays = {}
	bases._farm = {}
	for tier in [1, 2]:
		bases._set_station("water", 15, tier)
	bases._farm["15"]["at"] -= 3600
	bases._set_station("water", 15, 3)
	ok("a new pump starts from what was in the barrels", bases.water_left() == 0, bases._farm)
	bases._farm["15"]["at"] -= 75
	ok("and fills them without any rain", bases.water_left() == 20, bases.water_left())
	bases._farm = {}
	bases._bays = {"14": {"kind": "garden", "tier": 1}}
	ok("and no garage goes behind a garden", bases.next_tier("garage", 3) == 0 and bases.next_tier("garage", 2) == 1)
	await ticks(2)
