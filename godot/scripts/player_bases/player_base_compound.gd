extends Node3D
## A compound as it stands in the world: a Base Core, stations in the bays round it, buildings in
## the corners, walls and a gate. player_bases_manager.gd is the one this player owns, guest_base.gd one that somebody else
## in the same world does, and server_base.gd what the dedicated server keeps of either.

const Household := preload("res://scripts/survivors/household.gd")
const Aim := preload("res://scripts/aim_use.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Tiers := preload("res://scripts/player_bases/base_tiers.gd")
const Farm := preload("res://scripts/player_bases/player_base_farm.gd")
const Talents := preload("res://scripts/player_bases/base_talents.gd")
const Larder := preload("res://scripts/player_bases/base_larder.gd")
const Look := preload("res://scripts/player_bases/player_base_mesh.gd")
const Rooms := preload("res://scripts/player_bases/player_base_rooms.gd")
const Ground := preload("res://scripts/player_bases/player_base_ground.gd")
const FX := preload("res://scripts/combat_fx.gd")
const Pool := preload("res://scripts/combat_vfx_pool.gd")
const Tag := preload("res://scripts/hud/world_tag.gd")
const Sounds := preload("res://scripts/siege_tactics/siege_parts.gd")
const Works := preload("res://scripts/player_bases/base_works.gd")
const Perks := preload("res://scripts/player_bases/base_perks.gd")
const Prod := preload("res://scripts/player_bases/base_production.gd")
const PerkLook := preload("res://scripts/player_bases/base_perk_look.gd")
const Blaze := preload("res://scripts/player_bases/base_blaze.gd")
const WallGun := preload("res://scripts/player_bases/wall_gun.gd")
const Yard := preload("res://scripts/player_bases/base_yard.gd")
const YardLook := preload("res://scripts/player_bases/base_yard_look.gd")
const Frame := preload("res://scripts/player_bases/base_frame.gd")
const FrameLook := preload("res://scripts/player_bases/base_frame_look.gd")
const Trophy := preload("res://scripts/player_bases/base_trophy.gd")
const Ladder := preload("res://scripts/world_gen/climbable_ladder.gd")
const Flash := preload("res://scripts/muzzle_flash.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

const DRAWN_NEAR := 190.0
const LIGHTS_NEAR := 90.0
const LAMP_TRIED_FROM := 40.0
const GATE_SLIDE := 0.7  # Seconds.
const FOE_FOR := 45.0  # Seconds after the last blow that a raid is over, as raid_desk.gd counts it.
const AIM_EVERY := 0.2
const AIM_TURN := 4.0  # Radians a second.
const SHOT_EVERY := 0.2  # As often as player_bases_manager.gd lets a turret hit.
const ON_TARGET := 0.35  # Radians off that a turret still shoots at.
const BEAM_REACH := 48.0
const DOOR_NEAR := 1.7  # Metres from a door at which it opens.
const FRIDGE_WIDE := -1.75
const DOOR_WIDE := 1.75  # Radians.
const DOOR_TIME := 0.35
const RISE := 0.55  # Seconds that a new building takes to come up.
const STEP_UP := 0.24  # A door higher than this over the ground gets a slope.
const HEARD := 70.0  # Metres.
const FUMES := 0.35  # Seconds between two puffs from something broken.
const STEP_OUT := 1.2  # From the middle of the wall to where somebody is put who was inside.
const TEND_EVERY := 0.6  # Seconds between two looks at whether something has grown.
const UNDER_WHEELS := 5.5  # Metres from the middle of the garage in which a vehicle stands on its floor.
const WALLED_UP := 8.0  # Metres over or under the core. Somebody in a tunnel below is not inside.

var owner_id := "local"
var clan_tag := ""
var shared := false
var banner := false
var trim_i := 0
var accent_i := 0
var gate_locked := true
var shut_down := false  # The generator, by somebody's own hand: no power, and nothing to hear.
var unlit := false  # The lamps, by somebody's own hand, while the generator may well run.
var stove_on := false  # Somebody has cooked not long ago, and it can still be smelled.
var stir := -1.0  # How far word of this base has spread, in metres, see base_pull.gd. -1 if nobody says.
var walls_tier := 0
var rank := Tiers.CAMP  # Camp to Fortress. See base_tiers.gd.
var raid_held := false  # A raid at this rank was held, so the next rank can be raised.
var nights_held := 0  # Nights that this base came through.
var fitted: Dictionary = {}  # What of Catalog.WORKS it has -> its tier.
var flood := -1  # The side that the floodlight shines on, or -1.
var ditch := Works.READY  # The side of the trench that burns, or READY or SOAKING.
var gate_side := 0  # Which side the gate stands on. 0 is the old front.
var wall_shape := 0  # 0 square, 1 chamfered corners, 2 gatehouse.
var yard: Array = []  # Player-placed defenses, lights, signs and furniture.
var frame: Array = []  # Snap-grid rooms. Empty keeps the old ring as it was.
var paint_i := 0
var yard_flag := false
var sign_text := ""
var trophies: Array = []
var stash_hardware := 0
var stash_scrap := 0
## The food in the pantry and in the fridge, see base_larder.gd.
var larder := {}
var last_error := ""
## How worn the parts of it are, in percent: Catalog.is_part -> 1 to 100. What is not in here is as new.
var wear: Dictionary = {}
## What infected have done to it that nobody has told its owner yet, on the game that runs them.
var bites: Dictionary = {}
## What lies in front of the broken vault for anybody to take: hardware and scrap.
var loose := Vector2i.ZERO
var embattled := false  # Infected are at it right now.
var solids_only := false  # Nobody looks at it: the server.
var trade: Node
## Those the owner has let into the clan: ClanPass uid -> name.
var crew: Dictionary = {}
var owner_uid := ""  # ClanPass.
## What the skill paths of the owner and the crew bring, and what is on the supply shelf. See base_talents.gd.
var paths: Dictionary = {"who": {}, "shelf": 0}
## The survivors who live here, in the order they came: [who, when, how well fed, health], see household.gd.
var folk: Array = []

var _zone: Node3D
var _player: CharacterBody3D
var _planted := false
var _at := Vector3.ZERO
var _yaw := 0.0
var _bays: Dictionary = {}  # "0" -> {kind, tier, branch}
var _farm: Dictionary = {}  # "12" -> what grows there, see player_base_farm.gd
var prod: Dictionary = {}  # Fuel, wood, parts and scrap on the bench, see base_production.gd
var _perks: Dictionary = {}
var _perks_at := Vector3.INF
var _tend_wait := 0.0
var _sky := {}
var _sky_at := Vector3.INF
var _root: Node3D
var _core: Node3D
var _ground: Ground
var _ground_for := []
var _surveyed := false
var _shade_for := ""
var _shades: Array[ArrayMesh] = []  # The shade and the glow of all that stands still, in one piece each.
var _live: Array[int] = []
var _tops := PackedFloat32Array()  # How high each pad stands, from the core's own place.
var _gate_y := 0.0
var _gate_stood := []  # [place, whether it was locked] when it was last drawn
var _guns: Array[Gun] = []
var _beams: Array[Node3D] = []
var _blazes := -1  # The side whose fire is shown.
var _aim_wait := 0.0
var _aims: Dictionary[int, float] = {}  # bay -> where its gun or its light last looked
var _guns_up: Dictionary[int, WallGun] = {}  # The section it stands at -> the gun there
var _ladders: Dictionary[String, Node3D] = {}  # What it is and where -> the ladder there
var _stood_as: Dictionary = {}  # bay -> its kind and tier as last raised, for what is new to come up
var _stood_at := Vector3.INF
var _lit: Array[Node3D] = []
var _glowing := true
var _battery: Array[Node3D] = []  # What shines without the generator.
var _doors: Dictionary[Node3D, float] = {}  # Of the home and the bunkhouse -> how far it is open.
var _home_lamp: OmniLight3D
var _home: Node3D
var _fridge_door: Node3D
var fridge_open := false  # Only for whoever stands at it, nobody is told.
var _foe: Node3D  # Who raids the place.
var _foe_for := 0.0
var _lit_up := {}  # What each searchlight follows, by bay.
var _lamps: Array[OmniLight3D] = []  # In the workshops, only in the dark.
var _alarm_on := false
var _lamp_tried := false
var _alarm_clock := 0.0
var _shown_wear: Dictionary = {}  # Part -> 1 or 2, as it was last drawn.
var _marks: Dictionary[int, Mark] = {}  # bay -> what infected go for there
var _signs: Array[Node3D] = []
var _fume_wait := 0.0


func priced_hardware(kind: String, tier: int) -> int:
	return SkillTrees.station_cost(Catalog.cost_hardware(kind, tier))


func priced_scrap(kind: String, tier: int) -> int:
	return SkillTrees.station_cost(Catalog.cost_scrap(kind, tier))


func priced_hardware_respec(tier: int) -> int:
	return SkillTrees.station_cost(Catalog.respec_hardware(tier))


func priced_scrap_respec(tier: int) -> int:
	return SkillTrees.station_cost(Catalog.respec_scrap(tier))


func bay_of(i: int) -> Dictionary:
	return _bays.get(str(i), {})


## A slot this rank has opened, or one that already holds a station from an older save.
func slot_open(i: int) -> bool:
	return Tiers.bay_open(rank, i) or not bay_of(i).is_empty()


func _open_bays() -> Array:
	var found: Array = []
	for i in Catalog.BAYS:
		if slot_open(i):
			found.append(i)
	return found


func tier_of(kind: String) -> int:
	if kind == "walls":
		return walls_tier
	if Catalog.WORKS.has(kind):
		return int(fitted.get(kind, 0))
	var best := 0
	for key: String in _bays:
		var row: Dictionary = _bays[key]
		if String(row.get("kind", "")) == kind:
			best = maxi(best, int(row.get("tier", 0)))
	return best


## How many of a kind stand here.
func count_of(kind: String) -> int:
	return _bays.values().filter(func(row: Dictionary) -> bool: return String(row.get("kind", "")) == kind).size()


## The turrets that run: as many as the generator has tiers, from the first bay on.
func live_turrets() -> Array[int]:
	var found: Array[int] = []
	if not powered():
		return found
	for i in Catalog.RING:
		if found.size() < tier_of("generator") and String(bay_of(i).get("kind", "")) == "turret" and stage_of("b%d" % i) < 2:
			found.append(i)
	return found


func snap_bay_for(kind: String) -> int:
	if kind == "walls":
		return -1
	if count_of(kind) >= Catalog.most_of(kind):
		for i in Catalog.BAYS:
			if String(bay_of(i).get("kind", "")) == kind:
				return i
	for i: int in Catalog.order_for(kind):
		if bay_of(i).is_empty() and slot_open(i) and Catalog.fits(kind, i) and not Catalog.hindered(kind, i, _bays):
			return i
	return -1


## Take over what somebody's game says of their base. `told` has been through SharedBaseRules.clean.
func read_row(told: Dictionary) -> void:
	owner_id = told["owner"]
	clan_tag = told["clan"]
	shared = told["shared"]
	banner = told["banner"]
	trim_i = told["trim"]
	accent_i = told["accent"]
	gate_locked = told["gate_locked"]
	shut_down = told["shut_down"]
	unlit = told["unlit"]
	stove_on = told["stove"]
	stir = told["stir"]
	walls_tier = told["walls"]
	rank = Tiers.from_save(told.get("rank"), Tiers.inferred(told.get("bays", {}), int(told["walls"])))
	raid_held = told.get("raid_held") == true
	nights_held = told["held"]
	fitted = told["works"]
	flood = told["flood"]
	ditch = told["ditch"]
	gate_side = int(told.get("gate_side", 0))
	wall_shape = int(told.get("wall_shape", 0))
	yard = told.get("yard", [])
	frame = told.get("frame", [])
	paint_i = int(told.get("paint", 0))
	yard_flag = told.get("yard_flag") == true
	sign_text = String(told.get("sign", ""))
	trophies = told.get("trophies", [])
	stash_hardware = told["stash_hardware"]
	stash_scrap = told["stash_scrap"]
	larder = told["larder"]
	crew = told["crew"]
	owner_uid = told["uid"]
	paths = told["paths"]
	folk = told["folk"]
	wear = told["wear"]
	loose = Vector2i(told["loose"][0], told["loose"][1])
	_at = WorldNet.vec3(told["at"])
	_yaw = told["yaw"]
	_bays = told["bays"]
	_farm = told["farm"]
	prod = Prod.clean(told.get("prod"), _bays)
	_perks_at = Vector3.INF
	_surveyed = false


## How many survivors have somewhere to sleep.
func beds() -> int:
	return 1 + int(Catalog.tier_stat("bunkhouse", "beds", tier_of("bunkhouse"))) + Frame.beds_of(frame)


func core_at() -> Vector3:
	return _at


func bunk_spot() -> Vector3:
	return Catalog.bunk_stand(_at, _yaw, _bays)


## How high the edge of a section of the wall is, in world metres.
func wall_top(section: int) -> float:
	_survey()
	var turn := section / 7 * PI * 0.5
	return _at.y + _ground.span(Catalog.section_offset(section), Vector2(Look.PANEL * 0.5, Look.wall_thickness(walls_tier) * 0.5), turn).y + Look.wall_height(walls_tier)


## How high the planks of the walkway are behind a section, in world metres. INF if there are none.
func deck_top(section: int) -> float:
	if tier_of("walk") <= 0 or walls_tier <= 0 or not Works.has_deck(section, gate_side) or stage_of("w%d" % section) == 2:
		return INF
	_survey()
	return _at.y + Works.deck_at(_ground, walls_tier, section / 7, Catalog.section_offset(section % 7).x)


## Which section of the wall is the gate.
func gate_at() -> int:
	return clampi(gate_side, 0, 3) * 7 + Catalog.GATE


## The side that draws infected with its light, or -1.
func lit_side() -> int:
	if lamps_on():
		for row: Dictionary in yard:
			if String(row.get("kind", "")) == "flood" and row.get("on") != false and int(row.get("worn", 0)) < 100:
				var slot := int(row["slot"])
				return slot / 6 if slot < Yard.PERIMETER else 0
	return flood if tier_of("floods") > 0 and lamps_on() else -1


## The side of the trench that burns, or -1. Nobody is there to put it out while its owner is away.
func burning_side() -> int:
	return ditch if tier_of("trench") > 0 and not is_absent() else -1


## Whether a place is inside the walls, if there are any.
func walls_in(spot: Vector3) -> bool:
	if not _planted or walls_tier <= 0 or absf(spot.y - _at.y) > WALLED_UP:
		return false
	var off := (spot - _at).rotated(Vector3.UP, -_yaw)
	return maxf(absf(off.x), absf(off.z)) < Catalog.COMPOUND + 0.4


## Whether a place is this base, walls or no walls, with a step to spare round it.
func at_home(spot: Vector3) -> bool:
	if not _planted or absf(spot.y - _at.y) > WALLED_UP:
		return false
	var off := (spot - _at).rotated(Vector3.UP, -_yaw)
	return maxf(absf(off.x), absf(off.z)) < Catalog.COMPOUND + 1.5


## On the ground `gap` metres outside the wall that is nearest to a place inside.
func just_outside(spot: Vector3, gap: float) -> Vector3:
	var off := (spot - _at).rotated(Vector3.UP, -_yaw)
	if absf(off.x) > absf(off.z):
		off.x = signf(off.x) * (Catalog.COMPOUND + gap)
	else:
		off.z = (1.0 if off.z >= 0.0 else -1.0) * (Catalog.COMPOUND + gap)
	var out := _at + off.rotated(Vector3.UP, _yaw)
	out.y = Places.height_at(out.x, out.z)
	return out


## Walls that come up must not shut in whoever roamed there until then.
func clear_out(zombies: Array) -> void:
	for zombie: Variant in zombies:
		if not is_instance_valid(zombie) or zombie.dead:
			continue
		var spot := _zone.to_local(zombie.global_position)
		if walls_in(spot):
			zombie.global_position = _zone.to_global(just_outside(spot, STEP_OUT)) + Vector3.UP * 0.05
			zombie.reset_physics_interpolation()


## The middle of a bay's pad, on top of it.
func bay_spot(i: int) -> Vector3:
	_survey()
	var moved := Frame.bay_spot(frame, i)
	if moved.is_finite():
		var at := _at + moved.rotated(Vector3.UP, _yaw)
		at.y = Places.height_at(at.x, at.z) + moved.y
		return at
	return _at + (Catalog.bay_offset(i) + Vector3.UP * _tops[i]).rotated(Vector3.UP, _yaw)


## Measure the land that the compound stands on. It never changes, so once for every place.
func _survey() -> void:
	if _surveyed and _ground_for[0] == _at and _ground_for[1] == _yaw:
		return
	_surveyed = true
	var kinds: Array[String] = []
	for i in Catalog.BAYS:
		kinds.append(String(bay_of(i).get("kind", "")))
	if _ground_for == [_at, _yaw, kinds]:
		return
	if _ground == null or _ground_for.slice(0, 2) != [_at, _yaw]:
		_ground = Ground.new(Places.field(), _at, _yaw)
	_ground_for = [_at, _yaw, kinds]
	_tops.resize(Catalog.BAYS)
	for i in Catalog.BAYS:
		var span := _ground.span(Catalog.bay_offset(i), Catalog.pad_half(kinds[i], i), Catalog.bay_turn(i))
		# The stakes of an empty corner stand in the middle of a slope, a floor on the top of it.
		var middle := Catalog.bay_offset(i)
		_tops[i] = span.y + Look.PAD_UP if i < Catalog.RING or kinds[i] != "" else maxf((span.x + span.y) * 0.5, _ground.height(middle.x, middle.z))
	_gate_y = _ground.height(0.0, Catalog.COMPOUND)


func _bay_with(kind: String) -> int:
	for i in Catalog.BAYS:
		if String(bay_of(i).get("kind", "")) == kind:
			return i
	return -1


func _raise() -> void:
	_clear_view()
	_surveyed = false
	Look.solids_only = solids_only
	if not _planted or _zone == null:
		_keep_bare(0.0)
		_stood_as = {}
		_stood_at = Vector3.INF
		_hang_ladders()
		_hang_guns()
		return
	_survey()
	_keep_bare(Catalog.COMPOUND)
	_root = Node3D.new()
	_root.name = "Compound"
	_root.position = _at
	_root.rotation.y = _yaw
	add_child(_root)
	var trim: Color = Catalog.TRIM[trim_i]
	var accent: Color = Catalog.ACCENT[accent_i]
	if not solids_only:
		_root.add_child(Look.raise_yard(_ground))
	_core = Look.raise_core(trim, accent)
	_core.position.y = _ground.span(Vector3.ZERO, Vector2(0.8, 0.8)).y
	_root.add_child(_core)
	_root.add_child(Look.raise_rank(rank, trim, accent))
	_root.add_child(Look.raise_pads(_tops, _bay_with("garage"), trim, _lots(), _open_bays()))
	for i in Catalog.BAYS:
		var held := bay_of(i)
		if held.is_empty():
			continue
		var station := Look.raise_station(String(held["kind"]), int(held["tier"]), trim, accent, self, "b%d" % i, String(held.get("branch", "")))
		var moved := Frame.bay_spot(frame, i)
		if moved.is_finite():
			station.position = moved + Vector3.UP * _ground.height(moved.x, moved.z)
			station.rotation.y = 0.0
		else:
			station.position = Catalog.bay_offset(i) + Vector3.UP * _tops[i]
			station.rotation.y = Catalog.bay_turn(i)
		station.set_meta("kind", String(held["kind"]))
		station.set_meta("bay", i)
		_root.add_child(station)
		_fit_out(i, held, station)
		_add_ramp(i, held, station)
	_shown_wear = _worn_parts()
	_hang_ladders()
	_hang_guns()
	_raise_walls()
	if walls_tier > 0 and wall_shape > 0:
		_root.add_child(YardLook.raise_shape(_ground, wall_shape, gate_side, trim, self))
	if not yard.is_empty():
		_root.add_child(YardLook.raise_all(_ground, yard, trim, accent, Yard.PAINT[clampi(paint_i, 0, Yard.PAINT.size() - 1)], self, lamps_on()))
	if not frame.is_empty():
		_root.add_child(FrameLook.raise_all(_ground, frame, self, lamps_on()))
	if yard_flag and not solids_only:
		var cloth := YardLook.raise_one("flag", trim, accent, Yard.PAINT[clampi(paint_i, 0, Yard.PAINT.size() - 1)], self, "", 0, true, "")
		cloth.position = Vector3(3.2, _ground.height(3.2, -3.2), -3.2)
		_root.add_child(cloth)
	if sign_text != "" and not solids_only:
		var board := YardLook.raise_one("sign", trim, accent, Yard.PAINT[clampi(paint_i, 0, Yard.PAINT.size() - 1)], self, "", 0, true, sign_text)
		board.position = Vector3(0.0, _ground.height(0.0, 4.2), 4.2)
		_root.add_child(board)
	var wall := Trophy.raise(trim, accent, trophies)
	var home := Catalog.home_of(_bays)
	if home >= 0:
		wall.position = Catalog.bay_offset(home) + Vector3(0.0, _tops[home], -1.85).rotated(Vector3.UP, Catalog.bay_turn(home))
		wall.rotation.y = Catalog.bay_turn(home)
	else:
		wall.position = Vector3(-2.6, _ground.height(-2.6, 2.4), 2.4)
	_root.add_child(wall)
	if tier_of("wire") > 0:
		_root.add_child(Look.raise_wire(_ground, tier_of("wire"), gate_side))
	if tier_of("siren") > 0:
		var mast := Look.raise_siren(trim)
		mast.position = Catalog.MAST + Vector3.UP * _ground.height(Catalog.MAST.x, Catalog.MAST.z)
		_root.add_child(mast)
	if tier_of("floods") > 0:
		_root.add_child(Works.raise_floods(_ground, trim))
	if tier_of("trench") > 0:
		_root.add_child(Works.raise_ditch(_ground, trim, gate_side))
	_mark_bays()
	if banner and not solids_only:
		var flag := Look.raise_banner(trim, accent, clan_tag)
		flag.position = Vector3(-3.2, _ground.height(-3.2, -3.2), -3.2)
		flag.rotation.y = PI * 0.25
		_root.add_child(flag)
	if Catalog.home_of(_bays) < 0:
		var bunk := Look.raise_bunk(trim)
		bunk.position = Catalog.BUNK + Vector3.UP * _ground.span(Catalog.BUNK, Vector2(1.0, 0.5)).y
		_root.add_child(bunk)
	for path in Talents.PATHS:
		var rank := talent(path)
		if rank > 0:
			var spot: Array = Talents.SPOTS[path]
			var piece := Look.raise_talent(path, rank, trim)
			piece.position = spot[0] + Vector3.UP * _ground.span(spot[0], Talents.HALF[path], spot[1]).y
			piece.rotation.y = spot[1]
			piece.set_meta(&"talent", path)
			_root.add_child(piece)
	_show_shelf()
	_show_larder()
	PerkLook.raise_all(self)
	_lit.clear()
	_battery.clear()
	for vis: Node3D in _root.find_children("*", "GeometryInstance3D", true, false):
		# The core runs on its own battery, and so does the lock of the gate.
		if vis.has_meta(&"lit"):
			(_battery if _core.is_ancestor_of(vis) or vis.get_parent().name == &"Gate" else _lit).append(vis)
	_glowing = true
	if _note_new():
		# What comes up out of the ground has to be up before its shade is joined to the rest.
		_root.create_tween().tween_callback(_join).set_delay(RISE)
	else:
		_join()
	_glow()


## 0 to 3: how far the best of a skill path has come among those who live here.
func talent(path: String) -> int:
	return Talents.rank_of(paths, path, owner_uid, shared)


func wall_scale() -> float:
	return Talents.WALLS[talent("fighter")]


func turret_scale() -> float:
	return Talents.TURRETS[talent("gunsmith")]


func mend_scale() -> float:
	return Talents.MENDING[talent("gunsmith")]


func shelf_room() -> int:
	return Talents.SHELF[talent("scavenger")]


## The bundles that can be had from the shelf.
func on_shelf() -> int:
	return mini(int(paths.get("shelf", 0)), shelf_room())


func _show_larder() -> void:
	if solids_only or not is_instance_valid(_home):
		return
	var tier := tier_of("home")
	Look.fill_larder(_home, Larder.level(larder, tier, Larder.PANTRY), Larder.level(larder, tier, Larder.FRIDGE))


func _show_shelf() -> void:
	if solids_only or not is_instance_valid(_root):
		return
	var shelf := _root.get_node_or_null(^"SupplyShelf") as Node3D
	if shelf == null:
		return
	var goods := shelf.get_node_or_null(^"Goods") as MultiMeshInstance3D
	if goods == null:
		goods = MultiMeshInstance3D.new()
		goods.name = "Goods"
		goods.multimesh = MultiMesh.new()
		goods.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		goods.multimesh.mesh = Talents.Goods.mesh_of("bundle")
		goods.multimesh.instance_count = Talents.SHELF[-1]
		for i in Talents.SHELF[-1]:
			goods.multimesh.set_instance_transform(i, Talents.bundle_spot(i))
		goods.material_override = Talents.Goods.paint()
		goods.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		goods.visibility_range_end = 60.0
		shelf.add_child(goods)
	goods.multimesh.visible_instance_count = on_shelf()
	goods.visible = on_shelf() > 0


## One mesh for the shade of everything that stands still, and one for all that glows, so that the
## base takes a few draws less for each of them. What turns or opens keeps its own.
func _join() -> void:
	if solids_only:
		return
	var solid: Array[MeshInstance3D] = []
	var bright: Array[MeshInstance3D] = []
	var what := []
	for piece: Node in _root.get_children():
		for vis: Node in piece.get_children():
			if vis is not MeshInstance3D or vis.mesh == null or not vis.mesh.has_meta(&"raw"):
				continue
			if vis.has_meta(&"lit"):
				if not _lit.has(vis):
					continue
				bright.append(vis)
			elif vis.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
				solid.append(vis)
			else:
				continue
			what.append([vis.mesh.get_instance_id(), piece.position, piece.rotation.y])
	if solid.is_empty():
		return
	if _shade_for != str(what):
		_shade_for = str(what)
		_shades = [Look.joined(_root, solid), Look.joined(_root, bright)]
	var shade := MeshInstance3D.new()
	shade.name = "Shade"
	shade.mesh = _shades[0]
	shade.material_override = solid[0].material_override
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_root.add_child(shade)
	for vis in solid:
		vis.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if bright.is_empty():
		return
	var glow := MeshInstance3D.new()
	glow.name = "Glow"
	glow.mesh = _shades[1]
	glow.material_override = bright[0].material_override
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.visible = bright[0].visible
	_root.add_child(glow)
	for vis in bright:
		vis.hide()
		_lit.erase(vis)
	_lit.append(glow)


## What stands in each corner and on each plot, "" for nothing yet and "-" for where nothing can.
func _lots() -> Array[String]:
	var found: Array[String] = []
	for i in range(Catalog.RING, Catalog.BAYS):
		found.append("-" if bay_of(i).is_empty() and (Catalog.hindered("", i, _bays) or not slot_open(i)) else String(bay_of(i).get("kind", "")))
	return found


## What moves or shines in a station that was just raised.
func _fit_out(i: int, held: Dictionary, station: Node3D) -> void:
	match String(held["kind"]):
		"turret":
			var gun := Gun.new()
			gun.bay = i
			gun.head = station.get_node(^"Head")
			gun.tier = int(held["tier"])
			gun.head.rotation.y = _aims.get(i, Catalog.bay_turn(i) + PI) - station.rotation.y
			_guns.append(gun)
			if not solids_only:
				gun.flash = Flash.new()
				gun.head.add_child(gun.flash)
		"tower":
			var beam := station.get_node_or_null(^"Beam") as Node3D
			if beam and not solids_only:
				var light := SpotLight3D.new()
				light.name = "Light"
				light.position = Vector3(0, 0.18, 0.3)
				light.rotation.y = PI
				light.spot_range = BEAM_REACH
				light.spot_angle = 17.0
				light.spot_attenuation = 0.7
				light.light_energy = 7.0
				light.light_color = Color("FFF1D0")
				light.shadow_enabled = false
				beam.add_child(light)
				beam.rotation.y = _aims.get(i, _look_out(i)) - station.rotation.y
				beam.rotation.x = 0.28
				_beams.append(beam)
		"garden", "greenhouse", "water":
			if not solids_only:
				_show_growth(station, i, held)
				if String(held["kind"]) == "water" and keeps_farm():
					var bowl := Bowl.new()
					bowl.base = self
					bowl.bay = i
					bowl.name = "Bowl"
					bowl.position = Farm.uses("water", 1)["bowl"].get_center()
					bowl.add_to_group(&"dog_bowls")
					station.add_child(bowl)
		"home":
			_hang_door(station)
			_home = station
			_fridge_door = station.get_node_or_null(^"FridgeDoor")
			if not solids_only:
				_home_lamp = OmniLight3D.new()
				_home_lamp.light_color = Color("FFE2B8")
				_home_lamp.light_energy = 1.5
				_home_lamp.omni_range = 5.0
				_home_lamp.shadow_enabled = false
				_home_lamp.position = Vector3(0.2, 2.3, 0.1)
				station.add_child(_home_lamp)
		"bunkhouse":
			_hang_door(station)
			if not solids_only:
				var lamp := OmniLight3D.new()
				lamp.light_color = Color("FFD9A0")
				lamp.light_energy = 1.1
				lamp.omni_range = 4.6
				lamp.shadow_enabled = false
				lamp.position = Vector3(0.2, 2.2, 0.4)
				lamp.visible = false
				station.add_child(lamp)
				_lamps.append(lamp)
		var kind when Rooms.has_shop(kind) and int(held["tier"]) > 1 and not solids_only:
			var lamp := OmniLight3D.new()
			lamp.light_color = Color("FFE8C4")
			lamp.light_energy = 1.3
			lamp.omni_range = 5.5
			lamp.shadow_enabled = false
			lamp.position = Vector3(0, 2.4, 0.9)
			lamp.visible = false
			station.add_child(lamp)
			_lamps.append(lamp)


# What grows

## Whether this game decides about it.
func keeps_farm() -> bool:
	return false


## How the beds or the barrels in a bay stand at this moment.
func growth(i: int) -> Dictionary:
	return Farm.stand(_farm.get(str(i), {}), bay_of(i), Farm.now(), farm_sky())


## What the season goes by at this base. The land only has to be asked again when the base moves.
func farm_sky() -> Dictionary:
	if _sky_at != _at or _sky.is_empty():
		_sky_at = _at
		_sky = Climate.place(_at.x, _at.z)
	return {} if _sky.is_empty() else _sky.merged({"warm": powered()})


func water_left() -> int:
	return floori(Farm.water_in(_farm, _bays, Farm.now()) + 0.001)


## Draw a new stage of whatever has grown, dried or been picked.
func _tend(delta: float) -> void:
	_tend_wait -= delta
	if _tend_wait > 0.0 or _root == null or not _root.visible:
		return
	_tend_wait = TEND_EVERY
	for station: Node in _root.get_children():
		if station.has_meta(&"growth"):
			var i := int(station.get_meta("bay"))
			_show_growth(station, i, bay_of(i))


func _show_growth(station: Node3D, i: int, held: Dictionary) -> void:
	var row := growth(i)
	if String(held["kind"]) != "water":
		# Two that only matter for how it looks: the cloth is rolled up in mild weather.
		var sky := farm_sky()
		var air := Climate.day_mean(sky["land"], sky["tall"]) if sky else 14.0
		row["cloth"] = Farm.covers(row["cover"], row["at"]) and (air < Farm.CLOTH_COLD or air > Farm.CLOTH_HOT)
		row["warm"] = String(held["kind"]) == "greenhouse" and not sky.is_empty() and sky["warm"] and air + Farm.GLASS < Farm.HEATED
	var key := Look.growth_key(String(held["kind"]), int(held["tier"]), row)
	if station.get_meta(&"growth", "") == key:
		return
	station.set_meta(&"growth", key)
	var old := station.get_node_or_null(^"Growth")
	if old:
		station.remove_child(old)
		old.queue_free()
	station.add_child(Look.raise_growth(String(held["kind"]), int(held["tier"]), row))


## The bowls beside the barrels. Dogs find them by their group, and what they take is gone.
class Bowl:
	extends Node3D

	var base: Node3D
	var bay := -1

	func holds(what: StringName) -> float:
		if base.stage_of("b%d" % bay) == 2:
			return 0.0
		var row: Dictionary = base.growth(bay)
		return float(row["food"]) if what == &"food" else float(row["water"]) * Farm.Food.DRINK

	func take(what: StringName, amount: float) -> float:
		var row: Dictionary = base.growth(bay)
		var given := clampf(amount, 0.0, holds(what))
		if what == &"food":
			row["food"] -= given
		else:
			row["water"] -= given / Farm.Food.DRINK
		base._farm[str(bay)] = row
		return given


## Away from the core, the way a lookout looks.
func _look_out(i: int) -> float:
	var off := Catalog.bay_offset(i)
	return atan2(off.x, off.z)


## Whatever is walked into has a way up to its door.
func _add_ramp(i: int, held: Dictionary, station: Node3D) -> void:
	var kind := String(held["kind"])
	var home := kind in ["home", "bunkhouse"]
	var glass := kind == "greenhouse"
	if not home and not glass and (not Rooms.has_shop(kind) or kind == "garage"):
		return
	var from := Vector3(Rooms.DOOR.x, 0.0, Rooms.HALF + 1.0) if home else Vector3(0, 0, Farm.HALF if glass else Look.PAD * 0.5)
	var drop := 0.0
	# As far out as it reaches it has to be down on the ground.
	for k in 4:
		var foot := Catalog.bay_offset(i) + (from + Vector3(0, 0, drop * 2.1)).rotated(Vector3.UP, station.rotation.y)
		drop = _tops[i] - _ground.height(foot.x, foot.z)
	if drop > STEP_UP:
		var ramp := Look.raise_ramp(1.8 if home else 1.2 if glass else 2.4, snappedf(drop + 0.05, 0.1))
		ramp.position = from
		station.add_child(ramp)


## The ladders of the towers and of the roof terrace. They stay when everything else is raised
## anew, so nobody is shaken off one because somebody else opened the gate.
func _hang_ladders() -> void:
	var wanted: Dictionary[String, Array] = {}
	if _root and not solids_only:
		for i in range(Catalog.RING, Catalog.PLOTS):
			var held := bay_of(i)
			var kind := String(held.get("kind", ""))
			var tier := int(held.get("tier", 0))
			var foot := Vector3.INF
			var top := 0.0
			var over := 0.95
			if kind == "tower":
				foot = Vector3(0, 0, Look.Rooms.DECK + 0.14)
				top = Catalog.tier_stat("tower", "deck", tier)
			elif kind == "home" and tier > 2:
				foot = Vector3(Rooms.LADDER_X, 0, Rooms.HALF + 0.2)
				top = Rooms.TALL + 0.16
			if not foot.is_finite():
				continue
			var turn := Catalog.bay_turn(i)
			var at := Catalog.bay_offset(i) + foot.rotated(Vector3.UP, turn)
			var low := minf(_ground.height(at.x, at.z), _tops[i])
			at.y = low
			var tall := _tops[i] + top - low
			var frame := Transform3D(Basis(Vector3.UP, _yaw), _at) * Transform3D(Basis(Vector3.UP, turn), at)
			wanted["%d|%s|%.2f|%s" % [i, kind, tall, frame.origin.snappedf(0.05)]] = [frame, tall, Vector3(0, tall, -over), true]
		if tier_of("walk") > 0 and walls_tier > 0:
			for row: Array in Works.ladders(_ground, walls_tier, _worn_walls()):
				var frame: Transform3D = Transform3D(Basis(Vector3.UP, _yaw), _at) * (row[0] as Transform3D)
				wanted["walk|%.2f|%s" % [row[1], frame.origin.snappedf(0.05)]] = [frame, row[1], Vector3(0, row[1], -0.5), false]
	var known: Dictionary = _ladder_book()
	for key: String in _ladders.keys():
		if not wanted.has(key):
			if is_instance_valid(_ladders[key]):
				if _player and _player.get("traversal") == _ladders[key]:
					_player.let_go(Vector3.ZERO)
				_ladders[key].queue_free()
			known.erase(_ladder_id(key))
			_ladders.erase(key)
	for key in wanted:
		if not _ladders.has(key):
			var ladder := Ladder.new()
			ladder.name = "BaseLadder"
			add_child(ladder)
			ladder.hoops = wanted[key][3]
			ladder.setup(wanted[key][0], wanted[key][1], wanted[key][2])
			_ladders[key] = ladder
			known[_ladder_id(key)] = ladder


## The guns stay where they are while the rest of the base is put up anew, because somebody may be at one.
func _hang_guns() -> void:
	var wanted: Dictionary[int, Transform3D] = {}
	if _root and not solids_only and tier_of("walk") > 0 and walls_tier > 0:
		for row: Array in Works.guns(_ground, walls_tier, tier_of("gun"), _worn_walls()):
			wanted[row[0]] = Transform3D(Basis(Vector3.UP, _yaw), _at) * (row[1] as Transform3D)
	for section: int in _guns_up.keys():
		if not wanted.has(section) or not _guns_up[section].transform.is_equal_approx(wanted[section]):
			_guns_up[section].take_down()
			_guns_up.erase(section)
	for section in wanted:
		if not _guns_up.has(section):
			var gun := WallGun.new()
			gun.base = self
			gun.transform = wanted[section]
			add_child(gun)
			_guns_up[section] = gun


## Whether somebody at this place, in world metres, stands at one of the guns.
func at_gun(spot: Vector3) -> bool:
	if tier_of("gun") <= 0 or tier_of("walk") <= 0 or walls_tier <= 0:
		return false
	_survey()
	return Works.guns(_ground, walls_tier, tier_of("gun"), _worn_walls()).any(func(row: Array) -> bool:
		return (Transform3D(Basis(Vector3.UP, _yaw), _at) * (row[1] as Transform3D)).origin.distance_to(spot) < 2.0)


func _ladder_id(key: String) -> StringName:
	return StringName("base%d|%s" % [get_instance_id(), key])


## The world's list of ladders, which looks after the key and the climb of all of them.
func _ladder_book() -> Dictionary:
	var world: Node = get("_world") if get("_world") else get_parent().get("_world") if get_parent() else null
	var landmarks: Variant = world.get("landmarks") if world else null
	return landmarks.ladders if is_instance_valid(landmarks) else {}


## What was not there a moment ago comes up out of the ground, and whoever stood on the spot is put
## in front of it. A whole base that comes into view just stands there.
func _note_new() -> bool:
	var now := {}
	for i in Catalog.BAYS:
		if not bay_of(i).is_empty():
			now[i] = [String(bay_of(i)["kind"]), int(bay_of(i)["tier"]), String(bay_of(i).get("branch", ""))]
	var fresh: Array[int] = []
	if _stood_at == _at and not solids_only:
		for i: int in now:
			if _stood_as.get(i) != now[i]:
				fresh.append(i)
	_stood_as = now
	_stood_at = _at
	for i in fresh:
		_step_aside(i, now[i][0])
		for station: Node in _root.get_children():
			if station.get_meta("bay", -1) == i:
				_come_up(station, now[i][0])
	return not fresh.is_empty()


func _come_up(station: Node3D, kind: String) -> void:
	if _player == null or _zone.to_local(_player.global_position).distance_to(_at) > HEARD:
		return
	var half := Catalog.footprint(kind)
	for k in 8:
		var way := Vector3(sin(TAU * k / 8.0) * half.x, 0.1, cos(TAU * k / 8.0) * half.y)
		FX.dust(_zone, station.to_global(way), 1.1)
	Sounds.play("plank" if kind in ["home", "bunkhouse"] else "steel", station.global_position + Vector3.UP)
	Sounds.play("hammer", station.global_position + Vector3.UP)
	for part: Node in station.get_children():
		# What is solid is all there from the start.
		if part is not MeshInstance3D and part.name not in [&"Head", &"Beam", &"VaultDoor", &"Door", &"Growth"]:
			continue
		var whole: Vector3 = part.scale
		part.scale = whole * Vector3(1.0, 0.03, 1.0)
		var up := part.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		up.tween_property(part, ^"scale", whole, RISE)


func _step_aside(i: int, kind: String) -> void:
	if _player == null or not is_instance_valid(_player) or _player.get("traversal") != null:
		return
	var turn := Catalog.bay_turn(i)
	var off := ((_zone.to_local(_player.global_position) - _at).rotated(Vector3.UP, -_yaw) - Catalog.bay_offset(i)).rotated(Vector3.UP, -turn)
	var half := Catalog.footprint(kind) + Vector2.ONE * 0.45
	if absf(off.x) > half.x or absf(off.z) > half.y or absf(off.y - _tops[i]) > 2.5:
		return
	var to := _at + (Catalog.bay_offset(i) + Vector3(0, 0, half.y + 1.2).rotated(Vector3.UP, turn)).rotated(Vector3.UP, _yaw)
	to.y = maxf(Places.height_at(to.x, to.z), 0.0) + 0.15
	_player.global_position = _zone.to_global(to)
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()


## Light, only while the generator runs. The gate and the core have batteries, so only a hand puts those out.
func _glow() -> void:
	var on := lamps_on()
	for vis in _battery:
		if is_instance_valid(vis):
			vis.visible = not unlit
	if on == _glowing:
		return
	_glowing = on
	for vis in _lit:
		if is_instance_valid(vis):
			vis.visible = on
	var kit := _root.get_node_or_null(^"YardKit") if is_instance_valid(_root) else null
	if kit:
		for piece: Node in kit.get_children():
			var lamp := piece.get_node_or_null(^"Lamp") as Light3D
			if lamp and not lamp.has_meta(&"capped"):
				lamp.visible = on


## Somebody broke something here, so for a while the guns of this base look at them, and the alarm
## goes until it is over.
func raise_alarm(who: Node3D) -> void:
	if solids_only:
		return
	if is_instance_valid(who):
		_foe = who
	_foe_for = FOE_FOR
	if not _alarm_on:
		show_alarm(true)


## The siren and the red light on the core. Whoever finds that a base is being raided calls it.
func show_alarm(on: bool) -> void:
	_alarm_on = on
	_alarm_clock = 0.0


func _alarm_lamp() -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("FF3B2A")
	lamp.omni_range = 18.0
	lamp.shadow_enabled = false
	lamp.position = Vector3(-0.32, 2.3, -0.28)
	return lamp


## The first time this light falls on the ground and the walls, the graphics driver builds shaders for
## it, and that stopped the game just when the siren went off. So it hangs there without any light for
## a second when somebody first comes near.
func _try_alarm_lamp() -> void:
	if _lamp_tried or solids_only or _player == null or not is_instance_valid(_core) \
			or _core.global_position.distance_to(_player.global_position) > LAMP_TRIED_FROM:
		return
	_lamp_tried = true
	var lamp := _alarm_lamp()
	lamp.name = "AlarmTrial"
	lamp.light_energy = 0.0
	lamp.set_meta(&"unshared", true)
	_core.add_child(lamp)
	get_tree().create_timer(1.0).timeout.connect(lamp.queue_free)


func _sound_alarm(delta: float) -> void:
	_try_alarm_lamp()
	if _foe_for > 0.0:
		_foe_for -= delta
		if _foe_for <= 0.0:
			_foe = null
			show_alarm(false)
	var lamp := _core.get_node_or_null(^"AlarmLamp") as OmniLight3D if is_instance_valid(_core) else null
	if not _alarm_on or solids_only or not is_instance_valid(_core):
		if lamp:
			lamp.queue_free()
		return
	if lamp == null:
		lamp = _alarm_lamp()
		lamp.name = "AlarmLamp"
		_core.add_child(lamp)
	var before := _alarm_clock
	_alarm_clock += delta
	lamp.light_energy = 1.0 if bool(Settings.get_value("reduced_flashes")) else 2.4 * maxf(0.0, sin(_alarm_clock * 4.2))
	if floori(before / 1.5) != floori(_alarm_clock / 1.5) or before == 0.0:
		var mast := tier_of("siren") > 0
		var horn := WorldSfx.play_3d("siren", _core.global_position + Vector3.UP * (Look.MAST_TALL if mast else 1.8), 0.0 if mast else -4.0, 600.0 if mast else 130.0, 40.0 if mast else 10.0)
		if horn:
			horn.pitch_scale = 1.0  # The same horn every time.


func _hang_door(station: Node3D) -> void:
	var door := station.get_node_or_null(^"Door") as Node3D
	if door:
		_doors[door] = 0.0


## The doors open for people and for infected alike, and fall shut behind them.
func _swing_door(delta: float) -> void:
	if _doors.is_empty() or _player == null:
		return
	if is_instance_valid(_fridge_door):
		var wide := FRIDGE_WIDE if fridge_open else 0.0
		if _fridge_door.rotation.y != wide:
			_fridge_door.rotation.y = move_toward(_fridge_door.rotation.y, wide, delta * 5.0)
	for door: Node3D in _doors:
		var at := door.global_transform * Vector3(Rooms.DOOR.y * 0.5, 1.0, 0)
		if at.distance_to(_player.global_position) > 40.0:
			continue
		var near := at.distance_to(_player.global_position + Vector3.UP) < DOOR_NEAR
		if not near:
			var world: Node = get("_world") if get("_world") else get_parent().get("_world")
			for body: Variant in (world.remotes.values() + world._zombies.values() if world else []) + get_tree().get_nodes_in_group(&"base_folk"):
				if is_instance_valid(body) and at.distance_to(body.global_position + Vector3.UP) < DOOR_NEAR:
					near = true
					break
		var was := _doors[door]
		_doors[door] = move_toward(was, 1.0 if near else 0.0, delta / DOOR_TIME)
		if was == _doors[door]:
			continue
		if was == 0.0:
			WorldSfx.play_3d("door_open", at, -4.0, 30.0, 6.0)
		elif _doors[door] == 0.0:
			WorldSfx.play_3d("door_shut", at, -4.0, 30.0, 6.0)
		door.rotation.y = smoothstep(0.0, 1.0, _doors[door]) * DOOR_WIDE


func _raise_walls() -> void:
	var old := _root.get_node_or_null(^"Perimeter")
	if old:
		_root.remove_child(old)
		old.queue_free()
	if walls_tier <= 0:
		return
	var worn := _worn_walls()
	var was: bool = _gate_stood[1] if _gate_stood.size() == 2 and _gate_stood[0] == _at else gate_locked
	var walls := Look.raise_walls(_ground, walls_tier, Catalog.TRIM[trim_i], Catalog.ACCENT[accent_i], gate_locked, was, worn, self, gate_side)
	_root.add_child(walls)
	if tier_of("walk") > 0:
		walls.add_child(Works.raise_deck(_ground, walls_tier, Catalog.TRIM[trim_i], worn, gate_side))
	if not solids_only:
		_slide(walls.get_node(^"Gate"))
	_gate_stood = [_at, gate_locked]


## Section of the wall -> 1 for battered or 2 for broken, as it is drawn.
func _worn_walls() -> Dictionary:
	var worn := {}
	for part: String in _shown_wear:
		if part.begins_with("w"):
			worn[int(part)] = _shown_wear[part]
	return worn


# Wear and repairs

## 0 for as good as new, 1 for battered and 2 for broken.
func stage_of(part: String) -> int:
	var worn := float(wear.get(part, 0.0))
	return 2 if worn >= 100.0 else 1 if worn >= Catalog.BATTERED else 0


## Whether a station stands here and is not broken.
func works(kind: String) -> bool:
	for i in Catalog.BAYS:
		if String(bay_of(i).get("kind", "")) == kind and stage_of("b%d" % i) < 2:
			return true
	return false


## What a part takes before it breaks, in the hit points of the catalog. 0 if there is no such part.
func part_hp(part: String) -> float:
	if part.begins_with("w"):
		return Catalog.tier_stat("walls", "hp", walls_tier) * wall_scale()
	if Yard.is_part(part):
		var i := int(part.substr(1))
		return Yard.hp_of(String(yard[i]["kind"])) if i >= 0 and i < yard.size() else 0.0
	if Frame.is_part(part):
		var n := int(part.substr(1))
		if n < 0 or n >= frame.size():
			return 0.0
		return Frame.hp_of(String(frame[n]["kind"]), String(frame[n].get("mat", "wood")))
	var held := bay_of(int(part))
	return 0.0 if held.is_empty() else Catalog.STATION_HP[clampi(int(held["tier"]), 1, Catalog.STATION_HP.size()) - 1]


## How much there is to defend: every tier of everything.
func worth() -> int:
	var sum := walls_tier
	for held: Dictionary in _bays.values():
		sum += int(held["tier"])
	return sum


## In world metres.
func part_spot(part: String) -> Vector3:
	var i := int(part)
	if Yard.is_part(part):
		var n := int(part.substr(1))
		if n < 0 or n >= yard.size():
			return _at
		var slot: Array = Yard.slot_at(int(yard[n]["slot"]))
		var at := _at + (slot[0] as Vector3).rotated(Vector3.UP, _yaw)
		at.y = Places.height_at(at.x, at.z)
		return at
	if Frame.is_part(part):
		var n := int(part.substr(1))
		if n < 0 or n >= frame.size():
			return _at
		var spot: Array = Frame.spot_of(frame[n])
		var at := _at + (spot[0] as Vector3).rotated(Vector3.UP, _yaw)
		at.y = Places.height_at(at.x, at.z) + float(spot[0].y)
		return at
	if part.begins_with("b"):
		return bay_spot(i)
	var spot := _at + Catalog.section_offset(i).rotated(Vector3.UP, _yaw)
	spot.y = Places.height_at(spot.x, spot.z)
	return spot


## The broken or open sections, as the middle of the gap in world metres and which way is out.
func gaps() -> Array[Array]:
	var found: Array[Array] = []
	if walls_tier > 0:
		for i in Catalog.SECTIONS:
			if stage_of("w%d" % i) == 2 or i == gate_at() and not gate_locked:
				found.append([part_spot("w%d" % i), Catalog.section_out(i).rotated(Vector3.UP, _yaw)])
	for i in frame.size():
		var row: Dictionary = frame[i]
		var kind := String(row.get("kind", ""))
		var broken := stage_of("f%d" % i) == 2
		var doorway := kind == "door" and not broken
		var open_gate: bool = kind == "gate" and row.get("on") == false and not broken
		if broken and kind in Frame.EDGES or doorway or open_gate:
			var spot: Array = Frame.spot_of(row)
			found.append([part_spot("f%d" % i), Vector3(sin(float(spot[1])), 0.0, cos(float(spot[1]))).rotated(Vector3.UP, _yaw)])
	return found


## What infected go for in the bays that still work.
func marks() -> Array[Mark]:
	var found: Array[Mark] = []
	var open := Household.exposed(self)  # Those who hide in there are reason enough.
	for i: int in _marks:
		if not bay_of(i).is_empty() and (stage_of("b%d" % i) < 2 or "b%d" % i == open):
			found.append(_marks[i])
	return found


func is_absent() -> bool:
	return false


## What a player here did to it. Nobody breaks what is their own, but a yard light or a propane tank
## still answers a shot.
func struck(part: String, amount: float, _blow: StringName) -> void:
	if Yard.is_part(part) or Frame.is_part(part):
		suffer([[part, amount]])


## What infected, or a shot at a yard piece, did to this base. The owner's manager fills this in.
func suffer(_rows: Array, _by := "") -> void:
	pass


## Standing wall panels and corner braces in the yard, as world spots and which way they face.
func yard_bars() -> Array[Array]:
	var found: Array[Array] = []
	for i in yard.size():
		var row: Dictionary = yard[i]
		var kind := String(row.get("kind", ""))
		if kind not in ["wall", "corner"] or stage_of("y%d" % i) == 2:
			continue
		var slot: Array = Yard.slot_at(int(row["slot"]))
		found.append([part_spot("y%d" % i), (slot[1] as float) + _yaw, "y%d" % i])
	for i in frame.size():
		var row: Dictionary = frame[i]
		var kind := String(row.get("kind", ""))
		if kind not in Frame.BARS or stage_of("f%d" % i) == 2:
			continue
		if kind == "gate" and row.get("on") == false:
			continue
		var spot: Array = Frame.spot_of(row)
		found.append([part_spot("f%d" % i), float(spot[1]) + _yaw, "f%d" % i])
	return found


func take_bite(part: String, amount: float) -> void:
	bites[part] = float(bites.get(part, 0.0)) + amount


## What it costs to make one part as new, or all of them: hardware and scrap.
func mend_price(part := "") -> Vector2i:
	var sum := Vector2.ZERO
	for each: String in wear if part == "" else [part]:
		if Yard.is_part(each):
			var n := int(each.substr(1))
			if n < 0 or n >= yard.size():
				continue
			var price := Yard.cost(String(yard[n]["kind"]))
			sum += Vector2(price) * (float(wear.get(each, 0.0)) / 100.0 * Catalog.MEND)
			continue
		if Frame.is_part(each):
			var n := int(each.substr(1))
			if n < 0 or n >= frame.size():
				continue
			var price := Frame.cost(String(frame[n]["kind"]), String(frame[n].get("mat", "wood")))
			sum += Vector2(price) * (float(wear.get(each, 0.0)) / 100.0 * Catalog.MEND)
			continue
		var held := {"kind": "walls", "tier": walls_tier} if each.begins_with("w") else bay_of(int(each))
		if held.is_empty() or int(held["tier"]) <= 0:
			continue
		var share := float(wear.get(each, 0.0)) / 100.0 * Catalog.MEND / (Catalog.SECTIONS if each.begins_with("w") else 1)
		sum += Vector2(priced_hardware(held["kind"], held["tier"]), priced_scrap(held["kind"], held["tier"])) * share
	sum *= mend_scale()
	return Vector2i(ceili(sum.x - 0.001), ceili(sum.y - 0.001))


## Whether a part can be shored up from here while infected are at it: a section that still stands, from
## inside of it.
func can_brace(part: String, spot: Vector3) -> bool:
	return part.begins_with("w") and stage_of(part) < 2 and float(wear.get(part, 0.0)) >= 5.0 and walls_in(spot)


func brace_price() -> int:
	return maxi(1, roundi(Catalog.BRACE_SCRAP * mend_scale()))


func _braced(part: String) -> void:
	var was := wear.duplicate()
	wear[part] = float(wear.get(part, 0.0)) - Catalog.BRACES
	if wear[part] <= 0.0:
		wear.erase(part)
	_show_wear(was)


## Why the gate cannot be worked, or nothing.
func _gate_trouble() -> String:
	if walls_tier <= 0:
		return "Build walls first"
	return "Repair the gate first" if stage_of("w%d" % gate_at()) == 2 else ""


func part_title(part: String) -> String:
	if part == "w%d" % gate_at():
		return "Gate"
	if Yard.is_part(part):
		var i := int(part.substr(1))
		return String(Yard.spec(String(yard[i]["kind"])).get("short", "Yard piece")) if i >= 0 and i < yard.size() else "Yard piece"
	if Frame.is_part(part):
		var n := int(part.substr(1))
		return String(Frame.spec(String(frame[n]["kind"])).get("short", "Frame piece")) if n >= 0 and n < frame.size() else "Frame piece"
	return "Wall" if part.begins_with("w") else String(Catalog.spec(bay_of(int(part)).get("kind", "")).get("short", "Station"))


func _worn_parts() -> Dictionary:
	var found := {}
	for part: String in wear:
		if stage_of(part) > 0:
			found[part] = stage_of(part)
	return found


## Draws the wear anew, but only if something is battered or broken now that was not, or the other
## way round. `was` is how worn everything was before, for what can be seen and heard of it.
func _show_wear(was := {}) -> void:
	if not _planted or _root == null:
		return
	if not solids_only:
		_feel_wear(was)
	var now := _worn_parts()
	if now == _shown_wear:
		return
	var walls := func(worn: Dictionary) -> Dictionary:
		var part := {}
		for key: String in worn:
			if key.begins_with("w"):
				part[key] = worn[key]
		return part
	var before: Dictionary = walls.call(_shown_wear)
	var shown_was := _shown_wear.duplicate()
	_shown_wear = now
	var yard_changed := false
	for i in yard.size():
		var worn := int(wear.get("y%d" % i, 0.0))
		if int(yard[i].get("worn", 0)) != worn:
			yard[i]["worn"] = worn
			yard_changed = true
	if yard_changed:
		_raise()
		return
	var frame_changed := false
	for i in frame.size():
		if stage_of("f%d" % i) == 2 and int(shown_was.get("f%d" % i, 0)) != 2:
			frame_changed = true
		elif stage_of("f%d" % i) < 2 and int(was.get("f%d" % i, 0.0)) >= 100:
			frame_changed = true
	if frame_changed:
		_raise()
		return
	if before != walls.call(now):
		_raise_walls()
		if tier_of("walk") > 0:
			_hang_ladders()
			_hang_guns()
	_mark_bays()


func _feel_wear(was: Dictionary) -> void:
	if _player == null or _zone == null or _zone.to_local(_player.global_position).distance_to(_at) > HEARD:
		return
	for part: String in wear:
		if float(wear[part]) < float(was.get(part, 0.0)) + 0.5:
			continue
		var at := _zone.to_global(part_spot(part)) + Vector3.UP * 1.1
		var out := (Catalog.section_out(int(part)) if part.begins_with("w") else Vector3.BACK).rotated(Vector3.UP, _yaw)
		if stage_of(part) == 2:
			Sounds.play("steel", at)
			Sounds.play("plank", at)
			FX.armor_shatter(_zone, at, -out)
			FX.dust(_zone, at - Vector3.UP, 1.4)
		else:
			WorldSfx.play_impact("metal", at)
			FX.armor_spark(_zone, at + out * 0.25, out)


## A sign over each machine that is out of order, and a mark on each for infected to go for.
func _mark_bays() -> void:
	if _root == null:
		return
	for each in _signs:
		each.queue_free()
	_signs.clear()
	for i in Catalog.BAYS:
		if bay_of(i).is_empty():
			continue
		if not _marks.has(i):
			_marks[i] = Mark.new()
			_marks[i].base = self
			_marks[i].key = "b%d" % i
			add_child(_marks[i])
		# The pump of the garage, because there is nothing in the middle of the pad.
		var off := Vector3(-1.5, 0, -2.3).rotated(Vector3.UP, Catalog.bay_turn(i) + _yaw) if String(bay_of(i)["kind"]) == "garage" else Vector3.ZERO
		_marks[i].position = bay_spot(i) + off
		if stage_of("b%d" % i) == 2 and not solids_only:
			var over := 1.9 if Rooms.has_shop(String(bay_of(i)["kind"])) else 2.5
			var sign_at := Catalog.bay_offset(i) + Vector3.UP * (_tops[i] + over)
			_signs.append(Tag.over(_root, "BROKEN", sign_at, preload("res://scripts/hud/ui_kit.gd").BAD))
		elif String(bay_of(i)["kind"]) == "generator" and not shut_down and not fueled() and not solids_only:
			var toward := Vector3(0.0, 0.0, 1.8).rotated(Vector3.UP, Catalog.bay_turn(i))
			var sign_at := Catalog.bay_offset(i) + toward + Vector3.UP * (_tops[i] + 2.3)
			var tag := Tag.over(_root, "STALLED", sign_at, preload("res://scripts/hud/ui_kit.gd").BAD)
			tag.font_size = 72
			tag.pixel_size = 0.007
			tag.visibility_range_end = 28.0
			_signs.append(tag)
	for gun in _guns:
		if stage_of("b%d" % gun.bay) == 2 and is_instance_valid(gun.head):
			gun.head.rotation.x = 0.42
	var safe := _bay_with("vault")
	for station: Node in _root.get_children():
		if safe >= 0 and station.get_meta("bay", -1) == safe:
			# Forced open, and hanging in its hinge.
			var door := station.get_node_or_null(^"VaultDoor") as Node3D
			if door:
				var forced := stage_of("b%d" % safe) == 2
				door.rotation = Vector3(0.0, -1.9, 0.06) if forced else Vector3.ZERO


## Whatever is broken smokes.
func _smoke(delta: float) -> void:
	_fume_wait -= delta
	if _fume_wait > 0.0 or _signs.is_empty() or _root == null or not _root.visible:
		return
	_fume_wait = FUMES
	var pool := Pool.of(_zone)
	if pool == null or _player == null or _zone.to_local(_player.global_position).distance_to(_at) > HEARD:
		return
	for each in _signs:
		if each is Label3D and (each as Label3D).text == "STALLED":
			continue
		pool.smoke(each.global_position - Vector3.UP * randf_range(0.9, 1.3), Vector3(randf_range(-0.3, 0.3), 0.9, randf_range(-0.3, 0.3)), Color("3A3633"), randf_range(0.12, 0.2), 1.6, 0.4)


## Where infected want to be when they come for a machine. Zombies take it for somebody to bite.
class Mark:
	extends Node3D

	var base: Node3D
	var key := ""

	func take_bite(amount: float) -> void:
		base.take_bite(key, amount)


func _slide(gate: Node3D) -> void:
	for leaf: Node3D in [gate.get_node(^"Left"), gate.get_node(^"Right")]:
		if leaf.has_meta(&"goes"):
			var slide := leaf.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			slide.tween_property(leaf, ^"position", leaf.get_meta(&"goes"), GATE_SLIDE)
			if leaf.name == &"Left":
				WorldSfx.play_3d("gate_slide", gate.global_position + Vector3.UP, -2.0, 46.0, 8.0)


## Nothing grows inside the walls.
func _keep_bare(half: float) -> void:
	var land: Variant = _zone.get("terrain") if is_instance_valid(_zone) else null
	if land is WorldTerrainStreamer and is_instance_valid(land):
		land.keep_bare(get_instance_id(), _at.x, _at.z, half, _yaw)


func _exit_tree() -> void:
	_keep_bare(0.0)
	var known := _ladder_book()
	for key: String in _ladders:
		known.erase(_ladder_id(key))


## A gun on its mast.
class Gun:
	extends RefCounted

	var bay := 0
	var tier := 1
	var head: Node3D
	var flash: Node3D
	var target: Node3D
	var wait := 0.0
	var side := 1.0


## The guns follow whatever they would shoot at, and look out over the wall when nothing is near.
## What a shot does is up to player_bases_manager.gd, on its owner's game. This is what everybody
## sees and hears of it. The searchlights of the towers look at the same.
func _aim(delta: float, zombies: Variant) -> void:
	if _root == null or not _root.visible:
		return
	_glow()
	_tend(delta)
	_swing_door(delta)
	_sound_alarm(delta)
	_show_works()
	_aim_wait -= delta
	var look := _aim_wait <= 0.0
	if look:
		_aim_wait = AIM_EVERY
		_live = live_turrets()
	for gun in _guns:
		if not is_instance_valid(gun.head) or not _live.has(gun.bay):
			gun.target = null
			continue
		if look:
			gun.target = _nearest(zombies, bay_spot(gun.bay), Catalog.tier_stat("turret", "range", gun.tier, 18.0))
			if _foe_near(bay_spot(gun.bay), Catalog.tier_stat("turret", "range", gun.tier, 18.0)):
				gun.target = _foe
			var raider := _raider_near(gun.bay, Catalog.tier_stat("turret", "range", gun.tier, 18.0))
			if raider:
				gun.target = raider
		var station := gun.head.get_parent() as Node3D
		var yaw := Catalog.bay_turn(gun.bay) + PI
		var tilt := 0.0
		if is_instance_valid(gun.target):
			var off := (gun.target.global_position + Vector3.UP * 1.1 - gun.head.global_position)
			yaw = atan2(off.x, off.z) - _root.global_rotation.y
			tilt = -atan2(off.y, Vector2(off.x, off.z).length())
		_aims[gun.bay] = yaw
		gun.head.rotation.y = rotate_toward(gun.head.rotation.y, yaw - station.rotation.y, AIM_TURN * delta)
		gun.head.rotation.x = rotate_toward(gun.head.rotation.x, tilt, AIM_TURN * delta)
		gun.wait -= delta
		if gun.wait <= 0.0 and is_instance_valid(gun.target) and absf(angle_difference(gun.head.rotation.y, yaw - station.rotation.y)) < ON_TARGET:
			gun.wait = SHOT_EVERY
			_show_shot(gun)
	var shine := WorldStimuli.darkness > 0.35 and lamps_on()
	for beam in _beams:
		if not is_instance_valid(beam):
			continue
		var station := beam.get_parent() as Node3D
		var i := int(station.get_meta("bay"))
		var dark := shine and stage_of("b%d" % i) < 2
		(beam.get_node(^"Light") as Node3D).visible = dark
		if not dark:
			continue
		if look:
			_lit_up[i] = _nearest(zombies, bay_spot(i), BEAM_REACH)
		var seen: Variant = _lit_up.get(i)
		# With nothing to look at it sweeps to and fro.
		var yaw := _look_out(i) + sin(Time.get_ticks_msec() * 0.00035 + i) * 0.9
		var tilt := 0.28
		if is_instance_valid(seen):
			var off: Vector3 = seen.global_position + Vector3.UP - beam.global_position
			yaw = atan2(off.x, off.z) - _root.global_rotation.y
			tilt = -atan2(off.y, Vector2(off.x, off.z).length())
		_aims[i] = yaw
		beam.rotation.y = rotate_toward(beam.rotation.y, yaw - station.rotation.y, 1.6 * delta)
		beam.rotation.x = rotate_toward(beam.rotation.x, tilt, 0.8 * delta)


## The floodlight that is on, and the side of the trench that burns.
func _show_works() -> void:
	var floods := _root.get_node_or_null(^"Floods") as Node3D
	if floods:
		Works.show_flood(floods, lit_side())
	var burns := burning_side()
	if burns == _blazes:
		return
	_blazes = burns
	var old := _root.get_node_or_null(^"Blaze")
	if old:
		old.die_down()
	if burns >= 0:
		var blaze := Blaze.new()
		_root.add_child(blaze)
		blaze.setup(_ground, burns)


func _nearest(zombies: Variant, from: Vector3, reach: float) -> Node3D:
	var best: Node3D = null
	if zombies is Dictionary:
		for one: Variant in zombies.values():
			if not is_instance_valid(one) or one.get("dead") == true:
				continue
			var gap := _zone.to_local(one.global_position).distance_to(from)
			if gap < reach:
				reach = gap
				best = one
	return best


## The nearest raider who is in plain sight of the gun in that bay, or null. Only its own mast does
## not count: walls and houses stop its rounds.
func _raider_near(bay: int, reach: float) -> Node3D:
	if solids_only or not is_inside_tree():
		return null
	var best: Node3D = null
	var from := bay_spot(bay)
	var own := "b%d" % bay
	for one: Node3D in get_tree().get_nodes_in_group(&"raiders"):
		if not one.is_up():
			continue
		var gap := _zone.to_local(one.global_position).distance_to(from)
		if gap < reach and gap > 0.0:
			var ray := PhysicsRayQueryParameters3D.create(_zone.to_global(from + Vector3.UP * 4.2), one.aim_center(), 1)
			var hit := get_world_3d().direct_space_state.intersect_ray(ray)
			if not hit.is_empty() and hit["collider"] is Look.Part and hit["collider"].key == own:
				ray.exclude = [hit["rid"]]
				hit = get_world_3d().direct_space_state.intersect_ray(ray)
			if hit.is_empty():
				reach = gap
				best = one
	return best


func _foe_near(from: Vector3, reach: float) -> bool:
	if not is_instance_valid(_foe) or _foe.get("dying") == true or _foe.has_method("is_down") and _foe.is_down():
		return false
	return _zone.to_local(_foe.global_position).distance_to(from) < reach


func _show_shot(gun: Gun) -> void:
	if solids_only or _player == null or not is_instance_valid(gun.target):
		return
	gun.side = -gun.side
	var muzzle := gun.head.global_transform * Vector3(0.0 if gun.tier == 1 else 0.1 * gun.side, 0.14, 1.06 + 0.1 * gun.tier)
	var hit := gun.target.global_position + Vector3(randf_range(-0.15, 0.15), randf_range(0.8, 1.35), randf_range(-0.15, 0.15))
	FX.tracer(_zone, muzzle, hit, "m4")
	if gun.flash:
		gun.flash.burst(muzzle, hit - muzzle, 0.11 + 0.02 * gun.tier)
	WorldSfx.play_3d("shot_rifle", muzzle, -6.0, 90.0, 10.0)


func _clear_view() -> void:
	if _root and is_instance_valid(_root):
		_root.queue_free()
	_root = null
	_core = null
	_doors.clear()
	_home = null
	_fridge_door = null
	_home_lamp = null
	_lamps.clear()
	_guns.clear()
	_beams.clear()
	_blazes = -1
	_lit.clear()
	_signs.clear()


## For aim_use.gd: [what, which, this base] for each thing here that has a use. Those who are not let
## in only get at the core and at the vault.
func weigh(look: RefCounted, lets_in: bool) -> void:
	if not is_instance_valid(_root):
		return
	if is_instance_valid(_core):
		look.thing(["core", 0, self], _core)
	for i in Catalog.BAYS:
		var held := bay_of(i)
		var kind := String(held.get("kind", ""))
		var stage := stage_of("b%d" % i)
		var moved := Frame.bay_spot(frame, i)
		var hold := Transform3D(Basis(Vector3.UP, Catalog.bay_turn(i)), Catalog.bay_offset(i) + Vector3.UP * _tops[i])
		if moved.is_finite():
			hold = Transform3D(Basis.IDENTITY, moved + Vector3.UP * _ground.height(moved.x, moved.z))
		var stand := _root.global_transform * hold
		if lets_in and not held.is_empty() and stage < 2:
			look.area(["upgrade", i, self], stand, AABB(Vector3(1.15, 0.0, 0.95), Vector3(0.55, 1.4, 0.5)))
		if not lets_in:
			if kind == "vault":
				look.area(["station", i, self], stand, Look.machine_box(kind))
		elif held.is_empty():
			if Catalog.hindered("", i, _bays) or not slot_open(i):
				continue
			var half := Catalog.pad_half("", i)
			look.area(["bay", i, self], stand, AABB(Vector3(-half.x, -0.1, -half.y), Vector3(half.x * 2.0, 0.15, half.y * 2.0)))
		elif stage == 2:
			look.area(["repair", "b%d" % i, self], stand, AABB(Vector3(-1.5, 0.0, -1.5), Vector3(3.0, 1.6, 3.0)))
		elif kind == "home":
			# What is in a room is used from in it.
			var off := stand.affine_inverse() * _player.global_position
			if maxf(absf(off.x), absf(off.z)) > Rooms.HALF or off.y < -0.4 or off.y > 1.5:
				continue
			var uses := Rooms.fitting_boxes(int(held["tier"]))
			for use: String in uses:
				look.area(["home", use, self], stand, uses[use])
		elif kind in Farm.KINDS:
			var uses := Farm.uses(kind, int(held["tier"]))
			for use: String in uses:
				look.area(["farm", [i, use], self], stand, uses[use])
		elif i < Catalog.RING:
			# A tower has only its ladder.
			look.area(["station", i, self], stand, Look.machine_box(kind))
	if lets_in:
		for piece: Node in _root.get_children():
			if piece.has_meta(&"talent"):
				look.area(["talent", piece.get_meta(&"talent"), self], (piece as Node3D).global_transform, Talents.BOXES[piece.get_meta(&"talent")])
		for gun: WallGun in _guns_up.values():
			look.area(["gun", gun, self], gun.global_transform, WallGun.BOX)
		for piece: Node in _root.get_children():
			if piece.has_meta(&"perk"):
				var kind := String(piece.get_meta(&"perk"))
				var box := AABB(Vector3(-1.0, 0.0, -0.6), Vector3(2.0, 1.6, 1.4))
				if kind == "dock":
					box = AABB(Vector3(-0.9, 0.0, 0.0), Vector3(1.8, 1.2, 22.0))
				elif kind == "board":
					box = AABB(Vector3(-0.4, 0.0, -0.2), Vector3(0.8, 1.6, 0.4))
				look.area(["perk", kind, self], (piece as Node3D).global_transform, box)
		if tier_of("floods") > 0:
			for side in Works.SIDES:
				# From the yard, and from the walkway above.
				look.area(["flood", side, self], _root.global_transform * Transform3D(Works.turned(side), Works.pole_spot(_ground, side)), AABB(Vector3(-0.22, 0.7, -0.3), Vector3(0.44, 3.3, 0.45)))
		if tier_of("trench") > 0:
			for side in Works.SIDES:
				look.area(["ditch", side, self], _root.global_transform * Transform3D(Works.turned(side), Works.lever_spot(_ground, side)), AABB(Vector3(-0.28, 0.0, -0.28), Vector3(0.56, 1.5, 0.56)))
		for i in yard.size():
			var row: Dictionary = yard[i]
			var slot: Array = Yard.slot_at(int(row["slot"]))
			var yard_at := _root.global_transform * Transform3D(Basis(Vector3.UP, slot[1]), slot[0] + Vector3.UP * _ground.height(slot[0].x, slot[0].z))
			look.area(["yard", i, self], yard_at, AABB(Vector3(-0.9, 0.0, -0.9), Vector3(1.8, 2.4, 1.8)))
		for i in frame.size():
			var row: Dictionary = frame[i]
			var spot: Array = Frame.spot_of(row)
			var at: Vector3 = spot[0]
			at.y += _ground.height(at.x, at.z)
			var hold := _root.global_transform * Transform3D(Basis(Vector3.UP, float(spot[1])), at)
			look.area(["frame", i, self], hold, AABB(Vector3(-1.0, 0.0, -1.0), Vector3(2.0, 2.5, 2.0)))
	var trophy := _root.get_node_or_null(^"TrophyWall") as Node3D
	if trophy:
		look.area(["trophy", 0, self], trophy.global_transform, AABB(Vector3(-1.0, 0.0, -0.3), Vector3(2.0, 2.3, 0.6)))
	if not lets_in or walls_tier <= 0:
		return
	var tall := Look.wall_height(walls_tier)
	for part: String in wear:
		if part.begins_with("w") and wear[part] >= 5.0 and (int(part) != gate_at() or stage_of(part) == 2 or embattled and gate_locked):
			look.area(["repair", part, self], _zone.global_transform * Transform3D(Basis(Vector3.UP, _yaw + int(part) / 7 * PI * 0.5), part_spot(part)), AABB(Vector3(-Look.PANEL * 0.5, 0.0, -0.3), Vector3(Look.PANEL, tall if stage_of(part) < 2 else 0.9, 0.6)))
	var gate := _root.get_node_or_null(^"Perimeter/Gate") as Node3D
	if embattled and gate_locked and float(wear.get("w%d" % gate_at(), 0.0)) >= 5.0:
		return  # Nobody wants it open now, and it can be shored up.
	if gate == null or stage_of("w%d" % gate_at()) == 2:
		return
	if gate_locked:
		look.area(["gate", 0, self], gate.global_transform, AABB(Vector3(-Look.PANEL * 0.5, 0.0, -0.25), Vector3(Look.PANEL, tall, 0.5)))
		return
	# Open, its leaves are behind the wall on either side and the posts are what is left to aim at.
	for x: float in [-Look.PANEL * 0.5 - 1.4, Look.GAP * 0.5 - 0.1]:
		look.area(["gate", 0, self], gate.global_transform, AABB(Vector3(x, 0.0, -0.45), Vector3(1.8, tall, 0.7)))


func _garage_pad() -> Vector3:
	var i := _bay_with("garage")
	return bay_spot(i) if i >= 0 else Vector3.INF


func _cull() -> void:
	if _root == null or _player == null or _zone == null:
		return
	var far := _zone.to_local(_player.global_position).distance_to(_at) > DRAWN_NEAR
	_root.visible = not far
	if not far:
		FrameLook.lod(_root, _zone.to_local(_player.global_position).distance_to(_at))
	var lamp := _core.get_node_or_null("CoreLamp") if _core else null
	if lamp is OmniLight3D:
		var near := _zone.to_local(_player.global_position).distance_to(_at) <= LIGHTS_NEAR
		var on := near and lamps_on()
		(lamp as OmniLight3D).visible = on
		if is_instance_valid(_home_lamp):
			_home_lamp.visible = on
		for shop_lamp in _lamps:
			if is_instance_valid(shop_lamp):
				shop_lamp.visible = on and WorldStimuli.darkness > 0.2


func perks() -> Dictionary:
	if _perks_at != _at or _perks.is_empty():
		_perks_at = _at
		_perks = Perks.survey(_at)
	return _perks


func hour_now() -> float:
	var sky: Variant = _zone.get("atmosphere") if _zone else null
	return sky.time_of_day if is_instance_valid(sky) else 12.0


func stood_prod() -> Dictionary:
	return Prod.stand(prod, Prod.now(), Prod.sky_of(self, hour_now()))


func fueled() -> bool:
	return Prod.can_run(stood_prod(), Prod.sky_of(self, hour_now()))


func powered() -> bool:
	return not shut_down and works("generator") and fueled()


func lamps_on() -> bool:
	return powered() and not unlit


## What the next tier of a station in this bay would be, or 0 with the reason in `last_error`.
func next_tier(kind: String, bay: int) -> int:
	last_error = ""
	if Catalog.spec(kind).is_empty():
		last_error = "Unknown station"
		return 0
	if kind == "walls":
		if walls_tier >= Catalog.max_tier("walls"):
			last_error = "Walls already max tier"
			return 0
		return walls_tier + 1
	if Catalog.WORKS.has(kind):
		var step := tier_of(kind) + 1
		if step > Catalog.max_tier(kind):
			last_error = "Already max tier"
			return 0
		var nights: int = Catalog.WORKS[kind]["nights"][step - 1]
		if nights_held < nights:
			last_error = "Hold your base through %d %s first" % [nights - nights_held, ("more " if nights_held > 0 else "") + ("night" if nights - nights_held == 1 else "nights")]
			return 0
		if kind == "gun" and (tier_of("walk") <= 0 or walls_tier <= 0):
			last_error = "It stands on the walkway. Build that first"
			return 0
		return step
	if bay < 0 or bay >= Catalog.BAYS:
		last_error = "Pick a bay"
		return 0
	if not slot_open(bay):
		last_error = "This rank has not opened that slot"
		return 0
	var held := bay_of(bay)
	if held.is_empty():
		if not Catalog.fits(kind, bay):
			last_error = "That goes in a corner" if Catalog.spec(kind).get("lot", false) else "Corners are for homes and watchtowers" if Catalog.is_lot(bay) else "Plots are for what grows, and for water"
			return 0
		if Catalog.hindered(kind, bay, _bays):
			last_error = "The way into the garage has to stay clear"
			return 0
		if count_of(kind) >= Catalog.most_of(kind):
			last_error = "That station already stands in another bay" if Catalog.most_of(kind) == 1 else "You have %d already, the most there can be" % Catalog.most_of(kind)
			return 0
		return 1
	if String(held.get("kind", "")) != kind:
		last_error = "That bay is taken"
		return 0
	var next := int(held.get("tier", 1)) + 1
	if next > Catalog.max_tier(kind):
		last_error = "Already max tier"
		return 0
	if Catalog.has_branch(kind) and next > Catalog.BRANCH_FROM and String(held.get("branch", "")) == "":
		last_error = "Pick a specialization first"
		return 0
	return next


## Whether this bay can stand on that empty pad.
func can_move_bay(from: int, to: int) -> bool:
	last_error = ""
	if from < 0 or from >= Catalog.BAYS or to < 0 or to >= Catalog.BAYS:
		last_error = "Pick a bay"
		return false
	if from == to:
		last_error = "It already stands there"
		return false
	var held := bay_of(from)
	if held.is_empty():
		last_error = "Nothing stands there"
		return false
	if not bay_of(to).is_empty():
		last_error = "That bay is taken"
		return false
	if not slot_open(to):
		last_error = "This rank has not opened that slot"
		return false
	var kind := String(held.get("kind", ""))
	if not Catalog.fits(kind, to):
		last_error = "That goes in a corner" if Catalog.spec(kind).get("lot", false) else "Corners are for homes and watchtowers" if Catalog.is_lot(to) else "Plots are for what grows, and for water"
		return false
	var trial := _bays.duplicate(true)
	trial.erase(str(from))
	trial[str(to)] = held
	if Catalog.hindered(kind, to, trial) or Catalog.hindered("", to, trial):
		last_error = "The way into the garage has to stay clear"
		return false
	# Moving the garage must not shut a plot that already has something on it.
	if kind == "garage":
		for pair: Array in [[0, 12], [3, 14], [5, 15]]:
			if to == pair[0] and trial.has(str(pair[1])):
				last_error = "The way into the garage has to stay clear"
				return false
	return true


func can_set_branch(bay: int, branch: String) -> bool:
	last_error = ""
	var held := bay_of(bay)
	if held.is_empty():
		last_error = "Nothing stands there"
		return false
	var kind := String(held.get("kind", ""))
	if not Catalog.has_branch(kind):
		last_error = "This bay has no specialization"
		return false
	if int(held.get("tier", 1)) < Catalog.BRANCH_FROM:
		last_error = "Reach level %d first" % Catalog.BRANCH_FROM
		return false
	if not Catalog.branch_ok(kind, branch):
		last_error = "Unknown specialization"
		return false
	if String(held.get("branch", "")) == branch:
		last_error = "That is already chosen"
		return false
	return true


func branch_of(kind: String) -> String:
	for key: String in _bays:
		var row: Dictionary = _bays[key]
		if String(row.get("kind", "")) == kind:
			return String(row.get("branch", ""))
	return ""


func bay_branch(i: int) -> String:
	return String(bay_of(i).get("branch", ""))


## The most Hardware in it.
func vault_shelf() -> int:
	return int(Catalog.branch_stat("vault", "shelf", maxi(1, tier_of("vault")), branch_of("vault"), 80.0))


## And the most Scrap.
func vault_room() -> int:
	return int(Catalog.branch_stat("vault", "room", maxi(1, tier_of("vault")), branch_of("vault"), 800.0))


func _pay(hardware: int, scrap: int) -> bool:
	if hardware <= 0 and scrap <= 0:
		return true
	if trade == null:
		last_error = "No wallet"
		return false
	var money: Vector2i = trade.within_reach()
	if money.x < hardware:
		last_error = "Need %d hardware" % hardware
		return false
	if money.y < scrap:
		last_error = "Need %d scrap" % scrap
		return false
	return trade.pay(hardware, scrap)
