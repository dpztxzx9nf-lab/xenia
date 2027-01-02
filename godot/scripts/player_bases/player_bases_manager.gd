extends "res://scripts/player_bases/player_base_compound.gd"
## Drop-anywhere modular tycoon compounds. Plant a Base Core on valid surface terrain,
## then snap functional stations into bays. Hidden from the public tunnel map.
##
## This is the player's own base, and the way to everybody else's: `guests` has the ones that
## stand in the same shared world. shared_base_rules.gd says who may do what in them.

const Pull := preload("res://scripts/player_bases/base_pull.gd")
const BESIDE_PAD := 11.0  # Metres from the garage pad to a helicopter that it still serves.
const News := preload("res://scripts/world_gen/world_news.gd")
const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")
const Guest := preload("res://scripts/player_bases/guest_base.gd")
const ClanTag := preload("res://scripts/player_bases/clan_tag.gd")
const Builder := preload("res://scripts/player_bases/player_base_builder.gd")
const BayUpgrade := preload("res://scripts/player_bases/bay_upgrade.gd")
const LarderUi := preload("res://scripts/player_bases/larder_ui.gd")
const Watch := preload("res://scripts/player_bases/base_attack_watch.gd")
const CarParts := preload("res://scripts/vehicle_gear/car_parts.gd")
const GarageScreen := preload("res://scripts/vehicle_gear/garage_screen.gd")
const Overlay := preload("res://scripts/gunsmith_field.gd")
const ModBench := preload("res://scripts/weapon_mods/weapon_mod_bench_ui.gd")
const Preview := preload("res://scripts/player_bases/player_base_preview.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Tuning := preload("res://scripts/progression/gun_tuning.gd")
const Goods := preload("res://scripts/trade/goods.gd")
const MoneyKey := preload("res://scripts/world_gen/money_key.gd")
const Stations := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Drains := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const NewGround := preload("res://scripts/player_bases/new_ground.gd")
const StatusUi := preload("res://scripts/player_bases/base_status_ui.gd")
const Gear := preload("res://scripts/field_gear/field_gear.gd")
const Hints := preload("res://scripts/player_bases/base_hints.gd")

const CORE_COST_HARDWARE := 0
const CORE_COST_SCRAP := 0
const TURRET_SCAN := 0.2
const RIG_SAVE := 30.0  # Seconds.
const ARMOR := 25  # And for armor.
const TENDS := 20.0  # Seconds between two looks at the weather over the beds.
const RESTAMPS := 600
const TENDED_NEAR := 400.0  # Metres from the core in which the weather here is the weather there.
const BRACE := 1.1  # Seconds of the key to shore up a wall.
const HOLD := 0.8  # Seconds of the key to plant a core.
const STOP_CLEAR := 6.0  # Metres from the public stops, the power line and the railway.
const STATION_CLEAR := 30.0  # From the core to the stairs of a pod station, so no wall gets near them however it is turned.
const ROAD_CLEAR := 1.5
const MOST_RISE := 6.5  # From the lowest to the highest ground inside the walls.
const SMALL := 1.5  # Metres. Whatever is smaller may stand in the yard.
const TELL_EVERY := 0.25
const STRIKES_EVERY := 0.1
const PATHS_EVERY := 0.5  # Seconds between two looks at who brings which skill path.
const PATH_AGAIN := 6.0  # Before an owner who has not answered is told again.
const WORK := 2.4  # Seconds of the key for a workout.
const KICK_EVERY := 0.8
const AWAY_LINES := 3  # Of what happened while the owner was away.
const PARKED_CLEAR := 2.5  # Metres outside the walls that vehicles must keep from a new place.
const STEP_BACK := 3.4  # From the core to where its owner stands once the base has come to them.
const GOOD := UiKit.GOOD
const BAD := UiKit.BAD
const AMBER := UiKit.AMBER

const STIRS := 2.0  # Seconds.
const TELLS_STIR := 20.0  # Metres. Smaller steps are not worth a message to everybody.

var _stirs := 0.0
var _cooked := 0.0  # Seconds that it still smells.
var household := Household.new(self)
var _map_known := 0  # How much of the map there was when this base was saved: see new_ground.gd.
var builder: Builder
var upgrade: BayUpgrade
var larder_ui: LarderUi
var status_ui: StatusUi
var overlay: Overlay
var garage: GarageScreen
var mod_bench: ModBench
var preview: Preview
var prompt: LootHud
var watch: Watch  # Attacks of infected on this base and the others.
var guests: Dictionary[int, Guest] = {}  # peer -> their base
## Who would like to be let into the clan: ClanPass uid -> {name, peer}.
var wishes: Dictionary = {}

var _world: Node
## What the rig has made and nobody has fetched yet.
var rig_hardware := 0.0
var stash_goods: Dictionary[String, int] = {}  # What its owner trades with. Nobody else sees or takes it.
var old_cash: Array = []
var rig_scrap := 0.0
## Minutes it has run that have not earned XP yet.
var rig_minutes := 0.0
var _rig_save := RIG_SAVE
var _rig_told := false
var _ditch_left := 0.0  # Seconds until the trench is burnt out, or full again.
var _turret_wait := 0.0
var _money_key := MoneyKey.new()
var _held := -1.0  # How long the key has been down on what it is held for, or -1.
## Looking for a place for the core. Only then does the ground offer one. The backpack and the pause
## menu start it, Escape (hud/world_hud.gd) or a shot ends it. With a base already standing it is a
## new place for that one, which stays as it is until the new place is confirmed.
var placing := false
var placing_yard := ""  # Kind being put down on a snap, or empty.
var placing_yard_on: Node3D  # Whose compound it goes on.
var placing_frame := ""  # Snap-grid piece being put down, or empty.
var placing_frame_on: Node3D
var frame_mat := "wood"
var frame_story := 0
var frame_bay := -1  # Which station a bay piece moves.
var _who := "local"
var _qa_clan := ""
var _me := 0  # Who we were in the world that heard of this base.
var _told := ""
var _tell_wait := 0.0
var _asked: Dictionary[int, Dictionary] = {}  # number -> what was asked of whom, and paid for it
var _next_ask := 1
var _crowded := false
var _way_asked := []
var _way_told := ""
var _heard_away: Array[int] = [0, 0, 0, 0]  # The last absence this base was told of: its number, how far on it was, and the hardware and scrap lost by then.
var _strike_wait := 0.0
var _purses: Dictionary[int, Dictionary] = {}
var _raid_told := -INF
var _hint_wait := 0.0
var hints_step := Hints.CORE
var _hints_told := -1
var _frost_told := false
var _stall_told := false
var _was_warm := false  # Whether the power was on when somebody last looked.
var _seed := 0  # What is planted next, as in Farm.CROPS.
var _tends := 0.0
var _paths_wait := 0.0
var _path_told: Dictionary[int, float] = {}  # peer -> seconds until they are told of this player's path again
var _worked := -1.0  # How long the training post has been worked, or -1.
var bowls_open := false  # For checks. In play the bowls open once kept dogs eat, with `pack` in the wildlife.
var _tended := 0  # When the weather was last looked at, for all that fell while nobody was here.


static func boot(world: Node, zone: Node3D, player: CharacterBody3D) -> Node3D:
	var made := new()
	made.setup(world, zone, player)
	world.add_child(made)
	return made


func setup(world: Node, zone: Node3D, player: CharacterBody3D) -> void:
	name = "PlayerBases"
	_world = world
	_zone = zone
	_player = player
	trade = world.get("trading") if world else null


func _ready() -> void:
	if _zone:
		global_transform = _zone.global_transform
	prompt = LootHud.new()
	prompt.name = "PlayerBasePrompt"
	add_child(prompt)
	builder = Builder.new()
	builder.setup(self)
	add_child(builder)
	upgrade = BayUpgrade.new()
	upgrade.setup(self)
	add_child(upgrade)
	larder_ui = LarderUi.new()
	larder_ui.setup(self)
	add_child(larder_ui)
	status_ui = StatusUi.new()
	status_ui.setup(self)
	add_child(status_ui)
	overlay = Overlay.new()
	add_child(overlay)
	if _world and is_instance_valid(_world.get("fittings")):
		garage = GarageScreen.new()
		garage.setup(_world, _player)
		add_child(garage)
	mod_bench = ModBench.new()
	add_child(mod_bench)
	# The two screens lead to each other, with the gun that was being looked at.
	overlay.mods_wanted.connect(func() -> void:
		var gun: String = overlay.kind
		overlay.close()
		mod_bench.open_for(_player, gun))
	mod_bench.parts_wanted.connect(func() -> void:
		mod_bench.close()
		overlay.open_for(_player, mod_bench.kind))
	preview = Preview.new()
	add_child(preview)
	watch = Watch.new()
	watch.setup(self)
	add_child(watch)
	_who = _account()
	owner_id = _who
	owner_uid = ClanPass.uid()
	load_state()
	if _planted:
		if _map_known < NewGround.NOW:
			_off_new_ground()
		_raise()


## Something has been built where this base was saved, or beside it: see new_ground.gd.
func _off_new_ground() -> void:
	var now := NewGround.fit(_at, _yaw, _map_known)
	if (now["at"] as Vector3).is_equal_approx(_at):
		return
	_at = now["at"]
	save_state()
	if now["moved"]:
		prompt.toast("The world has grown here. Your base moved to open ground nearby, with everything in it.", GOOD)


func _exit_tree() -> void:
	SkillTrees.bench_scale = 1.0
	SkillTrees.lab_scale = 1.0
	save_state()
	super()
	Look.clear()


func _process(delta: float) -> void:
	if placing and _gives_up():
		stop_placing()
	if placing_yard != "" and _gives_up():
		stop_yard()
	if placing_frame != "" and _gives_up():
		stop_frame()
	_turret_wait -= delta
	if _planted:
		_run_prod(delta)
		_run_rig(delta)
	if _planted and _turret_wait <= 0.0:
		_turret_wait = TURRET_SCAN
		_tick_turrets()
		_tick_yard()
	_cull()
	_aim(delta, _world.get("_zombies") if _world else null)
	_smoke(delta)
	_hold_bunk()
	_mind_ditch(delta)
	_show_preview()
	_mind_farm(delta)
	_mind_stir(delta)
	_mind_paths(delta)
	_tick_shared(delta)
	watch.tick(delta)
	if _planted:
		household.tick(delta)
		_mind_hints(delta)
	_mind_lab()


## Whether a place in world metres is inside anybody's walls.
func inside(spot: Vector3) -> bool:
	return walls_in(spot) or guests.values().any(func(guest: Guest) -> bool: return guest.walls_in(spot))


func start_placing() -> void:
	if _player == null or _player.dying:
		return
	if _planted:
		var why := _move_trouble()
		if why != "":
			prompt.toast(why, BAD)
			return
		prompt.toast("Go to the new place. Your base stays where it is until you confirm", AMBER)
	placing = true


## What the buttons that start it say.
func place_words() -> String:
	return "MOVE BASE" if _planted else "PLACE BASE CORE"


## Why the base cannot leave where it stands now, or nothing.
func _move_trouble() -> String:
	if is_instance_valid(_player.ride_vehicle):
		return "Get out of the vehicle first"
	return "You cannot move your base while infected are coming for it" if watch.under_attack() or watch.night.expects() else ""


func stop_placing() -> void:
	placing = false
	_held = -1.0


## The core is down, or the player has something else to do.
func _gives_up() -> bool:
	if _player == null or _player.dying or _player.in_match or is_instance_valid(_player.ride_vehicle):
		return true
	if Boot.map_open or _player.overlay_locked or _player.chat_controls_locked:
		return false
	return Input.is_action_just_pressed("attack") or Input.is_action_just_pressed("pad_back")


func ui_open() -> bool:
	return (garage != null and garage.is_open()) or (builder != null and builder.ui_open()) or (upgrade != null and upgrade.ui_open()) or (larder_ui != null and larder_ui.is_open()) or (status_ui != null and status_ui.is_open()) or (overlay != null and overlay.is_open()) or (mod_bench != null and mod_bench.is_open())


func offered() -> String:
	return prompt.offered() if prompt else ""


func planted() -> bool:
	return _planted


func markers() -> Array:
	# Hidden off the public tunnel map until physically discovered.
	return []


func on_tunnel_map() -> bool:
	return false


## Permission mask for a visitor. QA passes a fake id and clan.
func permissions_for(who: String, clan: String) -> Dictionary:
	var owner := who == owner_id or who == _who
	var mate := shared and clan_tag != "" and clan == clan_tag
	var allowed := owner or mate
	return {
		"build": allowed,
		"storage": allowed,
		"turret": allowed,
		"respawn": allowed,
		"owner": owner,
	}


func can_build(who := "", clan := "") -> bool:
	return bool(permissions_for(who if who != "" else _who, clan if clan != "" else _clan_of_player())["build"])


func valid_surface(spot: Vector3) -> Dictionary:
	# Live-world places are zone-local world metres: x east, z south, y over the sea.
	var local := spot
	if _zone and _zone.has_method("is_underground") and _zone.is_underground(local):
		return {"ok": false, "why": "Cores stay on the surface, off the tunnels"}
	if _zone and _zone.has_method("in_camp") and _zone.in_camp(_zone.to_global(local) if _zone else local):
		return {"ok": false, "why": "The plaza is not a compound site"}
	var height := Places.height_at(local.x, local.z)
	if _zone and _zone.has_method("height_at"):
		height = float(_zone.height_at(local.x, local.z))
	if height < Catalog.SEA_CLEAR:
		return {"ok": false, "why": "Need dry surface terrain"}
	var slope := _slope(local.x, local.z)
	if slope > Catalog.SLOPE_MAX:
		return {"ok": false, "why": "Ground is too steep"}
	if _zone and _zone.get("field") is WorldField and Places.Density.clears(_zone.field, local.x, local.z, STOP_CLEAR):
		return {"ok": false, "why": "Too close to a roadside place or the railway"}
	if Stations.stairs_near(local, STATION_CLEAR) >= 0:
		return {"ok": false, "why": "Too close to a pod station"}
	if Drains.way_near(local, NewGround.CORNER) >= 0:
		return {"ok": false, "why": "Too close to a way underground"}
	if _planted and not placing and Vector2(local.x - _at.x, local.z - _at.z).length() < Catalog.MIN_GAP:
		return {"ok": false, "why": "A compound already stands here"}
	for guest: Guest in guests.values():
		if Vector2(local.x - guest._at.x, local.z - guest._at.z).length() < Catalog.MIN_GAP:
			return {"ok": false, "why": "%s already has a compound here" % guest.owner_id}
	var why := _in_the_way(Vector3(local.x, height, local.z), _facing())
	if why != "":
		return {"ok": false, "why": why}
	return {"ok": true, "why": "", "at": Vector3(local.x, height, local.z)}


## Which way a base would be turned that is planted now.
func _facing() -> float:
	return _player.look_yaw if _player and _player.get("look_yaw") != null else 0.0


## Why the walls of a compound would not fit here, or nothing. This is asked every frame while
## somebody chooses a place, so the answer is kept until they have moved or turned.
func _in_the_way(at: Vector3, yaw: float) -> String:
	var asked := [at.snappedf(0.2), snappedf(yaw, 0.05), Time.get_ticks_msec() / 400]
	if asked != _way_asked:
		_way_asked = asked
		_way_told = _measure_site(at, yaw)
	return _way_told


func _measure_site(at: Vector3, yaw: float) -> String:
	var field := Places.field()
	var half := Catalog.COMPOUND
	var low := INF
	var high := -INF
	for i in 7:
		for j in 7:
			var spot := at + Vector3(lerpf(-half, half, i / 6.0), 0, lerpf(-half, half, j / 6.0)).rotated(Vector3.UP, yaw)
			if field.roads and field.roads.gap_at(spot.x, spot.z) < ROAD_CLEAR:
				return "Too close to a road"
			var h := field.height_at(spot.x, spot.z)
			low = minf(low, h)
			high = maxf(high, h)
	if low < Catalog.SEA_CLEAR:
		return "Too close to the water"
	if high - low > MOST_RISE:
		return "Ground is too steep"
	return "Something already stands here" if _built_on(at, yaw, low, high) else ""


## Whether a building, a wall or anything else of some size stands inside the walls.
func _built_on(at: Vector3, yaw: float, low: float, high: float) -> bool:
	if _zone == null or not _zone.is_inside_tree():
		return false
	var room := BoxShape3D.new()
	room.size = Vector3(Catalog.COMPOUND * 2.0 + 0.6, high - low + 3.0, Catalog.COMPOUND * 2.0 + 0.6)
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = room
	ask.collision_mask = 1
	ask.transform = _zone.global_transform * Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, low + 0.3 + room.size.y * 0.5, at.z))
	# A base that moves makes room for itself.
	var own: Array[RID] = []
	for part: Node3D in [_root] + _ladders.values():
		if is_instance_valid(part):
			for body: StaticBody3D in part.find_children("*", "StaticBody3D", true, false):
				own.append(body.get_rid())
	ask.exclude = own
	for hit in _zone.get_world_3d().direct_space_state.intersect_shape(ask, 64):
		var body := hit["collider"] as StaticBody3D
		# The tiles of the land know their middle. Nothing else does.
		if body == null or body.has_meta(&"middle"):
			continue
		if _breadth(body, hit["shape"]) > SMALL:
			return true
	return false


static func _breadth(body: StaticBody3D, index: int) -> float:
	var shape := body.shape_owner_get_shape(body.shape_find_owner(index), 0)
	if shape is BoxShape3D:
		return (shape as BoxShape3D).size[(shape as BoxShape3D).size.max_axis_index()]
	if shape is CylinderShape3D:
		return maxf(shape.radius * 2.0, shape.height)
	if shape is CapsuleShape3D:
		return shape.height
	if shape is SphereShape3D:
		return shape.radius * 2.0
	return INF if shape is not ConvexPolygonShape3D else shape.get_debug_mesh().get_aabb().get_longest_axis_size()


## The outline of the base on the ground, for as long as somebody is choosing where it goes.
func _show_preview() -> void:
	var choosing: bool = _player != null and not _player.dying and placing
	if not choosing:
		preview.hide()
		return
	var at := _zone.to_local(_player.global_position)
	var check := _can_place(at)
	at.y = Places.height_at(at.x, at.z)
	preview.present(at, _facing(), bool(check["ok"]))


func plant_core(spot: Vector3 = Vector3.INF) -> bool:
	last_error = ""
	if _planted:
		last_error = "You already have a Base Core"
		return false
	var here := spot
	if not here.is_finite():
		here = _zone.to_local(_player.global_position) if _zone and _player else Vector3.ZERO
	var check := valid_surface(here)
	if not bool(check["ok"]):
		last_error = String(check["why"])
		return false
	if not _pay(CORE_COST_HARDWARE, CORE_COST_SCRAP):
		return false
	wear = {}
	shut_down = false
	unlit = false
	if not _planted:
		stir = 0.0
	flood = -1
	ditch = Works.READY
	_at = check["at"]
	_yaw = _facing()
	_planted = true
	rank = Tiers.CAMP
	raid_held = false
	hints_step = Hints.CORE
	_hints_told = -1
	owner_id = _who
	prod = Prod.fresh()
	_raise()
	save_state()
	_award_build()
	if prompt:
		prompt.toast("Base Core planted. %s" % Hints.words(hints_step), UiKit.GOOD)
	return true


## Whether the base may stand here: a new one, or the one there is with all that it holds.
func _can_place(here: Vector3) -> Dictionary:
	var check := valid_surface(here)
	if _planted and bool(check["ok"]):
		var why := _move_trouble()
		if why == "":
			why = _someone_there(check["at"], _facing())
		if why != "":
			return {"ok": false, "why": why}
	return check


