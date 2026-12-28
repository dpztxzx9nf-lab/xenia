class_name GlobeHeatmaps
extends Node
## Recent decaying world activity, drawn as heatmap cells on Planet Xenia and the flat map.
##
## Combat comes from WorldStimuli gunshots and blasts. Threat follows live zombie packs and
## night sieges. Power follows claimed bases with the breaker up, open bunker vaults, live
## supply drops and POI raids.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Pins := preload("res://scripts/world_gen/map_pins.gd")
const Weekly := preload("res://scripts/world_gen/weekly_modifiers.gd")

enum Layer { OFF, COMBAT, THREAT, POWER }

const LAYER_IDS: Array[StringName] = [&"off", &"combat", &"threat", &"power"]
const LAYER_TITLES: Array[String] = ["OFF", "COMBAT", "THREAT", "POWER"]
const LAYER_HINTS: Array[String] = [
	"Clean map",
	"Combat and noise",
	"Threat and horde pressure",
	"Power and loot grid",
]
const CELL := 420.0
const HALF_LIFE := 48.0
const LIVE_HOLD := 2.4
const READ_EVERY := 0.25
const MOST_CELLS := 72
const GLOW := 1.55
const AMBER := Color("FFB52E")
const EMBER := Color("FF4A2A")
const CRIMSON := Color("FF2E3A")
const VIOLET := Color("B366FF")
const CYAN := Color("3FD6FF")
const EMERALD := UiKit.GOOD

static var live: GlobeHeatmaps
static var layer := Layer.OFF

var host: Node
var zone: Node3D
var _combat: Dictionary = {}
var _threat: Dictionary = {}
var _power: Dictionary = {}
var _clock := 0.0
var _unread := 0.0
var _globe_root: Node3D
var _globe_cells: Array[MeshInstance3D] = []
var _disc: Mesh
var _paint: StandardMaterial3D
var _seen_noises: Dictionary = {}


static func boot(owner_play: Node, world: Node3D) -> GlobeHeatmaps:
	var made := GlobeHeatmaps.new()
	made.setup(owner_play, world)
	return made


func setup(owner_play: Node, world: Node3D) -> void:
	name = "GlobeHeatmaps"
	host = owner_play
	zone = world
	live = self


func _ready() -> void:
	live = self


func _exit_tree() -> void:
	if live == self:
		live = null


func _process(delta: float) -> void:
	_clock += delta
	_unread += delta
	if _unread < READ_EVERY:
		return
	decay(_unread)
	_unread = 0.0
	if host:
		harvest()


static func set_layer(which: int) -> void:
	layer = clampi(which, Layer.OFF, Layer.POWER)


static func layer_id() -> StringName:
	return LAYER_IDS[layer]


static func cycle_layer() -> int:
	set_layer((layer + 1) % Layer.size())
	return layer


func reset() -> void:
	_combat.clear()
	_threat.clear()
	_power.clear()
	_seen_noises.clear()


func note_combat(spot: Vector2, strength := 1.0) -> void:
	_add(_combat, spot, strength, HALF_LIFE)


func note_threat(spot: Vector2, strength := 1.0) -> void:
	_add(_threat, spot, strength, LIVE_HOLD)


func note_power(spot: Vector2, strength := 1.0) -> void:
	_add(_power, spot, strength, LIVE_HOLD)


func keep_combat(spot: Vector2, strength := 1.0) -> void:
	_keep(_combat, spot, strength, HALF_LIFE)


func keep_threat(spot: Vector2, strength := 1.0) -> void:
	_keep(_threat, spot, strength, LIVE_HOLD)


func keep_power(spot: Vector2, strength := 1.0) -> void:
	_keep(_power, spot, strength, LIVE_HOLD)


func decay(delta: float) -> void:
	_fade(_combat, delta, HALF_LIFE)
	_fade(_threat, delta, LIVE_HOLD)
	_fade(_power, delta, LIVE_HOLD)


func intensity_at(which: int, spot: Vector2) -> float:
	var bag := _bag(which)
	var key := _key(spot)
	if not bag.has(key):
		return 0.0
	return float(bag[key]["heat"])


