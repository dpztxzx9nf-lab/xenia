extends Node3D
## The loot crates of the open world and what comes out of them.
##
## In a shared world a crate is everybody's: whoever opens it first has opened it for all, and it
## stays empty until somebody has left something in it, see stock/stock_keeper.gd. What heals is
## told to a dedicated server when it is used, see scripts/coop/mends.gd.
##
## This node lies over the zone, so a place in here is a place in world metres.

const Aim := preload("res://scripts/aim_use.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Spots := preload("res://scripts/world_gen/loot_spots.gd")
const Meshes := preload("res://scripts/world_gen/loot_crate_mesh.gd")
const Crate := preload("res://scripts/world_gen/loot_crate.gd")
const GunFind := preload("res://scripts/world_gen/gun_find.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Sounds := preload("res://scripts/world_gen/loot_sounds.gd")
const Worth := preload("res://scripts/world_gen/place_worth.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const PublicWorldEvents := preload("res://scripts/world_gen/public_world_events.gd")

const UNSEEN := 60.0  # Metres. Nobody watches what was left lying go.
const TAKE_REACH := 1.05
const SETTLE_RANGE := 220.0
const SETTLE_EVERY := 0.1
const HEAL := 35.0
const PLATE := 50.0
const LIGHT_ENERGY := 2.2
const STAYS := 600.0  # Seconds that something thrown out lies there, if nobody is near.
const STAYS_CROWDED := 90.0
const MOST_LYING := 60
const DROP_SKINS: Array[String] = ["ember_pulse", "cobalt_arc", "verdant_volt"]
const GUNS: Array[String] = [
	"m4", "ak", "scar", "rattler", "mpx", "mp5", "uzi", "glock", "deagle", "revolver", "mossberg",
	"mac1014", "sawed_off", "svch", "bolt", "cal50", "lmg_tan", "crossbow", "rpg", "aug", "m79",
	"tavor", "mp7", "m18", "spas12", "ruger22", "mini14", "m1911", "lever3030", "bow", "honeybadger", "galil", "mp9", "staccato", "mcx_spear", "vss", "ksg",
]

var unseen := UNSEEN

var crates: Array[Crate] = []
## Weapons and gear left on the ground away from a crate: wreck finds and supply-drop guns.
var loose: Array[Pickup] = []
var hud: LootHud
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
## Round a gun that hovers here, from its middle.
const GUN_BOX := AABB(Vector3(-0.42, -0.24, -0.2), Vector3(0.84, 0.48, 0.4))


func setup(zone: Node3D, player: CharacterBody3D) -> void:
	name = "LootCrates"
	_zone = zone
	_player = player
	dice.randomize()
	rarity_dice.randomize()
	player.gun_worn.connect(_on_gun_worn)


func _ready() -> void:
	global_transform = _zone.global_transform
	hud = LootHud.new()
	add_child(hud)
	for row in Spots.SPOTS:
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


func _physics_process(delta: float) -> void:
	_settle_wait -= delta
	if _settle_wait <= 0.0:
		_settle_wait = SETTLE_EVERY
		_settle()
		_tidy()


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


## What was thrown out and left behind does not lie there for ever.
func _tidy() -> void:
	var here := _player.global_position
	var lying := loose.filter(func(pickup: Variant) -> bool: return is_instance_valid(pickup) and pickup.passing and not pickup.ask.is_valid())
	for pickup: Pickup in lying:
		if pickup.age > (STAYS if lying.size() < MOST_LYING else STAYS_CROWDED) and pickup.global_position.distance_to(here) > unseen:
			loose.erase(pickup)
			pickup.queue_free()


# What a player does

## Every frame. `free` says that nothing else wants the key just now.
func tick(free: bool, key: String, pressed: bool) -> void:
	if not free:
		hud.offer("", "")
		return
	_collect()
	var gun := _weapon_near()
	if gun:
		hud.offer_gun(key, gun.pickup_card(), gun.tint(), _against_own(gun), gun.weapon, gun.rarity, gun.fitted)
		if pressed:
			take(gun)
		return
	var crate := _crate_near()
	if crate == null:
		var small := _small_near()
		if small:
			hud.offer(key, small.pickup_card(), small.tint())
			if pressed:
				take(small)
		else:
			hud.offer("", "")
		return
	hud.offer(key, "Open " + crate.title())
	if pressed:
		open(crate)
		hud.offer("", "")


## What a gun on the ground is good for, next to the same one in the player's hands.
func _against_own(gun: Pickup) -> String:
	if _too_heavy(gun):
		return _player.carry.refusal(gun.weapon)
	if gun.weapon not in _player.owned_weapons or Weapons.is_melee(gun.weapon):
		return Rarity.highlights(gun.rarity)
	var own: int = _player.loot_rarity_of(gun.weapon)
	if gun.rarity > own:
		return "Better than your %s one   %s" % [Rarity.tier_name(own).capitalize(), Rarity.highlights(gun.rarity)]
	return "You carry %s: takes only the rounds" % ("one as good" if gun.rarity == own else "a better one")


func offered() -> String:
	return hud.offered() if hud else ""


func _crate_near() -> Crate:
	var look := Aim.new(_player)
	for crate in crates:
		if crate.grounded and not crate.is_open:
			look.thing(crate, crate)
	return look.take()


func _clear(from: Vector3, to: Vector3, skip: Array[RID]) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from, to, 1)
	ray.exclude = skip
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or hit["collider"] is not StaticBody3D


func _gap_to(pickup: Pickup) -> float:
	var gap := to_local(_player.global_position) - pickup.position
	return Vector2(gap.x, gap.z).length() if gap.y > -2.0 and gap.y < 0.8 else INF


func _weapon_near() -> Pickup:
	var look := Aim.new(_player)
	for pickup in _all_pickups():
		if pickup.kind == Pickup.Kind.WEAPON and pickup.is_ready():
			look.area(pickup, Transform3D(Basis(Vector3.UP, pickup._facing), pickup.global_position), GUN_BOX, Aim.REACH, pickup)
	return look.take()


## Anything else that lies here. All else that wants the key goes first.
func _small_near() -> Pickup:
	var look := Aim.new(_player)
	look.later = look.SPENT
	for pickup in _all_pickups():
		if pickup.kind != Pickup.Kind.WEAPON and pickup.is_ready() and not pickup.refused:
			look.place(pickup, pickup.global_position + Vector3.UP * 0.05, 0.16, Aim.REACH, pickup)
	return look.take()


## Everything but a swap is taken by walking up to it. Empty hands take a weapon that way too.
func _collect() -> void:
	if _player.dying:
		return
	for pickup in _all_pickups():
		if not pickup.is_ready():
			continue
		var near := _gap_to(pickup) <= TAKE_REACH
		if not near:
			pickup.refused = false
		if Pickup.walked_up(pickup, to_local(_player.global_position), near) and (pickup.kind != Pickup.Kind.WEAPON or _player.weapon == ""):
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
	crate.open()
	if _player and _player.has_method("act"):
		_player.act("loot")
	_play("open", crate.mouth())
	_shine(crate)
	var rows: Array = roll(crate.kind, crate.pad, to_local(crate.global_position)).map(func(row: Array) -> Array:
		match int(row[0]):
			Pickup.Kind.WEAPON: return ["gun", 1, row[1], row[2]]
			Pickup.Kind.ARMOR: return ["armor", int(PLATE)]
			Pickup.Kind.MEDKIT: return ["medkit", 1]
		return ["ammo", 1])
	var world := _world()
	var stock: Node = world.stock
	rows.append_array(stock.crate_extras(crate.kind))
	for thing: Node3D in stock.open(crate, to_global(crate.mouth()), rows, "Crate"):
		if thing is Pickup and thing.kind < Pickup.Kind.HARDWARE:
			world.loot.loose.erase(thing)
			crate.pickups.append(thing)


## Those of the landmarks are one step further down, see horizon_landmarks.gd.
func _world() -> Node:
	return get_parent() if "stock" in get_parent() else get_parent().get_parent()


## What is in a crate this time: one or two of [pickup kind, weapon or "", rarity].
func roll(kind: Meshes.Kind, pad: StringName = &"", at := Vector3.ZERO) -> Array[Array]:
	var ammo := [Pickup.Kind.AMMO, ""]
	var armor := [Pickup.Kind.ARMOR, ""]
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
		drop = 0.42 if what[0] == Pickup.Kind.WEAPON else 0.6  # A thing that does not hover lies on it.
	var pickup := Pickup.new()
	add_child(pickup)
	var tier := int(what[2]) if what.size() > 2 else -1
	pickup.setup(what[0], what[1], from, to, drop, crate.yaw, tier, GunFind.roll(what[1]))
	crate.pickups.append(pickup)


## A gun left on the ground, with its rarity beam. Used by wrecks and supply drops.
func drop_weapon(at: Vector3, gun: String, tier: int, parts: Variant = null) -> Pickup:
	var pickup := Pickup.new()
	add_child(pickup)
	var hover := at + Vector3.UP * Pickup.HOVER
	pickup.setup(Pickup.Kind.WEAPON, gun, hover, hover, Pickup.HOVER, 0.0, tier, parts if parts is Array else GunFind.roll(gun))
	loose.append(pickup)
	return pickup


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

## Give the player what this is. False if they have no use for it, and then it stays. In a shared
## world it is asked for first, and `granted` says that it is theirs.
func take(pickup: Pickup, granted := false) -> bool:
	if pickup.ask.is_valid() and not granted:
		if _of_use(pickup):
			pickup.ask.call()
			return false
		_refuse(pickup)
		return false
	if not granted and (pickup.kind == Pickup.Kind.FOOD and _packed_full() or pickup.kind == Pickup.Kind.SCRAP and _scrap_full()):
		_refuse(pickup)
		return false
	var said := ""
	var quiet := false
	var world := _world()
	match pickup.kind:
		Pickup.Kind.WEAPON:
			if not granted and _too_heavy(pickup):
				_refuse(pickup)
				return false
			var worse: bool = pickup.weapon in _player.owned_weapons and not Weapons.is_melee(pickup.weapon) and _player.loot_rarity_of(pickup.weapon) >= pickup.rarity
			if pickup.rounds.x >= 0:
				_take_used(pickup)
			else:
				_player.take_weapon(pickup.weapon, pickup.rarity, pickup.fitted)
			said = "Kept your own %s, and loaded it" % Weapons.spec(pickup.weapon)["label"] if worse \
					else "Equipped %s [%s]" % [Weapons.spec(pickup.weapon)["label"], pickup.rarity_name()]
		Pickup.Kind.AMMO:
			if _own_kind(pickup) != "":
				said = _take_own_kind(_own_kind(pickup), pickup.count)
			var got: Dictionary = {"amount": 0} if _own_kind(pickup) != "" else _player.add_ammo() if pickup.count == 0 else _add_loose(pickup)
			if got["amount"] > 0:
				said = "+%d %s" % [got["amount"], ammo_name(got["weapon"])]
		Pickup.Kind.ARMOR:
			var plate: float = _player.add_armor(PLATE if pickup.count == 0 else float(pickup.count))
			if plate > 0.0:
				said = "+%d Armor Plate" % ceili(plate)
		Pickup.Kind.MEDKIT:
			var healed: float = _player.heal(HEAL)
			if healed > 0.0:
				said = "+%d Medkit" % ceili(healed)
				if is_instance_valid(world.get("survival")):
					world.survival.on_medkit()
				if _player.has_method("act"):
					_player.act("wrap")
		Pickup.Kind.HARDWARE, Pickup.Kind.SCRAP, Pickup.Kind.GOODS:
			var purse: Variant = world.get("trading")
			if is_instance_valid(purse):
				quiet = true  # The wallet says how much.
				if pickup.kind == Pickup.Kind.HARDWARE:
					purse.add_hardware(pickup.count, pickup.why)
				elif pickup.kind == Pickup.Kind.GOODS:
					purse.add_goods(pickup.which, pickup.count, pickup.why)
				else:
					purse.add_scrap(pickup.count, pickup.why)
		Pickup.Kind.BANDAGE, Pickup.Kind.ANTIBIOTICS, Pickup.Kind.FOOD:
			var satchel: Variant = world.get("survival")
			if is_instance_valid(satchel):
				if pickup.kind == Pickup.Kind.FOOD:
					satchel.grant(pickup.which, pickup.count)
				elif pickup.kind == Pickup.Kind.ANTIBIOTICS:
					satchel.grant_antibiotics(pickup.count)
				else:
					satchel.grant_bandage(pickup.count)
				satchel.save()
				said = "+%d %s" % [pickup.count, Pickup.Small.Food.label(pickup.which) if pickup.kind == Pickup.Kind.FOOD else Pickup.NAMES[pickup.kind]]
		Pickup.Kind.SKIN:
			var skin := next_skin(_player.weapon)
			if not skin.is_empty() and Career.grant_finish(skin[0], skin[1]):
				said = "New skin for the %s" % Weapons.spec(skin[0])["label"]
	if said == "" and not quiet:
		_refuse(pickup)
		return false
	if not quiet:
		hud.toast(said, pickup.tint())
	put_away(pickup)
	return true


func _too_heavy(pickup: Pickup) -> bool:
	return pickup.kind == Pickup.Kind.WEAPON and _player.carry != null and not _player.carry.can_take(pickup.weapon)


## One that somebody put down has the rounds it had then. Otherwise putting it down would fill it.
func _take_used(pickup: Pickup) -> void:
	var had: bool = pickup.weapon in _player.owned_weapons
	_player.unload_special(pickup.weapon)
	var bag: Dictionary = _player._ammo.get(pickup.weapon, {})
	var mag := int(bag.get("mag", 0)) if had else pickup.rounds.x
	var spare := int(bag.get("reserve", 0))
	var more := pickup.rounds.y + (pickup.rounds.x if had else 0)
	Carry.take_used(_player, pickup.weapon, pickup.rarity, pickup.dirt, pickup.fitted)
	_player._ammo[pickup.weapon]["mag"] = mini(mag, _player.mag_capacity(pickup.weapon))
	_player._ammo[pickup.weapon]["reserve"] = maxi(spare, mini(spare + more, SkillTrees.most_reserve(pickup.weapon))) if had else pickup.rounds.y


func _on_gun_worn(kind: String, tier: int) -> void:
	hud.toast("Your %s is only %s now. Hold Reload to clean it" % [Weapons.spec(kind)["label"], Rarity.tier_name(tier).capitalize()], Rarity.color_of(tier))


func _refuse(pickup: Pickup) -> void:
	if not pickup.refused:
		pickup.refused = true
		if _too_heavy(pickup):
			hud.toast(_player.carry.refusal(pickup.weapon), Color("9AA7B8"))
			return
		hud.toast({Pickup.Kind.AMMO: "Ammo already full", Pickup.Kind.ARMOR: "Armor already full", Pickup.Kind.MEDKIT: "Health already full", Pickup.Kind.SKIN: "You have every one of these skins", Pickup.Kind.FOOD: "You carry all the food you can", Pickup.Kind.SCRAP: "You carry all the scrap you can"}.get(pickup.kind, "No room for it"), Color("9AA7B8"))


## "40mm", "propane", or "" for rounds that any gun can have.
static func _own_kind(pickup: Pickup) -> String:
	var caliber := String(Weapons.spec(pickup.which).get("caliber", ""))
	return caliber if Pickup.OWN_KIND.has(caliber) else ""


static func _boxed(caliber: String, count: int) -> Dictionary:
	return {"id": "ammo", "n": count, "weapon": Pickup.OWN_KIND[caliber][0]}


func _pack() -> Variant:
	var logistics: Variant = _world().get("logistics")
	return logistics.pack if is_instance_valid(logistics) else null


## Into the launcher's pouch, or the field pack for as long as there is no launcher or it holds no more.
## Says what was taken.
func _take_own_kind(caliber: String, count: int) -> String:
	var gun: String = _player.gun_for(caliber)
	if gun != "":
		var got: int = _player.add_rounds(gun, count)["amount"]
		if got > 0:
			return "+%d %s" % [got, ammo_name(gun)]
	if _pack() == null or _pack().room_for(_boxed(caliber, count)) < count:
		return ""
	_pack().put(_boxed(caliber, count))
	return "+%d %s, in your backpack%s" % [count, ammo_name(Pickup.OWN_KIND[caliber][0]), "" if gun != "" else " until you have %s" % Pickup.OWN_KIND[caliber][1]]


## Rounds of no kind in particular fit whatever is carried, but never as so many grenades.
func _add_loose(pickup: Pickup) -> Dictionary:
	var gun: String = pickup.which if pickup.which in _player.owned_weapons else _player.ammo_gun()
	var most := int(Weapons.spec(gun).get("pack", 0)) * 2
	return _player.add_rounds(gun, mini(pickup.count, most) if most > 0 else pickup.count)


func _of_use(pickup: Pickup) -> bool:
	match pickup.kind:
		Pickup.Kind.WEAPON: return not _too_heavy(pickup)
		Pickup.Kind.AMMO:
			var caliber := _own_kind(pickup)
			if caliber != "":
				var gun: String = _player.gun_for(caliber)
				if gun != "" and int(_player._ammo.get(gun, {}).get("reserve", 0)) < SkillTrees.most_reserve(gun):
					return true
				return _pack() != null and _pack().room_for(_boxed(caliber, pickup.count)) >= pickup.count
			return _player.wants_ammo()
		Pickup.Kind.ARMOR: return _player.armor < _player.MAX_ARMOR
		Pickup.Kind.MEDKIT: return _player.health < _player.max_health
		Pickup.Kind.SKIN: return not next_skin(_player.weapon).is_empty()
		Pickup.Kind.FOOD: return not _packed_full()
		Pickup.Kind.SCRAP: return not _scrap_full()
	return true


func _packed_full() -> bool:
	var kit: Variant = _world().get("survival")
	return is_instance_valid(kit) and kit.satchel.full()


func _scrap_full() -> bool:
	var purse: Variant = _world().get("trading")
	return is_instance_valid(purse) and purse.scrap_full()


## The skin from a supply drop that the player does not have yet, for this gun if there is one: [gun, skin].
static func next_skin(kind: String) -> Array[String]:
	for gun: String in [kind, "m4"] + Weapons.ORDER:
		if gun != "" and WeaponBuild.can_finish(gun):
			for skin in DROP_SKINS:
				if not Career.finish_unlocked(gun, skin):
					return [gun, skin]
	return []


## The medkits and plates that the player has no use for just now. What others may want too is not kept for later.
func spares() -> Array[Pickup]:
	return _all_pickups().filter(func(pickup: Pickup) -> bool: return pickup.refused and not pickup.ask.is_valid() and pickup.kind in [Pickup.Kind.MEDKIT, Pickup.Kind.ARMOR] and pickup.is_ready())


## Somebody else has it now, such as the player's field pack.
func put_away(pickup: Pickup) -> void:
	if pickup.kind < Pickup.Kind.HARDWARE:
		_play(["weapon", "ammo", "armor", "med"][pickup.kind], pickup.position)
	else:
		WorldSfx.play_pickup(pickup.global_position)
	for crate in crates:
		crate.pickups.erase(pickup)
	loose.erase(pickup)
	pickup.leave()


static func ammo_name(kind: String) -> String:
	var caliber := String(Weapons.spec(kind).get("caliber", ""))
	if Pickup.OWN_KIND.has(caliber):
		return Pickup.OWN_KIND[caliber][2]
	match kind:
		"rpg": return "Rockets"
		"bow": return "Arrows"
		"crossbow": return "Crossbow Bolts"
		"chainsaw": return "Chainsaw Fuel"
		"ruger22": return ".22 Ammo"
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
