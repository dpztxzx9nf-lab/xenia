extends "res://scripts/raiders/raider_manager.gd"
## The raiders of the shared world, as the server runs them: the squads on the roads and the crews
## that come for bases. They are the same people with the same decisions as in a game played alone,
## only without a body to look at. Each player is told of those who are near, ten times a second, and
## of what they do as it happens.

const TOLD_WITHIN := 230.0  # Metres.

var _told: Dictionary[int, bool] = {}  # Who had raiders near them the last time.


static func serve(server: Node, ground: Node3D) -> Node3D:
	var made := new()
	made.name = "Raiders"
	made.world = server
	made.zone = ground
	made._bare = true
	made._leads = true
	return made


func _ready() -> void:
	add_to_group("raider_manager")
	dice.randomize()
	_form_squads()


func _exit_tree() -> void:
	pass


func _physics_process(delta: float) -> void:
	raiders = raiders.filter(func(one: Variant) -> bool: return is_instance_valid(one) and not one.is_queued_for_deletion())
	_run(delta)


func _has_peers() -> bool:
	return not world._by_id.is_empty()


## Where they are may get lost on the way, for the next word of it follows at once. What they do may not.
func _send() -> void:
	var news := take_news()
	var rows := pack_rows()
	for id: int in world._by_id:
		var rec: Dictionary = world._by_id[id]
		var here := shared(rec["body"].global_position)
		var near := rows.filter(func(row: Array) -> bool: return Vector2(row[3] - here.x, row[5] - here.z).length() < TOLD_WITHIN)
		if near.is_empty() and not _told.has(id):
			continue
		if near.is_empty():
			_told.erase(id)
		else:
			_told[id] = true
		if not news.is_empty():
			world._link.send_to(rec["peer"], {"op": "ow_raid", "t": "ow_raid"}.merged(news), true)
		world._link.send_to(rec["peer"], {"op": "ow_raid", "t": "ow_raid", "r": near.slice(0, MOST_TOLD)}, false)


## A player's game says whom of them it has hit.
func hear(rec: Dictionary, data: Dictionary) -> void:
	if not rec.get("downed", false) and rec.get("body"):
		land_hits(int(rec["id"]), data.get("h"), rec["body"])


## Ground that has to be there for them.
func grounds() -> Array[Vector2]:
	var found: Array[Vector2] = []
	for raider in raiders:
		if not raider.dead:
			found.append(flat(raider.global_position))
	return found


# What a player's own game knows by itself

func gap_to_player(_at: Vector3) -> float:
	return INF


func is_threat(body: Variant) -> bool:
	if not is_instance_valid(body) or not body is Node3D or not body.is_inside_tree():
		return false
	if body is Zombie:
		return not body.dead and not body.asleep
	var rec: Dictionary = world._record_for_body(body)
	return not rec.is_empty() and not rec.get("downed", false) and not rec.get("in_pod", false) and not world.shared.matches.spared(int(rec["id"])) and not zone.in_camp(body.global_position)


func _finds() -> Array[Vector2]:
	return []


func _hook_vehicles() -> void:
	pass


func _struck(_wall: Dictionary, _end: Vector3, _way: Vector3, _amount: float) -> void:
	pass


func raider_fired(raider: Npc, ends: Array) -> void:
	if not zone.in_camp(raider.global_position):
		preload("res://scripts/zombie_variants.gd").hear_shot(world._zombies.values(), raider, false)
		WorldStimuli.gunshot(raider._weapon, raider.global_position, false, raider)
	if _has_peers():
		_news["s"].append([raider.raider_id, ends.map(func(end: Vector3) -> Array: return _packed(end))])


func hurt_person(body: Node3D, amount: float, from: Vector3) -> void:
	var rec: Dictionary = world._record_for_body(body)
	if not rec.is_empty() and not rec.get("downed", false):
		world.hurt_player(rec, amount, {}, from)


func hurt_infected(zombie: Zombie, amount: float, by: Npc) -> bool:
	if zombie.dead or world._zombies.get(zombie.arena_id) != zombie:
		return false
	zombie.hit_from = by.global_position
	zombie.hit_by = by._weapon
	_after[zombie.arena_id] = by
	zombie.provoke(by)
	world.wound(zombie, minf(amount, MAX_HIT))
	return true


func _on_down(raider: Npc, by: Node3D, zone_hit: int) -> void:
	super(raider, by, zone_hit)
	var rec: Dictionary = world._by_id.get(_who(by), {})
	if not rec.is_empty():
		rec["kills"] = int(rec.get("kills", 0)) + 1
		world._feed("kill", {"id": rec["id"], "name": rec.get("name", "Survivor"), "what": "raider"})


## The pack lies there in every player's own game, see `accept`.
func leave_pack(_raider: Npc) -> Loot:
	return null


func _who(by: Node3D) -> int:
	var rec: Dictionary = world._record_for_body(by) if is_instance_valid(by) else {}
	return int(rec.get("id", 0))
