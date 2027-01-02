class_name TacticalFlashlight
extends Node3D
## What the player carries after dark: a flashlight on F, which everybody has, and on T the road
## flares they have found, see field_gear/field_gear.gd, with one small
## pill on the screen for both. Add it to the player. On a controller they are right and left on
## the D-pad, as lights and horn are in a vehicle.

signal flare_thrown(from: Vector3, velocity: Vector3)

const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const CONE_PAINT := preload("res://shaders/light_cone.gdshader")
const REACH := 42.0
const CONE := 21.0  # Degrees from the middle to the edge.
## How bright it is in full daylight and in the dark, and how much of the beam hangs in the air.
const DAY_ENERGY := 2.4
const ENERGY := 6.5
const DAY_HAZE := 0.035
const HAZE := 0.40
## The bright middle of the beam. The wide lamp round it is its soft edge.
const SPOT_CONE := 10.4
const SPOT_ENERGY := 5.5
const HAZE_LONG := 7.0
const INDOORS := 0.7  # How dark a room counts by day.
const ROOF := 9.0
const ROOF_EVERY := 0.3
const EASE := 2.5  # How fast it follows from sun to shade, as a share of the whole each second.
const WARM := Color("FFF1E2")
## Cool LED core inside the warm spill, so the beam falls off from white to amber.
const CORE := Color("E8F2FF")
const VEIL := Color("FFE6C4")
const SWAY := 10.0  # How fast the beam catches the look, as a share of the gap each second.
const GLOW_DAY := 10.0
const GLOW_NIGHT := 28.0
const INK := Color("FFF4D6")
const MUTED := Color("AEBBC9")
const GOLD := Color("F7B317")
const FLARE_RED := Color("FF5A45")
const PLATE := Color(0.11, 0.102, 0.133, 0.62)  # As in hud/glass.gd.
const PILL := Vector2(206.0, 30.0)
const Gear := preload("res://scripts/field_gear/field_gear.gd")
const Wheel := preload("res://scripts/hud/gadget_wheel.gd")
const GearPills := preload("res://scripts/hud/gear_pills.gd")
const DARK := 0.6
const LIGHT_KEY := KEY_F
const FLARE_KEY := KEY_T
const SPARE_FLARE_KEY := KEY_X  # Held, by way of the gadget wheel. T opens the chat while the world chat is on.

var on := false
var flare_wait := 0.0
var _dark := false
var _pad_held := -1.0  # How long D-pad left has been down. Held, it brings up the gadget wheel.
var _pad_device := 0
var _dark_wait := 0.0
## Optional. Returns true while T belongs to the chat.
var chat_has_key: Callable
## Optional. See RoadFlare.ground.
var ground: Callable
## Optional. Where flares are put. Without it, beside the player.
var world: Node

var player: CharacterBody3D
## Named as the weapon light is, so idle infected notice it the same way. See zombie_variants.gd.
var spot := SpotLight3D.new()
var hotspot := SpotLight3D.new()
## 0 in full daylight and 1 in the dark, where the light shows best.
var gloom := 0.0

var _haze: MeshInstance3D
var _roof_wait := 0.0
var _roofed := false
var _fresh := true  # Just switched on: take on the light of the place at once.
var _aim := Vector3.FORWARD
var _aimed := false
var _layer := CanvasLayer.new()
var _group: Control
var _pill := Control.new()
var _voice := AudioStreamPlayer.new()
var _click_on: AudioStreamWAV
var _click_off: AudioStreamWAV
var _ray := PhysicsRayQueryParameters3D.new()
var _drawn := ""
var _specimen: RoadFlare
var _specimen_left := 3


func _init() -> void:
	name = "TacticalFlashlight"
	# After the camera and the body have been moved for this frame.
	process_priority = 95


