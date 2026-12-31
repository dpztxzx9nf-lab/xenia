extends Node
## A storm over frozen land in the live open world: what is seen, felt and heard in it, and that the
## same storm is rain and lightning where it does not freeze.
## godot --headless --path godot res://tools/qa_blizzard.tscn -- --no-signin

const Places := preload("res://scripts/world_gen/live_places.gd")
const Campfire := preload("res://scripts/world_gen/placeable_campfire.gd")
const News := preload("res://scripts/world_gen/world_news.gd")
const State := WorldWeather.State

var fails := 0
var p: Node3D


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func _ready() -> void:
	_plain_numbers()
	Career.use_qa_account("qa_blizzard")
	Climate.hold(3.4)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(12)
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	if is_instance_valid(p.first_steps):
		p.first_steps.queue_free()
	var air: WorldAtmosphere = p.zone.atmosphere
	var climate := air.climate
	var kit: Node = p.survival
	air.paused = true
	air.time_of_day = 11.0
	climate.force_state(State.CLEAR, 0.0)
	air.snap()
	kit.played = kit.EASY_FOR
	await _stand(&"main_street", Vector2(-30, 110))
	var part := RegionalWeather.Part
	_settles(air)
	ok("a clear winter day is no blizzard", climate.blizzard_intensity == 0.0 and air.weather.part(part.HAZE_END) > 2000.0)
	kit.body.chill = 0.0
	await _wait(300)
	var mild: float = kit.body.feels(kit._around, 0.0)
	climate.force_state(State.THUNDERSTORM, 0.0)
	air.snap()
	await _wait(60)
	ok("a winter storm in town is a blizzard", climate.blizzard_intensity > 0.95, climate.blizzard_intensity)
	ok("nobody sees far in it", air.weather.part(part.HAZE_END) < 70.0, air.weather.part(part.HAZE_END))
	ok("it blows hard", air.weather.wind().length() > 20.0, air.weather.wind().length())
	ok("snow falls and no rain", air.weather.part(part.SNOW) > 0.95 and climate.rain_intensity < 0.05, [air.weather.part(part.SNOW), climate.rain_intensity])
	var bites: float = kit.body.feels(kit._around, 0.0)
	ok("the wind makes it feel far colder", bites < mild - 8.0 and bites < -12.0, [mild, bites])
	await _wait(1800)
	var cold: float = kit.body.chill
	ok("half a minute of it tells", cold > 0.06, cold)
	var seen := climate.strikes
	await _wait(900)
	ok("there is no lightning in it", climate.strikes == seen and get_tree().root.find_children("*", "LightningStrike", true, false).is_empty())
	ok("and no storm hazard beside it", p.get_node(^"StormHazards").target_state == StormHazardManager.State.CLEAR)
	ok("the infected see less in it", Climate.sight_left(p.player.global_position) < 0.5, Climate.sight_left(p.player.global_position))
	ok("a shot does not carry as far", WorldStimuli.shot_scale() < 0.7, WorldStimuli.shot_scale())
	ok("what grazes lies down", p.wildlife.resting_hour() and p.wildlife.snowed_in())
	# Against it, and with it.
	var blow := RegionalWeather.WIND_WAY.normalized()
	p.player.velocity = -blow * 4.0
	var against: float = kit._against_wind()
	p.player.velocity = blow * 4.0
	var along: float = kit._against_wind()
	ok("it is slow going against the wind", against < 0.82 and along > 0.93, [against, along])
	p.player.velocity = Vector3.ZERO
	# A roof.
	var open_air: float = kit.body.feels(kit._around, 0.0)
	kit.forced_shelter = 1
	kit._look_around()
	ok("any roof keeps the worst of it off", kit.body.feels(kit._around, 0.0) > open_air + 14.0, [open_air, kit.body.feels(kit._around, 0.0)])
	ok("and out of the wind the going is as ever", kit._against_wind() == 1.0)
	var fire := Campfire.new()
	fire.setup(992, 0)
	p.add_child(fire)
	fire.global_position = p.player.global_position + Vector3(1.8, 0, 0)
	kit._look_around()
	ok("a fire under a roof is as warm as ever", kit._around.fire == 1.0)
	kit.forced_shelter = 0
	kit._look_around()
	ok("out in the storm most of it blows away", kit._around.fire < 0.5 and kit._around.fire > 0.3, kit._around.fire)
	fire.queue_free()
	kit.forced_shelter = -1
	# The harbor, where the same storm is rain.
	Climate.hold(0.4)
	air.snap()
	await _wait(150)
	ok("in spring the same storm is rain", climate.blizzard_intensity < 0.05 and climate.rain_intensity > 0.9, [climate.blizzard_intensity, climate.rain_intensity])
	ok("with lightning of its own", p.get_node(^"StormHazards").target_state == StormHazardManager.State.EXTREME_STORM)
	climate.force_state(State.CLEAR, 0.0)
	air.snap()
	await _wait(150)
	ok("which goes when the storm goes", p.get_node(^"StormHazards").target_state == StormHazardManager.State.CLEAR)
	await _warnings(air)
	print("RESULT %d failed" % fails)
	get_tree().quit(fails)


