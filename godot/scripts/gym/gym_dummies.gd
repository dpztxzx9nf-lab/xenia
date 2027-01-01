extends Node3D
## The infected of the motion gym. They are the real ones, wounds, falls and all, but they stand
## where they are put. Each comes back a moment after it dies.

const Zombie := preload("res://scripts/zombie.gd")
const DISTANCES: Array[float] = [5.0, 10.0, 15.0, 25.0, 50.0]
const FROM := -10.0  # The firing line. They stand on its left.
const FIRST_LANE := -5.0
const LANE := 3.0
const BACK_AFTER := 3.5
const TOUGHNESS := 3.0
const PACES := {"Stand": 0.0, "Walk": 2.3, "Run": 4.9}
const MODES: Array[String] = ["Stand", "Walk", "Run", "Attack"]
const HALF := 3.5  # Metres they go each way from their place.

var player: CharacterBody3D
var mode := "Stand"
var _ones: Array[CharacterBody3D] = []
var _gone: Array[float] = []
var _made := 0
var _times: Array[float] = []  # How long each has been walking, which stops while it lies there.
var _shoved: Array[Vector3] = []  # How far its own steps took each off its way.


func _ready() -> void:
	set_mode("Stand")


func set_mode(to: String) -> void:
	mode = to
	for one in _ones:
		_retire(one)
	_ones.clear()
	_gone.clear()
	_times.clear()
	_shoved.clear()
	for i in DISTANCES.size():
		_ones.append(_make(i))
		_gone.append(0.0)
		_times.append(0.0)
		_shoved.append(Vector3.ZERO)


func place(i: int) -> Vector3:
	return Vector3(FROM - DISTANCES[i], 0.02, FIRST_LANE - i * LANE)


func _make(i: int) -> CharacterBody3D:
	_made += 1
	var one := CharacterBody3D.new()
	one.set_script(Zombie)
	one.name = "Dummy%d" % _made
	one.arena_id = _made
	one.kind = Zombie.Kind.RUNNER if mode == "Run" else Zombie.Kind.WALKER
	one.health = TOUGHNESS
	one.full_health = TOUGHNESS
	one.position = place(i)
	one.rotation.y = -PI * 0.5
	one.target_position = one.position
	one.target_yaw = one.rotation.y
	if mode == "Attack":
		one.player = player
		one.notice_range = 200.0
		one.lose_range = 400.0
		one.chase_speed = PACES["Walk"]
		one.arena_attack = _strike
	else:
		one.replica = true  # Something else says where it goes: this does.
		one.led = true
	add_child(one)
	return one


func _strike(_target: Node3D, damage: float) -> void:
	if player.holds_off(damage):
		return
	# Several at once can be more than the gym gives back in between, and nobody dies in here.
	player.take_damage(minf(damage, maxf(player.health - 1.0, 0.0)))


func _retire(one: Node) -> void:
	if not is_instance_valid(one):
		return
	one.remove_from_group("zombies")
	one.queue_free()


func _physics_process(delta: float) -> void:
	for i in _ones.size():
		var one := _ones[i]
		if not is_instance_valid(one) or one.dead:
			_gone[i] += delta
			if _gone[i] >= BACK_AFTER:
				_gone[i] = 0.0
				_retire(one)
				_ones[i] = _make(i)
		elif one.replica:
			_lead(i, one, delta)


# Up and down across the line of fire.
func _lead(i: int, one: CharacterBody3D, delta: float) -> void:
	var pace: float = PACES[mode]
	if one.crawling:
		pace = minf(pace, Zombie.CRAWL_SPEED)
	if one.humanoid.felled or one._rising > 0.0:
		one.target_speed = 0.0
		return
	one.target_speed = pace
	one.velocity = -one.global_basis.z * pace  # Not moved by it, but a hit reckons with it.
	if one.balance.reels():
		_shoved[i] += one.balance.step_speed() * delta
		one.target_position += one.balance.step_speed() * delta
		return
	_shoved[i] = _shoved[i].move_toward(Vector3.ZERO, 0.5 * delta)
	if pace <= 0.0:
		one.target_position = place(i) + _shoved[i]
		return
	_times[i] += delta
	var way := 1.0 if fposmod(_times[i] * pace / (HALF * 2.0) + i * 0.4, 2.0) < 1.0 else -1.0
	var along := pingpong(_times[i] * pace / (HALF * 2.0) + i * 0.4, 1.0)
	one.target_position = place(i) + Vector3(0, 0, lerpf(-HALF, HALF, along)) + _shoved[i]
	one.target_yaw = PI if way > 0.0 else 0.0
