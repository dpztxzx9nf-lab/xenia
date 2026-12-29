extends "res://tools/qa_no_fake_props.gd"
## What fills the country between the places, played alone: the railway loop and its level
## crossings, the power line beside the highways and the stops along them.
## timeout 90 godot --headless --path godot res://tools/qa_world_density.tscn -- --no-signin
## Add --part=rail, poles, layout or stops to run one part of it.

const Manager := preload("res://scripts/world_gen/density/world_density_manager.gd")
const Plan := preload("res://scripts/world_gen/density/density_plan.gd")
const Network := preload("res://scripts/world_gen/density/power_pole_network.gd")
const Barrel := preload("res://scripts/world_gen/interactive_props/fuel_barrel.gd")
const BaseSites := preload("res://scripts/world_gen/clan_base_sites.gd")
const Landmarks := preload("res://scripts/world_gen/horizon_landmarks.gd")
const Wrecks := preload("res://scripts/world_gen/searchable_wrecks.gd")

const TOWNS: Array[StringName] = [&"main_street", &"timber_lodge", &"airfield", &"kelp_bay_port"]

var d: Manager
var field: WorldField


func _ready() -> void:
	Engine.max_fps = 0
	seed(11)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	n = p.no_fake
	n.dice.seed = 4
	field = p.zone.field
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(20)
	d = p.get_node_or_null("WorldDensity")
	ok("the open world puts it up", d != null and d.rail != null and d.poles != null and d.stops != null)
	if d:
		if _part("rail"):
			_check_loop()
			await _check_track()
			await _check_crossings()
		if _part("layout"):
			_check_layout()
		if _part("poles"):
			_check_line()
			await _check_poles()
		if _part("stops"):
			for stop in d.stops.stops:
				await _check_stop(stop)
			await _check_shift()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func ground(at: Vector3) -> float:
	return field.height_at(at.x, at.z)


