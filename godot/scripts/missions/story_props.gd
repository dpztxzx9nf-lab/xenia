extends Node3D
## What stands at the places of the missions. One of these is one place, made when somebody comes
## near and let go when they leave. +z is its front and y = 0 its floor. What of it can be used is
## in `targets`, for the crosshair.

const Kit := preload("res://scripts/map_kit.gd")
const Human := preload("res://scripts/mockup_human.gd")
const Goods := preload("res://scripts/world_gen/interactive_props/logistics_meshes.gd")
const Switches := preload("res://scripts/missions/switch_board.gd")
const Signals := preload("res://scripts/missions/signal_props.gd")
const Camps := preload("res://scripts/missions/camp_props.gd")
const Towns := preload("res://scripts/missions/town_props.gd")
const Coast := preload("res://scripts/missions/coast_props.gd")
const Dens := preload("res://scripts/missions/den_props.gd")
const Gates := preload("res://scripts/missions/gate_props.gd")
const Vigil := preload("res://scripts/missions/vigil_props.gd")
const Valves := preload("res://scripts/missions/valve_board.gd")
const Box := preload("res://scripts/audio/sound_box.gd")

const FAN := Vector3(-1.75, 1.02, 0.0)
const DUCT := 0.42
const BLAST_EVERY := 10.5
const LIES := 5.0  # Seconds that a body takes to come to rest. After that it costs nothing.
const SPINS := 13.0
const PAPER := Color("CBBB97")
const INK := Color("2A2621")
const STEEL := Color("8B9498")
const DARK := Color("262A2D")
const OLIVE := Color("5A6043")
const OCHRE := Color("B9842B")
const CREAM := Color("DAD6C8")
const GREEN := Color("3F6B57")

static var _paint: Material

## [which part, frame node, box in its space].
var targets: Array[Array] = []
var panel: Switches
var running := false

var _kind := &""
var _body: Node3D
var _rests := LIES
var _blades: Node3D
var _horn := Vector3.INF  # Where a horn is that sounds while it runs,
var _blast := 0.0  # and the seconds to the next time.
var _turning := 0.0
var _voices: Array[AudioStreamPlayer3D] = []
var _door: Node3D
var _opens := 0.0
var _reels: Array[Node3D] = []
var _plays := 0.0
var _loop: Node3D
var _loop_yaw := NAN
var _lamps: Array[StandardMaterial3D] = []
var _seconds := 0.0
var _glass: StandardMaterial3D
var _beam: SpotLight3D
var _shows: Array[int] = []  # Flashes of somebody else that are still to be seen here.
var _shows_for := 0.0
var _lid: Node3D
var _fire: Node3D
var _earth: MeshInstance3D
var _dug := 0
var _filled := false
var _folk: Node3D  # Somebody who stands there,
var faces := 0.0  # and which way, from the front.
var _brought: Node3D  # What is only there once it was brought,
var _water: Node3D  # or opened.


func setup(kind: StringName, step: Dictionary, at: Transform3D) -> void:
	_kind = kind
	name = "Story_%s" % kind
	transform = at
	if _paint == null:
		_paint = WorldStyle.loose(0.62, 0.06)
	match kind:
		&"soldier": _lay_soldier()
		&"log": _lay_log()
		&"fan": _raise_fan(step)
		&"cases": _stack_cases()
		&"cabinet": _hang_cabinet()
		&"book": Signals.lay_book(self)
		&"loop": _loop = Signals.raise_loop(self)
		&"officer": _body = Signals.lay_officer(self)
		&"trailer": _lamps = Signals.park_trailer(self)
		&"card": Signals.lay_card(self)
		&"lamp":
			var made := Signals.stand_lamp(self)
			_glass = made[0]
			_beam = made[1]
		&"crate": _lid = Signals.leave_crate(self)
		&"post": Camps.nail_note(self)
		&"camp": Camps.pitch(self)
		&"pyre": _fire = Camps.stack_pyre(self)
		&"strongbox": _lid = Camps.put_box(self)
		&"basket": Camps.hang_basket(self)
		&"register": Towns.lay_register(self)
		&"cap": Towns.leave_cap(self)
		&"grave": _earth = Towns.dig_grave(self)
		&"deposits": Towns.lift_box(self)
		&"board": _brought = Towns.put_up_board(self)
		&"table": Towns.set_table(self)
		&"valves": _raise_valves(step)
		&"hydrant": _water = Towns.stand_hydrant(self)
		&"mooring": Coast.leave_mooring(self)
		&"reed": Coast.lay_reed(self)
		&"horn_case": _brought = Coast.hang_case(self)
		&"horn": _raise_horn(step)
		&"scrawl": Dens.pin_scrawl(self)
		&"envelope": Dens.stand_envelope(self)
		&"slip": Dens.drop_slip(self)
		&"den": _brought = Dens.make_den(self)
		&"helmet": Gates.leave_helmet(self)
		&"tags": Gates.hang_tags(self)
		&"gate": _earth = Gates.raise_gate(self)
		&"satchel": Gates.lift_bag(self)
		&"listening_book": Vigil.lay_listening_book(self)
		&"headset": Vigil.lay_headset(self)
		&"blanket": Vigil.fold_blanket(self)
		&"plot": _earth = Vigil.mark_plot(self)
		&"ada": _folk = Vigil.bring_ada(self)
		&"calls": panel = Vigil.run_switches(self, step)


