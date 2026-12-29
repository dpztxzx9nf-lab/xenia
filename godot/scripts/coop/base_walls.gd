extends Node
## The players' bases as the dedicated server's zombies meet them: walls that stop them and a gate
## that lets them in while it is open, just as in a player's own game. They stand whether their
## owners are in the world or not, see base_book.gd.

const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")
const Base := preload("res://scripts/player_bases/server_base.gd")

const EVERY := 0.1  # A game says at most four times a second what has changed.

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
		var stood := [standing[id]._at, standing[id]._yaw]
		var pad := standing[id]._garage_pad()
		standing[id].follow(free[id])
		# A base comes with its owner, or to another place with them.
		if fresh or [standing[id]._at, standing[id]._yaw] != stood:
			standing[id].clear_out(host._zombies.values())
			if not fresh and pad.is_finite():
				host.let_down_parked(pad, Base.UNDER_WHEELS)


## Two saves can hold the same ground. Those that stand there already keep it, then whoever came
## first, which is also what everybody
## else sees, see player_bases_manager.gd `_settle_guests`.
func _free_to_stand() -> Dictionary[int, Dictionary]:
	var free: Dictionary[int, Dictionary] = {}
	var known: Dictionary = host.shared.known()
	var ids: Array = known.keys()
	ids.sort()
	for id: int in ids:
		var row: Dictionary = known[id]
		var at := WorldNet.vec3(row["at"])
		if free.values().all(func(other: Dictionary) -> bool: return _flat(at, WorldNet.vec3(other["at"])) >= Rules.APART):
			free[id] = row
	return free


## The same base goes by another number, because its owner has come or gone.
func renamed(from: int, to: int) -> void:
	if standing.has(from) and not standing.has(to):
		standing[to] = standing[from]
		standing.erase(from)


## Whether a place in world metres is inside anybody's walls.
func inside(spot: Vector3) -> bool:
	return standing.values().any(func(base: Base) -> bool: return base.walls_in(spot))


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
