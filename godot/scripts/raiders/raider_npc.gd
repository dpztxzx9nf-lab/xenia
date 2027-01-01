extends CharacterBody3D
## One raider: a person of ordinary height with a gun, who can be shot, bitten and outrun. It sees
## only what is in front of it and in the open, takes a moment to react, and its first rounds go
## wide. The manager owns the squad, the damage and the net; this is the body and its decisions.
##
## It is in the "zombies" group because that is where every weapon, fire, blast and tripwire looks
## for something to hit. "raiders" tells them apart.

const HitLean := preload("res://scripts/hit_lean.gd")
const Human := preload("res://scripts/mockup_human.gd")
const Audio := preload("res://scripts/gun_audio.gd")
const Shots := preload("res://scripts/visual_shot_fx.gd")
const FX := preload("res://scripts/combat_fx.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Meshes := preload("res://scripts/raiders/raider_mesh.gd")
const Patrol := preload("res://scripts/raiders/raider_patrol.gd")
const Crew := preload("res://scripts/raiders/raider_crew.gd")
const Sounds := preload("res://scripts/raiders/raider_sounds.gd")
const Way := preload("res://scripts/zombie_way.gd")
const Torch := preload("res://scripts/tactical_flashlight.gd")

const Role := Meshes.Role
const HEIGHT := 1.8
const GRAVITY := 18.0
const STEP := 0.42  # As high as they step without a jump.
const EYE := 1.58
const CROUCHED_EYE := 1.12
const THINK := 0.2
const SIGHT := 62.0
const NIGHT_SIGHT := 27.0
const FIELD := 0.26  # The cosine of half of what it sees at once.
const INFECTED_SIGHT := 26.0
const MEMORY := 3.5
const TURN := 6.5
const CLOSE_BITE := 6.5  # An infected this near has to be got away from.
const SWARM := 3
const SWARM_WITHIN := 9.0
const CORPSE_FOR := 32.0
const LAMP_REACH := 30.0
const LAMP_CONE := 19.0
const LAMP_ENERGY := 9.0
const LINE_FOR := 2.6
const LINE_RANGE := 55.0
const SPARE_FOR := 25.0  # Seconds that one who went down can still be talked to.

## `health` and `body` are in the units of the player's guns: an M4 round is 0.95. `person` is
## what one round takes from someone with 100 health, `infected` from a walker with 3.
## `spread` is in radians once it is settled. `react` is the seconds before the first burst.
const TRAITS := {
	Role.SCOUT: {"title": "Scout", "health": 5.0, "guns": ["mpx", "mp5", "rattler"], "person": 3.6, "infected": 0.42, "spread": 0.034,
		"burst": [3, 5], "gap": [0.75, 1.25], "react": [0.55, 0.85], "near": 11.0, "far": 21.0, "walk": 2.7, "run": 5.1, "reach": 42.0},
	Role.RIFLEMAN: {"title": "Rifleman", "health": 6.5, "guns": ["ak", "m4"], "person": 5.6, "infected": 0.85, "spread": 0.024,
		"burst": [2, 4], "gap": [0.95, 1.6], "react": [0.65, 0.95], "near": 16.0, "far": 32.0, "walk": 2.3, "run": 4.6, "reach": 64.0},
	Role.BREACHER: {"title": "Breacher", "health": 11.0, "guns": ["mossberg", "mac1014"], "person": 4.4, "infected": 0.5, "spread": 0.062,
		"burst": [1, 1], "gap": [1.05, 1.5], "react": [0.6, 0.9], "near": 5.0, "far": 9.0, "walk": 2.4, "run": 4.2, "reach": 19.0},
}
const PELLETS := 7

var manager: Node3D
var squad: Patrol
var raider_id := 0
var role: int = Role.RIFLEMAN
var number := 0
var replica := false
var dead := false
var spare_left := 0.0  # Down, but able to be spared or bought.
var bare := false  # On the world server nobody sees or hears it, so there is only the body that is hit.
var told_at := 0  # When the game that runs it last spoke of it, in milliseconds.
var asleep := false  # Never. Whatever goes through the "zombies" group may ask.
var health := 6.5
var max_health := 6.5
var humanoid: Node3D
var hit_from := Vector3.ZERO
var _weapon := "ak"
var trait_row: Dictionary

# What it is after.
var target: Node3D
var target_seen := false
var seen_at := Vector3.INF
var bark_shown := -1
var shots := 0
var fired_for := 0.0  # Seconds left that a shot gives it away on the map.
var fired_from := Vector3.ZERO
var retreat_left := 0.0
var in_cover := false
var busy_hands := false  # On its knees over something, with the gun on its back.
var mark := Vector3.INF  # A thing in the scene to shoot at while there is nobody,
var mark_part := ""  # and what part of a base that is.

# What others are told, and what a replica is told.
var target_position := Vector3.ZERO
var target_yaw := 0.0
var crouched := false
var aiming := false
var lamp_on := false
var pitch := 0.0

var _gun: Dictionary
var _rounds := 0
var _reload_left := 0.0
var _reload_whole := 2.0  # They always fire it empty first.
var _think_in := 0.0
var _track := 0.0  # Seconds the target has been in plain view.
var _forget := 0.0
var _react := 0.6
var _shot_wait := 0.0
var _burst := 0
var _notice: Dictionary[int, float] = {}  # Someone's instance id -> how far it has made them out.
var _go := Vector3.INF
var _pace := 0.0
var _side := 1.0
var _side_left := 0.0
var _cover_wait := 0.0
var _peek := 0.0
var _peeking := true
var _detour := 0.0
var _feel_in := 0.0
var _turned := 0.0
var _stuck := 0.0
var _was_at := Vector3.ZERO
var _goal_was := Vector3.INF
var _least := INF  # Metres to where it is going, at best so far.
var _here_for := 0.0  # Seconds without getting any nearer.
var _lift := 0.0  # Metres that the body has yet to rise after a step up.
var _way: Way  # Round what it is stuck at.
var _hurt_wait := 0.0
var _lean := HitLean.new()
var _upright := Basis.IDENTITY
var _shaken := 0.0
var _look := Vector3.FORWARD
var _solid := false
var _solid_in := 0.0
var _dead_for := 0.0
var _swing := 0.0
var _hull: CollisionShape3D
var _lens: MeshInstance3D
var _lamp: SpotLight3D
var _throws := false  # Whether its lamp is one of those that light the ground.
var _audio: Node3D
var _shots: Shots
var _line: Label3D
var _line_left := 0.0


func setup(host: Node3D, team: Patrol, id: int, kind: int, look: int) -> void:
	manager = host
	squad = team
	raider_id = id
	role = kind
	number = look
	name = "Raider%d" % id
	trait_row = TRAITS[kind]
	health = trait_row["health"]
	max_health = health
	_weapon = trait_row["guns"][posmod(look, 2)]
	_gun = Weapons.spec(_weapon)
	_reload_whole = WeaponHandling.reload_seconds(_weapon, true)
	_rounds = int(_gun["mag"])
	_think_in = randf() * THINK
	_side = -1.0 if randf() < 0.5 else 1.0


func _ready() -> void:
	collision_layer = 0 if replica else 2
	collision_mask = 0 if replica else 1
	floor_snap_length = 0.4
	safe_margin = 0.012
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = HEIGHT
	_hull = CollisionShape3D.new()
	_hull.shape = capsule
	_hull.position.y = HEIGHT * 0.5
	add_child(_hull)
	add_to_group("zombies")
	add_to_group("raiders")
	_look = -global_basis.z
	target_position = global_position
	target_yaw = rotation.y
	if not bare:
		_dress()


func _dress() -> void:
	humanoid = Node3D.new()
	humanoid.set_script(Human)
	add_child(humanoid)
	humanoid.setup(true, true, "drift", Meshes.outfit(role, number)["skin"])
	_upright = humanoid.basis
	_lens = Meshes.dress(humanoid, role, number)
	humanoid.set_weapon(_weapon)
	_audio = Node3D.new()
	_audio.set_script(Audio)
	_audio.spatial = true
	_audio.spatial_movement = true
	_audio.position.y = 1.35
	add_child(_audio)
	humanoid.foot_contact.connect(func(left: bool) -> void:
		if not dead and _pace_now() > 0.55:
			_audio.play_footstep(left, _pace_now(), crouched, _pace_now() > 4.0))
	_shots = Shots.new()
	_shots.provider = func() -> Dictionary: return {} if dead else Shots.model_anchor(humanoid._rifle, _weapon)
	add_child(_shots)
	_lamp = SpotLight3D.new()
	_lamp.name = "Headlamp"
	_lamp.light_color = Torch.WARM
	_lamp.light_energy = LAMP_ENERGY
	_lamp.light_specular = 0.3
	_lamp.spot_range = LAMP_REACH
	_lamp.spot_angle = LAMP_CONE
	_lamp.spot_attenuation = 0.4
	_lamp.spot_angle_attenuation = 0.6
	_lamp.shadow_enabled = false
	_lamp.visible = false
	_lamp.position = Vector3(0, 1.70, -0.18)
	add_child(_lamp)
	_lamp.add_child(Torch.make_haze(0.03, 1.9, 6.0, 0.30))
	_line = Label3D.new()
	_line.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_line.fixed_size = true
	_line.pixel_size = 0.0008
	_line.font_size = 30
	_line.outline_size = 9
	_line.outline_modulate = Color(0.05, 0.07, 0.10, 0.85)
	_line.modulate = Color("FFE2C2")
	_line.position.y = 2.08
	_line.visible = false
	add_child(_line)


func _exit_tree() -> void:
	WorldStimuli.end_beam(get_instance_id())
	manager.raiders.erase(self)
	manager.forget(self)


func shift(by: Vector3) -> void:
	global_position += by
	force_update_transform()
	target_position += by
	hit_from += by
	seen_at += by
	fired_from += by
	_go += by
	mark += by
	if _way:
		_way.shift(by)
	_was_at += by
	_goal_was += by


# What others ask of it

func title() -> String:
	return trait_row["title"]


func is_down() -> bool:
	return dead


func has_target() -> bool:
	return not dead and is_instance_valid(target)


func is_firing_at(body: Node3D) -> bool:
	return target == body and _burst > 0


func aim_center() -> Vector3:
	return global_position + Vector3.UP * (0.85 if crouched else 1.18)


func head_position() -> Vector3:
	if humanoid == null:
		return eye() + Vector3.UP * 0.09
	var bones: Skeleton3D = humanoid._dst
	return bones.global_transform * bones.get_bone_global_pose(bones.find_bone("Head")).origin + Vector3.UP * 0.09


## The player's guns find the skin first; this only says which part that was.
func zone_on_ray(from: Vector3, dir: Vector3, _radius: float) -> int:
	var head := head_position() - from
	if (head - dir * head.dot(dir)).length() < 0.16:
		return Zombie.Zone.HEAD
	var middle := aim_center() - from
	var high := (from + dir * maxf(middle.dot(dir), 0.0)).y - global_position.y
	return Zombie.Zone.LEGS if high < 0.75 else Zombie.Zone.BODY


## Told by an infected just before it lands a blow.
func note_attacker(at: Vector3) -> void:
	hit_from = at


## Called by a howler, as it calls every infected around it.
func hear_howl(_by: Node3D) -> void:
	pass


func _pace_now() -> float:
	return get_real_velocity().slide(Vector3.UP).length() if not replica else _pace


# Being hurt

## Any part of the game may call this. The manager's `hurt_raider` also knows who did it.
func take_hit(amount: float, zone: int = 0) -> bool:
	if dead or not is_finite(amount) or amount <= 0.0:
		return false
	health = maxf(0.0, health - amount)
	_shaken = 1.1
	if health <= 0.0:
		die()
		return true
	show_hit(zone)
	return false


func show_hit(zone: int = 0) -> void:
	if not dead:
		var away := (global_position - hit_from).slide(Vector3.UP) if hit_from != Vector3.ZERO else global_basis.z
		_lean.strike(global_basis.inverse() * away, zone == Zombie.Zone.HEAD)
	# A steady stream of hits must not freeze it in one flinch after another.
	if _hurt_wait <= 0.0 and not dead:
		_hurt_wait = 1.3
		if humanoid:
			humanoid.react_hit()


func die() -> void:
	if dead:
		return
	dead = true
	health = 0.0
	target = null
	velocity = Vector3.ZERO
	remove_from_group("zombies")
	collision_layer = 0
	collision_mask = 0
	_hull.set_deferred("disabled", true)
	WorldStimuli.end_beam(get_instance_id())
	if humanoid == null:
		return
	_shots.clear()
	_line.visible = false
	set_lamp(false)
	_lean.clear()
	humanoid.basis = _upright
	humanoid.set_downed(true)
	Zombie.Wits.Meals.lay(global_position, Zombie.Wits.Meals.PERSON, self, _ends)
	WorldSfx.play_impact("flesh", global_position + Vector3.UP)


# Its head and its feet, wherever they came to lie.
func _ends() -> Array:
	var bones: Skeleton3D = humanoid._dst
	return ["Head", "foot_l"].map(func(bone: String) -> Vector3: return bones.global_transform * bones.get_bone_global_pose(bones.find_bone(bone)).origin)


## Down for good as a fighter, but not gone yet.
func give_up() -> void:
	if humanoid == null:
		return
	spare_left = SPARE_FOR
	_line.text = "Don't shoot. I'm done."
	_line.position.y = 0.85


func _tick_body(delta: float) -> void:
	_dead_for += delta
	if humanoid == null:
		if _dead_for > 2.0:
			queue_free()
		return
	spare_left = maxf(0.0, spare_left - delta)
	_line.visible = spare_left > 0.0 and manager.gap_to_player(global_position) < 18.0
	# Those who fall on a slope or off a ledge come to rest on the ground.
	if _dead_for < 2.0:
		var under := _ray(global_position + Vector3.UP * 0.5, global_position + Vector3.DOWN * 6.0)
		if not under.is_empty():
			global_position.y = move_toward(global_position.y, under["position"].y, 6.0 * delta)
	if _dead_for > CORPSE_FOR:
		humanoid.position.y -= delta * 0.4
		if _dead_for > CORPSE_FOR + 1.6:
			queue_free()


# Speaking

func speak(bark: int, which: int, tell := true) -> void:
	var lines: Array = Sounds.LINES[bark]
	bark_shown = bark
	if tell:
		manager.told_bark(self, bark, which)
	if humanoid == null:
		return
	_line.text = lines[posmod(which, lines.size())]
	_line_left = LINE_FOR
	# One line at a time over the whole squad, so they never lie across each other.
	for other: Node3D in manager.raiders:
		if other != self and other.squad == squad:
			other._line_left = 0.0
	Sounds.play(Sounds.voice_of(bark), global_position + Vector3.UP * 1.6)


func _tick_line(delta: float) -> void:
	if humanoid == null:
		return
	_line_left = maxf(0.0, _line_left - delta)
	var near: bool = _line_left > 0.0 and manager.gap_to_player(global_position) < LINE_RANGE
	_line.visible = near
	if near:
		_line.modulate.a = minf(_line_left / 0.4, 1.0)
		_line.outline_modulate.a = 0.85 * _line.modulate.a


# The headlamp

## Everybody's lens glows, but only two in a squad throw a real light: each one costs.
func set_lamp(lit: bool, throws := true) -> void:
	lamp_on = lit
	_throws = lit and throws
	if humanoid == null:
		return
	_lens.visible = lit
	_lamp.visible = lit and throws


func _tick_lamp(delta: float) -> void:
	if not lamp_on:
		return
	# It wanders with the head while nothing holds the eye.
	_swing += delta
	var calm := not aiming
	if humanoid == null:
		if _throws:
			WorldStimuli.beam(get_instance_id(), eye(), _look, LAMP_REACH, deg_to_rad(LAMP_CONE), [get_rid()] as Array[RID])
		return
	_lamp.rotation = Vector3(pitch - (0.16 if calm else 0.09), sin(_swing * 0.7 + number) * (0.42 if calm else 0.0), 0)
	if not replica and _lamp.visible:
		var skip: Array[RID] = [get_rid()]
		WorldStimuli.beam(get_instance_id(), _lamp.global_position, -_lamp.global_basis.z, LAMP_REACH, deg_to_rad(LAMP_CONE), skip)


# Every step

func _physics_process(delta: float) -> void:
	if dead:
		_tick_body(delta)
		return
	_tick_line(delta)
	_hurt_wait = maxf(0.0, _hurt_wait - delta)
	_shaken = maxf(0.0, _shaken - delta)
	fired_for = maxf(0.0, fired_for - delta)
	if replica:
		_follow(delta)
		return
	_solid_in -= delta
	if _solid_in <= 0.0:
		_solid_in = 0.3
		_solid = manager.is_solid(global_position)
	if not _solid:
		return
	_think_in -= delta
	if _think_in <= 0.0:
		_think_in = THINK * randf_range(0.9, 1.1)
		_think(THINK)
	_tick_gun(delta)
	_move(delta)
	_tick_lamp(delta)


func _follow(delta: float) -> void:
	var before := global_position
	var ease_in := 1.0 - exp(-12.0 * delta)
	global_position = global_position.lerp(target_position, ease_in)
	rotation.y = lerp_angle(rotation.y, target_yaw, ease_in)
	var stride := (global_position - before) / maxf(delta, 0.001)
	_pace = stride.slide(Vector3.UP).length()
	_pose(delta, stride, true)
	_tick_lamp(delta)


func _pose(delta: float, stride: Vector3, grounded: bool) -> void:
	if humanoid == null:
		return
	var pace := stride.slide(Vector3.UP).length()
	var left := 1.0 - _reload_left / _reload_whole if _reload_left > 0.0 else -1.0
	humanoid.set_sprint_style(false, aiming and _reload_left <= 0.0)
	humanoid.set_player_stance(crouched, stride, true)
	humanoid.set_reload(left >= 0.0)
	humanoid.set_weapon_pose(left, pitch)
	humanoid.animate(delta, pace, pace > 4.0 and not aiming, grounded, crouched, true)
	if _lift > 0.0:
		_lift = maxf(0.0, _lift - 1.7 * delta)
		humanoid.position.y = -_lift
	if _lean.advance(delta):
		humanoid.basis = _lean.turn() * _upright


# Senses

func eye() -> Vector3:
	return global_position + Vector3.UP * (CROUCHED_EYE if crouched else EYE)


## What the level puts in the way. People and infected never do, and glass stops nobody's eyes.
func _ray(from: Vector3, to: Vector3, ignore: Node3D = null) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	var skip: Array[RID] = [get_rid()]
	if ignore is CollisionObject3D:
		skip.append((ignore as CollisionObject3D).get_rid())
	for attempt in 4:
		query.exclude = skip
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty() or not (hit["collider"] as Node).is_in_group("glass_panes"):
			return hit
		skip.append(hit["rid"])
	return {}


static func is_infected(body: Node3D) -> bool:
	return body is Zombie


## Where to aim at someone.
static func chest_of(body: Node3D) -> Vector3:
	if body.has_method("aim_center"):
		return body.aim_center()
	return body.global_position + Vector3.UP * (0.9 if is_low(body) else 1.25)


## Crouched or lying. The world server only has what they said of it last.
static func is_low(body: Node3D) -> bool:
	return body.get("net_crouching") == true or body.get_meta(&"crouching", false) == true or body.get_meta(&"prone", false) == true


func can_see(body: Node3D) -> bool:
	var at := chest_of(body)
	if eye().distance_to(at) > 2.5 and WorldStimuli.in_smoke(eye(), at):
		return false
	var hit := _ray(eye(), at, body)
	# Whoever sits in a car is seen through its windows.
	return hit.is_empty() or hit["collider"] == body.get("ride_vehicle") and body.get("ride_vehicle") != null


func _sight_of(body: Node3D) -> float:
	if is_infected(body):
		return INFECTED_SIGHT * (1.6 if body.player == self else 1.0)
	var dark := WorldStimuli.darkness
	var clear := WorldStimuli.sight * Climate.sight_left(global_position)
	var reach := lerpf(SIGHT, NIGHT_SIGHT, dark) * clear
	if dark > 0.3 and (manager.carries_light(body) or manager.lit(chest_of(body))):
		reach = SIGHT * 0.9 * clear
	if is_low(body):
		reach *= 0.65
	return reach / maxf(1.0, 1.0 / float(body.get_meta(&"exposure", 1.0)))


## Looks for the nearest threat. People have to be noticed first, which takes longer from afar.
func _think(step: float) -> void:
	var best: Node3D = null
	var best_gap := INF
	var looked := 0
	var rows: Array[Array] = []
	for body: Node3D in manager.threats():
		var gap := body.global_position.distance_to(global_position)
		if gap <= _sight_of(body):
			rows.append([gap * (0.7 if body == target else 1.0), gap, body])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var swarm := 0
	var swarm_at := Vector3.ZERO
	var seen_now: Dictionary[int, bool] = {}
	for row in rows:
		var body: Node3D = row[2]
		var gap: float = row[1]
		var infected := is_infected(body)
		if infected and gap < SWARM_WITHIN:
			swarm += 1
			swarm_at += body.global_position
		if best != null or looked >= 4:
			continue
		var out := (body.global_position - global_position).slide(Vector3.UP).normalized()
		# Whoever is right beside it is heard and felt.
		if gap > 5.0 and body != target and out.dot(_look) < FIELD:
			continue
		looked += 1
		if not can_see(body):
			continue
		var who := body.get_instance_id()
		seen_now[who] = true
		if not infected and body != target:
			var known := squad.mood == Patrol.Mood.FIGHT or squad.mood == Patrol.Mood.ALERT
			var pace := (1.0 if known else 0.55) * lerpf(4.5, 0.75, clampf(gap / _sight_of(body), 0.0, 1.0))
			_notice[who] = float(_notice.get(who, 0.0)) + step * pace
			if _notice[who] < 1.0:
				continue
		best = body
		best_gap = row[0]
	for who: int in _notice.keys():
		if not seen_now.has(who):
			_notice[who] = maxf(0.0, _notice[who] - step * 0.25)
			if _notice[who] <= 0.0:
				_notice.erase(who)
	if best != null:
		_take_on(best)
	elif has_target() and not manager.is_threat(target):
		target = null
	target_seen = best != null
	if target_seen:
		_forget = MEMORY
		seen_at = target.global_position
		squad.spotted(target, manager.flat(seen_at), is_infected(target))
	elif has_target():
		_forget -= step
		if _forget <= 0.0:
			target = null
	if squad is Crew and squad.set_on(self):
		pass  # Whoever has the bag or is on the run does not stop for them.
	elif swarm >= SWARM or (health < max_health * 0.3 and has_target() and retreat_left <= -9.0):
		_fall_back(swarm_at / swarm if swarm > 0 else seen_at)
	_decide(step)


func _take_on(body: Node3D) -> void:
	if body == target:
		return
	var fresh := not has_target()
	target = body
	_track = 0.0
	_burst = 0
	_react = randf_range(trait_row["react"][0], trait_row["react"][1]) * (1.0 if fresh else 0.6)
	if is_infected(body):
		_react *= 0.6
	_cover_wait = 0.0
	in_cover = false


## Hit by someone: it knows from where, and turns that way.
func hurt_by(body: Node3D) -> void:
	if dead or not is_instance_valid(body) or not manager.is_threat(body):
		return
	_notice[body.get_instance_id()] = 1.0
	if not has_target() or body.global_position.distance_to(global_position) < target.global_position.distance_to(global_position):
		_take_on(body)
		_forget = MEMORY
		seen_at = body.global_position
	squad.spotted(body, manager.flat(body.global_position), is_infected(body))


func _fall_back(from: Vector3) -> void:
	if retreat_left > 0.0 or retreat_left > -4.0 and retreat_left != 0.0:
		return
	var away := (global_position - from).slide(Vector3.UP)
	away = away.normalized() if away.length() > 0.2 else -_look
	var best := Vector3.INF
	var best_room := 4.0
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5]:
		var way := away.rotated(Vector3.UP, turn)
		var hit := _ray(global_position + Vector3.UP, global_position + Vector3.UP + way * 20.0)
		var room := 20.0 if hit.is_empty() else global_position.distance_to(hit["position"]) - 1.0
		if room * cos(turn * 0.7) > best_room:
			best_room = room * cos(turn * 0.7)
			best = global_position + way * room
	if best.is_finite():
		retreat_left = randf_range(2.8, 3.8)
		in_cover = false
		_go = best
		squad.say(Sounds.Bark.FALL_BACK, self)