## A whole base would come down on whatever is parked here and on whoever stands in it.
func _someone_there(at: Vector3, yaw: float) -> String:
	if _world == null:
		return ""
	var parked: Array = _world.buggies.values() + (_world.aircraft.helicopters.values() if _world.aircraft else [])
	for craft: Variant in parked:
		if is_instance_valid(craft) and _off(craft, at, yaw).length() < 40.0:
			var off := _off(craft, at, yaw)
			if maxf(absf(off.x), absf(off.z)) < Catalog.COMPOUND + PARKED_CLEAR:
				return "Move the vehicle out of the way"
	for body: Variant in _world.remotes.values():
		if is_instance_valid(body) and _hits_solid(_off(body, at, yaw)):
			return "Somebody is standing in the way"
	return ""


func _off(what: Node3D, at: Vector3, yaw: float) -> Vector3:
	return (_zone.to_local(what.global_position) - at).rotated(Vector3.UP, -yaw)


## Whether somebody at this place, from the core, would be inside a wall or a machine.
func _hits_solid(off: Vector3) -> bool:
	if absf(off.y) > WALLED_UP:
		return false
	var flat := Vector3(off.x, 0.0, off.z)
	if walls_tier > 0 and absf(maxf(absf(off.x), absf(off.z)) - Catalog.COMPOUND) < 1.0:
		return true
	if flat.length() < 1.8 or Catalog.home_of(_bays) < 0 and flat.distance_to(Catalog.BUNK) < 1.8:
		return true
	for path in Talents.PATHS:
		if talent(path) > 0 and flat.distance_to(Talents.SPOTS[path][0]) < 1.4:
			return true
	for i in Catalog.BAYS:
		if not bay_of(i).is_empty() and flat.distance_to(Catalog.bay_offset(i)) < (3.0 if i < Catalog.RING else 3.9 if Catalog.is_lot(i) else 2.2):
			return true
	return false


## Take the whole base to another place. Nothing about it changes but where it stands and which way
## it faces, and if the place is no good it stays where it is. Vehicles stay where they are parked:
## they belong to the world. Friends and the server hear of it like of any other change, see `pack`.
func move_core(spot: Vector3 = Vector3.INF) -> bool:
	last_error = ""
	if not _planted:
		last_error = "Plant a Base Core first"
		return false
	var was := placing
	placing = true
	var check := _can_place(spot if spot.is_finite() else _zone.to_local(_player.global_position))
	placing = was
	if not bool(check["ok"]):
		last_error = String(check["why"])
		return false
	let_down_parked(_garage_pad())
	var gone: float = watch.Attacks._flat(_at, check["at"])
	if gone > stir:
		stir = 0.0  # Nobody has heard of it over there.
	_at = check["at"]
	_yaw = _facing()
	_crowded = false
	_raise()
	save_state()
	_step_back()
	push_out(self)
	_settle_guests()
	prompt.toast("Your base stands here now", GOOD)
	return true


## Whoever carried it here stands where the core is now.
func _step_back() -> void:
	var off := _off(_player, _at, _yaw)
	if not _hits_solid(off):
		return
	var to := _at + Vector3(0, 0, STEP_BACK).rotated(Vector3.UP, _yaw)
	to.y = Places.height_at(to.x, to.z) + 0.1
	_player.global_position = _zone.to_global(to)
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()


## A parked vehicle hardly looks at the ground, so it is told that the floor of its garage goes. The
## dedicated server does the same for everybody, see coop/base_walls.gd.
func let_down_parked(pad: Vector3) -> void:
	if _world == null or not pad.is_finite():
		return
	for craft: Node3D in _world.buggies.values():
		if _zone.to_local(craft.global_position).distance_to(pad) < UNDER_WHEELS:
			craft._wake()


## Walls that come up around infected must not shut them in, if this game runs them.
func push_out(base: Node3D) -> void:
	if _world and watch._runs():
		base.clear_out(_world._zombies.values())


func place_or_upgrade(kind: String, bay: int) -> bool:
	last_error = ""
	if not _planted:
		last_error = "Plant a Base Core first"
		return false
	if not can_build():
		last_error = "No build permission"
		return false
	var next := next_tier(kind, bay)
	if next == 0 or not _pay(priced_hardware(kind, next), priced_scrap(kind, next)):
		return false
	_set_station(kind, bay, next)
	_award_build()
	if kind == "walls":
		note_tier("Walls tier %d" % walls_tier)
	elif next >= 3:
		note_tier("%s tier 3" % String(Catalog.spec(kind).get("short", kind)))
	return true


## Whether this compound can rise one rank. Materials are checked by whoever pays.
func _rank_ready() -> int:
	last_error = ""
	if not _planted:
		last_error = "Plant a Base Core first"
		return 0
	if not can_build():
		last_error = "No build permission"
		return 0
	var next := Tiers.next_rank(rank)
	if next == 0:
		last_error = "This is a Fortress"
		return 0
	if Tiers.needs_raid(next) and not raid_held:
		last_error = "Hold a raid at %s first" % Tiers.name_of(rank)
		return 0
	return next


## Raise the compound one rank, if the materials are there and a raid at this rank was held.
func raise_rank() -> bool:
	var next := _rank_ready()
	if next == 0:
		return false
	if not _pay(Tiers.cost_hardware(next), Tiers.cost_scrap(next)):
		return false
	_take_rank(next)
	_award_build()
	_rank_stood()
	return true


## A clanmate already paid on their own game. Raise without charging this owner again.
func take_paid_rank(hardware: int, scrap: int) -> bool:
	var next := _rank_ready()
	if next == 0:
		return false
	if hardware != Tiers.cost_hardware(next) or scrap != Tiers.cost_scrap(next):
		last_error = "The rank cost has changed"
		return false
	_take_rank(next)
	_rank_stood()
	return true


func _take_rank(next: int) -> void:
	rank = Tiers.clamp_rank(next)
	raid_held = false
	walls_tier = maxi(walls_tier, Tiers.walls_of(rank))
	_raise()
	save_state()


## Walls, landmarks, sound and a screen line for the rank that just went up.
func _rank_stood() -> void:
	note_tier("%s stands" % Tiers.name_of(rank))
	if watch and watch.hud:
		watch.hud.announce("%s STANDS" % Tiers.name_of(rank).to_upper(), Tiers.unlock_words(rank), "clear")
	if watch:
		watch._play("clear", self)
	_pulse_core()
	if prompt:
		prompt.toast("%s stands. %s" % [Tiers.name_of(rank), Tiers.unlock_words(rank)], GOOD)


func _pulse_core() -> void:
	if _core == null:
		return
	var lamp: OmniLight3D = _core.get_node_or_null(^"CoreLamp")
	if lamp == null:
		return
	var was := lamp.light_energy
	lamp.light_energy = was * 2.4
	get_tree().create_timer(1.6).timeout.connect(func() -> void:
		if is_instance_valid(lamp):
			lamp.light_energy = was
	)


func move_bay(from: int, to: int) -> bool:
	last_error = ""
	if not _planted:
		last_error = "Plant a Base Core first"
		return false
	if not can_build():
		last_error = "No build permission"
		return false
	if not can_move_bay(from, to):
		return false
	_shift_bay(from, to)
	return true


func set_branch(bay: int, branch: String) -> bool:
	last_error = ""
	if not can_build():
		last_error = "No build permission"
		return false
	if not can_set_branch(bay, branch):
		return false
	var held: Dictionary = _bays[str(bay)]
	var had := String(held.get("branch", ""))
	if had != "":
		var hardware := priced_hardware_respec(int(held["tier"]))
		var scrap := priced_scrap_respec(int(held["tier"]))
		if not _pay(hardware, scrap):
			return false
	held["branch"] = branch
	_bays[str(bay)] = held
	_fit_vault()
	_shut_vault()
	_raise()
	save_state()
	return true


## What no longer fits after a store shrinks goes back to the owner.
func _fit_vault() -> void:
	if trade == null:
		return
	var extra_h := maxi(0, stash_hardware - vault_shelf())
	var extra_s := maxi(0, stash_scrap - vault_room())
	if extra_h > 0:
		stash_hardware -= extra_h
		trade.add_hardware(extra_h, "Store", true)
	if extra_s > 0:
		stash_scrap -= extra_s
		trade.add_scrap(extra_s, "Store", true)


## Trade Post: scrap into hardware, at a posted rate.
func swap_scrap(scrap: int) -> bool:
	last_error = ""
	if branch_of("vault") != "trade_post" or not works("vault"):
		last_error = "Build a Trade Post first"
		return false
	scrap = clampi(scrap, 1, 40)
	var hardware := maxi(1, scrap / 8)
	if trade == null or trade.within_reach().y < scrap:
		last_error = "Need %d scrap" % scrap
		return false
	if not trade.pay(0, scrap):
		last_error = "Need %d scrap" % scrap
		return false
	if stash_hardware + hardware <= vault_shelf():
		stash_hardware += hardware
		save_state()
	else:
		trade.add_hardware(hardware, "Trade Post", true)
	return true


func _shift_bay(from: int, to: int) -> void:
	var held: Dictionary = (_bays[str(from)] as Dictionary).duplicate()
	_bays.erase(str(from))
	_bays[str(to)] = held
	if _farm.has(str(from)):
		_farm[str(to)] = _farm[str(from)]
		_farm.erase(str(from))
	var worn := "b%d" % from
	if wear.has(worn):
		wear["b%d" % to] = wear[worn]
		wear.erase(worn)
	if String(held.get("kind", "")) == "garage":
		let_down_parked(_garage_pad())
	_raise()
	save_state()


## Ask the night horde to come now, with the usual radio warning, so this rank can be held.
func call_rank_raid() -> bool:
	last_error = ""
	if not _planted:
		last_error = "Plant a Base Core first"
		return false
	if rank >= Tiers.LAST:
		last_error = "This is a Fortress"
		return false
	if raid_held:
		last_error = "This rank already held a raid"
		return false
	if watch == null or watch.night == null or watch.night.siege == null:
		last_error = "No raid can be called from here"
		return false
	if watch.night.siege.on(watch._me()):
		last_error = "A raid is already coming"
		return false
	if watch._runs():
		if not watch.night.siege.call_rank_raid(watch._me()):
			last_error = "The raid could not set out"
			return false
	elif Net.using_dedicated:
		_send({"do": "rank_raid"})
	else:
		_send_to(int(_world._keeper), {"do": "rank_raid"})
	if prompt:
		prompt.toast("Radio: a proving raid is heading for your %s" % Tiers.name_of(rank), AMBER)
	return true


func note_raid_held() -> void:
	if not raid_held:
		raid_held = true
		save_state()


func _mind_hints(_delta: float) -> void:
	if hints_step >= Hints.DONE or _player == null or prompt == null:
		return
	if _player.dying or builder.ui_open() or status_ui.is_open():
		return
	var near := _zone != null and _zone.to_local(_player.global_position).distance_to(_at) < 18.0
	var going: bool = watch != null and watch.night != null and watch.night.expects()
	var next := Hints.advance(hints_step, near, tier_of("generator") > 0, going, raid_held, rank)
	if next != hints_step:
		hints_step = next
		save_state()
	if hints_step >= Hints.DONE or not near:
		return
	if _hints_told != hints_step:
		_hints_told = hints_step
		prompt.toast(Hints.words(hints_step), AMBER)



func _set_station(kind: String, bay: int, tier: int) -> void:
	if kind == "walls":
		walls_tier = tier
	elif Catalog.WORKS.has(kind):
		fitted[kind] = tier
	else:
		var key := str(bay)
		var fresh := {"kind": kind, "tier": tier}
		var had := bay_of(bay)
		if String(had.get("kind", "")) == kind and String(had.get("branch", "")) != "":
			fresh["branch"] = String(had["branch"])
		if kind in Farm.KINDS:
			# How it stands until now, by what was there, so the new parts begin to work from here on.
			_farm[key] = Farm.stand(_farm.get(key, {}), had if had.get("kind") == kind else fresh, Farm.now(), farm_sky())
		_bays[key] = fresh
		if kind == "generator":
			if prod is not Dictionary or prod.is_empty():
				prod = {"at": Prod.now(), "fuel": 0.0, "wood": 0.0, "parts": 0.0, "scrap": 0.0}
			if float(prod.get("fuel", 0.0)) <= 0.0:
				prod["fuel"] = Prod.STARTER
				prod["at"] = Prod.now()
			prod = stood_prod()
	# New plates and new parts, whatever the old ones looked like.
	for part: String in wear.keys():
		if part.begins_with("w") if kind == "walls" else part == "b%d" % bay:
			wear.erase(part)
	_shut_vault()
	_raise()
	save_state()


## Repairs one part, or all of them.
func mend(part := "") -> bool:
	last_error = ""
	if wear.is_empty() or part != "" and not wear.has(part):
		return false
	if not can_build():
		last_error = "No build permission"
		return false
	var price := mend_price(part)
	if not _pay(price.x, price.y):
		return false
	_mended(part)
	return true


## Shores up a section in the middle of an attack.
func brace(part: String) -> bool:
	last_error = ""
	if not wear.has(part) or stage_of(part) == 2 or not _pay(0, brace_price()):
		return false
	_braced(part)
	save_state()
	return true


## Which side the floodlight shines on. -1 for none.
func turn_flood(side: int) -> void:
	flood = side if tier_of("floods") > 0 else -1
	save_state()


func light_ditch(side: int) -> bool:
	last_error = ""
	if tier_of("trench") <= 0 or ditch != Works.READY or not _pay(0, Works.LIGHT_UP):
		return false
	_light(side)
	return true


func _light(side: int) -> void:
	ditch = side
	_ditch_left = Works.BURNS


## It burns out, and then the fuel has to soak in again.
func _mind_ditch(delta: float) -> void:
	if ditch == Works.READY:
		return
	_ditch_left -= delta
	if _ditch_left > 0.0:
		return
	_ditch_left = Works.SOAKS if ditch >= 0 else 0.0
	ditch = Works.SOAKING if ditch >= 0 else Works.READY


func _mended(part: String) -> void:
	if part == "":
		wear = {}
	else:
		wear.erase(part)
	_shut_vault()
	_show_wear(wear)
	save_state()


## Once the vault holds again, what lay in front of it is back inside.
func _shut_vault() -> void:
	if works("vault") or tier_of("vault") == 0:
		loose = Vector2i.ZERO


## Money leaves the vault and nobody here is given it: it was spent, or somebody took it. Says how
## much that really was.
func lose_vault(hardware: int, scrap: int) -> Vector2i:
	var lost := Vector2i(clampi(hardware, 0, stash_hardware), clampi(scrap, 0, stash_scrap))
	stash_hardware -= lost.x
	stash_scrap -= lost.y
	save_state()
	return lost


## What infected have done to this base, as the game that runs them says: [part, how hard].
## `by` is the name of the player who did it, or "" for infected.
func suffer(rows: Array, by := "") -> void:
	if not _planted:
		return
	var was := wear.duplicate()
	for row: Variant in rows:
		if row is not Array or (row as Array).size() != 2 or not Catalog.is_part(row[0]) or not ClanPass.number(row[1]):
			continue
		var part: String = row[0]
		var whole := part_hp(part)
		if whole > 0.0 and stage_of(part) == 2 and by == "":
			household.bitten(part, clampf(float(row[1]), 0.0, 400.0))
		if whole <= 0.0 or stage_of(part) == 2:
			continue
		wear[part] = clampf(float(wear.get(part, 0.0)) + clampf(float(row[1]), 0.0, 400.0) * Catalog.BITE / whole * 100.0, 0.0, 100.0)
		if stage_of(part) == 2:
			_tell_broken(part, by)
			if Yard.is_part(part):
				_yard_broke(int(part.substr(1)))
			if part.begins_with("b") and bay_of(int(part)).get("kind") == "vault":
				loose = Vector2i(floori(stash_hardware * Rules.SPILLS), floori(stash_scrap * Rules.SPILLS))
				save_state()
	if wear == was:
		return
	_show_wear(was)
	if builder.ui_open() and builder.keeper == self:
		builder.refresh()
	if upgrade and upgrade.ui_open() and upgrade.keeper == self:
		upgrade.refresh()


func _station_hp(bay: int) -> float:
	var held := bay_of(bay)
	return 0.0 if held.is_empty() else Catalog.STATION_HP[clampi(int(held["tier"]), 1, Catalog.STATION_HP.size()) - 1]


func _tell_broken(part: String, by := "") -> void:
	if by != "":
		prompt.toast("%s broke your %s" % [by, part_title(part).to_lower()], BAD)
		return
	var kind := "gate" if part == "w%d" % gate_at() else "yard" if part.begins_with("y") else "frame" if part.begins_with("f") else "wall" if part.begins_with("w") else String(bay_of(int(part))["kind"])
	prompt.toast({
		"gate": "They broke down your gate", "wall": "They broke through your wall",
		"generator": "Your generator is broken. The turret and the rig have stopped" if tier_of("turret") > 0 else "Your generator is broken. The rig has stopped",
	}.get(kind, "Your %s is broken" % part_title(part).to_lower()), BAD)


func cycle_trim() -> void:
	var open := maxi(Tiers.trim_count(rank), trim_i + 1)
	trim_i = (trim_i + 1) % mini(open, Catalog.TRIM.size())
	_raise()
	save_state()


func cycle_accent() -> void:
	var open := maxi(Tiers.accent_count(rank), accent_i + 1)
	accent_i = (accent_i + 1) % mini(open, Catalog.ACCENT.size())
	_raise()
	save_state()


func toggle_banner() -> void:
	if not Tiers.lets_banner(rank) and not banner:
		last_error = "A clan banner opens at Stronghold"
		if prompt:
			prompt.toast(last_error, AMBER)
		return
	banner = not banner
	_raise()
	save_state()


func cycle_paint() -> void:
	if Tiers.paint_count(rank) <= 0 and paint_i == 0:
		last_error = "Yard paint opens at Outpost"
		if prompt:
			prompt.toast(last_error, AMBER)
		return
	var open := maxi(Tiers.paint_count(rank), paint_i + 1)
	paint_i = (paint_i + 1) % mini(open, Yard.PAINT.size())
	_raise()
	save_state()


func toggle_yard_flag() -> void:
	if not Tiers.lets_flag(rank) and not yard_flag:
		last_error = "A yard flag opens at Outpost"
		if prompt:
			prompt.toast(last_error, AMBER)
		return
	yard_flag = not yard_flag
	_raise()
	save_state()


func set_sign(text: String) -> void:
	sign_text = Yard.clean_sign(text)
	_raise()
	save_state()


func cycle_sign() -> void:
	if not Tiers.lets_sign(rank) and sign_text == "":
		last_error = "A yard sign opens at Outpost"
		if prompt:
			prompt.toast(last_error, AMBER)
		return
	var words: Array[String] = ["", "HOME", "KEEP OUT", "CLAN"]
	var i := words.find(sign_text)
	set_sign(words[(i + 1) % words.size()])


func cycle_gate_side() -> void:
	if walls_tier <= 0:
		last_error = "Build walls first"
		return
	gate_side = (gate_side + 1) % 4
	_raise()
	save_state()
	note_tier("Gate moved")


func cycle_wall_shape() -> void:
	if walls_tier <= 0:
		last_error = "Build walls first"
		return
	if not Tiers.lets_shape(rank) and wall_shape == 0:
		last_error = "Wall shapes open at Compound"
		if prompt:
			prompt.toast(last_error, AMBER)
		return
	wall_shape = (wall_shape + 1) % Yard.SHAPES.size()
	_raise()
	save_state()


func start_yard(kind: String) -> void:
	var on: Node = builder.keeper if builder and builder.keeper else self
	if kind == "flag" and not Tiers.lets_flag(int(on.rank)):
		last_error = "A yard flag opens at Outpost"
		if prompt:
			prompt.toast(last_error, AMBER)
		return
	if kind == "sign" and not Tiers.lets_sign(int(on.rank)):
		last_error = "A yard sign opens at Outpost"
		if prompt:
			prompt.toast(last_error, AMBER)
		return
	placing_yard = kind if Yard.known(kind) else ""
	placing_yard_on = on


func stop_yard() -> void:
	placing_yard = ""
	placing_yard_on = null


