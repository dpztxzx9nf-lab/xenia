extends AnimatableBody3D
## One car of the freight: a solid deck that carries whoever stands on it, cargo crates
## that can be searched, and on the locomotive the cab a driver uses.

const MeshKit := preload("res://scripts/train/freight_train_mesh.gd")

const SEARCH_REACH := 2.15
const CAB_REACH := 2.4

var kind := MeshKit.Kind.FLATBED
var index := 0
var length := 13.6
var deck_y := 1.18
var metres := 0.0
## Crates on this car: {node, lid, taken, loot, local}.
var crates: Array[Dictionary] = []
var last_xf := Transform3D.IDENTITY

var _dice := RandomNumberGenerator.new()


func setup(what: MeshKit.Kind, slot: int, field: WorldField, dice: RandomNumberGenerator) -> void:
	kind = what
	index = slot
	length = MeshKit.length_of(kind)
	deck_y = MeshKit.deck_of(kind)
	_dice = dice
	name = "Car%d_%s" % [slot, MeshKit.title_of(kind)]
	sync_to_physics = false
	collision_layer = 1
	collision_mask = 0
	add_to_group("freight_train")
	add_to_group("step_metal")
	MeshKit.dress(self, kind, field)
	_raise_crates()
	last_xf = transform


func half() -> float:
	return length * 0.5


func title() -> String:
	return MeshKit.title_of(kind)


## Scene-space feet on this car's deck, including the cab floor of the locomotive.
func on_deck(scene_feet: Vector3) -> bool:
	var local := to_local(scene_feet)
	if absf(local.x) > MeshKit.WIDTH * 0.48:
		return false
	if absf(local.z) > half() - 0.05:
		return false
	var floor_y := deck_y
	if kind == MeshKit.Kind.LOCO and local.z > 2.9:
		floor_y = deck_y
	return local.y >= floor_y - 0.28 and local.y <= floor_y + 0.7


func in_cab(scene_feet: Vector3) -> bool:
	if kind != MeshKit.Kind.LOCO:
		return false
	var local := to_local(scene_feet)
	return absf(local.x) < 1.35 and local.z > 2.85 and local.z < 7.25 and local.y >= deck_y - 0.45 and local.y < deck_y + 2.6


func crate_near(scene_feet: Vector3) -> Dictionary:
	var best := {}
	var nearest := SEARCH_REACH
	for crate in crates:
		if crate["taken"]:
			continue
		var gap: float = scene_feet.distance_to((crate["node"] as Node3D).global_position)
		if gap < nearest:
			nearest = gap
			best = crate
	return best


func refill() -> void:
	for crate in crates:
		crate["taken"] = false
		crate["loot"] = _roll()
		_paint_crate(crate, false)


func search(crate: Dictionary) -> Dictionary:
	if crate.is_empty() or crate["taken"]:
		return {}
	crate["taken"] = true
	_paint_crate(crate, true)
	return crate["loot"]


func set_headlamp(on: bool) -> void:
	var beam := get_node_or_null("Headlamp") as SpotLight3D
	if beam:
		beam.light_energy = 6.4 if on else 0.0
		beam.visible = on
	for named: String in ["HeadLens", "DitchL", "DitchR"]:
		var lens := get_node_or_null(named) as MeshInstance3D
		if lens:
			lens.material_override = MeshKit.glow_paint(Color("ffe3a3"), 1.7) if on else MeshKit.dull_paint(Color("ffe3a3"))
	for named: String in ["GaugeA", "GaugeB", "GaugeC"]:
		var gauge := get_node_or_null(named) as MeshInstance3D
		if gauge:
			var tint := Color("7CFFB2") if named == "GaugeA" else (Color("f2b632") if named == "GaugeB" else Color("ff6a4a"))
			gauge.material_override = MeshKit.glow_paint(tint, 1.45)


func headlamp_on() -> bool:
	var beam := get_node_or_null("Headlamp") as SpotLight3D
	return beam != null and beam.visible and beam.light_energy > 0.5


func beam_origin() -> Vector3:
	var beam := get_node_or_null("Headlamp") as SpotLight3D
	return beam.global_position if beam else global_position


func beam_ahead() -> Vector3:
	return -global_basis.z


func _raise_crates() -> void:
	var spots: Array[Vector3] = []
	match kind:
		MeshKit.Kind.FLATBED:
			spots = [Vector3(-0.55, deck_y + 0.38, -2.4), Vector3(0.55, deck_y + 0.38, 2.6)]
		MeshKit.Kind.BOXCAR:
			spots = [Vector3(-0.7, deck_y + 0.38, -3.2), Vector3(0.7, deck_y + 0.38, 3.0)]
		_:
			return
	for i in spots.size():
		crates.append(_make_crate(i, spots[i]))


func _make_crate(slot: int, at: Vector3) -> Dictionary:
	var body := StaticBody3D.new()
	body.name = "Crate%d" % slot
	body.position = at
	body.collision_layer = 1
	body.collision_mask = 0
	var holder := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.85, 0.72, 0.85)
	holder.shape = shape
	body.add_child(holder)
	var hull := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.85, 0.72, 0.85)
	hull.mesh = mesh
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("a8713f")
	paint.roughness = 0.88
	hull.material_override = paint
	body.add_child(hull)
	var lid := MeshInstance3D.new()
	lid.name = "Lid"
	var lid_mesh := BoxMesh.new()
	lid_mesh.size = Vector3(0.9, 0.08, 0.9)
	lid.mesh = lid_mesh
	lid.position = Vector3(0, 0.4, 0)
	var lid_paint := StandardMaterial3D.new()
	lid_paint.albedo_color = Color("714a2e")
	lid.material_override = lid_paint
	body.add_child(lid)
	var band := MeshInstance3D.new()
	var band_mesh := BoxMesh.new()
	band_mesh.size = Vector3(0.88, 0.08, 0.18)
	band.mesh = band_mesh
	band.position = Vector3(0, 0.05, 0)
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color("6d7985")
	band.material_override = iron
	body.add_child(band)
	add_child(body)
	var crate := {"node": body, "lid": lid, "taken": false, "loot": _roll(), "slot": slot}
	_paint_crate(crate, false)
	return crate


func _paint_crate(crate: Dictionary, open: bool) -> void:
	var lid: MeshInstance3D = crate["lid"]
	lid.rotation_degrees.x = -78.0 if open else 0.0
	lid.position = Vector3(0, 0.28 if open else 0.4, -0.38 if open else 0.0)


func _roll() -> Dictionary:
	var pick := _dice.randi_range(0, 3)
	match pick:
		0:
			return {"kind": "scrap", "scrap": _dice.randi_range(8, 18), "cash": 0, "ammo": 0, "heal": 0.0}
		1:
			return {"kind": "cash", "scrap": 0, "cash": _dice.randi_range(22, 64), "ammo": 0, "heal": 0.0}
		2:
			return {"kind": "ammo", "scrap": 0, "cash": 0, "ammo": 1, "heal": 0.0}
		_:
			return {"kind": "supplies", "scrap": 2, "cash": 0, "ammo": 0, "heal": 18.0}