# Decisions: where to go, how fast, and whether to keep low.

func _decide(step: float) -> void:
	if retreat_left > 0.0:
		retreat_left -= step
		_pace = trait_row["run"]
		crouched = false
		aiming = target_seen and _go.distance_to(global_position) < 3.0
		if retreat_left <= 0.0:
			retreat_left = -0.01
		return
	retreat_left -= step
	if squad is Crew and squad.order(self, step):
		in_cover = false
		return
	if has_target():
		aiming = true
		if is_infected(target):
			_fight_infected()
		else:
			_fight_person(step)
		return
	in_cover = false
	match squad.mood:
		Patrol.Mood.FIGHT, Patrol.Mood.ALERT:
			_search()
		Patrol.Mood.INSPECT:
			_inspect()
		_:
			_walk_route()


func _slot() -> int:
	return maxi(squad.members.find(self), 0)


## In a loose file, the leader in front.
func _walk_route() -> void:
	aiming = false
	crouched = false
	_pace = Patrol.PACE
	var slot := _slot()
	if slot == 0:
		_go = manager.stand(squad.goal())
		if manager.flat(global_position).distance_to(squad.goal()) < 3.0:
			squad.arrive()
		return
	var front: Node3D = squad.leader()
	var ahead: Vector3 = front._look
	var aside := ahead.cross(Vector3.UP) * (1.7 if slot % 2 else -1.7)
	_go = front.global_position - ahead * (1.6 + 2.1 * slot) + aside
	var gap := (_go - global_position).slide(Vector3.UP).length()
	if gap > 9.0:
		_pace = trait_row["run"] * 0.75
	elif gap > 3.0:
		_pace = Patrol.PACE * 1.5
	elif gap < 0.7:
		_go = Vector3.INF


