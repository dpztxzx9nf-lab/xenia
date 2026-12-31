extends Node3D
## Breachable wall panels on select POI buildings and locked storage rooms. C4, a frag, or a
## heavy vehicle at speed opens a real walk-through hole, throws rubble, and rings WorldStimuli.
##
## try_breach_at() is the one call throwables and vehicles use. This node lies over the zone.

const BreachPanel := preload("res://scripts/world_gen/destruction/breach_panel.gd")
const Building := preload("res://scripts/world_gen/poi_interiors/multi_story_building.gd")
const Debris := preload("res://scripts/world_gen/no_fake_props/debris.gd")
const Pool := preload("res://scripts/combat_vfx_pool.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const RAM_SPEED := 12.0
const BLAST_REACH := 1.15  # Extra metres past the blast rim, so a charge on the wall counts.
const NOISE := 95.0

var panels: Array[BreachPanel] = []

var _zone: Node3D
var _player: Node3D
var _world: Node
var _debris: Debris
var _laid := false


func setup(world: Node, zone: Node3D, player: Node3D) -> void:
	name = "BreachableWalls"
	_world = world
	_zone = zone
	_player = player


func _ready() -> void:
	if _zone:
		global_transform = _zone.global_transform
	_debris = Debris.new()
	add_child(_debris)
	_lay()


func shift_world(_by: Vector3) -> void:
	if _zone:
		global_transform = _zone.global_transform
		force_update_transform()


func _physics_process(delta: float) -> void:
	if not _laid:
		_lay()
	_ram(delta)


## Open every standing panel whose middle is inside the blast. True if any gave way.
func try_breach_at(pos: Vector3, radius: float, damage: float) -> bool:
	if not pos.is_finite() or not is_finite(radius) or not is_finite(damage) or radius <= 0.0 or damage <= 0.0:
		return false
	var opened := false
	for panel in panels:
		if panel.breached:
			continue
		if panel.aim_center().distance_to(pos) <= radius + BLAST_REACH:
			panel.strike(panel.aim_center(), panel.aim_center() - pos, damage, &"blast")
			opened = opened or panel.breached
	return opened


func panel_near(at: Vector3, reach := 3.0) -> BreachPanel:
	var best: BreachPanel = null
	var gap := reach
	for panel in panels:
		var here := panel.aim_center().distance_to(at)
		if here < gap:
			gap = here
			best = panel
	return best


func _lay() -> void:
	if _laid or _world == null:
		return
	var interiors: Node = _world.get_node_or_null("PoiInteriors")
	if interiors == null or interiors.get("buildings") == null:
		return
	var houses: Array = interiors.buildings
	if houses.is_empty():
		return
	_laid = true
	for house: Building in houses:
		_on_house(house)
	_on_sealed_doors()


func _on_house(house: Building) -> void:
	for panel in panels_of(house):
		_keep(panel)


## The three ways into a town house that a charge opens, in the space that the house stands in.
static func panels_of(house: Building) -> Array[BreachPanel]:
	var made: Array[BreachPanel] = []
	var add := func(kind: BreachPanel.Kind, at: Transform3D, size: Vector2) -> BreachPanel:
		var panel := BreachPanel.new()
		panel.setup(kind, size.x, size.y)
		panel.transform = house.transform * at
		made.append(panel)
		return panel
	# Side masonry: the hole is already cut in the +x wall.
	add.call(BreachPanel.Kind.MASONRY, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(Building.WIDE * 0.5 + 0.02, 0.0, -(Building.BREACH_SIDE.position.x + Building.BREACH_SIDE.size.x * 0.5))), Building.BREACH_SIDE.size)
	# Bolted plywood over the boarded rear door: a second way into the back rooms.
	if house.boarded:
		var ply: BreachPanel = add.call(BreachPanel.Kind.PLYWOOD, house.boarded.transform * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.08)), Vector2(1.22, 2.18))
		ply.seals.append(house.boarded)
	# Weathered plaster across the ground-floor partition: the rear locker stays locked until it blows.
	add.call(BreachPanel.Kind.PLASTER, Transform3D(Basis.IDENTITY, Vector3(1.15, 0.0, 0.15)), Vector2(1.18, 2.12))
	return made


func _on_sealed_doors() -> void:
	if _zone == null or _zone.get("pois") == null:
		return
	var openings: Variant = _zone.pois.get("openings")
	if openings is not Dictionary:
		return
	var want: Array[StringName] = [&"main_street", &"kelp_bay_port", &"airfield", &"timber_lodge"]
	for id: StringName in want:
		if not openings.has(id):
			continue
		var pad: Dictionary = _zone.field.poi(id)
		var base := Transform3D(Basis.IDENTITY, Vector3(pad["x"], pad["height"], pad["z"]))
		var taken := 0
		for row: Dictionary in openings[id]:
			if row.get("kind") != &"sealed" or row.get("live", false) or taken >= 2:
				continue
			var at: Transform3D = base * (row["xf"] as Transform3D)
			var scene := _zone.to_global(at.origin + at.basis.z * 0.06)
			var panel := _plant(BreachPanel.Kind.PLYWOOD, to_local(scene), (_zone.global_basis * at.basis).get_euler().y, Vector2(row["size"].x, row["size"].y))
			_plug(panel, id, scene)
			taken += 1


