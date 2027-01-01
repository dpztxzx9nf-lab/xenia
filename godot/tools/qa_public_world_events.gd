extends "res://tools/qa_open_world.gd"
## The events that the whole world is told of, their news, and the night bonus.
## godot --headless --path godot res://tools/qa_public_world_events.tscn -- --no-signin

const Events := preload("res://scripts/world_gen/public_world_events.gd")
const Rules := preload("res://scripts/world_gen/event_rules.gd")
const Hordes := preload("res://scripts/world_gen/hordes/hordes.gd")
const News := preload("res://scripts/world_gen/world_news.gd")
const TopBanners := preload("res://scripts/hud/top_banners.gd")
const Dispatch := preload("res://scripts/radio/dispatch_voice.gd")
const Sale := preload("res://scripts/black_market/flash_sale.gd")
const Drop := preload("res://scripts/world_gen/supply_drops/airborne_drop.gd")
const Catalog := preload("res://scripts/black_market/market_catalog.gd")
const Radio := preload("res://scripts/world_gen/radio_system.gd")
const Ground := preload("res://tools/loot_on_ground.gd")

const DAY := 16  # Slots until the hour and the kind of event are both the same again.

var events: Events


func _ready() -> void:
	Engine.max_fps = 0
	seed(7)
	_clock_and_night()
	_places()
	Career.use_qa_account("qa_public_world_events")
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(28)
	events = p.public_events
	await _news()
	await _drop()
	await _crash()
	await _horde()
	await _sale()
	_early()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


## The first event of this kind, in the light of day.
func slot_with(kind: int) -> int:
	return range(200, 400).filter(func(which: int) -> bool: return Events.kind_of_slot(which) == kind and not Events.is_night_hour(fposmod(which * Events.SLOT_SECONDS + 200.0, Events.DAY) / 120.0)).front()


## As if the world had come to this many seconds into it.
func go_to(kind: int, age: float) -> int:
	var which := slot_with(kind)
	p.zone.atmosphere._seconds = which * Events.SLOT_SECONDS + age
	return which


func _clock_and_night() -> void:
	var clock := 5400.0
	var slot := Events.slot_of(clock)
	ok("the next slot is a new event", Events.slot_of(clock + Events.SLOT_SECONDS) == slot + 1)
	var kinds := {}
	var sites := {}
	var walks := 0
	for which in 260:
		var kind := Events.kind_of_slot(which)
		kinds[kind] = true
		sites[[kind, Events.site_of_slot(which, kind)]] = true
		if kind == Events.Kind.MIGRATION:
			var hour := fposmod(which * Events.SLOT_SECONDS, Events.DAY) / 120.0
			walks += int(hour + 4.5 > 18.5 and hour < 24.0)
	ok("all four come round, and no blackout", kinds.size() == 4 and not kinds.has(Events.Kind.BLACKOUT) and not kinds.has(Events.Kind.NONE), kinds.keys())
	ok("they go everywhere", sites.size() == Events.CRASH_SITES.size() + Events.DROP_SITES.size() + Events.TOWNS.size() + Sale.STALLS.size(), sites.size())
	ok("no horde is sent out in the evening", walks == 0, walks)
	Events.refresh_night_from_hour(12.0)
	ok("daytime keeps the night bonus at 1.0", is_equal_approx(Events.get_night_loot_bonus(), 1.0) and Events.score_for(1) == 1)
	Events.refresh_night_from_hour(22.0)
	ok("night raises it to 2.0", is_equal_approx(Events.get_night_loot_bonus(), 2.0) and Events.score_for(1) == 2)
	ok("sunset starts it", Events.is_night_hour(18.2) and not Events.is_night_hour(12.0) and not Events.is_night_hour(7.0))
	Events.refresh_night_from_hour(9.0)
	ok("morning ends it", is_equal_approx(Events.get_night_loot_bonus(), 1.0))


