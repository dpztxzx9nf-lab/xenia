extends Node3D
## What everybody sees of the jobs for two at the holdouts: the battery racks and their breakers, the
## power cell wherever it is, the steel stores, and the markers that say where to go. It lies over the
## zone like its parent, poi_holdouts_manager.gd, which tells it what there is.

const Mesh3 := preload("res://scripts/poi_holdouts/team_mesh.gd")
const Sites := preload("res://scripts/poi_holdouts/holdout_sites.gd")
const TeamJob := preload("res://scripts/poi_holdouts/team_job.gd")
const PryDoors := preload("res://scripts/poi_holdouts/pry_doors.gd")
const CarryPose := preload("res://scripts/coop/carry_pose.gd")
const PryPose := preload("res://scripts/coop/pry_pose.gd")
const Sounds := preload("res://scripts/poi_holdouts/holdout_sounds.gd")
const Waypoint := preload("res://scripts/supply_run_view.gd").Waypoint
const UiKit := preload("res://scripts/hud/ui_kit.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const DRAWN := 160.0

var racks: Array[StaticBody3D] = []
var stores: Array[StaticBody3D] = []
var cells: Dictionary[int, Node3D] = {}  # Site -> the cell of its job, out of the rack.

var _racks_shown: Array[int] = []  # How each rack was last drawn. They change a few times an hour,
var _racks_rest := false  # so while no holdout runs anywhere there is nothing to look through,
var _stores_rest := false  # and neither while no store is unlocked.
var _pins: Array[Waypoint] = []
var _layer: CanvasLayer
var _bars: Dictionary[int, Array] = {}  # Who has a bar at a store -> [their body, the bar, the store].
var _hands: Dictionary[int, Node3D] = {}  # Site -> whose body has its arms round that cell.


func _ready() -> void:
	name = "TeamView"
	for i in Sites.count():
		var rack := Mesh3.rack()
		rack.position = Sites.rack_of(i)
		rack.rotation.y = Sites.rack_yaw_of(i)
		add_child(rack)
		racks.append(rack)
		_racks_shown.append(-1)
		var store := Mesh3.store()
		store.position = Sites.store_of(i)
		store.rotation.y = Sites.store_yaw_of(i)
		add_child(store)
		stores.append(store)
	_layer = CanvasLayer.new()
	_layer.layer = 4
	add_child(_layer)
	for i in 2:
		_pins.append(Waypoint.new())
		_layer.add_child(_pins[i])


## Where the cell is that somebody could take: in the rack, or lying about.
func cell_to_take(job: TeamJob) -> Node3D:
	return racks[job.site].get_node(^"Cell") if job.cell == TeamJob.Cell.RACKED else cells.get(job.site)


## `jobs` are site -> TeamJob for every holdout that has one, `bearer` gives the body of somebody by
## their number.
func show_jobs(jobs: Dictionary, bearer: Callable, me: int) -> void:
	if _racks_rest and jobs.is_empty():
		return
	_racks_rest = jobs.is_empty()
	for i in racks.size():
		var job: TeamJob = jobs.get(i)
		var out := job != null and job.kind == TeamJob.Kind.CELL and job.cell != TeamJob.Cell.RACKED
		var tripped := job != null and job.kind == TeamJob.Kind.BREAKERS and job.open()
		var up := not tripped or job.far_left > 0.0
		var want := int(not out) | int(up) << 1 | int(tripped) << 2
		if _racks_shown[i] != want:
			_racks_shown[i] = want
			Mesh3.show_rack(racks[i], not out, up, tripped)
		if out and job.cell != TeamJob.Cell.FITTED:
			_show_cell(i, job, bearer, me)
		elif cells.has(i):
			_let_go(i)
			cells[i].queue_free()
			cells.erase(i)


func _show_cell(i: int, job: TeamJob, bearer: Callable, me: int) -> void:
	if not cells.has(i):
		cells[i] = Mesh3.cell()
		add_child(cells[i])
		cells[i].physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var cell := cells[i]
	if job.cell == TeamJob.Cell.LYING:
		if _hands.has(i) or not cell.has_meta(&"lies") or cell.get_meta(&"lies") != job.cell_at:
			_let_go(i)
			cell.set_meta(&"lies", job.cell_at)
			_lay(cell, job.cell_at)
		cell.show()
		return
	cell.remove_meta(&"lies")
	if job.carrier == me:
		return  # burden.gd has it.
	var body: Node3D = bearer.call(job.carrier)
	var human: Node3D = body.get("humanoid") if is_instance_valid(body) else null
	cell.visible = is_instance_valid(human)
	if _hands.get(i) != human:
		_let_go(i)
		if human:
			_hands[i] = human
			human.burden = CarryPose.hold.bind(cell, Mesh3.GRIPS)


func _let_go(i: int) -> void:
	if is_instance_valid(_hands.get(i)):
		_hands[i].burden = Callable()
	_hands.erase(i)


## On whatever is under the feet of whoever put it down.
func _lay(cell: Node3D, at: Vector3) -> void:
	var from := to_global(at) + Vector3.UP * 0.9
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 5.0, 1))
	cell.global_transform = Transform3D(Basis(Vector3.UP, at.x * 3.0), hit["position"] if hit else to_global(at))
	cell.reset_physics_interpolation()


