extends Node3D
## What a field supply drop looks like: a crate under a parachute, a canister of
## smoke beside where it comes down, which is a flare by night, and the banner that tells the world where it is coming down.

const TopBanners := preload("res://scripts/hud/top_banners.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Events := preload("res://scripts/world_gen/world_events.gd")

const Meshes := preload("res://scripts/world_gen/supply_drops/supply_drop_meshes.gd")
const Cargo := preload("res://scripts/supply_drop.gd")
const SignalSmoke := preload("res://scripts/world_gen/supply_drops/signal_smoke.gd")

const ORANGE := Color("E36A1F")
const COLUMN := 110.0  # Metres of smoke.
const SIGNAL_AT := Vector3(1.75, 0, 0.75)  # From the crate, so the smoke is never around it.

var zone: Node3D
var player: Node3D
var state: Dictionary = {}
var hot: Array[Dictionary] = []

var _crate: Node3D
var _chute: Node3D
var _signal: SignalSmoke
var _lamp: MeshInstance3D
var _cover: StaticBody3D
var _layer: CanvasLayer
var _banner: Control
var _big: Label
var _small: Label
var _fade: Tween
var _seen_id := -1
var _seen_phase := -1
var _signal_for := -1  # The drop that it stands beside.
var _opened := false
var _cloth: Node3D  # The parachute on the ground, once the crate is down.
var _cloth_step := 0
var _cloth_for := -1
var _shown_fall := 1.0


func _ready() -> void:
	name = "WorldDropView"
	_build_crate()
	_build_hud()
	visible = false


func follow_drop(next: Dictionary) -> void:
	state = next
	if next.is_empty() or int(next.get("phase", Events.DropPhase.IDLE)) == Events.DropPhase.IDLE:
		_hide()
		_seen_phase = Events.DropPhase.IDLE
		return
	visible = true
	var phase: int = next["phase"]
	var fresh: bool = int(next["id"]) != _seen_id
	if fresh and phase == Events.DropPhase.INCOMING:
		announce("SUPPLY DROP INBOUND", "Near %s" % Places.place_name(Places.poi_ids()[int(next["poi"])]), ORANGE, "run_start")
	elif not fresh and phase != _seen_phase:
		match phase:
			Events.DropPhase.LANDED:
				announce("SUPPLY DROP LANDED", "Race to %s and claim the crate" % Places.place_name(Places.poi_ids()[int(next["poi"])]), ORANGE, "run_start")
			Events.DropPhase.CLAIMED:
				var who := String(next.get("name", "A survivor"))
				announce("SUPPLY DROP CLAIMED", "%s took the crate" % who, Color("6FE07F"), "pickup")
			Events.DropPhase.EXPIRED:
				announce("SUPPLY DROP EXPIRED", "The crate was left too long", Color("FF5A4A"))
	_seen_id = int(next["id"])
	_seen_phase = phase
	var fall := float(next.get("fall", 1.0))
	if fresh or phase != Events.DropPhase.INCOMING:
		_shown_fall = fall
	else:
		_shown_fall = maxf(_shown_fall, fall)
	_place()


func follow_hot(rows: Array[Dictionary]) -> void:
	hot = rows


func announce(big: String, small: String, tint: Color, cue := "") -> void:
	_big.text = big
	_big.add_theme_color_override("font_color", tint)
	_small.text = small
	if _fade:
		_fade.kill()
	_banner.modulate.a = 1.0 if HUD_PREFS.reduced_flashes() else 0.0
	_fade = create_tween()
	_fade.tween_property(_banner, "modulate:a", 1.0, 0.15)
	_fade.tween_interval(3.2)
	_fade.tween_property(_banner, "modulate:a", 0.0, 0.5)
	if cue != "" and player and player.get("_audio"):
		player._audio.play_cue(cue)
	if cue == "pickup" and player:
		WorldSfx.play_pickup(player.global_position)


func crate_world() -> Vector3:
	if state.is_empty() or zone == null:
		return Vector3.ZERO
	var at: Vector3 = state["at"]
	var fall := _shown_fall if int(state.get("phase", 0)) == Events.DropPhase.INCOMING else float(state.get("fall", 1.0))
	var y: float = at.y + Events.ALTITUDE * (1.0 - fall)
	return zone.to_global(Vector3(at.x, y, at.z))


## It has landed and nobody has claimed it.
func waits() -> bool:
	return not state.is_empty() and int(state.get("phase", 0)) == Events.DropPhase.LANDED


func near_crate(spot: Vector3, reach := Events.CLAIM_RANGE) -> bool:
	if state.is_empty() or int(state.get("phase", 0)) != Events.DropPhase.LANDED or zone == null:
		return false
	var here: Vector3 = zone.to_local(spot)
	var at: Vector3 = state["at"]
	return Vector2(here.x - at.x, here.z - at.z).length() <= reach and absf(here.y - at.y) < 3.2


func drop_map_spot() -> Vector2:
	if state.is_empty() or int(state.get("phase", 0)) == Events.DropPhase.IDLE:
		return Vector2.INF
	var at: Vector3 = state["at"]
	return Vector2(at.x, at.z)


func hotspots_for_map() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	for row in hot:
		if float(row.get("cool", 0.0)) > 0.0:
			continue
		var at := Places.field_site(Places.poi_ids()[int(row["poi"])])
		spots.append(Vector2(at.x, at.z))
	return spots


func _process(delta: float) -> void:
	if not visible or zone == null:
		return
	if int(state.get("phase", 0)) == Events.DropPhase.INCOMING:
		_shown_fall = minf(1.0, _shown_fall + delta / Events.FALL_TIME)
	_place()
	_tick_night(delta)
	_banner.visible = not Boot.map_open


func _place() -> void:
	if state.is_empty() or zone == null:
		return
	var at: Vector3 = state["at"]
	var fall := _shown_fall if int(state["phase"]) == Events.DropPhase.INCOMING else float(state.get("fall", 1.0))
	var phase: int = state["phase"]
	var sway := sin(Time.get_ticks_msec() * 0.0017) * 1.4 * (1.0 - fall)
	var y: float = at.y + Events.ALTITUDE * (1.0 - fall)
	global_position = zone.to_global(Vector3(at.x + sway, y, at.z + sway * 0.4))
	_chute.visible = phase == Events.DropPhase.INCOMING
	var claimed := phase == Events.DropPhase.CLAIMED
	if claimed != _opened:
		_opened = claimed
		if claimed:
			Meshes.open_lid(_crate)
		else:
			(_crate.get_node("Lid") as Node3D).rotation.x = 0.0
	_lay_cloth(at, phase != Events.DropPhase.INCOMING)
	_mark(phase in [Events.DropPhase.INCOMING, Events.DropPhase.LANDED], at)
	_cover.process_mode = Node.PROCESS_MODE_INHERIT if phase != Events.DropPhase.INCOMING else Node.PROCESS_MODE_DISABLED
	_cover.global_position = zone.to_global(Vector3(at.x, at.y, at.z))


func _tick_night(delta: float) -> void:
	var night := 0.0
	if zone and zone.get("atmosphere"):
		night = WorldAtmosphere.light_trigger_at(zone.atmosphere.time_of_day)
	_lamp.visible = fmod(Time.get_ticks_msec() * 0.001, 0.9) < 0.5
	if _signal:
		if _signal.night != (night > 0.2):
			_signal.set_night(night > 0.2)
		_signal.tick(delta)


func _hide() -> void:
	visible = false
	_mark(false, Vector3.ZERO)
	if _cover:
		_cover.process_mode = Node.PROCESS_MODE_DISABLED


## It is laid out while the crate still hangs in the air, a few steps in each frame.
func _lay_cloth(at: Vector3, down: bool) -> void:
	if _cloth_for != _seen_id:
		_cloth_for = _seen_id
		_cloth_step = 0
		if _cloth:
			_cloth.queue_free()
		_cloth = Node3D.new()
		_cloth.set_script(Cargo)
		_cloth.top_level = true
		add_child(_cloth)
	for i in mini(6, Cargo.chute_steps() - _cloth_step):
		_cloth.build_chute(_cloth_step, func(by: Vector3) -> float: return Places.height_at(at.x + by.x, at.z + by.z) - at.y)
		_cloth_step += 1
	_cloth.visible = down
	_cloth.global_position = zone.to_global(at)


## The canister stands on the ground beside the spot where the crate lands.
func _mark(on: bool, at: Vector3) -> void:
	var wanted := _seen_id if on else -1
	if wanted != _signal_for:
		_signal_for = wanted
		if _signal:
			_signal.queue_free()
			_signal = null
		if on:
			var air: Variant = zone.get("atmosphere")
			_signal = SignalSmoke.new()
			_signal.name = "Smoke"
			_signal.top_level = true
			_signal.setup(Meshes.SMOKE, COLUMN, 4.0, air.weather.wind() if air and air.weather else Vector3.ZERO)
			add_child(_signal)
	if _signal:
		var foot := at + SIGNAL_AT
		foot.y = Places.height_at(foot.x, foot.z)
		_signal.global_position = zone.to_global(foot)


func _build_crate() -> void:
	_crate = Meshes.crate()
	add_child(_crate)
	_lamp = _crate.get_node("BeaconLed")
	_chute = Meshes.parachute()
	add_child(_chute)
	_cover = StaticBody3D.new()
	_cover.collision_layer = 1
	_cover.collision_mask = 0
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Meshes.CRATE_SIZE
	shape.shape = block
	shape.position.y = block.size.y * 0.5
	_cover.add_child(shape)
	add_child(_cover)


func _build_hud() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 5
	add_child(_layer)
	_banner = Control.new()
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_top = 118.0
	_banner.offset_bottom = 118.0
	_layer.add_child(_banner)
	TopBanners.join(_banner, TopBanners.Row.AIR_DROP)
	_big = _words(0, 40, Color.WHITE)
	_small = _words(48, 20, Color("FFF4D6"))
	_banner.modulate.a = 0.0
	_banner.scale = Vector2.ONE * HUD_PREFS.hud_scale()


func _words(top: float, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.position = Vector2(-450, top)
	label.size = Vector2(900, size + 10)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	label.add_theme_constant_override("shadow_offset_y", 2)
	HUD_PREFS.contrast_label(label)
	_banner.add_child(label)
	return label
