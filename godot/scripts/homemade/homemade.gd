class_name Homemade
extends RefCounted
## Weapons put together by hand out of what lies about: a bat with nails through it, a shotgun made
## of pipe, and a soda bottle taped over the end of a barrel. What goes into each, how long it takes,
## and how soon it gives out again. None of them is as good as the real thing. Each can be made
## anywhere, from the backpack, long before the real thing turns up.
##
## They are ordinary weapons and an ordinary muzzle part in everything else. Only the open world
## knows of making and of giving out: a match, the range and the gym never ask.

const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const Materials := preload("res://scripts/trade/materials.gd")

const BAT := "baseball_bat"
const NAIL_BAT := "nail_bat"
const PIPE_GUN := "pipe_shotgun"
const BOTTLE := "bottle"
const TAPE_ON := "tape_bottle"

## needs: things of the field pack. wants: a hand weapon that goes into it. made: how many.
const RECIPES := {
	"make_nail_bat": {"label": "Nail Bat", "needs": {"nails": 1}, "wants": BAT, "takes": 4.5},
	"make_pipe_shotgun": {"label": "Pipe Shotgun", "needs": {"pipe": 2, "nails": 1, "duct_tape": 1}, "scrap": 15, "takes": 8.0},
	"make_bottle": {"label": "Bottle Silencer", "needs": {"soda_bottle": 2, "duct_tape": 1}, "made": 2, "takes": 4.0},
}
## What an ingredient is for, when it is used from the backpack.
const STARTS := {"nails": "make_nail_bat", "pipe": "make_pipe_shotgun", "soda_bottle": "make_bottle"}
const TAPING := 1.8

const SHELLS := 5  # That come with a new pipe shotgun, besides the one in it.
## Hits on bodies until the last nail has bent or gone. Wood and walls take less out of it.
const NAILS_LAST := 60.0
## Shots until a bottle has burst, by how hard the gun blows. Anything else is a rifle.
const BOTTLE_LASTS := {"rimfire": 32.0, "pistol": 18.0, "smg": 20.0, "magnum": 10.0, "revolver": 10.0, "shotgun": 5.0, "marksman": 5.0, "sniper": 3.0, "battle": 8.0}
const RIFLE_LASTS := 10.0
const SKILLED := 2.0  # Times as long in the hands of a Suppressor maker.
const LEAKS := 1.5  # A bottle that is about to go lets this much more noise out than a new one.
const MISFIRE := 0.14  # Of a pipe shotgun as dirty as it gets. A clean one always goes off.
const WORTH := {"part_bottle": 8.0, "nail_bat": 16.0, "pipe_shotgun": 22.0}

const Audio := preload("res://scripts/gun_audio.gd")
const Wear := preload("res://scripts/gun_wear.gd")
const GOOD := Color("4ED8C8")
const DULL := Color("9AA7B8")

## What is left of each, from 1 down to 0: "nail_bat", or "bottle:glock". Kept by kind, so laying one
## down and taking it up again makes it no newer. Saved with the weapons, see dev_mode.gd.
static var left: Dictionary[String, float] = {}
static var dice := RandomNumberGenerator.new()


# Making them

static func is_job(id: String) -> bool:
	return RECIPES.has(id) or id == TAPE_ON


static func seconds(id: String) -> float:
	return TAPING if id == TAPE_ON else float(RECIPES[id]["takes"])


static func job_words(id: String) -> String:
	return "Taping the bottle on" if id == TAPE_ON else "Nail bat" if id == "make_nail_bat" else "Making a %s" % String(RECIPES[id]["label"]).to_lower()


static func scrap_for(id: String) -> int:
	return SkillTrees.part_cost(int(RECIPES[id].get("scrap", 0)))


## What goes in, as [words, how many there are, how many it takes].
static func list(id: String, player: Node, pack: RefCounted, scrap: int) -> Array[Array]:
	var rows: Array[Array] = []
	var job: Dictionary = RECIPES[id]
	if job.has("wants") and not _renews(id, player):
		rows.append([String(Weapons.spec(job["wants"])["label"]).capitalize(), int(job["wants"] in player.owned_weapons), 1])
	for item: String in job["needs"]:
		rows.append([Trunk.ITEMS[item]["label"], pack.count(item), int(job["needs"][item])])
	if scrap_for(id) > 0:
		rows.append([Materials.cost_words(scrap_for(id)).capitalize(), scrap, scrap_for(id)])
	return rows


## A nail bat that is carried takes new nails, and no second bat.
static func _renews(id: String, player: Node) -> bool:
	return id == "make_nail_bat" and NAIL_BAT in player.owned_weapons


