extends Node
## POI extraction beacons: placement, [E] airlift, stimuli, countdown, zone hold/abort, night bonus.
## godot --headless --path godot res://tools/qa_extract_beacons.tscn -- --no-signin

const Facing := preload("res://tools/qa_look.gd")
const Beacons := preload("res://scripts/world_gen/poi_extract_beacons.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Events := preload("res://scripts/world_gen/public_world_events.gd")
const MeshKit := preload("res://scripts/world_gen/poi_extract_mesh.gd")
const WorldGrade := preload("res://scripts/world_grade.gd")

var fails := 0
var p


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func tap() -> void:
	Input.action_press("interact")
	await ticks(2)
	Input.action_release("interact")
	await ticks(2)


func _ready() -> void:
	_rules()
	await _solo()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _rules() -> void:
	WorldStimuli.reset()
	Events.refresh_night_from_hour(12.0)
	var lifts := Beacons.new()
	lifts.boot_rules()
	ok("eleven extraction beacons are planned", lifts.site_count() == 11 and Beacons.SITES.size() == 11)
	ok("Town Plaza, Mountain Lodge, Red Mesa, Industrial Yard and Kelp Bay are the sites",
		lifts.rows[0]["name"] == "Town Plaza" and lifts.rows[1]["name"] == "Mountain Lodge"
		and lifts.rows[2]["name"] == "Red Mesa Airfield" and lifts.rows[3]["name"] == "Industrial Yard"
		and lifts.rows[4]["name"] == "Kelp Bay Harbor")
	for i in 5:
		ok("%s beacon sits on the ground" % lifts.rows[i]["name"], lifts.grounded(i), lifts.beacon_at(i))
		ok("%s starts idle" % lifts.rows[i]["name"], lifts.phase_of(i) == Beacons.Phase.IDLE)
	ok("the hold is 45 to 60 seconds", Beacons.HOLD >= 45.0 and Beacons.HOLD <= 60.0, Beacons.HOLD)
	ok("LED emission sits above the AgX glow threshold", MeshKit.LED_GLOW > WorldGrade.GLOW_FROM, MeshKit.LED_GLOW)
	ok("day extraction XP is the base award", lifts.survival_xp(1.0) == Beacons.XP_BASE, lifts.survival_xp(1.0))
	Events.refresh_night_from_hour(22.0)
	ok("night risk doubles extraction XP", lifts.survival_xp() == Beacons.XP_BASE * 2, [lifts.survival_xp(), Events.get_night_loot_bonus()])
	ok("night rarity bonus can beat a daytime roll floor", lifts.rarity_bonus(true, 2.0) >= 0)
	var packed := lifts.pack()
	ok("idle state packs and unpacks", Beacons.unpack(packed).size() == 11 and Beacons.unpack(packed)[0]["phase"] == Beacons.Phase.IDLE)
	ok("a far call is refused", not lifts.start(2, lifts.beacon_at(2) + Vector3(20, 0, 0)))
	ok("standing at Red Mesa calls the airlift", lifts.start(2, lifts.beacon_at(2)) and lifts.active(2), lifts.left_of(2))
	ok("activation emits a WorldStimuli pulse", lifts.last_stimuli > 0 and WorldStimuli.count() > 0, [lifts.last_stimuli, WorldStimuli.count()])
	ok("the live beacon shows on the map", lifts.map_spots().size() == 1, lifts.map_spots())
	lifts.hold_seconds = 1.2
	lifts.rows[2]["left"] = 1.2
	lifts.rows[2]["held"] = 1.2
	var bodies: Array = [lifts.beacon_at(2)]
	lifts.tick(0.4, bodies)
	ok("the countdown runs while someone holds the zone", lifts.active(2) and lifts.left_of(2) < 1.2, lifts.left_of(2))
	lifts.tick(0.4, [])
	ok("leaving the zone pauses the countdown", lifts.phase_of(2) == Beacons.Phase.PAUSED and lifts.left_of(2) > 0.3, [lifts.phase_of(2), lifts.left_of(2)])
	lifts.abort_out = 0.5
	lifts.tick(0.6, [])
	ok("staying out aborts the airlift", lifts.phase_of(2) == Beacons.Phase.IDLE and lifts.aborted == 1, lifts.phase_of(2))
	ok("an aborted beacon can be called again", lifts.start(2, lifts.beacon_at(2)))
	lifts.rows[2]["left"] = 0.2
	lifts.tick(0.3, bodies)
	ok("holding the zone completes the extract", lifts.completed == 1 and lifts.phase_of(2) == Beacons.Phase.COOL, [lifts.completed, lifts.phase_of(2)])
	lifts.tick(0.0, bodies)
	ok("completion records the night-scaled bonus", int(lifts.last_bonus.get("xp", 0)) == Beacons.XP_BASE * 2, lifts.last_bonus)
	ok("the beacon cools down after a successful airlift", lifts.phase_of(2) == Beacons.Phase.COOL and float(lifts.rows[2]["cool"]) > 0.0)
	var roundtrip := Beacons.unpack(lifts.pack())
	ok("cooldown state round-trips", roundtrip[2]["phase"] == Beacons.Phase.COOL and roundtrip[2]["cool"] > 0.0, roundtrip[2])
	lifts.free()
	WorldStimuli.reset()
	Events.refresh_night_from_hour(9.0)


func _solo() -> void:
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(40)
	ok("PLAY raises the eleven extraction beacons", p.extract_beacons != null and p.extract_beacons.views.size() == 11, p.extract_beacons.views.size() if p.extract_beacons else 0)
	for i in 5:
		var at: Vector3 = p.extract_beacons.beacon_at(i)
		p._open_ground(at + Vector3.UP * 0.12)
		await ticks(4)
		var view: Node3D = p.extract_beacons.views[i]
		var gap := absf(view.global_position.y - p.zone.to_global(at).y)
		ok("%s beacon is grounded in PLAY" % p.extract_beacons.rows[i]["name"], gap < 0.12 and p.extract_beacons.grounded(i), [view.global_position, gap])
		ok("%s LEDs glow above 1.15" % p.extract_beacons.rows[i]["name"], p.extract_beacons.led_energy(i) > 1.15, p.extract_beacons.led_energy(i))
	p.extract_beacons.hold_seconds = 1.4
	p.extract_beacons.abort_out = 0.6
	p.extract_beacons.cooldown = 2.0
	var air: Vector3 = p.extract_beacons.beacon_at(2)
	p.player.global_position = p._open_ground(air + Vector3(0.4, 0.12, 0.2))
	p.player.velocity = Vector3.ZERO
	await ticks(8)
	await Facing.about(p, "Call Airlift")
	ok("walking up shows Call Airlift", "Call Airlift" in p._prompt.text, p._prompt.text)
	await tap()
	await ticks(4)
	ok("[E] starts the Red Mesa extraction", p.extract_beacons.active(2), p.extract_beacons.left_of(2))
	ok("the HUD shows the extraction timer", p.extract_beacons.hud != null and p.extract_beacons.hud.showing() and p.extract_beacons.hud.timer_text() != "", p.extract_beacons.hud.timer_text() if p.extract_beacons.hud else "")
	ok("activation still has a live stimuli pulse", WorldStimuli.count() > 0, WorldStimuli.count())
	ok("the compass and maps can read the live beacon", p.extract_beacons.map_spots().size() == 1 and p.field_hud.extracts.size() == 1, p.field_hud.extracts)
	p.player.global_position = p._open_ground(air + Vector3(18.0, 0.12, 0.0))
	p.player.velocity = Vector3.ZERO
	await ticks(10)
	ok("leaving the zone pauses with HUD feedback", p.extract_beacons.phase_of(2) == Beacons.Phase.PAUSED and "RETURN" in p.extract_beacons.hud.note_text(), p.extract_beacons.hud.note_text() if p.extract_beacons.hud else "")
	p.player.global_position = p._open_ground(air + Vector3(0.3, 0.12, 0.2))
	await ticks(8)
	ok("returning to the zone resumes the hold", p.extract_beacons.phase_of(2) == Beacons.Phase.LIVE, p.extract_beacons.phase_of(2))
	p.extract_beacons.rows[2]["left"] = 0.15
	await ticks(12)
	ok("staying through the timer completes extraction", p.extract_beacons.completed >= 1 and p.extract_beacons.phase_of(2) == Beacons.Phase.COOL, [p.extract_beacons.completed, p.extract_beacons.phase_of(2)])
	ok("the airlift banner confirms the extract", p.extract_beacons.hud != null and "AIRLIFT COMPLETE" in p.extract_beacons.hud.banner_text(), p.extract_beacons.hud.banner_text() if p.extract_beacons.hud else "")
	ok("completion paid extraction XP", int(p.extract_beacons.last_bonus.get("xp", 0)) >= Beacons.XP_BASE, p.extract_beacons.last_bonus)
	remove_child(p)
	p.queue_free()
	await ticks(3)
