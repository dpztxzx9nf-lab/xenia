extends Node3D
## The living settlement: the people in this player's compounds, how they get there and what keeps
## them there. A beacon on the shortwave brings survivors in on foot along the road, or has them
## light a flare for somebody to fetch them. Each gets one of five jobs, a bunk, a share of the
## larder and pay. Raiders who go down can be spared or bought and brought home too.
##
## This is kept by each player's own game, as its bases, foundries and greenhouses are. Friends do
## not see each other's people. Guards only shoot in the game that runs the infected, and never on
## the dedicated server, which keeps its own.

const Survivor := preload("res://scripts/settlement/settlement_survivor.gd")
const Stations := preload("res://scripts/settlement/settlement_stations.gd")
const Beacon := preload("res://scripts/settlement/settlement_beacon.gd")
const Roster := preload("res://scripts/settlement/settlement_roster_hud.gd")
const Sounds := preload("res://scripts/settlement/settlement_sounds.gd")
const Save := preload("res://scripts/settlement/settlement_save.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Raider := preload("res://scripts/raiders/raider_npc.gd")
const RaiderLooks := preload("res://scripts/raiders/raider_mesh.gd")
const FX := preload("res://scripts/combat_fx.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Slots := preload("res://scripts/world_gen/base_fortifications/fort_slots.gd")
const Catalog := preload("res://scripts/survival/food_catalog.gd")

const Role := Stations.Role
const State := Survivor.State

const GOLD := Color("F7B317")
const GREEN := Color("7BC96F")
const RED := Color("FF5A46")
const NAMES: Array[String] = ["Mara", "Eli", "Tess", "Jonah", "Priya", "Owen", "Lena", "Marcus", "Ines", "Caleb", "Noor", "Wade", "Sadie", "Theo", "Rosa", "Finn", "Dalia", "Hank", "Yuki", "Silas"]
const SKINS: Array[String] = ["field", "ember", "bone", "niko", "june", "imani", "rhea", "mina", "tomas", "rowan", "suna", "felix"]

const MOST := 8  # In one compound. Two more than there are beds.
## Seconds between two answers to a beacon, least and most.
const ANSWER := Vector2(150.0, 260.0)
const FIRST_ANSWER := Vector2(35.0, 60.0)
const ROAD_FROM := Vector2(100.0, 170.0)
const FLARE_FROM := Vector2(45.0, 110.0)
const TOO_CLOSE := 45.0  # Nobody should see somebody appear.
const FLARE_WITHIN := 260.0
const FLARE_EVERY := 24.0
const GIVES_UP := 420.0

const MEAL_EVERY := 300.0
const PAY_EVERY := 600.0
const WAGE := 6
const STOCK := 4  # Rations in one of the player's meals.
const TIRES := 100.0 / 480.0
const SLEEPS := {"bunk": 100.0 / 80.0, "dark": 100.0 / 160.0, "ground": 100.0 / 260.0}
const WALKS_OUT := 4.0
const START_RATIONS := 6

const REVIVE_TIME := 2.5
const REVIVE_REACH := 2.3
const TALK_REACH := 2.4
const SPARE_REACH := 2.4
const SET_REACH := 1.35
const BUYOUT := 120
const SPARED_MORALE := 38.0
const BOUGHT_MORALE := 72.0
const MAX_HIT := 40.0
const GRABS := 40.0  # An infected further off than this does not go for a settler.
const SPOTTED_EVERY := 14.0
const SAVE_EVERY := 12.0
const UPKEEP := 0.5

# The yard, as far as walking in it goes.
const CELL := 0.5
const GRID := Rect2i(-26, -22, 53, 50)  # In cells, from the middle of the yard.
const PROBES := 260  # A step.
const GATE_OUT := Vector3(0, 0, 13.4)
const GRID_STALE := 25.0
const CLIMB_COST := 14.0

var world: Node3D
var zone: Node3D
var player: CharacterBody3D
var clan: Node3D
var stations: Stations
var hud: LootHud
var roster: Roster
var settlers: Array[Survivor] = []
var havens: Dictionary[int, Beacon] = {}
var dice := RandomNumberGenerator.new()
var earned := 0  # What quartermasters have taken in since the start.
var owner_name := ""
var answers := true  # Off in a check that wants nobody to turn up by themselves.

var _larders: Dictionary[int, Dictionary] = {}  # Base -> {rations, crops, meal, pay, answer}.
var _grids: Dictionary[int, Dictionary] = {}
var _serial := 0
var _owner := ""
var _upkeep_in := 0.0
var _save_in := SAVE_EVERY
var _dirty := false
var _spot_wait := 0.0
var _helping: Survivor
var _helped := 0.0
var _dress_after := 0
var _took := false
var _after: Dictionary[int, Survivor] = {}
var _gates: Dictionary[int, Array] = {}  # Base -> [seconds until it is shut again, was it locked].


static func boot(host: Node3D, place: Node3D, who: CharacterBody3D) -> Node3D:
	var made := new()
	made.name = "Settlement"
	made.world = host
	made.zone = place
	made.player = who
	made.clan = host.clan_bases
	return made


func _ready() -> void:
	add_to_group("settlement")
	dice.randomize()
	stations = Stations.new(self)
	hud = LootHud.new()
	add_child(hud)
	hud.name = "SettlementPrompt"
	roster = Roster.new()
	roster.town = self
	add_child(roster)
	clan.changed.connect(_mind_havens)
	clan.terminal.roster_asked.connect(func(base: int) -> void: roster.open_for(base))
	clan.terminal.released.connect(_on_given_up)
	_mind_havens()
	restore()


func _exit_tree() -> void:
	save()


# Places. People think in world metres; bodies are where the scene has them.

func world_of(at: Vector3) -> Vector3:
	return zone.to_local(at)


func scene_of(at: Vector3) -> Vector3:
	return zone.to_global(at)


## A place in the yard of a base, in the scene.
func yard(base: int, local: Vector3) -> Vector3:
	return clan.to_global(clan.spot_of(base, local))


func in_yard_space(base: int, at: Vector3) -> Vector3:
	return (clan.bases[base]["frame"] as Transform3D).affine_inverse() * clan.to_local(at)


func in_yard(base: int, at: Vector3) -> bool:
	return base >= 0 and clan.base_at(clan.to_local(at)) == base


func ground_height(at: Vector3) -> float:
	return zone.height_at(at.x, at.z)


func is_solid(at: Vector3) -> bool:
	var local: Vector3 = zone.to_local(at)
	return zone.is_solid(local.x, local.z)


func gap_to_player(at: Vector3) -> float:
	return at.distance_to(player.global_position)


func floor_at(at: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.9, at + Vector3.DOWN * 4.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return (hit["position"] if not hit.is_empty() else at) + Vector3.UP * 0.03


## Under a roof, or inside of something. Only known where the world is solid.
func roofed(at: Vector3) -> bool:
	if not is_solid(at):
		return false
	var ground := scene_of(Vector3(0, ground_height(world_of(at)), 0)).y
	var query := PhysicsRayQueryParameters3D.create(Vector3(at.x, ground + 30.0, at.z), Vector3(at.x, ground - 1.0, at.z), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit["position"].y > ground + 0.9


## The nearest place under the open sky.
func open_spot(at: Vector3) -> Vector3:
	if not roofed(at):
		return at
	for i in range(1, 60):
		var spot := at + Vector3.FORWARD.rotated(Vector3.UP, i * 2.39996) * (1.0 + i * 0.32)
		if not roofed(spot) and not roofed(spot + Vector3(0.7, 0, 0)) and not roofed(spot - Vector3(0.7, 0, 0)):
			return spot
	return at


func clear_line(from: Vector3, to: Vector3, but: Node3D = null) -> bool:
	var skip: Array[RID] = []
	if but is CollisionObject3D:
		skip.append((but as CollisionObject3D).get_rid())
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1, skip)).is_empty()


## The world's floating origin moved.
func shift_world(by: Vector3) -> void:
	for who in settlers:
		if is_instance_valid(who):
			who.global_position += by
			who.hit_from += by
			who.force_update_transform()
	for haven: Beacon in havens.values():
		haven.place()


# Compounds

func _mind_havens() -> void:
	for base: int in clan.base_count():
		if clan.is_mine(base) and not havens.has(base):
			var haven := Beacon.new()
			haven.setup(self, base)
			add_child(haven)
			havens[base] = haven
			_grids.erase(base)
			larder(base)
		elif not clan.is_mine(base) and havens.has(base):
			havens[base].queue_free()
			havens.erase(base)


## The player gave the base up: whoever lived there goes their own way.
func _on_given_up(base: int) -> void:
	for who in people(base):
		_send_off(who)
	_larders.erase(base)
	save()


func larder(base: int) -> Dictionary:
	if not _larders.has(base):
		_larders[base] = {"rations": START_RATIONS, "crops": {}, "meal": MEAL_EVERY, "pay": PAY_EVERY, "answer": dice.randf_range(FIRST_ANSWER.x, FIRST_ANSWER.y)}
	return _larders[base]


func store_crop(base: int, crop: String, many: int) -> void:
	var crops: Dictionary = larder(base)["crops"]
	crops[crop] = int(crops.get(crop, 0)) + many
	_dirty = true


## Meals there are, greens among them.
func rations(base: int) -> int:
	var all := int(larder(base)["rations"])
	for crop: String in Stations.EDIBLE:
		all += int(larder(base)["crops"].get(crop, 0))
	return all


func _eat_one(base: int) -> bool:
	var store := larder(base)
	if store["rations"] > 0:
		store["rations"] -= 1
		return true
	for crop: String in Stations.EDIBLE:
		if int(store["crops"].get(crop, 0)) > 0:
			store["crops"][crop] -= 1
			return true
	return false


## Puts one of the player's meals into the larder.
func stock_meal(base: int) -> bool:
	var kit: Variant = world.survival
	if kit == null:
		return false
	for id: String in Catalog.IDS:
		if kit.satchel.take(id):
			larder(base)["rations"] += STOCK
			kit.save()
			toast("+%d rations in the larder" % STOCK, GREEN)
			_dirty = true
			return true
	toast("No cooked meals on you", RED)
	return false


# People

## Those who belong to a compound and are there, or out with the player from it.
func people(base: int) -> Array[Survivor]:
	return settlers.filter(func(who: Survivor) -> bool: return is_instance_valid(who) and not who.is_queued_for_deletion() and who.base == base and not who.dead and who.resident())


## The same, with those still on their way.
func expected(base: int) -> Array[Survivor]:
	return settlers.filter(func(who: Survivor) -> bool: return is_instance_valid(who) and not who.is_queued_for_deletion() and who.base == base and not who.dead and who.state != State.LEAVING)


func enlist(base: int, at: Vector3, called := "", skin := "") -> Survivor:
	_serial += 1
	var who := Survivor.new()
	who.setup(self, _serial, called if called != "" else _new_name(), skin if skin != "" else SKINS[dice.randi_range(0, SKINS.size() - 1)], base)
	add_child(who)
	who.global_position = at
	settlers.append(who)
	return who


func _new_name() -> String:
	var taken: Array = settlers.filter(func(who: Variant) -> bool: return is_instance_valid(who)).map(func(who: Survivor) -> String: return who.full_name)
	var from := dice.randi_range(0, NAMES.size() - 1)
	for i in NAMES.size():
		var called := NAMES[(from + i) % NAMES.size()]
		if called not in taken:
			return called
	return "%s %d" % [NAMES[from], _serial]


## Somebody answers the beacon on foot. They set out from a point on the road, `far` metres of
## walking away, and come in by the gate.
func come_by_road(base: int, far := 0.0) -> Survivor:
	if far <= 0.0:
		far = dice.randf_range(ROAD_FROM.x, ROAD_FROM.y)
	var way := road_in(base, far)
	for attempt in 6:
		if gap_to_player(scene_of(way[0])) > TOO_CLOSE:
			break
		far += 25.0
		way = road_in(base, far)
	while way.size() > 3 and roofed(scene_of(way[0])):
		way.pop_front()
	var who := enlist(base, floor_at(open_spot(scene_of(way[0]))))
	who.origin = "road"
	who.trek(way)
	toast("Somebody answered. %s is walking in" % who.full_name, GREEN)
	return who


## From `far` metres off to the gate, in world metres: along the nearest road where there is one
## and then over open ground.
func road_in(base: int, far: float) -> Array[Vector3]:
	var gate: Vector3 = clan.spot_of(base, GATE_OUT)
	var roads: Variant = Places.field().roads
	var nearest := -1
	var gap := 140.0
	for i: int in roads.px.size():
		var off := Vector2(roads.px[i] - gate.x, roads.pz[i] - gate.z).length()
		if off < gap:
			gap = off
			nearest = i
	var back: Array[Vector3] = [clan.spot_of(base, Vector3(0, 0, 7.4)), gate]
	if nearest >= 0 and gap < far:
		var long := gap
		var step := 1 if dice.randf() < 0.5 else -1
		var road: int = roads.road_of[nearest]
		if not _along(roads, nearest + step * 4, road):
			step = -step
		var i := nearest
		var last := gate
		while long < far and _along(roads, i, road):
			var out: Vector3 = roads.side(i) * 2.2
			var at := Vector3(roads.px[i] + out.x, 0, roads.pz[i] + out.z)
			at.y = ground_height(at)
			if back.size() > 2:
				long += Vector2(at.x - last.x, at.z - last.z).length()
			back.append(at)
			last = at
			i += step
	if back.size() < 4:
		var out: Vector3 = (gate - clan.spot_of(base, Vector3.ZERO)).slide(Vector3.UP).normalized().rotated(Vector3.UP, dice.randf_range(-0.5, 0.5))
		for i in range(1, ceili(far / 14.0) + 1):
			var at := gate + out * minf(i * 14.0, far)
			at.y = ground_height(at)
			back.append(at)
	back.reverse()
	return back


static func _along(roads: Variant, i: int, road: int) -> bool:
	return i >= 0 and i < roads.px.size() and roads.road_of[i] == road


## Somebody is stuck out there and lights a flare. They stay by it until they are fetched.
func light_flare(base: int, far := 0.0) -> Survivor:
	var middle: Vector3 = clan.spot_of(base, Vector3.ZERO)
	var best := Vector3.INF
	for attempt in 16:
		var out := Vector3.FORWARD.rotated(Vector3.UP, dice.randf() * TAU) * ((far if far > 0.0 else dice.randf_range(FLARE_FROM.x, FLARE_FROM.y)) + 14.0)
		var at := middle + out
		at.y = ground_height(at)
		if zone.in_camp(scene_of(at)) or absf(at.y - middle.y) > 14.0 or roofed(scene_of(at)):
			continue
		if not best.is_finite() or gap_to_player(scene_of(at)) > 25.0:
			best = at
			if gap_to_player(scene_of(at)) > 25.0:
				break
	if not best.is_finite():
		return null
	var who := enlist(base, scene_of(best) + Vector3.UP * 0.05)
	who.origin = "flare"
	who.set_meta(&"until", WorldStimuli.now() + GIVES_UP)
	who.wait_by_flare()
	toast("Red flare! A survivor needs fetching", Color("FF7A5C"))
	return who


## A road flare straight up. It is the player's own kind, so it burns, smokes and draws infected.
func send_up(who: Survivor) -> void:
	if not is_instance_valid(who) or RoadFlare.burning().size() >= RoadFlare.MOST:
		return
	RoadFlare.launch(world, who.global_position + Vector3(0.3, 1.7, 0.0), Vector3(dice.randf_range(-1.0, 1.0), 17.0, dice.randf_range(-1.0, 1.0)), Vector3.UP,
			func(at: Vector3) -> float: return scene_of(Vector3(0, ground_height(world_of(at)), 0)).y)
	Sounds.play("call", who.global_position + Vector3.UP * 1.6)


## Through the gate for the first time, or home again.
func came_in(who: Survivor) -> void:
	if not clan.is_mine(who.base):
		_send_off(who)
		return
	var fresh := not who.has_meta(&"home")
	who.set_meta(&"home", true)
	who.settle()
	_renumber(who.base)
	if fresh:
		who.morale = maxf(who.morale, 62.0) if who.origin in ["road", "flare"] else who.morale
		Sounds.play("join", who.global_position + Vector3.UP)
		toast("%s joined the compound%s" % [who.full_name, "" if who.role != Role.NONE else ". Give them a job"], GREEN)
	_dirty = true


func _send_off(who: Survivor) -> void:
	var out := road_in(who.base, 70.0)
	out.reverse()
	var way := route(who.base, world_of(who.global_position), clan.spot_of(who.base, GATE_OUT))
	way.append_array(out.slice(2))
	who.leave(way)
	_renumber(who.base)
	_dirty = true


func dismiss(who: Survivor) -> void:
	toast("%s left the compound" % who.full_name, GOLD)
	_send_off(who)


func assign(who: Survivor, role: int) -> void:
	who.assign(role)
	_renumber(who.base)
	Sounds.play("ratchet", who.global_position + Vector3.UP)
	toast("%s: %s" % [who.full_name, Stations.title(role)], Stations.job(role)["tint"].lightened(0.25))
	_dirty = true


## Two of a trade do not stand in one another.
func _renumber(base: int) -> void:
	var count := {}
	for who in expected(base):
		who.slot = int(count.get(who.role, 0))
		count[who.role] = who.slot + 1


## A survivor leaves the scene. Infected still know whom they were after.
func forget(who: Survivor) -> void:
	settlers.erase(who)
	if not is_instance_valid(world) or not world.is_inside_tree():
		return
	for body: Node in world.get_children():
		if body is Zombie and body.player == who:
			body.player = null


## A body takes a while to load and to measure for clothes, so never two of them in one frame.
func may_dress() -> bool:
	if Time.get_ticks_msec() < _dress_after:
		return false
	_dress_after = Time.get_ticks_msec() + 120
	return true


func went_down(who: Survivor) -> void:
	toast("%s is down! %d seconds" % [who.full_name, int(who.BLEED)], RED)
	_dirty = true


func died(who: Survivor) -> void:
	toast("%s bled out" % who.full_name, RED)
	for other in people(who.base):
		other.morale = maxf(0.0, other.morale - 14.0)
	_renumber(who.base)
	_dirty = true


func produced(who: Survivor, said: String) -> void:
	_dirty = true
	if gap_to_player(who.global_position) < 40.0:
		hud.toast("%s: %s" % [who.full_name, said], Stations.job(who.role)["tint"].lightened(0.3))


# What keeps them

func has_bunk(who: Survivor) -> bool:
	return bed_of(who) >= 0


func bed_of(who: Survivor) -> int:
	var at := people(who.base).find(who)
	return at if at >= 0 and at < Beacon.BEDS and havens.has(who.base) else -1


func bunk_stand(who: Survivor) -> Vector3:
	var bed := bed_of(who)
	if bed < 0:
		return stations.post(who.base, Role.NONE, who.slot, 0)[0]
	return Vector3(Beacon.BUNK_X[bed / 2] + (0.1 if bed % 2 else -0.55), 0.0, Beacon.BUNK_Z - 1.15)


## On the edge of the lower mattress, looking out.
func bunk_seat(who: Survivor) -> Transform3D:
	var stand := bunk_stand(who)
	return clan.global_transform * (clan.bases[who.base]["frame"] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(stand.x, 0.10, Beacon.BUNK_Z - 0.62))


## How quickly somebody works, by how they are.
func zeal(who: Survivor) -> float:
	return lerpf(0.55, 1.2, who.morale / 100.0) * (1.0 if who.fed else 0.7) * (1.0 if who.paid else 0.8)


func _keep_house(step: float) -> void:
	for base: int in havens:
		var here := people(base)
		var store := larder(base)
		var haven: Beacon = havens[base]
		if haven.on_air:
			_listen_for_answers(base, store, step)
		if here.is_empty():
			continue
		store["meal"] -= step
		if store["meal"] <= 0.0:
			store["meal"] = MEAL_EVERY
			serve_meal(base)
		store["pay"] -= step
		if store["pay"] <= 0.0:
			store["pay"] = PAY_EVERY
			pay_wages(base)
		for who in here:
			_wear_on(who, step)


func _wear_on(who: Survivor, step: float) -> void:
	if who.down:
		return
	var bunk := has_bunk(who)
	var power: bool = clan.powered(who.base)
	if who.state == State.REST:
		if who._arrived:
			who.stamina = minf(100.0, who.stamina + step * float(SLEEPS["bunk" if bunk and power else "dark" if bunk else "ground"]))
			who.health = minf(100.0, who.health + step * 0.35)
	elif who.role != Role.NONE:
		who.stamina = maxf(0.0, who.stamina - step * TIRES * (1.0 if who.fed else 1.4))
		if who.stamina < who.TIRED and not is_instance_valid(who.target):
			who.rest()
	else:
		who.stamina = minf(100.0, who.stamina + step * 0.2)
	if who.fed:
		who.health = minf(100.0, who.health + step * 0.08)
	var wants := 40.0 + (18.0 if who.fed else -32.0) + (18.0 if who.paid else -22.0) + (16.0 if bunk and power else 6.0 if bunk else -12.0)
	who.morale = move_toward(who.morale, clampf(wants, 0.0, 100.0), step * 0.12)
	if who.morale <= WALKS_OUT:
		toast("%s has had enough and is leaving" % who.full_name, RED)
		_send_off(who)


func serve_meal(base: int) -> int:
	var short := 0
	for who in people(base):
		who.fed = _eat_one(base)
		short += int(not who.fed)
	if short > 0:
		toast("The larder is empty: %d went hungry" % short, RED)
	_dirty = true
	return short


func pay_wages(base: int) -> int:
	var due := 0
	var short := 0
	for who in people(base):
		if who.role == Role.NONE:
			who.paid = true
			continue
		who.paid = world.trading != null and world.trading.spend_cash(WAGE)
		due += WAGE if who.paid else 0
		short += int(not who.paid)
	if due > 0:
		toast("Wages paid: $%d" % due, GOLD)
	if short > 0:
		toast("Not enough Cash: %d went unpaid" % short, RED)
	_dirty = true
	return due


func _listen_for_answers(base: int, store: Dictionary, step: float) -> void:
	if not answers or expected(base).size() >= Beacon.BEDS:
		return
	store["answer"] -= step
	if store["answer"] > 0.0:
		return
	store["answer"] = dice.randf_range(ANSWER.x, ANSWER.y)
	var near := gap_to_player(yard(base, Vector3.ZERO)) < FLARE_WITHIN
	if near and dice.randf() < 0.45:
		light_flare(base)
	else:
		come_by_road(base)


# Every step

func _physics_process(delta: float) -> void:
	settlers = settlers.filter(func(who: Variant) -> bool: return is_instance_valid(who) and not who.is_queued_for_deletion())
	_spot_wait = maxf(0.0, _spot_wait - delta)
	for haven: Beacon in havens.values():
		haven.tick(delta)
	for base: int in havens:
		_feel_yard(base, delta)
	_shut_gates(delta)
	_upkeep_in -= delta
	if _upkeep_in <= 0.0:
		_upkeep_in = UPKEEP
		_keep_house(UPKEEP)
		_give_up_waiting()
		if _owner != Save.owner_key(owner_name):
			_change_owner()
	_save_in -= delta
	if _save_in <= 0.0:
		_save_in = SAVE_EVERY
		if _dirty:
			save()


func _give_up_waiting() -> void:
	for who in settlers:
		if who.state == State.DISTRESS and not who.down and WorldStimuli.now() > float(who.get_meta(&"until", INF)):
			who.queue_free()


# Ways through the yard

## Forget how the yard lies and feel it out anew.
func feel_out(base: int) -> void:
	if _grids.has(base) and _grids[base]["ready"]:
		_grids[base]["age"] = GRID_STALE


## One flat grid for each yard, probed a few cells a step so that it never costs a frame.
func _feel_yard(base: int, delta: float) -> void:
	var middle := yard(base, Vector3.ZERO)
	if gap_to_player(middle) > 70.0 or not is_solid(middle) or expected(base).is_empty():
		return
	if not _grids.has(base):
		_grids[base] = {"ready": false, "next": 0, "age": 0.0, "draft": _blank_grid(), "grid": null}
	var row: Dictionary = _grids[base]
	if row["next"] < 0:
		row["age"] += delta
		if row["age"] < GRID_STALE:
			return
		row["next"] = 0
		row["draft"] = _blank_grid()
	var shape := CylinderShape3D.new()
	shape.radius = 0.36
	shape.height = 1.2
	var above := CylinderShape3D.new()
	above.radius = 0.3
	above.height = 1.6
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1
	var turn: Transform3D = clan.global_transform * (clan.bases[base]["frame"] as Transform3D)
	var space := get_world_3d().direct_space_state
	var draft: AStarGrid2D = row["draft"]
	var total := GRID.size.x * GRID.size.y
	for k in PROBES:
		var n: int = row["next"]
		if n >= total:
			row["grid"] = draft
			row["ready"] = true
			row["next"] = -1
			row["age"] = 0.0
			return
		row["next"] = n + 1
		var cell := GRID.position + Vector2i(n % GRID.size.x, n / GRID.size.x)
		# Within the walls, and out through the gate. Never round the outside.
		if absi(cell.x) > 23 or cell.y < -21 or cell.y > 20 and absi(cell.x) > 5:
			draft.set_point_solid(cell, true)
			continue
		query.transform = turn * Transform3D(Basis.IDENTITY, Vector3(cell.x * CELL, 0.98, cell.y * CELL))
		if space.intersect_shape(query, 1).is_empty():
			continue
		# Something is there. Over a crate they climb, if there is no other way.
		query.shape = above
		query.transform = turn * Transform3D(Basis.IDENTITY, Vector3(cell.x * CELL, 2.05, cell.y * CELL))
		if space.intersect_shape(query, 1).is_empty():
			draft.set_point_weight_scale(cell, CLIMB_COST)
		else:
			draft.set_point_solid(cell, true)
		query.shape = shape


static func _blank_grid() -> AStarGrid2D:
	var grid := AStarGrid2D.new()
	grid.region = GRID
	grid.cell_size = Vector2.ONE * CELL
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	return grid


func grid_of(base: int) -> AStarGrid2D:
	return _grids[base]["grid"] if _grids.has(base) and _grids[base]["ready"] else null


func way_is_laid(base: int, at: Vector3) -> bool:
	return grid_of(base) != null and in_yard(base, at)


## Is there something low to climb over here?
func low_at(base: int, at: Vector3) -> bool:
	var grid := grid_of(base)
	if grid == null:
		return false
	var spot := in_yard_space(base, at)
	var cell := Vector2i(roundi(spot.x / CELL), roundi(spot.z / CELL))
	return grid.is_in_boundsv(cell) and not grid.is_point_solid(cell) and grid.get_point_weight_scale(cell) > 1.0


## The free cell nearest to a place in the yard's own space.
func _free_cell(grid: AStarGrid2D, spot: Vector3) -> Vector2i:
	var middle := Vector2i(roundi(spot.x / CELL), roundi(spot.z / CELL))
	middle = middle.clamp(GRID.position, GRID.end - Vector2i.ONE)
	var best := Vector2i(9999, 9999)
	var best_gap := INF
	for reach in 7:
		for dx in range(-reach, reach + 1):
			for dy in range(-reach, reach + 1):
				var cell := middle + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) != reach or not grid.is_in_boundsv(cell) or grid.is_point_solid(cell) or grid.get_point_weight_scale(cell) > 1.0:
					continue
				var gap := Vector2(cell.x * CELL - spot.x, cell.y * CELL - spot.z).length()
				if gap < best_gap:
					best_gap = gap
					best = cell
		if best_gap < reach * CELL:
			break
	return best


func free_spot(base: int, at: Vector3) -> Vector3:
	var grid := grid_of(base)
	if grid == null:
		return Vector3.INF
	var spot := in_yard_space(base, at)
	var cell := _free_cell(grid, spot)
	return yard(base, Vector3(cell.x * CELL, spot.y, cell.y * CELL)) if cell.x < 9999 else Vector3.INF


static func _on_grid(spot: Vector3) -> bool:
	return absf(spot.x) < 12.4 and spot.z > -11.0 and spot.z < 13.7


## From one place to another, both in world metres, by the gate where the walls are between them.
func route(base: int, from: Vector3, to: Vector3) -> Array[Vector3]:
	var back := (clan.bases[base]["frame"] as Transform3D).affine_inverse()
	var a := back * from
	var b := back * to
	var made: Array[Vector3] = []
	var inside_a := _on_grid(a)
	var inside_b := _on_grid(b)
	if not inside_a and inside_b:
		# Round the walls to the gate.
		if a.z < -11.0 and absf(a.x) < 15.0:
			made.append(Vector3(15.0 * (signf(a.x) if a.x != 0.0 else 1.0), 0, -14.0))
		if a.z < 12.0:
			made.append(Vector3(15.0 * (signf(a.x) if a.x != 0.0 else 1.0), 0, 14.5))
		made.append(GATE_OUT)
		a = GATE_OUT
	elif inside_a and not inside_b:
		made.append_array(_across(base, a, GATE_OUT))
		if b.z < 12.0:
			made.append(Vector3(15.0 * (signf(b.x) if b.x != 0.0 else 1.0), 0, 14.5))
		made.append(b)
	if inside_a and inside_b or inside_b:
		made.append_array(_across(base, a, b))
	elif not inside_a:
		made.append(b)
	var frame: Transform3D = clan.bases[base]["frame"]
	var out: Array[Vector3] = []
	for spot in made:
		out.append(frame * spot)
	return out


func _across(base: int, a: Vector3, b: Vector3) -> Array[Vector3]:
	var grid := grid_of(base)
	if grid == null:
		return [b]
	var from := _free_cell(grid, a)
	var to := _free_cell(grid, b)
	if from.x > 9000 or to.x > 9000:
		return [b]
	var cells := grid.get_id_path(from, to, true)
	var made: Array[Vector3] = []
	for i in cells.size():
		# Only where it turns.
		if i > 0 and i < cells.size() - 1 and cells[i] - cells[i - 1] == cells[i + 1] - cells[i]:
			continue
		made.append(Vector3(cells[i].x * CELL, 0, cells[i].y * CELL))
	if cells.size() > 1:
		made.remove_at(0)
	return made


## Can somebody walk there from the gate?
func reachable(base: int, spot: Vector3) -> bool:
	var way := _across(base, GATE_OUT, spot)
	return grid_of(base) != null and not way.is_empty() and Vector2(way[-1].x - spot.x, way[-1].z - spot.z).length() < 1.1


## People of the compound open the gate for themselves, and shut it behind them.
func mind_gate(who: Survivor) -> void:
	var forts: Node3D = clan.fortifications
	if forts == null or who.state == State.DISTRESS:
		return
	var gate: Variant = forts.gate_of(who.base)
	if gate == null or gate.hp <= 0.0 or gate.global_position.distance_to(who.global_position) > 2.6:
		return
	if gate.shut():
		_gates[who.base] = [2.5, gate.locked]
		gate.locked = false
		gate.set_open(true)
		feel_out(who.base)
	elif _gates.has(who.base):
		_gates[who.base][0] = 2.5


func _shut_gates(delta: float) -> void:
	for base: int in _gates.keys():
		_gates[base][0] -= delta
		if _gates[base][0] > 0.0:
			continue
		var gate: Variant = clan.fortifications.gate_of(base)
		if gate and gate.open:
			gate.set_open(false)
			gate.set_locked(_gates[base][1])
		_gates.erase(base)


# The tower

func tower_foot(base: int) -> Vector3:
	return Slots.TOWER + Vector3(0, 0, 1.95) if clan.fortifications and clan.fortifications.tower_of(base) else Vector3.INF


func deck_height(_base: int) -> float:
	return Slots.TOWER_TALL + 0.1


func deck(base: int) -> Vector3:
	return clan.fortifications.tower_of(base).deck_at() - Vector3.UP * 0.11


# Trouble

func is_dead(body: Variant) -> bool:
	return not is_instance_valid(body) or not body.is_inside_tree() or body.get("dead") == true


func _foes() -> Array[Node3D]:
	var found: Array[Node3D] = []
	for zombie: Node3D in world._zombies.values():
		if not is_dead(zombie):
			found.append(zombie)
	var here := world.get_node_or_null("Raiders")
	if here:
		for raider: Variant in here.raiders:
			if not is_dead(raider):
				found.append(raider)
	return found


func danger_near(at: Vector3, reach: float) -> Node3D:
	var best: Node3D = null
	for body in _foes():
		var gap := body.global_position.distance_to(at)
		if gap < reach and not body.get("asleep"):
			reach = gap
			best = body
	return best


func _armed() -> bool:
	return world.is_keeper and not Net.using_dedicated


## The nearest one that a guard really sees.
func pick_foe(who: Survivor) -> Node3D:
	if not _armed():
		return null
	var sight := lerpf(who.SIGHT, who.NIGHT_SIGHT, WorldStimuli.darkness) * WorldStimuli.sight
	var rows: Array[Array] = []
	for body in _foes():
		var gap := body.global_position.distance_to(who.global_position)
		var reach := sight * (0.45 if body.get("asleep") else 1.0)
		if clan.powered(who.base) and in_yard(who.base, body.global_position):
			reach = maxf(reach, 40.0)
		if gap < reach:
			rows.append([gap * (0.75 if body == who.target else 1.0), body])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for row in rows.slice(0, 6):
		var body: Node3D = row[1]
		if clear_line(who.eye(), Raider.chest_of(body), body):
			if body != who.target:
				_call_out(who, body)
			return body
	return null


func _call_out(who: Survivor, body: Node3D) -> void:
	if _spot_wait > 0.0 or gap_to_player(who.global_position) > 120.0:
		return
	_spot_wait = SPOTTED_EVERY
	var way := (body.global_position - who.global_position).slide(Vector3.UP)
	var compass: Array[String] = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	Sounds.play("call", who.global_position + Vector3.UP * 1.6)
	toast("%s: %s, %s, %d m" % [who.full_name, "Infected" if body is Zombie else "Raiders", compass[posmod(roundi(atan2(way.x, -way.z) / (PI * 0.25)), 8)], roundi(way.length())], RED)


## The latest loud thing within a guard's hearing, in the scene, or INF.
func news_for(who: Survivor) -> Vector3:
	var best := Vector3.INF
	var rank := 0
	var now := WorldStimuli.now()
	for noise: WorldStimuli.Stimulus in WorldStimuli._sounds + WorldStimuli._lures.values():
		if noise.until <= now or noise.source == who.get_instance_id() or noise.kind in [WorldStimuli.Kind.HUM, WorldStimuli.Kind.GLOW, WorldStimuli.Kind.RADIO, WorldStimuli.Kind.TOOLS]:
			continue
		if noise.position.distance_to(who.global_position) < WorldStimuli.reach_of(noise) and int(noise.priority) > rank:
			rank = int(noise.priority)
			best = noise.position
	return best


## One round on its way: it stops at whoever or whatever comes first. Returns where.
func trace(who: Survivor, from: Vector3, way: Vector3, reach: float) -> Vector3:
	var foes := _foes()
	var skip: Array[RID] = []
	for body in foes:
		if body is CollisionObject3D:
			skip.append((body as CollisionObject3D).get_rid())
	var wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * reach, 1, skip))
	var stop: Vector3 = wall["position"] if not wall.is_empty() else from + way * reach
	var met: Node3D = null
	var best := from.distance_to(stop)
	for body in foes:
		var tall := 1.1 if body.get("crawling") == true or body.get("crouched") == true else 1.62
		var near := Geometry3D.get_closest_points_between_segments(from, stop, body.global_position + Vector3.UP * minf(0.3, tall * 0.3), body.global_position + Vector3.UP * tall)
		if near[0].distance_to(near[1]) < 0.32 and from.distance_to(near[0]) < best:
			best = from.distance_to(near[0])
			met = body
	var end := from + way * best
	if met is Zombie:
		who.hits += int(hurt_infected(met, who.ROUND, who))
	elif met is Raider and not met.replica:
		who.hits += 1
		FX.blood(world, end, way, 5)
		world.get_node("Raiders").hurt_raider(met, who.ROUND, Zombie.Zone.BODY, who)
	elif not wall.is_empty():
		var thing: Node = wall["collider"]
		if thing.is_in_group("breakable") and thing.has_method("strike") and not in_yard(who.base, end):
			thing.strike(end, way, who.ROUND, &"shot")
		if gap_to_player(end) < 60.0:
			FX.impact(world, end, wall["normal"], thing, way)
	return end


