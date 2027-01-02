extends CharacterBody3D

# Walk / sprint / jump on a sphere. Gravity pulls toward the planet center.

static var WALK_SPEED := 3.6
static var SPRINT_SPEED := 7.8
# Call of Duty style tactical sprint: double-tap Shift while moving.
static var TAC_SPRINT_SPEED := 10.0
static var TAC_SPRINT_TIME := 4.5
const TAC_RECOVER_TIME := 3.5  # seconds from spent to fresh, while not in a tactical sprint
const TAC_LEAST := 1.2  # seconds of it that must be ready before another can start
const CROWD := 4  # As many infected within CROWD_NEAR metres make a crowd, for Crowd Fighter.
const CROWD_NEAR := 10.0
const BREATH_TIME := 1.0  # Seconds of aiming without a step until the breath is held, for One breath,
const BREATH_HITS := 1.5  # and what that one shot is worth.
const BREATH_KICKS := 0.35
const TAKEN_BY_SURPRISE := 20.0  # Damage. More than any walker or runner has, and less than one hit may do online.
const CROWD_KEPT := 200  # Milliseconds.
const TAC_DOUBLE_TAP := 0.32
static var SPRINT_TO_FIRE := 0.15
static var TAC_TO_FIRE := 0.38
static var CROUCH_SPEED := 1.7
const CRAWL_SPEED := 1.15
static var JUMP_VELOCITY := 5.8
const BODY_RADIUS := 0.32
const STEP_HIGHEST := 0.32  # Anything more takes a jump or a vault.
const STEP_LEAST := 0.03
const STEP_IN := 0.11  # Far enough onto a step for the round foot of the capsule to rest on it.
const LAND_MIN_AIR := 0.14
const LAND_MIN_SPEED := 2.4
static var GRAVITY := 19.6
static var FALL_PULL := 1.35  # Times gravity on the way down, so a jump doesn't float.
static var JUMP_EARLY := 0.1  # Seconds before landing in which a press still makes the next jump,
static var JUMP_LATE := 0.08  # and after running off an edge.
static var ACCEL := 36.0
static var DECEL := 28.0
static var TURN_ACCEL := 46.0
static var AIR_ACCEL := 3.0
const MAX_HEALTH := 100.0
const MAX_ARMOR := 100.0
const MELEE_RANGE := 2.3
const MELEE_DAMAGE := 1.0
const MELEE_COOLDOWN := 0.38
const PUNCH_LANDS := 0.11  # Seconds until the fist is there.
const SPAWN_PAD := 0.05
const MAX_CASINGS := 48  # On the ground and in the air, from every gun in sight.
const CASE_FAR_SIZE := 1.35
const HEAVY_HIT := 20.0  # A brute, a boss, a blast or a big round. Less than this only flinches.
const HEAVY_SHOVE := 4.0
const HEADSHOT := 2.0
const FELT_MS := 100  # Hits this close together belong to one shot or blow.
const ATTACKER_NOTE_MS := 100
const GRIPPED_FADE := 0.35  # How near one that holds this player gets before it fades, against any other.
const ATTACKER_REACH := 5.0
const ATTACKER_SWINGS := 2.5  # Metres nearer that one in the middle of an attack counts as.
const ARMOR_BREAK_MS := 700  # A break the host reports this soon after a hit was this player's.
# When the empty cases leave the revolver, in its reload.
const CASES_OUT := 0.29
const GrenadeRound := preload("res://scripts/grenade_round.gd")
const GunFeel := preload("res://scripts/gun_feel.gd")
const FX := preload("res://scripts/combat_fx.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Practice := preload("res://scripts/progression/practice.gd")
const Melee := preload("res://scripts/melee.gd")
const Brawl := preload("res://scripts/melee_combat.gd")
const Bolt := preload("res://scripts/crossbow_bolt.gd")
const Arrow := preload("res://scripts/arrow.gd")
const StuckArrows := preload("res://scripts/stuck_arrows.gd")
const Casing := preload("res://scripts/casing.gd")
const FlyingRounds := preload("res://scripts/ballistics/flying_rounds.gd")
const HitFeedback := preload("res://scripts/hit_feedback.gd")
const SAW_STATES: Array[String] = ["", "idle", "rev", "cut"]  # What the others hear of a chainsaw.
const GrappleWinch := preload("res://scripts/grapple_winch.gd")
const StealthStance := preload("res://scripts/stealth/stealth_stance.gd")
const StanceHud := preload("res://scripts/stance_hud.gd")
const MoveTech := preload("res://scripts/anim_move_tech.gd")

## `at` is where it landed, or Vector3.INF. `who` is the instance id of what was hit, or 0.
signal hit_damage(amount: float, tint: Color, at: Vector3, who: int)
## Hurt by something at this place. Not sent when nobody knows where it came from.
signal hurt_from(at: Vector3, amount: float)
## Every hit taken. `stopped` is one that armor or a shield took whole. hurt_from follows, if known.
signal hurt(amount: float, stopped: bool)
## Health and armor that this player gained, or gave away.
signal mended(health: float, armor: float)
signal bled(health: float)
## A gun picked up in the open world, and how good it is.
signal found_weapon(kind: String, tier: int)
## A gun went down a step of condition, because it was never cleaned.
signal gun_worn(kind: String, tier: int)

var flat_ground := false
var match_hit: Callable
var manual_respawn := false
var match_controls_locked := false
## In a duel or in The Pit, see scripts/matches. Health there is the referee's, so nothing in the
## world hurts or heals this player meanwhile, and no gun they are lent is theirs to keep.
var in_match := false
var match_pace := 1.0
var match_hold := false  # On their mark: looking about is all they may do.
var chat_controls_locked := false
var joining_locked := false
var _overlay_locked := false
var overlay_locked: bool:
	get:
		return _overlay_locked or joining_locked
	set(value):
		_overlay_locked = value
## Set while this player is a passenger who can still aim and fire from the seat.
var ride_vehicle: Node3D = null
## Fast-rope landings skip any leftover fall hurt.
var ride_safe_land := false
## Open-world build mode holds fire, reload and aim so Y / R / LMB can place forts.
var fortify_lock := false
## Both hands are on something heavy, see coop/burden.gd: no gun, no blows and no sprint, and this
## share of the usual pace.
var hands_full := false
var burden_pace := 1.0
## The body faces where the player looks, as with a gun up, though there is none in hand.
var faces_view := false
var picking := false  # The right stick is for a lock. See locks/lock_work.gd.
## The gun on a vehicle that this player works, and the rounds they have for each kind of those.
var gun_post: Node3D = null
var belts := {}
var look_yaw := 0.0
var cam_forward := Vector3.FORWARD
var humanoid: Node3D
var _body_frame: BodyFrame
var camera_rig: Node3D
var movement_tech: Node
var brawl: Brawl  # Stamina, the smash and the kick.
var throw_hold: Node3D  # The throw under way, where there is something to throw (throw_hold.gd).
## Open-world food, bleeding, bandages and weather. Matches and practice leave this empty.
var survival: Node = null
var grapple: GrappleWinch
var stealth: StealthStance
var takedown: Node
var health := MAX_HEALTH
var max_health := MAX_HEALTH
## Plates from the open world's loot crates. They take a hit before health does.
var armor := 0.0
## Field supply drops grant this. Hits spend it before health.
var world_shield := 0.0
# The guns this player has. Empty means every gun.
var owned_weapons: Array[String] = []
## Open world: picking up or equipping a gun adds it to the carried loadout.
var collect_weapons := false
## What they have on them by weight, in the open world. Null where nobody counts it.
var carry: Carry
var damage_scale := 1.0
var reload_scale := 1.0
## The condition of each carried gun in the open world, see loot_rarity.gd. Missing guns are beat up.
var loot_rarity: Dictionary = {}
const Shield := preload("res://scripts/riot_shield.gd")
const Fence := preload("res://scripts/world_gen/no_fake_props/wood_fence.gd")
const BasePart := preload("res://scripts/player_bases/base_part.gd")
const LOCK_NEAR := 0.42  # Metres from the middle of the aim to a padlock that the blow still meets.
const LootRarity := preload("res://scripts/world_gen/loot_rarity.gd")
const GunWear := preload("res://scripts/gun_wear.gd")
var wear := GunWear.new()
var kills := 0
var _melee_cd := 0.0
var hurt_flash := 0.0
var dying := false
## Open-world DBNO: slow crawl while downed, instead of freezing in place.
var downed_crawl := false
var last_stand := false  # Down, with a pistol still in the hand. See Last stand in the skill tree.
## Who carries this player while they are down, or null.
var carried_by: Node3D
var _die_left := 0.0
var weapon := ""
const BodyFrame := preload("res://scripts/body_frame.gd")
const VISUAL_SHOTS := preload("res://scripts/visual_shot_fx.gd")
var _visual_shots: VISUAL_SHOTS
var _flash_view_layer := 1
var _flash: Node3D
var _tracers: Array[Node3D] = []
var _shot_left := 0.0
var _audio: Node
var _ammo: Dictionary = {}
var _flamer := preload("res://scripts/flamethrower/flamer.gd").new()
var _shared := {}  # Spare rounds by caliber, for guns that fire the same one,
var _shared_by := {}  # and which guns were set to that already.
var _fire_cd := 0.0
var _click_left := 0.0  # seconds that the last click still counts
var _burst := 0.0  # how far along its path the gun has kicked
var _burst_gun := ""
var _since_shot := 0.0
var _reloading := false
var _reload_left := 0.0
## Set as a reload begins, since rounds that go in one by one change what is in the gun.
var _reload_dry := false
var _reload_rounds := 0
var _work := &""  # What the hands do to the gun instead of reloading it: "jam" or "clean".
var _work_time := 1.0
var _reload_held := 0.0
var _dry_held := false
var _saw_cut := false
var _impact_count := 0
var hit_marker := 0.0
var hit_marker_tint := Color.WHITE
## What the hit HUD shows. Each count goes up once per event, so a new one restarts its mark.
var hit_was_head := false
var hit_kind := HitFeedback.Kind.BODY  # The last thing reported with report_hit().
var _went_through := false  # The last shot met gear that did not stop it.
var _plates_held := false  # Arena plates took all of the last shot.
var hits_marked := 0
var kills_marked := 0
var armor_breaks := 0
var _felt: Dictionary[int, Dictionary] = {}  # What each body just took, by instance id.
var _struck := 0  # The body last shot at, and when.
var _struck_ms := -10000
var _attacker_at := Vector3.ZERO
var _attacker_ms := -10000
var world_shift := Vector3.ZERO  # How far the open world has moved its origin in all.
var _shot_dir := Vector3.ZERO
var _picked_zone := 0
var _wall_hit: Dictionary = {}
var _casings: Array[MeshInstance3D] = []
var _next_casing := 0
var tactical := false
var _close_by := 0
var _breath := 0.0
var _breath_shot := false
var _crowd_until := 0
var _tac_left := TAC_SPRINT_TIME
var _shift_tap_age := 99.0
var _aim_latched := false
var _crouch_latched := false
## Down on one knee for something low, such as a dog. See wildlife/dog_hands.gd.
var kneeling := false
var _stand_hold := false
var _sprint_latched := false
var _stance_input_devices: Dictionary = {}
var _resume_from_modal := false
var _modal_held_actions: Array[StringName] = []
var _raise_left := 0.0
var _pending_shot := false
var slugs := false  # The KSG fires from its tube of slugs, not of buckshot.
var _bow_draw := 0.0  # How far the bow is drawn, from 0 to 1.
var _arm_spent := false  # Behind the riot shield, until there is some stamina again.
var _strike_in := -1.0  # seconds until the swing under way lands
var punch_age := 99.0  # Seconds since the last punch began.
var _how := Melee.How.SWING  # What kind of blow is landing.
var _landing_air := 0.0
var _jump_asked := 0.0
var _since_floor := INF
var _land_slow := 0.0
var _gripped_at := -100
var _near_fade := 1.0
## The ladder or zipline that has hold of this player. It moves them itself until it lets go.
var traversal: Node3D
var _holstered := ""
var _step_travel := 0.0
var spawn_point := Vector3(0.0, Boot.PLANET_RADIUS + SPAWN_PAD, 0.0)

# Online play: the pose this player sends to a friend.
## Counts up with every shot, so the first-person view can tell when one happens.
var shots_fired := 0
## Which way the last shot wandered, from -1 to 1, so the gun and the view go together.
var shot_side := 0.0
var _casing_wait := -1.0
signal net_shot(from: Vector3, ends: Array)
## The same shot once all of it has come to rest: at once up close, later from far away.
signal rounds_landed(from: Vector3, ends: Array)
signal net_swing
## A blow or a shot of this player has landed on somebody. `with` is "kick" for the boot.
signal landed(node: Node, zone: int, how: int, with: String)
signal net_kick
var net_speed := 0.0
var net_sprinting := false
var net_tactical := false
var net_crouching := false
var net_prone := false
var _turning_from_sprint := false
var net_raising := false
var net_pitch := 0.0
var net_lean := 0.0  # Out of cover, -1 is all the way to the left. See ads_lean_controller.gd.


func _movement_up() -> Vector3:
	return Vector3.UP if flat_ground else Boot.surface_up(global_position)


func _ready() -> void:
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = BODY_RADIUS
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.9, 0.0)
	add_child(shape)

	humanoid = Node3D.new()
	humanoid.set_script(load("res://scripts/mockup_human.gd"))
	_body_frame = BodyFrame.new(humanoid)
	add_child(_body_frame)
	humanoid.setup(Boot.player_female, false, Boot.player_skin, Boot.player_tint)
	if humanoid.get("_rifle"):
		humanoid._rifle.use_saved_build = true
	if not WeaponBuild.changed.is_connected(_on_weapon_build_changed):
		WeaponBuild.changed.connect(_on_weapon_build_changed)

	_audio = Node.new()
	_audio.set_script(load("res://scripts/gun_audio.gd"))
	add_child(_audio)
	humanoid.foot_contact.connect(_on_foot_contact)
	_visual_shots = VISUAL_SHOTS.new()
	_visual_shots.provider = _visual_anchor
	_visual_shots.sheds = false  # This player times their own cases, by the gun in view.
	add_child(_visual_shots)
	_flamer.setup(self)
	add_child(_flamer)
	rounds.setup(self)
	add_child(rounds)
	for i in MAX_CASINGS:
		var shell := MeshInstance3D.new()
		shell.set_script(Casing)
		shell.pooled = true
		shell.top_level = true
		add_child(shell)
		shell.put_away()
		_casings.append(shell)
	VISUAL_SHOTS.brass = self

	floor_snap_length = 0.35
	motion_mode = MOTION_MODE_GROUNDED
	up_direction = _movement_up()
	Boot.align_to_up(self, up_direction)
	Career.ensure_overlay()
	Career.reset_travel()
	movement_tech = Node.new()
	movement_tech.set_script(load("res://scripts/player_movement_tech.gd"))
	add_child(movement_tech)
	movement_tech.setup(self)
	brawl = Brawl.new()
	brawl.setup(self)
	add_child(brawl)
	if SkillTrees.live():
		SkillTrees.live().apply_to_player(self)
		if not SkillTrees.live().changed.is_connected(_on_skills_changed):
			SkillTrees.live().changed.connect(_on_skills_changed)
	grapple = GrappleWinch.new()
	grapple.setup(self)
	add_child(grapple)
	stealth = StealthStance.new()
	stealth.setup(self)
	add_child(stealth)
	var stance_hud := StanceHud.new()
	stance_hud.setup(self)
	add_child(stance_hud)


## The open world's extra ways of getting about: the winch, and vaulting out of a sprint.
## Matches, courses and practice keep the movement they were built around.
func enable_field_moves() -> void:
	grapple.enabled = true
	movement_tech.auto_vault = true


## Called by the open world when its origin moves.
func shift_world(by: Vector3) -> void:
	global_position += by
	world_shift += by
	_attacker_at += by
	movement_tech.parkour.shift_world(by)


## A kill gives some of it back, with Second Wind: for blows, and for a sprint at full tilt.
func catch_breath(amount: float) -> void:
	if amount > 0.0:
		brawl.recover(amount)
		_tac_left = minf(_tac_left + TAC_SPRINT_TIME * amount / 100.0, maxf(_tac_left, _tac_pool()))


func _tac_pool() -> float:
	return TAC_SPRINT_TIME * SkillTrees.modifier("sprint_stamina_mult") * SkillTrees.modifier("tac_time_mult")


func _on_skills_changed() -> void:
	if SkillTrees.live():
		SkillTrees.live().apply_to_player(self)


func _on_weapon_build_changed() -> void:
	if humanoid and humanoid.has_method("refresh_weapon"):
		humanoid.refresh_weapon()
	if weapon != "" and _ammo.has(weapon):
		var bag: Dictionary = _ammo[weapon]
		bag["mag"] = mini(int(bag["mag"]), mag_capacity(weapon))
		_ammo[weapon] = bag


func take_damage(amount: float) -> void:
	if health <= 0.0 or in_match:
		return
	var blow := amount
	if world_shield > 0.0:
		var soaked := minf(amount, world_shield)
		world_shield -= soaked
		amount -= soaked
		if amount <= 0.0:
			hurt_flash = 0.12
			hurt.emit(soaked, true)
			_report_hurt(soaked)
			return
	if armor > 0.0 and amount > 0.0:
		var stopped := minf(armor, amount)
		armor -= stopped
		amount -= stopped
		if amount <= 0.0:
			hurt_flash = 0.10
			hurt.emit(stopped, true)
			_report_hurt(stopped)
			return
	health = max(health - amount, 0.0)
	feel_hit(amount, blow)
	if survival and survival.has_method("on_hurt"):
		survival.on_hurt(amount)
	if health <= 0.0:
		_begin_death()


## The server has this much less health for this player. What a shield or armor took is off it already.
func lose_health(amount: float) -> void:
	health = maxf(health - amount, 0.0)
	feel_hit(amount, amount)
	if survival and survival.has_method("on_hurt"):
		survival.on_hurt(amount)
	if health <= 0.0:
		_begin_death()


## The server says that armor took this much of a hit.
func feel_plate(amount: float) -> void:
	hurt_flash = 0.10
	hurt.emit(amount, true)
	_report_hurt(amount)


