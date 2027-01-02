extends CharacterBody3D

# Zombies: wander, notice the player when close, and chase. In zombie rounds they
# follow the arena's navigation mesh instead of walking in a straight line.

signal swung

const BlastWave := preload("res://scripts/blast_wave.gd")
const Flood := preload("res://scripts/world_gen/storm_drains/flood.gd")
const Ragdoll := preload("res://scripts/zombie_ragdoll.gd")
const FX := preload("res://scripts/combat_fx.gd")
const Melee := preload("res://scripts/melee.gd")
const Shield := preload("res://scripts/riot_shield.gd")
const Humanoid := preload("res://scripts/zombie_human.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const Gear := preload("res://scripts/zombie_gear.gd")
const BasePart := preload("res://scripts/player_bases/base_part.gd")
const Wits := preload("res://scripts/zombie_wits.gd")
const Way := preload("res://scripts/zombie_way.gd")
const Limbs := preload("res://scripts/zombie_limbs.gd")
const Nature := preload("res://scripts/zombie_nature.gd")
const Balance := preload("res://scripts/zombie_balance.gd")
enum Kind { WALKER, RUNNER, BRUTE, BOSS }
# VEST and HELMET mean the shot met gear there. The numbers are sent, so add only at the end.
enum Zone { BODY, HEAD, LEGS, MELEE, BLAST, VEST, HELMET }

const WANDER_SPEED := 1.15
const CHASE_SPEED := 2.15
const MARCH_SPEED := 2.0  # In a horde. A little more than the horde itself, so that nobody stays behind.
const MARCH_NEAR := 1.6
const CRAWL_SPEED := 1.05
const NOTICE_RANGE := 11.0
const LOSE_RANGE := 16.0
const GRAVITY := 9.8 * 1.85
const ACCEL := 18.0
const MAX_HEALTH := 3.0
const HIT_RANGE := 1.55
const BODY_GAP := 0.72  # Between its middle and that of a player, as their two bodies leave it.
const OUT_SPEED := 2.5
const HIT_REACH := 2.0
const HIT_HEIGHT := 2.1
# Each kind strikes in its own way. A runner springs from further out and covers the gap
# while it swings. The heavy kinds raise their fists long enough for a player to get clear.
const STRIKE_RANGE := {Kind.WALKER: HIT_RANGE, Kind.RUNNER: 2.9, Kind.BRUTE: 1.75, Kind.BOSS: 1.75}
const HIT_COOLDOWN := {Kind.WALKER: 1.05, Kind.RUNNER: 1.25, Kind.BRUTE: 2.1, Kind.BOSS: 1.9}
const LUNGE_SPEED := 7.4
const LUNGE_STARTS := 0.20  # Seconds before the blow lands that the runner leaves the ground.
# One on the ground springs at the ankles, and a jump clears it.
const ANKLE_RANGE := 2.2
const ANKLE_REACH := 1.5
const ANKLE_HEIGHT := 0.7
const ANKLE_SPEED := 4.4
const KNOCK_DOWN := 0.9  # Seconds before one whose legs gave way starts to crawl.
const LEGS_LEAVE := 0.35  # The share of health left to one that a leg shot would have killed.
# A shot that does not yet drop them still buckles a knee and leaves them limping.
const CRIPPLE_TIME := 1.45
const CRIPPLE_PACE := 0.46
const CRIPPLE_BUCKLE := 0.26
# Freshly turned: short sprints, a long clumsy leap, and a rest when that leap misses.
const FRESH_LEAP := 3.6
const FRESH_LEAP_SPEED := 8.4
const BURST_SPEED := 7.2
const BURST_TIME := 1.3
const BURST_REST := 0.7  # Every sprint costs it this long, reeling on at a stumble.
const REEL_SPEED := 0.8
const WINDED_TIME := 1.35
const HOWL_AGAIN := 14.0
# How a flanker comes round: how wide it swings, and when it has come far enough to close in.
const FLANK_STEP := 0.61
const FLANK_ENOUGH := 1.13
const FLANK_MOST := 2.5  # Its prey keeps turning with it, so it settles for this.
const FLANK_CLOSE := 5.0
const FLANK_BLIND := 1.75  # Further than this from where the prey looks, it goes unseen.
const FLANK_STARED := 0.45  # Looked at this directly on its way in, it breaks off again.
const FLANK_AGAIN := 9.0  # Only from further out than this, and so many times.
const FLANK_ROUNDS := 2
const PACK_FLANK := 8.0  # Metres to another of its kind before a walker peels off with the pack.
const PACK_HEARS := 11.0  # And how far a shot that one of them heard still pulls the rest.
# A sleeper that someone walked up to does not stagger after them. It springs.
const AMBUSH_RANGE := 16.0
const AMBUSH_SPEED := 5.4
const AMBUSH_TIME := 1.6  # At least. From further off it runs for as long as it takes.
const DOORS_EVERY := 12  # Physics steps between looks at which doors are near.
const DOORS_WITHIN := 6.0  # Three metres, and what the quickest covers in that time.
const STEP := 0.3  # Metres. A kerb or a doorstep this low is only a step up.
const LEDGE := 0.65  # And this high it gets up onto, on its hands: a boardwalk, a loading dock's foot.
const VAULT := 1.15  # A fence, a pallet stack or a waist-high wall it can haul itself over.
const HOIST := 1.7  # Metres a second.
const VAULT_PACE := 2.4  # And how fast it goes over a higher edge.
const HOIST_AFTER := 0.3  # Seconds of leaning against it.
const STUCK_AFTER := 0.7  # Seconds of walking into something before it steps round.
const SIDESTEP := 0.9  # The first time. A parked car takes longer than a crate.
const SIDESTEP_MOST := 3.0
const LAMP_EVERY := 0.2  # Seconds between two looks for a light, and how long one must rest on it.
const LAMP_WAKES := 0.4
# Noises, flares and lights further off than anyone it has noticed. See world_stimuli.gd.
const LISTEN_EVERY := 0.25
const FROST_SLOWS := 0.3  # In the hardest frost.
const LURE_PACE := 0.85  # Of its chasing speed.
const LURE_NEAR := 1.7
const LURE_KEEP := 8.0  # Seconds it still heads for where a noise was.
const LURE_LOITER := 2.5  # And stays once it is there.
const PREY_NEAR := 7.0  # Someone in plain sight and this close matters more than any lure.
const RAMS := 2.6  # What a heavy one does to the wall of a base, against what it does to a person.
const CLIMB_TIME := 2.6
const CLIMB_GRIPS := 0.22  # Of that, reaching up,
const CLIMB_UP := 0.70  # until its belly is on the edge,
const CLIMB_OVER := 0.86  # and until it lets go on the other side.
const CLIMB_HANGS := 0.95  # Its feet are this far under the edge then,
const CLIMB_LIES := 0.10  # and its belly this far over it, once it lies there. See _scale_wall in zombie_human.gd.
const BREAKS_FOR := 2.6  # Seconds after a blow at a base that it stays at it and does not step round.
# It comes round step by step, and hardly gets ahead until it faces the way it goes.
const TURNS_ON_PREY := 1.7
const TURNS_WANDERING := 0.45
const SIDEWAYS := Vector2(0.7, 1.9)  # Radians off its way at which it slows down, and by which it stands.
const BLOW_WITHIN := 1.15  # It strikes at what is before it.
const DOUBTS_FROM := Vector2(3.0, 12.0)  # Metres at which it needs no time to believe its eyes, and all of it.
const WATCH_EVERY := 0.2
const HUNGRY := 1.35  # Of its wandering pace, toward something to eat.
const GETS_UP := 0.75
const FlamesOn := preload("res://scripts/flamethrower/flames_on_body.gd")
## How long the fire of one lick holds, before whoever lit it has to say so again.
const SEARED_FOR := 1.3
const PANIC_PACE := 4.4  # What fire makes even a slow one run.
const PANIC_TURN := Vector2(0.35, 0.95)  # Seconds that it keeps to one way.
const FLOORED_FOR := 1.7  # Seconds on the ground after a sledgehammer.
const FED_STAYS := 0.9
## What a small hole in dead flesh is worth, for a pistol or a rifle, against the same round in a living
## one. It has no blood to lose and no breath to take, so only the head is worth what it always was.
static var FLESH_TAKES := 0.78
## Of a hundred that bullets to the body have brought down, so many were not finished.
static var NOT_DONE := 20.0
const NOT_DONE_LEFT := 0.34  # Of its health, when it gets up again.
const NOT_DONE_LIES := Vector2(2.4, 4.6)  # Seconds for which it could be taken for dead.
## How hard each is to push over, by kind and by what it is. See zombie_balance.gd.
const FIRM := {Kind.WALKER: 1.0, Kind.RUNNER: 0.92, Kind.BRUTE: 3.4, Kind.BOSS: 5.0}
const FIRM_BY_NATURE := {Nature.Sort.RECENT: 1.18, Nature.Sort.RIGID: 0.90, Nature.Sort.LAME: 0.84, Nature.Sort.SLACK: 0.84, Nature.Sort.FRAIL: 0.72, Nature.Sort.GUTTED: 0.90}
const HEAD_LEVER := 0.55  # A round to the head turns the head, more than it moves the body.
const PIN_PRICKS := ["bow", "crossbow"]  # They go in and shove nothing.
const BLOW_SHOVES := 0.17  # Of what a hand weapon knocks it back at, what goes into its balance,
const BLAST_SHOVES := 3.4  # and what any blast does.
const LEG_GONE := 0.55  # Metres a second it is tipped to the side of a leg that was shot,
const LEG_MOMENTUM := 0.56  # and the share of its own speed that it goes on over it with.
const TRIPS_FROM := 3.4  # Metres a second from which a body on the ground can bring it down.
const TRIP := 0.34
const DOWN_FOR := Vector2(0.9, 1.9)  # Seconds on the ground before it gets its limbs under it.
const DOWN_MOST := 1.6  # And how much longer it is given when it still rolls.
const WARY_FOR := 3.5  # Seconds after that in which it stands wider and is that much harder to fell.
const WARY := 1.8
# Whoever is thrown takes those behind along.
const BOWLS_FROM := 0.95
const BOWLS_WITHIN := 1.5
const BOWLS_SHARE := 0.62
const BODY_FLIES := 3.2  # Metres a second at which one gets to the next.
const DROPS_NEAR := 9.0  # Metres at which it turns its head to another one that falls.
const STARES := 1.6
const WATCHES_FROM := 40.0
const BODY_HIGH := 0.19  # Metres that a body on the ground is high, for whoever walks over it,
const BODY_WIDE := 0.42  # from how far off it goes up that,
## How often one on foot takes hold of somebody instead of hitting them, in percent,
static var GRABS := 30.0
## what is left of their pace while it does, and how many metres they have to pull before it slips off.
static var HELD_PACE := 0.42
static var PULLS_FREE := 2.8
const GRABS_BY_NATURE := {Nature.Sort.STARVED: 1.6, Nature.Sort.CLOUDED: 1.6, Nature.Sort.GUTTED: 0.5}
const GRABS_AGAIN := 4500  # Milliseconds that somebody who got away is left alone.
const BITES_AFTER := 0.85  # Seconds from the hold to the first bite,
const BITES_EVERY := 1.10  # and from each to the next.
const HOLDS_AT := 0.74  # How close it pulls itself,
const HOLDS_TO := 1.65  # and how far off its hands come loose whatever it wants.
const HOLDS_PACE := 3.6
const SHAKEN_BY := 0.30  # As much out of balance as this, and it has to let go.
const TORN_OFF := 0.62  # Of the pace at which somebody tears away, what drags it after them.
const SWINGS_PAST := 1.25  # Metres a second that a blow at nothing takes it along.
const BODY_SLOWS := 0.62  # and what is left of its pace on top.
const JOSTLES := 2.4  # Metres a second at which one that runs into another shoves it along.
const JOSTLE := 0.20
const TREADS := 0.45  # Metres from the middle of a body on the ground that it stumbles over.
const BEAM_SIGHT := 1.75  # How much further it notices whoever shines a light on it.
const BEAM_HOLD := 1.5
const PROVOKED_FOR := 3.0
const SLAM_RADIUS := 2.7
const SLAM_SHOVE := 7.0
const PATH_EVERY := 0.35
const SAUNTER := 2.2  # Metres a second. One that comes faster takes every step.
const REPLICA_JUMP := 6.0  # Metres between two updates. Nothing on foot is that fast.
const CORPSE_TIME := 8.0
const SINK_TIME := 1.2  # The last of that, spent going under.
const RAM_COUNTS := 900  # Milliseconds a vehicle's hit still counts, for the server's word to arrive.
const MAX_CORPSES := 22  # Beyond this the oldest goes under early.
const CORPSE_STEP := 0.16  # A drop in the ground smaller than this is walked down, not fallen.
# What a bullet of each class does besides its damage. `add` is the shove of one bullet or
# pellet and `most` where that stops adding up. `stop` is how long the zombie has to catch
# itself, once in `again` seconds. `flinch` shakes the body that is drawn. `throw` is how
# fast the killing shot sends it off, and `fall` how hard it goes down.
const SHOVES := {
	"light": {"add": 3.0, "most": 5.0, "stop": 0.0, "again": 0.0, "flinch": 0.85, "throw": 1.3, "fall": 0.8},
	"rifle": {"add": 3.0, "most": 6.0, "stop": 0.14, "again": 0.9, "flinch": 1.0, "throw": 2.0, "fall": 1.0},
	"marksman": {"add": 4.5, "most": 6.0, "stop": 0.30, "again": 0.0, "flinch": 1.5, "throw": 3.4, "fall": 1.5},
	"shotgun": {"add": 1.4, "most": 5.5, "stop": 0.34, "again": 0.0, "flinch": 0.45, "throw": 4.0, "fall": 1.8},
}
# A round to the head rocks it back on its heels, whatever fired it. Seconds it has to catch
# itself, and how long until another can do so again, so nobody is held in place by it.
const REEL := 0.22
const REEL_AGAIN := 1.2
# How much a hit of each class bleeds, 1 for a rifle round, and the hole it leaves, in metres.
const BLEEDS := {"light": [0.65, 0.010], "rifle": [1.0, 0.013], "marksman": [2.0, 0.022], "shotgun": [0.45, 0.010]}
const CUTS := [1.5, 0.030]
const BLOWS := [0.7, 0.020]
# A zombie that has lost a hand or an arm strikes with the other, and one without either bites.
const ONE_ARMED := 0.7
const BITES := 0.5
const BITE_REACH := 0.78
const ONE_ARM_CRAWL := 0.6  # Hauling itself along by one arm.
const LIMB_STOPS := 0.72  # Seconds that losing an arm holds it up.
const SHOVE_OFF := 0.55  # Seconds a kick or a blow keeps it off whoever it had hold of.
const GUESS_COUNTS := 900  # Milliseconds a game that only shows a zombie waits to hear it was right.
const UNARMED := {"add": 3.0, "most": INF, "stop": 0.0, "again": 0.0, "flinch": 1.0, "throw": 1.5, "fall": 1.0}
const DAMAGE := {Kind.WALKER: 12.0, Kind.RUNNER: 10.0, Kind.BRUTE: 24.0, Kind.BOSS: 34.0}
# Each body is modelled at its real height and never scaled: ordinary people are 1.68 m
# to 1.85 m, the brute is 1.90 m and the boss 1.94 m with the helmet. These are the sizes of what can be hit and
# bumped into, against a person of 1.8 m.
const BUILD := {
	Kind.WALKER: Vector3.ONE, Kind.RUNNER: Vector3(0.97, 1.0, 0.97),
	Kind.BRUTE: Vector3(1.14, 1.06, 1.14), Kind.BOSS: Vector3(1.16, 1.08, 1.16),
}
# Who may turn up as each kind. Anyone in the crowd can shamble or run. The two orders are
# offset, so zombies that spawn one after another are never the same person.
const LOOKS := {
	Kind.WALKER: [
		Humanoid.Look.SHAMBLER, Humanoid.Look.WOMAN, Humanoid.Look.MECHANIC, Humanoid.Look.CLERK,
		Humanoid.Look.OFFICE, Humanoid.Look.STUDENT, Humanoid.Look.MOTHER, Humanoid.Look.HUNTER,
		Humanoid.Look.JOGGER, Humanoid.Look.PENSIONER, Humanoid.Look.CAMPER, Humanoid.Look.DRIFTER,
	],
	Kind.RUNNER: [
		Humanoid.Look.OFFICE, Humanoid.Look.WOMAN, Humanoid.Look.CAMPER, Humanoid.Look.STUDENT,
		Humanoid.Look.JOGGER, Humanoid.Look.DRIFTER, Humanoid.Look.RUNNER, Humanoid.Look.HUNTER,
	],
	Kind.BRUTE: [Humanoid.Look.BRUTE], Kind.BOSS: [Humanoid.Look.BOSS],
}

## Who is old enough to have been frail before all this.
const AGED := [
	Humanoid.Look.SHAMBLER, Humanoid.Look.CLERK, Humanoid.Look.PENSIONER, Humanoid.Look.CLERK,
	Humanoid.Look.PENSIONER, Humanoid.Look.SHAMBLER, Humanoid.Look.CLERK, Humanoid.Look.SHAMBLER,
	Humanoid.Look.CLERK, Humanoid.Look.PENSIONER, Humanoid.Look.CLERK, Humanoid.Look.PENSIONER,
]
const LEAN := [Humanoid.Look.JOGGER, Humanoid.Look.RUNNER]

var _doors: Array[Node3D] = []
var _doors_due := 0
var player: Node3D
var kind := Kind.WALKER
var arena_speed := 0.0
# Open world: how fast this one runs, how far it sees, and the area it wanders in.
var chase_speed := CHASE_SPEED
var notice_range := NOTICE_RANGE
var lose_range := LOSE_RANGE
## What it has seen, heard and smelled of people. One without these always knows where they are.
var wits: Wits
## What sort of dead it is, see zombie_nature.gd.
var nature := Nature.new(Nature.Sort.WORN)
var born_as := -1  # For checks and pictures: this one, whatever its number says.
## The base that it came for, see base_attack.gd. It breaks whatever of that stands in its way.
var siege: Node3D
## Where it has to pass first on its way to whoever it is after: a gap in a wall. INF for nothing.
var way_by := Vector3.INF
var breaking := 0.0
var holds := false  # It stays where it is, whoever it looks at. See base_attack.gd.
var _climb := -1.0  # Seconds into going over a wall,
var _climb_from := Vector3.ZERO  # from here,
var _climb_to := Vector3.ZERO  # to here,
var _climb_top := 0.0  # and how high the edge is over where it set out.
var home := Vector3.ZERO
var home_range := 0.0
var arena_id := -1
var replica := false
var arena_attack: Callable
var nav_map := RID()
var nav_area := Rect2()  # Where the navigation mesh reaches. Empty means everywhere.
var target_position := Vector3.ZERO
var target_yaw := 0.0
var target_speed := 0.0
var humanoid: Node3D
var health := MAX_HEALTH
var full_health := MAX_HEALTH
var dead := false
var crawling := false
var hit_from := Vector3.ZERO
## The weapon that landed the last hit. Hand weapons shove and stop harder than bullets do.
var hit_by := "":
	set(kind):
		hit_by = kind
		struck_how = Melee.How.SWING
		hit_round = ""
## One of Melee.How. Naming the weapon starts it over, so set this after `hit_by`.
var struck_how := Melee.How.SWING
## The kind of round it was, see ballistics/ammo_types.gd. To be set after `hit_by` as well.
var hit_round := ""
## Where the bullet met the skin, if this game fired it. Good for one hit.
var hit_at := Vector3.ZERO
## Swing or camera direction of a melee blow. Empty for gunfire, which shoves away from the shooter.
var hit_dir := Vector3.ZERO
## Where the eye was that a blow followed, if this game struck it. Good for one hit.
var hit_line := Vector3.INF
## The limb that was hit as another game says, see Limbs.word: 0 for none and -1 when it is for this
## one to find out from `hit_at`. Good for one hit.
var hit_limb := -1
## What it has lost, two bits for each limb.
var lost := 0
var _ruin := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])  # How torn each part of each limb is.
var _told_lost := 0  # The last word from the game that runs it,
var _guess_ms := -10000  # and when this one last went ahead of that.
var _rest_hit := Vector3.ZERO  # Where the last hit met the skin.
var _rest_at := Vector3.INF  # The place of this hit on the resting body.
## One of Variants, and the packed state to begin in. Both are set before it enters the tree.
var variant := Variants.PLAIN
var start_state := 0
## Lies still and looks dead. Woken by someone close, a shot, a howl or a hit.
var asleep := false
var called_to: Node3D  # Who a howl or a shot was about.
var armor_stage: Array[int] = [Gear.Stage.GONE, Gear.Stage.GONE]  # by Gear.Part
var _armor: Array[float] = [0.0, 0.0]
var _hull: CollisionShape3D
var _called_left := 0.0
var _rising := 0.0
var _floored := 0.0
var _burns_for := 0.0
var _flames: Node3D  # flames_on_body.gd
var _panic_way := Vector3.ZERO
var _panic_wait := 0.0
var _felled_ms := 0
var _felled_way := Vector3.ZERO
var _howl_left := 0.0
var _howl_wait := 0.0
var _howl_due := false  # Something set it off, and it has yet to scream.
var _howl_heard := false
var _howl_shown := false  # The last word from the game that runs it.
var _burst_left := 0.0
var _burst_wait := 0.0
var _winded_left := 0.0
var _flank_side := 0.0  # Which way round it goes, 0 before it has picked one.
var _flank_from := Vector3.ZERO  # Where it stood, as seen by its prey, when it set out.
var _flank_flips := 0
var _flank_slow := 0.0
var _frost_wait := 0.0
var _frost_pace := 1.0
var _snow_sight := 1.0  # What a blizzard leaves of its sight, asked for along with the frost.
var _flank_done := false
var _flank_rounds := 0
var _pack_heard := -1
var _reeling := false  # Winded by a sprint, not by a missed leap.
var _ambush_left := 0.0
var _stuck := 0.0
var _stuck_at := Vector3.INF
var _hoist := 0.0  # Seconds that it still pulls itself up.
var _vault_way := Vector3.ZERO  # Which way it goes over a fence or a low wall.
var way: Way  # Round what it got stuck at, once it has.
var _way_goal := Vector3.INF
var _sidestep_left := 0.0
var _sidestep := 1.0
var _sidesteps := 0.0  # How many of late.
var _lamp_wait := 0.0
var _lit := 0.0
var _lure := Vector3.INF  # Where the noise or the light was that it goes to see.
var _lure_left := 0.0
var _bashing := false  # It swings at what stands between it and the lure.
var _listen_wait := 0.0
var _beam_left := 0.0
var _stunned := 0.0
var died_hard := false
var _enter_from := Vector3.ZERO
var _enter_left := 0.0
var _leg_damage := 0.0
var balance := Balance.new()
## A copy that is only led about, in the motion gym. What hits it is still settled here.
var led := false
var _wary := 0.0
var _down_extra := 0.0
var _spent := false  # It has been taken for dead once already.
var _plays_dead := false
var _knocks: Array[Array] = []  # [seconds until it comes, how fast], from others that were thrown at it.
var _cripple := 0.0  # Seconds left of a limp after a leg shot that did not drop them.
var _wander_dir := Vector3.FORWARD
var _wander_t := 0.0
var _chasing := false
var _hit_cd := 0.0
var _swing_in := -1.0
var _grabbing := false  # The blow on its way is a pair of hands.
var _held: Node3D  # Whom it has hold of,
var _held_from := Vector3.ZERO  # where they were a step ago,
var _grip := 0.0  # how much of its hold is left, from 1,
var _bite_in := 0.0  # and how long until it bites.
var _grips := false  # Another game says that it has somebody,
var _grips_on: Node3D  # and whom, if that one is here.
var _die_t := 0.0
var _flinch_t := 0.0
var _path := PackedVector3Array()
var _path_at := 0
var _path_t := 0.0
var _corpse_velocity := Vector3.ZERO
var _corpse_spin := 0.0
var _corpse_floor := 0.0
var _stained := false
var _stagger_wait := 0.0
var _reeled_ms := -10000
var _ram := Vector3.ZERO  # How the vehicle that hit it last was going...
var _ram_ms := -10000  # ...and when.