func cells(which := -1) -> Array[Dictionary]:
	var use := layer if which < 0 else which
	var bag := _bag(use)
	var found: Array[Dictionary] = []
	if use == Layer.OFF:
		return found
	for key: Vector2i in bag:
		var row: Dictionary = bag[key]
		if float(row["heat"]) < 0.04:
			continue
		found.append({"at": row["at"], "heat": row["heat"], "layer": use})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["heat"]) > float(b["heat"]))
	if found.size() > MOST_CELLS:
		found.resize(MOST_CELLS)
	return found


func harvest() -> void:
	_harvest_stimuli()
	_harvest_hordes()
	_harvest_bases()
	_harvest_bunkers()
	_harvest_drops()
	_harvest_raids()


func _harvest_stimuli() -> void:
	var time := WorldStimuli.now()
	var stale: Array[String] = []
	for stamp: String in _seen_noises:
		if float(_seen_noises[stamp]) <= time:
			stale.append(stamp)
	for stamp in stale:
		_seen_noises.erase(stamp)
	for noise: WorldStimuli.Stimulus in WorldStimuli.listed_sounds():
		if noise.until <= time:
			continue
		if noise.kind not in [WorldStimuli.Kind.GUNSHOT, WorldStimuli.Kind.CRASH, WorldStimuli.Kind.KLAXON, WorldStimuli.Kind.FLARE, WorldStimuli.Kind.HOWL]:
			continue
		var stamp := "%d:%.3f:%.2f:%.2f:%.2f:%d" % [noise.kind, noise.heard_at, noise.position.x, noise.position.y, noise.position.z, noise.source]
		if _seen_noises.has(stamp):
			continue
		_seen_noises[stamp] = noise.until
		var spot := _flat(noise.position)
		var strength := clampf(noise.radius / 70.0, 0.35, 1.6)
		note_combat(spot, strength)
		if noise.kind in [WorldStimuli.Kind.HOWL, WorldStimuli.Kind.KLAXON]:
			note_threat(spot, strength)


func _harvest_hordes() -> void:
	if host == null:
		return
	var packs: Variant = host.get("_packs")
	if packs is Array:
		for pack: Variant in packs:
			if pack is Dictionary and int(pack.get("left", 0)) >= 4:
				var at: Vector3 = pack.get("at", Vector3.ZERO)
				keep_threat(Vector2(at.x, at.z), clampf(float(pack["left"]) / 8.0, 0.4, 1.8))
	var night := false
	if zone and zone.get("atmosphere"):
		night = zone.atmosphere.is_night()
	if night and host.get("clan_bases"):
		for row: Dictionary in host.clan_bases.markers():
			if row.get("claimed", false):
				keep_threat(row["at"], 1.35 if row.get("power", false) else 0.8)


func _harvest_bases() -> void:
	if host == null or host.get("clan_bases") == null:
		return
	for row: Dictionary in host.clan_bases.markers():
		if row.get("claimed", false) and row.get("power", false):
			keep_power(row["at"], 1.4)


func _harvest_bunkers() -> void:
	if host == null or host.get("bunkers") == null:
		return
	for row: Dictionary in host.bunkers.map_rows():
		var phase := int(row.get("phase", 0))
		if phase in [2, 3]:
			keep_power(row["at"], 1.2 if phase == 3 else 0.9)
			keep_combat(row["at"], 0.7)


func _harvest_drops() -> void:
	if host == null:
		return
	var drops: Node = host.get_node_or_null("SupplyDrops")
	if drops:
		if drops.has_method("map_spot"):
			var air: Vector2 = drops.map_spot()
			if air.is_finite():
				keep_power(air, 1.3)
		if drops.has_method("convoy_map_spot"):
			var convoy: Vector2 = drops.convoy_map_spot()
			if convoy.is_finite():
				keep_power(convoy, 1.15)
				keep_combat(convoy, 0.85)
	if host.get("_drop_view"):
		var crate: Vector2 = host._drop_view.drop_map_spot()
		if crate.is_finite():
			keep_power(crate, 1.0)


func _harvest_raids() -> void:
	if host == null:
		return
	var raids: Node = host.get_node_or_null("CoopRaids")
	if raids == null or not raids.has_method("live_spots"):
		return
	for spot: Vector2 in raids.live_spots():
		keep_power(spot, 1.25)
		keep_combat(spot, 0.9)