func place_yard(kind: String, slot: int, text := "", paid := false) -> bool:
	last_error = ""
	if not _planted:
		last_error = "Plant a Base Core first"
		return false
	if not can_build():
		last_error = "No build permission"
		return false
	if kind == "flag" and not Tiers.lets_flag(rank):
		last_error = "A yard flag opens at Outpost"
		return false
	if kind == "sign" and not Tiers.lets_sign(rank):
		last_error = "A yard sign opens at Outpost"
		return false
	if not Yard.fits(kind, slot):
		last_error = "That does not snap there"
		return false
	if Yard.taken_slots(yard).has(slot):
		last_error = "Something already stands there"
		return false
	if yard.size() >= Yard.MOST or Yard.count_of(yard, kind) >= int(Yard.spec(kind).get("most", 1)):
		last_error = "No room for another %s" % String(Yard.spec(kind).get("short", kind)).to_lower()
		return false
	var price := Yard.cost(kind)
	if not paid and not _pay(price.x, price.y):
		return false
	var row := {"kind": kind, "slot": slot, "on": true, "worn": 0}
	if kind == "sign":
		row["text"] = Yard.clean_sign(text if text != "" else sign_text)
	yard.append(row)
	_raise()
	save_state()
	_award_build()
	return true


func lift_yard(i: int) -> bool:
	last_error = ""
	if i < 0 or i >= yard.size() or not can_build():
		last_error = "Nothing to take up"
		return false
	yard.remove_at(i)
	var kept := {}
	for part: String in wear:
		if Yard.is_part(part):
			var n := int(part.substr(1))
			if n == i:
				continue
			kept["y%d" % (n - 1 if n > i else n)] = wear[part]
		else:
			kept[part] = wear[part]
	wear = kept
	_raise()
	save_state()
	return true


func toggle_yard_piece(i: int) -> void:
	if i < 0 or i >= yard.size():
		return
	var kind := String(yard[i]["kind"])
	if kind in Yard.LIGHTS:
		if int(yard[i].get("worn", 0)) >= 100:
			last_error = "It is shot out"
			return
		yard[i]["on"] = yard[i].get("on") == false
		_raise()
		save_state()
	elif kind == "sign":
		yard[i]["text"] = Yard.clean_sign(sign_text)
		_raise()
		save_state()


func cycle_frame_mat() -> void:
	var on: Node = builder.keeper if builder and builder.keeper else self
	var open: Array[String] = []
	for mat: String in Frame.MATS:
		if Frame.lets_mat(int(on.rank), mat):
			open.append(mat)
	if open.is_empty():
		return
	var i := open.find(frame_mat)
	frame_mat = open[(i + 1) % open.size()] if i >= 0 else open[0]


func cycle_frame_story() -> void:
	var on: Node = builder.keeper if builder and builder.keeper else self
	frame_story = (frame_story + 1) % Frame.stories(int(on.rank))


func start_frame(kind: String) -> void:
	var on: Node = builder.keeper if builder and builder.keeper else self
	if not Frame.lets_kind(int(on.rank), kind):
		last_error = Frame.refuse([], {"kind": kind, "x": 0, "z": 0, "y": 0, "turn": 0, "mat": frame_mat}, int(on.rank))
		if last_error == "":
			last_error = "That piece is not open yet"
		if prompt:
			prompt.toast(last_error, AMBER)
		return
	if kind in Frame.SHELL and not Frame.lets_mat(int(on.rank), frame_mat):
		frame_mat = "wood"
	frame_bay = -1
	if kind == "bay":
		for i in Catalog.BAYS:
			if not on.bay_of(i).is_empty() and not Frame.bay_spot(on.frame, i).is_finite():
				frame_bay = i
				break
		if frame_bay < 0:
			last_error = "Build a station first, or it is already on the grid"
			if prompt:
				prompt.toast(last_error, AMBER)
			return
	placing_frame = kind if Frame.known(kind) else ""
	placing_frame_on = on
	frame_story = clampi(frame_story, 0, Frame.stories(int(on.rank)) - 1)


func stop_frame() -> void:
	placing_frame = ""
	placing_frame_on = null


func place_frame(row: Dictionary, paid := false) -> bool:
	last_error = ""
	if not _planted:
		last_error = "Plant a Base Core first"
		return false
	if not can_build():
		last_error = "No build permission"
		return false
	var kind := String(row.get("kind", ""))
	var mat := String(row.get("mat", frame_mat))
	row = row.duplicate()
	row["kind"] = kind
	row["mat"] = mat if kind in Frame.SHELL else "wood"
	row["on"] = true
	if kind == "bay":
		row["bay"] = int(row.get("bay", frame_bay))
		if bay_of(int(row["bay"])).is_empty():
			last_error = "That station is not built"
			return false
	var why := Frame.refuse(frame, row, rank)
	if why != "":
		last_error = why
		return false
	var price := Frame.cost(kind, String(row["mat"]))
	if not paid and not _pay(price.x, price.y):
		return false
	frame.append(row)
	_raise()
	save_state()
	_award_build()
	return true


func lift_frame(i: int) -> bool:
	last_error = ""
	if i < 0 or i >= frame.size() or not can_build():
		last_error = "Nothing to take up"
		return false
	frame.remove_at(i)
	var kept := {}
	for part: String in wear:
		if Frame.is_part(part):
			var n := int(part.substr(1))
			if n == i:
				continue
			kept["f%d" % (n - 1 if n > i else n)] = wear[part]
		else:
			kept[part] = wear[part]
	wear = kept
	_raise()
	save_state()
	return true


func toggle_frame(i: int) -> void:
	if i < 0 or i >= frame.size():
		return
	var kind := String(frame[i]["kind"])
	if kind == "gate" or kind == "lamp":
		frame[i]["on"] = frame[i].get("on") == false
		_raise()
		save_state()


func note_kill(zombie: Node) -> void:
	if not _planted or zombie is not Node3D or _zone == null:
		return
	if _zone.to_local((zombie as Node3D).global_position).distance_to(_at) > 48.0:
		return
	var title := Trophy.named_kill(zombie)
	if title == "":
		return
	var next := Trophy.add(trophies, "kill", title)
	if next.size() != trophies.size() or next != trophies:
		trophies = next
		_raise()
		save_state()


func note_pelt(pelt: String) -> void:
	if not _planted or pelt not in Trophy.HUNTS:
		return
	var title := String(Trophy.HUNT_TITLES.get(pelt, pelt))
	trophies = Trophy.add(trophies, "pelt", title)
	_raise()
	save_state()


func note_find(title: String) -> void:
	if not _planted:
		return
	trophies = Trophy.add(trophies, "find", title)
	_raise()
	save_state()


func note_tier(title: String) -> void:
	if not _planted:
		return
	trophies = Trophy.add(trophies, "tier", title)
	_raise()
	save_state()


func note_night() -> void:
	if not _planted:
		return
	trophies = Trophy.add(trophies, "night", "Night %d held" % nights_held)
	_raise()
	save_state()


func toggle_share() -> void:
	var stood := Talents.PATHS.map(talent)
	shared = not shared
	if stood != Talents.PATHS.map(talent):
		_raise()
	save_state()


func set_clan(tag: String) -> void:
	clan_tag = ClanTag.clean_tag(tag)
	if banner:
		_raise()
	save_state()


## Let in somebody who asked.
func accept_wish(uid: String) -> void:
	if not wishes.has(uid) or crew.size() >= Rules.MOST_CREW:
		return
	crew[uid] = wishes[uid]["name"]
	wishes.erase(uid)
	shared = true
	save_state()


func drop_mate(uid: String) -> void:
	bring(uid, [])
	crew.erase(uid)
	wishes.erase(uid)
	save_state()


func toggle_gate() -> void:
	last_error = _gate_trouble()
	if last_error != "":
		return
	if not can_build():
		last_error = "No gate permission"
		return
	gate_locked = not gate_locked
	_raise()
	save_state()


## Without it there is no light, no turret and no income, and nothing for infected to hear.
func toggle_power() -> void:
	if not can_build():
		last_error = "No build permission"
		return
	shut_down = not shut_down
	save_state()


## The generator goes on running for the turrets and the rig, and only the lamps are out.
func toggle_lamps() -> void:
	if not can_build():
		last_error = "No build permission"
		return
	unlit = not unlit
	_glow()
	save_state()


## Somebody cooks here. It smells for a while.
func smell() -> void:
	_cooked = Pull.COOKED_FOR
	stove_on = true


## How far word of this base has spread. Only the game it belongs to reckons that.
func _mind_stir(delta: float) -> void:
	_cooked = maxf(0.0, _cooked - delta)
	stove_on = _cooked > 0.0
	_stirs -= delta
	if _stirs > 0.0 or not _planted:
		return
	var step := STIRS - _stirs
	_stirs = STIRS
	if stir < 0.0:
		stir = Pull.tonight(self, 0.0)  # From before anybody kept count.
		return
	var out := Pull.given(self, WorldStimuli.darkness)
	var calm := Pull.reach(out)
	var loud := 0.0
	var time := WorldStimuli.now()
	for what: WorldStimuli.Stimulus in WorldStimuli.listed_sounds():
		if what.until > time and watch.Draw.HEARD.has(what.kind) and watch.Attacks._flat(_zone.to_local(what.position), _at) < watch.Attacks.HOME:
			loud = maxf(loud, what.radius * watch.Draw.FAR)
	var all := Pull.reach({0: calm, 1: loud})
	stir = Pull.stirred(stir, all, step, loud > calm)


func has_bunk() -> bool:
	if not _planted:
		return false
	return bool(permissions_for(_who, _clan_of_player())["respawn"])


func save_state() -> void:
	var bays := {}
	for key: String in _bays:
		bays[key] = (_bays[key] as Dictionary).duplicate()
	Save.write({
		"owner": owner_id,
		"clan": clan_tag,
		"shared": shared,
		"banner": banner,
		"trim": trim_i,
		"accent": accent_i,
		"gate_locked": gate_locked,
		"walls": walls_tier,
		"rank": rank,
		"raid_held": raid_held,
		"hints": hints_step,
		"held": nights_held,
		"works": fitted,
		"flood": flood,
		"gate_side": gate_side,
		"wall_shape": wall_shape,
		"yard": yard,
		"frame": frame,
		"paint": paint_i,
		"yard_flag": yard_flag,
		"sign": sign_text,
		"trophies": trophies,
		"planted": _planted,
		"at": Save.pack_vec(_at),
		"yaw": _yaw,
		"ground": NewGround.NOW,
		"bays": bays,
		"farm": _farm,
		"prod": prod,
		"tended": _tended,
		"stash_hardware": stash_hardware,
		"stash_goods": stash_goods,
		"old_cash": old_cash,
		"stash_scrap": stash_scrap,
		"larder": larder,
		"rig_hardware": snappedf(rig_hardware, 0.01),
		"rig_scrap": snappedf(rig_scrap, 0.01),
		"rig_minutes": snappedf(rig_minutes, 0.01),
		"crew": crew,
		"wear": _packed_wear(),
		"shut_down": shut_down,
		"unlit": unlit,
		"stir": snappedf(stir, 0.1),
		"loose": [loose.x, loose.y],
		"away": _heard_away,
		"paths": paths,
		"folk": folk,
	})


func load_state() -> void:
	var data := Save.read()
	if data.is_empty():
		_planted = false
		return
	owner_id = String(data.get("owner", _who))
	clan_tag = String(data.get("clan", ""))
	shared = bool(data.get("shared", false))
	banner = bool(data.get("banner", false))
	trim_i = clampi(int(data.get("trim", 0)), 0, Catalog.TRIM.size() - 1)
	accent_i = clampi(int(data.get("accent", 0)), 0, Catalog.ACCENT.size() - 1)
	gate_locked = bool(data.get("gate_locked", true))
	walls_tier = clampi(int(data.get("walls", 0)), 0, Catalog.max_tier("walls"))
	nights_held = maxi(0, int(data.get("held", 0)))
	raid_held = data.get("raid_held") == true
	fitted = Rules.clean_works(data.get("works"))
	gate_side = clampi(int(data.get("gate_side", 0)), 0, 3)
	wall_shape = clampi(int(data.get("wall_shape", 0)), 0, 2)
	yard = Yard.clean(data.get("yard"))
	paint_i = clampi(int(data.get("paint", 0)), 0, Yard.PAINT.size() - 1)
	yard_flag = data.get("yard_flag") == true
	sign_text = Yard.clean_sign(data.get("sign", ""))
	trophies = Trophy.clean(data.get("trophies"))
	_planted = bool(data.get("planted", false))
	_at = Save.unpack_vec(data.get("at", []))
	_yaw = float(data.get("yaw", 0.0))
	_map_known = int(data.get("ground", 0))
	stash_hardware = maxi(0, int(data.get("stash_hardware", 0)))
	stash_goods = Goods.clean(data.get("stash_goods"))
	# A vault and a rig from when there was cash. The old numbers are kept, so it can be undone.
	old_cash = data["old_cash"] if data.get("old_cash") is Array else []
	if data.has("stash_cash") and not data.has("stash_hardware"):
		old_cash = [data["stash_cash"], data.get("rig_cash", 0.0)]
		stash_hardware = Rules.old_cash(data["stash_cash"])
	stash_scrap = maxi(0, int(data.get("stash_scrap", 0)))
	larder = Larder.clean(data.get("larder"))
	rig_hardware = maxf(0.0, float(data.get("rig_hardware", float(data.get("rig_cash", 0.0)) / Goods.HARDWARE)))
	rig_scrap = maxf(0.0, float(data.get("rig_scrap", 0.0)))
	rig_minutes = maxf(0.0, float(data.get("rig_minutes", 0.0)))
	shut_down = data.get("shut_down") == true
	unlit = data.get("unlit") == true
	stir = clampf(float(data["stir"]), 0.0, Pull.MOST_STIR) if ClanPass.number(data.get("stir")) and float(data["stir"]) >= 0.0 else -1.0
	flood = Rules._side(data.get("flood"), -1)
	ditch = Works.READY
	_heard_away = [0, 0, 0, 0]
	if data.get("away") is Array and (data["away"] as Array).size() == 4 and (data["away"] as Array).all(ClanPass.number):
		_heard_away.assign((data["away"] as Array).map(func(each: Variant) -> int: return int(each)))
		if data.has("stash_cash") and not data.has("stash_hardware"):
			_heard_away[2] = Rules.cash_lost(_heard_away[2])
	loose = Vector2i.ZERO
	if data.get("loose") is Array and (data["loose"] as Array).size() == 2 and (data["loose"] as Array).all(ClanPass.number):
		var out: int = Rules.cash_lost(data["loose"][0]) if data.has("stash_cash") and not data.has("stash_hardware") else int(data["loose"][0])
		loose = Vector2i(clampi(out, 0, stash_hardware), clampi(int(data["loose"][1]), 0, stash_scrap))
	wear = {}
	if data.get("wear") is Dictionary:
		for part: Variant in data["wear"]:
			if (Catalog.is_part(part) or Yard.is_part(part) or Frame.is_part(part)) and ClanPass.number(data["wear"][part]):
				wear[part] = clampf(float(data["wear"][part]), 1.0, 100.0)
	crew = {}
	if data.get("crew") is Dictionary:
		for uid: Variant in data["crew"]:
			if ClanPass.is_uid(uid):
				crew[uid] = ClanPass.clean_name(data["crew"][uid])
	paths = Talents.clean(data.get("paths"), owner_uid, crew)
	folk = Rules.clean_folk(data.get("folk"))
	_bays.clear()
	var raw: Variant = data.get("bays", {})
	if raw is Dictionary:
		for key: Variant in raw:
			var row: Variant = raw[key]
			if str(key).is_valid_int():
				var cleaned := Catalog.clean_bay(row, int(str(key)))
				if not cleaned.is_empty():
					_bays[str(key)] = cleaned
	_farm = Farm.clean(data.get("farm"), _bays)
	rank = Tiers.from_save(data.get("rank"), Tiers.inferred(_bays, walls_tier)) if data.has("rank") else Tiers.inferred(_bays, walls_tier)
	var sifted := Frame.sift(data.get("frame"), rank)
	frame = sifted["frame"]
	wear = Frame.remap_wear(wear, sifted["kept"])
	hints_step = Hints.from_save(data.get("hints"), _planted, rank, tier_of("generator") > 0)
	prod = Prod.clean(data.get("prod"), _bays)
	if data.get("prod") == null and tier_of("generator") > 0:
		prod = Prod.fresh()
	_was_warm = powered()
	_tended = int(data["tended"]) if ClanPass.number(data.get("tended")) else 0


## In whole percent, and never less than one for what is worn at all.
func _packed_wear() -> Dictionary:
	var told := {}
	for part: String in wear:
		told[part] = 100 if stage_of(part) == 2 else clampi(roundi(wear[part]), 1, 99)
	return told


func wipe() -> void:
	wear = {}
	_clear_view()
	_planted = false
	_farm = {}
	prod = {}
	_bays.clear()
	walls_tier = 0
	rank = Tiers.CAMP
	raid_held = false
	hints_step = Hints.CORE
	_hints_told = -1
	nights_held = 0
	fitted = {}
	yard = []
	frame = []
	gate_side = 0
	wall_shape = 0
	paint_i = 0
	yard_flag = false
	sign_text = ""
	trophies = []
	placing_yard = ""
	placing_frame = ""
	stash_hardware = 0
	stash_goods = {}
	stash_scrap = 0
	larder = {}
	rig_hardware = 0.0
	rig_scrap = 0.0
	rig_minutes = 0.0
	clan_tag = ""
	shared = false
	banner = false
	crew = {}
	paths = {"who": {}, "shelf": 0}
	folk = []
	Save.wipe()


func tick(free: bool, key: String, pressed: bool) -> void:
	if garage and garage.is_open():
		prompt.offer("", "")
		if pressed and not Controller.in_hand():
			garage.close()
		return
	if builder and builder.ui_open():
		prompt.offer("", "")
		# On a controller the interact button is also "up", which moves through the list.
		if pressed and not Controller.in_hand() and not builder.typing():
			builder.close()
		return
	if upgrade and upgrade.ui_open():
		prompt.offer("", "")
		if pressed and not Controller.in_hand():
			upgrade.close()
		return
	if larder_ui and larder_ui.is_open():
		prompt.offer("", "")
		if pressed and not Controller.in_hand():
			larder_ui.close()
		return
	if status_ui and status_ui.is_open():
		prompt.offer("", "")
		if pressed and not Controller.in_hand():
			status_ui.close()
		return
	if overlay and (overlay.is_open() or mod_bench.is_open()):
		prompt.offer("", "")
		if pressed and not Controller.in_hand():
			overlay.close()
			mod_bench.close()
		return
	if not free or _player == null or _zone == null:
		_held = -1.0
		prompt.offer("", "")
		return
	var here := _zone.to_local(_player.global_position)
	if placing and _planted:
		# Before all else, so that a base can also move by a few steps from inside its own walls.
		_tick_placing(here, key, pressed)
		return
	if placing_yard != "":
		_tick_yard_place(here, key, pressed)
		return
	if placing_frame != "":
		_tick_frame_place(here, key, pressed)
		return
	# Nearly all the land is a fit place for one, so it is only offered to somebody who asked, and a
	# tap meant for something else never plants it.
	var look := Aim.new(_player)
	watch.night.weigh(look)
	embattled = watch.fighting(self)
	if _planted:
		weigh(look, can_build())
	for guest: Guest in guests.values():
		if guest._planted and here.distance_to(guest._at) < Rules.REACH:
			guest.embattled = watch.fighting(guest)
			guest.weigh(look, guest.can_build())
	if look.best != null:
		var found: Array = look.take()
		_offer_part(found[2], found[0], found[1], key, pressed)
		return
	if placing:
		_tick_placing(here, key, pressed)
		return
	_held = -1.0
	prompt.offer("", "")


## What living here would mean: how many infected are near enough to hear a large base.
func _ground_words(here: Vector3) -> String:
	var packs: Array = _world.get("_packs") if _world and _world.get("_packs") is Array else []
	var many := roundi(Pull.near(here, packs, Pull.KNOWN).reduce(func(sum: float, row: Array) -> float: return sum + row[1], 0.0))
	if many < 4:
		return "Remote. Hardly any infected live near"
	return "About %d infected live near. %s" % [many, "They will hear a large base" if many < 16 else "Expect large hordes here"]


