extends "res://scripts/play.gd"

## The shared open world: WorldField's sixteen kilometres of valley, mountains, desert and
## coast, with one set of zombies for everyone in it.
##
## The scene floats: every kilometre or so its origin moves to where the player is, so what is
## near them stays exact. Everything sent to other games is in shared world places instead.
## `_frame` is the difference; see live_zone.gd.
##
## One player's game (the keeper) moves the zombies and sends them to the others, who send
## back their hits. Each player's own game keeps that player's health. If the keeper leaves
## or goes quiet, the next player in line carries on with the zombies they already see. A
## takeover raises the term, and everyone follows the highest term, so there is only ever one.

const Shield := preload("res://scripts/riot_shield.gd")
const Aim := preload("res://scripts/aim_use.gd")
const Held := preload("res://scripts/coop/held_infected.gd")
const LiveZone := preload("res://scripts/world_gen/live_zone.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Worth := preload("res://scripts/world_gen/place_worth.gd")
const NightLights := preload("res://scripts/world_gen/night_lights.gd")
const FieldHud := preload("res://scripts/world_gen/field_hud.gd")
const LiveSocial := preload("res://scripts/live_social.gd")
const LivePings := preload("res://scripts/live_pings.gd")
const PlayerEmotes := preload("res://scripts/player_emotes.gd")
const SquadHud := preload("res://scripts/squad_hud.gd")
const SquadDbno := preload("res://scripts/squad_dbno.gd")
const CampSupplies := preload("res://scripts/world_gen/camp_supplies.gd")
const LootCrates := preload("res://scripts/world_gen/world_loot_crates.gd")
const InteractiveProps := preload("res://scripts/world_gen/interactive_props/world_interactive_props.gd")
const SharedProps := preload("res://scripts/coop/shared_props.gd")
const NoFakeProps := preload("res://scripts/world_gen/no_fake_props/no_fake_props.gd")
const SearchableWrecks := preload("res://scripts/world_gen/searchable_wrecks.gd")
const Landmarks := preload("res://scripts/world_gen/horizon_landmarks.gd")
const Mends := preload("res://scripts/coop/mends.gd")
const StashLockers := preload("res://scripts/world_gen/poi_stash_locker.gd")
const WorldEvents := preload("res://scripts/world_gen/world_events.gd")
const PublicWorldEvents := preload("res://scripts/world_gen/public_world_events.gd")
const PoiGenerators := preload("res://scripts/world_gen/poi_generators.gd")
const ExtractBeacons := preload("res://scripts/world_gen/poi_extract_beacons.gd")
const WeaponBenches := preload("res://scripts/world_gen/world_weapon_bench.gd")
const MeleeFinds := preload("res://scripts/world_gen/melee_finds.gd")
const SharedNoise := preload("res://scripts/coop/shared_noise.gd")
const News := preload("res://scripts/world_gen/world_news.gd")
const OldCamps := preload("res://scripts/world_gen/old_camps.gd")
const VehicleFittings := preload("res://scripts/vehicle_gear/vehicle_fittings.gd")
const Hideouts := preload("res://scripts/hideouts/hideouts.gd")
const MilestoneWatch := preload("res://scripts/milestone_watch.gd")
const Wallet := preload("res://scripts/world_gen/wallet.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const InteractPrompt := preload("res://scripts/hud/interact_prompt.gd")
const DropView := preload("res://scripts/world_gen/world_drop_view.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const Hordes := preload("res://scripts/world_gen/hordes/hordes.gd")
const HordeView := preload("res://scripts/world_gen/hordes/horde_view.gd")
const PackedView := preload("res://scripts/world_gen/hordes/packed_view.gd")
const Traces := preload("res://scripts/player_traces.gd")
const PackLife := preload("res://scripts/world_gen/pack_life.gd")
const SupplyRun := preload("res://scripts/supply_run.gd")
const SupplyView := preload("res://scripts/supply_run_view.gd")
const StockKeeper := preload("res://scripts/world_gen/stock/stock_keeper.gd")
const DropLoot := preload("res://scripts/world_gen/supply_drops/drop_loot.gd")
const Waypoints := preload("res://scripts/region_waypoints.gd")
const TunnelVaults := preload("res://scripts/world_gen/tunnel_vaults/tunnel_vaults.gd")
const VaultSites := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const TunnelTransit := preload("res://scripts/tunnel_transit/tunnel_transit.gd")
const Buggy := preload("res://scripts/vehicles/drivable_buggy.gd")
const Aircraft := preload("res://scripts/aircraft/world_aircraft.gd")
const Highway := preload("res://scripts/vehicles/highway_buggies.gd")
const Logistics := preload("res://scripts/vehicles/vehicle_logistics.gd")
const Regions := preload("res://scripts/world_regions.gd")
const Ambience := preload("res://scripts/region_ambience.gd")
const Fortifications := preload("res://scripts/world_gen/fortification_system.gd")
const FieldKit := preload("res://scripts/tactical_flashlight.gd")
const Throwables := preload("res://scripts/throwables/throwables_manager.gd")
const FieldGear := preload("res://scripts/field_gear/field_gear.gd")
const RadioSystem := preload("res://scripts/world_gen/radio_system.gd")
const SurvivalKit := preload("res://scripts/survival/survival_kit.gd")
const DroppedKits := preload("res://scripts/survival/dropped_kit_system.gd")
const SkillTrees := preload("res://scripts/progression/skill_trees.gd")
const SkillPanel := preload("res://scripts/progression/skill_panel.gd")
const SalvageEye := preload("res://scripts/progression/salvage_eye.gd")
const AcousticsManager := preload("res://scripts/audio/acoustics_manager.gd")
const TacticalCallouts := preload("res://scripts/comms/tactical_callouts.gd")
const StealthKit := preload("res://scripts/stealth/stealth_kit.gd")
const BallisticsManager := preload("res://scripts/ballistics/ballistics_manager.gd")
const WorldHud := preload("res://scripts/hud/world_hud.gd")
const FirstSteps := preload("res://scripts/hud/first_steps.gd")

const PROTOCOL := 1
const FOOTING_LAYER := 1 << 5  # The aim ray in orbit_camera.gd leaves this one out.
# Positions this far from the planet's centre are only exact to about 2 mm, so bodies need
# more room than the default or they catch on level ground.
const COLLISION_MARGIN := 0.006
const SEND_EVERY := 0.1
const QUIET_LIMIT := 4.0
const MAX_ACTIVE := 34
const MAX_ID := 1000000000
const ACTIVE_ALONE := 20
const ACTIVE_EACH := 5  # More zombies for every extra survivor.
const WAKE_RANGE := 125.0
const SLEEP_RANGE := 175.0
const CLEAR_TIME := 60.0
const CLEAR_RANGE := 55.0
const MAX_HIT := 40.0
const MAX_BITE := 60.0
const REVIVE_TIME := WorldNet.REVIVE_TIME
const REVIVE_RANGE := 2.2
const REVIVE_HEALTH := 40.0
const Lift := preload("res://scripts/coop/lift.gd")
const HELP_RANGE := WorldNet.HELP_RANGE
const BLEED_TIME := WorldNet.DOWNED_RESPAWN
const GIVE_UP_AFTER := 1.5
const SET_DOWN_TIME := 0.7
const PROGRESS := "user://world_progress.cfg"
const WORLD_EDGE := 60000.0  # Nobody's zombie is further out than this.
const GROUND_EVERY := 0.15
const STROLL_FROM := 40.0  # Metres. A slow step is less than a pixel from here, so two are taken as one.
const UNSEEN_FAR := 40.0  # Behind the camera and further than this, less often still.
const UNSEEN_FROM := 12.0  # Metres. One behind the camera moves its limbs less often from here.
const UNSEEN_NEAR := 3.0  # And no more than thirty times a second from here, however fast the game runs.
const POSED_WHOLE := 10.0  # Nearer than this, everyone in view is posed as often as sixty times a second.
const SCAN_EVERY := 0.1  # how far off each body is
const KEY_EVERY := 1.0 / 20.0  # The prompts, while nobody touches the key.
const FAR_EVERY := 0.1  # What stands too far off for anyone to see it move.
const LEDGER_EVERY := 0.1  # For the career, the skills and the wallet.
const VEHICLE_SIGHT := 900.0
const PARKED_SIGHT := 320.0
const CLOCK_SLACK := 0.6  # Seconds. Less than this is only the network, and the sun may not jitter.
const TOUGHNESS := {Zombie.Kind.WALKER: 3.0, Zombie.Kind.RUNNER: 2.4, Zombie.Kind.BRUTE: 13.0}
const PACE := {Zombie.Kind.WALKER: 2.3, Zombie.Kind.RUNNER: 4.9, Zombie.Kind.BRUTE: 2.0}

var _view: Viewport
var _msaa_before := Viewport.MSAA_DISABLED
var zone: Node3D
var is_keeper := false
var _keeper := 0
var _term := 0
var _quiet := 0.0
var _zombies: Dictionary = {}  # id -> zombie
var _next_id := 1
var _packs: Array[Dictionary] = []
var hordes: Hordes
var packed_view: PackedView
var horde_view: HordeView
var _pack_clock := 0.0
var _send_clock := 0.0
var _deaths: Array = []
var _swings: Dictionary = {}
var _pending_hits: Dictionary = {}
var _hit_clock := 0.0
var _hit_window: Dictionary = {}
var _names: Dictionary = {}
var _bleed_left := 0.0
var _rise_ok := 0
var _revive_left := REVIVE_TIME
var _revive_wait := 0.0
var _refill_wait := 0.0
var _prompt: LootHud  # The voice of the world itself in the shared prompt.
var _footing: StaticBody3D
var _run: SupplyRun  # Only in the game that runs the world.
var _run_clock := 0.0
var _run_view: SupplyView
var _waypoints: Waypoints
var vaults: TunnelVaults  # Where everybody arrives.
var tunnel_transit: TunnelTransit  # Public pod rides between stations.
var _runs_done := 0
var _travel_wait := 0.0
var lift: Lift  # Carrying each other when down.
var _reviving := 0  # Who this player is helping up.
var _set_down_left := 0.0
var _carried_for := 0.0
var _was_down: Dictionary = {}  # id -> [last survivor seen helping them or 0, when]
var _last_tick := 0
var mends: Mends
var buggies: Dictionary = {}  # id -> buggy
var aircraft: Aircraft
var water: Node3D
var logistics: Logistics  # Trunks, fuel cans and repair kits.
var _road_hit: Dictionary = {}
var _ride_lock := false
var _culler: Node
var _scan_wait := 0.0
var _key_wait := 0.0
var _key_held := false  # The key was down when the prompts were last asked.
var _key_at := Vector3.INF  # Where the player stood then.
var _far_waits: Dictionary[StringName, float] = {}  # What each quiet part of the world is owed.
var _ledger_wait := 0.0
var _ledger_turn := 0
var _trade_wait := 0.0
var _frame := Vector3.ZERO
var _ground_wait := 0.0
var _marks_before: Array[Vector3] = []
var _lamps_lit := false
var field_hud: FieldHud
var night_lights: NightLights
var loot: LootCrates
var vehicle_gear: Node  # Winches and roof lights.
var part_carrier: Node3D  # Parts for vehicles in the hands: vehicle_gear/part_carrier.gd.
var propane: Node3D  # Tanks, grills and racks: flamethrower/propane_tanks.gd.
var props: InteractiveProps
var no_fake: NoFakeProps
var shared_props: SharedProps
var wrecks: SearchableWrecks
var landmarks: Landmarks
var stash: StashLockers
var social: LiveSocial
var live_pings: LivePings
var player_emotes: PlayerEmotes
var squad_hud: SquadHud
var squad_dbno: SquadDbno
var forts: Fortifications
var field_kit: FieldKit
var radio: RadioSystem
var survival: SurvivalKit
var water_spots: Node3D
var friend_aid: Node
var dropped_kits: DroppedKits
var acoustics: AcousticsManager
var callouts: TacticalCallouts
var stealth: Node
var _flare_ok: Dictionary = {}  # id -> when their next flare may come
var _events: WorldEvents
var public_events: PublicWorldEvents
var bounties: Node3D
var survivors: Node3D
var stories: Node3D
var settlements: Node3D
var poi_gens
var extract_beacons
var benches
var fittings: VehicleFittings
var hideouts: Hideouts
var trading: Wallet  # Hardware, Scrap and goods, for every reward and price.
var bunkers  # The vaults under the landmarks.
var throwables: Throwables
var skill_trees: SkillTrees
var skill_panel: SkillPanel
var salvage_eye: SalvageEye
var player_bases: Node3D
var wildlife: Node3D
var fishing: Node3D
var locks: Node3D
var holdouts: Node3D
var supply_drops: Node3D
var stock: StockKeeper  # What is left in all that can be opened.
var matches: Node3D
var swaps: Node
var fights: Node
var _key_users: Array[Object] = []
var _had_screen := false
var _urgent := false  # What the prompt says now is for reviving and the like, and nothing else gets the key.
var _supply_table: Node3D
var raids: Node
var noise: SharedNoise
var arenas: Node3D
var _drop_view: DropView
var _claim_wait := 0.0
var _zombie_kills := 0
var _drops_claimed := 0
var _board: Dictionary = {}  # id -> scoreboard row
var _saw_feed := false
var _seen_peers: Dictionary = {}
var _career_crates: Dictionary = {}
var _career_wrecks: Dictionary = {}
var _career_public_event := false
var _skill_boxes: Dictionary = {}
var _skill_vaults: Dictionary = {}
var _skill_raids := 0
var _skill_extracts := 0
var _skill_forts := 0
var _skill_seeded := false
var _skill_public := false
var hud: WorldHud
var first_steps: Node  # Only for a new player.


func _ready() -> void:
	add_to_group(InteractPrompt.HOST)
	for spot in _pack_spots():
		_packs.append({"at": Vector3(spot[0], spot[1], spot[2]), "spread": spot[3], "count": spot[4], "left": 0, "rest": 0.0, "awake": false})
	_events = WorldEvents.new()
	_packs.append_array(Hordes.rows())
	_packs.append(PublicWorldEvents.new().pack_row())
	_events.append_hotspot_packs(_packs)
	super._ready()
	Joining.beat(0.64)
	player.safe_margin = COLLISION_MARGIN
	_build_footing()
	player.manual_respawn = true
	player.downed_crawl = true
	player.enable_field_moves()
	player.match_hit = _on_player_hit
	player.net_shot.connect(_on_own_shot)
	var warmup := preload("res://scripts/zombie_warmup.gd").new()
	warmup.raiders = true
	warmup.lamp_on = player
	warmup.watch = preload("res://scripts/paint_watch.gd").new()
	add_child(warmup.watch)
	add_child(warmup)
	player.camera_rig.yaw = _arrival_yaw()
	player.look_yaw = player.camera_rig.yaw
	_build_prompt()
	var ambience := Ambience.new()
	ambience.setup(zone, player)
	add_child(ambience)
	add_child(preload("res://scripts/hud/aim_glow.gd").new())
	_run_view = SupplyView.new()
	_run_view.zone = zone
	_run_view.player = player
	_run_view.body_of = func(id: int) -> Node3D: return remotes.get(id)
	_run_view.name_of = _survivor_name
	lift = Lift.new()
	lift.setup(self, player)
	add_child(lift)
	_furnish()
	add_child(_run_view)
	_waypoints = Waypoints.new()
	_waypoints.zone = zone
	add_child(_waypoints)
	# The pod stations are the landmarks. The posts are for a server that has none.
	if not TunnelVaults.are_open():
		_waypoints.build()
	var saved := ConfigFile.new()
	if saved.load(PROGRESS) == OK:
		_runs_done = maxi(0, int(saved.get_value("runs", "done", 0)))
	if Net.is_online():
		Net.peer_joined.connect(_update_net_label)
		Net.peer_joined.connect(_on_peer_joined_feed)
	if Net.using_dedicated:
		Net.snapshot.connect(_on_dedicated_snapshot)
		Net.world_event.connect(_on_dedicated_event)
		Net.set_look_provider(_look)
		mends = Mends.new()
		mends.setup(player, Net.send)
		mends.start()
		_keeper = 1
	elif Net.peers.is_empty():
		_become_keeper()
	Joining.beat(0.92)
	_spawn_buggies()
	if fittings:
		fittings.apply_all()  # Before the trunks are filled again, some of which are bigger for it.
	logistics = Logistics.new()
	logistics.setup(self, zone, player)
	add_child(logistics)
	add_child(stock)  # Last, when all that it looks after is there.
	if props:
		move_child(props, -1)  # It hears the key before the vehicles do.
	_tick_ground()
	Career.ensure_overlay()
	Career.reset_travel()
	if Net.using_dedicated:
		Net.send({"op": "vehicle_hello", "t": "vehicle_hello"})
		Net.send({"op": "fort_hello", "t": "fort_hello"})
	elif Net.is_online():
		Net.send({"t": "fort_hello", "op": "fort_hello"})
	DevMode.begin_open_world(self)
	hud = WorldHud.boot(self)
	first_steps = FirstSteps.boot(self)
	if first_steps:
		add_child(first_steps)
	_culler = preload("res://scripts/world_gen/world_perf_culler.gd").boot(self, player)
	add_child(_culler)
	add_child(preload("res://scripts/hud/idle_layers.gd").new())
	warmup.add_hidden(self)
	Net.world_ready()
	Joining.enter(self)


func _enter_tree() -> void:
	_choose_world(true)
	# Clean edges on far roofs, wires and people. Put back on the way out.
	_view = get_viewport()
	_msaa_before = _view.msaa_3d
	if _msaa_before < Viewport.MSAA_2X:
		_view.msaa_3d = Viewport.MSAA_2X


func _exit_tree() -> void:
	super._exit_tree()
	WorldStimuli.reset()
	Zombie.Wits.Meals.reset()
	_choose_world(false)
	if is_instance_valid(_view) and _msaa_before < Viewport.MSAA_2X and _view.msaa_3d == Viewport.MSAA_2X:
		_view.msaa_3d = _msaa_before
	if Net.peer_joined.is_connected(_update_net_label):
		Net.peer_joined.disconnect(_update_net_label)
	if Net.peer_joined.is_connected(_on_peer_joined_feed):
		Net.peer_joined.disconnect(_on_peer_joined_feed)
	if Net.snapshot.is_connected(_on_dedicated_snapshot):
		Net.snapshot.disconnect(_on_dedicated_snapshot)
	if Net.world_event.is_connected(_on_dedicated_event):
		Net.world_event.disconnect(_on_dedicated_event)
	if skill_trees:
		skill_trees.save()
	if player_bases and player_bases.has_method("save_state"):
		player_bases.save_state()
	DevMode.end_open_world()


## The tables, the way up and the marks on the map belong to the world being played.
func _choose_world(live: bool) -> void:
	Regions.live = live
	Boot.flat_world = live
	var other := _marks_before
	_marks_before = Boot.location_marks
	Boot.location_marks = other


func _make_world() -> void:
	zone = LiveZone.new()
	zone.name = "Zone"
	add_child(zone)
	Joining.beat(0.40)
	zone.build()
	Joining.beat(0.48)
	# All of it, before anyone is put down in it.
	var at := _arrival()
	zone.look_from(at.x, at.z)
	zone.hold_solid([Vector2(at.x, at.z)] as Array[Vector2])
	zone.load_all()
	Joining.beat(0.58)
	preload("res://scripts/map_kit.gd").hold_effects(zone)


## What only this world has: the camp's supplies, the lamps after dark, the compass, the
## loot crates and the junk wrecks.
func _furnish() -> void:
	_supply_table = CampSupplies.new()
	add_child(_supply_table)
	_supply_table.global_position = zone.to_global(Places.supplies())
	night_lights = NightLights.new()
	add_child(night_lights)
	night_lights.setup(zone, player)
	preload("res://scripts/world_gen/town_clock.gd").new().setup(zone)
	field_hud = FieldHud.new()
	field_hud.setup(zone, player)
	add_child(field_hud)
	social = LiveSocial.new()
	add_child(social)
	live_pings = LivePings.new()
	live_pings.setup(self, player)
	live_pings.name_of = _local_title
	live_pings.frame_of = func() -> Vector3: return _frame
	add_child(live_pings)
	acoustics = AcousticsManager.new()
	acoustics.setup(self, player)
	acoustics.frame_of = func() -> Vector3: return _frame
	add_child(acoustics)
	callouts = TacticalCallouts.new()
	callouts.setup(self, player)
	callouts.name_of = _local_title
	callouts.frame_of = func() -> Vector3: return _frame
	add_child(callouts)
	squad_dbno = SquadDbno.new()
	squad_dbno.setup(self, player)
	if "--squad-dbno" in OS.get_cmdline_args() or "--squad-dbno" in OS.get_cmdline_user_args():
		squad_dbno.force_squad = true
	add_child(squad_dbno)
	squad_hud = SquadHud.new()
	squad_hud.setup(self, player)
	add_child(squad_hud)
	player_emotes = PlayerEmotes.new()
	player_emotes.setup(self, player)
	add_child(player_emotes)
	forts = Fortifications.new()
	forts.setup(self, player, zone)
	add_child(forts)
	_give_field_kit()
	_run_view.top = FieldHud.BELOW
	Joining.beat(0.70)
	stock = StockKeeper.boot(self, zone, player)
	loot = LootCrates.new()
	loot.setup(zone, player)
	add_child(loot)
	var finds := MeleeFinds.new()
	finds.setup(zone, player, loot)
	add_child(finds)
	add_child(preload("res://scripts/world_gen/buried_stashes.gd").boot(zone, player))
	props = InteractiveProps.new()
	props.setup(zone, player)
	props.hurt = _on_player_hit
	add_child(props)
	no_fake = NoFakeProps.new()
	no_fake.setup(zone, player, loot)
	no_fake.props = props
	add_child(no_fake)
	for barrel in props.barrels:
		barrel.burst.connect(func(gone: Node3D) -> void: no_fake.blast(gone.aim_center(), InteractiveProps.BLAST_RADIUS))
	wrecks = SearchableWrecks.new()
	wrecks.setup(zone, player)
	wrecks.loot = loot
	add_child(wrecks)
	Joining.beat(0.75)
	landmarks = Landmarks.new()
	landmarks.setup(zone, player)
	landmarks.no_fake = no_fake
	add_child(landmarks)
	poi_gens = PoiGenerators.new()
	poi_gens.setup(zone, player)
	add_child(poi_gens)
	night_lights.feed = poi_gens.feed
	stash = StashLockers.new()
	stash.setup(zone, player)
	stash.generators = poi_gens
	add_child(stash)
	extract_beacons = ExtractBeacons.new()
	extract_beacons.setup(zone, player)
	extract_beacons.stash = stash
	add_child(extract_beacons)
	benches = WeaponBenches.new()
	benches.setup(zone, player)
	benches.generators = poi_gens
	add_child(benches)
	trading = Wallet.new()
	trading.setup(self, zone, player)
	add_child(trading)
	fittings = VehicleFittings.new()
	fittings.setup(self, stash._slot_key())
	add_child(fittings)
	hideouts = Hideouts.new()
	hideouts.setup(self, zone, player, stash._slot_key())
	hideouts.changed.connect(func() -> void: field_hud.bases = hideouts.markers().filter(func(row: Dictionary) -> bool: return row["claimed"]))
	add_child(hideouts)
	var milestones := MilestoneWatch.new()
	milestones.setup(self, player)
	add_child(milestones)
	var had := OldCamps.carry_over(stash._slot_key(), stash, fittings, trading)
	if not had.is_empty():
		News.over(&"old_camps", "The claimable camps are gone", OldCamps.words(had))
	bunkers = preload("res://scripts/world_gen/bunker_vaults/bunker_vaults.gd").raise(self, zone, player)
	Joining.beat(0.80)
	throwables = Throwables.install(self, zone, player)
	preload("res://scripts/world_gen/density/world_density_manager.gd").install(self, zone, player)
	var beside := preload("res://scripts/world_gen/props/roadside_live.gd").new()
	beside.setup(zone, player, no_fake, props)
	add_child(beside)
	var blinds := preload("res://scripts/world_gen/detour_blinds.gd").new()
	blinds.setup(zone, no_fake)
	add_child(blinds)
	_drop_view = DropView.new()
	_drop_view.zone = zone
	_drop_view.player = player
	add_child(_drop_view)
	add_child(preload("res://scripts/world_gen/world_news.gd").new())
	public_events = PublicWorldEvents.new()
	public_events.setup(zone, player, self)
	add_child(public_events)
	radio = RadioSystem.new()
	radio.setup(self, player, zone)
	add_child(radio)
	survival = SurvivalKit.new()
	survival.setup(self, player, zone)
	add_child(survival)
	water_spots = preload("res://scripts/survival/water_spots.gd").new()
	water_spots.setup(self, player, zone)
	add_child(water_spots)
	friend_aid = preload("res://scripts/survival/friend_aid.gd").new()
	friend_aid.setup(self, player)
	add_child(friend_aid)
	dropped_kits = DroppedKits.boot(self, zone, player)
	add_child(dropped_kits)
	stealth = StealthKit.install(self, zone, player)
	player.takedown = stealth.takedown
	BallisticsManager.install(self, player)
	add_child(preload("res://scripts/world_gen/poi_interiors/poi_interiors_manager.gd").boot(zone, player, loot))
	add_child(preload("res://scripts/world_gen/storm_drains/storm_drains.gd").boot(self, zone, player))
	vaults = TunnelVaults.boot(self, zone, player)
	add_child(vaults)
	tunnel_transit = TunnelTransit.boot(self, zone, player)
	add_child(tunnel_transit)
	preload("res://scripts/world_gen/destruction/world_destruction.gd").install(self, zone, player)
	shared_props = SharedProps.new()
	shared_props.setup(self, zone)
	add_child(shared_props)
	supply_drops = preload("res://scripts/world_gen/supply_drops/supply_drops_manager.gd").boot(self, zone, player, loot, trading)
	add_child(supply_drops)
	Joining.beat(0.84)
	raids = preload("res://scripts/world_gen/coop_raids/coop_raids.gd").boot(self, zone, player)
	add_child(raids)
	add_child(preload("res://scripts/weapon_mods/weapon_mod_system.gd").boot(self, zone, player))
	add_child(preload("res://scripts/raiders/raider_manager.gd").boot(self, zone, player))
	vehicle_gear = preload("res://scripts/vehicle_gear/vehicle_gear_manager.gd").boot(self, zone, player)
	add_child(vehicle_gear)
	add_child(preload("res://scripts/world_gen/weekly_modifiers.gd").boot(self))
	add_child(preload("res://scripts/world_gen/globe_heatmaps.gd").boot(self, zone))
	preload("res://scripts/fire_grid/fire_grid_system.gd").install(self, zone, player)
	preload("res://scripts/wildfire/wildfire_view.gd").install(self, zone, player)
	add_child(BurningInfected.boot(player))
	propane = preload("res://scripts/flamethrower/propane_tanks.gd").boot(self, zone, player)
	add_child(propane)
	preload("res://scripts/stuck_arrows.gd").boot(self, player)
	part_carrier = preload("res://scripts/vehicle_gear/part_carrier.gd").boot(self, player)
	add_child(part_carrier)
	add_child(preload("res://scripts/siege_tactics/siege_tactics_manager.gd").boot(self, zone, player))
	add_child(preload("res://scripts/aerial_gear/aerial_gear_manager.gd").boot(self, zone, player))
	skill_trees = SkillTrees.boot(self, player)
	add_child(skill_trees)
	skill_panel = SkillPanel.new()
	skill_panel.setup(self, skill_trees, player)
	add_child(skill_panel)
	salvage_eye = SalvageEye.new()
	salvage_eye.setup(self, player)
	add_child(salvage_eye)
	var tracks := preload("res://scripts/progression/animal_tracks.gd").new()
	tracks.setup(self, player)
	add_child(tracks)
	skill_trees.apply_to_player(player)
	if not skill_trees.changed.is_connected(player._on_skills_changed):
		skill_trees.changed.connect(player._on_skills_changed)
	player_bases = preload("res://scripts/player_bases/player_bases_manager.gd").boot(self, zone, player)
	hordes = Hordes.new()
	hordes.setup(self, zone)
	hordes.generators = poi_gens
	hordes.built = player_bases.inside
	hordes.bases = player_bases.watch.attacks.open_bases
	hordes.join_attack = player_bases.watch.attacks.join
	hordes.homes = func() -> Array: return player_bases.watch.attacks.bases.call().values().map(func(base: Node3D) -> Vector3: return base.core_at())
	hordes.moved_in = func(house: RefCounted) -> void: stock.rules.fill(stock.rules.key_of(house.bag))
	horde_view = HordeView.new()
	var told := func() -> Variant: return hordes.pack_rows() if is_keeper and not Net.using_dedicated else hordes.told
	horde_view.setup(zone, told)
	add_child(horde_view)
	packed_view = PackedView.new()
	packed_view.setup(self, zone, player, told)
	add_child(packed_view)
	arenas = preload("res://scripts/mmo_arenas/mmo_arena_manager.gd").boot(self, zone, player, trading)
	add_child(arenas)
	Joining.beat(0.88)
	water = preload("res://scripts/water/coastal_waters.gd").boot(self, zone, player)
	add_child(preload("res://scripts/storm_hazards/storm_hazard_manager.gd").boot(self, zone, player))
	locks = preload("res://scripts/locks/lock_work.gd").boot(self, player)
	add_child(locks)
	locks.picked.connect(func(grade: int, at: Vector3) -> void: SkillTrees.practise("lock", grade, at))
	fishing = preload("res://scripts/fishing/fishing.gd").boot(self, zone, player)
	add_child(fishing)
	wildlife = preload("res://scripts/wildlife/wildlife_manager.gd").boot(self, zone, player)
	add_child(wildlife)
	add_child(preload("res://scripts/black_market/black_market.gd").boot(self, zone, player))
	bounties = preload("res://scripts/bounties/bounties.gd").boot(self, zone, player)
	add_child(bounties)
	survivors = preload("res://scripts/survivors/survivors.gd").boot(self, zone, player)
	add_child(survivors)
	stories = preload("res://scripts/missions/stories.gd").boot(self, zone, player)
	add_child(stories)
	settlements = preload("res://scripts/settlements/settlements.gd").boot(self, zone, player)
	add_child(settlements)
	holdouts = preload("res://scripts/poi_holdouts/poi_holdouts_manager.gd").boot(self, zone, player)
	add_child(holdouts)
	add_child(preload("res://scripts/progression/trip.gd").boot(self, zone, player, trading))
	matches = preload("res://scripts/matches/matches_manager.gd").boot(self, zone, player)
	add_child(matches)
	swaps = preload("res://scripts/trade/swaps.gd").boot(self, zone, player)
	add_child(swaps)
	matches.swaps = swaps
	fights = preload("res://scripts/coop/open_fights.gd").boot(self, player)
	add_child(fights)
	aircraft = Aircraft.new()
	aircraft.setup(self, zone, player)
	add_child(aircraft)
	preload("res://scripts/anim_action_mocap.gd").follow_searches(self, player)
	if _full_map:
		_full_map.play_root = self
	if _corner_map:
		_corner_map.play_root = self


## The flashlight and the flares, and who has a grapple. Nothing in the camp draws zombies to it.
func _give_field_kit() -> void:
	WorldStimuli.reset()
	Zombie.Wits.Meals.reset()
	WorldStimuli.hushed = zone.in_camp
	# In a bunker or a drain it is dark at noon as well.
	noise = SharedNoise.new(zone)
	WorldStimuli.told = func(kind: int, at: Vector3, radius: float, seconds: float, id: int) -> void:
		if Net.is_online() and not is_keeper:
			noise.send(kind, at, radius, seconds, id, player)
	WorldStimuli.buried = func(at: Vector3) -> bool:
		var spot: Vector3 = zone.to_local(at)
		return spot.y < zone.height_at(spot.x, spot.z) - 1.0
	field_kit = FieldKit.new()
	field_kit.world = self
	field_kit.chat_has_key = func() -> bool: return _world_chat != null and _world_chat.active
	field_kit.ground = func(at: Vector3) -> float:
		var spot: Vector3 = zone.to_local(at)
		return zone.global_position.y + zone.height_at(spot.x, spot.z)
	field_kit.flare_thrown.connect(func(from: Vector3, velocity: Vector3) -> void:
		if Net.is_online():
			Net.send({"t": "ow_flare", "p": WorldNet.pack_vec3(from + _frame), "v": WorldNet.pack_vec3(velocity)}))
	player.add_child(field_kit)
	player.grapple.owned = func() -> bool: return FieldGear.has(self, FieldGear.GRAPPLE)
	player.grapple.missing = func() -> void: logistics.hud.toast(FieldGear.where(FieldGear.GRAPPLE), Color("AEBBC9"))


func _accept_flare(from: int, data: Dictionary) -> void:
	var friend: Node3D = remotes.get(from)
	var now := Time.get_ticks_msec()
	if field_kit == null or friend == null or not friend.got_state or friend.is_down() or now < int(_flare_ok.get(from, 0)):
		return
	var spot := WorldNet.vec3(data.get("p")) - _frame
	var velocity := WorldNet.vec3(data.get("v"))
	if not spot.is_finite() or not velocity.is_finite() or spot.distance_to(friend.global_position) > 8.0:
		return
	_flare_ok[from] = now + 2500
	field_kit.put_flare(spot, velocity.limit_length(25.0))


func _pack_spots() -> Array[Array]:
	return Places.packs()


## Down in the tunnels, but for a server from before they were dug.
func _arrival() -> Vector3:
	return VaultSites.arrival(Net.slot) if TunnelVaults.are_open() else Places.arrival(Net.slot) + Vector3.UP * 0.05


func _initial_spawn() -> Vector3:
	return zone.to_global(_arrival())


## Along the hub, or towards the town hall and the water tower.
func _arrival_yaw() -> float:
	return 0.0 if TunnelVaults.are_open() else PI * 0.3


func _place_offset() -> void:
	pass # _initial_spawn already keeps new arrivals apart.


func _look() -> Dictionary:
	var look := super._look()
	look["name"] = Account.player_name if Account.signed_in else ""
	return look


# Who runs the zombies

func _become_keeper() -> void:
	is_keeper = true
	_keeper = Net.local_id
	_term += 1
	_quiet = 0.0
	_pending_hits.clear()
	_deaths.clear()
	_run = SupplyRun.new()
	_run.adopt(_run_view.state)
	if _events == null:
		_events = WorldEvents.new()
		_events.append_hotspot_packs(_packs)
	if _drop_view:
		_events.adopt_drop(_drop_view.state)
		_events.adopt_hot(_drop_view.hot, _packs)
	if poi_gens:
		poi_gens.follow(poi_gens.pack())
	if extract_beacons:
		extract_beacons.follow(extract_beacons.pack())
	for pack in _packs:
		pack["left"] = 0
	# Carry on with the zombies already on screen.
	for id: int in _zombies.keys():
		var shown: CharacterBody3D = _zombies[id]
		# First, because a zombie's looks come from its name and only one can hold it.
		_retire(shown)
		var live := _make_zombie(id, shown.target_position, false, shown.kind, shown.crawling, shown.get_meta("pack"), shown.pack_state(), shown.target_yaw)
		live.health = maxf(0.1, shown.health)
		if shown.get_meta(&"knows", false):
			live.wits = null
		_next_id = maxi(_next_id, id + 1)
		_packs[live.get_meta("pack")]["left"] += 1
		_packs[live.get_meta("pack")]["awake"] = true
	if holdouts:
		holdouts.take_over()
	if raids:
		raids.take_over()
	if supply_drops:
		supply_drops.take_over()
	if stock:
		stock.take_over()
	if hordes:
		hordes.adopt()
	if player_bases:
		player_bases.watch.take_over()  # After the hordes, some of which are on their way to a base.
	if public_events:
		public_events.take_over()
	if bounties:
		bounties.take_over()
	if survivors:
		survivors.take_over()
	if stories:
		stories.take_over()
	if settlements:
		settlements.take_over()
	if tunnel_transit:
		tunnel_transit.adopt()
	if matches:
		matches.take_over()


func _follow(id: int, term: int) -> void:
	_term = term
	_quiet = 0.0
	if _keeper == id and not is_keeper:
		return
	_keeper = id
	if is_keeper:
		is_keeper = false
		if holdouts:
			holdouts.rules.forget()
		if supply_drops:
			supply_drops.rules.forget()
		if public_events:
			public_events.rules.forget()
		if bounties:
			bounties.rules.forget()
		if survivors:
			survivors.rules.forget()
		if stories:
			stories.rules.forget()
		if settlements:
			settlements.rules.forget()
		if player_bases:
			player_bases.watch.attacks.forget()
		if matches:
			matches.rules.forget()
		for zombie: CharacterBody3D in _zombies.values():
			_retire(zombie)
		_zombies.clear()


## How long to wait before taking over. Earlier arrivals go first.
func _patience() -> float:
	var ahead := 0
	for id: int in Net.peers:
		if id < Net.local_id and id != _keeper:
			ahead += 1
	var gone := _keeper != 0 and not Net.peers.has(_keeper)
	return (0.3 if gone else QUIET_LIMIT) + ahead * 1.5


func _process(delta: float) -> void:
	super._process(delta)
	if player == null or zone == null:
		return
	if Net.using_dedicated:
		_send_hits(delta)
		if mends:
			mends.tick(delta)
	elif is_keeper:
		_keep(delta)
	else:
		_quiet += delta
		if Net.peers.is_empty() or _quiet > _patience():
			_become_keeper()
		_send_hits(delta)
	_catch_fall()
	_tick_place()
	if public_events:
		public_events.tick(delta)
	_tick_own_life(delta)
	if squad_hud:
		squad_hud.tick(delta)
	var riding := _riding()
	if riding:
		# Seats are settled by each buggy. This only keeps a rider from walking off the map.
		player.velocity = Vector3.ZERO
	_key_wait += delta
	if _key_due(riding):
		if riding or _ride_lock:
			_prompt.text = ""
			_urgent = false
			if props:
				# From the seat, a gas pump has a use for the key.
				props.tick(not player.dying and not Boot.map_open and not player.chat_controls_locked, _key_name(), Input.is_action_just_pressed("interact"))
			if _key_users.is_empty():
				_list_key_users()
			for each in _key_users:
				if each != props:
					each.tick(false, "", false)
			Aim.settle(null)
		else:
			_tick_interact(_key_wait)
		_key_wait = 0.0
		riding = _riding()  # The key may have put the player in a seat or out of one.
	_ride_lock = riding
	if _ride_lock:
		_hide_ride_hud()
	_name_survivors()
	_tick_social()
	_mark_fallen()
	_tick_waypoints(delta)
	_scan_wait -= delta
	var scan := _scan_wait <= 0.0
	if scan:
		_scan_wait = SCAN_EVERY
		_ease_far_poses()
	_tick_career(delta, riding)
	_ledger_wait += delta
	var ledger := _ledger_wait >= LEDGER_EVERY
	if ledger:
		# Each of these goes through every crate and wreck there is, so they take turns.
		_ledger_turn = (_ledger_turn + 1) % 3
		_trade_wait += _ledger_wait
		if _ledger_turn == 0:
			_note_career()
		elif _ledger_turn == 1:
			_tick_skills()
	if poi_gens:
		if not Net.using_dedicated and is_keeper:
			for i in poi_gens.tick_fuel(delta):
				poi_gens.toast(i, false)
				if not Net.peers.is_empty():
					Net.send({"t": "poi_gen", "i": i, "on": false, "poi": poi_gens.rows[i]["name"], "gen": poi_gens.pack()})
		_present(&"poi_gens", poi_gens, poi_gens.stirs, delta)
	if extract_beacons:
		if not Net.using_dedicated and is_keeper:
			# Cool-downs still run. Where people stand is only needed while a beacon is live.
			extract_beacons.tick(delta, _extract_bodies() if extract_beacons.any_live() else [])
			_spawn_extract_waves()
		_present(&"extracts", extract_beacons, extract_beacons.stirs, delta)
		if field_hud:
			field_hud.extracts = extract_beacons.map_spots()
	WorldStimuli.darkness = zone.atmosphere.get_light_trigger_factor()
	if trading and ledger and _ledger_turn == 2:
		trading.tick_world(_trade_wait)
		_trade_wait = 0.0
	if ledger:
		_ledger_wait = 0.0
	if scan:
		_count_label.text = "ZOMBIES NEARBY  %d    KILLS  %d" % [_near_count(), player.kills]
	if forts:
		forts.tick(delta)


## The prompts are asked at once when the key goes down, in every frame while it is held and when
## it is let go, and after a jump to another place. In between some twenty times a second is as good
## to the eye.
func _key_due(riding: bool) -> bool:
	var held := Input.is_action_pressed("interact")
	var due := held or _key_held or Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("reload") or riding != _ride_lock or _key_wait >= KEY_EVERY \
			or player.global_position.distance_squared_to(_key_at) > 1.0
	_key_held = held
	if due:
		_key_at = player.global_position
	return due


## Bring a part of the world up to date: in every frame while something in it stirs near the player,
## and otherwise now and then, with all the time that has passed. They take turns.
func _present(what: StringName, part: Node, stirs: bool, delta: float) -> void:
	if not _far_waits.has(what):
		_far_waits[what] = FAR_EVERY * 0.25 * _far_waits.size()
		part.present(delta)
		return
	var owed := _far_waits[what] + delta
	if stirs or owed >= FAR_EVERY:
		part.present(owed)
		owed = 0.0
	_far_waits[what] = owed


func _tick_career(delta: float, riding: bool) -> void:
	var heli: Node3D = aircraft.flown() if riding and aircraft else null
	var buggy: Node3D = _ridden() if riding else null
	if heli:
		Career.travel_mode = "fly"
		Career.note_travel(heli)
	elif buggy:
		Career.travel_mode = "drive"
		Career.note_travel(buggy)
	else:
		Career.travel_mode = ""
	if zone and zone.get("atmosphere") and zone.atmosphere.has_method("is_night") and zone.atmosphere.is_night() and player and not player.dying:
		Career.note_night(delta)


## What was opened, searched and lived through since the last look.
func _note_career() -> void:
	if loot:
		for crate in loot.crates:
			var id := crate.get_instance_id()
			if crate.is_open and not _career_crates.has(id) and not crate.has_meta(StockKeeper.NOT_MINE):
				_career_crates[id] = true
				Career.note_loot("crate")
			elif not crate.is_open:
				_career_crates.erase(id)
	if wrecks:
		for wreck: Dictionary in wrecks.wrecks:
			var node: Node = wreck.get("node")
			if node == null:
				continue
			var id := node.get_instance_id()
			if bool(wreck.get("searched", false)) and not _career_wrecks.has(id) and not node.has_meta(StockKeeper.NOT_MINE):
				_career_wrecks[id] = true
				Career.note_loot("wreck")
			elif not bool(wreck.get("searched", false)):
				_career_wrecks.erase(id)
	if public_events and public_events.phase == PublicWorldEvents.Phase.DONE:
		if not _career_public_event:
			_career_public_event = true
			Career.note_event()
	else:
		_career_public_event = false


func _tick_skills() -> void:
	if skill_trees == null:
		return
	skill_trees.tick_world()
	if not _skill_seeded:
		_skill_seeded = true
		_skill_raids = int(raids.get("completed")) if raids else 0
		_skill_extracts = int(extract_beacons.completed) if extract_beacons else 0
		if forts and forts.get("_placed") is Dictionary:
			_skill_forts = (forts.get("_placed") as Dictionary).size()
		return
	if loot:
		for crate in loot.crates:
			if crate.is_open and _career_crates.has(crate.get_instance_id()) and not crate.has_meta("skill_xp"):
				crate.set_meta("skill_xp", true)
				skill_trees.award("loot")
			elif not crate.is_open:
				crate.remove_meta("skill_xp")
	if wrecks:
		for wreck: Dictionary in wrecks.wrecks:
			var node: Node = wreck.get("node")
			if node == null:
				continue
			if bool(wreck.get("searched", false)) and not node.has_meta("skill_xp") and not node.has_meta(StockKeeper.NOT_MINE):
				node.set_meta("skill_xp", true)
				skill_trees.award("loot")
			elif not bool(wreck.get("searched", false)):
				node.remove_meta("skill_xp")
	if no_fake:
		for box in no_fake.containers:
			var id := box.get_instance_id()
			if bool(box.looted) and not _skill_boxes.has(id) and not box.has_meta(StockKeeper.NOT_MINE):
				_skill_boxes[id] = true
				skill_trees.award("loot")
			elif not box.looted:
				_skill_boxes.erase(id)  # Somebody has filled it again since.
	if bunkers and bunkers.get("rules"):
		var rows: Array = bunkers.rules.rows
		for i in rows.size():
			if int(rows[i].get("phase", 0)) == 3 and not _skill_vaults.has(i):
				_skill_vaults[i] = true
				skill_trees.award("vault")
			elif int(rows[i].get("phase", 0)) != 3:
				_skill_vaults.erase(i)
	if raids and int(raids.get("completed")) > _skill_raids:
		skill_trees.award("raid", int(raids.get("completed")) - _skill_raids)
		_skill_raids = int(raids.get("completed"))
	if extract_beacons and int(extract_beacons.completed) > _skill_extracts:
		skill_trees.award("raid", int(extract_beacons.completed) - _skill_extracts)
		_skill_extracts = int(extract_beacons.completed)
	if public_events and public_events.phase == PublicWorldEvents.Phase.DONE:
		if not _skill_public:
			_skill_public = true
			skill_trees.award("raid")
	else:
		_skill_public = false
	if forts:
		var placed := 0
		if forts.get("_placed") is Dictionary:
			placed = (forts.get("_placed") as Dictionary).size()
		if placed > _skill_forts:
			skill_trees.award("fort", placed - _skill_forts)
			_skill_forts = placed


func _tick_place() -> void:
	var here: Vector3 = zone.to_local(player.global_position)
	# A pod under way needs the ground that it is going to, not the one that it left.
	var ahead := tunnel_transit.ground_ahead() if tunnel_transit else Vector3.INF
	if ahead.is_finite():
		zone.look_from(ahead.x, ahead.z)
	else:
		zone.look_from(here.x, here.z)
	_tick_lamps()


func _ease_far_poses() -> void:
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera else player.global_position
	var ahead := -camera.global_basis.z if camera else Vector3.ZERO
	# From the middle of the picture to its corner, and some more for the width of a body.
	var beside := -1.0
	if camera:
		var tall := tan(deg_to_rad(camera.fov) * 0.5)
		var view := get_viewport().get_visible_rect().size
		beside = cos(minf(atan(tall * Vector2(view.aspect(), 1.0).length()) + 0.35, PI * 0.5))
	# A scope brings them nearer.
	var stroll := STROLL_FROM * (maxf(tan(deg_to_rad(75.0) * 0.5) / tan(deg_to_rad(camera.fov) * 0.5), 1.0) if camera else 1.0)
	# Those of a holdout and the like are in the group only, and the fallen of the packs no longer are.
	var bodies := {}
	for zombie: CharacterBody3D in _zombies.values():
		bodies[zombie] = true
	for zombie in get_tree().get_nodes_in_group(&"zombies"):
		if zombie is Zombie:
			bodies[zombie] = true
	for zombie: Zombie in bodies:
		var pace := Vector2(1, 0) if zombie.dead else _pose_pace(zombie.global_position, eye, ahead, beside)
		zombie.humanoid.pose_every = int(pace.x)
		zombie.humanoid.pose_rate = pace.y
		zombie.far_off = zombie.global_position.distance_to(player.global_position) > stroll
	for id: int in remotes:
		remotes[id].pose_pace = _pose_pace(remotes[id].global_position, eye, ahead, beside)
	for raider: CharacterBody3D in get_tree().get_nodes_in_group(&"raiders"):
		var gap := raider.global_position.distance_to(player.global_position)
		raider.humanoid.pose_every = 1 if gap < 60.0 or raider.dead else (2 if gap < 110.0 else 3)
		raider.humanoid.pose_rate = 0.0 if raider.dead else (60.0 if gap < 25.0 else (40.0 if gap < 60.0 else 0.0))


## How often somebody there is posed: in every so many frames, and at most so many times a second.
func _pose_pace(at: Vector3, eye: Vector3, ahead: Vector3, beside: float) -> Vector2:
	var gap := at.distance_to(player.global_position)
	var every := 1 if gap < 40.0 else (2 if gap < 75.0 else 4)
	# Between two poses a foot is carried along by a pixel or so at these distances.
	# Sixty poses a second is as smooth as a close fight needs, however fast the picture runs.
	var rate := 60.0 if gap < 25.0 else 40.0
	if gap > UNSEEN_NEAR and ahead != Vector3.ZERO:
		# Well behind the camera, where not even its shadow is likely to be in view.
		var out := at - eye
		var facing := out.dot(ahead) / maxf(out.length(), 0.01)
		if facing < beside and gap < POSED_WHOLE:
			rate = 60.0  # Out of the picture to the side, where only its shadow may be seen.
		if facing < -0.1:
			rate = 30.0
			if gap > UNSEEN_FROM:
				rate = 12.0 if gap > UNSEEN_FAR else 20.0
				every = maxi(every, 6 if gap > UNSEEN_FAR else 3)
	return Vector2(every, rate)


func _near_count() -> int:
	var count := 0
	for zombie: Node3D in _zombies.values():
		if not zombie.asleep and zombie.global_position.distance_to(player.global_position) < 90.0:
			count += 1
	return count


# Keeper: packs, targets and snapshots

## Everybody in this world. A pod under way passes far below and wakes nobody, so its riders are
## left out unless they are asked for.
func _bodies(riders := false) -> Array[Node3D]:
	var all: Array[Node3D] = []
	if riders or tunnel_transit == null or not tunnel_transit.has_away(player):
		all.append(player)
	for friend: Node3D in remotes.values():
		if friend.got_state and (riders or friend.pod == null):
			all.append(friend)
	return all


func _standing(body: Node3D) -> bool:
	if matches and matches.busy(body):
		return false
	return player.health > 0.0 if body == player else not body.is_down()


func _keep(delta: float) -> void:
	_pack_clock -= delta
	if _pack_clock <= 0.0:
		_pack_clock = 0.2
		_tick_packs(0.2)
		if hordes:
			hordes.tick(0.2, _people_at(_bodies()))
		for friend: Node3D in remotes.values():
			if friend.got_state and _standing(friend):
				Traces.leave(friend, friend.net_speed, friend.net_sprinting, Variants.facing(friend, self), friend.net_afoot)
		_pick_targets()
	_send_clock -= delta
	if _send_clock <= 0.0 and not Net.peers.is_empty():
		_send_clock = SEND_EVERY
		_send_snapshot()
	_tick_run(delta)
	_tick_events(delta)
	_bind_public_event_pack()


func _tick_packs(step: float) -> void:
	var bodies := _bodies()
	var born := false
	var room := mini(MAX_ACTIVE, ACTIVE_ALONE + ACTIVE_EACH * maxi(bodies.size() - 1, 0))
	for index in _packs.size():
		var pack := _packs[index]
		var gap := INF
		for body in bodies:
			gap = minf(gap, body.global_position.distance_to(zone.to_global(pack["at"])))
		var sleep_at: float = float(pack.get("sleep", SLEEP_RANGE))
		var wake_at: float = float(pack.get("wake", WAKE_RANGE))
		if pack["awake"]:
			if gap > sleep_at:
				_send_to_sleep(index)
			elif pack["left"] <= 0 and pack.get("due", 0) <= 0:
				pack["awake"] = false
				pack["rest"] = WorldEvents.HOTSPOT_COOL if pack.get("hotspot", false) else CLEAR_TIME
				if PackLife.settled(index):
					pack["rest"] = 0.0
					PackLife.settle(pack, 0)
				_note_hotspot_clear(index)
			elif pack.get("due", 0) > 0 and not born and _zombies.size() < room and _ground_ready(pack["at"]):
				# One at a time, so a new pack never costs a slow frame.
				if hordes and hordes.owns(index):
					# So many of a horde are up at once. The others walk behind.
					born = hordes.bring_in(index, _people_at(bodies))
					pack["due"] -= int(born)
				else:
					born = true
					pack["due"] -= 1
					_spawn_from(index)
			continue
		pack["rest"] = maxf(0.0, pack["rest"] - step)
		var settled := PackLife.settled(index)
		if settled:
			PackLife.drift(pack, step)
		if gap < wake_at and pack["rest"] <= 0.0 and pack["count"] > 0 and (not pack.get("met", false) or gap > (PackLife.UNSEEN if settled else CLEAR_RANGE)) and (not settled or PackLife.may_wake(pack)):
			pack["awake"] = true
			pack["met"] = true
			pack["due"] = PackLife.wake(pack, bodies.size()) if settled else int(pack["count"]) if pack.get("horde", false) else roundi(pack["count"] * (1.0 + 0.25 * (bodies.size() - 1)))


func _people_at(bodies: Array[Node3D]) -> Array:
	return bodies.map(func(body: Node3D) -> Vector3: return zone.to_local(body.global_position))


func _send_to_sleep(index: int) -> void:
	var staying := _zombies.values().filter(func(each: Node3D) -> bool: return int(each.get_meta("pack")) == index and Held.stays(each)).size()
	if hordes and hordes.owns(index):
		hordes.put_away(index, staying)
	if PackLife.settled(index):
		PackLife.settle(_packs[index], int(_packs[index]["left"]) - staying + int(_packs[index].get("due", 0)))
	for id: int in _zombies.keys():
		if _zombies[id].get_meta("pack") == index and not Held.stays(_zombies[id]):
			Zombie.Wits.put_away(_zombies[id], _packs[index], zone)
			_retire(_zombies[id])
			_zombies.erase(id)
	_packs[index]["left"] = staying
	_packs[index]["due"] = 0
	_packs[index]["awake"] = false
	_packs[index]["met"] = false


func _spawn_from(index: int) -> void:
	var pack := _packs[index]
	var space := get_world_3d().direct_space_state
	for attempt in 12:
		var out := Vector2.from_angle(randf() * TAU) * sqrt(randf()) * float(pack["spread"])
		var spot: Vector3 = zone.to_global(pack["at"] + Vector3(out.x, 0, out.y))
		var from := Places.rise_from(pack["at"], pack["at"].x + out.x, pack["at"].z + out.y)
		if from == 0.0:
			continue
		var down := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * from, spot - Vector3.UP * 20.0, 1)
		var hit := space.intersect_ray(down)
		# Only open ground will do, not a roof or a car, and nobody rises inside the walls of a base.
		if hit.is_empty() or hit["position"].y - zone.global_position.y > zone.height_at(pack["at"].x + out.x, pack["at"].z + out.y) + 0.3 or player_bases and player_bases.inside(zone.to_local(hit["position"])):
			continue
		var kind := Worth.kind(pack["at"], randf())
		var id := _next_id
		_next_id += 1
		var plan := Variants.arrival(kind, hit["position"] + Vector3.UP * 0.05, zone, pack["at"], float(pack["spread"]), _zombies.values())
		if player_bases and player_bases.inside(zone.to_local(plan["at"])):
			continue  # A sleeper picks its own bed.
		Zombie.Wits.recall(_make_zombie(id, plan["at"], false, kind, plan["variant"] == Variants.CRAWLER, index, Variants.first_state(plan["variant"]), plan["yaw"]), pack, zone)
		pack["left"] += 1
		return


func _make_zombie(id: int, spot: Vector3, mirror: bool, kind: int, crawls: bool, pack: int, state: int = 0, yaw: float = 0.0) -> CharacterBody3D:
	var zombie := CharacterBody3D.new()
	zombie.name = "Zombie%d" % id
	zombie.set_script(Zombie)
	zombie.arena_id = id
	zombie.kind = kind
	zombie.crawling = crawls
	zombie.variant = Variants.of(state)
	zombie.start_state = state
	zombie.replica = mirror
	zombie.position = spot
	zombie.rotation.y = yaw
	zombie.target_position = spot
	zombie.health = TOUGHNESS[kind]
	zombie.full_health = TOUGHNESS[kind]
	zombie.set_meta("pack", pack)
	if not mirror:
		zombie.safe_margin = COLLISION_MARGIN
		zombie.chase_speed = float(Variants.PACE.get(zombie.variant, PACE[kind])) * Zombie.Nature.pace_of(id, kind, zombie.variant) * randf_range(0.95, 1.05)
		zombie.wits = Zombie.Wits.new(zombie)
		zombie.notice_range = 26.0 * PublicWorldEvents.alertness_scale()
		zombie.lose_range = 48.0 * PublicWorldEvents.alertness_scale()
		zombie.home = zone.to_global(_packs[pack]["at"])
		zombie.home_range = float(_packs[pack]["spread"]) + 5.0
		zombie.nav_map = zone.nav_map
		zombie.nav_area = _nav_area_for(_packs[pack]["at"])
		zombie.arena_attack = _on_zombie_attack
		zombie.swung.connect(func() -> void: _swings[id] = true)
	add_child(zombie)
	_zombies[id] = zombie
	return zombie


func _retire(zombie: Node) -> void:
	zombie.remove_from_group("zombies")
	zombie.name = "Gone"
	zombie.queue_free()


## A holdout sends one of its zombies in from here, in world metres.
func raise_held(spot: Vector3, kind: int, pack: int, state := 0) -> CharacterBody3D:
	var id := _next_id
	_next_id += 1
	return _make_zombie(id, zone.to_global(spot), false, kind, false, pack, state)


func hold_ready(spot: Vector3) -> bool:
	return _ground_ready(spot)


## In the camp nobody is hunted, except by the waves of the holdout that is there.
func _is_prey(body: Node3D, held := true) -> bool:
	return not zone.in_camp(body.global_position) or held and holdouts != null and holdouts.rules.presses(zone.to_local(body.global_position))


## Zombies go for the nearest survivor who is standing and outside the camp.
func _pick_targets() -> void:
	var open: Array[Node3D] = []
	var pressed: Array[Node3D] = []
	for body in _bodies():
		if _standing(body) and _is_prey(body, false):
			open.append(body)
		if _standing(body) and _is_prey(body):
			pressed.append(body)
	if survivors:
		open.append_array(survivors.prey())
	if settlements:
		open.append_array(settlements.prey())
	var others: Array[Node3D] = []
	for band in get_tree().get_nodes_in_group(&"raider_manager"):
		others.append_array(band.prey())
	for zombie: CharacterBody3D in _zombies.values():
		var best: Node3D = null
		var best_gap := INF
		var prey := pressed if holdouts != null and holdouts.rules.owns(zombie.arena_id) else open
		for body in prey:
			var gap := body.global_position.distance_squared_to(zombie.global_position)
			# Stay with the same person unless someone else is clearly closer.
			if body == zombie.player:
				gap *= 0.7
			if gap < best_gap:
				best_gap = gap
				best = body
		if zombie.siege != null:
			zombie.player = player_bases.watch.attacks.aim(zombie, open)
			continue
		zombie.player = Variants.prey(zombie, prey, best)
		if zombie.wits:
			zombie.player = zombie.wits.think(prey + others, zombie.player, 0.2)
	get_tree().call_group(&"raider_manager", &"retarget", _zombies)
	for body: Node3D in [player] + remotes.values():
		if body.spraying():
			_hear_shot(body, false)


func _on_own_shot(from: Vector3, ends: Array) -> void:
	if is_keeper and not Net.using_dedicated:
		_hear_shot(player, WeaponBuild.suppressed(player.weapon), player.shot_hush)
		get_tree().call_group(&"raider_manager", &"rounds_past", player, from, ends)


func _hear_shot(by: Node3D, quiet: bool, hush := 1.0) -> void:
	by.set_meta(&"quiet_gun", quiet or Weapons.is_strung(String(by.get("weapon" if by == player else "_weapon"))))  # For the raiders.
	if _standing(by) and not zone.in_camp(by.global_position):
		Variants.hear_shot(_zombies.values(), by, quiet or Weapons.is_strung(String(by.get("weapon" if by == player else "_weapon"))), hush)
		if by != player:  # player.gd reports this player's own.
			WorldStimuli.gunshot(String(by.get("_weapon")), by.global_position, quiet, by, false, hush)


func _on_zombie_attack(target: Node3D, damage: float) -> void:
	if not is_keeper:
		return
	if target == player:
		if not (matches and matches.busy(player)):
			if not player.holds_off(damage):
				player.take_damage(damage)
		return
	if target.has_method("take_bite"):
		target.take_bite(damage)
		return
	for id: int in remotes:
		if remotes[id] == target and not (matches and matches.busy(target)):
			var held: bool = Shield.takes(remotes[id].blocking(), remotes[id], remotes[id].global_basis)
			Net.send_to(id, {"t": "ow_bite", "d": damage, "held": held})


func _send_snapshot() -> void:
	var rows: Array = []
	for id: int in _zombies:
		var zombie: CharacterBody3D = _zombies[id]
		var spot: Vector3 = zone.to_local(zombie.global_position)
		var pace: float = zombie.truly().slide(Vector3.UP).length()
		var flags: int = zombie.pack_state() | int(_swings.has(id)) * Variants.SWINGS | int(zombie.wits == null) * Variants.KNOWS
		rows.append([id, snappedf(spot.x, 0.01), snappedf(spot.y, 0.01), snappedf(spot.z, 0.01), snappedf(zombie.rotation.y, 0.01), snappedf(pace, 0.1), snappedf(zombie.health / zombie.full_health, 0.01), zombie.kind, flags, zombie.get_meta("pack")])
	_swings.clear()
	# Who is held, as pairs: one of the infected and a player.
	var held: Array = []
	for id: int in _zombies:
		var body: Node3D = _zombies[id].held()
		if body:
			held.append_array([id, Net.local_id if body == player else _remote_id(body)])
	# Whoever takes over must know which packs were just cleared.
	var packs: Array = []
	for pack in _packs:
		packs.append([ceili(pack["rest"]), int(pack.get("due", 0)), int(pack["awake"]) | int(pack.get("met", false)) << 1] + PackLife.packed(pack))
	Net.send({"t": "ow_state", "v": PROTOCOL, "term": _term, "z": rows, "held": held, "next": _next_id, "packs": packs, "dead": _deaths.slice(0, 20), "run": _run.pack(), "clock": _clock_to_send(), "cal": Climate.calendar(), "drop": _events.pack_drop() if _events else [], "hot": _events.pack_hot() if _events else [], "gen": poi_gens.pack() if poi_gens else [], "lift": extract_beacons.pack() if extract_beacons else [], "hordes": hordes.pack_rows() if hordes else [], "pods": tunnel_transit.desk.pack() if tunnel_transit else [], "walk": player_bases.watch.attacks.draw.told() if player_bases else []})
	_deaths = _deaths.slice(20)


# Hits

func _on_player_hit(node: Node, amount: float, zone_hit: int) -> bool:
	if player.dying and not player.last_stand or not is_instance_valid(node):
		return false
	if props and props.owns(node):
		props.strike(node, amount, zone_hit)
		return true
	if node.is_in_group("wildlife"):
		return get_node("Wildlife").strike(node, amount, zone_hit)
	if not _zombies.has(node.arena_id):
		return false
	if is_keeper and not Net.using_dedicated:
		var landed := _land_hit(Net.local_id, node.arena_id, amount, zone_hit, node.struck_how, -1, node.hit_round)
		if landed and zone_hit == Zombie.Zone.HEAD:
			WorldSfx.headshot_tick()
		return landed
	var how: int = node.struck_how
	var round: String = node.hit_round
	node.hit_from = player.global_position
	node.hit_by = player.weapon
	node.struck_how = how
	node.hit_round = round
	node.hit_dir = Zombie.blow_dir(player) if zone_hit == Zombie.Zone.MELEE or how > 0 or Weapons.is_melee(player.weapon) else Vector3.ZERO
	var key := [node.arena_id, zone_hit, how, node.foretell(amount, zone_hit), AmmoTypes.code(round)]
	_pending_hits[key] = minf(float(_pending_hits.get(key, 0.0)) + amount, MAX_HIT)
	node.show_hit(zone_hit)
	if zone_hit == Zombie.Zone.HEAD:
		WorldSfx.headshot_tick()
	return true


func _send_hits(delta: float) -> void:
	_hit_clock -= delta
	if _pending_hits.is_empty() or _hit_clock > 0.0 or _keeper == 0:
		return
	_hit_clock = 0.05
	var rows: Array = []
	for key: Array in _pending_hits:
		var said := Zombie.Limbs.packed(key[2], key[3])
		rows.append([key[0], snappedf(_pending_hits[key], 0.001), key[1]] + ([said, key[4]] if key[4] else [said] if said else []))
	_pending_hits.clear()
	if Net.using_dedicated:
		Net.send({"op": "ow_hits", "t": "ow_hits", "h": rows.slice(0, 40)})
	else:
		Net.send_to(_keeper, {"t": "ow_hits", "h": rows.slice(0, 40)})


## `limb` is the one that was hit, see Limbs.word, or -1 for this game to find out by itself.
func _land_hit(by: int, id: int, amount: float, zone_hit: int, how := 0, limb := -1, round := "") -> bool:
	var zombie: CharacterBody3D = _zombies.get(id)
	if zombie == null or not is_finite(amount) or amount <= 0.0:
		return false
	var shooter: Node3D = player if by == Net.local_id else remotes.get(by)
	if shooter and zone_hit != Zombie.Zone.BLAST:
		zombie.hit_from = shooter.global_position
	zombie.hit_by = _weapon_of(by)
	zombie.struck_how = clampi(how, 0, Zombie.Melee.How.BURN)
	zombie.hit_round = round
	zombie.hit_limb = limb
	zombie.hit_dir = Zombie.blow_dir(shooter) if shooter and (zone_hit == Zombie.Zone.MELEE or how > 0 or Weapons.is_melee(zombie.hit_by)) else Vector3.ZERO
	if shooter and not zone.in_camp(shooter.global_position):
		zombie.provoke(shooter)
	if not zombie.take_hit(minf(amount, MAX_HIT), zone_hit):
		return true
	_zombies.erase(id)
	_packs[zombie.get_meta("pack")]["left"] -= 1
	_note_hotspot_clear(int(zombie.get_meta("pack")))
	if by == Net.local_id:
		_count_kill(zone_hit, int(zombie.variant), zombie)
	elif social and not Net.using_dedicated:
		social.push_kind("kill", {"name": _survivor_name(by)})
	if not Net.peers.is_empty():
		_deaths.append([id, by, zone_hit, zombie.death_word()])
		_send_clock = minf(_send_clock, 0.03)
	return true


func _count_kill(zone_hit: int = -1, variant: int = 0, zombie: Node3D = null) -> void:
	if not Net.using_dedicated:
		player.kills += PublicWorldEvents.score_for(1)  # That server keeps the count itself.
		_zombie_kills += 1
		if social:
			social.push_kind("kill", {"name": _local_title()})
	var head: bool = zone_hit == Zombie.Zone.HEAD if zone_hit >= 0 else player._picked_zone == Zombie.Zone.HEAD
	Career.note_kill(player.weapon, head)
	if skill_trees:
		if zone_hit >= 0:
			skill_trees.practice_watch.killed(zombie, zone_hit)
		player.catch_breath(SkillTrees.modifier("kill_stamina_bonus"))
	if trading:
		var night: bool = zone != null and zone.get("atmosphere") != null and zone.atmosphere.has_method("is_night") and zone.atmosphere.is_night()
		trading.note_kill(variant, night)
	if player_bases and zombie:
		player_bases.note_kill(zombie)
	player.confirm_kill.call_deferred()
	if player.last_stand and Net.using_dedicated:
		Net.send({"op": "rise"})
	elif player.last_stand and _can_rise() and not _help_near():
		_rise_ok = Time.get_ticks_msec() + int(WorldNet.LAST_STAND_REST * 1000.0)
		player.revive.call_deferred(REVIVE_HEALTH)  # The shot is not over yet.
		_run_view.announce("BACK ON YOUR FEET", "Last stand", SupplyView.HOME, "revive")


## Last stand, with nobody near to help: a kill gets them up, but not over and over.
func _can_rise() -> bool:
	return Time.get_ticks_msec() >= _rise_ok


func _accept_hits(from: int, data: Dictionary) -> void:
	var rows: Variant = data.get("h")
	if typeof(rows) != TYPE_ARRAY or not remotes.has(from) or remotes[from].is_down() and not remotes[from].stands_last():
		return
	var now := Time.get_ticks_msec()
	var window: Array = _hit_window.get(from, [now, 0])
	if now - int(window[0]) > 1000:
		window = [now, 0]
	for row: Variant in rows:
		if window[1] >= 90:
			break
		if not (_numbers(row, 3) or _numbers(row, 4) or _numbers(row, 5)) or int(row[2]) < 0 or int(row[2]) > Zombie.Zone.HELMET:
			continue
		window[1] += 1
		var said := int(row[3]) if row.size() > 3 else 0
		_land_hit(from, int(row[0]), float(row[1]), int(row[2]), Zombie.Limbs.how_in(said), Zombie.Limbs.limb_said(said), AmmoTypes.in_code(row[4]) if row.size() > 4 else "")
	_hit_window[from] = window


static func _numbers(row: Variant, count: int) -> bool:
	if typeof(row) != TYPE_ARRAY or row.size() != count:
		return false
	for value: Variant in row:
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)):
			return false
	return true


