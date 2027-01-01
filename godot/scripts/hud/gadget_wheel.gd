extends CanvasLayer
## The gadget wheel: every gadget the player has on them, in one ring, and nothing they do not have,
## see field_gear/field_gear.gd. It is up while X is held, or
## D-pad left on a controller. The mouse, the wheel or the right stick choose, and letting go does
## it. A tap on X still sends up the drone, and every gadget keeps a key of its own.
##
## Holding 1, 2 or 3, or Y on a controller, brings up the same ring with every weapon on the player.

const Glass := preload("res://scripts/hud/glass.gd")
const Gear := preload("res://scripts/field_gear/field_gear.gd")
const Prefs := preload("res://scripts/hud_preferences.gd")

const RING := 233.0
const CORE := 125.0
const ICON := 38.0
const LEAST := 3  # Slices, or a single gadget would fill the ring.
const HOLD := 0.26  # Seconds until a held key brings the wheel up instead of doing what a tap does.
const ORDER: Array[String] = ["grapple", "drone", "radio", "flare", "decoy", "flashlight", "food", "aid", "quick", "rod", "whistle", "send"]
const NAMES := {"grapple": "Grapple", "drone": "Drone", "radio": "Radio", "flare": "Flare", "decoy": "Decoy", "flashlight": "Flashlight", "food": "Food", "aid": "First Aid", "quick": "Quick use", "rod": "Fishing Rod", "whistle": "Whistle", "send": "Send dog", "backpack": "Backpack", "ping": "Mark", "winch": "Winch"}
const KEYS := {"grapple": "U", "drone": "X", "radio": "N", "flare": "T", "decoy": "`", "flashlight": "F", "food": "F", "aid": "H", "quick": "", "rod": "", "whistle": "", "send": "", "backpack": "Tab", "ping": "G", "winch": "V"}

## True while it is up, so the view does not turn with it.
static var is_open := false

var world: Node
var at := -1
var items: Array[String] = []
var guns := false  # It shows the weapons now, not the gadgets.

var _face := Control.new()
var _glass := ColorRect.new()
var _key := KEY_NONE
var _pad := -1
var _device := 0
var _pull := Vector2.ZERO
var _grow := 0.0
var _states: Dictionary[String, Array] = {}  # [what letting go does, whether it can be done]


func _init(host: Node) -> void:
	name = "GadgetWheel"
	layer = 12
	world = host
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glass.material = Glass.frost(Glass.PANE, RING)
	add_child(_glass)
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.draw.connect(_draw_face)
	add_child(_face)
	hide()


func _exit_tree() -> void:
	if visible:
		is_open = false


## The wheel of this world, if it has one.
static func of(host: Node) -> CanvasLayer:
	var hud: Variant = host.get("hud") if host else null
	var wheel: Variant = hud.get("wheel") if is_instance_valid(hud) else null
	return wheel if is_instance_valid(wheel) else null


## Up for as long as this key or button is held.
func open(key: Key, pad := -1, device := 0, weapons := false) -> void:
	if visible:
		return
	guns = weapons
	_key = key
	_pad = pad
	_device = device
	items = world.hud.kit.bag.all_guns() if guns else ORDER.filter(carried)
	if pad >= 0 and not guns:
		# None of these has a button of its own.
		if world.vehicle_gear and world.vehicle_gear.bumper_words() != "":
			items.append("winch")
		items.append("ping")
		items.append("backpack")
	at = -1
	_pull = Vector2.ZERO
	_grow = 0.0
	_read_states()
	is_open = true
	show()
	WorldSfx.play_2d("ui_click", -16.0)


## Whether it is on the player, and so on the wheel.
func carried(what: String) -> bool:
	match what:
		"grapple":
			return is_instance_valid(world.player.get("grapple")) and world.player.grapple.is_owned()
		"drone":
			return _gear() != null and (_gear().has_drone() or _gear().broken)
		"radio":
			return Gear.has(world, Gear.RADIO) or is_instance_valid(world.get("radio")) and world.radio._car() != null
		"flare":
			return Gear.has(world, Gear.FLARE)
		"rod":
			return Gear.has(world, Gear.ROD)
		"decoy":
			var decoys: Variant = world.stealth.get("decoys") if world.get("stealth") else null
			return is_instance_valid(decoys) and (decoys._first_held() != "" or decoys._scrap() >= decoys.CRAFT_COST)
		"whistle", "send":
			var animals: Variant = world.get("wildlife")
			return is_instance_valid(animals) and not animals.crew.dogs.is_empty()
		"food":
			return is_instance_valid(world.get("survival")) and world.survival.wheel_state()[0] != "Nothing to eat or drink"
		"quick":
			return is_instance_valid(world.get("survival")) and not world.survival.quick.carried().is_empty()
		"aid":
			return is_instance_valid(world.get("survival")) and (world.survival._medkits() > 0 or world.survival.next_aid() != "")
	return true


func close(take: bool) -> void:
	if not visible:
		return
	hide()
	is_open = false
	if take and at >= 0 and at < items.size() and _states[items[at]][1]:
		_do(items[at])