## One kneels at the wreck and goes through it. The rest look outwards.
func _inspect() -> void:
	aiming = false
	_pace = Patrol.PACE
	var at: Vector3 = manager.stand(squad.focus)
	var slot := _slot()
	var out := Vector3.FORWARD.rotated(Vector3.UP, slot * 2.1 + squad.index)
	var place := at + out * (3.2 if slot else 2.6)
	var gap := (place - global_position).slide(Vector3.UP).length()
	_go = place if gap > 1.4 and _stuck < 0.8 else Vector3.INF
	crouched = slot == 0 and not _go.is_finite()
	if not _go.is_finite():
		_face(at - global_position if slot == 0 else out)
		if crouched and squad.pause < Patrol.STOP_FOR - 1.0:
			squad.say(Sounds.Bark.INSPECT, self)


## To where the noise or the trouble was, guns up, and then a look around.
func _search() -> void:
	aiming = true
	crouched = false
	if not squad.focus.is_finite() and not squad.foe_at.is_finite():
		_go = Vector3.INF
		return
	var at: Vector3 = manager.stand(squad.focus if squad.mood == Patrol.Mood.ALERT else squad.foe_at)
	var slot := _slot()
	var way := (global_position - at).slide(Vector3.UP)
	way = way.normalized() if way.length() > 0.5 else Vector3.BACK
	_go = at + way.rotated(Vector3.UP, (slot - 1.0) * 0.6) * (5.0 + slot)
	_pace = trait_row["walk"]
	var gap := (_go - global_position).slide(Vector3.UP).length()
	if gap < 1.5 or way.dot(_go - global_position) > 0.0 and gap < 6.0:
		_go = Vector3.INF
		_face(-way.rotated(Vector3.UP, sin(WorldStimuli.now() * 0.9 + slot * 2.0) * 1.3))
	elif gap > 26.0:
		_pace = trait_row["run"] * 0.8


