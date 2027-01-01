extends Node
## Poses everybody of a crowd that is due in this frame, on several processor cores at once. Each body
## is the work of one core, and the frame waits until all of them stand as they should, so it comes out
## the same as one after the other. zombie_human.gd hands the bodies in.
##
## RULE for what runs in there (`pose` in zombie_human.gd and all it calls): it may read nodes and turn
## the bones of its own skeleton, and nothing else. No signals, no nodes that come, go, move or hide.

const FEW := 4  # So few are posed sooner than they are handed out.
const CORES_MOST := 7

static var _crew: Node
static var _due: Array[Node3D] = []
static var _next := 0
static var _taking := Mutex.new()
static var _hands := clampi(OS.get_processor_count() - 1, 1, CORES_MOST)  # This one included.


## Have this body posed before anything that looks at it does.
static func take(body: Node3D) -> void:
	if not is_instance_valid(_crew):
		_crew = new()
		_crew.name = "ZombieCrew"
		_crew.process_mode = Node.PROCESS_MODE_ALWAYS
		_crew.process_priority = 80  # After every zombie_human.gd and before whatever follows a body.
		body.get_tree().root.add_child.call_deferred(_crew)
	if not _crew.is_inside_tree():
		body.pose()
		return
	_due.append(body)


## Poses those who wait at once, for who looks at them in the middle of a frame.
static func now() -> void:
	for body in _due:
		body.pose()
	_due.clear()


func _process(_delta: float) -> void:
	if _due.is_empty():
		return
	_next = 0
	var hands := mini(_hands, _due.size() / 2)
	if _due.size() < FEW or hands < 2:
		_share()
	else:
		var task := WorkerThreadPool.add_group_task(_work, hands - 1, hands - 1, true, "Pose the infected")
		_share()
		WorkerThreadPool.wait_for_group_task_completion(task)
	_due.clear()


func _work(_hand: int) -> void:
	# Nobody else touches these bodies until all are done.
	Thread.set_thread_safety_checks_enabled(false)
	_share()
	Thread.set_thread_safety_checks_enabled(true)


# One body after the other until none is left, so that a slow core or one that wakes up late holds nobody up.
func _share() -> void:
	while true:
		_taking.lock()
		var i := _next
		_next += 1
		_taking.unlock()
		if i >= _due.size():
			return
		_due[i].pose()