static var _sprawled: Array[Node3D] = []  # Alive, and off their feet.
var _on_body := false
var _jostle_wait := 0.0
var _reeled := false  # As another game last told it.
static var _corpses: Array[Node3D] = []  # Oldest first.
## Nobody looks at a dedicated server, so its dead leave at once.
static var _unseen := OS.has_feature("dedicated_server") or "--dedicated" in OS.get_cmdline_user_args()
var _groan_wait := 0.0
var _aggro_wait := 0.0
var _was_chasing := false
var _beat := 0  # Which half of a stride or a pull along the ground it is in.
var _breath_wait := 0.0
var _was_winded := false
var _aback := 0.0  # Seconds until it believes what it sees.
var _watch_wait := randf() * WATCH_EVERY
var _watched: Node3D  # Whoever its eyes are on,
var _watches := false  # as the game that runs it says.
var _tripped_on := 0
var feeding := false
var _spilled := false
var _stares := 0.0  # Seconds that it looks at where one beside it fell,
var _stares_at := Vector3.INF  # and where that was.


## Which body a zombie wears. It follows from the shared number, and for the armored also
## from the gear, which was tailored to certain people. So were the howlers' work clothes,
## and flankers are always the lean ones.
static func look_for(which: int, number: int, sort: int = Variants.PLAIN) -> int:
	match sort:
		Variants.ARMORED:
			return Humanoid.Look[Gear.wearer(number).to_upper()]
		Variants.HOWLER:
			return Humanoid.Look[Gear.clothed(number).to_upper()]
		Variants.FLANKER:
			return LEAN[posmod(number, LEAN.size())]
	var crowd: Array = AGED if which == Kind.WALKER and Nature.of(number, which, sort) == Nature.Sort.FRAIL else LOOKS[which]
	return crowd[posmod(number, crowd.size())]


func _movement_up() -> Vector3:
	return Vector3.UP if arena_id >= 0 else Boot.surface_up(global_position)


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.36 if variant == Variants.BLOATER else (0.32 if kind < Kind.BRUTE else 0.37)
	capsule.height = 1.8 * BUILD[kind].y
	shape.shape = capsule
	shape.position = Vector3(0.0, capsule.height * 0.5, 0.0)
	add_child(shape)
	_hull = shape

	humanoid = Node3D.new()
	humanoid.set_script(Humanoid)
	add_child(humanoid)
	# The arena number is shared online, so everyone sees the same person in the same clothes.
	var number := arena_id if arena_id >= 0 else int(get_instance_id() % 9973)
	humanoid.setup(look_for(kind, number, variant), number, arena_id >= 0, Kind.RUNNER if variant == Variants.FLANKER else kind)
	nature = Nature.new(Nature.of(number, kind, variant) if born_as < 0 else born_as)
	humanoid.take_nature(nature)
	balance.firm = float(FIRM[kind]) * float(FIRM_BY_NATURE.get(nature.sort, 1.0))
	humanoid.slammed.connect(_on_slam)
	humanoid.stomped.connect(_on_stomp)

	floor_snap_length = 0.35
	motion_mode = MOTION_MODE_GROUNDED
	up_direction = _movement_up()
	Boot.align_to_up(self, up_direction)
	add_to_group("zombies")
	_pick_wander()
	_groan_wait = randf_range(1.2, 4.8)
	_path_t = randf() * PATH_EVERY
	_listen_wait = randf() * LISTEN_EVERY
	if arena_id >= 0:
		collision_layer = 2 if not replica else 0
		collision_mask = 1 if not replica else 0
	_dress(number)
	if variant == Variants.BLOATER:
		full_health = 4.4
		health = full_health
		chase_speed = minf(chase_speed, float(Variants.PACE[Variants.BLOATER]))
	if crawling:
		set_crawling()
	show_state(start_state, true)
	humanoid.settle()


# What can be seen of a variant from a distance.
func _dress(number: int) -> void:
	if Variants.BEARING.has(variant) and kind < Kind.BRUTE:
		humanoid.carry_self(Variants.BEARING[variant])
		if not _unseen:
			Gear.wear_and_tear(humanoid._dst, humanoid.look, variant, arena_id >= 0)
	match variant:
		Variants.ARMORED:
			var outfit := Gear.outfit_for(number)
			humanoid.wear(outfit)
			for part in 2:
				if humanoid.gear.has(part):
					armor_stage[part] = Gear.Stage.WHOLE
					_armor[part] = Gear.HOLDS[outfit][part]
		Variants.CRAWLER:
			humanoid.wound_legs(1.0)
			# Dragged through every ditch on the way.
			humanoid.tint("coat_tint", humanoid.tints["coat_tint"] * Vector3(0.74, 0.70, 0.64))
			humanoid.tint("grime", maxf(humanoid.tints["grime"], 0.26))
		Variants.LURKER:
			humanoid.huddled = Variants.huddles(number)
			# Dust and charcoal, to be lost in the dark of a doorway.
			humanoid.tint("coat_tint", humanoid.tints["coat_tint"] * Vector3(0.50, 0.60, 0.70))
			humanoid.tint("shirt_tint", humanoid.tints["shirt_tint"] * Vector3(0.58, 0.62, 0.66))
			humanoid.tint("pants_tint", humanoid.tints["pants_tint"] * Vector3(0.62, 0.64, 0.68))
			humanoid.tint("grime", 0.32)
		Variants.HOWLER:
			humanoid.gaping = 0.15
			humanoid.wear(Gear.clothes_for(number))
		Variants.FLANKER:
			humanoid.sneaking = true
		Variants.FRESH:
			# Not yet gray, and not yet dirty.
			humanoid.tint("skin_tint", humanoid.tints["skin_tint"] * Vector3(1.20, 1.07, 1.02))
			humanoid.tint("grime", humanoid.tints["grime"] * 0.15)
			# What they put on that morning was plain enough.
			humanoid.tint("coat_tint", humanoid.tints["coat_tint"] * Vector3(0.66, 0.60, 0.56))
			if Gear.carries_pack(number) and not _unseen:
				Gear.strap_pack(humanoid._dst, number, arena_id >= 0)
		Variants.BLOATER:
			humanoid.gaping = 0.22
			# Sick and swollen, still a person's colours.
			humanoid.tint("skin_tint", humanoid.tints["skin_tint"] * Vector3(1.08, 0.96, 0.78))
			humanoid.tint("coat_tint", humanoid.tints["coat_tint"] * Vector3(0.58, 0.54, 0.46))
			humanoid.tint("shirt_tint", humanoid.tints["shirt_tint"] * Vector3(0.62, 0.58, 0.50))
			humanoid.tint("grime", maxf(humanoid.tints["grime"], 0.30))


## Everything about it that others must see, in one number.
func pack_state() -> int:
	return int(crawling) | variant << Variants.VARIANT_SHIFT \
			| (armor_stage[0] << Variants.VEST_SHIFT | armor_stage[1] << Variants.HELMET_SHIFT if variant == Variants.ARMORED else 0) \
			| int(asleep) * Variants.ASLEEP | int(_howl_left > 0.0) * Variants.HOWLS \
			| int(_burst_left > 0.0) * Variants.BURSTS | int(_winded_left > 0.0) * Variants.WINDED \
			| lost << Variants.LIMB_SHIFT | int(_watches if replica else _watched != null) * Variants.WATCHES \
			| int(feeding) * Variants.FEEDS | int(humanoid.climbing) * Variants.CLIMBS | int(humanoid.felled) * Variants.FLOORED \
			| int(on_fire()) * Variants.BURNS | int(_spent) * Variants.PLAYS_DEAD \
			| int(balance.strain() > 0.35) * Variants.REELS | int(grips()) * Variants.GRIPS


## How it died, in the number that is sent for that: whether it was hard, and what it had lost.
func death_word() -> int:
	return int(died_hard) | lost << 1


## Take on the state another game sent. `quietly` is for one that only now comes into view:
## what already happened to it is not played again.
func show_state(flags: int, quietly: bool = false) -> void:
	if dead:
		return
	_watches = flags & Variants.WATCHES != 0
	_told_lost = (flags >> Variants.LIMB_SHIFT) & Limbs.ALL
	if _told_lost != lost:
		var sure := Limbs.joined(lost, _told_lost)
		if quietly or Time.get_ticks_msec() - _guess_ms > GUESS_COUNTS:
			sure = _told_lost
		show_lost(sure, quietly)
	feeding = flags & Variants.FEEDS != 0
	humanoid.feeding = feeding
	# Only where it is a picture. Whoever takes it over halfway up lets it drop and try again.
	humanoid.climbing = replica and flags & Variants.CLIMBS != 0
	if flags & Variants.BURNS != 0:
		catch_fire(1.0)
	if flags & Variants.FLOORED != 0:
		_plays_dead = _plays_dead or flags & Variants.PLAYS_DEAD != 0 and not _spent
		_knock_flat(0.8, Vector3.ZERO, quietly)
	elif humanoid.felled and Time.get_ticks_msec() - _felled_ms > (GUESS_COUNTS if not humanoid.is_falling() else 250):
		_get_up()
	var reels := flags & Variants.REELS != 0
	if reels and not _reeled and not quietly and balance.is_still() and not _low():
		# Somebody else hit it. Who and from where is not said, but most come from ahead.
		balance.push(global_basis.z * 1.1 * balance.firm)
		humanoid.react_hit(false, global_basis.z, 0.9)
	_reeled = reels
	_grips = flags & Variants.GRIPS != 0
	# Whoever takes over running it must know that it had its second chance.
	_spent = _spent or flags & Variants.PLAYS_DEAD != 0
	if variant == Variants.PLAIN and flags & 1 == 0:
		return
	if flags & Variants.CRAWLS and not crawling:
		set_crawling()
		if not quietly:
			WorldSfx.zombie_cue("leg_cripple", global_position)
	if variant == Variants.ARMORED:
		for part in 2:
			var stage := (flags >> (Variants.VEST_SHIFT if part == Gear.Part.VEST else Variants.HELMET_SHIFT)) & 3
			if stage > armor_stage[part]:
				_set_armor_stage(part, stage, quietly)
				_armor[part] = Gear.HOLDS[humanoid.gear.outfit][part] * (0.5 if stage == Gear.Stage.CRACKED else 0.0)
	var sleeps := flags & Variants.ASLEEP != 0
	if quietly and sleeps:
		_fall_asleep()
	elif asleep and not sleeps:
		wake()
	var howls := flags & Variants.HOWLS != 0
	if howls and not _howl_shown and not quietly:
		_start_howl()
	elif not howls and _howl_left > 0.0 and not _howl_heard:
		_stop_howl()
	_howl_shown = howls
	_burst_left = BURST_TIME if flags & Variants.BURSTS else 0.0
	humanoid.frantic = _burst_left > 0.0
	_winded_left = WINDED_TIME if flags & Variants.WINDED else 0.0
	humanoid.winded = _winded_left > 0.0


## This much of it is gone. What that does to the fight is up to _lose.
func show_lost(bits: int, quietly := false) -> void:
	if bits == lost:
		return
	lost = bits
	if humanoid and not _unseen:
		humanoid.lose_limbs(bits, _away(), quietly, Limbs.CLEAN.has(hit_by) and struck_how != Melee.How.SMASH)


## Walk in from this far away, drawn only, so arena zombies step out of the dark.
func enter_from(offset: Vector3) -> void:
	_enter_from = offset
	_enter_left = 1.0 if offset != Vector3.ZERO else 0.0


func _tick_entrance(delta: float) -> void:
	if _enter_left <= 0.0:
		return
	_enter_left = maxf(0.0, _enter_left - delta / 0.8)
	humanoid.position = global_basis.inverse() * _enter_from * _enter_left


