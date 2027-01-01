extends Node3D
## Tracers, impacts, hit marks and damage direction, played with a real player and zombie:
## godot --headless --path godot res://tools/qa_combat_vfx.tscn -- --no-signin

const FX := preload("res://scripts/combat_fx.gd")
const Surface := preload("res://scripts/surface_kind.gd")
const Hud := preload("res://scripts/combat_hud.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const Gear := preload("res://scripts/zombie_gear.gd")
const Kind := FX.Kind

var player: CharacterBody3D
var hud: Control
var pool: Node3D
var bad := 0
var _base := Vector3.UP * Boot.PLANET_RADIUS


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	bad += int(not good)


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _block(at: Vector3, size: Vector3, title := "") -> StaticBody3D:
	var body := StaticBody3D.new()
	if title != "":
		body.name = title
	var hit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	hit.shape = box
	body.add_child(hit)
	body.position = _base + at
	add_child(body)
	return body


func _ready() -> void:
	_block(Vector3(0, -0.5, 0), Vector3(80, 1, 80))
	_block(Vector3(0, 2, -14), Vector3(30, 6, 1), "SteelWall")
	player = load("res://scenes/player.tscn").instantiate()
	player.position = _base + Vector3(0, 0.05, 0)
	add_child(player)
	var rig := Node3D.new()
	rig.set_script(load("res://scripts/orbit_camera.gd"))
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	camera.current = true
	rig.add_child(camera)
	rig.target = player
	player.camera_rig = rig
	add_child(rig)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new(player)
	layer.add_child(hud)
	await ticks(20)
	pool = FX.Pool.of(self)
	_surfaces()
	await _classes()
	await _no_new_nodes()
	_holes()
	await _brass()
	await _marks()
	await _armor()
	await _direction()
	print("QA combat vfx: ", "PASS" if bad == 0 else "%d FAILED" % bad)
	get_tree().quit(int(bad > 0))


func _surfaces() -> void:
	var body := StaticBody3D.new()
	add_child(body)
	ok("an unmarked floor is dirt", Surface.read(body, Vector3.UP) == "dirt")
	ok("an unmarked wall is concrete", Surface.read(body, Vector3.RIGHT) == "concrete")
	ok("no collider at all still has an answer", Surface.read(null, Vector3.UP) == "dirt" and Surface.read(null, Vector3.RIGHT) == "concrete")
	body.name = "EnvironmentBlock"
	ok("only whole words count", Surface.read(body, Vector3.RIGHT) == "concrete")
	var skin := MeshInstance3D.new()
	skin.mesh = BoxMesh.new()
	var paint := StandardMaterial3D.new()
	paint.metallic = 0.9
	skin.material_override = paint
	body.add_child(skin)
	ok("a metallic skin is metal", Surface.read(body, Vector3.RIGHT) == "metal")
	body.name = "OakPlanks2"
	ok("a name beats the skin", Surface.read(body, Vector3.RIGHT) == "wood")
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.resource_name = "Rusty Iron"
	ok("a physics material beats the name", Surface.read(body, Vector3.RIGHT) == "metal")
	body.add_to_group("step_grass")
	ok("a group beats the physics material", Surface.read(body, Vector3.RIGHT) == "grass")
	body.set_meta("surface", "concrete")
	ok("metadata beats everything", Surface.read(body, Vector3.UP) == "concrete")
	body.free()
	var wall: Vector3 = _base + Vector3(0, 2, -13.5)
	ok("a point with no collider given is looked up", FX.surface_at(self, wall, Vector3.BACK) == "metal")


func _classes() -> void:
	var want := {"glock": "light", "uzi": "light", "revolver": "light", "m4": "rifle", "ak": "rifle", "lmg_tan": "rifle",
		"mossberg": "shotgun", "sawed_off": "shotgun", "svch": "marksman", "bolt": "marksman", "cal50": "marksman"}
	var right := true
	for gun: String in want:
		right = right and FX.tracer_class(gun) == want[gun]
	ok("every gun class has its own tracer", right)
	for gun: String in ["glock", "m4", "mossberg", "cal50"]:
		player.equip_weapon(gun)
		await ticks(3)
		var before: PackedInt32Array = pool.thrown.duplicate()
		player._shoot(Weapons.spec(gun))
		await ticks(3)
		var pellets := int(Weapons.spec(gun)["pellets"])
		# What was not stopped at once draws its own, see flying_rounds.gd.
		var drawn: int = pool.thrown[Kind.TRACER] - before[Kind.TRACER] + player.rounds.sent_late
		ok(gun + " draws one streak a bullet", drawn == pellets, drawn)
		ok(gun + (" leaves vapor" if gun == "cal50" else " leaves no vapor"), pool.thrown[Kind.VAPOR] - before[Kind.VAPOR] == int(gun == "cal50"))
		ok(gun + " smokes and strikes sparks from steel", pool.thrown[Kind.SMOKE] > before[Kind.SMOKE] and pool.thrown[Kind.SPARK] > before[Kind.SPARK])


## Hold every trigger down: the tree must not grow by a single node.
func _no_new_nodes() -> void:
	player.equip_weapon("m4")
	await ticks(4)
	var before := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var most := before
	for i in 240:
		var gun: String = ["m4", "mossberg", "cal50"][i / 80]
		if player.weapon != gun:
			player.equip_weapon(gun)
			await ticks(2)
			most = maxi(before, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
			before = most
		player._ammo[gun]["mag"] = 5
		player._shoot(Weapons.spec(gun))
		player._eject_casing()
		for surface: String in Surface.KINDS:
			FX.burst(self, _base + Vector3(2, 1, -4), Vector3.BACK, surface)
		FX.armor_shatter(self, _base + Vector3(1, 1, -4), Vector3.BACK)
		if i % 4 == 0:
			await get_tree().physics_frame
		most = maxi(most, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
	ok("240 shots and 1680 bursts add no nodes", most == before, "%d nodes, most %d" % [before, most])
	var within := true
	for kind in pool._nodes.size():
		within = within and pool._nodes[kind].multimesh.instance_count == FX.Pool.ROOM[kind]
	ok("the pools keep their size", within)
	await ticks(int(Rounds.LONGEST * 60.0) + 60)
	ok("the pool sleeps when nothing is flying", not pool.is_processing() and pool._now == 0.0)


## Bullet holes lie on what was shot, keep to their number and move with the world.
func _holes() -> void:
	var marks: MultiMeshInstance3D = pool.marks
	marks.clear()
	var wall: StaticBody3D = find_child("SteelWall", false, false)
	var spot: Vector3 = _base + Vector3(1, 2, -13.5)
	FX.impact(self, spot, Vector3.BACK, wall, Vector3.FORWARD)
	var place: Transform3D = marks._places[0]
	ok("a hole lies flat on the wall, just clear of it", marks.laid > 0 and place.basis.z.normalized().dot(Vector3.BACK) > 0.999 and place.origin.z > spot.z and place.origin.distance_to(spot) < 0.01)
	var side := true
	for way: Vector3 in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3(1, 2, 3).normalized()]:
		marks.lay(spot, way, "dirt")
		var basis: Basis = marks._places[marks._next - 1].basis
		side = side and basis.z.normalized().dot(way) > 0.999 and basis.determinant() > 0.0
	ok("whichever way it faces", side)
	var before: int = marks.laid
	var car := CharacterBody3D.new()
	add_child(car)
	FX.impact(self, spot, Vector3.BACK, car)
	marks.lay(spot, Vector3.BACK, "flesh")
	ok("none on what moves or bleeds", marks.laid == before)
	car.free()
	for i in marks.ROOM * 3:
		FX.impact(self, spot, Vector3.BACK, wall)
	ok("there are never more than their number", marks._places.size() == marks.ROOM and marks.multimesh.visible_instance_count == marks.ROOM and marks.multimesh.instance_count == marks.ROOM)
	var was: Vector3 = marks._places[5].origin
	FX.shift_world(self, Vector3(100, 0, -40))
	ok("they move with the world", marks._places[5].origin.distance_to(was + Vector3(100, 0, -40)) < 0.01)
	marks._process(marks.LIFE + 0.1)
	ok("and are gone in the end", not marks.visible and marks._places.is_empty() and not marks.is_processing())


## A case is thrown, lands and lies on the floor, on the planet and in the flat live world.
func _brass() -> void:
	for flat: bool in [false, true]:
		var title := "in the flat world" if flat else "on the planet"
		var floor_at := _base
		Boot.flat_world = flat
		if flat:
			# The live world keeps its origin close by.
			var ground := _block(Vector3.ZERO, Vector3(20, 1, 20))
			ground.position = Vector3(300, 3, 300)
			floor_at = Vector3(300, 3.5, 300)
			await ticks(2)
		var shell := MeshInstance3D.new()
		shell.set_script(preload("res://scripts/casing.gd"))
		shell.pooled = true
		add_child(shell)
		shell.again()
		shell.shape(0.005, 0.045, false)
		shell.global_position = floor_at + Vector3(1, 1.3, 1)
		shell.vel = Vector3(1.8, 1.5, 0.2)
		await ticks(20)
		ok("brass flies " + title, shell.visible and shell.global_position.y > floor_at.y + 0.1)
		await ticks(80)
		ok("brass comes to rest " + title, shell.visible and shell._resting and absf(shell.global_position.y - floor_at.y) < 0.03 and absf(shell.global_basis.y.y) < 0.05, "%.3f m up" % (shell.global_position.y - floor_at.y))
		await ticks(70)
		ok("brass is put away " + title, not shell.visible and not shell.is_physics_processing())
		shell.free()
	Boot.flat_world = false
	player.equip_weapon("m4")
	await ticks(4)
	for i in player.MAX_CASINGS + 9:
		player._eject_casing()
	var newest: Node3D = player._casings[(player._next_casing - 1 + player.MAX_CASINGS) % player.MAX_CASINGS]
	ok("the newest shot always has its case", newest.visible and newest.life == newest.LIFE and player._casings.size() == player.MAX_CASINGS)


func _zombie(armored: bool) -> CharacterBody3D:
	var z := CharacterBody3D.new()
	z.set_script(Zombie)
	z.arena_id = 200
	z.variant = Variants.ARMORED if armored else Variants.PLAIN
	z.replica = true
	z.position = _base + Vector3(0, 0.05, -5)
	z.target_position = z.position
	add_child(z)
	z.player = player
	return z


func _marks() -> void:
	var z := _zombie(false)
	await ticks(4)
	z.health = 50.0
	z.full_health = 50.0
	await _hit(z, Zombie.Zone.BODY)
	ok("a body hit shows a white number", hud._numbers.size() == 1 and hud._numbers[0].tint == Color.WHITE and hud.visible)
	await _hit(z, Zombie.Zone.HEAD)
	ok("a headshot turns it gold", hud._numbers.size() == 1 and hud._numbers[0].tint == Hud.HEAD_TINT)
	z.health = 0.1
	await _hit(z, Zombie.Zone.HEAD)
	ok("a kill adds no mark of its own", hud._numbers.size() == 1)
	await get_tree().create_timer(Hud.NUMBER_TIME + 0.1).timeout
	ok("the number clears", hud._numbers.is_empty())


func _hit(z: CharacterBody3D, zone: int) -> void:
	var dealt: float = player._hurt_combat_target(z, 0.5, zone)
	if dealt > 0.0:
		player._mark_hit(zone, dealt)
	await ticks(2)
	await get_tree().process_frame


func _armor() -> void:
	var z := _zombie(true)
	await ticks(4)
	var breaks: int = player.armor_breaks
	z.health = 500.0
	z.full_health = 500.0
	var chips: int = pool.thrown[Kind.CHIP]
	z._armor[Gear.Part.VEST] = 0.2
	await _hit(z, Zombie.Zone.VEST)
	ok("breaking a plate is counted and throws shards", player.armor_breaks == breaks + 1 and pool.thrown[Kind.CHIP] - chips >= 22)
	# The host reports a guest's break later, by state alone.
	z.free()
	z = _zombie(true)
	await ticks(4)
	z._set_armor_stage(Gear.Part.VEST, Gear.Stage.CRACKED, false)
	ok("someone else's break is not marked", player.armor_breaks == breaks + 1)
	player._struck = z.get_instance_id()
	player._struck_ms = Time.get_ticks_msec()
	z.show_state(z.pack_state() | Gear.Stage.GONE << Variants.VEST_SHIFT)
	ok("a break reported by the host is marked", player.armor_breaks == breaks + 2)
	z.free()
	await ticks(40)


func _direction() -> void:
	var camera := get_viewport().get_camera_3d()
	var ahead := (-camera.global_basis.z).slide(Vector3.UP).normalized()
	var right := ahead.cross(Vector3.UP)
	var here: Vector3 = player.global_position
	var angles: Array[float] = []
	for way: Vector3 in [ahead, right, -ahead, -right]:
		angles.append(rad_to_deg(hud.bearing_to(here + way * 9.0)))
	ok("ahead, right, behind and left point there", absf(angles[0]) < 1.0 and absf(angles[1] - 90.0) < 1.0 and absf(absf(angles[2]) - 180.0) < 1.0 and absf(angles[3] + 90.0) < 1.0, angles)
	player.note_attacker(here + right * 9.0)
	player.take_damage(4.0)
	player.note_attacker(here + right * 9.0 + ahead)
	player.take_damage(4.0)
	ok("two hits from one side share an arc", hud._arcs.size() == 1)
	player.note_attacker(here - right * 9.0)
	player.take_damage(4.0)
	ok("another side gets its own", hud._arcs.size() == 2)
	await get_tree().create_timer(1.4).timeout
	ok("the arcs fade away", hud._arcs.is_empty())
	player.take_damage(4.0)
	ok("damage from nowhere points nowhere", hud._arcs.is_empty())
	var z := _zombie(false)
	z.position = _base + Vector3(2, 0.05, 0)
	z.target_position = z.position
	await ticks(12)
	player.take_damage(4.0)
	ok("damage sent without a source finds the zombie in reach", hud._arcs.size() == 1)