func guard_fired(who: Survivor) -> void:
	world._hear_shot(who, false)


## The same steps as the world's own `_land_hit`, but no player gets the credit.
func hurt_infected(zombie: Zombie, amount: float, by: Survivor) -> bool:
	var id: int = zombie.arena_id
	if zombie.dead or world._zombies.get(id) != zombie:
		return false
	zombie.hit_from = by.global_position
	zombie.hit_by = by._weapon
	zombie.provoke(by)
	if not zombie.take_hit(minf(amount, MAX_HIT), Zombie.Zone.BODY):
		return true
	_after.erase(id)
	world._zombies.erase(id)
	var pack := int(zombie.get_meta("pack"))
	world._packs[pack]["left"] -= 1
	world._note_hotspot_clear(pack)
	if not Net.peers.is_empty():
		world._deaths.append([id, 0, Zombie.Zone.BODY, int(zombie.died_hard)])
		world._send_clock = minf(world._send_clock, 0.03)
	return true


## The world, and then the raiders, have told every infected whom it is after. Those with a
## settler nearer go for the settler instead.
func retarget(zombies: Dictionary) -> void:
	if Net.using_dedicated or settlers.is_empty():
		return
	for id: int in zombies:
		var zombie: Zombie = zombies[id]
		if zombie.dead or zombie.is_called():
			continue
		var best: Survivor = null
		var best_gap := GRABS
		for who in settlers:
			if not is_instance_valid(who) or who.is_down() or who.on_deck() and zombie.player != null:
				continue
			var gap := who.global_position.distance_to(zombie.global_position) * (0.8 if _after.get(id) == who else 1.0)
			if gap < best_gap:
				best_gap = gap
				best = who
		if best and (zombie.player == null or best_gap < zombie.player.global_position.distance_to(zombie.global_position)):
			zombie.player = best
			_after[id] = best
		else:
			_after.erase(id)