# Everyone else: draw what the keeper sends

func _on_net_message(from: int, data: Dictionary) -> void:
	if not Net.peers.has(from):
		return
	match String(data.get("t", "")):
		"ow_state":
			_accept_state(from, data)
		"ow_hits":
			if is_keeper:
				_accept_hits(from, data)
		"ow_bite":
			var damage := float(data.get("d", 0.0))
			if from == _keeper and is_finite(damage) and damage > 0.0 and data.get("held") == true:
				player.feel_block(minf(damage, MAX_BITE))
			elif from == _keeper and is_finite(damage) and damage > 0.0:
				player.take_damage(minf(damage, MAX_BITE))
		"ow_revive":
			if player.dying and remotes.has(from) and not remotes[from].is_down() and remotes[from].global_position.distance_to(player.global_position) < REVIVE_RANGE + 1.5:
				player.revive(REVIVE_HEALTH)
				_run_view.announce("BACK ON YOUR FEET", "%s revived you" % _survivor_name(from), SupplyView.HOME, "revive")
		"ow_treat":
			if friend_aid:
				friend_aid.hear(from, data)
		"ow_run":
			if is_keeper and remotes.has(from) and remotes[from].got_state:
				_handle_run(from, String(data.get("do", "")), zone.to_local(remotes[from].global_position), not remotes[from].is_down())
		"ow_wild", "ow_wild_do":
			if wildlife and not Net.using_dedicated:
				wildlife.share.accept(from, data)
		"ow_claim":
			if is_keeper and remotes.has(from) and remotes[from].got_state:
				_handle_claim(from, zone.to_local(remotes[from].global_position), not remotes[from].is_down())
		"ow_dogs":
			if wildlife and not Net.using_dedicated:
				wildlife.guests.accept(from, data)
		"ow_walk":
			if survivors and not Net.using_dedicated:
				survivors.hear_walkers(from, data)
		"ow_fish":
			if fishing and from == _keeper and not Net.using_dedicated:
				fishing.waters.hear_gone(data.get("gone"))
		"ow_pod":
			if tunnel_transit:
				tunnel_transit.hear(from, data)
		"ow_gen":
			if is_keeper and not Net.using_dedicated and remotes.has(from) and remotes[from].got_state:
				_handle_gen(from, data, zone.to_local(remotes[from].global_position), not remotes[from].is_down())
		"ow_lift":
			if is_keeper and not Net.using_dedicated and remotes.has(from) and remotes[from].got_state:
				_handle_extract(from, data, zone.to_local(remotes[from].global_position), not remotes[from].is_down())
		"poi_lift":
			if extract_beacons:
				extract_beacons.follow(data.get("lift"))
		"poi_gen":
			if not is_keeper:
				_hear_gen(data)
		"poi_resupply":
			if player:
				player.resupply_match_ammo()
				if not player.dying:
					player.health = player.max_health
				player._audio.play_cue("buy")
				WorldSfx.play_pickup(player.global_position)
				if poi_gens:
					poi_gens.resupply_wait = PoiGenerators.RESUPPLY_COOLDOWN
		"drop_claim":
			if player:
				player.kills += WorldEvents.DROP_SCORE
				_note_claim(data)
		"hotspot":
			if player:
				player.kills += int(data.get("score", WorldEvents.HOTSPOT_SCORE))
				Career.note_event()
			if _drop_view:
				_drop_view.announce("HOTSPOT CLEARED", String(data.get("poi", "The area")) + " is quiet for now", Color("6FE07F"), "extract")
		"ow_travel":
			if is_keeper and not Net.using_dedicated and remotes.has(from) and remotes[from].got_state:
				_accept_travel(from, String(data.get("id", "")))
		"travel":
			if int(data.get("id", 0)) == Net.local_id:
				_land_travel(WorldNet.vec3(data.get("p")) - _frame, float(data.get("yaw", player.rotation.y)))
			elif remotes.has(int(data.get("id", 0))):
				remotes[int(data.get("id", 0))].global_position = WorldNet.vec3(data.get("p")) - _frame
		"ow_road":
			if is_keeper and not Net.using_dedicated:
				_accept_roadkill(from, data)
		"shot":
			super._on_net_message(from, data)
			if is_keeper and not Net.using_dedicated and remotes.has(from) and data.get("swing", false) != true:
				_hear_shot(remotes[from], data.get("q", 0) == 1, AmmoTypes.hush_said(data))
				get_tree().call_group(&"raider_manager", &"rounds_said", remotes[from], data)
		"hello", "look":
			var look: Variant = data.get("look")
			if typeof(look) == TYPE_DICTIONARY:
				_names[from] = _clean_name(String(look.get("name", "")))
			super._on_net_message(from, data)
		"ow_mark":
			if live_pings and not Net.using_dedicated:
				var mark := data.duplicate()
				mark["id"] = from
				if not mark.has("name"):
					mark["name"] = _survivor_name(from)
				live_pings.accept(mark)
		"ow_flare":
			_accept_flare(from, data)
		SharedNoise.OP:
			if is_keeper and not Net.using_dedicated and remotes.has(from) and remotes[from].got_state:
				noise.take(from, remotes[from], data)
		"ow_emote":
			if player_emotes and not Net.using_dedicated:
				var gesture := data.duplicate()
				gesture["id"] = from
				player_emotes.accept(gesture)
		"ow_radio":
			if radio and not Net.using_dedicated:
				var packet := data.duplicate()
				packet["id"] = from
				if not packet.has("name"):
					packet["name"] = _survivor_name(from)
				radio.accept(packet)
		"ow_callout":
			if callouts and not Net.using_dedicated:
				var packet := data.duplicate()
				packet["id"] = from
				if not packet.has("name"):
					packet["name"] = _survivor_name(from)
				callouts.accept(packet)
		"ow_base", "ow_pack", "ow_hold", "ow_air", "ow_box", "ow_duel", "ow_job", "ow_folk", "ow_story", "ow_town", "ow_swap":
			_hear_shared(from, data)
		"ow_fight":
			if fights:
				fights.accept(from, data)
		"fort_hello":
			if forts and is_keeper and not Net.using_dedicated:
				Net.send_to(from, {"t": "fort_all", "op": "fort_all", "rows": forts.pack_all()})
		"fort_place", "fort_hit", "fort_hp", "fort_repair", "fort_pack", "fort_gone", "fort_all":
			if forts and not Net.using_dedicated:
				forts.accept(data)
		_:
			super._on_net_message(from, data)