static func clear() -> void:
	_paint = null


func _process(delta: float) -> void:
	if _body and _rests > 0.0:
		_rests -= delta
		if _rests <= 0.0:
			_body.process_mode = Node.PROCESS_MODE_DISABLED
	if _blades:
		_turning = move_toward(_turning, SPINS if running else 0.0, delta * 4.0)
		_blades.rotate_z(_turning * delta)
	if running and _horn.is_finite():
		_blast -= delta
		if _blast <= 0.0:
			_blast = BLAST_EVERY
			WorldSfx.play_made(Box.take("fog_horn"), to_global(_horn), 7.0, 900.0, 40.0)
	if _folk:
		_folk.rotation.y = lerp_angle(_folk.rotation.y, faces + PI, 1.0 - exp(-5.0 * delta))
		_folk.hold(delta, 0.0, false, true, "" if absf(faces) < 1.0 else "Idle_Talking_Loop")
	if _plays > 0.0:
		_plays -= delta
		for reel in _reels:
			reel.rotate_y(delta * 3.4)
	if _door and _opens > 0.0:
		_door.rotation.y = lerpf(_door.rotation.y, -1.9, 1.0 - exp(-4.0 * delta))
	if _lid and _opens > 0.0:
		_lid.rotation.x = lerpf(_lid.rotation.x, -1.95, 1.0 - exp(-5.0 * delta))
	if _loop and not is_nan(_loop_yaw):
		_loop.global_rotation.y = lerp_angle(_loop.global_rotation.y, _loop_yaw, 1.0 - exp(-14.0 * delta))
	if not _lamps.is_empty():
		_seconds += delta
		_lamps[0].emission_energy_multiplier = 6.0 if fmod(_seconds, 1.6) < 0.5 else 0.0
		_lamps[1].emission_energy_multiplier = 2.0
		_lamps[2].emission_energy_multiplier = 1.0 + 1.6 * absf(sin(_seconds * 5.3) * sin(_seconds * 2.1))
	if _shows_for > 0.0 or not _shows.is_empty():
		_show_flashes(delta)


## The fan and the diesel run, or stand still.
func set_running(on: bool) -> void:
	if on == running:
		return
	running = on
	for voice in _voices:
		if on and not WorldSfx.silent:
			voice.play()
		else:
			voice.stop()
	flash(on)
	if _fire:
		_fire.burn(on)


## It has burnt down, and only glows.
func burn_out() -> void:
	if _fire:
		_fire.sink()


## The loop is turned this way.
func turn_loop(yaw: float) -> void:
	_loop_yaw = yaw


## The shutter of the signal lamp. While it is held for the boat it stays open.
func flash(open: bool) -> void:
	if _glass:
		_glass.emission_enabled = open or running
		_beam.visible = open or running


## What somebody else does with the shutter: 0 is short, 1 is long.
func show_flash(long: int) -> void:
	_shows.append(long)


func _show_flashes(delta: float) -> void:
	_shows_for -= delta
	if _shows_for <= 0.0 and not _shows.is_empty():
		_shows_for = 0.95 if _shows.pop_front() else 0.4
		flash(true)
		WorldSfx.play_made(Box.take("latch"), global_position, -6.0, 30.0, 6.0)
	elif _shows_for <= 0.2:
		flash(false)