# Downed raiders

func _home() -> int:
	var best := -1
	var best_gap := INF
	for base: int in havens:
		var gap := gap_to_player(yard(base, Vector3.ZERO))
		if gap < best_gap and expected(base).size() < MOST:
			best_gap = gap
			best = base
	return best


## Lets a downed raider live, for nothing or for Cash, and takes them on. Says why not, or "".
func turn_raider(raider: Node3D, role: int, pay: bool) -> String:
	if not is_instance_valid(raider) or raider.spare_left <= 0.0:
		return "Too late for this one"
	var base := _home()
	if base < 0:
		return "You need a compound with room for them"
	if pay and (world.trading == null or not world.trading.spend_cash(BUYOUT)):
		return "You need $%d" % BUYOUT
	var at: Vector3 = raider.global_position
	var look: String = RaiderLooks.outfit(raider.role, raider.number)["skin"]
	world.get_node("Raiders").take_spared(raider)
	var who := enlist(base, floor_at(at), "", look)
	who.origin = "bought" if pay else "spared"
	who.role = role
	who.health = 45.0
	who.morale = BOUGHT_MORALE if pay else SPARED_MORALE
	who.stamina = 70.0
	who.wear()
	if in_yard(base, at):
		came_in(who)
	else:
		who.follow()
		toast("%s will follow you home" % who.full_name, GREEN)
	Sounds.play("coins" if pay else "bandage", at + Vector3.UP * 0.5)
	_dirty = true
	return ""