## The bases, dropped kits and holdouts that everybody in the world shares.
func _hear_shared(from: int, data: Dictionary) -> void:
	match data.get("op", data.get("t")):
		"ow_base":
			if player_bases:
				player_bases.accept(from, data)
		"ow_pack":
			if dropped_kits:
				dropped_kits.accept(from, data)
		"ow_hold":
			if holdouts:
				holdouts.accept(from, data)
		"ow_air":
			if supply_drops:
				supply_drops.accept(from, data)
		"ow_box":
			if stock:
				stock.accept(from, data)
		"ow_duel":
			if matches:
				matches.accept(from, data)
		"ow_job":
			if public_events:
				public_events.accept(from, data)
			if bounties:
				bounties.accept(from, data)
		"ow_folk":
			if survivors:
				survivors.accept(from, data)
		"ow_story":
			if stories:
				stories.accept(from, data)
		"ow_town":
			if settlements:
				settlements.accept(from, data)
		"ow_swap":
			if swaps:
				swaps.accept(from, data)


func _accept_state(from: int, data: Dictionary) -> void:
	var rows: Variant = data.get("z")
	var deaths: Variant = data.get("dead")
	var term := int(data.get("term", 0))
	if int(data.get("v", 0)) != PROTOCOL or typeof(rows) != TYPE_ARRAY or rows.size() > MAX_ACTIVE + 8 or typeof(deaths) != TYPE_ARRAY:
		return
	# The highest term wins. On a tie, the player who arrived first does.
	if term < _term or (term == _term and _keeper != 0 and from > _keeper):
		return
	_follow(from, term)
	_note_packs(data.get("packs"))
	_follow_clock(data.get("clock"))
	Climate.follow(data.get("cal"))
	_show_run(data.get("run"))
	_show_events(data.get("drop"), data.get("hot"))
	if poi_gens:
		poi_gens.follow(data.get("gen"))
	if extract_beacons:
		extract_beacons.follow(data.get("lift"))
	if player_bases:
		player_bases.watch.walking = data.get("walk")
	if hordes:
		hordes.follow(data.get("hordes"))
	if tunnel_transit:
		tunnel_transit.follow(data.get("pods"))
	# A number is never used twice, so a late hit cannot land on a newer zombie.
	var next: Variant = data.get("next")
	if typeof(next) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(next)):
		_next_id = clampi(int(next), _next_id, MAX_ID)
	for row: Variant in deaths:
		if _numbers(row, 4) and _zombies.has(int(row[0])):
			_show_death(int(row[0]), int(row[1]), int(row[2]), int(row[3]) & 1 == 1, int(row[3]) >> 1)
	var held := {}
	var pairs: Variant = data.get("held")
	if pairs is Array and pairs.size() % 2 == 0 and _numbers(pairs, mini(pairs.size(), 2 * (MAX_ACTIVE + 8))):
		for i in range(0, pairs.size(), 2):
			held[int(pairs[i])] = player if int(pairs[i + 1]) == Net.local_id else remotes.get(int(pairs[i + 1]))
	var seen: Dictionary = {}
	for row: Variant in rows:
		if not _numbers(row, 10):
			continue
		var id := int(row[0])
		var spot: Vector3 = zone.to_global(Vector3(row[1], row[2], row[3]).limit_length(WORLD_EDGE))
		var flags := int(row[8])
		var zombie: CharacterBody3D = _zombies.get(id)
		if zombie == null:
			zombie = _make_zombie(id, spot, true, clampi(int(row[7]), 0, Zombie.Kind.BRUTE), flags & 1 == 1, clampi(int(row[9]), 0, _packs.size() - 1), flags, float(row[4]))
		zombie.target_position = spot
		zombie.target_yaw = float(row[4])
		zombie.target_speed = clampf(float(row[5]), 0.0, 12.0)
		zombie.health = float(row[6]) * zombie.full_health
		zombie.show_held(held.get(id))
		zombie.show_state(flags)
		zombie.set_meta("pack", clampi(int(row[9]), 0, _packs.size() - 1))  # Some of a horde go over to a base.
		zombie.set_meta(&"knows", flags & Variants.KNOWS != 0)
		if flags & Variants.SWINGS:
			zombie.swing_out()
		seen[id] = true
	for id: int in _zombies.keys():
		if not seen.has(id):
			_retire(_zombies[id])
			_zombies.erase(id)


