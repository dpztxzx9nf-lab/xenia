extends Node
## The players' bases as the dedicated server's zombies meet them: walls that stop them and a gate
## that lets them in while it is open, just as in a player's own game. Each stands for as long as
## its owner is in the world.

const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")
const Base := preload("res://scripts/player_bases/server_base.gd")

const EVERY := 0.1  # A game says at most four times a second what has changed.
const STEP_OUT := 1.2  # From the middle of the wall to where somebody is put who was inside.

var host: Node  # dedicated_server.gd
var zone: Node3D
var standing: Dictionary[int, Base] = {}  # Whose it is -> their base
var _wait := 0.0


func setup(server: Node, ground: Node3D) -> void:
	name = "BaseWalls"
	host = server
	zone = ground


func tick(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = EVERY
	var free := _free_to_stand()
	for id: int in standing.keys():
		if not free.has(id):
			standing[id].free()
			standing.erase(id)
	for id: int in free:
		var fresh := not standing.has(id)
		if fresh:
			var base := Base.new()
			base.name = "Base%d" % id
			base._zone = zone
			zone.add_child(base)
			standing[id] = base
		standing[id].follow(free[id])
		if fresh:
			_clear_out(standing[id])


## Two saves can hold the same ground. Whoever came first keeps it, which is also what everybody
## else sees, see player_bases_manager.gd `_settle_guests`.
func _free_to_stand() -> Dictionary[int, Dictionary]:
	var free: Dictionary[int, Dictionary] = {}
	var ids: Array = host._by_id.keys()
	ids.sort()
	for id: int in ids:
		var row: Dictionary = host._by_id[id].get("base", {})
		if row.is_empty():
			continue
		var at := WorldNet.vec3(row["at"])
		if free.values().all(func(other: Dictionary) -> bool: return _flat(at, WorldNet.vec3(other["at"])) >= Rules.APART):
			free[id] = row
	return free


## A base comes with its owner, and its walls must not shut in whoever roamed there until then.
func _clear_out(base: Base) -> void:
	for zombie: Node3D in host._zombies.values():
		var spot := zone.to_local(zombie.global_position)
		if base.walls_in(spot):
			zombie.global_position = zone.to_global(base.just_outside(spot, STEP_OUT)) + Vector3.UP * 0.05


## Whether a place in world metres is inside anybody's walls.
func inside(spot: Vector3) -> bool:
	return standing.values().any(func(base: Base) -> bool: return base.walls_in(spot))


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
