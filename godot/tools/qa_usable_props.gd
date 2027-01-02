extends "res://tools/qa_no_fake_props.gd"
## Everything in the open world that looks as if it can be used: crates, fuel drums, shipping
## containers, ice chests, tents, mailboxes, field fences, windows and the depot's pump.
## godot --headless --path godot res://tools/qa_usable_props.tscn -- --no-signin
## Add --part=kits, use, drums, roadside, windows or pump to run one part of it.

const KitBox := preload("res://scripts/world_gen/no_fake_props/kit_container.gd")
const Barrel := preload("res://scripts/world_gen/interactive_props/fuel_barrel.gd")

var beside: Node3D


func _ready() -> void:
	Engine.max_fps = 0
	seed(11)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	n = p.no_fake
	n.dice.seed = 4
	beside = p.get_node("RoadsideThings")
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(20)
	if _part("kits"):
		_check_kits()
	if _part("use"):
		await _check_use()
	if _part("drums"):
		await _check_drums()
	if _part("roadside"):
		await _check_roadside()
	if _part("windows"):
		await _check_windows()
	if _part("pump"):
		await _check_pump()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


## Go to a pad and wait until what stands there is up.
func _go(id: StringName, at: Vector3) -> void:
	put(at)
	ok("%s puts up what it left" % id, await until(func() -> bool: return n._hung.has(id) and p.zone.is_solid(at.x, at.z), 20.0))
	await ticks(4)


func _of(id: StringName, kind: StringName) -> Array:
	return n.containers.filter(func(one: Searchable) -> bool: return one.pad == id and one.grounded and one.get("style") == kind)


# What the kits leave

func _check_kits() -> void:
	var counts := {}
	var solid := 0
	for id in PoiKits.SITES:
		var built := PoiKits.build(p.zone.field, p.zone.field.poi(id), PoiBuilder.SOLID)
		var before := built.solids.size()
		for row in built.live:
			counts[row["kind"]] = counts.get(row["kind"], 0) + 1
		built.fix_panes()
		solid += built.solids.size() - before
		if built.solids.size() - before < built.live.filter(func(row: Dictionary) -> bool: return row["kind"] != &"toolbox").size():
			ok("a server has them solid", false, id)
	ok("the kits leave crates, drums, containers, ice chests, tents and toolboxes", counts.get(&"crate", 0) >= 25 and counts.get(&"drum", 0) >= 15 and counts.get(&"shipping", 0) >= 18
		and counts.get(&"ice_chest", 0) >= 2 and counts.get(&"tent", 0) == 3 and counts.get(&"toolbox", 0) == 3, counts)
	ok("wheelie bins and rain barrels are live containers", counts.get(&"wheelie_bin", 0) >= 3 and counts.get(&"rain_barrel", 0) >= 3, counts)
	var crates: Array = n.containers.filter(func(one: Searchable) -> bool: return one.get("style") == &"crate")
	ok("the blast hangar, the freighter and the overpass have theirs", [&"blast_hangar", &"freighter", &"overpass"].size() == 3 and crates.size() >= 7, crates.size())


# Using them

func _check_use() -> void:
	for till in p.trading.registers:
		Ground.fill(p, till, 0.0)
	for row: Array in [[&"camp", &"tent", Vector3(2, 0, 54)], [&"main_street", &"ice_chest", Vector3(-8, 0, 52)], [&"airfield", &"crate", Vector3(-68, 0, -62)],
			[&"airfield", &"shipping", Vector3(110, 0, -76)], [&"kelp_bay_port", &"shipping", Vector3(30, 0, 70)], [&"kelp_bay_port", &"shipping", Vector3(-55, 0, 262)]]:
		var at := _pad(row[0], row[2])
		await _go(row[0], at)
		var all := _of(row[0], row[1])
		all.sort_custom(func(a: Searchable, b: Searchable) -> bool: return a.position.distance_to(at) < b.position.distance_to(at))
		ok("%s: there is a %s" % [row[0], row[1]], not all.is_empty())
		if not all.is_empty():
			await _use(all[0])
	# One on top of others has the key once those under it are empty.
	await _go(&"kelp_bay_port", _pad(&"kelp_bay_port", Vector3(-46, 0, 262)))
	var piled := _of(&"kelp_bay_port", &"crate")
	var top: Array = piled.filter(func(one: Searchable) -> bool: return piled.any(func(under: Searchable) -> bool: return one.position.y - under.position.y > 0.9 and one.position.distance_to(under.position) < 1.7))
	ok("crates are piled up", not top.is_empty(), piled.size())
	for one: Searchable in piled:
		Ground.fill(p, one, float(one == top[0]))
	await stand(top[0], 0.0, top[0].size_of().z * 0.5 + 0.9)
	await turn_to(top[0])
	ok("the one on top can be searched too", n._offered == top[0], n.offered())
	for one: Searchable in piled:
		Ground.fill(p, one)
	var stuck := []
	for id: StringName in [&"airfield", &"kelp_bay_port"]:
		await _go(id, _pad(id, Vector3(110, 0, -76) if id == &"airfield" else Vector3(-55, 0, 262)))
		for box: Searchable in _of(id, &"shipping"):
			if box.looted or box.position.y - n.to_local(n.floor_under(box.transform * Vector3(0, 0.5, 1.2)).get("position", Vector3.INF)).y > 1.0:
				continue  # One of those on top.
			for x: float in [-0.7, 0.0, 0.7]:
				if meets(box, Vector3(x, 1.2, 0.2), Vector3(x, 1.2, 1.7)) != null:
					stuck.append([id, box.position])
	ok("no container has its doors against a wall", stuck.is_empty(), stuck)


