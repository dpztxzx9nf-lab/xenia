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
const Wounds := preload("res://scripts/raiders/raider_wounds.gd")
const Nerve := preload("res://scripts/raiders/raider_nerve.gd")
const Tactics := preload("res://scripts/raiders/raider_tactics.gd")
const Poses := preload("res://scripts/raiders/raider_poses.gd")
const Torch := preload("res://scripts/tactical_flashlight.gd")

const Role := Meshes.Role
## On their feet, on the ground with a wound, in the hands of a friend, or on their knees with their
## hands up. The order is sent to other players.
enum State { UP, DOWN, HELD, YIELDS }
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
const MEMORY_OF_PEOPLE := 6.0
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
const CRAWL := 0.34
const DRAGS := 2.3  # Bent double, which makes it half of this.
const TREATS := 5.0
const KNEELS := 16.0  # Seconds that one who gave up stays there.
const GIVES_UP_WITHIN := 18.0
const KNOWN_WITHIN := 18.0  # A muffled gun this near is heard for what it is.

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
var state := State.UP
var wounds := Wounds.new()
var nerve := Nerve.new()
var routed := false  # Running, and not looking back.
var unarmed := false
var gave_pack := false
var hands := false  # Both are on a friend.
var struck_arm := false  # Whether the last ray that was asked about met an arm.
var bare := false  # On the world server nobody sees or hears it, so there is only the body that is hit.
var told_at := 0  # When the game that runs it last spoke of it, in milliseconds.
var posted := false  # Never. Whatever goes through the "zombies" group may ask.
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
var _cover := Vector3.INF
var _peek_at := Vector3.INF  # Beside a tall one. Over a low one they only stand up.
var _settled := false
var _hides := false
var _hurries := false  # Looks where it runs, and does not shoot.
var _tends := false
var _rout_left := 0.0
var _kneel_left := KNEELS
var _faces := Vector3.ZERO
var _drag_to := Vector3.INF
var _treated := 0.0
var _crawls_to := Vector3.INF
var _wails := 2.0
var _limps := false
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
	nerve.setup(kind)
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
	_cover += by
	_peek_at += by
	_drag_to += by
	_crawls_to += by
	_goal_was += by


# What others ask of it

func title() -> String:
	return trait_row["title"]


func is_down() -> bool:
	return dead


func is_up() -> bool:
	return not dead and state == State.UP


func is_lying() -> bool:
	return not dead and state in [State.DOWN, State.HELD]


## Once each: whoever goes down again, however it came about, stays there.
func can_be_helped() -> bool:
	return is_lying() and not wounds.seen_to


func limps() -> bool:
	return _limps if replica else wounds.lame(max_health)


func fires_lately() -> bool:
	return fired_for > manager.SHOWN_FOR - 2.0


## Busy with what the crew came for.
func held_up() -> bool:
	return squad is Crew and squad.needs(self)


func has_target() -> bool:
	return not dead and is_instance_valid(target)


func is_firing_at(body: Node3D) -> bool:
	return target == body and _burst > 0


func aim_center() -> Vector3:
	if state in [State.DOWN, State.HELD]:
		return global_position + Vector3.UP * 0.25
	return global_position + Vector3.UP * (0.85 if crouched or state == State.YIELDS else 1.18)


func head_position() -> Vector3:
	if humanoid == null:
		return eye() + Vector3.UP * 0.09
	var bones: Skeleton3D = humanoid._dst
	return bones.global_transform * bones.get_bone_global_pose(bones.find_bone("Head")).origin + Vector3.UP * (0.0 if state in [State.DOWN, State.HELD] else 0.09)


## The player's guns find the skin first; this only says which part that was.
func zone_on_ray(from: Vector3, dir: Vector3, _radius: float) -> int:
	struck_arm = false
	var head := head_position() - from
	if (head - dir * head.dot(dir)).length() < 0.16:
		return Zombie.Zone.HEAD
	if humanoid == null:
		var middle := aim_center() - from
		var high := (from + dir * maxf(middle.dot(dir), 0.0)).y - global_position.y
		return Zombie.Zone.LEGS if high < 0.75 else Zombie.Zone.BODY
	var best := INF  # How far in it meets a part, or else how far past the nearest one it goes.
	var met := 0
	for part: Array in PARTS:
		var a: Vector3 = humanoid._bone_pos(part[0])
		var b: Vector3 = humanoid._bone_pos(part[1])
		var near := Geometry3D.get_closest_points_between_segments(from, from + dir * (head.length() + 4.0), a, b)
		var thick: float = part[2]
		var off := near[0].distance_to(near[1])
		var gap := from.distance_to(near[0]) - sqrt(thick * thick - off * off) if off < thick else 1000.0 + off - thick
		if gap < best:
			best = gap
			met = part[3]
	struck_arm = met == 2
	return Zombie.Zone.LEGS if met == 1 else Zombie.Zone.BODY


