extends "res://tools/qa_open_world.gd"
## The loot crates of the open world, played alone: where each stands, what it says, what comes
## out, what that does for the player, and that it fills up again.
## godot --headless --path godot res://tools/qa_loot_crates.tscn -- --no-signin
## Add --part=<place id> or --part=rules to run a ninth of it, side by side.

const Loot := preload("res://scripts/world_gen/world_loot_crates.gd")
const Crate := preload("res://scripts/world_gen/loot_crate.gd")
const Meshes := preload("res://scripts/world_gen/loot_crate_mesh.gd")
const Avatar := preload("res://scripts/mockup_human.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")

var loot: Loot


func _ready() -> void:
	Engine.max_fps = 0
	seed(5)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	loot = p.loot
	loot.dice.seed = 11
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(20)
	_check_plan()
	for crate in loot.crates:
		if _part(crate.pad):
			await _check_crate(crate)
	if _part("rules"):
		_check_sizes()
		await _check_effects()
		await _check_armor()
		await _check_respawn()
		await _check_without_health()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _part(which: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return arg == "--part=" + which
	return true


func named(crate: Crate) -> String:
	return "%s %s" % [crate.pad, crate.title()]


func _check_plan() -> void:
	var counts := {}
	for crate in loot.crates:
		counts[crate.pad] = counts.get(crate.pad, 0) + 1
	print("crates per place: ", counts)
	ok("all ten places have two or three", counts.size() == 10 and counts.values().all(func(n: int) -> bool: return n in [2, 3]), counts)
	ok("shut for ninety seconds by default", loot.respawn_seconds == 90.0)


## What lies about is as big as it is in the hand, on every rack too.
func _check_sizes() -> void:
	const Display := preload("res://scripts/weapon_display.gd")
	var off: Array[String] = []
	for kind: String in Weapons.ORDER:
		if kind == "":
			continue
		var pivot := Pickup._gun(kind)
		if not is_equal_approx((pivot.get_child(0) as Node3D).scale.x, Avatar.WEAPON_SCALE.get(kind, 1.0)):
			off.append(kind)
		pivot.free()
	ok("every dropped weapon is life size", off.is_empty(), off)
	for row: Array in [["ak", 0.8, 1.0], ["glock", 0.18, 0.28], ["cal50", 1.0, 1.35], ["mpx", 0.5, 0.75]]:
		var gun := Display.model(row[0])
		var long := Display.bounds(gun, gun.transform).get_longest_axis_size()
		ok("a %s is as long as a real one" % row[0], long > row[1] and long < row[2], long)
		gun.free()
	var racks: Array[Node] = p.vaults.props.find_children("Weapon", "", true, false)
	racks.append_array(p.get_node(^"BlackMarket").stalls[0].find_children("Rack_*", "", false, false))
	ok("and so are the ones on the racks", racks.size() >= 6 and racks.all(func(gun: Node3D) -> bool: return is_equal_approx(gun.scale.x, Avatar.WEAPON_SCALE.get(gun._kind, 1.0))), racks.size())


## Stand in front of a crate, looking at it.
func visit(crate: Crate, off := 1.35) -> void:
	put(crate.spot + Basis(Vector3.UP, crate.yaw) * Vector3(0, 0.1, off))
	for i in 60:
		if crate.grounded:
			break
		await get_tree().physics_frame
	if crate.grounded:
		p.player.global_position = loot.to_global(crate.transform * Vector3(0, 0.08, off))
		p.player.velocity = Vector3.ZERO
		p._snap_footing()
	face(loot.global_basis * Basis(Vector3.UP, crate.yaw) * Vector3.FORWARD)
	await ticks(12)
	await get_tree().process_frame


func press() -> void:
	Input.action_press("interact")
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release("interact")
	await get_tree().process_frame


func overlaps(crate: Crate, middle: Vector3, size: Vector3) -> Array:
	var block := BoxShape3D.new()
	block.size = size
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = block
	ask.collision_mask = 1
	ask.transform = loot.global_transform * crate.transform * Transform3D(Basis.IDENTITY, middle)
	ask.exclude = [p.player.get_rid(), crate.body.get_rid()]
	return p.get_world_3d().direct_space_state.intersect_shape(ask).map(func(hit: Dictionary) -> String: return hit["collider"].name)


func _check_crate(crate: Crate) -> void:
	await visit(crate)
	ok("%s finds its floor" % named(crate), crate.grounded and crate.visible, crate.position - crate.spot)
	if not crate.grounded:
		return
	var size: Vector3 = Meshes.SIZES[crate.kind]
	var worst := 0.0
	for corner: Vector2 in [Vector2(0, 0), Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var foot: Vector3 = crate.transform * Vector3(corner.x * size.x * 0.42, 0, corner.y * size.z * 0.42)
		var ray := PhysicsRayQueryParameters3D.create(loot.to_global(foot + Vector3.UP * 0.35), loot.to_global(foot + Vector3.DOWN * 3.0), 1)
		ray.exclude = [crate.body.get_rid(), p.player.get_rid()]
		var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(ray)
		worst = maxf(worst, 9.0 if hit.is_empty() else absf(loot.to_local(hit["position"]).y - foot.y))
	ok("%s rests on it at every corner" % named(crate), worst < 0.03, "%.3f m" % worst)
	ok("%s stands on the floor meant for it" % named(crate), absf(crate.position.y - crate.spot.y) < 1.0, crate.position.y - crate.spot.y)
	var body := overlaps(crate, Vector3(0, size.y * 0.5 + 0.05, 0), size + Vector3(0.02, 0, 0.02))
	ok("%s is clear of everything solid" % named(crate), body.is_empty(), body)
	# The lid swings up and back over the hinge.
	var tall: float = size.y + size.z
	var lid := overlaps(crate, Vector3(0, tall * 0.5 + 0.05, -0.17), Vector3(size.x * 0.9, tall, size.z + 0.34))
	ok("%s has room for its lid" % named(crate), lid.is_empty(), lid)
	var drawn := _drawn_through(crate, AABB(Vector3(-size.x * 0.5, 0.07, -size.z * 0.5 - 0.3), Vector3(size.x, tall, size.z + 0.3)))
	ok("%s cuts through nothing that is drawn" % named(crate), drawn == 0, drawn)
	var step: Vector3 = p.player.global_position - loot.to_global(crate.position)
	ok("%s can be walked up to" % named(crate), p.player.is_on_floor() and step.length() < 2.0, step.length())
	ok("%s says so" % named(crate), loot.hud.offered().ends_with("] Open " + crate.title()) and loot.hud.offered().begins_with("["), loot.hud.offered())
	await press()
	var out := crate.pickups.size()
	ok("%s opens on the key, with one or two inside" % named(crate), crate.is_open and out in [1, 2], out)
	await get_tree().create_timer(0.75).timeout
	ok("%s has its lid up" % named(crate), absf(rad_to_deg(crate.lid_angle()) - 106.0) < 2.0, rad_to_deg(crate.lid_angle()))
	for i in crate.pickups.size():
		var it := crate.pickups[i]
		var room := overlaps(crate, crate.transform.affine_inverse() * it.position, Vector3(0.3, 0.3, 0.3))
		ok("%s holds out a %s" % [named(crate), Pickup.Kind.keys()[it.kind]], room.is_empty() and it.position.y > crate.position.y + 0.6 and loot._gap_to(it) < 2.2, [room, loot._gap_to(it)])
	crate.shut()


## Triangles of the place's own models inside a box round the crate.
func _drawn_through(crate: Crate, box: AABB) -> int:
	var pad: Dictionary = p.zone.field.poi(crate.pad)
	var made := PoiKits.build(p.zone.field, pad)
	var into := crate.transform.affine_inverse() * Transform3D(Basis.IDENTITY, Vector3(pad["x"], pad["height"], pad["z"]))
	var found := 0
	for bin: PoiBuilder.Bin in made.bins.values():
		var spots := into * bin.spots
		for i in range(0, bin.order.size(), 3):
			var part: Array[Vector3] = [spots[bin.order[i]], spots[bin.order[i + 1]], spots[bin.order[i + 2]]]
			var round_it := AABB(part[0], Vector3.ZERO).expand(part[1]).expand(part[2])
			if round_it.grow(0.0001).intersects(box) and _cuts(part, box):
				found += 1
	return found


static func _cuts(part: Array[Vector3], box: AABB) -> bool:
	var left := PackedVector3Array(part)
	for axis in 3:
		for way: float in [-1.0, 1.0]:
			var out := Vector3.ZERO
			out[axis] = way
			left = Geometry3D.clip_polygon(left, Plane(out, box.end[axis] if way > 0.0 else -box.position[axis]))
			if left.size() < 3:
				return false
	return true


## Put one pickup in an opened crate and walk onto it.
func give(crate: Crate, kind: Pickup.Kind, gun := "") -> Pickup:
	for old in crate.pickups:
		old.queue_free()
	crate.pickups.clear()
	loot._pop(crate, [kind, gun], 0, 1)
	await get_tree().create_timer(0.95).timeout
	p.player.global_position = loot.to_global(Vector3(crate.pickups[0].position.x, crate.position.y + 0.08, crate.pickups[0].position.z)) if not crate.pickups.is_empty() else p.player.global_position
	await get_tree().process_frame
	await get_tree().process_frame
	return crate.pickups[0] if not crate.pickups.is_empty() else null


func said(words: String) -> bool:
	return words in loot.hud.toasts()


func _check_effects() -> void:
	var crate := loot.crates[0]
	await visit(crate, 1.9)
	crate.open(500.0)
	p.player.armor = 0.0
	p.player.equip_weapon("m4")
	p.player._ammo["m4"]["reserve"] = 30
	await give(crate, Pickup.Kind.AMMO)
	ok("ammo goes to the rifle in hand", int(p.player._ammo["m4"]["reserve"]) == 90 and said("+60 Rifle Ammo"), [p.player._ammo["m4"], loot.hud.toasts()])
	p.player.health = 40.0
	await give(crate, Pickup.Kind.MEDKIT)
	ok("a medkit heals", p.player.health == 75.0 and said("+35 Medkit"), [p.player.health, loot.hud.toasts()])
	p.player.health = 100.0
	var spare := await give(crate, Pickup.Kind.MEDKIT)
	ok("a medkit nobody needs stays", spare != null and p.player.health == 100.0 and said("Health already full"), loot.hud.toasts())
	await give(crate, Pickup.Kind.ARMOR)
	ok("a plate adds armor", p.player.armor == 50.0 and said("+50 Armor Plate"), [p.player.armor, loot.hud.toasts()])
	var gun := await give(crate, Pickup.Kind.WEAPON, "mpx")
	ok("a weapon waits for the key", gun != null and p.player.weapon == "m4" and "Pick Up" in loot.hud.offered() and "MPX" in loot.hud.offered(), loot.hud.offered())
	await press()
	ok("and is then in hand, loaded", p.player.weapon == "mpx" and int(p.player._ammo["mpx"]["mag"]) >= 30 and loot.hud.toasts().size() > 0 and crate.pickups.is_empty(), [p.player.weapon, loot.hud.toasts()])
	p.player.equip_weapon("")
	await give(crate, Pickup.Kind.WEAPON, "glock")
	ok("empty hands take one by walking up", p.player.weapon == "glock" and loot.hud.toasts().size() > 0, p.player.weapon)
	for name: String in Loot.GUNS:
		ok("%s is on the roster" % name, name in Weapons.ORDER and not Weapons.is_melee(name))
	crate.shut()


func _check_armor() -> void:
	p.player.health = 100.0
	p.player.armor = 30.0
	p.player.take_damage(20.0)
	ok("armor takes a hit first", p.player.armor == 10.0 and p.player.health == 100.0, [p.player.armor, p.player.health])
	await get_tree().process_frame
	ok("the armor is on the screen", p._plate_label.visible and p._plate_label.text == "ARMOR  10", p._plate_label.text)
	p.player.take_damage(25.0)
	ok("and health the rest", p.player.armor == 0.0 and p.player.health == 85.0, [p.player.armor, p.player.health])
	await get_tree().process_frame
	ok("no armor, no armor bar", not p._plate_label.visible and not p._plate_fill.visible)
	p.player.armor = 80.0
	p.player.go_down()
	ok("armor is lost going down", p.player.armor == 0.0)
	p.player.revive(100.0)


func _check_respawn() -> void:
	var crate := loot.crates[0]
	await get_tree().create_timer(0.5).timeout
	loot.respawn_seconds = 1.6
	loot.unseen = 0.0
	await visit(crate, 1.9)
	await press()
	ok("opens again", crate.is_open and not crate.pickups.is_empty())
	var left: Array = crate.pickups.duplicate()
	# The floating origin moves with the crate open.
	var shown: Vector3 = p.zone.to_global(crate.position)
	ok("a crate is where the world is", crate.global_position.distance_to(shown) < 0.02)
	ok("not to be opened twice", not loot.hud.offered().contains("Open"), loot.hud.offered())
	await get_tree().create_timer(2.6).timeout
	ok("shuts when its time is up", not crate.is_open and absf(crate.lid_angle()) < 0.001, crate.lid_angle())
	ok("what was left is gone", crate.pickups.is_empty() and left.all(func(it: Variant) -> bool: return not is_instance_valid(it)))
	await ticks(5)
	ok("and can be opened once more", loot.hud.offered().contains("Open " + crate.title()), loot.hud.offered())
	await press()
	ok("with something in it", crate.is_open and crate.pickups.size() in [1, 2], crate.pickups.size())
	loot.respawn_seconds = Loot.RESPAWN_SECONDS
	loot.unseen = Loot.UNSEEN


## A dedicated server keeps health itself, so nothing there may promise any.
func _check_without_health() -> void:
	var other := Loot.new()
	other.setup(p.zone, p.player, false)
	add_child(other)
	ok("no med cases where the server keeps health", other.crates.size() == loot.crates.size() - 10 and other.crates.all(func(crate: Crate) -> bool: return crate.kind != Meshes.Kind.MED), other.crates.size())
	var kinds := {}
	for i in 60:
		for row in other.roll([Meshes.Kind.SUPPLY, Meshes.Kind.AMMO][i % 2]):
			kinds[row[0]] = true
	ok("only weapons and ammo there", kinds.size() == 2 and kinds.has(Pickup.Kind.WEAPON) and kinds.has(Pickup.Kind.AMMO), kinds.keys())
	other.queue_free()
	await get_tree().process_frame