func play_tape(seconds: float) -> void:
	_plays = seconds


func open_door() -> void:
	_opens = 1.0
	if _brought:
		_brought.visible = true
	if _water and not _water.visible:
		_water.visible = true
		_speak("rush_loop", Vector3(0, 0.4, 0.6), -7.0, 45.0)
		if not WorldSfx.silent:
			_voices.back().play()


## So many spits of earth are out of it. True if that is more than before.
func show_dug(spits: int, filled := false) -> bool:
	if _earth == null or spits == _dug and filled == _filled:
		return false
	var more := spits > _dug
	_dug = spits
	_filled = filled
	if _kind == &"plot":
		Vigil.show_plot(self, _earth, spits, filled)
	else:
		Towns.show_dug(_earth, spits)
	return more


# Making them

func _piece(draw: Callable, into: Node3D = self) -> void:
	var kit := Kit.new()
	kit.ground_shade = false
	draw.call(kit)
	kit.commit(into, _paint)


func _solid(at: Vector3, size: Vector3, surface := "metal") -> void:
	var body := StaticBody3D.new()
	body.set_meta(&"surface", surface)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.position = at
	body.add_child(shape)
	add_child(body)


func _words(said: String, at: Vector3, size: int, tint: Color, turn := Vector3.ZERO) -> void:
	var made := Label3D.new()
	made.text = said
	made.font = preload("res://scripts/hud/ui_kit.gd").far_font()
	made.font_size = size
	made.pixel_size = 0.001
	made.outline_size = 0
	made.modulate = tint
	made.shaded = true
	made.double_sided = false
	made.position = at
	made.rotation = turn
	made.visibility_range_end = 16.0
	add_child(made)


## He has been here for nine days. The paper stands out of his pocket.
func _lay_soldier() -> void:
	_body = Human.new()
	add_child(_body)
	_body.setup(false, false, "drift", "field")
	_body.set_downed(true)
	_piece(func(kit: Kit) -> void:
		# His pack, his bottle and what he had to eat.
		kit.pillow(Vector3(0.62, 0.17, -1.15), Vector3(0.42, 0.34, 0.3), OLIVE)
		kit.box(Vector3(0.62, 0.2, -0.985), Vector3(0.26, 0.17, 0.05), OLIVE.darkened(0.15), Basis.IDENTITY, 0.02)
		kit.tube(Vector3(0.62, 0.06, -0.6), Vector3(0.74, 0.06, -0.48), 0.042, OLIVE.lightened(0.1), 12)
		for spot: Vector3 in [Vector3(0.78, 0.0, -0.8), Vector3(0.88, 0.0, -0.93)]:
			kit.tube(spot, spot + Vector3.UP * 0.055, 0.04, STEEL, 12))
	_piece(func(kit: Kit) -> void: _draw_sheet(kit, Vector3(0.34, 0.025, -0.52), Vector2(0.15, 0.21), 0.5))
	targets.append([0, self, AABB(Vector3(-0.75, 0.0, -1.3), Vector3(1.5, 0.55, 2.5))])


static func _draw_sheet(kit: Kit, at: Vector3, size: Vector2, turn: float) -> void:
	var way := Basis(Vector3.UP, turn)
	kit.box(at, Vector3(size.x, 0.004, size.y), PAPER, way, 0.0)
	for i in 7:
		var wide := size.x * (0.74 if i % 3 else 0.5)
		kit.box(at + way * Vector3((wide - size.x * 0.76) * 0.5, 0.0026, size.y * (-0.38 + 0.12 * i)), Vector3(wide, 0.001, 0.005), INK.lightened(0.15), way, 0.0)