func set_crawling() -> void:
	crawling = true
	if humanoid and humanoid.is_falling():
		# It is on the ground already, and crawls on from how it lies there.
		humanoid.wound_legs(1.0)
		_set_height(0.66)
		return
	if humanoid and humanoid.felled:
		_floored = 0.0
		humanoid.felled = false
		humanoid.lying = false
	if humanoid:
		humanoid.crawling = true
		humanoid.wound_legs(1.0)
		_set_height(0.66)
		if _howl_left > 0.0:
			_stop_howl()


# What bumps into things is as low as the body looks.
func _set_height(height: float) -> void:
	(_hull.shape as CapsuleShape3D).height = height
	_hull.position.y = height * 0.5


func _fall_asleep() -> void:
	asleep = true
	humanoid.lying = true
	_set_height(1.05 if humanoid.huddled else 0.66)
	if humanoid.huddled:
		return
	var up := _movement_up()
	var down := PhysicsRayQueryParameters3D.create(global_position + up * 0.6, global_position - up * 1.5, 1)
	var ground := get_world_3d().direct_space_state.intersect_ray(down)
	if not ground.is_empty() and ground["normal"].dot(up) > 0.7:
		# The skeleton is turned half way round from the body.
		var tilt: Vector3 = global_basis.inverse() * ground["normal"]
		humanoid.slope = Basis(Quaternion(Vector3.UP, Vector3(-tilt.x, tilt.y, -tilt.z).normalized()))


## Off its feet and flat on the ground, until it gets up by itself.
func _knock_flat(seconds: float, going := Vector3.ZERO, quietly := false) -> void:
	if dead or asleep or kind >= Kind.BRUTE or crawling and not humanoid.is_falling() and going == Vector3.ZERO:
		return
	_floored = maxf(_floored, seconds)
	if humanoid.felled:
		return
	_felled_ms = Time.get_ticks_msec()
	let_go()
	humanoid.felled = true
	_sprawled.append(self)
	_felled_way = _away()
	_down_extra = 0.0
	_swing_in = -1.0
	_ambush_left = 0.0
	_burst_left = 0.0
	balance.clear()
	humanoid.huddled = false
	if going == Vector3.ZERO:
		going = _felled_way * 2.4
	var falls: bool = not quietly and not _unseen and humanoid.start_fall({
		"going": going + velocity.slide(_movement_up()) * 0.6, "up": _movement_up(), "hit_at": _rest_hit,
		"hurt": ("l" if humanoid._buckle_side > 0.0 else "r") if humanoid._buckle > 0.3 or crawling else "",
		"limp": _plays_dead, "sweep": -velocity.slide(_movement_up()) * 0.5 + _felled_way * 1.2,
	})
	if _unseen:
		velocity += going
	elif not falls and crawling:
		humanoid.felled = false
		_floored = 0.0
		return
	if not falls:
		humanoid.lying = true
	_set_height(0.66)


func _get_up() -> void:
	_sprawled.erase(self)
	_floored = 0.0
	humanoid.felled = false
	humanoid.lying = false
	_plays_dead = false
	_wary = WARY_FOR
	if humanoid.is_falling():
		_lets_down()
		humanoid.get_back(_stand_over if not replica else Callable())
	if crawling:
		_rising = maxf(_rising, 0.45)
		if humanoid and not humanoid.crawling:
			humanoid.crawling = true
			humanoid._crawl = 1.0
		return
	_rising = maxf(_rising, humanoid.rise_time())
	_set_height(1.8 * BUILD[kind].y)


# The zombie itself goes to where its body came to lie, and faces the way that does.
func _stand_over(hips: Vector3, along: Vector3) -> void:
	var up := _movement_up()
	var by := (hips - global_position).slide(up)
	if not test_move(global_transform.translated(up * 0.05), by):
		global_position += by
	Boot.face_direction(self, up, along)
	velocity = Vector3.ZERO
	reset_physics_interpolation()


## What it struck was a shield. It goes back a step.
func bounce(speed: float, seconds: float) -> void:
	var size := 1.0 if kind < Kind.BRUTE else 0.3
	if player:
		velocity += (global_position - player.global_position).slide(_movement_up()).normalized() * speed * size
	_stunned = maxf(_stunned, seconds * size)


## Stop playing dead and scramble up. `by` is who disturbed it.
func wake(by: Node3D = null) -> void:
	if not asleep or dead:
		return
	asleep = false
	humanoid.lying = false
	_rising = humanoid.rise_time()
	_set_height(1.8 * BUILD[kind].y)
	_aggro_wait = 1.6
	WorldSfx.zombie_cue("lurker_snarl", humanoid.head_position())
	if by:
		_call_to(by, 10.0)
		var gap := global_position.distance_to(by.global_position)
		if _in_open_world() and gap < AMBUSH_RANGE:
			_ambush_left = _rising + maxf(AMBUSH_TIME, gap / AMBUSH_SPEED)


## A shot rang out close enough to hear.
func hear_shot(by: Node3D) -> void:
	if dead:
		return
	if asleep:
		wake(by)
	elif variant == Variants.HOWLER and not is_called():
		_call_to(by, 10.0)
		_howl_due = _howl_wait <= 0.0
	elif _in_open_world() and is_instance_valid(by) and siege == null:
		# Those who were standing about go to whoever fired. One already on somebody close by stays.
		if not _chasing or player == null or global_position.distance_to(player.global_position) > PREY_NEAR:
			provoke(by)
			_pull_pack(by)


## Another one is screaming about someone.
## One of a pack that heard a shot pulls those beside it who were just out of earshot.
func _pull_pack(by: Node3D) -> void:
	if not is_instance_valid(by):
		return
	var tick := Engine.get_physics_frames()
	if tick == _pack_heard:
		return
	_pack_heard = tick
	for other in get_tree().get_nodes_in_group("zombies"):
		if other == self or not is_instance_valid(other) or other.dead or other.replica or other.asleep:
			continue
		if other.global_position.distance_squared_to(global_position) > PACK_HEARS * PACK_HEARS:
			continue
		if other._chasing and other.player != null and other.global_position.distance_to(other.player.global_position) <= PREY_NEAR:
			continue
		if other.siege != null:
			continue
		other.provoke(by)


func _wants_flank() -> bool:
	if variant == Variants.FLANKER:
		return true
	if kind >= Kind.BRUTE or variant == Variants.HOWLER or variant == Variants.FRESH or variant == Variants.BLOATER:
		return false
	# One in three of a pack, and only while others of its kind are with it.
	if posmod(arena_id if arena_id >= 0 else get_instance_id(), 3) != 0:
		return false
	return _company_near()


func _company_near() -> bool:
	_refresh_crowd()
	var here := global_position
	for i in _crowd.size():
		var other: Variant = _crowd[i]
		if other == self or not is_instance_valid(other) or other.dead:
			continue
		if here.distance_squared_to(_crowd_at[i]) < PACK_FLANK * PACK_FLANK:
			return true
	return false


func hear_howl(by: Node3D) -> void:
	if dead:
		return
	wake(by)
	_call_to(by, Variants.HOWL_HOLD)
	# One scream does not set off the next.
	_howl_due = false
	_howl_wait = maxf(_howl_wait, 9.0)


func _call_to(by: Node3D, seconds: float) -> void:
	called_to = by
	if _goes_by_wits():
		wits.told(by)
	_called_left = maxf(_called_left, seconds)


func is_called() -> bool:
	return _called_left > 0.0 and is_instance_valid(called_to)


# Down on the ground, for whatever reason.
func _low() -> bool:
	return crawling or asleep and not humanoid.huddled or humanoid != null and humanoid.felled


# On its knees over something it eats, or not all the way up from there.
func _kneels() -> bool:
	return humanoid != null and not dead and not crawling and humanoid.bent_low()


# Zombie rounds send everyone straight at the players and keep their own rules.
func _in_open_world() -> bool:
	return arena_speed <= 0.0


## 0 unaware, 1 investigating a noise, 2 alerted and chasing.
func awareness() -> int:
	if dead:
		return 0
	if _chasing:
		return 2
	if _lure_left > 0.0:
		return 1
	return 0


## Middle of the body, used for aiming.
func aim_center() -> Vector3:
	if _kneels() or humanoid.is_falling():
		return humanoid.chest_position()
	return global_position + _movement_up() * (0.28 if _low() else (0.5 if asleep else 1.0 * BUILD[kind].y))


## Which part a shot along this line touches, or -1 for a miss.
func zone_on_ray(from: Vector3, dir: Vector3, radius: float) -> int:
	var cover: int = humanoid.covered_by(from, from + dir * 400.0)
	if cover >= 0:
		return Zone.VEST + cover
	var head: Vector3 = humanoid.head_position()
	var to_head := head - from
	if (to_head - dir * to_head.dot(dir)).length() <= 0.17 * BUILD[kind].x + radius * 0.06:
		return Zone.HEAD
	var up := _movement_up()
	var low := global_position
	var high := head
	if humanoid.is_falling():
		# It lies as it fell, so the line goes along the body itself.
		low = humanoid.hips_position()
	elif _low():
		low = global_position + global_basis.z * 1.0 + up * 0.2
	elif _kneels():
		# Bent over a meal, its back is where the legs of the others are.
		return Zone.BODY if _off_line(humanoid.chest_position(), from, dir) <= radius or _off_line(global_position + up * 0.35, from, dir) <= radius else -1
	else:
		low += up * 0.12
		if not asleep:
			high = global_position + up * 1.45 * BUILD[kind].y
	# Closest approach between the shot and the line through the body.
	var span := high - low
	var gap := from - low
	var across := span.dot(dir)
	var size := span.length_squared() - across * across
	var t := 0.5 if size < 0.0001 else clampf((span.dot(gap) - across * dir.dot(gap)) / size, 0.0, 1.0)
	var spot := low + span * t
	var to_spot := spot - from
	if (to_spot - dir * to_spot.dot(dir)).length() > radius * 0.58 * BUILD[kind].x:
		return -1
	return Zone.LEGS if not _low() and t < 0.40 else Zone.BODY


func take_hit(amount: float, zone: int = Zone.BODY) -> bool:
	if dead:
		return false
	if struck_how == Melee.How.BURN:
		return _sear(amount)
	var limb := _meet(zone)
	if zone == Zone.LEGS and limb > 0 and Limbs.is_arm(Limbs.limb_in(limb)):
		zone = Zone.BODY  # A hand that hung down there.
	var force := Limbs.tear(amount, hit_by, struck_how) * AmmoTypes.figure(hit_round, "tears")
	var raw := amount
	amount = _wear_down(amount, zone)
	if asleep:
		wake(player)
	health -= amount
	var gone := _torn_by(limb, force, health <= 0.0, zone)
	if health <= 0.0 and zone == Zone.LEGS and not crawling and kind < Kind.BRUTE:
		# Legs give way before life does.
		health = full_health * LEGS_LEAVE
		_leg_damage = full_health
	if gone != lost and health > 0.0:
		_lose(gone)
	if health <= 0.0 and _only_looks_dead(zone, amount):
		health = full_health * NOT_DONE_LEFT
		_spent = true
		show_hit(zone)
		_plays_dead = true
		_go_down(randf_range(NOT_DONE_LIES.x, NOT_DONE_LIES.y), _shoved_by(raw, zone) + _away() * 0.3)
		hit_dir = Vector3.ZERO
		return false
	if health <= 0.0:
		_bowl(_away() * minf(_shoved_by(raw, zone).length() * 1.25, 3.5))
		show_lost(gone)
		_die(zone, health <= -0.45 * amount or zone == Zone.BLAST)
		hit_dir = Vector3.ZERO
		return true
	if not crawling and kind < Kind.BRUTE and (zone == Zone.LEGS or zone == Zone.BLAST):
		_leg_damage += amount
		if zone == Zone.BLAST or _leg_damage >= full_health * 0.45:
			set_crawling()
			WorldSfx.zombie_cue("leg_cripple", global_position)
			_stunned = maxf(_stunned, KNOCK_DOWN)
			_swing_in = -1.0
			_cripple = 0.0
			_go_down(KNOCK_DOWN, _shoved_by(raw, zone) + velocity.slide(_movement_up()) * 0.9 + _away() * 0.2)
			if _pulls() == 0:
				# It had no arms left to crawl with.
				health = 0.0
				_die(zone, false)
				hit_dir = Vector3.ZERO
				return true
		elif zone == Zone.LEGS:
			_cripple_leg()
	if climbing() and _climb < CLIMB_TIME * CLIMB_UP and (amount >= 0.6 or crawling):
		_lose_grip()
	if grips() and (zone == Zone.MELEE or struck_how in [Melee.How.KICK, Melee.How.SMASH, Melee.How.SWING, Melee.How.SLAM]):
		# A shove, a kick or a swing of the boot tears its hands off.
		let_go(_away() * 2.8)
		_stunned = maxf(_stunned, SHOVE_OFF)
		if humanoid:
			humanoid.stumble()
	var ran := velocity
	_flinch(zone)
	_unsettle(raw, zone, 1.0, ran)
	hit_dir = Vector3.ZERO
	return false


# Balance

# How fast this hit sends it off, all in all. Pellets and rounds that come in one message add up.
func _shoved_by(amount: float, zone: int) -> Vector3:
	var away := _away()
	if zone == Zone.BLAST:
		return away * BLAST_SHOVES
	var blow := _blow(zone)
	if not blow.is_empty():
		return away * float(blow.get("knock", 0.0)) * BLOW_SHOVES * (1.6 if struck_how == Melee.How.SMASH else 1.0)
	var gun := Weapons.spec(hit_by)
	if zone == Zone.MELEE or gun.is_empty() or String(gun["mode"]) in PIN_PRICKS:
		return Vector3.ZERO
	return away * minf(amount * AmmoTypes.figure(hit_round, "shoves") * (HEAD_LEVER * 0.5 if zone == Zone.HEAD else 1.0) * Balance.PUSH, 3.4)


# A hit gets at its balance. `share` is less than 1 for one that may not count in full.
func _unsettle(amount: float, zone: int, share: float, ran: Vector3) -> void:
	if dead or asleep or _low() or climbing() or _rising > 0.0 or struck_how == Melee.How.BURN or Time.get_ticks_msec() - _ram_ms < 60 and zone != Zone.BLAST:
		return
	var push := _shoved_by(amount, zone) * share
	if zone == Zone.LEGS and kind < Kind.BRUTE:
		# One foot less to stand on, and whatever speed it had goes on without it.
		var side := global_basis.x * (-1.0 if humanoid and humanoid._buckle_side > 0.0 else 1.0)
		push = push * 0.4 + (side * LEG_GONE + ran.slide(_movement_up()) * LEG_MOMENTUM) * clampf(amount, 0.4, 1.3)
	balance.push(push / (WARY if _wary > 0.0 else 1.0))
	if push.length() > BOWLS_FROM * 1.4:
		_bowl(push * 0.8)


## Someone else was thrown against it, and gets here in this many seconds.
func bumped(speed: Vector3, later: float) -> void:
	if not dead and not asleep and not replica and not _low():
		_knocks.append([later, speed])


# Those who stand close behind one that is thrown get what is left of it.
func _bowl(speed: Vector3) -> void:
	if replica or not is_inside_tree() or speed.length() < BOWLS_FROM:
		return
	var way := speed.normalized()
	for other in get_tree().get_nodes_in_group(&"zombies"):
		if other == self or not other.has_method(&"bumped"):
			continue
		var gap: Vector3 = (other.global_position - global_position)
		if gap.length_squared() > BOWLS_WITHIN * BOWLS_WITHIN:
			continue
		var along := gap.normalized().dot(way)
		if along < 0.5:
			continue
		var left := 1.0 - 0.55 * gap.length() / BOWLS_WITHIN
		other.bumped((way * 0.7 + gap.normalized() * 0.3) * speed.length() * BOWLS_SHARE * left * along, gap.length() / BODY_FLIES)


# One step of staying on its feet. What the world does about it is in _physics_process.
func _tick_balance(delta: float) -> void:
	_wary = maxf(_wary - delta, 0.0)
	_jostle_wait = maxf(_jostle_wait - delta, 0.0)
	if not _knocks.is_empty():
		for row in _knocks:
			row[0] -= delta
		for row in _knocks.filter(func(one: Array) -> bool: return one[0] <= 0.0):
			hit_from = global_position - (row[1] as Vector3)
			hit_dir = Vector3.ZERO
			balance.push(row[1] / (WARY if _wary > 0.0 else 1.0))
			if not _unseen:
				humanoid.react_hit(false, (row[1] as Vector3).normalized(), clampf((row[1] as Vector3).length() * 0.7, 0.5, 1.4))
		_knocks = _knocks.filter(func(one: Array) -> bool: return one[0] > 0.0)
	if balance.is_still() or _low():
		if not balance.is_still():
			balance.clear()
		humanoid.off_feet = Vector2.ZERO
		return
	var steps := balance.steps
	var falls := balance.tick(delta)
	var local := global_basis.inverse() * balance.off
	humanoid.off_feet = Vector2(-local.x, -local.z)
	if balance.steps > steps and balance.steps % 2 == 1 and balance.strain() > 0.35:
		humanoid.stumble()
	if not falls:
		return
	var going := balance.speed
	balance.clear()
	if replica and not led or kind >= Kind.BRUTE:
		return  # Whoever runs it says when it is down. The heavy ones never are.
	_go_down(randf_range(DOWN_FOR.x, DOWN_FOR.y), going)


# Down by its own weight, and for how long.
func _go_down(seconds: float, going: Vector3) -> void:
	_bowl(going)
	_knock_flat(seconds, going)


# One that still rolls is given a little longer.
func _lie_there(delta: float) -> void:
	_floored -= delta
	if _floored > 0.0:
		return
	if humanoid.fall_pace() > 1.1 and _down_extra < DOWN_MOST:
		_down_extra += delta
	else:
		_get_up()


# Shot in the body until it dropped, and it is not over. Never twice, and never for what leaves no doubt.
func _only_looks_dead(zone: int, amount: float) -> bool:
	if _spent or kind >= Kind.BRUTE or crawling or asleep or _low() or climbing() or on_fire() or zone != Zone.BODY and zone != Zone.VEST or health <= -0.45 * amount or amount >= full_health or _pulls() < 2:
		return false
	var gun := Weapons.spec(hit_by)
	if gun.is_empty() or not String(gun["mode"]) in ["auto", "semi", "pump", "bolt"] or FX.tracer_class(hit_by) not in ["light", "rifle"]:
		return false
	return float(posmod(hash(arena_id * 3571 + 7), 1000)) * 0.1 < NOT_DONE