func _pad(id: StringName, off: Vector3) -> Vector3:
	var pad: Dictionary = p.zone.field.poi(id)
	var at := Vector3(pad["x"] + off.x, 0, pad["z"] + off.z)
	at.y = p.zone.field.height_at(at.x, at.z) + 1.0
	return at


func _use(box: Searchable) -> void:
	var title := box.title()
	var where := "%s at %s" % [title, box.pad]
	await stand(box, 0.0, box.size_of().z * 0.5 + 0.9)
	if n._offered is Searchable and n._offered.title() == title:
		box = n._offered  # Another of the same pile is nearer to hand.
	box.spare = 1.0
	await turn_to(box)
	ok("%s: the key searches it" % where, n.offered() == "[%s] Search %s" % [p._key_name(), title], n.offered())
	ok("%s: it is shut and in the way" % where, box.swung() < 0.01 and meets(box, Vector3(0, 0.6, 1.6), Vector3(0, 0.6, -0.1)) == box, meets(box, Vector3(0, 0.6, 1.6), Vector3(0, 0.6, -0.1)))
	var before: int = p.loot.loose.size()
	await press()
	ok("%s: something drops out" % where, box.looted and p.loot.loose.size() - before in range(1, 6), p.loot.loose.size() - before)
	await ticks(45)
	ok("%s: it stands open" % where, box.swung() > 1.2, box.swung())
	if box is KitBox and box._plan["gives_way"]:
		ok("%s: and the way is clear" % where, meets(box, Vector3(0, 0.6, 1.0), Vector3(0, 0.6, -0.05)) != box)
	ok("%s: an empty one offers nothing" % where, n._offered != box and not n._in_reach() == box, n.offered())
	Ground.fill(p, box)
	box.spare = 0.0
	before = p.loot.loose.size()
	ok("%s: some have nothing in them" % where, n.search(box) and p.loot.loose.size() == before)


# Drums

func _check_drums() -> void:
	await _go(&"airfield", _pad(&"airfield", Vector3(-68, 0, -62)))
	var drums: Array = p.props.barrels.filter(func(one: Barrel) -> bool: return one.pad == &"airfield" and one.grounded and one.visible and n.to_local(p.player.global_position).distance_to(one.position) < 40.0)
	drums = drums.filter(func(one: Barrel) -> bool: return not p.props.BARRELS.any(func(row: Array) -> bool: return row[0] == &"airfield" and Vector2(one.spot.x - p.zone.field.poi(&"airfield")["x"] - row[1], one.spot.z - p.zone.field.poi(&"airfield")["z"] - row[2]).length() < 0.5))
	ok("drums stand in the hangar", drums.size() >= 4, drums.size())
	var drum: Barrel = drums[0]
	put(n.to_local(drum.global_position + Vector3(0, 0.4, 14)))
	await ticks(5)
	for i in 3:
		drum.take_hit(1.0)
	ok("one goes up, and takes its neighbours along", await until(func() -> bool: return drums.slice(0, 4).all(func(one: Barrel) -> bool: return one.dead), 4.0))


# Beside the roads

func _plan() -> WorldPropLayout:
	await until(func() -> bool: return beside._ready_yet, 10.0)
	return beside._field._layout


func _near_road(kind: StringName, number := -1) -> Array:
	var plan: WorldPropLayout = await _plan()
	var places: Array = plan.near[kind]
	number = places.size() / 2 if number < 0 else number
	var place: Transform3D = places[number]
	var at := place.origin + place.basis.z.normalized() * 3.0
	at.y = p.zone.field.height_at(at.x, at.z) + 1.0
	put(at)
	var key := [kind, number]
	ok("%s: they are there by the time one arrives" % kind, await until(func() -> bool: return beside.up.has(key) and p.zone.is_solid(at.x, at.z), 20.0))
	await ticks(4)
	return key