## From joint to joint, how thick, and whether that is the trunk, a leg or an arm.
const PARTS: Array[Array] = [
	["pelvis", "neck_01", 0.15, 0],
	["thigh_l", "calf_l", 0.08, 1], ["calf_l", "foot_l", 0.06, 1], ["thigh_r", "calf_r", 0.08, 1], ["calf_r", "foot_r", 0.06, 1],
	["upperarm_l", "lowerarm_l", 0.05, 2], ["lowerarm_l", "hand_l", 0.05, 2], ["upperarm_r", "lowerarm_r", 0.05, 2], ["lowerarm_r", "hand_r", 0.05, 2],
]


## How much more or less than an ordinary one a round does to the part that it has just met.
func round_worth(round: String, zone: int) -> float:
	return Wounds.worth(round, Wounds.part_of(zone, struck_arm))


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
## True if it was the end of them, and not if they only lie there.
func take_hit(amount: float, zone: int = 0, round := "", by_infected := false) -> bool:
	if dead or not is_finite(amount) or amount <= 0.0:
		return false
	var part := Wounds.part_of(zone, struck_arm)
	struck_arm = false
	health = maxf(0.0, health - amount)
	_shaken = 1.1
	if state != State.UP:
		if health <= 0.0:
			die()
			return true
		show_hit(zone)
		return false
	if health <= 0.0:
		if not wounds.survives(amount, max_health, part, by_infected, round):
			die()
			return true
		go_down()
		return false
	wounds.note(self, amount, part, round)
	if wounds.legless(max_health):
		go_down()
		return false
	show_hit(zone)
	return false


## What a hit does to what they were about to do.
func wind(part: int) -> void:
	_burst = 0
	_shot_wait = maxf(_shot_wait, wounds.daze)
	nerve.lose("plate" if part == Wounds.Part.CHEST and wounds.bleed <= 0.0 else "wound")
	if in_cover:
		_peeking = false
		_peek = maxf(_peek, 1.1)
	else:
		_cover_wait = 0.0
	if part != Wounds.Part.CHEST:
		squad.say(Sounds.Bark.HIT, self)


## A round went by close enough to hear.
func round_passed(close: float, by: Node3D, quiet: bool) -> void:
	if not is_up():
		return
	var was := nerve.pinned()
	nerve.duck(close)
	if nerve.pinned() and not was and has_target():
		_burst = 0
		squad.say(Sounds.Bark.PINNED, self)
	if not has_target() and not squad.mood == Patrol.Mood.FIGHT:
		if quiet:
			squad.startled(self, by.global_position)
		else:
			squad.look_into(manager.flat(by.global_position), WorldStimuli.Kind.GUNSHOT)


## On the ground, with something left.
func go_down() -> void:
	health = minf(maxf(health, 0.0) + Wounds.DOWN_HEALTH, Wounds.DOWN_HEALTH)
	wounds.go_down()
	_to(State.DOWN)
	squad.fell(self)
	_wails = randf_range(0.8, 2.0)
	_crawls_to = Vector3.INF


func put_down() -> void:
	if not dead and state == State.HELD:
		_to(State.DOWN)
		_crawls_to = Vector3.INF


## A friend has bandaged them, and they can go on.
func mended() -> void:
	health = max_health * Wounds.MENDED
	wounds.mend(max_health)
	nerve.left = maxf(nerve.left, 0.55)
	_to(State.UP)
	_shot_wait = 2.0
	squad.back(self)


## On their knees, with their things before them.
func yield_now() -> void:
	_to(State.YIELDS)
	_kneel_left = KNEELS
	squad.drop(self)
	speak(Sounds.Bark.YIELD, randi() % (Sounds.LINES[Sounds.Bark.YIELD] as Array).size())
	manager.lay_pack(self)