func _flat(at: Vector3) -> Vector2:
	if zone:
		var local: Vector3 = zone.to_local(at)
		return Vector2(local.x, local.z)
	return Vector2(at.x, at.z)


func _add(bag: Dictionary, spot: Vector2, strength: float, hold: float) -> void:
	if not spot.is_finite() or strength <= 0.0:
		return
	var key := _key(spot)
	var row: Dictionary = bag.get(key, {"at": _centre(key), "heat": 0.0, "hold": hold})
	row["heat"] = minf(float(row["heat"]) + strength, 2.4)
	row["hold"] = hold
	row["at"] = _centre(key)
	bag[key] = row


func _keep(bag: Dictionary, spot: Vector2, strength: float, hold: float) -> void:
	if not spot.is_finite() or strength <= 0.0:
		return
	var key := _key(spot)
	var row: Dictionary = bag.get(key, {"at": _centre(key), "heat": 0.0, "hold": hold})
	row["heat"] = minf(maxf(float(row["heat"]), strength), 2.4)
	row["hold"] = hold
	row["at"] = _centre(key)
	bag[key] = row


func _fade(bag: Dictionary, delta: float, half: float) -> void:
	var gone: Array[Vector2i] = []
	var keep := pow(0.5, delta / maxf(half, 0.05))
	for key: Vector2i in bag:
		var row: Dictionary = bag[key]
		row["heat"] = float(row["heat"]) * keep
		if float(row["heat"]) < 0.03:
			gone.append(key)
		else:
			bag[key] = row
	for key in gone:
		bag.erase(key)


func _bag(which: int) -> Dictionary:
	match which:
		Layer.COMBAT:
			return _combat
		Layer.THREAT:
			return _threat
		Layer.POWER:
			return _power
	return {}


static func _key(spot: Vector2) -> Vector2i:
	return Vector2i(floori(spot.x / CELL), floori(spot.y / CELL))


static func _centre(key: Vector2i) -> Vector2:
	return Vector2((float(key.x) + 0.5) * CELL, (float(key.y) + 0.5) * CELL)


static func tint_of(which: int, heat: float) -> Color:
	var t := clampf(heat / 1.6, 0.0, 1.0)
	match which:
		Layer.COMBAT:
			return AMBER.lerp(EMBER, t)
		Layer.THREAT:
			return CRIMSON.lerp(VIOLET, t)
		Layer.POWER:
			return CYAN.lerp(EMERALD, t)
	return Color.WHITE


## Toggle buttons for the 3D globe or the flat map. Shared layer, so both maps stay in step.
static func attach_toggles(into: Control, at: Vector2) -> Control:
	var bar := into.get_node_or_null("HeatmapToggles") as Control
	if bar:
		return bar
	bar = HBoxContainer.new()
	bar.name = "HeatmapToggles"
	bar.position = at
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	bar.add_theme_constant_override("separation", 6)
	into.add_child(bar)
	var group := ButtonGroup.new()
	for i in Layer.size():
		var button := Button.new()
		button.text = LAYER_TITLES[i]
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		button.tooltip_text = LAYER_HINTS[i]
		button.custom_minimum_size = Vector2(86, 28)
		button.add_theme_font_size_override("font_size", 13)
		_paint_toggle(button, i == layer)
		var pick := i
		button.pressed.connect(func() -> void:
			set_layer(pick)
			_refresh_toggles(bar))
		bar.add_child(button)
	_refresh_toggles(bar)
	return bar


static func _refresh_toggles(bar: Control) -> void:
	var i := 0
	for child in bar.get_children():
		if child is Button:
			(child as Button).set_pressed_no_signal(i == layer)
			_paint_toggle(child as Button, i == layer)
			i += 1


static func _paint_toggle(button: Button, on: bool) -> void:
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var box := StyleBoxFlat.new()
		var lit := on or state.ends_with("pressed")
		box.bg_color = Pins.GOLD if lit else (UiKit.CARD_HOT if state == "hover" else UiKit.CARD)
		box.set_corner_radius_all(5)
		button.add_theme_stylebox_override(state, box)
		button.add_theme_color_override("font_%s_color" % state if state != "normal" else "font_color", Pins.SLATE if lit else Pins.INK)