## What stands between two places in world metres.
func between(from: Vector3, to: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(p.zone.to_global(from), p.zone.to_global(to), 1)
	ray.exclude = [p.player.get_rid()]
	return p.get_world_3d().direct_space_state.intersect_ray(ray)


## One round at a place, from in front of the player, with the damage it does.
func hit_with(from: Vector3, at: Vector3, weapon := "m4") -> Node:
	var target := shoot(from, at, weapon)
	if target:
		p.player._hurt_combat_target(target, float(Weapons.spec(weapon)["damage"]), p.player._picked_zone)
	return target


# The railway

func _check_loop() -> void:
	var plan := d.plan
	var count := plan.rail_count()
	var longest := 0.0
	var steepest := 0.0
	var sharpest := 0.0
	var lowest := INF
	var ramps := INF
	var highest := 0.0
	for i in count:
		var a := plan.rail_point(i)
		var c := plan.rail_point(i + 1)
		longest = maxf(longest, a.distance_to(c))
		steepest = maxf(steepest, absf(c.y - a.y) / Vector2(c.x - a.x, c.z - a.z).length())
		sharpest = maxf(sharpest, absf((plan.rail_flat(i) - plan.rail_flat(i - 1)).angle_to(plan.rail_flat(i + 1) - plan.rail_flat(i))))
		highest = maxf(highest, plan.fill(i))
		# Under the paving at a crossing, and over the ground everywhere else.
		if field.roads.gap_at(a.x, a.z) > WorldRoadSplines.VERGE + 2.0:
			# It comes down to the paving over the last few points before a crossing.
			if plan.crossings.any(func(row: Dictionary) -> bool: return absi(row["i"] - i) <= 5):
				ramps = minf(ramps, plan.fill(i))
			else:
				lowest = minf(lowest, plan.fill(i))
	ok("the railway is a closed loop", count > 1000 and plan.rail_point(count).is_equal_approx(plan.rail_point(0)) and longest < Plan.RAIL_STEP * 1.05, "%d points, longest step %.2f m" % [count, longest])
	ok("that goes right round the island", plan.rail_length() > 20000.0, "%.0f m" % plan.rail_length())
	var turned := 0.0
	for i in count:
		turned += (plan.rail_flat(i) - plan.rail_flat(i - 1)).angle_to(plan.rail_flat(i + 1) - plan.rail_flat(i))
	ok("once, without crossing itself", absf(absf(turned) - TAU) < 0.01 and _never_meets_itself(), rad_to_deg(turned))
	ok("clear of the ground all the way", lowest > 0.3 and ramps > 0.0, "%.2f m at least, %.2f m beside a crossing, %.1f m at most" % [lowest, ramps, highest])
	ok("with no hill too steep and no bend too tight", steepest < 0.12 and sharpest < 0.13, [steepest, sharpest])
	ok("a train can be put anywhere on it", plan.rail_transform(plan.rail_length() + 7.0).origin.distance_to(plan.rail_transform(7.0).origin) < 0.05 and plan.rail_transform(-5.0).origin.distance_to(plan.rail_transform(plan.rail_length() - 5.0).origin) < 0.05)
	for id in TOWNS:
		var pad := field.poi(id)
		var near_by := INF
		for i in count:
			near_by = minf(near_by, plan.rail_flat(i).distance_to(Vector2(pad["x"], pad["z"])))
		ok("it passes %s without going through it" % id, near_by > pad["inner"] and near_by < 600.0, "%.0f m from the middle" % near_by)


func _never_meets_itself() -> bool:
	# In a grid, so that only near pieces are compared.
	var cells := {}
	for i in d.plan.rail_count():
		var at := d.plan.rail_flat(i)
		var cell := Vector2i(floori(at.x / 24.0), floori(at.y / 24.0))
		for y in range(-1, 2):
			for x in range(-1, 2):
				for other: int in cells.get(cell + Vector2i(x, y), []):
					var gap := posmod(i - other, d.plan.rail_count())
					if mini(gap, d.plan.rail_count() - gap) > 8 and d.plan.rail_flat(other).distance_to(at) < 20.0:
						return false
		if not cells.has(cell):
			cells[cell] = []
		cells[cell].append(i)
	return true


func _check_track() -> void:
	var best := 0
	for i in d.plan.rail_count():
		if d.plan.fill(i) > d.plan.fill(best):
			best = i
	for row: Array in [["on ballast", 60], ["on a trestle", best]]:
		var i: int = row[1]
		var at := d.plan.rail_point(i)
		put(at + Vector3.UP * 0.6)
		d.rail.flush()
		await ticks(4)
		var piece = d.rail.stretches[i / d.rail.STRETCH]
		ok("%s: the track is up" % row[0], piece.node != null and piece.body != null and piece.node.visible)
		if piece.node == null:
			continue
		var crowd: MultiMeshInstance3D = piece.node.get_node("Sleepers")
		var steps: int = piece.last - piece.first
		ok("%s: sleepers in one crowd, seen only close by" % row[0], crowd.multimesh.instance_count >= steps * 7 and crowd.visibility_range_end > 0.0 and crowd.visibility_range_end < 400.0, crowd.multimesh.instance_count)
		ok("%s: rails and ballast stop being drawn far away" % row[0], piece.node.find_children("*", "MeshInstance3D", true, false).all(func(one: Node) -> bool: return one.visibility_range_end > 0.0))
		var under := between(at + Vector3.UP * 2.0, at + Vector3.DOWN * 1.0)
		ok("%s: and it carries whoever stands on it" % row[0], under.get("collider") == piece.body and absf(p.zone.to_local(under["position"]).y - at.y) < 0.1, under.get("position"))
		await until(func() -> bool: return p.player.is_on_floor(), 1.0)
		ok("%s: the player too" % row[0], p.player.is_on_floor() and absf(here().y - at.y) < 0.4, here().y - at.y)
	put(d.plan.rail_point(60) + Vector3(0, 0.6, 0))
	d.rail.flush()
	await ticks(2)
	ok("only what is near is kept", d.rail.stretches[best / d.rail.STRETCH].node == null, d.rail.stretches.filter(func(one: Object) -> bool: return one.node != null).size())


func _check_crossings() -> void:
	var rows := d.rail.crossings
	var highways := rows.filter(func(row: Dictionary) -> bool: return row["kind"] == WorldRoadSplines.Kind.HIGHWAY)
	ok("it meets the highways at level crossings", highways.size() >= 3, rows.map(func(row: Dictionary) -> StringName: return row["road"]))
	for row in rows:
		var title := "crossing %s" % row["road"]
		var planned := d.plan.crossings[row["index"]]
		var at: Vector3 = row["at"]
		put(at + planned["way"] * 9.0 + Vector3.UP * 0.4)
		d.rail.flush()
		await ticks(3)
		var rails := d.plan.rail_point(planned["i"]).lerp(d.plan.rail_point(planned["i"] + 1), planned["part"])
		ok("%s: the rails are flush with the road" % title, Vector2(rails.x - at.x, rails.z - at.z).length() < 0.1 and absf(rails.y + d.rail.SLEEPER.y - ground(at)) < 0.15, rails.y - ground(at))
		# Down the lane, over the track: nothing taller than a kerb.
		var right := Vector3(-planned["way"].z, 0, planned["way"].x)
		var worst := 0.0
		for lane: float in [-1.0, 1.0]:
			var was := INF
			for k in range(-40, 41):
				var spot: Vector3 = at + planned["way"] * k * 0.2 + right * lane * planned["half"] * 0.5
				var met := between(Vector3(spot.x, at.y + 3.0, spot.z), Vector3(spot.x, at.y - 3.0, spot.z))
				var y: float = p.zone.to_local(met["position"]).y if met else INF
				if was != INF:
					worst = maxf(worst, absf(y - was))
				was = y
		ok("%s: and a car drives over them" % title, worst < 0.16, "%.3f m" % worst)
		var signs: Array = row["node"].find_children("Lens*", "MeshInstance3D", true, false)
		ok("%s: a crossbuck with two red lamps for each way" % title, signs.size() == 4 and row["lamps"].size() == 4, signs.size())
		var off_road := true
		for lens: MeshInstance3D in signs:
			var spot: Vector3 = d.to_local(lens.global_position)
			off_road = off_road and field.roads.gap_at(spot.x, spot.z) > 0.5
		ok("%s: beside the road, not on it" % title, off_road)
		var paints: Array[StandardMaterial3D] = []
		for lens: MeshInstance3D in signs.slice(0, 2):
			paints.append(lens.material_override)
		var turns := [false, false]
		var most := 0.0
		var both := false
		for i in 80:
			await get_tree().physics_frame
			for k in 2:
				turns[k] = turns[k] or paints[k].emission_energy_multiplier > 1.2
				most = maxf(most, paints[k].emission_energy_multiplier)
			both = both or (paints[0].emission_energy_multiplier > 1.2 and paints[1].emission_energy_multiplier > 1.2)
			if turns[0] and turns[1]:
				break
		ok("%s: they flash in turn, bright enough to glow" % title, turns[0] and turns[1] and not both and most > 1.2 and paints[0].emission.r > 0.6 and paints[0].emission.g < 0.2, most)
	var heard_of := []
	var hear := func(index: int, active: bool) -> void: heard_of.append([index, active])
	d.rail.crossing_changed.connect(hear)
	d.rail.set_active(0, false)
	ok("a crossing can be switched off", not d.rail.is_active(0) and rows[0]["lamps"].all(func(lens: MeshInstance3D) -> bool: return lens.material_override.emission_energy_multiplier < 0.1))
	d.rail.set_active(0, true)
	ok("and on again, and says so", d.rail.is_active(0) and heard_of == [[0, false], [0, true]], heard_of)
	d.rail.crossing_changed.disconnect(hear)


# Nothing where something else is

func _check_layout() -> void:
	var stops := d.stops.stops
	var gas := stops.filter(func(stop: Dictionary) -> bool: return stop["kind"] == Plan.Stop.GAS)
	ok("three or four filling stations", gas.size() in [3, 4], gas.size())
	for kind: int in Plan.Stop.values():
		var some := stops.filter(func(stop: Dictionary) -> bool: return stop["kind"] == kind)
		ok("%s: at least two" % Plan.Stop.keys()[kind].to_lower(), some.size() >= 2, some.size())
	var reached := {}
	for stop in d.plan.stops:
		reached[stop["road"]] = true
	ok("some beside every road but the nine to the new places", reached.size() == field.roads.lines.size() - 9, reached.keys())
	# From every side of every pole, so across the edges of the squares they are looked up in too.
	var missed := 0
	for pole in d.plan.poles:
		for turn in 8:
			var off := Vector2.from_angle(turn * TAU / 8.0) * (Plan.MOST_ASKED + 0.4)
			missed += int(not d.plan.is_taken(pole["at"].x + off.x, pole["at"].z + off.y, Plan.MOST_ASKED))
	ok("the widest radius asked for finds every pole", missed == 0, missed)
	var spawn: Vector3 = p.zone.to_local(p.player.spawn_point)
	for stop in stops:
		var area: Rect2 = Plan.GROUNDS[stop["kind"]]
		var reach := area.size.length() * 0.5
		var at: Vector3 = stop["at"]
		var close: Array = []
		for pad in field.pads:
			var gap: float = Vector2(pad["x"] - at.x, pad["z"] - at.z).length() - pad["inner"] - reach
			if gap < 0.0:
				close.append([pad["id"], gap])
		for site in BaseSites.SITES:
			var pad := field.poi(site["pad"])
			if Vector2(pad["x"] + site["at"].x - at.x, pad["z"] + site["at"].y - at.z).length() < reach + BaseSites.HALF.length():
				close.append(site["id"])
		for spot: Vector2 in [Landmarks.RADAR, Landmarks.HANGAR, Landmarks.FREIGHTER, Landmarks.OVERPASS, Landmarks.MEADOW]:
			if spot.distance_to(Vector2(at.x, at.z)) < reach + 60.0:
				close.append(spot)
		for other in stops:
			if other != stop and other["at"].distance_to(at) < 200.0:
				close.append(other["id"])
		if spawn.distance_to(at) < 150.0:
			close.append("spawn")
		ok("%s: far from every place, base and landmark, and from the spawn" % stop["id"], close.is_empty(), close)
		var on_road := 0
		var on_rail := 0
		for x in 12:
			for z in 9:
				var spot: Vector3 = stop["frame"] * Vector3(area.position.x + area.size.x * x / 11.0, 0, area.position.y + area.size.y * z / 8.0)
				on_road += int(field.roads.gap_at(spot.x, spot.z) < 0.0)
				for k in range(0, d.plan.rail_count(), 4):
					on_rail += int(absf(d.plan.rail_x[k] - spot.x) < 22.0 and absf(d.plan.rail_z[k] - spot.z) < 22.0)
		ok("%s: off the road and the railway" % stop["id"], on_road == 0 and on_rail == 0, [on_road, on_rail])
	var hit: Array = []
	for i in d.plan.rail_count():
		var at := d.plan.rail_flat(i)
		for pad in field.pads:
			if at.distance_to(Vector2(pad["x"], pad["z"])) < pad["inner"]:
				hit.append(pad["id"])
		for site in BaseSites.SITES:
			var pad := field.poi(site["pad"])
			if at.distance_to(Vector2(pad["x"], pad["z"]) + site["at"]) < BaseSites.HALF.length() + 12.0:
				hit.append(site["id"])
		for spot: Vector2 in [Landmarks.RADAR, Landmarks.HANGAR, Landmarks.FREIGHTER, Landmarks.OVERPASS, Landmarks.MEADOW]:
			if at.distance_to(spot) < 45.0:
				hit.append(spot)
		if at.distance_to(Vector2(spawn.x, spawn.z)) < 100.0:
			hit.append("spawn")
	ok("the railway keeps clear of every place, base and landmark, and of the spawn", hit.is_empty(), hit)
	var trees := 0
	for i in range(0, d.plan.rail_count(), 7):
		var at := d.plan.rail_flat(i)
		trees += int(not Plan.clears(field, at.x, at.y, 2.0))
	ok("and nothing grows on it", trees == 0, trees)


# The power line

func _check_line() -> void:
	var line := d.poles
	var roads := {}
	var on_road := 0
	for pole in line.poles:
		var row := d.plan.poles[pole["index"]]
		roads[row["road"]] = roads.get(row["road"], 0) + 1
		on_road += int(field.roads.gap_at(pole["at"].x, pole["at"].z) < 1.0)
	var highways: Array = field.roads.lines.filter(func(road: Dictionary) -> bool: return road["kind"] == WorldRoadSplines.Kind.HIGHWAY)
	ok("poles stand along every highway", line.poles.size() > 200 and highways.all(func(road: Dictionary) -> bool: return roads.get(road["id"], 0) >= 8), roads)
	ok("and never on a road", on_road == 0, on_road)
	var longest := 0.0
	for span in d.plan.spans:
		longest = maxf(longest, line.poles[span.x]["at"].distance_to(line.poles[span.y]["at"]))
	ok("wires join nearly all of them", d.plan.spans.size() > line.poles.size() - 16 and longest < Plan.LONGEST_SPAN, [d.plan.spans.size(), longest])
	var crowds: Array = line.find_children("*", "MultiMeshInstance3D", false, false)
	var drawn := 0
	for crowd: MultiMeshInstance3D in crowds:
		drawn += crowd.multimesh.instance_count if crowd.name.begins_with("Poles") else 0
	ok("drawn in crowds, out to a distance", drawn == line.poles.size() and crowds.all(func(crowd: MultiMeshInstance3D) -> bool: return crowd.visibility_range_end > 0.0), [crowds.size(), drawn])
	var box: AABB = crowds[0].multimesh.mesh.get_aabb()
	ok("each with crossarms high up", box.size.x > 2.4 and box.end.y > 9.0 and box.position.y < -0.5, box)
	var slack := true
	var lowest := INF
	for shown in line.wires:
		slack = slack and shown.mesh.get_surface_count() == 1 and shown.visibility_range_end > 0.0
		var spots: PackedVector3Array = shown.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for k in range(0, spots.size(), 7):
			var at := spots[k] + shown.position
			lowest = minf(lowest, at.y - ground(at))
	ok("the wires hang clear of the ground", slack and lowest > 3.0, lowest)
	ok("streetlamps all along", line.lamps.size() > 80, line.lamps.size())


func _check_poles() -> void:
	var line := d.poles
	var with_lamp: Array = line.poles.filter(func(row: Dictionary) -> bool: return row["lamp"] != null and row["index"] > 20)
	var pole: Dictionary = with_lamp[0]
	var i: int = pole["index"]
	var out: Vector3 = d.plan.poles[i]["out"]
	var lamp: Network.Lamp = pole["lamp"]
	put(pole["at"] + out * 6.0 + Vector3.UP * 0.4)
	p.zone.atmosphere.sync_clock(2700.0)
	p.zone.atmosphere.snap()
	await ticks(4)
	line.refresh_lamps()
	ok("a pole is solid wood", between(pole["at"] + out * 2.0 + Vector3.UP * 1.5, pole["at"] - out * 2.0 + Vector3.UP * 1.5).get("collider") == pole["body"] and pole["body"].get_meta(&"surface") == "wood")
	ok("its lamp is lit after dark, warm and bright enough to glow", lamp.light.visible and lamp.light.light_energy > 0.2 and lamp.light.light_color.r > lamp.light.light_color.b and lamp._lens.material_override.emission_energy_multiplier > 1.2, [lamp.light.light_energy, lamp._lens.material_override.emission_energy_multiplier])
	ok("only the nearest few really light the ground", line.lamps.filter(func(one: Node3D) -> bool: return one.light.visible).size() <= Network.REAL_LIGHTS)
	var from: Vector3 = p.player.global_position + Vector3.UP * 1.5
	var met := hit_with(from, lamp.aim_center())
	ok("a shot puts it out", met == lamp and lamp.broken and not lamp.light.visible, met)
	lamp.left = 0.01
	await until(func() -> bool: return not lamp.broken, 1.0)
	await ticks(20)
	ok("and it is mended after a while", not lamp.broken and lamp.light.visible, lamp.left)
	var said := []
	line.pole_changed.connect(func(which: int, state: int) -> void: said.append([which, state]))
	ok("the nearest pole can be asked for", line.pole_near(pole["at"] + out, 3.0) == i)
	ok("a pole takes some harm and stands", not line.damage_pole(i, 40.0) and pole["health"] == 60.0 and pole["state"] == Network.State.STANDING)
	ok("and more knocks it over, lamp and all", line.damage_pole(i, 80.0, out) and pole["state"] == Network.State.LEANING and pole["frame"].basis.y.dot(out) > 0.2 and lamp.broken, pole["frame"].basis.y)
	line.mend_pole(i)
	ok("until it is stood up again", pole["state"] == Network.State.STANDING and pole["health"] == Network.HEALTH and pole["frame"].basis.y.y > 0.999 and not lamp.broken and said == [[i, Network.State.LEANING], [i, Network.State.STANDING]], said)
	p.zone.atmosphere.sync_clock(0.0)
	p.zone.atmosphere.snap()


# The stops

func _check_stop(stop: Dictionary) -> void:
	var id: StringName = stop["id"]
	var frame: Transform3D = stop["frame"]
	put(frame * Vector3(0, 0.5, 8.0))
	var props: Array = stop["fences"] + stop["containers"] + stop["barrels"]
	await until(func() -> bool: return props.all(func(one: Node3D) -> bool: return one.grounded) and stop["wrecks"].all(func(one: Dictionary) -> bool: return one["grounded"]), 4.0)
	var adrift := props.filter(func(one: Node3D) -> bool: return not one.grounded or not one.visible)
	ok("%s: everything stands on something" % id, adrift.is_empty() and stop["wrecks"].all(func(one: Dictionary) -> bool: return one["grounded"]), adrift)
	ok("%s: doors, glass, fences, containers and a wreck" % id, stop["doors"].size() >= 1 and stop["panes"].size() >= 2 and stop["fences"].size() >= 2 and stop["containers"].size() >= 2 and stop["wrecks"].size() >= 1,
		[stop["doors"].size(), stop["panes"].size(), stop["fences"].size(), stop["containers"].size(), stop["wrecks"].size()])
	ok("%s: known to the systems that work them" % id, stop["doors"].all(func(one: Node3D) -> bool: return one in n.doors) and stop["panes"].all(func(one: Node3D) -> bool: return one in n.panes)
		and stop["fences"].all(func(one: Node3D) -> bool: return one in n.fences) and stop["containers"].all(func(one: Node3D) -> bool: return one in n.containers)
		and stop["barrels"].all(func(one: Node3D) -> bool: return one in p.props.barrels) and stop["wrecks"].all(func(one: Dictionary) -> bool: return one in p.wrecks.wrecks))
	# In through the front door.
	var door: Door = near(stop["doors"], frame * Vector3(0, 1, 6))
	await stand(door, 0.0, 1.3)
	await look_for("Open Door")
	if n.offered() == "":
		await turn_to(door.global_transform * Vector3(0, 1.0, 0))
		var d: Variant = Facing.Aim.new(p.player)
		var r2 := p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(d._eye, door.global_transform * Vector3(0, 1.0, 0), 1, [p.player.get_rid()]))
		print("DBG ", id, door.global_position, " me ", door.to_local(p.player.global_position), door.state, door.is_moving(), " cam ", d._from, d._ahead, d._start, " eye ", r2.get("collider"), r2.get("position"), " said ", Facing.said(p), door in n.doors)
	ok("%s: the door has the key" % id, n.offered().ends_with("Open Door"), n.offered())
	await press()
	ok("%s: and opens" % id, await until(func() -> bool: return door.swung() > 1.5, 1.5), door.swung())
	Input.action_press("move_forward")
	await until(func() -> bool: return door.to_local(p.player.global_position).z < -0.8, 1.5)
	Input.action_release("move_forward")
	ok("%s: one can walk in" % id, door.to_local(p.player.global_position).z < -0.7, door.to_local(p.player.global_position))
	door.close()
	var pane: Pane = near(stop["panes"], frame * Vector3(0, 1.5, 6))
	put(n.to_local(pane.global_transform * Vector3(0, 0.2, 2.4)))
	await ticks(2)
	shoot(pane.global_transform * Vector3(0, pane.size.y * 0.5, 2.5), pane.aim_center())
	ok("%s: glass shatters" % id, pane.broken and pane.collision_layer == 0)
	pane.mend()
	var fence: Fence = stop["fences"][1]
	fence.strike(fence.aim_center(), fence.global_basis.z, 999.0, &"ram")
	ok("%s: a fence splinters" % id, fence.broken and fence.collision_layer == 0)
	fence.mend()
	for box: Searchable in stop["containers"]:
		await stand(box, 0.0, Searchable.SIZES[box.kind].z * 0.5 + 0.8)
		await turn_to(box)
		await press()
		ok("%s: the %s is searched with the key" % [id, Searchable.TITLES[box.kind]], box.looted, [n.offered(), box.to_local(p.player.global_position)])
	for wreck: Dictionary in stop["wrecks"]:
		await _search_wreck(id, wreck)
	if stop["kind"] == Plan.Stop.GAS:
		await _check_pump(stop)
		await _check_barrels(stop)
	if stop["kind"] == Plan.Stop.MOTEL:
		await _check_rooms(stop)


