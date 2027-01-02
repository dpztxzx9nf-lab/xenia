extends Node3D
## Four places to steer by, and the ways up to and down from the high ground: the Red Mesa
## radar tower, the freighter aground in Kelp Bay, the broken highway east of Main Town and
## the blast hangar on the airfield.
##
## They are drawn with PoiBuilder like every other place, but they are not WorldField pads:
## the ground is exactly what it was, and each one is set down on it as it lies. What must read
## from kilometres away is always drawn; walls and trim go with distance. Their bodies are
## always solid, so nobody can arrive on a roof before the roof does.
##
## This node lies over the zone, so a place in here is a place in world metres.

const Aim := preload("res://scripts/aim_use.gd")
const NearBy := preload("res://scripts/world_gen/near_by.gd")
const Ladder := preload("res://scripts/world_gen/climbable_ladder.gd")
const StepLadder := preload("res://scripts/world_gen/simready/step_ladder.gd")
const Zipline := preload("res://scripts/world_gen/rooftop_zipline.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Crates := preload("res://scripts/world_gen/world_loot_crates.gd")
const Crate := preload("res://scripts/world_gen/loot_crate.gd")
const CrateMesh := preload("res://scripts/world_gen/loot_crate_mesh.gd")
const HudPrefs := preload("res://scripts/hud_preferences.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Tier := PoiBuilder.Tier

## World x and z of the middle of each. Clear of roads, pads' own buildings and trees; the
## check in tools/qa_landmarks_verticality.gd says if that ever changes.
const RADAR := Vector2(5600, -600)
const HANGAR := Vector2(5750, -480)
const FREIGHTER := Vector2(780, 3762)
const OVERPASS := Vector2(318, -70)
## The launch towers of the ziplines that do not start on a landmark: [x, z, deck height].
const TOWN_LAUNCH := Vector3(150, 28, -64)
const HARBOR_LAUNCH := Vector3(620, 30, 3645)
const SUMMIT_LAUNCH := Vector3(1490.2, 9, -4713.3)
const MEADOW := Vector2(1692.3, -4549.7)

const RADAR_DECK := 30.0
const HANGAR_ROOF := 12.0
const ROAD_DECK := 9.0
const PERCH := 21.0
const SHIP_DECK := 8.0
const DISH_TURN := 9.0  # Seconds for a whole turn.
const SHELL_SEEN := 1600.0
const DETAIL_SEEN := 260.0
const HALO := 3.2
const HALO_NEAR := 110.0  # From here on the halo grows with distance, so it stays a point of light.
const LINING := Color("4a4d52")
const HULL := Color("8a4630")
const HULL_LOW := Color("4d2a24")

## Ladders up the back walls of flat-roofed places: [pad, x, z and yaw of the building, half
## its depth, along the wall, floor, roof line, parapet].
const ROOFS: Array[Array] = [
	[&"main_street", -24.5, -56.2, 90.0, 5.5, 1.3, 0.1, 10.7, 1.5],
	[&"main_street", 25.5, -62.5, -90.0, 5.5, 1.3, 0.1, 7.5, 1.5],
	[&"kelp_bay_port", -27.0, 1.0, 90.0, 5.5, 1.4, 0.1, 7.5, 1.5],
]


## The supply crates in here: the same crates, loot and notes as at the eight places, with
## their own list of spots. world_loot_crates.gd keeps to the places' own.
class Stores:
	extends Crates
	var spots: Array[Array] = []  # [kind, place, world spot, yaw]

	func _ready() -> void:
		name = "Stores"
		hud = LootHud.new()
		add_child(hud)
		for row in spots:
			var crate := Crate.new()
			crate.setup(row[0], row[1], row[2], row[3])
			add_child(crate)
			crates.append(crate)
		_light = OmniLight3D.new()
		_light.omni_range = 3.2
		_light.light_energy = 0.0
		_light.visible = false
		add_child(_light)
		if not WorldSfx.silent:
			for i in 2:
				var voice := AudioStreamPlayer3D.new()
				voice.bus = WorldSfx.effects_bus()
				voice.max_distance = 34.0
				voice.unit_size = 7.0
				add_child(voice)
				_voices.append(voice)


var _askers: Array = []
var landmarks: Dictionary[StringName, Node3D] = {}
var _close := NearBy.new(70.0)
var ladders: Dictionary[StringName, Ladder] = {}
var ziplines: Dictionary[StringName, Zipline] = {}
var stores: Stores
## Optional. Puts up the crates and drums of the landmarks: no_fake_props.gd.
var no_fake: Node3D
var hud: LootHud
var dish: Node3D

var _zone: Node3D
var _player: CharacterBody3D
var _origin := Vector3.ZERO  # Of the landmark being drawn.
var _place := &""
var _spots: Dictionary[StringName, Vector3] = {}  # Floors the ziplines run between.
var _stock: Array[Array] = []
var _beacons: Array[Dictionary] = []
var _bodies: Array[Node] = []
var _seconds := 0.0


func setup(zone: Node3D, player: CharacterBody3D) -> void:
	name = "HorizonLandmarks"
	_zone = zone
	_player = player


func _ready() -> void:
	global_transform = _zone.global_transform
	hud = LootHud.new()
	hud.name = "ClimbHud"
	add_child(hud)
	_raise(&"radar_tower", RADAR, _draw_radar, &"step_concrete")
	_raise(&"dark_hangar", HANGAR, _draw_hangar, &"step_concrete")
	_raise(&"beached_freighter", FREIGHTER, _draw_freighter, &"step_metal")
	_raise(&"broken_overpass", OVERPASS, _draw_overpass, &"step_concrete")
	var overpass := Vector2(_spots[&"overpass"].x, _spots[&"overpass"].z)
	var ship := Vector2(_spots[&"ship"].x, _spots[&"ship"].z)
	_raise(&"town_launch", Vector2(TOWN_LAUNCH.x, TOWN_LAUNCH.z), _draw_launch.bind(TOWN_LAUNCH, overpass), &"step_metal")
	_raise(&"harbor_launch", Vector2(HARBOR_LAUNCH.x, HARBOR_LAUNCH.z), _draw_launch.bind(HARBOR_LAUNCH, ship), &"step_metal")
	_raise(&"summit_launch", Vector2(SUMMIT_LAUNCH.x, SUMMIT_LAUNCH.z), _draw_launch.bind(SUMMIT_LAUNCH, MEADOW), &"step_metal")
	_raise(&"meadow_landing", MEADOW, _draw_meadow, &"step_concrete")
	_raise_bridges()
	_roof_ladders()
	_poi_ladders()
	_string(&"radar_to_hangar", &"radar", &"hangar", "Blast Hangar")
	_string(&"town_to_overpass", &"town_launch", &"overpass", "Broken Overpass")
	_string(&"harbor_to_freighter", &"harbor_launch", &"ship", "Freighter")
	_string(&"summit_to_meadow", &"summit_launch", &"meadow", "High Meadow")
	stores = Stores.new()
	stores.setup(_zone, _player)
	stores.spots = _stock
	add_child(stores)
	_bodies = find_children("*", "StaticBody3D", true, false)


# Each frame

func _process(delta: float) -> void:
	_seconds += delta
	dish.rotation.y = fposmod(_seconds / DISH_TURN, 1.0) * TAU
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var dark: float = _zone.atmosphere.get_light_trigger_factor()
	var steady := HudPrefs.reduced_flashes()
	for beacon in _beacons:
		var part := fposmod(_seconds / float(beacon["every"]), 1.0)
		var lit := 0.75 if steady else 1.0 - smoothstep(0.32, 0.5, part) + smoothstep(0.94, 1.0, part)
		var halo: MeshInstance3D = beacon["halo"]
		var gap := camera.global_position.distance_to(halo.global_position)
		halo.scale = Vector3.ONE * clampf(gap / HALO_NEAR, 1.0, 60.0)
		halo.transparency = 1.0 - lit * lerpf(0.55, 1.0, dark)
		(beacon["bulb"] as Node3D).visible = lit > 0.3
		var light: OmniLight3D = beacon["light"]
		light.visible = dark > 0.05 and gap < 140.0
		light.light_energy = 3.0 * lit * dark


func _physics_process(_delta: float) -> void:
	# Whoever takes a seat has let go of whatever held them.
	if _player.traversal and _player.traversal.get_parent() == self and not _player.is_physics_processing():
		_player.let_go(Vector3.ZERO)


## Called by the open world when its origin moves.
func shift_world(_by: Vector3) -> void:
	global_transform = _zone.global_transform
	force_update_transform()
	for body in _bodies:
		(body as Node3D).force_update_transform()
	for crate in stores.crates:
		if crate.body:
			crate.body.force_update_transform()


## Every frame. `free` says that nothing else wants the key just now.
func tick(free: bool, key: String, pressed: bool) -> void:
	if _player.traversal:
		stores.tick(false, key, false)
		hud.offer("" if _player.gun_post else _jump_name(), "Let Go")  # A gun on a wall says so itself.
		return
	if _askers.is_empty():
		_askers = [Aim.Asker.new(stores.tick, func() -> String: return stores.hud.offered()), Aim.Asker.new(_tick_climbs, func() -> String: return hud.offered())]
	Aim.choose(_askers, free, key, pressed)


func _tick_climbs(free: bool, key: String, pressed: bool) -> void:
	if not free:
		hud.offer("", "")
		return
	var look := Aim.new(_player)
	# The top of a tall one is its whole height away from its foot.
	var close := _close.of(ladders.values(), _player.global_position)
	for ladder: Ladder in close:
		ladder.weigh(look, _player)
	for line: Zipline in ziplines.values():
		line.weigh(look, _player)
	for ladder: Ladder in close:
		if ladder.try_walk_up(_player):
			hud.offer(_jump_name(), "Let Go")
			return
	var best: Node3D = look.take()
	if best == null:
		hud.offer("", "")
		return
	hud.offer(key, best.title())
	if pressed and best.attach(_player):
		hud.offer(_jump_name(), "Let Go")


func offered() -> String:
	if hud and hud.offered() != "":
		return hud.offered()
	return stores.hud.offered() if stores and stores.hud else ""


static func _jump_name() -> String:
	if Controller.in_hand():
		return Settings.pad_binding_label("jump", Settings.values)
	return Settings.binding_label("jump", Settings.values)


# Raising

func _raise(id: StringName, at: Vector2, draw: Callable, step: StringName) -> void:
	var pad := {"id": id, "x": at.x, "z": at.y, "height": _zone.field.height_at(at.x, at.y)}
	_place = id
	_origin = Vector3(at.x, pad["height"], at.y)
	var b := PoiBuilder.new(_zone.field, pad)
	b.group(StringName(String(id).to_pascal_case()))
	var root := Node3D.new()
	root.name = String(id).to_pascal_case()
	root.position = _origin
	landmarks[id] = root
	add_child(root)
	draw.call(b)
	for part: int in [PoiBuilder.DRAW_SKYLINE, PoiBuilder.DRAW_SHELL, PoiBuilder.DRAW_DETAIL]:
		var tier := PoiStreamer._make_tier(b, part)
		for piece in tier.get_children():
			if piece is MeshInstance3D and part != PoiBuilder.DRAW_SKYLINE:
				piece.visibility_range_end = SHELL_SEEN if part == PoiBuilder.DRAW_SHELL else DETAIL_SEEN
		root.add_child(tier)
	var solids := PoiStreamer._make_solids(b)
	for body: Node in solids.get_children():
		body.add_to_group(step)
	root.add_child(solids)
	if no_fake:
		no_fake.hang_all(id, b, _origin)
		# Their doorways stand open.
		for k in b.openings.size():
			if b.openings[k]["kind"] == &"pane":
				no_fake.fit(id, b.openings[k], Transform3D(Basis.IDENTITY, _origin), k)


## A steel truss under and over every stretch of road that crosses the river. The paving itself,
## and what carries a foot or a wheel, comes with the road.
func _raise_bridges() -> void:
	var roads: WorldRoadSplines = _zone.field.roads
	for line in roads.lines:
		var over := range(line["first"], line["first"] + line["count"]).filter(func(i: int) -> bool: return roads.bridge[i] == 1)
		if over.is_empty():
			continue
		var from := roads.point(over[0])
		var to := roads.point(over[-1] + 1)
		var middle := (from + to) * 0.5
		_raise(StringName(String(line["id"]) + "_bridge"), Vector2(middle.x, middle.z), _draw_bridge.bind(from - to), &"step_concrete")


const TRUSS := 64.0  # How long the steel is; the deck runs on to both banks.
const TRUSS_TALL := 6.6
const TRUSS_SIDE := 6.75
const PANEL := 8.0

func _draw_bridge(b: PoiBuilder, along: Vector3) -> void:
	b.push(0, 0, 0, rad_to_deg(atan2(-along.z, along.x)))
	var half := along.length() * 0.5
	var ends := TRUSS * 0.5
	b.use(Tier.SKYLINE)
	b.block(Vector3(0, -0.72, 0), Vector3(half * 2.0, 0.7, TRUSS_SIDE * 2.0 + 0.5), P.CONCRETE_DARK)
	for side: float in [-TRUSS_SIDE, TRUSS_SIDE]:
		# Top and bottom chords, the sloped end posts, then the uprights and a diagonal in each panel.
		b.bar(Vector3(-ends, -0.2, side), Vector3(ends, -0.2, side), 0.4, 0.56, P.GREEN, true)
		b.bar(Vector3(-ends + PANEL, TRUSS_TALL, side), Vector3(ends - PANEL, TRUSS_TALL, side), 0.44, 0.48, P.GREEN, true)
		for way: float in [-1.0, 1.0]:
			b.bar(Vector3(way * ends, 0, side), Vector3(way * (ends - PANEL), TRUSS_TALL, side), 0.44, 0.44, P.GREEN, true)
		var panels := roundi(TRUSS / PANEL)
		for k in range(1, panels):
			var x := -ends + k * PANEL
			b.bar(Vector3(x, 0, side), Vector3(x, TRUSS_TALL, side), 0.26, 0.3, P.GREEN, true)
			if k < panels - 1:
				var down := k < panels * 0.5
				b.bar(Vector3(x, TRUSS_TALL if down else 0.0, side), Vector3(x + PANEL, 0.0 if down else TRUSS_TALL, side), 0.18, 0.22, P.GREEN)
	# The piers stand in the shallows, one under each end of the steel.
	for way: float in [-1.0, 1.0]:
		for side: float in [-4.6, 4.6]:
			var under := _world(b, Vector3(way * ends, 0, side))
			var foot: float = _zone.field.soil_at(under.x, under.z) - _origin.y - 1.6
			b.block(Vector3(way * ends, (foot - 1.6) * 0.5, side), Vector3(1.5, -1.6 - foot, 1.7), P.CONCRETE)
		b.block(Vector3(way * ends, -1.35, 0), Vector3(1.9, 0.6, 13.0), P.CONCRETE)
		# A kerb wall from the steel to the bank.
		for side: float in [-TRUSS_SIDE, TRUSS_SIDE]:
			b.bar(Vector3(way * ends, 0.24, side), Vector3(way * half, 0.24, side), 0.36, 1.24, P.CONCRETE, true)
	b.use(Tier.SHELL)
	for k in range(1, roundi(TRUSS / PANEL)):
		var x := -ends + k * PANEL
		b.bar(Vector3(x, TRUSS_TALL, -TRUSS_SIDE), Vector3(x, TRUSS_TALL, TRUSS_SIDE), 0.3, 0.4, P.GREEN)
		b.bar(Vector3(x, -1.25, -TRUSS_SIDE), Vector3(x, -1.25, TRUSS_SIDE), 0.3, 0.5, P.STEEL_DARK)
		if k < roundi(TRUSS / PANEL) - 1:
			for side: float in [-1.0, 1.0]:
				b.bar(Vector3(x, TRUSS_TALL, side * TRUSS_SIDE), Vector3(x + PANEL, TRUSS_TALL, -side * TRUSS_SIDE), 0.12, 0.12, P.GREEN)
	b.use(Tier.DETAIL)
	for way: float in [-1.0, 1.0]:
		var gate := way * (ends - PANEL)
		b.box(Vector3(gate, TRUSS_TALL - 0.75, 0), Vector3(0.16, 1.1, 7.6), P.WHITE)
		b.letter("MILLBROOK BRIDGE", Vector3(gate + way * 0.1, TRUSS_TALL - 0.75, 0), 0.6, P.CHARCOAL, false, Basis(Vector3.UP, way * PI * 0.5))
	b.pop()


## A place in the builder's current space, in world metres.
func _world(b: PoiBuilder, spot: Vector3) -> Vector3:
	return _origin + b.at * spot


## A ladder from `foot` up to `top`, on a wall that faces `yaw`. `over` is how far past the
## rungs the climber is set down, and `drop` how far below the top.
func _ladder(id: StringName, b: PoiBuilder, foot: Vector3, top: float, yaw: float, over := 1.2, drop := 0.0) -> void:
	var ladder := Ladder.new()
	ladder.name = "Ladder" + String(id).to_pascal_case()
	var local := b.at * Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), foot)
	ladder.setup(Transform3D(local.basis, _origin + local.origin), top - foot.y, Vector3(0, top - foot.y - drop, -over))
	add_child(ladder)
	ladders[id] = ladder