static func draw_header(on: Control, at: Vector2) -> void:
	var font := on.get_theme_default_font()
	var title := "PLANET XENIA"
	on.draw_string(font, at + Vector2(1, 2), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0, 0.02, 0.05, 0.55))
	on.draw_string(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Pins.INK)
	var badge := Weekly.badge_text()
	var wide := font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var box := Rect2(at + Vector2(0, 10), Vector2(wide + 18.0, 24.0))
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(Pins.SLATE, 0.9)
	fill.set_corner_radius_all(5)
	fill.border_color = Color(Weekly.tint_now(), 0.85)
	fill.set_border_width_all(1)
	on.draw_style_box(fill, box)
	on.draw_string(font, box.position + Vector2(9, 17), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Weekly.tint_now())


static func draw_flat(map: Control) -> void:
	if live == null or layer == Layer.OFF:
		return
	if not map.has_method("place_on") or not map.has_method("scale_now"):
		return
	var sheet: Control = map.get("_sheet")
	if sheet == null:
		return
	for cell: Dictionary in live.cells(layer):
		var at: Vector2 = map.place_on(cell["at"])
		var radius := maxf(10.0, CELL * 0.42 * float(map.scale_now()))
		var tint := tint_of(layer, float(cell["heat"]))
		var pulse := 0.72 + 0.28 * sin(live._clock * 3.1 + at.x * 0.01)
		sheet.draw_circle(at, radius, Color(tint, 0.18 + 0.22 * float(cell["heat"]) * pulse), true, -1.0, true)
		sheet.draw_circle(at, radius, Color(tint, 0.55 * pulse), false, 1.6, true)


## Lightweight unshaded discs on the globe. Emission sits above the AgX glow threshold.
func paint_globe(globe: Node) -> void:
	if globe == null or globe.get("_ball") == null:
		return
	var ball: MeshInstance3D = globe.get("_ball")
	var world := ball.get_parent() as Node3D
	if world == null:
		return
	if _globe_root == null or not is_instance_valid(_globe_root) or _globe_root.get_parent() != world:
		_globe_root = Node3D.new()
		_globe_root.name = "HeatCells"
		world.add_child(_globe_root)
		_globe_cells.clear()
	var shown := cells(layer)
	while _globe_cells.size() < shown.size():
		_globe_cells.append(_make_cell())
	var cam: Camera3D = globe.get("_cam")
	for i in _globe_cells.size():
		var mesh := _globe_cells[i]
		if i >= shown.size() or layer == Layer.OFF or not globe.call("is_painted"):
			mesh.visible = false
			continue
		var cell: Dictionary = shown[i]
		var spot: Vector2 = cell["at"]
		var way: Vector3 = globe.call("way_of", spot)
		var land := 0.0
		if globe.has_method("_land"):
			land = globe.call("_land", spot)
		var radius: float = float(globe.call("_radius", land)) + 0.012
		mesh.visible = cam != null and way.dot(cam.position) > 0.15
		if not mesh.visible:
			continue
		var north_way: Vector3 = globe.call("way_of", spot + Vector2(0, -20.0))
		var north: Vector3 = (north_way - way).slide(way).normalized()
		mesh.basis = Basis(north.cross(way), way, -north)
		mesh.position = way * radius
		var heat := float(cell["heat"])
		var pulse := 0.78 + 0.22 * sin(_clock * 3.2 + spot.x * 0.01)
		var size := 0.028 + 0.018 * heat
		mesh.scale = Vector3.ONE * size * pulse
		var tint := tint_of(layer, heat)
		var paint := mesh.material_override as StandardMaterial3D
		paint.albedo_color = Color(tint, 0.55)
		paint.emission = tint
		paint.emission_energy_multiplier = GLOW + heat * 0.35


func _make_cell() -> MeshInstance3D:
	if _disc == null:
		var disc := CylinderMesh.new()
		disc.top_radius = 1.0
		disc.bottom_radius = 1.0
		disc.height = 0.012
		disc.radial_segments = 16
		disc.rings = 1
		_disc = disc
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_paint.emission_enabled = true
		_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		_paint.no_depth_test = false
	var mesh := MeshInstance3D.new()
	mesh.mesh = _disc
	mesh.material_override = _paint.duplicate()
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_globe_root.add_child(mesh)
	return mesh