func _plant(kind: BreachPanel.Kind, at: Vector3, yaw: float, size: Vector2) -> BreachPanel:
	var panel := BreachPanel.new()
	panel.setup(kind, size.x, size.y)
	panel.position = at
	panel.rotation.y = yaw
	_keep(panel)
	return panel


func _keep(panel: BreachPanel) -> void:
	panel.opened.connect(_on_opened)
	add_child(panel)
	panels.append(panel)


func _plug(panel: BreachPanel, pad: StringName, at: Vector3) -> void:
	var root: Node = _zone.pois.get_node_or_null(String(pad).to_pascal_case())
	if root == null:
		# Streamer names the site from the pad id.
		for child in _zone.pois.get_children():
			if String(child.name).to_lower() == String(pad).replace("_", "").to_lower() or String(child.name).to_snake_case() == String(pad):
				root = child
				break
	if root == null:
		return
	var solids := root.get_node_or_null("Solids")
	if solids == null:
		return
	for body in solids.get_children():
		for holder in body.get_children():
			if holder is CollisionShape3D:
				var shape := holder as CollisionShape3D
				if shape.global_position.distance_to(at + Vector3.UP * 1.1) < 1.35:
					panel.plugs.append(shape)


func _on_opened(panel: BreachPanel) -> void:
	var others: Node = _world.get("no_fake")
	if others:
		others._tell(panel, others.Desk.Kind.WALL)
		if others.quiet:
			return
	var at := panel.aim_center()
	WorldStimuli.crash(at, NOISE, panel)
	WorldSfx.play_3d("wall_slam", at, 0.0, 80.0, 12.0)
	_rubble(panel, at)
	_dust(at)


func _rubble(panel: BreachPanel, at: Vector3) -> void:
	if _debris == null:
		return
	var tint := P.BRICK if panel.kind == BreachPanel.Kind.MASONRY else (P.CREAM if panel.kind == BreachPanel.Kind.PLASTER else P.TIMBER)
	var out := panel.global_basis.z
	for i in 10:
		var piece := Transform3D(Basis.IDENTITY, at + Vector3(randf_range(-0.4, 0.4), randf_range(-0.6, 0.7), randf_range(-0.1, 0.1)))
		_debris.toss(piece, Vector3(randf_range(0.12, 0.28), randf_range(0.08, 0.18), randf_range(0.08, 0.16)), tint, out * randf_range(2.5, 6.5) + Vector3.UP * randf_range(1.5, 4.0) + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5)))


func _dust(at: Vector3) -> void:
	var pool := Pool.of(self)
	if pool == null:
		return
	for i in 16:
		pool.piece(Pool.Kind.PUFF, at, Vector3(randf_range(-1.2, 1.2), randf_range(0.6, 2.2), randf_range(-1.2, 1.2)), Color("C8BBA4"), randf_range(0.18, 0.38), randf_range(0.4, 0.8), -0.8, 3.0)
		pool.piece(Pool.Kind.CHIP, at, Vector3(randf_range(-3, 3), randf_range(1, 4), randf_range(-3, 3)), Color("8A8174"), randf_range(0.03, 0.07), randf_range(0.4, 0.9), 9.0, 0.4, 1.6)
	pool.smoke(at + Vector3.UP * 0.4, Vector3.UP * 1.2, Color("6A6258"), 0.55, 1.1, 0.4)


func _ram(delta: float) -> void:
	for vehicle in get_tree().get_nodes_in_group("vehicles"):
		var body := vehicle as CharacterBody3D
		if body == null or not body.is_inside_tree() or body.velocity.length() < RAM_SPEED:
			continue
		var ram: float = float(body.get("ram_power")) if body.get("ram_power") != null else 1.0
		if ram < 0.95 and body.velocity.length() < RAM_SPEED + 4.0:
			continue
		for panel in panels:
			if panel.breached:
				continue
			if panel.aim_center().distance_to(body.global_position) > 6.0:
				continue
			var into := body.global_transform.affine_inverse() * panel.aim_center()
			if absf(into.x) < 1.8 and into.z > -3.6 - body.velocity.length() * delta * 2.0 and into.z < 2.6 and (panel.aim_center() - body.global_position).dot(body.velocity) > 0.0:
				panel.strike(panel.aim_center(), body.velocity, 10.0 * ram, &"ram")
				body.velocity *= 0.82
