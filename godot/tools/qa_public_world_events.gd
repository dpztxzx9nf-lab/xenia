extends Node
## Public world events and the night risk multiplier.
## godot --headless --path godot res://tools/qa_public_world_events.tscn -- --no-signin

const Events := preload("res://scripts/world_gen/public_world_events.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const LiveZone := preload("res://scripts/world_gen/live_zone.gd")

var fails := 0
var events
var zone: Node3D


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func _ready() -> void:
	_clock_and_night()
	await _spawn_cycle()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _clock_and_night() -> void:
	ok("the slot is eight to ten minutes", Events.SLOT_SECONDS >= 480.0 and Events.SLOT_SECONDS <= 600.0, Events.SLOT_SECONDS)
	var clock := 5400.0
	var slot := Events.slot_of(clock)
	ok("the same clock picks the same slot", Events.slot_of(clock) == slot and Events.slot_of(clock + 1.0) == slot)
	ok("the next slot is a new event", Events.slot_of(clock + Events.SLOT_SECONDS) == slot + 1)
	var kinds := {}
	for i in 3:
		kinds[Events.kind_of_slot(slot + i)] = true
	ok("three slots cover crash, drop and blackout", kinds.size() == 3 and not kinds.has(Events.Kind.NONE), kinds.keys())
	var a := Events.site_of_slot(slot, Events.kind_of_slot(slot))
	var b := Events.site_of_slot(slot, Events.kind_of_slot(slot))
	ok("the same slot lands on the same site", a.is_equal_approx(b), a)
	Events.refresh_night_from_hour(12.0)
	ok("daytime keeps the night bonus at 1.0", is_equal_approx(Events.get_night_loot_bonus(), 1.0) and is_equal_approx(Events.night_multiplier(), 1.0))
	ok("daytime kill score stays 1", Events.score_for(1) == 1)
	Events.refresh_night_from_hour(22.0)
	ok("night raises the bonus to 2.0", is_equal_approx(Events.get_night_loot_bonus(), 2.0) and is_equal_approx(Events.night_multiplier_at(22.0), 2.0))
	ok("night doubles kill score", Events.score_for(1) == 2)
	ok("sunset starts the night bonus", Events.is_night_hour(18.2) and not Events.is_night_hour(12.0) and not Events.is_night_hour(7.0))
	Events.refresh_night_from_hour(9.0)
	ok("morning resets the bonus to 1.0", is_equal_approx(Events.get_night_loot_bonus(), 1.0))


func _spawn_cycle() -> void:
	zone = LiveZone.new()
	zone.name = "Zone"
	add_child(zone)
	zone.build(true)
	events = Events.new()
	events.setup(zone, null, null, true)
	add_child(events)
	await get_tree().process_frame
	for what in [Events.Kind.CRASH_SITE, Events.Kind.NIGHT_DROP, Events.Kind.BLACKOUT]:
		await _check_kind(what)
	zone.atmosphere.set_time_of_day(22.0)
	events.forced = false
	events.tick(0.016)
	ok("a live world at night turns the multiplier on", is_equal_approx(Events.night_multiplier(), 2.0), zone.atmosphere.time_of_day)
	zone.atmosphere.set_time_of_day(11.0)
	events.tick(0.016)
	ok("and midday turns it back to 1.0", is_equal_approx(Events.night_multiplier(), 1.0), zone.atmosphere.time_of_day)


func _check_kind(what: int) -> void:
	events.expire()
	var at := Events.site_of_slot(what, what)
	events.force(what, at, 30.0)
	await get_tree().process_frame
	var ground := Places.height_at(events.site.x, events.site.z)
	ok("%s spawns live" % Events.TITLES[what], events.live() and events.kind == what, events.kind)
	ok("%s sits on the terrain" % Events.TITLES[what], is_finite(events.site.y) and absf(events.site.y - ground) < 0.2 and events.site.y > -1.0, [events.site, ground])
	ok("%s lights its beacon" % Events.TITLES[what], events.beacon_lit() and events.map_spot().is_finite(), events.map_spot())
	ok("%s keeps a pack on the site" % Events.TITLES[what], events.pack_row()["count"] > 0 and events.pack_row()["at"].is_equal_approx(events.site), events.pack_row())
	if what == Events.Kind.NIGHT_DROP:
		events.expire()
		ok("%s cleanup after expiry" % Events.TITLES[what], not events.live() and events.kind == Events.Kind.NONE and events._stage.get_child_count() == 0 and not events.map_spot().is_finite())
	else:
		events.complete()
		ok("%s cleanup after completion" % Events.TITLES[what], not events.live() and not events.beacon_lit() and events._stage.get_child_count() == 0 and not events.map_spot().is_finite())
	await get_tree().process_frame
