extends "res://tools/qa_open_world.gd"
## Clan base greenhouses and wild botanicals, in the live world: foraging, planting, watering by
## hand and by rain, the stages of growth, grow lamps with what zombies make of them, glass that
## breaks and is mended, harvest, crafting, the plaza's counter, and what is kept on disk.
## godot --headless --path godot res://tools/qa_base_greenhouse.tscn -- --no-signin
##
## Everything it saves goes into files of its own, which it removes again.

const Bases := preload("res://scripts/world_gen/clan_bases.gd")
const Sites := preload("res://scripts/world_gen/clan_base_sites.gd")
const Greenhouses := preload("res://scripts/world_gen/tycoon/base_greenhouse.gd")
const Unit := preload("res://scripts/world_gen/tycoon/greenhouse_unit.gd")
const Look := preload("res://scripts/world_gen/tycoon/base_greenhouse_mesh.gd")
const Plants := preload("res://scripts/world_gen/tycoon/botanical_mesh.gd")
const Crops := preload("res://scripts/world_gen/tycoon/botanical_crops.gd")
const Market := preload("res://scripts/world_gen/tycoon/botanical_market.gd")
const Save := preload("res://scripts/world_gen/tycoon/greenhouse_persistence.gd")
const TradeSave := preload("res://scripts/world_gen/trading_save.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Stage := Crops.Stage
const FILES: Array[String] = ["user://qa_greenhouse_bases.json", "user://qa_greenhouse.json", "user://qa_greenhouse_trade.json"]
const Dock := preload("res://scripts/world_gen/base_market_dock.gd")
const HERE := 0  # The Fortified Farmhouse.

var c: Bases
var g: Greenhouses
var u: Unit


func _ready() -> void:
	Engine.max_fps = 0
	_clean_up()
	Career.use_qa_account("qa_base_greenhouse")
	Bases.save_path = FILES[0]
	Save.path = FILES[1]
	TradeSave.path = FILES[2]
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(10)
	c = p.clan_bases
	g = c.greenhouses
	u = g.units[HERE]
	p.zone.atmosphere.day_length_seconds = 1.0e9  # The hour is what a check says it is.
	p.zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	p.zone.atmosphere.set_time_of_day(12.0)
	clear_all()
	_check_places()
	await _check_foraging()
	await _check_locked()
	await _check_planting()
	await _check_watering()
	_check_growth()
	await _check_lamps()
	await _check_glass()
	await _check_harvest()
	await _check_crafting()
	await _check_market()
	await _check_disk()
	p.queue_free()
	await ticks(3)
	_clean_up()
	ok("nothing of the check is left on disk", FILES.all(func(path: String) -> bool: return not FileAccess.file_exists(path)))
	print("%s  qa_base_greenhouse  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _clean_up() -> void:
	for path: String in FILES + (["user://xenia_career_qa_base_greenhouse.json"] as Array[String]):
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Physics steps, each with a frame that has seen it.
func both(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func press_interact() -> void:
	Input.action_press("interact")
	await both(2)
	Input.action_release("interact")
	await both(2)


func press_key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	await both(2)
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)
	await both(2)


## Somewhere in the greenhouse's own space, looking at something else in it.
func stand(at: Vector3, towards: Vector3) -> void:
	p.player.global_position = u.to_global(at + Vector3.UP * 0.1)
	p.player.velocity = Vector3.ZERO
	p._snap_footing()
	face((u.to_global(towards) - u.to_global(at)).slide(Vector3.UP).normalized())
	await both(4)


func at_bed(i: int) -> void:
	var bed := Look.BEDS[i]
	await stand(Vector3(signf(bed.x) * 0.75, 0, bed.y), Vector3(bed.x, 0, bed.y))


# Where it all stands

func _check_places() -> void:
	var kinds := {}
	var field := Places.field()
	var walls := {}
	for row in g.wild.SPOTS:
		var crop: String = row[0]
		kinds[crop] = kinds.get(crop, 0) + 1
		var pad := field.poi(row[1])
		var at := Vector2(row[2], row[3])
		var spot := Places.flat([row[1], row[2], row[3]])
		var good := field.roads.gap_at(spot.x, spot.y) > 7.0 and field.slope_at(spot.x, spot.y) < 0.32 and Places.height_at(spot.x, spot.y) > 1.2
		if not walls.has(row[1]):
			walls[row[1]] = PoiKits.build(field, pad).solids
		for solid: Dictionary in walls[row[1]]:
			if solid.has("points"):
				good = good and not Array(solid["points"]).any(func(corner: Vector3) -> bool: return Vector2(corner.x, corner.z).distance_to(at) < 1.5)
				continue
			var size: Vector3 = solid.get("size", Vector3.ONE * float(solid.get("radius", 0.5)) * 2.0)
			var into: Vector3 = (solid["xf"] as Transform3D).affine_inverse() * Vector3(at.x, (solid["xf"] as Transform3D).origin.y, at.y)
			good = good and not (absf(into.x) < size.x * 0.5 + 1.0 and absf(into.z) < size.z * 0.5 + 1.0)
		for site in Sites.SITES:
			good = good and not (site["pad"] == row[1] and at.distance_to(site["at"]) < 17.0)
		if not good:
			ok("wild %s stands clear" % crop, false, row)
	ok("24 wild patches on open dry ground, all four kinds", g.wild.patches.size() == 24 and Crops.IDS.all(func(id: String) -> bool: return kinds.get(id, 0) >= 4), kinds)
	ok("every patch stands at the height of the ground", g.wild.patches.all(func(patch: Dictionary) -> bool: return absf(patch["spot"].y - Places.height_at(patch["spot"].x, patch["spot"].z)) < 0.01))
	ok("Golden Blossom grows only by the coast", g.wild.SPOTS.all(func(row: Array) -> bool: return row[0] != "golden_blossom" or row[1] in [&"lighthouse", &"kelp_bay_port"]))
	ok("each clan base has a greenhouse", g.units.size() == c.base_count() and g.units.size() == 5)
	# In the yard's own space, with the barrel and the eaves.
	var room := Rect2(g.AT.x - Look.HALF - 0.2, g.AT.z - Look.HALF - 0.2, Look.HALF * 2.0 + 0.4, Look.HALF * 2.0 + 0.4)
	var barrel := Rect2(g.AT.x + Look.BARREL.x - 0.4, g.AT.z + Look.BARREL.z - 0.4, 0.8, 0.8)
	var others: Array[Rect2] = [Sites.ROOM.grow(0.25), Rect2(-8.6, 5.6, 0.8, 0.8), Rect2(7.7, -4.9, 1.2, 1.8), Rect2(-5.9, 8.3, 2.6, 0.6), Rect2(-6.75, 0.65, 1.1, 1.1), Rect2(6.9, -10.6, 2.5, 5.2), Rect2(Sites.GARAGE.x - 2.8, Sites.GARAGE.z - 2.4, 5.6, 4.8), Rect2(Sites.CONSOLE.x - 0.6, Sites.CONSOLE.z - 0.4, 1.2, 0.8), Rect2(Dock.TERMINAL.x - 0.7, Dock.TERMINAL.z - 0.5, 1.4, 1.0), Rect2(Dock.DOCK.x - 2.3, Dock.DOCK.z - 0.6, 3.0, 2.1), Rect2(Dock.PAD.x - 2.4, Dock.PAD.z - 2.4, 4.8, 4.8), Rect2(6.0, 2.9, 5.0, 5.2), Rect2(Sites.WIND.x - 0.6, Sites.WIND.z - 0.6, 1.2, 1.2), Rect2(Sites.PANEL.x - 0.5, Sites.PANEL.z - 0.5, 1.0, 1.0), Rect2(Sites.BATTERY.x - 0.7, Sites.BATTERY.z - 0.7, 1.4, 1.4)]
	for flood in Sites.FLOODS:
		others.append(Rect2(flood - Vector2(0.3, 0.3), Vector2(0.6, 0.6)))
	ok("it stands inside the walls and on nothing else", Rect2(-Sites.HALF, Sites.HALF * 2.0).grow(-0.13).encloses(room) and others.all(func(other: Rect2) -> bool: return not other.intersects(room) and not other.intersects(barrel)))
	ok("the way from the gate to the door of the house stays open", room.end.x < -1.2 and barrel.end.x < -1.2, room.end.x)
	var stuck: Array = []
	for i in c.base_count():
		stuck.append_array(_walk(i))
	ok("in every base a body can walk from the gate to the bench", stuck.is_empty(), stuck)


## Where a body as wide as the player's meets something on the way from the gate to the prep bench.
func _walk(i: int) -> Array:
	var way: Array[Vector2] = [Vector2(0, 8), Vector2(-3.6, 6.8), Vector2(-3.6, 0.1), Vector2(-5.65, 0.1), Vector2(-5.7, -5.2), Vector2(-6.85, -6.1), Vector2(-8.4, -6.3), Vector2(g.AT.x, -5.6), Vector2(g.AT.x, g.AT.z + 1.0)]
	var body := CapsuleShape3D.new()
	body.radius = 0.32
	body.height = 1.3
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.collision_mask = 1
	query.exclude = [p.player.get_rid()]
	var space: PhysicsDirectSpaceState3D = p.get_viewport().world_3d.direct_space_state
	var met: Array = []
	for k in way.size() - 1:
		for step in 20:
			var at := way[k].lerp(way[k + 1], step / 20.0)
			query.transform = Transform3D(Basis.IDENTITY, c.to_global(c.spot_of(i, Vector3(at.x, 1.05, at.y))))
			for hit in space.intersect_shape(query, 4):
				met.append([i, at, hit["collider"].name])
	# The same body does meet the barrel, so an empty list means something.
	query.transform.origin = c.to_global(c.spot_of(i, g.AT + Look.BARREL + Vector3.UP * 0.9))
	if space.intersect_shape(query, 1).is_empty():
		met.append([i, "nothing solid here to meet"])
	return met


# Foraging

func _check_foraging() -> void:
	var seen := {}
	for i in g.wild.patches.size():
		var patch := g.wild.patches[i]
		var crop: String = patch["crop"]
		if seen.has(crop):
			continue
		seen[crop] = true
		put(patch["spot"] + Vector3(1.1, 0.2, 0))
		await both(6)
		ok("%s is on offer in the wild" % Crops.label(crop), c.offered().contains("Forage " + Crops.label(crop)), c.offered())
		ok("its patch is level with the feet", absf(here().y - patch["spot"].y) < 0.3, here().y - patch["spot"].y)
		var full: Mesh = patch["node"].mesh
		await press_interact()
		ok("the key gathers its seeds and says so", g.satchel.seeds[crop] >= 1 and "\n".join(g.prompt.toasts()).contains(Crops.label(crop)), [g.satchel.seeds[crop], g.prompt.toasts()])
		ok("what is left looks picked", patch["node"].mesh == Plants.wild(crop, true) and patch["node"].mesh != full and patch["node"].mesh.get_aabb().size.y < full.get_aabb().size.y * 0.6)
		var had: int = g.satchel.seeds[crop]
		await press_interact()
		ok("and gives nothing more", g.satchel.seeds[crop] == had and c.offered().contains("picked clean"), c.offered())
		patch["due"] = g.wild.now() - 1.0
		g.wild.present(2.0)
		ok("until it has grown back", patch["node"].mesh == full and not g.wild.picked(i))
	ok("all four kinds were foraged", seen.size() == 4)


# The greenhouse

func _check_locked() -> void:
	put(c.spot_of(HERE, Vector3(0, 0.3, 7)))
	await ticks(20)
	await at_bed(0)
	ok("there is a floor to stand on inside", absf(u.to_local(p.player.global_position).y) < 0.3, u.to_local(p.player.global_position))
	ok("nobody plants in a base that is not theirs", c.offered().contains("Claim the base") and not g.plant(HERE, 0, "med_herb"), c.offered())
	c.claim(HERE, "SEED", 1)
	await both(2)


func _check_planting() -> void:
	ok("a new greenhouse has four empty beds", u.bed_count() == 4 and range(4).all(func(i: int) -> bool: return u.stage(i) == Stage.EMPTY and u.crop_mesh(i) == null))
	for id in Crops.IDS:
		g.satchel.seeds[id] = 2
	g.satchel.chosen = "med_herb"
	await at_bed(0)
	ok("an empty bed offers the seed in hand", c.offered().contains("Plant Med-Herb"), c.offered())
	# Held down, the key goes on to another kind.
	Input.action_press("interact")
	var t := 0
	while g.satchel.chosen == "med_herb" and t < 400:
		t += 1
		await get_tree().process_frame
	Input.action_release("interact")
	await both(2)
	ok("holding the key takes the next seed and plants nothing", g.satchel.chosen == "stamina_root" and u.stage(0) == Stage.EMPTY, g.satchel.chosen)
	g.satchel.chosen = "med_herb"
	await both(2)
	await press_interact()
	ok("a tap plants it", u.beds[0]["crop"] == "med_herb" and g.satchel.seeds["med_herb"] == 1 and u.stage(0) == Stage.SPROUT, u.beds[0])
	for i in range(1, 4):
		ok("%s goes into bed %d" % [Crops.label(Crops.IDS[i]), i + 1], g.plant(HERE, i, Crops.IDS[i]))
	ok("one bed takes one crop", not g.plant(HERE, 0, "sun_hemp") and not g.plant(HERE, 5, "sun_hemp"))


func _check_watering() -> void:
	ok("dry soil grows nothing", _grown_in(10.0, 0) == 0.0)
	var dry := u.soil_color(0)
	var had := u.waterings()
	await at_bed(0)
	ok("a dry bed asks for water", c.offered().contains("Water Med-Herb"), c.offered())
	await press_interact()
	ok("the key waters it out of the barrel", u.beds[0]["water"] > 0.95 and u.waterings() == had - 1, [u.beds[0]["water"], had, u.waterings()])
	ok("and the soil turns dark", u.soil_color(0).get_luminance() < dry.get_luminance() * 0.6, [dry, u.soil_color(0)])
	u.barrel = 0.0
	ok("an empty barrel waters nothing", not g.water(HERE, 1))
	await stand(Look.BARREL + Vector3(0, 0, -1.1), Look.BARREL)
	ok("the barrel offers its pump, near the power panel as it is", c.offered().contains("Pump Water"), c.offered())
	await press_interact()
	ok("one stroke is worth two waterings", u.waterings() == 2, u.barrel)
	# Rain, out of the real weather.
	for bed in u.beds:
		bed["water"] = 0.0
	u.barrel = 0.0
	p.zone.atmosphere.climate.force_state(WorldWeather.State.THUNDERSTORM, 0.0)
	await both(3)
	var rain := g._rain_at(HERE)
	ok("the storm rains on the base", rain > 0.8 and is_equal_approx(rain, WorldStimuli.rain), rain)
	g.present(20.0)
	var closed: float = u.beds[1]["water"]
	ok("it waters the beds and fills the barrel by itself", closed > 0.0 and u.barrel > 0.1, [closed, u.barrel])
	for pane in u.panes:
		if pane.overhead:
			pane.knock_out()
	for bed in u.beds:
		bed["water"] = 0.0
	g.present(20.0)
	ok("much faster through an open roof", u.beds[1]["water"] > closed * 2.5, [closed, u.beds[1]["water"]])
	for pane in u.panes:
		if pane.broken:
			u.mend(pane)
	p.zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	await both(2)
	ok("and stops with the rain", g._rain_at(HERE) == 0.0)


## How much a bed comes on in so many seconds, from where it is, and back again.
func _grown_in(seconds: float, bed: int, night := 0.0) -> float:
	var kept: Array[Dictionary] = u.beds.duplicate(true)
	u.grow(seconds, night, 0.0)
	var gain: float = u.beds[bed]["grown"] - kept[bed]["grown"]
	u.beds = kept
	return gain


func _check_growth() -> void:
	for i in 4:
		var looks: Array[Mesh] = [u.crop_mesh(i)]
		var stages: Array[int] = [u.stage(i)]
		for step in 400:
			u.beds[i]["water"] = 1.0
			u.grow(5.0, 0.0, 0.0)
			if u.stage(i) != stages[-1]:
				stages.append(u.stage(i))
				looks.append(u.crop_mesh(i))
			if u.stage(i) == Stage.MATURE:
				break
		var tall := looks.map(func(look: Mesh) -> float: return look.get_aabb().size.y)
		ok("%s: sprout, leafy, ready, each a taller plant" % Crops.label(u.beds[i]["crop"]), stages == [Stage.SPROUT, Stage.LEAFY, Stage.MATURE] and tall[0] < tall[1] and tall[1] < tall[2], tall)
	ok("even the tallest stays under the lamps", u.crop_mesh(2).get_aabb().end.y + Look.BED.y < Look.LAMP_Y - 0.1, u.crop_mesh(2).get_aabb().end.y)


func _glow() -> Variant:
	for what: WorldStimuli.Stimulus in WorldStimuli._sounds:
		if what.source == u.get_instance_id() and what.until > WorldStimuli.now():
			return what
	return null


func _check_lamps() -> void:
	p.zone.atmosphere.set_time_of_day(23.5)
	await stand(Vector3(0.4, 0, -1.9), Look.SWITCH)
	ok("without power they are dark", not u.lit and u.glow_energy() == 0.0 and _glow() == null)
	c.set_power(HERE, true)
	await both(3)
	ok("full power lights them over the glow threshold", u.lit and u.glow_energy() > WorldGrade.GLOW_FROM and u.glow_energy() > 1.15 and u.glow_energy() <= 2.0, u.glow_energy())
	ok("with a real light under them", u._light.visible and u._light.light_energy > 1.0, u._light.light_energy)
	var glow: WorldStimuli.Stimulus = _glow()
	ok("zombies can see it from afar at night", glow != null and glow.kind == WorldStimuli.Kind.GLOW and WorldStimuli.reach_of(glow) > g.GROW_GLOW and glow.position.distance_to(u.global_position) < 0.1, WorldStimuli.reach_of(glow) if glow else 0.0)
	# The lamps alone, with everything else in the base quiet.
	for lamp: Node3D in c.bases[HERE]["floods"] + c.bases[HERE]["lamps"]:
		WorldStimuli.silence(lamp)
	ok("they are part of the base's signature", c.signature(HERE)["light"] > 45.0, c.signature(HERE))
	u.beds[0]["grown"] = 0.1
	u.beds[0]["water"] = 1.0
	var night := WorldStimuli.darkness
	var with_lamps := _grown_in(20.0, 0, night)
	ok("the switch by the door is on offer", c.offered().contains("Switch Off"), c.offered())
	await press_interact()
	ok("the key puts them out, and the rest of the base stays on", not u.lit and not u.switched and c.powered(HERE) and u.glow_energy() == 0.0 and not u._light.visible)
	ok("nothing of theirs is left to see", _glow() == null)
	var without := _grown_in(20.0, 0, night)
	ok("lamps speed the growth up a good deal", with_lamps > without * 2.0 and without > 0.0, [with_lamps, without])
	ok("by day as well", _pace_with(true, 0.0) > _pace_with(false, 0.0) * 1.5)
	await press_interact()
	ok("on again", u.lit and _glow() != null)
	ok("friends are told", c.pack()[0].size() == 7 and c.pack()[0][6] == 1, c.pack())
	c.set_power(HERE, false)
	ok("a blackout ends lamp and stimulus in that very moment", not u.lit and u.switched and u.glow_energy() == 0.0 and _glow() == null)
	await ticks(40)
	ok("and nothing reports them again", _glow() == null and c.signature(HERE)["light"] == 0.0, c.signature(HERE))
	c.accept(700, [[1, "OWL", 2, 1, 1, 0, 1], [2, "OWL", 2, 1, 1, 0, 0], [3, "OWL", 2, 1, 1, 0]])
	ok("a friend's lamps show as they say", g.lamps_on(1) and g.units[1].lit and not g.lamps_on(2) and not g.lamps_on(3))
	c.accept(700, [])
	ok("and go with them", not g.units[1].lit)


func _pace_with(lit: bool, night: float) -> float:
	var was := u.lit
	u.lit = lit
	var found := u.pace(night)
	u.lit = was
	return found


# Glass

func _check_glass() -> void:
	p.zone.atmosphere.set_time_of_day(12.0)
	ok("%d panes, each of them breakable" % u.panes.size(), u.panes.size() == 16 and u.panes.all(func(pane: Node) -> bool: return pane.is_in_group("breakable") and pane.is_in_group("glass_panes") and pane.collision_layer == 1))
	var whole := _pace_with(false, 0.0)
	# A real shot through the wall that faces the house.
	var side := u.panes[4]
	await stand(Vector3(3.3, 0, 0), Vector3.ZERO)
	var from: Vector3 = p.player.global_position + Vector3.UP * 1.3
	WorldStimuli.reset()
	p.player._pick_combat_target(from, (side.aim_center() - from).normalized(), 30.0, 0.0)
	ok("a shot shatters a pane, and goes on through the far one", side.broken and u.panes[1].broken and u.broken() == 2 and side.collision_layer == 0 and side._shown.mesh == side._teeth, u.broken())
	ok("with splinters and a crash that carries", p.no_fake.debris.count() > 0 and WorldStimuli._sounds.any(func(what: WorldStimuli.Stimulus) -> bool: return what.kind == WorldStimuli.Kind.CRASH), p.no_fake.debris.count())
	# A swing at the next one.
	await stand(Vector3(3.3, 0, 1.73), Vector3(0, 0, 1.73))
	p.player._break_ahead(u.global_basis * Vector3.LEFT, 2.0, 34.0)
	ok("so does a blow", u.panes[5].broken, u.broken())
	# A zombie outside with the player inside.
	await stand(Vector3(0.6, 0, -1.7), Vector3(3, 0, -1.7))
	var zombie: CharacterBody3D = p._make_zombie(9300, u.to_global(Vector3(3.4, 0.05, -1.7)), false, Zombie.Kind.WALKER, false, p._packs.size() - 1)
	zombie.player = p.player
	zombie._chasing = true
	var t := 0
	while not u.panes[3].broken and t < 400:
		t += 1
		p.player.health = 100.0
		await get_tree().physics_frame
	ok("and a zombie smashes its way in", u.panes[3].broken, "%.1f s" % (t / 60.0))
	zombie.queue_free()
	p._zombies.erase(9300)
	p.player.health = 100.0
	ok("every pane out slows the growth", _pace_with(false, 0.0) < whole and u.broken() == 4, [whole, _pace_with(false, 0.0)])
	p.trading.scrap = 0
	await stand(Vector3(3.3, 0, 0), Vector3.ZERO)
	ok("a broken pane can be mended from outside", c.offered().contains("Repair Glass"), c.offered())
	await press_interact()
	ok("not without Scrap", side.broken and u.broken() == 4)
	p.trading.scrap = 20
	await press_interact()
	ok("for Scrap it is whole again", not side.broken and side.is_in_group("breakable") and side.collision_layer == 1 and side._shown.mesh == side._whole and p.trading.scrap == 20 - g.PANE_SCRAP, p.trading.scrap)
	ok("the bench mends the rest", g.repair_all(HERE) == "" and u.broken() == 0 and is_equal_approx(_pace_with(false, 0.0), whole) and p.trading.scrap == 20 - 4 * g.PANE_SCRAP, p.trading.scrap)


# Harvest and what it is for

func _check_harvest() -> void:
	for i in 4:
		u.beds[i]["grown"] = 1.0
		u.show_bed(i)
	await at_bed(0)
	ok("a ready bed offers its harvest", c.offered().contains("Harvest Med-Herb"), c.offered())
	await press_interact()
	ok("the key brings it in", g.satchel.crops["med_herb"] >= 2 and u.stage(0) == Stage.EMPTY and u.crop_mesh(0) == null, g.satchel.crops)
	for i in range(1, 4):
		var crop: String = u.beds[i]["crop"]
		ok("%s is harvested" % Crops.label(crop), g.harvest(HERE, i) > 0 and g.satchel.crops[crop] > 0 and u.beds[i]["crop"] == "", g.satchel.crops[crop])
	ok("nothing comes out of an empty bed", g.harvest(HERE, 1) == 0)
	var seeds: int = g.satchel.seeds["med_herb"]
	for k in 40:
		u.beds[0] = {"crop": "med_herb", "grown": 1.0, "water": 1.0}
		g.harvest(HERE, 0)
	ok("a harvest often gives a seed back", g.satchel.seeds["med_herb"] > seeds + 10 and g.satchel.seeds["med_herb"] < seeds + 40, g.satchel.seeds["med_herb"] - seeds)
	ok("and the bed can be planted again", g.plant(HERE, 0, "med_herb"))


func _check_crafting() -> void:
	g.satchel.crops["med_herb"] = 5
	g.satchel.crops["stamina_root"] = 2
	p.logistics.pack.slots.clear()
	await stand(Vector3(0, 0, 1.0), Look.BENCH)
	ok("the prep bench is on offer", c.offered().contains("Prep Bench"), c.offered())
	await press_interact()
	ok("the key opens it", g.ui_open() and c.ui_open() and p.player.overlay_locked)
	await press_key(KEY_2)
	ok("three Med-Herbs make a Medkit in the field pack", p.logistics.pack.count("medkit") == 1 and g.satchel.crops["med_herb"] == 2, g.satchel.crops)
	p.player.health = 40.0
	await press_key(KEY_3)
	ok("one makes a bandage that heals", p.player.health == 40.0 + Crops.BANDAGE_HEALS and g.satchel.crops["med_herb"] == 1, p.player.health)
	await press_key(KEY_4)
	ok("two Stamina Roots brew a tonic", g.satchel.tonics == 1 and g.satchel.crops["stamina_root"] == 0)
	ok("and no more than there is", g.craft_medkit() != "" and g.brew_tonic() != "")
	await press_key(KEY_E)
	ok("the key closes the bench and does not open it again", not g.ui_open() and not p.player.overlay_locked)
	p.player.health = 40.0
	ok("the Medkit heals like any other", p.logistics.use_item(p.logistics.pack, p.logistics.pack.find("medkit")) and p.player.health == 75.0, p.player.health)
	p.player._tac_left = 0.2
	p.player.brawl.stamina = 5.0
	await press_key(KEY_O)
	ok("O drinks the tonic: full stamina at once", g.satchel.tonics == 0 and p.player.brawl.stamina == p.player.brawl.MAX_STAMINA and p.player.tonic_left > 50.0 and p.player._tac_left == p.player.TAC_SPRINT_TIME, [p.player.tonic_left, p.player._tac_left, p.player.brawl.stamina])
	p.player.tactical = true
	Input.action_press("sprint")
	p.player._update_sprint(1.0, true, false, false)
	ok("a tactical sprint no longer tires", p.player.tactical and p.player._tac_left == p.player.TAC_SPRINT_TIME)
	var brawl: Node = p.player.brawl
	brawl.stamina = brawl.MAX_STAMINA
	brawl.spend(brawl.KICK_COST)
	ok("and a kick costs less than half", is_equal_approx(brawl.stamina, brawl.MAX_STAMINA - brawl.KICK_COST * brawl.TONIC_COST) and brawl.TONIC_COST < 0.5, brawl.stamina)
	p.player.tonic_left = 0.0
	p.player.tactical = true
	p.player._update_sprint(1.0, true, false, false)
	brawl.stamina = brawl.MAX_STAMINA
	brawl.spend(brawl.KICK_COST)
	ok("until it wears off", p.player._tac_left < p.player.TAC_SPRINT_TIME and brawl.stamina == brawl.MAX_STAMINA - brawl.KICK_COST, brawl.stamina)
	Input.action_release("sprint")
	p.player.tactical = false
	p.player.health = 100.0


func _check_market() -> void:
	p.trading.scrap = 0
	for id in Crops.IDS:
		g.satchel.crops[id] = 2
	put(p.trading.trade_at() + Vector3(0.9, 0.2, 0.2))
	await both(6)
	await press_interact()
	ok("the plaza's counter opens", p.trading.ui_open(), p.trading.offered())
	var cash: int = p.trading.cash
	await press_key(KEY_H)
	ok("H turns to the harvest page", p.trading.botany_page and p.trading.goods().size() == 6, p.trading.goods().size())
	var button: Button = p.trading.hud._shop_rows.get_child(-1)
	await both(3)
	ok("its buttons stay put long enough to be clicked", is_instance_valid(button) and not button.is_queued_for_deletion())
	var due := 0
	for i in 4:
		due += 2 * int(Crops.CROPS[Crops.IDS[i]]["price"])
		await press_key((KEY_1 + i) as Key)
		ok("%s sells for Scrap" % Crops.label(Crops.IDS[i]), p.trading.scrap == due and g.satchel.crops[Crops.IDS[i]] == 0, p.trading.scrap)
	ok("Golden Blossom and Sun-Hemp fetch the most", Crops.CROPS["golden_blossom"]["price"] > Crops.CROPS["sun_hemp"]["price"] and Crops.CROPS["sun_hemp"]["price"] >= 2 * int(Crops.CROPS["stamina_root"]["price"]))
	await press_key(KEY_X)
	ok("X exchanges no Scrap on this page, and no Cash moves", p.trading.scrap == due and p.trading.cash == cash, [p.trading.scrap, p.trading.cash])
	ok("nothing sells twice", not p.trading.buy(Market.SELL + "med_herb") and p.trading.scrap == due)
	p.trading.scrap = 10
	ok("an upgrade needs the Scrap", not p.trading.buy(Market.UPGRADE) and u.tier == 1)
	p.trading.scrap = 300
	ok("tier 2 adds a bed and a larger barrel", p.trading.buy(Market.UPGRADE) and u.tier == 2 and u.bed_count() == 5 and p.trading.scrap == 220 and u._bed_nodes[4].visible and not u._bed_nodes[5].visible, p.trading.scrap)
	ok("tier 3 the last one", p.trading.buy(Market.UPGRADE) and u.tier == 3 and u.bed_count() == 6 and u._bed_nodes[5].visible and p.trading.scrap == 60 and not p.trading.buy(Market.UPGRADE), p.trading.scrap)
	ok("back to the supplies", p.trading.buy(Market.BACK) and p.trading.goods()[0]["id"] == "fuel_can")
	await press_key(KEY_X)
	ok("where X exchanges Scrap for Cash again", p.trading.scrap == 60 - p.trading.EXCHANGE_SCRAP and p.trading.cash == cash + p.trading.EXCHANGE_CASH, [p.trading.scrap, p.trading.cash])
	p.trading.close_ui()
	await both(2)


# On disk

func _check_disk() -> void:
	u.load_state({"tier": 3, "switched": false, "barrel": 0.75, "glass_out": [2, 11], "beds": [["med_herb", 0.2, 0.5], ["golden_blossom", 0.6, 0.25], ["", 0.0, 0.9], ["sun_hemp", 1.0, 0.0], ["", 0.0, 0.0], ["stamina_root", 0.4, 1.0]]})
	g.satchel.load_state({"seeds": {"med_herb": 4, "golden_blossom": 1}, "crops": {"sun_hemp": 7}, "tonics": 3, "chosen": "golden_blossom"})
	g.wild.forage(3)
	var seeds: int = g.satchel.seeds["med_herb"]
	var kept := g.pack_state()
	ok("it saves", g.save() and FileAccess.file_exists(FILES[1]))
	g.load_state({})
	ok("forgotten in memory", u.tier == 1 and u.broken() == 0 and g.satchel.tonics == 0 and g.satchel.seeds["med_herb"] == 0 and not g.wild.picked(3) and u.crop_mesh(1) == null)
	g.restore()
	ok("seeds, crops and tonics come back", seeds > 4 and g.satchel.seeds["med_herb"] == seeds and g.satchel.chosen == "golden_blossom" and g.satchel.crops["sun_hemp"] == 7 and g.satchel.tonics == 3, g.satchel.pack_state())
	ok("so do tier, switch and barrel", u.tier == 3 and not u.switched and is_equal_approx(u.barrel, 0.75))
	ok("and the panes that were out", u.broken() == 2 and u.panes[2].broken and u.panes[11].broken and not u.panes[11].is_in_group("breakable"))
	ok("and every bed as it was, seen as well", range(6).map(func(i: int) -> int: return u.stage(i)) == [1, 2, 0, 3, 0, 1 if 0.4 < Crops.LEAFY_FROM else 2] and is_equal_approx(u.beds[1]["water"], 0.25) and u.crop_mesh(1) == Plants.in_bed("golden_blossom", Stage.LEAFY), u.beds)
	ok("a picked patch stays picked", g.wild.picked(3))
	ok("nothing is lost on the way round", JSON.stringify(g.pack_state()) == JSON.stringify(kept))
	g.owner_name = "somebody_else"
	g.restore()
	ok("another name has a greenhouse of its own", u.tier == 1 and g.satchel.tonics == 0)
	g.owner_name = ""
	for junk: Variant in [{"satchel": 4, "greenhouses": [1], "picked": "x"}, {"satchel": {"seeds": {"med_herb": "x", "weed": 5}, "tonics": -4}, "greenhouses": {"farmhouse": {"tier": 99, "barrel": "x", "beds": [[1, 2], ["weed", 1, 1], ["med_herb", null, 9]], "glass_out": ["a", 400]}}}]:
		g.load_state(junk)
	ok("a damaged save does no harm", g.satchel.seeds["med_herb"] == 0 and g.satchel.tonics == 0 and u.tier == 3 and u.beds[1]["crop"] == "" and u.beds[2]["grown"] == 0.0 and u.beds[2]["water"] == 1.0 and u.broken() == 0, u.beds)
	# The origin moves under everybody's feet far from home, and the glass has to go along.
	var pane := u.panes[0]
	var was: Vector3 = p.zone.to_local(pane.global_position)
	put(Places.stand([&"lighthouse", 72.0, 50.0]) + Vector3.UP * 0.2)
	await both(4)
	ok("the glass stays in its base when the origin moves", p.zone.to_local(pane.global_position).distance_to(was) < 0.05, p.zone.to_local(pane.global_position) - was)