## How a hit looks and sounds to whoever takes it.
func feel_hit(amount: float, blow: float) -> void:
	hurt_flash = 0.25
	hurt.emit(amount, false)
	_report_hurt(amount)
	if humanoid:
		if humanoid.actions:
			humanoid.actions.jolt(blow / HEAVY_HIT)
		if not bool(Settings.get_value("reduced_flashes")) and humanoid.has_method("flash"):
			humanoid.flash()


## Down in a match, or back up. It is not a death: nothing is dropped and nobody has to help.
func lie_down(down: bool) -> void:
	_clear_control_latches()
	_clear_landing()
	_stop_saw()
	_reloading = false
	_strike_in = -1.0
	velocity = Vector3.ZERO
	if traversal:
		let_go(Vector3.ZERO)
	if grapple:
		grapple.stow()
	if movement_tech:
		movement_tech.reset()
	if humanoid:
		humanoid.rotation.x = 0.0
		humanoid.set_downed(down)
	match_controls_locked = down


## Whoever is about to hurt this player says where they stand, just before they do.
func note_attacker(at: Vector3) -> void:
	_attacker_at = at
	_attacker_ms = Time.get_ticks_msec()


## One of the infected has this player in its hands, and says so in every step that it does.
func gripped(by: Node3D) -> void:
	var now := Engine.get_physics_frames()
	var fresh := now - _gripped_at > 20
	if is_blocking() and Shield.covers(-global_basis.z, global_position, by.global_position, _movement_up()):
		return  # It has the shield.
	_gripped_at = now
	if fresh:
		note_attacker(by.global_position)
		velocity += (by.global_position - global_position).slide(_movement_up()).normalized() * 1.4
		if camera_rig:
			camera_rig.add_shake(0.030, 0.012, 9.0)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"near_fade", 1.0)


# In the eyes of this player the one that has them is solid, however near it is.
func _see_what_grips(delta: float) -> void:
	var want := GRIPPED_FADE if is_gripped() and camera_rig and camera_rig.first_person else 1.0
	if _near_fade != want:
		_near_fade = move_toward(_near_fade, want, delta * 4.0)
		RenderingServer.global_shader_parameter_set(&"near_fade", _near_fade)


func is_gripped() -> bool:
	return Engine.get_physics_frames() - _gripped_at <= 3


## Whether what has just hurt this player is one of the infected, a person or an animal, close by.
func hit_by_infected() -> bool:
	var noted := Time.get_ticks_msec() - _attacker_ms <= ATTACKER_NOTE_MS
	for node in get_tree().get_nodes_in_group("zombies") + get_tree().get_nodes_in_group("infected_predators"):
		if node is not Node3D or node is Zombie and (node.dead or node.posted) or node is not Zombie and not node.is_in_group("infected_predators"):
			continue
		if node.global_position.distance_to(global_position) > ATTACKER_REACH:
			continue
		if noted and node.global_position.distance_to(_attacker_at) < 1.2:
			return true
		if not noted and (node is not Zombie or node.humanoid.is_attacking()):
			return true
	return false


## Something in the leg gives way.
func feel_break() -> void:
	hurt_flash = 0.25
	tactical = false
	if camera_rig:
		camera_rig.add_shake(0.040, 0.016, 7.0)
	WorldSfx.play_3d("splinter", global_position, -4.0, 20.0, 4.0)


func _report_hurt(amount: float) -> void:
	if Time.get_ticks_msec() - _attacker_ms <= ATTACKER_NOTE_MS:
		hurt_from.emit(_attacker_at, amount)
		return
	# Over the network only the damage arrives. Then it was the zombie within reach, if any,
	# and rather one that is seen to strike than one that just stands closer.
	var nearest := ATTACKER_REACH
	var found: Node3D = null
	for node in get_tree().get_nodes_in_group("zombies"):
		if not node is Zombie or node.dead or node.posted:
			continue
		var gap: float = node.global_position.distance_to(global_position)
		if gap >= ATTACKER_REACH:
			continue
		if node.humanoid.is_attacking():
			gap -= ATTACKER_SWINGS
		if gap < nearest:
			nearest = gap
			found = node
	if found:
		hurt_from.emit(found.global_position, amount)


## Thrown back by something heavy. Ignored while down or sitting in a vehicle.
func shove(push: Vector3) -> void:
	if dying or health <= 0.0 or not is_physics_processing():
		return
	velocity += push
	if camera_rig:
		camera_rig.add_shake(0.030, 0.012, 9.0)
	if push.length() >= HEAVY_SHOVE:
		act("hit")


## Show a gesture on the body: "throw", "loot", "consume", "wrap" or "hit" (anim_action_mocap.gd).
## Cosmetic only, and refused while seated, climbing or down.
func act(kind: String, seconds := 0.0) -> bool:
	if dying or health <= 0.0 or traversal or is_instance_valid(ride_vehicle) or not is_physics_processing():
		return false
	return humanoid != null and humanoid.actions != null and humanoid.actions.begin(kind, seconds)


## Down on the ground, when someone else's game says so.
func go_down() -> void:
	if dying or in_match:
		return
	health = 0.0
	hurt_flash = 0.25
	_begin_death()


func _begin_death() -> void:
	if _visual_shots:
		_visual_shots.clear()
	_clear_control_latches()
	_clear_landing()
	armor = 0.0
	dying = true
	_die_left = 2.0
	if traversal:
		let_go(Vector3.ZERO)
		_drop_to_floor()
	if grapple:
		grapple.stow()
	velocity = Vector3.ZERO
	_stop_saw()
	_reloading = false
	var gun := _last_gun()
	if gun != "":
		_set_weapon(gun)
	last_stand = gun != "" and weapon == gun
	if humanoid:
		humanoid.rotation.x = 0.0
		humanoid.set_downed(not last_stand)
	if movement_tech:
		movement_tech.reset()
	if survival and survival.has_method("on_death"):
		survival.on_death()


## The pistol that somebody who goes down can still use, or "".
func _last_gun() -> String:
	if not downed_crawl or in_match or gun_post != null or SkillTrees.modifier("last_stand_bonus") <= 0.0:
		return ""
	var guns: Array[String] = [weapon]
	guns.append_array(Weapons.SIDEARMS)
	for gun in guns:
		if gun not in Weapons.SIDEARMS or gun not in owned_weapons:
			continue
		_ensure_ammo(gun)  # One that was not drawn yet is loaded too.
		if int(_ammo[gun]["mag"]) + int(_ammo[gun]["reserve"]) > 0:
			return gun
	return ""


func _end_last_stand() -> void:
	if last_stand:
		last_stand = false
		net_prone = false
		if camera_rig:
			camera_rig.set_framing(false, false, false)
		net_raising = false
		humanoid.set_move_tech_pose("", 0.0)


## On the belly with the pistol out. They hardly get anywhere, but they aim, shoot and reload.
func _make_last_stand(delta: float, up: Vector3) -> void:
	var camera := get_viewport().get_camera_3d()
	var view_dir := -camera.global_basis.z if camera else cam_forward
	var ahead := view_dir.slide(up)
	if ahead.length_squared() > 0.001:
		Boot.face_direction(self, up, ahead.normalized())
	_update_stance_inputs()
	if camera_rig:
		camera_rig.set_framing(false, is_aiming(), false)
	_tick_combat(delta)
	net_raising = true
	net_prone = true
	net_pitch = asin(clampf(view_dir.dot(up), -1.0, 1.0))
	humanoid.set_sprint_style(false, true)
	humanoid.set_player_stance(true, velocity.slide(up), true)
	humanoid.set_weapon_pose(reload_phase(), net_pitch)
	humanoid.animate(delta, net_speed, false, is_on_floor(), true, true)
	humanoid.set_move_tech_pose("prone", 1.0)


## Back on your feet where you fell.
func revive(amount: float) -> void:
	_end_last_stand()
	_clear_control_latches()
	dying = false
	_die_left = 0.0
	health = clampf(amount, 1.0, max_health)
	if survival and survival.has_method("on_revived"):
		survival.on_revived()
	hurt_flash = 0.0
	if humanoid:
		humanoid.set_downed(false)


func respawn() -> void:
	_end_last_stand()
	if _visual_shots:
		_visual_shots.clear()
	_clear_control_latches()
	_clear_landing()
	dying = false
	_die_left = 0.0
	health = max_health
	if survival and survival.has_method("on_respawn"):
		survival.on_respawn()
	world_shield = 0.0
	hurt_flash = 0.0
	if humanoid:
		humanoid.set_downed(false)
	global_position = spawn_point
	velocity = Vector3.ZERO
	up_direction = _movement_up()
	Boot.align_to_up(self, up_direction)
	reset_physics_interpolation()
	if camera_rig:
		camera_rig.reset_physics_interpolation()
	if movement_tech:
		movement_tech.reset()


func _clear_landing() -> void:
	_landing_air = 0.0
	_land_slow = 0.0
	if humanoid:
		humanoid.clear_landing()
	if camera_rig:
		camera_rig.clear_landing()


func _on_foot_contact(left: bool) -> void:
	# Footstep audio follows grounded travel cadence in _tick_footsteps.
	# The left leg is the one that breaks, and the view sinks as it takes the weight.
	if left and camera_rig and humanoid.limp > 0.0:
		camera_rig.land(0.16 * humanoid.limp, false)


# A curb, a doorstep or a stair stops a capsule dead. Walk up onto it, if there is room on top.
func _step_up(tangent: Vector3, up: Vector3, delta: float) -> void:
	var motion := tangent * delta
	var hit := KinematicCollision3D.new()
	if tangent.length_squared() < 0.04 or not test_move(global_transform, motion, hit) or hit.get_angle(0, up) <= floor_max_angle:
		return
	var ahead := tangent.normalized()
	var over := global_position + ahead * (BODY_RADIUS + 0.08)
	var ray := PhysicsRayQueryParameters3D.create(over + up * (STEP_HIGHEST + 0.02), over + up * STEP_LEAST, collision_mask, [get_rid()])
	var top := get_world_3d().direct_space_state.intersect_ray(ray)
	if top.is_empty() or top.collider is CharacterBody3D or top.collider is RigidBody3D or (top.normal as Vector3).angle_to(up) > floor_max_angle:
		return
	var rise := up * ((top.position as Vector3) - global_position).dot(up) + up * 0.01
	var onto := ahead * STEP_IN
	if test_move(global_transform, rise) or test_move(global_transform.translated(rise), onto + motion):
		return
	global_position += rise + onto
	_body_frame.trail(rise + onto)


func _tick_footsteps(delta: float, sprinting: bool, crouching: bool, prone := false) -> void:
	if dying or Boot.map_open or match_controls_locked or not is_on_floor():
		_step_travel = 0.0
		return
	var pace := get_real_velocity().slide(up_direction).length()
	if pace < 0.55:
		_step_travel = 0.0
		return
	var spacing := 1.72
	if prone:
		spacing = 1.05
	elif crouching:
		spacing = 1.28
	elif tactical and sprinting:
		spacing = 2.28
	elif sprinting:
		spacing = 2.08
	_step_travel += pace * delta
	if _step_travel < spacing:
		return
	_step_travel = fmod(_step_travel, spacing)
	WorldSfx.play_footstep(global_position, WorldSfx.surface_under(self), pace, crouching or prone, sprinting)
	WorldStimuli.footstep(global_position, crouching, sprinting, self, prone)


## Remembers a press just before landing, and the ground just left, so a jump comes when it was meant.
func _note_jump(delta: float, locked: bool, tech: Dictionary) -> void:
	_jump_asked = maxf(_jump_asked - delta, 0.0)
	_since_floor = 0.0 if is_on_floor() else _since_floor + delta
	if locked or bool(tech.get("override", false)) or (movement_tech and movement_tech.consumed_jump()):
		# A climb, a slide or a dive has taken over, and with it the press.
		_jump_asked = 0.0
		_since_floor = INF if not is_on_floor() else 0.0
	elif Input.is_action_just_pressed("jump") and not _modal_held_actions.has(&"jump"):
		_jump_asked = JUMP_EARLY + delta


func _track_landing(delta: float, approach: float, aiming: bool) -> void:
	if not is_on_floor():
		_landing_air += delta
		return
	# Read approach speed before move_and_slide removes the impact velocity.
	# Ignore spawn contact and one-frame floor gaps on the globe.
	if _landing_air >= LAND_MIN_AIR and approach >= LAND_MIN_SPEED:
		var weight := smoothstep(LAND_MIN_SPEED, 11.5, approach / sqrt(maxf(FALL_PULL, 0.01)))
		_land_slow = weight * SkillTrees.modifier("fall_slow_mult")
		WorldSfx.play_land(global_position, approach, WorldSfx.surface_under(self))
		if humanoid and humanoid.has_method("land"):
			humanoid.land(weight, net_crouching)
		if camera_rig:
			camera_rig.land(weight * SkillTrees.modifier("fall_slow_mult"), aiming)
		if survival and survival.has_method("on_land"):
			# What a fall costs goes by its height, as it did before falling got quicker.
			survival.on_land(approach / sqrt(maxf(FALL_PULL, 0.01)))
	_landing_air = 0.0


## Whether a flamethrower is at work in their hands.
func spraying() -> bool:
	return _flamer.on


func ammo_text() -> String:
	if weapon == "" or Weapons.is_melee(weapon):
		return ""
	_ensure_ammo(weapon)
	var gun: Dictionary = Weapons.spec(weapon)
	var bag: Dictionary = _ammo[weapon]
	if weapon == "chainsaw":
		return "FUEL  %d / %d" % [int(bag["mag"]), int(bag["reserve"])]
	if _reloading:
		return "RELOAD  %d / %d" % [int(bag["mag"]), spare_rounds(weapon)]
	return "%d / %d" % [int(bag["mag"]), spare_rounds(weapon)]


func _stealth_scale(node: Node) -> float:
	if takedown and takedown.has_method("strike_scale"):
		return float(takedown.strike_scale(node))
	return 1.0


func combat_targets() -> Array[Node]:
	var found := get_tree().get_nodes_in_group("zombies")
	if match_hit.is_valid():
		found.append_array(get_tree().get_nodes_in_group("barrels"))
		found.append_array(get_tree().get_nodes_in_group("wildlife"))
		found.append_array(get_tree().get_nodes_in_group("rivals"))
	return found


func combat_target_center(node: Node3D) -> Vector3:
	return node.aim_center()


func resupply_match_ammo() -> void:
	unload_all()
	_ammo.clear()
	_shared.clear()
	_shared_by.clear()
	belts.clear()
	_reloading = false
	_reload_left = 0.0
	_ensure_ammo(weapon)


func resupply_world_ammo() -> void:
	unload_all()
	_ammo.clear()
	_shared.clear()
	_shared_by.clear()
	belts.clear()
	_reloading = false
	_reload_left = 0.0
	_ensure_ammo(weapon)
	health = max_health


## More magazines, two unless told otherwise, for the gun in hand, up to twice what it starts with. With a blade or
## nothing in hand they are for the emptiest gun carried. Says which gun, and how many.
func add_ammo(mags := 2) -> Dictionary:
	# A belt for the guns on vehicles comes with it.
	for each: String in belts:
		belts[each]["reserve"] = mini(int(belts[each]["reserve"]) + 100, 200)
	var kind := ammo_gun()
	return add_rounds(kind, int(Weapons.spec(kind).get("pack", Weapons.spec(kind)["mag"])) * mags)


func add_rounds(kind: String, rounds: int) -> Dictionary:
	_ensure_ammo(kind)
	var bag: Dictionary = _ammo[kind]
	var had := int(bag["reserve"])
	bag["reserve"] = maxi(had, mini(had + rounds, SkillTrees.most_reserve(kind)))
	return {"weapon": kind, "amount": int(bag["reserve"]) - had}


## The one that is given rounds just now.
func ammo_gun() -> String:
	var kind := weapon
	if kind == "" or Weapons.is_melee(kind):
		kind = "m4"
		var least := INF
		for carried: String in _ammo:
			var share := float(_ammo[carried]["reserve"]) / maxf(float(Weapons.spec(carried)["reserve"]), 1.0)
			if not Weapons.is_melee(carried) and share < least:
				least = share
				kind = carried
	return kind


func wants_ammo() -> bool:
	var kind := ammo_gun()
	return not _ammo.has(kind) or int(_ammo[kind]["reserve"]) < SkillTrees.most_reserve(kind)


## A weapon off the ground, loaded, with at least the spare rounds it starts with. Of two of the
## same kind the better one is kept.
## `parts` are what is bolted to it. Off one that is carried already they go into the pack.
func take_weapon(kind: String, tier := -1, parts := []) -> void:
	kind = Weapons.resolve(kind)
	var carried := kind in owned_weapons
	if collect_weapons and not carried:
		WeaponBuild.set_field(kind, GunParts.clean(kind, parts))
	if tier >= 0:
		set_loot_rarity(kind, maxi(tier, loot_rarity_of(kind)) if kind in owned_weapons else tier)
	_ensure_ammo(kind)
	unload_special(kind)
	var bag: Dictionary = _ammo[kind]
	bag["mag"] = mag_capacity(kind)
	bag["reserve"] = maxi(int(bag["reserve"]), int(Weapons.spec(kind)["reserve"]))
	equip_weapon(kind)
	if collect_weapons:
		DevMode.remember_tier(kind, loot_rarity_of(kind))
		if carried:
			GunParts.stripped(kind, parts)
		else:
			DevMode.save()
		found_weapon.emit(kind, loot_rarity_of(kind))


## Never wakes up with nothing to shoot: a full magazine and the spare rounds it starts with.
func ready_gun(kind: String) -> void:
	_ensure_ammo(kind)
	unload_special(kind)
	var bag: Dictionary = _ammo[kind]
	bag["mag"] = maxi(int(bag["mag"]), mag_capacity(kind))
	bag["reserve"] = maxi(int(bag["reserve"]), int(Weapons.spec(kind)["reserve"]))


## Both say how much it did, which is nothing at full strength or when down.
func add_armor(amount: float) -> float:
	var had := armor
	if health > 0.0 and not in_match:
		armor = minf(armor + amount, MAX_ARMOR)
	if armor != had:
		mended.emit(0.0, armor - had)
	return armor - had


