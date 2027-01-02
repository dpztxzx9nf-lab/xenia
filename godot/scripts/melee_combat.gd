extends Node
## What the player's own body adds to a fight: stamina, the smash that a held swing builds up
## to, and the kick, which works with anything in hand. player.gd still lands the swings; this
## says when they come and how hard, and settles where whoever is knocked away ends up.
##
## Nothing here slows the game's clock. A hit is felt by holding the swing and the boot still
## for a few hundredths of a second, so movement, physics and other players never notice.

const Melee := preload("res://scripts/melee.gd")
const Zombie := preload("res://scripts/zombie.gd")
const FX := preload("res://scripts/combat_fx.gd")
const Sounds := preload("res://scripts/melee_sounds.gd")

const MAX_STAMINA := 100.0
const LIGHT_COST := 4.0
const HEAVY_COST := 28.0
const KICK_COST := 22.0
const REGEN_DELAY := 0.70
const REGEN := 45.0  # A second.
## Open-world running. Matches and the gym leave these alone: they have no survival kit.
const SPRINT_DRAIN := 8.0  # A second of an ordinary sprint.
const TAC_DRAIN := 16.0  # And of a tactical one.
const VAULT_COST := 7.0
const CLIMB_COST := 13.0
const WINDED_UNTIL := 22.0  # After the tank is empty, a sprint waits until this much is back.

## A press let go before this is a light swing.
const HOLD_FOR := 0.18
## A press this near the end of a swing is kept for the next one.
const BUFFER := 0.30
## Seconds a full wind-up can be held before it goes by itself.
const FULL_HOLD := 0.45
const SMASH_POWER := Vector2(1.25, 2.0)  # Barely drawn back, and all the way.

const KICK_TIME := 0.42
const KICK_LANDS := 0.13
const KICK_AGAIN := 0.70
const KICK_KEPT := 0.25  # Seconds a press waits for the body to be free.
const KICK_REACH := 2.1
const KICK_ARC := 40.0  # Degrees either side of the aim.
const KICK_MOST := 3
const SHOVE_ARC := 80.0  # The same with Make room,
const SHOVE_MOST := 8
const SHOVE_REACH := 2.5
const KICK_DAMAGE := 0.35
## Against doors and fences: two for a sound door, one for a weakened one or any fence.
const KICK_FORCE := 1.6
const KICK_LUNGE := 0.10

const HITSTOP := Vector2(0.036, 0.050)
## Heavy connects: a grounded micro-freeze. Never Engine.time_scale, never the tree pause.
const HEAVY_HITSTOP := Vector2(0.032, 0.045)

const FLIGHT := 0.75  # Seconds that someone knocked away is followed.
const SLAM_BEFORE := 0.45
const SLAM_DAMAGE := 0.6
const SLAM_GAP := 0.62  # From their middle to the wall.
const BARREL_GAP := 0.80
const BARREL_BLOW := 5.0

var stamina := MAX_STAMINA
## Open-world food and chill change how quickly stamina comes back.
var regen_scale := 1.0
## True after a sprint emptied the tank, until WINDED_UNTIL is back.
var winded := false
var smashing := false  # While net_swing tells of a smash.
var winding := false
var charge := 0.0
## Seconds since there was last too little for something, for the bar.
var refused_ago := 99.0

# Told as counts, for the bar and the checks.
var hitstops := 0
var last_hitstop := 0.0
## True while the last hit-stop left the game clock and the tree running.
var hitstop_safe := true
var punches := 0
var sparks := 0
var slams := 0
var detonations := 0
var kicks := 0
var smashes := 0
var cues: Dictionary[String, int] = {}

var _player: CharacterBody3D
var _rest := 0.0
var _press := -1.0  # Seconds since the press now waiting to become something, or below zero.
var _let_go := false
var _drawn := -1.0  # Seconds the next swing has been drawing back under the button, or below zero.
var _full_for := 0.0
var _smash_power := 0.0  # Of the smash on its way, or 0.
var _seen_tick := 0
var _kind := ""
var _kick_at := -1.0
var _kick_held := 0.0  # Hitstop still to run on the boot.
var _kick_landed := false
var _kick_wait := 0.0
var _kick_wanted := 0.0
var _flung: Array[Dictionary] = []