## Keeps off, and shoots whatever comes closest.
func _fight_infected() -> void:
	crouched = false
	var away := (global_position - target.global_position).slide(Vector3.UP)
	var gap := away.length()
	away = away.normalized() if gap > 0.1 else -_look
	if gap < CLOSE_BITE:
		_go = global_position + (away + away.cross(Vector3.UP) * _side * 0.5).normalized() * 4.0
		_pace = trait_row["walk"] * 1.15
	elif gap > float(trait_row["reach"]) * 0.7:
		_go = target.global_position
		_pace = trait_row["walk"]
	else:
		_go = Vector3.INF


func _fight_person(step: float) -> void:
	var at := seen_at
	var away := (global_position - at).slide(Vector3.UP)
	var gap := away.length()
	away = away.normalized() if gap > 0.1 else -_look
	_side_left -= step
	if _side_left <= 0.0:
		_side_left = randf_range(1.4, 2.8)
		_side = -_side if randf() < 0.65 else _side
	if not target_seen and role != Role.RIFLEMAN:
		_go = at
		_pace = trait_row["walk"]
		crouched = false
		return
	match role:
		Role.SCOUT:
			# Round to the side, quickly, and then in and out.
			crouched = false
			var wanted := lerpf(trait_row["near"], trait_row["far"], 0.5)
			var turn := 0.75 if gap < 30.0 else 0.45
			_go = at + away.rotated(Vector3.UP, _side * turn) * wanted
			_pace = trait_row["run"] if _burst <= 0 and _reload_left <= 0.0 and _shot_wait > 0.35 else trait_row["walk"]
			if gap > wanted + 6.0 and _pace > 4.0:
				squad.say(Sounds.Bark.FLANK, self)
		Role.BREACHER:
			crouched = false
			if gap > float(trait_row["far"]):
				_go = at
				_pace = trait_row["run"]
				squad.say(Sounds.Bark.PUSH, self)
			else:
				_go = at + away.rotated(Vector3.UP, _side * 0.5) * float(trait_row["near"])
				_pace = trait_row["walk"]
		_:
			_fight_from_cover(step, at, away, gap)


