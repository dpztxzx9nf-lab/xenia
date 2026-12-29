extends Node3D
## The loot crates of the open world and what comes out of them.
##
## Each player's own game keeps its own crates, as it keeps that player's health and ammo:
## nobody can empty a place before a friend gets there, and nothing more is sent. A dedicated
## server keeps everyone's health itself and does not know of these crates, so there
## `own_health` is off: med cases stay away and the others hold only weapons and ammo.
##
## This node lies over the zone, so a place in here is a place in world metres.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Spots := preload("res://scripts/world_gen/loot_spots.gd")
const Meshes := preload("res://scripts/world_gen/loot_crate_mesh.gd")
const Crate := preload("res://scripts/world_gen/loot_crate.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Sounds := preload("res://scripts/world_gen/loot_sounds.gd")
const Worth := preload("res://scripts/world_gen/place_worth.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const PublicWorldEvents := preload("res://scripts/world_gen/public_world_events.gd")

const UNSEEN := 60.0  # Metres. Nobody watches a crate fill up again.
const RESPAWN_SECONDS := 90.0
const OPEN_REACH := 2.3
const TAKE_REACH := 1.05
const SWAP_REACH := 1.7
const SETTLE_RANGE := 220.0
const SETTLE_EVERY := 0.1
const HEAL := 35.0
const PLATE := 50.0
const LIGHT_ENERGY := 2.2
const GUNS: Array[String] = [
	"m4", "ak", "scar", "rattler", "mpx", "uzi", "glock", "deagle", "revolver", "mossberg",
	"mac1014", "sawed_off", "svch", "bolt", "cal50", "lmg_tan", "crossbow", "rpg",
]

## Seconds from opening a crate until it is shut and full again.
@export_range(1.0, 600.0) var respawn_seconds := RESPAWN_SECONDS

var unseen := UNSEEN

var crates: Array[Crate] = []
## Weapons and gear left on the ground away from a crate: wreck finds and supply-drop guns.
var loose: Array[Pickup] = []
var hud: LootHud
var own_health := true
## Its own dice, so a check can ask for the same loot twice.
var dice := RandomNumberGenerator.new()
## Separate from crate contents, so rarity rolls do not change what a crate holds.
var rarity_dice := RandomNumberGenerator.new()
## Pads that currently hold a zombie hotspot, so those crates roll the hotter table.
var hot_pads: Array[StringName] = []

var _zone: Node3D
var _player: CharacterBody3D
var _settle_wait := 0.0
var _solid_since: Dictionary[Crate, int] = {}
var _light: OmniLight3D
var _light_fade: Tween
var _voices: Array[AudioStreamPlayer3D] = []
var _next_voice := 0


func setup(zone: Node3D, player: CharacterBody3D, keeps_health := true) -> void:
	name = "LootCrates"
	_zone = zone
	_player = player
	own_health = keeps_health
	dice.randomize()
	rarity_dice.randomize()


func _ready() -> void:
	global_transform = _zone.global_transform
	hud = LootHud.new()
	add_child(hud)
	for row in Spots.SPOTS:
		if row[1] == Meshes.Kind.MED and not own_health:
			continue
		var pad: Dictionary = _zone.field.poi(row[0])
		var at := Vector3(pad["x"] + row[2], pad["height"] + row[3], pad["z"] + row[4])
		if is_nan(row[3]):
			at.y = Places.height_at(at.x, at.z)
		var crate := Crate.new()
		crate.setup(row[1], row[0], at, deg_to_rad(row[5]))
		add_child(crate)
		crates.append(crate)
	# One light between them: it goes to whichever was opened last.
	_light = OmniLight3D.new()
	_light.omni_range = 3.2
	_light.light_energy = 0.0
	_light.visible = false
	add_child(_light)
	if not WorldSfx.silent:
		for cue: String in Sounds.CUES:
			Sounds.cue(cue)
		for i in 4:
			var voice := AudioStreamPlayer3D.new()
			voice.bus = WorldSfx.effects_bus()
			voice.max_distance = 34.0
			voice.unit_size = 7.0
			add_child(voice)
			_voices.append(voice)
	_warm_up()


## Draw every coat once, a few millimetres wide, so the first crate opened is not the one
## that waits for its shaders.
func _warm_up() -> void:
	var speck := QuadMesh.new()
	speck.size = Vector2(0.004, 0.004)
	for coat: Material in [Meshes.paint(), Pickup.paint_of(Pickup.Kind.AMMO), Pickup.ring_of(Pickup.TINTS[0]), preload("res://scripts/map_kit.gd").glowing()]:
		var shown := MeshInstance3D.new()
		shown.mesh = speck
		shown.material_override = coat
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shown.position = Places.camp() + Vector3.DOWN * 3.0
		shown.custom_aabb = AABB(Vector3(-40, -20, -40), Vector3(80, 60, 80))
		add_child(shown)


func _process(delta: float) -> void:
	for crate in crates:
		if crate.is_open:
			crate.left -= delta
			if crate.left <= 0.0 and crate.global_position.distance_to(_player.global_position) > unseen:
				_play("close", crate.mouth())
				crate.shut()


func _physics_process(delta: float) -> void:
	_settle_wait -= delta
	if _settle_wait <= 0.0:
		_settle_wait = SETTLE_EVERY
		_settle()


# Standing on the ground

## A crate is set down once the floor meant for it is there: the first time anyone is near.
func _settle() -> void:
	var here := to_local(_player.global_position)
	for crate in crates:
		if crate.grounded or here.distance_to(crate.spot) > SETTLE_RANGE:
			continue
		if not _zone.is_solid(crate.spot.x, crate.spot.z):
			_solid_since.erase(crate)
			continue
		# The bodies of a place answer a ray only from the next step on.
		_solid_since[crate] = _solid_since.get(crate, 0) + 1
		if _solid_since[crate] < 2:
			continue
		var hit := _floor_under(crate.spot, 1.4, 6.0)
		if not hit.is_empty():
			crate.ground(to_local(hit["position"]), hit["normal"])
			_solid_since.erase(crate)


## The fixed floor below a place in here. People, zombies and vehicles do not count.
func _floor_under(spot: Vector3, above: float, below: float) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(to_global(spot + Vector3.UP * above), to_global(spot + Vector3.DOWN * below), 1)
	var skip: Array[RID] = []
	for attempt in 6:
		ray.exclude = skip
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or hit["collider"] is StaticBody3D:
			return hit
		skip.append(hit["rid"])
	return {}


# What a player does

## Every frame. `free` says that nothing else wants the key just now.
func tick(free: bool, key: String, pressed: bool) -> void:
	if not free:
		hud.offer("", "")
		return
	_collect()
	var gun := _weapon_near()
	if gun:
		hud.offer_gun(key, gun.pickup_card(), gun.tint(), _against_own(gun), gun.weapon, gun.rarity)
		if pressed:
			take(gun)
		return
	var crate := _crate_near()
	if crate == null:
		hud.offer("", "")
		return
	hud.offer(key, "Open " + crate.title())
	if pressed:
		open(crate)
		hud.offer("", "")


## What a gun on the ground is good for, next to the same one in the player's hands.
func _against_own(gun: Pickup) -> String:
	if gun.weapon not in _player.owned_weapons or Weapons.is_melee(gun.weapon):
		return Rarity.highlights(gun.rarity)
	var own: int = _player.loot_rarity_of(gun.weapon)
	if gun.rarity > own:
		return "Better than your %s one   %s" % [Rarity.tier_name(own).capitalize(), Rarity.highlights(gun.rarity)]
	return "You carry %s: takes only the rounds" % ("one as good" if gun.rarity == own else "a better one")


func offered() -> String:
	return hud.offered() if hud else ""


func _crate_near() -> Crate:
	var here := to_local(_player.global_position)
	var best: Crate = null
	var best_gap := OPEN_REACH
	for crate in crates:
		if not crate.grounded or crate.is_open or absf(crate.position.y - here.y) > 1.3:
			continue
		var gap := Vector2(crate.position.x - here.x, crate.position.z - here.z).length()
		if gap < best_gap and _in_sight(crate):
			best_gap = gap
			best = crate
	return best


## Not through a wall or a counter.
func _in_sight(crate: Crate) -> bool:
	var eye := _player.global_position + Vector3.UP * 1.5
	return _clear(eye, to_global(crate.mouth()), [_player.get_rid(), crate.body.get_rid()])


func _clear(from: Vector3, to: Vector3, skip: Array[RID]) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from, to, 1)
	ray.exclude = skip
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or hit["collider"] is not StaticBody3D


func _gap_to(pickup: Pickup) -> float:
	var gap := to_local(_player.global_position) - pickup.position
	return Vector2(gap.x, gap.z).length() if gap.y > -2.0 and gap.y < 0.8 else INF


func _weapon_near() -> Pickup:
	var best: Pickup = null
	var best_gap := SWAP_REACH
	for pickup in _all_pickups():
		if pickup.kind == Pickup.Kind.WEAPON and pickup.is_ready() and _gap_to(pickup) < best_gap:
			best_gap = _gap_to(pickup)
			best = pickup
	return best


## Everything but a swap is taken by walking up to it. Empty hands take a weapon that way too.
func _collect() -> void:
	for pickup in _all_pickups():
		if not pickup.is_ready():
			continue
		if _gap_to(pickup) > TAKE_REACH:
			pickup.refused = false
		elif pickup.kind != Pickup.Kind.WEAPON or _player.weapon == "":
			take(pickup)


func _all_pickups() -> Array[Pickup]:
	var found: Array[Pickup] = []
	for crate in crates:
		for pickup in crate.pickups:
			if is_instance_valid(pickup):
				found.append(pickup)
	for pickup in loose:
		if is_instance_valid(pickup):
			found.append(pickup)
	return found


# Opening

func open(crate: Crate) -> void:
	if crate.is_open or not crate.grounded:
		return
	crate.open(respawn_seconds)
	if _player and _player.has_method("act"):
		_player.act("loot")
	_play("open", crate.mouth())
	_shine(crate)
	var loot := roll(crate.kind, crate.pad, to_local(crate.global_position))
	for i in loot.size():
		_pop(crate, loot[i], i, loot.size())


## What is in a crate this time: one or two of [pickup kind, weapon or "", rarity].
func roll(kind: Meshes.Kind, pad: StringName = &"", at := Vector3.ZERO) -> Array[Array]:
	var ammo := [Pickup.Kind.AMMO, ""]
	var armor := [Pickup.Kind.ARMOR, ""] if own_health else ammo
	var found: Array[Array] = []
	match kind:
		Meshes.Kind.SUPPLY:
			found.append([Pickup.Kind.WEAPON, _pick_gun()])
			found.append(armor if dice.randf() < 0.6 else ammo)
		Meshes.Kind.MED:
			found.append([Pickup.Kind.MEDKIT, ""])
			if dice.randf() < 0.4:
				found.append(armor)
		Meshes.Kind.AMMO:
			found.append(ammo)
			if dice.randf() < 0.35:
				found.append([Pickup.Kind.WEAPON, _pick_gun()])
	for row in found:
		if int(row[0]) == Pickup.Kind.WEAPON:
			row.append(_roll_tier(at, pad))
	return found


func night_now() -> bool:
	return _zone != null and _zone.get("atmosphere") != null and _zone.atmosphere.is_night()


func _roll_tier(at: Vector3, pad: StringName) -> int:
	var source := "hotspot" if pad != &"" and pad in hot_pads else "poi_crate"
	return Worth.tier(source, rarity_dice, at, night_now())


## Any firearm on the roster but the one in hand.
func _pick_gun() -> String:
	var choices := GUNS.filter(func(gun: String) -> bool: return gun != _player.weapon)
	var bonus := PublicWorldEvents.get_night_loot_bonus()
	if bonus > 1.0 and dice.randf() < 0.28 * (bonus - 1.0):
		var rare := choices.filter(func(gun: String) -> bool: return gun in Pickup.RARE or gun in Pickup.HEAVY)
		if not rare.is_empty():
			return rare[dice.randi() % rare.size()]
	return choices[dice.randi() % choices.size()]


func _pop(crate: Crate, what: Array, index: int, count: int) -> void:
	var side := 0.0 if count == 1 else (index * 2.0 - 1.0)
	var from := crate.mouth()
	# In front of the crate, one to each side; over it where a wall or a drop is in the way.
	var to := crate.transform * Vector3(side * 0.62, Pickup.HOVER, 0.72)
	var drop := Pickup.HOVER
	var under := _floor_under(to, 0.0, Pickup.HOVER + 0.5)
	if not under.is_empty() and under["collider"] != crate.body and _clear(to_global(from + Vector3.UP * 0.4), to_global(to), [crate.body.get_rid()]):
		drop = to.y - to_local(under["position"]).y
	else:
		to = crate.transform * Vector3(side * 0.36, Meshes.SIZES[crate.kind].y + 0.62, 0.1)
		drop = 0.42
	var pickup := Pickup.new()
	add_child(pickup)
	var tier := int(what[2]) if what.size() > 2 else -1
	pickup.setup(what[0], what[1], from, to, drop, crate.yaw, tier)
	crate.pickups.append(pickup)


## A gun left on the ground, with its rarity beam. Used by wrecks and supply drops.
func drop_weapon(at: Vector3, gun: String, tier: int) -> Pickup:
	var pickup := Pickup.new()
	add_child(pickup)
	var hover := at + Vector3.UP * Pickup.HOVER
	pickup.setup(Pickup.Kind.WEAPON, gun, hover, hover, Pickup.HOVER, 0.0, tier)
	loose.append(pickup)
	return pickup


func drop_supply_weapon(at: Vector3) -> Pickup:
	var gun: String = GUNS[rarity_dice.randi() % GUNS.size()]
	return drop_weapon(at, gun, Rarity.roll("supply_drop", rarity_dice, night_now()))


func _shine(crate: Crate) -> void:
	_light.position = crate.mouth() + Vector3.UP * 0.25
	_light.light_color = Meshes.GLOWS[crate.kind]
	_light.visible = true
	if _light_fade:
		_light_fade.kill()
	_light_fade = create_tween()
	if not HUD_PREFS.reduced_flashes():
		_light_fade.tween_property(_light, "light_energy", LIGHT_ENERGY, 0.25)
	_light_fade.tween_property(_light, "light_energy", LIGHT_ENERGY * 0.4, 1.2)
	_light_fade.tween_interval(6.0)
	_light_fade.tween_property(_light, "light_energy", 0.0, 1.5)
	_light_fade.tween_callback(_light.hide)


# Taking

## Give the player what this is. False if they have no use for it, and then it stays.
func take(pickup: Pickup) -> bool:
	var said := ""
	match pickup.kind:
		Pickup.Kind.WEAPON:
			var worse: bool = pickup.weapon in _player.owned_weapons and not Weapons.is_melee(pickup.weapon) and _player.loot_rarity_of(pickup.weapon) >= pickup.rarity
			_player.take_weapon(pickup.weapon, pickup.rarity)
			said = "Kept your own %s, and loaded it" % Weapons.spec(pickup.weapon)["label"] if worse \
					else "Equipped %s [%s]" % [Weapons.spec(pickup.weapon)["label"], pickup.rarity_name()]
		Pickup.Kind.AMMO:
			var got: Dictionary = _player.add_ammo()
			if got["amount"] > 0:
				said = "+%d %s" % [got["amount"], ammo_name(got["weapon"])]
		Pickup.Kind.ARMOR:
			var plate: float = _player.add_armor(PLATE)
			if plate > 0.0:
				said = "+%d Armor Plate" % ceili(plate)
		Pickup.Kind.MEDKIT:
			var healed: float = _player.heal(HEAL)
			if healed > 0.0:
				said = "+%d Medkit" % ceili(healed)
				if _player.has_method("act"):
					_player.act("wrap")
	if said == "":
		if not pickup.refused:
			pickup.refused = true
			hud.toast(["", "Ammo already full", "Armor already full", "Health already full"][pickup.kind], Color("9AA7B8"))
		return false
	hud.toast(said, pickup.tint())
	put_away(pickup)
	return true


## A medkit or a plate within reach that the player has no use for just now, or null.
func spare_near() -> Pickup:
	for pickup in _all_pickups():
		if pickup.refused and pickup.kind in [Pickup.Kind.MEDKIT, Pickup.Kind.ARMOR] and pickup.is_ready() and _gap_to(pickup) <= TAKE_REACH:
			return pickup
	return null


## Somebody else has it now, such as the player's field pack.
func put_away(pickup: Pickup) -> void:
	_play(["weapon", "ammo", "armor", "med"][pickup.kind], pickup.position)
	for crate in crates:
		crate.pickups.erase(pickup)
	loose.erase(pickup)
	pickup.leave()


static func ammo_name(kind: String) -> String:
	match kind:
		"rpg": return "Rockets"
		"crossbow": return "Crossbow Bolts"
		"chainsaw": return "Chainsaw Fuel"
		"lmg_tan": return "LMG Ammo"
		"bolt", "cal50": return "Sniper Ammo"
	match String(Weapons.spec(kind).get("sound", "")):
		"smg": return "SMG Ammo"
		"pistol", "pistol_heavy": return "Pistol Ammo"
		"boom": return "Shotgun Shells"
	return "Rifle Ammo"


func _play(cue: String, at: Vector3) -> void:
	if _voices.is_empty():
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = Sounds.cue(cue)
	voice.position = at
	voice.volume_db = -7.0
	voice.pitch_scale = randf_range(0.97, 1.03)
	voice.play()