func heal(amount: float) -> float:
	var had := health
	if health > 0.0 and not in_match:
		health = maxf(health, minf(health + amount * SkillTrees.modifier("heal_mult"), max_health))
	if health != had:
		mended.emit(health - had, 0.0)
	return health - had


## An open wound costs this much more.
func bleed(amount: float) -> void:
	var had := health
	health = maxf(health - amount, 0.0)
	bled.emit(had - health)
	if health <= 0.0 and not Net.using_dedicated:
		go_down()  # Otherwise the server says so, in a moment.


## Put some of both away, where somebody can take it later.
func give_up(off_health: float, off_armor: float) -> void:
	health = maxf(1.0, health - off_health)
	armor = maxf(0.0, armor - off_armor)
	mended.emit(-off_health, -off_armor)


## Between rounds: a spare magazine for every gun, and a full pistol.
func grant_round_ammo(pistol: String) -> void:
	for kind: String in _ammo:
		var gun: Dictionary = Weapons.spec(kind)
		var bag: Dictionary = _ammo[kind]
		bag["reserve"] = int(gun["reserve"]) if kind == pistol else mini(int(gun["reserve"]), int(bag["reserve"]) + int(gun["mag"]))


## How long this reload takes, or the next one would: an empty gun needs more doing to it, and one
## loaded shell by shell needs as long as there are shells missing.
func reload_time() -> float:
	if work() != &"":
		return _work_time
	return WeaponHandling.reload_seconds(weapon, gun_empty(), reload_rounds()) * _reload_pace()


## "jam" while a jam is cleared, "clean" while the gun is cleaned. Both show as a reload does.
func work() -> StringName:
	return _work if _reloading else &""


## Whether guns get dirty here: only those that are carried through the open world.
func guns_wear() -> bool:
	return collect_weapons and not in_match


## How worn the gun in hand looks. In small steps, so that it is not set anew with every shot.
func gun_look() -> float:
	return snappedf(GunWear.look(loot_rarity_of(), wear.of(weapon)), 0.04) if guns_wear() and weapon != "" else 0.0


## What is wrong with the gun in hand: "jam", "dirty" or "".
func gun_trouble() -> String:
	if not guns_wear() or weapon == "" or _reloading or dying:
		return ""
	return "jam" if wear.jammed(weapon) else ("dirty" if wear.is_dirty(weapon) else "")


func _start_work(what: StringName) -> void:
	_work = what
	# A jam is cleared with the last part of a reload: the hand goes to the bolt and works it.
	var from := 0.7 if what == &"jam" else 0.0
	_work_time = (GunWear.CLEARING / (1.0 - from) if what == &"jam" else GunWear.CLEANING) * SkillTrees.modifier("gun_work_mult")
	_reload_dry = true
	_reload_rounds = 1
	_reloading = true
	_reload_left = _work_time * (1.0 - from)
	_pending_shot = false
	_stop_saw()


## Reload held on a gun with nothing left to load cleans it. Letting go or shooting leaves it as it was.
func _tick_cleaning(delta: float) -> void:
	var held := Input.is_action_pressed("reload") and not (chat_controls_locked or overlay_locked or hands_full or dying) and health > 0.0
	_reload_held = _reload_held + delta if held else 0.0
	if work() == &"clean":
		if not held or Input.is_action_pressed("attack"):
			_reloading = false
			_reload_left = 0.0
	elif not _reloading and _reload_held >= GunWear.HOLD and guns_wear() and not wear.jammed(weapon) and wear.wants_cleaning(weapon) and not Input.is_action_pressed("attack"):
		_start_work(&"clean")


func _wear_gun() -> void:
	if not guns_wear():
		return
	if wear.shot(weapon, loot_rarity_of(), _mag()):
		loot_rarity[weapon] = loot_rarity_of() - 1
		DevMode.remember_tier(weapon, loot_rarity[weapon])
		gun_worn.emit(weapon, loot_rarity[weapon])
	_save_wear(weapon)


func _save_wear(kind: String) -> void:
	if wear.is_news(kind):
		DevMode.remember_dirt(kind, wear.of(kind))


## How much longer or shorter a reload is with this weapon's parts and this player's skill.
func _reload_pace() -> float:
	var cold: float = survival.hand_scale() if survival and survival.has_method("hand_scale") else 1.0
	return cold * reload_scale * WeaponBuild.reload_scale(weapon) * loot_reload_scale() / maxf(SkillTrees.modifier("reload_speed_mult"), 0.05)


## Fired empty. That stays so for the whole reload, whatever has gone in by then.
func gun_empty() -> bool:
	return _reload_dry if _reloading else _mag() <= 0


## How many rounds this reload puts in, for a gun loaded one at a time.
func reload_rounds() -> int:
	if _reloading or weapon == "" or not _ammo.has(weapon):
		return _reload_rounds
	var next := next_round(weapon)
	return maxi(0, mini(mag_capacity(weapon) - (int(_ammo[weapon]["mag"]) if next == loaded_round(weapon) else 0), _spare_of(weapon, next)))


## What a gun with nothing in it needs: "reload", "none" when there is nothing to reload with,
## or "" while there is no need.
func empty_gun() -> String:
	if weapon == "" or _reloading or dying or not _ammo.has(weapon) or Weapons.is_melee(weapon) or float(_ammo[weapon]["mag"]) > 0.0:
		return ""
	return "reload" if spare_rounds(weapon) > 0 else "none"


## Below zero while there is no reload. The bow then says how far it is drawn: from -1 up to just
## below 0, and everybody who poses a weapon is told in this one number.
func reload_phase() -> float:
	return clampf(1.0 - _reload_left / reload_time(), 0.0, 1.0) if _reloading else -1.0 + 0.95 * _bow_draw


## The same for the frame being drawn. The reload only counts down with the physics, and drawn
## at that rate the hands would stutter on a faster screen.
func shown_reload_phase() -> float:
	if not _reloading:
		return -1.0 + 0.95 * _bow_draw
	var early := (1.0 - Engine.get_physics_interpolation_fraction()) * get_physics_process_delta_time()
	return clampf(1.0 - (_reload_left + early) / reload_time(), 0.0, 1.0)


const ROCKET_DENT := 7.0  # An engine takes a rocket this many times harder than a bullet as strong.


func rocket_exploded(at: Vector3, damage: float, splash: float) -> void:
	damage *= SkillTrees.modifier("blast_damage_mult")
	splash *= SkillTrees.modifier("blast_radius_mult")
	if _audio and _audio.has_method("play_blast"):
		_audio.play_blast()
	if camera_rig and camera_rig.has_method("add_shake"):
		var dist := global_position.distance_to(at)
		var kick := clampf(0.55 / maxf(dist, 6.0), 0.012, 0.04)
		camera_rig.add_shake(kick, randf_range(-kick, kick) * 0.45, 7.0)
	var total := 0.0
	for node in combat_targets():
		if not is_instance_valid(node) or node.get("dead"):
			continue
		var dist: float = node.global_position.distance_to(at)
		if dist > splash:
			continue
		var falloff := 1.0 - (dist / splash) * 0.55
		total += _hurt_combat_target(node, damage * falloff, Zombie.Zone.BLAST)
	for vehicle: Node3D in get_tree().get_nodes_in_group("vehicles") + get_tree().get_nodes_in_group("aircraft"):
		var gap := vehicle.global_position.distance_to(at)
		if gap <= splash and vehicle.has_method("blast_hit"):
			vehicle.blast_hit(damage * ROCKET_DENT * (1.0 - (gap / splash) * 0.55), at)
		elif gap <= splash and vehicle.has_method("shot_hit"):
			vehicle.shot_hit(damage * ROCKET_DENT * (1.0 - (gap / splash) * 0.55))
	if total > 0.0:
		_mark_hit(Zombie.Zone.BLAST, total)
	for thing in get_tree().get_nodes_in_group("breakable"):
		var middle: Vector3 = thing.aim_center()
		if middle.distance_to(at) <= splash:
			thing.strike(middle, middle - at, damage, &"blast")


func try_attack() -> void:
	if _melee_cd > 0.0 or health <= 0.0:
		return
	net_swing.emit()
	_melee_cd = MELEE_COOLDOWN
	punch_age = 0.0
	if humanoid:
		humanoid.swing()


func _tick_punch(delta: float) -> void:
	var before := punch_age
	punch_age = minf(99.0, punch_age + delta)
	if before < PUNCH_LANDS and punch_age >= PUNCH_LANDS and weapon == "" and health > 0.0 and not dying:
		_land_punch()


func _land_punch() -> void:
	var up := Boot.surface_up(global_position)
	var forward := -global_transform.basis.z
	forward = (forward - up * forward.dot(up)).normalized()
	var landed := false
	for node in combat_targets():
		if not is_instance_valid(node) or node.is_in_group("barrels") or node.get("dead"):
			continue
		var to_z: Vector3 = node.global_position - global_position
		if to_z.length() > MELEE_RANGE:
			continue
		var flat := to_z - up * to_z.dot(up)
		if flat.length() < 0.001:
			continue
		if forward.dot(flat.normalized()) < 0.25:
			continue
		if node.has_method("take_hit"):
			var plated: bool = brawl.is_plated(node)
			var dealt := _hurt_combat_target(node, MELEE_DAMAGE * _stealth_scale(node), Zombie.Zone.MELEE)
			if dealt > 0.0:
				_mark_hit(Zombie.Zone.MELEE, dealt)
				brawl.struck(node, Melee.How.SWING, plated, not landed)
				landed = true
	if landed:
		_feel_punch()
		return
	var eye := global_position + _movement_up() * 1.2
	if _strike_barrel_ahead(eye, forward, MELEE_RANGE, MELEE_DAMAGE) or not _break_ahead(forward, MELEE_RANGE, MELEE_DAMAGE).is_empty():
		_feel_punch()


func _feel_punch() -> void:
	brawl.hitstop(0.030)
	if camera_rig and camera_rig.has_method("add_shake"):
		camera_rig.add_shake(0.012, 0.009 if humanoid and humanoid.punch_side == 1 else -0.009, 11.0)


## What a blow meets at the height of the chest, the hips or the shins, if it is something that can be
## broken: a door, a pane or a fence. Says what and where, or nothing.
func _break_ahead(ahead: Vector3, reach: float, amount: float) -> Dictionary:
	for height: float in [1.3, 0.75, 0.2]:
		var hit := _world_hit(global_position + _movement_up() * height, ahead, reach)
		if not hit.is_empty() and _strike_breakable(hit, ahead, amount, &"melee"):
			return hit
	return {}


## A fuel drum along this swing. Lamps share the barrels group so shots find them; they are left.
## The camera ray is tried first, then the body's own reach, so a drum at the feet still counts.
func _strike_barrel_ahead(from: Vector3, dir: Vector3, reach: float, amount: float) -> bool:
	if dir.length() < 0.001:
		return false
	var best := _barrel_on_line(from, dir, reach)
	if best == null:
		var up := _movement_up()
		var ahead := dir.slide(up)
		ahead = ahead.normalized() if ahead.length() > 0.001 else -global_basis.z
		best = _barrel_in_front(ahead, reach)
	if best == null:
		return false
	if best.has_method("zone_on_ray"):
		best.zone_on_ray(from, dir, 0.22)
	_went_in(best)
	_hurt_combat_target(best, amount, Zombie.Zone.BODY)
	return true


func _barrel_on_line(from: Vector3, dir: Vector3, reach: float) -> Node:
	var best: Node = null
	var nearest := reach + 0.45
	for node in get_tree().get_nodes_in_group("barrels"):
		if not _live_fuel(node):
			continue
		if node.zone_on_ray(from, dir, 0.22) < 0:
			continue
		var gap: float = node.global_position.distance_to(global_position)
		if gap > nearest:
			continue
		best = node
		nearest = gap
	return best


func _barrel_in_front(ahead: Vector3, reach: float) -> Node:
	var best: Node = null
	var nearest := reach + 0.45
	var least := INF
	var up := _movement_up()
	for node in get_tree().get_nodes_in_group("barrels"):
		if not _live_fuel(node):
			continue
		var gap: Vector3 = node.global_position - global_position
		var flat := gap.slide(up)
		if flat.length() > nearest or absf(gap.dot(up)) > 1.6:
			continue
		var facing := ahead.dot(flat.normalized()) if flat.length() > 0.05 else 1.0
		if facing < 0.2:
			continue
		# The one in front, before one beside it that stands a little closer.
		var off := flat.length() * (2.0 - facing)
		if off < least:
			best = node
			least = off
	return best


func _live_fuel(node: Node) -> bool:
	return is_instance_valid(node) and node.get("dead") != true and node.get("light") is not Light3D \
		and node.has_method("zone_on_ray") and node.has_method("aim_center") and node.has_method("take_hit")


## True if this hit was on something of the open world that can be broken. It is told.
func _strike_breakable(hit: Dictionary, way: Vector3, amount: float, blow: StringName) -> bool:
	var thing: Object = hit.get("collider")
	if not is_instance_valid(thing) or thing is not Node or not (thing as Node).is_in_group("breakable"):
		return false
	if blow == &"melee" and _how <= Melee.How.SMASH:
		amount *= Melee.pry(weapon, thing.get_meta(&"surface", "") == "wood" or thing.is_in_group("glass_panes"), _how)
	thing.strike(hit["position"], way, amount, blow)
	return true


func _ensure_ammo(kind: String) -> void:
	if kind == "" or _ammo.has(kind):
		return
	var gun: Dictionary = Weapons.spec(kind)
	if gun.is_empty():
		return
	_ammo[kind] = {"mag": mag_capacity(kind), "reserve": int(gun["reserve"])}
	# The special rounds that were in it when the game was closed still are.
	var left: Array = DevMode.special_in(kind) if collect_weapons and not in_match else []
	if not left.is_empty():
		_ammo[kind]["mag"] = mini(left[1], mag_capacity(kind))
		_ammo[kind]["round"] = left[0]
		picked[kind] = left[0]


func mag_capacity(kind: String) -> int:
	var gun: Dictionary = Weapons.spec(kind)
	if gun.is_empty():
		return 0
	return LootRarity.mag_size(WeaponBuild.mag_size(kind, int(gun["mag"])), loot_rarity_of(kind))


func loot_rarity_of(kind := "") -> int:
	if in_match:
		return LootRarity.Tier.COMMON  # A gun is a gun in there.
	var gun := kind if kind != "" else weapon
	if gun == "":
		return LootRarity.Tier.COMMON
	return LootRarity.clamp_tier(int(loot_rarity.get(gun, LootRarity.Tier.COMMON)))


func set_loot_rarity(kind: String, tier: int) -> void:
	if kind == "":
		return
	if kind == Homemade.PIPE_GUN:
		tier = LootRarity.Tier.COMMON  # No bench makes more of it than it is.
	if LootRarity.clamp_tier(tier) > int(loot_rarity.get(kind, 0)):  # It is another gun, or one fresh from the bench.
		wear.clean(kind)
		_save_wear(kind)
	loot_rarity[kind] = LootRarity.clamp_tier(tier)
	if collect_weapons:
		DevMode.remember_tier(kind, loot_rarity[kind])


func loot_damage_scale() -> float:
	return LootRarity.damage_scale(loot_rarity_of())


func loot_reload_scale() -> float:
	return LootRarity.reload_scale(loot_rarity_of())


func loot_recoil_scale() -> float:
	return LootRarity.recoil_scale(loot_rarity_of())


func loot_spread_scale() -> float:
	return LootRarity.spread_scale(loot_rarity_of())


## The spare rounds that go along when this gun is put away: none that another gun still fires.
func spare_with(kind: String) -> int:
	var caliber := String(Weapons.spec(kind).get("caliber", ""))
	for other: String in _ammo:
		if caliber != "" and other != kind and Weapons.spec(other).get("caliber", "") == caliber:
			return 0
	return int(_ammo.get(kind, {}).get("reserve", 0))


## Drop a carried gun, as a stash locker does. The next owned gun comes to hand.
func drop_weapon(kind: String) -> void:
	unload_special(kind)
	picked.erase(kind)
	if collect_weapons:
		WeaponBuild.drop_field(kind)
	loot_rarity.erase(kind)
	wear.clean(kind)
	_save_wear(kind)
	_ammo.erase(kind)
	_shared_by.erase(kind)
	var caliber := String(Weapons.spec(kind).get("caliber", ""))
	if caliber != "" and not _ammo.keys().any(func(other: String) -> bool: return Weapons.spec(other).get("caliber", "") == caliber):
		_shared.erase(caliber)
	if owned_weapons.has(kind):
		owned_weapons.erase(kind)
		if collect_weapons:
			DevMode.forget(kind)  # Or it would be back with the next start, and lie there as well.
	if weapon != kind:
		return
	var next := ""
	for carried: String in owned_weapons:
		if carried != kind and not Weapons.is_melee(carried):
			next = carried
			break
	if next == "" and owned_weapons.is_empty():
		for carried: String in _ammo:
			if carried != kind:
				next = carried
				break
	equip_weapon(next)


# Special rounds, see ballistics/ammo_types.gd. What is in a gun is "round" in its row of _ammo.

signal rounds_picked(kind: String, round: String)

const SWITCH_AGAIN := 0.25  # Seconds before the same button picks another one.
var picked: Dictionary[String, String] = {}  # What each gun is loaded with from now on.
var _loading := ""  # What this reload puts in.
var _round_kind := ""  # Of the bullet that is landing right now.
var _switched_ms := 0
var shot_hush := 1.0  # How much less far the last shot was heard for what was in the gun.


func loaded_round(kind := "") -> String:
	return String(_ammo.get(kind if kind != "" else weapon, {}).get("round", ""))


## Where there is a backpack to carry them in, and no rules against it.
func _takes_special() -> bool:
	return collect_weapons and not in_match and AmmoTypes.pack() != null


func _spare_of(kind: String, round: String) -> int:
	if round == "":
		return int(_ammo.get(kind, {}).get("reserve", 0))
	return AmmoTypes.pack().count(AmmoTypes.item_of(kind, round)) if _takes_special() else 0