func _fight_from_cover(step: float, at: Vector3, away: Vector3, gap: float) -> void:
	_cover_wait -= step
	if in_cover and _go.is_finite():
		_pace = trait_row["run"] * 0.85
		if _go.distance_to(global_position) < 0.9 or _stuck > 1.0:
			_go = Vector3.INF
			_peek = 0.0
			_peeking = false
		crouched = false
		return
	if in_cover:
		# Down behind it, up for a burst, and down again.
		_peek -= step
		if _peek <= 0.0:
			_peeking = not _peeking
			_peek = randf_range(1.9, 2.8) if _peeking else randf_range(0.9, 1.7)
		crouched = not _peeking or _reload_left > 0.0
		if _cover_wait <= 0.0:
			in_cover = false
		return
	if _cover_wait <= 0.0:
		_cover_wait = randf_range(6.0, 9.0)
		var place := _find_cover(at)
		if place.is_finite():
			in_cover = true
			_go = place
			return
	# No cover here: hold the range, and shoot from one knee or step aside.
	if not target_seen:
		_go = at
		_pace = trait_row["walk"]
		crouched = false
	elif gap > float(trait_row["far"]):
		_go = at
		_pace = trait_row["walk"] * 1.2
		crouched = false
	elif gap < float(trait_row["near"]) * 0.6:
		_go = global_position + away * 4.0
		_pace = trait_row["walk"]
		crouched = false
	elif _side_left > 1.3:
		_go = Vector3.INF
		crouched = true
	else:
		_go = global_position + away.cross(Vector3.UP) * _side * 3.0
		_pace = trait_row["walk"]
		crouched = false