func _places() -> void:
	var short: Array = []
	for pad in Events.TOWNS:
		var way := Hordes.road_into(pad, Events.LEAD * Hordes.PACE)
		var roads := Places.field().roads
		var gap := Vector2(roads.px[way["i"]], roads.pz[way["i"]]).distance_to(Vector2(Places.field_site(pad).x, Places.field_site(pad).z)) if not way.is_empty() else 0.0
		if gap < 150.0 or gap > 480.0:
			short.append([pad, gap])
	ok("a road leads into every town, from far enough out", short.is_empty(), short)
	var silent: Array = []
	for which in 260:
		var kind := Events.kind_of_slot(which)
		var line: String = {Events.Kind.NIGHT_DROP: "drop_", Events.Kind.MIGRATION: "horde_", Events.Kind.CRASH_SITE: "crash_"}.get(kind, "") + Events.poi_of_slot(which, kind)
		if kind == Events.Kind.FLASH_SALE:
			line = Sale.of(which)["voice"]
		if not Dispatch.CLIPS.has(line):
			silent.append(line)
	ok("the dispatcher has a line for every one of them", silent.is_empty(), silent)
	var steep: Array = []
	for i in Events.CRASH_SITES.size():
		var at := Places.stand(Events.CRASH_SITES[i])
		for part in Events.crates_of(Events.Kind.CRASH_SITE):
			var crate := Events._crate_at(at, Events.Kind.CRASH_SITE, part)
			if absf(crate.y - at.y) > 2.5:
				steep.append([Events.CRASH_SITES[i][0], part, crate.y - at.y])
	ok("the cargo of a wreck lies on level ground", steep.is_empty(), steep)


func _news() -> void:
	var teller: Node = p.get_node(^"WorldNews")
	var at := Places.field_site(&"millbrook")
	News.tell(&"test", {"title": "Raid on your base", "line": "Four minutes out", "at": at, "ends": 90.0, "voice": "raid_horde", "urgent": true})
	teller._busy = 0.0
	await ticks(3)
	ok("what is told is said out loud", "raid_horde" in teller.spoken, teller.spoken)
	ok("and stands under the compass", teller._big.text == "Raid on your base" and teller._left > 0.0, teller._big.text)
	var said: int = teller.spoken.size()
	News.tell(&"test", {"at": at + Vector3(20, 0, 0)})
	teller._busy = 0.0
	News._queue.clear()
	await ticks(3)
	ok("moving it says nothing again", teller.spoken.size() == said, teller.spoken)
	var rows: Array = p._full_map._world.event_rows().filter(func(row: Dictionary) -> bool: return "Raid on your base" in row["word"])
	ok("the map marks it, with its clock", rows.size() == 1 and "1:" in rows[0]["word"] and rows[0]["at"].is_equal_approx(Vector2(at.x + 20.0, at.z)), rows)
	ok("so does the compass", p.field_hud.news.any(func(row: Dictionary) -> bool: return row["title"] == "Raid on your base"))
	ok("and the distress channel", p.radio.scan_alerts().any(func(row: Dictionary) -> bool: return row["title"] == "RAID ON YOUR BASE"))
	News.over(&"test", "Your base held", "They have gone", "raid_held")
	teller._busy = 0.0
	await ticks(3)
	ok("it goes off the map when it is over", not News.knows(&"test") and "raid_held" in teller.spoken, teller.spoken)
	# In the middle of a holdout only the player's own base is worth a word.
	var up := TopBanners._up
	News.tell(&"far", {"title": "Far away", "at": at})
	for i in 3:
		TopBanners._up = 1 << TopBanners.Row.HOLDOUT
		teller._busy = 0.0
		teller._process(0.0)
	ok("news from far away waits for the end of a holdout", "Far away" not in teller.spoken and News.knows(&"far"), teller.spoken)
	News.tell(&"near", {"title": "Your base", "at": at, "urgent": true})
	TopBanners._up = 1 << TopBanners.Row.HOLDOUT
	teller._busy = 0.0
	teller._process(0.0)
	ok("and word of the own base does not", "Your base" in teller.spoken, teller.spoken)
	News.over(&"near", "Your base stands", "They have gone")
	News.tell(&"relief", {"title": "Relief", "at": at, "waits": false})
	for i in 2:
		TopBanners._up = 1 << TopBanners.Row.HOLDOUT
		teller._busy = 0.0
		teller._process(0.0)
	ok("nor how it ended or what comes after, though others wait in front", "Your base stands" in teller.spoken and "Relief" in teller.spoken and "Far away" not in teller.spoken, teller.spoken)
	News.forget(&"relief")
	TopBanners._up = up & ~(1 << TopBanners.Row.HOLDOUT)
	teller._busy = 0.0
	teller._process(0.0)
	ok("then it is told", "Far away" in teller.spoken, teller.spoken)
	News.forget(&"far")
	News.forget(&"near")