func _tick_placing(here: Vector3, key: String, pressed: bool) -> void:
	var check := _can_place(here)
	var cancel := "%s  Cancel" % ("Esc" if not Controller.in_hand() else Settings.pad_binding_label("pad_back", Settings.values))
	if not bool(check["ok"]):
		_held = -1.0
		prompt.say(String(check["why"]), Color("FF8A7A"), cancel)
		return
	prompt.offer(key, "Hold to Move Your Base Here" if _planted else "Hold to Plant Base Core", LootHud.GOLD, "%s    %s    %s" % [_ground_words(here), Perks.line(Perks.survey(here)), cancel])
	if _hold(pressed) == &"held":
		if move_core(here) if _planted else plant_core(here):
			stop_placing()
		else:
			prompt.toast(last_error, UiKit.BAD)


## What the key does with one thing in a base: the player's own, or a guest's. See weigh().
func _offer_part(base: Node3D, what: String, which: Variant, key: String, pressed: bool) -> void:
	match what:
		"core":
			_offer_core(base, key, pressed)
		"relief":
			watch.night.offer(which, key, pressed)
		"crew":
			watch.night.show.offer(which, key, pressed)
		"repair":
			_offer_repair(base, which, key, pressed)
		"home":
			_offer_home(base, which, key, pressed)
		"farm":
			_offer_farm(base, which[0], which[1], key, pressed)
		"perk":
			_offer_perk(base, String(which), key, pressed)
		"station":
			if base.can_build():
				_offer_station(base, String(base.bay_of(which)["kind"]), key, pressed, which)
			else:
				_offer_loot(base, key, pressed)
		"upgrade":
			var held: Dictionary = base.bay_of(which)
			var kind := String(held.get("kind", ""))
			var tier := int(held.get("tier", 1))
			var branch := String(held.get("branch", ""))
			var about := "Level %d of %d" % [tier, Catalog.max_tier(kind)]
			if branch != "":
				about += "  ·  %s" % Catalog.branch_title(kind, branch)
			prompt.offer(key, "Upgrade %s" % String(Catalog.spec(kind).get("short", kind.capitalize())), LootHud.GOLD, about)
			if pressed and base.can_build():
				upgrade.show_bay(base, which)
				prompt.offer("", "")
		"bay":
			prompt.offer(key, "Build Here", LootHud.GOLD, "A home or a watchtower" if Catalog.is_lot(which) else "A garden, a greenhouse or rain barrels" if which >= Catalog.PLOTS else "A workshop, a turret or a garden")
			if pressed:
				builder.show_builder(base, which)
				prompt.offer("", "")
		"gate":
			prompt.offer(key, "Unlock Gate" if base.gate_locked else "Lock Gate")
			if pressed:
				base.toggle_gate()
		"flood":
			_offer_flood(base, which, key, pressed)
		"ditch":
			_offer_ditch(base, which, key, pressed)
		"gun":
			_offer_gun(base, which, key, pressed)
		"talent":
			_offer_talent(base, which, key, pressed)
		"yard":
			_offer_yard(base, int(which), key, pressed)
		"frame":
			_offer_frame(base, int(which), key, pressed)
		"trophy":
			_offer_trophy(base, key, pressed)


func _offer_core(base: Node3D, key: String, pressed: bool) -> void:
	if base.can_build():
		var purse: Variant = base.get("trade") if base.get("trade") != null else trade
		var money: Vector2i = purse.within_reach() if purse != null else Vector2i.ZERO
		prompt.offer(key, "Open Base Status", LootHud.GOLD, "Hold to open the builder. %s  %s" % [Tiers.goal_words(int(base.rank), money.x, money.y, base.raid_held == true), watch.night.when_words(base)])
		match _hold(pressed):
			&"tap":
				status_ui.open(base)
				prompt.offer("", "")
			&"held":
				builder.show_builder(base)
				prompt.offer("", "")
	elif base == self or base.clan_tag == "" or not base.shared or base.is_absent():
		prompt.offer(key, "Compound held by %s" % base.owner_id)
	else:
		prompt.offer(key, "Ask %s to Join [%s]" % [base.owner_id, base.clan_tag])
		if pressed:
			ask(base.peer, "join", {})
			prompt.toast("Asked %s. They can let you in at a Base Core" % base.owner_id, AMBER)


## Somebody else's vault, broken open: what fell out is anybody's.
func _offer_loot(base: Node3D, key: String, pressed: bool) -> void:
	if base.works("vault") or base.loose == Vector2i.ZERO:
		prompt.say("%s's Vault" % base.owner_id, LootHud.GOLD, "Break it open to get at what is inside" if base.works("vault") else "Nothing left here")
		return
	prompt.offer(key, "Hold to Take %d Hardware and %d Scrap" % [base.loose.x, base.loose.y], LootHud.GOLD, "From %s's vault" % base.owner_id)
	if _hold(pressed) == &"held":
		base.loot()


## Something broken, or a wall that has taken a beating.
func _offer_repair(base: Node3D, part: String, key: String, pressed: bool) -> void:
	var title: String = base.part_title(part)
	if watch.crowded(base.part_spot(part)):
		if base.can_brace(part, _zone.to_local(_player.global_position)):
			prompt.offer(key, "Hold to Shore Up %s" % title, LootHud.GOLD, "%d scrap  ·  %d%% left" % [base.brace_price(), 100 - roundi(float(base.wear.get(part, 0.0)))])
			if _hold(pressed, BRACE) == &"held":
				if base.brace(part):
					_player.act("loot")
					Sounds.play("hammer", _zone.to_global(base.part_spot(part)) + Vector3.UP)
					Sounds.play("plank", _zone.to_global(base.part_spot(part)) + Vector3.UP)
				else:
					prompt.toast(base.last_error, BAD)
			return
		_held = -1.0
		prompt.say("%s Broken" % title if base.stage_of(part) == 2 else "%s Damaged" % title, BAD, "Clear the infected away from it to repair it")
		return
	var price: Vector2i = base.mend_price(part)
	prompt.offer(key, "Hold to Repair %s" % title, LootHud.GOLD, "%d hardware and %d scrap" % [price.x, price.y])
	if _hold(pressed) == &"held":
		if base.mend(part):
			prompt.toast("%s repaired" % title, GOOD)
			Sounds.play("hammer", _zone.to_global(base.part_spot(part)) + Vector3.UP)
		else:
			prompt.toast(base.last_error, BAD)


func _offer_gun(base: Node3D, gun: Node3D, key: String, pressed: bool) -> void:
	if gun.taken():
		prompt.say("Wall Gun", LootHud.GOLD, "Somebody is at it")
		return
	if _zone.to_local(_player.global_position).y < _zone.to_local(gun.global_position).y - 0.6:
		prompt.say("Wall Gun", LootHud.GOLD, "Climb up to the walkway")
		return
	prompt.offer(key, "Work the Wall Gun", LootHud.GOLD, gun.rounds_words(_player))
	if pressed and gun.attach(_player):
		prompt.offer("", "")


func _offer_flood(base: Node3D, side: int, key: String, pressed: bool) -> void:
	if not base.powered():
		prompt.say("Floodlight", BAD, "No power. The generator has to run")
		return
	if base.unlit:
		prompt.say("Floodlight", LootHud.GOLD, "The lights are off. Switch them on at the core")
		return
	var shines: bool = base.flood == side
	prompt.offer(key, "Switch Off Floodlight" if shines else "Switch On Floodlight", LootHud.GOLD, "The next infected of a horde come to this side" if shines else "Draws the next infected of a horde to this side")
	if pressed:
		base.turn_flood(-1 if shines else side)
		Sounds.play("switch", _zone.to_global(base.core_at() + Works.pole_spot(base._ground, side).rotated(Vector3.UP, base._yaw)) + Vector3.UP * 1.3)


func _offer_ditch(base: Node3D, side: int, key: String, pressed: bool) -> void:
	if base.ditch != Works.READY:
		_held = -1.0
		prompt.say("Fire Trench", LootHud.GOLD if base.ditch >= 0 else BAD, "It burns" if base.ditch >= 0 else "The fuel has to soak in again")
		return
	prompt.offer(key, "Hold to Light the Trench", LootHud.GOLD, "%d scrap  ·  Burns on this side for %d s" % [Works.LIGHT_UP, roundi(Works.BURNS)])
	if _hold(pressed) == &"held":
		if base.light_ditch(side):
			_player.act("loot")
			Sounds.play("switch", _zone.to_global(base.core_at() + Works.lever_spot(base._ground, side).rotated(Vector3.UP, base._yaw)) + Vector3.UP)
		else:
			prompt.toast(base.last_error, BAD)


## &"held" once the key has been down for long enough, &"tap" when it is let go before that.
func _hold(pressed: bool, long := HOLD) -> StringName:
	if pressed:
		_held = 0.0
	elif _held >= 0.0:
		if not Input.is_action_pressed("interact"):
			_held = -1.0
			prompt.progress(-1.0)
			return &"tap"
		_held += get_process_delta_time()
		if _held >= long:
			_held = -1.0
			prompt.progress(-1.0)
			return &"held"
	prompt.progress(_held / long if _held > 0.15 else -1.0)
	return &""


func use_qa_player(who: String, clan := "") -> void:
	_who = who
	_qa_clan = clan


func turret_damage() -> float:
	var tier := tier_of("turret")
	if tier <= 0:
		return 0.0
	return Catalog.tier_stat("turret", "damage", tier) * SkillTrees.modifier("turret_damage_mult") * turret_scale()


func turret_range() -> float:
	var tier := tier_of("turret")
	if tier <= 0:
		return 0.0
	return Catalog.tier_stat("turret", "range", tier) * SkillTrees.modifier("turret_range_mult")


func wall_hp() -> float:
	if walls_tier <= 0:
		return 0.0
	return Catalog.tier_stat("walls", "hp", walls_tier) * SkillTrees.modifier("wall_hp_mult") * wall_scale()


## What a home is good for. All of it is for whoever may build here.
func _offer_home(base: Node3D, use: String, key: String, pressed: bool) -> void:
	if use == Larder.PANTRY or use == Larder.FRIDGE:
		_offer_larder(base, use, key, pressed)
		return
	var words := {
		"bed": ["Rest", "Heals you completely"],
		"desk": ["Open Base Builder", ""],
		"stove": _stove_words(base),
		"armor": ["Put On Fresh Armor", "%d scrap" % ARMOR],
	}
	if use == "stove" and words[use][0] == "Stove":
		prompt.say("Stove", AMBER, words[use][1])
		return
	prompt.offer(key, words[use][0], LootHud.GOLD, words[use][1])
	if not pressed:
		return
	match use:
		"desk":
			builder.show_builder(base)
			prompt.offer("", "")
		"bed":
			if watch.crowded(_zone.to_local(_player.global_position)):
				prompt.toast("Not while infected are this close", BAD)
			elif _player.health >= _player.max_health and not (_kit() and _kit().wants_rest()):
				prompt.toast("You are rested already", AMBER)
			else:
				if _world and _world.survival:
					_world.survival.rested()
				_rest(base)
		"stove":
			_cook(base)
		"armor":
			if _player.armor >= _player.MAX_ARMOR:
				prompt.toast("Your armor is as good as new", AMBER)
			elif watch.crowded(_zone.to_local(_player.global_position)):
				prompt.toast("Not while infected are this close", BAD)
			elif _spend_scrap(ARMOR):
				_player.add_armor(_player.MAX_ARMOR)
				Sounds.play("arm", _player.global_position + Vector3.UP)
				prompt.toast("Fresh armor on", GOOD)


func _kit() -> Node:
	return _world.survival if _world and is_instance_valid(_world.get("survival")) else null


func _offer_larder(base: Node3D, where: String, key: String, pressed: bool) -> void:
	var title: String = Larder.TITLES[where]
	if _kit() == null:
		prompt.offer("", "")
	elif base.is_absent():
		prompt.say(title, LootHud.GOLD, "Only while %s is here" % base.owner_id)
	else:
		prompt.offer(key, "Open the %s" % title, LootHud.GOLD, "%s of %d lb stored" % [String.num(Larder.pounds(base.larder, where), 1), roundi(Larder.room(where, base.tier_of("home")))])
		if pressed:
			larder_ui.open(base, where)
			prompt.offer("", "")


## Food into the pantry and the fridge of a base, or out of them for less than nothing, as {food: how
## many}. What goes in leaves the pack at once, and what finds no room comes back. With `dish` it is
## cooked from what comes out and from `carried`, which is out of the pack already.
func move_food(base: Node3D, wants: Dictionary, dish := "", carried := {}) -> void:
	var kit := _kit()
	var told := {}
	for id: String in wants:
		var n := int(wants[id])
		if n > 0:
			var out := 0
			while out < n and kit.satchel.take(id):
				out += 1
			n = out
		if n != 0:
			told[id] = n
	kit.save()
	if base != self:
		ask(base.peer, "larder", {"food": told, "cook": dish != ""})
		_asked[_next_ask - 1].merge({"food": told, "dish": dish, "carried": carried})
		return
	if dish != "":
		smell()
	_food_moved(self, told, _move_stock(told), dish, carried)


## Only on the game that this base belongs to. Says what really went in and out.
func _move_stock(wants: Dictionary) -> Dictionary:
	var moved := Larder.act(larder, tier_of("home"), wants)
	if not moved.is_empty():
		_show_larder()
		save_state()
	return moved


## Whether a pantry has not answered yet. Until then nobody knows how much more fits in the pack.
func pantry_owes() -> bool:
	return _asked.values().any(func(row: Dictionary) -> bool: return row["what"] == "larder")


func _food_moved(base: Node3D, asked: Dictionary, moved: Dictionary, dish: String, carried: Dictionary) -> void:
	var kit := _kit()
	if kit == null:
		return
	var short := asked.keys().any(func(id: String) -> bool: return int(moved.get(id, 0)) != asked[id])
	for id: String in asked:
		var n := clampi(int(moved.get(id, 0)), mini(asked[id], 0), maxi(asked[id], 0))
		if asked[id] > 0:
			kit.give_back(id, asked[id] - n)
		elif dish == "" or short:
			kit.give_back(id, -n)
	if dish != "":
		if short:
			# Somebody was quicker at the shelf.
			for id: String in carried:
				kit.give_back(id, carried[id])
			prompt.toast("Something for it is missing", AMBER)
		else:
			# What came off the shelves weighed nothing on the player, so a full pack gets no meal.
			var away: bool = base != null and not asked.is_empty() and kit.satchel.full()
			kit.serve(dish)
			if away:
				move_food(base, {dish: 1})
			prompt.toast("Cooked %s%s" % [kit.Catalog.label(dish), ". It is in the fridge" if away else ""], GOOD)
	kit.save()


## A meal, or a drink, out of this player's own pantry or fridge for somebody who lives at the base.
## Says what it was, or "" if there is nothing. food_catalog.gd's fills() says how far it fills them.
func serve(thirsty := false) -> String:
	var id := Larder.meal(larder, thirsty) if _planted and tier_of("home") > 0 else ""
	if id != "":
		_move_stock({id: -1})
	return id


func _stove_words(base: Node3D) -> Array:
	var kit := _kit()
	var dish: String = kit.next_dish(_at_hand(base)) if kit else ""
	if dish != "":
		return ["Cook %s" % kit.Catalog.label(dish), _with_words(kit.Catalog.RECIPES[dish])]
	if kit and kit.satchel.count(kit.Catalog.RAW) > 0:
		return ["Cook the Meat", "With potatoes it makes a full meal"]
	return ["Stove", "Bring meat, fish, or something from the garden"]


func _with_words(parts: Dictionary) -> String:
	var words := PackedStringArray()
	for id: String in parts:
		words.append("meat" if id == _kit().Catalog.ANY_MEAT else _kit().Catalog.label(id).to_lower())
	return "From %s" % " and ".join(words)


## What is stored within reach of the stove.
func _at_hand(base: Node3D) -> Dictionary:
	return {} if base.is_absent() else base.larder


## What is carried and what is stored becomes a meal, the best one first. The stores go first.
func _cook(base: Node3D) -> void:
	var kit := _kit()
	if kit == null:
		return
	var stored := _at_hand(base)
	var dish: String = kit.next_dish(stored)
	if dish != "" and pantry_owes():
		return
	if dish != "":
		var wants := {}
		var carried := {}
		for part: String in kit.Catalog.RECIPES[dish]:
			for i in int(kit.Catalog.RECIPES[dish][part]):
				var kinds: Array[String] = [part]
				if part == kit.Catalog.ANY_MEAT:
					kinds = [kit.Catalog.RAW, kit.Catalog.MEAT]
				var there := kinds.filter(func(id: String) -> bool: return int(stored.get(id, 0)) + int(wants.get(id, 0)) > 0)
				if not there.is_empty():
					wants[there[0]] = int(wants.get(there[0], 0)) - 1
				else:
					var mine: String = kinds.filter(func(id: String) -> bool: return kit.satchel.count(id) > int(carried.get(id, 0)))[0]
					carried[mine] = int(carried.get(mine, 0)) + 1
		if not wants.is_empty() and kit.satchel.full() and Larder.fits(base.larder, base.tier_of("home"), dish) < 1:
			prompt.toast("No room for it on you or in the fridge", AMBER)
			return
		for id: String in carried:
			for i in int(carried[id]):
				kit.satchel.take(id)
		move_food(base, wants, dish, carried)
	elif kit.satchel.count(kit.Catalog.RAW) > 0:
		kit.satchel.larder.use_fire()
		if base == self:
			smell()
	else:
		prompt.toast("Nothing to cook on you", AMBER)


# What grows

func keeps_farm() -> bool:
	return true


func _offer_farm(base: Node3D, bay: int, use: String, key: String, pressed: bool) -> void:
	var kit := _kit()
	if kit == null:
		prompt.offer("", "")
		return
	match use:
		"barrel", "pump":
			_offer_barrel(base, bay, kit, key, pressed)
		"bowl":
			_offer_bowl(base, bay, kit, key, pressed)
		_:
			_offer_bed(base, bay, int(use), kit, key, pressed)


func _offer_barrel(base: Node3D, bay: int, kit: Node, key: String, pressed: bool) -> void:
	var there := floori(float(base.growth(bay)["water"]) + 0.001)
	var room := "%d of %d drinks" % [there, int(Farm.holds(int(base.bay_of(bay)["tier"])))]
	if there <= 0:
		prompt.say("Rain Barrels", LootHud.GOLD, "Empty until it rains" if int(base.bay_of(bay)["tier"]) < 3 else "Filling up again")
	elif not kit.could_drink():
		prompt.say("Rain Barrels", LootHud.GOLD, "%s. Your canteen is full" % room)
	else:
		prompt.offer(key, "Drink", LootHud.GOLD, "%s. Fills your canteen too" % room)
		if pressed:
			_till(base, {"do": "draw", "bay": bay, "n": kit.drinks_wanted()})


func _offer_bowl(base: Node3D, bay: int, kit: Node, key: String, pressed: bool) -> void:
	if not bowls_open and (not is_instance_valid(kit.satchel.larder) or kit.satchel.larder.get("pack") == null):
		prompt.offer("", "")  # Nothing would come to eat from it yet.
		return
	var full: float = float(base.growth(bay)["food"]) / Farm.BOWL
	var gives: String = kit.dog_food()
	if full > 0.9:
		prompt.say("Dog Bowls", LootHud.GOLD, "Full. Water comes from the barrels")
	elif gives == "":
		prompt.say("Dog Bowls", LootHud.GOLD, "%d%% full. Bring meat or other food" % roundi(full * 100.0))
	else:
		prompt.offer(key, "Fill the Dog Bowl", LootHud.GOLD, "%d%% full. Uses %s" % [roundi(full * 100.0), "raw meat" if gives == kit.Catalog.RAW else kit.Catalog.label(gives).to_lower()])
		if pressed:
			var worth: float = kit.give_food()
			if worth > 0.0:
				_till(base, {"do": "feed", "bay": bay, "n": worth}, gives)


