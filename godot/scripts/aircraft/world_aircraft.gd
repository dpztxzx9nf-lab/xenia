extends Node3D
## The helicopters of the live open world: where they wait, who may get in, and what they ask
## about the ground. open_world.gd adds one of these and tells it when the origin moves.
##
## In an online world everybody sees the same two, and up to four fly in one: see heli_sync.gd.

const Helicopter := preload("res://scripts/aircraft/helicopter.gd")
const Hud := preload("res://scripts/aircraft/helicopter_hud.gd")
const Ride := preload("res://scripts/vehicles/heli_ride.gd")
const Dust := preload("res://scripts/vehicles/vehicle_dust.gd")
const Shapes := preload("res://scripts/vehicles/vehicle_mesh.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

## The lodge's own H is painted 5 cm thick, and skids would sink into it. A landing deck covers it.
const DECK := 0.06
const DECK_RADIUS := 4.7
const PAD_PAINT := preload("res://scripts/aircraft/pad_paint.gdshader")
## [pad, x, z] as in live_places.gd, and how far the landing pad stands over that ground.
## The airfield one is on the open apron east of the tower, clear of the parked aeroplanes.
const SPOTS := {
	"airfield": {"spot": [&"airfield", 58.0, -100.0], "yaw": 0.55, "livery": "desert_rescue", "over": 0.0},
	"lodge": {"spot": [&"timber_lodge", 48.0, 16.0], "yaw": 2.2, "livery": "mountain_patrol", "over": 0.3 + DECK},
}
## A server that says nothing of helicopters turns back whoever moves over 4.5 m between two
## messages. This leaves room for a lost one.
const ONLINE_SPEED := 30.0
const SIGHT := 1500.0
const CHECK_EVERY := 0.2
const OFFER := "Fly Helicopter"
const OFFER_SEAT := "Ride Along"
const LOST := 6.0  # Seconds without word after which one far off is not drawn where it was last.

var helicopters: Dictionary = {}  # id -> helicopter
var hud := Hud.new()
var _world: Node3D
var _zone: Node3D
var _player: Node3D
var _wait := 0.0
var _standing: Dictionary = {}  # id -> it has been stood on loaded ground


func setup(world: Node3D, zone: Node3D, player: Node3D) -> void:
	name = "WorldAircraft"
	_world = world
	_zone = zone
	_player = player


func _ready() -> void:
	add_child(hud)
	for id: String in SPOTS:
		var row: Dictionary = SPOTS[id]
		var craft := Helicopter.new()
		craft.name = "Helicopter_%s" % id
		craft.id = id
		craft.livery = row["livery"]
		craft.height_of = _height_under
		craft.water_of = _water_over
		craft.tint_of = _dust_tint
		craft.hud = hud
		craft.sync.frame_of = func() -> Vector3: return _zone.frame
		craft.sync.body_of = _world._body_of
		if Net.using_dedicated:
			craft.speed_limit = ONLINE_SPEED
		var at := home(id)
		craft.transform = Transform3D(Basis(Vector3.UP, row["yaw"]), to_local(_zone.to_global(at)))
		add_child(craft)
		Ride.attach(craft)
		helicopters[id] = craft
		_paint_pad(at, row["yaw"], id == "lodge")
	Net.world_event.connect(_hear)


func _hear(data: Dictionary) -> void:
	if data.get("op") == Helicopter.Sync.OP and data.get("id") is String and helicopters.has(data["id"]):
		helicopters[data["id"]].sync.hear(data)


## World metres: the middle of the landing pad, on top of it.
static func home(id: String) -> Vector3:
	var row: Dictionary = SPOTS[id]
	return Places.stand(row["spot"]) + Vector3.UP * float(row["over"])


func shift_world(by: Vector3) -> void:
	for child in get_children():
		if child.has_method("shift_world"):
			child.shift_world(by)
		elif child is Node3D:
			(child as Node3D).global_position += by
			for body in child.find_children("*", "StaticBody3D", false, false):
				(body as StaticBody3D).force_update_transform()


## The one being flown on this computer, or null.
func flown() -> Helicopter:
	for craft: Helicopter in helicopters.values():
		if craft.pilot != null:
			return craft
		if craft.cabin != null and craft.cabin.aboard(_player):
			return craft
		if craft.rope != null and craft.rope.riding(_player):
			return craft
	return null


## The one the player aims at, whoever has the key, or null.
func aimed() -> Helicopter:
	if flown() == null:
		for craft: Helicopter in helicopters.values():
			if craft.seat_aimed(_player) >= 0:
				return craft
	return null


## The one that the key gets the player into, or null.
func beside() -> Helicopter:
	if flown():
		return null
	for craft: Helicopter in helicopters.values():
		if craft.in_reach(_player):
			return craft
	return null


## For a jump to somewhere else on the map.
func put_down() -> void:
	var craft := flown()
	if craft:
		if craft.cabin.local_place() > 0:
			craft.cabin.leave_seat(_player)
		else:
			craft.leave()


## The server moved the player. The helicopter they are in goes with them.
func follow_correction() -> void:
	var craft := flown()
	if craft:
		craft.move_to(_player.global_position - craft.global_basis * Helicopter.HeliMesh.SEAT)


## Whatever else is in reach has the key first.
func _may_board() -> bool:
	if _player.dying or _player.match_controls_locked or _player.chat_controls_locked or _player.overlay_locked or Boot.map_open:
		return false
	if _world._prompt.text != "":
		return false
	return true


func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact") or event.is_echo():
		return
	var craft := beside()
	if craft and _may_board() and craft.board(_player):
		hud.offer("")
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	var craft := beside()
	hud.offer((OFFER if craft.cabin.preferred_seat(_player) == 0 else OFFER_SEAT) if craft and _may_board() else "")


func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = CHECK_EVERY
	for id: String in helicopters:
		var craft: Helicopter = helicopters[id]
		var gap := craft.global_position.distance_to(_player.global_position)
		craft.model.visible = gap < SIGHT and not (gap > SIGHT * 0.5 and craft.sync.following and craft.sync.by != 0 and craft.sync.silent > LOST)
		if not craft.parked():
			_standing[id] = false
			continue
		# Parked ones wait on the height they were given until the real ground is there.
		var spot: Vector3 = _zone.to_local(craft.global_position)
		var solid: bool = _zone.is_solid(spot.x, spot.z)
		if solid and not _standing.get(id, false):
			craft.settle()
		_standing[id] = solid


func _height_under(at: Vector3) -> float:
	var spot: Vector3 = _zone.to_local(at)
	var ground: float = _zone.height_at(spot.x, spot.z)
	for id: String in SPOTS:
		var pad := home(id)
		if Vector2(spot.x - pad.x, spot.z - pad.z).length() < 6.0:
			ground = maxf(ground, pad.y)
	return at.y - spot.y + ground


## The top of the sea or the river here, or -INF on dry land.
func _water_over(at: Vector3) -> float:
	var spot: Vector3 = _zone.to_local(at)
	var ground: float = _zone.height_at(spot.x, spot.z)
	var top := -INF
	if ground < WorldField.SEA:
		top = WorldField.SEA
	if absf(spot.x) < 1000.0 and WorldField.has_river(spot.z) and absf(spot.x - _zone.field.river_x(spot.z)) < 40.0:
		var river: float = _zone.field.river_level(spot.z)
		if river > ground:
			top = maxf(top, river)
	return at.y - spot.y + top if top > -INF else -INF


func _dust_tint(at: Vector3) -> Color:
	var spot: Vector3 = _zone.to_local(at)
	match _zone.field.primary_biome(spot.x, spot.z):
		WorldField.Biome.DESERT, WorldField.Biome.COAST:
			return Dust.GROUND["sand"]["tint"]
		WorldField.Biome.ALPINE:
			return Dust.GROUND["rock"]["tint"]
	return Dust.GROUND["grass"]["tint"]


## A painted circle and an H, so it is plain where a helicopter belongs. deck lays a low round
## platform under them.
func _paint_pad(at: Vector3, yaw: float, deck: bool) -> void:
	var pad := Node3D.new()
	pad.name = "LandingDeck" if deck else "PaintedPad"
	pad.transform = Transform3D(Basis(Vector3.UP, yaw), to_local(_zone.to_global(at)))
	add_child(pad)
	var kit := Shapes.new()
	if deck:
		kit.ground_shade = false
		kit.tube(Vector3(0, -DECK * 2.0, 0), Vector3.ZERO, DECK_RADIUS + 0.12, Color("8F969C"), 40, DECK_RADIUS)
		kit.single(pad, Shapes.painted(), "Deck")
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var round_shape := CylinderShape3D.new()
		round_shape.radius = DECK_RADIUS
		round_shape.height = DECK * 2.0
		shape.shape = round_shape
		shape.position.y = -DECK
		body.add_child(shape)
		pad.add_child(body)
		kit = Shapes.new()
	const HIGH := 0.006
	const SIDES := 48
	var grow := 0.8 if deck else 1.0
	for band: Array in [[5.3, 5.65, Color("F7B317")], [4.2, 4.38, Color("F4F0E6")]]:
		for k in SIDES:
			var a := Vector3(cos(TAU * k / SIDES), 0, sin(TAU * k / SIDES))
			var b := Vector3(cos(TAU * (k + 1) / SIDES), 0, sin(TAU * (k + 1) / SIDES))
			var up := Vector3.UP * HIGH
			var near: float = band[0] * grow
			var far: float = band[1] * grow
			kit.quad(a * near + up, b * near + up, b * far + up, a * far + up, Vector3.UP, band[2])
	for bar: Rect2 in [Rect2(-1.75, -2.2, 0.55, 4.4), Rect2(1.2, -2.2, 0.55, 4.4), Rect2(-1.2, -0.28, 2.4, 0.56)]:
		kit.quad(Vector3(bar.position.x, HIGH, bar.position.y), Vector3(bar.end.x, HIGH, bar.position.y), Vector3(bar.end.x, HIGH, bar.end.y), Vector3(bar.position.x, HIGH, bar.end.y), Vector3.UP, Color("F4F0E6"))
	var paint := ShaderMaterial.new()
	paint.shader = PAD_PAINT
	var made := kit.single(pad, paint, "Paint")
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.visibility_range_end = 700.0