func _remote_id(body: Node3D) -> int:
	var id: Variant = remotes.find_key(body)
	return int(id) if id != null else -1


func _note_packs(rows: Variant) -> void:
	if typeof(rows) != TYPE_ARRAY or rows.size() != _packs.size():
		return
	for index in _packs.size():
		if not _numbers(rows[index], 3):
			continue
		_packs[index]["rest"] = clampf(float(rows[index][0]), 0.0, CLEAR_TIME)
		_packs[index]["due"] = clampi(int(rows[index][1]), 0, MAX_ACTIVE)
		_packs[index]["awake"] = int(rows[index][2]) & 1 == 1
		_packs[index]["met"] = int(rows[index][2]) & 2 == 2
		if _numbers(rows[index], 6):
			PackLife.unpack(_packs[index], rows[index].slice(3, 6))


func _show_death(id: int, by: int, zone_hit: int, hard: bool, lost := 0) -> void:
	var zombie: CharacterBody3D = _zombies[id]
	var killer: Node3D = player if by == Net.local_id else remotes.get(by)
	if killer and zone_hit != Zombie.Zone.BLAST:
		zombie.hit_from = killer.global_position
	elif by != Net.local_id:
		_note_traffic(zombie)
	zombie.hit_by = _weapon_of(by)
	zombie.hit_dir = Zombie.blow_dir(killer) if killer and (zone_hit == Zombie.Zone.MELEE or Weapons.is_melee(zombie.hit_by)) else Vector3.ZERO
	zombie.show_lost(Zombie.Limbs.joined(zombie.lost, lost & Zombie.Limbs.ALL))
	zombie._die(zone_hit, hard)
	_zombies.erase(id)
	if by == Net.local_id:
		_count_kill(zone_hit, int(zombie.variant), zombie)
	elif social and not Net.using_dedicated:
		social.push_kind("kill", {"name": _survivor_name(by)})