func setup(player: CharacterBody3D) -> void:
	name = "Brawl"
	_player = player


# Stamina

func max_stamina() -> float:
	return MAX_STAMINA * SkillTrees.modifier("sprint_stamina_mult")


func regen_rate() -> float:
	return REGEN * SkillTrees.modifier("sprint_regen_mult")


func refresh_pool() -> void:
	var want := max_stamina()
	if stamina >= MAX_STAMINA - 0.01:
		stamina = want
	else:
		stamina = minf(stamina, want)


func spend(amount: float) -> void:
	stamina = maxf(0.0, stamina - amount)
	_rest = REGEN_DELAY
	if stamina <= 0.0:
		winded = true


## Whether this body can still break into a run. Matches never ask.
func can_run() -> bool:
	return not winded and stamina > 0.0


## A second of running in the open world. Ordinary sprint, then the tactical burst.
func spend_run(delta: float, tactical: bool, drain := 1.0) -> void:
	spend((TAC_DRAIN if tactical else SPRINT_DRAIN) * delta * drain)
	if stamina <= 0.0:
		winded = true


## A vault or a mantle. What is left is spent; a climb is never refused for want of it.
func spend_climb(vault: bool) -> void:
	spend(VAULT_COST if vault else CLIMB_COST)


func recover(amount: float) -> void:
	stamina = minf(stamina + amount, maxf(stamina, max_stamina()))


## What a swing or a kick takes out of this player.
static func costs(amount: float) -> float:
	return amount * SkillTrees.modifier("swing_cost_mult")


func _afford(amount: float) -> bool:
	if stamina >= amount:
		return true
	refused_ago = 0.0
	return false


# Swings

## Every step with a hand weapon out and nothing in the way of using it. A tap swings, and a
## press that is held draws back for a smash.
func tick_weapon(delta: float) -> void:
	_seen_tick = Engine.get_physics_frames()
	if _kind != _player.weapon:
		drop()
		_kind = _player.weapon
	var down := Input.is_action_pressed("attack")
	if winding:
		_wind(delta, down)
		return
	if Input.is_action_just_pressed("attack") and _player._fire_cd < BUFFER:
		_press = 0.0
		_let_go = false
	elif _press >= 0.0:
		_press += delta
	if _press < 0.0:
		return
	_let_go = _let_go or not down
	if _player._fire_cd > 0.0 or _kick_at >= 0.0:
		return
	if _let_go:
		_press = -1.0
		_light()
	elif _press < HOLD_FOR:
		# It goes back at once, so letting go has only the blow left to wait for.
		if _drawn < 0.0:
			_drawn = 0.0
			_player.humanoid.draw_back()
		else:
			_drawn = minf(_drawn + delta, Melee.drawn_back(_player.weapon, _player.humanoid.swing_side()))
	elif stamina < costs(HEAVY_COST):
		# Too tired to smash, a held press just keeps swinging.
		if _press >= HOLD_FOR:
			refused_ago = 0.0
			_light()
	elif _press >= HOLD_FOR:
		_press = -1.0
		winding = true
		_drawn = -1.0
		charge = 0.0
		_full_for = 0.0
		_player.humanoid.wind_up(0.0)


func _light() -> void:
	_smash_power = 0.0
	spend(costs(LIGHT_COST))
	_player._swing_weapon(maxf(0.0, _drawn), _drawn >= 0.0)
	_drawn = -1.0


func _wind(delta: float, down: bool) -> void:
	if not down:
		_release()
		return
	_rest = REGEN_DELAY
	var before := charge
	charge = minf(1.0, charge + delta / Melee.wind_time(_player.weapon))
	_player.humanoid.wind_up(charge)
	if charge < 1.0:
		return
	if before < 1.0:
		_sound("ready", _player.global_position + _player._movement_up() * 1.4)
		_punch(0.006, 0.0, 14.0)
	_full_for += delta
	if _full_for >= FULL_HOLD:
		_release()


