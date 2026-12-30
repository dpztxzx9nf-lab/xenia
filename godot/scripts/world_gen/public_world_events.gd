class_name PublicWorldEvents
extends Node3D
## Server-wide public world events and the Dying Light-style night risk multiplier.
##
## Every Live PLAY game that shares the world clock sees the same event: the slot, the
## kind and the landing site are worked out from that clock alone. The dedicated server
## and the keeper bind a zombie pack to the live site; each player's own game draws the
## wreck, the drop or the blackout and keeps that player's salvage.
##
##   PublicWorldEvents.get_night_loot_bonus()  # 1.0 by day, 2.0 after sunset until dawn

const TopBanners := preload("res://scripts/hud/top_banners.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Cargo := preload("res://scripts/supply_drop.gd")
const SignalSmoke := preload("res://scripts/world_gen/supply_drops/signal_smoke.gd")
const Spill := preload("res://scripts/world_gen/loot_spill.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

enum Kind { NONE, CRASH_SITE, NIGHT_DROP, BLACKOUT }
enum Phase { IDLE, LIVE, DONE }

## About nine minutes, inside the eight-to-ten window.
const SLOT_SECONDS := 540.0
const HOLD_SECONDS := 90.0
const HOLD_RANGE := 28.0
const CLAIM_RANGE := 3.2
const PACK_SPREAD := 14.0
const PACK_WAKE := 150.0
const PACK_SLEEP := 210.0
const CRASH_PACK := 8
const DROP_PACK := 5
const BLACKOUT_PACK := 11
const EVENT_SCORE := 8
const NIGHT_MULT := 2.0
const ALERT_NIGHT := 1.22
const SMOKE_TALL := 92.0
const TOAST_FOR := 4.2

const CRASH_SITES: Array[Array] = [
	[&"camp", 70.0, 48.0],
	[&"airfield", 88.0, 78.0],
	[&"lighthouse", -36.0, 68.0],
]
const DROP_SITES: Array[Array] = [
	[&"main_street", -30.0, 130.0],
	[&"timber_lodge", -52.0, -34.0],
	[&"desert_rose_motel", 10.0, -62.0],
	[&"kelp_bay_port", -40.0, -40.0],
	[&"kelp_bay_city", 0.0, 0.0],
	[&"maple_heights", 62.0, -4.0],
	[&"millbrook", 38.0, -18.0],
	[&"cinder_ridge", -84.0, 84.0],
	[&"silver_gulch", -60.0, 44.0],
	[&"gull_cove", -70.0, 8.0],
]
const BLACKOUT_POIS: Array[StringName] = [
	&"main_street", &"camp", &"timber_lodge", &"fire_lookout",
	&"desert_rose_motel", &"airfield", &"kelp_bay_port", &"lighthouse", &"kelp_bay_city", &"maple_heights",
	&"millbrook",
	&"cinder_ridge",
	&"silver_gulch",
	&"gull_cove",
]

const TITLES := {
	Kind.CRASH_SITE: "CRASHED CARGO PLANE",
	Kind.NIGHT_DROP: "NIGHT SUPPLY DROP",
	Kind.BLACKOUT: "POI POWER GRID SURGE",
}
const INK := Color("FFF4D6")
const AMBER := Color("FFB03A")
const CRIMSON := Color("E23A3A")
const SMOKE := Color("3A3E44")
const HULL := Color("6A7068")
const HULL_DARK := Color("3E4440")
const RUST := Color("8A4A28")

## Last hour any live world reported. Other systems read the night bonus from this.
static var _hour := 9.0
static var _night := false

var zone: Node3D
var player: Node3D
var host: Node
var draws := true

var kind := Kind.NONE
var phase := Phase.IDLE
var slot := -1
var site := Vector3.ZERO
var poi := &""
var title := ""
var left := 0.0
var hold := 0.0
var crates_left := 0
var beacon_on := false
var forced := false

var _clock := 0.0
var _seen_slot := -2
var _claimed: Array[bool] = []
var _stage: Node3D
var _beacon: OmniLight3D
var _smoke: SignalSmoke
var _crates: Array[Node3D] = []
var _layer: CanvasLayer
var _toast: Control
var _toast_big: Label
var _toast_small: Label
var _toast_left := 0.0
var _pill: Label
var _pulse := 0.0


static func is_night_hour(hour: float) -> bool:
	var phase := WorldAtmosphere.phase_at(hour)
	return phase == WorldAtmosphere.Phase.NIGHT or phase == WorldAtmosphere.Phase.DUSK


static func night_multiplier_at(hour: float) -> float:
	return NIGHT_MULT if is_night_hour(hour) else 1.0


static func refresh_night_from_hour(hour: float) -> void:
	_hour = hour
	_night = is_night_hour(hour)


## 1.0 by day, 2.0 after sunset until dawn. Loot rollers and score can query this.
static func get_night_loot_bonus() -> float:
	return NIGHT_MULT if _night else 1.0


static func night_multiplier() -> float:
	return get_night_loot_bonus()


static func score_for(base: int) -> int:
	return maxi(0, int(round(float(base) * night_multiplier())))


static func alertness_scale() -> float:
	return ALERT_NIGHT if _night else 1.0


static func slot_of(clock: float) -> int:
	return int(floor(maxf(clock, 0.0) / SLOT_SECONDS))


static func kind_of_slot(which: int) -> Kind:
	return (posmod(which, 3) + 1) as Kind


static func site_of_slot(which: int, what: Kind) -> Vector3:
	match what:
		Kind.CRASH_SITE:
			return Places.stand(CRASH_SITES[posmod(which * 5 + 1, CRASH_SITES.size())])
		Kind.NIGHT_DROP:
			return Places.stand(DROP_SITES[posmod(which * 3 + 2, DROP_SITES.size())])
		Kind.BLACKOUT:
			var id: StringName = BLACKOUT_POIS[posmod(which * 7 + 4, BLACKOUT_POIS.size())]
			return Places.field_site(id)
		_:
			return Vector3.ZERO


static func poi_of_slot(which: int, what: Kind) -> StringName:
	match what:
		Kind.CRASH_SITE:
			return CRASH_SITES[posmod(which * 5 + 1, CRASH_SITES.size())][0]
		Kind.NIGHT_DROP:
			return DROP_SITES[posmod(which * 3 + 2, DROP_SITES.size())][0]
		Kind.BLACKOUT:
			return BLACKOUT_POIS[posmod(which * 7 + 4, BLACKOUT_POIS.size())]
		_:
			return &""


static func pack_count_for(what: Kind) -> int:
	match what:
		Kind.CRASH_SITE:
			return CRASH_PACK
		Kind.NIGHT_DROP:
			return DROP_PACK
		Kind.BLACKOUT:
			return BLACKOUT_PACK
		_:
			return 0


func setup(world: Node3D, who: Node3D = null, owner_play: Node = null, show := true) -> void:
	name = "PublicWorldEvents"
	zone = world
	player = who
	host = owner_play
	draws = show


func _ready() -> void:
	if zone:
		global_transform = zone.global_transform
	if draws and DisplayServer.get_name() != "headless":
		_build_hud()
	_stage = Node3D.new()
	_stage.name = "EventStage"
	add_child(_stage)


func live() -> bool:
	return phase == Phase.LIVE and kind != Kind.NONE


func map_spot() -> Vector2:
	if not live():
		return Vector2.INF
	return Vector2(site.x, site.z)


func beacon_lit() -> bool:
	return live() and beacon_on


func pack_row() -> Dictionary:
	if not live():
		return {
			"at": Vector3.ZERO, "spread": PACK_SPREAD, "count": 0, "left": 0, "rest": 99999.0,
			"awake": false, "wake": PACK_WAKE, "sleep": PACK_SLEEP, "public_event": true, "due": 0,
		}
	return {
		"at": site, "spread": PACK_SPREAD, "count": pack_count_for(kind), "left": 0, "rest": 0.0,
		"awake": false, "wake": PACK_WAKE, "sleep": PACK_SLEEP, "public_event": true,
	}


## Keep a reserved pack at the end of the world's pack list in step with the live event.
func bind_pack(packs: Array) -> int:
	var index := pack_index(packs)
	if index < 0:
		packs.append(pack_row())
		index = packs.size() - 1
	var pack: Dictionary = packs[index]
	var row := pack_row()
	var moved: bool = pack.get("at", Vector3.ZERO) != row["at"] or int(pack.get("count", 0)) != int(row["count"])
	pack["at"] = row["at"]
	pack["spread"] = row["spread"]
	pack["count"] = row["count"]
	pack["wake"] = row["wake"]
	pack["sleep"] = row["sleep"]
	pack["public_event"] = true
	if not live():
		pack["rest"] = 99999.0
		pack["due"] = 0
	elif moved:
		pack["rest"] = 0.0
		pack["met"] = false
		pack["awake"] = false
		pack["left"] = 0
		pack["due"] = 0
	packs[index] = pack
	return index


static func pack_index(packs: Array) -> int:
	# Hardly anything is ever put behind it.
	for i in range(maxi(packs.size() - 3, 0), packs.size()):
		if packs[i].get("public_event", false):
			return i
	for i in packs.size():
		if packs[i].get("public_event", false):
			return i
	return -1


func world_clock() -> float:
	if zone and zone.get("atmosphere"):
		return float(zone.atmosphere._seconds)
	return _clock


func tick(delta: float) -> void:
	_clock = world_clock()
	if zone and zone.get("atmosphere"):
		refresh_night_from_hour(zone.atmosphere.time_of_day)
	_pulse += delta
	if not forced:
		_follow_clock()
	elif live():
		left = maxf(0.0, left - delta)
		if left <= 0.0:
			expire()
	if live():
		_tick_live(delta)
	_paint(delta)
	_tick_hud(delta)
	if host and host.get("field_hud"):
		host.field_hud.event_at = map_spot()


func force(what: Kind, at := Vector3.INF, hold_for := SLOT_SECONDS) -> void:
	forced = true
	_begin(what, at if at.is_finite() else site_of_slot(0, what), poi_of_slot(0, what), hold_for, 0)


func complete() -> void:
	if not live():
		return
	phase = Phase.DONE
	_award()
	_clear_stage()
	beacon_on = false
	_announce_end("EVENT COMPLETE", title)


func expire() -> void:
	if phase == Phase.IDLE and kind == Kind.NONE:
		_clear_stage()
		return
	phase = Phase.IDLE
	kind = Kind.NONE
	beacon_on = false
	crates_left = 0
	hold = 0.0
	_clear_stage()
	forced = false


func try_claim(spot: Vector3) -> bool:
	if not live() or kind == Kind.BLACKOUT:
		return false
	var here: Vector3 = zone.to_local(spot) if zone else spot
	for i in _claimed.size():
		if _claimed[i]:
			continue
		var crate_at := site
		if i < _crates.size():
			crate_at = site + _crates[i].position
		if Vector2(here.x - crate_at.x, here.z - crate_at.z).length() > CLAIM_RANGE:
			continue
		if absf(here.y - crate_at.y) > 3.4:
			continue
		_claimed[i] = true
		crates_left = maxi(0, crates_left - 1)
		_grant_loot(crate_at + Vector3.UP * 0.6)
		if draws and i < _crates.size():
			_open_crate(_crates[i])
		if crates_left <= 0:
			complete()
		return true
	return false


func _follow_clock() -> void:
	var now := slot_of(_clock)
	if now == slot and (live() or phase == Phase.DONE):
		left = SLOT_SECONDS - fposmod(_clock, SLOT_SECONDS)
		if left <= 0.05:
			expire()
		return
	if now == slot and phase == Phase.IDLE:
		return
	if live() or phase == Phase.DONE:
		expire()
	slot = now
	var what := kind_of_slot(now)
	_begin(what, site_of_slot(now, what), poi_of_slot(now, what), SLOT_SECONDS - fposmod(_clock, SLOT_SECONDS), now)


func _begin(what: Kind, at: Vector3, place: StringName, life: float, which: int) -> void:
	kind = what
	phase = Phase.LIVE
	slot = which
	poi = place
	site = at
	if not is_finite(site.y):
		site.y = Places.height_at(site.x, site.z)
	title = "%s  ·  %s" % [TITLES.get(what, "WORLD EVENT"), Places.place_name(place) if place != &"" else Places.title_at(site.x, site.z)]
	left = maxf(life, 1.0)
	hold = 0.0
	beacon_on = true
	_claimed.clear()
	crates_left = 2 if what == Kind.CRASH_SITE else (1 if what == Kind.NIGHT_DROP else 0)
	for i in crates_left:
		_claimed.append(false)
	_build_stage()
	if _seen_slot != which or forced:
		_announce(TITLES.get(what, "WORLD EVENT"), _line_for(what))
		_seen_slot = which


func _line_for(what: Kind) -> String:
	match what:
		Kind.CRASH_SITE:
			return "Salvage the open tail ramp"
		Kind.NIGHT_DROP:
			return "Follow the flare smoke to the pod"
		Kind.BLACKOUT:
			return "Hold %s for 90 seconds" % Places.place_name(poi)
		_:
			return ""


func _tick_live(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var here: Vector3 = zone.to_local(player.global_position) if zone else player.global_position
	if kind == Kind.BLACKOUT:
		var gap := Vector2(here.x - site.x, here.z - site.z).length()
		if gap <= HOLD_RANGE and player.get("health") != null and float(player.health) > 0.0:
			hold += delta
			if hold >= HOLD_SECONDS:
				complete()
		return
	if crates_left > 0:
		try_claim(player.global_position)


func _grant_loot(from: Vector3) -> void:
	if player == null:
		return
	var bonus := get_night_loot_bonus()
	var pool: Array[String] = Pickup.HEAVY if bonus > 1.0 else Pickup.RARE
	Spill.burst(host, zone.to_global(from) if zone else from, [["ammo", 2 if bonus > 1.0 else 1], ["medkit", 1], ["gun", 1, pool[slot % pool.size()] if slot >= 0 else pool[0]]])
	if host and host.get("player") and host.player.get("kills") != null:
		host.player.kills += score_for(EVENT_SCORE)


func _award() -> void:
	if kind != Kind.BLACKOUT or player == null:
		return
	var bonus := get_night_loot_bonus()
	if player.has_method("add_ammo"):
		player.add_ammo()
		player.add_ammo()
	if player.has_method("heal"):
		player.heal(25.0 * bonus)
	if player.has_method("add_armor"):
		player.add_armor(20.0 * bonus)
	if host and host.get("player") and host.player.get("kills") != null:
		host.player.kills += score_for(EVENT_SCORE * 2)


func _clear_stage() -> void:
	if _stage == null:
		return
	for child in _stage.get_children():
		_stage.remove_child(child)
		child.free()
	_crates.clear()
	_beacon = null
	_smoke = null
	_stage.visible = false


func _build_stage() -> void:
	_clear_stage()
	if _stage == null:
		return
	_stage.visible = true
	_stage.position = site
	if not draws:
		return
	match kind:
		Kind.CRASH_SITE:
			_build_crash()
		Kind.NIGHT_DROP:
			_build_drop()
		Kind.BLACKOUT:
			_build_blackout()
	_beacon = OmniLight3D.new()
	_beacon.name = "EventBeacon"
	_beacon.light_color = AMBER if kind != Kind.NIGHT_DROP else CRIMSON
	_beacon.omni_range = 48.0
	_beacon.light_energy = 6.5
	_beacon.shadow_enabled = false
	_beacon.position = Vector3(0, 6.5, 0)
	_stage.add_child(_beacon)
	var lamp := _mesh_box(Vector3(0.28, 0.28, 0.28), AMBER if kind != Kind.BLACKOUT else CRIMSON, true)
	lamp.position = Vector3(0, 6.5, 0)
	_stage.add_child(lamp)


func _build_crash() -> void:
	var hull := Node3D.new()
	hull.name = "Fuselage"
	hull.rotation_degrees = Vector3(8.0, 28.0, -16.0)
	hull.position = Vector3(0, 1.6, 0)
	_stage.add_child(hull)
	var tube := _mesh_cyl(1.55, 14.5, HULL)
	tube.rotation_degrees = Vector3(90, 0, 0)
	hull.add_child(tube)
	var nose := _mesh_cyl(1.15, 2.4, HULL_DARK)
	nose.rotation_degrees = Vector3(90, 0, 0)
	nose.position = Vector3(0, 0, 8.2)
	hull.add_child(nose)
	var wing := _mesh_box(Vector3(16.0, 0.22, 2.4), HULL_DARK)
	wing.position = Vector3(0, 0.2, 0.4)
	hull.add_child(wing)
	var tail := _mesh_box(Vector3(5.2, 0.18, 1.4), HULL)
	tail.position = Vector3(0, -6.4, 0.2)
	hull.add_child(tail)
	var fin := _mesh_box(Vector3(0.18, 2.6, 1.8), HULL_DARK)
	fin.position = Vector3(0, -6.6, 1.4)
	hull.add_child(fin)
	var ramp := _mesh_box(Vector3(2.4, 0.12, 3.2), RUST)
	ramp.position = Vector3(0, -8.4, -0.4)
	ramp.rotation_degrees = Vector3(28, 0, 0)
	hull.add_child(ramp)
	_add_solid(Vector3(0, 1.5, 0), Vector3(4.2, 3.2, 14.0))
	_smoke = _column(SMOKE, SMOKE_TALL, 3.4, false)
	_smoke.position = Vector3(0.6, 2.4, 0.6)
	_stage.add_child(_smoke)
	_spawn_crate(Vector3(-0.7, 0.55, -2.4))
	_spawn_crate(Vector3(0.8, 0.55, -3.1))


func _build_drop() -> void:
	var pod := _mesh_cyl(0.85, 1.7, Color("4A5244"))
	pod.position = Vector3(0, 0.9, 0)
	_stage.add_child(pod)
	var band := _mesh_box(Vector3(1.8, 0.16, 1.8), AMBER)
	band.position = Vector3(0, 1.15, 0)
	_stage.add_child(band)
	_add_solid(Vector3(0, 0.85, 0), Vector3(1.8, 1.7, 1.8))
	_smoke = _column(Color("E24A28"), 38.0, 2.2)
	_smoke.position = _on_ground(Vector3(1.9, 0, 0.9))
	_stage.add_child(_smoke)
	var chute := Node3D.new()
	chute.set_script(Cargo)
	_stage.add_child(chute)
	for step in Cargo.chute_steps():
		chute.build_chute(step, func(at: Vector3) -> float: return _on_ground(at).y)
	_spawn_crate(Vector3(0, 0.15, 1.6))


func _build_blackout() -> void:
	for i in 4:
		var angle := float(i) * TAU * 0.25
		var post := _mesh_box(Vector3(0.22, 4.4, 0.22), Color("2A2E32"))
		post.position = Vector3(cos(angle) * 7.5, 2.2, sin(angle) * 7.5)
		_stage.add_child(post)
		var head := _mesh_box(Vector3(0.7, 0.18, 0.4), CRIMSON, true)
		head.position = post.position + Vector3(0, 2.3, 0)
		_stage.add_child(head)
	var ring := _mesh_cyl(HOLD_RANGE, 0.08, Color(CRIMSON, 0.35), true)
	ring.position = Vector3(0, 0.06, 0)
	_stage.add_child(ring)
	_smoke = _column(Color("5A2030"), 24.0, 2.2)
	_smoke.position = _on_ground(Vector3(2.4, 0, 1.2))
	_stage.add_child(_smoke)


func _spawn_crate(at: Vector3) -> void:
	var crate := Node3D.new()
	crate.name = "Salvage%d" % _crates.size()
	crate.position = at
	crate.add_child(_mesh_box(Vector3(1.15, 0.72, 0.82), Color("6B5A32")))
	var lid := _mesh_box(Vector3(1.18, 0.1, 0.86), AMBER)
	lid.position = Vector3(0, 0.4, 0)
	lid.name = "Lid"
	crate.add_child(lid)
	_stage.add_child(crate)
	_crates.append(crate)


func _open_crate(crate: Node3D) -> void:
	var dark := _mesh_box(Vector3(1.0, 0.006, 0.68), Color("14110D"))
	dark.position.y = 0.362
	crate.add_child(dark)
	var swing := crate.create_tween().set_parallel()
	swing.tween_property(crate.get_node(^"Lid"), ^"position", Vector3(0, 0.12, -0.58), 0.35)
	swing.tween_property(crate.get_node(^"Lid"), ^"rotation:x", 1.2, 0.35)


func _column(tint: Color, tall: float, wide: float, canned := true) -> SignalSmoke:
	var smoke := SignalSmoke.new()
	smoke.setup(tint, tall, wide, Vector3.ZERO, canned)
	return smoke


## In the space of the stage.
func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, Places.height_at(site.x + at.x, site.z + at.z) - site.y, at.z)


func _mesh_box(size: Vector3, tint: Color, glow := false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _painted(mesh, tint, glow)


func _mesh_cyl(radius: float, height: float, tint: Color, glow := false) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	return _painted(mesh, tint, glow)


func _painted(mesh: Mesh, tint: Color, glow: bool) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	var paint := StandardMaterial3D.new()
	paint.albedo_color = tint
	paint.roughness = 0.72
	if glow or tint.a < 0.99:
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		paint.emission_enabled = glow
		paint.emission = Color(tint.r, tint.g, tint.b)
		paint.emission_energy_multiplier = 2.4 if glow else 0.0
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if glow else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	piece.material_override = paint
	return piece


func _add_solid(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = size
	shape.shape = block
	shape.position = at
	body.add_child(shape)
	_stage.add_child(body)


func _paint(delta: float) -> void:
	if _stage:
		_stage.visible = live()
	if _beacon:
		var flash := 0.45 + 0.55 * absf(sin(_pulse * 6.2))
		_beacon.visible = live()
		_beacon.light_energy = 3.2 + 5.0 * flash
	if _smoke:
		if _smoke.night != (WorldStimuli.darkness > 0.45):
			_smoke.set_night(not _smoke.night)
		_smoke.tick(delta)


func _build_hud() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 4
	_layer.name = "PublicEventHud"
	add_child(_layer)
	_toast = Control.new()
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.offset_top = 128.0
	_toast.offset_bottom = 188.0
	_toast.offset_left = -260.0
	_toast.offset_right = 260.0
	_layer.add_child(_toast)
	TopBanners.join(_toast, TopBanners.Row.EVENT)
	_toast_big = Label.new()
	_toast_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_big.add_theme_font_size_override("font_size", 22)
	_toast_big.add_theme_color_override("font_color", AMBER)
	_toast_big.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_toast_big.offset_bottom = 28.0
	_toast.add_child(_toast_big)
	_toast_small = Label.new()
	_toast_small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_small.add_theme_font_size_override("font_size", 16)
	_toast_small.add_theme_color_override("font_color", INK)
	_toast_small.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_toast_small.offset_top = 28.0
	_toast_small.offset_bottom = 52.0
	_toast.add_child(_toast_small)
	_toast.modulate.a = 0.0
	_pill = Label.new()
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_pill.offset_top = 108.0
	_pill.offset_bottom = 130.0
	_pill.offset_left = -92.0
	_pill.offset_right = 92.0
	_pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pill.add_theme_font_size_override("font_size", 15)
	_pill.add_theme_color_override("font_color", Color("FFD4A8"))
	_pill.text = "NIGHT BONUS  ×2.0"
	_pill.visible = false
	_layer.add_child(_pill)
	TopBanners.join(_pill, TopBanners.Row.NIGHT)


func _announce(big: String, small: String) -> void:
	if _toast_big == null:
		return
	_toast_big.text = big
	_toast_small.text = small
	_toast_left = TOAST_FOR
	_toast.modulate.a = 1.0


func _announce_end(big: String, small: String) -> void:
	_announce(big, small)


func _tick_hud(delta: float) -> void:
	if _layer == null:
		return
	_layer.visible = not Boot.map_open
	if _pill:
		_pill.visible = _night
		_pill.modulate.a = 0.72 + 0.28 * absf(sin(_pulse * 2.4))
	if _toast == null:
		return
	_toast_left = maxf(0.0, _toast_left - delta)
	if _toast_left <= 0.0:
		_toast.modulate.a = move_toward(_toast.modulate.a, 0.0, delta * 2.4)
	elif not HUD_PREFS.reduced_flashes():
		_toast.modulate.a = 1.0