func _offer_bed(base: Node3D, bay: int, i: int, kit: Node, key: String, pressed: bool) -> void:
	var kind := String(base.bay_of(bay)["kind"])
	var row: Dictionary = base.growth(bay)
	var bed: Array = row["beds"][i]
	if bed[0] < 0:
		prompt.offer(key, "Plant %s" % Farm.NAMES[Farm.CROPS[_seed]], LootHud.GOLD, "%s. Hold to choose another" % _seed_words(kind, row, base.farm_sky(), int(base.bay_of(bay)["tier"])))
		match _hold(pressed):
			&"tap":
				_till(base, {"do": "plant", "bay": bay, "bed": i, "crop": _seed})
			&"held":
				_seed = (_seed + 1) % Farm.CROPS.size()
		return
	_held = -1.0
	var title: String = Farm.NAMES[Farm.CROPS[bed[0]]]
	if bed[1] >= 1.0:
		if kit.satchel.full():
			prompt.say("%s, Ripe" % title, LootHud.GOLD, kit.FULL_WORDS)
			return
		prompt.offer(key, "Pick %s" % title, LootHud.GOLD, ("%d of them, ripe" if Farm.gives(bed, 0.0) == Farm.gives(bed, row["nip"][i]) else "Only %d. The frost took the rest") % Farm.gives(bed, row["nip"][i]))
		if pressed:
			_till(base, {"do": "pick", "bay": bay, "bed": i})
		return
	var sky: Dictionary = base.farm_sky()
	var air := Farm.air_in(kind, row, sky)
	var pace := Farm.suits(bed[0], air)
	# Dry soil comes first, unless there is frost to beat and scrap for the cloth.
	var thirsty: bool = bed[2] <= 0.0 and pace > 0.0
	if kind == "garden" and Farm.wants_cloth(row, sky) and not (thirsty and (Farm.frost_in(kind, row, sky) == INF or trade == null or trade.within_reach().y < Farm.CLOTH_SCRAP)):
		_offer_cloth(base, bay, title, row, sky, key, pressed)
		return
	if pace <= 0.0:
		var cold := air < 15.0
		prompt.say("%s, %s" % [title, "Too Cold" if cold else "Too Hot"], BAD, "%d%% grown. Waits for %s" % [int(bed[1] * 100.0), ("warmer weather" if kind == "garden" else "warmth, or power for the heater") if cold else "cooler weather"])
		return
	if bed[2] > 0.0:
		var needs: float = (1.0 - bed[1]) * Farm.seconds_of(kind, bed[0], int(base.bay_of(bay)["tier"])) / pace
		var wet: float = bed[2] / Farm.drying(air)
		var slow := "" if pace >= 0.5 else "Slow in this cold. " if air < 15.0 else "Slow in this heat. "
		prompt.say(title, LootHud.GOLD, slow + ("Ready in %d min" % ceili(needs / 60.0) if wet >= needs else "%s water again in %d min" % ["Growing. Needs" if slow == "" else "Needs", ceili(wet / 60.0)]))
		return
	var barrels: bool = base.water_left() > 0
	if not barrels and kit.satchel.count("canteen") < 1:
		prompt.say("%s, Dry" % title, BAD, "Bring water in your canteen, or build rain barrels")
		return
	prompt.offer(key, "Water the %s" % title, LootHud.GOLD, "%d%% grown. From %s" % [int(bed[1] * 100.0), "the barrels" if barrels else "your canteen"])
	if pressed:
		if not barrels:
			kit.satchel.take("canteen")
		_till(base, {"do": "water", "bay": bay, "bed": i, "own": not barrels}, "" if barrels else "canteen")


## What becomes of the chosen seed in the weather there is.
func _seed_words(kind: String, row: Dictionary, sky: Dictionary, tier := 1) -> String:
	var air := Farm.air_in(kind, row, sky)
	var pace := Farm.suits(_seed, air)
	if pace <= 0.0:
		return "Too cold for it now" if air < 15.0 else "Too hot for it now"
	if Farm.CROPS[_seed] not in Farm.HARDY and Farm.frost_in(kind, row, sky) < INF:
		return "Frost is coming, it needs a cloth"
	var words := "Ready in %d min" % ceili(Farm.seconds_of(kind, _seed, tier) / pace / 60.0)
	return words if pace >= 0.5 else words + (", slow in this cold" if air < 15.0 else ", slow in this heat")


func _offer_cloth(base: Node3D, bay: int, title: String, row: Dictionary, sky: Dictionary, key: String, pressed: bool) -> void:
	var frost := Farm.frost_in("garden", row, sky)
	var why := "%s would grow better" % title if frost == INF else "Frost is on the beds" if frost <= 0.0 else "Frost in about %d min" % ceili(frost / 60.0)
	var sunny := frost == INF and Farm.air_in("garden", row, sky) > Farm.CLOTH_HOT
	prompt.offer(key, "Cover the Beds %s" % ("from the Sun" if sunny else "from the Cold"), LootHud.GOLD, "%s  ·  %d scrap" % [why, Farm.CLOTH_SCRAP])
	if not pressed:
		return
	if _pay(0, Farm.CLOTH_SCRAP):
		_till(base, {"do": "cover", "bay": bay}, "", Farm.CLOTH_SCRAP)
	else:
		prompt.toast(last_error, BAD)


## Do it here, or ask the game it belongs to. `spent` is what came out of the pack for it.
func _till(base: Node3D, deed: Dictionary, spent := "", scrap := 0) -> void:
	if base != self:
		ask(base.peer, "farm", {"farm": deed}, 0, scrap, spent)
		return
	var done := Farm.act(_farm, _bays, deed, Farm.now(), farm_sky())
	if done["ok"]:
		save_state()
		_tend_wait = 0.0
	else:
		_refund(0, scrap)
	_reap(done, spent, String(deed["do"]))


func _reap(done: Dictionary, spent: String, what: String) -> void:
	var kit := _kit()
	if kit == null:
		return
	if done.get("ok") != true:
		if spent != "":
			kit.give_back(spent)
		if String(done.get("why", "")) != "":
			prompt.toast(String(done["why"]).left(60), BAD)
		return
	var got := clampi(int(done["got"]), 0, 40) if ClanPass.number(done.get("got")) else 0
	match what:
		"draw":
			kit.drink(got)
		"pick":
			var crop := int(done["crop"]) if ClanPass.number(done.get("crop")) else -1
			if crop >= 0 and crop < Farm.CROPS.size():
				kit.grant(Farm.CROPS[crop], mini(got, 10))
				prompt.toast("+%d %s" % [mini(got, 10), Farm.NAMES[Farm.CROPS[crop]]], GOOD)
				WorldSfx.play_pickup(_player.global_position)
		"water":
			kit.pour()
		"cover":
			_player.act("loot")
			WorldSfx.play_pickup(_player.global_position)
			prompt.toast("The beds are covered", GOOD)
		"plant", "feed":
			WorldSfx.play_pickup(_player.global_position)


## Rain on the beds and in the barrels, and the drip lines. Only while the player is somewhere near
## does this game know the weather there. For the rest the barrels get a little of everything.
func _mind_farm(delta: float) -> void:
	if _planted and powered() != _was_warm:
		# Until now the greenhouse was as warm as it was. From here on it is not.
		var sky := farm_sky()
		if sky:
			sky["warm"] = _was_warm
			for key: String in _farm:
				if _bays.has(key):
					_farm[key] = Farm.stand(_farm[key], _bays[key], Farm.now(), sky)
			save_state()
		_was_warm = not _was_warm
	_tends -= delta
	if _tends > 0.0 or not _planted or _player == null:
		return
	_tends = TENDS
	var clock := Farm.now()
	var changed := Farm.drip(_farm, _bays, clock, farm_sky())
	if _zone.to_local(_player.global_position).distance_to(_at) < TENDED_NEAR:
		var away := maxf(clock - _tended, 0.0) if _tended > 0 else 0.0
		var pours: bool = _kit() != null and _kit()._rain() >= 0.3
		_tended = clock
		for key: String in _bays:
			var held: Dictionary = _bays[key]
			if held["kind"] not in Farm.KINDS or not pours and (away < TENDS * 3.0 or held["kind"] != "water"):
				continue
			var row := Farm.stand(_farm.get(key, {}), held, clock, farm_sky())
			if pours:
				Farm.rain(row, held, TENDS)
			if held["kind"] == "water" and away >= TENDS * 3.0:
				row["water"] = minf(row["water"] + away * Farm.holds(int(held["tier"])) / Farm.WEATHER_FILLS, Farm.holds(int(held["tier"])))
			_farm[key] = row
			changed = true
	for key: String in _farm:
		# So that nobody has to look back over many seasons, and an old base learns that there are any.
		if _bays.has(key) and (clock - int(_farm[key]["at"]) > RESTAMPS or _farm[key].has("beds") and not _farm[key].has("nip")):
			_farm[key] = Farm.stand(_farm[key], _bays[key], clock, farm_sky())
			changed = true
	_foretell_frost()
	if changed:
		save_state()


## Once for every frost: before it comes, if there is anything in the open that it would hurt.
func _foretell_frost() -> void:
	var soon := INF
	var sky := farm_sky()
	for key: String in _farm:
		if _bays.has(key) and _bays[key]["kind"] == "garden":
			var row := growth(int(key))
			if (row["beds"] as Array).any(Farm.tender):
				soon = minf(soon, Farm.frost_in("garden", row, sky))
	if soon == INF:
		_frost_told = false
	elif not _frost_told:
		_frost_told = true
		News.over(&"frost", "Frost on your garden" if soon <= 0.0 else "Frost is coming to your garden", "Cover the beds or pick what is ripe" if soon <= 0.0 else "In about %d minutes. Cover the beds or pick what is ripe" % ceili(soon / 60.0), "", true)


# What everybody's skill path brings

## Who brings what, and whether a tool wall is near. A mate tells the owner's game when they get to
## the base, so a path comes to it with the one who has it.
func _mind_paths(delta: float) -> void:
	_paths_wait -= delta
	if _paths_wait > 0.0 or _player == null:
		return
	_paths_wait = PATHS_EVERY
	for peer: int in _path_told.keys():
		_path_told[peer] -= PATHS_EVERY
		if _path_told[peer] <= 0.0:
			_path_told.erase(peer)
	var here := _zone.to_local(_player.global_position)
	var now := Talents.mine()
	var bench := 0
	if _planted:
		bring(owner_uid, now)
		if at_home(here):
			bench = talent("gunsmith")
	for guest: Guest in guests.values():
		if not guest._planted or not guest.lets_me_in() or here.distance_to(guest._at) > Rules.REACH - 3.0:
			continue
		if guest.at_home(here):
			bench = maxi(bench, guest.talent("gunsmith"))
		if not guest.is_absent() and not _path_told.has(guest.peer) and (guest.paths["who"] as Dictionary).get(ClanPass.uid(), []) != now:
			_path_told[guest.peer] = PATH_AGAIN
			ask(guest.peer, "path", {"path": now})
	SkillTrees.bench_scale = Talents.BENCH[bench]


## Somebody who lives here brings a path, or none any more.
func bring(uid: String, told: Array, title := "") -> void:
	var who: Dictionary = paths.get_or_add("who", {})
	if who.get(uid, []) == told:
		return
	var stood := Talents.PATHS.map(talent)
	if told.is_empty():
		who.erase(uid)
	else:
		who[uid] = told
	var stands := Talents.PATHS.map(talent)
	if stands != stood and _planted:
		_raise()
		for i in stands.size():
			if stands[i] > stood[i]:
				prompt.toast("%s %d stands in your base%s" % [Talents.TITLES[Talents.PATHS[i]], stands[i], ", thanks to %s" % title if title != "" else ""], GOOD)
	save_state()


## Bundles onto the shelf, or off it for less than nothing. Says how many that really were.
func _stock(n: int) -> int:
	var had := on_shelf()
	n = clampi(n, -mini(had, 1), maxi(0, shelf_room() - had))
	if n != 0:
		paths["shelf"] = int(paths.get("shelf", 0)) + n  # There can be more than a smaller shelf shows.
		_show_shelf()
		save_state()
	return n


## Whoever breaks in takes some of what is on the shelf. Says how many were lost.
func lose_shelf(n: int) -> int:
	var lost := clampi(n, 0, int(paths.get("shelf", 0)))
	if lost > 0:
		paths["shelf"] -= lost
		_show_shelf()
		save_state()
	return lost


func fill_shelf(n: int) -> void:
	_keep_bundles(n - _stock(n))


func take_bundle() -> void:
	if _stock(-1) < 0:
		_open_bundle()


func _pack() -> RefCounted:
	return _world.logistics.pack if _world and is_instance_valid(_world.get("logistics")) else null


## Back into the backpack, or in front of the player's feet if it is full by now.
func _keep_bundles(n: int) -> void:
	if n <= 0 or _pack() == null:
		return
	n -= _pack().add("bundle", n)
	if n > 0:
		_world.logistics.supplies.leave("bundle", n, _player.global_position)


## What nobody has room for stays closed, in the backpack.
func _open_bundle() -> void:
	if _pack() and not _world.logistics.open_bundle():
		_keep_bundles(1)
		prompt.toast("Ammo and bandages are full. You keep the bundle", GOOD)


func _offer_talent(base: Node3D, path: String, key: String, pressed: bool) -> void:
	var rank: int = base.talent(path)
	var title := "%s %d" % [Talents.TITLES[path], rank]
	match path:
		"gunsmith":
			if base.wear.is_empty() or watch.fighting(base):
				_held = -1.0
				prompt.say(title, LootHud.GOLD, Talents.words(path, rank))
				return
			var price: Vector2i = base.mend_price()
			prompt.offer(key, "Hold to Repair the Whole Base", LootHud.GOLD, "%d hardware and %d scrap. %s" % [price.x, price.y, title])
			if _hold(pressed) == &"held":
				if base.mend():
					prompt.toast("Everything is repaired", GOOD)
					Sounds.play("hammer", _player.global_position + Vector3.UP)
				else:
					prompt.toast(base.last_error, BAD)
		"scavenger":
			_offer_shelf(base, title, key, pressed)
		"fighter":
			_offer_workout(title, rank, key, pressed)


func _offer_shelf(base: Node3D, title: String, key: String, pressed: bool) -> void:
	var there: int = base.on_shelf()
	var room: int = base.shelf_room() - there
	var carried: int = _pack().count("bundle") if _pack() else 0
	var about := "%s. %d of %d bundles" % [title, there, base.shelf_room()]
	if base.is_absent():
		prompt.say(title, LootHud.GOLD, "Only while %s is here" % base.owner_id)
		return
	if there == 0 and carried == 0:
		prompt.say(title, LootHud.GOLD, "Empty. Bring Supply Bundles from padlocked lockers")
		return
	var stocks := carried > 0 and room > 0
	if there > 0:
		prompt.offer(key, "Take a Magazine and a Bandage", LootHud.GOLD, about + (". Hold to add your %d" % mini(carried, room) if stocks else ""))
	elif stocks:
		prompt.offer(key, "Put %d Bundle%s on the Shelf" % [mini(carried, room), "" if mini(carried, room) == 1 else "s"], LootHud.GOLD, about)
	var done := _hold(pressed)
	if done == &"held" and stocks or done == &"tap" and there == 0:
		var n := mini(carried, room)
		for i in n:
			_pack().spend("bundle")
		WorldSfx.play_pickup(_player.global_position)
		base.fill_shelf(n)
	elif done == &"tap" and there > 0:
		base.take_bundle()


## Three kicks at the post.
func _offer_workout(title: String, rank: int, key: String, pressed: bool) -> void:
	var left := SkillTrees.workout_left()
	prompt.offer(key, "Hold to Work Out", LootHud.GOLD, "Warmed up for %d more min. %s" % [ceili(left / 60.0), title] if left > 0.0 else "+20%% stamina and +10%% melee damage for %d min. %s" % [int(Talents.WORKOUT[rank] / 60.0), title])
	if pressed:
		_worked = 0.0
	elif not Input.is_action_pressed("interact"):
		_worked = -1.0
	if _worked < 0.0:
		prompt.progress(-1.0)
		return
	var was := _worked
	_worked += get_process_delta_time()
	if was == 0.0 or floori(was / KICK_EVERY) != floori(_worked / KICK_EVERY) and _worked < WORK:
		_player.brawl.kick()
	prompt.progress(_worked / WORK)
	if _worked >= WORK:
		_worked = -1.0
		prompt.progress(-1.0)
		SkillTrees.work_out(Talents.WORKOUT[rank])
		_player.brawl.refresh_pool()
		_player.catch_breath(200.0)
		prompt.toast("Warmed up: +20%% stamina and +10%% melee damage for %d min" % int(Talents.WORKOUT[rank] / 60.0), GOOD)


func _rest(base: Node3D) -> void:
	if Net.using_dedicated:
		# Health is the server's. It answers, and the next it tells of is the healed one.
		_send({"do": "rest", "of": Net.local_id if base == self else int(base.peer)})
	else:
		_player.heal(_player.max_health * 4.0)
		prompt.toast("Rested. You are at full health", GOOD)


func _spend_scrap(price: int) -> bool:
	if _pay(0, price):
		return true
	prompt.toast(last_error, BAD)
	return false


func _press_rounds(base: Node3D, bay: int) -> void:
	var row: Dictionary = Catalog.spec("armory")
	var tier := clampi(int(base.bay_of(bay)["tier"]), 1, Catalog.max_tier("armory"))
	if String(_player.weapon) == "" or Weapons.is_melee(_player.weapon):
		prompt.toast("Take a gun in your hand first", AMBER)
		return
	if trade == null or trade.within_reach().y < int(row["press"][tier - 1]):
		prompt.toast("Need %d scrap" % int(row["press"][tier - 1]), BAD)
		return
	var got: Dictionary = _player.add_ammo(int(row["mags"][tier - 1]))
	if int(got["amount"]) <= 0:
		prompt.toast("You cannot carry more rounds for it", AMBER)
		return
	trade.pay(0, int(row["press"][tier - 1]))
	Sounds.play("hammer", _zone.to_global(base.bay_spot(bay)) + Vector3.UP)
	prompt.toast("Pressed %d rounds" % int(got["amount"]), GOOD)


func _offer_station(base: Node3D, kind: String, key: String, pressed: bool, bay := -1) -> void:
	if bay >= 0 and base.stage_of("b%d" % bay) == 2 and kind != "generator":
		prompt.offer("", "")
		return
	match kind:
		"armory":
			var tier := clampi(int(base.bay_of(bay)["tier"]), 1, Catalog.max_tier("armory"))
			prompt.offer(key, "Press %d Magazines" % int(Catalog.spec(kind)["mags"][tier - 1]), LootHud.GOLD, "%d scrap, for the gun in your hand" % int(Catalog.spec(kind)["press"][tier - 1]))
			if pressed:
				_press_rounds(base, bay)
		"gunsmith":
			var tier: int = base.tier_of("gunsmith")
			var branch: String = base.branch_of("gunsmith")
			var bench: Dictionary = base.stood_prod()
			var about := "%s. %d parts ready. Open Base Status to take them or feed scrap" % [Tuning.words(_player, tier), floori(bench["parts"])]
			if branch == "ammo_press":
				prompt.offer(key, "Use Gunsmith Bay", LootHud.GOLD, "Hold to press magazines. Tap for the bench. %s" % about)
				match _hold(pressed):
					&"tap":
						if not overlay.open_for(_player):
							prompt.toast("Bring a gun that takes parts", UiKit.AMBER)
					&"held":
						_press_rounds(base, bay)
			else:
				prompt.offer(key, "Use Gunsmith Bay", LootHud.GOLD, about)
				match _hold(pressed):
					&"tap":
						if not overlay.open_for(_player):
							prompt.toast("Bring a gun that takes parts", UiKit.AMBER)
					&"held":
						_tune(tier)
		"vault":
			_offer_vault(base, key, pressed)
		"garage":
			var craft := _vehicle_on_pad(base._garage_pad())
			var hands: Variant = _world.get("part_carrier")
			if is_instance_valid(hands) and hands.carrying():
				prompt.offer(key, "Put %s on the Shelf" % CarParts.label_of(hands.part), LootHud.GOLD)
				if pressed:
					hands.shelve()
				return
			prompt.offer(key, "Repair and Refuel", LootHud.GOLD, "Hold to build on your %s" % craft.class_title() if craft else "Park a vehicle on the pad")
			match _hold(pressed):
				&"tap":
					_use_garage(base)
				&"held":
					if craft and garage:
						garage.open(craft)
		"generator":
			_offer_generator(base, key, pressed)
		"turret":
			prompt.offer(key, "Auto-Turret  Level %d" % int(base.bay_of(bay)["tier"]), LootHud.GOLD, "Look at the board to upgrade it" if base.live_turrets().has(bay) else "No power for it. Each of the first three generator levels runs one turret")
			if pressed and base.can_build():
				builder.show_builder(base, bay)
		_:
			prompt.offer(key, kind.capitalize())