## The share of a round that counts there. A vest has its own say, in _through.
func flesh_takes(zone: int) -> float:
	if hit_by == "" or zone >= Zone.MELEE:
		return 1.0
	if zone != Zone.BODY:
		return AmmoTypes.figure(hit_round, "flesh")
	var gun := Weapons.spec(hit_by)
	if gun.is_empty() or not String(gun["mode"]) in ["auto", "semi", "pump", "bolt"]:
		return 1.0
	if FX.tracer_class(hit_by) in ["light", "rifle"]:
		return AmmoTypes.figure(hit_round, "torso", FLESH_TAKES)
	return AmmoTypes.figure(hit_round, "flesh")


# Fire

func on_fire() -> bool:
	return _burns_for > 0.0


## It burns for this long from now, whoever says so. What that costs it comes as hits, see
## burning_infected.gd.
func catch_fire(seconds: float) -> void:
	if dead:
		return
	if not on_fire():
		_panic_wait = 0.0
		if not _unseen:
			WorldSfx.zombie_cue("zombie_hurt", humanoid.head_position())
	_burns_for = maxf(_burns_for, seconds)
	if _flames == null and not _unseen:
		_flames = FlamesOn.new()
		add_child(_flames)


## A lick of fire. No plate keeps it off, nothing is torn off by it, and it does not shove.
func _sear(amount: float) -> bool:
	if asleep:
		wake(player)
	catch_fire(SEARED_FOR)
	health -= amount
	if health > 0.0:
		return false
	_die(Zone.BODY, false)
	return true


## Whether the fire is all it can think of. Heavy ones walk on through it.
func panics() -> bool:
	return on_fire() and kind < Kind.BRUTE and not humanoid.felled and not climbing() and _rising <= 0.0


## Blindly this way and that, away from whoever lit it at first.
func _run_burning(up: Vector3, delta: float) -> Vector3:
	_panic_wait -= delta
	if _panic_wait <= 0.0 or is_on_wall() and _panic_wait < 0.2:
		_panic_wait = randf_range(PANIC_TURN.x, PANIC_TURN.y)
		var from := _panic_way if _panic_way != Vector3.ZERO else _away()
		_panic_way = from.rotated(up, randf_range(-1.7, 1.7)).slide(up).normalized()
		if not _low():
			humanoid.react_hit(false, _panic_way.rotated(up, randf_range(-1.5, 1.5)), 1.1, false, Vector3.ZERO)
	return _panic_way


func _tick_fire(delta: float) -> void:
	if _burns_for <= 0.0:
		return
	_burns_for -= delta
	if _burns_for <= 0.0:
		_panic_way = Vector3.ZERO


# Over a wall

## Haul itself over, from where it stands to `to`, over an edge this high above its feet.
func climb(to: Vector3, top: float) -> void:
	_climb = 0.0
	_climb_from = global_position
	_climb_to = to
	_climb_top = top
	_swing_in = -1.0
	humanoid.climbing = true


func climbing() -> bool:
	return _climb >= 0.0


## Shot off the wall, it drops back where it came from.
func _lose_grip() -> void:
	_climb = -1.0
	humanoid.climbing = false
	velocity = (_climb_from - _climb_to).slide(_movement_up()).normalized() * 1.2
	_stunned = maxf(_stunned, 1.1)


func _tick_climb(delta: float) -> void:
	_climb += delta
	var part := _climb / CLIMB_TIME
	var up := _movement_up()
	var across := (_climb_to - _climb_from).slide(up)
	var over := smoothstep(CLIMB_UP - 0.06, CLIMB_OVER, part)
	var high := (_climb_top - CLIMB_HANGS) * smoothstep(CLIMB_GRIPS, CLIMB_UP, part)
	high = lerpf(high, _climb_top + CLIMB_LIES, smoothstep(CLIMB_UP - 0.08, CLIMB_UP + 0.06, part))
	var end := (_climb_to - _climb_from).dot(up)
	high = lerpf(high, end, pow(clampf((part - CLIMB_OVER) / (1.0 - CLIMB_OVER), 0.0, 1.0), 1.5))
	# Right up to the wall first, and then across it.
	global_position = _climb_from + across * (0.14 * smoothstep(0.0, CLIMB_GRIPS, part) + 0.86 * over) + up * high
	velocity = Vector3.ZERO
	Boot.face_direction(self, up, across)
	humanoid.animate(delta, 0.0, false, false)
	_tick_voice(delta, 0.0)
	if part >= 1.0:
		_climb = -1.0
		humanoid.climbing = false
		breaking = 0.0
		_hit_cd = 0.6
		WorldSfx.body_fall(global_position, 1.0, false)


## Another game runs this one, and will soon say what this hit did. Until then it is shown as it will
## most likely be. Returns the limb that was hit, to be sent along.
func foretell(amount: float, zone: int) -> int:
	if struck_how == Melee.How.BURN:
		return 0
	var limb := _meet(zone)
	if dead or limb == 0:
		return limb
	var gone := _torn_by(limb, Limbs.tear(amount, hit_by, struck_how) * AmmoTypes.figure(hit_round, "tears"), health - after_armor(amount, zone) <= 0.0, zone)
	if gone != lost:
		_guess_ms = Time.get_ticks_msec()
		show_lost(gone)
	return limb


# Where this hit met the body. For a blow that is the first of it along the line it was aimed, or else
# whatever a wide swing catches on its way. Returns the limb there, or 0.
func _meet(zone: int) -> int:
	var said := hit_limb
	var line := hit_line
	hit_limb = -1
	hit_line = Vector3.INF
	_rest_at = Vector3.INF
	if _unseen or humanoid == null or zone == Zone.BLAST:
		return clampi(said, 0, 12) if zone <= Zone.MELEE and zone != Zone.HEAD else 0
	var met := {}
	var limb := 0
	if hit_at != Vector3.ZERO:
		met = humanoid.last_met
		if met.is_empty() or hit_at.distance_squared_to(met["position"]) > 0.0025:
			met = {}
	elif line.is_finite() and hit_dir != Vector3.ZERO:
		var along := hit_dir.normalized()
		humanoid.intersect_skin(line, line + along * 6.0)
		met = humanoid.last_met if not humanoid.last_met.is_empty() and _off_line(humanoid.last_met["position"], line, along) < 0.02 else {}
		if zone == Zone.MELEE and struck_how <= Melee.How.SMASH and (met.is_empty() or Limbs.at(humanoid.person(), met["along"]) == 0):
			limb = _caught(line, along, Limbs.SWEEPS if Limbs.CLEAN.has(hit_by) else Limbs.NEAR_AIM)
	if met.is_empty() and not dead and zone < Zone.VEST and hit_from != Vector3.ZERO:
		# Nobody said exactly where. The wound goes to the side it came from.
		var eye := hit_from + _movement_up() * 1.5
		var to: Vector3 = humanoid.head_position() if zone == Zone.HEAD else humanoid.chest_position()
		if said > 0:
			to = humanoid.limb_place(Limbs.limb_in(said), Limbs.depth_in(said))
		var here: Dictionary = humanoid.intersect_skin(eye, to + (to - eye).normalized() * 0.3)
		if not here.is_empty() and here.has("rest"):
			_rest_at = here["rest"]
			if line.is_finite() and hit_at == Vector3.ZERO:
				hit_at = here["position"]
	elif not met.is_empty():
		_rest_at = met["rest"]
		if hit_at == Vector3.ZERO:
			hit_at = met["position"]
		if limb == 0:
			limb = Limbs.at(humanoid.person(), met["along"])
	if zone == Zone.HEAD or zone >= Zone.VEST:
		return 0
	return clampi(said, 0, 12) if said >= 0 else limb


static func _off_line(at: Vector3, from: Vector3, along: Vector3) -> float:
	return (at - from).slide(along).length()


# The hand or the forearm nearest to where a blow goes through, if it passes this close.
func _caught(line: Vector3, along: Vector3, within: float) -> int:
	var best := 0
	for limb in 4:
		for depth in ([1, 2] if Limbs.is_arm(limb) else [2]):
			if Limbs.depth_of(lost, limb) >= depth:
				continue
			var gap := _off_line(humanoid.limb_place(limb, depth), line, along)
			if gap < (within if Limbs.is_arm(limb) else Limbs.NEAR_AIM):
				within = gap
				best = Limbs.word(limb, depth)
	return best


# What it has lost after this. Hits on one place add up until it gives, and the last one before it
# dies needs less. A round with force to spare takes the next joint too.
func _torn_by(limb: int, force: float, dies: bool, zone: int) -> int:
	if zone == Zone.BLAST:
		if Time.get_ticks_msec() - _ram_ms < RAM_COUNTS or replica:
			return lost
		if dies:
			return Limbs.blown_off(arena_id, lost)
		if kind >= Kind.BRUTE:
			return lost
		var leg := Limbs.LEG_L + posmod(arena_id, 2)
		return Limbs.with(lost, leg, maxi(Limbs.depth_of(lost, leg), 1 + posmod(arena_id / 2, 2)))
	if limb == 0 or force <= 0.0:
		return lost
	var which := Limbs.limb_in(limb)
	var depth := Limbs.depth_in(limb)
	if Limbs.depth_of(lost, which) >= depth or kind >= Kind.BRUTE and not dies and not Limbs.is_arm(which):
		return lost
	_ruin[limb - 1] += force
	if _ruin[limb - 1] < Limbs.need(kind, which, depth) * (Limbs.LAST_STRAW if dies else 1.0):
		return lost
	if depth < 3 and not Limbs.CLEAN.has(hit_by) and force >= Limbs.need(kind, which, depth + 1) * 1.6:
		depth += 1
	return Limbs.with(lost, which, depth)


# It loses this and lives on, for now.
func _lose(bits: int) -> void:
	var before := lost
	show_lost(bits)
	for limb in 4:
		if Limbs.depth_of(bits, limb) == Limbs.depth_of(before, limb):
			continue
		if kind < Kind.BRUTE:
			_swing_in = -1.0
			_stunned = maxf(_stunned, LIMB_STOPS)
			let_go(_away() * 1.6)
			if humanoid:
				humanoid.stumble()
			if not Limbs.is_arm(limb) and not crawling:
				set_crawling()
				WorldSfx.zombie_cue("leg_cripple", global_position)
				_stunned = maxf(_stunned, KNOCK_DOWN)
				_cripple = 0.0
				_go_down(KNOCK_DOWN, velocity.slide(_movement_up()) * 0.9 + _away() * 0.8)
	if crawling and _pulls() == 0:
		health = 0.0  # It bleeds out where it lies.


# How many arms it can still haul itself along with, and how many hands it strikes with.
func _pulls() -> int:
	return int(Limbs.depth_of(lost, Limbs.ARM_L) < 2) + int(Limbs.depth_of(lost, Limbs.ARM_R) < 2)


func _hands() -> int:
	return int(Limbs.depth_of(lost, Limbs.ARM_L) == 0) + int(Limbs.depth_of(lost, Limbs.ARM_R) == 0)


func _harm() -> float:
	return DAMAGE[kind] * [BITES, ONE_ARMED, 1.0][_hands()]


## In hard frost they stiffen, and deep water holds them back. Asked now and then, and never in a match.
func _frosted(delta: float) -> float:
	if arena_speed > 0.0:
		return 1.0
	_frost_wait -= delta
	if _frost_wait <= 0.0:
		_frost_wait = randf_range(3.0, 5.0)
		_frost_pace = (1.0 - FROST_SLOWS * Climate.stiffness(global_position)) * Flood.pace_at(global_position)
		_snow_sight = Climate.sight_left(global_position)
	return _frost_pace


func _crawl_speed() -> float:
	return CRAWL_SPEED * (ONE_ARM_CRAWL if _pulls() < 2 else 1.0)


## A knee buckles, then they limp until the leg takes weight again.
func _cripple_leg() -> void:
	_cripple = CRIPPLE_TIME
	_stunned = maxf(_stunned, CRIPPLE_BUCKLE)
	_swing_in = -1.0


# The night makes all of them keener. Zombie rounds have an hour of their own.
func _keenness() -> float:
	return PublicWorldEvents.alertness_scale() if arena_speed <= 0.0 else 1.0


# Whether the last shot was of a kind that no vest or helmet stops.
func _pierced(zone: int) -> bool:
	if zone >= Zone.VEST and hit_round in ["hp", "ap"]:
		return hit_round == "ap"
	var gun := Weapons.spec(hit_by)
	return zone >= Zone.VEST and not gun.is_empty() and (gun.get("pierces", false) or FX.tracer_class(hit_by) in Gear.PIERCING)


# How much of any other bullet gets through this piece.
func _through(part: int) -> float:
	var lets: float = Gear.THROUGH[humanoid.gear.outfit][part]
	return lets * AmmoTypes.figure(hit_round, "through") if lets < 1.0 else lets


# Whether all of a shot at gear reaches the body behind it.
func _wounds(zone: int) -> bool:
	return _pierced(zone) or zone >= Zone.VEST and _through(zone - Zone.VEST) >= 1.0


## What is left of a shot after gear. A hit there still hurts, only much less, unless it came
## from a long rifle or a shotgun. Those only find the gear in worse shape afterwards.
func after_armor(amount: float, zone: int) -> float:
	var part := _covering(zone)
	amount *= flesh_takes(zone)
	if part < 0 or _pierced(zone):
		return amount
	var through := _through(part)
	if zone == Zone.MELEE:
		through = 1.0 if _cleft() else Gear.BLUNT_THROUGH
	elif zone == Zone.BLAST:
		through = Gear.BLAST_THROUGH
	# Whatever is more than the gear can still take goes straight through.
	var stopped := minf(amount, _armor[part])
	return stopped * through + amount - stopped


# Whether this blow goes through a vest: a smash, or anything with an axe.
func _cleft() -> bool:
	return Melee.cleaves(hit_by, struck_how)


# The piece of gear that is in the way of a hit there, or -1.
func _covering(zone: int) -> int:
	var part := -1
	if zone == Zone.HELMET:
		part = Gear.Part.HELMET
	elif zone == Zone.VEST or zone == Zone.MELEE or zone == Zone.BLAST:
		part = Gear.Part.VEST
	return part if part >= 0 and armor_stage[part] < Gear.Stage.GONE else -1


func _wear_down(amount: float, zone: int) -> float:
	var part := _covering(zone)
	if part < 0:
		return amount * flesh_takes(zone)
	var left := after_armor(amount, zone)
	_armor[part] = maxf(0.0, _armor[part] - amount * (Melee.cracks(hit_by, struck_how) if zone == Zone.MELEE else 1.0))
	var whole: float = Gear.HOLDS[humanoid.gear.outfit][part]
	var stage := Gear.Stage.WHOLE
	if _armor[part] <= 0.0:
		stage = Gear.Stage.GONE
	elif _armor[part] <= whole * 0.5:
		stage = Gear.Stage.CRACKED
	if stage > armor_stage[part]:
		_set_armor_stage(part, stage, false)
	return left


func _set_armor_stage(part: int, stage: int, quietly: bool) -> void:
	armor_stage[part] = stage
	if not quietly:
		var at := _gear_place(part)
		if stage == Gear.Stage.GONE:
			humanoid.gear.shed(get_parent(), part, _away())
		WorldSfx.armor_broke(at, stage == Gear.Stage.GONE)
		var away := _away()
		FX.armor_shatter(get_parent(), at - away * 0.17, _movement_up() * 0.4 - away, stage == Gear.Stage.GONE)
		var me: Variant = get_parent().get("player") if get_parent() else null
		if is_instance_valid(me) and me.has_method("armor_broken"):
			me.armor_broken(self)
	humanoid.gear.show_stage(part, stage)


func _gear_place(part: int) -> Vector3:
	return humanoid.head_position() if part == Gear.Part.HELMET else humanoid.chest_position()


## Blood and a stagger. Also used by guests, who learn the real damage from the host.
func show_hit(zone: int) -> void:
	if struck_how == Melee.How.BURN:
		catch_fire(SEARED_FOR)
		return
	var up := _movement_up()
	var away := _away()
	var met := hit_at
	_rest_hit = met
	hit_at = Vector3.ZERO
	var rest := _rest_at
	_rest_at = Vector3.INF
	if _unseen:
		return
	var shove := _shove_of(zone)
	if humanoid.is_falling():
		humanoid.jerk_fall(met, away * float(shove["add"]) * 0.8)
	elif replica and not led:
		# Only to be seen here. Whether it goes down is for the game that runs it to say.
		_unsettle(float(Weapons.spec(hit_by).get("damage", 1.0)), zone, 0.8, -global_basis.z * target_speed)
	var bleeds := _bleeds(zone)
	var heavy: bool = shove["stop"] > 0.2 and kind < Kind.BRUTE
	if zone >= Zone.VEST:
		# Sparks and a clank. When gear stops the shot there is no blood, but the body behind
		# it still feels the blow.
		var part := zone - Zone.VEST
		var spot := _gear_place(part) - away * 0.17
		if part == Gear.Part.HELMET:
			FX.armor_spark(get_parent(), spot, up * 0.5 - away)
			WorldSfx.play_impact("helmet", spot)
		else:
			# The plates inside ring like the helmet does, under a tuft of torn cover.
			FX.armor_spark(get_parent(), spot, up * 0.4 - away)
			FX.armor_puff(get_parent(), spot, up * 0.3 - away, Gear.SHREDS.get(humanoid.gear.outfit if humanoid.gear else 0, Color("1D2128")))
			WorldSfx.play_impact("kevlar", spot)
		var hurt := _wounds(zone)
		if hurt:
			FX.wound(get_parent(), spot, away, bleeds[0])
			WorldSfx.play_impact("flesh", spot)
		humanoid.react_hit(part == Gear.Part.HELMET, away, (1.0 if hurt else 0.6) * float(shove["flinch"]), false, met if met != Vector3.ZERO else spot)
		if heavy and not dead and not _low():
			# Plates stop a shell, but not the push behind it.
			humanoid.stumble()
		return
	var at: Vector3 = humanoid.head_position() if zone == Zone.HEAD else aim_center()
	if zone == Zone.LEGS:
		at = global_position + up * 0.45
	at = met if met != Vector3.ZERO else at - away * 0.18
	# A shell lands as many pellets at once, so each of them draws less.
	FX.wound(get_parent(), at, away, float(bleeds[0]) * (1.35 if zone == Zone.HEAD else 1.0), 0.16 if zone == Zone.HEAD or zone == Zone.LEGS else 0.24)
	if rest.is_finite():
		humanoid.open_wound(rest, bleeds[1])
	WorldSfx.play_impact("headshot" if zone == Zone.HEAD else "flesh", at)
	if variant == Variants.FRESH and not _blow(zone).is_empty():
		WorldSfx.zombie_cue("fresh_gasp", at)
	elif not dead and randf() < 0.6:
		WorldSfx.zombie_cue("zombie_hurt", humanoid.head_position())
	var power := 1.5 if zone == Zone.MELEE or zone == Zone.BLAST else float(shove["flinch"])
	if zone == Zone.HEAD:
		power = maxf(power, 1.35) * 1.15
	humanoid.react_hit(zone == Zone.HEAD, away, power, zone == Zone.LEGS, at)
	if (heavy or zone == Zone.HEAD and _reels() or zone == Zone.LEGS and kind < Kind.BRUTE or zone == Zone.BODY and float(shove["flinch"]) >= 1.0) and not dead and not _low():
		humanoid.stumble()