func rout() -> void:
	routed = true
	_rout_left = Nerve.RUNS_FOR
	in_cover = false
	_go = Vector3.INF
	squad.say(Sounds.Bark.ROUT, self)


func _to(next: State) -> void:
	if next == state:
		return
	var was := state
	state = next
	target = null
	target_seen = false
	in_cover = false
	aiming = false
	crouched = false
	hands = false
	busy_hands = false
	_tends = false
	_burst = 0
	_reload_left = 0.0
	retreat_left = 0.0
	velocity = Vector3.ZERO
	var low := next in [State.DOWN, State.HELD]
	(_hull.shape as CapsuleShape3D).height = 0.66 if low else HEIGHT
	_hull.position.y = 0.33 if low else HEIGHT * 0.5
	if low:
		set_lamp(false)
	if humanoid:
		Poses.change(humanoid, was, next, "" if unarmed or next != State.UP else _weapon)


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
	var lay := state in [State.DOWN, State.HELD]
	if not replica:
		squad.drop(self)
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
	Poses.lie_dead(humanoid, lay)
	Zombie.Wits.Meals.lay(global_position, Zombie.Wits.Meals.PERSON, self, _ends)
	WorldSfx.play_impact("flesh", global_position + Vector3.UP)


# Its head and its feet, wherever they came to lie.
func _ends() -> Array:
	var bones: Skeleton3D = humanoid._dst
	return ["Head", "foot_l"].map(func(bone: String) -> Vector3: return bones.global_transform * bones.get_bone_global_pose(bones.find_bone(bone)).origin)


func _tick_body(delta: float) -> void:
	_dead_for += delta
	if humanoid == null:
		if _dead_for > 2.0:
			queue_free()
		return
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
	wounds.tick(delta)
	if replica:
		_follow(delta)
		return
	_solid_in -= delta
	if _solid_in <= 0.0:
		_solid_in = 0.3
		_solid = manager.is_solid(global_position)
	if not _solid:
		return
	if state != State.UP:
		_lie(delta)
		return
	nerve.tick(delta, float(squad.members.size()) / maxf(squad.tactics.whole, 1.0))
	if wounds.bleed > 0.0:
		health -= wounds.bleed * delta
		if health < 0.3:
			go_down()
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
	if state != State.UP:
		Poses.hold(self, delta, stride)
		return
	humanoid.limp = move_toward(humanoid.limp, 1.0 if limps() else 0.0, delta * 3.0)
	Poses.help(self)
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
	if best != null and not hands:
		_take_on(best)
	elif has_target() and not manager.is_threat(target):
		target = null
	target_seen = best != null and has_target()
	if target_seen:
		_forget = MEMORY if is_infected(target) else MEMORY_OF_PEOPLE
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
	if is_infected(body):
		in_cover = false


## Hit by someone: it knows from where, and turns that way.
func hurt_by(body: Node3D) -> void:
	if not is_up() or not is_instance_valid(body) or not manager.is_threat(body):
		return
	# A muffled shot from far off could have come from anywhere on that side.
	if manager.is_quiet(body) and body != target and float(_notice.get(body.get_instance_id(), 0.0)) < 1.0 and body.global_position.distance_to(global_position) > KNOWN_WITHIN:
		squad.startled(self, body.global_position)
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
	var best := _way_out(from)
	if best.is_finite():
		retreat_left = randf_range(2.8, 3.8)
		in_cover = false
		_go = best
		squad.say(Sounds.Bark.FALL_BACK, self)


## The open ground that leads away from there best, or INF.
func _way_out(from: Vector3) -> Vector3:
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
	return best


# Decisions: where to go, how fast, and whether to keep low.

func _decide(step: float) -> void:
	_hides = false
	_hurries = false
	_tends = false
	hands = false
	_faces = Vector3.ZERO
	var person := has_target() and not is_infected(target)
	if nerve.broken() and not routed and not (squad is Crew and squad.plan) and person:
		if _could_yield() and randf() < 0.75:
			yield_now()
			return
		rout()
	if routed:
		_flee(step)
		return
	if retreat_left > 0.0:
		retreat_left -= step
		_pace = trait_row["run"]
		crouched = false
		aiming = target_seen and _go.distance_to(global_position) < 3.0
		if retreat_left <= 0.0:
			retreat_left = -0.01
		return
	retreat_left -= step
	if squad.tactics.helper == self and not (has_target() and target_seen and is_infected(target)):
		in_cover = false
		_help(step)
		return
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
	if wounds.bleed > 0.0 and _tend(step):
		return
	match squad.mood:
		Patrol.Mood.FIGHT, Patrol.Mood.ALERT:
			_search()
		Patrol.Mood.INSPECT:
			_inspect()
		_:
			_walk_route()


