extends Node3D
## The iron lids in the street, each right over its own shaft of the storm drains, the basements
## and the old workings. [E] swings one open and its ladder takes hold, see storm_drains.gd. It is
## solid while it is shut, and part of the street.
##
## The open cuts that people walk down into are built with the tunnels, see drain_build.gd.

signal entered(body: StaticBody3D)

const Drains := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const Lod := preload("res://scripts/world_gen/poi_interiors/world_lod_streamer.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Tier := PoiBuilder.Tier

const REACH := 2.0
const IRON := Color("4a525c")
const IRON_DARK := Color("2c3238")
const SHAFT := Color("0d1114")
## Half the opening, half the top of the casting and half its foot. The hole in the street is
## inside of that.
const HOLE := Vector2(0.6, 0.48)
const RIM := Vector2(0.76, 0.64)
const FOOT := Vector2(0.92, 0.8)
## The lid turns on this, as far as OPEN.
const HINGE := Vector3(0, 0.135, -0.46)
const OPEN := deg_to_rad(-104.0)
const SWING := 0.26

var grates: Array[StaticBody3D] = []

var _drawn: Dictionary[Callable, PoiBuilder] = {}
var _tiers := {}  # What is drawn of each, to be copied.
var _swings: Dictionary[StaticBody3D, Tween] = {}


func build(lod: Lod) -> void:
	name = "StormDrains"
	for i in Drains.ways().size():
		if Drains.ways()[i]["kind"] != &"lid":
			continue
		var grate := _make_grate(i)
		add_child(grate)
		grates.append(grate)
		if lod:
			lod.watch_drain(grate)


## The lid with this number in drain_sites.gd.
func lid_of(i: int) -> StaticBody3D:
	for body in grates:
		if body.get_meta(&"way") == i:
			return body
	return null


func nearest(at: Vector3) -> StaticBody3D:
	var best: StaticBody3D = null
	var best_gap := REACH
	for body in grates:
		var gap := Vector2(body.global_position.x - at.x, body.global_position.z - at.z).length()
		if gap < best_gap and absf(body.global_position.y - at.y) < 1.2:
			best_gap = gap
			best = body
	return best


func words_for(body: StaticBody3D) -> String:
	return "Climb Down  ·  " + String(Drains.ways()[body.get_meta(&"way")]["name"])


func use(body: StaticBody3D) -> void:
	body.set_meta(&"inspected", true)
	body.set_meta(&"rattles", int(body.get_meta(&"rattles", 0)) + 1)
	WorldStimuli.sound(WorldStimuli.Kind.TOOLS, body.global_position, 14.0, body)
	entered.emit(body)


## Swing it open or let it fall shut. It carries nobody while it is open.
func swing(body: StaticBody3D, open: bool) -> void:
	if body.get_meta(&"open", false) == open:
		return
	body.set_meta(&"open", open)
	(body.get_node("Solid") as CollisionShape3D).set_deferred(&"disabled", open)
	if _swings.has(body):
		_swings[body].kill()
	_swings[body] = create_tween()
	_swings[body].tween_property(body.get_node("Lid"), "rotation:x", OPEN if open else 0.0, SWING).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT if open else Tween.EASE_IN)


func _make_grate(i: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "StormGrate"
	body.set_meta(&"kind", &"grate")
	body.set_meta(&"way", i)
	body.set_meta(&"pad", Drains.ways()[i]["area"])
	body.set_meta(&"inspected", false)
	body.set_meta(&"surface", "metal")
	body.collision_layer = 1
	body.transform = Drains.ways()[i]["street"]
	var boarded: bool = Drains.made_of(Drains.ways()[i]["room"]) in [&"mine", &"cellar"]
	if boarded:
		body.set_meta(&"surface", "wood")
	_put(body, _drawn_by(_draw_collar if boarded else _draw_grate))
	# Hinged along its back edge.
	var lid := Node3D.new()
	lid.name = "Lid"
	lid.position = HINGE
	body.add_child(lid)
	_put(lid, _drawn_by(_draw_boards if boarded else _draw_lid))
	var block := BoxShape3D.new()
	block.size = Vector3(FOOT.x * 2.0 - 0.06, 0.28, FOOT.y * 2.0 - 0.06)
	var holder := CollisionShape3D.new()
	holder.name = "Solid"
	holder.shape = block
	body.add_child(holder)
	return body


## Every grate is the same casting, so it is drawn once and its meshes are shared.
func _drawn_by(draw: Callable) -> PoiBuilder:
	if not _drawn.has(draw):
		_drawn[draw] = PoiBuilder.new(null, {"x": 0.0, "z": 0.0, "height": 0.0})
		draw.call(_drawn[draw])
	return _drawn[draw]


func _put(into: Node3D, b: PoiBuilder) -> void:
	for part: int in [PoiBuilder.DRAW_SHELL, PoiBuilder.DRAW_DETAIL]:
		if not _tiers.has(b):
			_tiers[b] = {}
		if not _tiers[b].has(part):
			_tiers[b][part] = PoiStreamer._make_tier(b, part)
		var shown: Node3D = _tiers[b][part].duplicate()
		for piece: Node in shown.get_children():
			piece.set_meta(&"lod", &"detail" if part == PoiBuilder.DRAW_DETAIL else &"shell")
		into.add_child(shown)


func _exit_tree() -> void:
	for tiers: Dictionary in _tiers.values():
		for shown: Node in tiers.values():
			shown.free()
	_tiers.clear()


## A cast collar that slopes to the street, with a rim let into it.
static func _draw_grate(b: PoiBuilder) -> void:
	b.use(Tier.SHELL)
	var was := b.clad(Surface.Kind.PLAIN)
	for k in 4:
		var turn := Basis(Vector3.UP, k * PI * 0.5)
		var across := k % 2 == 1
		var foot := Vector2(FOOT.y, FOOT.x) if across else FOOT
		var top := Vector2(RIM.y, RIM.x) if across else RIM
		var lip := Vector2(HOLE.y, HOLE.x) if across else HOLE
		var ring := func(size: Vector2, y: float) -> Array: return [turn * Vector3(-size.x, y, size.y), turn * Vector3(size.x, y, size.y)]
		var rows := [ring.call(foot, -0.3), ring.call(foot, 0.03), ring.call(top, 0.14), ring.call(lip, 0.14)]
		for n in 3:
			b.face([rows[n][0], rows[n][1], rows[n + 1][1], rows[n + 1][0]], Vector3(0, -1.5, 0), P.CONCRETE if n == 2 else P.CONCRETE_DARK)
		b.face([rows[3][0], rows[3][1], turn * Vector3(lip.x, -0.1, lip.y), turn * Vector3(-lip.x, -0.1, lip.y)], turn * Vector3(0, 0.1, 4), IRON_DARK)
	b.use(Tier.DETAIL)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(0, 0.14, side * (HOLE.y + 0.015)), Vector3(HOLE.x * 2.0 + 0.1, 0.024, 0.05), P.STEEL_DARK)
		b.box(Vector3(side * (HOLE.x + 0.015), 0.14, 0), Vector3(0.05, 0.024, HOLE.y * 2.0), P.STEEL_DARK)
	# Two paint marks that say where it is.
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * (RIM.x - 0.06), 0.141, 0), Vector3(0.07, 0.01, 1.0), P.MUSTARD)
	b.clad(was)