## The kinds that this gun could be loaded with now, the ordinary one first.
func round_choices(kind: String) -> Array[String]:
	var made: Array[String] = [""]
	if kind != "" and _takes_special():
		for round: String in AmmoTypes.kinds(kind):
			if _spare_of(kind, round) > 0 or loaded_round(kind) == round and int(_ammo[kind]["mag"]) > 0:
				made.append(round)
	return made


## What goes in next: what was picked while there is any, then the ordinary ones, and then anything.
func next_round(kind: String) -> String:
	var choices := round_choices(kind)
	var want: String = picked.get(kind, "")
	if want not in choices:
		want = ""
	if want == "" and _spare_of(kind, "") <= 0 and choices.size() > 1 and (int(_ammo.get(kind, {}).get("mag", 0)) <= 0 or loaded_round(kind) != ""):
		want = loaded_round(kind) if loaded_round(kind) in choices and loaded_round(kind) != "" else choices[1]
	return want


## How many more there are of what goes in next.
func spare_rounds(kind: String) -> int:
	return _spare_of(kind, next_round(kind))


## Reload while aiming: the next kind that is carried for this gun.
func _switch_round() -> bool:
	var choices := round_choices(weapon)
	if choices.size() < 2 or not is_aiming() or hands_full or _raise_left > 0.0 or _mag() <= 0 and not _reloading or guns_wear() and wear.jammed(weapon) or _reloading and _work != &"":
		return false
	if Time.get_ticks_msec() - _switched_ms >= int(SWITCH_AGAIN * 1000.0):
		_switched_ms = Time.get_ticks_msec()
		pick_round(weapon, choices[(choices.find(next_round(weapon)) + 1) % choices.size()])
	return true


## From now on this gun is loaded with these. If it is in hand, that starts at once.
func pick_round(kind: String, round: String) -> bool:
	if round not in round_choices(kind):
		return false
	_ensure_ammo(kind)
	picked[kind] = round
	rounds_picked.emit(kind, round)
	if kind == weapon and not (_reloading and _work != &""):
		_reloading = false
		_reload_left = 0.0
		_start_reload()
	return true


## Takes special rounds out of a gun and back to where they are carried. Everything that puts a gun
## away, or fills one up for nothing, comes here first.
func unload_special(kind: String) -> void:
	var round := loaded_round(kind)
	if round == "":
		return
	var bag: Dictionary = _ammo[kind]
	var n := int(bag["mag"])
	bag["mag"] = 0
	bag.erase("round")
	if in_match:
		return  # What they had is put away by then, with the rounds in it. See matches_manager.gd.
	DevMode.note_special(kind, "", 0)
	DevMode.save_special()
	AmmoTypes.pocket(AmmoTypes.item_of(kind, round), n)


## The special rounds in all the guns, or in these, as rows for a pack.
func special_rows(guns: Array = _ammo.keys()) -> Array:
	var rows := []
	for kind: String in guns:
		if loaded_round(kind) != "" and int(_ammo[kind]["mag"]) > 0:
			var item := AmmoTypes.item_of(kind, loaded_round(kind))
			var left := int(_ammo[kind]["mag"])
			while left > 0:  # A belt is more than goes on one place.
				rows.append({"id": item, "n": mini(left, int(AmmoTypes.CARTRIDGES[AmmoTypes.cartridge(kind)]["stack"]))})
				left -= int(rows[-1]["n"])
	return rows


## They went with the pack that was dropped.
func lose_special() -> void:
	for kind: String in _ammo:
		if loaded_round(kind) != "":
			_ammo[kind]["mag"] = 0
			_ammo[kind].erase("round")
			DevMode.note_special(kind, "", 0)
	DevMode.save_special()


func unload_all() -> void:
	for kind: String in _ammo:
		unload_special(kind)


func _mag() -> int:
	if weapon == "" or not _ammo.has(weapon):
		return 0
	return int(_ammo[weapon]["mag"])


## Guns that fire the same round share the spare ones. Every system that gives or takes some works on
## one gun, so whichever of them changed is what the others are set to. A gun just found adds its own
## only when it brings more.
func _share_rounds() -> void:
	for kind: String in _ammo:
		var caliber := String(Weapons.spec(kind).get("caliber", ""))
		if caliber == "":
			continue
		var spare := int(_ammo[kind]["reserve"])
		if _shared.get(caliber, -1) == spare:
			_shared_by[kind] = true  # Or the first round it loads would count as one it came with.
			continue
		var was := int(_shared.get(caliber, -1))
		for other: String in _ammo:
			if other != kind and String(Weapons.spec(other).get("caliber", "")) == caliber:
				var theirs := int(_ammo[other]["reserve"])
				if theirs != was and absi(theirs - was) > absi(spare - was):
					spare = theirs
		if not _shared_by.has(kind) and was >= 0:
			spare = maxi(spare, was)
		_shared[caliber] = spare
		for other: String in _ammo:
			if String(Weapons.spec(other).get("caliber", "")) == caliber:
				_ammo[other]["reserve"] = spare
				_shared_by[other] = true


## A gun that fires this round and is carried, or "".
func gun_for(caliber: String) -> String:
	for kind: String in [weapon] + owned_weapons:
		if kind != "" and String(Weapons.spec(kind).get("caliber", "")) == caliber:
			return kind
	return ""


func _tick_combat(delta: float) -> void:
	_share_rounds()
	if fortify_lock or match_hold:
		_flamer.stop()
		return
	# What a tick runs over is taken off the next wait, or every gun is slowed to whole ticks.
	_fire_cd = _fire_cd - delta if _fire_cd > 0.0 else 0.0
	_click_left = maxf(_click_left - delta, 0.0)
	_since_shot += delta
	_raise_left = maxf(_raise_left - delta, 0.0)
	_tick_casing(delta)
	if humanoid and humanoid.has_method("set_empty"):
		humanoid.set_empty(gun_empty(), reload_rounds())
		if humanoid.has_method("set_worn"):
			humanoid.set_worn(gun_look())
	hit_marker = maxf(hit_marker - delta, 0.0)
	_tick_cleaning(delta)
	if _reloading:
		var before := reload_phase()
		_reload_left -= delta
		var after := reload_phase()
		if _audio:
			_audio.follow_reload(weapon, before, after, _reload_dry, _reload_rounds)
		var steps := WeaponHandling.plan(weapon, _reload_dry, _reload_rounds)
		for at: float in steps["loads"]:
			if before < at and after >= at and _work == &"":
				_load_rounds(1)
		if before < float(steps["throws"]) and after >= float(steps["throws"]) and _work == &"":
			for i in maxi(1, _reload_rounds):
				_eject_casing(i)
		if weapon == "revolver" and _work == &"" and before < CASES_OUT and after >= CASES_OUT:
			for i in 6:
				_eject_casing(i)
		if _reload_left <= 0.0:
			_finish_reload()
	_tick_punch(delta)
	if _strike_in >= 0.0:
		_strike_in -= delta
		if _strike_in < 0.0:
			_strike()
	if chat_controls_locked or overlay_locked:
		_pending_shot = false
		_bow_draw = 0.0
		_stop_saw()
		return
	if weapon == "":
		_stop_saw()
		if Input.is_action_just_pressed("attack") and not hands_full:
			try_attack()
		return
	_ensure_ammo(weapon)
	var gun := loaded_gun()
	if gun.is_empty():
		return
	var mode := String(gun["mode"])
	if mode == "saw":
		_tick_saw(delta, gun)
		return
	if mode == "flame":
		_flamer.tick(delta, gun, _ammo[weapon], Input.is_action_pressed("attack") and not _reloading and _raise_left <= 0.0 and health > 0.0)
		return
	_stop_saw()
	if mode == "bow":
		_tick_bow(delta, gun)
		return
	if mode == "melee":
		brawl.tick_weapon(delta)
		return
	var want := false
	if mode == "auto":
		want = Input.is_action_pressed("attack")
	else:
		want = Input.is_action_just_pressed("attack")
	if not want and not _pending_shot:
		_dry_held = false
		return
	if want and mode != "auto":
		_pending_shot = true
		_click_left = GunFeel.CLICK_EARLY
	if _raise_left > 0.0:
		return
	_pending_shot = false
	if _reloading and _work == &"" and _mag() > 0 and WeaponHandling.loads_singly(weapon):
		_stop_loading()
		_pending_shot = true
		return
	if _reloading or _fire_cd > 0.0:
		# A click just before the gun is ready is meant for the next shot.
		_pending_shot = not _reloading and mode != "auto" and _click_left > 0.0
		return
	if _mag() <= 0:
		if not _dry_held:
			if _audio:
				_audio.play_dry()
			_dry_held = true
		return
	if guns_wear() and wear.jammed(weapon):
		if not _dry_held:
			if _audio:
				_audio.play_dry()
			_dry_held = true
		return
	_fire_cd += Weapons.cycle_time(weapon)
	if Homemade.misfires(self):
		if _audio:
			_audio.play_dry()
		return
	_shoot(gun)
	_wear_gun()
	Homemade.shot(self)


const BOW_TIME := 0.70  # Seconds to draw the bow all the way,
const BOW_EASE := 0.22  # and to let it down again without a shot.
const BOW_LEAST := 0.30  # Less than this much of a draw shoots nothing.


## Held to draw the bow, let go to shoot. The next arrow goes on the string by itself.
func _tick_bow(delta: float, gun: Dictionary) -> void:
	if get_node_or_null(^"../StuckArrows") == null:
		StuckArrows.walk_up(self)
	var held := Input.is_action_pressed("attack") and not hands_full
	var ready := not _reloading and _mag() > 0 and _raise_left <= 0.0 and _fire_cd <= 0.0
	if ready and held:
		if _bow_draw <= 0.0 and _audio:
			_audio._play_part(weapon, "bow_draw")
		_bow_draw = minf(1.0, _bow_draw + delta / BOW_TIME)
		return
	if ready and _bow_draw >= BOW_LEAST and not hands_full:
		_fire_cd = Weapons.cycle_time(weapon)
		_shoot(gun)
		_bow_draw = 0.0
		return
	_bow_draw = maxf(0.0, _bow_draw - delta / BOW_EASE)
	if _mag() <= 0 and not _reloading and _fire_cd <= 0.0:
		if int(_ammo[weapon]["reserve"]) > 0:
			_start_reload()
		elif held and not _dry_held and _audio:
			_audio.play_dry()
	_dry_held = held


## `drawn` is how many seconds of it have already been seen, under the button.
func _swing_weapon(drawn := 0.0, under_way := false) -> void:
	if health <= 0.0:
		return
	_fire_cd = Weapons.cycle_time(weapon) - drawn
	_strike_in = Melee.contact(weapon) - drawn
	WorldStimuli.gunshot(weapon, global_position, true, self)
	net_swing.emit()
	if humanoid and under_way:
		humanoid.swing_through()
	elif humanoid:
		humanoid.swing()


## The swing comes through. It cuts everything in its arc, nearest the middle first, and a
## clean line to a head counts as a headshot.
func _strike() -> void:
	var aim := _aim()
	if aim.is_empty() or not Weapons.is_melee(weapon) or health <= 0.0:
		return
	_impact_count = 0
	var moves := Melee.of(weapon)
	var gun := Weapons.spec(weapon)
	_how = brawl.take_blow()
	var smash := _how == Melee.How.SMASH
	var power: float = float(gun["damage"]) * brawl.power(_how)
	var reach := float(gun["range"]) + (0.15 if smash else 0.0)
	var from: Vector3 = aim["from"]
	var dir: Vector3 = aim["dir"]
	var up := _movement_up()
	var ahead := dir.slide(up)
	ahead = ahead.normalized() if ahead.length() > 0.001 else -global_basis.z
	var reached: Array = []
	for node in combat_targets():
		if not is_instance_valid(node) or node.is_in_group("barrels") or node.get("dead"):
			continue
		var gap: Vector3 = node.global_position - global_position
		var flat := gap.slide(up)
		var off := ahead.angle_to(flat) if flat.length() > 0.05 else 0.0
		if gap.length() > reach or off > deg_to_rad(float(moves["arc"]) * 0.5) or _behind_wall(node):
			continue
		reached.append([off, node])
	reached.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var total := 0.0
	var best_zone := Zombie.Zone.MELEE
	for i in mini(reached.size(), int(moves["targets"]) + int(smash)):
		var node: Node = reached[i][1]
		var amount := power * (1.0 if i == 0 else 0.7) * _stealth_scale(node)
		var zone := Zombie.Zone.MELEE
		if i == 0 and node.has_method("zone_on_ray") and node.zone_on_ray(from, dir, 1.0) == Zombie.Zone.HEAD:
			zone = Zombie.Zone.HEAD
			amount *= float(moves["head"])
		var plated: bool = brawl.is_plated(node)
		var dealt := _hurt_combat_target(node, amount, zone)
		if dealt > 0.0:
			total += dealt
			brawl.struck(node, _how, plated, i == 0)
			if zone == Zombie.Zone.HEAD:
				best_zone = zone
	if total > 0.0:
		_mark_hit(best_zone, total)
		WorldSfx.play_melee_hit(weapon, global_position + _movement_up() * 1.2)
		if smash:
			# With that much behind it, it does not stop at the first thing in the way.
			_strike_barrel_ahead(from, dir, reach, power)
			_break_ahead(ahead, reach, power)
		_bite(1.0)
		_how = Melee.How.SWING
		return
	if _strike_barrel_ahead(from, dir, reach, power):
		WorldSfx.play_melee_hit(weapon, global_position + _movement_up() * 1.2)
		_bite(0.6)
		_how = Melee.How.SWING
		return
	if moves.has("locks") and _smash_lock(from, dir, reach):
		_bite(0.6)
		_how = Melee.How.SWING
		return
	if weapon == "shovel":
		get_tree().call_group(&"diggable", &"struck_by_shovel", from, dir)
	var wall := _world_hit(from, dir, reach + maxf(0.0, (global_position - from).dot(dir)))
	if not wall.is_empty():
		show_impact(wall["position"], wall["normal"], wall["collider"], dir)
	if wall.is_empty() or not _strike_breakable(wall, dir, power, &"melee"):
		# Looking over a fence, or past the edge of a door, still swings at it.
		var met := _break_ahead(ahead, reach, power)
		wall = met if not met.is_empty() else wall
	if not wall.is_empty():
		WorldSfx.play_melee_hit(weapon, wall["position"])
		brawl.met(wall, _how)
		_bite(0.6)
	_how = Melee.How.SWING


## A padlock in the way of this blow comes off, and what it kept shut opens.
func _smash_lock(from: Vector3, dir: Vector3, reach: float) -> bool:
	for lock: Node3D in get_tree().get_nodes_in_group(&"padlocks"):
		if not lock.is_visible_in_tree() or lock.global_position.distance_to(global_position + _movement_up()) > reach:
			continue
		var on := lock.global_position - from
		var past := on.dot(dir)
		if past <= 0.0 or (on - dir * past).length() > LOCK_NEAR:
			continue
		# It hangs on what it keeps shut, so what the blow meets right there is no wall in between.
		var met := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position + _movement_up() * 1.25, lock.global_position, 1, [get_rid()]))
		if not met.is_empty() and met["position"].distance_to(lock.global_position) > LOCK_NEAR * 0.5:
			continue
		if lock.call(&"smash"):
			return true
	return false


func _behind_wall(node: Node3D) -> bool:
	var up := _movement_up()
	var pokes: bool = Melee.of(weapon).get("pokes") == true and _how <= Melee.How.SMASH
	var skip: Array[RID] = [get_rid()]
	for other in combat_targets():
		if other is CollisionObject3D:
			skip.append(other.get_rid())
	var query := PhysicsRayQueryParameters3D.create(global_position + up * 1.25, combat_target_center(node), 1, skip)
	for through in 4:
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			return false
		if not pokes or not _has_gaps(hit):
			return true
		skip.append(hit["rid"])
		query.exclude = skip
	return true


## Whether a spear goes through this: a fence of any kind, boards over an opening, or the panels of
## a base's wall, which do not quite meet.
func _has_gaps(hit: Dictionary) -> bool:
	var thing := hit["collider"] as CollisionObject3D
	if thing == null:
		return false
	if thing is Fence or thing.name == &"Fence" or thing.is_in_group(&"fortifications") or thing.name.begins_with("Plank"):
		return true
	if thing is BasePart:
		return String(thing.key).begins_with("w")
	if thing.is_in_group(&"glass_panes") or thing.is_in_group(&"hinged_doors"):  # Thin, but solid.
		return false
	# Wire mesh is a thin sheet that stands by itself.
	var owned := thing.shape_owner_get_owner(thing.shape_find_owner(int(hit["shape"]))) as CollisionShape3D
	if owned == null or owned.shape is not BoxShape3D:
		return false
	var size: Vector3 = (owned.shape as BoxShape3D).size
	return minf(size.x, size.z) <= 0.125 and size.y > 1.0 and size.y < 3.2


# The weapon drags for a moment in what it hit, and the view feels it.
func _bite(weight: float) -> void:
	Homemade.struck(self, 1.0 if weight >= 1.0 else 0.3)
	var stick := float(Melee.of(weapon)["stick"])
	var held: float = brawl.hitstop(stick * weight)
	_fire_cd += held
	if humanoid and humanoid.has_method("catch_swing"):
		humanoid.catch_swing(held)
	if camera_rig and camera_rig.has_method("add_shake"):
		var punch := stick * weight * (1.10 if _how == Melee.How.SMASH else 0.68)
		var side := 1.0 if humanoid.swing_side() % 2 == 0 else -1.0
		camera_rig.add_shake(punch, punch * 0.75 * side, 11.0)
		# Follow-through: the view keeps travelling with the swing for a beat after contact.
		camera_rig.add_shake(punch * 0.35, punch * 1.05 * side, 7.0)