## The one who has them is there, and there is nobody to get them out of it.
func _could_yield() -> bool:
	if not target_seen or target.global_position.distance_to(global_position) > GIVES_UP_WITHIN:
		return false
	return health < max_health * 0.5 or squad.members.size() < 2


func _flee(step: float) -> void:
	aiming = false
	crouched = false
	in_cover = false
	_hurries = true
	_pace = trait_row["run"]
	_rout_left -= step
	if not unarmed and has_target() and _could_yield() and target.global_position.distance_to(global_position) < 9.0 and randf() < 0.12:
		yield_now()
		return
	var from := seen_at if seen_at.is_finite() else global_position + _look
	if not _go.is_finite() or _go.distance_to(global_position) < 2.0 or _stuck > 1.0:
		_go = _way_out(from)
	if unarmed:
		if _rout_left < -20.0 or manager._gap_to_bodies(global_position) > 60.0:
			manager.slip_away(self)
	elif _rout_left <= 0.0:
		routed = false
		nerve.left = Nerve.COLLECTS


## Winds something round it. False if this is no moment for that.
func _tend(step: float) -> bool:
	if target_seen:
		return false
	_go = Vector3.INF
	_tends = true
	_hides = true
	crouched = true
	aiming = false
	wounds.bandage += step
	if wounds.bandage >= Wounds.BANDAGE:
		wounds.bandage = 0.0
		wounds.bleed = 0.0
	return true


## To a friend on the ground, behind something with them, and then to the wound.
func _help(step: float) -> void:
	var friend: Node3D = squad.tactics.patient
	if not is_instance_valid(friend):
		return
	aiming = false
	var to := (friend.global_position - global_position).slide(Vector3.UP)
	if friend.state == State.DOWN:
		_go = friend.global_position
		_pace = trait_row["run"]
		_hurries = to.length() > 2.5
		crouched = not _hurries
		if to.length() < 1.3:
			_drag_to = _shelter(friend)
			_treated = 0.0
			friend._to(State.HELD)
		return
	hands = true
	crouched = true
	_faces = to
	if _drag_to.is_finite() and (_drag_to - global_position).slide(Vector3.UP).length() > 0.8 and _stuck < 2.5:
		_go = _drag_to
		_pace = DRAGS
		return
	_drag_to = Vector3.INF
	_go = Vector3.INF
	_treated += step
	if _treated >= TREATS:
		squad.tactics.patient = null
		squad.tactics.helper = null
		friend.mended()
		squad.say(Sounds.Bark.MENDED, self)


func _shelter(friend: Node3D) -> Vector3:
	if not squad.foe_at.is_finite() or squad.mood != Patrol.Mood.FIGHT:
		return Vector3.INF
	var from: Vector3 = manager.stand(squad.foe_at)
	# Out of sight where they lie already.
	if not _ray(friend.global_position + Vector3.UP * 0.5, from + Vector3.UP * 1.45, _foe()).is_empty():
		return Vector3.INF
	var place := _find_cover(from, friend.global_position)
	if place.is_finite():
		return place
	var out := _way_out(from)
	return global_position + (out - global_position).limit_length(7.0) if out.is_finite() else Vector3.INF


