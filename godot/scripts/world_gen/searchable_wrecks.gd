extends Node3D
## Junk wrecks left on the shoulders and yards of the open world.
##
## Every one is visibly wrecked: rusted and charred, sitting on a missing or tilted wheel,
## with the hood already up. Walking near one offers [E] Search Wreck. A search grants
## supplies, marks the wreck empty, and fills it again after a cooldown.
##
## This node lies over the zone, so a place in here is a place in world metres.

## Someone has just been through one, and it is empty now.
signal search_done(wreck: Dictionary)

const Places := preload("res://scripts/world_gen/live_places.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Loot := preload("res://scripts/world_gen/world_loot_crates.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Weekly := preload("res://scripts/world_gen/weekly_modifiers.gd")

const RESPAWN_SECONDS := 120.0
const SEARCH_REACH := 2.6
const SETTLE_RANGE := 220.0
const SETTLE_EVERY := 0.1
const AMMO := 40
const HEAL := 25.0
const PLATE := 25.0
const SEEN_FROM := 140.0

enum Find { AMMO, MEDKIT, ARMOR }

## [pad, x, z, yaw degrees]. Shoulders and yards, clear of the loot crates and the parked rides.
const SPOTS: Array[Array] = [
	[&"main_street", 58.0, 62.0, 25.0],
	[&"camp", 46.0, 30.0, 80.0],
	[&"timber_lodge", 24.0, -46.0, 10.0],
	[&"desert_rose_motel", 54.0, 38.0, 40.0],
	[&"airfield", 82.0, -18.0, -35.0],
	[&"kelp_bay_port", 52.0, 82.0, 90.0],
	[&"lighthouse", 16.0, 38.0, 15.0],
]

const RUST := Color("6a3a22")
const RUST_DARK := Color("3f2418")
const CHAR := Color("2a2420")
const CHAR_SOFT := Color("3a332c")
const RUBBER := Color("1a1816")
const DEAD_GLASS := Color("2c322c")
const BARE := Color("5a5348")

## Seconds from searching a wreck until it can be searched again.
@export_range(1.0, 600.0) var respawn_seconds := RESPAWN_SECONDS

var wrecks: Array[Dictionary] = []
var hud: LootHud
var loot: Loot
var own_health := true
## Its own dice, so a check can ask for the same find twice.
var dice := RandomNumberGenerator.new()
var rarity_dice := RandomNumberGenerator.new()

var _zone: Node3D
var _player: CharacterBody3D
var _settle_wait := 0.0
var _solid_since: Dictionary = {}
var _voices: Array[AudioStreamPlayer3D] = []
var _next_voice := 0
var _sound: AudioStreamWAV


func setup(zone: Node3D, player: CharacterBody3D, keeps_health := true) -> void:
	name = "SearchableWrecks"
	_zone = zone
	_player = player
	own_health = keeps_health
	dice.randomize()
	rarity_dice.randomize()


func _ready() -> void:
	global_transform = _zone.global_transform
	hud = LootHud.new()
	hud.name = "WreckHud"
	add_child(hud)
	_sound = _rummage()
	if not WorldSfx.silent:
		for i in 3:
			var voice := AudioStreamPlayer3D.new()
			voice.bus = WorldSfx.effects_bus()
			voice.max_distance = 28.0
			voice.unit_size = 6.0
			add_child(voice)
			_voices.append(voice)
	for i in SPOTS.size():
		var row: Array = SPOTS[i]
		var pad: Dictionary = _zone.field.poi(row[0])
		var at := Vector3(pad["x"] + row[1], Places.height_at(pad["x"] + row[1], pad["z"] + row[2]), pad["z"] + row[2])
		wrecks.append(_raise(i, row[0], at, deg_to_rad(row[3])))


func _process(delta: float) -> void:
	for wreck in wrecks:
		if wreck["searched"]:
			wreck["left"] = float(wreck["left"]) - delta
			if wreck["left"] <= 0.0:
				_refill(wreck)


func _physics_process(delta: float) -> void:
	_settle_wait -= delta
	if _settle_wait <= 0.0:
		_settle_wait = SETTLE_EVERY
		_settle()


# Standing on the ground

func _settle() -> void:
	var here := to_local(_player.global_position)
	for wreck in wrecks:
		if wreck["grounded"] or here.distance_to(wreck["spot"]) > SETTLE_RANGE:
			continue
		if not _zone.is_solid(wreck["spot"].x, wreck["spot"].z):
			_solid_since.erase(wreck["id"])
			continue
		_solid_since[wreck["id"]] = int(_solid_since.get(wreck["id"], 0)) + 1
		if int(_solid_since[wreck["id"]]) < 2:
			continue
		var hit := _floor_under(wreck["spot"], 1.6, 6.0)
		if not hit.is_empty():
			_ground(wreck, to_local(hit["position"]), hit["normal"])
			_solid_since.erase(wreck["id"])


func _floor_under(spot: Vector3, above: float, below: float) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(to_global(spot + Vector3.UP * above), to_global(spot + Vector3.DOWN * below), 1)
	var skip: Array[RID] = []
	for wreck in wrecks:
		if wreck["body"]:
			skip.append(wreck["body"].get_rid())
	for attempt in 6:
		ray.exclude = skip
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or hit["collider"] is StaticBody3D:
			return hit
		skip.append(hit["rid"])
	return {}


func _ground(wreck: Dictionary, at: Vector3, up: Vector3) -> void:
	var node: Node3D = wreck["node"]
	node.position = at
	var side := up.cross(Basis(Vector3.UP, wreck["yaw"]).z).normalized()
	if side.length_squared() < 0.01:
		side = Vector3.RIGHT
	node.basis = Basis(side, up, side.cross(up))
	# A wreck never sits square: one corner drops where a wheel is gone.
	node.rotate_object_local(Vector3.FORWARD, deg_to_rad(wreck["tilt"]))
	wreck["grounded"] = true
	node.visible = true


# What a player does

## Every frame. `free` says that nothing else wants the key just now.
func tick(free: bool, key: String, pressed: bool) -> void:
	if not free:
		hud.offer("", "")
		return
	var wreck := _near()
	if wreck.is_empty():
		hud.offer("", "")
		return
	if wreck["searched"]:
		hud.offer(key, "Empty Wreck")
		if pressed:
			hud.toast("Empty Wreck", Color("9AA7B8"))
		return
	hud.offer(key, "Search Wreck")
	if pressed:
		search(wreck)
		hud.offer("", "")


func _near() -> Dictionary:
	var here := to_local(_player.global_position)
	var best: Dictionary = {}
	var best_gap := SEARCH_REACH
	for wreck in wrecks:
		if not wreck["grounded"] or absf(wreck["node"].position.y - here.y) > 1.6:
			continue
		var gap := Vector2(wreck["node"].position.x - here.x, wreck["node"].position.z - here.z).length()
		if gap < best_gap and _in_sight(wreck):
			best_gap = gap
			best = wreck
	return best


func _in_sight(wreck: Dictionary) -> bool:
	var eye := _player.global_position + Vector3.UP * 1.5
	var mouth: Vector3 = to_global(wreck["node"].transform * Vector3(0, 0.9, 0))
	var skip: Array[RID] = [_player.get_rid()]
	if wreck["body"]:
		skip.append(wreck["body"].get_rid())
	var ray := PhysicsRayQueryParameters3D.create(eye, mouth, 1)
	ray.exclude = skip
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or hit["collider"] is not StaticBody3D


## Open the wreck, grant what is inside, and leave it empty until the cooldown ends.
func search(wreck: Dictionary) -> bool:
	if wreck.is_empty() or wreck["searched"] or not wreck["grounded"]:
		return false
	_pop_open(wreck)
	_play(wreck["node"].position + Vector3.UP * 0.8)
	var find := int(wreck["find"])
	var said := _grant(find)
	wreck["searched"] = true
	wreck["left"] = respawn_seconds
	if said == "":
		hud.toast(["Ammo already full", "Health already full", "Armor already full"][find], Color("9AA7B8"))
	else:
		hud.toast(said, [Color("c4b48a"), Color("e9e4d6"), Color("8aa0b8")][find])
	_maybe_gun(wreck)
	search_done.emit(wreck)
	return true


func _maybe_gun(wreck: Dictionary) -> void:
	var chance := 0.34 + Weekly.rare_salvage_chance()
	if loot == null or rarity_dice.randf() > chance:
		return
	var night: bool = _zone != null and _zone.get("atmosphere") != null and _zone.atmosphere.is_night()
	var gun: String = Loot.GUNS[rarity_dice.randi() % Loot.GUNS.size()]
	var at: Vector3 = wreck["node"].position + Basis(Vector3.UP, wreck["yaw"]) * Vector3(2.4, 0.0, 0.6)
	loot.drop_weapon(at, gun, Rarity.roll("wreck", rarity_dice, night))


func _grant(find: int) -> String:
	match find:
		Find.AMMO:
			var got := _add_ammo(Weekly.scaled_int(AMMO, Weekly.salvage_scale()))
			if int(got["amount"]) > 0:
				return "Found +%d %s in Wreck" % [got["amount"], Loot.ammo_name(got["weapon"])]
		Find.MEDKIT:
			if not own_health:
				return ""
			var healed: float = _player.heal(HEAL * Weekly.salvage_scale())
			if healed > 0.0:
				return "Found +%d Medkit in Wreck" % ceili(healed)
		Find.ARMOR:
			if not own_health:
				return ""
			var plate: float = _player.add_armor(PLATE * Weekly.salvage_scale())
			if plate > 0.0:
				return "Found +%d Armor Plate in Wreck" % ceili(plate)
	return ""


func _add_ammo(want: int) -> Dictionary:
	var kind: String = _player.weapon
	if kind == "" or Weapons.is_melee(kind):
		kind = "m4"
		var least := INF
		for carried: String in _player._ammo:
			var share := float(_player._ammo[carried]["reserve"]) / maxf(float(Weapons.spec(carried)["reserve"]), 1.0)
			if not Weapons.is_melee(carried) and share < least:
				least = share
				kind = carried
	_player._ensure_ammo(kind)
	var gun: Dictionary = Weapons.spec(kind)
	var bag: Dictionary = _player._ammo[kind]
	var had := int(bag["reserve"])
	bag["reserve"] = mini(had + want, int(gun["reserve"]) * 2)
	return {"weapon": kind, "amount": int(bag["reserve"]) - had}


func _refill(wreck: Dictionary) -> void:
	wreck["searched"] = false
	wreck["left"] = 0.0
	wreck["find"] = _roll()
	_shut(wreck)


func _roll() -> int:
	if not own_health:
		return Find.AMMO
	return dice.randi_range(0, 2)


func offered() -> String:
	return hud.offered() if hud else ""


# Building a wreck

func _raise(index: int, pad: StringName, at: Vector3, yaw: float) -> Dictionary:
	var node := Node3D.new()
	node.name = "JunkWreck%d" % index
	node.position = at
	node.rotation.y = yaw
	node.visible = false
	add_child(node)
	var rust := Boot.matte(RUST)
	var dark := Boot.matte(RUST_DARK)
	var charred := Boot.matte(CHAR)
	var soot := Boot.matte(CHAR_SOFT)
	var rubber := Boot.matte(RUBBER)
	var glass := Boot.matte(DEAD_GLASS)
	var bare := Boot.matte(BARE)
	_box(node, Vector3(0, 0.42, 0.05), Vector3(1.72, 0.38, 4.15), rust)
	_box(node, Vector3(0, 0.62, -0.15), Vector3(1.58, 0.22, 2.4), dark)
	_box(node, Vector3(0, 0.78, 1.55), Vector3(1.62, 0.12, 1.15), soot)
	_box(node, Vector3(0, 1.12, -0.35), Vector3(1.5, 0.72, 1.7), charred)
	_box(node, Vector3(0, 1.22, -0.35), Vector3(1.38, 0.42, 1.5), glass)
	_box(node, Vector3(0, 0.7, -2.05), Vector3(1.68, 0.28, 0.18), dark)
	_box(node, Vector3(0, 0.7, 2.12), Vector3(1.68, 0.28, 0.18), dark)
	_box(node, Vector3(-0.78, 0.55, 0.1), Vector3(0.12, 0.28, 3.6), soot)
	_box(node, Vector3(0.78, 0.55, 0.1), Vector3(0.12, 0.28, 3.6), soot)
	# Three wheels left, one lying beside the empty hub.
	_wheel(node, Vector3(-0.82, 0.32, 1.28), rubber, bare, 0.0)
	_wheel(node, Vector3(0.82, 0.32, 1.28), rubber, bare, 0.0)
	_wheel(node, Vector3(-0.82, 0.32, -1.32), rubber, bare, 18.0)
	_wheel(node, Vector3(1.28, 0.12, -1.55), rubber, bare, 90.0)
	_box(node, Vector3(0.78, 0.28, -1.32), Vector3(0.16, 0.16, 0.16), bare)
	var hood := Node3D.new()
	hood.name = "Hood"
	hood.position = Vector3(0, 0.86, 0.95)
	hood.rotation.x = deg_to_rad(-38.0)
	_box(hood, Vector3(0, 0.04, 0.55), Vector3(1.52, 0.08, 1.15), rust)
	node.add_child(hood)
	var trunk := Node3D.new()
	trunk.name = "Trunk"
	trunk.position = Vector3(0, 0.78, -1.55)
	trunk.rotation.x = deg_to_rad(16.0)
	_box(trunk, Vector3(0, 0.04, -0.38), Vector3(1.48, 0.08, 0.78), dark)
	node.add_child(trunk)
	var body := StaticBody3D.new()
	body.name = "Solid"
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(1.85, 1.15, 4.3)
	shape.shape = block
	shape.position.y = 0.58
	body.add_child(shape)
	node.add_child(body)
	return {
		"id": index,
		"pad": pad,
		"spot": at,
		"yaw": yaw,
		"tilt": 9.0 if index % 2 == 0 else -11.0,
		"node": node,
		"hood": hood,
		"trunk": trunk,
		"body": body,
		"grounded": false,
		"searched": false,
		"left": 0.0,
		"find": _roll(),
	}


func _box(into: Node3D, at: Vector3, size: Vector3, coat: Material) -> void:
	var piece := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	piece.mesh = mesh
	piece.position = at
	piece.material_override = coat
	piece.visibility_range_end = SEEN_FROM
	into.add_child(piece)


func _wheel(into: Node3D, at: Vector3, rubber: Material, hub: Material, lean: float) -> void:
	var tyre := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.32
	mesh.bottom_radius = 0.32
	mesh.height = 0.22
	mesh.radial_segments = 10
	tyre.mesh = mesh
	tyre.material_override = rubber
	tyre.position = at
	tyre.rotation_degrees = Vector3(0, 0, 90.0 + lean)
	tyre.visibility_range_end = SEEN_FROM
	into.add_child(tyre)
	var cap := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.14
	disc.bottom_radius = 0.14
	disc.height = 0.24
	disc.radial_segments = 8
	cap.mesh = disc
	cap.material_override = hub
	cap.position = at
	cap.rotation_degrees = tyre.rotation_degrees
	cap.visibility_range_end = SEEN_FROM
	into.add_child(cap)


func _pop_open(wreck: Dictionary) -> void:
	var hood: Node3D = wreck["hood"]
	var trunk: Node3D = wreck["trunk"]
	var swing := create_tween().set_parallel()
	swing.tween_property(hood, "rotation:x", deg_to_rad(-62.0), 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	swing.tween_property(trunk, "rotation:x", deg_to_rad(48.0), 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_flash(wreck["node"])


func _shut(wreck: Dictionary) -> void:
	var hood: Node3D = wreck["hood"]
	var trunk: Node3D = wreck["trunk"]
	var swing := create_tween().set_parallel()
	swing.tween_property(hood, "rotation:x", deg_to_rad(-38.0), 0.25)
	swing.tween_property(trunk, "rotation:x", deg_to_rad(16.0), 0.25)


func _flash(node: Node3D) -> void:
	var spark := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.18
	mesh.height = 0.36
	spark.mesh = mesh
	spark.material_override = Boot.matte(Color("d8c48a"))
	spark.position = Vector3(0, 1.05, 0.2)
	spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(spark)
	var fade := spark.create_tween()
	fade.tween_property(spark, "scale", Vector3.ONE * 2.4, 0.18)
	fade.tween_property(spark, "scale", Vector3.ONE * 0.1, 0.16)
	fade.tween_callback(spark.queue_free)


func _play(at: Vector3) -> void:
	if _voices.is_empty():
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = _sound
	voice.position = at
	voice.volume_db = -6.0
	voice.pitch_scale = randf_range(0.96, 1.04)
	voice.play()


## A short latch and rummage, made once when the world loads.
func _rummage() -> AudioStreamWAV:
	const RATE := 22050
	var count := int(0.55 * RATE)
	var wave := PackedFloat32Array()
	wave.resize(count)
	var tones: Array[Array] = [[0.0, 1680.0, 70.0, 0.2], [0.07, 920.0, 40.0, 0.18], [0.16, 240.0, 14.0, 0.28], [0.28, 410.0, 18.0, 0.16]]
	for tone: Array in tones:
		var first := int(tone[0] * RATE)
		var turn: float = TAU * tone[1] / RATE
		var fade := exp(-float(tone[2]) / RATE)
		var loud: float = tone[3]
		for i in range(first, count):
			wave[i] += sin(turn * (i - first)) * loud * minf((i - first) / 20.0, 1.0)
			loud *= fade
	var noise := RandomNumberGenerator.new()
	noise.seed = 41
	var clicks: Array[Array] = [[0.0, 90.0, 0.5, 0.25], [0.08, 18.0, 0.22, 0.8], [0.18, 12.0, 0.18, 0.86], [0.3, 22.0, 0.14, 0.78]]
	for click: Array in clicks:
		var fade := exp(-float(click[1]) / RATE)
		var loud: float = click[2]
		var held := 0.0
		for i in range(int(click[0] * RATE), count):
			held = lerpf(noise.randf_range(-1.0, 1.0), held, click[3])
			wave[i] += held * loud
			loud *= fade
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		bytes.encode_s16(i * 2, int(clampf(wave[i] * minf((count - i) / 220.0, 1.0), -1.0, 1.0) * 32000.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = RATE
	made.data = bytes
	return made
