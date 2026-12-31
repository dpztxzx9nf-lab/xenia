extends Node3D
## The field fences and stacks of crates beside the roads of a shared world, for the server that
## runs its infected. In the games roadside_live.gd puts them up as somebody comes near. Here they
## stand a little sooner, and only as something in the way. What became of a fence is known to the
## desk of server_doors.gd, also while it is put away.

const Live := preload("res://scripts/world_gen/props/roadside_live.gd")
const Shapes := preload("res://scripts/world_gen/props/world_prop_shapes.gd")
const Crate := preload("res://scripts/world_gen/simready/simready_container.gd")
const Doors := preload("res://scripts/coop/server_doors.gd")

const NEAR := 72.0  # Metres. More than in the games, so that nobody sees one that is not there yet.
const FAR := 96.0
const LOOK_EVERY := 0.25
const RAISES := 12  # Things a look, so that somebody driving past never costs the server a slow tick.

var up: Dictionary[Array, Array] = {}  # [kind, number] -> what stands there.

var _zone: Node3D
var _doors: Doors
var _spots_of: Callable
var _layout: WorldPropLayout
var _task := -1
var _cells: Dictionary[Vector2i, Array] = {}  # [kind, number, where]
var _wait := 0.0


func setup(ground: Node3D, hung: Doors, people: Callable) -> void:
	name = "ServerRoadside"
	_zone = ground
	_doors = hung
	_spots_of = people


func _ready() -> void:
	global_transform = _zone.global_transform
	_layout = WorldPropLayout.new(_zone.field)
	_task = WorkerThreadPool.add_task(_layout.work_out)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = LOOK_EVERY
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_sort()
	look(_spots_of.call(), RAISES)


func _sort() -> void:
	for kind: StringName in Live.FENCES + [&"crates"]:
		var places: Array = _layout.near.get(kind, [])
		for number in places.size():
			var at: Vector3 = (places[number] as Transform3D).origin
			_cells.get_or_add(Live.cell_of(at), []).append([kind, number, places[number]])
	_layout = null


## Put up what is near anybody and put away what is near nobody.
func look(people: Array, most: int) -> void:
	for key: Array in up.keys():
		var at: Vector3 = up[key][0].position
		if not people.any(func(spot: Vector3) -> bool: return spot.distance_to(at) < FAR):
			_put_away(key)
	var due: Dictionary[Array, Array] = {}
	for spot: Vector3 in people:
		var cell := Live.cell_of(spot)
		for j in range(-2, 3):
			for i in range(-2, 3):
				for row: Array in _cells.get(cell + Vector2i(i, j), []):
					var key := [row[0], row[1]]
					var gap: float = (row[2] as Transform3D).origin.distance_to(spot)
					if gap < NEAR and not up.has(key) and (not due.has(key) or gap < due[key][0]):
						due[key] = [gap, row]
	var rows := due.values()
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for row: Array in rows.slice(0, most):
		_raise(row[1])


func _raise(row: Array) -> void:
	var made: Array[Node3D] = []
	var place: Transform3D = row[2]
	if row[0] == &"crates":
		var size: Vector3 = Crate.STYLES[&"crate"]["size"]
		var heap := StaticBody3D.new()
		heap.collision_mask = 0
		heap.position = place.origin
		for stand in Shapes.CRATES:
			var holder := CollisionShape3D.new()
			holder.shape = BoxShape3D.new()
			holder.shape.size = size
			holder.transform = Transform3D(place.basis, Vector3.ZERO) * stand * Transform3D(Basis.IDENTITY, Vector3.UP * size.y * 0.5)
			heap.add_child(holder)
		add_child(heap)
		made.append(heap)
	else:
		for part in Live.lengths(row[0], place):
			made.append(_doors.stand_fence(Live.PAD, part[0], part[1], part[2], part[3]))
	up[[row[0], row[1]]] = made


func _put_away(key: Array) -> void:
	for thing in up[key]:
		if thing is Doors.Fence:
			_doors.let_go(thing)
		thing.queue_free()
	up.erase(key)