## Hold at the Gunsmith Bay: the gun in hand gets one tier better.
func _tune(bay: int) -> void:
	if Tuning.next_tier(_player, String(_player.weapon)) == 0:
		return
	var why := Tuning.improve(_player, bay, trade)
	if why != "":
		prompt.toast(why, BAD)
		return
	var gun := String(_player.weapon)
	var tier: int = _player.loot_rarity_of(gun)
	Sounds.play("hammer", _player.global_position)
	prompt.toast("Your %s is %s now   %s" % [Weapons.spec(gun)["label"], Tuning.Rarity.tier_name(tier).capitalize(), Tuning.Rarity.highlights(tier)], Tuning.Rarity.word_of(tier))


## Scrap that was asked for out of a clan mate's vault and is not here yet.
func _scrap_coming() -> int:
	return _asked.values().reduce(func(sum: int, row: Dictionary) -> int: return sum + int(row.get("coming", 0)), 0)


func _offer_vault(base: Node3D, key: String, pressed: bool) -> void:
	var most := Vector2i(base.vault_shelf(), base.vault_room())
	var fits := Vector2i(mini(trade.hardware, maxi(0, most.x - base.stash_hardware)), mini(trade.scrap, maxi(0, most.y - base.stash_scrap)))
	var stored := Vector2i(base.stash_hardware, base.stash_scrap)
	# What is traded in goes into the player's own vault only.
	var goods := MoneyKey.count(trade.goods) if base == self else 0
	var stored_goods := MoneyKey.count(stash_goods) if base == self else 0
	var some_stored := stored != Vector2i.ZERO or stored_goods > 0
	if base.branch_of("vault") == "trade_post":
		_offer_trade_post(base, key, pressed, fits, goods, stored, some_stored)
		return
	var line := "Hold to Take Some With You" if some_stored else "Nothing on you to store"
	if fits != Vector2i.ZERO or goods > 0:
		line = "Store %s" % MoneyKey.words(fits, goods)
	elif trade.hardware + trade.scrap > 0:
		line = "The Vault is Full"
	prompt.offer(key, line, LootHud.GOLD, "Holds %s of %s and %s of %s scrap%s. %s" % [MoneyKey.grouped(stored.x), MoneyKey.grouped(most.x), MoneyKey.grouped(stored.y), MoneyKey.grouped(most.y), ", and %d trade goods" % stored_goods if stored_goods > 0 else "", "Hold to take some with you" if some_stored and trade.hardware + trade.scrap > 0 else "What you carry drops if you die"])
	match _money_key.tick(pressed, get_process_delta_time()):
		&"tap":
			if fits != Vector2i.ZERO or goods > 0:
				base.use_vault()
		&"out":
			_take_vault(base, stored)
	prompt.progress(_money_key.part())


## Trade Post: tap swaps scrap for hardware, hold still stores or takes some with you.
func _offer_trade_post(base: Node3D, key: String, pressed: bool, fits: Vector2i, goods: int, stored: Vector2i, some_stored: bool) -> void:
	var can_swap: bool = trade.within_reach().y >= 8
	var can_store := fits != Vector2i.ZERO or goods > 0
	var line := "Swap 8 Scrap for 1 Hardware" if can_swap else ("Store %s" % MoneyKey.words(fits, goods) if can_store else "Nothing on you to store")
	var about := "The counter swaps scrap for hardware."
	if some_stored:
		about = "Hold to take some with you. " + about
	elif can_store:
		about = "Hold to store what you carry. " + about
	prompt.offer(key, line, LootHud.GOLD, about)
	match _money_key.tick(pressed, get_process_delta_time()):
		&"tap":
			if can_swap:
				if not base.swap_scrap(8):
					prompt.toast(base.last_error, BAD)
				else:
					prompt.toast("The counter paid 1 hardware", GOOD)
			elif can_store:
				base.use_vault()
		&"out":
			if some_stored:
				_take_vault(base, stored)
			elif can_store:
				base.use_vault()
				_money_key.let_go()
	prompt.progress(_money_key.part())


func _take_vault(base: Node3D, stored: Vector2i) -> void:
	var some := _money_key.portion().min(Vector2i(stored.x, mini(stored.y, maxi(0, trade.scrap_fits() - _scrap_coming()))))
	if base == self:
		if trade.move_goods(stash_goods, trade.goods, _money_key.goods_portion()) > 0:
			trade.save()
			save_state()
	if some == Vector2i.ZERO and stored.y > 0 and trade.scrap_full():
		prompt.toast(trade.FULL_WORDS, UiKit.AMBER)
		_money_key.let_go()
	elif some != Vector2i.ZERO and not base.withdraw_vault(some.x, some.y):
		prompt.toast("Vault locked", UiKit.BAD)
		_money_key.let_go()


## Everything the player carries, as far as there is room.
func use_vault() -> void:
	if not bool(permissions_for(_who, _clan_of_player())["storage"]):
		prompt.toast("Vault locked", UiKit.BAD)
		return
	if trade == null:
		return
	var put_hardware := clampi(vault_shelf() - stash_hardware, 0, int(trade.hardware))
	var put_scrap := clampi(vault_room() - stash_scrap, 0, int(trade.scrap))
	if not trade.hand_over(put_hardware, put_scrap):
		return
	stash_hardware += put_hardware
	stash_scrap += put_scrap
	var goods: int = trade.move_goods(trade.goods, stash_goods)
	trade.save()
	save_state()
	prompt.toast("Stored %s" % MoneyKey.words(Vector2i(put_hardware, put_scrap), goods), UiKit.AMBER)


## Whether a place is a base of the player's own, or of their clan.
func home_near(spot: Vector3) -> bool:
	return at_home(spot) or guests.values().any(func(guest: Guest) -> bool: return guest.lets_me_in() and guest.at_home(spot))


func withdraw_vault(hardware: int, scrap: int) -> bool:
	if not bool(permissions_for(_who, _clan_of_player())["storage"]):
		return false
	hardware = clampi(hardware, 0, stash_hardware)
	scrap = clampi(scrap, 0, stash_scrap)
	stash_hardware -= hardware
	stash_scrap -= scrap
	if trade:
		trade.add_hardware(hardware, "Stored", true)
		trade.add_scrap(scrap, "Stored", true)
	save_state()
	return true


func _use_garage(base: Node3D) -> void:
	if _world == null:
		return
	var craft := _vehicle_on_pad(base._garage_pad())
	if craft == null:
		prompt.toast("Park a vehicle on the pad", UiKit.AMBER)
		return
	var tier := maxi(1, base.tier_of("garage"))
	var branch: String = base.branch_of("garage")
	if craft.has_method("repair_vehicle"):
		craft.repair_vehicle(Catalog.branch_stat("garage", "mend", tier, branch))
	if craft.has_method("add_fuel"):
		craft.add_fuel(Catalog.branch_stat("garage", "fuel", tier, branch))
	prompt.toast("Pad serviced the vehicle", UiKit.GOOD)


## Whether a vehicle stands on the garage pad of a base this player may use.
func on_garage(craft: Node3D) -> bool:
	return craft != null and ([self] + guests.values().filter(func(guest: Guest) -> bool: return guest.lets_me_in())).any(func(base: Node3D) -> bool: return _vehicle_on_pad(base._garage_pad()) == craft)


func _vehicle_on_pad(pad: Vector3) -> Node3D:
	if pad == Vector3.INF:
		return null
	var buggies: Variant = _world.get("buggies")
	if buggies is Dictionary:
		for id: Variant in buggies:
			var craft: Node3D = buggies[id]
			if craft and _zone.to_local(craft.global_position).distance_to(pad) < UNDER_WHEELS:
				return craft
	# A helicopter comes down beside it.
	var air: Variant = _world.get("aircraft")
	var best: Node3D = null
	var gap := BESIDE_PAD
	for craft: Node3D in air.helicopters.values() if is_instance_valid(air) else []:
		if not is_instance_valid(craft) or not craft.grounded:
			continue
		var off := _zone.to_local(craft.global_position) - pad
		if Vector2(off.x, off.z).length() < gap and absf(off.y) < 4.0:
			gap = Vector2(off.x, off.z).length()
			best = craft
	return best


## Hardware and Scrap that the rig makes in a minute.
func rig_rate() -> Vector2:
	var tier := tier_of("generator")
	var branch := branch_of("generator")
	return Vector2(Catalog.branch_stat("generator", "hardware_min", tier, branch), Catalog.branch_stat("generator", "scrap_min", tier, branch)) * SkillTrees.modifier("rig_payout_mult")


## The most that it holds.
func rig_room() -> Vector2i:
	return Vector2i((rig_rate() * Catalog.RIG_MINUTES).round())


func rig_full() -> bool:
	var most := rig_room()
	return most.x > 0 and rig_hardware >= most.x and rig_scrap >= most.y


## It runs wherever its owner is, but only until it is full.
func _run_rig(delta: float) -> void:
	var rate := rig_rate() * delta / 60.0
	if rate == Vector2.ZERO or not powered():
		return
	var most := rig_room()
	rig_minutes += clampf((most.x - rig_hardware) / rate.x, 0.0, 1.0) * delta / 60.0
	# Whatever is in it stays, even if it would hold less by now.
	rig_hardware = maxf(rig_hardware, minf(rig_hardware + rate.x, most.x))
	rig_scrap = maxf(rig_scrap, minf(rig_scrap + rate.y, most.y))
	_rig_save -= delta
	if _rig_save <= 0.0:
		_rig_save = RIG_SAVE
		save_state()
	if not rig_full():
		_rig_told = false
	elif not _rig_told:
		_rig_told = true
		prompt.toast("Your rig is full: %d hardware and %d scrap. Empty it at your base" % [int(rig_hardware), int(rig_scrap)], AMBER)


## Scrap that does not fit on the player stays in it.
func empty_rig() -> void:
	if trade == null:
		return
	var hardware := int(rig_hardware)
	var scrap := mini(int(rig_scrap), trade.scrap_fits())
	rig_hardware -= hardware
	rig_scrap -= scrap
	if hardware > 0:
		trade.add_hardware(hardware, "Tycoon rig")
	if scrap > 0:
		trade.add_scrap(scrap, "Tycoon rig")
	save_state()


func _tick_turrets() -> void:
	if _world == null or not bool(permissions_for(_who, _clan_of_player())["turret"]):
		return
	var zombies: Variant = _world.get("_zombies")
	if zombies is not Dictionary:
		return
	for bay in live_turrets():
		if not _fire_at_raider(bay):
			_fire_turret(bay, zombies)


## Raiders who come within its reach go first: they shoot back.
func _fire_at_raider(bay: int) -> bool:
	var tier := int(bay_of(bay)["tier"])
	var best := _raider_near(bay, Catalog.tier_stat("turret", "range", tier) * SkillTrees.modifier("turret_range_mult"))
	if best == null:
		return false
	best.manager.gun_hit(best, Catalog.tier_stat("turret", "damage", tier) * SkillTrees.modifier("turret_damage_mult") * turret_scale() * Watch.VEST)
	return true


## A mechanic who lives here has been at it.
func ease_wear(part: String, by: float) -> void:
	if not wear.has(part):
		return
	if wear[part] - by < 1.0:
		_mended(part)
		return
	var was := wear.duplicate()
	wear[part] -= by
	_shut_vault()
	_show_wear(was)


## Metres from the base to its owner.
func _away_from_home() -> float:
	return _zone.to_local(_player.global_position).distance_to(_at)


func aid(who: int) -> bool:
	return household.help_up(who)


func _yard_broke(i: int) -> void:
	if i < 0 or i >= yard.size():
		return
	yard[i]["worn"] = 100
	yard[i]["on"] = false
	if String(yard[i]["kind"]) == "propane" and _world:
		var at := part_spot("y%d" % i)
		var zombies: Variant = _world.get("_zombies")
		if zombies is Dictionary:
			for zombie: Variant in zombies.values():
				if is_instance_valid(zombie) and not zombie.dead and zombie.global_position.distance_to(_zone.to_global(at)) < 5.5:
					shoot_for_base(zombie, 6.0, false)
	_raise()
	save_state()


func _tick_yard() -> void:
	if _world == null or yard.is_empty() or not powered():
		return
	var zombies: Variant = _world.get("_zombies")
	if zombies is not Dictionary:
		return
	var live := 0
	for i in yard.size():
		var row: Dictionary = yard[i]
		if String(row.get("kind", "")) != "turret" or int(row.get("worn", 0)) >= 100:
			continue
		if live >= maxi(1, tier_of("generator")):
			break
		live += 1
		var wait := float(row.get("shot", 0.0)) - TURRET_SCAN
		if wait > 0.0:
			yard[i]["shot"] = wait
			continue
		var best := _nearest(zombies, part_spot("y%d" % i), float(Yard.spec("turret")["range"]))
		if best != null and best.has_method("take_hit"):
			shoot_for_base(best, float(Yard.spec("turret")["damage"]) * turret_scale())
			yard[i]["shot"] = float(Yard.spec("turret")["period"])
		else:
			yard[i]["shot"] = 0.0


func _tick_yard_place(here: Vector3, key: String, pressed: bool) -> void:
	var base: Node3D = placing_yard_on if is_instance_valid(placing_yard_on) else self
	var off: Vector3 = (here - base._at).rotated(Vector3.UP, -base._yaw)
	var slot := Yard.nearest(off, placing_yard, Yard.taken_slots(base.yard))
	var cancel := "%s  Cancel" % ("Esc" if not Controller.in_hand() else Settings.pad_binding_label("pad_back", Settings.values))
	if slot < 0:
		prompt.say("No free snap for this", Color("FF8A7A"), cancel)
		if pressed:
			stop_yard()
		return
	var price := Yard.cost(placing_yard)
	prompt.offer(key, "Place %s" % String(Yard.spec(placing_yard).get("short", placing_yard)), LootHud.GOLD, "%d hardware and %d scrap    %s" % [price.x, price.y, cancel])
	if pressed:
		var ok := false
		if base == self:
			ok = place_yard(placing_yard, slot)
		else:
			if _pay(price.x, price.y):
				ask(base.peer, "yard", {"kind": placing_yard, "slot": slot, "text": sign_text}, price.x, price.y)
				ok = true
		if ok:
			prompt.toast("Placed %s" % String(Yard.spec(placing_yard).get("short", placing_yard)), GOOD)
			stop_yard()
		else:
			prompt.toast(last_error, BAD)


func _tick_frame_place(here: Vector3, key: String, pressed: bool) -> void:
	var base: Node3D = placing_frame_on if is_instance_valid(placing_frame_on) else self
	var off: Vector3 = (here - base._at).rotated(Vector3.UP, -base._yaw)
	var row := Frame.nearest(off, placing_frame, base.frame, int(base.rank), frame_story)
	var cancel := "%s  Cancel" % ("Esc" if not Controller.in_hand() else Settings.pad_binding_label("pad_back", Settings.values))
	if row.is_empty():
		prompt.say("No free snap for this", Color("FF8A7A"), cancel)
		if pressed:
			stop_frame()
		return
	row["mat"] = frame_mat
	if placing_frame == "bay":
		row["bay"] = frame_bay
	var why := Frame.refuse(base.frame, row, int(base.rank))
	var price := Frame.cost(placing_frame, frame_mat)
	var mat_name := String(Frame.MAT_NAME.get(frame_mat, frame_mat))
	if why != "":
		prompt.say(why, Color("FF8A7A"), cancel)
		return
	prompt.offer(key, "Place %s" % String(Frame.spec(placing_frame).get("short", placing_frame)), LootHud.GOLD, "%s  %d hardware and %d scrap    story %d    %s" % [mat_name, price.x, price.y, frame_story + 1, cancel])
	if pressed:
		var ok := false
		if base == self:
			ok = place_frame(row)
		else:
			if _pay(price.x, price.y):
				ask(base.peer, "frame", row, price.x, price.y)
				ok = true
		if ok:
			prompt.toast("Placed %s" % String(Frame.spec(placing_frame).get("short", placing_frame)), GOOD)
		else:
			prompt.toast(last_error, BAD)


func _offer_frame(base: Node3D, i: int, key: String, pressed: bool) -> void:
	if i < 0 or i >= base.frame.size():
		return
	var row: Dictionary = base.frame[i]
	var kind := String(row["kind"])
	var title := String(Frame.spec(kind).get("short", kind))
	if kind == "gate":
		prompt.offer(key, "Open gate" if row.get("on") != false else "Shut gate", LootHud.GOLD, title)
		if pressed:
			if base == self:
				toggle_frame(i)
			else:
				base.host.ask(base.peer, "frame", {"bay": i, "toggle": true})
		return
	if kind == "lamp":
		prompt.offer(key, "Switch light", LootHud.GOLD, title)
		if pressed:
			if base == self:
				toggle_frame(i)
			else:
				base.host.ask(base.peer, "frame", {"bay": i, "toggle": true})
		return
	if kind == "store" and base.tier_of("vault") > 0:
		_offer_vault(base, key, pressed)
		return
	if kind == "bench" and base.tier_of("gunsmith") > 0:
		prompt.offer(key, "Use workbench", LootHud.GOLD, title)
		if pressed and base == self and overlay:
			overlay.open_for(_player)
		return
	if not base.can_build():
		prompt.say(title, LootHud.GOLD, "")
		return
	prompt.offer(key, "Take up %s" % title, LootHud.GOLD, "Hold to take it up")
	if _hold(pressed) == &"held":
		if base == self:
			lift_frame(i)
		else:
			base.host.ask(base.peer, "frame", {"bay": i, "lift": true})


func _do_frame_ask(data: Dictionary) -> bool:
	var i := int(data["bay"]) if ClanPass.number(data.get("bay")) else -1
	if data.get("lift") == true:
		return lift_frame(i)
	if data.get("toggle") == true:
		toggle_frame(i)
		return i >= 0
	if data.has("kind"):
		return place_frame(data, true)
	return false


func _offer_yard(base: Node3D, i: int, key: String, pressed: bool) -> void:
	if i < 0 or i >= base.yard.size():
		return
	var row: Dictionary = base.yard[i]
	var kind := String(row["kind"])
	var title := String(Yard.spec(kind).get("short", kind))
	if kind in Yard.LIGHTS:
		var on: bool = row.get("on") != false and int(row.get("worn", 0)) < 100
		prompt.offer(key, "Switch %s %s" % [title, "off" if on else "on"], LootHud.GOLD, "Hold to take it up" if base.can_build() else "")
		var done := _hold(pressed)
		if done == &"tap":
			if base == self:
				toggle_yard_piece(i)
			else:
				base.host.ask(base.peer, "yard", {"bay": i, "on": not on})
		elif done == &"held" and base.can_build():
			if base == self:
				lift_yard(i)
			else:
				base.host.ask(base.peer, "yard", {"bay": i, "lift": true})
		return
	if base.can_build():
		prompt.offer(key, title, LootHud.GOLD, "Hold to take it up")
		if _hold(pressed) == &"held":
			if base == self:
				lift_yard(i)
			else:
				base.host.ask(base.peer, "yard", {"bay": i, "lift": true})
	else:
		prompt.offer(key, title)