func _tick_saw(delta: float, gun: Dictionary) -> void:
	var held := Input.is_action_pressed("attack") and not _reloading and health > 0.0 and not chat_controls_locked and not overlay_locked
	if not held:
		_stop_saw(not _reloading and health > 0.0 and float(_ammo[weapon]["mag"]) > 0.0)
		_dry_held = false
		return
	if float(_ammo[weapon]["mag"]) <= 0.0:
		_stop_saw()
		if not _dry_held:
			if _audio:
				_audio.play_dry()
			_dry_held = true
		return
	if _audio:
		_audio.set_saw("cut" if _saw_cut else "rev")
	WorldStimuli.gunshot(weapon, global_position, false, self)
	var bag: Dictionary = _ammo[weapon]
	bag["mag"] = maxf(float(bag["mag"]) - 18.0 * delta, 0.0)
	_ammo[weapon] = bag
	_saw_cut = _cut_combat_targets(gun)
	if humanoid and humanoid.has_method("kick"):
		humanoid.kick(0.035)
		humanoid.set_saw_running(true)
	if camera_rig and camera_rig.has_method("add_shake"):
		camera_rig.add_shake(0.004, randf_range(-0.006, 0.006), 12.0)


## A bullet, a pellet or a bolt is about to land, along the line that was last tried. An animal minds where.
func _went_in(node: Node) -> void:
	if node.has_method("shot_there"):
		node.shot_there()


func _cut_combat_targets(gun: Dictionary) -> bool:
	var up := Boot.surface_up(global_position)
	var forward := cam_forward - up * cam_forward.dot(up)
	if forward.length() < 0.001:
		forward = -global_transform.basis.z
		forward = forward - up * forward.dot(up)
	forward = forward.normalized()
	var reach := float(gun["range"])
	var cut := false
	for node in combat_targets():
		if not is_instance_valid(node) or node.is_in_group("barrels") or node.get("dead"):
			continue
		var to_z: Vector3 = node.global_position - global_position
		if to_z.length() > reach:
			continue
		var flat := to_z - up * to_z.dot(up)
		if flat.length() < 0.001:
			continue
		if forward.dot(flat.normalized()) < 0.2:
			continue
		cut = true
		_hurt_combat_target(node, float(gun["damage"]))
	if not cut:
		cut = not _break_ahead(forward, reach, float(gun["damage"])).is_empty()
	if cut:
		hit_marker = 0.08
		hit_marker_tint = Color.WHITE
		_tell_felt()
	return cut


func _stop_saw(ticking_over: bool = false) -> void:
	_saw_cut = false
	_flamer.stop()
	if humanoid and humanoid.has_method("set_saw_running"):
		humanoid.set_saw_running(false)
	if _audio and _audio.has_method("set_saw"):
		_audio.set_saw("idle" if ticking_over else "")


func _input(event: InputEvent) -> void:
	if Boot.map_open or chat_controls_locked or overlay_locked or match_controls_locked or dying:
		return
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion \
			or event is InputEventMouseButton or event is InputEventKey):
		return
	for action: StringName in [&"weapon_aim", &"crouch", &"sprint"]:
		if event.is_action_pressed(action):
			var controller := event is InputEventJoypadButton or event is InputEventJoypadMotion
			_stance_input_devices[action] = event.device if controller else -1


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if connected:
		return
	if _stance_input_devices.get(&"weapon_aim", -1) == device:
		_aim_latched = false
		_stance_input_devices.erase(&"weapon_aim")
	if _stance_input_devices.get(&"crouch", -1) == device:
		_crouch_latched = false
		_stance_input_devices.erase(&"crouch")
	if _stance_input_devices.get(&"sprint", -1) == device:
		_sprint_latched = false
		tactical = false
		_shift_tap_age = 99.0
		_stance_input_devices.erase(&"sprint")


func _update_modal_release_gate() -> void:
	if _resume_from_modal:
		_resume_from_modal = false
		# Accept / Back may also be Jump / Crouch. The same press must not do both.
		for action: StringName in [&"jump", &"crouch"]:
			if Input.is_action_pressed(action) and not _modal_held_actions.has(action):
				_modal_held_actions.append(action)
	for i in range(_modal_held_actions.size() - 1, -1, -1):
		if not Input.is_action_pressed(_modal_held_actions[i]):
			_modal_held_actions.remove_at(i)


func _unhandled_input(event: InputEvent) -> void:
	if Boot.map_open or chat_controls_locked or overlay_locked or match_controls_locked or (dying or health <= 0.0) and not last_stand:
		return
	# Read the press event so quick taps do not depend on physics polling.
	if event.is_action_pressed("reload") and not fortify_lock and not _switch_tube() and not _switch_round():
		_start_reload()


func _ease_facing(up: Vector3, direction: Vector3, delta: float) -> void:
	var current := (-global_basis.z).slide(up).normalized()
	var desired := direction.slide(up).normalized()
	if current.is_zero_approx() or desired.is_zero_approx():
		Boot.face_direction(self, up, direction)
		return
	# Ease only the avatar's facing. The camera and reticle still respond immediately.
	var angle := current.signed_angle_to(desired, up)
	var max_step := TAU * 2.0 * delta
	var step := clampf(angle * (1.0 - exp(-20.0 * delta)), -max_step, max_step)
	Boot.face_direction(self, up, current.rotated(up, step))


const TUBE_TIME := 0.35  # Seconds from one tube to the other, before it can fire again.


## What the gun in hand fires now. Only one with two tubes has a choice.
func loaded_gun() -> Dictionary:
	return Weapons.slug(weapon) if slugs and Weapons.has_slugs(weapon) else AmmoTypes.gun(weapon, loaded_round())


## Reload while aiming a gun with two tubes: the other one. Empty, it is loaded as any other.
func _switch_tube() -> bool:
	if not Weapons.has_slugs(weapon) or not is_aiming() or _mag() <= 0 or _reloading or _raise_left > 0.0 or hands_full or guns_wear() and wear.jammed(weapon):
		return false
	slugs = not slugs
	_fire_cd = maxf(_fire_cd, TUBE_TIME)
	if _audio:
		_audio.play_dry()
	return true


func _start_reload() -> void:
	if weapon == "" or _reloading:
		return
	_ensure_ammo(weapon)
	if guns_wear() and wear.jammed(weapon):
		_start_work(&"jam")
		return
	_work = &""
	_loading = next_round(weapon)
	# Another kind than what is in it: that comes out first.
	var other := _loading != loaded_round() and _mag() > 0
	if _mag() >= mag_capacity(weapon) and not other:
		return
	if _spare_of(weapon, _loading) <= 0:
		return
	_reload_dry = gun_empty() or other
	_reload_rounds = reload_rounds()
	_reloading = true
	_reload_left = reload_time()
	_stop_saw()


func _finish_reload() -> void:
	_reloading = false
	_reload_left = 0.0
	if _work != &"":
		if _work == &"jam":
			wear.clear_jam(weapon)
			SkillTrees.practise("unjam")
		else:
			if wear.is_dirty(weapon):
				SkillTrees.practise("clean")
			wear.clean(weapon)
			_save_wear(weapon)
		_work = &""
		return
	if not WeaponHandling.loads_singly(weapon):
		_load_rounds(mag_capacity(weapon))


## The trigger is pulled with something already in the gun: the shell in hand goes in, the action
## is closed, and then it fires.
func _stop_loading() -> void:
	var pace := _reload_pace()
	var steps := WeaponHandling.plan(weapon, _reload_dry, _reload_rounds)
	var seconds: float = steps["seconds"]
	var into := seconds - _reload_left / pace
	var rounds := 0
	for at: float in steps["loads"]:
		if into < at * seconds + 0.12:
			if into < at * seconds:
				rounds += 1  # On its way in.
			break
		rounds += 1
	if rounds < 1 or rounds >= _reload_rounds:
		return
	_reload_rounds = rounds
	_reload_left = (WeaponHandling.reload_seconds(weapon, _reload_dry, rounds) - into) * pace


## From what is carried into the gun, as far as either allows.
func _load_rounds(most: int) -> void:
	if weapon == "" or not _ammo.has(weapon):
		return
	var bag: Dictionary = _ammo[weapon]
	if weapon == "flamethrower":  # The old bottle goes, with whatever is left in it.
		if int(bag["reserve"]) > 0:
			bag["mag"] = mag_capacity(weapon)
			bag["reserve"] = int(bag["reserve"]) - 1
		return
	if _spare_of(weapon, _loading) <= 0:
		return  # Traded or put away in the middle of it.
	if _loading != loaded_round():
		if loaded_round() != "":
			unload_special(weapon)
		else:
			bag["reserve"] = int(bag["reserve"]) + int(bag["mag"])
			bag["mag"] = 0
	var take := mini(mini(most, mag_capacity(weapon) - int(bag["mag"])), _spare_of(weapon, _loading))
	if _loading == "":
		bag["reserve"] = int(bag["reserve"]) - take
	else:
		take = AmmoTypes.spend(AmmoTypes.item_of(weapon, _loading), take)
		bag["round"] = _loading
	bag["mag"] = int(bag["mag"]) + take
	_ammo[weapon] = bag
	if _loading != "":
		DevMode.note_special(weapon, _loading, int(bag["mag"]))
		DevMode.save()


func _shoot(gun: Dictionary) -> void:
	_impact_count = 0
	var bag: Dictionary = _ammo[weapon]
	bag["mag"] = int(bag["mag"]) - 1
	_ammo[weapon] = bag
	var round := String(gun.get("round", ""))
	if round != "":
		DevMode.note_special(weapon, round if bag["mag"] > 0 else "", int(bag["mag"]))
	shot_hush = AmmoTypes.figure(round, "hushed" if WeaponBuild.suppressed(weapon) else "noise")
	if _audio:
		_audio.play_shot(weapon, WeaponBuild.suppressed(weapon), WeaponBuild.compensated(weapon), shot_hush)
	WorldStimuli.gunshot(weapon, global_position, WeaponBuild.suppressed(weapon), self, WeaponBuild.compensated(weapon), WeaponBuild.hush(weapon) * shot_hush)
	var mode := String(gun["mode"])
	_breath_shot = breath_held() and mode != "rocket"
	_breath = 0.0
	if mode == "rocket":
		_shot_left = 0.12
		_fire_rocket(gun)
	elif mode in ["crossbow", "bow"]:
		_fire_bolt(gun)
	elif int(gun["pellets"]) > 1:
		_fire_pellets(gun)
	else:
		_fire_hitscan(gun, 0.0)
	_apply_kick(gun)
	_breath_shot = false
	shots_fired += 1
	if humanoid and humanoid.has_method("fire"):
		humanoid.fire()
	if bool(gun.get("casing", false)):
		_casing_wait = WeaponHandling.eject_delay(weapon)
		if _casing_wait == 0.0:
			_casing_wait = -1.0
			_eject_casing()


func _aim() -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return {}
	var screen := get_viewport().get_visible_rect().size * 0.5
	return {
		"from": cam.project_ray_origin(screen),
		"dir": cam.project_ray_normal(screen),
	}


func _muzzle() -> Vector3:
	var muzzle := global_position + Boot.surface_up(global_position) * 1.25
	if humanoid and humanoid.has_method("muzzle_position"):
		muzzle = humanoid.muzzle_position()
	return muzzle


func _sight_steadiness() -> float:
	return camera_rig.sight_steadiness() if camera_rig and camera_rig.has_method("sight_steadiness") else 0.0


func _virtual_spread(gun: Dictionary, extra_spread: float = 0.0) -> float:
	return float(gun["spread"]) * WeaponSights.spread_scale(weapon, _sight_steadiness()) * loot_spread_scale() + extra_spread


## Current game spread, as used by the existing simulation. Pure HUD read.
func reticle_spread() -> float:
	if is_instance_valid(gun_post):
		return float(gun_post.gun["spread"])
	var gun := loaded_gun()
	if gun.is_empty() or String(gun.get("mode", "")) in ["rocket", "saw", "melee", "flame"]:
		return 0.0
	if int(gun.get("pellets", 1)) > 1:
		return float(gun["spread"]) * loot_spread_scale()
	return _virtual_spread(gun)


## One round from the gun on a vehicle. It is worked out as from the gun it is like.
func fire_mounted(post: Dictionary) -> void:
	shot_hush = 1.0
	_impact_count = 0
	var was := weapon
	weapon = String(post["like"])
	if _audio:
		_audio.play_shot(String(post["sound"]))
	WorldStimuli.gunshot(weapon, global_position, false, self, false, 1.0)
	var aim := _aim()
	if not aim.is_empty():
		var from: Vector3 = aim["from"]
		# What is beside the gun or behind it is not in the way.
		var pin: Vector3 = gun_post.cradle.global_position
		var dir := _spread_dir(aim["dir"], float(post["spread"]) * (0.6 if Input.is_action_pressed("weapon_aim") else 1.0))
		from += dir * maxf(0.0, (pin - from).dot(dir))
		_shot_dir = dir
		_send_rounds(post, Rounds.of(weapon), from, [dir], 0.0, gun_post.anchor()["position"], 1.0)
		var port: Transform3D = gun_post.port()
		throw_case(weapon, port.origin, -port.basis.z, ride_vehicle.velocity if is_instance_valid(ride_vehicle) else Vector3.ZERO, self)
	if is_instance_valid(ride_vehicle) and ride_vehicle.view:
		ride_vehicle.view.bump(float(post["kick"]))
	elif is_instance_valid(gun_post.holder):
		gun_post.holder.bump(float(post["kick"]))
	shots_fired += 1
	weapon = was


func mounted_click(cue: String) -> void:
	if _audio:
		_audio.play_mounted(cue)


func _fire_hitscan(gun: Dictionary, extra_spread: float) -> void:
	var aim := _aim()
	if aim.is_empty():
		return
	var dir: Vector3 = aim["dir"]
	var spread := _virtual_spread(gun, extra_spread)
	if spread > 0.0:
		dir = _spread_dir(dir, spread)
	_shot_dir = dir
	_send_rounds(gun, Rounds.SLUG if slugs and Weapons.has_slugs(weapon) else AmmoTypes.load_of(weapon, String(gun.get("round", ""))), aim["from"], [dir], _behind(aim), _muzzle(), float(gun["flash"]))


func _fire_pellets(gun: Dictionary) -> void:
	var aim := _aim()
	if aim.is_empty():
		return
	var ways: Array[Vector3] = []
	for i in int(gun["pellets"]):
		ways.append(_spread_dir(aim["dir"], float(gun["spread"]) * loot_spread_scale()))
	_shot_dir = ways[-1]
	_send_rounds(gun, Rounds.of(weapon), aim["from"], ways, _behind(aim), _muzzle(), float(gun["flash"]))


## How far the eye is behind the shooter. A round is not any later for that.
func _behind(aim: Dictionary) -> float:
	return maxf(0.0, (global_position - (aim["from"] as Vector3)).dot(aim["dir"]))


## The bullets leave. Whatever they meet within the first tick is hit before this is over.
func _send_rounds(gun: Dictionary, load: Array, from: Vector3, ways: Array[Vector3], behind: float, muzzle: Vector3, flash: float) -> void:
	var sent: Dictionary = rounds.send(weapon, gun, load, from, ways, behind, muzzle, _breath_shot)
	var ends: Array = sent["ends"]
	var late: int = sent["late"]
	_show_shot(muzzle, ends, flash, ends.slice(0, ends.size() - late))
	if late == 0:
		rounds_landed.emit(muzzle, ends)
	elif FX.tracer_class(weapon) == "marksman":
		FX.vapor(self, muzzle, ends[-1], Rounds.time_to(load, muzzle.distance_to(ends[-1])), _flash_view_layer != 1)


## One bullet covers this much of its path. Says what it met, or nothing. `power` is the share of
## its damage that it still has here.
func round_path(shell: FlyingRounds.Shell, one: FlyingRounds.Round, way: Vector3, along: float, power: float) -> Dictionary:
	var was := weapon
	weapon = shell.weapon
	_impact_count = shell.impacts
	_shot_dir = way
	_round = float(shell.gun["damage"]) * power * one.left
	_round_kind = String(shell.gun.get("round", ""))
	BallisticsManager.cuts = AmmoTypes.figure(_round_kind, "cover")
	BallisticsManager.worn = one.spent + PenetrationSolver.budget_of(PenetrationSolver.caliber_of(weapon)) * BallisticsManager.cuts * (1.0 - power)
	_gone_through = one.passed
	var best := _pick_combat_target(one.at, way, along, float(shell.gun["aim"]))
	var met := {}
	if best != null or not _wall_hit.is_empty():
		var end := _shot_end(best, one.at, way, along)
		met = {"position": end}
		if best != null:
			_went_in(best)
			var held := _breath_shot  # The shot that is being fired still has its kick to come.
			_breath_shot = shell.breath
			var kept := BallisticsManager.keep_before(self, (_picked_contact - one.at).dot(way))
			var dealt := _hurt_combat_target(best, _round * kept, _picked_zone)
			_breath_shot = held
			met["dealt"] = dealt
			met["zone"] = _picked_zone
			if one.passed.size() < int(AmmoTypes.figure(_round_kind, "bodies", 0.0)) and not best.is_in_group("barrels"):
				met["through"] = best
				one.left *= kept
				one.spent += BallisticsManager.used_before((_picked_contact - one.at).dot(way))
			if dealt > 0.0:
				_show_body_hit(best, end, way)
	else:
		one.left *= BallisticsManager.keep(self)
		one.spent += BallisticsManager.used
	BallisticsManager.worn = 0.0
	BallisticsManager.cuts = 1.0
	_gone_through = NOBODY
	_round_kind = ""
	_round = -1.0
	shell.impacts = _impact_count
	weapon = was
	return met


## Everything one shot hit at the same moment counts as one.
func rounds_met(shell: FlyingRounds.Shell, met: Array[Dictionary]) -> void:
	var total := 0.0
	var zone := -1
	for hit in met:
		if float(hit.get("dealt", 0.0)) > 0.0:
			total += hit["dealt"]
			if zone < 0 or hit["zone"] == Zombie.Zone.HEAD:
				zone = hit["zone"]
	if total <= 0.0:
		return
	var was := weapon
	weapon = shell.weapon
	_mark_hit(zone, total)
	weapon = was


## What the bullet now landing does to things, or the gun in hand if none is.
func _round_damage() -> float:
	return _round if _round >= 0.0 else float(Weapons.spec(weapon).get("damage", 1.0))