# How much this hit bleeds and how wide it tears the skin.
func _bleeds(zone: int) -> Array:
	if zone == Zone.BLAST:
		return [2.0, 0.0]
	var gun := Weapons.spec(hit_by)
	if struck_how == Melee.How.KICK or struck_how == Melee.How.SLAM or gun.is_empty():
		return [0.35, 0.0]
	if Limbs.CLEAN.has(hit_by):
		return CUTS
	match String(gun["mode"]):
		"melee":
			return BLOWS
		"saw":
			return [0.8, 0.034]
	return BLEEDS[FX.tracer_class(hit_by)]


# How a shot of this kind shoves, by the class of the gun and not its name.
func _shove_of(zone: int) -> Dictionary:
	if zone == Zone.MELEE or zone == Zone.BLAST:
		return UNARMED
	var gun := Weapons.spec(hit_by)
	if gun.is_empty() or String(gun["mode"]) in ["rocket", "saw", "melee", "flame"]:
		return UNARMED
	return SHOVES[FX.tracer_class(hit_by)]


# Whether this headshot staggers it. Brutes and bosses take it standing.
func _reels() -> bool:
	var now := Time.get_ticks_msec()
	if kind >= Kind.BRUTE or now - _reeled_ms < REEL_AGAIN * 1000.0:
		return false
	_reeled_ms = now
	_stunned = maxf(_stunned, REEL)
	return true


func _away() -> Vector3:
	var up := _movement_up()
	if hit_dir.length_squared() > 0.001:
		var along := hit_dir.slide(up)
		if along.length() > 0.001:
			return along.normalized()
	var from := hit_from
	if from == Vector3.ZERO:
		from = player.global_position if player else global_position + global_basis.z
	var away := (global_position - from).slide(up)
	return away.normalized() if away.length() > 0.001 else global_basis.z


## Which way a melee blow travels: the camera or the swing, never a random shove.
static func blow_dir(shooter: Node3D) -> Vector3:
	if shooter == null:
		return Vector3.ZERO
	var along: Variant = shooter.get("cam_forward")
	if along is Vector3 and (along as Vector3).length() > 0.1:
		return along
	return -shooter.global_basis.z


func _flinch(zone: int) -> void:
	_flinch_t = 0.24
	if _howl_left > 0.0 and not _howl_heard:
		# Hurt while it draws breath, so it has to start over.
		_stop_howl()
		_howl_wait = 2.5
	show_hit(zone)
	var blow := _blow(zone)
	if not blow.is_empty():
		_take_blow(blow)
		return
	var shove := _shove_of(zone)
	# Heavy zombies push through gunfire, and gear spreads the blow.
	var size := 0.17 if kind >= Kind.BRUTE else (0.4 if zone >= Zone.VEST and not _wounds(zone) else 1.0)
	var away := _away()
	var going := velocity.dot(away)
	velocity += away * clampf(float(shove["most"]) * size - going, 0.0, float(shove["add"]) * size)
	if size < 1.0 or shove["stop"] <= 0.0 or _stagger_wait > 0.0:
		return
	_stagger_wait = shove["again"]
	# Pellets each add their part, so one stray one hardly slows it.
	_stunned = maxf(_stunned, minf(float(shove["stop"]), _stunned + float(shove["stop"]) * (0.25 if shove["flinch"] < 0.5 else 1.0)))


# Hand weapons each shove and stop by their own amount.
func _take_blow(blow: Dictionary) -> void:
	var size := 1.0 if kind < Kind.BRUTE else 0.3
	var stop := float(blow["stagger"]) * size * SkillTrees.modifier("melee_stagger_mult")
	var away := _away()
	var push := float(blow["knock"])
	if struck_how == Melee.How.SMASH and size == 1.0:
		# A full smash stops a charge dead first, so that running in does not eat the push.
		velocity -= away * minf(velocity.dot(away), 0.0)
		push *= Melee.SMASH_PUSH
	velocity += away * push * size * SkillTrees.modifier("melee_stagger_mult")
	_stunned = maxf(_stunned, stop)
	# A blow lands before their own does.
	if blow.get("floors") == true and size == 1.0:
		_knock_flat(FLOORED_FOR)
	if size == 1.0 or float(blow["stagger"]) >= 0.8:
		_swing_in = -1.0
		_hit_cd = maxf(_hit_cd, _stunned)


# How hard the hand weapon that landed this hit shoves, or nothing for anything else.
func _blow(zone: int) -> Dictionary:
	return Melee.blow(hit_by, struck_how) if zone == Zone.MELEE or zone == Zone.HEAD else {}


## style is the hit zone that killed it. Hard hits throw the body and can take the head.
func _die(zone: int = Zone.BODY, hard: bool = false) -> void:
	if dead:
		return
	if zone >= Zone.VEST:
		zone = Zone.HEAD if zone == Zone.HELMET else Zone.BODY
		hard = false
	dead = true
	died_hard = hard
	_chasing = false
	if wits:
		wits.leave_meal()
	remove_from_group("zombies")
	if _in_open_world():
		for other in get_tree().get_nodes_in_group(&"zombies"):
			if other.has_method("_drops_near"):
				other._drops_near(global_position)
	# From here on nothing bumps into it, and shots pass over it.
	collision_layer = 0
	collision_mask = 0
	_hull.set_deferred("disabled", true)
	if _unseen:
		queue_free()
		return
	_die_t = CORPSE_TIME
	_sprawled.erase(self)
	_corpses.append(self)
	add_to_group(&"fallen_zombies")
	if _corpses.size() > MAX_CORPSES:
		var oldest: Node3D = _corpses.pop_front()
		oldest._die_t = minf(oldest._die_t, SINK_TIME)
	var met := hit_at
	hit_at = Vector3.ZERO
	var rest := _rest_at
	_rest_at = Vector3.INF
	var bleeds := _bleeds(zone)
	var shove := _shove_of(zone)
	var force: float = shove["fall"]
	var up := _movement_up()
	var away := _away()
	var push := 1.5
	var lift := 0.0
	if zone == Zone.BLAST:
		push = 6.0
		lift = 5.2
		force = 1.8
		_corpse_spin = randf_range(4.5, 7.0) * (1.0 if randf() < 0.5 else -1.0)
	else:
		push = maxf(float(shove["throw"]), 0.8 + 0.55 * float(_blow(zone).get("knock", 0.0)))
		if zone == Zone.LEGS:
			# The legs fold, and the rest comes down on top of them.
			push *= 0.45
		elif zone == Zone.HEAD:
			# The skull snaps up and back, and the body follows.
			push = maxf(push, float(shove["throw"]) * 1.2)
			lift = maxf(lift, 1.8)
			force = maxf(force, 1.35)
		elif hard:
			push = maxf(push, 3.6)
			lift = 1.4
			force = maxf(force, 1.4)
	if kind >= Kind.BRUTE:
		push *= 0.5
		lift *= 0.5
		_corpse_spin = 0.0
	_corpse_velocity = away * push + up * lift
	_corpse_floor = global_position.dot(up)
	_find_ground(up)
	var head: Vector3 = humanoid.head_position()
	if zone == Zone.HEAD:
		FX.wound(get_parent(), met if met != Vector3.ZERO else head, away, float(bleeds[0]) * 1.8, 0.16)
		FX.blood(get_parent(), head, away + up * 0.7, 34 if hard else 12, 4.0)
		if hard:
			humanoid.lose_head()
	else:
		FX.wound(get_parent(), met if met != Vector3.ZERO else aim_center(), away, maxf(float(bleeds[0]), 0.6) * (2.0 if hard else 1.4))
	if rest.is_finite() and not (hard and zone == Zone.HEAD):
		humanoid.open_wound(rest, bleeds[1])
	var pre_vel := velocity
	velocity = Vector3.ZERO
	if _flames:
		_flames.dies_down()
	if not humanoid.is_falling():
		humanoid.position = Vector3.ZERO
		humanoid.rotation.x = 0.0
	var weapon_class := "rifle"
	if not Weapons.spec(hit_by).is_empty():
		weapon_class = FX.tracer_class(hit_by)
	var launched := _launched(zone)
	var ragdoll_ok: bool = humanoid.start_ragdoll({
		"launch": launched[0],
		"launch_by": launched[1],
		"away": away,
		"up": up,
		"zone": zone,
		"hard": hard,
		"force": force,
		"weapon_class": weapon_class,
		"melee_knock": float(_blow(zone).get("knock", 0.0)),
		"hit_at": met,
		"pre_velocity": pre_vel,
		"dive": _dive(zone, met),
		"struck_how": struck_how,
	})
	if not ragdoll_ok:
		humanoid.die(away, force, zone == Zone.HEAD, zone == Zone.LEGS, met)
	WorldSfx.play_impact("headshot" if zone == Zone.HEAD else "flesh", aim_center())
	WorldSfx.zombie_death(global_position + up * 1.1)
	if variant == Variants.BLOATER:
		_gas_burst()


## The gut lets go. Anyone close takes it, and the cloud hangs for a moment.
func _gas_burst() -> void:
	var at := global_position + _movement_up() * 0.9
	WorldSfx.zombie_cue("zombie_hurt", at)
	FX.dust(get_parent(), at, 1.6)
	FX.dust(get_parent(), at + Vector3.UP * 0.4, 1.1)
	if player != null and is_instance_valid(player) and player.has_method("take_damage") and global_position.distance_to(player.global_position) <= Variants.GAS:
		_land_on(player, Variants.GAS_HARM)
	if siege != null and siege.has_method("take_bite") and siege.has_method("part_spot"):
		var nearest := ""
		var gap := 4.2
		for section in 28:
			# Seven sections to a side of the compound wall.
			var part := "w%d" % section
			var wall: Vector3 = siege.part_spot(part)
			var away := global_position.distance_to(wall)
			if away < gap:
				gap = away
				nearest = part
		if nearest != "":
			siege.take_bite(nearest, 8.0)


func _exit_tree() -> void:
	_corpses.erase(self)
	_sprawled.erase(self)


# How steeply the killing shot came down, from -1 straight down to 1 straight up. A blow by hand
# says that by the way it is struck.
func _dive(zone: int, met: Vector3) -> float:
	if zone == Zone.MELEE or zone == Zone.BLAST or hit_from == Vector3.ZERO:
		return 0.0
	var up := _movement_up()
	var along := (met if met != Vector3.ZERO else aim_center()) - (hit_from + up * 1.5)
	return along.normalized().dot(up) if along.length() > 1.0 else 0.0


## A vehicle going this way has just hit it. If that kills it, or the server soon says so, the
## body is thrown the way the vehicle went.
func rammed(going: Vector3) -> void:
	if going.is_finite():
		_ram = going
		_ram_ms = Time.get_ticks_msec()


## How the last hit throws the body, on top of what any death does: [speed, "vehicle" or "blast"].
func _launched(zone: int) -> Array:
	if zone != Zone.BLAST:
		return [Vector3.ZERO, ""]
	if Time.get_ticks_msec() - _ram_ms < RAM_COUNTS:
		return [Ragdoll.launch_of(_ram, _movement_up()), "vehicle"]
	return [BlastWave.throw_of(aim_center(), Ragdoll.BLAST_THROW), "blast"]


func just_fell() -> bool:
	return dead and _die_t > CORPSE_TIME - 0.4


## Dead long enough to be on its way under the ground.
func sinking() -> bool:
	return _die_t < SINK_TIME + 0.4


## The nearest of the dead that still lies within `reach` of this place, or null.
static func fallen_near(at: Vector3, reach: float) -> Node3D:
	var best: Node3D = null
	for body in _corpses:
		if not is_instance_valid(body) or not body.dead or body.sinking() or body.is_queued_for_deletion():
			continue
		var gap: float = body.lies_at().distance_to(at)
		if gap < reach:
			reach = gap
			best = body
	return best


# Those that lie on it come down when it goes, or gets up.
func _lets_down() -> void:
	var here := lies_at()
	for other in _corpses:
		if other == self or not is_instance_valid(other) or other._die_t < SINK_TIME:
			continue
		var gap: Vector3 = other.lies_at() - here
		if gap.length_squared() < 1.4 and gap.dot(_movement_up()) > 0.03 and other.humanoid.leave_pile():
			other.humanoid.shock_ragdoll(here, 0.01, 0.0)
			other._lets_down()


func lies_at() -> Vector3:
	return humanoid.ragdoll_ground_spot() if is_instance_valid(humanoid) else global_position


func thrown_by_blast(at: Vector3, radius: float, power: float) -> void:
	var bore: bool = humanoid.leave_pile()
	humanoid.shock_ragdoll(at, radius, power)
	if bore:
		_lets_down()


# How high the ground is under the body, and which way it slopes.
func _find_ground(up: Vector3) -> Vector3:
	var down := PhysicsRayQueryParameters3D.create(global_position + up * 0.6, global_position - up * 6.0, 1)
	if player is CollisionObject3D:
		down.exclude = [(player as CollisionObject3D).get_rid()]
	var ground := get_world_3d().direct_space_state.intersect_ray(down)
	if ground.is_empty() or ground["normal"].dot(up) < 0.6:
		return up
	_corpse_floor = ground["position"].dot(up)
	return ground["normal"]


func _tick_corpse(delta: float) -> void:
	_die_t -= delta
	var up := _movement_up()
	if humanoid.has_ragdoll():
		if not _stained and (humanoid.is_ragdoll_settled() or _die_t < CORPSE_TIME - 1.1):
			_stained = true
			var spot: Vector3 = humanoid.ragdoll_ground_spot()
			var down := PhysicsRayQueryParameters3D.create(spot + up * 0.6, spot - up * 3.0, 1)
			if player is CollisionObject3D:
				down.exclude = [(player as CollisionObject3D).get_rid()]
			var ground := get_world_3d().direct_space_state.intersect_ray(down)
			var stain_pos: Vector3 = ground["position"] if not ground.is_empty() else spot - up * (spot - global_position).dot(up)
			if kind >= Kind.BRUTE:
				FX.dust(get_parent(), stain_pos, 0.9)
			FX.stain(get_parent(), stain_pos, randf_range(0.34, 0.5) * BUILD[kind].x, _die_t)
		if _die_t < SINK_TIME:
			humanoid.freeze_ragdoll()
			if humanoid.leave_pile():
				_lets_down()
			humanoid.position.y -= delta * 1.05 * (1.0 - maxf(_die_t, 0.0) / SINK_TIME)
		if _die_t <= 0.0:
			queue_free()
		return
	var moving := _corpse_velocity.length_squared() > 0.0001
	if moving or not _stained:
		# Follow the ground for as long as it slides, then leave it alone.
		humanoid.lie_on(_find_ground(up), delta)
	var height := global_position.dot(up) - _corpse_floor
	if height > 0.0 and height < CORPSE_STEP and _corpse_velocity.dot(up) <= 0.0:
		global_position -= up * height
		height = 0.0
	var flying := height > 0.01 or _corpse_velocity.dot(up) > 0.0
	if flying:
		_corpse_velocity -= up * GRAVITY * delta
		humanoid.rotation.y += _corpse_spin * delta
	else:
		_corpse_velocity = _corpse_velocity.slide(up).move_toward(Vector3.ZERO, 9.0 * delta)
	var step := _corpse_velocity * delta
	if arena_id >= 0 and step.slide(up).length() > 0.001:
		# Bodies stop at walls rather than sliding through them.
		var chest := global_position + up * 0.5
		var ahead := PhysicsRayQueryParameters3D.create(chest, chest + step.slide(up).normalized() * 0.55, 1)
		if not get_world_3d().direct_space_state.intersect_ray(ahead).is_empty():
			_corpse_velocity = up * _corpse_velocity.dot(up)
			step = _corpse_velocity * delta
	global_position += step
	height = global_position.dot(up) - _corpse_floor
	if height < 0.0:
		global_position -= up * height
		height = 0.0
	if not _stained and height < 0.02 and _corpse_velocity.length() < 0.6 and _die_t < CORPSE_TIME - 0.7:
		_stained = true
		if kind >= Kind.BRUTE:
			FX.dust(get_parent(), global_position, 0.9)
		WorldSfx.body_fall(global_position, 3.0, kind >= Kind.BRUTE)
		FX.stain(get_parent(), aim_center() - up * (aim_center() - global_position).dot(up), randf_range(0.34, 0.5) * BUILD[kind].x, _die_t)
	if _die_t < SINK_TIME:
		# Slowly at first, and out of sight before it is gone.
		humanoid.position.y -= delta * 1.05 * (1.0 - maxf(_die_t, 0.0) / SINK_TIME)
	if _die_t <= 0.0:
		queue_free()