# Helping

func medicine() -> String:
	if world.survival and world.survival.satchel.bandages > 0:
		return "bandage"
	if world.logistics and world.logistics.pack.count("medkit") > 0:
		return "medkit"
	return ""


func _spend_medicine() -> String:
	var what := medicine()
	if what == "bandage":
		world.survival.satchel.take_bandage()
		world.survival.save()
	elif what == "medkit":
		world.logistics.pack.spend("medkit")
		world.logistics._changed()
	return what


func revive(who: Survivor) -> bool:
	if not is_instance_valid(who) or not who.down or who.dead:
		return false
	var used := _spend_medicine()
	if used == "":
		return false
	who.revive(35.0 if used == "bandage" else 75.0)
	Sounds.play("bandage", who.global_position + Vector3.UP * 0.5)
	toast("%s is back up" % who.full_name, GREEN)
	_dirty = true
	return true


## Treats somebody who is hurt but on their feet.
func treat(who: Survivor) -> bool:
	if who.down or who.health >= 99.0:
		return false
	var used := _spend_medicine()
	if used == "":
		toast("No bandage or medkit on you", RED)
		return false
	who.health = minf(100.0, who.health + (30.0 if used == "bandage" else 70.0))
	Sounds.play("bandage", who.global_position + Vector3.UP)
	_dirty = true
	return true