func _fire_rocket(gun: Dictionary) -> void:
	var aim := _aim()
	if aim.is_empty():
		return
	var muzzle := _muzzle()
	var dir: Vector3 = (aim["dir"] as Vector3).normalized()
	var lobbed: bool = gun.get("flies", "") == "grenade"
	if lobbed:
		dir = _lob_from(muzzle, aim["from"], dir)
	_show_shot(muzzle, [muzzle + dir * 1.4], float(gun["flash"]))
	_shot_left = 0.16
	var rocket := Node3D.new()
	rocket.set_script(GrenadeRound if lobbed else load("res://scripts/rocket.gd"))
	var host := get_parent()
	if host:
		host.add_child(rocket)
	else:
		add_child(rocket)
	rocket.launch(muzzle + dir * 0.35, dir, self, float(gun["damage"]), float(gun.get("splash", 4.6)), float(gun["range"]))


## Up to the distance it is sighted in for, a grenade comes down where the sight points.
func _lob_from(muzzle: Vector3, eye: Vector3, dir: Vector3) -> Vector3:
	var start := eye + dir * maxf(0.0, (muzzle - eye).dot(dir))
	var far := start + dir * GrenadeRound.ZERO
	var query := PhysicsRayQueryParameters3D.create(start, far, 1)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and start.distance_to(hit["position"]) > 2.0:
		far = hit["position"]
	return GrenadeRound.lobbed(muzzle, far)


func _fire_bolt(gun: Dictionary) -> void:
	var aim := _aim()
	if aim.is_empty() or get_parent() == null:
		return
	var dir := _spread_dir(aim["dir"], _virtual_spread(gun))
	# Start level with the player, so the shoulder camera does not hit things behind them.
	var from: Vector3 = aim["from"]
	from += dir * maxf(0.0, (global_position - from).dot(dir))
	var tip: Vector3 = _visual_anchor().get("position", _muzzle())
	var bolt: Node3D = Arrow.new() if weapon == "bow" else Bolt.new()
	if weapon == "bow":
		bolt.loose(_bow_draw)
	get_parent().add_child(bolt)
	# Friends see one fly to where this one is meant to go.
	var wall := _world_hit(from, dir, float(gun["range"]))
	var stops: Array = [wall.get("position", from + dir * float(gun["range"]))]
	net_shot.emit(tip, stops)
	rounds_landed.emit(tip, stops)
	bolt.breath = _breath_shot
	bolt.launch(self, from, dir, tip, float(gun["range"]))


## A bolt or an arrow covers this much of its path. Says what it met, or nothing.
func bolt_path(from: Vector3, dir: Vector3, reach: float, kind := "crossbow", power := 1.0, breath := false) -> Dictionary:
	var gun := Weapons.spec(kind)
	_impact_count = 0
	_shot_dir = dir
	var best := _pick_combat_target(from, dir, reach, float(gun["aim"]))
	if best == null and _wall_hit.is_empty():
		return {}
	var end := _shot_end(best, from, dir, reach)
	if best == null:
		return {"position": end, "sticks": true}
	_went_in(best)
	_breath_shot = breath
	var dealt := _hurt_combat_target(best, float(gun["damage"]) * power, _picked_zone, kind)
	_breath_shot = false
	if dealt > 0.0:
		_show_body_hit(best, end, dir)
		_mark_hit(_picked_zone, dealt)
	return {"position": end, "target": best}


func _spread_dir(dir: Vector3, spread: float) -> Vector3:
	var up := Boot.surface_up(global_position)
	var right := dir.cross(up)
	if right.length() < 0.001:
		right = dir.cross(Vector3.RIGHT)
	right = right.normalized()
	var lift := right.cross(dir).normalized()
	return (dir + right * randf_range(-spread, spread) + lift * randf_range(-spread, spread)).normalized()


func _trace_combat_shot(from: Vector3, dir: Vector3, reach: float) -> Dictionary:
	var targets := combat_targets()
	var params := PhysicsRayQueryParameters3D.create(from, from + dir * reach, 1)
	# Movement bodies are not damage geometry. Only the level can stop this ray.
	var excluded: Array[RID] = [get_rid()]
	if is_instance_valid(ride_vehicle) and ride_vehicle is CollisionObject3D:
		excluded.append(ride_vehicle.get_rid())
	for node in targets:
		if is_instance_valid(node) and node is CollisionObject3D:
			excluded.append(node.get_rid())
	params.exclude = excluded
	var obstruction := get_world_3d().direct_space_state.intersect_ray(params)
	var end: Vector3 = obstruction.get("position", params.to)
	var result := {"position": end}
	for node in targets:
		if not is_instance_valid(node) or node.get("dead"):
			continue
		var body: Node3D = node.get("humanoid")
		if not is_instance_valid(body) or not body.has_method("intersect_skin"):
			continue
		var surface: Dictionary = body.intersect_skin(from, end)
		if surface.is_empty():
			continue
		end = surface["position"]
		result = {"position": end, "target": node, "surface": surface["surface"]}
	return result


var rounds := FlyingRounds.new()
var _round := -1.0  # Damage of the bullet that is landing right now.
const NOBODY: Array[Node] = []
var _gone_through: Array[Node] = NOBODY  # Whom the bullet now flying has behind it.
var _picked_contact := Vector3.ZERO
var _contact := Vector3.ZERO  # Where the bullet now landing met the body, for its flinch.
func _pick_combat_target(from: Vector3, dir: Vector3, reach: float, aim_radius: float) -> Node:
	var best: Node = null
	var best_along := reach
	_picked_zone = Zombie.Zone.BODY
	_wall_hit = _world_hit(from, dir, reach)
	# Glass stops no bullet. It breaks unless the shot ends before it.
	var glass: Array[Dictionary] = []
	while glass.size() < 6 and not _wall_hit.is_empty() and (_wall_hit["collider"] as Node).is_in_group("glass_panes"):
		glass.append(_wall_hit)
		_wall_hit = _world_hit(from, dir, reach, glass)
	_wall_hit = BallisticsManager.continue_shot(self, from, dir, reach, _wall_hit, glass)
	var wall_along: float = reach if _wall_hit.is_empty() else (_wall_hit["position"] - from).dot(dir)
	var end := from + dir * wall_along
	# The nearest first, so that the bodies behind the one it hits are ruled out at once.
	var targets := combat_targets()
	var order: Array[Vector2] = []
	for i in targets.size():
		if is_instance_valid(targets[i]) and not targets[i].get("dead") and targets[i] not in _gone_through:
			order.append(Vector2(from.distance_squared_to(targets[i].global_position), i))
	order.sort()
	for each in order:
		var node := targets[int(each.y)]
		var point := combat_target_center(node)
		var zone := Zombie.Zone.BODY
		if node.is_in_group("barrels"):
			zone = node.zone_on_ray(from, dir, aim_radius)
			if zone < 0:
				continue
		else:
			var body: Node3D = node.get("humanoid")
			if is_instance_valid(body) and body.has_method("intersect_skin"):
				var surface: Dictionary = body.intersect_skin(from, end)
				if surface.is_empty():
					continue
				point = surface["position"]
				if node.has_method("zone_on_ray"):
					zone = maxi(Zombie.Zone.BODY, node.zone_on_ray(from, dir, aim_radius))
			elif node.has_method("zone_on_ray"):
				zone = node.zone_on_ray(from, dir, aim_radius)
				if zone < 0:
					continue
			else:
				continue
		var along := (point - from).dot(dir)
		if along < 0.0 or along > wall_along or along >= best_along:
			continue
		best_along = along
		end = from + dir * along
		best = node
		_picked_zone = zone
		_picked_contact = point
	for pane in glass:
		if (pane["position"] - from).dot(dir) < best_along:
			_strike_breakable(pane, dir, 1.0, &"shot")
	# Planks a round goes through are hit by it all the same.
	for cover in BallisticsManager.last_hits:
		if cover.has("collider") and (cover["position"] - from).dot(dir) < best_along:
			_strike_breakable(cover, dir, _round_damage() * float(cover["carried"]), &"shot")
	return best


# First solid thing on the way, starting level with the player so the wall
# behind the shoulder camera does not block shots.
func _world_hit(from: Vector3, dir: Vector3, reach: float, passed: Array[Dictionary] = []) -> Dictionary:
	var start := from + dir * maxf(0.0, (global_position - from).dot(dir))
	var query := PhysicsRayQueryParameters3D.create(start, from + dir * reach, 1)
	var skip := shot_skips()
	for hit in passed:
		skip.append(hit["rid"])
	query.exclude = skip
	return get_world_3d().direct_space_state.intersect_ray(query)


## What no bullet of this player is stopped by: the bodies they walk in, and theirs.
func shot_skips() -> Array[RID]:
	var skip: Array[RID] = [get_rid()]
	if is_instance_valid(ride_vehicle) and ride_vehicle is CollisionObject3D:
		skip.append(ride_vehicle.get_rid())
	for node in combat_targets():
		if node is CollisionObject3D:
			skip.append(node.get_rid())
	return skip


func _shot_end(best: Node, from: Vector3, dir: Vector3, reach: float) -> Vector3:
	_contact = _picked_contact if best != null else Vector3.ZERO
	if best != null:
		return _picked_contact
	if _wall_hit.is_empty():
		return from + dir * reach
	show_impact(_wall_hit["position"], _wall_hit["normal"], _wall_hit["collider"], dir)
	var struck: Object = _wall_hit["collider"]
	if struck is Node and struck.has_method("shot_hit") and (struck.is_in_group("vehicles") or struck.is_in_group("aircraft")):
		struck.shot_hit(_round_damage(), _wall_hit["position"])
	var host := get_parent()
	if host and host.get("forts") and host.forts and host.forts.has_method("note_shot"):
		host.forts.note_shot(_wall_hit["collider"], _round_damage())
	_strike_breakable(_wall_hit, dir, _round_damage(), &"shot")
	if struck is Node and struck.has_method("locked") and struck.locked() and struck.lock.has_method("shot"):
		struck.lock.shot(_wall_hit["position"], dir, _round_damage())
	return _wall_hit["position"]


## Without a collider, the effect looks for what is at that point itself.
func show_impact(at: Vector3, normal: Vector3, collider: Object = null, incoming: Vector3 = _shot_dir) -> void:
	# A shotgun blast should cost at most two sprays, even at point blank. Every pellet
	# leaves its hole, though. Blades leave none.
	var marks := not Weapons.is_melee(weapon)
	if not marks and _impact_count >= 2:
		return
	var surface := FX.surface_at(get_parent(), at, normal, collider)
	if marks:
		FX.mark(get_parent(), at, normal, surface, collider, weapon)
	if _impact_count < 2:
		_impact_count += 1
		FX.burst(get_parent(), at, normal, surface, incoming)
		WorldSfx.play_impact("steel" if surface == "metal" else "dirt", at)


## Zombies bleed and spark by themselves. A rival in the arenas shows the hit here.
func _show_body_hit(node: Node, at: Vector3, dir: Vector3) -> void:
	if node == null or node is Zombie or node.is_in_group("barrels") or _impact_count >= 2:
		return
	_impact_count += 1
	FX.blood(get_parent(), at, _movement_up() * 0.35 - dir, 11 if _picked_zone == Zombie.Zone.HEAD else 6)


## One shot, blow or blast landed. `at` says where and `body` on whom, when nothing went through
## _hurt_combat_target().
func _mark_hit(zone: int, amount: float, at := Vector3.INF, body: Node = null) -> void:
	var stopped := _plates_held or (zone >= Zombie.Zone.VEST and not _went_through)
	report_hit(HitFeedback.of(zone, stopped))
	if not _tell_felt():
		hit_damage.emit(amount, hit_marker_tint, at, body.get_instance_id() if body else 0)


## Shows what each body took since the last time. Says whether there was anything.
func _tell_felt() -> bool:
	var now := Time.get_ticks_msec()
	var told := false
	# Each body that was hit gets its own number. The pellets of one shell are one.
	for who: int in _felt:
		var row: Dictionary = _felt[who]
		if now - int(row["ms"]) <= FELT_MS:
			hit_damage.emit(row["amount"], HitFeedback.TINTS[row["kind"]], row["at"], who)
			told = true
	_felt.clear()
	return told


## Keeps what a hit cost a body until _mark_hit() shows it.
func _note_felt(node: Node, amount: float, zone: int, at: Vector3) -> void:
	if amount <= 0.0:
		return
	var stopped := _plates_held or (zone >= Zombie.Zone.VEST and not _went_through)
	var kind := HitFeedback.of(zone, stopped)
	var who := node.get_instance_id()
	var now := Time.get_ticks_msec()
	var row: Dictionary = _felt.get(who, {})
	if row.is_empty() or now - int(row["ms"]) > FELT_MS:
		row = {"amount": 0.0, "kind": kind, "at": at}
	row["amount"] += amount
	row["ms"] = now
	if kind == HitFeedback.Kind.HEAD:
		row["kind"] = kind
		row["at"] = at
	_felt[who] = row


## Counts every hit, kill and broken plate of this player, and plays the cue if hit sounds are on.
## The screen shows none of it but the damage number: the body shows the rest. `kind` is one of
## HitFeedback.Kind.
func report_hit(kind: HitFeedback.Kind) -> void:
	hit_kind = kind
	hit_marker = maxf(hit_marker, HitFeedback.HOLD[kind])
	hit_marker_tint = HitFeedback.TINTS[kind]
	match kind:
		HitFeedback.Kind.KILL:
			kills_marked += 1
		HitFeedback.Kind.CRACK:
			armor_breaks += 1
		_:
			hit_was_head = kind == HitFeedback.Kind.HEAD
			hits_marked += 1
	if _audio:
		_audio.play_cue(HitFeedback.CUES[kind])
	if kind == HitFeedback.Kind.HEAD:
		headshot_felt()


## Distinct headshot feedback: a short camera hitch.
func headshot_felt() -> void:
	if camera_rig and camera_rig.has_method("add_shake"):
		camera_rig.add_shake(0.016, 0.007, 16.0)


func confirm_kill() -> void:
	report_hit(HitFeedback.Kind.KILL)
	if camera_rig and camera_rig.has_method("add_shake"):
		camera_rig.add_shake(0.020, 0.010, 14.0)


## A plate or helmet came apart. Only the player who just shot that body is told.
func armor_broken(body: Node) -> void:
	if body.get_instance_id() == _struck and Time.get_ticks_msec() - _struck_ms <= ARMOR_BREAK_MS:
		report_hit(HitFeedback.Kind.CRACK)


const AGAINST := {"raiders": "raider", "rivals": "rival", "wildlife": "game"}  # The figures in ammo_types.gd.


func _hurt_combat_target(node: Node, amount: float, zone: int = Zombie.Zone.BODY, with: String = "") -> float:
	if node == null or not node.has_method("take_hit"):
		return 0.0
	_plates_held = false
	_struck = node.get_instance_id()
	_struck_ms = Time.get_ticks_msec()
	if node is Zombie:
		node.hit_by = "" if zone == Zombie.Zone.BLAST else (with if with != "" else weapon)
		node.struck_how = _how
		if with == "":
			node.hit_round = _round_kind
		node.hit_at = _contact
		node.hit_from = global_position
		var melee_blow := zone == Zombie.Zone.MELEE or with == "kick" or Weapons.is_melee(weapon)
		if melee_blow:
			var aim := _aim()
			node.hit_dir = aim["dir"] if not aim.is_empty() else cam_forward
			node.hit_line = aim["from"] if not aim.is_empty() and with != "kick" else Vector3.INF
		else:
			node.hit_dir = Vector3.ZERO
	var spot := _contact
	if spot == Vector3.ZERO:
		spot = combat_target_center(node) if node.has_method("aim_center") else (node as Node3D).global_position
	_contact = Vector3.ZERO
	amount *= damage_scale * loot_damage_scale() * (HEADSHOT * WeaponBuild.Mods.headshot_scale(weapon) if zone == Zombie.Zone.HEAD else 1.0)
	if zone == Zombie.Zone.MELEE:
		amount *= SkillTrees.modifier("melee_damage_mult")
	# A swing at the head comes with its zone, and is a swing all the same.
	var by_hand := with == "" and (zone == Zombie.Zone.MELEE or zone == Zombie.Zone.HEAD and (weapon == "" or Weapons.is_melee(weapon)))
	if node is Zombie:
		node.set_meta(&"by_hand", by_hand or zone == Zombie.Zone.MELEE)
	if node is Zombie and by_hand:
		if _close_infected() == 1:
			amount *= SkillTrees.modifier("duel_damage_mult")
		if _from_behind(node):
			node.set_meta(&"unaware_at", Time.get_ticks_msec())
			if SkillTrees.modifier("silent_kill_bonus") > 0.0 and node.kind < Zombie.Kind.BRUTE:
				amount = maxf(amount, TAKEN_BY_SURPRISE)
	if _breath_shot and node is Zombie:
		amount *= BREATH_HITS
	if node is Zombie and SkillTrees.modifier("crowd_damage_mult") > 1.0 and _close_infected() >= CROWD:
		amount *= SkillTrees.modifier("crowd_damage_mult")
	if _round_kind != "" and with == "" and not node is Zombie:
		for group: String in AGAINST:
			if node.is_in_group(group):
				amount *= node.round_worth(_round_kind, zone) if node.has_method("round_worth") else AmmoTypes.figure(_round_kind, AGAINST[group])
				break
	# What it costs them, for the number on screen.
	var felt: float = node.after_armor(amount, zone) if node is Zombie else amount
	_went_through = felt >= amount * (node.flesh_takes(zone) if node is Zombie else 1.0) - 0.0001
	if match_hit.is_valid():
		var plates := float(node.get_meta("pillar_armor", 0.0))
		if not match_hit.call(node, amount, zone):
			return 0.0
		_plates_held = plates >= amount
		if plates > 0.0 and float(node.get_meta("pillar_armor", 0.0)) <= 0.0:
			FX.armor_shatter(get_parent(), combat_target_center(node), -_shot_dir)
			armor_broken(node)
		landed.emit(node, zone, _how, with)
		_note_felt(node, felt, zone, spot)
		return felt
	var killed: bool = node.take_hit(amount, zone)
	if killed:
		confirm_kill.call_deferred()
		kills += 1
		Career.note_kill("" if with == "kick" else weapon, zone == Zombie.Zone.HEAD)
	landed.emit(node, zone, _how, with)
	if bool(node.get("dead")) and not killed:
		return 0.0
	_note_felt(node, felt, zone, spot)
	return felt