## The world says so of one that is so far off that nobody could tell. While it has nothing on its mind
## it then takes one step for two, twice as long.
var far_off := false
var _owed := 0.0  # Seconds of the step that it let pass,
var _strides := 1.0  # and how many steps its last one was.


## How fast it really gets along, which is not what its body says after a double step.
func truly() -> Vector3:
	return get_real_velocity() / _strides


func _saunters() -> bool:
	if not far_off or not balance.is_still() or on_fire() or siege != null or _lunging() or _howl_left > 0.0:
		return false
	if replica:
		return target_speed < SAUNTER
	if asleep:
		return is_on_floor()
	return velocity.length_squared() < SAUNTER * SAUNTER and not _chasing and _lure_left <= 0.0 and _swing_in < 0.0 and _burst_left <= 0.0 and _ambush_left <= 0.0 \
			and _flinch_t <= 0.0 and _stunned <= 0.0 and _aback <= 0.0 and is_on_floor()


func _physics_process(delta: float) -> void:
	if dead:
		_tick_corpse(delta)
		return
	if _owed <= 0.0 and _saunters():
		_owed = delta
		return
	_strides = 2.0 if _owed > 0.0 else 1.0
	delta += _owed
	_owed = 0.0
	_tick_entrance(delta)
	_tick_fire(delta)
	_tick_balance(delta)
	_rising = maxf(_rising - delta, 0.0)
	if replica:
		if global_position.distance_squared_to(target_position) > REPLICA_JUMP * REPLICA_JUMP:
			# It came in again somewhere else. It did not run there.
			global_position = target_position
			reset_physics_interpolation()
		global_position = global_position.lerp(target_position, 1.0 - exp(-14.0 * delta))
		rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-14.0 * delta))
		_tick_howl(delta)
		_watch(delta, target_speed)
		_show_hold()
		if humanoid.is_falling():
			humanoid.tether_fall(target_position)
		if led and humanoid.felled:
			_lie_there(delta)
		humanoid.animate(delta, target_speed, _runs() or target_speed > 4.2, true)
		_tick_voice(delta, target_speed)
		return
	if asleep:
		_tick_sleep(delta)
		return
	_hit_cd = maxf(_hit_cd - delta, 0.0)
	_flinch_t = maxf(_flinch_t - delta, 0.0)
	_stunned = maxf(_stunned - delta, 0.0)
	_cripple = maxf(_cripple - delta, 0.0)
	_stagger_wait = maxf(_stagger_wait - delta, 0.0)
	_called_left = maxf(_called_left - delta, 0.0)
	if humanoid.felled:
		_stunned = maxf(_stunned, 0.1)
		_lie_there(delta)
	_aback = maxf(_aback - delta, 0.0)
	_ambush_left = maxf(_ambush_left - delta, 0.0)
	breaking = maxf(breaking - delta, 0.0)
	if climbing():
		_tick_climb(delta)
		return
	_tick_howl(delta)
	_tick_burst(delta)
	var up := _movement_up()
	up_direction = up
	Boot.align_to_up(self, up)

	var radial := velocity.dot(up)
	var tangent := velocity - up * radial
	if not is_on_floor():
		radial -= GRAVITY * delta
	else:
		radial = min(radial, 0.0)
	if _hoist > 0.0:
		_hoist -= delta
		radial = VAULT_PACE if _vault_way != Vector3.ZERO else HOIST
		if _vault_way != Vector3.ZERO:
			var along := tangent.dot(_vault_way)
			if along < VAULT_PACE:
				tangent += _vault_way * minf(VAULT_PACE - along, 8.0 * delta)
		if _hoist <= 0.0:
			_vault_way = Vector3.ZERO

	_update_mood()
	_listen(delta)
	_wander_t -= delta
	if not _chasing and _wander_t <= 0.0:
		_pick_wander()

	var wish := Vector3.ZERO
	var speed := WANDER_SPEED * nature.pace
	var feeds := false
	var beside := false  # Near enough to stand still, but it may have to come round.
	if _lure_left > 0.0:
		speed = maxf(WANDER_SPEED, chase_speed * LURE_PACE)
		if crawling:
			speed = minf(speed, _crawl_speed())
		if (_lure - global_position).slide(up).length() < LURE_NEAR:
			speed = 0.0
			_lure_left = minf(_lure_left, LURE_LOITER)
		else:
			wish = _step_round((_next_waypoint(delta, _lure) - global_position).slide(up), delta)
	elif _chasing and player:
		wish = (_next_waypoint(delta) - global_position).slide(up)
		speed = arena_speed if arena_speed > 0.0 else chase_speed
		if _ambush_left > 0.0:
			speed = maxf(speed, AMBUSH_SPEED)
		if crawling:
			speed = minf(speed, _crawl_speed() + (0.6 if kind == Kind.RUNNER and _pulls() > 1 else 0.0))
		if _swing_in >= 0.0:
			# Heavy kinds plant their feet for the slam.
			speed *= 0.35 if kind < Kind.BRUTE else 0.0
			if _lunging():
				speed = _leap_speed()
		elif _burst_left > 0.0:
			# Faster than it can steer.
			speed = BURST_SPEED
			wish = wish.rotated(up, 0.42 * sin(_burst_left * 7.0 + float(arena_id)))
		wish = _step_round(wish, delta)
		if (player.global_position - global_position).slide(up).length() < 0.75:
			speed = 0.0
			beside = true
		if holds:
			speed = 0.0
	elif _goes_by_wits() and wits.hungers():
		if wits.at_table() or feeding and (wits.meal_place() - global_position).slide(up).length() < FED_STAYS:
			feeds = true
			speed = 0.0
			wish = Vector3.ZERO
		else:
			speed = minf(speed * HUNGRY, _crawl_speed()) if crawling else speed * HUNGRY
			wish = _step_round((_next_waypoint(delta, wits.meal_place()) - global_position).slide(up), delta)
	elif _goes_by_wits() and wits.marches():
		var off := (wits.march_to - global_position).slide(up).length()
		speed = MARCH_SPEED * clampf(off / MARCH_NEAR, 0.0, 1.25)
		if crawling:
			speed = minf(speed, _crawl_speed())
		if off > 0.3:
			wish = _step_round((_next_waypoint(delta, wits.march_to) - global_position).slide(up), delta)
	else:
		wish = _wander_dir.slide(up)
	if is_instance_valid(_held):
		# It hangs on, and goes wherever they go.
		wish = (_held.global_position - global_position).slide(up)
		speed = clampf((wish.length() - HOLDS_AT) * 7.0, 0.0, HOLDS_PACE if not crawling else HOLDS_PACE * 0.6)
		beside = true
	if panics():
		feeds = false
		beside = false
		_swing_in = -1.0
		speed = maxf(chase_speed, PANIC_PACE) if not crawling else _crawl_speed()
		wish = _run_burning(up, delta)
	_feed(feeds)
	if _winded_left > 0.0:
		speed = REEL_SPEED if _reeling else 0.0
	if _cripple > 0.0 and not crawling:
		# Recover toward a full stride as the limp wears off, so a charging runner is slowed.
		speed *= lerpf(CRIPPLE_PACE, 1.0, 1.0 - _cripple / CRIPPLE_TIME)
	if _stunned > 0.0 or _rising > 0.0 or _howl_left > 0.0 or _aback > 0.0 and _ambush_left <= 0.0:
		speed = 0.0
	speed *= _frosted(delta)
	var goes := speed > 0.0 or beside and _rising <= 0.0
	speed *= _headway(wish, up)
	wish = wish.normalized() if wish.length() > 0.001 else Vector3.ZERO
	if _chasing or _lure_left > 0.0 or home_range <= 0.0 or wits != null and wits.marches() or arena_id >= 0:
		wish = (wish + _spacing(up) * 0.9).limit_length(1.0)

	if balance.reels() and not _lunging():
		# Its feet go where they have to.
		var step := balance.step_speed()
		tangent = tangent.move_toward(step, ACCEL * 2.0 * delta)
	elif humanoid.felled and not humanoid.is_falling():
		tangent = tangent.move_toward(Vector3.ZERO, 6.0 * delta)
	elif humanoid.is_falling():
		tangent = ((humanoid.hips_position() - global_position).slide(up) / delta).limit_length(8.0)
	else:
		tangent = tangent.move_toward(wish * speed * (BODY_SLOWS if _on_body else 1.0), ACCEL * (4.0 if _lunging() else 1.0) * delta)
	velocity = (_kept_off(tangent, up, delta) + up * radial) * _strides
	move_and_slide()
	velocity /= _strides
	if is_on_wall() and speed > 0.0:
		_step_up(wish, up)
		if _hoist <= 0.0 and not crawling and kind < Kind.BRUTE:
			_reach_up(wish)

	up = _movement_up()
	var planar := velocity - up * velocity.dot(up)
	humanoid.backs = balance.reels() and planar.dot(-global_basis.z) < -0.2 * planar.length()
	if humanoid.is_falling():
		pass  # Its body turns by itself.
	elif humanoid.felled:
		# Spun round by the blow, so that it goes down away from it.
		_come_round(_felled_way, up, delta * 2.0)
	elif (_swing_in >= 0.0 or is_instance_valid(_held) or _howl_left > 0.0 or _aback > 0.0 or _chasing and (_flinch_t > 0.0 or _stunned > 0.0)) and player:
		# Also when a hit drives it back: it staggers, it does not turn round.
		_come_round(_goal() - global_position, up, delta)
	elif wish != Vector3.ZERO and goes or planar.length() > 0.15:
		_come_round(wish if wish != Vector3.ZERO else planar, up, delta)
		if wits:
			wits.walks_on()
	elif feeding:
		_come_round(wits.meal_before() - global_position, up, delta)
	elif _goes_by_wits() and wits.searching() and _lure_left > 0.0 and _stunned <= 0.0 and _rising <= 0.0:
		Boot.face_direction(self, up, wits.peer_round(delta))
	else:
		Boot.align_to_up(self, up)
	var pace := truly().slide(up).length() if arena_id >= 0 else planar.length()
	_watch(delta, pace)
	humanoid.animate(delta, pace, _runs() or pace > 4.2, is_on_floor())
	_tick_voice(delta, pace)
	_try_hit_player(delta)


# Down on its knees, or up again. Getting up takes it a moment.
func _feed(on: bool) -> void:
	if on == feeding:
		return
	feeding = on
	humanoid.feeding = on
	if not on and not dead:
		_rising = maxf(_rising, GETS_UP)


# What it eats leaves blood on the ground in front of its knees, once, and drips after that.
func _spills() -> void:
	var up := _movement_up()
	var over := global_position - global_basis.z.slide(up).normalized() * 0.55
	if not _spilled:
		_spilled = true
		FX.puddle(self, over + up * 0.6, randf_range(0.26, 0.40), Wits.Meals.LEAVINGS)
	FX.drip(self, over + up * 0.35)


# Turn a little further that way. In rounds and at whoever is close it makes haste.
func _come_round(way: Vector3, up: Vector3, delta: float) -> void:
	way = way.slide(up)
	if way.length() < 0.001:
		Boot.align_to_up(self, up)
		return
	var ahead := -global_basis.z.slide(up)
	var off := ahead.signed_angle_to(way, up)
	var most := nature.turns * delta
	if _lunging() or _ambush_left > 0.0 or _burst_left > 0.0 or siege != null:
		most = PI
	elif _aback > 0.0:
		most *= TURNS_WANDERING  # The head goes first, the feet after it.
	elif _chasing or _lure_left > 0.0:
		most *= TURNS_ON_PREY
	else:
		most *= TURNS_WANDERING
	# The further round it has to go, the sooner it gets moving.
	most *= 1.0 + absf(off) * 0.35
	Boot.face_direction(self, up, ahead.rotated(up, clampf(off, -most, most)))


# The share of its pace that it has while it still turns toward where it is going.
func _headway(wish: Vector3, up: Vector3) -> float:
	if _ambush_left > 0.0 or _burst_left > 0.0 or _lunging() or siege != null or wish.length_squared() < 0.0001:
		return 1.0
	return 1.0 - smoothstep(SIDEWAYS.x, SIDEWAYS.y, (-global_basis.z).angle_to(wish))


## Somebody has caught its eye. It stands and stares before it believes that. `at_once` for one
## that was shot or screamed at, and has no doubts.
func taken_aback(by: Node3D, at_once: bool) -> void:
	humanoid.perk()
	_watch_wait = 0.0
	if at_once or _low() or variant == Variants.FLANKER:
		return
	var gap := global_position.distance_to(by.global_position)
	_aback = nature.doubts * clampf((gap - DOUBTS_FROM.x) / (DOUBTS_FROM.y - DOUBTS_FROM.x), 0.0, 1.0)


# Its eyes go to whoever or whatever has its attention, before the rest of it does.
func _watch(delta: float, pace: float) -> void:
	_watch_wait -= delta
	_stares = maxf(_stares - delta, 0.0)
	if _watch_wait <= 0.0:
		_watch_wait = WATCH_EVERY
		_watched = _nearest_in_view() if _watches else null
		if not replica and player != null and (_chasing or not _goes_by_wits() or wits.suspects(player)):
			_watched = player
		if not (_corpses.is_empty() and _sprawled.is_empty()) or humanoid.on_top > 0.0:
			_clamber()
			if pace > 0.8 and not crawling:
				_tread(pace)
	if is_instance_valid(_watched):
		humanoid.watch = _watched.global_position + _movement_up() * (0.5 if Variants.creeping(_watched) else 1.45)
	elif _stares > 0.0:
		humanoid.watch = _stares_at
	elif not replica and _lure_left > 0.0 and _lure.is_finite():
		humanoid.watch = _lure + _movement_up() * 1.2
	else:
		humanoid.watch = Vector3.INF


# Another game runs this one and only says that it looks at somebody.
func _nearest_in_view() -> Node3D:
	var host := get_parent()
	if not replica or not host.has_method("_bodies"):
		return null
	var best: Node3D = null
	var most := WATCHES_FROM * WATCHES_FROM
	for body: Node3D in host._bodies():
		var gap := global_position.distance_squared_to(body.global_position)
		if gap < most:
			best = body
			most = gap
	return best


# One beside it went down. It hears that, and looks there, unless it is after somebody.
func _drops_near(at: Vector3) -> void:
	if dead or asleep or _chasing or variant == Variants.FLANKER or global_position.distance_to(at) > DROPS_NEAR * nature.ears:
		return
	_stares = STARES + nature.doubts * 2.0
	_stares_at = at + _movement_up() * 0.3


# It does not look where it puts its feet.
# Over whoever lies in the way, and not through them.
func _clamber() -> void:
	_on_body = false
	humanoid.on_top = 0.0
	if _low() or humanoid.felled or climbing():
		return
	for body: Node3D in _corpses + _sprawled:
		if body == self or not is_instance_valid(body) or global_position.distance_squared_to(body.global_position) > 4.0:
			continue
		var gap: Vector3 = body.lies_at() - global_position
		var flat := gap.slide(_movement_up()).length()
		if flat < BODY_WIDE and absf(gap.dot(_movement_up())) < 0.9:
			# In a pile, as high as that is.
			humanoid.on_top = maxf(humanoid.on_top, minf(BODY_HIGH + maxf(gap.dot(_movement_up()) - 0.12, 0.0), 0.45))
			_on_body = true


func _tread(pace: float) -> void:
	for body: Node3D in _corpses + _sprawled:
		if body == self or global_position.distance_squared_to(body.global_position) > 9.0 or body.get_instance_id() == _tripped_on:
			continue
		var gap: Vector3 = body.lies_at() - global_position
		if gap.length_squared() > 1.0 or gap.slide(_movement_up()).length() > TREADS:
			continue
		_tripped_on = body.get_instance_id()
		humanoid.trip()
		if pace > TRIPS_FROM:
			balance.push(velocity.slide(_movement_up()) * TRIP)
		if not replica:
			velocity *= 0.35
			_stunned = maxf(_stunned, 0.22)
		return


func _runs() -> bool:
	return kind == Kind.RUNNER or variant == Variants.FLANKER


# Someone lies here, or crouches in a corner. Only what comes near can change that.
func _tick_sleep(delta: float) -> void:
	if not is_on_floor():
		velocity -= up_direction * GRAVITY * delta
		move_and_slide()
	else:
		velocity = Vector3.ZERO
	humanoid.animate(delta, 0.0, false, true)
	_lamp_wait -= delta
	if _lamp_wait <= 0.0 and _stir():
		return
	if player == null:
		if _lamp_wait <= 0.0:
			_lamp_wait = LAMP_EVERY
		return
	var reach := Variants.WAKE_WALK * WorldStimuli.step_scale()
	if Variants.creeping(player) or Wits.passes(player):
		reach = Variants.WAKE_CREEP
	elif Variants.pace_of(player) > 6.0:
		reach = Variants.WAKE_RUN * WorldStimuli.step_scale()
	if global_position.distance_to(player.global_position) < reach * _keenness():
		wake(player)
		return
	if _lamp_wait > 0.0:
		return
	_lamp_wait = LAMP_EVERY
	_lit = _lit + LAMP_EVERY if Variants.lit_by(player, aim_center(), get_world_3d(), get_parent()) or arena_speed <= 0.0 and _beam_here(Variants.BEAM_WAKES) else 0.0
	if _lit >= LAMP_WAKES - 0.01:
		wake(player)


# A noise near enough, or a flare burning close by, gets it up. It goes for whoever is in sight
# of it, or else to see what that was.
func _stir() -> bool:
	if arena_speed > 0.0:
		return false
	var what := WorldStimuli.rousing(global_position, _keenness())
	if what == null:
		return false
	var lured := what.priority >= WorldStimuli.LURES
	if player and not lured and not _goes_by_wits() and global_position.distance_to(player.global_position) <= sight_range():
		wake(player)
		return true
	wake()
	if _goes_by_wits():
		wits.heard(what)
	_lure = what.goal
	_lure_left = LURE_KEEP
	return true


func _start_howl() -> void:
	_howl_left = Humanoid.HOWL_TIME
	_howl_wait = HOWL_AGAIN
	_howl_due = false
	_howl_heard = false
	_swing_in = -1.0
	humanoid.howl()


