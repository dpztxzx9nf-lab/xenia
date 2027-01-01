extends Node3D
## Roof LED lightbar. [L] cycles Off -> Low Headlights -> Full Roof Floodlights.
## Flood beams punch farther and leave a larger WorldStimuli glow.
## A dirt bike has no roof, so it gets no bar: its third setting is the headlight's high beam.

const MeshKit := preload("res://scripts/vehicle_gear/vehicle_gear_mesh.gd")
const Sounds := preload("res://scripts/vehicle_gear/vehicle_gear_sounds.gd")

enum Mode { OFF, LOW, FLOOD }

const LOW_GLOW := 18.0
const FLOOD_GLOW := 62.0
const HIGH_GLOW := 26.0
const LOW_BEAM := 46.0
const FLOOD_BEAM := 92.0
const LOW_ENERGY := 7.0
const FLOOD_ENERGY := 16.0
const SPREAD := deg_to_rad(28.0)

var craft: Node3D
var mode := Mode.OFF

var _bar: Node3D
var _built := ""  # The class of vehicle the bar was made for.
var _lenses: Array[MeshInstance3D] = []
var _spots: Array[SpotLight3D] = []
var _glow_id := 0
var _glowing := false


func setup(vehicle: Node3D) -> void:
	craft = vehicle
	name = "RoofFloodlightBarHost"
	_glow_id = get_instance_id()
	_build()
	apply(Mode.OFF)


func cycle() -> Mode:
	var next := Mode.LOW if mode == Mode.OFF else (Mode.FLOOD if mode == Mode.LOW else Mode.OFF)
	apply(next)
	if craft:
		Sounds.play(self, "click", craft.global_position, -8.0)
	return mode


func apply(wanted: Mode) -> void:
	mode = wanted
	if craft == null or not is_instance_valid(craft):
		return
	match mode:
		Mode.OFF:
			if craft.has_method("set_lights"):
				craft.set_lights(false)
			craft.set("lights_on", false)
			craft.set("high_beam", false)
		Mode.LOW:
			if craft.has_method("set_lights"):
				craft.set_lights(true)
			craft.set("lights_on", true)
			craft.set("high_beam", false)
			_show_headlights(false)
		Mode.FLOOD:
			if craft.has_method("set_lights"):
				craft.set_lights(true)
			craft.set("lights_on", true)
			craft.set("high_beam", true)
			_show_headlights(true)
	_paint()
	_report()


func glow_radius() -> float:
	match mode:
		Mode.LOW:
			return LOW_GLOW
		Mode.FLOOD:
			return HIGH_GLOW if _spots.is_empty() else FLOOD_GLOW
		_:
			return 0.0


func lens_energy() -> float:
	if _lenses.is_empty():
		return 0.0
	var skin := _lenses[0].material_override as StandardMaterial3D
	if skin == null or not skin.emission_enabled:
		return 0.0
	return skin.emission_energy_multiplier


func spots_on() -> bool:
	for lamp in _spots:
		if lamp.visible and lamp.light_energy > 0.1:
			return true
	return false


func tick() -> void:
	if str(craft.get("vehicle_class")) != _built:
		_build()
		_paint()
	if global_transform != craft.global_transform:
		global_transform = craft.global_transform
	_follow_switch()
	_report()


## The switch is the vehicle's own: another driver, a controller or the dusk can have turned it.
func _follow_switch() -> void:
	var lit: Variant = craft.get("lights_on")
	if not lit is bool:
		return
	var told := Mode.OFF if not lit else (Mode.FLOOD if is_same(craft.get("high_beam"), true) else Mode.LOW)
	if told != mode:
		mode = told
		_paint()


func has_bar() -> bool:
	return _bar != null


func _build() -> void:
	_built = str(craft.get("vehicle_class")) if craft else ""
	if _bar:
		_bar.queue_free()
		_bar = null
	for lamp in _spots:
		lamp.queue_free()
	_lenses.clear()
	_spots.clear()
	var half := 0.9
	var roof := 1.62
	var profile: Variant = craft.get("profile") if craft else null
	if profile is Dictionary:
		if (profile as Dictionary).get("two_wheeled") == true:
			return
		half = float((profile as Dictionary).get("half_width", 0.9))
		var hull: Variant = (profile as Dictionary).get("hull", [])
		if hull is Array and not (hull as Array).is_empty():
			var top: Array = hull[hull.size() - 1]
			if top.size() >= 2 and top[0] is Vector3 and top[1] is Vector3:
				roof = (top[1] as Vector3).y + (top[0] as Vector3).y * 0.5 + 0.04
	_bar = MeshKit.floodlight_bar(half, roof)
	var ahead := 0.0
	if _built == "dune_buggy":
		ahead = -0.46  # In front of the gunner's ring.
		_bar.position.z += ahead
	add_child(_bar)
	for child in _bar.get_children():
		if child is MeshInstance3D and String(child.name).begins_with("Lens"):
			_lenses.append(child)
	for x: float in [-half * 0.38, half * 0.38]:
		var lamp := SpotLight3D.new()
		lamp.name = "FloodL" if x < 0.0 else "FloodR"
		lamp.position = Vector3(x, roof + 0.08, -0.12 + ahead)
		lamp.rotation = Vector3(-0.12, -signf(x) * 0.04, 0)
		lamp.light_color = Color("FFF1C8")
		lamp.light_energy = FLOOD_ENERGY
		lamp.spot_range = FLOOD_BEAM
		lamp.spot_angle = 26.0
		lamp.spot_attenuation = 0.28
		lamp.shadow_enabled = false
		lamp.visible = false
		add_child(lamp)
		_spots.append(lamp)


func _paint() -> void:
	var lit := mode != Mode.OFF
	var flood := mode == Mode.FLOOD
	var energy := MeshKit.LED_GLOW if flood else (MeshKit.LED_LOW if lit else 0.0)
	var tint := MeshKit.LED if lit else MeshKit.LENS_OFF
	for lens in _lenses:
		lens.material_override = MeshKit.paint(tint, lit, energy)
	for lamp in _spots:
		lamp.visible = flood
		lamp.light_energy = FLOOD_ENERGY if flood else 0.0
		lamp.spot_range = FLOOD_BEAM if flood else LOW_BEAM


func _show_headlights(bright: bool) -> void:
	var model: Variant = craft.get("model") if craft else null
	if model != null and model.has_method("show_lights"):
		model.show_lights(true, false, bright, true)


func _report() -> void:
	if craft == null or not is_instance_valid(craft) or mode == Mode.OFF:
		if _glowing:
			_glowing = false
			WorldStimuli.end_beam(_glow_id)
			WorldStimuli.silence(self)
		return
	_glowing = true
	var reach := glow_radius()
	WorldStimuli.sound(WorldStimuli.Kind.GLOW, craft.global_position + Vector3.UP * 1.4, reach, self)
	if mode == Mode.FLOOD and not _spots.is_empty():
		var from := Vector3.ZERO
		var ahead := Vector3.ZERO
		for lamp in _spots:
			from += lamp.global_position / _spots.size()
			ahead -= lamp.global_basis.z
		var skip: Array[RID] = []
		if craft is CollisionObject3D:
			skip.append((craft as CollisionObject3D).get_rid())
		WorldStimuli.beam(_glow_id, from, ahead, FLOOD_BEAM, SPREAD, skip)
	else:
		WorldStimuli.end_beam(_glow_id)


func _exit_tree() -> void:
	WorldStimuli.end_beam(_glow_id)
	WorldStimuli.silence(self)