## Something to hide behind on one knee and shoot over standing up, close by.
func _find_cover(from: Vector3) -> Vector3:
	var muzzle := from + Vector3.UP * 1.45
	var best := Vector3.INF
	var best_cost := INF
	for i in 14:
		var out := Vector3.FORWARD.rotated(Vector3.UP, i * 2.39996) * (2.5 + i * 0.75)
		var place := global_position + out
		if place.distance_to(from) < float(trait_row["near"]) * 0.6:
			continue
		var low := _ray(place + Vector3.UP * 0.65, muzzle, target)
		if low.is_empty() or place.distance_to(low["position"]) > 2.4:
			continue
		if not _ray(place + Vector3.UP * 1.5, muzzle, target).is_empty():
			continue
		if not _ray(global_position + Vector3.UP * 0.9, place + Vector3.UP * 0.9).is_empty():
			continue
		if out.length() < best_cost:
			best_cost = out.length()
			best = place
	return best


# Moving

func _face(way: Vector3) -> void:
	var flat := way.slide(Vector3.UP)
	if flat.length() > 0.05:
		_look = flat.normalized()


func _move(delta: float) -> void:
	var wish := Vector3.ZERO
	var facing := _look
	if _go.is_finite():
		var out := (_go - global_position).slide(Vector3.UP)
		if out.length() > 0.45:
			# One that has found a way keeps to it for as long as that gets it anywhere.
			if _stuck > 0.7 and (_way == null or not _way.leads() or _here_for > 1.4):
				if _way == null:
					_way = Way.new(self)
				_way.seek(_go)
			var next := _way.next(_go, delta) if _way else _go
			wish = (next - global_position).slide(Vector3.UP).normalized() if _way and _way.leads() else _around(out, delta)
	for other: Node3D in squad.members:
		if other == self:
			continue
		var gap := (global_position - other.global_position).slide(Vector3.UP)
		if gap.length() < 1.2:
			wish += (gap.normalized() if gap.length() > 0.05 else Vector3.RIGHT) * (1.2 - gap.length()) * 0.9
	wish = wish.limit_length(1.0)
	# The camp's guns are not worth it to them.
	if wish.length() > 0.1 and manager.in_camp(global_position + wish * 3.0):
		wish = Vector3.ZERO
	var speed := _pace * (0.5 if crouched else 1.0)
	if _hurt_wait > 0.9 if humanoid == null else humanoid.is_reacting():
		speed *= 0.45
	var planar := velocity.slide(Vector3.UP).move_toward(wish * speed, (16.0 if is_on_floor() else 4.0) * delta)
	var fall := minf(velocity.y, 0.0) if is_on_floor() and velocity.y < 0.5 else velocity.y - GRAVITY * delta
	velocity = planar + Vector3.UP * fall
	move_and_slide()
	if wish.length() > 0.3 and is_on_floor():
		_step_up(wish.normalized())
	var stride := get_real_velocity().slide(Vector3.UP)
	# By what it gains: one that sways to and fro before a wall looks as if it walked.
	var gap := (_go - global_position).slide(Vector3.UP).length() if _go.is_finite() else 0.0
	var led := _way != null and _way.leads()
	if wish.length() < 0.5 or not _go.is_finite() or _go.distance_to(_goal_was) > 1.5 or (global_position.distance_to(_was_at) > 0.6 if led else gap < _least - 0.4):
		_goal_was = _go
		_was_at = global_position
		_least = gap
		_here_for = 0.0
	else:
		_here_for += delta
	_stuck = _stuck + delta if wish.length() > 0.5 and (stride.length() < 0.4 or _here_for > 1.4) else maxf(0.0, _stuck - delta * 2.0)
	if _stuck > 4.0 and squad.leader() == self and squad.mood == Patrol.Mood.PATROL:
		# Something is in the way for good: on to the next point.
		_stuck = 0.0
		squad.advance()
	set_meta(&"pace", stride.length())
	var running := _pace > 4.0 and stride.length() > 3.0
	pitch = 0.0
	if has_target() and (target_seen or seen_at.is_finite()) and not (running and retreat_left > 0.0):
		var to := (chest_of(target) if target_seen else seen_at + Vector3.UP * 1.2) - eye()
		facing = to
		pitch = clampf(atan2(to.y, to.slide(Vector3.UP).length()), -0.8, 0.8)
	elif _marks():
		facing = mark - eye()
		pitch = clampf(atan2(facing.y, facing.slide(Vector3.UP).length()), -0.8, 0.8)
	elif stride.length() > 0.4:
		facing = stride
	var flat := facing.slide(Vector3.UP)
	if flat.length() > 0.05:
		var now := -global_basis.z
		_turned = now.signed_angle_to(flat.normalized(), Vector3.UP)
		var turn := clampf(_turned, -TURN * delta, TURN * delta)
		Boot.face_direction(self, Vector3.UP, now.rotated(Vector3.UP, turn))
		_look = -global_basis.z if has_target() or stride.length() > 0.4 else _look
	_pose(delta, stride, is_on_floor())