## The log lies open on the desk, with the pencil where it was put down.
func _lay_log() -> void:
	_piece(func(kit: Kit) -> void:
		kit.box(Vector3(0, 0.012, 0), Vector3(0.43, 0.02, 0.3), Color("3A2A22"), Basis.IDENTITY, 0.006)
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(side * 0.103, 0.03, 0), Vector3(0.2, 0.018, 0.28), PAPER.lightened(0.12), Basis(Vector3.BACK, side * -0.05), 0.004)
			for i in 9:
				if side < 0.0 or i < 5:
					kit.box(Vector3(side * 0.103 - 0.01 * (i % 3), 0.0408 , -0.11 + i * 0.026), Vector3(0.15 - 0.02 * (i % 3), 0.001, 0.004), INK, Basis(Vector3.BACK, side * -0.05), 0.0)
		kit.tube(Vector3(0.26, 0.007, -0.05), Vector3(0.31, 0.007, 0.1), 0.0045, OCHRE, 6))
	targets.append([0, self, AABB(Vector3(-0.23, -0.02, -0.17), Vector3(0.46, 0.1, 0.34))])


## The panel in front. Beside it the diesel on its skid with a tank and the pump, and past those
## the fan, that blows into the tunnel through a duct.
func _raise_fan(step: Dictionary) -> void:
	panel = Switches.new()
	add_child(panel)
	panel.setup(step["levers"])
	for i: int in (step["levers"] as Array).size():
		targets.append([i, panel, panel.reach_of(i)])
	_piece(_draw_diesel)
	_solid(Vector3(1.75, 0.6, -0.35), Vector3(1.5, 1.2, 0.8))
	_solid(Vector3(FAN.x, 0.95, -0.55), Vector3(1.5, 1.9, 1.5))
	_blades = Node3D.new()
	_blades.position = FAN + Vector3(0, 0, -0.2)
	add_child(_blades)
	_piece(_draw_blades, _blades)
	_piece(_draw_drum)
	_words("DANGER\nKEEP CLEAR", Vector3(FAN.x, 1.86, 0.232), 58, Color("1B1D1F"))
	for row: Array in [["engine_loop", Vector3(1.75, 0.8, -0.3), -6.0, 90.0], ["rush_loop", FAN, -8.0, 60.0]]:
		_speak(row[0], row[1], row[2], row[3])


func _speak(loop: String, at: Vector3, loud: float, far: float) -> void:
	var voice := AudioStreamPlayer3D.new()
	voice.bus = WorldSfx.effects_bus()
	voice.stream = Box.loop(loop)
	voice.position = at
	voice.volume_db = loud
	voice.max_distance = far
	voice.unit_size = 7.0
	add_child(voice)
	_voices.append(voice)


## The levers, and beside them the engine that fills the tank. The horn is on the gable.
func _raise_horn(step: Dictionary) -> void:
	panel = Switches.new()
	add_child(panel)
	panel.setup(step["levers"])
	for i: int in (step["levers"] as Array).size():
		targets.append([i, panel, panel.reach_of(i)])
	Coast.set_engine(self)
	_horn = Coast.MOUTH
	_blast = 0.6
	_speak("engine_loop", Coast.ENGINE, -5.0, 90.0)


## Three pipes with a wheel and a gauge each. While the mains are flushed, all of it roars.
func _raise_valves(step: Dictionary) -> void:
	var made := Valves.new()
	panel = made
	add_child(panel)
	made.setup_valves(step["levers"], step["sets"])
	for i: int in (step["levers"] as Array).size():
		targets.append([i, panel, panel.reach_of(i)])
	_speak("rush_loop", Vector3(0, 1.2, 0), -5.0, 60.0)
	# Her lamp still hangs over the gauges.
	_piece(func(kit: Kit) -> void:
		kit.tube(Vector3(0.28, 2.12, 0.2), Vector3(0.28, 2.02, 0.26), 0.006, DARK, 6)
		kit.tube(Vector3(0.28, 1.98, 0.26), Vector3(0.28, 2.02, 0.26), 0.06, OCHRE, 14)
		kit.tube(Vector3(0.28, 1.84, 0.26), Vector3(0.28, 1.98, 0.26), 0.042, CREAM.lightened(0.3), 14)
		kit.tube(Vector3(0.28, 1.81, 0.26), Vector3(0.28, 1.84, 0.26), 0.06, OCHRE, 14))
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("FFE2B0")
	lamp.light_energy = 1.6
	lamp.omni_range = 3.4
	lamp.shadow_enabled = false
	lamp.position = Vector3(0.28, 1.85, 0.75)
	add_child(lamp)