## Through every door of a motel, past the bed and into the bathroom.
func _check_rooms(stop: Dictionary) -> void:
	var frame: Transform3D = stop["frame"]
	ok("%s: every room has a door" % stop["id"], stop["doors"].size() == 5, stop["doors"].size())
	for k in stop["doors"].size():
		var middle := Vector3((k + 0.5 - stop["doors"].size() * 0.5) * 4.8, 0, -3.7)
		var door: Door = near(stop["doors"], frame * (middle + Vector3(-1.1, 0.1, 3.5)))
		await stand(door, 0.0, 1.3)
		await press()
		await until(func() -> bool: return door.swung() > 1.5, 1.5)
		var made_it := true
		for spot: Vector2 in [Vector2(-1.1, 1.2), Vector2(-1.1, -1.2), Vector2(-1.1, -2.4)]:
			var to := frame * (middle + Vector3(spot.x, 0, spot.y))
			var left := func() -> Vector3: return (to - n.to_local(p.player.global_position)).slide(Vector3.UP)
			face(n.global_basis * left.call())
			Input.action_press("move_forward")
			made_it = made_it and await until(func() -> bool: return left.call().length() < 0.35, 3.0)
			Input.action_release("move_forward")
		ok("%s: from the door of room %d to its bathroom" % [stop["id"], k + 1], made_it, frame.affine_inverse() * n.to_local(p.player.global_position) - middle)
		door.close()


