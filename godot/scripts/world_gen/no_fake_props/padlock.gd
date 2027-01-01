extends MeshInstance3D
## A padlock on a locker, and the work of getting it off. One locker in four has one, the same ones
## in every game, and there is something better behind it. Anybody can force it with a few loud
## seconds of the key. With Lock Picks it takes one, and nobody hears.

const FX := preload("res://scripts/combat_fx.gd")
const Kit := preload("res://scripts/map_kit.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Worth := preload("res://scripts/world_gen/place_worth.gd")
const LootCrates := preload("res://scripts/world_gen/world_loot_crates.gd")

const ONE_IN := 4
const KATANA_IN := 20  # Behind one in so many of them hangs a katana.
const FORCED := 3.5  # Seconds.
const PICKED := 1.0
const KNOCK_EVERY := 0.8
const HEARD := 24.0  # Metres, by the infected.
const SEEN_FROM := 45.0

static var _shape: Mesh
## Opens what it hangs on, as if it had been forced.
var opens := Callable()


static func falls_on(key: int) -> bool:
	return hash(key) % ONE_IN == 0


func _init() -> void:
	name = "Padlock"
	if _shape == null:
		_shape = _draw()
	mesh = _shape
	material_override = WorldStyle.loose(0.4, 0.35)
	visibility_range_end = SEEN_FROM
	add_to_group(&"padlocks")


## One blow of a sledgehammer.
func smash() -> bool:
	if not visible or not opens.is_valid():
		return false
	var at := global_position
	preload("res://scripts/melee_sounds.gd").play("smash_metal", at)
	FX.armor_spark(get_tree().current_scene, at, global_basis.z)
	WorldStimuli.crash(at, HEARD, self)
	opens.call()
	return true


static func _draw() -> Mesh:
	const STEEL := Color("A9B2BB")
	const BRASS := Color("B98A3E")
	var kit := Kit.new()
	kit.ground_shade = false
	# The hasp over the edge of the door, the shackle through it, and the body with its keyhole.
	kit.box(Vector3(0.03, 0, 0), Vector3(0.13, 0.05, 0.012), STEEL.darkened(0.25), Basis.IDENTITY, 0.004)
	for x: float in [-0.022, 0.082]:
		kit.tube(Vector3(x, 0, 0.004), Vector3(x, 0, 0.012), 0.008, STEEL, 8)
	for side: float in [-1.0, 1.0]:
		kit.tube(Vector3(side * 0.021, -0.062, 0.026), Vector3(side * 0.021, -0.012, 0.026), 0.0065, STEEL, 8)
	for k in 6:
		var from := PI * k / 6.0
		var to := PI * (k + 1) / 6.0
		kit.tube(Vector3(cos(from) * 0.021, -0.012 + sin(from) * 0.021, 0.026), Vector3(cos(to) * 0.021, -0.012 + sin(to) * 0.021, 0.026), 0.0065, STEEL, 8)
	kit.box(Vector3(0, -0.09, 0.026), Vector3(0.072, 0.062, 0.03), BRASS, Basis.IDENTITY, 0.008)
	for y: float in [-0.076, -0.09, -0.104]:
		kit.box(Vector3(0, y, 0.026), Vector3(0.074, 0.003, 0.032), BRASS.darkened(0.3), Basis.IDENTITY, 0.0)
	kit.tube(Vector3(0, -0.09, 0.04), Vector3(0, -0.09, 0.043), 0.009, STEEL.darkened(0.3), 10)
	kit.box(Vector3(0, -0.09, 0.0435), Vector3(0.003, 0.012, 0.002), Color("23262D"), Basis.IDENTITY, 0.0)
	var holder := Node3D.new()
	var made: Mesh = kit.commit(holder, null)["main"].mesh
	holder.free()
	return made


## What is behind it, besides what any locker holds: a gun that is at least Rare, and a bundle.
static func extra(player: Node, dice: RandomNumberGenerator, at: Vector3, night: bool) -> Array[Array]:
	var guns := LootCrates.GUNS.filter(func(gun: String) -> bool: return gun != player.weapon)
	if dice.randi() % KATANA_IN == 0:
		return [["gun", 1, "katana", Rarity.Tier.RARE], ["bundle", 1]]
	return [["gun", 1, guns[dice.randi() % guns.size()], maxi(Rarity.Tier.RARE, Worth.tier("poi_crate", dice, at, night))], ["bundle", 1]]


## The key on a locked door. One of these for whoever looks after some.
class Work:
	extends RefCounted

	var _on: Node3D
	var _done := -1.0
	var _knock := 0.0

	func stop() -> void:
		_on = null
		_done = -1.0

	## Every frame while it is under the crosshair. True once it is off. `play` sounds a cue at a place.
	func tick(hud: Node, key: String, pressed: bool, box: Node3D, delta: float, play: Callable) -> bool:
		var quiet := SkillTrees.modifier("lock_picks_bonus") > 0.5
		if box != _on:
			_on = box
			_done = -1.0
		hud.offer(key, "Hold to Pick the Lock" if quiet else "Hold to Force the Lock", hud.GOLD, "Padlocked %s" % box.title() if quiet else "Padlocked %s. It is loud" % box.title())
		if pressed:
			_done = 0.0
			_knock = 0.0
		elif _done >= 0.0 and not Input.is_action_pressed("interact"):
			_done = -1.0
		if _done < 0.0:
			hud.progress(-1.0)
			return false
		_done += delta
		_knock -= delta
		var at: Vector3 = box.lock.global_position
		if _knock <= 0.0:
			_knock = KNOCK_EVERY * (0.4 if quiet else 1.0)
			play.call("switch" if quiet else "knock", at)
			if not quiet:
				WorldStimuli.crash(at, HEARD, box)
		var whole := PICKED if quiet else FORCED
		hud.progress(_done / whole)
		if _done < whole:
			return false
		stop()
		play.call("switch" if quiet else "door_bash", at)
		return true