func _drop() -> void:
	var which := go_to(Events.Kind.NIGHT_DROP, 1.0)
	await ticks(3)
	ok("a heavy drop is announced ahead of time", events.live() and events.kind == Events.Kind.NIGHT_DROP and News.rows().any(func(row: Dictionary) -> bool: return row["left"] > 110.0), News.rows())
	ok("nothing is there yet", events._drop.phase == Drop.Phase.IDLE)
	ok("nobody can open what is not there", not events.rules.ask(0, events.site))
	put(events.site + Vector3(2.0, 0.2, 2.0))
	go_to(Events.Kind.NIGHT_DROP, Events.LEAD - 15.0)
	await ticks(3)
	ok("then the aircraft comes over", events._drop.phase in [Drop.Phase.FLYOVER, Drop.Phase.DESCENT], events._drop.phase)
	go_to(Events.Kind.NIGHT_DROP, Events.LEAD - 1.0)
	events._drop.skip_to(18.5)
	await ticks(90)
	ok("the crate is down when it was said to be", events._drop.phase == Drop.Phase.LANDED, [events._drop.phase, Events.age_of(events.world_clock())])
	Ground.clear(p)
	var cash_was: int = p.trading.hardware
	clear_all()
	await turn_to(events._drop._crate)
	await look_for("Unlock Supply Crate")
	ok("the key opens it", "Unlock Supply Crate" in events.offered(), events.offered())
	events.tick_key(true, "E", true)
	for i in 100:
		events._drop.tick(0.1)
		if events.open:
			break
		await get_tree().process_frame
	await ticks(6)
	ok("what it held lies on the ground", p.trading.hardware == cash_was and Ground.amount(p, "swap") >= 180 and Ground.all(p, "gun").size() == 2, [Ground.amount(p, "swap"), Ground.all(p, "gun").size()])
	ok("the event is done, and theirs", events.phase == Events.Phase.DONE and not News.knows(Events.NEWS), events.phase)
	ok("it cannot be opened twice", not events.rules.ask(0, events.site) and events.slot == which)
	ok("the infected around it stay", events.guarded() and events.pack_row()["count"] == Events.DROP_PACK)


func _crash() -> void:
	var said: Array = p.get_node(^"WorldNews").spoken
	said.clear()
	var which := go_to(Events.Kind.CRASH_SITE, 200.0)
	await ticks(3)
	p.get_node(^"WorldNews")._busy = 0.0
	await ticks(3)
	ok("whoever comes late is not told that it has just happened", events.kind == Events.Kind.CRASH_SITE and said.size() > 0 and not said.any(func(line: String) -> bool: return line.begins_with("crash_")), said)
	for part in 2:
		var spot := Events.crate_spot(which, events.kind, part)
		ok("the crate is where the rules say", events._wreck.crates[part].global_position.distance_to(p.zone.to_global(spot)) < 0.3, [p.zone.to_local(events._wreck.crates[part].global_position), spot])
		ok("nobody opens it from afar", not events.rules.ask(part, spot + Vector3(9, 0, 0)))
		Ground.clear(p)
		var out: Vector3 = (p.zone.to_local(events._wreck.crates[part].global_transform * Vector3(0, 0, 2.0)) - spot).slide(Vector3.UP)
		put(spot + out + Vector3.UP * 0.3)
		await ticks(20)
		clear_all()
		await turn_to(events._wreck.crates[part])
		await look_for("Open Cargo Crate")
		ok("the key opens it", "Open Cargo Crate" in events.offered(), events.offered())
		events.tick_key(true, "E", true)
		await ticks(6)
		ok("and it spills", Ground.amount(p, "swap") >= 50 and events.open & 1 << part, [Ground.amount(p, "swap"), events.open])
	ok("the wreck is done with", events.phase == Events.Phase.DONE, events.phase)