## Onto a kerb, a door step or the slab of a building.
func _step_up(way: Vector3) -> void:
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var high := hit.get_position().y - global_position.y
		if high < 0.03 or high > STEP or hit.get_normal().dot(way) > -0.2 or hit.get_collider() is CharacterBody3D:
			continue
		var over := -hit.get_normal().slide(Vector3.UP).normalized()  # Straight at it, for there may be a wall ahead.
		for rise: float in [high + 0.03, STEP]:  # Its round foot meets a high one below the edge.
			var raised := global_transform.translated(Vector3.UP * rise)
			if test_move(global_transform, Vector3.UP * rise) or test_move(raised, over * 0.12):
				continue
			var down := KinematicCollision3D.new()
			raised.origin += over * 0.12
			if not test_move(raised, Vector3.DOWN * rise, down) or down.get_normal().y < 0.7:
				continue
			_lift += raised.origin.y + down.get_travel().y - global_position.y
			global_position = raised.origin + down.get_travel()
			return
		return


## The way there, or the nearest way to that with nothing in it.
func _around(out: Vector3, delta: float) -> Vector3:
	var way := out.normalized()
	_feel_in -= delta
	if _feel_in <= 0.0:
		_feel_in = 0.12
		var far := minf(out.length(), 1.9)
		if _open(way, far):
			_detour = move_toward(_detour, 0.0, 0.7)
			if not _open(way.rotated(Vector3.UP, _detour), far):
				_detour = 0.0
		else:
			var side := signf(_detour) if _detour != 0.0 else _side
			var found := false
			for turn: float in [0.6, -0.6, 1.1, 1.6, -1.1, -1.6, 2.2, -2.2]:
				if _open(way.rotated(Vector3.UP, turn * side), 1.6):
					_detour = turn * side
					found = true
					break
			if not found:
				_detour = PI * side
	return way.rotated(Vector3.UP, _detour)


func _open(way: Vector3, far: float) -> bool:
	var from := global_position + Vector3.UP * 0.75
	var side := way.cross(Vector3.UP) * 0.3
	for aside: Vector3 in [side, -side]:
		var hit := _ray(from + aside, from + aside + way * far)
		if not hit.is_empty() and hit["normal"].y < 0.6:
			return false
	return true


# Shooting