## An armor plate out of the Clan Stash.
func give_plate(who: Survivor) -> bool:
	if who.plated:
		return false
	if int(clan.stash.supplies.get("armor", 0)) < 1:
		toast("No armor in the Clan Stash", RED)
		return false
	clan.stash.supplies["armor"] = int(clan.stash.supplies["armor"]) - 1
	clan.stash.save_stash()
	who.plated = true
	who.morale = minf(100.0, who.morale + 6.0)
	toast("%s puts the plate on" % who.full_name, GREEN)
	_dirty = true
	return true


func set_beacon(base: int, on: bool) -> bool:
	if not havens.has(base):
		return false
	if not havens[base].broadcast(on):
		toast("The shortwave needs compound power", RED)
		return false
	toast("Beacon on the air. Survivors and raiders can hear it" if on else "Beacon off the air", GOLD)
	_dirty = true
	return true


# The key

func ui_open() -> bool:
	return roster.visible


func offered() -> String:
	return hud.offered()


func toast(words: String, tint: Color) -> void:
	hud.toast(words, tint)


func _facing(at: Vector3, share: float) -> bool:
	var out := (at - player.global_position).slide(Vector3.UP)
	var ahead := Vector3(-sin(player.look_yaw), 0, -cos(player.look_yaw))
	return out.length() < 0.5 or out.normalized().dot(ahead) > share


