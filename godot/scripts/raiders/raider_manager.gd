extends Node3D
## The raiders of the open world: up to four squads on their routes. They shoot at players and at
## infected alike, their shots are heard like anybody's, and the infected they draw go for them.
##
## The game that runs the infected runs these too, and tells its peers where they are ten times a
## second. In the shared world that is the server, see coop/raider_desk.gd, and here are only the
## ones that it says are near.
##
## After the squads on the roads come those of the crews that drive up to somebody's base at night,
## see raider_crew.gd. player_bases/base_crew.gd puts those in the scene and takes them out of it.

const Aim := preload("res://scripts/aim_use.gd")
const BasePart := preload("res://scripts/player_bases/base_part.gd")
const Npc := preload("res://scripts/raiders/raider_npc.gd")
const Patrol := preload("res://scripts/raiders/raider_patrol.gd")
const Spill := preload("res://scripts/world_gen/loot_spill.gd")
const Crew := preload("res://scripts/raiders/raider_crew.gd")
const Loot := preload("res://scripts/raiders/raider_loot.gd")
const Sounds := preload("res://scripts/raiders/raider_sounds.gd")
const Zombie := preload("res://scripts/zombie.gd")
const FX := preload("res://scripts/combat_fx.gd")
const Highway := preload("res://scripts/vehicles/highway_buggies.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

const WAKE := 135.0
const TOO_NEAR := 70.0  # Nobody should see a squad appear.
const SLEEP := 185.0
const SHOWN_FOR := 3.5
const SHOWN_WITHIN := 120.0
const TINT := Color("FF6A2B")
const MAX_HIT := 40.0
const BITE := 0.075  # What an infected's blow takes, against the health of a raider.
const GRABS := 45.0  # An infected further off than this does not go for a raider.
const SEND_EVERY := 0.1
const LOST_AFTER := 1.5
const GONE_AFTER := 450  # Milliseconds without a word of one of them. How it died may be on its way.
const CREWS := 2  # At as many bases at once, see base_attack.gd.
const MOST_TOLD := 32
const FALLOFF := 0.55  # The share of a gun's reach within which it does all its harm.
const BEAM_KIND := WorldStimuli.Kind.ENGINE  # A light on the move is news about as often.

var world: Node3D
var zone: Node3D
var player: CharacterBody3D
var squads: Array[Patrol] = []
var raiders: Array[Npc] = []
var packs: Array[Loot] = []
var hud: LootHud
var dice := RandomNumberGenerator.new()

var looked_at := 0  # The physics frame in which one of them last looked for cover.
var _serial := 0
var _leads := false
var _bare := false
var _world_hit: Callable
var _pace_clock := 0.0
var _send_clock := 0.0
var _threats: Array[Node3D] = []
var _threats_at := -1.0
var _after: Dictionary[int, Npc] = {}  # Infected -> the raider it is after.
var _hooked: Dictionary[int, bool] = {}
var _road_hit: Dictionary[int, int] = {}
var _asked: Dictionary[int, Array] = {}
var _news := {"b": [], "s": [], "d": []}
var _hits: Dictionary[Array, float] = {}
var _heard_from := 0.0
var _in_shared := false  # Whether a server runs them.


static func boot(host: Node3D, place: Node3D, who: CharacterBody3D) -> Node3D:
	var made := new()
	made.name = "Raiders"
	made.world = host
	made.zone = place
	made.player = who
	return made


func _ready() -> void:
	add_to_group("raider_manager")
	dice.randomize()
	hud = LootHud.new()
	add_child(hud)
	_form_squads()
	Sounds.ready_all()
	_world_hit = player.match_hit
	player.match_hit = _on_player_hit
	world.props.hurt = _on_player_hit
	Net.message.connect(_on_net_message)


func _form_squads() -> void:
	for i in Patrol.ROUTES.size():
		var squad := Patrol.new()
		squad.setup(i, dice)
		squads.append(squad)
	for i in CREWS:
		squads.append(Crew.new(squads.size()))


## A crew that nobody has any use for just now, or null.
## One that nobody has sent out, or the one with that number if it is only waiting to be told.
func spare_crew(number := -1) -> Crew:
	if number >= 0 and number < squads.size() and squads[number] is Crew and squads[number].plan == null:
		return squads[number]
	for squad in squads:
		if squad is Crew and not squad.busy:
			return squad
	return null


func _exit_tree() -> void:
	if Net.message.is_connected(_on_net_message):
		Net.message.disconnect(_on_net_message)


## Whether this game walks the squads itself. In any other, only those nearby are where they seem.
func leads() -> bool:
	return _leads


# Places. Squads think in world metres; bodies are where the scene has them.

func flat(at: Vector3) -> Vector2:
	var local: Vector3 = zone.to_local(at)
	return Vector2(local.x, local.z)


func shared(at: Vector3) -> Vector3:
	return zone.to_local(at)


func scene_of(at: Vector3) -> Vector3:
	return zone.to_global(at)


func stand(at: Vector2) -> Vector3:
	return zone.to_global(Vector3(at.x, zone.height_at(at.x, at.y), at.y))


func is_solid(at: Vector3) -> bool:
	var local: Vector3 = zone.to_local(at)
	return zone.is_solid(local.x, local.z)


func in_camp(at: Vector3) -> bool:
	return zone.in_camp(at)


func gap_to_player(at: Vector3) -> float:
	return at.distance_to(player.global_position)


## The world's floating origin moved.
func shift_world(by: Vector3) -> void:
	for raider in raiders:
		raider.shift(by)
	for pack in packs:
		pack.global_position += by


# Who there is to fight

func is_threat(body: Variant) -> bool:
	if not is_instance_valid(body) or not body is Node3D or not body.is_inside_tree():
		return false
	if body is Zombie:
		return not body.dead and not body.asleep
	return world._standing(body) and not zone.in_camp(body.global_position)


## Everybody who is up and about and near enough to matter to some squad.
func threats() -> Array[Node3D]:
	var now := WorldStimuli.now()
	if now - _threats_at < 0.1 and now >= _threats_at:
		return _threats.filter(is_threat)
	_threats_at = now
	_threats.clear()
	var all: Array = world._bodies()
	all.append_array(get_tree().get_nodes_in_group("settlers"))
	all.append_array(world._zombies.values())
	all.append_array(get_tree().get_nodes_in_group(&"recon_drones"))
	for body: Variant in all:
		if is_threat(body) and _gap_to_raiders(body.global_position) < (Npc.INFECTED_SIGHT * 1.7 if body is Zombie else 90.0):
			_threats.append(body)
	return _threats.duplicate()


func _gap_to_raiders(at: Vector3) -> float:
	var gap := INF
	for raider in raiders:
		if not raider.dead:
			gap = minf(gap, raider.global_position.distance_to(at))
	return gap


func carries_light(body: Node3D) -> bool:
	for lamp: WorldStimuli.Beam in WorldStimuli._beams.values():
		if WorldStimuli.now() - lamp.seen_at <= WorldStimuli.BEAM_STALE and lamp.origin.distance_to(body.global_position) < 2.6:
			return true
	return false


## Under somebody's lamp, or by a flare or a fire.
func lit(at: Vector3) -> bool:
	if WorldStimuli.beam_on(at) != null:
		return true
	for flare: WorldStimuli.Stimulus in WorldStimuli._lures.values():
		if flare.until > WorldStimuli.now() and flare.position.distance_to(at) < 14.0:
			return true
	return false


func _living(squad: Patrol) -> bool:
	return not squad.members.is_empty()


# Running them

func _physics_process(delta: float) -> void:
	raiders = raiders.filter(func(one: Variant) -> bool: return is_instance_valid(one) and not one.is_queued_for_deletion())
	packs = packs.filter(func(one: Variant) -> bool: return is_instance_valid(one) and not one.gone)
	if Net.using_dedicated != _in_shared:
		_in_shared = Net.using_dedicated
		_clear()
	var lead: bool = world.is_keeper and not _in_shared
	if lead != _leads:
		_leads = lead
		if _leads:
			_take_over()
		else:
			for raider in raiders:
				if not raider.dead:
					raider.set_replica(true)
			for squad in squads:
				squad.members.clear()
				squad.fallen.clear()
			_news = {"b": [], "s": [], "d": []}
	if not _leads:
		_send_hits(delta)
		_pace_clock -= delta
		if _pace_clock <= 0.0:
			_pace_clock = 0.25
			_hook_vehicles()
		_heard_from += delta
		if _heard_from > LOST_AFTER * 4.0:
			_clear()
		return
	_run(delta)


func _run(delta: float) -> void:
	for squad in squads:
		if _living(squad):
			squad.tick(delta)
			squad.tactics.tick(delta, squad)
	_pace_clock -= delta
	if _pace_clock <= 0.0:
		_pace_clock = 0.25
		_tick_squads(0.25)
	_send_clock -= delta
	if _send_clock <= 0.0 and _has_peers():
		_send_clock = SEND_EVERY
		_send()


## Whether there is anybody to tell of it.
func _has_peers() -> bool:
	return not Net.peers.is_empty()


func _clear() -> void:
	for raider in raiders:
		raider.queue_free()
	raiders.clear()
	for squad in squads:
		squad.members.clear()
		squad.fallen.clear()
		if squad is Crew:
			squad.leave()


func _tick_squads(step: float) -> void:
	_hook_vehicles()
	var dark: bool = zone.atmosphere.get_light_trigger_factor() > Places.LAMPS_AT if zone.get("atmosphere") else false
	var born := false
	for squad in squads:
		if _living(squad):
			var lead: Node3D = squad.leader()
			squad.spot = flat(lead.global_position)
			for raider: Npc in squad.members:
				raider.set_lamp(dark, squad.members.find(raider) < 2)
			if squad is Crew and squad.plan:
				continue
			_listen(squad)
			var far := true
			for raider: Npc in squad.members:
				far = far and _gap_to_bodies(raider.global_position) > SLEEP
			if far:
				_put_away(squad)
			continue
		if squad is Crew and squad.busy and squad.plan == null:
			squad.leave()  # The last of those who were left behind.
		if squad is Crew:
			continue
		if squad.roles.is_empty():
			squad.rest -= step
			if squad.rest <= 0.0:
				squad.leg = 0 if dice.randf() < 0.5 else squad.points.size() - 1
				squad.spot = squad.goal()
				squad.muster(dice)
			continue
		squad.stroll(step)
		if born:
			continue
		var at := stand(squad.spot)
		var gap := _gap_to_bodies(at)
		if gap < WAKE and gap > TOO_NEAR and is_solid(at) and not zone.in_camp(at):
			born = true
			bring(squad)


func _gap_to_bodies(at: Vector3) -> float:
	var gap := INF
	for body: Node3D in world._bodies():
		gap = minf(gap, body.global_position.distance_to(at))
	return gap


## Puts a squad in the scene where it is on its route.
func bring(squad: Patrol) -> void:
	squad.note_stops(_finds())
	var ahead := (squad.goal() - squad.spot).normalized()
	if ahead.length() < 0.5:
		ahead = Vector2(0, 1)
	for i in squad.roles.size():
		var place := squad.spot - ahead * 2.1 * i + ahead.orthogonal() * (1.4 if i % 2 else -1.4) * signf(i)
		var at := _floor(stand(place))
		enlist(squad, squad.roles[i], squad.numbers[i], at, atan2(-ahead.x, -ahead.y))


## One more for a squad, in the scene.
func enlist(squad: Patrol, role: int, number: int, at: Vector3, yaw: float) -> Npc:
	_serial += 1
	var raider := _make(_serial * squads.size() + squad.index, role, number, at, yaw, false)
	squad.members.append(raider)
	return raider


func _finds() -> Array[Vector2]:
	var found: Array[Vector2] = []
	if world.wrecks:
		for wreck: Dictionary in world.wrecks.wrecks:
			found.append(Vector2(wreck["spot"].x, wreck["spot"].z))
	if world.loot:
		for crate: Node3D in world.loot.crates:
			found.append(Vector2(crate.spot.x, crate.spot.z))
	return found


func _floor(at: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.5, at + Vector3.DOWN * 3.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return (hit["position"] if not hit.is_empty() else at) + Vector3.UP * 0.04


func _make(id: int, role: int, number: int, at: Vector3, yaw: float, mirror: bool) -> Npc:
	var raider := Npc.new()
	raider.setup(self, squads[posmod(id, squads.size())], id, role, number)
	raider.replica = mirror
	raider.bare = _bare
	raider.rotation.y = yaw
	add_child(raider)
	raider.global_position = at
	raider.target_position = at
	raiders.append(raider)
	return raider


func _put_away(squad: Patrol) -> void:
	for raider: Variant in squad.members + squad.fallen:
		if not is_instance_valid(raider):
			continue
		raider.remove_from_group("zombies")
		raiders.erase(raider)
		raider.queue_free()
	squad.members.clear()
	squad.fallen.clear()
	squad.calm()


## The game that ran them is gone: carry on with those on screen.
func _take_over() -> void:
	for squad in squads:
		squad.members.clear()
		squad.fallen.clear()
		squad.calm()
	for raider in raiders:
		if raider.dead:
			continue
		_serial = maxi(_serial, raider.raider_id / squads.size())
		raider.set_replica(false)
		if raider.can_be_helped():
			raider.put_down()
			raider.wounds.fell = true
			raider.squad.fallen.append(raider)
		elif raider.unarmed:
			raider.routed = true
		elif raider.state == Npc.State.UP:
			raider.squad.members.append(raider)
	for squad in squads:
		if _living(squad):
			if squad is Crew and squad.plan:
				continue
			squad.roles.assign(squad.members.map(func(one: Npc) -> int: return one.role))
			squad.numbers.assign(squad.members.map(func(one: Npc) -> int: return one.number))
			squad.spot = flat(squad.leader().global_position)
			if squad is Crew:
				# Their truck may have gone without them. If not, base_siege.gd still claims them.
				squad.busy = true
				if player:
					squad.way_home = squad.spot + flat(player.global_position).direction_to(squad.spot) * 260.0
				continue
			var best := INF
			for i in squad.points.size():
				if squad.points[i].distance_to(squad.spot) < best:
					best = squad.points[i].distance_to(squad.spot)
					squad.leg = i


# What they hear and see from afar

func _listen(squad: Patrol) -> void:
	if squad.mood == Patrol.Mood.FIGHT:
		return
	var ear: Vector3 = squad.leader().global_position + Vector3.UP * 1.5
	var own: Dictionary[int, bool] = {}
	for raider: Npc in squad.members:
		own[raider.get_instance_id()] = true
	var now := WorldStimuli.now()
	var rows: Array[WorldStimuli.Stimulus] = []
	for what: WorldStimuli.Stimulus in WorldStimuli._sounds + WorldStimuli._lures.values():
		if what.until > now and not own.has(what.source) and what.position.distance_to(ear) <= WorldStimuli.reach_of(what):
			rows.append(what)
	rows.sort_custom(func(a: WorldStimuli.Stimulus, b: WorldStimuli.Stimulus) -> bool: return a.priority > b.priority)
	for what in rows:
		if _tell(squad, what.source if what.source else hash(what.position.snapped(Vector3.ONE * 8.0)), what.kind, what.position):
			return
	# Headlights and torches that shine on any of them.
	for id: int in WorldStimuli._beams:
		var lamp: WorldStimuli.Beam = WorldStimuli._beams[id]
		if own.has(id) or now - lamp.seen_at > WorldStimuli.BEAM_STALE:
			continue
		for raider: Npc in squad.members:
			var out := raider.aim_center() - lamp.origin
			if out.length() > lamp.reach or out.dot(lamp.forward) < out.length() * lamp.angle_cos:
				continue
			var query := PhysicsRayQueryParameters3D.create(lamp.origin, raider.aim_center(), 1, lamp.exclude)
			if get_world_3d().direct_space_state.intersect_ray(query).is_empty():
				_tell(squad, id, BEAM_KIND, lamp.origin)
				break


func _tell(squad: Patrol, source: int, kind: int, at: Vector3) -> bool:
	var was := squad.mood
	var before := squad.focus
	if not squad.hear(source, kind, flat(at)):
		return false
	# A new noise does not call them off a more pressing one, only onto it.
	if was == Patrol.Mood.ALERT and int(WorldStimuli.PRIORITY[kind]) < int(WorldStimuli.PRIORITY.get(squad.get_meta(&"kind", 0), 0)):
		squad.focus = before
		return false
	squad.set_meta(&"kind", kind)
	squad.search = clampf(8.0 + squad.spot.distance_to(flat(at)) / 3.0, Patrol.SEARCH_FOR, 34.0)
	return true


## Somebody's beacon on the shortwave, heard once in every `span` seconds. Squads far away turn
## towards it on their routes. One that is here goes to look.
func hear_broadcast(source: int, at: Vector3, reach: float, span: float) -> void:
	if not _leads:
		return
	for squad in squads:
		var gap := squad.spot.distance_to(flat(at))
		if gap > reach or squad.roles.is_empty() or squad is Crew:
			continue
		squad.intrigue(flat(at), span * lerpf(1.0 / 20.0, 1.0 / 70.0, gap / reach))
		if _living(squad) and squad.mood != Patrol.Mood.FIGHT and squad.curiosity >= Patrol.NOSY:
			_tell(squad, source, WorldStimuli.Kind.RADIO, at)


# Those who are out of it

## What one who gave up puts down before them, once.
func lay_pack(raider: Npc) -> void:
	if not raider.gave_pack:
		raider.gave_pack = true
		leave_pack(raider)


## Nobody came for them.
func bled_out(raider: Npc) -> void:
	raider.die()
	var by: Node3D = raider.wounds.last_by if is_instance_valid(raider.wounds.last_by) else null
	_on_down(raider, by, raider.wounds.last_zone)


## Gone, and not to be seen again.
func slip_away(raider: Npc) -> void:
	raider.squad.drop(raider)
	raider.remove_from_group("zombies")
	raiders.erase(raider)
	raider.queue_free()


## Somebody to give up to.
func person_near(raider: Npc, reach: float) -> bool:
	for body: Node3D in world._bodies():
		if is_threat(body) and body.global_position.distance_to(raider.global_position) < reach:
			return raider.can_see(body)
	return false


func is_quiet(body: Node3D) -> bool:
	return WeaponBuild.suppressed(player.weapon) if body == player and player else body.get_meta(&"quiet_gun", false) == true


# Shots

## One round on its way: it stops at whoever or whatever comes first. Returns where.
func trace(raider: Npc, from: Vector3, way: Vector3, reach: float) -> Vector3:
	var to := from + way * reach
	var skip: Array[RID] = [raider.get_rid()]
	var foes := threats().filter(func(body: Node3D) -> bool: return not body.is_in_group(&"recon_drones"))  # That one the ray itself meets.
	# People are asked about below, by how wide they are and not by the capsule they walk in.
	for body in foes:
		if body is CollisionObject3D:
			skip.append((body as CollisionObject3D).get_rid())
	var panes := skip.size()
	var wall := {}
	for attempt in 4:
		var query := PhysicsRayQueryParameters3D.create(from, to, 1, skip)
		wall = get_world_3d().direct_space_state.intersect_ray(query)
		if wall.is_empty() or not (wall["collider"] as Node).is_in_group("glass_panes"):
			break
		skip.append(wall["rid"])
	var stop: Vector3 = wall["position"] if not wall.is_empty() else to
	var met: Node3D = null
	var best := from.distance_to(stop)
	for body in foes:
		var tall := 1.1 if Npc.is_low(body) or body.get("crawling") == true else 1.62
		var near := Geometry3D.get_closest_points_between_segments(from, stop, body.global_position + Vector3.UP * minf(0.3, tall * 0.3), body.global_position + Vector3.UP * tall)
		if near[0].distance_to(near[1]) < (0.33 if body is Zombie else 0.29) and from.distance_to(near[0]) < best:
			best = from.distance_to(near[0])
			met = body
	var end := from + way * best
	# Panes in between break, now that it is known how far the round got.
	for rid in skip.slice(panes):
		var pane: Object = instance_from_id(PhysicsServer3D.body_get_object_instance_id(rid))
		if is_instance_valid(pane) and pane.has_method("strike"):
			pane.strike(from + way * minf(best, from.distance_to(pane.global_position)), way, 1.0, &"shot")
	var row: Dictionary = raider.trait_row
	var share := lerpf(1.0, 0.45, smoothstep(FALLOFF, 1.0, best / float(row["reach"])))
	if met is Zombie:
		hurt_infected(met, float(row["infected"]) * share, raider)
	elif met:
		hurt_person(met, float(row["person"]) * share, raider.global_position)
	elif not wall.is_empty():
		_struck(wall, end, way, float(row["infected"]))
	return end


## Somebody has fired. Whoever a round passes close by keeps their head down.
func rounds_past(by: Node3D, from: Vector3, ends: Array) -> void:
	if not _leads or raiders.is_empty():
		return
	var quiet := is_quiet(by)
	for raider in raiders:
		if not raider.is_up() or raider.global_position.distance_to(from) > 140.0:
			continue
		var chest := raider.aim_center()
		var best := Npc.Nerve.CLOSE
		for end: Vector3 in ends.slice(0, 4):
			best = minf(best, Geometry3D.get_closest_point_to_segment(chest, from, end).distance_to(chest))
		if best < Npc.Nerve.CLOSE:
			raider.round_passed(1.0 - 0.5 * best / Npc.Nerve.CLOSE, by, quiet)


## The same, as another player's game tells it. Nothing in it is taken on trust.
func rounds_said(by: Node3D, data: Dictionary) -> void:
	if not _leads or raiders.is_empty() or not _numbers(data.get("from"), 3):
		return
	by.set_meta(&"quiet_gun", data.get("q", 0) == 1)
	var from := by.global_position + Vector3.UP * 1.4  # Where they are known to be.
	var ends: Array = []
	for end: Variant in _list(data, "ends", 4):
		if _numbers(end, 3):
			ends.append(scene_of(Vector3(end[0], end[1], end[2])))
	rounds_past(by, from, ends)


## What a round does to a thing that it hits.
func _struck(wall: Dictionary, end: Vector3, way: Vector3, amount: float) -> void:
	var thing: Node = wall["collider"]
	if thing.is_in_group("breakable") and thing.has_method("strike") and thing is not BasePart:
		thing.strike(end, way, amount, &"shot")
	elif thing.has_method("shot_hit"):
		thing.shot_hit(amount)
	if gap_to_player(end) < 60.0:
		FX.impact(world, end, wall["normal"], thing, way)


## Heard by everything around, as a player's shot would be.
func raider_fired(raider: Npc, ends: Array) -> void:
	world._hear_shot(raider, false)
	if _has_peers():
		_news["s"].append([raider.raider_id, ends.map(func(end: Vector3) -> Array: return _packed(end))])


func _packed(at: Vector3) -> Array:
	var local := shared(at)
	return [snappedf(local.x, 0.01), snappedf(local.y, 0.01), snappedf(local.z, 0.01)]


func told_bark(raider: Npc, bark: int, which: int) -> void:
	if _has_peers():
		_news["b"].append([raider.raider_id, bark, which])


func hurt_person(body: Node3D, amount: float, from: Vector3) -> void:
	if body == player:
		player.note_attacker(from)
		player.take_damage(amount)
		return
	if body.has_method("take_bite"):
		body.take_bite(amount, from)
		return
	for id: int in world.remotes:
		if world.remotes[id] == body:
			Net.send_to(id, {"t": "ow_raid_bite", "d": snappedf(amount, 0.1), "p": _packed(from)})


## The same steps as the world's own `_land_hit`, but no player gets the credit.
func hurt_infected(zombie: Zombie, amount: float, by: Npc) -> bool:
	var id: int = zombie.arena_id
	if zombie.dead or world._zombies.get(id) != zombie:
		return false
	zombie.hit_from = by.global_position
	zombie.hit_by = by._weapon
	_after[id] = by
	zombie.provoke(by)
	if not zombie.take_hit(minf(amount, MAX_HIT), Zombie.Zone.BODY):
		return true
	_after.erase(id)
	world._zombies.erase(id)
	var pack := int(zombie.get_meta("pack"))
	world._packs[pack]["left"] -= 1
	world._note_hotspot_clear(pack)
	if _has_peers():
		world._deaths.append([id, 0, Zombie.Zone.BODY, zombie.death_word()])
		world._send_clock = minf(world._send_clock, 0.03)
	return true


# The infected

## The world has just told every infected whom it is after. Those with a raider nearer go for the
## raider instead. One that was called to somebody goes where it was called.
## Raiders are prey like anybody else, once an infected has noticed them.
func prey() -> Array[Node3D]:
	var up: Array[Node3D] = []
	for raider in raiders:
		if not raider.dead and not raider.replica:
			up.append(raider)
	return up


func retarget(zombies: Dictionary) -> void:
	for id: int in zombies:
		var zombie: Zombie = zombies[id]
		if zombie.arena_attack.is_valid() and zombie.arena_attack.get_object() != self:
			zombie.arena_attack = _on_bite
		if zombie.dead:
			continue
		if zombie._goes_by_wits() or zombie.is_called() and not zombie.called_to is Npc:
			_after.erase(id)
			continue
		var best: Npc = null
		var best_gap := GRABS
		for raider in raiders:
			if raider.dead or raider.replica:
				continue
			var gap := raider.global_position.distance_to(zombie.global_position)
			if zombie.is_called() and zombie.called_to == raider:
				gap = 0.0
			elif _after.get(id) == raider:
				gap *= 0.8
			if gap < best_gap:
				best_gap = gap
				best = raider
		if best and (zombie.player == null or best_gap < zombie.player.global_position.distance_to(zombie.global_position)):
			zombie.player = best
			_after[id] = best
		else:
			_after.erase(id)
	for id: int in _after.keys():
		if not zombies.has(id):
			_after.erase(id)


## A raider leaves the scene. Infected, and the bodies of infected, still know whom they were after.
func forget(raider: Npc) -> void:
	if not is_instance_valid(world) or not world.is_inside_tree():
		return
	for body: Node in world.get_children():
		if body is Zombie and body.player == raider:
			body.player = null


func _on_bite(target: Node3D, damage: float) -> void:
	if not target is Npc:
		world._on_zombie_attack(target, damage)
		return
	var raider: Npc = target
	if raider.dead or raider.replica:
		return
	var biter: Node3D = null
	var best := 3.5
	for zombie: Zombie in world._zombies.values():
		var gap := zombie.global_position.distance_to(raider.hit_from)
		if zombie.player == raider and gap < best:
			best = gap
			biter = zombie
	if not _bare:
		FX.blood(world, raider.aim_center(), (raider.global_position - raider.hit_from).normalized(), 5)
	hurt_raider(raider, damage * BITE, 0, biter)


# Raiders being hurt

## Where all of this player's shots, blows, blasts and fires come through.
func _on_player_hit(node: Node, amount: float, zone_hit: int) -> bool:
	if not node is Npc:
		return bool(_world_hit.call(node, amount, zone_hit))
	var raider: Npc = node
	if player.dying or raider.dead or not is_finite(amount) or amount <= 0.0:
		return false
	if zone_hit == Zombie.Zone.HEAD:
		WorldSfx.headshot_tick()
	if raider.replica:
		_owe(raider, amount, zone_hit, AmmoTypes.code(player._round_kind) * 2 + int(raider.struck_arm))
		raider.hit_from = player.global_position
		raider.show_hit(zone_hit)
		return true
	hurt_raider(raider, amount, zone_hit, player, player._round_kind)
	return true


## `said` is the round, and whether it met an arm.
func _owe(raider: Npc, amount: float, zone_hit: int, said := 0) -> void:
	var key := [raider.raider_id, zone_hit, said]
	_hits[key] = minf(float(_hits.get(key, 0.0)) + amount, MAX_HIT)


## A gun on a mast in somebody's base. It has no name to be angry with.
func gun_hit(raider: Npc, amount: float) -> void:
	if raider.replica:
		_owe(raider, amount, Zombie.Zone.BODY)
	else:
		hurt_raider(raider, amount, Zombie.Zone.BODY)


## `by` is whoever did it, if anybody did. True if it was the end of them.
func hurt_raider(raider: Npc, amount: float, zone_hit: int, by: Node3D = null, round := "") -> bool:
	if raider.dead or raider.replica:
		return false
	if by:
		raider.wounds.last_by = by
		raider.wounds.last_zone = zone_hit
	if by and zone_hit != Zombie.Zone.BLAST:
		raider.hit_from = by.global_position
	if raider.take_hit(minf(amount, MAX_HIT), zone_hit, round, by is Zombie):
		_on_down(raider, by, zone_hit)
		return true
	if by:
		raider.hurt_by(by)
	return false


func _on_down(raider: Npc, by: Node3D, zone_hit: int) -> void:
	var squad := raider.squad
	squad.drop(raider)
	if squad.members.is_empty():
		if squad.fallen.is_empty():
			squad.roles.clear()
			squad.calm()
	else:
		if by and is_threat(by) and not (is_quiet(by) and squad.mood != Patrol.Mood.FIGHT):
			squad.spotted(by, flat(by.global_position), by is Zombie)
		elif by and is_threat(by):
			squad.startled(squad.leader(), by.global_position)
		squad.say(Sounds.Bark.MAN_DOWN)
	lay_pack(raider)
	var who := _who(by)
	if by and by == player:
		_credit(zone_hit)
	if _has_peers():
		_news["d"].append([raider.raider_id, who, zone_hit])


## Which player somebody is, or 0.
func _who(by: Node3D) -> int:
	if by == player:
		return Net.local_id
	for id: int in world.remotes:
		if world.remotes[id] == by:
			return id
	return 0


func _credit(zone_hit: int) -> void:
	player.kills += 1
	Career.note_kill(player.weapon, zone_hit == Zombie.Zone.HEAD)
	player.confirm_kill.call_deferred()


# What they leave

func leave_pack(raider: Npc) -> Loot:
	var pack := Loot.new()
	pack.setup(raider.role, raider.number, dice)
	add_child(pack)
	# Beside the body, where it can be seen.
	var side := raider.global_basis.x * 0.75
	var query := PhysicsRayQueryParameters3D.create(raider.global_position + Vector3.UP * 0.9, raider.global_position + Vector3.UP * 0.9 + side * 1.3, 1)
	if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		side = Vector3.ZERO
	pack.global_position = _floor(raider.global_position + side) - Vector3.UP * 0.03
	packs.append(pack)
	return pack


func pack_near() -> Loot:
	var look := Aim.new(player)
	for pack: Variant in packs:
		if is_instance_valid(pack) and not pack.gone:
			look.place(pack, pack.global_position + Vector3.UP * 0.12, 0.26, Aim.REACH, pack)
	return look.take()


## Called by the world after everything else that wants the key.
func tick(free: bool, key: String, pressed: bool) -> void:
	var pack := pack_near() if free else null
	hud.offer(key if pack else "", "Search Raider Pack")
	if pack and pressed:
		take(pack)


func offered() -> String:
	return hud.offered()


## The pack bursts open, and what was in it lies about.
func take(pack: Loot) -> Dictionary:
	var found := pack.search()
	if found.is_empty():
		return found
	if player and player.has_method("act"):
		player.act("loot")
	var at := pack.global_position
	Sounds.play("search", at)
	var rows := [["swap", found["swap"], "army"], ["scrap", found["scrap"]]]
	for what: String in ["ammo", "medkit"]:
		if found[what]:
			rows.append([what, 1])
	if not found["rounds"].is_empty():
		rows.append(found["rounds"])
	if found["gadget"] != "":
		rows.append([found["gadget"], 1])
	Spill.burst(world, at + Vector3.UP * 0.25, rows, "Raiders")
	return found


# On the map: only where a shot was just fired, not where the shooter has gone since.

static func marks(host: Node) -> Array:
	var made: Array = []
	var here := host.get_node_or_null("Raiders") if host else null
	if here == null:
		return made
	for raider: Variant in here.raiders:
		if is_instance_valid(raider) and not raider.dead and raider.fired_for > 0.0 and here.gap_to_player(raider.fired_from) < SHOWN_WITHIN:
			made.append({"at": raider.fired_from, "kind": "hostile", "tint": TINT})
	return made


# Vehicles

func _hook_vehicles() -> void:
	for id: String in world.buggies:
		var buggy: Node3D = world.buggies[id]
		if _hooked.has(buggy.get_instance_id()):
			continue
		_hooked[buggy.get_instance_id()] = true
		var before: Callable = buggy.hunt
		buggy.hunt = func() -> Array:
			var found: Array = before.call() if before.is_valid() else []
			return found + raiders.filter(func(one: Variant) -> bool: return is_instance_valid(one) and not one.dead)
		buggy.bumped.connect(_on_bumped.bind(buggy, id))


func _on_bumped(body: Node3D, speed: float, buggy: Node3D, id: String) -> void:
	if not body is Npc or body.dead or Time.get_ticks_msec() < int(_road_hit.get(body.raider_id, 0)):
		return
	_road_hit[body.raider_id] = Time.get_ticks_msec() + Highway.ROAD_COOLDOWN_MS
	var blow := Highway.roadkill(speed, 0, Highway.class_of(id))
	var amount: float = float(blow["damage"]) * (float(buggy.ram_power) if buggy.get("ram_power") != null else 1.0)
	if amount <= 0.0:
		return
	# These are measured against infected, who fall sooner than a raider in a vest.
	amount *= 2.0
	WorldSfx.play_impact("flesh", body.global_position)
	body.hit_from = buggy.global_position
	if not body.replica:
		body.velocity += (body.global_position - buggy.global_position).slide(Vector3.UP).normalized() * float(blow["knock"])
	if _on_player_hit(body, amount, Zombie.Zone.BLAST):
		player._mark_hit(Zombie.Zone.BODY, amount, body.global_position + Vector3.UP * 1.2, body)


# The net. Whoever runs the infected says where the raiders are and what they do.

func _send() -> void:
	Net.send(pack_state())


func pack_state() -> Dictionary:
	return {"t": "ow_raid", "r": pack_rows()}.merged(take_news())


func pack_rows() -> Array:
	return raiders.filter(func(raider: Npc) -> bool: return not raider.dead).map(func(raider: Npc) -> Array: return raider.pack())


func take_news() -> Dictionary:
	var news := {}
	for part: String in _news:
		if not (_news[part] as Array).is_empty():
			news[part] = _news[part]
	_news = {"b": [], "s": [], "d": []}
	return news


func _send_hits(delta: float) -> void:
	_send_clock -= delta
	if _send_clock > 0.0 or _hits.is_empty():
		return
	_send_clock = SEND_EVERY
	var rows: Array = []
	for key: Array in _hits:
		rows.append([key[0], snappedf(_hits[key], 0.01), key[1], key[2]])
	_hits.clear()
	Net.send_to(world._keeper, {"t": "ow_raid_hit", "h": rows})


func _on_net_message(from: int, data: Dictionary) -> void:
	if Net.using_dedicated:
		# The server has nobody else pass this on.
		if data.get("t") == "ow_raid" and from == 0:
			accept(data)
		return
	match String(data.get("t", "")):
		"ow_raid":
			if not world.is_keeper and from == world._keeper:
				accept(data)
		"ow_raid_hit":
			if world.is_keeper:
				_accept_hits(from, data.get("h"))
		"ow_raid_bite":
			var amount: Variant = data.get("d")
			if from == world._keeper and not world.is_keeper and typeof(amount) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(amount)) and _numbers(data.get("p"), 3):
				var at: Array = data["p"]
				player.note_attacker(scene_of(Vector3(at[0], at[1], at[2])))
				player.take_damage(clampf(float(amount), 0.0, MAX_HIT))


func _accept_hits(from: int, rows: Variant) -> void:
	if world.remotes.has(from) and not world.remotes[from].is_down():
		land_hits(from, rows, world.remotes[from])


## What the game of a player says to have hit. Nobody hits as often as all that.
func land_hits(from: int, rows: Variant, by: Node3D) -> void:
	if typeof(rows) != TYPE_ARRAY:
		return
	var now := Time.get_ticks_msec()
	var window: Array = _asked.get(from, [now, 0])
	if now - int(window[0]) > 1000:
		window = [now, 0]
	for row: Variant in rows:
		if int(window[1]) >= 60:
			break
		if not (_numbers(row, 3) or _numbers(row, 4)) or int(row[2]) < 0 or int(row[2]) > Zombie.Zone.HELMET:
			continue
		window[1] += 1
		var raider := _find(int(row[0]))
		if raider and float(row[1]) > 0.0:
			var said := clampi(int(row[3]), 0, 99) if row.size() > 3 else 0
			raider.struck_arm = said & 1 != 0
			hurt_raider(raider, float(row[1]), int(row[2]), by, AmmoTypes.in_code(said >> 1))
	_asked[from] = window


static func _numbers(row: Variant, many: int) -> bool:
	return row is Array and row.size() == many and row.all(func(part: Variant) -> bool: return typeof(part) in [TYPE_INT, TYPE_FLOAT] and is_finite(part))


func _find(id: int) -> Npc:
	for raider in raiders:
		if raider.raider_id == id and not raider.dead:
			return raider
	return null


## Everything the keeper said about them. Nothing in it is taken on trust.
func accept(data: Dictionary) -> void:
	_heard_from = 0.0
	for row: Variant in _list(data, "s", 40):
		if typeof(row) != TYPE_ARRAY or row.size() != 2 or typeof(row[0]) not in [TYPE_INT, TYPE_FLOAT] or typeof(row[1]) != TYPE_ARRAY:
			continue
		var raider := _find(int(row[0]))
		var ends: Array = []
		for end: Variant in (row[1] as Array).slice(0, Npc.PELLETS):
			if _numbers(end, 3):
				ends.append(scene_of(Vector3(end[0], end[1], end[2])))
		if raider and not ends.is_empty():
			raider.show_shot(ends)
	for row: Variant in _list(data, "b", 12):
		if not _numbers(row, 3) or not Sounds.LINES.has(int(row[1])):
			continue
		var raider := _find(int(row[0]))
		if raider:
			raider.speak(int(row[1]), int(row[2]), false)
	for row: Variant in _list(data, "d", 16):
		if not _numbers(row, 3):
			continue
		var raider := _find(int(row[0]))
		if raider:
			raider.die()
			lay_pack(raider)
			if int(row[1]) == Net.local_id:
				_credit(int(row[2]))
	if not data.has("r"):
		return  # The server sends what happens apart from where they are.
	var now := Time.get_ticks_msec()
	for row: Variant in _list(data, "r", MOST_TOLD):
		if not _numbers(row, 10) or int(row[1]) not in Npc.TRAITS or int(row[0]) < 0:
			continue
		var id := int(row[0])
		var raider := _find(id)
		if raider == null:
			raider = _make(id, int(row[1]), int(row[2]), scene_of(Vector3(row[3], row[4], row[5])), row[6], true)
		raider.told_at = now
		raider.accept(row)
	for raider in raiders:
		if not raider.dead and now - raider.told_at > GONE_AFTER:
			raider.remove_from_group("zombies")
			raider.queue_free()


static func _list(data: Dictionary, key: String, most: int) -> Array:
	var rows: Variant = data.get(key, [])
	return (rows as Array).slice(0, most) if typeof(rows) == TYPE_ARRAY else []
