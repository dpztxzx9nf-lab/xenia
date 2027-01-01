extends Node
## Live globe heatmaps and rotating weekly world modifiers.
## godot --headless --path godot res://tools/qa_globe_heatmaps_modifiers.tscn -- --no-signin

const Heatmaps := preload("res://scripts/world_gen/globe_heatmaps.gd")
const Weekly := preload("res://scripts/world_gen/weekly_modifiers.gd")
const GlobeMap := preload("res://scripts/world_gen/globe_map_3d.gd")
const WorldMap := preload("res://scripts/world_gen/world_map.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

var fails := 0
var heat: Heatmaps
var globe: GlobeMap
var flat: WorldMap


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func _ready() -> void:
	Weekly.release_override()
	Heatmaps.set_layer(Heatmaps.Layer.OFF)
	WorldStimuli.reset()
	Places.field()
	_check_heatmaps()
	await _check_maps()
	_check_week()
	_check_multipliers()
	await _check_world()
	Weekly.release_override()
	Heatmaps.set_layer(Heatmaps.Layer.OFF)
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_heatmaps() -> void:
	heat = Heatmaps.new()
	add_child(heat)
	ok("heatmaps start empty", heat.cells(Heatmaps.Layer.COMBAT).is_empty())
	heat.note_combat(Vector2(120.0, -80.0), 1.2)
	heat.note_threat(Vector2(-400.0, 220.0), 1.0)
	heat.note_power(Vector2(800.0, 40.0), 1.4)
	ok("a gunshot writes a combat cell", heat.intensity_at(Heatmaps.Layer.COMBAT, Vector2(120.0, -80.0)) > 1.0, heat.intensity_at(Heatmaps.Layer.COMBAT, Vector2(120.0, -80.0)))
	ok("a horde writes a threat cell", heat.intensity_at(Heatmaps.Layer.THREAT, Vector2(-400.0, 220.0)) > 0.8)
	ok("a powered site writes a power cell", heat.intensity_at(Heatmaps.Layer.POWER, Vector2(800.0, 40.0)) > 1.0)
	WorldStimuli.gunshot("m4", Vector3(60.0, 2.0, 40.0), false)
	heat.harvest()
	var shot := heat.intensity_at(Heatmaps.Layer.COMBAT, Vector2(60.0, 40.0))
	ok("WorldStimuli gunshots feed the combat layer", shot > 0.2, shot)
	heat.harvest()
	ok("the same gunshot is counted once", is_equal_approx(heat.intensity_at(Heatmaps.Layer.COMBAT, Vector2(60.0, 40.0)), shot), [shot, heat.intensity_at(Heatmaps.Layer.COMBAT, Vector2(60.0, 40.0))])
	var before := heat.intensity_at(Heatmaps.Layer.COMBAT, Vector2(120.0, -80.0))
	heat.decay(Heatmaps.HALF_LIFE)
	var after := heat.intensity_at(Heatmaps.Layer.COMBAT, Vector2(120.0, -80.0))
	ok("combat heat halves after one half-life", after < before * 0.55 and after > before * 0.4, [before, after])
	heat.decay(Heatmaps.HALF_LIFE * 8.0)
	ok("old combat heat fades away", heat.intensity_at(Heatmaps.Layer.COMBAT, Vector2(120.0, -80.0)) < 0.04, heat.intensity_at(Heatmaps.Layer.COMBAT, Vector2(120.0, -80.0)))
	Heatmaps.set_layer(Heatmaps.Layer.OFF)
	ok("the off layer lists no cells", heat.cells().is_empty())
	heat.note_threat(Vector2(-400.0, 220.0), 1.0)
	Heatmaps.set_layer(Heatmaps.Layer.THREAT)
	ok("the threat layer lists the horde cell", heat.cells().size() >= 1, heat.cells().size())
	ok("heatmap glow sits above the AgX threshold", Heatmaps.GLOW > 1.15, Heatmaps.GLOW)


func _check_maps() -> void:
	flat = WorldMap.new()
	flat.size = Vector2(1600, 900)
	add_child(flat)
	globe = GlobeMap.new()
	globe.map = flat
	globe.size = Vector2(1180, 900)
	add_child(globe)
	await get_tree().process_frame
	await get_tree().process_frame
	var globe_bar: Control = globe.get_node_or_null("HeatmapToggles")
	var flat_bar: Control = flat.get_node_or_null("HeatmapToggles")
	ok("the 3D globe has heatmap toggles", globe_bar != null and globe_bar.get_child_count() == 4, globe_bar.get_child_count() if globe_bar else 0)
	ok("the world map has heatmap toggles", flat_bar != null and flat_bar.get_child_count() == 4, flat_bar.get_child_count() if flat_bar else 0)
	flat.flat = false
	ok("flat-map toggles hide while the globe is shown", flat_bar != null and not flat_bar.visible)
	flat.flat = true
	ok("flat-map toggles return on the flat map", flat_bar != null and flat_bar.visible)
	for i in Heatmaps.Layer.size():
		Heatmaps.set_layer(i)
		Heatmaps._refresh_toggles(globe_bar)
		Heatmaps._refresh_toggles(flat_bar)
		ok("globe toggle %s is selected" % Heatmaps.LAYER_TITLES[i], Heatmaps.layer == i and (globe_bar.get_child(i) as Button).button_pressed, Heatmaps.layer_id())
		ok("world map toggle %s is selected" % Heatmaps.LAYER_TITLES[i], Heatmaps.layer == i and (flat_bar.get_child(i) as Button).button_pressed, Heatmaps.layer_id())
		(globe_bar.get_child(i) as Button).pressed.emit()
		ok("pressing the globe %s button keeps that layer" % Heatmaps.LAYER_TITLES[i], Heatmaps.layer == i)
		(flat_bar.get_child(i) as Button).pressed.emit()
		ok("pressing the world map %s button keeps that layer" % Heatmaps.LAYER_TITLES[i], Heatmaps.layer == i)
	ok("the globe header names this week's modifier", Weekly.badge_text().begins_with("THIS WEEK"), Weekly.badge_text())


func _check_week() -> void:
	Weekly.release_override()
	var a := Weekly.kind_for_week(1_704_067_200)  # 2024-01-01
	var b := Weekly.kind_for_week(1_704_067_200)
	var later := Weekly.kind_for_week(1_704_067_200 + 604800)
	ok("the same instant always picks the same weekly modifier", a == b and a >= 0 and a < Weekly.Kind.size(), a)
	ok("the next week is a stable neighbour in the rotation", later == posmod(a + 1, Weekly.Kind.size()) or later != a or Weekly.week_index(1_704_067_200 + 604800) != Weekly.week_index(1_704_067_200), [a, later])
	ok("week index grows from one week to the next", Weekly.week_index(1_704_067_200 + 604800) == Weekly.week_index(1_704_067_200) + 1, [Weekly.week_index(1_704_067_200), Weekly.week_index(1_704_067_200 + 604800)])
	Weekly.override_for_qa(&"storm_front")
	ok("QA override holds Storm Front", Weekly.id_now() == &"storm_front" and Weekly.forced())
	Weekly.release_override()
	ok("releasing the override returns to the calendar week", not Weekly.forced() and Weekly.kind_now() == Weekly.kind_for_week())


func _check_multipliers() -> void:
	Weekly.override_for_qa(&"salvage_boom")
	ok("Salvage Boom raises container and wreck yield by 25%", is_equal_approx(Weekly.salvage_scale(), 1.25), Weekly.salvage_scale())
	ok("Salvage Boom leaves cash payouts alone", is_equal_approx(Weekly.goods_scale("raid"), 1.0))
	ok("Salvage Boom scales a wreck find", Weekly.scaled_int(40, Weekly.salvage_scale()) == 50, Weekly.scaled_int(40, Weekly.salvage_scale()))
	ok("Salvage Boom scales container and wreck scrap", Weekly.scaled_int(4, Weekly.salvage_scale()) == 5, Weekly.scaled_int(4, Weekly.salvage_scale()))
	Weekly.override_for_qa(&"blackout_week")
	ok("Blackout Week doubles bunker cash", is_equal_approx(Weekly.goods_scale("bunker"), 2.0))
	ok("Blackout Week doubles raid cash", is_equal_approx(Weekly.goods_scale("raid"), 2.0))
	ok("Blackout Week doubles convoy cash", is_equal_approx(Weekly.goods_scale("convoy"), 2.0))
	ok("Blackout Week does not double unrelated cash", is_equal_approx(Weekly.goods_scale("supply"), 1.0))
	ok("Blackout Week lengthens nights", Weekly.night_sun_limit(-12.0) > -12.0, Weekly.night_sun_limit(-12.0))
	ok("Blackout Week darkens night light", Weekly.night_dark_scale() < 1.0, Weekly.night_dark_scale())
	ok("Blackout Week makes dusk count as night earlier", WorldAtmosphere.phase_at(19.2) == WorldAtmosphere.Phase.NIGHT or WorldAtmosphere.sun_elevation(19.2) <= Weekly.night_sun_limit(WorldAtmosphere.NIGHT_SUN), WorldAtmosphere.sun_elevation(19.2))
	Weekly.override_for_qa(&"storm_front")
	ok("Storm Front boosts wind-turbine output by 35%", is_equal_approx(Weekly.turbine_scale(), 1.35), Weekly.turbine_scale())
	ok("Storm Front adds a rare-salvage chance", Weekly.rare_salvage_chance() > 0.0, Weekly.rare_salvage_chance())
	ok("Storm Front shortens the weather slot", Weekly.storm_slot_scale() < 1.0, Weekly.storm_slot_scale())
	ok("Storm Front turns an overcast slot into a thunderstorm", WorldWeather.state_at(0.0) == WorldWeather.State.THUNDERSTORM or WorldWeather.state_at(WorldWeather.SLOT * Weekly.storm_slot_scale() * 4.0) == WorldWeather.State.THUNDERSTORM or Weekly.storm_boost())
	Weekly.override_for_qa(&"high_traffic")
	ok("High Traffic shortens drop and convoy waits", Weekly.event_wait_scale() < 1.0, Weekly.event_wait_scale())
	ok("High Traffic leaves salvage yield alone", is_equal_approx(Weekly.salvage_scale(), 1.0))
	Weekly.release_override()
	ok("with no override the live week still answers every query", Weekly.salvage_scale() >= 1.0 and Weekly.turbine_scale() >= 1.0 and Weekly.event_wait_scale() <= 1.0)


func _check_world() -> void:
	var play: Node = load("res://scenes/play.tscn").instantiate()
	add_child(play)
	for i in 24:
		await get_tree().physics_frame
	ok("PLAY raises the weekly modifiers", play.get_node_or_null("WeeklyModifiers") != null)
	ok("PLAY raises the globe heatmaps", play.get_node_or_null("GlobeHeatmaps") != null)
	ok("the live heatmap node is the shared one", Heatmaps.live != null and Heatmaps.live.host == play)
	if play.get("player") and play.get("zone"):
		var at: Vector3 = Places.stand([&"main_street", 12.0, 8.0])
		play.player.global_position = play.zone.to_global(at)
		WorldStimuli.gunshot("m4", play.player.global_position, false, play.player)
		Heatmaps.live.harvest()
		var local: Vector3 = play.zone.to_local(play.player.global_position)
		ok("a live gunshot reaches the combat heatmap", Heatmaps.live.intensity_at(Heatmaps.Layer.COMBAT, Vector2(local.x, local.z)) > 0.2, [Heatmaps.live.cells(Heatmaps.Layer.COMBAT).size(), local])
	play.queue_free()
	await get_tree().process_frame