func _nearest(reach: float, which: Callable) -> Survivor:
	var best: Survivor = null
	for who in settlers:
		if is_instance_valid(who) and not who.dead and which.call(who):
			var gap := gap_to_player(who.global_position)
			if gap < reach:
				reach = gap
				best = who
	return best


## Every frame, before anything else that wants the key. True if it goes no further.
func tick(free: bool, key: String, pressed: bool) -> bool:
	if _took:
		_took = false
		pressed = false
	if roster.visible:
		hud.offer("", "")
		_helping = null
		if pressed:
			roster.close()
		return true
	if not free or player.dying or player.health <= 0.0:
		hud.offer("", "")
		_helping = null
		return false
	var hurt := _nearest(REVIVE_REACH, func(who: Survivor) -> bool: return who.down)
	if hurt:
		if medicine() == "":
			hud.offer(key, "%s needs a bandage or a medkit" % hurt.full_name, RED)
			_helping = null
		else:
			_helping = hurt
			hud.offer(key, "Hold to revive %s   %d%%   (%s)" % [hurt.full_name, roundi(_helped / REVIVE_TIME * 100.0), medicine()], RED)
		return true
	_helping = null
	var raiders := world.get_node_or_null("Raiders")
	var beaten: Node3D = raiders.spareable_near(SPARE_REACH) if raiders else null
	# What they dropped lies beside them, and is searched first.
	if beaten and raiders.pack_near() == null:
		hud.offer(key, "Spare %s   %d s" % [beaten.title(), ceili(beaten.spare_left)], GOLD)
		if pressed:
			roster.open_raider(beaten)
		return true
	var waiting := _nearest(TALK_REACH + 0.4, func(who: Survivor) -> bool: return who.state == State.DISTRESS)
	if waiting:
		hud.offer(key, "Lead %s home" % waiting.full_name, GREEN)
		if pressed:
			waiting.follow()
			Sounds.play("join", waiting.global_position + Vector3.UP)
			toast("%s follows you. Get them to the compound" % waiting.full_name, GREEN)
		return true
	# Somebody at work is only in the way of the station when really looked at.
	var near := _nearest(TALK_REACH, func(who: Survivor) -> bool: return (who.resident() or who.state == State.ESCORT) and _facing(who.global_position, 0.93))
	if near:
		hud.offer(key, "Talk to %s  ·  %s" % [near.full_name, near.title()], Stations.job(near.role)["tint"].lightened(0.3))
		if pressed:
			roster.open_person(near)
		return true
	for base: int in havens:
		var desk: Vector3 = havens[base].desk()
		if gap_to_player(desk) < SET_REACH and _facing(havens[base].radio.global_position, 0.7):
			hud.offer(key, "Shortwave Radio  ·  %s" % ("ON AIR" if havens[base].on_air else "Compound Roster"), GOLD)
			if pressed:
				roster.open_for(base)
			return true
	hud.offer("", "")
	return false