# On the ground, in a friend's hands or on their knees.
func _lie(delta: float) -> void:
	var stride := Vector3.ZERO
	match state:
		State.DOWN:
			wounds.down_for += delta
			if wounds.down_for > Wounds.BLED_OUT:
				manager.bled_out(self)
				return
			_wails -= delta
			if _wails <= 0.0:
				_wails = randf_range(6.0, 10.0)
				if not squad.members.is_empty():
					squad.say(Sounds.Bark.DOWN, self)
				elif wounds.down_for > 1.5 and manager.person_near(self, GIVES_UP_WITHIN):
					yield_now()
					return
				if not _crawls_to.is_finite() and squad.foe_at.is_finite():
					var from: Vector3 = manager.stand(squad.foe_at)
					_crawls_to = _find_cover(from, global_position)
					if not _crawls_to.is_finite():
						_crawls_to = _way_out(from)
			if _crawls_to.is_finite():
				var out := (_crawls_to - global_position).slide(Vector3.UP)
				if out.length() > 0.5:
					stride = out.normalized() * CRAWL * (1.0 + 0.5 * sin(wounds.down_for * 4.0))
					_turn_to(out, delta * 0.3)
		State.HELD:
			var friend: Node3D = squad.tactics.helper
			if squad.tactics.patient != self or not is_instance_valid(friend) or not friend.is_up():
				put_down()
				return
			var out := (global_position - friend.global_position).slide(Vector3.UP)
			out = out.normalized() if out.length() > 0.05 else friend._look
			_turn_to(out * Poses.FEET_AHEAD, delta)
			var goal := friend.global_position + out * Poses.ARMS_LENGTH
			stride = ((goal - global_position) * 8.0).slide(Vector3.UP).limit_length(2.5)
		State.YIELDS:
			_kneel_left -= delta
			if _kneel_left <= 0.0:
				unarmed = true
				_to(State.UP)
				routed = true
				_rout_left = Nerve.RUNS_FOR
				return
	velocity = stride + Vector3.UP * (-0.5 if is_on_floor() else velocity.y - GRAVITY * delta)
	move_and_slide()
	_pose(delta, get_real_velocity().slide(Vector3.UP), true)


func _turn_to(way: Vector3, delta: float) -> void:
	var now := -global_basis.z
	var turn := now.signed_angle_to(way.slide(Vector3.UP).normalized(), Vector3.UP)
	Boot.face_direction(self, Vector3.UP, now.rotated(Vector3.UP, clampf(turn, -TURN * delta, TURN * delta)))
	_look = -global_basis.z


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
	if squad.hides_for > 0.0:
		if not _cover.is_finite() or _cover.distance_to(global_position) > 12.0:
			_cover = _find_cover(at, global_position)
		_go = _cover if _cover.is_finite() and _cover.distance_to(global_position) > 0.8 else Vector3.INF
		_pace = trait_row["run"]
		crouched = not _go.is_finite()
		_face(at - global_position)
		return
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
	if squad.tactics.flanker == self:
		_flank(at, away, gap)
		return
	if squad.tactics.pusher == self:
		_push(at, away, gap)
		return
	_fight_from_cover(step, at, away, gap)


## Round the side and out of their sight, while the others keep them busy.
func _flank(at: Vector3, away: Vector3, gap: float) -> void:
	in_cover = false
	crouched = false
	var others := Vector3.ZERO
	for one: Node3D in squad.members:
		if one != self:
			others += (one.global_position - at).slide(Vector3.UP).normalized()
	var side: float = squad.tactics.side
	if others.length() > 0.1 and others.normalized().signed_angle_to(away, Vector3.UP) * side > 1.25 or _stuck > 1.5:
		squad.tactics.flanker = null
		_cover_wait = 0.0
		return
	_go = at + away.rotated(Vector3.UP, side * 0.6) * clampf(gap * 0.92, 14.0, 34.0)
	_pace = trait_row["run"]
	_hurries = true


func _push(at: Vector3, away: Vector3, gap: float) -> void:
	in_cover = false
	crouched = false
	if gap > float(trait_row["far"]):
		_go = at
		_pace = trait_row["run"]
		_hurries = gap > float(trait_row["reach"])
	else:
		_go = at + away.rotated(Vector3.UP, _side * 0.5) * float(trait_row["near"])
		_pace = trait_row["walk"]


func _fight_from_cover(step: float, at: Vector3, away: Vector3, gap: float) -> void:
	_cover_wait -= step
	if in_cover and not _settled:
		_go = _cover
		_pace = trait_row["run"]
		_hurries = _cover.distance_to(global_position) > 2.5
		crouched = false
		if (_cover - global_position).slide(Vector3.UP).length() < 0.7 or _stuck > 1.0:
			_settled = true
			_go = Vector3.INF
			_peek = 0.0
			_peeking = true  # Turned over at once, so that it starts behind it.
		return
	if in_cover:
		_stay_in_cover(step, at)
		return
	# One of them looks at a time. It costs.
	if _cover_wait <= 0.0 and Engine.get_physics_frames() > manager.looked_at:
		manager.looked_at = Engine.get_physics_frames()
		_cover_wait = randf_range(6.0, 9.0)
		# From too far off, each new place is nearer.
		var on := clampf(gap - float(trait_row["far"]), 0.0, 11.0) if not nerve.shaken() else -3.0
		var place := _find_cover(at, global_position - away * on)
		if place.is_finite():
			in_cover = true
			_settled = false
			_cover = place
			_go = place
			return
		_cover_wait = randf_range(1.6, 2.6)
	_fight_in_the_open(at, away, gap)


