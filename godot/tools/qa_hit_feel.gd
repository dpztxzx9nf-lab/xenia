extends Node3D
## Hit-confirm classification, surface-pooled impacts, and melee hit-stop safety.
## godot --headless --path godot res://tools/qa_hit_feel.tscn -- --no-signin

const HitFeedback := preload("res://scripts/hit_feedback.gd")
const Surface := preload("res://scripts/surface_kind.gd")
const FX := preload("res://scripts/combat_fx.gd")
const Pool := preload("res://scripts/combat_vfx_pool.gd")
const Melee := preload("res://scripts/melee.gd")
const Brawl := preload("res://scripts/melee_combat.gd")
const Reticle := preload("res://scripts/dynamic_reticle.gd")
const ViewPunch := preload("res://scripts/view_punch.gd")
const Zombie := preload("res://scripts/zombie.gd")
const ShotSkin := preload("res://scripts/zombie_shot_surface.gd")
const Kind := FX.Kind

var player: CharacterBody3D
var pool: Node3D
var brawl: Node
var bad := 0
var _base := Vector3.UP * Boot.PLANET_RADIUS


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	bad += int(not good)


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _ready() -> void:
	player = load("res://scenes/player.tscn").instantiate()
	player.position = _base + Vector3(0, 0.05, 0)
	add_child(player)
	var camera := Camera3D.new()
	camera.current = true
	add_child(camera)
	await ticks(8)
	pool = FX.Pool.of(self)
	await ticks(2)
	_confirms()
	_surfaces()
	await _pool_route()
	await _melee_stop()
	_reticle()
	print("QA hit feel: ", "PASS" if bad == 0 else "%d FAILED" % bad)
	get_tree().quit(int(bad > 0))


func _confirms() -> void:
	ok("a body hit classifies as body", HitFeedback.classify(Zombie.Zone.BODY, false, false) == HitFeedback.Kind.BODY)
	ok("gear that holds classifies as armor", HitFeedback.classify(Zombie.Zone.VEST, true, false) == HitFeedback.Kind.ARMOR)
	ok("a headshot classifies as head", HitFeedback.classify(Zombie.Zone.HEAD, false, false) == HitFeedback.Kind.HEAD)
	ok("a kill classifies as kill even on a headshot", HitFeedback.classify(Zombie.Zone.HEAD, false, true) == HitFeedback.Kind.KILL)
	ok("each kind has its own cue", HitFeedback.cue_of(HitFeedback.Kind.BODY) == "hit" \
			and HitFeedback.cue_of(HitFeedback.Kind.HEAD) == "headshot" \
			and HitFeedback.cue_of(HitFeedback.Kind.ARMOR) == "armor" \
			and HitFeedback.cue_of(HitFeedback.Kind.KILL) == "kill")
	var body: AudioStreamWAV = HitFeedback.confirm_clip(HitFeedback.Kind.BODY)
	var head: AudioStreamWAV = HitFeedback.confirm_clip(HitFeedback.Kind.HEAD)
	var armor: AudioStreamWAV = HitFeedback.confirm_clip(HitFeedback.Kind.ARMOR)
	var kill: AudioStreamWAV = HitFeedback.confirm_clip(HitFeedback.Kind.KILL)
	ok("confirm clips are distinct streams", body.data != head.data and head.data != armor.data and armor.data != kill.data and body.data != kill.data)
	ok("a kill confirm lasts longer than a body tick", kill.get_length() > body.get_length() * 1.8, [body.get_length(), kill.get_length()])
	ok("head and kill pops are stronger than a body pop", HitFeedback.pop_of(HitFeedback.Kind.HEAD) > HitFeedback.pop_of(HitFeedback.Kind.BODY) \
			and HitFeedback.pop_of(HitFeedback.Kind.KILL) > HitFeedback.pop_of(HitFeedback.Kind.HEAD))
	ok("a posed zombie mesh reports flesh", ShotSkin.SURFACE == "flesh" and Surface.family(ShotSkin.SURFACE) == "flesh")


func _surfaces() -> void:
	ok("metal, wood, concrete and flesh keep their families", Surface.family("metal") == "metal" \
			and Surface.family("wood") == "wood" and Surface.family("concrete") == "concrete" \
			and Surface.family("flesh") == "flesh")
	ok("stone reads as concrete", Surface.family("concrete") == "concrete" and Surface._word("granite_stone") == "concrete")
	ok("grass shares the dirt family", Surface.family("grass") == "dirt")
	var metal: AudioStreamWAV = Surface.impact_clip("metal")
	var wood: AudioStreamWAV = Surface.impact_clip("wood")
	var stone: AudioStreamWAV = Surface.impact_clip("concrete")
	var flesh: AudioStreamWAV = Surface.impact_clip("flesh")
	ok("surface impact clips are distinct", metal.data != wood.data and wood.data != stone.data and stone.data != flesh.data)
	ok("metal rings longer than a dirt thud", metal.get_length() > Surface.impact_clip("dirt").get_length())