func _search_wreck(id: StringName, wreck: Dictionary) -> void:
	var offered := ""
	for way: Vector3 in [Vector3(0, 0, 1.7), Vector3(1.7, 0, 0), Vector3(-1.7, 0, 0)]:
		put(wreck["spot"] + Basis(Vector3.UP, wreck["yaw"]) * way * 1.35 + Vector3.UP * 0.3)
		await turn_to(wreck["node"])
		await ticks(8)
		await frames(2)
		offered = p.wrecks.offered()
		if offered.ends_with("Search Wreck"):
			break
	await press()
	ok("%s: the junk car is searched with the key" % id, offered.ends_with("] Search Wreck") and wreck["searched"], offered)


func _check_pump(stop: Dictionary) -> void:
	var station: Node3D = stop["station"]
	ok("%s: the pump stands and serves" % stop["id"], station in p.props.stations and station.grounded and station.solid() != null)
	var car: CharacterBody3D = p.buggies["crossroads"]
	var turn := Basis(Vector3.UP, station.yaw)
	put(station.spot + turn * Vector3(-1.9, 0.3, 1.8))
	car.global_position = p.props.to_global(station.position + turn * Vector3(0, 0.5, 3.4))
	car.global_basis = Basis(Vector3.UP, station.yaw + PI * 0.5)
	car.settle()
	await ticks(30)
	car.fuel = 12.0
	car.health = 40.0
	p.player.global_position = p.props.to_global(station.position + turn * Vector3(0.0, 0.3, -1.3))
	p.player.velocity = Vector3.ZERO
	p.props._served.clear()
	await ticks(8)
	await frames(2)
	await look_for("] Refuel & Repair Vehicle")
	var offered: String = p.props.hud.offered()
	await press()
	await until(func() -> bool: return car.fuel > 99.0, 12.0)
	ok("%s: and fills up and mends a vehicle on the key" % stop["id"], offered.ends_with("] Refuel & Repair Vehicle") and car.fuel > 99.0 and car.health == 100.0, [offered, car.fuel, car.health])
	car.global_position += turn * Vector3(0, 0, 30.0)
	car.settle()