func _horde() -> void:
	var which := go_to(Events.Kind.MIGRATION, 1.0)
	put(town(0, 0))
	for i in 80:
		await ticks(1)
		if events._band >= 0:
			break
	var slot: int = events._band
	ok("a horde sets off", slot >= 0 and p.hordes.bands[slot].get("sent") == which and p.hordes.size_of(slot) == Rules.MANY, [slot, p.hordes.bands.get(slot)])
	if slot < 0:
		return
	var goal := Places.field_site(events.poi)
	var from := Hordes._flat(p.hordes.row(slot)["at"]).distance_to(Hordes._flat(goal))
	for i in 120:
		p.hordes._walk(slot, 1.0, [])
	var gap := Hordes._flat(p.hordes.row(slot)["at"]).distance_to(Hordes._flat(goal))
	ok("two minutes later it is in the town", from > 150.0 and gap < 90.0, [events.poi, from, gap])
	await ticks(40)
	ok("the marker walks with it", events.site.distance_to(p.hordes.row(slot)["at"]) < 6.0, [events.site, p.hordes.row(slot)["at"]])
	# Everybody in it falls, right where the player is.
	Ground.clear(p)
	put(p.hordes.row(slot)["at"])
	await ticks(10)
	events.rules._last = p.hordes.row(slot)["at"]
	p.hordes.row(slot)["awake"] = false
	p.hordes.bands[slot]["up"] = true
	p.hordes._walk(slot, 0.1, [])
	await ticks(45)
	ok("putting it down is what it was about", events.fate == Rules.Fate.FELL and events.phase == Events.Phase.DONE, [events.fate, events.phase])
	ok("and there is something in it", Ground.amount(p, "swap") >= 160 and Ground.all(p, "gun").size() == 1, [Ground.amount(p, "swap"), Ground.all(p, "gun").size()])
	go_to(Events.Kind.MIGRATION, 20.0)
	p.zone.atmosphere._seconds += Events.SLOT_SECONDS * DAY
	await ticks(45)
	var again: int = events._band
	p.hordes.end(again)
	await ticks(45)
	ok("one that leaves pays nobody", events.fate == Rules.Fate.GONE and not events.live(), events.fate)


func _sale() -> void:
	var which := go_to(Events.Kind.FLASH_SALE, 1.0)
	await ticks(3)
	var deal := Sale.of(which)
	var market: Node3D = p.get_node(^"BlackMarket")
	ok("one stall sells for less", events.sale()["place"] == deal["place"] and market.deals(deal["place"]).size() == 4, deal)
	ok("the others do not", market.stalls.filter(func(stall: Node3D) -> bool: return not market.deals(stall.title).is_empty()).size() == 1)
	var stall: Node3D = market.stalls.filter(func(each: Node3D) -> bool: return each.title == deal["place"])[0]
	ok("the marker is at the stall", events.site.distance_to(p.zone.to_local(stall.global_position)) < 0.5, events.site)
	p.player.global_position = stall.front() + Vector3.UP * 0.2
	await ticks(3)
	var gun: String = "rare:" + deal["gun"]
	var price: int = deal["deals"][gun]
	ok("the gun costs a quarter less", absf(price - market.full_price(gun) * 0.75) <= 5.0 and market.price_of(gun) == price, [price, market.full_price(gun)])
	p.player.owned_weapons.erase(deal["gun"])  # From an earlier run.
	p.trading.goods.clear()
	p.trading.hardware = ceili(price / 10.0)
	ok("its page is there", market.open_at(stall) and market.ui.page == Catalog.SALE and market.ui.table.shelf().filter(func(row: Dictionary) -> bool: return row.get("page") == Catalog.SALE).size() == 4, market.ui.pages())
	market.ui.table.want(gun, 1)
	ok("and that much hardware buys it", market.ui.table.make_fair() and market.ui.table.strike() and p.trading.hardware == 0 and deal["gun"] in p.player.owned_weapons, p.trading.hardware)
	p.zone.atmosphere._seconds += Events.SLOT_SECONDS
	await ticks(4)
	await get_tree().process_frame
	await get_tree().process_frame
	ok("then it costs what it did", market.price_of(gun) == market.full_price(gun) and Catalog.SALE not in market.ui.pages(), market.ui.page)
	market.ui.close()


## The world server's clock is a little ahead: its word comes before this game gets there itself.
func _early() -> void:
	events.expire()
	var which := range(400, 440).filter(func(each: int) -> bool: return Events.kind_of_slot(each) == Events.Kind.CRASH_SITE).front() as int
	events._hear([which, 1, -1, 0])
	ok("word of what has not begun here yet changes nothing", events.open == 0)
	events._begin(Events.kind_of_slot(which), which, Events.site_of_slot(which, Events.kind_of_slot(which)))
	ok("and counts as soon as it has", events.open == 1 and events.live(), events.open)
	events.expire()