## A ladder that belongs to something else, set in world metres. It is climbed like the ones here.
func add_ladder(id: StringName, foot: Transform3D, tall: float, land: Vector3) -> Ladder:
	var ladder := Ladder.new()
	ladder.name = "Ladder" + String(id).to_pascal_case()
	ladder.setup(foot, tall, land)
	return _keep_ladder(id, ladder)


## A step ladder whose middle stands here, in world metres, front to +z.
func add_step_ladder(id: StringName, stand: Transform3D) -> StepLadder:
	var ladder := StepLadder.new()
	ladder.name = "StepLadder" + String(id).to_pascal_case()
	ladder.plant(stand)
	_keep_ladder(id, ladder)
	return ladder


func _keep_ladder(id: StringName, ladder: Ladder) -> Ladder:
	add_child(ladder)
	ladders[id] = ladder
	_bodies.append_array(ladder.find_children("*", "StaticBody3D", true, false))
	return ladder


## The height, in the builder's current and perhaps tilted space, at which this spot meets the ground.
func _ground_under(b: PoiBuilder, x: float, z: float) -> float:
	var y := 0.0
	for i in 5:
		var spot := _world(b, Vector3(x, y, z))
		y += (_zone.field.height_at(spot.x, spot.z) - spot.y) / b.at.basis.y.y
	return y