func _pool_route() -> void:
	var before_nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var at := _base + Vector3(1.5, 1.2, -3.0)
	var spark0: int = pool.thrown[Kind.SPARK]
	var chip0: int = pool.thrown[Kind.CHIP]
	var puff0: int = pool.thrown[Kind.PUFF]
	FX.burst(self, at, Vector3.BACK, "metal")
	ok("metal routes sparks through the pool", FX.last_impact_family == "metal" and pool.thrown[Kind.SPARK] > spark0 \
			and int(pool.routed["metal"]) >= 1, [FX.last_impact_family, pool.thrown[Kind.SPARK] - spark0])
	FX.burst(self, at, Vector3.BACK, "wood")
	ok("wood routes splinter chips through the pool", FX.last_impact_family == "wood" and pool.thrown[Kind.CHIP] > chip0 \
			and int(pool.routed["wood"]) >= 1)
	var chips_after_wood: int = pool.thrown[Kind.CHIP]
	FX.burst(self, at, Vector3.BACK, "concrete")
	ok("concrete routes dust puffs and chips", FX.last_impact_family == "concrete" and pool.thrown[Kind.PUFF] > puff0 \
			and pool.thrown[Kind.CHIP] > chips_after_wood and int(pool.routed["concrete"]) >= 1)
	var flesh_chips: int = pool.thrown[Kind.CHIP]
	FX.burst(self, at, Vector3.BACK, "flesh")
	ok("flesh routes grounded blood chips", FX.last_impact_family == "flesh" and pool.thrown[Kind.CHIP] > flesh_chips \
			and int(pool.routed["flesh"]) >= 1)
	for i in 80:
		for surface: String in Surface.KINDS:
			FX.burst(self, at, Vector3.BACK, surface)
	var after_nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	ok("hundreds of surface bursts add no nodes", after_nodes == before_nodes, "%d then %d" % [before_nodes, after_nodes])
	ok("the pools keep their size", pool.rooms_hold())
	await ticks(110)
	ok("the pool sleeps when nothing is flying", not pool.is_processing() and pool._now == 0.0)


func _melee_stop() -> void:
	brawl = Brawl.new()
	brawl.setup(player)
	add_child(brawl)
	player.brawl = brawl
	player._how = Melee.How.SWING
	var light: float = brawl.hitstop(0.040)
	ok("a light swing still holds 30 to 50 ms", light >= 0.030 and light <= 0.050, light)
	player._how = Melee.How.SMASH
	var heavy: float = brawl.hitstop(0.080)
	ok("a heavy connect holds 25 to 45 ms", heavy >= 0.025 and heavy <= 0.0451, heavy)
	ok("hit-stop never scales the clock or pauses the tree", brawl.hitstop_safe and is_equal_approx(Engine.time_scale, 1.0) and not get_tree().paused)
	player._how = Melee.How.KICK
	var kick: float = brawl.hitstop(0.010)
	ok("a short request still lands inside the heavy window", kick >= 0.025 and kick <= 0.0451, kick)
	var punch := ViewPunch.new()
	punch.strike_impact(1.0)
	punch.advance(0.02)
	ok("the impact punch moves the view without a sideways jump", punch.fov(80.0) > 0.05 and punch.back() > 0.0, [punch.fov(80.0), punch.back()])
	player._how = Melee.How.SWING
	await ticks(2)


func _reticle() -> void:
	var cross: Control = Reticle.new()
	cross.player = player
	add_child(cross)
	Settings._current["reduced_flashes"] = false
	player.hit_marker = 0.12
	player.hit_kind = HitFeedback.Kind.HEAD
	player.hit_marker_tint = HitFeedback.TINTS[HitFeedback.Kind.HEAD]
	ok("a live hit tints the reticle from the player's mark", cross.showing_hit())
	cross._process(0.016)
	ok("the confirm pop starts on that hit", cross.hit_pop() > 0.5, cross.hit_pop())
	Settings._current["reduced_flashes"] = true
	ok("reduced flashes keep the reticle quiet", not cross.showing_hit())
	Settings._current["reduced_flashes"] = false
	player.hit_marker = 0.0
	cross.free()
