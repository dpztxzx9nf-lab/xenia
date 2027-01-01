extends Node
## The seasons in the live open world: what the player feels in it, wears and sees, and the infected.
## godot --headless --path godot res://tools/qa_seasons_world.tscn -- --no-signin

const Places := preload("res://scripts/world_gen/live_places.gd")
const Campfire := preload("res://scripts/world_gen/placeable_campfire.gd")
const News := preload("res://scripts/world_gen/world_news.gd")

var fails := 0
var p: Node3D


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func _ready() -> void:
	Career.use_qa_account("qa_seasons_world")
	Climate.hold(3.4)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(12)
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	if is_instance_valid(p.first_steps):
		p.first_steps.queue_free()
	p.zone.atmosphere.paused = true
	p.zone.atmosphere.time_of_day = 3.0
	p.zone.atmosphere.climate.force_state(WorldWeather.State.LIGHT_RAIN, 0.0)
	p.zone.atmosphere.snap()
	var kit: Node = p.survival
	kit.played = kit.EASY_FOR
	kit.body.chill = 0.0
	await _stand(&"main_street", Vector2(-30, 110))
	var part := RegionalWeather.Part
	var sky: RegionalWeather = p.zone.atmosphere.weather
	ok("what would be rain is snow in winter", sky.part(part.SNOW) > 0.4 and sky.part(part.RAIN) < 0.05, [sky.part(part.SNOW), sky.part(part.RAIN)])
	ok("a winter night in town freezes", kit.air_here() < -8.0, kit.air_here())
	ok("the strip at the top says how cold it is", p.find_child("FieldHud", true, false)._air.text == Climate.words(kit.air_here()), p.find_child("FieldHud", true, false)._air.text)
	ok("feet are heard in snow", p.zone.ground_kind(p.player.global_position) == "snow", p.zone.ground_kind(p.player.global_position))
	await _wait(120)
	ok("it begins to tell", kit.chill > 0.005, kit.chill)
	var breath: CPUParticles3D = kit.get_node(^"Breath")
	ok("breath shows", breath._cold > 0.5, breath._cold)
	# A fire, and what can be sewn beside it.
	var fire := Campfire.new()
	fire.setup(991, 0)
	p.add_child(fire)
	fire.global_position = p.player.global_position + Vector3(1.8, 0, 0)
	kit.body.chill = 0.8
	p.wildlife.pelts.clear()
	p.wildlife.raw_meat = 0
	p.wildlife.pelts.assign({"rabbit_pelt": 1, "wolf_pelt": 9, "infected_pelt": 5, "bear_pelt": 1})
	await _wait(30)
	ok("the fire is felt", kit._around.fire == 1.0)
	ok("and offers to sew", kit.can_sew() and kit.takes_key(), kit.hint_words())
	kit.use_field()
	ok("gloves take the cheapest pelts", kit.lining == 1 and p.wildlife.pelts["rabbit_pelt"] == 0 and p.wildlife.pelts["wolf_pelt"] == 8, p.wildlife.pelts)
	kit.use_field()
	kit.use_field()
	ok("a coat may take the bear, and nobody wears the infected", kit.lining == 3 and p.wildlife.pelts["infected_pelt"] == 5, [kit.lining, p.wildlife.pelts])
	ok("then there is nothing left to sew", not kit.can_sew() and not kit.sew())
	var room: int = p.logistics.pack.capacity
	p.wildlife.pelts["deer_hide"] = 4
	p.wildlife.pelts["elk_hide"] = 4
	ok("hides make soft boots", kit.can_sew() and "hide boots" in kit.sew_words() + kit.hint_words() and kit.sew() and kit.leather == 1 and SkillTrees.soft_steps < 1.0, kit.hint_words())
	ok("and then a pack with more room", kit.sew() and kit.leather == 2 and p.wildlife.pelts["deer_hide"] == 0 and p.wildlife.pelts["elk_hide"] == 0, p.wildlife.pelts)
	p.skill_trees._apply_pack()
	ok("which the backpack has", p.logistics.pack.capacity == room + 2, [room, p.logistics.pack.capacity])
	p.wildlife.raw_meat = 4
	var dried: int = kit.satchel.count("spiced_jerky")
	ok("meat can be smoked there", "Smoke" in kit.hint_words() and kit.use_field() and p.wildlife.raw_meat == 1 and kit.satchel.count("spiced_jerky") == dried + 2 and not kit.can_smoke(), kit.hint_words())
	var kept: Dictionary = kit.pack_state()
	kit.leather = 0
	kit.load_state(kept)
	ok("and what was sewn is kept", kit.leather == 2 and kit.lining == 3, [kit.leather, kit.lining])
	kit.leather = 0
	p.wildlife.raw_meat = 0
	await _wait(240)
	ok("chill leaves by a fire", kit.chill < 0.6, kit.chill)
	fire.queue_free()
	kit.lining = 0
	# The seat of a truck, and a drain.
	var truck: Node3D = p.buggies.values().filter(func(each: Node3D) -> bool: return each.vehicle_class == "pickup_truck")[0]
	ok("a cab is one of those that keep warm", kit.CABS.has(truck.vehicle_class))
	# The infected.
	var stiff := Climate.stiffness(p.player.global_position)
	ok("the infected stiffen in hard frost", stiff > 0.1 and stiff <= 1.0, stiff)
	Climate.hold(1.4)
	ok("and not in summer", Climate.stiffness(p.player.global_position) == 0.0)
	p.zone.atmosphere.time_of_day = 14.0
	p.zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	p.zone.atmosphere.snap()
	await _stand(&"airfield", Vector2(20, 50))
	ok("a summer noon at the airfield is hot", kit.air_here() > 38.0, kit.air_here())
	kit.body.heat = 0.0
	await _wait(240)
	ok("and is felt", kit.body.heat > 0.02 and kit.body.thirst() > 1.0, kit.body.heat)
	News._queue.clear()
	var told: Array[String] = []
	Climate.hold(2.1)
	await _wait(140)
	for said: Dictionary in News._queue:
		told.append(said["title"])
	var news: Node = p.find_child("WorldNews", true, false)
	ok("the next season is news", "Autumn is here" in told or news and news.spoken.any(func(line: String) -> bool: return line.contains("Autumn")), [told, news.spoken if news else []])
	Climate.release()
	print("%s  qa_seasons_world  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _stand(place: StringName, off: Vector2) -> void:
	var pad: Dictionary = p.zone.field.poi(place)
	var at := Vector2(pad["x"], pad["z"]) + off
	p.player.global_position = p.zone.to_global(Vector3(at.x, Places.height_at(at.x, at.y) + 0.3, at.y))
	p.player.velocity = Vector3.ZERO
	await _wait(5)
	p.zone.load_solid()
	p.zone.atmosphere.snap()
	await _wait(40)


func _wait(frames: int) -> void:
	for i in frames:
		p.player.health = 100.0
		await get_tree().physics_frame