func _release() -> void:
	winding = false
	_smash_power = lerpf(SMASH_POWER.x, SMASH_POWER.y, charge)
	charge = 0.0
	smashes += 1
	spend(costs(HEAVY_COST))
	_player._fire_cd = Melee.cycle(_player.weapon, Melee.HEAVY) * (1.0 - Melee.COCKED)
	_player._strike_in = Melee.smash_contact(_player.weapon)
	WorldStimuli.gunshot(_player.weapon, _player.global_position, true, _player)
	smashing = true
	_player.net_swing.emit()
	smashing = false
	_player.humanoid.smash()


## Forget the swing being drawn back or waited for.
func drop() -> void:
	if (winding or _drawn >= 0.0) and _player.humanoid:
		_player.humanoid.unwind()
	winding = false
	_drawn = -1.0
	charge = 0.0
	_press = -1.0
	_smash_power = 0.0


## The kind of blow now landing. A smash lands once.
func take_blow() -> int:
	return Melee.How.SMASH if _smash_power > 0.0 else Melee.How.SWING


## What the blow's damage is multiplied by.
func power(how: int) -> float:
	var worth := _smash_power if how == Melee.How.SMASH else 1.0
	_smash_power = 0.0
	return worth


## Whether a vest or helmet is still on.
func is_plated(node: Node) -> bool:
	return node is Zombie and node.armor_stage.any(func(stage: int) -> bool: return stage < Zombie.Gear.Stage.GONE)


## A blow has landed on somebody.
func struck(node: Node, how: int, plated: bool, first: bool) -> void:
	var at: Vector3 = _player.combat_target_center(node)
	var up: Vector3 = _player._movement_up()
	var along := _ahead()
	if plated:
		var toward: Vector3 = (_player.global_position - node.global_position).slide(up).normalized()
		FX.armor_spark(_player.get_parent(), at + toward * 0.24, toward + up * 0.35)
		sparks += 1
	elif node is Node3D:
		var feet: Vector3 = (node as Node3D).global_position
		var metal: bool = _player.weapon in ["crowbar", "iron_club", "camp_hatchet", "fire_axe", "sledgehammer", "shovel"]
		FX.melee_impact(_player.get_parent(), feet + up * 0.04, along + up * 0.25, metal)
		if first:
			_sound("crunch", at)
	if first:
		if plated:
			_sound("smash_metal" if how == Melee.How.SMASH else "clang", at)
		elif how != Melee.How.SWING:
			_sound("smash_flesh" if how == Melee.How.SMASH else "kick_thud", at)
			_sound("heavy_thud", at)
	if how != Melee.How.SWING and node is Zombie:
		_heavy_connect(node, along)
		_follow(node, how)


## A blow has landed on something that is not alive.
func met(hit: Dictionary, how: int) -> void:
	if how != Melee.How.SMASH:
		return
	var thing: Object = hit.get("collider")
	var surface := "" if not is_instance_valid(thing) else String(thing.get_meta(&"surface", ""))
	if surface == "":
		surface = FX.surface_at(_player.get_parent(), hit["position"], hit["normal"], thing)
	_sound("smash_metal" if surface == "metal" else ("smash_wood" if surface == "wood" else "wall_slam"), hit["position"])


## How long a hit holds the swing still. Always short enough to be felt rather than seen.
## Heavy blows sit in 25–45 ms. The clock and the network loop keep running.
func hitstop(seconds: float) -> float:
	var span := HEAVY_HITSTOP if _heavy_blow() else HITSTOP
	last_hitstop = clampf(seconds, span.x, span.y)
	hitstops += 1
	punches += 1  # player._bite shakes the view along with it.
	hitstop_safe = is_equal_approx(Engine.time_scale, 1.0) and not get_tree().paused
	_dip_swing(last_hitstop)
	return last_hitstop


