extends RefCounted
## The look of a clan base's clean-power kit: the yard upgrade panel, rooftop solar, a three-blade
## wind mast and a rack of industrial cells. The live system asks this only for the look.
##
## Charge lamps are drawn unshaded and lifted over white with WorldGrade.hot, the same way the
## breaker lamps are, so the glow picks them up. Shared paints keep a purchase from making new ones.

const Kit := preload("res://scripts/world_gen/poi_generator_mesh.gd")
const Look := preload("res://scripts/world_gen/clan_base_mesh.gd")
const Sites := preload("res://scripts/world_gen/clan_base_sites.gd")

const PV := Color("1A3A6B")
const PV_LINE := Color("8FB4D8")
const FRAME := Color("6A7380")
const CELL := Color("3A4550")
const GREEN := Look.GREEN
const AMBER := Look.AMBER
const DEAD := Look.DEAD
const MAST := 7.4


static func _words(root: Node3D, text: String, at: Vector3) -> void:
	Kit.words(root, text, at, Kit.CREAM)
	var label := root.get_child(-1) as Label3D
	label.outline_size = 8
	label.outline_modulate = Color(0, 0, 0, 0.8)


## How high the house roof sits, so the array can lie on a gable or a parapet.
static func roof_y(id: StringName) -> float:
	if id == &"mesa_bunker" or id == &"harbor_warehouse":
		return Sites.TALL + 0.18
	return Sites.TALL + 0.72


## A steel cabinet with a live readout and a throw handle. Always in the yard.
static func panel() -> Node3D:
	var root := Node3D.new()
	root.name = "PowerPanel"
	Kit.box(root, Vector3(0, 1.15, 0), Vector3(0.92, 1.5, 0.28), Kit.SLATE)
	Kit.box(root, Vector3(0, 1.15, 0.15), Vector3(0.8, 1.34, 0.03), Kit.SLATE_DARK)
	Kit.box(root, Vector3(0, 1.96, 0.02), Vector3(1.0, 0.08, 0.38), Kit.YELLOW)
	var screen := Kit.box(root, Vector3(0, 1.42, 0.17), Vector3(0.62, 0.38, 0.02), DEAD)
	screen.name = "Screen"
	var led := Kit.ball(root, Vector3(0.28, 1.08, 0.17), 0.045, Look.RED)
	led.name = "Led"
	Kit.box(root, Vector3(-0.18, 0.92, 0.17), Vector3(0.28, 0.08, 0.04), Kit.STEEL)
	Kit.solid(root, Vector3(0, 0.9, 0), Vector3(0.96, 1.8, 0.32))
	_words(root, "POWER", Vector3(0, 2.18, 0.1))
	return root


static func set_panel(root: Node3D, claimed: bool, quiet: bool) -> void:
	(root.get_node(^"Screen") as MeshInstance3D).material_override = Look.lit(GREEN, 1.45) if claimed else Look.dull(AMBER, 0.4)
	(root.get_node(^"Led") as MeshInstance3D).material_override = Look.lit(GREEN) if quiet else (Look.lit(AMBER) if claimed else Look.dull(Look.RED, 0.7))


## Angled photovoltaic ranks. Higher tiers add more panels on the same rails.
static func solar() -> Node3D:
	var root := Node3D.new()
	root.name = "SolarArray"
	root.visible = false
	Kit.box(root, Vector3(0, 0.04, 0), Vector3(4.6, 0.08, 2.4), FRAME)
	for k in 6:
		var panel := Node3D.new()
		panel.name = "Panel%d" % k
		var col := k % 3
		var row := k / 3
		panel.position = Vector3(-1.5 + col * 1.5, 0.22, -0.55 + row * 1.15)
		panel.rotation.x = deg_to_rad(-28.0)
		root.add_child(panel)
		Kit.box(panel, Vector3.ZERO, Vector3(1.38, 0.06, 0.96), FRAME)
		var glass := Kit.box(panel, Vector3(0, 0.04, 0), Vector3(1.26, 0.03, 0.84), PV)
		glass.name = "Glass"
		for n in 3:
			Kit.box(panel, Vector3(-0.4 + n * 0.4, 0.06, 0), Vector3(0.03, 0.01, 0.8), PV_LINE)
		panel.visible = false
	return root


static func set_solar(root: Node3D, tier: int) -> void:
	root.visible = tier > 0
	var shown := 0 if tier <= 0 else (2 if tier == 1 else (4 if tier == 2 else 6))
	for k in 6:
		(root.get_node("Panel%d" % k) as Node3D).visible = k < shown