## Why not, in words for the screen, or "".
static func refusal(id: String, player: Node, pack: RefCounted, scrap: int) -> String:
	if player.dying or player.health <= 0.0 or player.in_match:
		return "Not now"
	if id == TAPE_ON:
		if pack.count(GunParts.item_of(BOTTLE)) < 1:
			return "You have no bottle silencer"
		return "" if bottle_gun(player) != "" else "It fits none of your guns, or there is something on them already"
	if id == "make_pipe_shotgun" and PIPE_GUN in player.owned_weapons:
		return "You carry one already"
	if _renews(id, player) and left_of(NAIL_BAT) > 0.95:
		return "The nails in your bat are still good"
	for row in list(id, player, pack, scrap):
		if row[1] < row[2]:
			return "Needs %s" % ("a " + row[0].to_lower() if row[0] == "Baseball Bat" else "%d %s" % [row[2], row[0]])
	if id == "make_pipe_shotgun" and player.get("carry") and not player.carry.can_take(PIPE_GUN):
		return player.carry.refusal(PIPE_GUN)
	return ""


## What the backpack offers for this thing, or "" when it is not for making anything just now.
static func offer(item: String, player: Node, pack: RefCounted, scrap: int) -> String:
	if item == GunParts.item_of(BOTTLE):
		return "Tape on" if refusal(TAPE_ON, player, pack, scrap) == "" else ""
	if not STARTS.has(item) or refusal(STARTS[item], player, pack, scrap) != "":
		return ""
	return "New nails" if _renews(STARTS[item], player) else "Make"


## The gun a bottle would go on: the one in hand if it has a bare muzzle or a bottle that is nearly
## done, or else the first that does.
static func bottle_gun(player: Node) -> String:
	for kind: String in [player.weapon] + player.owned_weapons:
		if not GunParts.fits(kind, BOTTLE):
			continue
		var on := GunParts.at(kind, "muzzle")
		if on == "" or on == BOTTLE and left_of(_bottle(kind)) < 0.5:
			return kind
	return ""


## The time is up. Says whether it came to anything. What it takes is asked for once more, as
## some of it may be gone by now.
static func done(id: String, world: Node, player: Node) -> bool:
	var logistics: Node = world.logistics
	var pack: RefCounted = logistics.pack
	var wallet: Variant = world.get("trading")
	var no := refusal(id, player, pack, wallet.within_reach().y if wallet else 0)
	if no != "":
		logistics._refuse(no)
		return false
	if id == TAPE_ON:
		return _tape_on(logistics, player, pack)
	if scrap_for(id) > 0 and (not wallet.can_afford(0, scrap_for(id)) or not wallet.spend_scrap(scrap_for(id))):
		return false
	var anew := _renews(id, player)
	for item: String in RECIPES[id]["needs"]:
		for i in int(RECIPES[id]["needs"][item]):
			pack.spend(item)
	match id:
		"make_nail_bat":
			renew(NAIL_BAT)
			if not anew:
				player.drop_weapon(BAT)
				player.take_weapon(NAIL_BAT)
			logistics.hud.toast("New nails in the bat" if anew else "Nail bat made", GOOD)
		"make_pipe_shotgun":
			player.take_weapon(PIPE_GUN, 0)
			player._ammo[PIPE_GUN]["reserve"] = SHELLS
			logistics.hud.toast("Pipe shotgun made   ·   One shell at a time", GOOD)
		"make_bottle":
			var item := GunParts.item_of(BOTTLE)
			var many := int(RECIPES[id]["made"])
			var got: int = pack.add(item, many)
			if got < many:
				logistics.supplies.leave(item, many - got, player.global_position)
			logistics.hud.toast("+%d Bottle Silencer   ·   Tape one on from the backpack" % many, GOOD)
	SkillTrees.practise("craft")
	save()
	logistics._changed()
	return true


static func _tape_on(logistics: Node, player: Node, pack: RefCounted) -> bool:
	var kind := bottle_gun(player)
	if GunParts.at(kind, "muzzle") == BOTTLE:
		GunParts.lose(kind, BOTTLE)
	if not GunParts.fit(kind, BOTTLE, pack):
		return false
	player.equip_weapon(kind)
	logistics.hud.toast("Taped onto the %s   ·   Good for about %d shots" % [Weapons.spec(kind)["label"], roundi(shots_in(kind))], GOOD)
	logistics._changed()
	return true


# Giving out

static func left_of(what: String) -> float:
	return left.get(what, 1.0)


static func renew(what: String) -> void:
	left.erase(what)


static func _bottle(kind: String) -> String:
	return "bottle:" + kind


## A new bottle has gone onto this gun.
static func fresh(kind: String) -> void:
	renew(_bottle(kind))