func _heavy_blow() -> bool:
	return is_instance_valid(_player) and int(_player._how) != Melee.How.SWING


## Local animation dip only: the swing crawls for the hit-stop, then returns. Physics stays live.
func _dip_swing(seconds: float) -> void:
	if not is_instance_valid(_player) or _player.humanoid == null:
		return
	var body: Node = _player.humanoid
	if body.has_method("catch_swing"):
		body.catch_swing(seconds)
	var anim: Variant = body.get("_anim")
	if anim is AnimationPlayer:
		var player := anim as AnimationPlayer
		var was := player.speed_scale
		player.speed_scale = minf(was, 0.18)
		get_tree().create_timer(seconds).timeout.connect(func() -> void:
			if is_instance_valid(player):
				player.speed_scale = was if was > 0.01 else 1.0
		)


## Directional camera punch and a readable stagger on a heavy connect. Knock and damage stay
## with the blow that already landed.
func _heavy_connect(node: Node, along: Vector3) -> void:
	var up: Vector3 = _player._movement_up()
	var away := along.slide(up)
	if away.length_squared() < 0.0001:
		away = _ahead()
	else:
		away = away.normalized()
	var side := 1.0
	if node is Node3D:
		var right := away.cross(up)
		side = 1.0 if (node as Node3D).global_position.dot(right) >= _player.global_position.dot(right) else -1.0
	_punch(0.020, 0.016 * side, 12.0)
	var rig: Variant = _player.camera_rig
	if rig != null and rig.get("_punch") != null and rig._punch.has_method("strike_impact"):
		rig._punch.strike_impact(1.35)
	if node is Zombie and not node.dead:
		if node.hit_dir.length_squared() < 0.001:
			node.hit_dir = away
		if node.humanoid and node.humanoid.has_method("stumble"):
			node.humanoid.stumble()


func _punch(pitch: float, yaw: float, recover: float) -> void:
	if _player.camera_rig and _player.camera_rig.has_method("add_shake"):
		_player.camera_rig.add_shake(pitch, yaw, recover)
		punches += 1


func _sound(cue: String, at: Vector3) -> void:
	cues[cue] = cues.get(cue, 0) + 1
	Sounds.play(cue, at)


# The kick

## Where kicks are allowed.
func has_kick() -> bool:
	return true


## True if this press is a kick, whatever else shares its key. With a controller the button
## does its other job while aiming a gun, but not for somebody who is being held.
func wants_kick(event: InputEvent) -> bool:
	return has_kick() and event.is_action_pressed("kick") and not event.is_echo() and _player.is_physics_processing() \
			and not (event is InputEventJoypadButton and _player.is_aiming() and not _player.is_gripped())


func _unhandled_input(event: InputEvent) -> void:
	if not _locked() and wants_kick(event):
		_kick_wanted = KICK_KEPT


func _locked() -> bool:
	return Boot.map_open or _player.chat_controls_locked or _player.overlay_locked or _player.match_controls_locked \
			or _player.dying or _player.health <= 0.0 or not _player.is_physics_processing()


func _free_to_kick() -> bool:
	return _kick_wait <= 0.0 and _player.traversal == null and _player._strike_in < 0.0 \
			and not (_player.movement_tech and _player.movement_tech.busy())


func kick() -> void:
	drop()
	kicks += 1
	spend(costs(KICK_COST))
	_kick_at = 0.0
	_kick_held = 0.0
	_kick_landed = false
	_kick_wait = KICK_AGAIN
	_player._fire_cd = maxf(_player._fire_cd, 0.30)
	var up: Vector3 = _player._movement_up()
	var ahead := _ahead()
	Boot.face_direction(_player, up, ahead)
	if _player.is_on_floor():
		_player.velocity += ahead * 1.6
	_player.humanoid.kick_out()
	_sound("kick_whoosh", _player.global_position + up)
	WorldStimuli.sound(WorldStimuli.Kind.SWING, _player.global_position, WorldStimuli.SWING_RADIUS, _player)
	_player.net_kick.emit()