## Somebody who knows of nothing, with their back to the player.
func _from_behind(node: Node3D) -> bool:
	return Practice.unaware(node, self) and (-node.global_basis.z).dot(node.global_position.direction_to(global_position)) < 0.2


## Whether the player has held their breath for long enough, with One breath.
func breath_held() -> bool:
	return _breath >= BREATH_TIME and SkillTrees.modifier("one_breath_bonus") > 0.0


func _tick_breath(delta: float) -> void:
	_breath = _breath + delta if is_aiming() and velocity.length_squared() < 0.09 else 0.0


## How many infected are round the player. Kept for a moment, because one blast of pellets asks
## many times.
func _close_infected() -> int:
	var now := Time.get_ticks_msec()
	if now >= _crowd_until:
		_crowd_until = now + CROWD_KEPT
		var close := 0
		for zombie in get_tree().get_nodes_in_group("zombies"):
			if zombie.get("dead") != true and zombie.global_position.distance_squared_to(global_position) < CROWD_NEAR * CROWD_NEAR:
				close += 1
		_close_by = close
	return _close_by


func _apply_kick(gun: Dictionary) -> void:
	var held := BREATH_KICKS if _breath_shot else 1.0
	if humanoid and humanoid.has_method("kick"):
		humanoid.kick(float(gun["kick"]) * WeaponBuild.recoil_scale(weapon) * loot_recoil_scale() * SkillTrees.modifier("recoil_mult") * held)
	if camera_rig and camera_rig.has_method("add_recoil"):
		var view_kick := float(gun["recoil"]) * WeaponBuild.recoil_scale(weapon) * loot_recoil_scale() * SkillTrees.modifier("recoil_mult") * held
		var recovery := float(gun["recover"])
		_burst = 0.0 if _burst_gun != weapon else GunFeel.resume(_burst, _since_shot, Weapons.cycle_time(weapon))
		_burst_gun = weapon
		var one := GunFeel.step(weapon, _burst)
		# A turn of the view to the right is below zero.
		var across := -(one.y + randf_range(-1.0, 1.0) * GunFeel.WANDER * GunFeel.CHANCE) * view_kick
		view_kick *= one.x
		# The gun in the hands leans the way the aim goes.
		shot_side = clampf(across / maxf(float(gun["recoil"]), 0.001) / GunFeel.WANDER, -1.0, 1.0)
		_burst += 1.0
		_since_shot = 0.0
		camera_rig.add_recoil(view_kick, across, recovery, WeaponHandling.feel(weapon))
		if is_instance_valid(ride_vehicle):
			var cam := get_viewport().get_camera_3d()
			if cam:
				cam.rotate_object_local(Vector3.RIGHT, view_kick * 0.01)


func _tick_casing(delta: float) -> void:
	# A bolt or a pump throws the case only when it opens.
	if _casing_wait > 0.0:
		_casing_wait -= delta
		if _casing_wait <= 0.0:
			_casing_wait = -1.0
			_eject_casing()


## `nth` counts the cases that fall out of an open cylinder together.
func _eject_casing(nth: int = -1) -> void:
	if not WeaponHandling.PORTS.has(weapon) or humanoid == null:
		return
	var port: Array = WeaponHandling.PORTS[weapon]
	var ahead: Vector3 = (port[0] as Vector3) + Vector3.RIGHT
	var at: Vector3 = humanoid.gun_point(port[0])
	var front: Vector3 = humanoid.gun_point(ahead)
	if camera_rig and camera_rig.has_method("view_gun_point"):
		at = camera_rig.view_gun_point(port[0], at)
		front = camera_rig.view_gun_point(ahead, front)
	throw_case(weapon, at, front - at, velocity, self, nth)


## Throw one empty case of this gun from its port, for whoever fired it. All of them share the
## same few cases, so no fight can fill the street with brass. `nth` is as in _eject_casing.
func throw_case(kind: String, at: Vector3, along: Vector3, drift: Vector3, who: Node3D, nth: int = -1) -> void:
	var port: Array = WeaponHandling.PORTS[kind]
	# The one thrown longest ago, whether or not it is still lying about.
	var shell := _casings[_next_casing]
	_next_casing = (_next_casing + 1) % _casings.size()
	shell.again()
	shell.thrower = (who as CollisionObject3D).get_rid() if who is CollisionObject3D else RID()
	# Over the shoulder a case is a few pixels long, so there it is drawn a little larger.
	var near: bool = who == self and camera_rig != null and camera_rig.has_method("in_eye_view") and camera_rig.in_eye_view()
	shell.shape(float(port[1]), float(port[2]), bool(port[3]), 1.14 if near else CASE_FAR_SIZE)
	var up := Boot.surface_up(at)
	var barrel := along.normalized()
	var right := barrel.cross(up)
	right = right.normalized() if right.length() > 0.001 else global_transform.basis.x
	var push: Vector3 = right * randf_range(2.2, 3.2) + up * randf_range(1.5, 2.4) - barrel * randf_range(0.25, 0.9)
	if nth >= 0:
		var turn := TAU * nth / 6.0
		at += right * cos(turn) * 0.012 + up * sin(turn) * 0.012
		push = right * cos(turn) * randf_range(0.1, 0.4) - barrel * randf_range(0.7, 1.2) - up * randf_range(0.0, 0.5)
	shell.throw(Transform3D(Basis(right, barrel, right.cross(barrel)), at), push + drift)


# Only the visual source changes; game hit/score and network data remain intact.
func _visual_anchor() -> Dictionary:
	var anchor := _gun_anchor()
	if not anchor.is_empty():
		anchor["aiming"] = is_aiming()
	return anchor


func _gun_anchor() -> Dictionary:
	if is_instance_valid(gun_post) and not dying:
		return gun_post.anchor()
	if dying or weapon.is_empty() or not is_instance_valid(humanoid):
		return {}
	if camera_rig and camera_rig.in_eye_view() and is_instance_valid(camera_rig._view_preview):
		var view = camera_rig._view_preview
		if is_instance_valid(view._model):
			return VISUAL_SHOTS.model_anchor(view._model, weapon, "eye", not view.in_scope())
	return VISUAL_SHOTS.model_anchor(humanoid._rifle, weapon, "body", _flash_view_layer == 1)


## `traced` are the ends that still need a streak drawn to them. A bullet in the air has its own.
func _show_shot(from: Vector3, ends: Array, flash_size: float, traced: Variant = null) -> void:
	net_shot.emit(from, ends)
	if traced == null:
		rounds_landed.emit(from, ends)
	_shot_left = 0.065
	if _visual_shots:
		_visual_shots.enqueue(ends if traced == null else traced, (WeaponHandling.flash_size(weapon) * WeaponBuild.flash_scale(weapon)) if flash_size > 0.0 else 0.0, weapon, String(Weapons.spec(weapon).get("mode", "")) not in ["rocket", "crossbow", "bow"])


func set_muzzle_flash_view_layer(layer: int) -> void:
	_flash_view_layer = layer


func _clear_control_latches() -> void:
	_aim_latched = false
	_crouch_latched = false
	_sprint_latched = false
	_shift_tap_age = 99.0
	tactical = false
	_bow_draw = 0.0  # Or letting go under the map would shoot once it closes.


## The riot shield is up in front.
func is_blocking() -> bool:
	if weapon != Shield.KIND or _arm_spent or hands_full or net_sprinting or traversal or health <= 0.0 or Boot.map_open \
			or match_controls_locked or chat_controls_locked or overlay_locked or dying or fortify_lock:
		return false
	return _wants_aim()


## The infected whose blow lands right now has met the shield.
func holds_off(harm: float) -> bool:
	if not is_blocking() or not Shield.takes(true, self, global_basis):
		return false
	feel_block(harm)
	return true


## The same for anything else that comes at the player from there.
func guards(from: Vector3, harm: float) -> bool:
	if not is_blocking() or not Shield.covers(-global_basis.z, global_position, from, _movement_up()):
		return false
	feel_block(harm)
	return true


## The shield took it, and the arm feels that.
func feel_block(harm: float) -> void:
	brawl.spend(Shield.cost(harm))
	if brawl.stamina <= 0.0:
		_arm_spent = true
		_aim_latched = false
	if humanoid:
		humanoid.jar_shield()
	if camera_rig:
		camera_rig.add_shake(0.016, 0.006, 12.0)
	WorldSfx.play_melee_hit(Shield.KIND, global_position + _movement_up() * 1.2)


## The aim button is held, or was pressed with Toggle Aim on.
func _wants_aim() -> bool:
	return _aim_latched if bool(Settings.get_value("toggle_aim")) else Input.is_action_pressed("weapon_aim")


func is_aiming() -> bool:
	if Boot.map_open or match_controls_locked or chat_controls_locked or overlay_locked or dying and not last_stand or fortify_lock \
			or weapon.is_empty() or weapon == "chainsaw" or Weapons.is_melee(weapon) or _reloading:
		return false
	return _wants_aim()


func _update_stance_inputs() -> bool:
	var aim_toggle := bool(Settings.get_value("toggle_aim"))
	var crouch_toggle := bool(Settings.get_value("toggle_crouch"))
	if not aim_toggle or chat_controls_locked or overlay_locked or weapon.is_empty() or weapon == "chainsaw" or Weapons.is_melee(weapon) and weapon != Shield.KIND or _reloading:
		_aim_latched = false
	elif Input.is_action_just_pressed("weapon_aim"):
		_aim_latched = not _aim_latched
	if not crouch_toggle or chat_controls_locked or overlay_locked:
		_crouch_latched = false
	elif Input.is_action_just_pressed("crouch") and not _modal_held_actions.has(&"crouch"):
		_crouch_latched = not _crouch_latched
	return not chat_controls_locked and not overlay_locked \
			and (kneeling or (_crouch_latched if crouch_toggle else (Input.is_action_pressed("crouch") and not _modal_held_actions.has(&"crouch"))))


func _update_sprint(delta: float, moving: bool, crouching: bool, aiming: bool) -> bool:
	var eligible := moving and not crouching and not aiming and not chat_controls_locked and not overlay_locked
	var toggle := bool(Settings.get_value("toggle_sprint"))
	var pressed := not chat_controls_locked and not overlay_locked and Input.is_action_just_pressed("sprint")
	_shift_tap_age += delta
	# A quick second press upgrades an active sprint instead of switching it off.
	var double_tap := pressed and eligible and not tactical and _shift_tap_age <= TAC_DOUBLE_TAP
	if not toggle or not eligible:
		_sprint_latched = false
	elif pressed and not double_tap:
		_sprint_latched = not _sprint_latched
	# Out of breath, the second press keeps the ordinary sprint going.
	if double_tap and _tac_left >= TAC_LEAST * SkillTrees.modifier("sprint_stamina_mult") and _body_can_run():
		tactical = true
	if pressed:
		_shift_tap_age = 0.0
	var requested := _sprint_latched if toggle else Input.is_action_pressed("sprint")
	if double_tap and toggle:
		_sprint_latched = true
		requested = true
	if not _body_can_run():
		tactical = false
		requested = false
	if tactical:
		var drain := 1.0
		if survival and survival.has_method("sprint_drain"):
			drain = float(survival.sprint_drain())
		_tac_left -= delta * drain
		if _body_limited() and not _sprint_blocked():
			brawl.spend_run(delta, true, drain)
		if _tac_left <= 0.0 or not eligible or not requested or \
				(not weapon.is_empty() and Input.is_action_pressed("attack")):
			tactical = false
	else:
		var recover := 1.0
		if survival and survival.has_method("tac_recover"):
			recover = float(survival.tac_recover())
		_tac_left = minf(_tac_left + delta * _tac_pool() / (TAC_RECOVER_TIME / SkillTrees.modifier("sprint_regen_mult")) * recover, _tac_pool())
		if requested and eligible and _body_limited() and not _sprint_blocked():
			var drain := 1.0
			if survival and survival.has_method("sprint_drain"):
				drain = float(survival.sprint_drain())
			brawl.spend_run(delta, false, drain)
			if not _body_can_run():
				requested = false
	return eligible and requested


## The same reasons a sprint is cancelled after it is asked for. Holding the key then must not spend stamina.
func _sprint_blocked() -> bool:
	return hands_full \
			or (movement_tech != null and movement_tech.blocks_sprint()) \
			or (stealth != null and stealth.blocks_sprint()) \
			or (survival != null and survival.has_method("blocks_sprint") and survival.blocks_sprint())


## Open-world running spends the same stamina as a swing. Matches, practice and the gym do not.
func _body_limited() -> bool:
	return survival != null and not in_match and brawl != null


func _body_can_run() -> bool:
	return not _body_limited() or brawl.can_run()


## Both hands on a ladder or a zipline: the weapon is put away until they let go.
func hold_to(what: Node3D) -> bool:
	if traversal or dying or health <= 0.0 or not is_physics_processing():
		return false
	_clear_control_latches()
	_clear_landing()
	_holstered = weapon
	_set_weapon("")
	if humanoid:
		humanoid.put_away()
	traversal = what
	return true


func let_go(push: Vector3) -> void:
	if is_instance_valid(gun_post) and gun_post.holder and gun_post.holder == traversal:
		gun_post.let_go()  # Or they could not take their own gun again.
	traversal = null
	velocity = push
	if weapon == "" and _holstered != "":
		_set_weapon(_holstered)
	_holstered = ""


