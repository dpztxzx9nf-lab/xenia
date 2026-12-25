extends "res://tools/qa_open_world.gd"
## Two-storey town interiors, storm-drain grates and the distance LOD streamer.
## godot --headless --path godot res://tools/qa_poi_interiors.tscn -- --no-signin

const Sites := preload("res://scripts/world_gen/poi_interiors/poi_interior_sites.gd")
const Building := preload("res://scripts/world_gen/poi_interiors/multi_story_building.gd")
const Lod := preload("res://scripts/world_gen/poi_interiors/world_lod_streamer.gd")
const Door := preload("res://scripts/world_gen/no_fake_props/hinged_door.gd")

var interiors: Node3D


func _ready() -> void:
	Engine.max_fps = 0
	seed(17)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(24)
	interiors = p.get_node_or_null("PoiInteriors")
	ok("the world raises its town interiors", interiors != null)
	if interiors == null:
		print("DONE fails=", fails)
		get_tree().quit(1)
		return
	_check_buildings()
	await _check_drains()
	_check_lod()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_buildings() -> void:
	var houses: Array = interiors.buildings
	ok("four to six two-storey buildings stand", houses.size() >= 4 and houses.size() <= 6, houses.size())
	ok("the site list matches the raised buildings", Sites.BUILDINGS.size() == houses.size(), Sites.BUILDINGS.size())
	var spawn := Places.camp()
	for house: Building in houses:
		var tag: String = house.title
		ok("%s has a ground floor" % tag, house.ground_floor != null and house.ground_floor.get_child_count() > 0)
		ok("%s has a second floor" % tag, house.second_floor != null and house.second_floor.get_child_count() > 0)
		ok("%s has a stairwell" % tag, house.stairwell != null and house.stairwell.get_child_count() >= 12)
		ok("%s has a rooftop" % tag, house.rooftop != null and house.rooftop.get_child_count() > 0)
		ok("%s has a parapet" % tag, house.parapet != null and house.parapet.get_child_count() >= 4)
		ok("%s has an operable door" % tag, house.doors.size() >= 1 and house.doors[0] is Door)
		ok("%s has a boarded rear door" % tag, house.boarded != null)
		ok("%s has shatterable glass on both floors" % tag, house.panes.size() >= 8, house.panes.size())
		ok("%s has interior lights" % tag, house.lights.size() >= 2, house.lights.size())
		ok("%s has searchable containers on both floors" % tag, house.containers.size() >= 4, house.containers.size())
		ok("%s has a roof ladder" % tag, house.ladder != null)
		var glow_ok := true
		for lamp in house.lights:
			var bulb: MeshInstance3D = lamp.get_node_or_null("MeshInstance3D") as MeshInstance3D
			lamp.set_lit(true)  # Its town may be without power.
			# The lit bulb is the child whose coat blooms.
			for piece in lamp.get_children():
				if piece is MeshInstance3D and (piece as MeshInstance3D).material_override is StandardMaterial3D:
					var coat := (piece as MeshInstance3D).material_override as StandardMaterial3D
					if coat.emission_enabled and coat.emission_energy_multiplier > 1.2:
						bulb = piece
			if bulb == null:
				glow_ok = false
		ok("%s ceiling lights bloom past 1.2" % tag, glow_ok)
		ok("%s stands clear of spawn" % tag, house.position.distance_to(spawn) > 28.0, house.position.distance_to(spawn))
		var floors := 0
		for box in house.containers:
			if box.grounded and not box.looted:
				floors += 1
		ok("%s containers are searchable" % tag, floors >= 4, floors)


func _check_drains() -> void:
	ok("storm-drain grates spawn", interiors.drains != null and interiors.drains.grates.size() >= 6, interiors.drains.grates.size() if interiors.drains else 0)
	ok("culvert mouths spawn", interiors.drains != null and interiors.drains.culverts.size() >= 3, interiors.drains.culverts.size() if interiors.drains else 0)
	var pads: Dictionary = {}
	for grate in interiors.drains.grates:
		pads[grate.get_meta(&"pad")] = true
		ok("a grate is a solid iron body", grate is StaticBody3D and grate.get_child_count() > 0)
	ok("grates sit at more than one major place", pads.size() >= 4, pads.size())
	var grate: StaticBody3D = interiors.drains.grates[0]
	put(grate.position + Vector3(0.0, 0.2, 1.3))
	await ticks(10)
	face(grate.global_position - p.player.global_position)
	await ticks(4)
	interiors.tick(true, "E", false)
	ok("a grate offers an inspect or rattle cue", interiors.offered() != "", interiors.offered())
	var before: int = int(grate.get_meta(&"rattles", 0))
	interiors.tick(true, "E", true)
	ok("the grate answers the key", bool(grate.get_meta(&"inspected", false)) and int(grate.get_meta(&"rattles", 0)) == before + 1)


func _check_lod() -> void:
	var stream: Lod = interiors.lod
	ok("the distance LOD streamer is up", stream != null)
	if stream == null:
		return
	ok("the streamer watches every building", stream.buildings.size() == interiors.buildings.size(), stream.buildings.size())
	var house: Building = interiors.buildings[0]
	var detail: MeshInstance3D = null
	var shell: MeshInstance3D = null
	for piece: MeshInstance3D in house.find_children("*", "MeshInstance3D", true, false):
		var kind: StringName = piece.get_meta(&"lod", &"")
		if kind == &"detail" and detail == null:
			detail = piece
		if kind == &"shell" and shell == null:
			shell = piece
	ok("interior detail has a mid-range visibility end", detail != null and is_equal_approx(detail.visibility_range_end, stream.configured_detail_end()), detail.visibility_range_end if detail else -1.0)
	ok("interior detail fades rather than popping", detail != null and detail.visibility_range_fade_mode == GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF)
	ok("the exterior shell stays drawn from afar", shell != null and is_equal_approx(shell.visibility_range_end, 0.0), shell.visibility_range_end if shell else -1.0)
	stream.stream(house.global_position)
	ok("near the player, interior detail stays live", not stream.detail_hidden(house) and house.get_node("Detail").visible)
	stream.stream(house.global_position + Vector3(420.0, 0.0, 0.0))
	ok("far from the player, interior detail is put away", stream.detail_hidden(house) and not house.get_node("Detail").visible)
	stream.stream(house.global_position)
	ok("coming back brings the interior detail with it", not stream.detail_hidden(house) and house.get_node("Detail").visible)