## Squared timbers round the top of an old shaft, the long ones over the short.
static func _draw_collar(b: PoiBuilder) -> void:
	b.use(Tier.SHELL)
	var deep := 0.42
	for side: float in [-1.0, 1.0]:
		var wide := FOOT.x - HOLE.x
		b.box(Vector3(side * (HOLE.x + wide * 0.5), 0.14 - deep * 0.5, 0), Vector3(wide, deep, FOOT.y * 2.0 + 0.24), P.TIMBER)
		wide = FOOT.y - HOLE.y
		b.box(Vector3(0, 0.138 - deep * 0.5, side * (HOLE.y + wide * 0.5)), Vector3(HOLE.x * 2.0, deep, wide), P.TIMBER_DARK)
	b.use(Tier.DETAIL)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			b.box(Vector3(x * (HOLE.x + 0.16), 0.146, z * (HOLE.y + 0.16)), Vector3(0.07, 0.02, 0.07), IRON)


## A trapdoor of planks on two straps of iron, with a ring to lift it by.
static func _draw_boards(b: PoiBuilder) -> void:
	b.use(Tier.SHELL)
	b.push(0, 0, -HINGE.z)
	var wide := (HOLE.x * 2.0 - 0.03) / 6.0
	for k in 6:
		b.box(Vector3((k - 2.5) * wide, 0.002 * (k % 2), 0), Vector3(wide - 0.012, 0.05, HOLE.y * 2.0 - 0.03), P.TIMBER_LIGHT if k % 3 == 1 else P.TIMBER)
	b.use(Tier.DETAIL)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * 0.38, 0.032, -0.06), Vector3(0.07, 0.014, HOLE.y * 2.0 - 0.16), IRON)
		b.box(Vector3(side * 0.38, 0.02, -HOLE.y + 0.01), Vector3(0.12, 0.05, 0.05), IRON_DARK)
	b.box(Vector3(0, 0.034, HOLE.y - 0.14), Vector3(0.16, 0.018, 0.03), IRON_DARK)
	b.pop()


## The lid from its hinge: a frame, bars on edge between it, and the dark under them.
static func _draw_lid(b: PoiBuilder) -> void:
	b.use(Tier.SHELL)
	b.push(0, 0, -HINGE.z)
	b.box(Vector3(0, -0.03, 0), Vector3(HOLE.x * 2.0 - 0.04, 0.012, HOLE.y * 2.0 - 0.04), SHAFT)
	b.use(Tier.DETAIL)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(0, 0, side * (HOLE.y - 0.04)), Vector3(HOLE.x * 2.0 - 0.04, 0.05, 0.05), IRON)
		b.box(Vector3(side * (HOLE.x - 0.045), 0, 0), Vector3(0.05, 0.05, HOLE.y * 2.0 - 0.1), IRON)
	b.box(Vector3.ZERO, Vector3(HOLE.x * 2.0 - 0.12, 0.036, 0.05), IRON)
	for k in 15:
		b.box(Vector3(-0.49 + k * 0.07, 0.002, 0), Vector3(0.026, 0.044, HOLE.y * 2.0 - 0.1), IRON)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * 0.38, 0, -HOLE.y + 0.01), Vector3(0.12, 0.05, 0.05), IRON_DARK)
	b.pop()