## Down behind it, up or out for a burst, and back again. Rounds that pass close keep them there.
func _stay_in_cover(step: float, at: Vector3) -> void:
	_peek -= step
	if nerve.pinned() or wounds.daze > 0.0:
		_peeking = false
		_peek = maxf(_peek, 0.5)
	elif _peek <= 0.0:
		_peeking = not _peeking
		_peek = randf_range(1.9, 2.8) if _peeking else randf_range(0.9, 1.7)
		if nerve.shaken():
			_peek *= 0.6 if _peeking else 1.8
		# They have come round it.
		if not _peeking and _ray(_cover + Vector3.UP * 0.65, at + Vector3.UP * 1.45, target).is_empty():
			in_cover = false
			_cover_wait = 0.0
			return
	_hides = not _peeking or _reload_left > 0.0
	if wounds.bleed > 0.0 and not target_seen and _tend(step):
		return
	crouched = _hides and not _peek_at.is_finite()
	if _peek_at.is_finite():
		_go = _cover if _hides else _peek_at
		_pace = trait_row["walk"]
	if _cover_wait <= 0.0 and not nerve.shaken() and not nerve.pinned():
		in_cover = false


## No cover here: each to their own way of not being where the next round goes.
func _fight_in_the_open(at: Vector3, away: Vector3, gap: float) -> void:
	crouched = nerve.pinned()
	if not target_seen:
		_go = at
		_pace = trait_row["walk"]
		return
	match role:
		Role.SCOUT:
			# Round to the side, quickly, and then in and out.
			var wanted := lerpf(trait_row["near"], trait_row["far"], 0.5)
			_go = at + away.rotated(Vector3.UP, _side * (0.75 if gap < 30.0 else 0.45)) * wanted
			_pace = trait_row["run"] if _burst <= 0 and _reload_left <= 0.0 and _shot_wait > 0.35 else trait_row["walk"]
			return
		Role.BREACHER:
			if nerve.shaken():
				_go = global_position + away * 4.0
				_pace = trait_row["walk"]
			else:
				_go = at if gap > float(trait_row["far"]) else at + away.rotated(Vector3.UP, _side * 0.5) * float(trait_row["near"])
				_pace = trait_row["run"] if gap > float(trait_row["far"]) else trait_row["walk"]
			return
	_pace = trait_row["walk"]
	if gap > float(trait_row["far"]):
		_go = at
		_pace *= 1.2
	elif gap < float(trait_row["near"]) * 0.6:
		_go = global_position + away * 4.0
	elif _side_left > 1.3:
		_go = Vector3.INF
		crouched = true
	else:
		_go = global_position + away.cross(Vector3.UP) * _side * 3.0


## Something to keep between them and there, the nearest to `middle`: low enough to shoot over when
## standing up, or a corner to step out from. Sets `_peek_at` for the latter.
func _find_cover(from: Vector3, middle: Vector3) -> Vector3:
	_peek_at = Vector3.INF
	var foe := _foe()
	var muzzle := from + Vector3.UP * 1.45
	for i in 26:
		var place := middle + Vector3.FORWARD.rotated(Vector3.UP, i * 2.39996) * (1.0 + sqrt(i) * 2.3)
		if place.distance_to(from) < float(trait_row["near"]) * 0.6 or squad.members.any(func(one: Node3D) -> bool: return one != self and (one.global_position.distance_to(place) < 1.6 or one.in_cover and one._cover.distance_to(place) < 1.6)):
			continue
		var low := _ray(place + Vector3.UP * 0.65, muzzle, foe)
		if low.is_empty() or place.distance_to(low["position"]) > 2.4:
			continue
		var aside := (from - place).cross(Vector3.UP).normalized()
		if not _can_get_to(place, aside):
			continue
		if _ray(place + Vector3.UP * 1.5, muzzle, foe).is_empty():
			return place
		for out: float in [1.1, -1.1, 1.8, -1.8, 2.4, -2.4]:
			var step_out := place + aside * out
			if _ray(step_out + Vector3.UP * 1.5, muzzle, foe).is_empty() and _ray(place + Vector3.UP * 0.9, step_out + Vector3.UP * 0.9).is_empty():
				_peek_at = step_out
				return place
	return Vector3.INF


