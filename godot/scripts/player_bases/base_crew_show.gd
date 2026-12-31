extends Node3D
## What this player sees of a crew that comes for a base: the truck on its way in and out, the charge
## on the wall, and the bag. base_crew.gd has the rules, wherever they are run. In here everything is
## worked out from what that last said, so that it looks the same in every game.

const Crew := preload("res://scripts/player_bases/base_crew.gd")
const Truck := preload("res://scripts/raiders/crew_truck_model.gd")
const Charge := preload("res://scripts/throwables/c4_charge.gd")
const Gadgets := preload("res://scripts/throwables/throwables_meshes.gd")
const Kit := preload("res://scripts/map_kit.gd")
const Meshes := preload("res://scripts/raiders/raider_mesh.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Sounds := preload("res://scripts/vehicles/vehicle_audio.gd")

const ASK_EVERY := 0.6
const WHEEL := 0.47
const BAG_BACK := Transform3D(Basis(Vector3(0, 1, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1)), Vector3(0.02, 1.28, 0.27))
const BEEPS := Vector2(0.9, 0.12)  # Seconds from one to the next, at first and at the end.
const CANVAS := Color("5B5A43")
const HUM_REACH := 110.0

## One truck with all that belongs to it.
class Shown:
	var row: Array
	var at := 0.0  # When that was said.
	var truck: Truck
	var body: StaticBody3D
	var engine: AudioStreamPlayer3D
	var charge: Node3D
	var led: MeshInstance3D
	var bag: Node3D
	var beep := 0.0
	var blasts := 0
	var rolled := 0.0
	var hum := 0.0

var shown: Dictionary[int, Shown] = {}

var _watch: Node3D  # base_siege_watch.gd
var _ask_wait := 0.0
static var _duffel: Mesh


func setup(watch: Node3D) -> void:
	name = "CrewShow"
	_watch = watch


func rows() -> Array:
	return shown.values().map(func(one: Shown) -> Array: return one.row)


func hear(told: Variant) -> void:
	var there: Dictionary[int, bool] = {}
	for row: Array in Crew.checked(told):
		var id := int(row[0])
		there[id] = true
		if not shown.has(id):
			shown[id] = Shown.new()
			shown[id].blasts = int(row[10])
		shown[id].row = row
		shown[id].at = _now()
	for id: int in shown.keys():
		if not there.has(id):
			_drop(id)


func forget() -> void:
	for id: int in shown.keys():
		_drop(id)


func _drop(id: int) -> void:
	var one := shown[id]
	for thing: Variant in [one.truck, one.body, one.charge, one.bag]:
		if is_instance_valid(thing):
			WorldStimuli.end_beam(thing.get_instance_id())
			thing.queue_free()
	shown.erase(id)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func zone() -> Node3D:
	return _watch._host._zone


static func place_of(row: Array) -> Vector3:
	return Crew._on_ground(Vector3(row[4], 0.0, row[5]))


func tick(delta: float) -> void:
	_ask_wait -= delta
	for id: int in shown:
		var one := shown[id]
		if one.row[4] == 0.0 and one.row[5] == 0.0:
			continue
		_show_truck(one, delta)
		_show_charge(one, delta)
		_show_bag(one)


## Where it is by now, and whether it moves.
func _show_truck(one: Shown, delta: float) -> void:
	var row := one.row
	var stage: int = row[2]
	var age: float = row[3] + _now() - one.at
	var stop := place_of(row)
	var turn: float = row[6] / 1000.0
	var way := float(row[7])
	var share := Crew.share_of(stage, age)
	if not is_instance_valid(one.truck):
		one.truck = Truck.new()
		zone().add_child(one.truck)
		one.engine = AudioStreamPlayer3D.new()
		one.engine.unit_size = 9.0
		one.engine.max_distance = 170.0
		one.engine.bus = Sounds._bus("Effects")
		one.truck.add_child(one.engine)
		if not WorldSfx.silent:
			one.engine.stream = Sounds._looped("engine_pickup_truck_1")
			one.engine.play()
	var moves := stage in [Crew.Stage.ROAD, Crew.Stage.OFF]
	var leaving := stage == Crew.Stage.OFF
	var spot := Crew.place(share, stop, turn, way, leaving)
	var nose := Crew.heading(turn, way)
	if moves:
		var on := Crew.place(minf(share + 0.02, 1.0), stop, turn, way, leaving)
		if Crew._flat(on, spot) > 0.05:
			nose = (on - spot).slide(Vector3.UP).normalized() * (-1.0 if leaving else 1.0)
	var before := one.truck.position
	one.truck.transform = Crew.standing(spot, nose)
	var pace := Crew._flat(before, one.truck.position) / maxf(delta, 0.001) if moves and before != Vector3.ZERO else 0.0
	one.rolled += pace * delta / WHEEL
	if moves and _watch._watch._here().distance_to(spot) < 90.0:
		one.truck.pose_wheels([0.0, 0.0, 0.0, 0.0] as Array[float], 0.0, [one.rolled, one.rolled, one.rolled, one.rolled] as Array[float])
	# The lamps stay on for as long as somebody means to drive it away again.
	var dark := WorldStimuli.darkness > 0.3
	var lit: bool = dark and stage != Crew.Stage.STAYS and _watch._watch._here().distance_to(spot) < 190.0
	if not one.truck.has_meta(&"lit") or one.truck.get_meta(&"lit") != lit:
		one.truck.set_meta(&"lit", lit)
		one.truck.show_lights(lit, stage == Crew.Stage.WORK, moves, stage != Crew.Stage.STAYS)
	one.truck.visible = _watch._watch._here().distance_to(spot) < 230.0
	if one.engine.stream:
		var runs := stage != Crew.Stage.STAYS
		one.engine.stream_paused = not runs
		one.engine.pitch_scale = lerpf(0.42, 1.15, clampf(pace / 13.0, 0.0, 1.0))
		one.engine.volume_db = -3.0 if moves else -13.0
	one.hum -= delta
	if moves and one.hum <= 0.0:
		one.hum = 0.5
		WorldStimuli.sound(WorldStimuli.Kind.ENGINE, zone().to_global(spot), HUM_REACH, one.truck)
	if moves == is_instance_valid(one.body):
		if moves:
			one.body.queue_free()
			one.body = null
		else:
			one.body = Crew.solid(zone(), stop, turn, way)


func _show_charge(one: Shown, delta: float) -> void:
	var row := one.row
	var base: Node3D = _watch._watch._standing().get(int(row[1]))
	var left: float = row[9] - (_now() - one.at)
	var there := int(row[8]) >= 0 and base != null
	if there:
		one.set_meta(&"hot", Crew.charge_at(base, int(row[8])))
	if int(row[10]) > one.blasts:
		one.blasts = int(row[10])
		if one.has_meta(&"hot"):
			_blow(one.get_meta(&"hot"))
	if not there:
		if is_instance_valid(one.charge):
			one.charge.queue_free()
			one.charge = null
		return
	if not is_instance_valid(one.charge):
		one.charge = Node3D.new()
		one.charge.name = "WallCharge"
		var brick := Gadgets.shown("c4")
		brick.scale = Vector3.ONE * 1.7
		one.charge.add_child(brick)
		one.led = MeshInstance3D.new()
		var bead := QuadMesh.new()
		bead.size = Vector2.ONE * 0.42
		one.led.mesh = bead
		one.led.material_override = Gadgets.halo(Color("FF2418"), Gadgets.LED_GLOW)
		one.led.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		one.led.position.y = 0.16
		one.charge.add_child(one.led)
		zone().add_child(one.charge)
		var out := Crew.Catalog.section_out(int(row[8])).rotated(Vector3.UP, base._yaw)
		one.charge.transform = Transform3D(Basis(out.cross(Vector3.UP), out, Vector3.UP), Crew.charge_at(base, int(row[8]), 0.24) + Vector3.UP * 0.85)
	one.beep -= delta
	if one.beep <= 0.0:
		one.beep = lerpf(BEEPS.y, BEEPS.x, clampf(left / Crew.FUSE, 0.0, 1.0))
		one.led.visible = true
		if _watch._host._world.throwables:
			_watch._host._world.throwables._play("beep", one.charge.global_position)
	elif one.beep < 0.06 or one.beep < lerpf(BEEPS.y, BEEPS.x, clampf(left / Crew.FUSE, 0.0, 1.0)) - 0.09:
		one.led.visible = false


func _blow(at: Vector3) -> void:
	var gadgets: Variant = _watch._host._world.get("throwables")
	if is_instance_valid(gadgets):
		gadgets.show_blast(zone().to_global(at + Vector3.UP * 0.6), Crew.BLAST + 1.0)


func _show_bag(one: Shown) -> void:
	var who := int(one.row[11])
	if who == 0:
		if is_instance_valid(one.bag):
			one.bag.queue_free()
			one.bag = null
		return
	if not is_instance_valid(one.bag):
		one.bag = _make_bag()
		zone().add_child(one.bag)
	if who < 0:
		_hand(one.bag, zone())
		one.bag.transform = Transform3D(Basis.IDENTITY, Vector3(one.row[12], one.row[13], one.row[14]) + Vector3.UP * 0.2)
		one.bag.visible = true
		return
	var crowd: Variant = _watch._host._world.get_node_or_null(^"Raiders")
	var one_who: Node3D = crowd._find(who) if crowd else null
	if one_who:
		_hand(one.bag, one_who)
		one.bag.transform = BAG_BACK
	one.bag.visible = one_who != null


static func _hand(bag: Node3D, to: Node3D) -> void:
	if bag.get_parent() != to:
		bag.reparent(to, false)


static func _make_bag() -> MeshInstance3D:
	if _duffel == null:
		var kit := Kit.new()
		kit.ground_shade = false
		var lay := Basis(Vector3.BACK, PI * 0.5)
		kit.box(Vector3.ZERO, Vector3(0.74, 0.34, 0.34), CANVAS, Basis.IDENTITY, 0.13)
		kit.box(Vector3(0, 0.165, 0), Vector3(0.60, 0.02, 0.03), Color("23231D"), Basis.IDENTITY, 0.005)
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(side * 0.17, 0.0, 0), Vector3(0.045, 0.355, 0.355), Color("2B2A22"), Basis.IDENTITY, 0.12)
			kit.tube(Vector3(side * 0.17, 0.17, 0.05), Vector3(side * 0.05, 0.25, 0.05), 0.013, Color("2B2A22"), 6)
		kit.tube(Vector3(-0.06, 0.25, 0.05), Vector3(0.06, 0.25, 0.05), 0.013, Color("2B2A22"), 6)
		var holder := Node3D.new()
		_duffel = kit.commit(holder, null)["main"].mesh
		holder.free()
	var bag := MeshInstance3D.new()
	bag.name = "CrewBag"
	bag.mesh = _duffel
	bag.material_override = Meshes.paint()
	return bag


# What there is to do about it

func weigh(look: RefCounted) -> void:
	for id: int in shown:
		var one := shown[id]
		if is_instance_valid(one.charge):
			look.place(["crew", [id, "pull"], _watch._host], one.charge.global_position, 0.3, 2.6, one.charge)
		if is_instance_valid(one.bag) and int(one.row[11]) < 0:
			look.thing(["crew", [id, "bag"], _watch._host], one.bag)
		if int(one.row[2]) == Crew.Stage.STAYS and int(one.row[17]) == 0 and is_instance_valid(one.truck):
			look.place(["crew", [id, "search"], _watch._host], one.truck.global_transform * Vector3(0, 1.15, 1.5), 0.85, 3.2, one.truck)


func offer(which: Array, key: String, pressed: bool) -> void:
	var words := {"pull": "Pull the Charge", "bag": "Take Back the Bag", "search": "Search the Crew's Truck"}
	_watch._host.prompt.offer(key, words[which[1]], LootHud.GOLD)
	if not pressed or _ask_wait > 0.0:
		return
	_ask_wait = ASK_EVERY
	if _watch._host._player.has_method("act"):
		_watch._host._player.act("loot")
	_watch.ask_crew(which[0], which[1])