## Someone else's vehicle may have done it. The news says only that the zombie is dead, so look at
## who is driving through that spot.
func _note_traffic(zombie: CharacterBody3D) -> void:
	for buggy: Node3D in buggies.values():
		if buggy.velocity.length() * Highway.MPH >= Highway.SLOW_MPH and buggy.global_position.distance_to(zombie.global_position) < 5.0:
			zombie.rammed(buggy.velocity)
			return


# Names, going down and getting back up

static func _clean_name(text: String) -> String:
	var allowed := RegEx.create_from_string("[^A-Za-z0-9 _-]")
	return allowed.sub(text, "", true).strip_edges().left(16)


func _survivor_name(id: int) -> String:
	var known := String(_names.get(id, ""))
	return known if known != "" else "Survivor"


func _local_title() -> String:
	var known := _clean_name(String(_names.get(Net.local_id, "")))
	if known != "":
		return known
	if Account.signed_in:
		known = _clean_name(Account.player_name)
	return known if known != "" else "You"


func _local_ping() -> int:
	if not Net.using_dedicated:
		return -1
	var link: EnetLink = Net.get("_link")
	if link == null or not link.ready or link.peer == null:
		return -1
	return maxi(0, roundi(link.peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)))


func _remember_board_row(row: Dictionary) -> void:
	var id := int(row.get("id", 0))
	if id == 0:
		return
	var title := _clean_name(String(row.get("name", "")))
	if title == "":
		title = _local_title() if id == Net.local_id else _survivor_name(id)
	_board[id] = {
		"id": id,
		"name": title,
		"score": int(row.get("kills", row.get("score", 0))),
		"zombies": int(row.get("zk", row.get("zombies", 0))),
		"drops": int(row.get("drops", 0)),
		"ping": int(row.get("ping", -1)),
		"you": id == Net.local_id,
	}


func _board_rows() -> Array:
	if Net.using_dedicated and not _board.is_empty():
		return _board.values()
	var rows: Array = [{
		"id": Net.local_id,
		"name": _local_title(),
		"score": player.kills if player else 0,
		"zombies": _zombie_kills,
		"drops": _drops_claimed,
		"ping": _local_ping(),
		"you": true,
	}]
	for id: int in remotes:
		var state: Dictionary = {}
		var friend: Node3D = remotes[id]
		if friend and friend.get("_buf") is Array and not friend._buf.is_empty():
			state = friend._buf[-1]
		rows.append({
			"id": id,
			"name": _survivor_name(id),
			"score": int(state.get("kills", 0)),
			"zombies": int(state.get("zk", state.get("kills", 0))),
			"drops": int(state.get("drops", 0)),
			"ping": int(state.get("ping", -1)),
			"you": false,
		})
	return rows


func _tick_social() -> void:
	if social == null:
		return
	if social.board_open:
		social.show_rows(_board_rows())


func _on_peer_joined_feed() -> void:
	if social == null or Net.using_dedicated or _saw_feed:
		return
	for id: int in Net.peers:
		if _seen_peers.has(id):
			continue
		_seen_peers[id] = true
		var title := _clean_name(String(Net.peer_names.get(id, "")))
		if title == "":
			title = _survivor_name(id)
		social.push_kind("join", {"name": title})


func _input(event: InputEvent) -> void:
	if social and not Boot.map_open and not (_world_chat and _world_chat.visible):
		if event is InputEventKey and not event.echo and (event.physical_keycode == KEY_TAB or event.keycode == KEY_TAB):
			# Tab opens the backpack. The scoreboard stays on the same hold only before that HUD is up.
			if player and player.has_meta("tactical_hotbar"):
				return
			social.set_board_held(event.pressed)
			if event.pressed:
				social.show_rows(_board_rows())
			get_viewport().set_input_as_handled()
			return
	super._input(event)


## A press of the use key, unless the pause menu is up.
func _use_pressed() -> bool:
	return Input.is_action_just_pressed("interact") and not (hud and hud.paused())


func _name_survivors() -> void:
	for id: int in remotes:
		var down: bool = remotes[id].is_down()
		_note_down(id, down)
		remotes[id].set_tag(_survivor_name(id), UiKit.BAD if down else (matches.tint_of(id) if matches else Color("FFF4D6")))
		if remotes[id].has_method("refresh_tag"):
			remotes[id].refresh_tag()


func _mark_fallen() -> void:
	var near := {}
	if not player.dying:
		for id: int in remotes:
			if remotes[id].is_down() and remotes[id].global_position.distance_to(player.global_position) < HELP_RANGE:
				near[id] = remotes[id]
	_run_view.mark_fallen(near)


func _on_peer_left() -> void:
	# Their body is about to go, so nothing may keep chasing it.
	for id: int in remotes:
		if not Net.peers.has(id):
			for zombie: CharacterBody3D in _zombies.values():
				if zombie.player == remotes[id]:
					zombie.player = null
			if social and not Net.using_dedicated and not _saw_feed:
				social.push_kind("leave", {"name": _survivor_name(id)})
			_board.erase(id)
			_seen_peers.erase(id)
	super._on_peer_left()
	for id: int in _names.keys():
		if not Net.peers.has(id):
			_names.erase(id)
	for id: int in _was_down.keys():
		if not Net.peers.has(id):
			_was_down.erase(id)


func _update_net_label() -> void:
	if _net_label == null:
		return
	if not Net.is_online():
		_net_label.text = "Reconnecting" if Net.rejoin.going else ("Solo   ·   %s" % Net.status if Net.status.begins_with("That world") else "")
	else:
		var others := Net.peer_count()
		_net_label.text = "Online world   ·   " + ("nobody else is here" if others == 0 else "%d survivors" % (others + 1))


## Feet catch on a triangle mesh this far from the planet's middle, where heights are only
## good to a few millimetres. The player walks on a flat plane instead, laid along the
## triangle they are about to stand on. Shots, tyres and zombies still use the mesh.
func _build_footing() -> void:
	_footing = StaticBody3D.new()
	_footing.name = "ZoneFooting"
	_footing.collision_layer = FOOTING_LAYER
	_footing.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	_footing.add_child(shape)
	add_child(_footing)
	player.collision_mask |= FOOTING_LAYER
	_walk_on_footing()
	_snap_footing()


func _walk_on_footing() -> void:
	for body: Node in zone.terrain.get_children():
		_spare_ground(body)
	zone.terrain.child_entered_tree.connect(_spare_ground)


func _spare_ground(body: Node) -> void:
	if body is StaticBody3D:
		player.add_collision_exception_with(body)
		body.tree_exiting.connect(player.remove_collision_exception_with.bind(body))


