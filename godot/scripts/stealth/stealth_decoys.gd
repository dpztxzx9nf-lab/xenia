extends Node3D
## Rocks and empty cans found in the world, and wind-up noisemakers made from Scrap.
## Rocks and cans are in the pockets, and lost with everything else by whoever dies. Noisemakers are
## in the field pack, see field_gear/field_gear.gd. ` throws the one in hand. With an empty pouch and enough Scrap, ` makes a noisemaker.

const Decoy := preload("res://scripts/stealth/stealth_decoy_body.gd")
const Gear := preload("res://scripts/field_gear/field_gear.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Sounds := preload("res://scripts/stealth/stealth_sounds.gd")

const THROW_KEY := KEY_QUOTELEFT
const NEWS_FOR := 5000  # Milliseconds.
const PAD_THROW := JOY_BUTTON_DPAD_DOWN
const THROW_SPEED := 13.5
const PICK_REACH := 1.7
const MOST := 6
const CRAFT_COST := 3
const KINDS: Array[String] = ["rock", "can", "noisemaker"]

## Loose finds, as [place, kind]. Rocks sit by the kerb; cans by the shops.
const FINDS: Array[Array] = [
	[&"main_street", 6.4, -8.2, "rock"],
	[&"main_street", -4.8, 11.5, "can"],
	[&"main_street", 14.0, 3.6, "rock"],
	[&"main_street", -18.2, -22.0, "can"],
	[&"camp", 4.0, 6.5, "rock"],
	[&"airfield", 8.0, -40.0, "can"],
	[&"timber_lodge", 3.2, -5.0, "rock"],
	[&"kelp_bay_port", -6.0, 4.4, "can"],
]

var counts: Dictionary[String, int] = {"rock": 0, "can": 0, "noisemaker": 0}
var selected := "rock"
var thrown: Array[Decoy] = []
## For checks that have no wallet.
var scrap_override := -1

var _world: Node
var _zone: Node3D
var _player: CharacterBody3D
var _finds: Array[Node3D] = []
var _throw_was := false
var _label: Label
var _news := "?"
var _news_until := 0


func setup(world: Node, zone: Node3D, player: CharacterBody3D) -> void:
	name = "StealthDecoys"
	_world = world
	_zone = zone
	_player = player


func _ready() -> void:
	_build_hud()
	if _zone:
		_place_finds()


func _process(delta: float) -> void:
	_pick_near()
	_hear_throw()
	_refresh_hud()
	for i in range(thrown.size() - 1, -1, -1):
		if not is_instance_valid(thrown[i]):
			thrown.remove_at(i)


func shift_world(by: Vector3) -> void:
	for body in thrown:
		if is_instance_valid(body):
			body.global_position += by
	for find in _finds:
		if is_instance_valid(find):
			find.global_position += by


func count_of(kind: String) -> int:
	return Gear.count(_world, Gear.NOISE) if kind == "noisemaker" and _packed() else int(counts.get(kind, 0))


func _packed() -> bool:
	return _world != null and is_instance_valid(_world.get("logistics"))


## Whoever wakes up in the hub has empty pockets.
func empty_pockets() -> void:
	for kind in KINDS:
		counts[kind] = 0


func give(kind: String, n := 1) -> void:
	if kind in KINDS:
		if kind == "noisemaker" and _packed():
			Gear.give(_world, Gear.NOISE, n)
		else:
			counts[kind] = mini(MOST, count_of(kind) + n)
		selected = kind


func craft() -> bool:
	if count_of("noisemaker") >= MOST or _packed() and _world.logistics.pack.room_for({"id": Gear.NOISE, "n": 1}) < 1:
		return false
	if not _spend(CRAFT_COST):
		return false
	give("noisemaker")
	Sounds.play("wind", _player.global_position if _player else Vector3.ZERO)
	return true


## A key was pressed: it leaves once the arm has come forward.
func start_throw() -> void:
	var what := selected if count_of(selected) > 0 else _first_held()
	var hold: Node3D = _player.get("throw_hold") if _player else null
	if hold == null or what == "":
		throw_now()
		return
	var look := Decoy.look_of(what)
	hold.quick(look[0], look[1], throw_now.bind(what))


func throw_now(kind := "") -> Decoy:
	if _player == null:
		return null
	var what := kind if kind != "" else selected
	if count_of(what) < 1:
		what = _first_held()
	if what == "" or count_of(what) < 1:
		return null
	if what == "noisemaker" and _packed():
		Gear.spend(_world, Gear.NOISE)
	else:
		counts[what] = count_of(what) - 1
	var camera := _player.get_viewport().get_camera_3d() if _player.get_viewport() else null
	var from := _player.global_position + _player.up_direction * (0.45 if _player.get("net_prone") == true else 1.25)
	var aim := -camera.global_basis.z if camera else -_player.global_basis.z
	var body := Decoy.new()
	add_child(body)
	body.setup(what)
	var skip: Array[RID] = [_player.get_rid()]
	body.launch(from + aim * 0.4, aim * THROW_SPEED + _player.up_direction * 2.4, _ground_at(), skip)
	thrown.append(body)
	var gadgets: Node = _world.get("throwables") if _world else null
	if gadgets:
		gadgets.tell_of_decoy(body)
	var hold: Node3D = _player.get("throw_hold")
	if (hold == null or hold.age < 0.0) and _player.has_method("act"):
		_player.act("throw")
	if count_of(selected) < 1:
		selected = _first_held()
	return body


func _hear_throw() -> void:
	if _player == null or _player.dying or _player.in_match or _player.chat_controls_locked or _player.overlay_locked or Boot.map_open:
		_throw_was = Input.is_physical_key_pressed(THROW_KEY)
		return
	var held := Input.is_physical_key_pressed(THROW_KEY) or _pad_throw()
	var tap := held and not _throw_was
	_throw_was = held
	if not tap:
		return
	if _first_held() == "":
		craft()
		return
	start_throw()


func _pad_throw() -> bool:
	for pad in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(pad, PAD_THROW):
			return true
	return false


func _pick_near() -> void:
	if _player == null:
		return
	for i in range(_finds.size() - 1, -1, -1):
		var find := _finds[i]
		if not is_instance_valid(find):
			_finds.remove_at(i)
			continue
		if find.global_position.distance_to(_player.global_position) > PICK_REACH:
			continue
		var kind := String(find.get_meta("kind", "rock"))
		if count_of(kind) >= MOST:
			continue
		give(kind)
		find.queue_free()
		_finds.remove_at(i)


func _place_finds() -> void:
	for row in FINDS:
		var at: Vector3 = _zone.to_global(Places.stand([row[0], row[1], row[2]]) + Vector3.UP * 0.08)
		var find := Node3D.new()
		find.set_meta("kind", row[3])
		add_child(find)
		find.global_position = at
		_finds.append(find)
		var shown := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = 0.06
		mesh.height = 0.1
		shown.mesh = mesh
		var paint := StandardMaterial3D.new()
		paint.albedo_color = Color("C5CDD4") if row[3] == "can" else Color("6E675C")
		shown.material_override = paint
		find.add_child(shown)


func _first_held() -> String:
	for kind in KINDS:
		if count_of(kind) > 0:
			return kind
	return ""


func _scrap() -> int:
	if scrap_override >= 0:
		return scrap_override
	var trade: Variant = _world.get("trading") if _world else null
	return trade.within_reach().y if trade != null else 0


func _spend(amount: int) -> bool:
	if scrap_override >= 0:
		if scrap_override < amount:
			return false
		scrap_override -= amount
		return true
	var trade: Variant = _world.get("trading") if _world else null
	return trade != null and trade.has_method("spend_scrap") and bool(trade.spend_scrap(amount))


func _ground_at() -> Callable:
	if _zone == null or not _zone.has_method("height_at"):
		return Callable()
	return func(at: Vector3) -> float:
		var spot: Vector3 = _zone.to_local(at)
		return _zone.global_position.y + _zone.height_at(spot.x, spot.z)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 4
	add_child(layer)
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.position = Vector2(18, 78)
	_label.add_theme_font_size_override("font_size", 13)
	_label.add_theme_color_override("font_color", Color("FFF4D6"))
	layer.add_child(_label)


func hud_label() -> Label:
	return _label


func _refresh_hud() -> void:
	if _label == null:
		return
	var held := _first_held()
	if held == "":
		_say("SCRAP %d   `  MAKE NOISEMAKER" % _scrap() if _scrap() >= CRAFT_COST else "", "make" if _scrap() >= CRAFT_COST else "")
		return
	_say("DECOY  %s  %d    `" % [held.to_upper(), count_of(held)], "%s %d" % [held, count_of(held)])


## Up for a moment when what is carried changes, and out of the way otherwise.
func _say(words: String, news: String) -> void:
	if news != _news:
		if _news != "?":
			_news_until = Time.get_ticks_msec() + NEWS_FOR
		_news = news
	_label.visible = words != "" and Time.get_ticks_msec() < _news_until
	if _label.visible and _label.text != words:
		_label.text = words