## Whoever is not to count as something in the way of their own eyes.
func _foe() -> Node3D:
	if is_instance_valid(target):
		return target
	return squad.foe if is_instance_valid(squad.foe) else null


## Straight there, or round one end of what it is behind.
func _can_get_to(place: Vector3, aside: Vector3) -> bool:
	var here := global_position + Vector3.UP * 0.9
	var there := place + Vector3.UP * 0.9
	if _ray(here, there).is_empty():
		return true
	for out: float in [2.3, -2.3]:
		if _ray(here, there + aside * out).is_empty() and _ray(there + aside * out, there).is_empty():
			return true
	return false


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
	var speed := _pace * (0.5 if crouched else 1.0) * (Wounds.LIMPS if limps() else 1.0)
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
	if _faces != Vector3.ZERO:
		facing = _faces
	elif (_hurries or _tends) and has_target():
		facing = stride if stride.length() > 0.4 else _look
	elif has_target() and (target_seen or seen_at.is_finite()) and not (running and retreat_left > 0.0):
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
		_look = -global_basis.z if has_target() or _faces != Vector3.ZERO or stride.length() > 0.4 else _look
	if _hurries:
		aiming = false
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
	if busy_hands or hands or _tends or routed or unarmed or _hurries or (not has_target() or not target_seen) and not _marks() and not _presses():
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
	if _shot_wait > 0.0 or _track < _react or absf(_turned) > 0.2 or _hides or wounds.daze > 0.0:
		return
	if _aim_at().distance_to(global_position) > float(trait_row["reach"]):
		return
	if _burst <= 0:
		if has_target() and not is_infected(target) and squad.firing_at(target, self) >= Patrol.MOST_FIRING or _friend_in_line():
			_shot_wait = 0.3
			return
		if _presses():
			# Only where a round gets somewhere near them.
			var wall := _ray(eye(), _aim_at(), target)
			if not wall.is_empty() and (wall["position"] as Vector3).distance_to(_aim_at()) > 3.5:
				_shot_wait = 0.5
				return
		_burst = randi_range(trait_row["burst"][0], trait_row["burst"][1])
	fire()


func _marks() -> bool:
	return mark.is_finite() and not (has_target() and target_seen)


## Nobody to be seen, but they went out of sight just there.
func _presses() -> bool:
	return not target_seen and not _marks() and has_target() and not is_infected(target) and role != Role.BREACHER and seen_at.is_finite()


func _aim_at() -> Vector3:
	if _marks():
		return mark
	return seen_at + Vector3.UP * 1.2 if _presses() else chest_of(target)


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
	if wounds.arm_left > 0.0:
		wide *= 1.6
	wide *= 1.0 + 0.8 * nerve.pin
	if _presses():
		wide *= 1.5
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
	var flags := int(crouched) | int(aiming) << 1 | int(lamp_on) << 2 | int(_reload_left > 0.0) << 3 | int(_throws) << 4 | int(state) << 5 | int(limps()) << 7 | int(hands or _tends) << 8 | int(unarmed) << 9
	return [raider_id, role, number, snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01), snappedf(rotation.y, 0.01), snappedf(pitch, 0.01), snappedf(health, 0.1), flags]


func accept(row: Array) -> void:
	target_position = manager.scene_of(Vector3(row[3], row[4], row[5]))
	if target_position.distance_to(global_position) > 12.0:
		global_position = target_position
	target_yaw = row[6]
	pitch = clampf(row[7], -0.8, 0.8)
	health = clampf(row[8], 0.1, max_health)
	var flags := int(row[9])
	unarmed = flags & 512 != 0
	_to(((flags >> 5) & 3) as State)
	if state == State.YIELDS:
		manager.lay_pack(self)
	_limps = flags & 128 != 0
	hands = flags & 256 != 0
	crouched = flags & 1 != 0
	aiming = flags & 2 != 0
	set_lamp(flags & 4 != 0, flags & 16 != 0)
	var reloads := flags & 8 != 0
	if not reloads:
		_reload_left = 0.0
	elif _reload_left <= 0.0:
		_reload_left = _reload_whole
	_reload_left = maxf(0.0, _reload_left - 0.1)