## The shots that are left in the bottle on this gun.
static func shots_in(kind: String) -> float:
	var lasts: float = BOTTLE_LASTS.get(String(Audio.GUNS.get(kind, ["rifle"])[0]), RIFLE_LASTS)
	return lasts * (SKILLED if SkillTrees.modifier("can_maker_bonus") > 0.0 else 1.0) * left_of(_bottle(kind))


## How much louder than a new one the bottle on this gun has become.
static func leak(kind: String) -> float:
	return lerpf(LEAKS, 1.0, left_of(_bottle(kind))) if left.has(_bottle(kind)) and GunParts.at(kind, "muzzle") == BOTTLE else 1.0


## Words on the card of a weapon, or "".
static func state(kind: String) -> String:
	if kind == NAIL_BAT:
		var share := left_of(NAIL_BAT)
		return "All its nails" if share > 0.95 else "Nails good for about %d more hits" % maxi(1, ceili(share * NAILS_LAST))
	if GunParts.at(kind, "muzzle") == BOTTLE:
		return "Bottle good for about %d more shots" % maxi(1, ceili(shots_in(kind)))
	return ""


## Somebody was hit with it, or something, which is worth less. player.gd asks for every blow.
static func struck(player: Node, weight: float) -> void:
	if not _counts(player) or player.weapon != NAIL_BAT:
		return
	left[NAIL_BAT] = left_of(NAIL_BAT) - weight / NAILS_LAST
	DevMode.note_homemade()
	if left[NAIL_BAT] <= 0.0001:
		_bare.call_deferred(player)  # Not in the middle of the swing.


## The last nail is gone, and it is a bat again.
static func _bare(player: Node) -> void:
	if not is_instance_valid(player) or NAIL_BAT not in player.owned_weapons or left_of(NAIL_BAT) > 0.0001:
		return
	renew(NAIL_BAT)
	var held: bool = player.weapon == NAIL_BAT
	var was: String = player.weapon
	player.drop_weapon(NAIL_BAT)
	if BAT in player.owned_weapons:
		_lay_down(BAT)  # One of each was carried, and two of a kind never are.
		if held:
			was = BAT
			held = false
	else:
		player.take_weapon(BAT)
	if not held:
		player.equip_weapon(was)
	save()
	_say("The last nails are gone. It is a plain bat again")


static func _lay_down(kind: String) -> void:
	var world: Node = GunParts.world.get_ref() if GunParts.world else null
	var hud: Variant = world.get("hud") if world else null
	var kit: Variant = hud.get("kit") if is_instance_valid(hud) else null
	if is_instance_valid(kit) and kit.get("bag"):
		kit.bag._leave_in_world({"id": "weapon", "n": 1, "weapon": kind, "rarity": 0, "parts": []})


## A shot has left this gun.
static func shot(player: Node) -> void:
	var kind: String = player.weapon
	if not _counts(player) or GunParts.at(kind, "muzzle") != BOTTLE:
		return
	var one := left_of(_bottle(kind)) / maxf(shots_in(kind), 0.001)
	left[_bottle(kind)] = left_of(_bottle(kind)) - one
	DevMode.note_homemade()
	if left[_bottle(kind)] > 0.0001:
		return
	renew(_bottle(kind))
	GunParts.lose(kind, BOTTLE)
	save()
	WorldSfx.play_3d("armor_break", player.global_position + Vector3.UP * 1.3, -9.0, 14.0, 4.0)
	_say("The bottle burst. Your shots are loud again")


## Whether this pull of the trigger is only a click. Dirt does that to a pipe shotgun.
static func misfires(player: Node) -> bool:
	if not _counts(player) or player.weapon != PIPE_GUN or not player.wear.is_dirty(PIPE_GUN):
		return false
	return dice.randf() < MISFIRE * remap(player.wear.of(PIPE_GUN), Wear.DIRTY, 1.0, 0.35, 1.0)


static func _counts(player: Node) -> bool:
	return player.has_method("guns_wear") and player.guns_wear() and not DevMode.enabled()


static func _say(words: String) -> void:
	var world: Node = GunParts.world.get_ref() if GunParts.world else null
	var logistics: Variant = world.get("logistics") if world else null
	if is_instance_valid(logistics) and logistics.get("hud"):
		logistics.hud.toast(words, DULL)


# Saving, with the weapons

static func save() -> void:
	DevMode.save()


static func pack_state() -> Dictionary:
	var kept := {}
	for what in left:
		kept[what] = snappedf(left[what], 0.001)
	return kept


static func load_state(raw: Variant) -> void:
	left.clear()
	if raw is Dictionary:
		for what: Variant in raw:
			if what is String and raw[what] is float and is_finite(raw[what]) and (what == NAIL_BAT or what.begins_with("bottle:")):
				left[what] = clampf(raw[what], 0.001, 1.0)