## 0 to 1 through a kick, or below zero.
func kick_phase() -> float:
	return -1.0 if _kick_at < 0.0 else clampf(_kick_at / KICK_TIME, 0.0, 1.0)


## How far the eye leans into the kick, in metres.
func lunge() -> float:
	var at := kick_phase()
	return 0.0 if at < 0.0 else KICK_LUNGE * smoothstep(0.05, 0.32, at) * (1.0 - smoothstep(0.45, 1.0, at))


func _ahead() -> Vector3:
	var up: Vector3 = _player._movement_up()
	var ahead: Vector3 = _player.cam_forward.slide(up)
	return ahead.normalized() if ahead.length() > 0.001 else (-_player.global_basis.z).slide(up).normalized()


func _land_kick() -> void:
	var up: Vector3 = _player._movement_up()
	var ahead := _ahead()
	var reached: Array = []
	var shoves := SkillTrees.modifier("shove_bonus") > 0.0
	var reach := SHOVE_REACH if shoves else KICK_REACH
	var arc := deg_to_rad(SHOVE_ARC if shoves else KICK_ARC)
	for node in _player.combat_targets():
		if not is_instance_valid(node) or node is not Zombie or node.dead:
			continue
		var gap: Vector3 = node.global_position - _player.global_position
		var flat := gap.slide(up)
		var off := ahead.angle_to(flat) if flat.length() > 0.05 else 0.0
		if gap.length() <= reach and off <= arc and not _player._behind_wall(node):
			reached.append([off, node])
	reached.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_player._how = Melee.How.KICK
	var total := 0.0
	for i in mini(reached.size(), SHOVE_MOST if shoves else KICK_MOST):
		var node: Node = reached[i][1]
		var plated := is_plated(node)
		var dealt: float = _player._hurt_combat_target(node, KICK_DAMAGE, Zombie.Zone.MELEE, "kick")
		if dealt > 0.0:
			total += dealt
			struck(node, Melee.How.KICK, plated, i == 0)
	var solid := total > 0.0
	if solid:
		_player._mark_hit(Zombie.Zone.MELEE, total)
	else:
		if _player._strike_barrel_ahead(_player.global_position + up * 0.7, ahead, KICK_REACH, KICK_FORCE):
			solid = true
			_sound("kick_thud", _player.global_position + ahead * 0.8)
			FX.dust(_player.get_parent(), _player.global_position + ahead * 0.8, 0.25)
		else:
			var hit: Dictionary = _player._break_ahead(ahead, KICK_REACH - 0.3, KICK_FORCE)
			if hit.is_empty():
				hit = _player._world_hit(_player.global_position + up * 0.9, ahead, 1.2)
			if not hit.is_empty():
				solid = true
				_sound("kick_thud", hit["position"])
				FX.dust(_player.get_parent(), hit["position"], 0.25)
	if solid:
		_kick_held = hitstop(0.045)
		if _player.camera_rig and _player.camera_rig.has_method("add_shake"):
			_player.camera_rig.add_shake(0.030, -0.010, 10.0)
	_player._how = Melee.How.SWING


# Whoever has been knocked away

func _follow(node: Node3D, how: int) -> void:
	var up: Vector3 = _player._movement_up()
	var way := (node.global_position - _player.global_position).slide(up)
	way = way.normalized() if way.length() > 0.05 else _ahead()
	var blow := Melee.blow(_player.weapon, how)
	var heavy: bool = node.kind >= Zombie.Kind.BRUTE
	_flung = _flung.filter(func(row: Dictionary) -> bool: return row["node"] != node)
	_flung.append({"node": node, "at": node.global_position, "way": way, "age": 0.0, "slammed": false,
		"speed": float(blow["knock"]) * (0.3 if heavy else 1.0), "until": 0.15 if heavy else SLAM_BEFORE})