func _store(b: PoiBuilder, kind: CrateMesh.Kind, spot: Vector3, yaw: float) -> void:
	_stock.append([kind, _place, _world(b, spot), b.at.basis.get_euler().y + deg_to_rad(yaw)])


func _string(id: StringName, from: StringName, to: StringName, where: String) -> void:
	var line := Zipline.new()
	line.name = "Zipline" + String(id).to_pascal_case()
	line.setup(_spots[from], _spots[to], where)
	add_child(line)
	ziplines[id] = line


func _roof_ladders() -> void:
	for i in ROOFS.size():
		var row: Array = ROOFS[i]
		var pad: Dictionary = _zone.field.poi(row[0])
		var b := PoiBuilder.new(_zone.field, pad)
		_origin = Vector3(pad["x"], pad["height"], pad["z"])
		b.push(row[1], 0, row[2], row[3])
		# Behind the building, so the wall faces its -z. The cornice stands out a little.
		_ladder(StringName("%s_roof_%d" % [row[0], i]), b, Vector3(row[5], row[6], -float(row[4]) - 0.42), row[6] + row[7] + row[8] + 0.14, 180.0, 1.35, float(row[8]) - 0.1)


## Climbable ladders on gas stations, motels, water towers and fuel tanks. The kits leave the
## walls and legs bare; these are the live rungs.
func _poi_ladders() -> void:
	# [id, pad, building x, z, yaw, then a push into the building, foot, top, ladder yaw, over, drop]
	_pad_ladder(&"main_street_gas_roof", &"main_street", -20.0, 43.0, 90.0, Vector3(6.4, 0.1, -14.92), 5.24, 180.0, 1.35, 0.9)
	_pad_ladder(&"desert_rose_gas_roof", &"desert_rose_motel", -22.0, 27.0, 180.0, Vector3(6.4, 0.1, -14.92), 5.24, 180.0, 1.35, 0.9)
	_pad_ladder(&"main_street_motel_roof", &"main_street", 40.0, 78.0, -90.0, Vector3(-8.0, 0.1, -3.92), 6.96, 180.0, 1.25, 0.12)
	_pad_ladder(&"desert_rose_motel_roof", &"desert_rose_motel", -26.0, -42.0, 0.0, Vector3(-10.0, 0.1, -3.92), 6.96, 180.0, 1.25, 0.12)
	_tower_ladder(&"main_street_water_tower", &"main_street", -58.0, -62.0, 25.0, 5.6)
	_tower_ladder(&"desert_rose_water_tower", &"desert_rose_motel", 34.0, -50.0, 15.0, 3.2)
	_tower_ladder(&"camp_water_tower", &"camp", 44.0, -34.0, 13.0, 2.7)
	_tower_ladder(&"water_maple_tower", &"maple_heights", -62.0, -112.0, 19.0, 5.4)
	_tower_ladder(&"water_cinder_tower", &"cinder_ridge", -30.0, -44.0, 13.0, 4.0)
	_tower_ladder(&"water_gulch_tower", &"silver_gulch", 10.5, 19.0, 5.5, 1.5)
	_pad_ladder(&"airfield_fuel_tank", &"airfield", 62.0, -58.0, 0.0, Vector3(10.72, 0.12, -4.6), 7.46, 90.0, 1.15, 0.08)
	_pad_ladder(&"desert_rose_fuel_tank", &"desert_rose_motel", -50.0, 34.0, 0.0, Vector3(2.62, 0.15, 0.0), 5.29, 90.0, 1.1, 0.08)
	_pad_ladder(&"cinder_dump_cab", &"cinder_ridge", 12.4, 6.0, 195.0, Vector3(1.4, 0.08, 5.05), 4.95, 0.0, 1.85, 0.12)
	_pad_ladder(&"cinder_pit_cab", &"cinder_ridge", 91.0, -28.0, 330.0, Vector3(1.4, 0.08, 5.05), 4.95, 0.0, 1.85, 0.12, -15.0)
	# Cars sit on the siding at y = 0.34. Live rungs stand outside the painted ladders.
	_pad_ladder(&"millbrook_caboose", &"millbrook", -90.0, -79.0, 0.0, Vector3(-1.95, 0.08, -4.2), 4.05, -90.0, 0.9, 0.08)
	_pad_ladder(&"millbrook_box", &"millbrook", -90.0, -64.0, 0.0, Vector3(1.95, 0.08, 5.6), 4.5, 90.0, 0.9, 0.08)
	_pad_ladder(&"millbrook_open", &"millbrook", -90.0, -49.0, 0.0, Vector3(-1.95, 0.08, -5.6), 4.5, -90.0, 0.9, 0.08)
	_pad_ladder(&"millbrook_hopper", &"millbrook", -90.0, -34.0, 0.0, Vector3(1.95, 0.08, 5.62), 4.55, 90.0, 0.9, 0.08)
	_pad_ladder(&"millbrook_tank", &"millbrook", -90.0, -19.0, 0.0, Vector3(1.95, 0.08, 0.0), 3.66, 90.0, 0.95, 0.08)
	# The cove quay ladder starts in the sea, outside the seawall, and lands on the quay.
	# Harbor already has its quay ladder from the marina.
	_pad_ladder(&"water_cove_quay", &"gull_cove", 0.0, 0.0, 0.0, Vector3(18.0, -5.29, 150.9), 0.05, 0.0, 1.7, 0.0)


func _pad_ladder(id: StringName, pad_id: StringName, x: float, z: float, yaw: float, foot: Vector3, top: float, face: float, over: float, drop: float, floor := 0.0) -> void:
	var pad: Dictionary = _zone.field.poi(pad_id)
	var b := PoiBuilder.new(_zone.field, pad)
	_origin = Vector3(pad["x"], pad["height"], pad["z"])
	b.push(x, floor, z, yaw)
	_ladder(id, b, foot, top, face, over, drop)


func _tower_ladder(id: StringName, pad_id: StringName, x: float, z: float, tall: float, radius: float) -> void:
	var count := 6 if radius > 3.0 else 4
	var way := Vector2.from_angle(TAU * 0.5 / float(count))
	# Outside the walkway and the splayed legs, landing on the deck and clear of the tank.
	var stand := radius + 1.25 + 0.58
	if radius > 3.0:
		stand = maxf(stand, radius * 1.25 + 0.72)
	var land_r := radius + 0.62
	var foot := Vector3(x + way.x * stand, 0.08, z + way.y * stand)
	var face := rad_to_deg(atan2(way.x, way.y))
	_pad_ladder(id, pad_id, 0.0, 0.0, 0.0, foot, tall + 0.5, face, stand - land_r, 0.06)