func _process(delta: float) -> void:
	if is_instance_valid(_helping) and _helping.down and Input.is_action_pressed("interact"):
		_helped += delta
		if _helped >= REVIVE_TIME:
			_helped = 0.0
			revive(_helping)
			_helping = null
			_took = true
	else:
		_helped = 0.0


# For the radio's own list of calls.

func flares() -> Array[Vector3]:
	var found: Array[Vector3] = []
	for who in settlers:
		if is_instance_valid(who) and who.state == State.DISTRESS and not who.dead:
			found.append(world_of(who.global_position))
	return found


# On disk

func _change_owner() -> void:
	# The old name's people were saved as they went; these are somebody else's.
	for who in settlers.duplicate():
		who.queue_free()
	settlers.clear()
	_larders.clear()
	_mind_havens()
	restore()


func save() -> bool:
	_dirty = false
	return Save.write(_owner if _owner != "" else Save.owner_key(owner_name), pack_state())


func pack_state() -> Dictionary:
	var rows: Array = []
	for who in settlers:
		if not is_instance_valid(who) or who.is_queued_for_deletion() or who.dead or not who.has_meta(&"home") or who.state == State.LEAVING:
			continue
		rows.append({"name": who.full_name, "skin": who.skin, "role": Stations.job(who.role)["key"], "base": String(clan.bases[who.base]["id"]),
			"health": snappedf(who.health, 0.1), "stamina": snappedf(who.stamina, 0.1), "morale": snappedf(who.morale, 0.1),
			"plated": who.plated, "fed": who.fed, "paid": who.paid, "origin": who.origin})
	var stores := {}
	for base: int in _larders:
		var kept: Dictionary = _larders[base].duplicate(true)
		kept["on_air"] = havens.has(base) and havens[base].on_air
		stores[String(clan.bases[base]["id"])] = kept
	return {"people": rows, "larders": stores}