func _physics_process(delta: float) -> void:
	_ground_wait -= delta
	var here: Vector3 = zone.to_local(player.global_position)
	if tunnel_transit and tunnel_transit.under_way():
		# It drives far below ground that nobody sees. Only the ground ahead has to be there, and the
		# origin moves once the pod stands: at this speed it would show as a jump.
		if _ground_wait <= 0.0:
			_tick_ground()
		return
	_move_origin(here)
	if _ground_wait <= 0.0 or not _ground_ready(here):
		_tick_ground()
	_lay_footing(zone.to_local(player.global_position + player.velocity * delta))


## Keep the ground solid under everyone this game has to move.
func _tick_ground() -> void:
	_ground_wait = GROUND_EVERY
	var here: Vector3 = zone.to_local(player.global_position)
	var ahead := tunnel_transit.ground_ahead() if tunnel_transit else Vector3.INF
	if ahead.is_finite():
		here = ahead
	var spots: Array[Vector2] = [Vector2(here.x, here.z)]
	if is_keeper and not Net.using_dedicated:
		for body in _bodies():
			if body != player:
				var there: Vector3 = zone.to_local(body.global_position)
				spots.append(Vector2(there.x, there.z))
		for pack in _packs:
			if pack["awake"] or pack.get("hotspot", false):
				spots.append(Vector2(pack["at"].x, pack["at"].z))
		if _drop_view:
			var drop_spot: Vector2 = _drop_view.drop_map_spot()
			if drop_spot.is_finite():
				spots.append(drop_spot)
	if has_node(^"AerialGear"):
		spots.append_array(get_node(^"AerialGear").solid_spots())
	zone.hold_solid(spots)
	if not ahead.is_finite() and not _ground_ready(here):
		zone.load_solid()
	_rest_vehicles()


func _ground_ready(at: Vector3) -> bool:
	return zone.is_solid(at.x, at.z)


## A vehicle nobody is in waits, frozen, until the ground it stands on is there.
func _rest_vehicles() -> void:
	for buggy: Node3D in buggies.values():
		var there: Vector3 = zone.to_local(buggy.global_position)
		var awake: bool = buggy.following or buggy.occupant(0) != null or buggy.occupant(1) != null or _ground_ready(there)
		buggy.process_mode = Node.PROCESS_MODE_INHERIT if awake else Node.PROCESS_MODE_DISABLED
		buggy.model.visible = buggy.global_position.distance_to(player.global_position) < (PARKED_SIGHT if buggy.is_parked() else VEHICLE_SIGHT)


func _move_origin(here: Vector3) -> void:
	var by: Vector3 = zone.recentre(here.x, here.z)
	if by != Vector3.ZERO:
		_shift_world(by)


## The origin moved. Take along everything that is not part of the ground, and every place
## that something here remembers.
func _shift_world(by: Vector3) -> void:
	_frame = zone.frame
	WorldStimuli.shift(by)
	Zombie.Wits.Meals.shift(by)
	for child in get_children():
		if child == zone or child is not Node3D:
			continue
		if child.has_method("shift_world"):
			child.shift_world(by)
		else:
			(child as Node3D).global_position += by
		if child is CollisionObject3D:
			(child as Node3D).force_update_transform()
		(child as Node3D).reset_physics_interpolation()
		_shift_loose(child, by)
	if _culler:
		_culler.still.realign()
	Zombie.FX.shift_world(self, by)
	player.spawn_point += by
	player.rounds.shift(by)
	player.camera_rig._follow += by
	player.camera_rig.reset_physics_interpolation()
	player.camera_rig.camera.reset_physics_interpolation()
	for zombie: CharacterBody3D in _zombies.values():
		zombie.home += by
		zombie.target_position += by
		zombie.hit_from += by
		zombie._lure += by
		if zombie.wits:
			zombie.wits.shift(by)
		if zombie.way:
			zombie.way.shift(by)
		zombie._flank_from += by
		zombie._enter_from += by
		for i in zombie._path.size():
			zombie._path[i] += by
	for friend: Node3D in remotes.values():
		friend.frame = _frame
	for buggy: Node3D in buggies.values():
		buggy.frame = _frame


## Parts that do not hang from their parent have to be moved themselves.
func _shift_loose(under: Node, by: Vector3) -> void:
	for child in under.get_children():
		if child is Node3D and (child as Node3D).top_level:
			(child as Node3D).global_position += by
		_shift_loose(child, by)


## Get a far place ready to stand in, and say where in the scene it is.
func _open_ground(spot: Vector3) -> Vector3:
	_move_origin(spot)
	zone.look_from(spot.x, spot.z)
	zone.hold_solid([Vector2(spot.x, spot.z)] as Array[Vector2])
	zone.load_solid()
	zone.atmosphere.snap()
	_ground_wait = 0.0
	return zone.to_global(spot)


func _go_home() -> void:
	# With the tunnels open the bunk is one of the places to choose from.
	if not vaults.are_open() and player_bases and player_bases.has_method("has_bunk") and player_bases.has_bunk():
		player.spawn_point = _open_ground(player_bases.bunk_spot())
	else:
		player.spawn_point = _open_ground(vaults.wake_spot(Net.slot))
	_wake()


func _wake() -> void:
	if player.dying:
		Zombie.Wits.Meals.lay(player.global_position, Zombie.Wits.Meals.LEAVINGS)
	if dropped_kits and player.dying:
		dropped_kits.drop_on_death()
		player.ready_gun(DroppedKits.STARTER)
	player.respawn()
	_snap_footing()
	if vaults.inside():
		vaults.face(_arrival_yaw())
	if dropped_kits:
		dropped_kits.note_wake()


func _lay_footing(spot: Vector3) -> void:
	var under: Plane = zone.footing(spot)
	var side := under.normal.cross(Vector3.BACK).normalized()
	_footing.collision_layer = FOOTING_LAYER
	_footing.global_transform = zone.global_transform * Transform3D(Basis(side, under.normal, side.cross(under.normal)), under.project(spot))
	# Now, not next tick: after a respawn far below, the old plane would throw the player up.
	_footing.force_update_transform()


func _snap_footing() -> void:
	if _footing and zone and player:
		_lay_footing(zone.to_local(player.global_position))


var _fall_step := -1
var _fall_spot := Vector3.INF


## A slow frame can drop someone through the ground. Between two physics steps nobody falls.
func _catch_fall() -> void:
	if _fall_step == Engine.get_physics_frames() and _fall_spot == player.global_position:
		return
	_fall_step = Engine.get_physics_frames()
	_fall_spot = player.global_position
	if tunnel_transit and tunnel_transit.under_way():
		return
	var spot: Vector3 = zone.to_local(player.global_position)
	var ground: float = zone._on_plane(zone.footing(spot), spot.x, spot.z)
	if spot.y < ground - 0.7:
		player.global_position = zone.to_global(Vector3(spot.x, ground + 0.4, spot.z))
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()


# The hour

func _clock_to_send() -> float:
	return snappedf(zone.atmosphere._seconds, 0.01)


## Whoever runs the zombies runs the clock, so the same sun sets on everyone.
func _follow_clock(clock: Variant) -> void:
	if typeof(clock) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(clock)) or float(clock) < 0.0:
		return
	var off := absf(float(clock) - zone.atmosphere._seconds)
	if off < CLOCK_SLACK:
		return
	zone.atmosphere.sync_clock(float(clock))
	if off > 5.0:
		zone.atmosphere.snap()


## The headlights come on at dusk and go off at dawn. In between the switch is the driver's.
func _tick_lamps() -> void:
	var lit: bool = zone.atmosphere.get_light_trigger_factor() > Places.LAMPS_AT
	if lit == _lamps_lit:
		return
	_lamps_lit = lit
	for buggy: Node3D in buggies.values():
		if not buggy.following:
			buggy.set_lights(lit)


func _help_near() -> bool:
	if squad_dbno and squad_dbno.force_squad:
		return true
	for friend: Node3D in remotes.values():
		if friend.got_state and not friend.is_down() and friend.global_position.distance_to(player.global_position) < HELP_RANGE:
			return true
	return false


func _tick_own_life(delta: float) -> void:
	vaults.tick_down(player.dying)
	if not player.dying:
		_bleed_left = BLEED_TIME
		_died_label.text = "YOU DIED"
		return
	var give_up := _bleed_left < BLEED_TIME - GIVE_UP_AFTER and _use_pressed()
	if Net.using_dedicated:
		# The server decides, and keeps correcting the count.
		if give_up:
			Net.send({"op": "giveup"})
	elif not _help_near():
		# With nobody close enough to help, there is only where to wake up to settle.
		var alone := TunnelVaults.CHOOSE_TIME if vaults.has_choice() else 2.0
		_bleed_left = minf(_bleed_left, WorldNet.LAST_STAND_TIME if player.last_stand and _can_rise() else alone)
	if _helper() == 0:
		_bleed_left -= delta * (WorldNet.LIFTED_BLEEDS if lift.bearer() else 1.0)
	_died_label.text = "YOU ARE DOWN\n%d" % ceili(_bleed_left) if _bleed_left > 2.0 or player.last_stand else "YOU DIED"
	if not Net.using_dedicated and (_bleed_left <= 0.0 or give_up):
		_go_home()


func _tick_interact(delta: float) -> void:
	_revive_wait = maxf(0.0, _revive_wait - delta)
	_refill_wait = maxf(0.0, _refill_wait - delta)
	_claim_wait = maxf(0.0, _claim_wait - delta)
	var text := ""
	var hold := -1.0
	var helping := 0
	var key := _key_name()
	var pressed := _use_pressed() and get_tree().get_first_node_in_group(&"holds_interact") == null
	if pressed and stealth and stealth.takedown and stealth.takedown.try_takedown():
		pressed = false
	if not Input.is_action_pressed("interact"):
		_set_down_left = 0.0
	if not _carrying():
		_carried_for = 0.0
	if player.dying:
		var helper := _helper()
		if lift.bearer():
			text = "%s is carrying you" % _survivor_name(lift.carrier_of(Net.local_id))
		elif helper != 0:
			text = "%s is reviving you" % _survivor_name(helper)
		elif _bleed_left > 2.0:
			text = "%s%s  %s" % ["A SURVIVOR CAN REVIVE YOU    /    " if Net.using_dedicated or _help_near() else "", key, vaults.choice_words()]
	elif _screen_open() or player.in_match:
		text = ""
	elif not Boot.map_open and not player.chat_controls_locked:
		var friend := _downed_near()
		if lift.carrying != 0:
			text = "%s  Set %s down" % [key, _survivor_name(lift.carrying)]
			if pressed:
				lift.put_down()
				_revive_wait = 0.4  # The same press does not start on a revive.
		elif friend >= 0 and _revive_wait <= 0.0:
			text = "%s  Revive %s" % [key, _survivor_name(friend)]
			if lift.can_lift() and not _carrying():
				text += "    /    %s  Carry" % _key_name("reload")
				if Input.is_action_just_pressed("reload"):
					lift.lift(friend)
			if Input.is_action_pressed("interact"):
				helping = friend
				_revive_left -= delta
				hold = 1.0 - _revive_left / REVIVE_TIME
				if _revive_left <= 0.0:
					_revive_wait = 1.0
					if Net.using_dedicated:
						Net.send({"op": "revive", "id": friend})
					else:
						Net.send_to(friend, {"t": "ow_revive"})
	if helping == 0 or _revive_wait > 0.0:
		_revive_left = REVIVE_TIME
	if helping != _reviving:
		# The server times it too. Once the bar is full it finishes on its own.
		if Net.using_dedicated and (helping != 0 or _revive_wait <= 0.0):
			Net.send({"op": "reviving", "id": helping})
		_reviving = helping
	var free: bool = text == "" and not player.dying and not player.in_match and not Boot.map_open and not player.chat_controls_locked and not player.overlay_locked
	if _set_down_left > 0.0:
		_set_down_left = _set_down_left - delta if free and _carrying() else 0.0
		hold = 1.0 - _set_down_left / SET_DOWN_TIME if _set_down_left > 0.0 else -1.0
		if free and _carrying() and _set_down_left <= 0.0:
			_ask_run("drop")
	if _carrying():
		_carried_for += delta
	_urgent = text != ""
	if _urgent:
		_prompt.text = text
	_tick_users(free, key, pressed)
	_prompt.progress(hold)


## Everything on foot that has a use for the key. The thing under the crosshair is what it is for, so
## at most one of them makes an offer, and a press goes to that one alone.
func _tick_users(free: bool, key: String, pressed: bool) -> void:
	if _key_users.is_empty():
		_list_key_users()
	# An open screen keeps the key until it is shut, and so does a hose until the tank is full.
	var screen: Object = null
	for each in _key_users:
		if each.has_method("ui_open") and each.ui_open() or each.has_method("busy") and each.busy():
			screen = each
			break
	if screen:
		screen.tick(free, key, pressed)
	# The press that shut a screen is spent.
	var press := pressed and screen == null and not _had_screen
	_had_screen = screen != null
	var ride := _ride_aimed() if free and screen == null else null
	var look := Aim.at_craft(ride, player) if ride else null
	var swims: bool = water != null and water.swimmer.swimming() and water.wants_key()
	Aim.bar = look.score if look else INF
	var asked := _key_users.filter(func(each: Object) -> bool: return each != screen)
	var on_foot := free and screen == null and not swims and player.traversal == null and not tunnel_transit.busy
	if Aim.choose(asked, on_foot, key, press, look != null):
		if Aim.claimed or look == null:
			look = Aim.claimed
			ride = null
	Aim.settle(look, ride)


## The vehicle that the player aims at and could get into, or null.
func _ride_aimed() -> Node3D:
	var best: Node3D = null
	var least := INF
	var found: Array = buggies.values().filter(func(buggy: Node3D) -> bool: return buggy.seat_aimed(player) >= 0)
	found.append(aircraft.aimed() if aircraft else null)
	var afloat: RefCounted = water.aimed() if water and not water.swimmer.swimming() else null
	if afloat:
		found.append(afloat.node)
	for each: Node3D in found:
		var look: RefCounted = null if each == null else afloat if afloat and each == afloat.node else Aim.at_craft(each, player)
		if look and look.score < least:
			least = look.score
			best = each
	return best


# What of all that is the world's own.

func _tick_own(free: bool, key: String, pressed: bool) -> void:
	if not free:
		if not _urgent:
			_prompt.text = ""
		return
	var look := Aim.new(player)
	if _crate_waits():
		_run_view.weigh(look, ["crate"])
	if _drop_view and _drop_view.waits():
		look.thing(["drop"], _drop_view._crate)
	if _supply_table:
		look.thing(["supplies"], _supply_table)
	if poi_gens:
		poi_gens.weigh(look, key)
	if extract_beacons:
		extract_beacons.weigh(look)
	if forts:
		forts.weigh(look)
	var found: Variant = look.take()
	var text := ""
	match found[0] if found else "":
		"crate":
			text = "%s  PICK UP THE CRATE" % key
			if pressed:
				_ask_run("take")
		"drop":
			text = "%s  CLAIM THE SUPPLY DROP" % key
			if pressed and _claim_wait <= 0.0:
				_claim_wait = 0.8
				_ask_claim()
		"supplies":
			text = "AMMO REFILLED" if _refill_wait > 0.0 else "%s  REFILL AMMO AND HEALTH" % key
			if pressed and _refill_wait <= 0.0:
				_refill_wait = 1.5
				_refill()
		"beacon":
			var lift: Dictionary = extract_beacons.offer(found[1], key)
			text = lift["text"]
			if pressed and lift["act"] != "":
				_ask_extract(int(lift["i"]))
		"fort":
			text = forts.prompt(found[1], key)
			if pressed:
				forts.use(found[1])
		"":
			# Said once, not all the way home.
			if _carrying() and (_carried_for < 5.0 or _set_down_left > 0.0):
				text = "HOLD %s TO SET THE CRATE DOWN" % key
			if _carrying() and pressed:
				_set_down_left = SET_DOWN_TIME
		_:
			var offer: Dictionary = poi_gens.offer(found[0], found[1], key)
			text = offer["text"]
			if pressed and offer["act"] != "":
				_ask_gen(offer["act"], int(offer["i"]))
	_prompt.text = text


func _refill() -> void:
	player.resupply_match_ammo()
	player._audio.play_cue("buy")
	WorldSfx.play_pickup(player.global_position)
	if Net.using_dedicated:
		Net.send({"op": "supply"})
	else:
		player.health = player.max_health


## A world that furnishes itself differently has no crates. The order only matters to those that do
## not aim, which get the key if nothing is aimed at.
func _list_key_users() -> void:
	var siege := get_node_or_null(^"SiegeTactics")
	# A ladder comes before the floodlight on the tower that it goes up.
	var found: Array = [matches.answers, friend_aid, props, bunkers, logistics, dropped_kits, loot, wrecks, stash, hideouts, benches, landmarks, trading, no_fake]
	for path: NodePath in [^"PoiInteriors", ^"WorldDestruction", ^"SupplyDrops", ^"PoiHoldouts", ^"Raiders", ^"FireGrid", ^"BuriedStashes", ^"PropaneTanks", ^"StuckArrows"]:
		found.append(get_node_or_null(path))
	found.append_array([siege, get_node_or_null(^"StormDrains"), tunnel_transit, vaults, get_node_or_null(^"Wildlife"), player_bases, water_spots, fishing, matches.asks, swaps, Aim.Asker.new(public_events.tick_key, public_events.offered), Aim.Asker.new(bounties.tick_key, bounties.offered), Aim.Asker.new(survivors.tick_key, survivors.offered), Aim.Asker.new(stories.tick_key, stories.offered), Aim.Asker.new(settlements.tick_key, settlements.offered), raids.asks if raids else null, arenas.asks if arenas else null, Aim.Asker.new(_tick_own, func() -> String: return _prompt.text), part_carrier])
	for each: Variant in found:
		if is_instance_valid(each):
			_key_users.append(each)