func _offer_trophy(base: Node3D, key: String, _pressed: bool) -> void:
	var names: PackedStringArray = []
	for row: Dictionary in base.trophies:
		names.append(String(row["title"]))
	prompt.say("Trophy wall", LootHud.GOLD, ", ".join(names) if not names.is_empty() else "Nothing hung here yet")


func _do_yard_ask(data: Dictionary) -> bool:
	var i := int(data["bay"]) if ClanPass.number(data.get("bay")) else -1
	if data.get("lift") == true:
		return lift_yard(i)
	if data.has("kind") and ClanPass.number(data.get("slot")):
		return place_yard(String(data["kind"]), int(data["slot"]), String(data.get("text", "")), true)
	if i >= 0:
		toggle_yard_piece(i)
		return true
	return false


func _fire_turret(bay: int, zombies: Dictionary) -> void:
	var tier := int(bay_of(bay)["tier"])
	var damage := Catalog.tier_stat("turret", "damage", tier) * SkillTrees.modifier("turret_damage_mult") * turret_scale()
	var best := _nearest(zombies, bay_spot(bay), Catalog.tier_stat("turret", "range", tier) * SkillTrees.modifier("turret_range_mult"))
	if best != null and best.has_method("take_hit"):
		shoot_for_base(best, damage)


## A hit by something or somebody of this base, for nobody's credit.
func shoot_for_base(best: Node3D, damage: float, blunted := true) -> void:
	var zombies: Dictionary = _world._zombies
	if blunted and watch.is_attacker(best.arena_id):
		damage *= Watch.HIDE
	if best.get("replica") == true:
		# Somebody else runs this zombie, so it is told like any other hit.
		var key := [best.arena_id, Zombie.Zone.BODY, 0, 0]
		_world._pending_hits[key] = minf(float(_world._pending_hits.get(key, 0.0)) + damage, _world.MAX_HIT)
	elif best.take_hit(damage, Zombie.Zone.BODY):
		# The same steps as the world's own `_land_hit`, but nobody gets the credit.
		var pack := int(best.get_meta("pack"))
		zombies.erase(best.arena_id)
		_world._packs[pack]["left"] -= 1
		_world._note_hotspot_clear(pack)
		if not Net.peers.is_empty():
			_world._deaths.append([best.arena_id, 0, Zombie.Zone.BODY, best.death_word()])


func _hold_bunk() -> void:
	if _player == null or not has_bunk() or _zone == null:
		return
	if _player.get("dying") and _player.dying:
		_player.spawn_point = _zone.to_global(bunk_spot())


func _slope(x: float, z: float) -> float:
	var h := Places.height_at(x, z)
	var dx := absf(Places.height_at(x + 3.0, z) - h)
	var dz := absf(Places.height_at(x, z + 3.0) - h)
	return maxf(dx, dz)


func _account() -> String:
	if Account and Account.signed_in and String(Account.player_name) != "":
		return String(Account.player_name)
	return "local"


func _clan_of_player() -> String:
	if _qa_clan != "":
		return _qa_clan
	return clan_tag if owner_id == _who else ""


func _mind_lab() -> void:
	SkillTrees.lab_scale = 1.0
	if _player == null or _zone == null:
		return
	var here := _zone.to_local(_player.global_position)
	var bases: Array = [self] if _planted else []
	bases.append_array(guests.values())
	for base: Node3D in bases:
		if not is_instance_valid(base) or not base.at_home(here):
			continue
		if String(base.branch_of("gunsmith")) == "attachment_lab":
			SkillTrees.lab_scale = Catalog.lab_scale(base.tier_of("gunsmith"), "attachment_lab")
			return


func _award_build() -> void:
	SkillTrees.practise("build")


# In a shared world

func _shares() -> bool:
	return Net.is_online()


func pack() -> Dictionary:
	if not _planted:
		return {}
	return Rules.clean({
		"uid": ClanPass.uid(), "owner": _title(), "clan": clan_tag, "shared": shared, "banner": banner, "gate_locked": gate_locked, "shut_down": shut_down,
		"unlit": unlit, "stove": stove_on, "stir": snappedf(stir, TELLS_STIR),
		"trim": trim_i, "accent": accent_i, "walls": walls_tier, "rank": rank, "raid_held": raid_held, "held": nights_held, "works": fitted, "flood": flood, "ditch": ditch, "gate_side": gate_side, "wall_shape": wall_shape, "yard": yard, "frame": frame, "paint": paint_i, "yard_flag": yard_flag, "sign": sign_text, "trophies": trophies, "at": Save.pack_vec(_at), "yaw": _yaw, "bays": _bays, "farm": _farm, "prod": prod, "crew": crew,
		"stash_hardware": stash_hardware, "stash_scrap": stash_scrap, "larder": larder, "wear": _packed_wear(), "loose": [loose.x, loose.y], "paths": paths, "folk": household.pack(),
	})


## A survivor moves in, if there is a bed.
func take_in(who: int) -> bool:
	if not _planted or folk.size() >= beds() or folk.any(func(row: Array) -> bool: return row[0] == who):
		return false
	folk.append([who, int(Time.get_unix_time_from_system()), 60.0, 100.0])
	save_state()
	return true


## The bases this player may wake up in, for the choice of where to: their own first.
func bunks() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if has_bunk():
		found.append({"kind": "bunk", "i": Net.local_id, "name": "Your Base", "at": bunk_spot()})
	for peer: int in guests:
		if guests[peer]._planted and guests[peer].lets_me_in():
			found.append({"kind": "bunk", "i": peer, "name": "%s's Base" % guests[peer].owner_id, "at": guests[peer].bunk_spot()})
	return found


## Everybody in a clan with this player, by ClanPass uid. They may open each other's dropped kits.
func mates() -> Array[String]:
	var found: Array[String] = []
	var me := ClanPass.uid()
	var rows: Array = guests.values().map(func(guest: Guest) -> Dictionary: return guest.row)
	rows.append({"uid": me, "shared": shared, "crew": crew} if _planted else {})
	for row: Dictionary in rows:
		if row.is_empty() or not Rules.lets_in(row, me):
			continue
		for uid: String in [row["uid"]] + ((row["crew"] as Dictionary).keys() if row["shared"] else []):
			if uid != me and uid not in found:
				found.append(uid)
	return found


## Whether somebody is in a clan with this player, as far as this game knows.
func is_mate(id: int) -> bool:
	var uid := String(guests[id].row["uid"]) if guests.has(id) else ""
	if uid == "" and _world and _world.get("matches"):
		uid = _world.matches.uid_of(id)
	return uid != "" and uid in mates()


## Ask the owner of a base for something. What was paid for it comes back if they say no.
func ask(peer: int, what: String, about: Dictionary, hardware := 0, scrap := 0, spent := "") -> void:
	var number := _next_ask
	_next_ask += 1
	_asked[number] = {"peer": peer, "what": what, "hardware": hardware, "scrap": scrap, "spent": spent, "put": int(about.get("put", 0)), "coming": int(about.get("scrap", 0)) if what == "take" else 0, "do": String((about.get("farm", {}) as Dictionary).get("do", ""))}
	var words := about.duplicate()
	words.merge({"do": "ask", "what": what, "n": number, "k": ClanPass.secret()})
	_send_to(peer, words)


func accept(from: int, data: Dictionary) -> void:
	match data.get("do"):
		"row":
			_follow_guest(from, Rules.clean(data.get("row")))
		"gone":
			_forget_guest(from)
		"hello":
			if _planted:
				_send_to(from, {"do": "row", "row": pack()})
			watch.night.greet(from)
		"ask":
			# The server has turned their secret into a uid. On the relay it comes straight to us.
			var uid: String = str(data.get("uid", "")) if Net.using_dedicated else ClanPass.uid_of(data.get("k"))
			if ClanPass.is_uid(uid) and data.get("what") in Rules.ASKS and ClanPass.number(data.get("n")):
				_send_to(from, _answer(from, uid, data))
		"answer":
			_hear_answer(from, data)
		"rested":
			if Net.using_dedicated:
				prompt.toast("Rested. You are at full health", GOOD)
		"strike":
			_hear_strike(from, data)
		"raid":
			if Net.using_dedicated:
				_warn_of_raid(ClanPass.clean_name(data.get("name")))
		"away":
			if Net.using_dedicated:
				_hear_away(data)
		"attacks", "bites", "due", "siege", "relief", "meddle", "rank_raid":
			watch.accept(from, data)


## Somebody hits this base. Only on the relay does that come straight here: the dedicated server
## checks it by itself and says what was hit.
func _hear_strike(from: int, data: Dictionary) -> void:
	var uid := ClanPass.uid_of(data.get("k"))
	var body: Variant = _world.remotes.get(from) if _world else null
	if Net.using_dedicated or not _planted or uid == "" or not is_instance_valid(body) or body.is_down() or data.get("rows") is not Array:
		return
	var row := pack()
	if not Rules.raidable(row) or Rules.lets_in(row, uid) or _zone.to_local(body.global_position).distance_to(_at) > Rules.STRIKE_REACH:
		return
	var purse: Dictionary = _purses.get_or_add(from, {})
	var landed: Array = []
	for each: Variant in (data["rows"] as Array).slice(0, 12):
		if each is not Array or (each as Array).size() != 3 or not Catalog.is_part(each[0]) or not ClanPass.number(each[1]) or not ClanPass.number(each[2]):
			continue
		if stage_of(each[0]) == 2 or part_hp(each[0]) <= 0.0:
			continue
		var given := Rules.allow(purse, float(each[1]), int(each[2]) == 1, Time.get_ticks_msec() / 1000.0)
		if given > 0.0:
			landed.append([each[0], given / Catalog.BITE])
	if not landed.is_empty():
		var title: String = _world._survivor_name(from)
		_warn_of_raid(title)
		suffer(landed, title)


func _warn_of_raid(by: String) -> void:
	raise_alarm(_raider(by))
	var clock := Time.get_ticks_msec() / 1000.0
	if clock - _raid_told < 20.0:
		return
	_raid_told = clock
	watch.hud.announce("YOUR BASE IS BEING RAIDED", "%s is breaking in" % by, "wave")
	if not WorldSfx.silent:
		WorldSfx.play_made(watch.Sounds.cue("alarm"), _player.global_position, 0.0, 90.0, 14.0)


## The body of somebody by their name, if they are near enough to have one here.
func _raider(title: String) -> Node3D:
	for id: int in _world.remotes if _world else {}:
		if is_instance_valid(_world.remotes[id]) and String(_world._survivor_name(id)) == title:
			return _world.remotes[id]
	return null


## What happened here while this player was out of the world. It is written down once, whatever
## the server says how often.
func _hear_away(data: Dictionary) -> void:
	if not ClanPass.number(data.get("n")) or not ClanPass.number(data.get("rev")):
		return
	var number := int(data["n"])
	var rev := int(data["rev"])
	var again := number == _heard_away[0]
	if _planted and (not again or rev > _heard_away[1]):
		var told := Rules.clean(pack().merged({"wear": data.get("wear"), "loose": data.get("loose"), "gate_locked": data.get("gate") == true}, true))
		var hardware := maxi(0, int(data["hardware"])) if ClanPass.number(data.get("hardware")) else 0
		var scrap := maxi(0, int(data["scrap"])) if ClanPass.number(data.get("scrap")) else 0
		wear = told["wear"]
		gate_locked = told["gate_locked"]
		# The server counts on until it hears that this was written down, so only what is new is lost.
		var paid := Vector2i(_heard_away[2], _heard_away[3]) if again else Vector2i.ZERO
		_heard_away = [number, rev, hardware, scrap]
		var lost := lose_vault(hardware - paid.x, scrap - paid.y)
		loose = Vector2i(clampi(told["loose"][0], 0, stash_hardware), clampi(told["loose"][1], 0, stash_scrap))
		_shut_vault()
		_raise()
		save_state()
		_tell_away(data.get("news"), lost)
	_told = ""
	_send({"do": "heard", "n": number, "rev": rev})


func _tell_away(news: Variant, lost: Vector2i) -> void:
	var lines: Array[String] = []
	for line: Variant in news if news is Array else []:
		if line is not Array or (line as Array).size() != 4 or line[0] is not String or lines.size() >= AWAY_LINES:
			continue
		var who := ClanPass.clean_name(line[1]) if line[1] is String and line[1] != "" else "Infected"
		match line[0]:
			"broke":
				lines.append("%s broke in" % who)
			"took":
				lines.append("%s emptied the vault" % who)
			"mended":
				lines.append("%s made repairs" % who)
	if lost != Vector2i.ZERO:
		lines.append("%d hardware and %d scrap gone" % [lost.x, lost.y])
	if not lines.is_empty():
		watch.hud.announce("WHILE YOU WERE AWAY", "   ·   ".join(lines), "wave" if lost != Vector2i.ZERO else "reset")


func say_nothing_to_raid(base: Node3D) -> void:
	if _hint_wait <= 0.0:
		_hint_wait = 6.0
		prompt.toast("%s has no vault yet. There is nothing to raid" % base.owner_id, AMBER)


func _tick_shared(delta: float) -> void:
	_hint_wait -= delta
	if _me != Net.local_id or not _shares():
		for peer: int in guests.keys():
			_forget_guest(peer)
		wishes.clear()
		_told = ""
		_me = Net.local_id if _shares() else 0
		if _shares():
			_send({"do": "hello", "k": ClanPass.secret()} if Net.using_dedicated else {"do": "hello"})
	if not _shares():
		return
	_strike_wait -= delta
	var strikes := _strike_wait <= 0.0
	if strikes:
		_strike_wait = STRIKES_EVERY
	for peer: int in guests.keys():
		if not _is_here(peer):
			_forget_guest(peer)
		else:
			guests[peer].mind_distance()
			if strikes:
				guests[peer].send_blows()
			guests[peer]._cull()
			guests[peer]._smoke(delta)
			guests[peer]._aim(delta, _world.get("_zombies") if _world else null)
	for number: int in _asked.keys():
		if not _is_here(_asked[number]["peer"]):
			_refund(_asked[number]["hardware"], _asked[number]["scrap"])
			if _asked[number]["spent"] == "fuel_can":
				Gear.give(_world, "fuel_can", 1)
			elif _asked[number]["spent"] == "propane":
				_player.add_rounds("flamethrower", 1)
			elif _asked[number]["spent"] != "" and _kit():
				_kit().give_back(_asked[number]["spent"])
			if _asked[number].has("food"):
				_food_moved(null, _asked[number]["food"], {}, _asked[number]["dish"], _asked[number]["carried"])
			_keep_bundles(_asked[number]["put"])
			_asked.erase(number)
	for uid: String in wishes.keys():
		if not Net.peers.has(wishes[uid]["peer"]):
			wishes.erase(uid)
	_tell_wait -= delta
	if _tell_wait > 0.0:
		return
	_tell_wait = TELL_EVERY
	var row := pack()
	var words := JSON.stringify(row) if not row.is_empty() else ""
	if words == _told:
		return
	_told = words
	_settle_guests()
	_send({"do": "row", "row": row} if words != "" else {"do": "gone"})


## Whoever has the say in a base: its owner, or for those below zero the server.
func _is_here(peer: int) -> bool:
	return peer < 0 and Net.using_dedicated or Net.peers.has(peer)


func _follow_guest(peer: int, row: Dictionary) -> void:
	if row.is_empty() or peer == Net.local_id:
		return
	var guest: Guest = guests.get(peer)
	var fresh := guest == null
	if fresh:
		guest = Guest.new()
		guest.setup(self, peer)
		add_child(guest)
		guests[peer] = guest
	var was_in := not fresh and guest.lets_me_in()
	var stood := guest._at
	var pad := guest._garage_pad() if not fresh else Vector3.INF
	guest.follow(row)
	if not fresh and guest._at != stood:
		let_down_parked(pad)
		if builder.keeper == guest:
			builder.close()  # The core it was opened at is gone.
	if not fresh and guest.lets_me_in() and not was_in:
		prompt.toast("You can build in %s's base now%s" % [guest.owner_id, "  [%s]" % guest.clan_tag if guest.clan_tag != "" else ""], GOOD)
	_settle_guests()
	if builder.keeper == guest and builder.ui_open():
		if guest.lets_me_in():
			builder.refresh()
		else:
			builder.close()


func _forget_guest(peer: int) -> void:
	if not guests.has(peer):
		return
	if builder.keeper == guests[peer]:
		builder.close()
		builder.keeper = self
	guests[peer].queue_free()
	guests.erase(peer)
	_settle_guests()


## Two saves can hold the same spot. This player's own base stands here in any case, and of two
## others the one whose owner came first.
func _settle_guests() -> void:
	var standing: Array[Vector3] = []
	if _planted:
		standing.append(_at)
	var order := guests.keys()
	order.sort()
	for peer: int in order:
		var guest := guests[peer]
		var free := standing.all(func(at: Vector3) -> bool: return Vector2(at.x - guest._at.x, at.z - guest._at.z).length() >= Rules.APART)
		if free:
			standing.append(guest._at)
		elif not _crowded and _planted and Vector2(_at.x - guest._at.x, _at.z - guest._at.z).length() < Rules.APART:
			_crowded = true
			prompt.toast("%s's base is on the same ground as yours, so you cannot see it" % guest.owner_id, AMBER)
		guest.stand(free)