func _tick_gun(delta: float) -> void:
	_shot_wait = maxf(0.0, _shot_wait - delta)
	if _reload_left > 0.0:
		var before := 1.0 - _reload_left / _reload_whole
		_reload_left = maxf(0.0, _reload_left - delta)
		if _audio:
			_audio.follow_reload(_weapon, before, 1.0 - _reload_left / _reload_whole, true)
		if _reload_left <= 0.0:
			_rounds = int(_gun["mag"])
		return
	if busy_hands or (not has_target() or not target_seen) and not _marks():
		_track = maxf(0.0, _track - delta)
		_burst = 0
		return
	_track += delta
	if _rounds <= 0:
		_reload_left = _reload_whole
		_burst = 0
		if _audio:
			_audio.follow_reload(_weapon, -0.01, 0.0, true)
		squad.say(Sounds.Bark.RELOAD, self)
		return
	if _shot_wait > 0.0 or _track < _react or absf(_turned) > 0.2 or crouched and in_cover:
		return
	if _aim_at().distance_to(global_position) > float(trait_row["reach"]):
		return
	if _burst <= 0:
		if has_target() and not is_infected(target) and squad.firing_at(target, self) >= Patrol.MOST_FIRING or _friend_in_line():
			_shot_wait = 0.3
			return
		_burst = randi_range(trait_row["burst"][0], trait_row["burst"][1])
	fire()


func _marks() -> bool:
	return mark.is_finite() and not (has_target() and target_seen)


func _aim_at() -> Vector3:
	return mark if _marks() else chest_of(target)


func _friend_in_line() -> bool:
	var from := eye()
	var to := _aim_at()
	for other: Node3D in manager.raiders:
		if other != self and not other.dead and Geometry3D.get_closest_point_to_segment(other.aim_center(), from, to).distance_to(other.aim_center()) < 0.55:
			return true
	return false


## How far a round may stray, in radians. Wide at first, on the move, when hurt, and at someone
## who runs; it settles while the target stays in plain view.
func spread() -> float:
	var wide: float = trait_row["spread"]
	wide *= lerpf(2.1, 1.0, clampf((_track - _react) / 2.4, 0.0, 1.0))
	wide *= 1.0 + 0.09 * minf(velocity.length(), 5.0)
	if _shaken > 0.0:
		wide *= 1.45
	if crouched:
		wide *= 0.85
	if is_instance_valid(target) and not is_infected(target):
		var moves: Variant = target.get("velocity")
		var pace: float = (moves as Vector3).length() if moves is Vector3 else float(target.get_meta(&"pace", 0.0))
		wide *= 1.0 + 0.11 * minf(pace, 8.0)
		wide *= 1.0 + 0.5 * WorldStimuli.darkness
	return wide


## One shot at the target, from the muzzle that is drawn. Rounds hit whoever is in their way.
func fire() -> void:
	var muzzle: Vector3 = humanoid.muzzle_position() if humanoid else eye() - Vector3.UP * 0.14 - global_basis.z * 0.5
	# A barrel poked through a wall shoots nobody on the other side.
	if not _ray(eye(), muzzle).is_empty():
		muzzle = eye()
	var aim := (_aim_at() - muzzle).normalized()
	var side := aim.cross(Vector3.UP).normalized()
	var over := side.cross(aim)
	var wide := spread()
	var pellets := PELLETS if role == Role.BREACHER else 1
	var middle := aim if pellets == 1 else (aim + (side * randfn(0.0, 0.3) + over * randfn(0.0, 0.2)) * wide).normalized()
	var ends: Array = []
	for i in pellets:
		var way := (middle + (side * randfn(0.0, 0.56) + over * randfn(0.0, 0.46)) * wide).normalized()
		ends.append(manager.trace(self, muzzle, way, float(_gun["range"]) + 12.0))
	_rounds -= 1
	shots += 1
	_burst -= 1
	_shot_wait = Weapons.cycle_time(_weapon)
	if _burst <= 0:
		_shot_wait = maxf(_shot_wait, randf_range(trait_row["gap"][0], trait_row["gap"][1]) * (0.55 if has_target() and is_infected(target) else 1.0))
	if _marks() and squad is Crew and squad.plan and ends[0].distance_to(mark) < 1.8:
		squad.plan.struck(mark_part)
	show_shot(ends)
	manager.raider_fired(self, ends)


func show_shot(ends: Array) -> void:
	fired_for = manager.SHOWN_FOR
	fired_from = global_position
	if humanoid == null:
		return
	_audio.play_shot(_weapon)
	humanoid.fire()
	humanoid.kick(float(_gun["kick"]))
	_shots.enqueue(ends, WeaponHandling.flash_size(_weapon), _weapon)


# Taking over, when whoever ran the raiders has left

func set_replica(on: bool) -> void:
	replica = on
	collision_layer = 0 if on else 2
	collision_mask = 0 if on else 1
	target = null
	velocity = Vector3.ZERO
	target_position = global_position
	target_yaw = rotation.y


func pack() -> Array:
	var at: Vector3 = manager.shared(global_position)
	var flags := int(crouched) | int(aiming) << 1 | int(lamp_on) << 2 | int(_reload_left > 0.0) << 3 | int(_throws) << 4
	return [raider_id, role, number, snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01), snappedf(rotation.y, 0.01), snappedf(pitch, 0.01), snappedf(health, 0.1), flags]


func accept(row: Array) -> void:
	target_position = manager.scene_of(Vector3(row[3], row[4], row[5]))
	if target_position.distance_to(global_position) > 12.0:
		global_position = target_position
	target_yaw = row[6]
	pitch = clampf(row[7], -0.8, 0.8)
	health = clampf(row[8], 0.1, max_health)
	var flags := int(row[9])
	crouched = flags & 1 != 0
	aiming = flags & 2 != 0
	set_lamp(flags & 4 != 0, flags & 16 != 0)
	var reloads := flags & 8 != 0
	if not reloads:
		_reload_left = 0.0
	elif _reload_left <= 0.0:
		_reload_left = _reload_whole
	_reload_left = maxf(0.0, _reload_left - 0.1)