func _check_barrels(stop: Dictionary) -> void:
	var barrels: Array = stop["barrels"]
	var first: Barrel = barrels[0]
	var from: Vector3 = first.global_position + (stop["frame"] as Transform3D).basis * Vector3(1.0, 1.5, 6.0)
	put(p.zone.to_local(from))
	await ticks(3)
	from = p.player.global_position + Vector3.UP * 1.5
	var struck: Node = null
	for i in 3:
		var hit := hit_with(from, first.aim_center())
		struck = hit if hit in barrels else struck
	ok("%s: shots at the barrels land" % stop["id"], struck != null, struck)
	ok("%s: and they all go up" % stop["id"], barrels.size() == 5 and await until(func() -> bool: return barrels.all(func(one: Barrel) -> bool: return one.dead), 2.0), barrels.map(func(one: Barrel) -> bool: return one.dead))
	for one: Barrel in barrels:
		one.respawn()


## The origin moves with the player; everything here has to stay where it was in the world.
func _check_shift() -> void:
	var stop: Dictionary = d.stops.stops[-1]
	var door: Node3D = stop["doors"][0]
	var was: Vector3 = p.zone.to_local(door.global_position)
	var frame: Vector3 = p.zone.frame
	put(field_spot(&"main_street"))
	await ticks(6)
	ok("the origin moved", p.zone.frame != frame, p.zone.frame - frame)
	ok("and everything stayed where it is in the world", p.zone.to_local(door.global_position).distance_to(was) < 0.02 and d.global_transform.is_equal_approx(p.zone.global_transform)
		and p.zone.to_local((d.poles.poles[0]["body"] as Node3D).global_position).distance_to(d.poles.poles[0]["at"]) < 0.02
		and p.zone.to_local(d.rail.crossings[0]["node"].global_position).distance_to(d.rail.crossings[0]["at"]) < 0.02)


func field_spot(id: StringName) -> Vector3:
	var pad := field.poi(id)
	return Vector3(pad["x"], pad["height"] + 0.5, pad["z"] + 30.0)