## Somebody asks something of this base. Everything is checked here, whatever their game believes.
func _answer(from: int, uid: String, data: Dictionary) -> Dictionary:
	var what: String = data["what"]
	var reply := {"do": "answer", "n": int(data["n"]), "ok": false, "why": "", "hardware": 0, "scrap": 0}
	if not _planted:
		return reply
	var title: String = _world._survivor_name(from) if _world and _world.has_method("_survivor_name") else "Survivor"
	if what == "join":
		if shared and clan_tag != "" and not crew.has(uid):
			if not wishes.has(uid):
				prompt.toast("%s asks to join [%s]. Let them in at your Base Core" % [title, clan_tag], AMBER)
			wishes[uid] = {"name": title, "peer": from}
			reply["ok"] = true
		return reply
	if what == "loot":
		if works("vault") or loose == Vector2i.ZERO or not _stands_at_vault(from):
			reply["why"] = "Nothing left here"
			return reply
		var taken := lose_vault(loose.x, loose.y)
		loose = Vector2i.ZERO
		save_state()
		reply.merge({"ok": true, "hardware": taken.x, "scrap": taken.y}, true)
		prompt.toast("%s took %d hardware and %d scrap from your vault" % [title, taken.x, taken.y], BAD)
		return reply
	if not shared or not crew.has(uid):
		reply["why"] = "You are not in this clan"
		return reply
	var hardware := maxi(0, int(data["hardware"])) if ClanPass.number(data.get("hardware")) else 0
	var scrap := maxi(0, int(data["scrap"])) if ClanPass.number(data.get("scrap")) else 0
	match what:
		"leave":
			drop_mate(uid)
			prompt.toast("%s left the clan" % title, AMBER)
			reply["ok"] = true
		"gate":
			reply["why"] = _gate_trouble()
			if reply["why"] == "":
				gate_locked = data.get("locked") == true
				_raise()
				save_state()
				reply["ok"] = true
		"rank":
			var kept := last_error
			if take_paid_rank(hardware, scrap):
				prompt.toast("%s raised the base to %s. %s" % [title, Tiers.name_of(rank), Tiers.unlock_words(rank)], GOOD)
				reply["ok"] = true
			else:
				reply["why"] = last_error if last_error != "" else "The rank could not be raised"
			last_error = kept
		"raid":
			var kept_raid := last_error
			if call_rank_raid():
				reply["ok"] = true
			else:
				reply["why"] = last_error if last_error != "" else "The raid could not be called"
			last_error = kept_raid
		"build":
			if data.get("kind") is String and ClanPass.number(data.get("bay")) and ClanPass.number(data.get("tier")):
				var kept := last_error
				if next_tier(data["kind"], int(data["bay"])) == int(data["tier"]):
					_set_station(data["kind"], int(data["bay"]), int(data["tier"]))
					prompt.toast("%s built %s" % [title, String(Catalog.spec(data["kind"])["title"]).capitalize()], GOOD)
					reply["ok"] = true
				else:
					reply["why"] = last_error if last_error != "" else "Somebody was quicker"
				last_error = kept
		"move":
			if ClanPass.number(data.get("from")) and ClanPass.number(data.get("to")):
				var kept := last_error
				if can_move_bay(int(data["from"]), int(data["to"])):
					_shift_bay(int(data["from"]), int(data["to"]))
					prompt.toast("%s moved a bay" % title, GOOD)
					reply["ok"] = true
				else:
					reply["why"] = last_error if last_error != "" else "Somebody was quicker"
				last_error = kept
		"branch":
			if ClanPass.number(data.get("bay")) and data.get("branch") is String:
				var kept := last_error
				var bay := int(data["bay"])
				if can_set_branch(bay, String(data["branch"])):
					var held: Dictionary = _bays[str(bay)]
					held["branch"] = String(data["branch"])
					_bays[str(bay)] = held
					_fit_vault()
					_shut_vault()
					_raise()
					save_state()
					prompt.toast("%s specialized a bay" % title, GOOD)
					reply["ok"] = true
				else:
					reply["why"] = last_error if last_error != "" else "Somebody was quicker"
				last_error = kept
		"swap":
			var scrap_n := clampi(int(data["scrap"]) if ClanPass.number(data.get("scrap")) else 0, 1, 40)
			if branch_of("vault") == "trade_post" and works("vault"):
				reply["hardware"] = maxi(1, scrap_n / 8)
				reply["ok"] = true
			else:
				reply["why"] = "There is no Trade Post here"
		"power":
			if data.has("unlit"):
				unlit = data["unlit"] == true
				_glow()
				prompt.toast("%s switched the lights %s" % [title, "off" if unlit else "on"], AMBER)
			else:
				shut_down = data.get("off") == true
				prompt.toast("%s %s the generator" % [title, "shut down" if shut_down else "started"], AMBER)
			save_state()
			reply["ok"] = true
		"farm":
			if data.get("farm") is Dictionary:
				reply.merge(Farm.act(_farm, _bays, data["farm"], Farm.now(), farm_sky()), true)
				if reply["ok"]:
					save_state()
		"larder":
			if data.get("cook") == true:
				smell()
			reply["food"] = _move_stock(Larder.clean(data.get("food"), -Larder.MOST))
			reply["ok"] = true
		"prod":
			reply.merge(_act_prod(data["prod"] if data.get("prod") is Dictionary else data), true)
			if reply.get("ok") == true:
				save_state()
				reply["got"] = int(reply.get("got", 0))
				reply["hardware"] = int(reply.get("hardware", 0))
				reply["wood"] = int(reply.get("wood", 0))
		"path":
			bring(uid, Talents.brought(data.get("path")), title)
			reply["ok"] = true
		"shelf":
			reply["put"] = _stock(int(data["put"]) if ClanPass.number(data.get("put")) else 0)
			reply["ok"] = reply["put"] != 0
			reply["why"] = "" if reply["ok"] else "The shelf is empty" if on_shelf() == 0 else "The shelf is full"
		"mend":
			var part: String = data["part"] if data.get("part") is String else "?"
			if part == "" and not wear.is_empty() or wear.has(part):
				_mended(part)
				prompt.toast("%s repaired your base" % title, GOOD)
				reply["ok"] = true
			else:
				reply["why"] = "Already repaired"
		"brace":
			if data.get("part") is String and Catalog.is_part(data["part"]) and String(data["part"]).begins_with("w") and wear.has(data["part"]) and stage_of(data["part"]) < 2:
				_braced(data["part"])
				save_state()
				reply["ok"] = true
			else:
				reply["why"] = "It is broken" if wear.has(data.get("part")) else "Nothing left to do there"
		"aid":
			reply["ok"] = ClanPass.number(data.get("bay")) and household.help_up(int(data["bay"]))
		"flood":
			turn_flood(Rules._side(data.get("bay"), -1))
			reply["ok"] = true
		"yard":
			reply["ok"] = _do_yard_ask(data)
			reply["why"] = last_error
		"frame":
			reply["ok"] = _do_frame_ask(data)
			reply["why"] = last_error
		"look":
			if data.has("paint"):
				if Tiers.paint_count(rank) <= 0:
					reply["why"] = "Yard paint opens at Outpost"
					return reply
				var asked := clampi(int(data["paint"]), 0, Yard.PAINT.size() - 1)
				if asked >= Tiers.paint_count(rank) and asked != paint_i:
					reply["why"] = "That paint opens at a later rank"
					return reply
				paint_i = asked
			if data.has("yard_flag"):
				if not Tiers.lets_flag(rank) and data["yard_flag"] == true:
					reply["why"] = "A yard flag opens at Outpost"
					return reply
				yard_flag = data["yard_flag"] == true
			if data.has("sign"):
				if not Tiers.lets_sign(rank) and Yard.clean_sign(data.get("sign", "")) != "":
					reply["why"] = "A yard sign opens at Outpost"
					return reply
				sign_text = Yard.clean_sign(data.get("sign", ""))
			if data.has("gate_side"):
				gate_side = clampi(int(data["gate_side"]), 0, 3)
			if data.has("wall_shape"):
				if not Tiers.lets_shape(rank) and int(data["wall_shape"]) != 0:
					reply["why"] = "Wall shapes open at Compound"
					return reply
				wall_shape = clampi(int(data["wall_shape"]), 0, 2)
			_raise()
			save_state()
			reply["ok"] = true
		"ditch":
			var side := Rules._side(data.get("bay"), -1)
			if side >= 0 and tier_of("trench") > 0 and ditch == Works.READY:
				_light(side)
				reply["ok"] = true
			else:
				reply["why"] = "It burns already" if ditch >= 0 else "The fuel has to soak in again"
		"put":
			if tier_of("vault") > 0:
				reply["hardware"] = mini(hardware, maxi(0, vault_shelf() - stash_hardware))
				reply["scrap"] = mini(scrap, maxi(0, vault_room() - stash_scrap))
				stash_hardware += reply["hardware"]
				stash_scrap += reply["scrap"]
				save_state()
				reply["ok"] = true
		"take":
			if tier_of("vault") > 0:
				reply["hardware"] = mini(hardware, stash_hardware)
				reply["scrap"] = mini(scrap, stash_scrap)
				stash_hardware -= reply["hardware"]
				stash_scrap -= reply["scrap"]
				save_state()
				reply["ok"] = true
	if builder.ui_open() and builder.keeper == self:
		builder.refresh()
	if upgrade and upgrade.ui_open() and upgrade.keeper == self:
		upgrade.refresh()
	return reply


func _stands_at_vault(who: int) -> bool:
	var body: Variant = _world.remotes.get(who) if _world else null
	return is_instance_valid(body) and tier_of("vault") > 0 and _zone.to_local(body.global_position).distance_to(bay_spot(_bay_with("vault"))) < Catalog.STATION_REACH + 3.0


func _hear_answer(from: int, data: Dictionary) -> void:
	var number := int(data["n"]) if ClanPass.number(data.get("n")) else 0
	var asked: Dictionary = _asked.get(number, {})
	if asked.is_empty() or asked["peer"] != from:
		return
	_asked.erase(number)
	var ok: bool = data.get("ok") == true
	var hardware := maxi(0, int(data["hardware"])) if ClanPass.number(data.get("hardware")) else 0
	var scrap := maxi(0, int(data["scrap"])) if ClanPass.number(data.get("scrap")) else 0
	match asked["what"]:
		"larder":
			_food_moved(guests.get(from), asked["food"], Larder.clean(data.get("food"), -Larder.MOST) if ok else {}, asked["dish"], asked["carried"])
		"farm":
			_reap(data, asked["spent"], asked["do"])
			if not ok:
				_refund(0, asked["scrap"])
			return
		"prod":
			if ok:
				_take_prod(data)
				if asked.get("spent") == "tank":
					var tanks: Variant = _world.get("propane") if _world else null
					if is_instance_valid(tanks):
						tanks.empty_held()
				var kept := maxi(0, int(data["scrap"])) if ClanPass.number(data.get("scrap")) else 0
				if asked["scrap"] > kept:
					_refund(0, asked["scrap"] - kept)
			elif asked.get("spent") == "fuel_can":
				Gear.give(_world, "fuel_can", 1)
			elif asked.get("spent") == "propane":
				_player.add_rounds("flamethrower", 1)
			if not ok:
				_refund(0, asked["scrap"])
			return
		"take", "loot":
			# What fell out of somebody else's vault was won on this trip. The clan's own money was not.
			if asked["what"] == "loot" and trade:
				_refund(hardware, 0, "Raided")
				trade.pay_scrap(scrap, "Raided")
			else:
				_refund(hardware, scrap, "Stored")
			if asked["what"] == "loot" and ok:
				prompt.toast("Took %d hardware and %d scrap" % [hardware, scrap], GOOD)
		"shelf":
			var moved := clampi(int(data["put"]), -1, Talents.SHELF[-1]) if ClanPass.number(data.get("put")) else 0
			if asked["put"] > 0:
				_keep_bundles(asked["put"] - clampi(moved, 0, asked["put"]))
			elif ok and moved < 0:
				_open_bundle()
		"put":
			_refund(asked["hardware"] - mini(hardware, asked["hardware"]), asked["scrap"] - mini(scrap, asked["scrap"]))
		"mend", "brace", "ditch", "rank", "yard", "frame":
			if not ok:
				_refund(asked["hardware"], asked["scrap"])
		"build":
			if ok:
				_award_build()
			else:
				_refund(asked["hardware"], asked["scrap"])
		"branch":
			if not ok:
				_refund(asked["hardware"], asked["scrap"])
		"swap":
			if ok:
				var got := maxi(0, int(data["hardware"])) if ClanPass.number(data.get("hardware")) else 0
				if trade and got > 0:
					trade.add_hardware(got, "Trade Post", true)
			else:
				_refund(0, asked["scrap"])
	if not ok and data.get("why") is String and data["why"] != "":
		prompt.toast(String(data["why"]).left(60), BAD)


func _refund(hardware: int, scrap: int, why := "Refund") -> void:
	if trade == null:
		return
	if hardware > 0:
		trade.add_hardware(hardware, why)
	if scrap > 0:
		trade.add_scrap(scrap, why)


## Bring production up to now, including the hours nobody was here.
func _run_prod(_delta: float) -> void:
	var stood := stood_prod()
	var sky: Dictionary = Prod.sky_of(self, hour_now())
	var stalled := works("generator") and not shut_down and not Prod.can_run(stood, sky)
	var was_stall := _stall_told
	if Prod.now() - int(prod.get("at", 0)) >= 2 or stalled != was_stall:
		prod = stood
	_glow()
	if stalled:
		if not _stall_told:
			_stall_told = true
			_mark_bays()
			prompt.toast("The generator has stalled. Pour fuel, a propane bottle or a 20 lb tank", AMBER)
	elif _stall_told:
		_stall_told = false
		_mark_bays()
	if Engine.get_process_frames() % 900 == 0:
		prod = stood
		save_state()


func _offer_generator(base: Node3D, key: String, pressed: bool) -> void:
	var name_of := "Generator  Level %d" % base.tier_of("generator")
	if base.branch_of("generator") != "":
		name_of += "  ·  %s" % Catalog.branch_title("generator", base.branch_of("generator"))
	var row: Dictionary = base.stood_prod()
	var sky: Dictionary = Prod.sky_of(base, hour_now())
	var ready := Vector2i(int(rig_hardware), mini(int(rig_scrap), trade.scrap_fits() if trade else 0))
	var loot: bool = base == self and ready != Vector2i.ZERO
	var fuel_words := "%d of %d fuel" % [roundi(row["fuel"]), roundi(Prod.holds(maxi(base.tier_of("generator"), 1)))]
	if not base.works("generator"):
		prompt.say(name_of, BAD, "Broken")
		return
	if _can_pour():
		prompt.offer(key, _pour_words(), LootHud.GOLD, "%s. Hold to %s the generator" % [fuel_words, "start" if base.shut_down else "shut down"])
	elif base.shut_down:
		prompt.offer(key, "Hold to Start the Generator", LootHud.GOLD, "No power. Infected cannot hear it. %s" % fuel_words)
	elif not Prod.can_run(row, sky):
		prompt.offer(key, "Stalled", BAD, "Pour a fuel can, a propane bottle or a 20 lb tank. %s" % fuel_words)
	elif loot:
		prompt.offer(key, "Empty the Rig: %d Hardware and %d Scrap" % [ready.x, ready.y], LootHud.GOLD, "Hold to shut it down. Infected hear it running")
	else:
		prompt.offer(key, "Hold to Shut Down the Generator", LootHud.GOLD, "%s. Infected hear it running" % fuel_words)
	var done := _hold(pressed)
	if done == &"held" and base.works("generator"):
		base.toggle_power()
		Sounds.play("switch", _zone.to_global(base.bay_spot(base._bay_with("generator"))) + Vector3.UP)
	elif done == &"tap" and _can_pour():
		_pour_fuel(base)
	elif loot and done == &"tap":
		empty_rig()


func _can_pour() -> bool:
	if Gear.count(_world, "fuel_can") > 0:
		return true
	if _spare_propane() > 0:
		return true
	var tanks: Variant = _world.get("propane") if _world else null
	return is_instance_valid(tanks) and tanks.held_word() == 1


func _pour_words() -> String:
	var tanks: Variant = _world.get("propane") if _world else null
	if is_instance_valid(tanks) and tanks.held_word() == 1:
		return "Pour the 20 lb Tank"
	if Gear.count(_world, "fuel_can") > 0:
		return "Pour a Fuel Can"
	return "Pour a Propane Bottle"


func _spare_propane() -> int:
	return int(_player._ammo.get("flamethrower", {}).get("reserve", 0)) if _player else 0


func _pour_fuel(base: Node3D) -> void:
	var kind := ""
	var amount := 0.0
	var tanks: Variant = _world.get("propane") if _world else null
	if is_instance_valid(tanks) and tanks.held_word() == 1:
		kind = "tank"
		amount = Prod.TANK
	elif Gear.count(_world, "fuel_can") > 0:
		kind = "can"
		amount = Prod.CAN
	elif _spare_propane() > 0:
		kind = "bottle"
		amount = Prod.BOTTLE
	else:
		prompt.toast("Nothing to pour", AMBER)
		return
	if base != self:
		if kind == "can":
			Gear.spend(_world, "fuel_can")
		elif kind == "bottle":
			_player._ammo["flamethrower"]["reserve"] = _spare_propane() - 1
		ask(base.peer, "prod", {"prod": {"do": "pour", "kind": kind}}, 0, 0, "fuel_can" if kind == "can" else "propane" if kind == "bottle" else "tank" if kind == "tank" else "")
		return
	_apply_pour(kind, amount)


func _apply_pour(kind: String, amount: float) -> void:
	prod = stood_prod()
	var got := Prod.pour(prod, amount, maxi(tier_of("generator"), 1))
	if got <= 0.0:
		prompt.toast("The tank is full", AMBER)
		return
	if kind == "can":
		Gear.spend(_world, "fuel_can")
	elif kind == "bottle" and _spare_propane() > 0:
		_player._ammo["flamethrower"]["reserve"] = _spare_propane() - 1
	elif kind == "tank":
		var tanks: Variant = _world.get("propane")
		if is_instance_valid(tanks):
			tanks.empty_held()
	save_state()
	prompt.toast("Poured %.0f fuel into the generator" % got, GOOD)


func _offer_perk(base: Node3D, kind: String, key: String, pressed: bool) -> void:
	if not base.can_build():
		prompt.offer("", "")
		return
	var row: Dictionary = base.stood_prod()
	match kind:
		"board":
			prompt.offer(key, "Read Base Status", LootHud.GOLD, Perks.line(base.perks()))
			if pressed:
				status_ui.open(base)
				prompt.offer("", "")
		"wood":
			prompt.offer(key, "Take Wood", LootHud.GOLD, "%d on the pile" % floori(row["wood"]))
			if pressed:
				_prod_act(base, "wood")
		"bench":
			prompt.offer(key, "Workbench", LootHud.GOLD, "%d parts ready, %d scrap. Hold to put scrap on it" % [floori(row["parts"]), floori(row["scrap"])])
			match _hold(pressed):
				&"tap":
					_prod_act(base, "parts")
				&"held":
					_prod_act(base, "scrap")
		"pumps":
			prompt.say("Fuel Drum", LootHud.GOLD, "The filling station pumps feed this. Pour from the generator")
		"solar":
			prompt.say("Solar Panels", LootHud.GOLD, "They run the generator in daylight")
		"dock":
			prompt.say("Fishing Dock", LootHud.GOLD, "Stand here and cast into the water")
		_:
			prompt.offer("", "")
	if kind == "gunsmith":
		pass


func _prod_act(base: Node3D, what: String) -> void:
	if base != self:
		var scrap := 0
		if what == "scrap" and trade:
			scrap = mini(12, int(trade.scrap))
			if scrap <= 0:
				prompt.toast("Need scrap for the bench", BAD)
				return
			trade.pay(0, scrap)
		ask(base.peer, "prod", {"prod": {"do": what, "scrap": scrap, "paid": true}}, 0, scrap)
		return
	var done := _act_prod({"do": what, "scrap": 12})
	if done.get("ok") == true:
		_take_prod(done)
		save_state()
	elif String(done.get("why", "")) != "":
		prompt.toast(String(done["why"]), BAD)


func _act_prod(data: Dictionary) -> Dictionary:
	prod = stood_prod()
	var what := String(data.get("do", ""))
	match what:
		"pour":
			var kind := String(data.get("kind", "can"))
			var amount := Prod.TANK if kind == "tank" else Prod.BOTTLE if kind == "bottle" else Prod.CAN
			var got := Prod.pour(prod, amount, maxi(tier_of("generator"), 1))
			return {"ok": got > 0.0, "why": "" if got > 0.0 else "The tank is full", "got": roundi(got)}
		"wood":
			var n := Prod.take_wood(prod)
			return {"ok": n > 0, "why": "" if n > 0 else "The pile is empty", "got": n, "wood": n}
		"parts":
			var n := Prod.take_parts(prod)
			return {"ok": n > 0, "why": "" if n > 0 else "Nothing on the bench yet", "got": n, "hardware": n}
		"scrap":
			var want := clampf(float(data.get("scrap", 12)), 0.0, 40.0)
			if data.get("paid") != true and trade:
				want = minf(want, float(trade.scrap))
			var put := Prod.feed_scrap(prod, want)
			if put > 0.0 and trade and data.get("paid") != true:
				trade.pay(0, roundi(put))
			return {"ok": put > 0.0, "why": "" if put > 0.0 else "Need scrap, or the bench is full", "got": roundi(put), "scrap": roundi(put)}
	return {"ok": false, "why": ""}


func _take_prod(data: Dictionary) -> void:
	var wood := int(data.get("wood", 0))
	var hardware := int(data.get("hardware", 0))
	if wood > 0:
		prompt.toast("Took %d wood, split for scrap" % wood, GOOD)
		if trade:
			trade.add_scrap(wood * 2, "Wood")
	if hardware > 0 and trade:
		trade.add_hardware(hardware, "Workbench")
		prompt.toast("Took %d hardware from the bench" % hardware, GOOD)
	elif int(data.get("got", 0)) > 0 and wood <= 0 and hardware <= 0:
		prompt.toast("Poured %d fuel into the generator" % int(data["got"]), GOOD)


func _title() -> String:
	return _world._local_title() if _world and _world.has_method("_local_title") and _world._local_title() != "You" else ClanPass.clean_name(Account.player_name)


func _send(words: Dictionary) -> void:
	words.merge({"t": "ow_base", "op": "ow_base"})
	Net.send(words)


func _send_to(peer: int, words: Dictionary) -> void:
	words.merge({"t": "ow_base", "op": "ow_base", "to": peer})
	Net.send_to(peer, words)