func _ready() -> void:
	player = get_parent() as CharacterBody3D
	spot.name = "Flashlight"
	spot.top_level = true
	spot.light_color = WARM
	spot.light_energy = ENERGY
	spot.light_specular = 0.3
	spot.spot_range = REACH
	spot.spot_angle = CONE
	spot.spot_attenuation = 0.52
	spot.spot_angle_attenuation = 0.62
	spot.shadow_enabled = false  # A shadowed lamp draws everything it touches once more.
	spot.visible = false
	add_child(spot)
	hotspot.name = "Hotspot"
	hotspot.light_color = CORE
	hotspot.light_specular = 0.35
	hotspot.spot_range = REACH
	hotspot.spot_angle = SPOT_CONE
	hotspot.spot_attenuation = 0.22
	hotspot.spot_angle_attenuation = 0.8  # Soft, or it is a disc on the ground.
	hotspot.shadow_enabled = false
	spot.add_child(hotspot)
	_haze = make_haze(0.03, 2.1, HAZE_LONG, HAZE)
	(_haze.material_override as ShaderMaterial).set_shader_parameter("tint", VEIL)
	((_haze.get_node(^"Core") as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("tint", CORE)
	spot.add_child(_haze)
	_shade(0.0)
	_ray.collision_mask = 1 | 2
	_click_on = _make_click(1.0)
	_click_off = _make_click(0.78)
	_voice.bus = &"Effects" if AudioServer.get_bus_index("Effects") >= 0 else &"Master"
	_voice.volume_db = -14.0
	add_child(_voice)
	RoadFlare.warm()
	_build_pill()


func _exit_tree() -> void:
	WorldStimuli.end_beam(get_instance_id())
	WorldStimuli.silence(self)
	RoadFlare.let_go()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or not can_use():
		return
	var key: int = event.physical_keycode if event is InputEventKey else KEY_NONE
	var pad: int = event.button_index if event is InputEventJoypadButton else -1
	if key == KEY_NONE and pad < 0 or key != KEY_NONE and (_is_bound(event) or event.ctrl_pressed or event.alt_pressed or event.meta_pressed):
		return
	if key == LIGHT_KEY and _is_for_food():
		return
	if key == LIGHT_KEY or pad == JOY_BUTTON_DPAD_RIGHT:
		toggle()
	elif pad == JOY_BUTTON_DPAD_LEFT and Wheel.of(world):
		_pad_held = 0.0
		_pad_device = event.device
	elif key == SPARE_FLARE_KEY or key == flare_key() or pad == JOY_BUTTON_DPAD_LEFT:
		start_flare()
	else:
		return
	get_viewport().set_input_as_handled()


## With something to eat in the pack, that waits to see whether [F] is held, and switches the light
## itself after a tap.
func _is_for_food() -> bool:
	var kit: Variant = world.get("survival") if world else null
	return is_instance_valid(kit) and kit.takes_key()


func _tick_pad(delta: float) -> void:
	if _pad_held < 0.0:
		return
	if not Input.is_joy_button_pressed(_pad_device, JOY_BUTTON_DPAD_LEFT):
		_pad_held = -1.0
		if can_use():
			start_flare()
		return
	_pad_held += delta
	if _pad_held >= Wheel.HOLD:
		_pad_held = -1.0
		if can_use():
			Wheel.of(world).open(KEY_NONE, JOY_BUTTON_DPAD_LEFT, _pad_device)


## On foot, on their feet, and not busy with a menu, the map or the chat.
func can_use() -> bool:
	return is_carried() and not Boot.map_open and not player.chat_controls_locked and not player.match_controls_locked and not player.overlay_locked and not bool(player.get("fortify_lock"))


## False in a vehicle and while down. The light goes out and comes back by itself.
func is_carried() -> bool:
	return player != null and player.is_physics_processing() and not player.dying and player.health > 0.0


# Someone who has put one of their own controls on F, T or X keeps it.
func _is_bound(event: InputEvent) -> bool:
	for action in InputMap.get_actions():
		if not String(action).begins_with("ui_") and event.is_action(action):
			return true
	return false


func flare_key() -> int:
	return SPARE_FLARE_KEY if chat_has_key.is_valid() and bool(chat_has_key.call()) else FLARE_KEY


func toggle() -> void:
	on = not on
	if not WorldSfx.silent:
		_voice.stream = _click_on if on else _click_off
		_voice.play()
	_follow()


func flares() -> int:
	return Gear.count(world, Gear.FLARE)


func _say_none() -> void:
	var keeper: Variant = world.get("logistics") if world else null
	if is_instance_valid(keeper):
		keeper.hud.toast(Gear.where(Gear.FLARE), MUTED)


## A key was pressed: the flare leaves once the arm has come forward.
func start_flare() -> void:
	if flare_wait > 0.0 or player == null:
		return
	if flares() < 1:
		_say_none()
		return
	var hold: Node3D = player.get("throw_hold")
	if hold == null:
		throw_flare()
		return
	RoadFlare.warm()
	hold.quick(RoadFlare._mesh, null, throw_flare)


## Throws a flare where the player is looking. Returns null while the next one is not ready.
func throw_flare() -> RoadFlare:
	if flare_wait > 0.0 or player == null or not Gear.spend(world, Gear.FLARE):
		return null
	flare_wait = RoadFlare.COOLDOWN
	var up := player.up_direction
	var aim := _view().basis.z * -1.0
	var hold: Node3D = player.get("throw_hold")
	var drawn: bool = hold != null and hold.age >= 0.0  # The arm is already on its way.
	var from: Vector3 = hold.hand_at() if drawn else player.global_position + up * 1.45
	var velocity := aim * RoadFlare.THROW_SPEED + up * RoadFlare.THROW_LIFT + player.velocity * 0.5
	var flare := put_flare(from, velocity)
	WorldSfx.play_3d("melee_swing_light", from, -14.0, 20.0)
	flare_thrown.emit(from, velocity)
	if not drawn and player.has_method("act"):
		player.act("throw")
	return flare


## One that anybody threw.
func put_flare(from: Vector3, velocity: Vector3) -> RoadFlare:
	var skip: Array[RID] = [player.get_rid()]
	return RoadFlare.launch(world if world else player.get_parent(), from, velocity, player.up_direction, ground, skip)


func _process(delta: float) -> void:
	flare_wait = maxf(0.0, flare_wait - delta)
	_tick_pad(delta)
	_follow(delta)
	if spot.visible:
		_shade(delta)
	else:
		_fresh = true
	_dark_wait -= delta
	if _dark_wait <= 0.0 and player:
		_dark_wait = 1.0
		_dark = darkness_here() > DARK
	_refresh_pill()
	_show_specimen()


func _view() -> Transform3D:
	var camera := get_viewport().get_camera_3d()
	return camera.global_transform if camera else player.global_transform.translated(player.up_direction * 1.6)


## From the eyes it shines beside the gun. Over the shoulder it is held at the chest and
## crosses the middle of the screen where the camera does.
func _follow(delta := 0.0) -> void:
	var lit := on and is_carried()
	spot.visible = lit
	if not lit:
		_aimed = false
		WorldStimuli.end_beam(get_instance_id())
		WorldStimuli.silence(self)
		return
	var up := player.up_direction
	var eye := _view()
	var ahead := -eye.basis.z
	var right := eye.basis.x
	var rig: Node3D = player.camera_rig
	var from := eye.origin + right * 0.16 - eye.basis.y * 0.10
	var own_eyes: bool = rig == null or rig.in_eye_view()
	_haze.visible = not own_eyes
	if not own_eyes:
		from = player.global_position + up * 1.38 + right * 0.24
	var skip: Array[RID] = [player.get_rid()]
	_ray.exclude = skip
	_ray.from = eye.origin
	_ray.to = eye.origin + ahead * REACH
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(_ray)
	var target: Vector3 = _ray.to if hit.is_empty() else hit["position"]
	var aim := target - from
	if aim.length() < 2.0 or aim.dot(ahead) < 0.8 * aim.length():
		aim = ahead
	aim = aim.normalized()
	# A little lag, so the beam feels held rather than welded to the camera.
	if delta > 0.0 and _aimed:
		_aim = _aim.slerp(aim, 1.0 - exp(-SWAY * delta)).normalized()
	else:
		_aim = aim
		_aimed = true
	aim = _aim
	# Clear of the player's own gun and hands, but never through a wall.
	var clear := 0.8 if own_eyes else 0.45
	_ray.from = from
	_ray.to = from + aim * (clear + 0.15)
	var wall := space.intersect_ray(_ray)
	if not wall.is_empty():
		clear = maxf(0.0, from.distance_to(wall["position"]) - 0.35)
	from += aim * clear
	var side := up if absf(aim.dot(up)) < 0.98 else eye.basis.y
	spot.global_transform = Transform3D(Basis.looking_at(aim, side), from)
	WorldStimuli.beam(get_instance_id(), from, aim, REACH, deg_to_rad(CONE), skip)
	WorldStimuli.sound(WorldStimuli.Kind.GLOW, from, lerpf(GLOW_DAY, GLOW_NIGHT, darkness_here()), self)


## How dark it is where the player stands: the hour, a roof overhead, or under the ground.
func darkness_here() -> float:
	var head := player.global_position + player.up_direction * 1.5
	return maxf(WorldStimuli.gloom_at(head), INDOORS if _roofed else 0.0)


## Strong and hazy in the dark, plain and pale in the sun.
func _shade(delta: float) -> void:
	_roof_wait -= delta
	if _roof_wait <= 0.0 and player and spot.visible:
		_roof_wait = ROOF_EVERY
		var head := player.global_position + player.up_direction * 1.5
		var skip: Array[RID] = [player.get_rid()]
		_ray.exclude = skip
		_ray.from = head
		_ray.to = head + player.up_direction * ROOF
		_roofed = not get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()
	if player:
		gloom = darkness_here() if _fresh else move_toward(gloom, darkness_here(), EASE * delta)
	_fresh = _fresh and not spot.visible
	spot.light_energy = lerpf(DAY_ENERGY, ENERGY, gloom)
	hotspot.light_energy = SPOT_ENERGY * lerpf(0.25, 1.0, gloom)
	spot.light_color = WARM.lerp(CORE, 0.12 * gloom)
	hotspot.light_color = CORE.lerp(WARM, 0.18 * (1.0 - gloom))
	set_haze(_haze, lerpf(DAY_HAZE, HAZE, gloom))


# The first flare would otherwise hold up a frame while its paint is made ready.
func _show_specimen() -> void:
	if _specimen_left < 0 or DisplayServer.get_name() == "headless":
		return
	_specimen_left -= 1
	if _specimen == null:
		_specimen = RoadFlare.new()
		_specimen.set_physics_process(false)
		_specimen.scale = Vector3.ONE * 0.002
		_specimen.top_level = true
		add_child(_specimen)
		_specimen._light.omni_range = 0.05
	var eye := _view()
	_specimen.global_position = eye.origin - eye.basis.z * 1.5
	if _specimen_left < 0:
		_specimen.queue_free()
		_specimen = null


# The pill, up for a moment when the light changes or it gets dark, and while the next flare is made

func _build_pill() -> void:
	_layer.layer = 3
	add_child(_layer)
	_group = HUD_PREFS.anchored_group(_layer, Control.PRESET_BOTTOM_LEFT, Vector2(42, 0))
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill.position = Vector2(0, GearPills.LOWEST)
	_pill.size = PILL
	_pill.draw.connect(_draw_pill)
	_group.add_child(_pill)
	_pill.add_to_group(&"above_health")  # The squad plates start over it.
	_apply_settings()
	Settings.changed.connect(_apply_settings)


func _apply_settings() -> void:
	_group.scale = Vector2.ONE * HUD_PREFS.hud_scale()


## What the pill says, in words.
func status() -> String:
	return "[F] Light %s   [%s] Flare %s" % ["On" if on else "Off", OS.get_keycode_string(flare_key()), ("None" if flares() < 1 else "Ready") if flare_wait <= 0.0 else "%.1f" % flare_wait]


func _refresh_pill() -> void:
	_layer.visible = is_carried() and not Boot.map_open
	GearPills.present(_pill, 0, _layer.visible and flare_wait > 0.0, "%s %s" % [on, _dark])
	var words := status()
	if words != _drawn:
		_drawn = words
		_pill.queue_redraw()


func _draw_pill() -> void:
	var font := _pill.get_theme_default_font()
	var back := StyleBoxFlat.new()
	back.bg_color = PLATE
	back.set_corner_radius_all(15)
	_pill.draw_style_box(back, Rect2(Vector2.ZERO, PILL))
	_pill.draw_line(Vector2(PILL.x * 0.5, 8), Vector2(PILL.x * 0.5, PILL.y - 8), Color(INK, 0.18), 1.0)
	_draw_item(font, 12.0, "F", "Light", GOLD if on else MUTED, on)
	var ready_now := flare_wait <= 0.0 and flares() > 0
	_draw_item(font, PILL.x * 0.5 + 10.0, OS.get_keycode_string(flare_key()), "Flare" if flare_wait <= 0.0 else "%.1f s" % flare_wait, FLARE_RED if ready_now else MUTED, ready_now)


func _draw_item(font: Font, x: float, key: String, title: String, tint: Color, lit: bool) -> void:
	var cap := StyleBoxFlat.new()
	cap.bg_color = Color(INK, 0.14)
	cap.set_corner_radius_all(4)
	_pill.draw_style_box(cap, Rect2(x, 6, 18, 18))
	var wide := font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	_pill.draw_string(font, Vector2(x + 9 - wide * 0.5, 20), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)
	_pill.draw_string(font, Vector2(x + 25, 20), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK if lit else MUTED)
	_pill.draw_circle(Vector2(x + 76, 15), 3.5, tint if lit else Color(tint, 0.45))


## A faint cone hanging in the air in front of a lamp that shines along -z: a soft veil with
## dust in it, and a tight core inside that.
static func make_haze(near: float, far: float, long: float, strength: float) -> MeshInstance3D:
	var haze := _cone(near, far, long)
	haze.name = "Haze"
	haze.rotation.x = PI * 0.5
	haze.position.z = -long * 0.5
	var veil := haze.material_override as ShaderMaterial
	veil.set_shader_parameter("dust", 0.5)
	var core := _cone(near * 0.7, far * 0.40, long * 0.86)
	core.name = "Core"
	core.position.y = long * 0.07
	(core.material_override as ShaderMaterial).set_shader_parameter("edge", 2.4)
	haze.add_child(core)
	set_haze(haze, strength)
	return haze


## How much of a beam from make_haze() can be seen in the air.
static func set_haze(haze: MeshInstance3D, strength: float) -> void:
	(haze.material_override as ShaderMaterial).set_shader_parameter("strength", strength * 0.8)
	((haze.get_node(^"Core") as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("strength", strength * 0.65)


static func _cone(near: float, far: float, long: float) -> MeshInstance3D:
	var cone := CylinderMesh.new()
	cone.top_radius = near
	cone.bottom_radius = far
	cone.height = long
	cone.radial_segments = 24
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	var paint := ShaderMaterial.new()
	paint.shader = CONE_PAINT
	var made := MeshInstance3D.new()
	made.mesh = cone
	made.material_override = paint
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return made


## A small switch: a sharp tick, the spring behind it, and a second tick as it seats.
static func _make_click(pitch: float) -> AudioStreamWAV:
	var mix := 22050
	var count := int(mix * 0.06)
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t := float(i) / mix
		var late := t - 0.021
		var value := (dice.randf_range(-0.5, 0.5) + sin(TAU * 2900.0 * pitch * t) * 0.5) * exp(-t * 520.0)
		value += sin(TAU * 760.0 * pitch * t) * 0.16 * exp(-t * 130.0)
		if late > 0.0:
			value += (dice.randf_range(-0.4, 0.4) + sin(TAU * 2100.0 * pitch * late) * 0.45) * exp(-late * 420.0)
		data.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix
	wav.data = data
	return wav