## A screen over the game has the keys and the pointer.
func _screen_open() -> bool:
	if player.overlay_locked:
		return true
	return _key_users.any(func(each: Object) -> bool: return each.has_method("ui_open") and each.ui_open())


func _add_to_state(st: Dictionary) -> void:
	st["p"] = WorldNet.pack_vec3(player.global_position + _frame)
	if st.has("ml"):
		for k in 3:
			st["ml"][k] += _frame[k]
	if st.has("gh") and st["gh"].size() == 4:
		for k in 3:
			st["gh"][k] += _frame[k]
	st["hp"] = snappedf(player.health, 0.1)
	st["kills"] = player.kills
	if _reviving != 0:
		st["rv"] = _reviving
	if propane.carrying():
		st["pt"] = propane.held_word()
	elif part_carrier.carrying():
		st["pt"] = part_carrier.word()
	var towed: Array = vehicle_gear.told() if vehicle_gear else []
	if not towed.is_empty():
		for k in 6:
			towed[k] += _frame[k % 3]
		st["wc"] = towed
	if lift.carrying != 0:
		st["lf"] = lift.carrying
	if is_instance_valid(player.gun_post):
		st["mg"] = player.gun_post.told()
	if player_emotes and player_emotes.current != "":
		st["em"] = player_emotes.current
	if stealth and stealth.senses.hidden < 0.995:
		st["un"] = snappedf(stealth.senses.hidden, 0.01)
	if survival and survival.told() != 0:
		st["wd"] = survival.told()
	if locks and locks.picking():
		st["lp"] = locks.told(_frame)
	if fishing:
		var rod: Array = fishing.told()
		if not rod.is_empty():
			st["rod"] = rod


func _on_local_shot(from: Vector3, ends: Array) -> void:
	super._on_local_shot(from + _frame, ends.map(func(end: Vector3) -> Vector3: return end + _frame))


func _remote_for(id: int) -> Node3D:
	var friend := super._remote_for(id)
	friend.frame = _frame
	return friend


func _ask_gen(act: String, i: int) -> void:
	if poi_gens == null or player == null:
		return
	var here: Vector3 = zone.to_local(player.global_position)
	if act == "flip" and not is_keeper and not poi_gens.shares_breakers:
		# Whoever keeps this world knows of no breakers yet, so this one is the player's own.
		if poi_gens.flip(i, here):
			poi_gens.toast_box(i)
		return
	if Net.using_dedicated:
		if act == "resupply":
			Net.send({"op": "poi_resupply", "i": i})
		else:
			Net.send({"op": "poi_gen", "do": act, "i": i})
		return
	if is_keeper:
		_apply_gen(act, i, here, true)
		return
	Net.send_to(_keeper, {"t": "ow_gen", "do": act, "i": i})


func _handle_gen(from: int, data: Dictionary, spot: Vector3, standing: bool) -> void:
	if not standing:
		return
	_apply_gen(String(data.get("do", "")), int(data.get("i", -1)), spot, false)
	if String(data.get("do", "")) == "resupply" and poi_gens and poi_gens.can_resupply(int(data.get("i", -1)), spot, 0.0):
		var now := Time.get_ticks_msec()
		if now < int(poi_gens.supply_ready_at.get(from, 0)):
			return
		poi_gens.supply_ready_at[from] = now + int(PoiGenerators.RESUPPLY_COOLDOWN * 1000.0)
		Net.send_to(from, {"t": "poi_resupply"})


func _apply_gen(act: String, i: int, spot: Vector3, mine: bool) -> void:
	if poi_gens == null:
		return
	if act == "resupply":
		if not poi_gens.can_resupply(i, spot, poi_gens.resupply_wait if mine else 0.0):
			return
		if mine and player:
			player.resupply_match_ammo()
			player.health = player.max_health
			player._audio.play_cue("buy")
			WorldSfx.play_pickup(player.global_position)
			poi_gens.resupply_wait = PoiGenerators.RESUPPLY_COOLDOWN
		return
	if not poi_gens.apply(act, i, spot):
		return
	if act == "flip":
		poi_gens.toast_box(i)
		if not Net.peers.is_empty():
			Net.send({"t": "poi_gen", "i": -1, "box": i, "on": not poi_gens.is_cut(i), "do": act, "gen": poi_gens.pack()})
		return
	poi_gens.toast(i, poi_gens.powered(i), act)
	if not Net.peers.is_empty():
		Net.send({"t": "poi_gen", "i": i, "on": poi_gens.powered(i), "do": act, "poi": poi_gens.rows[i]["name"], "gen": poi_gens.pack()})


func _extract_bodies() -> Array:
	var spots: Array = []
	if player and not player.dying:
		spots.append(zone.to_local(player.global_position))
	for friend: Variant in remotes.values():
		if is_instance_valid(friend) and friend.got_state and not friend.is_down():
			spots.append(zone.to_local(friend.global_position))
	return spots


func _spawn_extract_waves() -> void:
	if extract_beacons == null or not is_keeper or not extract_beacons.has_waves():
		return
	var room := mini(MAX_ACTIVE, ACTIVE_ALONE + ACTIVE_EACH * (_bodies().size() - 1))
	for wave: Dictionary in extract_beacons.take_waves():
		var at: Vector3 = wave["at"]
		for n in int(wave.get("count", 0)):
			if _zombies.size() >= room:
				return
			var out := Vector2.from_angle(randf() * TAU) * sqrt(randf()) * float(wave.get("spread", 16.0))
			var spot: Vector3 = zone.to_global(at + Vector3(out.x, 0.0, out.y))
			spot.y = zone.to_global(at).y + 0.05
			var kind := Zombie.Kind.RUNNER if n % 3 == 0 else Zombie.Kind.WALKER
			var id := _next_id
			_next_id += 1
			_make_zombie(id, spot, false, kind, false, 0, 0, 0.0).wits = null  # The siren told them where to go.


func _ask_extract(i: int) -> void:
	if extract_beacons == null or player == null:
		return
	var here: Vector3 = zone.to_local(player.global_position)
	if Net.using_dedicated:
		Net.send({"op": "poi_lift", "i": i})
		return
	if is_keeper:
		_apply_extract(i, here)
		return
	Net.send_to(_keeper, {"t": "ow_lift", "i": i})


func _handle_extract(_from: int, data: Dictionary, spot: Vector3, standing: bool) -> void:
	if standing:
		_apply_extract(int(data.get("i", -1)), spot)


func _apply_extract(i: int, spot: Vector3) -> void:
	if extract_beacons == null or not extract_beacons.start(i, spot):
		return
	if not Net.peers.is_empty():
		Net.send({"t": "poi_lift", "i": i, "lift": extract_beacons.pack()})


func _hear_gen(data: Dictionary) -> void:
	if poi_gens == null:
		return
	if data.has("gen"):
		poi_gens.follow(data.get("gen"))
	var i := int(data.get("i", -1))
	if data.has("box"):
		poi_gens.toast_box(int(data.get("box", -1)))
		return
	poi_gens.toast(i, data.get("on", false) == true, String(data.get("do", "")))


# Field supply drops and POI hotspots

func _bind_public_event_pack() -> void:
	if public_events == null:
		return
	var index := public_events.bind_pack(_packs)
	if index >= 0 and not public_events.guarded() and _packs[index].get("awake", false):
		_send_to_sleep(index)


func _tick_events(delta: float) -> void:
	if _events == null:
		return
	var drop_news := _events.tick_drop(delta)
	_events.tick_hotspots(delta, _packs)
	if loot:
		loot.hot_pads.clear()
		for i in _events.hot_poi:
			loot.hot_pads.append(_events.poi_id(i))
	if drop_news != "" or Engine.get_physics_frames() % 6 == 0:
		_show_events(_events.pack_drop(), _events.pack_hot())
		if is_keeper and not Net.peers.is_empty() and drop_news != "":
			_send_clock = 0.0


func _show_events(drop_row: Variant, hot_row: Variant) -> void:
	if _drop_view == null:
		return
	_drop_view.follow_drop(WorldEvents.unpack_drop(drop_row))
	_drop_view.follow_hot(WorldEvents.unpack_hot(hot_row))
	if field_hud:
		field_hud.drop_at = _drop_view.drop_map_spot()
		field_hud.hotspots = _hotspot_map_spots()


func _hotspot_map_spots() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	if _events == null:
		return spots
	var rows: Array[Dictionary] = _drop_view.hot if _drop_view and not _drop_view.hot.is_empty() else WorldEvents.unpack_hot(_events.pack_hot())
	for row in rows:
		if float(row.get("cool", 0.0)) > 0.0:
			continue
		var at := Places.field_site(_events.poi_id(int(row["poi"])))
		spots.append(Vector2(at.x, at.z))
	return spots


func _ask_claim() -> void:
	if Net.using_dedicated:
		Net.send({"op": "ow_claim", "id": int(_drop_view.state.get("id", 0)) if _drop_view else 0})
	elif is_keeper:
		_handle_claim(Net.local_id, zone.to_local(player.global_position), not player.dying)
	else:
		Net.send_to(_keeper, {"t": "ow_claim"})


func _handle_claim(id: int, spot: Vector3, standing: bool) -> void:
	if _events == null or not standing:
		return
	var title := _survivor_name(id)
	if not _events.claim(id, spot, title, WorldEvents.CLAIM_RANGE + (0.0 if id == Net.local_id else 1.4)):
		return
	_grant_drop(id, spot)
	_show_events(_events.pack_drop(), _events.pack_hot())
	_send_clock = 0.0


## This player has opened the crate in the field. What was in it lies around it, unless the world is
## an older one that knows nothing of that.
func _note_claim(told: Dictionary) -> void:
	Career.note_loot("crate")
	Career.note_event()
	if not told.get("spilled", false) and _drop_view:
		var at: Vector3 = _drop_view.state.get("at", zone.to_local(player.global_position))
		supply_drops.spill_here(DropLoot.field_rows(supply_drops.dice, DropLoot.bonus_now()), at + Vector3.UP * 0.85)
	if _drop_view:
		_drop_view.announce("SUPPLIES CLAIMED", "Grab what it held", Color("6FE07F"), "pickup")


func _grant_drop(id: int, spot: Vector3) -> void:
	supply_drops.spill(DropLoot.field_rows(supply_drops.dice, DropLoot.bonus_now()), _events.drop_at + Vector3.UP * 0.85, spot)
	if id == Net.local_id and player:
		player.kills += WorldEvents.DROP_SCORE
		_drops_claimed += 1
		_note_claim({"spilled": true})
		if social:
			social.push_kind("drop", {"name": _local_title(), "poi": _events.poi_title(_events.drop_poi)})
	elif remotes.has(id):
		Net.send_to(id, {"t": "drop_claim", "spilled": true})
		if social and not Net.using_dedicated:
			social.push_kind("drop", {"name": _survivor_name(id), "poi": _events.poi_title(_events.drop_poi)})


func _note_hotspot_clear(pack_index: int) -> void:
	if _events == null or not is_keeper:
		return
	var slot := _events.hotspot_slot_of_pack(pack_index, _packs.size())
	if slot < 0 or not _events.note_hotspot_cleared(slot, _packs):
		return
	var title := _events.poi_title(_events.hot_poi[slot])
	for body in _bodies():
		if not _standing(body):
			continue
		if body.global_position.distance_to(zone.to_global(_packs[pack_index]["at"])) > WorldEvents.HOTSPOT_WAKE:
			continue
		if body == player:
			player.kills += WorldEvents.HOTSPOT_SCORE
			Career.note_event()
		else:
			for other: int in remotes:
				if remotes[other] == body:
					Net.send_to(other, {"t": "hotspot", "poi": title, "score": WorldEvents.HOTSPOT_SCORE})
	if _drop_view:
		_drop_view.announce("HOTSPOT CLEARED", "%s is quiet for now" % title, Color("6FE07F"), "extract")
	if social and not Net.using_dedicated:
		social.push_kind("hotspot", {"poi": title})
	_show_events(_events.pack_drop(), _events.pack_hot())


# Supply runs

func _tick_run(delta: float) -> void:
	var people := {Net.local_id: [zone.to_local(player.global_position), not player.dying]}
	for id: int in remotes:
		if remotes[id].got_state:
			people[id] = [zone.to_local(remotes[id].global_position), not remotes[id].is_down()]
	var home := _run.tick(delta, people)
	_run_clock -= delta
	if home:
		var helpers: int = _run.pack()[8].size()
		var spot: Vector3 = people[_run.carrier][0]
		supply_drops.spill(DropLoot.run_rows(SupplyRun.pay_of(_run.site), helpers, supply_drops.dice, DropLoot.bonus_now()), _run.at + Vector3.UP * 0.6, spot)
	if home or _run_clock <= 0.0:
		_run_clock = 0.1
		_show_run(_run.pack())
		if home:
			_send_clock = 0.0


func _show_run(row: Variant) -> void:
	if not _run_view.follow(SupplyRun.unpack(row)):
		return
	# This player helped. The crate has burst open at the gate, and it is all in there.
	if Net.is_online() and not supply_drops.throws_out():
		supply_drops.spill_here(DropLoot.run_rows(SupplyRun.pay_of(int(_run_view.state["site"])), 1, supply_drops.dice, DropLoot.bonus_now()), _run_view.state["at"] + Vector3.UP * 0.6)
	_runs_done += 1
	Career.note_loot("crate")
	Career.note_event()
	var file := ConfigFile.new()
	file.load(PROGRESS)
	file.set_value("runs", "done", _runs_done)
	if file.save(PROGRESS) != OK:
		push_warning("Could not save open world progress")
	_run_view.add_note("The crate is open. Grab your share    %d %s completed" % [_runs_done, "RUN" if _runs_done == 1 else "RUNS"])


func _ask_run(what: String) -> void:
	if Net.using_dedicated:
		Net.send({"op": "ow_run", "do": what})
	elif is_keeper:
		_handle_run(Net.local_id, what, zone.to_local(player.global_position), not player.dying)
	else:
		Net.send_to(_keeper, {"t": "ow_run", "do": what})


func _handle_run(id: int, what: String, spot: Vector3, standing: bool) -> void:
	# Others are a little ahead of where they are drawn here.
	var done := standing and (_run.take(id, spot, SupplyRun.TAKE_RANGE + (0.0 if id == Net.local_id else 1.5)) if what == "take" else _run.drop(id))
	if done:
		_run_clock = 0.0
		_send_clock = 0.0


func _crate_waits() -> bool:
	return not _run_view.state.is_empty() and _run_view.state["phase"] == SupplyRun.Phase.FIND


func _carrying() -> bool:
	var state := _run_view.state
	return not state.is_empty() and state["phase"] == SupplyRun.Phase.CARRY and state["carrier"] == Net.local_id


# Helping each other up

## Who is reviving this player right now, or 0.
func _helper() -> int:
	for id: int in remotes:
		if not remotes[id].is_down() and remotes[id].helping() == Net.local_id and Net.local_id != 0:
			return id
	return 0


## Tell everyone when a survivor goes down or is helped back up.
func _note_down(id: int, down: bool) -> void:
	if down:
		if not _was_down.has(id):
			_was_down[id] = [0, 0]
			_run_view.announce_down(_survivor_name(id), fights != null and fights.fought(id))
		if _reviving == id:
			_was_down[id] = [Net.local_id, Time.get_ticks_msec()]
		for other: int in remotes:
			if other != id and remotes[other].helping() == id:
				_was_down[id] = [other, Time.get_ticks_msec()]
	elif _was_down.has(id):
		var by: int = _was_down[id][0]
		# Nobody helped if they gave up and went back to camp instead.
		var helped: bool = by != 0 and Time.get_ticks_msec() - _was_down[id][1] < 1500
		_was_down.erase(id)
		if helped:
			if by == Net.local_id:
				SkillTrees.practise("revive")
				_run_view.announce("%s IS BACK UP" % _survivor_name(id).to_upper(), "You revived them", SupplyView.HOME, "revive")
			else:
				_run_view.announce("%s IS BACK UP" % _survivor_name(id).to_upper(), "Revived by %s" % _survivor_name(by), SupplyView.HOME, "revive")


# The dedicated server

## Health belongs to the server. Losing some looks the same however the news arrives.
func _follow_health(amount: float, down: bool, told: Dictionary) -> void:
	if player.in_match:
		return  # The referee has the say, see matches_manager.gd.
	var mine := mends.follow(told) if mends else {}
	if down:
		if mends:
			mends.forget()
		player.go_down()
	elif player.dying:
		player.revive(maxf(amount, 1.0))
	elif not mine.is_empty():
		player.armor = mine["armor"]
		amount = minf(amount + float(mine["health"]), player.max_health)
		if amount > 0.0 and amount < player.health - 0.5:
			player.lose_health(player.health - amount)
		else:
			player.health = amount
	elif amount > 0.0 and amount < player.health - 0.5:
		player.take_damage(player.health - amount)
	else:
		player.health = maxf(amount, 0.0)


