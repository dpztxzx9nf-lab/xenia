extends Node3D
## The animals of the open world: deer, elk, bison and all else that grazes, wolves and the other
## hunters, the infected ones along the forested edges, bears, boars, small game, birds on the ground, on
## the water, along the wires and high up, and the stray dogs, several of which may come along for good.
##
## Animals are raised round the player and let go behind them; wildlife_spawns.gd says where they live,
## and it is the same for everybody. With friends about, wild_share.gd has one game think for each herd
## and the others follow. Only the game that runs the zombies lets wolves hurt them.
##
## This node lies over the zone, so a place in here is a place in world metres. open_world.gd
## makes it, asks it for the key, and passes on what the player's weapons hit.

const Aim := preload("res://scripts/aim_use.gd")
const Spawns := preload("res://scripts/wildlife/wildlife_spawns.gd")
const Animal := preload("res://scripts/wildlife/wild_animal.gd")
const Deer := preload("res://scripts/wildlife/wildlife_deer.gd")
const Wolf := preload("res://scripts/wildlife/wildlife_wolf.gd")
const Infected := preload("res://scripts/wildlife/wildlife_infected.gd")
const Bear := preload("res://scripts/wildlife/wildlife_bear.gd")
const Boar := preload("res://scripts/wildlife/wildlife_boar.gd")
const Rabbit := preload("res://scripts/wildlife/wildlife_rabbit.gd")
const Bull := preload("res://scripts/wildlife/wildlife_bull.gd")
const Hunter := preload("res://scripts/wildlife/wildlife_hunter.gd")
const Fowl := preload("res://scripts/wildlife/wildlife_fowl.gd")
const Soarer := preload("res://scripts/wildlife/wildlife_soarer.gd")
const Share := preload("res://scripts/wildlife/wild_share.gd")
const Shapes := preload("res://scripts/wildlife/wild_shapes.gd")
const Birds := preload("res://scripts/wildlife/bird_body.gd")
const Food := preload("res://scripts/survival/food_catalog.gd")
const Goods := preload("res://scripts/wildlife/hunt_goods.gd")
const Bird := preload("res://scripts/wildlife/wildlife_bird.gd")
const Dog := preload("res://scripts/wildlife/companion_dog.gd")
const Breeds := preload("res://scripts/wildlife/dog_breeds.gd")
const Body := preload("res://scripts/wildlife/dog_body.gd")
const Rails := preload("res://scripts/tunnel_transit/transit_sites.gd")
const DogPack := preload("res://scripts/wildlife/dog_pack.gd")
const DogGuests := preload("res://scripts/wildlife/dog_guests.gd")
const Builder := preload("res://scripts/wildlife/wildlife_mesh_builder.gd")
const Audio := preload("res://scripts/wildlife/wildlife_audio.gd")
const Save := preload("res://scripts/wildlife/wildlife_save.gd")
const Hunt := preload("res://scripts/wildlife/hunt.gd")
const SkillTrees := preload("res://scripts/progression/skill_trees.gd")
const Cue := preload("res://scripts/wildlife/wildlife_hud.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Kind := WorldStimuli.Kind

const WAKE := 236.0  # Just out of sight.
const SLEEP := 290.0
const BIRD_WAKE := 170.0
const BIRD_SLEEP := 240.0
const STRAY_WAKE := 150.0
const MOST_DEER := 16
const MOST_WOLVES := 7
const MOST_INFECTED := 6
const MOST_BEARS := 2
const MOST_BOARS := 6
const MOST_RABBITS := 6
const MOST_GRAZERS := 18
const MOST_HUNTERS := 4
const MOST_FOWL := 18
const MOST_SOARERS := 8
const SMALL_WAKE := 95.0  # Nobody sees a rabbit further off than this.
const MOST_FLOCKS := 18
const REGROW := 900.0  # Seconds before a hunted herd is whole again.
const UNASKED := 0.12  # Seconds without a question before the prompt is put away.
const LOOK_EVERY := 0.5
const SKY_EVERY := 1.5
const RIPE := 25.0  # Seconds before the vultures have found something dead.
const REACH := 2.4
const HOLD := 0.4  # Seconds on the key that make it a pat instead of a word.
const SAVE_EVERY := 20.0
const MOST_MEAT := 999  # How much is taken along goes by weight, see food_satchel.gd.
const COOKED_HEALS := 35.0
const MEAT_TINT := Color("E2705A")
const GREEN := Color("6FE07F")
const RAM_SPEED := 6.0
const BANDAGE := 50.0  # Of a dog's health.

## Noises that an animal gets used to: lamps, machines that hum, people at work, a radio.
const TAME: Array[int] = [Kind.GLOW, Kind.HUM, Kind.TOOLS, Kind.RADIO]

var world: Node
var zone: Node3D
var player: CharacterBody3D
## Off, the animals only threaten.
var own_health := true
var dice := RandomNumberGenerator.new()

## Where the player is, in world metres.
var here := Vector3.ZERO
var deer: Array[Node3D] = []
var wolves: Array[Node3D] = []
var infected: Array[Node3D] = []
var bears: Array[Node3D] = []
var boars: Array[Node3D] = []
var rabbits: Array[Node3D] = []  # And the other small ones.
var grazers: Array[Node3D] = []  # Every herd but the deer.
var hunters: Array[Node3D] = []  # Coyotes, foxes and cougars.
var fowl: Array[Node3D] = []
var soarers: Array[Node3D] = []
var share := Share.new(self)
var hunt := Hunt.new(self)
var flocks: Array[Dictionary] = []  # {key, birds, fence}
var strays: Array[Node3D] = []
var carcasses: Array[Node3D] = []
## All dogs that are kept, and what they know together.
var crew := DogPack.new(self)
var pack: Array[Node3D]:
	get:
		return crew.dogs
## The one that has been here longest, or null.
var companion: Dog:
	get:
		return crew.dogs[0] if not crew.dogs.is_empty() and is_instance_valid(crew.dogs[0]) else null
var guests: DogGuests  # The dogs of friends.
var raw_meat := 0
var cooked_meat := 0
var hides := 0
var pelts: Dictionary[String, int] = {}  # Those not sold yet, by their name in hunt_goods.gd.
var mixed_meat := false  # Some of it is not venison.
var prompt: LootHud
var cue: Cue

var _groups: Dictionary[Vector3i, Array] = {}  # The herds and packs that are up.
var _culled: Dictionary[Vector3i, Array] = {}  # [how many were shot, until when]
var _perches: Dictionary[Vector2i, bool] = {}  # Squares already looked at.
var _births: Array[Dictionary] = []  # Those of a herd that are still to come, one a frame.
var _sorts: Array = Spawns.SORTS.keys()
var _to_draw: Array = []  # Bodies that are still to be made, so that no herd stops the game.
var _drawing := {}
var _dead_near: Array[Vector3] = []  # Where the infected are.
var _dead_wait := 0.0
var _sky_wait := 3.0
var _look_wait := 0.0
var _bird_wait := 0.0
var _save_wait := SAVE_EVERY
var _fires: Array[Vector3] = []
var _fire_wait := 0.0
var _query := PhysicsRayQueryParameters3D.new()
var _pressing := false
var _held := 0.0
var _unasked := 0.0  # Seconds since anyone asked for the key.
var _listening := 0  # Which flocks listen in this frame.
var _loose := true  # Off, nothing wild is raised by itself. For checks.


## In a game that is played.
static func boot(host: Node, live_zone: Node3D, who: CharacterBody3D) -> Node3D:
	var made := new()
	made.name = "Wildlife"
	made.world = host
	made.zone = live_zone
	made.player = who
	return made


func _ready() -> void:
	global_transform = zone.global_transform
	dice.randomize()
	_query.collision_mask = 1
	prompt = LootHud.new()
	add_child(prompt)
	prompt.name = "WildlifePrompt"
	cue = Cue.new()
	add_child(cue)
	Audio.warm()
	_list_bodies()
	add_child(hunt)
	guests = DogGuests.new(self)
	add_child(guests)
	here = to_local(player.global_position)
	if world.get("forts"):
		world.forts.kitchen = self
	restore()


func _exit_tree() -> void:
	if _drawing.has("task"):
		WorkerThreadPool.wait_for_task_completion(_drawing["task"])
		_drawing = {}
	save()
	Builder.clear()
	Body.clear()
	Audio.clear()


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()
	hunt.shift_world(by)


func _process(delta: float) -> void:
	# The world asks some twenty times a second. One slow frame is not a silence.
	_unasked += minf(delta, 0.05)
	if _unasked > UNASKED:
		prompt.offer("", "")
		_pressing = false
	advance(delta)
	cue.present(delta, here, player_view())
	_save_wait -= delta
	if _save_wait <= 0.0:
		save()


## Everything that lives, a moment further on.
func advance(delta: float) -> void:
	here = to_local(player.global_position)
	_look_wait -= delta
	if _look_wait <= 0.0:
		_look_wait = LOOK_EVERY
		_raise_near()
	_bird_wait -= delta
	if _bird_wait <= 0.0:
		_bird_wait = 0.12
		_raise_perch()
		_mind_flocks()
	_sky_wait -= delta
	if _sky_wait <= 0.0:
		_sky_wait = SKY_EVERY
		_mind_sky()
		_mind_bitten()
	_draw_ahead()
	if not _births.is_empty():
		_bear(_births.pop_front())
	for herd: Array[Node3D] in wild_herds() + [carcasses, strays]:
		for i in range(herd.size() - 1, -1, -1):
			var animal: Variant = herd[i]
			if not is_instance_valid(animal) or animal.is_queued_for_deletion():
				herd.remove_at(i)
			else:
				animal.tick(delta)
	for i in range(soarers.size() - 1, -1, -1):
		if not is_instance_valid(soarers[i]) or soarers[i].is_queued_for_deletion():
			soarers.remove_at(i)
		else:
			soarers[i].tick(delta)
	share.tick(delta)
	hunt.tick(delta)
	crew.tick(delta)
	for dog: Dog in crew.dogs.duplicate():
		if is_instance_valid(dog):
			dog.tick(delta)
	for flock in flocks:
		for bird: Bird in flock["birds"]:
			if is_instance_valid(bird) and not bird.dead:
				bird.tick(delta)
		flock["birds"] = (flock["birds"] as Array).filter(func(bird: Bird) -> bool: return is_instance_valid(bird))
	_mind_cars()


## Everything wild that lives, by kind.
func wild_herds() -> Array[Array]:
	return [deer, grazers, wolves, hunters, infected, bears, boars, rabbits, fowl]


## A thread draws every body there is, one after the other, and each frame takes over one of them.
func _draw_ahead() -> void:
	if _drawing.has("task"):
		if not WorkerThreadPool.is_task_completed(_drawing["task"]):
			return
		WorkerThreadPool.wait_for_task_completion(_drawing["task"])
		_drawing.erase("task")
	if _drawing.has("rows"):
		var row: Array = _drawing["row"]
		if row[1] is bool:
			Builder.Wild.keep(row[0], row[1], _drawing["rows"])
		else:
			Birds.keep(row[0], row[1], _drawing["rows"])
		_drawing = {}
	if _to_draw.is_empty():
		return
	var job := {"row": _to_draw.pop_back()}
	job["task"] = WorkerThreadPool.add_task(func() -> void:
		var what: Array = job["row"]
		job["rows"] = Builder.Wild.new().drawn(what[0], what[1]) if what[1] is bool else Birds.new().drawn(what[0], what[1]), false, "Bodies of the animals")
	_drawing = job


func _list_bodies() -> void:
	# Their plans are kept for all, so they are made here and only read by the thread.
	for bird: String in Birds.BIRDS:
		Birds.plan(bird)
		for part: StringName in [&"trunk", &"folded", &"neck", &"leg", &"inner", &"outer"]:
			_to_draw.append([bird, part])
	for fine: bool in [true, false]:
		for coat: String in Shapes.COATS:
			Builder.Wild.plan(coat)
			_to_draw.append([coat, fine])


# What the animals ask

## The first solid thing between two places in here. The hit is in the scene.
func ray(from: Vector3, to: Vector3) -> Dictionary:
	_query.from = to_global(from)
	_query.to = to_global(to)
	var skip: Array[RID] = [player.get_rid()]
	if is_instance_valid(player.ride_vehicle) and player.ride_vehicle is CollisionObject3D:
		skip.append(player.ride_vehicle.get_rid())
	_query.exclude = skip
	return get_world_3d().direct_space_state.intersect_ray(_query)


func clear_between(from: Vector3, to: Vector3) -> bool:
	return ray(from + Vector3.UP * 0.5, to + Vector3.UP * 0.5).is_empty()


## Which way the player looks, flat.
func player_view() -> Vector3:
	return Basis(Vector3.UP, float(player.look_yaw)) * Vector3.FORWARD


func riding() -> bool:
	return is_instance_valid(player.ride_vehicle) or world.has_method("_riding") and world._riding()


## Whether a place down in a station or the hub is where the pods stand and drive, past the glass.
func on_rails(spot: Vector3) -> bool:
	if world.get("tunnel_transit") == null or not under_ground(spot):
		return false
	var at: Vector3 = zone.to_local(to_global(spot))
	var bay := Rails.bay_at(at, 2.0)
	return not bay.is_empty() and Rails.on_track(bay["i"], bay["in_hub"], at)


## Everyone on foot, as [place, 0 creeping or still, 1 walking, 2 sprinting].
func people() -> Array[Array]:
	var found: Array[Array] = []
	if not player.dying and not riding():
		found.append([here, _stance(player, player.velocity.slide(Vector3.UP).length())])
	for friend: Variant in world.remotes.values():
		if is_instance_valid(friend) and friend.got_state:
			found.append([to_local(friend.global_position), 0 if friend.net_crouching else 1])
	return found


static func _stance(who: Node3D, pace: float) -> int:
	if who.get("net_crouching") == true or pace < 0.4:
		return 0
	return 2 if who.get("net_sprinting") == true and pace > 3.0 else 1


## The body of a player: this one or a friend.
func is_person(who: Variant) -> bool:
	return is_instance_valid(who) and (who == player or world.remotes.find_key(who) != null)


## Whether something can still be gone after.
func is_open(who: Variant) -> bool:
	if not is_instance_valid(who) or who.get("dead") == true or who.get("downed") == true:
		return false
	if who == player:
		return _player_open()
	return not is_person(who) or not who.is_down()


## Whoever stands at a place in the scene and may be attacked, or null.
func person_at(from: Vector3) -> Node3D:
	if _player_open() and from.distance_to(player.global_position) < 3.0:
		return player
	for friend: Variant in world.remotes.values():
		if is_instance_valid(friend) and friend.got_state and not friend.is_down() and from.distance_to(friend.global_position) < 4.0:
			return friend
	return null


func view_of(who: Node3D) -> Vector3:
	return player_view() if who == player else who.global_basis * Vector3.FORWARD


func snowed_in() -> bool:
	return zone.atmosphere.climate != null and zone.atmosphere.climate.blizzard_intensity > 0.4


## Midday and the dead of night, when what grazes lies down. In a blizzard it does so at any hour.
func resting_hour() -> bool:
	var hour := fposmod(float(zone.atmosphere.time_of_day), 24.0)
	return hour > 10.8 and hour < 15.6 or hour > 21.8 or hour < 4.4 or snowed_in()


## The others of its herd, itself too.
func herd_of(one: Node3D) -> Array:
	if one.has_meta(&"group"):
		return _groups.get(one.get_meta(&"group"), [one])
	return deer.duplicate() if one in deer else [one]


## [place] of the nearest hunter that an animal would notice from there, or nothing. One that creeps is
## seen much later.
func hunter_near(spot: Vector3, reach: float) -> Array:
	var best := []
	var least := reach
	for herd: Array[Node3D] in [wolves, hunters]:
		for one: Variant in herd:
			if is_instance_valid(one) and not one.dead:
				var gap: float = spot.distance_to(one.position) * (2.1 if one.rig.crouch > 0.6 and one.speed < 3.2 else 1.0)
				if gap < least:
					least = gap
					best = [one.position]
	return best


## Where the nearest of the infected is, people or animals, or INF.
func infected_near_to(spot: Vector3, reach: float) -> Vector3:
	if _dead_wait <= WorldStimuli.now():
		_dead_wait = WorldStimuli.now() + 0.4
		_dead_near.clear()
		for zombie: Node in get_tree().get_nodes_in_group(&"zombies"):
			if zombie is Zombie and not zombie.dead and not zombie.asleep:
				_dead_near.append(to_local(zombie.global_position))
		for beast: Variant in infected:
			if is_instance_valid(beast) and not beast.dead:
				_dead_near.append(beast.position)
	var best := Vector3.INF
	var least := reach
	for at in _dead_near:
		var gap := at.distance_to(spot)
		if gap < least:
			least = gap
			best = at
	return best


## Something to hunt: "large" is a grazer that one or two can pull down, "small" is anything that hops.
func game_near(spot: Vector3, reach: float, what: StringName) -> Node3D:
	var best: Node3D = null
	var least := reach
	for herd: Array[Node3D] in ([deer, grazers] if what == &"large" else [rabbits, fowl]):
		for one: Variant in herd:
			if not is_instance_valid(one) or one.dead or one.full_health > 6.0 or one is Fowl and one.airborne():
				continue
			var gap: float = spot.distance_to(one.position) * (0.6 if one.full_health < 2.0 else 1.0)
			if gap < least:
				least = gap
				best = one
	return best


func carcass_near(spot: Vector3, reach: float) -> Node3D:
	var best: Node3D = null
	var least := reach
	for body: Variant in carcasses:
		if is_instance_valid(body) and not body.dressed and body.eaten < 1.0 and not body.is_in_group(&"infected_predators") and not is_instance_valid(body.held_by) and spot.distance_to(body.position) < least:
			least = spot.distance_to(body.position)
			best = body
	return best


## The rest of the pack comes to the table.
func share_meal(by: Node3D, on: Node3D) -> void:
	for other: Variant in herd_of(by):
		if is_instance_valid(other) and other != by and not other.dead and other.led_by == 0 and other.meal != on and not is_person(other.prey) and other.prey is not Zombie:
			other.meal = on
			other.prey = null
			other.mood = Wolf.Mood.EAT
			other._mood_left = dice.randf_range(35.0, 70.0)


func is_small(one: Variant) -> bool:
	return one is Rabbit or one is Fowl or one is Bird


## The top of the river or the sea at a place, or INF.
func water_at(at: Vector3) -> float:
	return Spawns.water_at(at.x, at.z)


## The noise that an animal minds most at a place in the scene, or null.
func heard(at: Vector3) -> WorldStimuli.Stimulus:
	var noise := WorldStimuli.strongest(at)
	if noise and noise.kind in TAME:
		noise = WorldStimuli.strongest(at, int(WorldStimuli.PRIORITY[Kind.GUNSHOT]))
	return null if noise == null or noise.kind == Kind.FLARE else noise


## Loud enough to run from, and not only to look up at.
func is_loud(noise: WorldStimuli.Stimulus) -> bool:
	match noise.kind:
		Kind.FOOTSTEP:
			return noise.radius > WorldStimuli.WALK_RADIUS
		Kind.SWING:
			return false
	return true


func quiet_at(spot: Vector3) -> bool:
	return heard(to_global(spot)) == null and here.distance_to(spot) > 16.0


## The nearest open fire within reach of a place, or INF: a camp's, a survivor's, a flare or
## burning petrol.
func fire_near(spot: Vector3, reach: float) -> Vector3:
	if _fire_wait <= WorldStimuli.now():
		_fire_wait = WorldStimuli.now() + 0.5
		_fires = Spawns.fires()
		for fire: Node3D in get_tree().get_nodes_in_group(&"campfires"):
			if fire.get("lit") == true:
				_fires.append(to_local(fire.global_position))
	var best := Vector3.INF
	var gap := reach
	for fire in _fires:
		if fire.distance_to(spot) < gap:
			gap = fire.distance_to(spot)
			best = fire
	var flare := WorldStimuli.strongest(to_global(spot), int(WorldStimuli.PRIORITY[Kind.FLARE]))
	if flare and to_local(flare.position).distance_to(spot) < gap:
		best = to_local(flare.position)
	return best


## Whether this game decides what happens to the zombies.
func runs_zombies() -> bool:
	return bool(world.is_keeper) and not Net.using_dedicated


func _player_open() -> bool:
	return player.health > 0.0 and not player.dying and not riding() and not zone.in_camp(player.global_position)


## Whom a wolf would go for.
func wolf_prey() -> Array[Node3D]:
	var found: Array[Node3D] = []
	if _player_open():
		found.append(player)
	for friend: Variant in world.remotes.values():
		if is_instance_valid(friend) and friend.got_state and not friend.is_down() and not zone.in_camp(friend.global_position):
			found.append(friend)
	if own_health:
		for dog in pack:
			if is_instance_valid(dog) and not dog.downed and not zone.in_camp(dog.global_position):
				found.append(dog)
	if runs_zombies():
		for zombie: Node in get_tree().get_nodes_in_group(&"zombies"):
			if zombie is Zombie and not zombie.dead:
				found.append(zombie)
	return found


## What the dogs bark at: every zombie, those that play dead too, and wolves on the hunt.
func dog_foes() -> Array[Node3D]:
	var found: Array[Node3D] = []
	for zombie: Node in get_tree().get_nodes_in_group(&"zombies"):
		if zombie is Zombie and not zombie.dead:
			found.append(zombie)
	for wolf: Variant in wolves + hunters:
		if is_instance_valid(wolf) and not wolf.dead and wolf.mood in [Wolf.Mood.STALK, Wolf.Mood.CHARGE, Wolf.Mood.RETREAT] or is_instance_valid(wolf) and not wolf.dead and wolf.nature["bold"] and wolf.mood != Wolf.Mood.FLEE:
			found.append(wolf)
	for beast: Variant in infected:
		if is_instance_valid(beast) and not beast.dead and beast.mood != Infected.Mood.FLEE:
			found.append(beast)
	for beast: Variant in bears + boars:
		if is_instance_valid(beast) and not beast.dead and beast.mood in ([Bear.Mood.WARN, Bear.Mood.CHARGE] if beast is Bear else [Boar.Mood.WARN, Boar.Mood.CHARGE, Boar.Mood.PAST]):
			found.append(beast)
	return found


func under_ground(spot: Vector3) -> bool:
	return spot.y < Places.height_at(spot.x, spot.z) - 2.0


## Ground behind the player where a dog could come from, the best first.
func places_behind() -> Array[Vector3]:
	var found: Array[Vector3] = []
	var back := -player_view()
	for far: float in [8.0, 5.0, 2.5]:
		for turn: float in [0.0, 0.7, -0.7]:
			var spot := here + back.rotated(Vector3.UP, turn) * far
			var hit := ray(spot + Vector3.UP * 1.2, spot + Vector3.DOWN * 3.0)
			spot.y = to_local(hit["position"]).y if not hit.is_empty() else Places.height_at(spot.x, spot.z)
			if absf(spot.y - here.y) < 2.0 and clear_between(spot, here):
				found.append(spot)
	found.append(here)
	return found


# Harm

## What an animal does to whoever it got: `harm` out of 100, or `rounds` as a weapon would to a zombie.
func hurt(whom: Node3D, by: Node3D, harm: float, rounds: float) -> void:
	if is_person(whom):
		if whom == player:
			hurt_me(harm, by.position)
		else:
			share.pass_bite(whom, harm, by.position)
	elif whom is Zombie:
		maul_zombie(whom, rounds, by.global_position)
	elif is_instance_valid(whom) and whom.has_method("mauled"):
		whom.mauled(harm, by.global_position)


## An animal got this player, from there. On the world server that is where health is kept.
func hurt_me(harm: float, from: Vector3) -> void:
	if player.guards(to_global(from), harm):
		return
	player.note_attacker(to_global(from))
	if Net.using_dedicated:
		Net.send({"op": "ow_bitten", "d": snappedf(harm, 0.1)})
	else:
		player.take_damage(harm)


## The infected bit it to death. Before long it gets up, unless somebody dresses it first.
func will_turn(body: Node3D) -> void:
	if Infected.BECOMES.get(body.coat, "") == "":
		return
	if body.led_by != 0:
		share.pass_turning(body)
	else:
		body.set_meta(&"turns_at", WorldStimuli.now() + Infected.TURNS_AFTER * dice.randf_range(0.8, 1.4))


func _mind_bitten() -> void:
	for body: Variant in carcasses.duplicate():
		if is_instance_valid(body) and body.led_by == 0 and body.has_meta(&"turns_at") and not body.dressed and float(body.get_meta(&"turns_at")) < WorldStimuli.now():
			var key := Vector3i(roundi(body.position.x), roundi(body.position.z), Share.AWAY_KEY)
			var risen := raise_one(key, 0, Infected.BECOMES[body.coat], body.position, body.rotation.y)
			if risen == null:
				continue  # Too many about: it tries again.
			_groups[key] = [risen]
			risen.rig.flat = 1.0
			risen.rig.snap()
			risen.rig.flat = 0.0
			risen.mood = Infected.Mood.STAGGER
			risen._mood_left = 2.2
			risen.cry("growl")
			share.pass_dressed(body)
			take_away(body)


## Gone, for whoever dressed it here or in another game.
func take_away(body: Node3D) -> void:
	body.dressed = true
	carcasses.erase(body)
	if not body.is_queued_for_deletion():
		body.queue_free()


## The player's weapons, blasts and wheels, from open_world.gd.
func strike(animal: Node, amount: float, how: int) -> bool:
	if animal.dead:
		return false
	if how != Zombie.Zone.BLAST:
		animal.hit_from = player.global_position
	if how in [Zombie.Zone.BLAST, Zombie.Zone.MELEE]:
		animal.went_in = Hunt.Where.NONE
	var where: int = animal.went_in
	if animal.take_hit(amount * Hunt.harder(animal, where), how):
		if not animal.mine:  # Then it has been said.
			player.confirm_kill.call_deferred()
	else:
		hunt.struck(animal, where)
	return true


## A dog's bite counts as its owner's, wherever the zombies are run.
func dog_bites(dog: Dog, foe: Node3D, amount: float) -> void:
	if foe is Zombie:
		if world._zombies.get(foe.arena_id) == foe:
			world._on_player_hit(foe, amount, Zombie.Zone.MELEE)
		elif world.holdouts and world.holdouts.owns(foe):
			player.match_hit.call(foe, amount, Zombie.Zone.MELEE)
		elif foe.get("replica") != true:
			foe.hit_from = dog.global_position
			foe.take_hit(amount, Zombie.Zone.MELEE)
		if dog.breed["fights"] == &"maul" and is_instance_valid(foe) and not foe.dead and foe.get("replica") != true:
			foe._stunned = maxf(foe._stunned, 0.55)  # Its weight stops one where it stands.
		dog.provoke(foe)
		return
	foe.hit_from = dog.global_position
	if not foe.take_hit(amount) and foe.dead == false and dice.randf() < 0.35:
		dog.mauled(9.0, foe.global_position)


## A wolf's bite is nobody's kill, but the pack it came from is one short all the same.
func maul_zombie(zombie: Node3D, amount: float, from: Vector3) -> void:
	if not runs_zombies() or zombie.dead:
		return
	zombie.hit_from = from
	zombie.hit_by = ""
	if not zombie.take_hit(amount, Zombie.Zone.MELEE) or world._zombies.get(zombie.arena_id) != zombie:
		return
	world._zombies.erase(zombie.arena_id)
	var pack := int(zombie.get_meta("pack", -1))
	if pack >= 0:
		world._packs[pack]["left"] -= 1
		world._note_hotspot_clear(pack)
	if not Net.peers.is_empty():
		world._deaths.append([zombie.arena_id, 0, Zombie.Zone.MELEE, zombie.death_word()])


func startle_herd(hurt: Node3D, from: Vector3) -> void:
	for other: Variant in herd_of(hurt) + (deer if hurt in deer else []):
		if is_instance_valid(other) and not other.dead and other.led_by == 0 and other.position.distance_to(hurt.position) < 45.0:
			other.bolt(from)


func note_death(animal: Node3D) -> void:
	var grazed := animal is Deer
	if grazed:
		startle_herd(animal, to_local(animal.hit_from))
	for herd: Array[Node3D] in wild_herds():
		herd.erase(animal)
	for flock in flocks:
		(flock["birds"] as Array).erase(animal)
	carcasses.append(animal)
	animal.set_meta(&"died_at", WorldStimuli.now())
	if not is_small(animal):
		Zombie.Wits.Meals.lay(animal.global_position, Zombie.Wits.Meals.DEER, animal)
	if animal.has_meta(&"group"):
		var key: Variant = animal.get_meta(&"group")
		var row: Array = _culled.get(key, [0, 0.0])
		_culled[key] = [int(row[0]) + 1, WorldStimuli.now() + REGROW]


## Whoever drives into one kills it, as with anyone else on the road.
func _mind_cars() -> void:
	var car: Node3D = world._ridden() if world.has_method("_ridden") else null
	if car == null or car.velocity.length() < RAM_SPEED:
		return
	for herd: Array[Node3D] in wild_herds():
		for animal: Node3D in herd.duplicate():
			if is_instance_valid(animal) and not animal.dead and animal.global_position.distance_to(car.global_position) < 2.3:
				animal.hit_from = car.global_position
				WorldSfx.play_3d("heavy_thud", animal.global_position, -8.0, 48.0, 8.0)
				strike(animal, car.velocity.length() * 0.3, Zombie.Zone.BLAST)


# Raising them

func add_deer(at: Vector3, buck := false, yaw := 0.0) -> Deer:
	var one := Deer.new()
	one.setup(self, "buck" if buck else "doe", at, yaw)
	add_child(one)
	deer.append(one)
	return one


func add_wolf(at: Vector3, yaw := 0.0) -> Wolf:
	var one := Wolf.new()
	one.setup(self, "wolf", at, yaw)
	add_child(one)
	wolves.append(one)
	return one


func add_infected(at: Vector3, hound := false, yaw := 0.0) -> Infected:
	var one := Infected.new()
	one.setup(self, "hound" if hound else "blight", at, yaw)
	add_child(one)
	infected.append(one)
	return one


func add_bear(at: Vector3, yaw := 0.0) -> Bear:
	return _add(Bear.new(), "bear", bears, at, yaw)


func add_boar(at: Vector3, yaw := 0.0) -> Boar:
	return _add(Boar.new(), "boar", boars, at, yaw)


func add_rabbit(at: Vector3, yaw := 0.0) -> Rabbit:
	return _add(Rabbit.new(), "rabbit", rabbits, at, yaw)


func _add(one: Animal, coat: String, herd: Array[Node3D], at: Vector3, yaw: float) -> Animal:
	one.setup(self, coat, at, yaw)
	add_child(one)
	herd.append(one)
	return one


## Any animal by its coat.
func add_wild(coat: String, at: Vector3, yaw := 0.0) -> Animal:
	if Birds.known(coat):
		return _add(Fowl.new(), coat, fowl, at, yaw)
	if Bull.TOUGH.has(coat):
		return _add(Bull.new(), coat, grazers, at, yaw)
	if Hunter.KINDS.has(coat):
		return _add(Hunter.new(), coat, hunters, at, yaw)
	if Infected.KINDS.has(coat):
		return _add(Infected.new(), coat, infected, at, yaw)
	if Rabbit.KINDS.has(coat):
		return _add(Rabbit.new(), coat, rabbits, at, yaw)
	match coat:
		"doe", "buck", "fawn":
			return _add(Deer.new(), coat, deer, at, yaw)
		"wolf", "wolf_black":
			return _add(Wolf.new(), coat, wolves, at, yaw)
		"bear", "cinnamon", "grizzly":
			return _add(Bear.new(), coat, bears, at, yaw)
		"boar", "piglet":
			return _add(Boar.new(), coat, boars, at, yaw)
	return _add(Deer.new(), coat, grazers, at, yaw)


## One of a herd that everybody knows by this name. For those that another game tells of as well.
func raise_one(key: Vector3i, which: int, coat: String, at: Vector3, yaw: float) -> Animal:
	var alive := 0
	for herd in wild_herds():
		alive += herd.size()
	if alive >= 64:
		return null
	var one := add_wild(coat, at, yaw)
	one.slot = which
	one.set_meta(&"group", key)
	return one


static func is_small_sort(sort: int) -> bool:
	return sort == 6 or Spawns.SORTS.has(sort) and Spawns.SORTS[sort].has("small")


# The sky

## Vultures over whatever died, and now and then a hawk, an eagle or some gulls.
func _mind_sky() -> void:
	for bird: Variant in soarers:
		if is_instance_valid(bird) and (bird.position.distance_to(here) > 420.0 or bird.kind == "vulture" and bird.mood == Soarer.Mood.SOAR and not is_instance_valid(bird.body) and bird.position.distance_to(here) > 160.0):
			bird.queue_free()
	if not _loose or soarers.size() >= MOST_SOARERS or WorldStimuli.darkness > 0.45 or snowed_in():
		return
	for body: Variant in carcasses:
		if is_instance_valid(body) and not is_small(body) and not body.dressed and body.eaten < 1.0 and WorldStimuli.now() - float(body.get_meta(&"died_at", 0.0)) > RIPE and not body.has_meta(&"turns_at"):
			var over := soarers.filter(func(bird: Node3D) -> bool: return bird.body == body).size()
			if over < 3:
				_send_up("vulture", body.position, 16.0 + over * 7.0, 26.0 + over * 6.0).body = body
				return
	if dice.randf() > 0.12 or soarers.any(func(bird: Node3D) -> bool: return bird.kind != "vulture"):
		return
	var biome := Places.field().primary_biome(here.x, here.z)
	var about := here + Vector3.FORWARD.rotated(Vector3.UP, dice.randf() * TAU) * dice.randf_range(70.0, 160.0)
	about.y = maxf(0.0, Places.height_at(about.x, about.z))
	if biome == WorldField.Biome.COAST and about.y < 9.0:
		for i in 5:
			_send_up("gull", about + Vector3(dice.randf_range(-16.0, 16.0), 0, dice.randf_range(-16.0, 16.0)), dice.randf_range(12.0, 26.0), dice.randf_range(11.0, 24.0))
	elif about.y > 0.0:
		_send_up("eagle" if biome == WorldField.Biome.ALPINE or dice.randf() < 0.25 else ("vulture" if biome == WorldField.Biome.DESERT and dice.randf() < 0.5 else "hawk"), about, dice.randf_range(26.0, 48.0), dice.randf_range(38.0, 60.0))


func _send_up(kind: String, about: Vector3, wide: float, high: float) -> Soarer:
	var bird := Soarer.new()
	bird.setup(self, kind, about, wide, high, dice.randf() * TAU)
	add_child(bird)
	soarers.append(bird)
	return bird


func add_flock(key: Variant, tops: Array[Vector3], fence: Node3D = null) -> Dictionary:
	var birds: Array[Bird] = []
	for i in tops.size():
		var bird := Bird.new()
		bird.setup(self, tops[i], dice.randf() * TAU, i == 0 or i == 2)
		add_child(bird)
		birds.append(bird)
	var flock := {"key": key, "birds": birds, "fence": fence, "at": tops[0]}
	flocks.append(flock)
	return flock


func add_stray(i: int) -> Dog:
	var row: Array = Spawns.STRAYS[i]
	var dog := Dog.new()
	dog.site = i
	dog.fur = row[5] if row.size() > 5 else ""
	dog.soul = hash([row[0], i]) & 0xFFFFFF
	dog.setup(self, row[0], Spawns.stray_spot(i), deg_to_rad(row[4]))
	dog.dog_name = Breeds.name_for(row[0], i, crew.names())
	add_child(dog)
	strays.append(dog)
	return dog


## No more than one herd or pack in a look, so that nobody sees a slow frame.
func _raise_near() -> void:
	for key: Vector3i in _groups.keys():
		# The dead ones keep their name for as long as they lie there, so that friends can say which they mean.
		var left := _groups[key].filter(func(one: Variant) -> bool: return is_instance_valid(one) and not one.is_queued_for_deletion())
		var sleep := SMALL_WAKE + 60.0 if is_small_sort(key.z) else SLEEP
		if left.any(func(one: Node3D) -> bool: return one.position.distance_to(here) < sleep):
			continue
		for one: Node3D in left:
			if not one.dead:
				one.queue_free()
		_groups.erase(key)
	for dog: Variant in strays:
		if is_instance_valid(dog) and dog.position.distance_to(here) > STRAY_WAKE + 40.0:
			dog.queue_free()
	if not _loose:
		return
	for i in Spawns.STRAYS.size():
		if pack.any(func(dog: Variant) -> bool: return is_instance_valid(dog) and dog.site == i) or strays.any(func(dog: Variant) -> bool: return is_instance_valid(dog) and dog.site == i):
			continue
		if Spawns.stray_spot(i).distance_to(here) < STRAY_WAKE:
			add_stray(i)
			return
	var flat := Vector2(here.x, here.z)
	if deer.size() < MOST_DEER:
		for row in Spawns.herds_near(flat, WAKE):
			if _raise_group(row, MOST_DEER - deer.size()):
				return
	if wolves.size() < MOST_WOLVES:
		for row in Spawns.packs_near(flat, WAKE):
			if _raise_group(row, MOST_WOLVES - wolves.size()):
				return
	if infected.size() < MOST_INFECTED:
		for row in Spawns.infected_near(flat, WAKE):
			if _raise_group(row, MOST_INFECTED - infected.size()):
				return
	if bears.size() < MOST_BEARS:
		for row in Spawns.bears_near(flat, WAKE):
			if _raise_group(row, MOST_BEARS - bears.size()):
				return
	if boars.size() < MOST_BOARS:
		for row in Spawns.sounders_near(flat, WAKE):
			if _raise_group(row, MOST_BOARS - boars.size()):
				return
	if rabbits.size() < MOST_RABBITS:
		for row in Spawns.rabbits_near(flat, SMALL_WAKE):
			if _raise_group(row, MOST_RABBITS - rabbits.size()):
				return
	_raise_sorts(flat)


## The rest of them, a different sort first each time.
func _raise_sorts(flat: Vector2) -> void:
	_sorts.push_back(_sorts.pop_front())
	for sort: int in _sorts:
		var how: Dictionary = Spawns.SORTS[sort]
		if how.has("night") and WorldStimuli.darkness < 0.4:
			continue
		var herd: Array[Node3D] = get(how["herd"])
		var room: int = {&"grazers": MOST_GRAZERS, &"hunters": MOST_HUNTERS, &"fowl": MOST_FOWL, &"infected": MOST_INFECTED, &"rabbits": MOST_RABBITS, &"deer": MOST_DEER, &"bears": MOST_BEARS}[how["herd"]] - herd.size() - _births.size()
		if room < mini(3, how["count"][0]):
			continue
		for row in Spawns.sort_near(sort, flat, SMALL_WAKE if how.has("small") else WAKE):
			if _raise_group(row, room):
				return


## One more of a herd that is on its way up.
func _bear(row: Dictionary) -> void:
	if _groups.has(row["key"]):
		var one := raise_one(row["key"], row["slot"], row["coat"], row["at"], row["yaw"])
		if one:
			_groups[row["key"]].append(one)


func _raise_group(row: Dictionary, room: int) -> bool:
	var key: Vector3i = row["key"]
	if _groups.has(key) or Wildfire.empties(row["spot"].x, row["spot"].y):
		return false
	var gone: Array = _culled.get(key, [0, 0.0])
	if gone[1] <= WorldStimuli.now():
		_culled.erase(key)
		gone = [0, 0.0]
	var its := RandomNumberGenerator.new()
	its.seed = row["seed"]
	var many := mini(int(row["count"]) - int(gone[0]), room)
	if many <= 0:
		return false
	var looks: Array[String] = []
	if Spawns.SORTS.has(key.z):
		looks = Spawns.looks_of(Spawns.SORTS[key.z]["kind"], int(row["count"]), its)
	var wide := clampf(float(row["count"]) * 1.7, 9.0, 16.0)
	for i in many:
		var out := Vector2.from_angle(its.randf() * TAU) * its.randf_range(2.0, wide)
		var x: float = row["spot"].x + out.x
		var z: float = row["spot"].y + out.y
		var coat: String = looks[i] if not looks.is_empty() else ""
		match key.z:
			1:
				coat = "buck" if i == 0 and its.randf() < 0.6 else ("fawn" if i == 2 and its.randf() < 0.5 else "doe")
			2:
				coat = "wolf_black" if its.randf() < 0.25 else "wolf"
			3:
				coat = "hound" if i == 1 or its.randf() < 0.4 else "blight"
			4:
				coat = "cinnamon" if its.randf() < 0.3 else "bear"
			5:
				coat = "piglet" if i == 2 else "boar"
			6:
				coat = "rabbit"
		_births.append({"key": key, "slot": i, "coat": coat, "at": Vector3(x, Places.height_at(x, z), z), "yaw": its.randf() * TAU})
	_groups[key] = []
	# The first is there at once, the others in the frames after.
	var first: Dictionary = _births[_births.size() - many]
	_births.erase(first)
	_bear(first)
	return true


## One square of country at a time: the posts, the poles and the trees in it, or a garden fence.
func _raise_perch() -> void:
	for i in range(flocks.size() - 1, -1, -1):
		if (flocks[i]["at"] as Vector3).distance_to(here) > BIRD_SLEEP:
			for bird: Bird in flocks[i]["birds"]:
				if is_instance_valid(bird):
					bird.queue_free()
			_perches.erase(flocks[i]["key"])
			flocks.remove_at(i)
	if not _loose or flocks.size() >= MOST_FLOCKS or snowed_in():
		return
	if _perches.size() > 160:
		_perches.clear()
		for flock in flocks:
			_perches[flock["key"]] = true
	if world.get("no_fake"):
		var fences: Array = world.no_fake.fences
		for i in range(3, fences.size(), 9):
			var key := Vector2i(1000000, i)
			if not _perches.has(key) and fences[i].grounded and not fences[i].broken and fences[i].spot.distance_to(here) < BIRD_WAKE:
				_perches[key] = true
				var up := Vector3.UP * float(fences[i].tall())
				add_flock(key, [fences[i].ends[0] + up, fences[i].ends[1] + up] as Array[Vector3], fences[i])
				return
	var size := Spawns.PERCH_CELL
	var reach := BIRD_WAKE - size * 0.5
	for cz in range(floori((here.z - reach) / size), floori((here.z + reach) / size) + 1):
		for cx in range(floori((here.x - reach) / size), floori((here.x + reach) / size) + 1):
			var cell := Vector2i(cx, cz)
			if _perches.has(cell):
				continue
			_perches[cell] = true
			var found := Spawns.perches_in(cell)
			if not found.is_empty():
				add_flock(cell, found["tops"])
			return


## Crows hear for each other: one goes, and the others are off just behind it.
## Each flock listens every fourth frame.
func _mind_flocks() -> void:
	_listening = (_listening + 1) % 4
	for i in flocks.size():
		var flock := flocks[i]
		var at: Vector3 = flock["at"]
		if is_instance_valid(flock["fence"]) and flock["fence"].broken:
			for bird: Bird in flock["birds"]:
				if is_instance_valid(bird):
					bird.homeless = true
					bird.startle(at + Vector3(1, 0, 0), 0.01)
			continue
		if i % 4 != _listening:
			continue
		if not (flock["birds"] as Array).any(func(bird: Bird) -> bool: return is_instance_valid(bird) and bird.mood == Bird.Mood.PERCHED):
			continue
		var noise := heard(to_global(at))
		var from := Vector3.INF
		if noise and is_loud(noise):
			from = to_local(noise.position)
		else:
			for who in people():
				if (who[0] as Vector3).distance_to(at) < [3.0, 5.0, 13.0][who[1]]:
					from = who[0]
		if from.is_finite():
			for n in flock["birds"].size():
				if is_instance_valid(flock["birds"][n]):
					flock["birds"][n].startle(from, 0.02 + n * dice.randf_range(0.06, 0.2))


# The key

## A hand on a dog keeps the key until it is let go.
func busy() -> bool:
	return crew.hands.busy()


func offered() -> String:
	return prompt.offered() if prompt else ""


func say(words: String, tint := GREEN) -> void:
	prompt.toast(words, tint)


## Every frame. `free` says that nothing else wants the key just now.
func tick(free: bool, key: String, pressed: bool) -> void:
	_unasked = 0.0
	here = to_local(player.global_position)
	if crew.hands.busy():
		if free and Input.is_action_pressed("interact") and is_instance_valid(crew.hands.dog):
			var under: Node3D = crew.hands.dog
			crew.hands.tick(get_process_delta_time())
			if under is Dog and under.order == Dog.Order.STRAY and under.trust >= 1.0 and not crew.full():
				crew.hands.end()
				recruit(under)
			prompt.offer("", "")
			return
		crew.hands.end()
	var target := _target() if free else []
	if target.is_empty():
		_pressing = false
		hunt.put_down()
		prompt.offer("", "")
		return
	var node: Node3D = target[1]
	match target[0]:
		&"revive":
			prompt.offer(key, "Help %s Up" % node.dog_name, Cue.RED, "Hurt, but still breathing")
			if pressed:
				revive_dog(node)
		&"dress":
			prompt.offer(key, "%s the %s" % ["Pluck" if node is Fowl or node is Bird else "Dress", node.called()], MEAT_TINT, hunt.about(node))
			if hunt.work(node, pressed, get_process_delta_time()):
				dress(node)
		&"stray":
			_offer_stray(node, key, pressed)
		&"fire":
			prompt.offer(key, fire_words(), MEAT_TINT)
			if pressed:
				use_fire()
		&"dog":
			_offer_dog(node, key, pressed)
		&"guest":
			prompt.offer(key, "Pet the %s" % node.called(), GREEN, "%s's dog" % _whose(node.owner_id))
			if pressed:
				crew.hands.begin(node)
		&"stick":
			prompt.offer(key, "Throw the Stick", GREEN, _who_waits())
			if pressed:
				crew.throw_stick(player_view())
		&"their_stick":
			prompt.offer(key, "Throw the Stick", GREEN, "%s's dog" % _whose(int(node.get_meta(&"peer", 0))))
			if pressed:
				player.act("throw")
				guests.ask(guests.DogNet.Ask.THROW, int(node.get_meta(&"peer", 0)), node.position, float(player.look_yaw))
	if target[0] != &"dog":
		_pressing = false
	if target[0] != &"dress":
		hunt.put_down()


## [what, who]: the thing that the crosshair is on. Only a dog that is down is helped up without aiming.
func _target() -> Array:
	for dog in pack:
		if is_instance_valid(dog) and dog.downed and here.distance_to(dog.position) < REACH + 0.4:
			return [&"revive", dog]
	var look := Aim.new(player)
	for body: Variant in carcasses:
		if is_instance_valid(body) and not body.dressed:
			_weigh(look, [&"dress", body])
	for dog: Variant in strays:
		if is_instance_valid(dog) and not dog.is_queued_for_deletion():
			_weigh(look, [&"stray", dog])
	if fire_words() != "":
		var fire := fire_near(here, REACH + 1.0)
		if fire.is_finite():
			look.area([&"fire", null], Transform3D(global_basis, to_global(fire)), AABB(Vector3(-0.6, -0.1, -0.6), Vector3(1.2, 1.0, 1.2)))
	if is_instance_valid(crew.stick) and crew.stick.free_to_take() and crew.stick.visible:
		look.place([&"stick", crew.stick], crew.stick.global_position, 0.22, Aim.REACH, crew.stick)
	for row in guests.sticks():
		row[1].set_meta(&"peer", row[0])
		if row[1].position.distance_to(row[1].get_meta(&"to")) < 0.1:
			look.place([&"their_stick", row[1]], row[1].global_position, 0.22, Aim.REACH, row[1])
	# They are at their person's knee all day, so a tap meant for something else must not send one off.
	# Whatever has a use right behind one goes first.
	look.exact = true
	look.later = Aim.REACH
	for dog in pack:
		if is_instance_valid(dog) and not dog.downed:
			_weigh(look, [&"dog", dog])
	for dogs: Array in guests.shown.values():
		for dog: Node3D in dogs:
			if dog.pose != Dog.Pose.HURT:
				_weigh(look, [&"guest", dog])
	var found: Variant = look.take()
	return found if found else []


func _weigh(look: Aim, row: Array) -> void:
	var animal: Node3D = row[1]
	if animal.position.distance_squared_to(here) < 40.0:
		look.area(row, animal.global_transform, animal.bulk(), Aim.REACH, animal)


func _whose(peer: int) -> String:
	var friend: Variant = world.remotes.get(peer)
	return String(friend.label.text).capitalize() if is_instance_valid(friend) and friend.label.text != "" else "A friend"


func _who_waits() -> String:
	for dog in pack:
		if is_instance_valid(dog) and dog.doing == &"wait_throw":
			return "%s is waiting" % dog.dog_name
	return ""


## How to send one, until they have done it once.
func _teach(dog: Dog) -> String:
	if dog.skills[&"get"] + dog.skills[&"fetch"] + dog.skills[&"go"] > 0.0:
		return "Hold to pet"
	return "Hold to pet  ·  Send it from the gadget wheel" if Controller.in_hand() else "Hold to pet  ·  Hold the middle mouse button to send it"


func _offer_stray(dog: Dog, key: String, pressed: bool) -> void:
	dog.looked_at()
	var about := "%s  ·  %s" % [Breeds.character(dog.nature), dog.breed["job"]]
	if crew.full():
		prompt.offer(key, "Pet the Stray %s" % dog.called(), GREEN, "You have all the dogs you can look after")
	elif raw_meat + cooked_meat > 0:
		prompt.offer(key, "Feed the Stray %s" % dog.called(), GREEN, "%s  ·  %s wins it over" % [about, meat_words()])
	else:
		prompt.offer(key, "Pet the Stray %s" % dog.called(), GREEN, "%s  ·  Trust %d%%" % [about, roundi(dog.trust * 100.0)])
	if not pressed or dog._petted > Dog.PETTING - 0.5:
		return
	if not crew.full() and take_meat():
		dog.pet()
		dog.trust = 1.0
	else:
		crew.hands.begin(dog)
	if dog.trust >= 1.0 and not crew.full():
		recruit(dog)


## A tap is a word, and a hold is a pat.
func _offer_dog(dog: Dog, key: String, pressed: bool) -> void:
	dog.looked_at()
	var follows := dog.order == Dog.Order.FOLLOW
	var state := dog.needs_words()
	var gives := _can_give(dog)
	if gives == "" and _can_bandage(dog):
		_pressing = false
		prompt.offer(key, "Bandage %s" % dog.dog_name, Cue.AMBER, "Hurt")
		if pressed:
			world.survival.satchel.bandages -= 1
			world.survival.save()
			dog.bandage(BANDAGE)
			player.act("wrap", 1.2)
			WorldSfx.play_pickup(player.global_position)
			say("%s is patched up" % dog.dog_name)
			save()
		return
	if gives != "":
		_pressing = false
		prompt.offer(key, "%s %s" % ["Water" if gives == "water" else "Feed", dog.dog_name], Cue.AMBER, state)
		if pressed:
			give(dog)
		return
	prompt.offer(key, "%s: %s" % [dog.dog_name, "Stay" if follows else "Follow"], GREEN if state == "" else Cue.AMBER, _teach(dog) if state == "" else "%s  ·  Hold to pet" % state)
	if pressed:
		_pressing = true
		_held = 0.0
	elif _pressing:
		if Input.is_action_pressed("interact"):
			_held += get_process_delta_time()
			if _held >= HOLD:
				_pressing = false
				crew.hands.begin(dog)
		else:
			_pressing = false
			if not follows and not crew.room_along(dog):
				say("%d dogs are with you already. Tell one to stay first" % DogPack.ALONG, Cue.AMBER)
				return
			dog.toggle_order()
			WorldSfx.play_ui(true)
			say("%s comes along" % dog.dog_name if dog.order == Dog.Order.FOLLOW else ("%s is at home here" if dog.order == Dog.Order.HOME else "%s stays here") % dog.dog_name)


func _can_bandage(dog: Dog) -> bool:
	var kit: Variant = world.get("survival")
	return is_instance_valid(kit) and kit.get("satchel") != null and dog.health < dog.full_health * 0.6 and not is_instance_valid(dog.foe) and kit.satchel.bandages > 0


## "food" or "water" if it badly needs that and there is some in the backpack.
func _can_give(dog: Dog) -> String:
	var kit: Variant = world.get("survival")
	if not is_instance_valid(kit) or not kit.has_method("dog_food") or dog._eating > 0.0:
		return ""
	if dog.water < Dog.NEEDY and kit.satchel.count("canteen") + kit.satchel.count("bottled_water") > 0:
		return "water"
	return "food" if dog.food < Dog.NEEDY and kit.dog_food() != "" else ""


func give(dog: Dog) -> void:
	var what := _can_give(dog)
	if what == "water":
		dog.drink(world.survival.give_water())
	elif what == "food":
		dog.eat(world.survival.give_food())
	else:
		return
	WorldSfx.play_pickup(player.global_position)
	say("%s feels better" % dog.dog_name)
	save()


func recruit(dog: Dog) -> void:
	strays.erase(dog)
	var room := crew.room_along(dog)
	_take_on(dog)
	dog.befriend()
	WorldSfx.play_pickup(player.global_position)
	if room:
		say("%s goes with you now" % dog.dog_name)
		return
	dog.set_order(Dog.Order.HOME if crew.has_home() else Dog.Order.STAY)
	say("%s is yours, and heads for your base" % dog.dog_name if crew.has_home() else "%s is yours, and waits here" % dog.dog_name)


func _take_on(dog: Dog) -> void:
	crew.dogs.append(dog)
	dog.warned.connect(_on_warned.bind(dog))
	dog.changed.connect(save)


func revive_dog(dog: Dog = companion) -> bool:
	if not is_instance_valid(dog) or not dog.downed:
		return false
	dog.revive()
	dog.bond = minf(1.0, dog.bond + 0.05)
	WorldSfx.play_pickup(player.global_position)
	say("%s is back on its feet" % dog.dog_name)
	return true


func _on_warned(at: Vector3, _gap: float, what: String, dog: Dog) -> void:
	if dog.position.distance_to(here) < 60.0 and not _plain_to_see(at):
		cue.point_at(at, "%s  ·  %s" % [dog.dog_name.to_upper(), what], Cue.AMBER)


## Close, in front of the player and with nothing in between. Nobody needs a dog to point that out.
func _plain_to_see(at: Vector3) -> bool:
	var out := (at - here) * Vector3(1, 0, 1)
	return out.length() < 25.0 and out.normalized().dot(player_view()) > 0.8 and clear_between(here, at)


func show_downed(dog: Dog) -> void:
	if dog.order != Dog.Order.HOME or dog.position.distance_to(here) < 120.0:
		cue.point_at(dog.position, "%s IS DOWN" % dog.dog_name.to_upper(), Cue.RED)


# Meat and hides

func dress(animal: Node3D) -> Dictionary:
	if not is_instance_valid(animal) or not animal.dead or animal.dressed:
		return {}
	animal.dressed = true
	animal._gone_for = 0.0
	carcasses.erase(animal)
	# It is taken away as it is dressed, from here on by nobody else.
	get_tree().create_timer(0.35).timeout.connect(animal.queue_free)
	share.pass_dressed(animal)
	var gives: Dictionary = animal.yields()
	hunt.share_of(animal, gives)
	hunt.leave_rest(animal)
	# What the vultures or a pack had of it is gone.
	if animal.eaten > 0.05 and int(gives["venison"]) > 0:
		gives["venison"] = maxi(0, ceili(int(gives["venison"]) * (1.0 - animal.eaten)))
	var fits := mini(int(gives["venison"]), _meat_fits())
	raw_meat += fits
	mixed_meat = mixed_meat or fits > 0 and gives.has("meat")
	hides += 1
	var ruined := gives.has("ruined")
	var pelt: String = gives["pelt"]
	if not ruined:
		pelts[pelt] = mini(int(pelts.get(pelt, 0)) + 1, Goods.MOST_PELTS)
		if world.get("player_bases"):
			world.player_bases.note_pelt(pelt)
	if fits > 0:
		say("+%d Raw %s%s" % [fits, gives.get("meat", "Venison"), "" if fits == int(gives["venison"]) else ", all you can carry"], MEAT_TINT)
	elif int(gives["venison"]) > 0:
		say("You carry all the food you can", MEAT_TINT)
	# Hides are worth Scrap, like everything else that is any use.
	say("+1 %s" % gives["hide"] if not ruined else "The hide is shot to pieces", MEAT_TINT)
	hunt.enter(animal)
	if animal is Bear:
		SkillTrees.went_through("bear")
	if world.get("trading") and not ruined:
		world.trading.pay_scrap(int(gives["scrap"]), String(gives["hide"]))
	WorldSfx.play_pickup(player.global_position)
	save()
	return gives


func _meat_fits() -> int:
	var fits := MOST_MEAT - raw_meat
	return mini(fits, player.survival.satchel.fits(Food.RAW)) if player and player.get("survival") else fits


func meat_words() -> String:
	return "Game Meat" if mixed_meat else "Venison"


## Take one kind of pelt, or some of the meat, out of the pack to be sold. "raw" and "cooked"
## are the meat. Returns how many there were to take.
func hand_over(what: String, count: int) -> int:
	var had := raw_meat if what == "raw" else (cooked_meat if what == "cooked" else int(pelts.get(what, 0)))
	var given := clampi(count, 0, had)
	if given <= 0:
		return 0
	match what:
		"raw":
			raw_meat -= given
		"cooked":
			cooked_meat -= given
		_:
			pelts[what] -= given
	_mind_label()
	save()
	return given


func _mind_label() -> void:
	mixed_meat = mixed_meat and raw_meat + cooked_meat > 0


## Something for the dog: raw first, since it does not mind.
func take_meat() -> bool:
	if raw_meat > 0:
		raw_meat -= 1
	elif cooked_meat > 0:
		cooked_meat -= 1
	else:
		return false
	_mind_label()
	save()
	return true


## What a fire is good for just now, or "". fortification_system.gd asks this as well.
func fire_words() -> String:
	if raw_meat > 0:
		return "Cook %s  x%d" % [meat_words(), raw_meat]
	if cooked_meat > 0 and player.health < player.max_health - 1.0:
		return "Eat %s  +%d Health" % [meat_words(), int(COOKED_HEALS)]
	return ""


func use_fire() -> bool:
	if raw_meat > 0:
		cooked_meat = mini(MOST_MEAT, cooked_meat + raw_meat)
		raw_meat = 0
		WorldSfx.play_pickup(player.global_position)
		say("%s cooked  x%d" % [meat_words(), cooked_meat], MEAT_TINT)
	elif cooked_meat > 0 and player.heal(COOKED_HEALS) > 0.0:
		cooked_meat -= 1
		if player.survival:
			player.survival.needs.add(Food.fills(Food.MEAT).x, 0.0)
		if player and player.has_method("act"):
			player.act("consume")
		WorldSfx.play_pickup(player.global_position)
		say("That was good", GREEN)
		_mind_label()
	else:
		return false
	save()
	return true


# Keeping

func pack_state() -> Dictionary:
	var dogs := crew.dogs.filter(func(dog: Variant) -> bool: return is_instance_valid(dog)).map(func(dog: Dog) -> Dictionary: return dog.pack_state())
	# "dog" is what a game from before there were packs reads.
	return {"dogs": dogs, "dog": dogs[0] if not dogs.is_empty() else {}, "raw": raw_meat, "cooked": cooked_meat, "hides": hides, "pelts": pelts, "mixed": mixed_meat, "best": hunt.best}


func load_state(data: Dictionary) -> void:
	raw_meat = int(Save.number(data.get("raw"), 0, 0, MOST_MEAT))
	cooked_meat = int(Save.number(data.get("cooked"), 0, 0, MOST_MEAT))
	hides = int(Save.number(data.get("hides"), 0, 0, 99999))
	pelts.clear()
	var kept_pelts: Variant = data.get("pelts")
	if kept_pelts is Dictionary:
		for id: String in Goods.PELTS:
			var count := int(Save.number(kept_pelts.get(id), 0, 0, Goods.MOST_PELTS))
			if count > 0:
				pelts[id] = count
	mixed_meat = data.get("mixed") == true
	hunt.load_best(data.get("best"))
	_mind_label()
	for dog: Variant in crew.dogs:
		if is_instance_valid(dog):
			dog.queue_free()
	crew.dogs.clear()
	var rows: Variant = data.get("dogs")
	if rows is not Array:
		rows = [data.get("dog")]
	for row: Variant in (rows as Array).slice(0, DogPack.MOST):
		if row is Dictionary and Breeds.known(row.get("coat")):
			_bring_back(row)


func _bring_back(kept: Dictionary) -> void:
	var coat: String = kept["coat"]
	var dog := Dog.new()
	dog.site = int(Save.number(kept.get("site"), -1, -1, Spawns.STRAYS.size() - 1))
	dog.fur = kept["fur"] if kept.get("fur") is String else ""
	# One from before the packs gets its nature from where it was found.
	dog.soul = int(Save.number(kept.get("soul"), hash([coat, dog.site]) & 0xFFFFFF, 0, 0xFFFFFF))
	dog.order = {"stay": Dog.Order.STAY, "home": Dog.Order.HOME}.get(str(kept.get("order")), Dog.Order.FOLLOW)
	if dog.order == Dog.Order.FOLLOW and not crew.room_along():
		dog.order = Dog.Order.HOME if crew.has_home() else Dog.Order.STAY
	dog.setup(self, coat, _kept_spot(kept), 0.0)
	dog.dog_name = Breeds.clean_name(kept.get("name"))
	if dog.dog_name == "":
		dog.dog_name = Dog.NAMES[coat][0]
	dog.trust = 1.0
	dog.bond = Save.number(kept.get("bond"), 0.6, 0.0, 1.0)
	dog.fights = int(Save.number(kept.get("fights"), 0, 0, 9999))
	dog.food = Save.number(kept.get("food"), 100.0, 0.0, 100.0)
	dog.water = Save.number(kept.get("water"), 100.0, 0.0, 100.0)
	dog.remember(kept)
	dog.health = Save.number(kept.get("health"), dog.full_health, 1.0, dog.full_health)
	if kept.get("downed") == true:
		dog.downed = true
		dog.health = 0.0
	add_child(dog)
	_take_on(dog)
	for stray: Variant in strays:
		if is_instance_valid(stray) and stray.site == dog.site:
			stray.queue_free()


## One that was told to stay is where it was left, if that is anywhere near, and one that lives at the
## base is there. Any other is at its person's side.
func _kept_spot(kept: Dictionary) -> Vector3:
	var at: Variant = kept.get("at")
	if at is Array and at.size() == 3 and at.all(func(n: Variant) -> bool: return typeof(n) in [TYPE_INT, TYPE_FLOAT] and is_finite(n)):
		var spot := Vector3(at[0], at[1], at[2])
		if spot.distance_to(here) < 150.0 or kept.get("order") == "home":
			return spot
	var n := crew.dogs.size()
	return places_behind()[-1] + player_view().cross(Vector3.UP) * (1.6 if n % 2 == 0 else -1.6) - player_view() * (n / 2) * 1.3


func save() -> bool:
	_save_wait = SAVE_EVERY
	return Save.write(Save.owner_key(), pack_state())


func restore() -> void:
	load_state(Save.read(Save.owner_key()))
