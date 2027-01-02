extends Node3D
## Hunting. What an animal smells of people on the wind, where a shot went in and what that does to
## it, the blood it leaves behind, how long it takes to dress, and the best of each kind so far.
## wildlife_manager.gd has one of these, and the animals ask it.
##
## A shot behind the shoulder drops most of them, or they do not get far. One anywhere else lets them
## run and bleed: whoever waits finds them lying down, and whoever pushes them has a long walk.

const BloodMarks := preload("res://scripts/blood_marks.gd")
const Seeds := preload("res://scripts/wildlife/wind_seeds.gd")
const Save := preload("res://scripts/wildlife/wildlife_save.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

## Where a bullet went in. NONE is anything that is no bullet.
enum Where { NONE = -1, GUT, VITALS, HEAD, LEGS }
const BLASTED := 4  # Said to other games in place of one of these.

const WIND := Vector3(0.86, 0.0, 0.51)  # RegionalWeather.WIND_WAY: on the map it always blows this way.
const DOWNWIND := 54.0  # Metres at which an animal gets wind of somebody.
const UPWIND := 5.0
const ALARMS := 1.75  # This much stronger than just noticed, and it does not wait to see who that is.

const HARDER := {Where.VITALS: 2.2, Where.HEAD: 1.0, Where.GUT: 1.0, Where.LEGS: 1.0, Where.NONE: 1.0}
const GRAZER := {Where.GUT: 0.6, Where.LEGS: 0.5}  # What runs, runs on with one of those.
const DROWNS := 0.12  # Of its full health a second, with a hole in the lungs.
const MOST_FLOW := 0.2  # Of its health a second: no wound is told as worse.
const DRIPS := 0.04  # And with one in the gut, of the harm that the shot did.
const CLOTS := 200.0  # Seconds.
const LIES_UP := 110.0

const SEEN := 130.0
const DROPS := 170
const DROP_LASTS := 260.0
const BED_AFTER := 4.0

const CLEAN := 0.3  # How shot up a hide may be.
const RUINED := 1.3

## Pounds, from a small one to a great one.
const WEIGHTS := {
	"doe": Vector2(95, 165), "buck": Vector2(130, 290), "fawn": Vector2(25, 60),
	"elk_cow": Vector2(420, 600), "elk_bull": Vector2(600, 1050), "elk_calf": Vector2(90, 210),
	"pronghorn": Vector2(80, 140), "ewe": Vector2(110, 190), "ram": Vector2(170, 330),
	"bay": Vector2(700, 1050), "buckskin": Vector2(700, 1050), "pinto": Vector2(700, 1050), "grey": Vector2(700, 1050),
	"bison_cow": Vector2(800, 1100), "bison_bull": Vector2(1300, 2100), "bison_calf": Vector2(150, 380),
	"moose_cow": Vector2(700, 1000), "moose_bull": Vector2(850, 1500),
	"hereford": Vector2(900, 1400), "angus": Vector2(900, 1400), "holstein": Vector2(1000, 1550),
	"bear": Vector2(150, 480), "cinnamon": Vector2(150, 480), "grizzly": Vector2(350, 800),
	"boar": Vector2(110, 330), "piglet": Vector2(12, 40),
	"wolf": Vector2(65, 135), "wolf_black": Vector2(65, 135), "coyote": Vector2(20, 48), "fox": Vector2(7, 15), "cougar": Vector2(80, 190),
	"rabbit": Vector2(2, 4), "jackrabbit": Vector2(4, 9), "raccoon": Vector2(9, 28),
}
## Those with antlers, and how many points a small and a great one has.
const POINTS := {"buck": Vector2(4, 14), "elk_bull": Vector2(8, 16), "moose_bull": Vector2(10, 32)}

var life: Node3D
var trail := BloodMarks.new(DROPS)
var seeds := Seeds.new()
var best: Dictionary[String, Dictionary] = {}  # Kind -> {"n", "lb", "points"}
var cutting: Node3D  # What is being dressed,
var cut := 0.0  # and for how many seconds.

var _drops: Dictionary[int, Array] = {}  # [where the last drop fell, seconds it has stood since]
var _blood_wait := 0.0
var _wind_wait := 0.0
var _told_wind := ""
var _told_at := -99.0
var _work_wait := 0.0


func _init(manager: Node3D) -> void:
	life = manager
	name = "Hunt"


func _ready() -> void:
	# Under a plain node it hangs from nothing, and only shift_world() moves what lies in it.
	var ground := Node.new()
	ground.name = "Ground"
	add_child(ground)
	ground.add_child(trail)
	(trail.material_override as ShaderMaterial).set_shader_parameter("tint", Vector3(4.2, 2.2, 2.0))
	add_child(seeds)


func shift_world(by: Vector3) -> void:
	trail.shift(by)


func tick(delta: float) -> void:
	_blood_wait += delta
	if _blood_wait > 0.1:
		_mind_blood(_blood_wait)
		_blood_wait = 0.0
	_wind_wait -= delta
	if _wind_wait <= 0.0:
		_wind_wait = 0.5
		_mind_wind()


# The wind

## How strongly somebody smells from there: 1 is enough to notice. [where they are, how strong], or [].
func scent_at(spot: Vector3) -> Array:
	var found := []
	var most := 0.0
	var wet := 1.0 - 0.45 * clampf(WorldStimuli.rain, 0.0, 1.0)
	for who: Array in life.people():
		var out: Vector3 = (spot - who[0]) * Vector3(1, 0, 1)
		var strong := reach_of(out) * wet / maxf(out.length(), 0.5)
		if strong >= 1.0 and strong > most and absf(spot.y - (who[0] as Vector3).y) < 40.0:
			most = strong
			found = [who[0], strong]
	return found


## How far a scent goes that way.
static func reach_of(out: Vector3) -> float:
	return lerpf(UPWIND, DOWNWIND, smoothstep(0.05, 0.85, out.normalized().dot(WIND.normalized())))


## Somebody who crouches with game ahead sees which way the wind goes, and is told once what that means.
func _mind_wind() -> void:
	var near := _game_ahead()
	seeds.blow(near != null, life.here)
	if near == null or not is_instance_valid(life.prompt) or life.offered() != "":
		return
	var with := ((near.position - life.here) as Vector3 * Vector3(1, 0, 1)).normalized().dot(WIND.normalized())
	var what := "down" if with > 0.45 else ("up" if with < -0.1 else "")
	if what == "" or what == _told_wind or WorldStimuli.now() - _told_at < 12.0:
		return
	_told_wind = what
	_told_at = WorldStimuli.now()
	life.say("The wind carries your scent to them" if what == "down" else "The wind is in your face, they can't smell you", life.LootHud.INK)


func _game_ahead() -> Node3D:
	if life.player.get("net_crouching") != true or life.riding() or life.under_ground(life.here):
		return null
	var nearest: Node3D = null
	var least := 150.0
	for herd: Array in [life.deer, life.grazers, life.boars]:
		for one: Variant in herd:
			if not is_instance_valid(one) or one.dead:
				continue
			var out: Vector3 = one.position - life.here
			if out.length() < least and out.normalized().dot(life.player_view()) > 0.75:
				least = out.length()
				nearest = one
	return nearest


# A shot

## Whether shots count for this one in the way of a hunt. A dog is no game, and the infected feel nothing.
static func is_game(one: Node3D) -> bool:
	if one.is_in_group(&"infected_predators"):
		return false
	if "wild" in one:
		return one.wild != null
	return one.get("coat") == "crow"


## What a line goes through that has already met the body or the legs.
static func place_hit(one: Node3D, from: Vector3, dir: Vector3, zone: int) -> int:
	if not is_game(one):
		return Where.NONE
	if zone == Zombie.Zone.HEAD:
		return Where.HEAD
	var girth: float = one.rig.plan["half"]
	var tall: float = (one.rig.plan["root"] as Vector3).y
	var long: float = one.rig.plan["hind"]["hip"].z
	# Heart and lungs: low, behind the shoulder. From straight behind nothing gets that far.
	var chest: Vector3 = one.to_global(Vector3(0, tall - girth * 0.15, -long * 0.72))
	if one._miss(from, dir, chest, chest) < girth * 0.95 and dir.dot(-one.global_basis.z.normalized()) < 0.8:
		return Where.VITALS
	return Where.LEGS if zone == Zombie.Zone.LEGS else Where.GUT


static func harder(one: Node3D, where: int) -> float:
	return float(GRAZER[where]) if GRAZER.has(where) and one.is_in_group(&"grazers") else float(HARDER[where])


## What a hit does besides the harm: how it bleeds, and what is left of the hide.
func wound(one: Node3D, amount: float, where: int, blast := false) -> void:
	if not is_game(one):
		return
	var part := clampf(amount / one.full_health, 0.0, 1.5)
	if blast:
		one.torn += 0.9
	match where:
		Where.VITALS:
			one.bleed = maxf(one.bleed, one.full_health * DROWNS)
			one.torn += 0.04 + part * 0.06
		Where.HEAD:
			one.bleed = maxf(one.bleed, one.full_health * DROWNS * 0.3)
			one.torn += 0.04
		Where.GUT:
			one.bleed += amount * DRIPS * (1.0 if one.is_in_group(&"grazers") else 0.6)
			one.torn += 0.03 + part * 0.4
		Where.LEGS:
			one.bleed += amount * DRIPS * 0.4
			one.torn += 0.03 + part * 0.1
	if where != Where.NONE:
		one.shots += 1


## How it bleeds and how shot up it is, above the bits of holding(), so that whoever thinks for it next
## goes on from there. The server takes no number of a million or more, so there is room for 4 bits each.
static func wounds_of(one: Node3D) -> int:
	var flow := clampi(ceili(sqrt(one.bleed / one.full_health / MOST_FLOW) * 15.0), 0, 15)
	return (1024 if flow > 0 else 0) | flow << 11 | clampi(roundi(one.torn * 10.0), 0, 15) << 15


static func read_wounds(one: Node3D, bits: int) -> void:
	if not is_game(one):  # A bird says other things with these bits.
		return
	one.bleed = one.full_health * MOST_FLOW * pow((bits >> 11 & 15) / 15.0, 2.0) if bits & 1024 else 0.0
	hide_told(one, (bits >> 15 & 15) * 0.1)


static func hide_told(one: Node3D, torn: float) -> void:
	# Near enough to what this game counted itself is the same.
	if torn > one.torn + 0.05:
		one.torn = torn
	if torn > 0.0 and one.shots == 0:
		one.shots = 1


## The player's own shot went in and it still stands.
func struck(one: Node3D, where: int) -> void:
	if one.mine or where == Where.NONE or not is_game(one) or life.is_small(one):
		return
	one.mine = true
	_spill(one, BloodMarks.Form.SPATTER, 0.30)
	life.say("Good hit. It won't get far" if where in [Where.VITALS, Where.HEAD] else "Hit. Give it time, then follow the blood", life.LootHud.INK)


## Blood runs, faster from one that runs too. True if that was the end of it.
func drain(one: Node3D, delta: float) -> bool:
	one.health -= one.bleed * delta * (1.5 if one.speed > 4.0 else (0.7 if one.speed < 0.3 else 1.0))
	one.bleed *= exp(-delta / CLOTS)
	if one.bleed < one.full_health * 0.0006:
		one.bleed = 0.0
	if one.health > 0.0:
		return false
	one.hit_from = one.global_position - one.forward()
	one.die()
	return true


## One that this player had shot went down, here or as another game tells it.
func fell(one: Node3D) -> void:
	WorldSfx.play_3d("heavy_thud", one.global_position, -9.0, 70.0, 10.0)
	life.player.confirm_kill.call_deferred()


# Blood

func _mind_blood(delta: float) -> void:
	var kept: Dictionary[int, Array] = {}
	for herd: Array in life.wild_herds():
		for one: Variant in herd:
			if not is_instance_valid(one) or one.dead or not one.is_bleeding() or one.away > SEEN:
				continue
			var id: int = one.get_instance_id()
			var row: Array = _drops.get(id, [Vector3.INF, 0.0])
			var gap := INF if not (row[0] as Vector3).is_finite() else one.flat_gap(row[0]) as float
			if gap > (1.5 if one.bleed > one.full_health * 0.06 else 2.6):
				_spill(one, BloodMarks.Form.SPATTER if randf() < 0.4 else BloodMarks.Form.DROP, randf_range(0.11, 0.20))
				row = [one.position, 0.0]
			elif row[1] >= 0.0:
				row[1] += delta
				if row[1] > BED_AFTER:
					_spill(one, BloodMarks.Form.POOL, 0.34)
					row[1] = -1.0  # One pool for each rest.
			kept[id] = row
	_drops = kept


func _spill(one: Node3D, form: BloodMarks.Form, size: float) -> void:
	var at: Vector3 = one.position + one.global_basis.x.normalized() * randf_range(-0.2, 0.2)
	var up := Vector3.UP
	if absf(at.y - Places.height_at(at.x, at.z)) < 0.5:
		at.y = Places.height_at(at.x, at.z)
		up = Vector3(Places.height_at(at.x - 0.3, at.z) - Places.height_at(at.x + 0.3, at.z), 0.6, Places.height_at(at.x, at.z - 0.3) - Places.height_at(at.x, at.z + 0.3)).normalized()
	trail.lay(life.to_global(at), life.global_basis * up, one.forward(), Vector2(size * 1.35, size), form, 0.0, DROP_LASTS)


# Dressing

## Seconds of work with the knife.
func work_for(one: Node3D) -> float:
	return 0.6 if life.is_small(one) else clampf(1.1 + float(one.full_health) * 0.32, 1.4, 4.5)


## Held down, the key works on it. True once it is done.
func work(one: Node3D, pressed: bool, delta: float) -> bool:
	if pressed:
		cutting = one
		cut = 0.0
		_work_wait = 0.0
	if cutting != one or not Input.is_action_pressed("interact"):
		put_down()
		return false
	cut += delta
	_work_wait -= delta
	if _work_wait <= 0.0:
		_work_wait = 1.1
		life.player.act("loot")
		WorldSfx.play_impact("flesh", one.aim_center())
	life.prompt.progress(cut / work_for(one))
	if cut < work_for(one):
		return false
	put_down()
	return true


func put_down() -> void:
	if cutting != null:
		cutting = null
		cut = 0.0
		life.prompt.progress(-1.0)


## What the prompt says of it: what it was, and how well it was shot.
func about(one: Node3D) -> String:
	var words := PackedStringArray(["Hold"])
	if WEIGHTS.has(one.coat):
		words.append(size_words(pounds_of(one), points_of(one)))
	if is_game(one) and (one.shots > 0 or one.torn > CLEAN):
		words.append("Shot to pieces" if one.torn >= RUINED else ("Clean shot" if one.torn <= CLEAN else "A few holes in the hide"))
	return "  ·  ".join(words)


## Takes what the shooting spoiled off what it gives. A clean shot leaves a little more.
func share_of(one: Node3D, gives: Dictionary) -> void:
	if not is_game(one):
		return
	var meat := int(gives["venison"])
	if one.torn >= RUINED:
		gives["venison"] = ceili(meat * 0.5)
		gives["ruined"] = true
	elif one.shots > 0 and one.torn <= CLEAN and meat >= 3:
		gives["venison"] = meat + maxi(1, roundi(meat * 0.2))


## What is left on the ground draws whoever smells it.
func leave_rest(one: Node3D) -> void:
	if life.is_small(one) or not is_game(one):
		return
	_spill(one, BloodMarks.Form.POOL, 0.55)
	Zombie.Wits.Meals.lay(one.global_position, Zombie.Wits.Meals.LEAVINGS)


# The best of each kind

## The same in every game: it goes by the name of the herd, and which of it this is.
static func _dice_of(one: Node3D) -> RandomNumberGenerator:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([one.get_meta(&"group"), one.slot, one.coat]) if one.has_meta(&"group") else one.get_instance_id()
	return dice


## 0 to 1, and seldom near the top.
static func greatness(one: Node3D) -> float:
	var dice := _dice_of(one)
	var size := (dice.randf() + dice.randf()) * 0.4
	return size if dice.randf() > 0.07 else lerpf(0.82, 1.0, dice.randf())


static func pounds_of(one: Node3D) -> int:
	var span: Vector2 = WEIGHTS.get(one.coat, Vector2.ZERO)
	return roundi(lerpf(span.x, span.y, greatness(one)))


static func points_of(one: Node3D) -> int:
	if not POINTS.has(one.coat):
		return 0
	return roundi(lerpf(POINTS[one.coat].x, POINTS[one.coat].y, greatness(one)))


static func size_words(pounds: int, points: int) -> String:
	var heavy := "%d lb" % pounds if Climate.fahrenheit() else "%d kg" % maxi(1, roundi(pounds * 0.4536))
	return heavy + (", %d points" % points if points > 0 else "")


## Writes it down, and says so when it beats all before it.
func enter(one: Node3D) -> void:
	if not is_game(one) or not WEIGHTS.has(one.coat):
		return
	var kind: String = one.called()
	var row: Dictionary = best.get(kind, {"n": 0, "lb": 0, "points": 0})
	var pounds := pounds_of(one)
	var points := points_of(one)
	var record: bool = row["n"] > 0 and (points > int(row["points"]) or points == int(row["points"]) and pounds > int(row["lb"]))
	if record or row["n"] == 0:
		row["lb"] = pounds
		row["points"] = points
	row["n"] += 1
	best[kind] = row
	if record:
		life.say("Your best %s: %s" % [kind, size_words(pounds, points)], life.LootHud.GOLD)
	elif row["n"] == 1:
		life.say("Your first %s: %s" % [kind, size_words(pounds, points)], life.LootHud.GOLD)


func load_best(kept: Variant) -> void:
	best.clear()
	if kept is not Dictionary:
		return
	for kind: Variant in kept:
		var row: Variant = kept[kind]
		if kind is String and kind.length() < 32 and row is Dictionary and best.size() < 80:
			best[kind] = {"n": int(Save.number(row.get("n"), 1, 1, 1e6)), "lb": int(Save.number(row.get("lb"), 0, 0, 2500)), "points": int(Save.number(row.get("points"), 0, 0, 40))}