func restore() -> void:
	_owner = Save.owner_key(owner_name)
	load_state(Save.read(_owner))


## Nothing in a file is taken on trust.
func load_state(data: Dictionary) -> void:
	var stores: Variant = data.get("larders")
	if stores is Dictionary:
		for id: Variant in stores:
			var base: int = clan.index_of(StringName(str(id)))
			if base < 0 or not clan.is_mine(base) or stores[id] is not Dictionary:
				continue
			var from: Dictionary = stores[id]
			var store := larder(base)
			store["rations"] = int(Save.number(from, "rations", START_RATIONS, 0, 999))
			store["meal"] = Save.number(from, "meal", MEAL_EVERY, 1.0, MEAL_EVERY)
			store["pay"] = Save.number(from, "pay", PAY_EVERY, 1.0, PAY_EVERY)
			store["answer"] = Save.number(from, "answer", ANSWER.x, 1.0, ANSWER.y)
			if from.get("crops") is Dictionary:
				for crop: String in Stations.Crops.IDS:
					store["crops"][crop] = int(Save.number(from["crops"], crop, 0, 0, 999))
			if from.get("on_air") == true and havens.has(base):
				havens[base].broadcast(true)
	var rows: Variant = data.get("people")
	if rows is not Array:
		return
	for row: Variant in rows:
		if row is not Dictionary:
			continue
		var base: int = clan.index_of(StringName(str(row.get("base", ""))))
		if base < 0 or not clan.is_mine(base) or expected(base).size() >= MOST:
			continue
		var called := str(row.get("name", "")).strip_edges().left(20)
		var look := str(row.get("skin", ""))
		var who := enlist(base, yard(base, Vector3(-4.0 + settlers.size() % 5 * 1.2, 0.05, -9.75)), called, look if RaiderLooks.Crew.CREW.has(look) else "")
		for role: int in Stations.JOBS:
			if Stations.JOBS[role]["key"] == str(row.get("role", "")):
				who.role = role
		who.health = Save.number(row, "health", 100.0, 20.0, 100.0)
		who.stamina = Save.number(row, "stamina", 100.0, 0.0, 100.0)
		who.morale = Save.number(row, "morale", 60.0, 10.0, 100.0)
		who.plated = row.get("plated") == true
		who.fed = row.get("fed") != false
		who.paid = row.get("paid") != false
		who.origin = str(row.get("origin", "road")).left(10)
		who.set_meta(&"home", true)
		who.settle()
		_renumber(base)