func _tick_flung(delta: float) -> void:
	for i in range(_flung.size() - 1, -1, -1):
		var row := _flung[i]
		row["age"] += delta
		if row["age"] > FLIGHT or not is_instance_valid(row["node"]):
			_flung.remove_at(i)
			continue
		var node: Node3D = row["node"]
		row["speed"] = move_toward(row["speed"], 0.0, 18.0 * delta)
		if node.dead:
			# The body falls by itself. What it carried still goes on.
			row["at"] += row["way"] * float(row["speed"]) * delta
		else:
			row["at"] = node.global_position
		if _meets_barrel(row):
			_flung.remove_at(i)
		elif not node.dead and not row["slammed"] and float(row["age"]) <= float(row["until"]):
			row["slammed"] = _meets_wall(row, node)


func _meets_barrel(row: Dictionary) -> bool:
	var up: Vector3 = _player._movement_up()
	for barrel in get_tree().get_nodes_in_group("barrels"):
		if barrel.get("dead") or barrel.get("light") is Light3D:
			continue  # Lamps are in that group too, so that shots find them.
		var gap: Vector3 = barrel.global_position - row["at"]
		var flat := gap.slide(up)
		if flat.length() > BARREL_GAP or absf(gap.dot(up)) > 1.2 or flat.dot(row["way"]) < 0.0:
			continue
		detonations += 1
		_sound("smash_metal", barrel.global_position)
		if _player.match_hit.is_valid():
			_player.match_hit.call(barrel, BARREL_BLOW, Zombie.Zone.BLAST)
		else:
			barrel.take_hit(BARREL_BLOW)
		return true
	return false


func _meets_wall(row: Dictionary, node: Node3D) -> bool:
	var up: Vector3 = _player._movement_up()
	var skip: Array[RID] = [_player.get_rid()]
	for other in _player.combat_targets():
		if other is CollisionObject3D:
			skip.append(other.get_rid())
	var from: Vector3 = row["at"] + up * 1.0
	var ray := PhysicsRayQueryParameters3D.create(from, from + row["way"] * SLAM_GAP, 1, skip)
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or absf((hit["normal"] as Vector3).dot(up)) > 0.5:
		return false
	slams += 1
	_sound("wall_slam", hit["position"])
	FX.dust(_player.get_parent(), hit["position"], 0.5)
	_player._how = Melee.How.SLAM
	_player._strike_breakable(hit, row["way"], KICK_FORCE, &"melee")
	_player._hurt_combat_target(node, SLAM_DAMAGE, Zombie.Zone.MELEE, "kick")
	_player._how = Melee.How.SWING
	_punch(0.008, 0.0, 12.0)
	return true


func _physics_process(delta: float) -> void:
	refused_ago += delta
	_kick_wait = maxf(0.0, _kick_wait - delta)
	_kick_wanted = maxf(0.0, _kick_wanted - delta)
	if _player.dying:
		stamina = max_stamina()
		winded = false
		_kick_at = -1.0
	# Nobody asked for the weapon this step, so it is put away or something is in the way.
	if (winding or _press >= 0.0) and Engine.get_physics_frames() - _seen_tick > 1:
		drop()
	if not winding:
		_rest -= delta
		if _rest <= 0.0:
			stamina = minf(max_stamina(), stamina + regen_rate() * regen_scale * delta)
		if winded and stamina >= WINDED_UNTIL:
			winded = false
	if _kick_at >= 0.0:
		if _kick_held > 0.0:
			_kick_held -= delta
		else:
			_kick_at += delta
		if not _kick_landed and _kick_at >= KICK_LANDS:
			_kick_landed = true
			if not _locked():
				_land_kick()
		if _kick_at >= KICK_TIME:
			_kick_at = -1.0
	if _kick_wanted > 0.0 and not _locked() and _free_to_kick():
		_kick_wanted = 0.0
		if _afford(costs(KICK_COST)):
			kick()
	_tick_flung(delta)