func _on_dedicated_snapshot(data: Dictionary) -> void:
	# These can arrive late or out of order, and must not undo what came after them.
	var tick := int(data.get("tick", 0))
	if tick <= _last_tick:
		return
	_last_tick = tick
	var you = data.get("you", {})
	if typeof(you) == TYPE_DICTIONARY and player:
		_follow_health(float(you.get("hp", player.health)), bool(you.get("dn", false)), you)
		player.kills = int(you.get("kills", player.kills))
		if you.has("sh"):
			player.world_shield = maxf(0.0, float(you.get("sh", 0.0)))
		if ClanPass.number(you.get("lf", 0)):
			lift.hear(int(you.get("lf", 0)))
		if player.dying and you.has("left"):
			_bleed_left = float(you["left"])
	var rows = data.get("players", [])
	if typeof(rows) == TYPE_ARRAY:
		_board.clear()
		for row in rows:
			if typeof(row) != TYPE_DICTIONARY:
				continue
			var id := int(row.get("id", 0))
			if id == Net.local_id:
				continue
			if not _names.has(id):
				_names[id] = _clean_name(String(row.get("name", "")))
			var body := _remote_for(id)
			body.push_state(row)
			if row.has("hp") and body.has_method("set_health"):
				body.set_health(float(row.get("hp", 100.0)))
			if body.has_method("follow_emote"):
				body.follow_emote(String(row.get("em", "")))
			_remember_board_row(row)
		_remember_board_row({
			"id": Net.local_id,
			"name": _local_title(),
			"kills": int(you.get("kills", player.kills)) if typeof(you) == TYPE_DICTIONARY else player.kills,
			"zk": int(you.get("zk", _zombie_kills)) if typeof(you) == TYPE_DICTIONARY else _zombie_kills,
			"drops": int(you.get("drops", _drops_claimed)) if typeof(you) == TYPE_DICTIONARY else _drops_claimed,
			"ping": _local_ping(),
		})
	var ow = data.get("ow", {})
	if typeof(ow) == TYPE_DICTIONARY:
		_accept_state(1, ow)


func _on_dedicated_event(data: Dictionary) -> void:
	var op := String(data.get("op", ""))
	# A snapshot can overtake these. What it said about this player's health is newer.
	var tick := int(data.get("tick", 0))
	var stale := tick > 0 and tick < _last_tick
	if op in ["hurt", "supply", "revived", "respawn"] or (op == "downed" and int(data.get("id", 0)) == Net.local_id):
		_last_tick = maxi(_last_tick, tick)
	match op:
		"welcome":
			if mends:
				mends.start()
			if player and data.has("spawn"):
				player.global_position = _open_shared(data.get("spawn"))
				player.spawn_point = player.global_position
				_follow_clock(data.get("clock"))
				Climate.follow(data.get("cal"))
			var mine := _clean_name(String(data.get("name", "")))
			if mine != "":
				_names[Net.local_id] = mine
			if poi_gens and data.has("gen"):
				poi_gens.follow(data.get("gen"))
				poi_gens.settle()
			if extract_beacons and data.has("lift"):
				extract_beacons.follow(data.get("lift"))
		"poi_gen":
			_hear_gen(data)
		"poi_lift":
			if extract_beacons:
				extract_beacons.follow(data.get("lift"))
		"poi_resupply":
			if player:
				if not stale and not player.dying:
					player.health = float(data.get("health", player.health))
				player.resupply_match_ammo()
				player._audio.play_cue("buy")
				WorldSfx.play_pickup(player.global_position)
				if poi_gens:
					poi_gens.resupply_wait = PoiGenerators.RESUPPLY_COOLDOWN
		"ow_base", "ow_pack", "ow_hold", "ow_air", "ow_box", "ow_duel", "ow_job", "ow_folk", "ow_story", "ow_town", "ow_swap":
			_hear_shared(int(data.get("id", 0)) if data.get("id") is float or data.get("id") is int else 0, data)
		"feed":
			_saw_feed = true
			if social:
				social.push_kind(String(data.get("kind", "")), data)
		"ow_mark":
			if live_pings:
				live_pings.accept(data)
		"ow_wild", "ow_wild_do":
			if wildlife:
				wildlife.share.accept(int(data.get("id", 0)), data)
		"ow_emote":
			if player_emotes:
				player_emotes.accept(data)
		"ow_dogs":
			if wildlife:
				wildlife.guests.accept(int(data.get("id", 0)), data)
		"ow_walk":
			if survivors:
				survivors.hear_walkers(int(data.get("id", 0)), data)
		"ow_fish":
			if fishing:
				fishing.waters.hear_gone(data.get("gone"))
		"ow_radio":
			if radio:
				radio.accept(data)
		"ow_callout":
			if callouts:
				callouts.accept(data)
		"fort_place", "fort_hit", "fort_hp", "fort_repair", "fort_pack", "fort_gone", "fort_all":
			if forts:
				forts.accept(data)
		"peer":
			if social and not Net.using_dedicated and not _saw_feed:
				social.push_kind("join", data)
		"left":
			if social and not Net.using_dedicated and not _saw_feed:
				social.push_kind("leave", data)
		"held_off":
			if player and not player.dying:
				player.feel_block(clampf(float(data.get("d", 0.0)), 0.0, MAX_BITE))
		"hurt":
			if player:
				if not stale and data.has("shield"):
					player.world_shield = maxf(0.0, float(data.get("shield", 0.0)))
				if not stale and data.has("at"):
					player.note_attacker(WorldNet.vec3(data["at"]) - _frame)
				var plate := float(data.get("plate", 0.0))
				if plate > 0.0 and not player.dying:
					player.feel_plate(plate)
				var left := float(data.get("health", player.health))
				if not stale and left > 0.0:
					_follow_health(left, false, data)
		"drop":
			pass
		"supply":
			if player:
				if not stale and not player.dying:
					player.health = float(data.get("health", player.health))
				player.resupply_match_ammo()
		"drop_claim":
			if player:
				if not stale and not player.dying and not data.get("spilled", false):
					player.health = float(data.get("health", player.health))
					player.world_shield = float(data.get("shield", WorldEvents.SHIELD))
				player.kills = int(data.get("kills", player.kills))
				_note_claim(data)
		"hotspot":
			if player and data.has("kills"):
				player.kills = int(data.get("kills", player.kills))
			elif player and data.has("score"):
				player.kills += int(data.get("score", WorldEvents.HOTSPOT_SCORE))
			if player:
				Career.note_event()
			if _drop_view:
				_drop_view.announce("HOTSPOT CLEARED", String(data.get("poi", "The area")) + " is quiet for now", Color("6FE07F"), "extract")
		"downed":
			if int(data.get("id", 0)) == Net.local_id and player and not stale:
				player.go_down()
		"revived":
			if int(data.get("id", 0)) == Net.local_id and player:
				if not stale:
					player.revive(float(data.get("health", REVIVE_HEALTH)))
				var by := int(data.get("by", 0))
				_run_view.announce("BACK ON YOUR FEET", "Last stand" if by == Net.local_id else "%s revived you" % _survivor_name(by), SupplyView.HOME, "revive")
		"respawn":
			if player:
				player.spawn_point = _open_shared(data.get("p"))
				_wake()
				player.health = float(data.get("health", 100.0))
		"correct":
			if player:
				player.global_position = WorldNet.vec3(data.get("p")) - _frame
				player.reset_physics_interpolation()
				if aircraft:
					aircraft.follow_correction()
		"travel":
			if player and int(data.get("id", Net.local_id)) == Net.local_id:
				_land_travel(WorldNet.vec3(data.get("p")) - _frame, float(data.get("yaw", player.rotation.y)))
		"kill":
			if player:
				player.kills = int(data.get("kills", player.kills))
				_zombie_kills += 1


## A place as it was sent, made ready to stand in.
func _open_shared(sent: Variant) -> Vector3:
	return _open_ground(zone.to_local(WorldNet.vec3(sent) - _frame))


func _riding() -> bool:
	return _ridden() != null or (aircraft != null and aircraft.flown() != null) or (water != null and water.aboard() != null)


func _ridden() -> Node3D:
	for buggy in buggies.values():
		if is_instance_valid(buggy) and buggy.local_seat() >= 0:
			return buggy
	return null


func _hide_ride_hud() -> void:
	# Passengers keep the gun HUD so they can aim and fire from the seat.
	if player and is_instance_valid(player.get("ride_vehicle")) and not player.match_controls_locked:
		return
	if _crosshair:
		_crosshair.visible = false
	if _weapon_label:
		_weapon_label.visible = false
	if _ammo_label:
		_ammo_label.visible = false
	if _action_hint:
		_action_hint.visible = false


func _spawn_buggies() -> void:
	for id in Highway.IDS:
		var buggy: Node3D = Buggy.new()
		buggy.name = "Buggy_%s" % id
		buggy.set_class(Highway.class_of(id))
		buggy.class_fixed = true
		buggy.set_variant(Highway.variant_of(id))
		buggy.variant_fixed = true
		add_child(buggy)
		buggy.global_transform = Highway.place(zone, id)
		buggy.settle()
		buggy.local_player = player
		buggy.seat_card_top = 84.0
		buggy.frame = _frame
		buggy.is_paved = _paved
		if zone.has_method("tyre_ground"):
			buggy.tyre_ground = zone.tyre_ground
			buggy.road_wet = func() -> float: return zone.atmosphere.climate.wetness if zone.atmosphere.climate else 0.0
		buggy.ground_like = func(at: Vector3) -> String:
			var local: Vector3 = zone.to_local(at)
			return Highway.variant_at(Vector2(local.x, local.z))
		buggy.is_dark = func() -> bool: return _lamps_lit
		buggy.hunt = _prey
		buggy.bumped.connect(_on_buggy_bumped.bind(id))
		buggy.brushed.connect(_on_buggy_brushed.bind(id))
		buggy.sync.local_id = Net.local_id if Net.local_id != 0 else 0
		buggy.sync.go_online(id, _body_of)
		buggies[id] = buggy
	if _corner_map:
		_corner_map.buggies = buggies
		_map_hud.visible = false  # The compass shows the way out here, and the map is on its key.
		_corner_map.zone = zone
	if _full_map:
		_full_map.buggies = buggies
		_full_map.zone = zone


func _paved(at: Vector3) -> bool:
	return zone.is_paved(at)


func _body_of(id: int) -> Node3D:
	if id == Net.local_id:
		return player
	return remotes.get(id)


func _prey() -> Array:
	var found: Array = []
	for zombie in _zombies.values():
		if is_instance_valid(zombie) and zombie.get("dead") != true:
			found.append(zombie)
	return found


func _on_buggy_bumped(body: Node3D, speed: float, vehicle: String) -> void:
	if body == null or not is_instance_valid(body) or body.get("arena_id") == null:
		return
	var zombie_id := int(body.arena_id)
	if not _zombies.has(zombie_id):
		return
	var blow := Highway.roadkill(speed, int(body.kind), Highway.class_of(vehicle))
	var ram: float = float(buggies[vehicle].ram_power) if buggies[vehicle].get("ram_power") != null else 1.0
	blow["damage"] = float(blow["damage"]) * ram
	blow["knock"] = float(blow["knock"]) * ram
	if float(blow["damage"]) <= 0.0:
		return
	body.hit_from = buggies[vehicle].global_position
	body.rammed(buggies[vehicle].velocity)
	buggies[vehicle].feel_body(speed)
	body.show_hit(Zombie.Zone.BLAST if blow["heavy"] else Zombie.Zone.BODY)
	WorldSfx.play_impact("flesh", body.global_position)
	WorldSfx.play_3d("heavy_thud", body.global_position, -4.0 if blow["heavy"] else -10.0, 48.0, 8.0)
	if player and _riding():
		player._mark_hit(Zombie.Zone.BODY, float(blow["damage"]), body.global_position + Vector3.UP * 1.2, body)
	if Net.using_dedicated:
		Net.send({"op": "ow_road", "t": "ow_road", "id": zombie_id, "vehicle": vehicle, "s": snappedf(speed, 0.01)})
	elif is_keeper:
		_accept_roadkill(Net.local_id, {"id": zombie_id, "vehicle": vehicle, "s": speed})
	elif _keeper != 0:
		Net.send_to(_keeper, {"t": "ow_road", "id": zombie_id, "vehicle": vehicle, "s": snappedf(speed, 0.01)})


## A friend's vehicle runs into an infected. Their game and the server reckon what that does. Here it is
## heard, felt by whoever rides along, and throws the body the way the vehicle went.
func _on_buggy_brushed(body: Node3D, speed: float, vehicle: String) -> void:
	if not is_instance_valid(body) or body.get("arena_id") == null or float(Highway.roadkill(speed, int(body.kind), Highway.class_of(vehicle))["damage"]) <= 0.0:
		return
	body.hit_from = buggies[vehicle].global_position
	body.rammed(buggies[vehicle].velocity)
	buggies[vehicle].feel_body(speed)
	WorldSfx.play_impact("flesh", body.global_position)


func _accept_roadkill(from: int, data: Dictionary) -> void:
	var zombie_id := int(data.get("id", 0))
	var vehicle := String(data.get("vehicle", ""))
	var speed := float(data.get("s", 0.0))
	if not Highway.known(vehicle) or not buggies.has(vehicle) or not is_finite(speed):
		return
	if not _zombies.has(zombie_id):
		return
	var buggy: Node3D = buggies[vehicle]
	var driver: Node3D = player if from == Net.local_id else remotes.get(from)
	if driver == null or buggy.seat_of(driver) != 0:
		# The seat message can trail the hit by a moment. Still require the driver to be close.
		if driver == null or driver.global_position.distance_to(buggy.global_position) > 4.0:
			return
	var now := Time.get_ticks_msec()
	if now < int(_road_hit.get(zombie_id, 0)):
		return
	var zombie: CharacterBody3D = _zombies[zombie_id]
	if zombie.global_position.distance_to(buggy.global_position) > Highway.ROAD_RANGE:
		return
	var blow := Highway.roadkill(speed, zombie.kind, Highway.class_of(vehicle))
	var ram: float = float(buggy.ram_power) if buggy.get("ram_power") != null else 1.0
	blow["damage"] = float(blow["damage"]) * ram
	blow["knock"] = float(blow["knock"]) * ram
	if float(blow["damage"]) <= 0.0:
		return
	_road_hit[zombie_id] = now + Highway.ROAD_COOLDOWN_MS
	zombie.hit_from = buggy.global_position
	if from != Net.local_id:
		zombie.rammed(buggy.velocity)
	if not blow["kill"]:
		zombie.velocity += (zombie.global_position - buggy.global_position).slide(Vector3.UP).normalized() * float(blow["knock"])
	_land_hit(from, zombie_id, float(blow["damage"]), Zombie.Zone.BLAST if blow["heavy"] else Zombie.Zone.BODY)


func _downed_near() -> int:
	for id: int in remotes:
		if remotes[id].is_down() and lift.carrier_of(id) == 0 and remotes[id].global_position.distance_to(player.global_position) < REVIVE_RANGE:
			return id
	return -1


func _key_name(action := "interact") -> String:
	if Controller.in_hand():
		return Settings.pad_binding_label(action, Settings.values)
	return Settings.binding_label(action, Settings.values)


func _build_prompt() -> void:
	_prompt = LootHud.new()
	_prompt.name = "WorldPrompt"
	add_child(_prompt)


func _tick_waypoints(delta: float) -> void:
	_travel_wait = maxf(0.0, _travel_wait - delta)
	if _waypoints == null or player == null or zone == null or player.dying or TunnelVaults.are_open() or tunnel_transit.under_way():
		return
	var found := _waypoints.discover(zone.to_local(player.global_position))
	if found == "":
		return
	var point: Dictionary = Regions.waypoint_by_id(found)
	_run_view.announce("WAYPOINT UNLOCKED", String(point.get("name", "FAST TRAVEL")), SupplyView.HOME, "run_start")


## Whether a click on the map would take the player there now. Where the pods run they are the only
## way, and nobody is moved by a map.
func can_travel(id: String) -> bool:
	if TunnelVaults.are_open():
		return false
	return _waypoints != null and _waypoints.is_unlocked(id)


## Clicked on the full map, on a server without the Vault Hub: the old jump from post to post. The
## server places the player.
func fast_travel(id: String) -> void:
	if player == null or zone == null or player.dying or _carrying() or _travel_wait > 0.0 or TunnelVaults.are_open():
		return
	if _waypoints == null or not _waypoints.is_unlocked(id):
		if _run_view:
			_run_view.announce("WAYPOINT LOCKED", "Travel to that region to unlock it", SupplyView.DOWN)
		return
	_travel_wait = 0.8
	if Net.using_dedicated:
		Net.send({"op": "ow_travel", "id": id})
		return
	if is_keeper or Net.peers.is_empty():
		_accept_travel(Net.local_id, id)
		return
	Net.send_to(_keeper, {"t": "ow_travel", "id": id})
	_accept_travel(Net.local_id, id)


func _accept_travel(who: int, id: String) -> void:
	if Regions.waypoint_by_id(id).is_empty() or _waypoints == null:
		return
	var stand := _waypoints.stand_at(id)
	var yaw := float(Regions.waypoint_by_id(id).get("yaw", 0.0))
	if who == Net.local_id:
		_land_travel(zone.to_global(stand), yaw)
	elif remotes.has(who):
		remotes[who].global_position = zone.to_global(stand)
	if is_keeper and not Net.peers.is_empty():
		Net.send({"t": "travel", "id": who, "p": WorldNet.pack_vec3(zone.to_global(stand) + _frame), "yaw": yaw})


func _land_travel(at: Vector3, yaw: float) -> void:
	var buggy := _ridden()
	if buggy and buggy.has_method("exit_vehicle"):
		buggy.exit_vehicle(player)
	if aircraft:
		aircraft.put_down()
	at = _open_ground(zone.to_local(at))
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.rotation.y = yaw
	if player.camera_rig:
		player.camera_rig.yaw = yaw
		player.look_yaw = yaw
	_snap_footing()
	if Boot.map_open:
		_set_map_open(false)
	var here: Vector3 = zone.to_local(at)
	var found := _waypoints.discover(here) if _waypoints and not TunnelVaults.are_open() else ""
	if found != "":
		var point: Dictionary = Regions.waypoint_by_id(found)
		_run_view.announce("WAYPOINT UNLOCKED", String(point.get("name", "FAST TRAVEL")), SupplyView.HOME, "run_start")
	elif _run_view:
		_run_view.announce("FAST TRAVEL", String(Regions.region_at(Vector2(here.x, here.z)).get("name", "")).to_upper(), SupplyView.HOME)


## Nothing here has a baked way through it, so zombies come straight on.
func _nav_area_for(_at: Vector3) -> Rect2:
	return Rect2()
