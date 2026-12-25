extends CharacterBody3D
## One person of the settlement: comes in from the road or is fetched from beside a flare, works a
## station, tires, eats, sleeps, can be hurt and can be got back on their feet. Everybody walks on
## the ground that is there. Far from the player, where the ground has no collision, they go on
## along the same way without it.
##
## They are not in the "zombies" group, so nothing of the player's hits them. The manager gives
## them to infected and raiders as somebody to go for.

const Human := preload("res://scripts/mockup_human.gd")
const Audio := preload("res://scripts/gun_audio.gd")
const Shots := preload("res://scripts/visual_shot_fx.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Raider := preload("res://scripts/raiders/raider_npc.gd")
const Looks := preload("res://scripts/settlement/settlement_mesh.gd")
const Stations := preload("res://scripts/settlement/settlement_stations.gd")
const Sounds := preload("res://scripts/settlement/settlement_sounds.gd")

const Role := Stations.Role

enum State { TREK, DISTRESS, ESCORT, DUTY, REST, LEAVING }

const HEIGHT := 1.8
const GRAVITY := 18.0
const EYE := 1.58
const WALK := 2.2
const TREK_PACE := 2.7
const RUN := 4.9
const TURN := 7.0
const STEP := 0.3
const PATIENCE := 7.0  # Seconds along one side of something without getting nearer.
const TURNS: Array[float] = [0.0, 0.3, 0.6, 0.9, 1.2, 1.6, 2.0, 2.4]
const NEAR := 110.0  # Further from the player than this, nobody is there to see how they walk.
const SHOWN := 150.0
const FULL := 100.0
const TIRED := 16.0
const RESTED := 92.0
const BLEED := 75.0
const BODY_FOR := 30.0
const FEAR := 5.5
const PLATE_TAKES := 0.4
const DECK_CLIMB := 1.5
const CLIMB := 1.7

# The guard's rifle, in the units of the player's guns and of a raider's rounds.
const GUN := "m4"
const SIGHT := 58.0
const NIGHT_SIGHT := 30.0
const REACH := 62.0
const ROUND := 0.85
const SPREAD := 0.019

var manager: Node3D
var survivor_id := 0
var full_name := ""
var skin := "field"
var role: int = Role.NONE
var base := -1  # The compound they belong to, or are on their way to.
var state: int = State.TREK
var health := FULL
var max_health := FULL
var stamina := FULL
var morale := 60.0
var plated := false
var fed := true
var paid := true
var origin := "road"  # Or "flare", "spared", "bought".
var down := false
var dead := false
var bleed_left := 0.0
var status := ""
var rounds_done := 0
var shots := 0
var hits := 0
var slot := 0

var humanoid: Node3D
var hit_from := Vector3.ZERO
var target: Node3D
var _weapon := ""

var _way: Array[Vector3] = []  # In world metres, so a moving origin does not touch it.
var _goal := Vector3.INF
var _pace := WALK
var _arrived := false
var _look := Vector3.FORWARD
var _face_at := Vector3.INF  # World metres.
var _cycle := 0.0
var _gesture := ""
var _seated := false
var _aloft := 0.0
var _on_deck := false
var _solid := false
var _solid_in := 0.0
var _abstract := true
var _detour := 0.0
var _feel_in := 0.0
var _nearest_yet := INF
var _legs_left := -1
var _lost_for := 0.0
var _sides_tried := 0
var _climbing := 0.0
var _side := 1.0
var _stuck := 0.0
var _think_in := 0.0
var _hurt_wait := 0.0
var _dead_for := 0.0
var _flare_in := 0.0
var _said_left := 0.0
var _repath := 0.0
var _afraid := 0.0
var _out := false  # Has been outside the walls since told to follow.

var _aim_for := 0.0
var _shot_wait := 0.0
var _burst := 0
var _rounds := 30
var _reload_left := 0.0
var _pitch := 0.0
var _turned := 0.0

var _hull: CollisionShape3D
var _audio: Node3D
var _shots: Shots
var _tag: Label3D


func setup(host: Node3D, id: int, called: String, skin_id: String, home: int) -> void:
	manager = host
	survivor_id = id
	full_name = called
	skin = skin_id
	base = home
	name = "Settler%d" % id
	_side = -1.0 if id % 2 else 1.0
	_think_in = randf() * 0.25


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	floor_snap_length = 0.4
	safe_margin = 0.012
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.28
	capsule.height = HEIGHT
	_hull = CollisionShape3D.new()
	_hull.shape = capsule
	_hull.position.y = HEIGHT * 0.5
	add_child(_hull)
	add_to_group("settlers")
	_tag = Label3D.new()
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.fixed_size = true
	_tag.pixel_size = 0.0008
	_tag.font_size = 28
	_tag.outline_size = 9
	_tag.outline_modulate = Color(0.05, 0.07, 0.10, 0.85)
	_tag.position.y = 2.06
	_tag.visible = false
	add_child(_tag)
	_look = -global_basis.z


func _exit_tree() -> void:
	manager.forget(self)


## Only somebody who can be seen needs a body.
func _flesh_out() -> void:
	if humanoid or not manager.may_dress():
		return
	humanoid = Node3D.new()
	humanoid.set_script(Human)
	add_child(humanoid)
	humanoid.setup(true, true, "drift", skin)
	_audio = Node3D.new()
	_audio.set_script(Audio)
	_audio.spatial = true
	_audio.spatial_movement = true
	_audio.position.y = 1.35
	add_child(_audio)
	humanoid.foot_contact.connect(func(left: bool) -> void:
		var pace := get_real_velocity().slide(Vector3.UP).length()
		if not down and pace > 0.55:
			_audio.play_footstep(left, pace, false, pace > 4.0))
	_shots = Shots.new()
	_shots.provider = func() -> Dictionary: return {} if down or _weapon == "" else Shots.model_anchor(humanoid._rifle, _weapon)
	add_child(_shots)
	wear()
	if down:
		humanoid.set_downed(true)


func wear() -> void:
	_weapon = GUN if role == Role.GUARD else ""
	if humanoid:
		var row := Stations.job(role)
		Looks.dress(humanoid, skin, row["key"], row["hat"] if role == Role.NONE else row["tint"])
		humanoid.set_weapon(_weapon)
		_gesture = ""


# What others ask of them

func is_down() -> bool:
	return down or dead


func aim_center() -> Vector3:
	return global_position + Vector3.UP * (0.35 if down else 0.8 if _seated else 1.18)


func note_attacker(at: Vector3) -> void:
	hit_from = at


func eye() -> Vector3:
	return global_position + Vector3.UP * EYE


func at_work() -> bool:
	return state == State.DUTY and _arrived and not down


func resident() -> bool:
	return state in [State.DUTY, State.REST] and not dead


func on_deck() -> bool:
	return _on_deck


func title() -> String:
	return Stations.title(role)


## In a word or two, for the roster.
func condition() -> String:
	if down:
		return "BLEEDING OUT %ds" % ceili(bleed_left)
	match state:
		State.TREK:
			return "On the road here"
		State.DISTRESS:
			return "Waiting by a flare"
		State.ESCORT:
			return "Following you"
		State.REST:
			return "Resting" if _arrived else "Going to rest"
		State.LEAVING:
			return "Leaving"
	if role == Role.NONE:
		return "Waiting for a job"
	if not _arrived:
		return "Walking to %s" % Stations.job(role)["place"]
	return status if status != "" else "On watch" if role == Role.GUARD else "Working"


# Orders

func assign(new_role: int) -> void:
	if role != new_role:
		role = new_role
		rounds_done = 0
		status = ""
		target = null
		wear()
	if resident() or state == State.ESCORT:
		_begin(State.DUTY)


func rest() -> void:
	if resident():
		_begin(State.REST)


func follow() -> void:
	_begin(State.ESCORT)
	_out = false


func trek(points: Array[Vector3]) -> void:
	_begin(State.TREK)
	_way = points.duplicate()
	_goal = _way[-1]


func settle() -> void:
	_begin(State.DUTY)


func leave(points: Array[Vector3]) -> void:
	_begin(State.LEAVING)
	_way = points
	_goal = _way[-1]


func wait_by_flare() -> void:
	_begin(State.DISTRESS)
	_flare_in = 0.6


func _begin(next: int) -> void:
	state = next
	_arrived = false
	_way.clear()
	_goal = Vector3.INF
	_face_at = Vector3.INF
	_gesture = ""
	_cycle = 0.0
	_stuck = 0.0
	if _seated:
		_seated = false
		global_position = manager.floor_at(manager.yard(base, manager.bunk_stand(self)))
		velocity = Vector3.ZERO


# Being hurt, and being helped

func take_bite(amount: float, from := Vector3.INF) -> void:
	if is_down() or not is_finite(amount) or amount <= 0.0:
		return
	if from.is_finite():
		hit_from = from
	health = maxf(0.0, health - amount * (1.0 - PLATE_TAKES if plated else 1.0))
	morale = maxf(0.0, morale - 1.0)
	_afraid = 3.0
	if health <= 0.0:
		_go_down()
	elif humanoid and _hurt_wait <= 0.0:
		_hurt_wait = 1.2
		_gesture = ""
		humanoid.react_hit()


func _go_down() -> void:
	down = true
	plated = false
	bleed_left = BLEED
	target = null
	velocity = Vector3.ZERO
	_burst = 0
	if _seated or _aloft > 0.0:
		# Nobody falls through a deck or a mattress.
		_seated = false
		if not _on_deck:
			_aloft = 0.0
	if humanoid:
		humanoid.set_downed(true)
	Sounds.play("call", global_position + Vector3.UP)
	manager.went_down(self)


func revive(to_health: float) -> void:
	if not down or dead:
		return
	down = false
	health = clampf(to_health, 1.0, FULL)
	morale = minf(FULL, morale + 8.0)
	_gesture = ""
	_afraid = 0.0
	if humanoid:
		humanoid.set_downed(false)
	if resident():
		_begin(State.REST if role != Role.GUARD or not _on_deck else State.DUTY)


func _die() -> void:
	dead = true
	_dead_for = 0.0
	_tag.visible = false
	manager.died(self)


# Every step

func _physics_process(delta: float) -> void:
	var gap: float = manager.gap_to_player(global_position)
	visible = gap < SHOWN
	if visible:
		_flesh_out()
	_said_left = maxf(0.0, _said_left - delta)
	_hurt_wait = maxf(0.0, _hurt_wait - delta)
	_tick_tag(gap)
	if dead:
		_dead_for += delta
		if _dead_for > BODY_FOR:
			queue_free()
		return
	_solid_in -= delta
	if _solid_in <= 0.0:
		_solid_in = 0.25
		_solid = gap < NEAR and manager.is_solid(global_position)
	if down:
		_fall_to_rest(delta)
		bleed_left -= delta
		if bleed_left <= 0.0:
			_die()
		return
	_afraid = maxf(0.0, _afraid - delta)
	_decide(delta)
	if _seated:
		if visible:
			_play("Sitting_Idle_Loop")
		return
	if _climb(delta):
		return
	if _solid:
		if _abstract:
			_abstract = false
			if state in [State.TREK, State.DISTRESS, State.LEAVING]:
				# There may be a house where they were only a thought until now.
				global_position = manager.open_spot(global_position)
			global_position = manager.floor_at(global_position)
			velocity = Vector3.ZERO
			force_update_transform()
		_move(delta)
	else:
		_abstract = true
		_go_unseen(delta)


func _fall_to_rest(delta: float) -> void:
	if _on_deck or not _solid:
		return
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.5, global_position + Vector3.DOWN * 7.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		global_position.y = move_toward(global_position.y, hit["position"].y, 6.0 * delta)


func _tick_tag(gap: float) -> void:
	var words := ""
	var tint := Color("FFF4D6")
	if down and not dead:
		words = "+  %s IS DOWN   %d s" % [full_name.to_upper(), ceili(bleed_left)]
		tint = Color("FF5A46") if fmod(bleed_left, 1.0) > 0.3 else Color("FFD0C4")
	elif dead or gap > 16.0 and state != State.DISTRESS or gap > 90.0:
		words = ""
	elif state == State.DISTRESS:
		words = "%s   NEEDS A WAY HOME" % full_name
		tint = Color("FFB08A")
	elif resident() or state == State.ESCORT:
		words = "%s  ·  %s" % [full_name, status if _said_left > 0.0 and status != "" else title()]
	else:
		words = full_name
	_tag.visible = words != "" and gap < 90.0
	_tag.no_depth_test = down
	_tag.position.y = 0.9 if down else 1.75 if _seated else 2.06
	if _tag.visible:
		_tag.text = words
		_tag.modulate = tint


func tag_text() -> String:
	return _tag.text if _tag.visible else ""


# Deciding

func _decide(delta: float) -> void:
	_think_in -= delta
	var think := _think_in <= 0.0
	if think:
		_think_in = 0.25
	match state:
		State.TREK:
			_pace = TREK_PACE
			if think and _way.size() > 2 and manager.roofed(manager.scene_of(_way[0])):
				_way.pop_front()
			if _way.is_empty() or manager.in_yard(base, global_position):
				manager.came_in(self)
		State.LEAVING:
			_pace = TREK_PACE
			if _way.is_empty():
				queue_free()
		State.DISTRESS:
			_way.clear()
			_flare_in -= delta
			if _flare_in <= 0.0:
				_flare_in = manager.FLARE_EVERY
				manager.send_up(self)
			_face_at = manager.world_of(manager.player.global_position)
		State.ESCORT:
			if think:
				_follow_player()
		State.REST:
			_tend_rest(think)
		State.DUTY:
			if role == Role.GUARD:
				_keep_watch(delta, think)
			else:
				_work(delta, think)


func _follow_player() -> void:
	if not manager.in_yard(base, global_position):
		_out = true
	elif _out and manager.clan.is_mine(base):
		manager.came_in(self)
		return
	var lead: Vector3 = manager.player.global_position
	var away := (global_position - lead).slide(Vector3.UP)
	var gap := away.length()
	_pace = RUN if gap > 6.0 else WALK * 1.25
	if gap > 2.4:
		var at := lead + away.normalized() * 1.9
		_way.assign([manager.world_of(at)] as Array[Vector3])
	else:
		_way.clear()
		_face_at = manager.world_of(lead)


## Work, or get out of the way of whatever is coming.
func _work(delta: float, think: bool) -> void:
	if think and _afraid <= 0.0 and manager.danger_near(global_position, FEAR) != null:
		_afraid = 3.0
	if _afraid > 0.0:
		_flee(think)
		return
	_pace = WALK
	if think and not _arrived:
		_head_for_post()
	if not _arrived:
		return
	if role == Role.NONE:
		_play("Idle_Talking_Loop")
		return
	_cycle += delta * manager.zeal(self)
	var row := Stations.job(role)
	var why: String = manager.stations.hindrance(base, role) if think else ("" if _gesture != "Idle_Loop" else status)
	if think:
		if why != "":
			status = why
			_play("Idle_Loop")
			_cycle = minf(_cycle, float(row["cycle"]) * 0.5)
		else:
			if _gesture in ["", "Idle_Loop"]:
				status = ""
			_play(row["clip"])
	if why == "" and _cycle >= float(row["cycle"]):
		_cycle = 0.0
		var said: String = manager.stations.work(base, role, self)
		rounds_done += 1
		if said != "":
			_said_left = 4.0
			status = said
			Sounds.play("harvest" if said.contains("larder") else row["cue"], global_position + Vector3.UP)
			manager.produced(self, said)
		# On to the next bed, or round to another side of the vehicle.
		_arrived = false
		_goal = Vector3.INF


func _head_for_post() -> void:
	var place: Array[Vector3] = manager.stations.post(base, role, slot, rounds_done)
	_travel(place[0], place[1])


## Walk to a place in the yard's own space and then look at another.
func _travel(stand: Vector3, look: Vector3) -> void:
	var goal: Vector3 = manager.clan.spot_of(base, stand)
	if not _goal.is_finite() or _goal.distance_to(goal) > 0.3:
		_goal = goal
		_way = manager.route(base, manager.world_of(global_position), goal)
		_repath = 0.0
	_face_at = manager.clan.spot_of(base, look)
	if not _way.is_empty():
		return
	var gap := Vector2(goal.x, goal.z).distance_to(_flat())
	if gap < 1.1:
		_arrived = true
		return
	_repath += 0.25
	if _repath > 1.5:
		# The way was laid before the yard had been felt out, or something was in it.
		_goal = Vector3.INF


func _flat() -> Vector2:
	var here: Vector3 = manager.world_of(global_position)
	return Vector2(here.x, here.z)


func _flee(think: bool) -> void:
	_arrived = false
	_goal = Vector3.INF
	_pace = RUN
	status = "Taking cover"
	if think:
		var foe: Node3D = manager.danger_near(global_position, FEAR * 1.6)
		if foe:
			var away := (global_position - foe.global_position).slide(Vector3.UP).normalized()
			_way = manager.route(base, manager.world_of(global_position), manager.world_of(global_position + away * 6.0))


func _tend_rest(think: bool) -> void:
	_pace = WALK
	if not think:
		return
	if not _arrived:
		var stand: Vector3 = manager.bunk_stand(self)
		_travel(stand, stand + Vector3(0, 1, -2))
		if _arrived and manager.has_bunk(self):
			_seated = true
			global_transform = manager.bunk_seat(self)
			velocity = Vector3.ZERO
	if stamina >= RESTED and health > 60.0 and role != Role.NONE:
		_begin(State.DUTY)


# On watch

func _keep_watch(delta: float, think: bool) -> void:
	_pace = WALK
	var up: bool = slot == 0 and manager.tower_foot(base).is_finite()
	if up and not _on_deck and _aloft <= 0.0:
		if think:
			var foot: Vector3 = manager.tower_foot(base)
			_travel(foot, foot + Vector3(0, 2, -2))
		if _arrived:
			_aloft = 0.01
	elif not up and think and not _arrived:
		_head_for_post()
	if not up and _arrived and target == null:
		_cycle += delta
		if _cycle > 5.0:
			_cycle = 0.0
			rounds_done += 1
			_arrived = rounds_done % 6 != 0
	if think:
		target = manager.pick_foe(self)
		if target:
			status = "Engaging"
		else:
			status = "On watch"
			var noise: Vector3 = manager.news_for(self)
			if noise.is_finite():
				_face_at = manager.world_of(noise)
				status = "Heard something"
			elif _on_deck:
				var turn := WorldStimuli.now() * 0.25 + survivor_id
				_face_at = manager.world_of(global_position + Vector3(sin(turn), 0, cos(turn)) * 20.0)
	_tick_gun(delta)


## Up and down the tower's ladder. True while that, or the deck, is what holds them.
func _climb(delta: float) -> bool:
	if _aloft <= 0.0:
		return false
	var wants: bool = state == State.DUTY and role == Role.GUARD and slot == 0 and manager.tower_foot(base).is_finite()
	var top: float = manager.deck_height(base)
	velocity = Vector3.ZERO
	if _on_deck and wants:
		_arrived = true
		global_position = manager.deck(base)
		_turn_to(_aim_way(), delta)
		_pose(delta, Vector3.ZERO, true)
		return true
	_on_deck = false
	_arrived = false
	_aloft = clampf(_aloft + (DECK_CLIMB if wants else -DECK_CLIMB * 1.3) * delta, 0.0, top)
	var rung: Vector3 = manager.tower_foot(base) + Vector3(0, 0, -0.32)
	global_position = manager.yard(base, rung) + Vector3.UP * _aloft
	_turn_to(manager.yard(base, rung + Vector3(0, 0, -2)) - manager.yard(base, rung), delta)
	_pose(delta, -global_basis.z * 1.3, true)
	if wants and _aloft >= top:
		_on_deck = true
		rounds_done += 1
	elif not wants and _aloft <= 0.0:
		global_position = manager.floor_at(manager.yard(base, manager.tower_foot(base)))
	return true


func _aim_way() -> Vector3:
	if is_instance_valid(target):
		return Raider.chest_of(target) - eye()
	return manager.scene_of(_face_at) - global_position if _face_at.is_finite() else _look


func spread() -> float:
	var wide := SPREAD * lerpf(2.2, 1.0, clampf(_aim_for / 1.6, 0.0, 1.0))
	wide *= lerpf(1.7, 1.0, clampf(morale / 60.0, 0.0, 1.0)) * lerpf(1.4, 1.0, clampf(stamina / 50.0, 0.0, 1.0))
	return wide * (1.0 + 0.4 * WorldStimuli.darkness)


func _tick_gun(delta: float) -> void:
	_shot_wait = maxf(0.0, _shot_wait - delta)
	var spec := Weapons.spec(GUN)
	if _reload_left > 0.0:
		var whole := float(spec["reload"])
		var before := 1.0 - _reload_left / whole
		_reload_left = maxf(0.0, _reload_left - delta)
		if _audio:
			_audio.follow_reload(GUN, before, 1.0 - _reload_left / whole, true)
		if _reload_left <= 0.0:
			_rounds = int(spec["mag"])
		return
	if not is_instance_valid(target) or manager.is_dead(target) or not _solid:
		_aim_for = 0.0
		_burst = 0
		return
	_aim_for += delta
	if _rounds <= 0:
		_reload_left = float(spec["reload"])
		_burst = 0
		return
	if _shot_wait > 0.0 or _aim_for < 0.55 or absf(_turned) > 0.2 or humanoid == null or _aloft > 0.0 and not _on_deck:
		return
	if _burst <= 0:
		_burst = randi_range(2, 4)
	_fire(spec)


## One round from the muzzle that is drawn. It hits whoever or whatever is in its way.
func _fire(spec: Dictionary) -> void:
	var muzzle: Vector3 = humanoid.muzzle_position()
	if muzzle.distance_to(eye()) > 2.0 or not manager.clear_line(eye(), muzzle):
		muzzle = eye()
	var aim := (Raider.chest_of(target) - muzzle).normalized()
	var side := aim.cross(Vector3.UP).normalized()
	var over := side.cross(aim)
	var wide := spread()
	var way := (aim + (side * randfn(0.0, 0.55) + over * randfn(0.0, 0.45)) * wide).normalized()
	var end: Vector3 = manager.trace(self, muzzle, way, REACH + 14.0)
	_rounds -= 1
	_burst -= 1
	shots += 1
	_shot_wait = Weapons.cycle_time(GUN)
	if _burst <= 0:
		_shot_wait = randf_range(0.55, 1.0)
	_audio.play_shot(GUN)
	humanoid.fire()
	humanoid.kick(float(spec["kick"]))
	_shots.enqueue([end], WeaponHandling.flash_size(GUN), GUN)
	manager.guard_fired(self)


# Moving

func _next_point() -> Vector3:
	while not _way.is_empty():
		var out := Vector2(_way[0].x, _way[0].z).distance_to(_flat())
		if out > (0.35 if _way.size() == 1 else 0.55 if state in [State.DUTY, State.REST] else 2.0):
			return _way[0]
		_way.pop_front()
	return Vector3.INF


func _go_unseen(delta: float) -> void:
	velocity = Vector3.ZERO
	var here: Vector3 = manager.world_of(global_position)
	var left := _pace * delta
	while left > 0.0:
		var next := _next_point()
		if not next.is_finite():
			break
		var gap := Vector2(next.x - here.x, next.z - here.z)
		var part := minf(left, gap.length())
		here += Vector3(gap.x, 0, gap.y).normalized() * part
		left -= maxf(part, 0.001)
		here.y = manager.ground_height(here)
		global_position = manager.scene_of(here)
	if visible:
		_pose(delta, Vector3.ZERO, true)


func _move(delta: float) -> void:
	var wish := Vector3.ZERO
	var next := _next_point()
	if next.is_finite():
		var out: Vector3 = (manager.scene_of(next) - global_position).slide(Vector3.UP)
		# Within the walls the way is already laid round everything.
		wish = out.normalized() if state in [State.DUTY, State.REST, State.LEAVING] and manager.way_is_laid(base, global_position) and _stuck < 0.6 else _around(out, delta)
		manager.mind_gate(self)
	if wish != Vector3.ZERO:
		_gesture = ""
	for other: Node3D in manager.settlers:
		if other == self or not is_instance_valid(other) or wish == Vector3.ZERO:
			continue
		var gap := (global_position - other.global_position).slide(Vector3.UP)
		if gap.length() < 0.7 and absf(global_position.y - other.global_position.y) < 1.0:
			wish += (gap.normalized() if gap.length() > 0.05 else Vector3.RIGHT) * (0.7 - gap.length())
	wish = wish.limit_length(1.0)
	var planar := velocity.slide(Vector3.UP).move_toward(wish * _pace, (16.0 if is_on_floor() else 4.0) * delta)
	var fall := minf(velocity.y, 0.0) if is_on_floor() and velocity.y < 0.5 else velocity.y - GRAVITY * delta
	velocity = planar + Vector3.UP * fall
	_step_up(wish, delta)
	move_and_slide()
	var stride := get_real_velocity().slide(Vector3.UP)
	set_meta(&"pace", stride.length())
	_stuck = _stuck + delta if wish.length() > 0.5 and stride.length() < 0.35 else maxf(0.0, _stuck - delta * 1.5)
	if _stuck > 5.0:
		_unstick()
	if stride.length() > 0.4 and not is_instance_valid(target):
		_turn_to(stride, delta)
	elif is_instance_valid(target) or _face_at.is_finite():
		_turn_to(_aim_way(), delta)
	_pose(delta, stride, is_on_floor())


## Whether what stops them is no higher than their chest, with room to stand on it.
func _is_low(wish: Vector3) -> bool:
	var over := global_transform.translated(Vector3.UP * 1.25)
	return not test_move(global_transform, Vector3.UP * 1.25) and not test_move(over, wish * 0.7)


## Up a kerb, a sill or a slab, and hand over hand over a crate.
func _step_up(wish: Vector3, delta: float) -> void:
	if wish.length() < 0.3 or not test_move(global_transform, wish * 0.12):
		return
	_climbing = maxf(0.0, _climbing - delta)
	var known: bool = manager.low_at(base, global_position + wish * 0.4)
	if known or _climbing > 0.0 or _stuck > 0.6 and _is_low(wish):
		if not known and _climbing <= 0.0:
			_climbing = 1.2
		if not test_move(global_transform, Vector3.UP * 0.1):
			velocity = Vector3.UP * CLIMB
		return
	if not is_on_floor():
		return
	var raised := global_transform.translated(Vector3.UP * STEP)
	if not test_move(global_transform, Vector3.UP * STEP) and not test_move(raised, wish * 0.2):
		global_position.y += STEP * minf(1.0, delta * 14.0) + 0.02
		velocity.y = 0.0


## Something is in the way for good: a new way, and at the last a step onto free ground.
func _unstick() -> void:
	_stuck = 2.0
	_detour = 0.0
	if state in [State.DUTY, State.REST]:
		_goal = Vector3.INF
		_way.clear()
		manager.feel_out(base)
		var free: Vector3 = manager.free_spot(base, global_position)
		if free.is_finite() and free.distance_to(global_position) < 1.6:
			global_position = free
	elif _way.size() > 1:
		_way.pop_front()


func _turn_to(way: Vector3, delta: float) -> void:
	var flat := way.slide(Vector3.UP)
	if flat.length() < 0.05:
		return
	var now := -global_basis.z
	_turned = now.signed_angle_to(flat.normalized(), Vector3.UP)
	Boot.face_direction(self, Vector3.UP, now.rotated(Vector3.UP, clampf(_turned, -TURN * delta, TURN * delta)))
	_look = -global_basis.z
	_pitch = clampf(atan2(way.y, flat.length()), -0.8, 0.8) if is_instance_valid(target) else 0.0


## The way there, or round what is in it: along one side of it until the way is clear, and round
## the other side when that has brought them no nearer.
func _around(out: Vector3, delta: float) -> Vector3:
	var way := out.normalized()
	if out.length() < _nearest_yet - 0.8 or _way.size() != _legs_left:
		_nearest_yet = out.length()
		_legs_left = _way.size()
		_lost_for = 0.0
	else:
		_lost_for += delta
		if _lost_for > PATIENCE:
			_give_up_side(way)
	_feel_in -= delta
	if _feel_in <= 0.0:
		_feel_in = 0.12
		var far := minf(out.length(), 1.9)
		var least := maxf(absf(_detour) - 0.5, 0.0)
		_detour = 2.8 * _side
		for turn: float in TURNS:
			if turn >= least - 0.01 and _open(way.rotated(Vector3.UP, turn * _side), far if turn == 0.0 else 1.6):
				_detour = turn * _side
				break
	return way.rotated(Vector3.UP, _detour)


func _give_up_side(way: Vector3) -> void:
	_lost_for = 0.0
	_nearest_yet = INF
	_side = -_side
	_detour = 0.0
	_sides_tried += 1
	if _sides_tried < 3:
		return
	_sides_tried = 0
	if _way.size() > 2:
		_way.pop_front()
	elif manager.gap_to_player(global_position) > 30.0:
		# Fenced in, and nobody looking: over it.
		global_position = manager.floor_at(global_position + way * 2.5 + Vector3.UP)


func _open(way: Vector3, far: float) -> bool:
	var from := global_position + Vector3.UP * 0.75
	var side := way.cross(Vector3.UP) * 0.28
	for aside: Vector3 in [side, -side]:
		var query := PhysicsRayQueryParameters3D.create(from + aside, from + aside + way * far, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty() and hit["normal"].y < 0.6:
			return false
	return true


# How it looks

## A clip of its own while they stand at something. Walking puts it away again.
func _play(clip: String) -> void:
	if humanoid == null or _gesture == clip or humanoid.is_reacting():
		return
	_gesture = clip
	humanoid.set_player_stance(false, Vector3.ZERO, true)
	humanoid.animate(0.0, 0.0, false, true, false, false)
	humanoid._play_clip(clip)


func _pose(delta: float, stride: Vector3, grounded: bool) -> void:
	if humanoid == null or not visible or _gesture != "" and stride.length() < 0.4 and role != Role.GUARD:
		return
	var pace := stride.slide(Vector3.UP).length()
	var aiming := is_instance_valid(target)
	var left := 1.0 - _reload_left / float(Weapons.spec(GUN)["reload"]) if _reload_left > 0.0 else -1.0
	humanoid.set_sprint_style(false, aiming and _reload_left <= 0.0)
	humanoid.set_player_stance(false, stride, true)
	humanoid.set_weapon_pose(left, _pitch)
	humanoid.animate(delta, pace, pace > 4.0 and not aiming, grounded, false, _weapon != "")