func _stop_howl() -> void:
	_howl_left = 0.0
	humanoid.hush()


func _tick_howl(delta: float) -> void:
	_howl_wait = maxf(_howl_wait - delta, 0.0)
	if _howl_left > 0.0:
		_howl_left = maxf(_howl_left - delta, 0.0)
		if not _howl_heard and _howl_left <= Humanoid.HOWL_TIME - Humanoid.HOWL_STARTS:
			_howl_heard = true
			WorldSfx.zombie_howl(humanoid.head_position())
			if not replica and player:
				# Those near enough to follow the howler's eyes hunt whoever it saw. The noise
				# carries further, and the rest come to look where it sends them.
				if arena_speed <= 0.0:
					WorldStimuli.howl(humanoid.head_position(), player.global_position, WorldStimuli.HOWL_RADIUS * _keenness(), self)
				for other in get_tree().get_nodes_in_group("zombies"):
					if other != self and other.global_position.distance_to(global_position) <= Variants.HOWL_RANGE * _keenness():
						other.hear_howl(player)
		return
	if replica or variant != Variants.HOWLER or not _chasing or player == null or crawling or _stunned > 0.0 or _howl_wait > 0.0 or _swing_in >= 0.0:
		return
	if _howl_due or _open_to(player):
		_start_howl()


func _tick_burst(delta: float) -> void:
	if variant != Variants.FRESH:
		return
	_winded_left = maxf(_winded_left - delta, 0.0)
	var sprinting := _burst_left > 0.0
	_burst_left = maxf(_burst_left - delta, 0.0)
	_burst_wait = maxf(_burst_wait - delta, 0.0)
	if crawling or _stunned > 0.0 or _swing_in >= 0.0 or not _chasing:
		_burst_left = 0.0
	elif _burst_left <= 0.0 and _burst_wait <= 0.0 and _winded_left <= 0.0 and player:
		var gap := global_position.distance_to(player.global_position)
		if gap > 4.0 and gap < 24.0:
			_burst_left = BURST_TIME
			_burst_wait = BURST_TIME + randf_range(1.4, 2.8)
	if sprinting and _burst_left <= 0.0 and not crawling and _stunned <= 0.0 and _swing_in < 0.0 and _chasing:
		# It ran itself out, and for a moment can do nothing but stay on its feet.
		_winded_left = BURST_REST
		_reeling = true
		_hit_cd = maxf(_hit_cd, BURST_REST)
	humanoid.frantic = _burst_left > 0.0
	humanoid.winded = _winded_left > 0.0


# Where a flanker heads: a step further round its prey each time, out of the line it is
# expected on, until it stands well to the side or gets too close to bother.
func _flank_goal() -> Vector3:
	var up := _movement_up()
	var prey := player.global_position
	var out := (global_position - prey).slide(up)
	var gap := out.length()
	if gap < 0.01:
		return prey
	out /= gap
	var view := Variants.facing(player, get_parent()).slide(up)
	var seen_at := view.angle_to(out) if view.length() > 0.1 else -1.0  # -1 when nobody can say.
	if _flank_side == 0.0:
		if seen_at > FLANK_BLIND:
			# Already behind its back.
			return prey
		_flank_from = out
		_flank_side = _better_side(out, gap, up)
	if _flank_done:
		var stared := seen_at >= 0.0 and seen_at < FLANK_STARED and gap > FLANK_AGAIN and _flank_rounds < FLANK_ROUNDS
		if gap > 15.0 or stared:
			_flank_rounds = 0 if gap > 15.0 else _flank_rounds + 1
			_flank_side = 0.0
			_flank_done = false
			_flank_flips = 0
		return prey
	var swept := absf(_flank_from.signed_angle_to(out, up))
	if gap < FLANK_CLOSE or swept > FLANK_MOST or swept > FLANK_ENOUGH and (seen_at < 0.0 or seen_at > FLANK_BLIND):
		_flank_done = true
		return prey
	return prey + out.rotated(up, _flank_side * FLANK_STEP) * maxf(gap * 0.88, 3.5)