static func _draw_diesel(kit: Kit) -> void:
	for z: float in [-0.68, -0.02]:
		kit.box(Vector3(1.75, 0.06, z), Vector3(1.6, 0.12, 0.1), DARK, Basis.IDENTITY, 0.008)
	kit.box(Vector3(1.55, 0.46, -0.35), Vector3(0.86, 0.6, 0.52), OCHRE.darkened(0.12), Basis.IDENTITY, 0.03)
	kit.box(Vector3(1.55, 0.79, -0.35), Vector3(0.7, 0.1, 0.4), DARK, Basis.IDENTITY, 0.02)
	for i in 6:
		kit.box(Vector3(1.24 + 0.125 * i, 0.46, -0.083), Vector3(0.07, 0.42, 0.02), DARK, Basis.IDENTITY, 0.0)
	kit.tube(Vector3(2.0, 0.5, -0.35), Vector3(2.42, 0.5, -0.35), 0.23, GREEN, 16)
	kit.tube(Vector3(2.42, 0.5, -0.35), Vector3(2.46, 0.5, -0.35), 0.19, DARK, 16)
	# The tank over it, on four legs, the pipe down from it, and the exhaust.
	kit.tube(Vector3(1.28, 1.19, -0.35), Vector3(2.12, 1.19, -0.35), 0.17, Color("8E3B2C"), 16)
	kit.tube(Vector3(1.7, 1.35, -0.35), Vector3(1.7, 1.41, -0.35), 0.045, STEEL, 10)
	for x: float in [1.36, 2.04]:
		for z: float in [-0.52, -0.18]:
			kit.tube(Vector3(x, 0.12, z), Vector3(x, 1.1, z), 0.018, DARK, 6)
	kit.tube(Vector3(1.3, 1.05, -0.25), Vector3(1.3, 0.72, -0.25), 0.013, Color("9C6B3C"), 6)
	kit.tube(Vector3(1.16, 0.7, -0.5), Vector3(1.16, 1.62, -0.5), 0.034, DARK, 10)
	kit.tube(Vector3(1.16, 1.36, -0.5), Vector3(1.16, 1.2, -0.5), 0.06, STEEL.darkened(0.3), 10)
	# The pump, on the ground before it, and its hose.
	kit.box(Vector3(1.0, 0.1, 0.32), Vector3(0.42, 0.06, 0.26), DARK, Basis.IDENTITY, 0.006)
	kit.tube(Vector3(0.86, 0.24, 0.32), Vector3(1.05, 0.24, 0.32), 0.1, Color("2F5F7D"), 14)
	kit.tube(Vector3(1.05, 0.24, 0.32), Vector3(1.12, 0.24, 0.32), 0.13, STEEL, 14)
	var from := Vector3(1.09, 0.35, 0.32)
	for spot: Vector3 in [Vector3(1.2, 0.5, 0.18), Vector3(1.3, 0.46, -0.04)]:
		kit.tube(from, spot, 0.028, DARK, 8)
		from = spot
	from = Vector3(1.12, 0.2, -0.45)
	for spot: Vector3 in [Vector3(0.95, 0.03, -0.5), Vector3(-0.85, 0.03, -0.62), Vector3(-1.1, 0.2, -0.6)]:
		kit.tube(from, spot, 0.024, DARK, 8)
		from = spot