func point(way: Vector2) -> void:
	var goal := posmod(roundi((way.angle() - _angle(0)) / TAU * _slices()), _slices())
	if goal < items.size():
		_go(goal)


func step(by: int) -> void:
	_go(posmod(at + by, items.size()) if at >= 0 else 0)
	_pull = Vector2.ZERO


func _go(goal: int) -> void:
	if goal != at:
		at = goal
		WorldSfx.play_2d("ui_hover", -18.0)
		_face.queue_redraw()


func _slices() -> int:
	return maxi(LEAST, items.size())


func _angle(i: int) -> float:
	return -PI * 0.5 + TAU * (i + 0.5) / _slices()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseMotion:
		_pull = (_pull + event.screen_relative).limit_length(80.0)
		if _pull.length() > 24.0:
			point(_pull)
	elif event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if event.pressed:
			step(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
	elif event is InputEventKey and event.physical_keycode == _key:
		if not event.pressed:
			close(true)
	elif event is InputEventJoypadButton and event.button_index == _pad:
		if not event.pressed:
			close(true)
	elif event.is_action_pressed("ui_cancel"):
		close(false)
	else:
		return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible:
		return
	var player: Node = world.player
	if Boot.map_open or player.dying or player.overlay_locked or player.chat_controls_locked or not get_window().has_focus() and DisplayServer.get_name() != "headless":
		close(false)
		return
	_grow = move_toward(_grow, 1.0, delta * 9.0)
	if _pad >= 0:
		var stick := Vector2(Input.get_joy_axis(_device, JOY_AXIS_RIGHT_X), Input.get_joy_axis(_device, JOY_AXIS_RIGHT_Y))
		if stick.length() > 0.5:
			point(stick)
	_read_states()
	var size := _size_now()
	_glass.size = Vector2.ONE * RING * 2.0
	_glass.scale = Vector2.ONE * size
	_glass.position = _face.size * 0.5 - Vector2.ONE * RING * size
	(_glass.material as ShaderMaterial).set_shader_parameter("size", _glass.size)
	_glass.modulate.a = _grow
	_face.queue_redraw()


func _size_now() -> float:
	return Prefs.hud_scale() * minf(1.0, _face.size.y / 620.0) * lerpf(0.94, 1.0, smoothstep(0.0, 1.0, _grow))


# The gadgets

func _gear() -> Node:
	return world.get_node_or_null(^"AerialGear")


func _read_states() -> void:
	if guns:
		var bag: RefCounted = world.hud.kit.bag
		for kind in items:
			var rounds: String = bag.ammo_of(kind)
			_states[kind] = [rounds + " rounds" if rounds != "" else "In your hands" if world.player.weapon == kind else "Let go to hold", true]
		return
	var player: Node = world.player
	var light: Variant = world.get("field_kit")
	var lit: bool = is_instance_valid(light) and light.can_use()
	_states["flashlight"] = ["Let go to switch off" if lit and light.on else "Let go to switch on", lit]
	var wait: float = light.flare_wait if is_instance_valid(light) else 0.0
	_states["flare"] = ["Let go to throw, %d left" % Gear.count(world, Gear.FLARE) if wait <= 0.0 else "Ready in %d s" % ceili(wait), lit and wait <= 0.0]
	var winch: Variant = player.get("grapple")
	var hooks: bool = is_instance_valid(winch) and winch.enabled
	_states["grapple"] = ["Let go to fire" if winch.is_ready() else ("Out of breath" if winch.wait <= 0.0 else "Ready in %d s" % ceili(winch.wait)), hooks and winch.can_use() and winch.is_ready()]
	var gear := _gear()
	var flies: bool = gear != null and gear._can_use()
	var said := "Let go to launch"
	if gear and is_instance_valid(gear.drone):
		said = "Let go to take over"
	elif gear and gear.broken:
		said = "Let go to mend it, %d scrap" % gear.rebuild_cost()
	elif gear and gear.battery < gear.LEAST_CHARGE:
		said = "Charging, %d%%" % roundi(gear.battery * 100.0)
		flies = false
	_states["drone"] = [said, flies]
	var radio: Variant = world.get("radio")
	var hears: bool = is_instance_valid(radio) and radio._can_listen()
	_states["radio"] = ["Let go to switch off" if hears and (radio.powered or radio.tuner.is_on()) else "Let go to switch on", hears]
	var decoys: Variant = world.stealth.get("decoys") if world.get("stealth") else null
	var kind: String = decoys._first_held() if is_instance_valid(decoys) else ""
	_states["decoy"] = ["Let go to throw a %s" % kind.replace("_", " ") if kind != "" else "Let go to make one, %d scrap" % (decoys.CRAFT_COST if is_instance_valid(decoys) else 0), is_instance_valid(decoys) and not player.in_match and (kind != "" or decoys._scrap() >= decoys.CRAFT_COST)]
	var meals: Variant = world.get("survival")
	_states["food"] = meals.wheel_state() if is_instance_valid(meals) else ["Nothing to eat or drink", false]
	_states["aid"] = meals.aid_state() if is_instance_valid(meals) else ["Nothing to treat", false]
	_states["quick"] = meals.quick.wheel_state() if is_instance_valid(meals) else ["Nothing to use", false]
	var angler: Variant = world.get("fishing")
	_states["rod"] = angler.wheel_state() if is_instance_valid(angler) else ["Nowhere to fish", false]
	var animals: Variant = world.get("wildlife")
	_states["whistle"] = animals.crew.whistle_words() if is_instance_valid(animals) else ["No dogs yet", false]
	_states["send"] = animals.crew.errands.words() if is_instance_valid(animals) else ["No dogs yet", false]
	_states["ping"] = ["Let go to mark what you look at", is_instance_valid(world.get("live_pings")) and world.live_pings._can_listen()]
	var hauls: String = world.vehicle_gear.bumper_words() if is_instance_valid(world.get("vehicle_gear")) else ""
	_states["winch"] = [hauls if hauls != "" else "No hook in reach", hauls != ""]
	_states["backpack"] = ["Let go to open", not player.in_match]


func _do(what: String) -> void:
	if guns:
		world.hud.kit.bag.take_up(what)
		return
	var player: Node = world.player
	match what:
		"flashlight":
			world.field_kit.toggle()
		"flare":
			world.field_kit.start_flare()
		"grapple":
			player.grapple.press()
		"drone":
			_gear().press_drone()
		"radio":
			world.radio._tap()
		"decoy":
			var decoys: Node = world.stealth.decoys
			if decoys._first_held() == "":
				decoys.craft()
			else:
				decoys.start_throw()
		"food":
			world.survival.use_field(true)
		"aid":
			world.survival.do_aid()
		"quick":
			world.survival.quick.use_best()
		"rod":
			world.fishing.wheel()
		"whistle":
			world.wildlife.crew.whistle()
		"send":
			world.wildlife.crew.errands.send()
		"ping":
			world.live_pings.mark()
		"winch":
			world.vehicle_gear._use_winch()
		"backpack":
			world.hud.kit._open_pack()


# Drawing

func _draw_face() -> void:
	if items.is_empty():
		return
	var solid := smoothstep(0.0, 1.0, _grow)
	_face.draw_rect(Rect2(Vector2.ZERO, _face.size), Color(0.03, 0.024, 0.047, 0.22 * solid))
	_face.draw_set_transform(_face.size * 0.5, 0.0, Vector2.ONE * _size_now())
	var half := PI / _slices()
	if at >= 0:
		var ring := PackedVector2Array()
		for i in 25:
			ring.append(Vector2.from_angle(_angle(at) - half + half * 2.0 * i / 24.0) * (RING - 1.0))
		for i in 25:
			ring.append(Vector2.from_angle(_angle(at) + half - half * 2.0 * i / 24.0) * CORE)
		_face.draw_colored_polygon(ring, Color(1, 1, 1, (0.95 if _states[items[at]][1] else 0.3) * solid))
		ring.append(ring[0])
		_face.draw_polyline(ring, Color(1, 1, 1, (0.95 if _states[items[at]][1] else 0.3) * solid), 1.0, true)
	_face.draw_circle(Vector2.ZERO, CORE, Color(0.047, 0.04, 0.063, 0.6 * solid), true, -1.0, true)
	for i in items.size():
		var id := items[i]
		var can: bool = _states[id][1]
		var tint := Color(Glass.DARK if i == at and can else Glass.INK, (1.0 if can else 0.42) * solid)
		var spot := Vector2.from_angle(_angle(i)) * (RING + CORE) * 0.5
		if guns:
			var shown := Glass.picture(id)
			if shown:
				var wide := clampf(TAU * (RING + CORE) * 0.5 / items.size() * 0.86, 30.0, 92.0)
				var room := Glass.fitted(shown, Rect2(spot - Vector2(wide, wide * 0.6) * 0.5, Vector2(wide, wide * 0.6)))
				_face.draw_texture_rect(shown, room, false, Color(1.3, 1.3, 1.3, solid))
			continue
		_face.draw_texture_rect(Glass.icon(id), Rect2(spot + Vector2(-ICON * 0.5, -ICON + 4.0), Vector2.ONE * ICON), false, tint)
		Glass.write(_face, spot + Vector2(0, 23), NAMES[id], 16, tint, 0.5, 600, false)
	if at < 0:
		Glass.write(_face, Vector2(0, 6), "Weapons" if guns else "Gadgets", 24, Color(Glass.INK, solid), 0.5, 700, false)
		return
	var chosen := items[at]
	Glass.write(_face, Vector2(0, 0), Glass.title(chosen) if guns else NAMES[chosen], 23 if guns else 28, Color(Glass.INK, solid), 0.5, 700, false)
	Glass.write(_face, Vector2(0, 26), _states[chosen][0], 15, Color(Glass.SOFT, Glass.SOFT.a * solid), 0.5, 500, false)
	if guns:
		return
	var own: String = OS.get_keycode_string(world.field_kit.flare_key()) if chosen == "flare" and world.field_kit else KEYS[chosen]
	if _pad < 0 and own != "":
		Glass.key(_face, Vector2(-Glass.key_wide(own, 13) * 0.5, 52), own, 13, solid)
