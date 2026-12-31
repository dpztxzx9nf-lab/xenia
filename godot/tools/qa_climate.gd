extends Node
## The seasons and the temperature of the open world as plain numbers.
## godot --headless --path godot res://tools/qa_climate.tscn -- --no-signin

const Places := preload("res://scripts/world_gen/live_places.gd")

var fails := 0


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func _ready() -> void:
	var field := Places.field()
	var spots := {"town": &"main_street", "mine": &"cinder_ridge", "lookout": &"fire_lookout", "desert": &"airfield", "harbor": &"kelp_bay_port"}
	var at := {}
	for name: String in spots:
		var pad := field.poi(spots[name])
		at[name] = [field.biome_weights(pad["x"], pad["z"]), field.height_at(pad["x"], pad["z"])]
		var line := "%-8s %4d m " % [name, at[name][1]]
		for s in 4:
			var now := Climate.shares(s + 0.4)
			line += "  %s %3d to %3d, snow %.1f" % [Climate.NAMES[s], Climate.reckon(at[name][0], at[name][1], 3.0, now), Climate.reckon(at[name][0], at[name][1], 15.0, now), Climate.snow_from(at[name][0], at[name][1], now)]
		print(line)
	var warm := func(name: String, year: float, hour: float) -> float: return Climate.reckon(at[name][0], at[name][1], hour, Climate.shares(year))
	ok("a spring morning in town needs no fire", warm.call("town", 0.4, 9.0) > 8.0)
	ok("winter freezes the town and buries the mountains", warm.call("town", 3.4, 15.0) < 2.0 and warm.call("lookout", 3.4, 3.0) < -20.0)
	ok("the desert burns by day in summer, and is cold on winter nights", warm.call("desert", 1.4, 15.0) > 40.0 and warm.call("desert", 3.4, 3.0) < 4.0)
	ok("the coast is the mildest place in winter", warm.call("harbor", 3.4, 3.0) > warm.call("town", 3.4, 3.0) + 3.0)
	var biggest := 0.0
	var last := Climate.shares(0.0)
	for i in range(1, 401):
		var next := Climate.shares(fposmod(i * 0.01, 4.0))
		ok("shares add up", is_equal_approx(next.x + next.y + next.z + next.w, 1.0), i) if not is_equal_approx(next.x + next.y + next.z + next.w, 1.0) else null
		biggest = maxf(biggest, (next - last).abs()[(next - last).abs().max_axis_index()])
		last = next
	ok("no season begins with a jump", biggest < 0.08, biggest)
	ok("the same hour tomorrow is the next season", is_equal_approx(fposmod(Climate.year_at(1.8e9 + 86400.0) - Climate.year_at(1.8e9), 4.0), 1.0))
	Climate.hold(3.5)
	ok("a held season holds", Climate.season() == Climate.Season.WINTER and Climate.season_name() == "Winter")
	Climate.release()
	Climate.follow(Time.get_unix_time_from_system() + 40000.0)
	ok("a server's calendar wins", absf(Climate.calendar() - Time.get_unix_time_from_system() - 40000.0) < 2.0)
	Climate.follow("soon")
	Climate.follow(NAN)
	ok("nonsense does not", absf(Climate.calendar() - Time.get_unix_time_from_system() - 40000.0) < 2.0)
	var air := WorldAtmosphere.new()
	add_child(air)
	air.setup(field, true)
	Climate.hold(1.4)
	air.set_time_of_day(15.0)
	air.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	var pad := field.poi(&"main_street")
	var clear := Climate.temperature(pad["x"], pad["z"])
	air.climate.force_state(WorldWeather.State.THUNDERSTORM, 0.0)
	ok("a storm cools a summer day", Climate.temperature(pad["x"], pad["z"]) < clear - 5.0, [clear, Climate.temperature(pad["x"], pad["z"])])
	var from := Time.get_ticks_usec()
	for i in 1000:
		Climate.temperature(i * 3.0, i)
	print("one question takes %.1f us" % ((Time.get_ticks_usec() - from) / 1000.0))
	Climate.release()
	air.queue_free()
	await get_tree().process_frame
	ok("and nothing of it is left", is_equal_approx(Climate.temperature(0, 0), 14.0))
	print("%s  qa_climate  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))