# The side with more to hide behind on the way.
func _better_side(out: Vector3, gap: float, up: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	var eye := player.global_position + up * 1.5
	var best := 1.0 if randf() < 0.5 else -1.0
	var cover := {1.0: 0, -1.0: 0}
	for side: float in cover:
		for turn: float in [0.4, 0.7, 1.0]:
			var spot := player.global_position + out.rotated(up, side * turn) * gap * 0.8 + up * 0.9
			var query := PhysicsRayQueryParameters3D.create(eye, spot, 1)
			if player is CollisionObject3D:
				query.exclude = [player.get_rid()]
			cover[side] += int(not space.intersect_ray(query).is_empty())
	return best if cover[1.0] == cover[-1.0] else (1.0 if cover[1.0] > cover[-1.0] else -1.0)


# Something is in the way: try the other side once, then come straight on.
func _watch_flank(delta: float) -> void:
	_flank_slow = _flank_slow + delta if truly().length() < 0.5 and _stunned <= 0.0 else 0.0
	if _flank_slow > 0.9:
		_flank_slow = 0.0
		_flank_side = -_flank_side
		_flank_flips += 1
		_flank_done = _flank_flips > 1
		_path_t = 0.0


# Its round foot catches on the edge of a kerb, which nobody walking would even notice.
func _step_up(wish: Vector3, up: Vector3) -> void:
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var high := (hit.get_position() - global_position).dot(up)
		if high < 0.03 or high > STEP or hit.get_normal().dot(wish) > -0.2 or hit.get_collider() is CharacterBody3D:
			continue
		var raised := global_transform.translated(up * (high + 0.03))
		if not test_move(global_transform, up * (high + 0.03)) and not test_move(raised, wish * 0.12):
			global_position = raised.origin + wish * 0.02
		return


# What stops it may be low enough to get up onto, or to haul itself over, if there is room.
func _reach_up(ahead: Vector3) -> void:
	if ahead.length() < 0.05 or crawling or _hoist > 0.0:
		return
	ahead = ahead.slide(_movement_up()).normalized()
	var up := _movement_up()
	var most := LEDGE if kind >= Kind.BRUTE else VAULT
	for far: float in [0.28, 0.36, 0.44, 0.5, 0.8, 1.05]:
		var over := global_position + ahead * far
		var ray := PhysicsRayQueryParameters3D.create(over + up * (most + 0.05), over + up * 0.05, 1, [get_rid()])
		var top := get_world_3d().direct_space_state.intersect_ray(ray)
		if top.is_empty() or top["collider"] is CharacterBody3D or (top["normal"] as Vector3).dot(up) < 0.75:
			continue
		var high := ((top["position"] as Vector3) - global_position).dot(up)
		var raised := up * (high + 0.06)
		if high <= 0.08 or high > most:
			continue
		if test_move(global_transform, raised) or test_move(global_transform.translated(raised), ahead * (far + 0.25)):
			continue
		_hoist = (high + 0.12) / (VAULT_PACE if high > LEDGE else HOIST)
		_vault_way = ahead if high > LEDGE else Vector3.ZERO
		return


# One that has walked into something and stands there goes round it, one way and then the other.
func _step_round(wish: Vector3, delta: float) -> Vector3:
	_sidestep_left = maxf(_sidestep_left - delta, 0.0)
	_sidesteps = maxf(_sidesteps - delta * 0.2, 0.0)
	if not _in_open_world() or crawling or _swing_in >= 0.0 or _stunned > 0.0 or _rising > 0.0 or _howl_left > 0.0 or _winded_left > 0.0 or breaking > 0.0 or _aback > 0.0 or player and _can_reach(HIT_REACH):
		_stuck = 0.0
		return wish
	# By where it gets to: wedged into a corner it trembles, and that looks like walking.
	if global_position.distance_to(_stuck_at) > STUCK_AFTER * 0.35:
		_stuck = 0.0
		_stuck_at = global_position
	elif _headway(wish, _movement_up()) > 0.5:  # It does not walk into anything while it comes round.
		_stuck += delta
		if _stuck > HOIST_AFTER and _stuck - delta <= HOIST_AFTER:
			_reach_up(wish.slide(_movement_up()).normalized())
	if _stuck > STUCK_AFTER:
		_stuck = 0.0
		if siege == null:
			if _chasing and _blocking_barricade() != null:
				return wish  # It is not stuck, it is breaking its way through.
			if way == null:
				way = Way.new(self)
			way.seek(_way_goal)
		_sidestep = -_sidestep
		_sidesteps = ceilf(_sidesteps) + 1.0
		_sidestep_left = minf(SIDESTEP * _sidesteps, SIDESTEP_MOST)
	return wish.rotated(_movement_up(), 1.35 * _sidestep) if _sidestep_left > 0.0 else wish


func _next_waypoint(delta: float, lure := Vector3.INF) -> Vector3:
	var goal := lure if lure.is_finite() else _goal()
	if not lure.is_finite() and siege == null and _wants_flank() and not crawling and _in_open_world():
		goal = _flank_goal()
		if not _flank_done:
			_watch_flank(delta)
	if not nav_map.is_valid() or not (_on_nav(global_position) and _on_nav(goal)):
		_way_goal = goal
		if way == null or siege != null:
			return goal
		var led := way.leads()
		var at := way.next(goal, delta)
		if way.leads() and not led:
			_sidestep_left = 0.0  # It has seen how.
		return at
	_way_goal = Vector3.INF
	if way:
		way.forget()
	_path_t -= delta
	if _path_t <= 0.0 or _path_at >= _path.size():
		_path_t = PATH_EVERY + randf() * 0.1
		_path = NavigationServer3D.map_get_path(nav_map, global_position, goal, true)
		_path_at = 1
	while _path_at < _path.size() - 1 and (_path[_path_at] - global_position).slide(Vector3.UP).length() < 0.35:
		_path_at += 1
	if _path_at >= _path.size():
		return goal
	return _path[_path_at]


func _on_nav(at: Vector3) -> bool:
	return not nav_area.has_area() or nav_area.has_point(Vector2(at.x, at.z))


static var _crowd: Array[Node] = []
static var _crowd_at := PackedVector3Array()
static var _crowd_tick := -1


func _refresh_crowd() -> void:
	var tick := Engine.get_physics_frames()
	if tick == _crowd_tick:
		return
	# Once for everybody. Each of thirty asking thirty others where they are took longer than walking.
	_crowd_tick = tick
	_crowd = get_tree().get_nodes_in_group("zombies")
	_crowd_at.resize(_crowd.size())
	for i in _crowd.size():
		_crowd_at[i] = (_crowd[i] as Node3D).global_position


# Keep the horde from walking inside each other.
func _spacing(up: Vector3) -> Vector3:
	var push := Vector3.ZERO
	_refresh_crowd()
	var here := global_position
	for i in _crowd_at.size():
		if here.distance_squared_to(_crowd_at[i]) > 0.72:
			continue
		var other: Variant = _crowd[i]
		if not is_instance_valid(other) or other == self:
			continue
		var gap := (here - _crowd_at[i]).slide(up)
		var dist := maxf(gap.length(), 0.05)
		push += gap / dist * (1.0 - dist / 0.85)
		if dist < 0.55 and _jostle_wait <= 0.0 and other.has_method(&"bumped") and not other.replica:
			var into: float = ((other.velocity as Vector3) - velocity).dot(gap / dist)
			if into > JOSTLES:
				# It runs into one that is slower, and neither comes off well.
				_jostle_wait = 0.7
				other._jostle_wait = 0.7
				other.bumped(-gap / dist * into * JOSTLE, 0.0)
				bumped(gap / dist * into * JOSTLE * 0.7, 0.0)
	return push


## Nobody online has a body here that would stop it, and a leap would end inside whoever it was at,
## where no shot can find it. So it stays an arm's length off by itself, and is moved out when they
## walk into it.
func _kept_off(tangent: Vector3, up: Vector3, delta: float) -> Vector3:
	if not is_instance_valid(player) or player is CollisionObject3D or not _chasing:
		return tangent
	var off := global_position - player.global_position
	if absf(off.dot(up)) > 1.5:
		return tangent
	off = off.slide(up)
	var gap := off.length()
	var out := off / gap if gap > 0.05 else Vector3.FORWARD.rotated(up, float(arena_id) * 2.4).slide(up).normalized()
	var comes := -tangent.dot(out)
	var may := (gap - BODY_GAP) / maxf(delta, 0.001)  # Below zero when it is already too close.
	if comes <= may:
		return tangent
	return tangent + out * (comes - maxf(may, -OUT_SPEED))


## Where it wants to be: at the noise or the light it goes to see, or else at whoever it is after.
func _goal() -> Vector3:
	if _lure_left > 0.0:
		return _lure
	return way_by if way_by.is_finite() else player.global_position


func _blocking_barricade() -> Node:
	if player == null or not is_inside_tree():
		return null
	if _goes_by_wits() and not _chasing and _lure_left <= 0.0:
		return null  # Nobody it knows of is behind that.
	var up := _movement_up()
	var goal := _goal()
	if way != null and siege == null and way.leads():
		# What is in the way it goes, not between it and whoever it is after.
		var ahead: Vector3 = way.points[way.at()]
		goal = ahead + (ahead - global_position).slide(up).normalized()
	var query := PhysicsRayQueryParameters3D.create(global_position + up * 0.9, goal + up * 0.9, 1)
	query.exclude = [get_rid()]
	if player is CollisionObject3D:
		query.exclude.append(player.get_rid())
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if siege != null and hit.get("collider") is BasePart:
		# It goes round a wreck.
		return hit["collider"] if global_position.distance_to(hit["position"]) <= HIT_REACH and not hit["collider"].broken() else null
	if not hit.is_empty() and hit.get("collider") is Node and (hit["collider"] as Node).is_in_group("barricades"):
		var contact: Vector3 = hit.get("position", global_position)
		if global_position.distance_to(contact) <= HIT_REACH + 0.55:
			return hit["collider"]
		return null
	# A shut door, a pane or a fence that is right in the way, or the door it is standing beside.
	# A wall of a player's base is only for those who came for the base: the others go round it.
	if not hit.is_empty() and hit.get("collider") is Node and (hit["collider"] as Node).is_in_group("breakable") and hit["collider"] is not BasePart:
		return hit["collider"] if global_position.distance_to(hit["position"]) <= HIT_REACH else null
	# A table or a pallet is lower than that. If it can haul itself over, it does not stop to break it.
	for low in get_tree().get_nodes_in_group("low_cover"):
		if low.global_position.distance_squared_to(global_position) < 4.0:
			query.from = global_position + up * 0.2
			query.to = goal + up * 0.2
			hit = get_world_3d().direct_space_state.intersect_ray(query)
			if hit.get("collider") == low and global_position.distance_to(hit["position"]) <= HIT_REACH:
				if kind < Kind.BRUTE and not crawling:
					_reach_up((goal - global_position).slide(up))
					if _hoist > 0.0:
						return null
				return low
	for door: Variant in _doors_near():
		if is_instance_valid(door) and door.is_inside_tree() and door.global_position.distance_squared_to(global_position) < 9.0 and door.stands_between(global_position, goal):
			return door
	for node in get_tree().get_nodes_in_group("barricades"):
		if node is Node3D and global_position.distance_to(node.global_position) <= HIT_REACH + 0.55:
			var gap: Vector3 = (goal - global_position).slide(up)
			var to_wall: Vector3 = (node.global_position - global_position).slide(up)
			if gap.length() > 0.2 and to_wall.length() > 0.05 and gap.normalized().dot(to_wall.normalized()) > 0.35:
				return node
	return null


## The doors it could come to before it looks again. There are dozens in the world, and it asks in every step.
func _doors_near() -> Array[Node3D]:
	var now := Engine.get_physics_frames()
	if now >= _doors_due:
		_doors_due = now + DOORS_EVERY + randi() % 4
		_doors.clear()
		for door: Node3D in get_tree().get_nodes_in_group("hinged_doors"):
			if door.global_position.distance_squared_to(global_position) < DOORS_WITHIN * DOORS_WITHIN:
				_doors.append(door)
	return _doors


func _can_reach(reach: float) -> bool:
	var up := _movement_up()
	var gap := player.global_position - global_position
	if absf(gap.dot(up)) > (ANKLE_HEIGHT if _grabs_ankles() else HIT_HEIGHT):
		return false
	return gap.slide(up).length() <= reach * (1.0 if kind < Kind.BRUTE else 1.25) * (1.0 if _hands() > 0 else BITE_REACH)


# It has to have come round to somebody to strike at them.
func _before_it(body: Node3D) -> bool:
	return (-global_basis.z).angle_to((body.global_position - global_position).slide(_movement_up())) < BLOW_WITHIN


func _grabs_ankles() -> bool:
	return crawling and _in_open_world()


func _lunging() -> bool:
	return ((kind == Kind.RUNNER or _ambush_left > 0.0) and not crawling or _grabs_ankles()) and _swing_in >= 0.0 and _swing_in < LUNGE_STARTS


func _leap_speed() -> float:
	if crawling:
		return ANKLE_SPEED
	return FRESH_LEAP_SPEED if variant == Variants.FRESH else LUNGE_SPEED


func _strike_range() -> float:
	if crawling:
		return ANKLE_RANGE if _in_open_world() else HIT_RANGE
	if _ambush_left > 0.0:
		return STRIKE_RANGE[Kind.RUNNER]
	return FRESH_LEAP if variant == Variants.FRESH else STRIKE_RANGE[kind]


const WALL_EVERY := 0.05
var _wall_wait := float(get_instance_id() % 97) / 97.0 * WALL_EVERY  # Not everybody in the same step.


func _try_hit_player(delta: float) -> void:
	if _held != null:
		_hang_on(delta)
		return
	if player == null or panics():
		_swing_in = -1.0
		return
	if _swing_in >= 0.0:
		_swing_in -= delta
		if _swing_in >= 0.0:
			return
		_ambush_left = 0.0  # One spring, and then it is like any other.
		var wall := _blocking_barricade()
		if wall:
			if wall is BasePart or wall.is_in_group("hinged_doors") or wall.is_in_group("breakable"):
				breaking = BREAKS_FOR
			if _goes_by_wits():
				wits.beats_at_it(HIT_COOLDOWN[kind])
			if wall.has_method("hurt"):
				if wall.is_in_group("breakable"):
					var blow := _harm()
					if kind == Kind.BRUTE and (wall is BasePart or wall.is_in_group("hinged_doors")):
						blow *= RAMS
					wall.hurt(blow, _goal() - global_position)
				else:
					wall.hurt(_harm())
		elif _can_reach(ANKLE_REACH if _grabs_ankles() else HIT_REACH) and _clear_reach():
			if _grabbing and _may_hold(player):
				_take_hold()
			else:
				_land_on(player, _harm())
		elif variant == Variants.FRESH and not crawling:
			_winded_left = WINDED_TIME
			_reeling = false
			_hit_cd = maxf(_hit_cd, WINDED_TIME + 0.2)
		elif kind < Kind.BRUTE and not crawling:
			# It threw its weight at somebody who is not there any more.
			balance.push(-global_basis.z.slide(_movement_up()).normalized() * SWINGS_PAST * (1.35 if kind == Kind.RUNNER else 1.0))
		return
	if _hit_cd > 0.0 or _stunned > 0.0 or _rising > 0.0 or _howl_left > 0.0:
		return
	# It does not strike at somebody it has not noticed.
	var knows := _chasing or not _goes_by_wits()
	if not (knows and _can_reach(_strike_range()) and _before_it(player)):
		# Something to break down stands still, so it is enough to look for it some twenty times a second.
		_wall_wait -= delta
		if _wall_wait > 0.0:
			return
		_wall_wait = WALL_EVERY
		if _blocking_barricade() == null:
			return
	if not arena_attack.is_valid() and player.get("health") != null and float(player.health) <= 0.0:
		return
	_hit_cd = HIT_COOLDOWN[kind]
	_swing_in = Humanoid.ATTACK_LANDS[kind]
	_bashing = _lure_left > 0.0
	_grabbing = knows and _may_hold(player) and randf() * 100.0 < GRABS * float(GRABS_BY_NATURE.get(nature.sort, 1.0))
	swing_out()
	swung.emit()


# What it does to somebody gets to them: a shield may still be in the way.
func _land_on(body: Node3D, harm: float) -> void:
	if body.has_method("note_attacker"):
		body.note_attacker(global_position)
	Shield.striker = self
	if arena_attack.is_valid():
		arena_attack.call(body, harm)
	elif body.has_method("take_damage") and not (body.has_method("holds_off") and body.holds_off(harm)):
		body.take_damage(harm)
	Shield.striker = null


# One at a time, never a machine, and not again right after they got away.
func _may_hold(body: Node3D) -> bool:
	if kind != Kind.WALKER or _hands() == 0 or variant == Variants.FRESH or _ambush_left > 0.0 or holds or body == null or body.has_method("take_bite") or body.get("health") != null and not body.has_method("gripped"):
		return false
	var other: Variant = body.get_meta(&"gripped_by") if body.has_meta(&"gripped_by") else null
	if is_instance_valid(other) and other != self and other.grips():
		return false
	return Time.get_ticks_msec() >= int(body.get_meta(&"gripped_again", 0))


## It has somebody.
func grips() -> bool:
	return not dead and (_grips if replica else is_instance_valid(_held))


## Whom it has, for the game that runs it.
func held() -> Node3D:
	return _held if is_instance_valid(_held) else null


## Another game says whom it has.
func show_held(body: Node3D) -> void:
	_grips_on = body


func _take_hold() -> void:
	_held = player
	_held.set_meta(&"gripped_by", self)
	_held_from = _held.global_position
	_grip = 1.0
	_bite_in = BITES_AFTER
	if _held.has_method("note_attacker"):
		_held.note_attacker(global_position)
	_show_hold()


## Its hands come off. `torn` is the way and the pace at which somebody got away from it.
func let_go(torn := Vector3.ZERO) -> void:
	if _held == null:
		return
	if is_instance_valid(_held):
		_held.set_meta(&"gripped_again", Time.get_ticks_msec() + GRABS_AGAIN)
	_held = null
	_hit_cd = maxf(_hit_cd, 0.9)
	humanoid.hold_at = Vector3.INF
	if torn != Vector3.ZERO and not _low():
		balance.push(torn)


# Every step with somebody in its hands. They pull, it hangs on and bites, until it is hit
# hard enough, they have pulled for long enough, or one of the two is down.
func _hang_on(delta: float) -> void:
	if not is_instance_valid(_held) or player == null or _is_down(_held) \
			or humanoid.felled or _hands() == 0 or panics() or _stunned > 0.0 or balance.strain() > SHAKEN_BY:
		let_go()
		return
	player = _held  # Whoever else comes near has to wait.
	if not _clear_reach():
		let_go()  # A door has shut between them.
		return
	var up := _movement_up()
	var gap := (_held.global_position - global_position).slide(up)
	var went := (_held.global_position - _held_from).slide(up).dot(gap.normalized())
	_held_from = _held.global_position
	_grip -= clampf(went, 0.0, 0.4) / maxf(PULLS_FREE, 0.05)
	if _grip <= 0.0 or gap.length() > HOLDS_TO or absf((_held.global_position - global_position).dot(up)) > HIT_HEIGHT:
		# It was leaning on them.
		var pace := clampf(went / maxf(delta, 0.001), 1.2, 4.0)
		let_go(gap.normalized() * pace * TORN_OFF * randf_range(0.8, 1.35))
		return
	_show_hold()
	_bite_in -= delta
	if _bite_in <= 0.0:
		_bite_in = BITES_EVERY
		humanoid.bite()
		WorldSfx.zombie_cue("zombie_lunge", humanoid.head_position())
		_land_on(_held, _harm())


static func _is_down(body: Node3D) -> bool:
	return body.get("health") != null and float(body.health) <= 0.0 or body.get_meta("downed", false) == true or body.has_method("is_down") and body.is_down()


# Where its hands are, in every game. Whoever plays here feels it when they are the one.
func _show_hold() -> void:
	if not grips():
		humanoid.hold_at = Vector3.INF
		return
	var body := _held if not replica else _grips_on if is_instance_valid(_grips_on) else null
	if body == null or global_position.distance_squared_to(body.global_position) > 4.0:
		humanoid.hold_at = Vector3.INF
		return
	humanoid.hold_at = body.global_position
	humanoid.hold_low = Variants.creeping(body)
	if body.has_method("gripped") and balance.strain() < SHAKEN_BY:
		body.gripped(self)


## The blow starts, here and on every other screen: the arm goes back, and it can be heard.
func swing_out() -> void:
	humanoid.attack()
	WorldSfx.zombie_cue("zombie_lunge", humanoid.head_position())
	_aggro_wait = maxf(_aggro_wait, 1.0)


## The fists of a slam reach the ground. Every game shows this for itself, and each one
## only ever moves its own player, so nothing about it has to be sent.
func _on_slam() -> void:
	if dead:
		return
	var up := _movement_up()
	var at: Vector3 = global_position - global_basis.z * 0.85 * BUILD[kind].x
	FX.slam(get_parent(), at + up * 0.03, SLAM_RADIUS)
	WorldSfx.play_3d("slam", at, 0.0, 48.0, 10.0)
	WorldSfx.play_3d("melee_swing_heavy", at, -8.0, 30.0, 8.0)
	var host := get_parent()
	var me: Variant = host.get("player") if host else null
	if not is_instance_valid(me) or not me is Node3D or not me.has_method("shove"):
		return
	var gap: Vector3 = me.global_position - at
	if absf(gap.dot(up)) > 1.4:
		return
	var near := 1.0 - gap.slide(up).length() / SLAM_RADIUS
	if near > 0.0 and _open_to(me):
		var out: Vector3 = (me.global_position - global_position).slide(up).normalized()
		me.shove((out * SLAM_SHOVE + up * 2.6) * lerpf(0.6, 1.0, near))


func _on_stomp() -> void:
	if not dead:
		FX.dust(get_parent(), global_position, 0.35)
		WorldSfx.play_3d("stomp", global_position, -4.0, 26.0, 7.0)


# Nothing solid stands between the slam and this body.
func _open_to(body: Node3D) -> bool:
	var up := _movement_up()
	var query := PhysicsRayQueryParameters3D.create(global_position + up * 0.9, body.global_position + up * 0.9, 1)
	query.exclude = [get_rid(), body.get_rid()] if body is CollisionObject3D else [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _clear_reach() -> bool:
	if arena_id < 0:
		return true
	var up := _movement_up() * (0.45 if _grabs_ankles() else 1.5)
	var query := PhysicsRayQueryParameters3D.create(global_position + up, player.global_position + up, 1)
	if player is CollisionObject3D:
		query.exclude = [player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## One that came for a base has made up its mind already.
func _goes_by_wits() -> bool:
	return wits != null and siege == null and _in_open_world()


func _update_mood() -> void:
	if player == null:
		_chasing = false
		return
	if _goes_by_wits():
		_chasing = wits.hunting()
		return
	if arena_speed > 0.0:
		_chasing = true
		return
	if is_called() and player == called_to:
		_chasing = true
		return
	# Someone lying low in a blacked-out base is that much harder to make out.
	var dist := global_position.distance_to(player.global_position) / float(player.get_meta(&"exposure", 1.0))
	if _chasing:
		_chasing = dist <= lose_range
	else:
		_chasing = dist <= (minf(sight_range() * BEAM_SIGHT, lose_range) if _beam_left > 0.0 else sight_range())


## How far off it notices someone in this weather. Fog and heavy rain take some of that.
func sight_range() -> float:
	return notice_range * WorldStimuli.sight * _snow_sight * nature.eyes


# Noises and lights from further away than it notices anyone. Only the open world has these:
# in zombie rounds everyone already comes straight at the players.
func _listen(delta: float) -> void:
	if not _in_open_world():
		return
	_beam_left = maxf(_beam_left - delta, 0.0)
	_lure_left = maxf(_lure_left - delta, 0.0)
	_listen_wait -= delta
	if _listen_wait <= 0.0:
		_listen_wait = LISTEN_EVERY * randf_range(0.9, 1.1)
		_follow_lure()
		_notice_beam()
	if _lure_left > 0.0:
		_chasing = false


func _follow_lure() -> void:
	if _bashing and _swing_in >= 0.0 and _lure_left > 0.0:
		return
	if is_called() and not _goes_by_wits() or _ambush_left > 0.0 or _swing_in >= 0.0:
		if not (_goes_by_wits() and wits.searching()):
			_lure_left = 0.0
		return
	# After someone close by, it only turns aside for what is made to lure it. A shot further
	# off still pulls one that has lost the person it was after, or never had them in reach.
	var least := 0
	if _chasing:
		least = WorldStimuli.PRIORITY[WorldStimuli.Kind.GUNSHOT] if player == null or global_position.distance_to(player.global_position) > PREY_NEAR else WorldStimuli.LURES
	var found := WorldStimuli.strongest(global_position, least, nature.ears * (Wits.FED_EARS if feeding else 1.0))
	if found == null:
		if _chasing:
			_lure_left = 0.0
		return
	if _chasing and _prefers_prey(found.goal):
		_lure_left = 0.0
		return
	if _goes_by_wits():
		if not wits.minds(found):
			return
		wits.heard(found)
	_lure = found.goal
	_lure_left = LURE_KEEP


# Whether whoever it is after is a better catch than a lure over there.
func _prefers_prey(lure: Vector3) -> bool:
	var gap := global_position.distance_to(player.global_position)
	if player.global_position.distance_to(lure) < 5.0:
		return true
	return (gap < PREY_NEAR or gap <= global_position.distance_to(lure)) and _open_to(player)


# Caught in a flashlight or in headlights, it sees who holds them from further off, and goes to
# look at the lamp when nobody is close enough even then.
func _notice_beam() -> void:
	var beam := _beam_here()
	if beam == null:
		return
	_beam_left = BEAM_HOLD
	if not _chasing and _lure_left <= 0.0:
		_update_mood()
		if not _chasing:
			_lure = beam.origin
			_lure_left = LURE_KEEP


# The lamp that shines on it from no further than this, with nothing in between.
func _beam_here(most := INF) -> WorldStimuli.Beam:
	var spot := aim_center()
	var beam := WorldStimuli.beam_on(spot)
	if beam == null or beam.origin.distance_to(spot) > most:
		return null
	var query := PhysicsRayQueryParameters3D.create(beam.origin, spot, 1, beam.exclude)
	return beam if get_world_3d().direct_space_state.intersect_ray(query).is_empty() else null


## Shot from afar: go after whoever did it.
func provoke(by: Node3D) -> void:
	player = by
	wake(by)
	if not dead and _goes_by_wits():
		if not _chasing:
			_play_aggro()
		wits.told(by)
		_chasing = true
		_listen_wait = PROVOKED_FOR
	elif not dead and global_position.distance_to(by.global_position) <= lose_range:
		if not _chasing:
			_play_aggro()
		_chasing = true
		_lure_left = 0.0
		_listen_wait = PROVOKED_FOR


func _tick_voice(delta: float, pace: float) -> void:
	_groan_wait = maxf(_groan_wait - delta, 0.0)
	_aggro_wait = maxf(_aggro_wait - delta, 0.0)
	if _chasing and not _was_chasing and arena_speed <= 0.0 and variant != Variants.FLANKER and variant != Variants.HOWLER:
		_play_aggro()
	_was_chasing = _chasing
	if not (dead or asleep or WorldSfx.silent):
		_tick_moves(delta, pace)
	if dead or _groan_wait > 0.0 or _plays_dead:
		return
	if feeding:
		_groan_wait = randf_range(1.2, 2.6)
		WorldSfx.zombie_cue("zombie_eat", global_position + _movement_up() * 0.45)
		if humanoid.bent_low():
			_spills()
		return
	_spilled = false
	if asleep or pace < 0.2:
		# Standing about or lying in wait, it still breathes. A flanker holds its breath.
		_groan_wait = randf_range(2.6, 5.4)
		if variant == Variants.BLOATER:
			WorldSfx.zombie_cue("zombie_idle", global_position + _movement_up() * 1.2)
			_groan_wait = randf_range(1.4, 2.6)
		elif variant != Variants.FLANKER:
			WorldSfx.zombie_cue("zombie_sleep" if asleep else "zombie_idle", global_position + _movement_up() * (0.4 if asleep else 1.35))
		return
	if variant == Variants.FLANKER or variant == Variants.CRAWLER and randf() < 0.6:
		# These are heard late.
		_groan_wait = randf_range(9.0, 16.0) if variant == Variants.FLANKER else 4.0
		return
	if variant == Variants.BLOATER:
		_groan_wait = randf_range(1.6, 3.0)
		WorldSfx.zombie_cue("zombie_idle", global_position + _movement_up() * 1.25)
		return
	if WorldSfx.zombie_groan(global_position + _movement_up() * 1.35):
		_groan_wait = randf_range(3.4, 7.2) if _chasing else randf_range(4.6, 9.0)
	else:
		_groan_wait = randf_range(0.35, 0.9)


# What a variant gives away as it moves, in step with the body that is drawn. It only goes by
# what every game knows, so a guest hears the same as whoever runs the zombies.
func _tick_moves(delta: float, pace: float) -> void:
	var beat := int(humanoid._crawl_phase / PI) if crawling else int(humanoid._gait * 2.0)
	var landed := beat != _beat
	_beat = beat
	if crawling:
		if landed and pace > 0.2:
			WorldSfx.zombie_cue("crawler_drag", global_position)
		return
	if variant == Variants.FLANKER:
		if landed and pace > WANDER_SPEED * 1.4:
			WorldSfx.zombie_cue("flanker_rustle", global_position)
		return
	if variant != Variants.FRESH:
		if landed and pace > 0.2 and kind != Kind.BRUTE and kind != Kind.BOSS:  # Those two stomp.
			WorldSfx.zombie_step(global_position, true)
			if variant == Variants.ARMORED and humanoid.gear != null and humanoid.gear.outfit == Gear.Outfit.RIOT:
				WorldSfx.zombie_cue("zombie_scrape", global_position)
		return
	var winded := _winded_left > 0.0
	if winded and not _was_winded:
		WorldSfx.zombie_cue("fresh_gasp", humanoid.head_position())
	_was_winded = winded
	if pace < CHASE_SPEED:
		return
	if landed:
		WorldSfx.zombie_step(global_position, false)
	_breath_wait -= delta
	if _breath_wait <= 0.0 and WorldSfx.zombie_cue("fresh_breath", humanoid.head_position()):
		_breath_wait = randf_range(0.80, 0.98)


func _play_aggro() -> void:
	if dead or _aggro_wait > 0.0:
		return
	_aggro_wait = 1.6
	WorldSfx.zombie_aggro(global_position + _movement_up() * 1.4)


func _pick_wander() -> void:
	var up := _movement_up()
	if _goes_by_wits():
		var back := wits.stroll()
		if back != Vector3.ZERO:
			_wander_dir = back.rotated(up, randf_range(-0.3, 0.3))
			_wander_t = randf_range(0.8, 1.4)
			wits.strolled(_wander_t)
			return
	if _goes_by_wits() and not wits.marches() and randf() < nature.rests:
		# Nothing draws it anywhere, so it stands there.
		_wander_dir = Vector3.ZERO
		_wander_t = randf_range(2.5, 9.0)
		return
	var raw := Vector3(randf() * 2.0 - 1.0, randf() * 2.0 - 1.0, randf() * 2.0 - 1.0)
	_wander_dir = raw - up * raw.dot(up)
	if _wander_dir.length() < 0.001:
		_wander_dir = up.cross(Vector3.RIGHT)
	_wander_dir = _wander_dir.normalized()
	if _goes_by_wits():
		_wander_dir = (_wander_dir + wits.company().slide(up) * nature.follows * 1.6).normalized()
	if home_range > 0.0 and global_position.distance_to(home) > home_range:
		# Roughly homewards, so nobody walks into the same obstacle forever.
		_wander_dir = (home - global_position).slide(up).normalized().rotated(up, randf_range(-1.4, 1.4))
	_wander_t = 1.6 + randf() * 2.2
