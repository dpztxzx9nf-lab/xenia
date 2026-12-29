extends "res://tools/qa_open_world.gd"
## Clan bases and the night siege: where they stand, claiming with real input, what is kept on
## disk, the breaker, the signature by day and by night, real zombies that come to it and lose
## it again, the plate on the screen, and Dawn Survived.
## godot --headless --path godot res://tools/qa_clan_bases.tscn -- --no-signin
##
## It keeps its claims and its career apart from the player's own, and removes both.

const Bases := preload("res://scripts/world_gen/clan_bases.gd")
const Sites := preload("res://scripts/world_gen/clan_base_sites.gd")
const Look := preload("res://scripts/world_gen/clan_base_mesh.gd")
const Hud := preload("res://scripts/world_gen/clan_base_hud.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Landmarks := preload("res://scripts/world_gen/horizon_landmarks.gd")
const Kind := WorldStimuli.Kind
const FILE := "user://qa_clan_bases.json"
const ACCOUNT := "qa_clan_bases"

var c: Bases
var next_id := 9100


func _ready() -> void:
	Engine.max_fps = 0
	Bases.save_path = FILE
	Career.use_qa_account(ACCOUNT)
	_clean_up()
	Career.reload()
	_check_places()
	_check_stimuli()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(10)
	c = p.clan_bases
	p.zone.atmosphere.day_length_seconds = 1.0e9  # The hour is what a check says it is.
	clear_all()
	await _check_raised()
	await _check_claim()
	await _check_breaker()
	_check_disk()
	await _check_signature()
	await _check_siege()
	await _check_dawn()
	_check_friends()
	_check_giving_up()
	p.queue_free()
	await ticks(3)
	_clean_up()
	ok("nothing of the check is left on disk", not FileAccess.file_exists(FILE))
	print("%s  qa_clan_bases, %d failed" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _clean_up() -> void:
	for path: String in [FILE, "user://xenia_career_%s.json" % ACCOUNT]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Physics steps, each with a frame that has seen it, however slow the machine is.
func both(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func hour(at: float) -> void:
	p.zone.atmosphere.set_time_of_day(at)


## Put the player somewhere in a base, looking along the yard's -z.
func stand(i: int, local: Vector3) -> void:
	p.player.global_position = p.zone.to_global(c.spot_of(i, local))
	p.player.velocity = Vector3.ZERO
	p._snap_footing()
	face(c.bases[i]["frame"].basis * Vector3.FORWARD)
	await both(4)


func press_interact() -> void:
	Input.action_press("interact")
	await both(2)
	Input.action_release("interact")
	await both(2)


func spawn(i: int, local: Vector3) -> CharacterBody3D:
	var at: Vector3 = c.spot_of(i, local)
	at.y = Places.height_at(at.x, at.z) + 0.05
	next_id += 1
	var pack: int = p._packs.size() - 1
	var zombie: CharacterBody3D = p._make_zombie(next_id, p.zone.to_global(at), false, Zombie.Kind.WALKER, false, pack)
	zombie.home = zombie.global_position
	zombie.home_range = 4.0
	return zombie


func local_of(i: int, body: Node3D) -> Vector3:
	return (c.bases[i]["frame"] as Transform3D).affine_inverse() * p.zone.to_local(body.global_position)


## Metres on the floor from a body to the walls of a base.
func outside(i: int, body: Node3D) -> float:
	var at := local_of(i, body)
	return Vector2(maxf(absf(at.x) - Sites.HALF.x, 0.0), maxf(absf(at.z) - Sites.HALF.y, 0.0)).length()


func glows(mesh: MeshInstance3D) -> bool:
	var tint := (mesh.material_override as StandardMaterial3D).albedo_color.srgb_to_linear()
	return maxf(tint.r, maxf(tint.g, tint.b)) > WorldGrade.GLOW_FROM


# Where they stand

func _check_places() -> void:
	var field := Places.field()
	ok("there are four or five bases", Sites.SITES.size() in [4, 5], Sites.SITES.size())
	# Everything else that has a spot of its own, as [x and z, room it needs].
	var others: Array[Array] = []
	for row in preload("res://scripts/world_gen/poi_extract_beacons.gd").SITES:
		others.append([Places.flat([row[2], row[3], row[4]]), 20.0])
	for row in preload("res://scripts/world_gen/poi_generators.gd").SITES:
		others.append([Places.flat([row[0], row[1], row[2]]), 10.0])
	for path: String in ["poi_stash_locker", "world_weapon_bench", "searchable_wrecks"]:
		for row: Array in load("res://scripts/world_gen/%s.gd" % path).SPOTS:
			others.append([Places.flat([row[0], row[1], row[2]]), 5.0])
	for row: Dictionary in load("res://scripts/aircraft/world_aircraft.gd").SPOTS.values():
		others.append([Places.flat(row["spot"]), 14.0])
	for row: Dictionary in Places.VEHICLES.values():
		others.append([Places.flat(row["spot"]), 7.0])
	for row in Places.DROPS:
		others.append([Places.flat(row["spot"]), 7.0])
	for row in Places.WAYPOINTS:
		others.append([Places.flat(row["spot"]), 8.0])
	for row: Vector2 in [Landmarks.RADAR, Landmarks.HANGAR, Landmarks.FREIGHTER, Landmarks.OVERPASS]:
		others.append([row, 60.0])
	var room := Sites.HALF + Vector2(0.5, 0.5)
	for site in Sites.SITES:
		var pad := field.poi(site["pad"])
		var frame := Transform2D(-deg_to_rad(site["yaw"]), Vector2(pad["x"], pad["z"]) + site["at"])
		var low := INF
		var high := -INF
		var road := INF
		for x in 9:
			for z in 9:
				var spot := frame * Vector2(lerpf(-room.x, room.x, x / 8.0), lerpf(-room.y, room.y, z / 8.0))
				var tall := Places.height_at(spot.x, spot.y)
				low = minf(low, tall)
				high = maxf(high, tall)
				road = minf(road, field.roads.gap_at(spot.x, spot.y))
		ok("%s stands on level dry ground off the road" % site["name"], high - low < 0.12 and low > 2.0 and road > 6.0, "relief %.2f, road %.0f m" % [high - low, road])
		var into := frame.affine_inverse()
		var crowded := ""
		for row in others:
			var at := into * (row[0] as Vector2)
			if (at.abs() - room).max(Vector2.ZERO).length() < row[1]:
				crowded += " %s" % row[0]
		# And the place's own buildings, wall by wall.
		var built := PoiKits.build(field, pad)
		for solid: Dictionary in built.solids:
			var size: Vector3 = solid.get("size", Vector3.ONE * float(solid.get("radius", 0.5)) * 2.0)
			var corners: Array = Array(solid["points"]) if solid.has("points") else []
			if corners.is_empty():
				for x: float in [-0.5, 0.0, 0.5]:
					for z: float in [-0.5, 0.0, 0.5]:
						corners.append(solid["xf"] * Vector3(size.x * x, 0, size.z * z))
			for corner: Vector3 in corners:
				var at := into * Vector2(pad["x"] + corner.x, pad["z"] + corner.z)
				if absf(at.x) < room.x and absf(at.y) < room.y:
					crowded += " %s" % solid["group"]
					break
		ok("%s is clear of everything else" % site["name"], crowded == "", crowded)
		var infected := 0
		var closest := INF
		for pack in Places.packs():
			var gap := Vector2(pack[0], pack[2]).distance_to(frame.origin)
			closest = minf(closest, gap - float(pack[3]))
			if gap < Bases.FLOOD_GLOW * WorldStimuli.CARRY[Kind.GLOW].y:
				infected += int(pack[4])
		ok("%s has infected within its lights but not inside" % site["name"], infected >= 4 and closest > 14.0, "%d, nearest pack %.0f m off" % [infected, closest])


# The list of noises and lights by itself

func _check_stimuli() -> void:
	WorldStimuli.reset()
	var lamp := Node.new()
	WorldStimuli.sound(Kind.GLOW, Vector3.ZERO, 70.0, lamp)
	ok("a lamp is lost in daylight", WorldStimuli.strongest(Vector3(40, 0, 0)) == null)
	WorldStimuli.darkness = 1.0
	ok("and seen from afar at night", WorldStimuli.strongest(Vector3(95, 0, 0)) != null)
	WorldStimuli.gunshot("glock", Vector3.ZERO, false)
	ok("a shot carries further at night", WorldStimuli.strongest(Vector3(65, 0, 0), 3) != null)
	WorldStimuli.darkness = 0.0
	ok("than by day", WorldStimuli.strongest(Vector3(65, 0, 0), 3) == null and WorldStimuli.strongest(Vector3(50, 0, 0), 3) != null)
	ok("a lamp never outbids a shot or pulls anyone off their prey", WorldStimuli.strongest(Vector3(3, 0, 0)).kind == Kind.GUNSHOT and WorldStimuli.strongest(Vector3(3, 0, 0), WorldStimuli.LURES) == null)
	var before := WorldStimuli.count()
	WorldStimuli.silence(lamp)
	ok("silence stops it in the same moment", WorldStimuli.count() == before - 1)
	lamp.free()
	WorldStimuli.reset()


# Raised in the live world

func _check_raised() -> void:
	ok("the open world raises them all", c.base_count() == Sites.SITES.size() and c.markers().size() == c.base_count())
	ok("they start unclaimed and dark", range(c.base_count()).all(func(i: int) -> bool: return not c.claimed(i) and not c.powered(i)))
	for i in c.base_count():
		put(c.spot_of(i, Vector3(0, 0.3, 7)))
		await ticks(24)  # Fences are set down once the ground under them is solid.
		var pad: StringName = c.bases[i]["pad"]
		var inside := func(thing: Node3D) -> bool: return c.base_at(p.zone.to_local(thing.global_position)) == i
		var doors: int = p.no_fake.doors.filter(inside).size()
		var panes: int = p.no_fake.panes.filter(inside).size()
		var fences: Array = p.no_fake.fences.filter(func(fence: Node3D) -> bool: return c.base_at(fence.spot) == i)
		ok("%s: a live door, glass and fences that stand on the ground" % c.bases[i]["name"], doors == 1 and panes == 4 and fences.size() == Sites.fence_parts().size() and fences.all(func(fence: Node3D) -> bool: return fence.grounded), [pad, doors, panes, fences.size()])
		ok("%s: a floor to stand on" % c.bases[i]["name"], absf(local_of(i, p.player).y) < 0.4, local_of(i, p.player))
	ok("the watchtower has a ladder", p.landmarks.ladders.has(&"clan_watchtower"))
	await stand(0, Vector3(0, 0.3, 0.8))
	await look_for("Open Door")
	ok("the door is shut and on offer", p.no_fake.offered().contains("Open Door"), p.no_fake.offered())


# Claiming

func _check_claim() -> void:
	clear_all()
	await stand(0, Sites.BREAKER + Vector3(0, 0.1, 1.1))
	await look_for("Breaker locked")
	ok("the breaker is locked until someone claims the base", c.offered().contains("Breaker locked"), c.offered())
	await press_interact()
	ok("and does nothing", not c.powered(0))
	await stand(0, Sites.TERMINAL + Vector3(0, 0.1, 1.1))
	await look_for("Claim Fortified Farmhouse")
	ok("the terminal two metres on offers the claim", c.offered().contains("Claim Fortified Farmhouse"), c.offered())
	ok("nothing else wants the key there", p.no_fake.offered() == "" and p.stash.offered() == "" and p._prompt.text == "")
	await press_interact()
	ok("the key opens the terminal", c.terminal.is_open() and p.player.overlay_locked)
	ok("no other prompt while it is open", c.offered() == "" and p.no_fake.offered() == "")
	c.terminal.type("w!")
	c.terminal.confirm()
	ok("a tag that is too short is refused", c.terminal.is_open() and not c.claimed(0))
	c.terminal.type("wolf")
	c.terminal.choose(4)
	c.terminal.confirm()
	await both(2)
	ok("claimed, with the tag cleaned up", c.is_mine(0) and c.bases[0]["tag"] == "WOLF" and c.bases[0]["tint"] == 4 and not p.player.overlay_locked, c.bases[0]["mine"])
	ok("a claim does not switch anything on", not c.powered(0))
	var cloth: Node3D = c.bases[0]["banner"].get_node("Cloth")
	var low := cloth.position.y
	c.bases[0]["hoist"].custom_step(Bases.RAISE_SECONDS)
	ok("the banner goes up the pole", cloth.visible and low < 3.0 and is_equal_approx(cloth.position.y, Look.FLOWN), [low, cloth.position.y])
	ok("with the tag on it", cloth.get_node("TagFront").text == "WOLF" and cloth.get_node("TagBack").text == "WOLF")
	var sheet: ArrayMesh = cloth.get_node("Sheet").mesh
	var dyes: PackedColorArray = sheet.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	ok("in the colour chosen, a little weathered", Array(dyes).any(func(dye: Color) -> bool: return absf(dye.h - Look.TINTS[4].h) < 0.03 and dye.s > 0.4), dyes[0])
	ok("tags keep to letters and digits", c.terminal.clean_tag("[b]x-9 <z>") == "BX9Z" and c.terminal.clean_tag("éé") == "" and c.terminal.clean_tag("ABCDEFGH") == "ABCDE")
	# Every map and the compass ask for the same list.
	var mark: Dictionary = c.markers()[0]
	ok("the marker names it, its clan and its power", mark["name"] == "Fortified Farmhouse" and mark["tag"] == "WOLF" and mark["status"].contains("BLACKOUT") and mark["claimed"], mark)
	ok("the others are marked as free", c.markers()[1]["status"] == "UNCLAIMED")
	ok("the compass shows the ones that are held", p.field_hud.bases.size() == 1 and p.field_hud.bases[0]["tag"] == "WOLF")
	var map: Control = p._full_map._world
	ok("the flat map and the globe have all of them", map.base_marks().size() == c.base_count() and p._full_map._globe.map == map)
	p._set_map_open(true)
	await ticks(6)
	var globe: Control = p._full_map._globe
	ok("the globe plants a pin on each", globe._bases.size() == c.base_count() and (globe._bases[0]["spot"] as Vector2).is_equal_approx(mark["at"]), globe._bases.size())
	p._full_map.show_flat(true)
	await ticks(3)
	p._full_map.show_flat(false)
	p._set_map_open(false)
	await ticks(3)


# The breaker

func _check_breaker() -> void:
	hour(23.0)
	await stand(0, Sites.STASH + Vector3(0, 0.1, 1.1))
	await look_for("needs power")
	ok("the Clan Stash is dead without power", c.offered().contains("needs power"), c.offered())
	await press_interact()
	ok("and stays shut", not c.stash.ui_open())
	await stand(0, Sites.BENCH + Vector3(0, 0.1, 1.2))
	await look_for("needs power")
	ok("so is the bench", c.offered().contains("needs power"), c.offered())
	await stand(0, Sites.BREAKER + Vector3(0, 0.1, 1.1))
	await look_for("Full Power")
	ok("the breaker offers full power", c.offered().contains("Full Power"), c.offered())
	var base: Dictionary = c.bases[0]
	ok("its lights are dim in a blackout", not glows(base["breaker"].get_node("LedA")) and not glows(base["breaker"].get_node("LedB")))
	await press_interact()
	await both(2)
	ok("the key throws it", c.powered(0) and base["mine"]["power"])
	ok("green and amber lights bright enough to glow", glows(base["breaker"].get_node("LedA")) and glows(base["breaker"].get_node("LedB")) and glows(base["terminal"].get_node("Led")))
	ok("floodlights and lamps are lit", base["floods"].all(func(pole: Node3D) -> bool: return glows(pole.get_node("Heads/LensA")) and pole.get_node("Heads/Beam").visible) and base["lamps"].all(func(lamp: Node3D) -> bool: return glows(lamp.get_node("Tube")) and lamp.get_node("Light").visible))
	var engine: Node3D = base["generator"]
	ok("the generator hums, smokes and shakes", engine.humming() and engine.smoking() and engine.shaken() > 0.0, engine.shaken())
	ok("the marker says so", c.markers()[0]["status"].contains("POWER ON"))
	await look_for("Blackout")
	ok("the breaker now offers a blackout", c.offered().contains("Blackout"), c.offered())
	# The stash and the bench work.
	await stand(0, Sites.STASH + Vector3(0, 0.1, 1.1))
	await look_for("Stash")
	await press_interact()
	ok("the Clan Stash opens", c.stash.ui_open() and c.ui_open())
	p.player.take_weapon("m4", 2)
	p.player.equip_weapon("m4")
	ok("and takes a gun", c.stash.bank_held() and c.stash.stash.size() == 1)
	await press_interact()
	ok("the key closes it again", not c.stash.ui_open())
	p.player.take_weapon("m4", 1)
	p.player.equip_weapon("m4")
	await stand(0, Sites.BENCH + Vector3(0, 0.1, 1.2))
	await look_for("Bench")
	await press_interact()
	await ticks(30)
	ok("the bench opens, and can be heard", c.benches.ui_open() and WorldStimuli._sounds.any(func(what: WorldStimuli.Stimulus) -> bool: return what.kind == Kind.TOOLS and what.until > WorldStimuli.now()), c.offered())
	# Off, and everything that hangs on it in that very moment.
	c.set_power(0, false)
	var left: Dictionary = c.signature(0)
	ok("a blackout stops the lot at once", not engine.humming() and not engine.smoking() and engine.shaken() == 0.0 and not glows(base["floods"][0].get_node("Heads/LensA")) and not base["floods"][0].get_node("Heads/Beam").visible and not base["lamps"][0].get_node("Light").visible)
	ok("the bench shuts with it", not c.benches.ui_open() and not p.player.overlay_locked)
	ok("no light and no engine is left to find", left["light"] == 0.0 and left["noise"] < 20.0, left)


func _check_disk() -> void:
	c.set_power(0, true)
	c.claim(2, "HAWK", 1)
	var kept := FileAccess.get_file_as_string(FILE)
	ok("claims and stash are in the check's own file", kept.contains("WOLF") and kept.contains("HAWK") and kept.contains("m4") and c.stash.stash_path == FILE)
	for base in c.bases:
		base["mine"] = {}
		c._settle(c.index_of(base["id"]))
	c.stash.stash.clear()
	ok("forgotten in memory", not c.claimed(0) and not c.claimed(2) and not c.bases[0]["generator"].running)
	c.load_claims()
	c.stash.load_stash()
	ok("read back: tag, colour, power and stash", c.bases[0]["tag"] == "WOLF" and c.bases[0]["tint"] == 4 and c.powered(0) and c.bases[2]["tag"] == "HAWK" and not c.powered(2) and c.stash.stash.size() == 1 and int(c.stash.stash[0]["rarity"]) == 2, c.stash.stash)
	c.stash.save_stash()
	c.save_claims()
	c.load_claims()
	ok("neither writes over the other", c.claimed(2) and FileAccess.get_file_as_string(FILE).contains("m4"))
	print("The parse errors that follow are the damaged files of this check.")
	for junk: String in ["", "{ not json", "[1,2]", '{"bases:local": {"farmhouse": 7, "watchtower": {"tag": "<>", "tint": "x", "power": 3}}}']:
		var file := FileAccess.open(FILE, FileAccess.WRITE)
		file.store_string(junk)
		file.close()
		c.load_claims()
		if c.claimed(0) or c.claimed(1):
			ok("a damaged file claims nothing", false, junk)
	var file := FileAccess.open(FILE, FileAccess.WRITE)
	file.store_string(kept)
	file.close()
	c.load_claims()
	ok("a damaged file does no harm", c.claimed(0) and c.claimed(2))
	c.release(2)
	c.set_power(0, false)


# The signature

func _check_signature() -> void:
	hour(23.0)
	await stand(0, Vector3(0, 0.3, 4))
	WorldStimuli.skip(8.0)
	await both(3)
	ok("lights out and standing still is silent", c.hud.level == Hud.Level.SILENT and c.hud.said().contains("SILENT") and c.hud.said().contains("BLACKOUT"), c.hud.said())
	WorldStimuli.footstep(p.player.global_position, true, false, p.player)
	await both(2)
	ok("creeping stays silent", c.hud.level == Hud.Level.SILENT, c.hud.said())
	WorldStimuli.footstep(p.player.global_position, false, false, p.player)
	await both(2)
	ok("walking is heard a little", c.hud.level == Hud.Level.LOW, c.hud.said())
	WorldStimuli.gunshot("glock", p.player.global_position, true, p.player)
	await both(2)
	ok("a suppressed pistol keeps it low", c.hud.level == Hud.Level.LOW, c.hud.said())
	WorldStimuli.gunshot("glock", p.player.global_position, false, p.player)
	await both(2)
	ok("a bare one does not", c.hud.level == Hud.Level.LOUD and c.hud.said().contains("LOUD & LIT"), c.hud.said())
	WorldStimuli.skip(8.0)
	WorldStimuli.lure(77, p.player.global_position, 60.0, 5.0)
	await both(2)
	ok("nor does a road flare", c.hud.level == Hud.Level.LOUD, c.hud.said())
	WorldStimuli.drop_lure(77)
	var fire := Node3D.new()
	fire.set_script(load("res://scripts/world_gen/placeable_campfire.gd"))
	fire.setup(1, 0)
	p.add_child(fire)
	fire.global_position = p.zone.to_global(c.spot_of(0, Vector3(3, 0, 5)))
	WorldStimuli.skip(1.0)
	await both(3)
	ok("a campfire gives a dark base away", c.signature(0)["light"] >= Bases.FIRE_GLOW and c.exposure() == 1.0, c.signature(0))
	fire.queue_free()
	WorldStimuli.skip(8.0)
	await ticks(3)
	c.set_power(0, true)
	await both(3)
	var night: Dictionary = c.signature(0)
	ok("full power at night is loud and lit", c.hud.level == Hud.Level.LOUD and c.hud.said().contains("POWER ON") and night["light"] > 100.0 and night["noise"] > 60.0, c.hud.said())
	hour(12.5)
	await both(3)
	var day: Dictionary = c.signature(0)
	ok("the same base by day carries far less", day["light"] < night["light"] * 0.4 and day["noise"] < night["noise"], [day, night])
	hour(23.0)
	await stand(0, Vector3(0, 0.3, 30))
	ok("the plate goes away outside the walls", c.hud.said() == "", c.hud.said())


# The siege. Real zombies, and nothing told where to go.

func _check_siege() -> void:
	hour(23.0)
	clear_all()
	c.set_power(0, false)
	# The player keeps well out of the way, further off than any zombie notices a person.
	await stand(0, Vector3(-48, 0.3, 0))
	WorldStimuli.skip(8.0)
	var far := spawn(0, Vector3(70, 0, 5.5))
	far.chase_speed = 5.0
	p.player.set_meta(&"crouching", true)
	await ticks(50)
	ok("a dark base draws nobody", far._lure_left == 0.0 and not far._chasing and outside(0, far) > 50.0, outside(0, far))
	c.set_power(0, true)
	var fence := spawn(0, Vector3(14.6, 0, 5.5))
	fence.player = p.player
	var began := outside(0, far)
	var longest := 0.0
	var last := far.global_position
	var walked := 0.0
	var broken := false
	var drawn := Vector3.INF  # What it first set out for.
	var engine: Node3D = c.bases[0]["generator"]
	for t in 420:
		await get_tree().physics_frame
		p.player.health = 100.0
		var step := far.global_position.distance_to(last)
		longest = maxf(longest, step)
		walked += step
		last = far.global_position
		if far._lure_left > 0.0 and not drawn.is_finite():
			drawn = far._lure
		broken = broken or p.no_fake.fences.any(func(part: Node3D) -> bool: return part.broken and c.base_at(part.spot) == 0)
	ok("full power brings one in from 60 m off", outside(0, far) < began - 15.0, "%.0f m to %.0f m" % [began, outside(0, far)])
	ok("on its own feet, never faster than it runs", longest < 5.6 / 60.0 * 2.2 and walked > 15.0, "%.3f m in its longest step" % longest)
	var lit_by: Array = c.bases[0]["floods"] + c.bases[0]["lamps"] + [engine]
	ok("it sets out for a lamp or the engine, not for the player", lit_by.any(func(thing: Node3D) -> bool: return Vector2(thing.global_position.x - drawn.x, thing.global_position.z - drawn.z).length() < 0.5) and drawn.distance_to(p.player.global_position) > 20.0, p.zone.to_local(drawn))
	ok("one at the fence breaks through towards the light", broken, local_of(0, fence))
	# Out go the lights, and with everyone lying low there is nothing left to come to.
	fence.queue_free()
	p._zombies.erase(fence.arena_id)
	c.set_power(0, false)
	await stand(0, Vector3(-3, 0.3, -5))
	WorldStimuli.skip(8.0)
	await ticks(3)
	var near := spawn(0, Vector3(4, 0, 9))
	near.player = p.player
	await ticks(20)
	ok("lying low in the dark hides whoever does", c.exposure() < 0.4 and not near._chasing, "%.2f, %.0f m" % [c.exposure(), near.global_position.distance_to(p.player.global_position)])
	var kept_on := outside(0, far)
	for i in 60 * 45:  # It looks round for a while where it was going.
		await get_tree().physics_frame
		p.player.health = 100.0
		if far._lure_left <= 0.0 and not far._chasing and not far.wits.searching():
			break
	ok("the one on its way loses interest", far._lure_left == 0.0 and not far._chasing, [far._lure_left, kept_on, outside(0, far)])
	var strayed: float = far.global_position.distance_to(far.home)
	for i in 60 * 8:
		await get_tree().physics_frame
		p.player.health = 100.0
		if far.global_position.distance_to(far.home) < strayed - 1.0:
			break
	ok("and turns back for home", far.global_position.distance_to(far.home) < strayed - 0.2, [strayed, far.global_position.distance_to(far.home)])
	p.player.remove_meta(&"crouching")
	c.set_power(0, true)
	near.global_position = p.player.global_position + Vector3(0, 0.1, -5)  # Not with the house between them.
	near._wander_dir = Vector3.BACK  # It walks and looks their way.
	near._wander_t = 3.0
	near.velocity = Vector3.ZERO
	for i in 60:
		if near._chasing:
			break
		await ticks(1)
	ok("under the lamps the same one sees them", c.exposure() == 1.0 and near._chasing, [c.exposure(), near.wits.mood, near.global_position.distance_to(p.player.global_position)])
	near.queue_free()
	far.queue_free()
	p._zombies.clear()
	# One that gets to the engine beats it until the breaker trips.
	await stand(0, Vector3(-3, 0.3, -5))
	var brute := spawn(0, Vector3(10.0, 0, -4))
	brute.player = p.player
	var hurt := false
	for t in 200:
		await get_tree().physics_frame
		p.player.health = 100.0
		hurt = hurt or engine.health < engine.HEALTH
		if hurt:
			break
	ok("a zombie at the generator beats on it", hurt, [engine.health, local_of(0, brute)])
	engine.strike(Vector3.ZERO, Vector3.ZERO, 50.0, &"shot")
	ok("the clan's own bullets glance off", c.powered(0))
	engine.hurt(engine.HEALTH)
	ok("enough of it trips the breaker", not c.powered(0) and c.hud.announced().contains("TRIPPED") and not engine.is_in_group("breakable"), c.hud.announced())
	c.set_power(0, true)
	ok("which can be thrown again", c.powered(0) and engine.health == engine.HEALTH)
	brute.queue_free()
	p._zombies.clear()
	clear_all()


# Dawn Survived

func _night(from: float, to: float, step := 0.3) -> void:
	var at := from
	while at < to:
		hour(fposmod(at, 24.0))
		p.player.health = 100.0
		await get_tree().process_frame
		await get_tree().process_frame
		at += step


func _check_dawn() -> void:
	var falls: float = c._night.x
	var ends: float = falls + c._night.y
	c.set_power(0, true)
	await stand(0, Vector3(-3, 0.3, -5))
	hour(15.0)
	await ticks(3)
	var xp := Career.dawn_xp
	await _night(falls - 0.6, falls + 4.0)
	ok("the watch starts at nightfall and shows on the plate", not c.watch.is_empty() and c.hud._watch.visible and c.hud._watch.text.contains("DAWN WATCH"), c.hud._watch.text)
	await _night(falls + 4.0, ends + 0.6)
	ok("a night held under power is Dawn Survived", Career.dawns_held == 1 and Career.dawn_xp == xp + Bases.DAWN_XP and c.watch.is_empty(), [Career.dawns_held, Career.dawn_xp])
	ok("the screen says so", c.hud.announced().contains("DAWN SURVIVED") and c.prompt.toasts().size() > 0 and "%s" % c.prompt.toasts()[-1] == "Dawn Survived  +%d XP" % Bases.DAWN_XP, c.hud.announced())
	hour(15.0)
	await ticks(3)
	await _night(falls - 0.3, falls + 3.0)
	c.set_power(0, false)
	await ticks(2)
	c.set_power(0, true)
	ok("losing the breaker ends the watch", c.watch.is_empty() and c._watch_spent)
	await _night(falls + 3.0, ends + 0.6, 0.45)
	ok("and that night earns nothing", Career.dawns_held == 1)
	hour(15.0)
	await ticks(3)
	await _night(falls - 0.3, falls + 1.0)
	hour(fposmod(ends + 0.3, 24.0))
	await both(3)
	ok("nor does a clock that jumps to the morning", Career.dawns_held == 1 and c.watch.is_empty())
	Career.note_dawn(Bases.DAWN_XP)
	Career.note_dawn(Bases.DAWN_XP)
	ok("three of them make a Dawn Warden", Career.title_unlocked("dawn_warden"))
	Career.save()
	Career.reload()
	ok("and the career keeps them", Career.dawns_held == 3 and Career.dawn_xp == 3 * Bases.DAWN_XP)


# Friends, without a server

func _check_friends() -> void:
	c.accept(501, [[1, "OWL", 2, 1], [0, "THIEF", 1, 0]])
	ok("a friend's base stands claimed and lit here too", c.claimed(1) and c.powered(1) and not c.is_mine(1) and c.bases[1]["generator"].running and c.markers()[1]["tag"] == "OWL")
	ok("but not one that is ours", c.is_mine(0) and c.bases[0]["tag"] == "WOLF")
	ok("nor can it be claimed over them", not c.claim(1, "WOLF", 0))
	for junk: Variant in [null, 7, "x", [1], [[1]], [["a", 2, 3, 4]], [[99, "OWL", 0, 1]], [[1, {}, [], null]]]:
		c.accept(502, junk)
	ok("nonsense from a friend is dropped", (c._friends.get(502, {}) as Dictionary).is_empty())
	c.set_power(0, true)
	c.accept_flip({"i": 0.0, "on": false}, c.spot_of(0, Vector3(0, 0, 60)), false)
	ok("nobody throws our breaker from down the road", c.powered(0))
	c.accept_flip({"i": 0.0, "on": false}, c.spot_of(0, Sites.BREAKER), false)
	ok("a friend beside it may", not c.powered(0))
	c._tick_friends(0.0)
	ok("a friend who leaves takes their claim along", not c.claimed(1) and not c.bases[1]["generator"].running)


func _check_giving_up() -> void:
	c.set_power(0, true)
	c.release(0)
	ok("a base can be given up", not c.claimed(0) and not c.bases[0]["generator"].running and not c.bases[0]["banner"].get_node("Cloth").visible)
	c.claim(0, "WOLF", 0)
	c.wipe()
	ok("wiping clears claims, stash and file", not c.claimed(0) and c.stash.stash.is_empty() and not FileAccess.file_exists(FILE))