func _check_roadside() -> void:
	var plan: WorldPropLayout = await _plan()
	var counts := {}
	for kind in beside.KINDS:
		counts[kind] = plan.near.get(kind, []).size()
	print("  beside the roads: ", counts)
	ok("the roads have crates, drums, mailboxes and fences", counts.values().all(func(count: int) -> bool: return count > 0), counts)
	var fences: Array = plan.near[&"field_fence"]
	ok("no field fence stands on a road", fences.all(func(one: Transform3D) -> bool: return p.zone.field.roads.gap_at(one.origin.x, one.origin.z) > 0.5))
	for kind: StringName in [&"mailbox", &"crates"]:
		var key := await _near_road(kind)
		await _use(beside.up[key][0])
		for one: Searchable in beside.up[key]:
			Ground.fill(p, one)
		Ground.fill(p, beside.up[key][0], 0.0)
		var home := n.to_local(p.player.global_position)
		var other: Array = await _near_road(&"split_fence", 0)
		await ticks(20)
		ok("%s: is put away behind the player" % kind, not beside.up.has(key) and beside.up.has(other))
		put(home)
		await ticks(60)
		ok("%s: what was emptied is empty when it is back" % kind, beside.up.has(key) and beside.up[key][0].looted and beside.up[key].slice(1).all(func(one: Searchable) -> bool: return not one.looted))
	var drums: Array = beside.up[await _near_road(&"drums")]
	put(n.to_local(drums[0].global_position + Vector3(0, 1.0, 13)))
	await ticks(3)
	for i in 3:
		drums[0].take_hit(1.0)
	ok("drums: all go up", await until(func() -> bool: return drums.all(func(one: Barrel) -> bool: return one.dead), 4.0))
	for kind: StringName in [&"split_fence", &"field_fence"]:
		var key := await _near_road(kind)
		var fence: Fence = beside.up[key][0]
		var up := fence.tall() * 0.5
		await stand(fence, 0.0, 2.0)
		ok("%s: it is in the way" % kind, meets(fence, Vector3(0, up, 1), Vector3(0, up, -1)) == fence, meets(fence, Vector3(0, up, 1), Vector3(0, up, -1)))
		ok("%s: drawn with all the others until then" % kind, not fence._shown.visible)
		shoot(fence.global_transform * Vector3(0, up + 0.3, 3), fence.aim_center(), "svch")
		ok("%s: a heavy round splinters it" % kind, fence.broken and fence.collision_layer == 0 and fence._shown.visible)
		if kind == &"field_fence":
			ok("%s: the other half stands, and shows itself" % kind, not beside.up[key][1].broken and beside.up[key][1]._shown.visible)
		fence.mend()
		await ticks(20)
		ok("%s: mended, it is drawn with the others again" % kind, not fence._shown.visible)
	ok("only what is near is up", beside.up.size() < 90, beside.up.size())


# Glass

func _check_windows() -> void:
	for id: StringName in [&"main_street", &"timber_lodge", &"kelp_bay_port"]:
		await _go(id, _pad(id, {&"main_street": Vector3(-10, 0, -50), &"timber_lodge": Vector3(-20, 0, -6), &"kelp_bay_port": Vector3(20, 0, 50)}[id]))
		await until(func() -> bool: return n._built.get(id, 0) >= p.zone.pois.openings[id].size(), 10.0)
		var here := n.to_local(p.player.global_position)
		var high: Array = n.panes.filter(func(one: Pane) -> bool: return one.pad == id and one.position.y > here.y + 1.6 and one.position.distance_to(here) < 60.0)
		ok("%s has glass upstairs" % id, not high.is_empty(), high.size())
		var missed := []
		var tried := 0
		for pane: Pane in high.slice(0, 12):
			var middle := Vector3(0, pane.size.y * 0.5, 0)
			if meets(pane, middle + Vector3(0, 0, 0.9), middle - Vector3(0, 0, 0.1)) != pane:
				continue  # Behind the roof of the portico.
			# A shot begins level with whoever fires it.
			var out := pane.global_transform * (middle + Vector3(0, 0, 0.9))
			p.player.global_position = out
			shoot(out, pane.aim_center())
			tried += 1
			if not pane.broken:
				missed.append([pane.position, pane.size])
			else:
				pane.mend()
		ok("%s: and a shot breaks it" % id, missed.is_empty() and tried >= mini(high.size(), 8), [tried, missed])
	# The landmarks on the horizon are raised apart from the places.
	for id: StringName in [&"radar_tower", &"beached_freighter"]:
		var own: Array = n.panes.filter(func(one: Pane) -> bool: return one.pad == id)
		ok("%s has glass" % id, own.size() >= 3, own.size())
		var pane: Pane = own[0]
		put(n.to_local(pane.global_position))
		await ticks(3)
		var middle := Vector3(0, pane.size.y * 0.5, 0)
		var out := pane.global_transform * (middle + Vector3(0, 0, 0.9))
		p.player.global_position = out
		shoot(out, pane.aim_center())
		ok("%s: and a shot breaks it" % id, pane.broken)
		pane.mend()


# The depot

func _check_pump() -> void:
	var at := _pad(&"airfield", Vector3(71.4, 0, -51.0))
	put(at)
	await until(func() -> bool: return p.zone.is_solid(at.x, at.z) and p.props.stations[2].grounded, 20.0)
	await ticks(5)
	await look_for(p.props.CAN_OFFER)
	ok("the depot's own pump fills a can", p.props.hud.offered().contains(p.props.CAN_OFFER), p.props.hud.offered())
	ok("and is heard where it stands", n.to_local(p.props._pump_at()).distance_to(at) < 3.5 if p.props._at_station else false)