## A drum as tall as a person, open in front behind bars.
static func _draw_drum(kit: Kit) -> void:
	var middle := FAN
	const SIDES := 20
	for i in SIDES:
		var a := TAU * i / SIDES
		var out := Vector3(cos(a), sin(a), 0)
		kit.box(middle + out * 0.74 + Vector3(0, 0, -0.42), Vector3(0.05, 0.245, 1.2), OCHRE, Basis(Vector3.BACK, a), 0.0)
		kit.box(middle + out * 0.765 + Vector3(0, 0, 0.17), Vector3(0.07, 0.25, 0.05), DARK, Basis(Vector3.BACK, a), 0.0)
	for r: float in [0.2, 0.38, 0.56]:
		for i in 18:
			var a := TAU * i / 18.0
			var b := TAU * (i + 1) / 18.0
			kit.tube(middle + Vector3(cos(a) * r, sin(a) * r, 0.17), middle + Vector3(cos(b) * r, sin(b) * r, 0.17), 0.007, STEEL, 5)
	for i in 4:
		var way := Vector3(cos(PI * i / 4.0), sin(PI * i / 4.0), 0) * 0.74
		kit.tube(middle - way + Vector3(0, 0, 0.16), middle + way + Vector3(0, 0, 0.16), 0.01, STEEL, 5)
	for x: float in [-0.5, 0.5]:
		kit.box(middle + Vector3(x, -0.86, -0.4), Vector3(0.14, 0.32, 1.0), DARK, Basis.IDENTITY, 0.008)
	kit.box(middle + Vector3(0, 0.84, 0.2), Vector3(0.62, 0.2, 0.03), Color("D8A62E"), Basis.IDENTITY, 0.004)
	# The duct of cloth behind it, over the edge of the cut and down along its wall into the mine.
	var path: Array[Vector3] = [middle + Vector3(0, 0, -0.98), middle + Vector3(0, -0.12, -2.0), middle + Vector3(-0.35, -0.35, -3.0), middle + Vector3(-1.15, -0.75, -3.9), middle + Vector3(-1.7, -2.3, -5.0), middle + Vector3(-1.72, -4.1, -8.2), middle + Vector3(-1.72, -5.9, -11.8)]
	var cloth := Color("77745B")
	var line := Curve3D.new()
	for i in path.size():
		var lean := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]) * 0.17
		line.add_point(path[i], -lean, lean)
	var long := line.get_baked_length()
	var many := roundi(long / 0.34)
	for i in many:
		var from := line.sample_baked(long * i / many)
		var to := line.sample_baked(long * (i + 1) / many)
		kit.tube(from, to, DUCT * (1.12 if i == 0 else 1.0), cloth.darkened(0.05 * (i % 2)), 14, DUCT * 0.95, i in [0, many - 1])
		kit.tube(to - (to - from) * 0.07, to + (to - from) * 0.07, DUCT * 1.04, DARK, 14, -1.0, false)


static func _draw_blades(kit: Kit) -> void:
	kit.tube(Vector3(0, 0, -0.1), Vector3(0, 0, 0.08), 0.13, DARK, 14)
	for i in 7:
		var turn := Basis(Vector3.BACK, TAU * i / 7.0)
		kit.box(turn * Vector3(0, 0.4, 0), Vector3(0.2, 0.56, 0.018), STEEL, turn * Basis(Vector3.UP, 0.6), 0.004)


## Their cases, stacked against the wall as they were carried in, and the recorder on the last one.
func _stack_cases() -> void:
	for row: Array in [[Vector3(-0.62, 0, 0), 0.03], [Vector3(0.02, 0, 0.02), -0.04], [Vector3(-0.6, 0.31, 0.01), -0.06], [Vector3(0.03, 0.31, -0.01), 0.05], [Vector3(-0.3, 0.62, 0.0), 0.12]]:
		var piece := Goods.make("medicine")
		piece.position = row[0]
		piece.rotation.y = row[1]
		add_child(piece)
	_solid(Vector3(-0.29, 0.31, 0), Vector3(1.2, 0.62, 0.4))
	_piece(func(kit: Kit) -> void:
		kit.box(Vector3(0.14, 0.665, 0.0), Vector3(0.24, 0.07, 0.17), DARK, Basis(Vector3.UP, -0.2), 0.01)
		kit.box(Vector3(0.14, 0.703, -0.03), Vector3(0.16, 0.006, 0.08), STEEL, Basis(Vector3.UP, -0.2), 0.002)
		for i in 4:
			kit.box(Vector3(0.075 + 0.036 * i, 0.705, 0.052 + 0.007 * i), Vector3(0.026, 0.014, 0.03), CREAM if i else Color("B23A2C"), Basis(Vector3.UP, -0.2), 0.002))
	for x: float in [0.1, 0.18]:
		var reel := Node3D.new()
		reel.position = Vector3(x, 0.711, -0.036 + (x - 0.1) * 0.2)
		add_child(reel)
		_piece(func(kit: Kit) -> void:
			kit.tube(Vector3.ZERO, Vector3(0, 0.006, 0), 0.022, CREAM, 10)
			kit.box(Vector3(0, 0.007, 0), Vector3(0.034, 0.003, 0.006), DARK, Basis.IDENTITY, 0.0), reel)
		_reels.append(reel)
	targets.append([0, self, AABB(Vector3(-0.95, 0.0, -0.22), Vector3(1.3, 0.95, 0.46))])