## A warning light that can be found from the far side of the map.
func _beacon(into: Node3D, at: Vector3, tint: Color, every: float) -> void:
	var bulb := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.42
	ball.height = 0.84
	ball.radial_segments = 12
	ball.rings = 6
	bulb.mesh = ball
	bulb.material_override = Boot.unshaded(tint)
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bulb.position = at
	into.add_child(bulb)
	var fall := Gradient.new()
	fall.set_color(0, Color(tint, 1.0))
	fall.set_color(1, Color(tint, 0.0))
	fall.add_point(0.35, Color(tint, 0.3))
	var disc := GradientTexture2D.new()
	disc.gradient = fall
	disc.width = 64
	disc.height = 64
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(0.5, 0.5)
	disc.fill_to = Vector2(1.0, 0.5)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	paint.billboard_keep_scale = true
	paint.disable_fog = true
	paint.albedo_texture = disc
	var sheet := QuadMesh.new()
	sheet.size = Vector2.ONE * HALO
	var halo := MeshInstance3D.new()
	halo.mesh = sheet
	halo.material_override = paint
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.position = at
	into.add_child(halo)
	var light := OmniLight3D.new()
	light.light_color = tint
	light.omni_range = 26.0
	light.position = at
	light.visible = false
	into.add_child(light)
	_beacons.append({"bulb": bulb, "halo": halo, "light": light, "every": every})


static func _yaw_to(from: Vector2, to: Vector2) -> float:
	return rad_to_deg(atan2(to.x - from.x, to.y - from.y))


# Red Mesa radar tower

## Its front, +z, looks along the cable to the hangar. The ladder goes up the back.
func _draw_radar(b: PoiBuilder) -> void:
	var top := RADAR_DECK
	b.push(0, 0, 0, _yaw_to(RADAR, HANGAR))
	b.use(Tier.SHELL)
	b.plinth(Rect2(-6, -6, 12, 12), 0.12, P.CONCRETE_DARK, P.SAND)
	b.use(Tier.SKYLINE)
	var foot := b.survey(Rect2(-3, -3, 6, 6)).x - PoiBuilder.BURY
	b.block(Vector3(0, (top + foot) * 0.5 - 0.2, 0), Vector3(6, top - foot - 0.4, 6), P.CONCRETE)
	# Broad red and white bands under the deck: that is what reads against the mesas.
	for k in 4:
		b.box(Vector3(0, 13.0 + k * 3.0, 0), Vector3(6.1, 3.0, 6.1), P.RED if k % 2 == 0 else P.WHITE)
	b.use(Tier.SHELL)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			b.box(Vector3(x * 2.9, 6.0, z * 2.9), Vector3(0.7, 12.0, 0.7), P.CONCRETE_DARK)
			b.bar(Vector3(x * 2.9, top - 4.0, z * 2.6), Vector3(x * 6.0, top - 0.5, 2.6 * z if z < 0.0 else 7.6), 0.35, 0.35, P.STEEL_DARK)
	b.use(Tier.DETAIL)
	for y: float in [4.0, 9.0, 23.0]:
		for yaw: float in [0.0, 90.0, 270.0]:
			b.push(0, y, 0, yaw)
			b.box(Vector3(0, 0, 3.03), Vector3(1.3, 1.7, 0.16), P.WHITE)
			PoiParts.shallow_window(b, Vector3(0, -0.7, 3.12), Vector2(1.0, 1.4))
			b.pop()
	b.use(Tier.SKYLINE)
	b.block(Vector3(0, top - 0.2, 2.75), Vector3(13, 0.4, 11.5), P.CONCRETE)
	b.box(Vector3(0, top - 0.2, 2.75), Vector3(13.14, 0.18, 11.64), P.RUST)
	b.use(Tier.SHELL)
	PoiParts.rail(b, Vector3(-6.4, top, -2.95), Vector3(-0.7, top, -2.95), P.MUSTARD, 1.1, 3)
	PoiParts.rail(b, Vector3(0.7, top, -2.95), Vector3(6.4, top, -2.95), P.MUSTARD, 1.1, 3)
	for x: float in [-6.4, 6.4]:
		PoiParts.rail(b, Vector3(x, top, -2.95), Vector3(x, top, 8.4), P.MUSTARD, 1.1, 3)
		PoiParts.rail(b, Vector3(x, top, 8.4), Vector3(signf(x) * 1.5, top, 8.4), P.MUSTARD, 1.1, 3)
	# The cab: open at the back, glass on the other three sides.
	b.use(Tier.SKYLINE)
	b.push(0, top, 2.2)
	var side := [PoiParts.clear_window(0, 1.0, 3.8, 1.5)]
	PoiParts.walls(b, 7.0, 5.6, 3.2, P.WHITE, [PoiParts.clear_window(0, 1.0, 5.4, 1.5)], [PoiParts.doorway(2.0, 1.6, 2.5, P.RUST)], side, side, P.RUST)
	b.block(Vector3(0, 3.4, 0), Vector3(8.2, 0.4, 6.8), P.RUST)
	b.box(Vector3(0, 3.7, 0), Vector3(6.4, 0.24, 5.0), P.WHITE)
	b.turned([Vector2(2.2, 3.6), Vector2(1.3, 5.0), Vector2(0.9, 8.4), Vector2(1.5, 8.6), Vector2(1.5, 9.1), Vector2(0, 9.1)], 12, [P.STEEL, P.STEEL, P.STEEL_DARK])
	b.solid_box(Vector3(0, 6.3, 0), Vector3(2.0, 5.4, 2.0))
	b.lamp(Vector3(0, 2.7, 0), 7.0, 0.6)
	_store(b, CrateMesh.Kind.AMMO, Vector3(2.2, 0.0, -1.5), 0.0)
	_raise_dish(b, Vector3(0, 9.1, 0))
	b.pop()
	_ladder(&"radar_tower", b, Vector3(0, 0.12, -3.36), top, 180.0)
	_spots[&"radar"] = _world(b, Vector3(0, top, 6.3))
	b.pop()


## The dish turns on its own node about the tower's middle.
func _raise_dish(b: PoiBuilder, at: Vector3) -> void:
	var d := PoiBuilder.new(null, {"x": 0.0, "z": 0.0, "height": 0.0})
	d.tier = Tier.SKYLINE
	var mid := Vector3(0, 3.6, 2.4)
	var tilt := 16.0
	var turn := Basis(Vector3.RIGHT, deg_to_rad(90.0 - tilt))
	PoiParts.dish(d, mid, 0.0, tilt, 6.4)
	d.turned([Vector2(6.55, 2.5), Vector2(6.75, 2.62), Vector2(6.55, 2.76)], 14, [P.RED], mid, turn)
	for k in 8:
		var out := Vector2.from_angle(TAU * k / 8.0)
		d.bar(mid + turn * Vector3(out.x * 0.6, -1.3, out.y * 0.6), mid + turn * Vector3(out.x * 6.2, 2.0, out.y * 6.2), 0.16, 0.16, P.STEEL_DARK)
		if k % 2 == 0:
			d.bar(mid + turn * Vector3(out.x * 5.4, 2.0, out.y * 5.4), mid + turn * Vector3(0, 5.6, 0), 0.12, 0.12, P.CHARCOAL)
	d.box(mid + turn * Vector3(0, 5.7, 0), Vector3(0.8, 0.8, 0.8), P.RED, turn)
	for x: float in [-1.3, 1.3]:
		d.bar(Vector3(x, 0, 0), Vector3(x, 3.4, 0.6), 0.5, 0.6, P.STEEL)
	d.box(Vector3(0, 0.15, 0), Vector3(3.4, 0.5, 2.6), P.STEEL_DARK)
	d.box(Vector3(0, 3.3, 0.5), Vector3(3.6, 1.0, 1.4), P.STEEL_DARK)
	d.box(Vector3(0, 2.6, -2.2), Vector3(2.2, 1.6, 1.4), P.CHARCOAL)
	d.bar(Vector3(0, 3.0, -1.8), Vector3(0, 3.3, 0.4), 0.5, 0.5, P.STEEL_DARK)
	d.bar(Vector3(0, 3.2, -1.2), Vector3(0, 11.6, -1.2), 0.26, 0.26, P.STEEL_DARK)
	dish = PoiStreamer._make_tier(d, PoiBuilder.DRAW_SKYLINE)
	dish.name = "Dish"
	dish.position = b.at * at
	landmarks[_place].add_child(dish)
	_beacon(dish, Vector3(0, 11.9, -1.2), Color("ff2a18"), 1.5)


# Red Mesa blast hangar

