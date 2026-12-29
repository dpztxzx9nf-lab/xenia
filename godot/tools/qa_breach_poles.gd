extends "res://tools/qa_open_world.gd"
## Knockable highway poles and breachable POI walls, played alone.
## timeout 90 godot --headless --path godot res://tools/qa_breach_poles.tscn -- --no-signin

const Network := preload("res://scripts/world_gen/density/power_pole_network.gd")
const Destruction := preload("res://scripts/world_gen/destruction/world_destruction.gd")
const BreachPanel := preload("res://scripts/world_gen/destruction/breach_panel.gd")
const Building := preload("res://scripts/world_gen/poi_interiors/multi_story_building.gd")

var d: Destruction
var line: Network


func _ready() -> void:
	Engine.max_fps = 0
	seed(11)
	WorldStimuli.reset()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(24)
	d = p.get_node_or_null("WorldDestruction")
	var density: Node = p.get_node_or_null("WorldDensity")
	line = density.poles if density else null
	ok("the open world puts destruction up", d != null and d.walls != null and d.poles != null and line != null)
	if d == null or line == null:
		print("DONE fails=", fails)
		get_tree().quit(1)
		return
	await ticks(8)
	await _check_blast_pole()
	await _check_vehicle_pole()
	await _check_breach()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func until(what: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if what.call():
			return true
		await get_tree().physics_frame
	return what.call()


func _lamp_pole(skip: int) -> Dictionary:
	var found: Array = line.poles.filter(func(row: Dictionary) -> bool: return row["lamp"] != null and int(row["index"]) > skip)
	for row: Dictionary in found:
		var down: Array[int] = line.downstream(row["index"])
		if down.any(func(j: int) -> bool: return line.poles[j]["lamp"] != null):
			return row
	return found[0] if not found.is_empty() else line.poles[mini(skip, line.poles.size() - 1)]


func _check_blast_pole() -> void:
	var pole: Dictionary = _lamp_pole(20)
	var i: int = pole["index"]
	var down: Array[int] = line.downstream(i)
	var lit: int = -1
	for j in down:
		if line.poles[j]["lamp"] != null:
			lit = j
			break
	ok("a feeder has a lamp downstream of this pole", lit >= 0, [i, down.size()])
	var out: Vector3 = line.plan.poles[i]["out"]
	put(pole["at"] + out * 7.0 + Vector3.UP * 0.4)
	p.zone.atmosphere.sync_clock(2700.0)
	p.zone.atmosphere.snap()
	await ticks(6)
	line.refresh_lamps()
	var lamp: Network.Lamp = pole["lamp"]
	ok("the pole lamp is lit after dark", lamp != null and lamp.light.visible and line.lamp_powered(i), lamp.light.light_energy if lamp else 0.0)
	if lit >= 0:
		var far: Network.Lamp = line.poles[lit]["lamp"]
		far.glow(1.0, true, 1.0)
		ok("and so is a lamp further down the feeder", line.lamp_powered(lit) and not far.broken)
	WorldStimuli.reset()
	var at: Vector3 = line.to_global(pole["at"] + Vector3.UP * 1.2)
	p.throwables.explode(at, p.throwables.C4_BLAST)
	ok("a C4 blast snaps the wooden pole", pole["state"] == Network.State.LEANING and pole["health"] == 0.0, pole["state"])
	await until(func() -> bool: return float(pole["fall"]) >= 0.99, 1.2)
	ok("it topples over with a falling tilt", pole["frame"].basis.y.dot(out) > 0.7 or pole["frame"].basis.y.y < 0.4, pole["frame"].basis.y)
	ok("the blast is heard as a crack", WorldStimuli.count() > 0, WorldStimuli.count())
	ok("the live wire stays a shock hazard for a while", d.poles.shock_left(i) > 0.0, d.poles.shock_left(i))
	line.refresh_lamps()
	ok("its own lamp is out", lamp.broken and not lamp.light.visible)
	if lit >= 0:
		ok("downstream streetlamps lose power", not line.lamp_powered(lit), line.poles[lit]["powered"])
		var far: Network.Lamp = line.poles[lit]["lamp"]
		ok("and go dark", not far.light.visible and not far.cone.visible)
	p.trading.scrap = 0
	put(pole["at"] + out * 1.6 + Vector3.UP * 0.3)
	await ticks(4)
	await turn_to(p.zone.to_global(pole["at"] + Vector3.UP * 0.5))
	d.tick(true, "E", false)
	ok("without Scrap the pole asks for it", d.offered() != "", d.offered())
	p.trading.scrap = 20
	d.tick(true, "E", true)
	ok("mending spends Scrap and stands the pole up", pole["state"] == Network.State.STANDING and p.trading.scrap == 14 and pole["health"] == Network.HEALTH, [pole["state"], p.trading.scrap])
	line.refresh_lamps()
	ok("and puts the feeder lights back", line.lamp_powered(i) and (lit < 0 or line.lamp_powered(lit)))
	ok("the shock hazard is gone", d.poles.shock_left(i) <= 0.0)
	p.zone.atmosphere.sync_clock(0.0)
	p.zone.atmosphere.snap()


func _check_vehicle_pole() -> void:
	var pole: Dictionary = _lamp_pole(40)
	var i: int = pole["index"]
	if pole["state"] != Network.State.STANDING:
		line.mend_pole(i)
	var out: Vector3 = line.plan.poles[i]["out"]
	var buggy: Node3D = p.buggies.values()[0]
	var parked := buggy.global_transform
	var scene: Vector3 = line.to_global(pole["at"] + out * 3.2 + Vector3.UP * 0.4)
	buggy.global_transform = Transform3D(Basis.looking_at(-out), scene)
	buggy.settle()
	for k in 24:
		buggy.global_position = scene
		buggy.velocity = -line.to_global(out) + line.to_global(Vector3.ZERO)
		buggy.velocity = (line.to_global(pole["at"]) - buggy.global_position).slide(Vector3.UP).normalized() * 18.0
		await get_tree().physics_frame
		if pole["state"] == Network.State.LEANING:
			break
	ok("a high-speed vehicle knocks the pole over", pole["state"] == Network.State.LEANING, [pole["state"], buggy.velocity.length()])
	line.mend_pole(i)
	buggy.velocity = Vector3.ZERO
	buggy.global_transform = parked
	buggy.settle()
	await ticks(4)


func _check_breach() -> void:
	ok("town buildings and storage rooms carry breach panels", d.walls.panels.size() >= 6, d.walls.panels.size())
	var panel: BreachPanel = null
	for one: BreachPanel in d.walls.panels:
		if one.kind == BreachPanel.Kind.MASONRY and not one.breached:
			panel = one
			break
	if panel == null and not d.walls.panels.is_empty():
		panel = d.walls.panels[0]
	ok("a cracked masonry panel stands in a POI wall", panel != null and panel.solid() and panel.collision_layer == 1)
	if panel == null:
		return
	var mid: Vector3 = panel.aim_center()
	var through := PhysicsRayQueryParameters3D.create(mid + panel.global_basis.z * 1.4, mid - panel.global_basis.z * 1.4, 1)
	through.exclude = [p.player.get_rid()]
	var hit := p.get_world_3d().direct_space_state.intersect_ray(through)
	ok("the panel is solid before it is blown", not hit.is_empty(), hit.get("collider"))
	WorldStimuli.reset()
	var opened := d.try_breach_at(mid, 7.5, 18.0)
	ok("try_breach_at opens the panel", opened and panel.breached and panel.collision_layer == 0, [opened, panel.health])
	await ticks(2)
	var after := p.get_world_3d().direct_space_state.intersect_ray(through)
	ok("the breach is a collision-free doorway", after.is_empty() or after.get("collider") != panel, after.get("collider"))
	ok("the blast rings WorldStimuli", WorldStimuli.count() > 0, WorldStimuli.count())
	var house: Building = p.get_node("PoiInteriors").buildings[0]
	ok("the first town house still has its boarded rear door node", house.boarded != null)
	# A frag on a second panel, through the same API the throwables use.
	var other: BreachPanel = null
	for one: BreachPanel in d.walls.panels:
		if not one.breached:
			other = one
			break
	if other:
		p.throwables.explode(other.aim_center(), p.throwables.FRAG_BLAST)
		ok("a frag grenade can breach a second panel", other.breached, other.health)