## A steel cabinet against the wall with the hospital's radio beside it on a shelf.
func _hang_cabinet() -> void:
	_piece(func(kit: Kit) -> void:
		var wide := 0.9
		kit.box(Vector3(0, 0.95, -0.21), Vector3(wide, 1.9, 0.02), CREAM.darkened(0.2), Basis.IDENTITY, 0.0)
		for x: float in [-1.0, 1.0]:
			kit.box(Vector3(x * (wide * 0.5 - 0.01), 0.95, 0), Vector3(0.02, 1.9, 0.42), CREAM, Basis.IDENTITY, 0.004)
		for y: float in [0.06, 0.52, 0.98, 1.44, 1.89]:
			kit.box(Vector3(0, y, 0), Vector3(wide - 0.02, 0.02, 0.4), CREAM.darkened(0.08), Basis.IDENTITY, 0.0)
		for row: Array in [[-0.28, 0.99, 0.05], [-0.16, 0.99, 0.04], [0.2, 1.45, 0.05], [-0.3, 1.45, 0.045], [-0.05, 1.45, 0.035]]:
			kit.tube(Vector3(row[0], row[1], -0.05), Vector3(row[0], row[1] + 0.16, -0.05), row[2], Color("7A4A23"), 10)
			kit.tube(Vector3(row[0], row[1] + 0.16, -0.05), Vector3(row[0], row[1] + 0.19, -0.05), row[2] * 0.6, CREAM, 10)
		kit.box(Vector3(0.2, 0.6, -0.02), Vector3(0.34, 0.14, 0.24), CREAM.darkened(0.3), Basis.IDENTITY, 0.01)
		# The radio, on brackets.
		kit.box(Vector3(0.96, 1.06, -0.03), Vector3(0.68, 0.03, 0.36), Color("6B5138"), Basis.IDENTITY, 0.004)
		for x: float in [0.72, 1.2]:
			kit.box(Vector3(x, 0.93, -0.1), Vector3(0.03, 0.24, 0.2), DARK, Basis.IDENTITY, 0.004)
		kit.box(Vector3(0.93, 1.21, -0.05), Vector3(0.44, 0.26, 0.26), GREEN.darkened(0.25), Basis.IDENTITY, 0.012)
		kit.box(Vector3(0.85, 1.23, 0.084), Vector3(0.2, 0.15, 0.008), DARK, Basis.IDENTITY, 0.0)
		for i in 5:
			kit.box(Vector3(0.85, 1.175 + 0.027 * i, 0.09), Vector3(0.17, 0.008, 0.006), STEEL, Basis.IDENTITY, 0.0)
		for y: float in [1.15, 1.26]:
			kit.tube(Vector3(1.05, y, 0.08), Vector3(1.05, y, 0.11), 0.03, CREAM, 12)
		kit.tube(Vector3(1.11, 1.34, -0.1), Vector3(1.16, 1.86, -0.12), 0.005, STEEL, 6)
		kit.tube(Vector3(1.22, 1.075, 0.04), Vector3(1.22, 1.15, 0.04), 0.035, DARK, 10))
	_solid(Vector3(0, 0.95, -0.02), Vector3(0.92, 1.9, 0.42))
	_door = Node3D.new()
	_door.position = Vector3(-0.44, 0, 0.215)
	add_child(_door)
	_piece(func(kit: Kit) -> void:
		kit.box(Vector3(0.44, 0.97, 0), Vector3(0.88, 1.82, 0.022), CREAM, Basis.IDENTITY, 0.005)
		kit.box(Vector3(0.44, 1.32, 0.0125), Vector3(0.09, 0.32, 0.004), GREEN, Basis.IDENTITY, 0.0)
		kit.box(Vector3(0.44, 1.32, 0.013), Vector3(0.32, 0.09, 0.004), GREEN, Basis.IDENTITY, 0.0)
		kit.box(Vector3(0.8, 0.95, 0.03), Vector3(0.025, 0.16, 0.03), STEEL, Basis.IDENTITY, 0.005), _door)
	targets.append([0, self, AABB(Vector3(-0.46, 0.0, -0.22), Vector3(0.92, 1.9, 0.5))])