## A yard mast with a nacelle and three blades. The rotor is named so the wind can turn it.
static func turbine() -> Node3D:
	var root := Node3D.new()
	root.name = "WindTurbine"
	root.visible = false
	Kit.box(root, Vector3(0, 0.12, 0), Vector3(1.1, 0.24, 1.1), Kit.SLATE_DARK)
	Kit.drum(root, Vector3(0, MAST * 0.5, 0), 0.11, MAST, Kit.STEEL)
	Kit.solid(root, Vector3(0, MAST * 0.5, 0), Vector3(0.28, MAST, 0.28))
	var nacelle := Node3D.new()
	nacelle.name = "Nacelle"
	nacelle.position = Vector3(0, MAST + 0.12, 0)
	root.add_child(nacelle)
	Kit.box(nacelle, Vector3(0, 0, 0.18), Vector3(0.38, 0.32, 0.7), Kit.SLATE)
	Kit.box(nacelle, Vector3(0, 0.22, -0.12), Vector3(0.08, 0.28, 0.08), Kit.YELLOW)
	var rotor := Node3D.new()
	rotor.name = "Rotor"
	rotor.position = Vector3(0, 0, 0.58)
	nacelle.add_child(rotor)
	Kit.ball(rotor, Vector3.ZERO, 0.12, Kit.STEEL)
	for k in 3:
		var blade := Node3D.new()
		blade.name = "Blade%d" % k
		blade.rotation.z = k * TAU / 3.0
		rotor.add_child(blade)
		Kit.box(blade, Vector3(0, 1.15, 0), Vector3(0.16, 2.2, 0.05), Kit.CREAM)
		Kit.box(blade, Vector3(0, 2.15, 0), Vector3(0.1, 0.28, 0.04), Kit.SLATE)
	_words(root, "WIND", Vector3(0, 1.4, 0.4))
	return root


static func set_turbine(root: Node3D, tier: int) -> void:
	root.visible = tier > 0
	var reach := 0.72 + 0.18 * float(clampi(tier, 0, 3))
	for k in 3:
		var blade := root.get_node("Nacelle/Rotor/Blade%d" % k) as Node3D
		blade.scale = Vector3(1.0, reach, 1.0)


static func spin_turbine(root: Node3D, delta: float, rate: float) -> void:
	if not root.visible:
		return
	(root.get_node(^"Nacelle/Rotor") as Node3D).rotate_z(rate * delta)


## Industrial cells on a steel rack. Charge lamps sit on the front of each fitted cell.
static func battery() -> Node3D:
	var root := Node3D.new()
	root.name = "BatteryBank"
	root.visible = false
	Kit.box(root, Vector3(0, 0.08, 0), Vector3(1.7, 0.16, 0.7), Kit.SLATE_DARK)
	Kit.box(root, Vector3(0, 0.95, -0.28), Vector3(1.7, 1.7, 0.08), FRAME)
	for k in 6:
		var cell := Node3D.new()
		cell.name = "Cell%d" % k
		var col := k % 3
		var row := k / 3
		cell.position = Vector3(-0.5 + col * 0.5, 0.42 + row * 0.7, 0.04)
		root.add_child(cell)
		Kit.box(cell, Vector3.ZERO, Vector3(0.42, 0.58, 0.42), CELL)
		Kit.box(cell, Vector3(0, 0.22, 0.22), Vector3(0.28, 0.06, 0.04), Kit.STEEL)
		var led := Kit.ball(cell, Vector3(0.12, 0.18, 0.23), 0.045, DEAD)
		led.name = "Led"
		cell.visible = false
	Kit.solid(root, Vector3(0, 0.85, 0), Vector3(1.74, 1.7, 0.74))
	_words(root, "BATTERY", Vector3(0, 2.05, 0.1))
	return root


static func set_battery(root: Node3D, tier: int, charge: float, live: bool) -> void:
	root.visible = tier > 0
	var shown := 0 if tier <= 0 else (2 if tier == 1 else (4 if tier == 2 else 6))
	var fill := clampf(charge, 0.0, 1.0)
	for k in 6:
		var cell := root.get_node("Cell%d" % k) as Node3D
		cell.visible = k < shown
		if k >= shown:
			continue
		var led := cell.get_node(^"Led") as MeshInstance3D
		if not live or fill <= 0.02:
			led.material_override = Look.dull(DEAD, 1.0)
		elif fill >= 0.45:
			led.material_override = Look.lit(GREEN, 1.7)
		else:
			led.material_override = Look.lit(AMBER, 1.7)