## What comes from the clock alone.
func _plain_numbers() -> void:
	var slot := WorldWeather.SLOT * WeeklyModifiers.storm_slot_scale()
	var from := 0.0
	while WorldWeather.state_at(from) == State.THUNDERSTORM:
		from += slot
	var left := WorldWeather.storm_in(from + 1.0)
	ok("the next storm is known", is_finite(left) and WorldWeather.state_at(from + 1.0 + left + 0.5) == State.THUNDERSTORM and WorldWeather.state_at(from + 1.0 + left - 0.5) != State.THUNDERSTORM, left)
	ok("and is there when it is there", WorldWeather.storm_in(from + 1.0 + left + 5.0) == 0.0)


# Down by the sea snow lies only after a blizzard, and not for long.
func _settles(air: WorldAtmosphere) -> void:
	var was := air._spell_seconds
	var cove: Dictionary = p.zone.field.poi(&"gull_cove")
	var lies := func(slots: float) -> float:
		air._spell_seconds = slots * WorldWeather.SLOT * WeeklyModifiers.storm_slot_scale()
		return Climate.snow_at(cove["x"] + 2.0, cove["z"] - 100.0)
	var before: float = lies.call(5.9)
	var after: float = lies.call(6.99)
	var later: float = lies.call(8.2)
	var gone: float = lies.call(10.0)
	ok("a blizzard leaves snow by the sea", before == 0.0 and after > 0.6, [before, after])
	ok("which melts again", later < after and gone == 0.0, [later, gone])
	Climate.hold(1.4)
	ok("and in summer nothing of it", lies.call(6.99) == 0.0)
	Climate.hold(3.4)
	air._spell_seconds = was


func _warnings(air: WorldAtmosphere) -> void:
	var news: Node = p.survival.find_children("*", "Node", false, false).filter(func(one: Node) -> bool: return one.get_script() == p.survival.StormNews)[0]
	air.climate.release()
	Climate.hold(3.4)
	News._queue.clear()
	var at := air._spell_seconds
	at += WorldWeather.storm_in(at) - 200.0
	if at < air._spell_seconds:
		at += WorldWeather.SLOT * WorldWeather.ROUND.size() * WeeklyModifiers.storm_slot_scale()
	air._spell_seconds = at
	air.snap()
	news._wait = 0.0
	news._process(0.1)
	ok("a blizzard is told of ahead of time", _said("Blizzard coming"), News._queue)
	News._queue.clear()
	news._wait = 0.0
	news._process(0.1)
	ok("once", not _said("Blizzard coming"))
	air.climate.force_state(State.THUNDERSTORM, 0.0)
	air.snap()
	news._wait = 0.0
	news._process(0.1)
	ok("and again when it is here", _said("Blizzard"), News._queue)
	News._queue.clear()
	air.climate.force_state(State.CLEAR, 0.0)
	air.snap()
	news._wait = 0.0
	news._process(0.1)
	ok("and when it is over", _said("The blizzard is over"), News._queue)
	Climate.hold(1.4)
	air.climate.release()
	News._queue.clear()
	news._warned = false
	air._spell_seconds = at
	air.snap()
	news._wait = 0.0
	news._process(0.1)
	ok("nobody is told of one in summer", not _said("Blizzard coming"), News._queue)


func _said(title: String) -> bool:
	return News._queue.any(func(said: Dictionary) -> bool: return said["title"] == title)


func _stand(place: StringName, off: Vector2) -> void:
	var pad: Dictionary = p.zone.field.poi(place)
	var at := Vector2(pad["x"], pad["z"]) + off
	p.player.global_position = p.zone.to_global(Vector3(at.x, Places.height_at(at.x, at.y) + 0.3, at.y))
	p.player.velocity = Vector3.ZERO
	p.zone.terrain.flush_solids()
	p.zone.pois.flush()
	await _wait(60)


func _wait(frames: int) -> void:
	for i in frames:
		p.player.health = 100.0
		await get_tree().physics_frame
