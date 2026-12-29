extends Node3D
## Grounded steel weapon benches at the open-world places.
## Walk up, press interact, and a fast attachment overlay opens for the gun in hand. A hand weapon
## goes straight to the blueprint mods, which a gun reaches from the overlay.
## Hubs with a generator only work while that set is running.

const WorldTag := preload("res://scripts/hud/world_tag.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Overlay := preload("res://scripts/weapon_attach_overlay.gd")
const ModBench := preload("res://scripts/weapon_mods/weapon_mod_bench_ui.gd")

const REACH := 2.6
const STEEL := Color("6A7380")
const STEEL_DARK := Color("3A424C")
const STEEL_LIGHT := Color("8B95A2")
const TOP := Color("2A3038")
const AMBER := Color("E2B02A")
const INK := Color("FFF4D6")
const GREEN := Color("2FBF6A")
const RED := Color("D93A2F")

## [pad, x, z, yaw degrees, needs power]
const SPOTS: Array[Array] = [
	[&"main_street", -24.8, -14.4, 90.0, true],
	[&"camp", 7.2, 8.8, -30.0, false],
	[&"timber_lodge", -12.8, -11.0, 10.0, false],
	[&"fire_lookout", 6.6, -11.2, 30.0, false],
	[&"desert_rose_motel", 11.4, -5.2, 180.0, true],
	[&"airfield", -41.6, -88.4, 0.0, true],
	[&"kelp_bay_port", 13.2, 272.4, 90.0, true],
	[&"lighthouse", 8.8, 18.6, -20.0, false],
	[&"airfield", 134.6, 83.4, 0.0, false],  # By the door of the gun range.
	[&"kelp_bay_city", -127.4, -20.0, 90.0, false],  # The ground floor of the parking garage.
	[&"maple_heights", 157.2, 11.4, -170.0, false],  # A garage on the crescent.
	[&"millbrook", 151.9, -102.6, -90.0, false],  # Under the hayloft of the north farm.
	[&"cinder_ridge", -25.4, 8.9, 0.0, false],  # Against the end wall of the machine shop.
	[&"silver_gulch", -86.0, 17.5, -90.0, false],  # Outside the smithy.
	[&"gull_cove", 76.0, 22.8, 0.0, false],  # Outside the boatyard.
]

var benches: Array[Dictionary] = []
var hud: LootHud
var overlay: Overlay
var mod_bench: ModBench
var generators = null

var _zone: Node3D
var _player: CharacterBody3D


func setup(zone: Node3D, player: CharacterBody3D) -> void:
	name = "WorldWeaponBenches"
	_zone = zone
	_player = player


func _ready() -> void:
	if _zone:
		global_transform = _zone.global_transform
	hud = LootHud.new()
	hud.name = "BenchHud"
	add_child(hud)
	overlay = Overlay.new()
	add_child(overlay)
	_raise_mod_bench()
	if _zone:
		for i in SPOTS.size():
			benches.append(_raise(i, SPOTS[i]))


func tick(free: bool, key: String, pressed: bool) -> void:
	if ui_open():
		hud.offer("", "")
		if pressed:
			close_ui()
		return
	if not free:
		hud.offer("", "")
		return
	var bench := _near()
	if bench.is_empty():
		hud.offer("", "")
		return
	if not _powered(bench):
		hud.offer(key, "Weapon Bench needs power")
		return
	if _player == null or String(_player.weapon) == "":
		hud.offer(key, "Need a weapon on the bench")
		return
	hud.offer(key, "Use Weapon Bench")
	if pressed:
		_open()
		hud.offer("", "")


func _raise_mod_bench() -> void:
	mod_bench = ModBench.new()
	add_child(mod_bench)
	# The two screens lead to each other.
	overlay.mods_wanted.connect(func() -> void:
		overlay.close()
		mod_bench.open_for(_player))
	mod_bench.parts_wanted.connect(func() -> void:
		mod_bench.close()
		overlay.open_for(_player))


func _open() -> bool:
	return mod_bench.open_for(_player) if Weapons.is_melee(String(_player.weapon)) else overlay.open_for(_player)


func close_ui() -> void:
	overlay.close()
	mod_bench.close()


func offered() -> String:
	return hud.offered() if hud else ""


func ui_open() -> bool:
	return overlay != null and overlay.is_open() or mod_bench != null and mod_bench.is_open()


func bench_count() -> int:
	return benches.size()


func bench_at(i: int) -> Vector3:
	return benches[i]["spot"] if i >= 0 and i < benches.size() else Vector3.ZERO


func open_near() -> bool:
	var bench := _near()
	if bench.is_empty() or not _powered(bench):
		return false
	return _open()


func _near() -> Dictionary:
	if _player == null:
		return {}
	var spot := to_local(_player.global_position)
	var best := {}
	var gap := REACH
	for bench: Dictionary in benches:
		var at: Vector3 = bench["spot"]
		var d := Vector2(spot.x - at.x, spot.z - at.z).length()
		if d <= gap and absf(spot.y - at.y) < 2.8:
			gap = d
			best = bench
	return best


func _powered(bench: Dictionary) -> bool:
	if not bool(bench.get("needs_power", false)):
		return true
	if generators == null:
		return true
	var i: int = generators.index_of(bench["pad"])
	return i >= 0 and generators.powered(i)


func _raise(index: int, row: Array) -> Dictionary:
	var at: Vector3 = Places.stand([row[0], row[1], row[2]])
	var node := Node3D.new()
	node.name = "WeaponBench%d" % index
	node.position = at
	node.rotation.y = deg_to_rad(float(row[3]))
	add_child(node)
	_box(node, Vector3(0, 0.08, 0), Vector3(1.72, 0.16, 0.78), STEEL_DARK)
	_box(node, Vector3(-0.72, 0.46, 0), Vector3(0.12, 0.76, 0.66), STEEL)
	_box(node, Vector3(0.72, 0.46, 0), Vector3(0.12, 0.76, 0.66), STEEL)
	_box(node, Vector3(0, 0.88, 0), Vector3(1.78, 0.08, 0.84), TOP)
	_box(node, Vector3(0, 1.22, -0.36), Vector3(1.70, 0.58, 0.06), STEEL_DARK)
	_box(node, Vector3(-0.42, 0.98, 0.08), Vector3(0.38, 0.10, 0.22), STEEL_LIGHT)
	_box(node, Vector3(0.18, 0.97, -0.06), Vector3(0.52, 0.08, 0.16), STEEL)
	_box(node, Vector3(0.58, 1.00, 0.10), Vector3(0.22, 0.14, 0.18), AMBER)
	var lamp := MeshInstance3D.new()
	var bulb := SphereMesh.new()
	bulb.radius = 0.045
	bulb.height = 0.09
	lamp.mesh = bulb
	lamp.position = Vector3(0.74, 1.42, -0.28)
	lamp.material_override = _lamp_paint(not bool(row[4]))
	lamp.name = "Lamp"
	node.add_child(lamp)
	WorldTag.over(node, "WEAPON BENCH", Vector3(0, 1.72, 0))
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(1.78, 1.05, 0.84)
	shape.shape = block
	shape.position = Vector3(0, 0.52, 0)
	body.add_child(shape)
	node.add_child(body)
	return {"id": index, "pad": row[0], "spot": at, "needs_power": bool(row[4]), "node": node, "lamp": lamp}


func _process(_delta: float) -> void:
	for bench: Dictionary in benches:
		var lamp := bench.get("lamp") as MeshInstance3D
		var on := _powered(bench)
		if lamp and bench.get("shown") != on:
			bench["shown"] = on
			lamp.material_override = _lamp_paint(on)


func _box(into: Node3D, at: Vector3, size: Vector3, tint: Color) -> void:
	var piece := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	piece.mesh = mesh
	piece.position = at
	piece.material_override = Boot.matte(tint)
	into.add_child(piece)


func _lamp_paint(on: bool) -> StandardMaterial3D:
	var skin := Boot.matte(GREEN if on else RED)
	skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	skin.emission_enabled = true
	skin.emission = GREEN if on else RED
	skin.emission_energy_multiplier = 1.35
	return skin