## Where the bar of somebody standing at `spot`, in the scene, goes in: between the doors, one person's
## over the other's.
func wedge(i: int, spot: Vector3) -> Vector3:
	return stores[i].to_global(Vector3(0.0, 1.22 if stores[i].to_local(spot).x < 0.0 else 0.94, Mesh3.STORE.z * 0.5))


func _show_bars(doors: PryDoors, bearer: Callable, me: int) -> void:
	var at_it: Dictionary[int, int] = {}
	for i: int in doors.rows:
		for who: int in doors.rows[i]["at"]:
			if who != me and not doors.rows[i]["open"]:
				at_it[who] = i
	for who: int in _bars.keys():
		if at_it.get(who, -1) != _bars[who][2] or not is_instance_valid(_bars[who][0]):
			if is_instance_valid(_bars[who][0]):
				_bars[who][0].burden = Callable()
			_bars[who][1].queue_free()
			_bars.erase(who)
	for who: int in at_it:
		var body: Node3D = bearer.call(who)
		if _bars.has(who) or not is_instance_valid(body) or not is_instance_valid(body.get("humanoid")):
			continue
		var bar := PryPose.bar()
		add_child(bar)
		bar.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		body.humanoid.burden = PryPose.hold.bind(bar, wedge(at_it[who], body.global_position))
		_bars[who] = [body.humanoid, bar, at_it[who]]


func show_stores(doors: PryDoors, bearer: Callable, me: int) -> void:
	if _stores_rest and doors.rows.is_empty():
		return
	_stores_rest = doors.rows.is_empty()
	_show_bars(doors, bearer, me)
	for i in stores.size():
		var row: Dictionary = doors.rows.get(i, {})
		var share: float = 0.0 if row.is_empty() else 1.0 if row["open"] else minf(row["work"], 0.99)
		var want := [not row.is_empty(), snappedf(share, 0.01)]
		if stores[i].get_meta(&"shown", []) != want:
			if share >= 1.0 and stores[i].has_meta(&"shown") and stores[i].get_meta(&"shown")[1] > 0.0:
				WorldSfx.play_made(Sounds.cue("burst"), stores[i].global_position + Vector3.UP, 0.0, 60.0, 10.0)
			stores[i].set_meta(&"shown", want)
			Mesh3.show_store(stores[i], want[0], want[1])


## Up to two places to go: [where in world metres, words, colour].
func point(goals: Array) -> void:
	var camera := get_viewport().get_camera_3d() if goals else null
	for k in _pins.size():
		if camera == null or k >= goals.size() or Boot.map_open:
			_pins[k].visible = false
			continue
		_pins[k].scale = Vector2.ONE * HUD_PREFS.hud_scale()
		_pins[k].point(camera, to_global(goals[k][0]), goals[k][1], goals[k][2])