## Walls and a roof a metre thick and no windows. Its door, +z, looks west down the airfield.
## A blast wall stands across the way in and a second one closes off the store at the back,
## so what light comes through the door has gone before it gets there.
func _draw_hangar(b: PoiBuilder) -> void:
	var half := 17.0
	var deep := 22.0
	var roof := HANGAR_ROOF
	var tall := roof - 1.0
	var door := Vector2(13.0, 6.6)
	b.push(0, 0, 0, -90)
	b.use(Tier.SHELL)
	b.plinth(Rect2(-half - 0.4, -deep - 0.4, half * 2.0 + 0.8, deep * 2.0 + 0.8), 0.08, P.CONCRETE_DARK, P.SAND)
	b.use(Tier.SKYLINE)
	var wing := half - door.x * 0.5
	for way: float in [-1.0, 1.0]:
		b.block(Vector3(way * (half - 0.5), tall * 0.5, 0), Vector3(1.0, tall, deep * 2.0), P.CONCRETE)
		b.block(Vector3(way * (half - wing * 0.5), tall * 0.5, deep - 0.5), Vector3(wing, tall, 1.02), P.CONCRETE)
	b.block(Vector3(0, tall * 0.5, -deep + 0.5), Vector3(half * 2.0, tall, 1.0), P.CONCRETE)
	b.block(Vector3(0, (door.y + tall) * 0.5, deep - 0.5), Vector3(door.x, tall - door.y, 1.0), P.CONCRETE)
	b.block(Vector3(0, roof - 0.5, 0), Vector3(half * 2.0 + 1.2, 1.0, deep * 2.0 + 1.2), P.CONCRETE_DARK)
	b.box(Vector3(0, roof - 0.5, 0), Vector3(half * 2.0 + 1.34, 0.36, deep * 2.0 + 1.34), P.RUST)
	b.use(Tier.SHELL)
	# A low kerb round the roof, open where the ladder comes up.
	for way: float in [-1.0, 1.0]:
		b.block(Vector3(0, roof + 0.2, way * (deep + 0.45)), Vector3(half * 2.0 + 1.2, 0.4, 0.3), P.CONCRETE)
	b.block(Vector3(-half - 0.45, roof + 0.2, 0), Vector3(0.3, 0.4, deep * 2.0 + 0.6), P.CONCRETE)
	b.block(Vector3(half + 0.45, roof + 0.2, 6.5), Vector3(0.3, 0.4, 31.6), P.CONCRETE)
	b.block(Vector3(half + 0.45, roof + 0.2, -16.5), Vector3(0.3, 0.4, 11.6), P.CONCRETE)
	# Buttresses, and a hood over the door.
	for k in 5:
		var z := -18.0 + k * 9.0
		for way: float in [-1.0, 1.0]:
			var foot := minf(b.ground(way * (half + 1.0), z), 0.0) - PoiBuilder.BURY
			b.hull(PoiBuilder.corners_of(Rect2(minf(way * half, way * (half + 1.5)), z - 0.7, 1.5, 1.4), foot, Rect2(minf(way * half, way * (half + 0.5)), z - 0.7, 0.5, 1.4), tall), P.CONCRETE_DARK)
	b.block(Vector3(0, door.y + 0.75, deep + 1.4), Vector3(door.x + 3.0, 0.7, 2.8), P.CONCRETE_DARK)
	for way: float in [-1.0, 1.0]:
		b.block(Vector3(way * (door.x * 0.5 + 0.9), (door.y + 0.4) * 0.5, deep + 1.2), Vector3(1.2, door.y + 0.4, 2.4), P.CONCRETE_DARK)
		b.use(Tier.DETAIL)
		for k in 8:
			b.box(Vector3(way * (door.x * 0.5 + 0.9), 0.5 + k * 0.8, deep + 2.42), Vector3(1.22, 0.4, 0.06), P.MUSTARD if k % 2 == 0 else P.CHARCOAL)
		b.use(Tier.SHELL)
	b.letter("BLAST HANGAR 4", Vector3(0, 9.4, deep + 0.04), 1.5, P.RUST)
	b.letter("4", Vector3(-half - 0.04, 6.0, 9.0), 5.0, P.RUST, false, Basis(Vector3.UP, -PI * 0.5))
	b.letter("4", Vector3(half + 0.04, 6.0, 9.0), 5.0, P.RUST, false, Basis(Vector3.UP, PI * 0.5))
	# Inside: the blast wall, the back store, and dark lining over all of it.
	b.block(Vector3(-5.0, tall * 0.5, 11.5), Vector3(22.0, tall, 1.0), LINING)
	b.block(Vector3(-13.25, tall * 0.5, -7.5), Vector3(5.5, tall, 0.8), LINING)
	b.block(Vector3(4.25, tall * 0.5, -7.5), Vector3(23.5, tall, 0.8), LINING)
	b.block(Vector3(-9.0, (tall + 3.2) * 0.5, -7.5), Vector3(3.0, tall - 3.2, 0.8), LINING)
	var room := half - 1.0
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * (room - 0.03), tall * 0.5, 0), Vector3(0.06, tall, deep * 2.0 - 2.0), LINING)
	b.box(Vector3(0, tall * 0.5, -deep + 1.03), Vector3(room * 2.0, tall, 0.06), LINING)
	b.box(Vector3(0, tall - 0.03, 0), Vector3(room * 2.0, 0.06, deep * 2.0 - 2.0), LINING.darkened(0.2))
	b.box(Vector3(0, 0.095, 0), Vector3(room * 2.0, 0.03, deep * 2.0 - 1.0), LINING.darkened(0.1))
	for spot: Vector2 in [Vector2(-7.5, 2.0), Vector2(7.5, 2.0)]:
		b.block(Vector3(spot.x, tall * 0.5, spot.y), Vector3(1.2, tall, 1.2), LINING.lightened(0.06))
	b.use(Tier.DETAIL)
	b.box(Vector3(-9.0, 3.3, -7.05), Vector3(3.6, 0.3, 0.12), P.MUSTARD.darkened(0.25))
	for x: float in [-10.65, -7.35]:
		b.box(Vector3(x, 1.6, -7.05), Vector3(0.3, 3.2, 0.12), P.MUSTARD.darkened(0.25))
	b.use(Tier.SHELL)
	PoiParts.crate(b, 13.6, 0.08, -4.6, 8)
	PoiParts.crate(b, 13.4, 0.08, -2.4, -14)
	PoiParts.crate(b, -13.6, 0.08, 8.6, 20)
	PoiParts.crate(b, 6.0, 0.08, -12.0, 33)
	for k in 3:
		PoiParts.barrel(b, 14.6, 0.08, 4.0 + k * 0.9, k * 50.0)
	_store(b, CrateMesh.Kind.SUPPLY, Vector3(1.0, 0.1, -19.4), 0.0)
	_store(b, CrateMesh.Kind.AMMO, Vector3(-3.0, 0.1, -19.4), 0.0)
	_store(b, CrateMesh.Kind.MED, Vector3(13.6, 0.1, -14.0), -90.0)
	_ladder(&"dark_hangar", b, Vector3(half + 0.96, _ground_under(b, half + 1.4, -10.0), -10.0), roof, 90.0)
	_spots[&"hangar"] = _world(b, Vector3.UP * roof)
	b.pop()


# Kelp Bay freighter