## Someone who goes down on a ladder or a cable falls to where friends can reach them.
func _drop_to_floor() -> void:
	var query := PhysicsRayQueryParameters3D.create(global_position + up_direction * 0.3, global_position - up_direction * 400.0, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		global_position = hit["position"] + up_direction * 0.02


## Slow crawl while downed in the open world. Look still works; weapons do not.
func _crawl(delta: float) -> void:
	var up := _movement_up()
	up_direction = up
	Boot.align_to_up(self, up)
	var input := Vector2.ZERO if chat_controls_locked or overlay_locked or Boot.map_open else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var forward := cam_forward - up * cam_forward.dot(up)
	if forward.length() < 0.001:
		forward = -global_transform.basis.z
		forward = forward - up * forward.dot(up)
	forward = forward.normalized()
	var right := forward.cross(up).normalized()
	var wish := right * input.x + forward * (-input.y)
	if wish.length() > 1.0:
		wish = wish.normalized()
	var radial := velocity.dot(up)
	var tangent := velocity - up * radial
	if not is_on_floor():
		radial -= GRAVITY * delta
	tangent = tangent.move_toward(wish * CRAWL_SPEED * (0.5 if last_stand else 1.0), ACCEL * delta)
	if input.length() < 0.1 and is_on_floor():
		tangent = tangent.move_toward(Vector3.ZERO, ACCEL * delta)
	velocity = tangent + up * radial
	move_and_slide()
	net_speed = tangent.length()
	net_sprinting = false
	net_tactical = false
	net_crouching = true
	if last_stand:
		_make_last_stand(delta, up)
	elif humanoid:
		humanoid.set_downed(true)


func _tick_traversal(delta: float) -> void:
	var held := traversal
	var facing: Vector3 = held.carry(delta)
	# In a pod they stand on its floor, however that leans, and walk about on it.
	var up: Vector3 = held.floor_up() if held.has_method("floor_up") else _movement_up()
	var gait: Vector3 = held.gait() if held.has_method("gait") else Vector3.ZERO
	up_direction = up
	Boot.face_direction(self, up, facing)
	var camera := get_viewport().get_camera_3d()
	net_pitch = asin(clampf((-camera.global_basis.z).dot(up), -1.0, 1.0)) if camera else 0.0
	net_speed = gait.length()
	net_sprinting = false
	net_tactical = false
	net_crouching = false
	net_raising = false
	humanoid.set_sprint_style(false, false)
	humanoid.set_player_stance(false, gait, false)
	humanoid.set_weapon_pose(-1.0, net_pitch)
	humanoid.animate(delta, net_speed, false, held.footed(), false, false)
	if camera_rig:
		camera_rig.set_framing(false, false, false)


func _tick_passenger_ride(delta: float) -> void:
	if is_instance_valid(gun_post):
		gun_post.work(delta, not (chat_controls_locked or overlay_locked or match_hold or Boot.map_open))
		return
	if chat_controls_locked:
		_resume_from_modal = true
		_clear_control_latches()
	elif overlay_locked:
		_resume_from_modal = true
	else:
		_update_modal_release_gate()
		if _hotbar_owns_slot_keys():
			pass  # The open-world hotbar takes 1–6 and the wheel.
		elif Input.is_action_just_pressed("weapon_unarmed"):
			_set_weapon("")
		elif Input.is_action_just_pressed("weapon_ak"):
			_set_weapon("ak")
		elif Input.is_action_just_pressed("weapon_m4"):
			_set_weapon("m4")
		elif Input.is_action_just_pressed("weapon_scar"):
			_set_weapon("scar")
		elif Input.is_action_just_pressed("weapon_rattler"):
			_set_weapon("rattler")
		elif Input.is_action_just_pressed("weapon_uzi"):
			_set_weapon("uzi")
		elif Input.is_action_just_pressed("weapon_rpg"):
			_set_weapon("rpg")
		elif Input.is_action_just_pressed("weapon_glock"):
			_set_weapon("glock")
		elif Input.is_action_just_pressed("weapon_mpx"):
			_set_weapon("mpx")
		elif Input.is_action_just_pressed("weapon_svch"):
			_set_weapon("svch")
		elif Input.is_action_just_pressed("weapon_bolt"):
			_set_weapon("bolt")
		elif Input.is_action_just_pressed("weapon_lmg_tan"):
			_set_weapon("lmg_tan")
		elif Input.is_action_just_pressed("weapon_mossberg"):
			_set_weapon("mossberg")
		elif Input.is_action_just_pressed("weapon_mac1014"):
			_set_weapon("mac1014")
		elif Input.is_action_just_pressed("weapon_sawed_off"):
			_set_weapon("sawed_off")
		elif Input.is_action_just_pressed("weapon_chainsaw"):
			_set_weapon("chainsaw")
		elif Input.is_action_just_pressed("weapon_deagle"):
			_set_weapon("deagle")
		elif Input.is_action_just_pressed("weapon_cal50"):
			_set_weapon("cal50")
		elif Input.is_action_just_pressed("weapon_next"):
			_cycle_weapon(1)
		elif Input.is_action_just_pressed("weapon_prev"):
			_cycle_weapon(-1)
	_update_stance_inputs()
	_tick_combat(delta)
	if humanoid:
		var camera := get_viewport().get_camera_3d()
		var up := _movement_up()
		var view_dir := -camera.global_basis.z if camera else -global_basis.z
		var pitch := asin(clampf(view_dir.dot(up), -1.0, 1.0)) if camera else 0.0
		humanoid.set_weapon_pose(reload_phase(), pitch)


func _physics_process(delta: float) -> void:
	_see_what_grips(delta)
	_melee_cd = max(_melee_cd - delta, 0.0)
	hurt_flash = max(hurt_flash - delta, 0.0)
	if dying:
		_strike_in = -1.0
		_die_left -= delta
		if is_instance_valid(carried_by):
			global_position = carried_by.global_position
			velocity = Vector3.ZERO
			net_speed = 0.0
		elif downed_crawl and manual_respawn:
			_crawl(delta)
		else:
			velocity = Vector3.ZERO
		if _die_left <= 0.0 and not manual_respawn:
			respawn()
		return
	if Boot.map_open or match_controls_locked:
		_resume_from_modal = true
		_clear_control_latches()
		_stop_saw()
		return
	if is_instance_valid(ride_vehicle):
		velocity = Vector3.ZERO
		_tick_passenger_ride(delta)
		return
	if chat_controls_locked:
		_resume_from_modal = true
		_clear_control_latches()
	elif overlay_locked:
		_resume_from_modal = true
	else:
		_update_modal_release_gate()
		if traversal:
			pass  # Hands full.
		elif _hotbar_owns_slot_keys():
			pass  # The open-world hotbar takes 1–6 and the wheel.
		elif Input.is_action_just_pressed("weapon_unarmed"):
			_set_weapon("")
		elif Input.is_action_just_pressed("weapon_ak"):
			_set_weapon("ak")
		elif Input.is_action_just_pressed("weapon_m4"):
			_set_weapon("m4")
		elif Input.is_action_just_pressed("weapon_scar"):
			_set_weapon("scar")
		elif Input.is_action_just_pressed("weapon_rattler"):
			_set_weapon("rattler")
		elif Input.is_action_just_pressed("weapon_uzi"):
			_set_weapon("uzi")
		elif Input.is_action_just_pressed("weapon_rpg"):
			_set_weapon("rpg")
		elif Input.is_action_just_pressed("weapon_glock"):
			_set_weapon("glock")
		elif Input.is_action_just_pressed("weapon_mpx"):
			_set_weapon("mpx")
		elif Input.is_action_just_pressed("weapon_svch"):
			_set_weapon("svch")
		elif Input.is_action_just_pressed("weapon_bolt"):
			_set_weapon("bolt")
		elif Input.is_action_just_pressed("weapon_lmg_tan"):
			_set_weapon("lmg_tan")
		elif Input.is_action_just_pressed("weapon_mossberg"):
			_set_weapon("mossberg")
		elif Input.is_action_just_pressed("weapon_mac1014"):
			_set_weapon("mac1014")
		elif Input.is_action_just_pressed("weapon_sawed_off"):
			_set_weapon("sawed_off")
		elif Input.is_action_just_pressed("weapon_chainsaw"):
			_set_weapon("chainsaw")
		elif Input.is_action_just_pressed("weapon_deagle"):
			_set_weapon("deagle")
		elif Input.is_action_just_pressed("weapon_cal50"):
			_set_weapon("cal50")
		elif Input.is_action_just_pressed("weapon_next"):
			_cycle_weapon(1)
		elif Input.is_action_just_pressed("weapon_prev"):
			_cycle_weapon(-1)
	if traversal:
		_tick_traversal(delta)
		return
	var up := _movement_up()
	up_direction = up
	Boot.align_to_up(self, up)

	var radial := velocity.dot(up)
	var tangent := velocity - up * radial

	var input := Vector2.ZERO if chat_controls_locked or overlay_locked or match_hold or Boot.map_open else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var crouching := _update_stance_inputs()
	if _stand_hold:
		if crouching:
			crouching = false
		else:
			_stand_hold = false
	var moving := input.length() > 0.1
	var aiming_pose := is_aiming()
	var locked_move: bool = chat_controls_locked or overlay_locked or match_hold
	if movement_tech:
		crouching = movement_tech.filter_crouch(delta, crouching, net_sprinting, locked_move)
	if stealth:
		crouching = stealth.filter_crouch(delta, crouching, locked_move)
	var proning: bool = stealth != null and stealth.is_prone()
	var stood_from_prone := false
	if stealth and stealth.is_low() and not locked_move:
		var want_stand := (Input.is_action_just_pressed("jump") and not _modal_held_actions.has(&"jump")) \
				or (Input.is_action_just_pressed("sprint") and moving and not _modal_held_actions.has(&"sprint"))
		if want_stand and stealth.try_stand():
			stood_from_prone = proning
			crouching = false
			proning = false
			_crouch_latched = false
			_stand_hold = true
	var sprinting := _update_sprint(delta, moving, crouching, aiming_pose or weapon == Shield.KIND and not _arm_spent and _wants_aim())
	if movement_tech and movement_tech.blocks_sprint():
		sprinting = false
		tactical = false
	if hands_full or stealth and stealth.blocks_sprint() or survival and survival.has_method("blocks_sprint") and survival.blocks_sprint():
		sprinting = false
		tactical = false
	var speed := WALK_SPEED
	if proning:
		speed = stealth.ads_crawl_speed() if aiming_pose else stealth.crawl_speed()
	elif crouching:
		speed = CROUCH_SPEED
	elif tactical:
		speed = TAC_SPRINT_SPEED
	elif sprinting:
		speed = SPRINT_SPEED
	if survival and survival.has_method("move_scale"):
		speed *= float(survival.move_scale(sprinting or tactical))
	if carry:
		speed *= Carry.pace(carry.filled())
	_arm_spent = _arm_spent and brawl.stamina < Shield.RAISE_FROM
	if humanoid:
		humanoid.blocking = is_blocking()
		if humanoid.blocking:
			speed *= Shield.PACE
	speed *= match_pace * (burden_pace if hands_full else 1.0)
	if is_gripped():
		speed *= Zombie.HELD_PACE
	if _land_slow > 0.0:
		speed *= 1.0 - 0.28 * _land_slow
		_land_slow = maxf(0.0, _land_slow - delta * 2.4)
	var forward := cam_forward - up * cam_forward.dot(up)
	if forward.length() < 0.001:
		forward = -global_transform.basis.z
		forward = forward - up * forward.dot(up)
	forward = forward.normalized()
	var right := forward.cross(up).normalized()
	var wish := (right * input.x + forward * (-input.y))
	if wish.length() > 1.0:
		wish = wish.normalized()
	var tech := {}
	if movement_tech:
		tech = movement_tech.before_move(delta, up, forward, wish, locked_move)
	var skip_slide: bool = bool(tech.get("skip_slide", false))
	_note_jump(delta, locked_move or stood_from_prone, tech)
	var carry := 1.0  # Of the speed over the ground, how much is covered.
	if bool(tech.get("override", false)):
		tangent = tech.get("tangent", tangent)
		radial = tech.get("radial", radial)
		crouching = bool(tech.get("crouching", crouching))
		sprinting = bool(tech.get("sprinting", sprinting))
	else:
		var can_jump: bool = _since_floor <= JUMP_LATE and radial < 1.0
		if _jump_asked > 0.0 and can_jump and not (stealth and stealth.blocks_jump()):
			_jump_asked = 0.0
			_since_floor = INF
			radial = JUMP_VELOCITY * (survival.jump_scale() if survival and survival.has_method("jump_scale") else 1.0)
			WorldSfx.play_jump(global_position)
			WorldStimuli.jumped(global_position, self)
		elif not is_on_floor():
			radial -= GRAVITY * (FALL_PULL if radial < 0.0 else 1.0) * delta
		elif movement_tech and movement_tech.jump_cancel_wanted() and is_on_floor():
			radial = JUMP_VELOCITY
		var target := wish * speed
		if is_on_floor():
			if input.length() < 0.1:
				tangent = tangent.move_toward(Vector3.ZERO, DECEL * delta)
			else:
				var reversing := tangent.length_squared() > 0.25 and tangent.dot(target) < 0.0
				var rate := TURN_ACCEL if reversing else ACCEL
				tangent = tangent.move_toward(target, rate * delta)
		else:
			if radial < 0.0:
				# The way down takes less time. It goes just as far, along the same line.
				carry = sqrt(maxf(FALL_PULL, 0.01))
			tangent = tangent.move_toward(target, AIR_ACCEL * carry * delta)

	velocity = tangent * carry + up * radial
	if not skip_slide:
		if is_on_floor() and radial <= 0.0:
			_step_up(tangent, up, delta)
		move_and_slide()
		if carry != 1.0:
			velocity = velocity.slide(up) / carry + up * velocity.dot(up)
	elif movement_tech and not movement_tech.climbing():
		# A climb moves the body itself and has just ended, maybe above the ground. What it stood on
		# before says nothing about that, so look again without going anywhere.
		var on := velocity
		velocity = Vector3.ZERO
		move_and_slide()
		velocity = on
	Career.note_travel(self)
	if movement_tech:
		movement_tech.after_move(delta, up)
	if stealth:
		stealth.after_move(delta)
	_track_landing(delta, -radial, aiming_pose)
	_tick_footsteps(delta, sprinting, crouching, proning)

	up = _movement_up()
	up_direction = up
	var planar := velocity - up * velocity.dot(up)
	var camera := get_viewport().get_camera_3d()
	var view_dir := -camera.global_basis.z if camera else forward
	var shooting := not chat_controls_locked and not overlay_locked and (Input.is_action_pressed("attack") or _pending_shot or _fire_cd > 0.0)
	# In shoulder view the camera sets aim, not the direction the feet travel.
	# Keep the existing free turn during a sprint until the player raises the weapon.
	var shoulder_aim := camera != null and (weapon != "" or faces_view) and (not sprinting or shooting or aiming_pose)
	if shoulder_aim:
		var aim_forward := view_dir.slide(up)
		aim_forward = aim_forward.normalized() if aim_forward.length_squared() > 0.001 else forward
		# Ease the feet back after free-running, but never make the shot wait for the turn.
		_turning_from_sprint = (_turning_from_sprint or net_sprinting) and not (shooting or aiming_pose)
		if _turning_from_sprint and (-global_basis.z).dot(aim_forward) < 0.9986:
			_ease_facing(up, aim_forward, delta)
		else:
			_turning_from_sprint = false
			Boot.face_direction(self, up, aim_forward)
	elif planar.length() > 0.2:
		_ease_facing(up, planar, delta)
	else:
		Boot.align_to_up(self, up)
	_tick_breath(delta)
	# Resolve shots only after the body is facing the same direction as the reticle.
	_tick_combat(delta)
	if sprinting and weapon != "" and not _pending_shot and not Input.is_action_pressed("attack"):
		_raise_left = maxf(_raise_left, TAC_TO_FIRE if tactical else SPRINT_TO_FIRE)
	var raising := weapon != "" and (aiming_pose or shooting)
	humanoid.set_sprint_style(tactical and sprinting, raising)
	var phase := reload_phase()
	var pitch := asin(clampf(view_dir.dot(up), -1.0, 1.0)) if camera else 0.0
	# Animate actual travel (including when a wall stops the capsule), not
	# requested speed. Keep acceleration and combat movement unchanged.
	var travel := get_real_velocity().slide(up)
	var pose_crouch: bool = crouching or proning or (movement_tech != null and movement_tech.wants_crouch())
	humanoid.set_player_stance(pose_crouch, travel, shoulder_aim and is_on_floor())
	humanoid.set_weapon_pose(phase, pitch)
	humanoid.animate(delta, travel.length(), sprinting, is_on_floor(), pose_crouch, weapon != "")
	net_speed = travel.length()
	net_sprinting = sprinting
	net_tactical = tactical and sprinting
	net_crouching = pose_crouch
	net_prone = proning
	net_raising = raising
	net_pitch = pitch
	if camera_rig:
		var tech_owns_drop: bool = movement_tech != null and movement_tech.camera_drop > 0.04
		camera_rig.set_framing(pose_crouch and not proning and not tech_owns_drop, aiming_pose, tactical and sprinting)
		if movement_tech and camera_rig.has_method("set_move_tech"):
			camera_rig.set_move_tech(movement_tech.camera_drop, movement_tech.camera_roll, movement_tech.fov_dip)
		if stealth and stealth.is_prone() and camera_rig.has_method("set_move_tech"):
			camera_rig.set_move_tech(StealthStance.EYE_PRONE, 0.0)


func equip_weapon(kind: String) -> void:
	kind = Weapons.resolve(kind)
	if kind in Weapons.ORDER:
		if collect_weapons and kind != "" and kind not in owned_weapons:
			owned_weapons.append(kind)
			DevMode.remember(kind)
		_set_weapon(kind)


func give_weapon(kind: String) -> void:
	DevMode.give_weapon(self, kind)


func _set_weapon(kind: String) -> void:
	if kind == weapon or not has_weapon(kind) or gun_post != null and kind != "":
		return
	_reloading = false
	_reload_left = 0.0
	_dry_held = false
	_bow_draw = 0.0
	_stop_saw()
	_pending_shot = false
	_strike_in = -1.0
	if brawl:
		brawl.drop()
	_aim_latched = false
	weapon = kind
	_ensure_ammo(kind)
	if humanoid and humanoid.has_method("set_weapon"):
		humanoid.set_weapon(kind)
	_casing_wait = -1.0
	if _audio and _audio.has_method("ready_weapon"):
		_audio.ready_weapon(kind)


func has_weapon(kind: String) -> bool:
	return kind == "" or owned_weapons.is_empty() or kind in owned_weapons


## Open-world hotbar: 1–6 and the wheel belong to hud/tactical_hud.gd.
func _hotbar_owns_slot_keys() -> bool:
	if not bool(get_meta("tactical_hotbar", false)):
		return false
	for i in 6:
		if Input.is_action_just_pressed("hotbar_%d" % (i + 1)):
			return true
	return Input.is_action_just_pressed("weapon_next") or Input.is_action_just_pressed("weapon_prev")


func _cycle_weapon(step: int) -> void:
	var order: Array[String] = Weapons.ORDER.filter(has_weapon)
	var index := order.find(weapon)
	if index < 0:
		index = 0
	_set_weapon(order[(index + step + order.size()) % order.size()])


func net_state() -> Dictionary:
	var pos := global_position
	var q := global_transform.basis.orthonormalized().get_rotation_quaternion()
	var rl := reload_phase()
	return {
		"p": [snappedf(pos.x, 0.01), snappedf(pos.y, 0.01), snappedf(pos.z, 0.01)],
		"q": [snappedf(q.x, 0.001), snappedf(q.y, 0.001), snappedf(q.z, 0.001), snappedf(q.w, 0.001)],
		"s": snappedf(net_speed, 0.1),
		"spr": net_sprinting,
		"tac": net_tactical,
		"cr": net_crouching,
		"pr": net_prone,
		"fl": traversal.footed() if traversal else is_on_floor() or on_fast_rope(),
		"raise": net_raising,
		"rl": snappedf(rl, 0.001),
		"rd": _reload_rounds * 2 + int(_reload_dry) if _reloading else 0,  # Which reload that is a share of.
		"pitch": snappedf(net_pitch, 0.01),
		"w": weapon,
		"gb": WeaponBuild.told(weapon, gun_look()) if weapon != "" else "",  # What is on it.
		"dn": dying,
		"bl": is_blocking(),
		"fs": _flamer.on,
		"lz": humanoid != null and humanoid.laser_on(),
		"lamp": Zombie.Variants.lamp_lit(self),  # Idle infected notice a light on them, whoever runs them.
	}.merged(_held_back_net()).merged(_move_tech_net()).merged(humanoid.actions.net() if humanoid and humanoid.actions else {})


## On the way down from a helicopter, see vehicles/heli_fast_rope.gd.
func on_fast_rope() -> bool:
	return is_instance_valid(ride_vehicle) and ride_vehicle.get("rope") != null and ride_vehicle.rope.riding(self)


## What only some are doing at the moment: the cable of a grapple, a blow held back and the chainsaw.
func _held_back_net() -> Dictionary:
	var made := {}
	if absf(net_lean) > 0.02:
		made["ln"] = snappedf(net_lean, 0.01)
	if grapple and grapple.active():
		made["gh"] = grapple.told()
	if brawl and brawl.winding:
		made["wu"] = snappedf(brawl.charge, 0.01)
	if weapon == "chainsaw" and humanoid and humanoid.visible and _audio:
		var runs: int = SAW_STATES.find(_audio.saw_state())
		if runs > 0:
			made["sw"] = runs
	return made


## The tactical move being shown (slide, dive, prone, vault, mantle, or holding a ladder, rope or zipline) and how far into it,
## so other players see the same pose. Left out while standing, as older builds sent it.
func _move_tech_net() -> Dictionary:
	if on_fast_rope():
		return {"mt": "fastrope", "mw": 1.0}
	if traversal and not dying and traversal.has_method("net_pose"):
		return traversal.net_pose()
	var kind := ""
	var weight := 0.0
	if movement_tech != null:
		kind = String(movement_tech.pose_kind)
		weight = float(movement_tech.pose_weight)
	if kind == "" and stealth != null and stealth.is_prone():
		kind = "prone"
		weight = float(stealth.prone_weight)
	if last_stand:
		return {"mt": "prone", "mw": 1.0, "ls": true}
	if dying or kind == "" or weight <= 0.01:
		return {}
	var made := {"mt": kind, "mw": snappedf(clampf(weight, 0.0, 1.0), 0.01)}
	if kind in ["vault", "mantle"] and movement_tech != null and movement_tech.parkour != null:
		var parkour: Object = movement_tech.parkour
		made["mp"] = snappedf(parkour.progress(), 0.01)
		if parkour.active:
			made["ml"] = MoveTech.pack_ledge(parkour.ledge())
	return made