## Driven up the beach bow first and left leaning. In here y = 0 is the keel, the bow is at
## -z and the low side is -x. Everything tilts with the hull.
func _draw_freighter(b: PoiBuilder) -> void:
	var yaw := Basis(Vector3.UP, deg_to_rad(-14.0))
	# Lay the keel along the beach under it, sunk into the sand.
	var bow := yaw * Vector3(0, 0, -34)
	var stern := yaw * Vector3(0, 0, 34)
	var bow_y := b.ground(bow.x, bow.z)
	var stern_y := b.ground(stern.x, stern.z)
	var pitch := atan2(bow_y - stern_y, 68.0)
	b.at = Transform3D(yaw * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, deg_to_rad(4.5)), Vector3(0, (bow_y + stern_y) * 0.5 - 1.3, 0))
	var deck := SHIP_DECK
	b.use(Tier.SKYLINE)
	_ship_part(b, -24.0, 34.0, 7.5, 7.5, deck, deck)
	_ship_part(b, -43.0, -24.0, 0.7, 7.5, deck + 2.0, deck)
	_ship_part(b, 34.0, 42.0, 7.5, 5.2, deck, deck)
	b.use(Tier.SHELL)
	b.box(Vector3(0, deck + 0.012, 5), Vector3(14.6, 0.03, 57.6), P.STEEL_DARK.darkened(0.15))
	_bulwarks(b, deck)
	b.letter("KELP STAR", Vector3(-7.56, 6.2, -12.0), 1.7, P.CREAM, false, Basis(Vector3.UP, -PI * 0.5))
	b.letter("KELP STAR", Vector3(7.56, 6.2, -14.0), 1.7, P.CREAM, false, Basis(Vector3.UP, PI * 0.5))
	b.use(Tier.DETAIL)
	for k in 22:
		var dice := hash(Vector2i(k, 77))
		var way := -1.0 if k % 2 == 0 else 1.0
		b.box(Vector3(way * 7.52, 2.9 + (dice % 40) * 0.09, -21.0 + (dice >> 7) % 50), Vector3(0.06, 0.5 + (dice >> 13) % 4 * 0.35, 0.8 + (dice >> 17) % 5 * 0.5), [P.RUST, HULL_LOW, P.RUST.darkened(0.25)][dice % 3])
	b.use(Tier.SHELL)
	# A torn length of side plating makes the way up from the sand, on the low side.
	var toe := Vector3(-23.5, _ground_under(b, -23.5, -6.0) - 0.35, -6.0)
	b.bar(Vector3(-7.4, deck - 0.12, -6.0), toe, 4.0, 0.24, P.RUST, true)
	for k in 9:
		var spot := Vector3(-7.4, deck, -6.0).lerp(toe + Vector3.UP * 0.12, (k + 0.7) / 10.0)
		b.box(spot, Vector3(0.12, 0.08, 3.7), HULL_LOW, PoiBuilder.along(Vector3(-7.4, deck - 0.12, -6.0) - toe) * Basis(Vector3.UP, PI * 0.5))
	# Cargo, with a lane left clear amidships. The middle boxes stand open at both ends.
	PoiKitHarbor.container(b, -5.3, deck, -18.0, 90.0, P.TEAL)
	PoiKitHarbor.container(b, -5.3, deck + 2.64, -18.0, 90.0, P.MUSTARD)
	PoiKitHarbor.container(b, 5.3, deck, -18.6, 90.0, P.ORANGE)
	_open_box(b, 0.0, deck, -18.0, P.NAVY)
	PoiKitHarbor.container(b, -5.3, deck, 9.0, 90.0, P.RED)
	PoiKitHarbor.container(b, -5.3, deck + 2.64, 9.4, 90.0, P.CREAM)
	_open_box(b, 0.0, deck, 9.0, P.GREEN)
	PoiParts.crate(b, 4.4, deck, 3.4, 12)
	PoiParts.crate(b, 2.7, deck, -23.3, -20)
	b.use(Tier.SKYLINE)
	for z: float in [-28.0, 17.0]:
		b.drum(Vector3(-2.2, deck - 0.3, z), 0.42, 15.0, P.ORANGE, 10)
		var way := 1.0 if z < 0.0 else -1.0
		b.bar(Vector3(-2.2, deck + 5.4, z), Vector3(-0.6, deck + 11.4, z + way * 11.0), 0.34, 0.34, P.ORANGE)
		b.bar(Vector3(-2.2, deck + 14.4, z), Vector3(-0.6, deck + 11.4, z + way * 11.0), 0.08, 0.08, P.CHARCOAL)
	_bridge(b, deck)
	_ladder(&"beached_freighter", b, Vector3(7.94, _ground_under(b, 8.3, -2.0), -2.0), deck, 90.0, 1.35)
	_store(b, CrateMesh.Kind.SUPPLY, Vector3(-3.4, deck, 28.6), 90.0)
	# The cable comes in over the low side and is made fast on the high one.
	_spots[&"ship"] = _world(b, Vector3(4.6, deck, -5.6))


## A length of hull between two frames, each with its own half width and deck height.
func _ship_part(b: PoiBuilder, from: float, to: float, half_from: float, half_to: float, deck_from: float, deck_to: float) -> void:
	var line := 2.6
	var thin := 0.72
	var low := func(half: float, y: float, z: float, way: float) -> Vector3: return Vector3(way * half, y, z)
	b.hull([low.call(half_from * thin, 0.0, from, -1.0), low.call(half_from * thin, 0.0, from, 1.0), low.call(half_to * thin, 0.0, to, 1.0), low.call(half_to * thin, 0.0, to, -1.0),
		low.call(half_from, line, from, -1.0), low.call(half_from, line, from, 1.0), low.call(half_to, line, to, 1.0), low.call(half_to, line, to, -1.0)] as Array[Vector3], HULL_LOW)
	b.hull([low.call(half_from, line, from, -1.0), low.call(half_from, line, from, 1.0), low.call(half_to, line, to, 1.0), low.call(half_to, line, to, -1.0),
		low.call(half_from, deck_from, from, -1.0), low.call(half_from, deck_from, from, 1.0), low.call(half_to, deck_to, to, 1.0), low.call(half_to, deck_to, to, -1.0)] as Array[Vector3], HULL, true, P.STEEL_DARK)


## Plating along both edges of the deck, open at the ramp and at the ladder.
func _bulwarks(b: PoiBuilder, deck: float) -> void:
	var up := Vector3.UP * 0.5
	for run: Array in [[-7.36, -24.0, -8.3], [-7.36, -3.7, 34.0], [7.36, -24.0, -2.7], [7.36, -1.3, 34.0]]:
		b.bar(Vector3(run[0], deck, run[1]) + up, Vector3(run[0], deck, run[2]) + up, 0.24, 1.0, HULL, true)
		b.bar(Vector3(run[0], deck, run[1]) + up * 2.1, Vector3(run[0], deck, run[2]) + up * 2.1, 0.36, 0.12, P.CREAM)
	for way: float in [-1.0, 1.0]:
		b.bar(Vector3(way * 7.3, deck + 0.5, -24.0), Vector3(way * 0.7, deck + 2.5, -42.8), 0.24, 1.0, HULL, true)
		b.bar(Vector3(way * 7.3, deck + 0.5, 34.0), Vector3(way * 5.1, deck + 0.5, 41.9), 0.24, 1.0, HULL, true)
	b.bar(Vector3(-5.1, deck + 0.5, 41.9), Vector3(5.1, deck + 0.5, 41.9), 0.24, 1.0, HULL, true)


## A container with both ends gone, to walk or to shoot through.
func _open_box(b: PoiBuilder, x: float, y: float, z: float, tint: Color) -> void:
	b.push(x, y, z)
	for way: float in [-1.0, 1.0]:
		b.block(Vector3(way * 1.19, 1.32, 0), Vector3(0.1, 2.64, 12.0), tint)
		for end: float in [-1.0, 1.0]:
			b.box(Vector3(way * 1.17, 1.32, end * 5.92), Vector3(0.2, 2.66, 0.2), tint.darkened(0.25))
	b.block(Vector3(0, 2.58, 0), Vector3(2.48, 0.12, 12.0), tint)
	var was := b.use(Tier.DETAIL)
	for k in 19:
		for way: float in [-1.0, 1.0]:
			b.box(Vector3(way * 1.26, 1.32, -5.4 + k * 0.6), Vector3(0.06, 2.3, 0.28), tint.lightened(0.07))
	b.use(was)
	b.pop()


## The deckhouse, the bridge over it, and the funnel.
func _bridge(b: PoiBuilder, deck: float) -> void:
	var storey := 3.4
	b.push(0, deck, 26.0, 180)
	# In here the front is +z, towards the bow, and +x is the low side.
	b.use(Tier.SKYLINE)
	var side := [PoiParts.clear_window(-2.4, 1.0, 1.6, 1.2), PoiParts.clear_window(2.0, 1.0, 1.6, 1.2)]
	PoiParts.walls(b, 11.0, 10.4, storey, P.WHITE, [PoiParts.doorway(0, 1.8, 2.5, P.TEAL), PoiParts.clear_window(-3.4, 1.0, 1.8, 1.2), PoiParts.clear_window(3.4, 1.0, 1.8, 1.2)], [], side, side, P.TEAL)
	b.block(Vector3(0, storey + 0.12, 0.35), Vector3(14.6, 0.24, 14.5), P.STEEL_DARK)
	b.box(Vector3(0, storey + 0.12, 0.35), Vector3(14.7, 0.14, 14.6), P.TEAL)
	var top := storey + 0.24
	b.push(0, top, -1.4)
	PoiParts.walls(b, 8.4, 5.6, 2.9, P.WHITE, [PoiParts.clear_window(0, 1.0, 6.8, 1.3)], [], [PoiParts.doorway(0.4, 1.5, 2.3, P.TEAL)], [PoiParts.doorway(-0.4, 1.5, 2.3, P.TEAL)], P.TEAL)
	b.block(Vector3(0, 3.04, 0), Vector3(9.6, 0.28, 6.8), P.TEAL)
	b.bar(Vector3(2.6, 3.1, -1.6), Vector3(2.6, 9.4, -1.6), 0.24, 0.24, P.WHITE)
	b.bar(Vector3(1.0, 7.4, -1.6), Vector3(4.2, 7.4, -1.6), 0.14, 0.14, P.WHITE)
	_beacon(landmarks[_place], b.at * Vector3(2.6, 9.8, -1.6), Color("ffb02e"), 3.2)
	b.lamp(Vector3(0, 2.6, 0), 7.0, 0.5)
	_store(b, CrateMesh.Kind.MED, Vector3(0.0, 0.0, -1.9), 0.0)
	b.use(Tier.SHELL)
	# Up on to the bridge roof, from the deck behind it.
	_ladder(&"freighter_bridge", b, Vector3(-2.4, 0.0, -3.78), 3.18, 180.0, 1.5)
	b.pop()
	for x: float in [-7.2, 7.2]:
		PoiParts.rail(b, Vector3(x, top, -6.8), Vector3(x, top, 7.5), P.WHITE)
	PoiParts.rail(b, Vector3(-7.2, top, -6.8), Vector3(7.2, top, -6.8), P.WHITE)
	PoiParts.rail(b, Vector3(-5.2, top, 7.5), Vector3(7.2, top, 7.5), P.WHITE)
	# The stair from the main deck, up the high side.
	PoiParts.flight(b, Vector3(-6.2, 0.0, 12.9), Vector3(-6.2, top, 7.5), 1.4, P.STEEL, P.STEEL_DARK)
	b.use(Tier.SKYLINE)
	b.turned([Vector2(1.9, 0), Vector2(1.7, 9.4), Vector2(1.95, 9.6), Vector2(1.95, 9.9), Vector2(1.4, 9.9), Vector2(1.4, 9.0), Vector2(0, 9.0)], 14, [P.TEAL, P.CHARCOAL, P.CHARCOAL, P.CHARCOAL, P.CHARCOAL, P.CHARCOAL], Vector3(0, 0, -9.0))
	b.turned([Vector2(1.84, 6.0), Vector2(1.8, 7.8)], 14, [P.CREAM], Vector3(0, 0, -9.0))
	if b.wants & PoiBuilder.SOLID:
		b.solid_box(Vector3(0, 4.9, -9.0), Vector3(3.0, 9.8, 3.0))
	b.pop()


# The broken overpass

## Two ramps, two lengths of deck and nothing between them but the slab that fell. It runs
## east and west; y = 0 is the ground at its middle.
func _draw_overpass(b: PoiBuilder) -> void:
	var top := ROAD_DECK
	var wide := 5.5
	b.use(Tier.SKYLINE)
	for way: float in [-1.0, 1.0]:
		var toe := b.ground(way * 87.0, 0) - 0.05
		var foot := minf(b.survey(Rect2(minf(way * 44.0, way * 87.0), -wide, 43, wide * 2.0)).x, toe) - 1.0
		var inner := way * 44.0
		var outer := way * 87.0
		b.hull([Vector3(outer, foot, -wide), Vector3(inner, foot, -wide), Vector3(inner, foot, wide), Vector3(outer, foot, wide),
			Vector3(outer, toe, -wide), Vector3(inner, top, -wide), Vector3(inner, top, wide), Vector3(outer, toe, wide)] as Array[Vector3], P.CONCRETE, true, P.ASPHALT)
		for z: float in [-wide + 0.16, wide - 0.16]:
			b.bar(Vector3(inner, top + 0.42, z), Vector3(way * 80.0, lerpf(top, toe, 36.0 / 43.0) + 0.42, z), 0.32, 0.9, P.CONCRETE_DARK, true)
	_deck(b, -44.0, -9.0)
	_deck(b, 10.0, 44.0)
	_parapet(b, -44.0, -9.6, -wide)
	_parapet(b, -44.0, -9.6, wide)
	_parapet(b, 10.8, 44.0, -wide)
	_parapet(b, 10.8, 35.3, wide)
	_parapet(b, 36.7, 44.0, wide)
	for x: float in [-20.0, 15.0, 36.0]:
		_pier(b, x, top - 1.9)
	# The slab that fell: still a way up for anyone on foot.
	b.bar(Vector3(-8.8, top - 0.45, 0), Vector3(8.4, -0.5, 0), wide * 2.0 - 1.6, 0.8, P.CONCRETE_DARK, true)
	b.use(Tier.SHELL)
	b.bar(Vector3(-8.6, top - 0.03, 0), Vector3(8.0, 0.03, 0), wide * 2.0 - 2.8, 0.06, P.ASPHALT)
	_ruin(b, top, wide)
	_pocket(b, top, wide)
	_pylon(b, wide)
	# Lane paint on what is left.
	b.use(Tier.DETAIL)
	for k in 8:
		for x: float in [-41.0 + k * 4.4, 12.6 + k * 4.4]:
			if x < -11.0 or x > 12.0 and x < 43.0:
				b.box(Vector3(x, top + 0.035, 0), Vector3(2.2, 0.03, 0.22), P.WHITE)
	for run: Array in [[-44.0, -9.4], [10.4, 44.0]]:
		for z: float in [-4.7, 4.7]:
			b.box(Vector3((run[0] + run[1]) * 0.5, top + 0.035, z), Vector3(run[1] - run[0], 0.03, 0.16), P.MUSTARD)
	# The gantry still says where the road went.
	b.use(Tier.SKYLINE)
	for z: float in [-5.2, 5.2]:
		b.block(Vector3(42.0, top + 3.6, z), Vector3(0.45, 7.2, 0.45), P.STEEL)
	b.box(Vector3(42.0, top + 7.0, 0), Vector3(0.5, 0.5, 10.8), P.STEEL)
	b.block(Vector3(41.7, top + 5.8, 0), Vector3(0.2, 2.6, 9.6), P.GREEN)
	b.use(Tier.SHELL)
	b.box(Vector3(41.66, top + 5.8, 0), Vector3(0.2, 2.36, 9.36), P.WHITE)
	b.box(Vector3(41.63, top + 5.8, 0), Vector3(0.2, 2.2, 9.2), P.GREEN)
	b.letter("RED MESA 3", Vector3(41.5, top + 5.8, 0), 0.9, P.WHITE, false, Basis(Vector3.UP, -PI * 0.5))
	_ladder(&"broken_overpass", b, Vector3(36.0, _ground_under(b, 36.0, wide + 0.9), wide + 0.38), top, 0.0, 1.3)
	_spots[&"overpass"] = _world(b, Vector3(32.0, top, 0))


func _deck(b: PoiBuilder, from: float, to: float) -> void:
	var mid := (from + to) * 0.5
	b.block(Vector3(mid, ROAD_DECK - 0.45, 0), Vector3(to - from, 0.9, 11.0), P.CONCRETE)
	b.box(Vector3(mid, ROAD_DECK + 0.01, 0), Vector3(to - from, 0.03, 10.3), P.ASPHALT)
	for z: float in [-3.6, 0.0, 3.6]:
		b.box(Vector3(mid, ROAD_DECK - 1.3, z), Vector3(to - from - 0.8, 0.9, 0.8), P.CONCRETE_DARK)


func _parapet(b: PoiBuilder, from: float, to: float, z: float) -> void:
	z -= signf(z) * 0.16
	b.block(Vector3((from + to) * 0.5, ROAD_DECK + 0.42, z), Vector3(to - from, 0.9, 0.32), P.CONCRETE_DARK)
	b.box(Vector3((from + to) * 0.5, ROAD_DECK + 0.92, z), Vector3(to - from, 0.12, 0.44), P.CONCRETE)


func _pier(b: PoiBuilder, x: float, top: float) -> void:
	for z: float in [-3.4, 3.4]:
		b.leg(x, z, top, 1.5, P.CONCRETE)
	b.block(Vector3(x, top - 0.5, 0), Vector3(2.0, 1.2, 10.6), P.CONCRETE)


## Torn edges, bent steel and the blocks that came down with the slab.
func _ruin(b: PoiBuilder, top: float, wide: float) -> void:
	for side: Array in [[-9.0, 1.0], [10.0, -1.0]]:
		var x: float = side[0]
		var way: float = side[1]
		for k in 7:
			var z := -wide + 0.9 + k * 1.53
			var out := 0.3 + 0.9 * absf(sin(k * 2.7 + x))
			if way < 0.0 or absf(z) > 4.6:
				b.block(Vector3(x + way * out * 0.5, top - 0.55, z), Vector3(out, 0.6, 1.3), P.CONCRETE_DARK)
		var was := b.use(Tier.DETAIL)
		for k in 12:
			var z := -wide + 0.5 + k * 0.91
			var bent := sin(k * 4.1 + x)
			var from := Vector3(x, top - 0.3 - 0.4 * (k % 2), z)
			var knee := from + Vector3(way * (1.5 + 0.4 * bent), -0.1, bent * 0.2)
			b.bar(from, knee, 0.06, 0.06, P.RUST)
			b.bar(knee, knee + Vector3(way * 0.5, -0.9 + bent * 0.7, bent * 0.4), 0.06, 0.06, P.RUST)
		b.use(was)
	for k in 11:
		var dice := hash(Vector2i(k, 31))
		var spot := Vector2(3.0 + (dice % 90) * 0.1, (5.6 + (dice >> 7) % 30 * 0.12) * (1.0 if k % 2 == 0 else -1.0))
		var size := 0.8 + (dice >> 12) % 10 * 0.12
		b.block(Vector3(spot.x, b.ground(spot.x, spot.y) + size * 0.2, spot.y), Vector3(size * 1.3, size, size), P.CONCRETE_DARK if k % 3 else P.CONCRETE, Basis.from_euler(Vector3(0.4 * sin(k), k * 0.9, 0.35 * cos(k * 1.7))))


## Under the west deck, against the ramp: walled on the north, half walled on the south.
func _pocket(b: PoiBuilder, top: float, wide: float) -> void:
	var foot := b.survey(Rect2(-44, -wide, 24, wide * 2.0)).x - PoiBuilder.BURY
	var tall := top - 0.9 - foot
	b.block(Vector3(-32.5, foot + tall * 0.5, -wide + 0.25), Vector3(23.0, tall, 0.5), P.CONCRETE)
	b.block(Vector3(-37.5, foot + tall * 0.5, wide - 0.25), Vector3(13.0, tall, 0.5), P.CONCRETE)
	b.block(Vector3(-31.0, foot + tall * 0.5, -1.6), Vector3(0.6, tall, 7.4), LINING)
	b.box(Vector3(-43.95, foot + tall * 0.5, 0), Vector3(0.12, tall, wide * 2.0 - 1.0), LINING)
	b.box(Vector3(-37.5, foot + tall * 0.5, wide - 0.53), Vector3(13.0, tall, 0.06), LINING)
	b.box(Vector3(-37.5, foot + tall * 0.5, -wide + 0.53), Vector3(13.0, tall, 0.06), LINING)
	PoiParts.barrel(b, -28.4, b.ground(-28.4, -3.6), -3.6)
	PoiParts.crate(b, -26.6, b.ground(-26.6, -3.8), -3.8, 16)
	_store(b, CrateMesh.Kind.SUPPLY, Vector3(-41.6, b.ground(-41.6, -1.5), -1.5), 90.0)


## The bridge tower. One leg stands whole, and the other broke off level with the crossbeam,
## which is the best perch for miles.
func _pylon(b: PoiBuilder, wide: float) -> void:
	b.use(Tier.SKYLINE)
	var x := -14.0
	var z := wide + 1.5
	var tall := 34.0
	for way: float in [-1.0, 1.0]:
		var top := tall if way < 0.0 else PERCH
		var foot := b.ground(x, way * z) - 1.2
		b.block(Vector3(x, (top + foot) * 0.5, way * z), Vector3(2.2, top - foot, 2.2), P.ORANGE)
	b.block(Vector3(x, PERCH - 0.9, 0), Vector3(1.9, 1.8, z * 2.0 - 2.2), P.ORANGE)
	b.hull(PoiBuilder.corners_of(Rect2(x - 1.1, -z - 1.1, 2.2, 2.2), tall, Rect2(x - 0.7, -z - 0.7, 1.4, 1.4), tall + 1.6), P.CREAM)
	b.bar(Vector3(x, tall + 1.4, -z), Vector3(x, tall + 4.0, -z), 0.18, 0.18, P.CHARCOAL)
	_beacon(landmarks[_place], Vector3(x, tall + 4.3, -z), Color("dff1ff"), 4.6)
	for k in 5:
		b.bar(Vector3(x, tall - 1.0 - k * 2.4, -z + 1.0), Vector3(-18.0 - (4 - k) * 5.4, ROAD_DECK + 0.4, -wide + 0.16), 0.12, 0.12, P.CHARCOAL)
	b.use(Tier.SHELL)
	# On the broken side the stays hang where they were cut.
	for k in 3:
		var from := Vector3(x + 1.1, PERCH - 2.0 - k * 2.6, z)
		b.bar(from, from + Vector3(0.7, -3.4, 0.3), 0.12, 0.12, P.CHARCOAL)
	for k in 5:
		var spot := Vector3(x + 0.95, PERCH, z - 0.85 + k * 0.42)
		b.bar(spot, spot + Vector3(0.25 * sin(k * 2.0), 1.0 + 0.3 * (k % 3), 0.1), 0.06, 0.06, P.RUST)
	_ladder(&"overpass_pylon", b, Vector3(x - 1.46, _ground_under(b, x - 1.9, z), z), PERCH, -90.0, 1.3)


# Where the other ziplines start and end

## A braced steel tower with a deck. The cable leaves over +z and the ladder is at the back.
func _draw_launch(b: PoiBuilder, plan: Vector3, towards: Vector2) -> void:
	var top := plan.y
	var half := 2.6
	b.push(0, 0, 0, _yaw_to(Vector2(plan.x, plan.z), towards))
	b.use(Tier.SKYLINE)
	var feet: Array[Vector3] = []
	var heads: Array[Vector3] = []
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var foot := corner * (half + top * 0.035)
		var ground := b.ground(foot.x, foot.y)
		b.leg(foot.x, foot.y, ground + 0.3, 1.1, P.CONCRETE)
		feet.append(Vector3(foot.x, ground, foot.y))
		heads.append(Vector3(corner.x * (half - 0.2), top - 0.3, corner.y * (half - 0.2)))
		b.bar(feet[-1], heads[-1], 0.32, 0.32, P.RED, true)
	var bays := maxi(roundi(top / 6.0), 1)
	for k in 4:
		var next := (k + 1) % 4
		for bay in bays:
			var low := float(bay) / bays
			var high := float(bay + 1) / bays
			var tint := P.RED if bay % 2 == 0 else P.WHITE
			# The back stays open for whoever is on the ladder.
			PoiParts.cross(b, feet[k].lerp(heads[k], low), feet[k].lerp(heads[k], high), feet[next].lerp(heads[next], low), feet[next].lerp(heads[next], high), 0.12, tint)
			b.bar(feet[k].lerp(heads[k], high), feet[next].lerp(heads[next], high), 0.2, 0.2, tint)
	b.block(Vector3(0, top - 0.15, 0), Vector3(half * 2.0, 0.3, half * 2.0), P.STEEL_DARK)
	b.box(Vector3(0, top - 0.15, 0), Vector3(half * 2.0 + 0.12, 0.16, half * 2.0 + 0.12), P.MUSTARD)
	b.use(Tier.SHELL)
	var edge := half - 0.06
	for x: float in [-edge, edge]:
		PoiParts.rail(b, Vector3(x, top, -edge), Vector3(x, top, edge), P.MUSTARD, 1.1, 3)
		PoiParts.rail(b, Vector3(x, top, -edge), Vector3(signf(x) * 0.7, top, -edge), P.MUSTARD, 1.1, 3)
		PoiParts.rail(b, Vector3(x, top, edge), Vector3(signf(x) * 1.4, top, edge), P.MUSTARD, 1.1, 3)
	# Clear of the splayed legs' bracing all the way down.
	var out := half + top * 0.035 + 0.5
	b.block(Vector3(0, top - 0.15, -(half + out) * 0.5 + 0.1), Vector3(1.5, 0.3, out - half + 0.1), P.STEEL_DARK)
	for x: float in [-0.7, 0.7]:
		PoiParts.rail(b, Vector3(x, top, -edge), Vector3(x, top, -out + 0.12), P.MUSTARD, 1.1, 3)
	_ladder(_place, b, Vector3(0, _ground_under(b, 0, -out - 0.75), -out - 0.3), top, 180.0, 1.3)
	_spots[_place] = _world(b, Vector3(0, top, 1.1))
	b.pop()


## A pad to come down on at the foot of the summit line.
func _draw_meadow(b: PoiBuilder) -> void:
	b.push(0, 0, 0, _yaw_to(Vector2(SUMMIT_LAUNCH.x, SUMMIT_LAUNCH.z), MEADOW))
	b.use(Tier.SHELL)
	var area := Rect2(-2.6, -7.0, 5.2, 9.0)
	var top := b.survey(area.grow(0.8)).y + 0.08
	b.plinth(area, top, P.PAVING, P.STONE)
	b.box(Vector3(0, top + 0.01, -3.2), Vector3(3.4, 0.03, 0.4), P.MUSTARD)
	_spots[&"meadow"] = _world(b, Vector3.UP * top)
	b.pop()
