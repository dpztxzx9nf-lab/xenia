extends Node3D
## One greenhouse in the yard of a clan base: its beds, its glass, its lamps and its water. It
## knows how things grow and what they look like. Who may touch it, what it costs and when it is
## saved is for base_greenhouse.gd.

const Crops := preload("res://scripts/world_gen/tycoon/botanical_crops.gd")
const Plants := preload("res://scripts/world_gen/tycoon/botanical_mesh.gd")
const Look := preload("res://scripts/world_gen/tycoon/base_greenhouse_mesh.gd")
const Base := preload("res://scripts/world_gen/clan_base_mesh.gd")
const Pane := preload("res://scripts/world_gen/tycoon/greenhouse_pane.gd")
const Kit := preload("res://scripts/map_kit.gd")
const Stage := Crops.Stage

const MOST_TIER := 3
## By tier: beds, waterings that the barrel holds, and how fast things grow.
const BEDS_AT: Array[int] = [4, 5, 6]
const BARREL_AT: Array[int] = [6, 9, 12]
const PACE_AT: Array[float] = [1.0, 1.15, 1.35]

const NIGHT_PACE := 0.35  # What is left of the growth after dark.
const LAMP_PACE := 1.25  # What the lamps add, by day or by night.
const OPEN_COSTS := 0.5  # The share that is lost with every pane out.
const DRIES_IN := 260.0
const LAMPS_DRY := 1.25
## Of a bed's or the barrel's fill a second in a downpour. Rain mostly runs off whole glass.
const RAIN_SEEPS := 0.006
const RAIN_POURS := 0.05
const RAIN_FILLS := 0.012
const PUMPS := 2.0  # Waterings in one stroke of the hand pump.

signal glass_changed

var tier := 1
## The switch by the door, and whether the lamps really burn.
var switched := true
var lit := false
var barrel := 0.5
var beds: Array[Dictionary] = []  # {crop, grown, water}, always six, of which the tier has some.
var panes: Array[Pane] = []

var _bed_nodes: Array[Node3D] = []
var _soils: Array[StandardMaterial3D] = []
var _lamps: Array[Node3D] = []
var _light: OmniLight3D
var _lever: Node3D
var _led: MeshInstance3D
var _water: MeshInstance3D
var _handle: Node3D


func setup(trim: Color, timber: Color) -> void:
	name = "Greenhouse"
	add_child(Look.shell(trim, timber))
	for i in Look.BEDS.size():
		var at := Vector3(Look.BEDS[i].x, 0, Look.BEDS[i].y)
		var bed := Look.bed()
		bed.position = at
		var soil := Kit.painted()
		(bed.get_node(^"Soil") as MeshInstance3D).material_override = soil
		(bed.get_node(^"Crop") as MeshInstance3D).material_override = Plants.foliage()
		add_child(bed)
		_bed_nodes.append(bed)
		_soils.append(soil)
		var lamp := Look.lamp()
		lamp.position = at + Vector3.UP * Look.LAMP_Y
		add_child(lamp)
		_lamps.append(lamp)
		beds.append({"crop": "", "grown": 0.0, "water": 0.0})
	var rows := Look.panes()
	for i in rows.size():
		var pane := Pane.new()
		pane.setup(&"greenhouse", {"group": &"Greenhouse", "size": rows[i][1], "tint": Look.P.PANE_LIGHT}, i)
		pane.transform = rows[i][0]
		pane.slot = i
		pane.overhead = rows[i][2]
		pane.shattered.connect(func(_pane: Node, _at: Vector3, _way: Vector3) -> void: glass_changed.emit())
		add_child(pane)
		panes.append(pane)
	_light = OmniLight3D.new()
	_light.name = "GrowLight"
	_light.light_color = Look.GROW_TINT
	_light.omni_range = 7.0
	_light.position.y = Look.LAMP_Y - 0.15
	_light.shadow_enabled = false
	add_child(_light)
	_lever = Look.lever()
	add_child(_lever)
	_led = Base.Kit.ball(self, Look.SWITCH + Vector3(0.06, 0.09, 0.05), 0.016, Base.RED)
	_water = Look.water_disc()
	add_child(_water)
	_handle = Look.pump_handle()
	add_child(_handle)
	refresh()
	burn(false, 0.0, false)


# Asking

func bed_count() -> int:
	return BEDS_AT[tier - 1]


func stage(i: int) -> Stage:
	return Crops.stage_of(beds[i]["crop"], beds[i]["grown"])


func broken() -> int:
	return panes.filter(func(pane: Pane) -> bool: return pane.broken).size()


## 0 with every pane whole and 1 with none left.
func openness() -> float:
	return float(broken()) / panes.size()


func waterings() -> int:
	return floori(barrel * BARREL_AT[tier - 1] + 0.001)


## How fast things grow in moist soil, where 1 is plain daylight behind whole glass.
func pace(night: float) -> float:
	var light := lerpf(1.0, NIGHT_PACE, night) + (LAMP_PACE if lit else 0.0)
	return light * PACE_AT[tier - 1] * (1.0 - OPEN_COSTS * openness())


func glow_energy() -> float:
	var paint := (_lamps[0].get_node(^"Tube") as MeshInstance3D).material_override as StandardMaterial3D
	return paint.emission_energy_multiplier if paint.emission_enabled else 0.0


func inside(local: Vector3) -> bool:
	return absf(local.x) < Look.HALF and absf(local.z) < Look.HALF and local.y > -1.0 and local.y < Look.RIDGE


# Working

func plant(i: int, crop: String) -> bool:
	if i < 0 or i >= bed_count() or beds[i]["crop"] != "" or not Crops.CROPS.has(crop):
		return false
	beds[i]["crop"] = crop
	beds[i]["grown"] = 0.0
	show_bed(i)
	return true


## Out of the barrel.
func water_bed(i: int) -> bool:
	if i < 0 or i >= bed_count() or waterings() < 1:
		return false
	barrel = maxf(barrel - 1.0 / BARREL_AT[tier - 1], 0.0)
	beds[i]["water"] = 1.0
	show_bed(i)
	_show_water()
	return true


## What was in it, or "" when nothing was ready. The bed is empty afterwards.
func harvest(i: int) -> String:
	if i < 0 or i >= bed_count() or stage(i) != Stage.MATURE:
		return ""
	var crop: String = beds[i]["crop"]
	beds[i]["crop"] = ""
	beds[i]["grown"] = 0.0
	show_bed(i)
	return crop


func pump() -> bool:
	if barrel >= 1.0:
		return false
	barrel = minf(barrel + PUMPS / BARREL_AT[tier - 1], 1.0)
	_show_water()
	if is_inside_tree():
		var stroke := create_tween()
		stroke.tween_property(_handle, "rotation:z", 0.6, 0.12)
		stroke.tween_property(_handle, "rotation:z", 0.0, 0.2)
	return true


func mend(pane: Pane) -> void:
	if pane.broken:
		pane.mend()
		glass_changed.emit()


## Let time pass. `night` goes from 0 to 1, and so does `rain`.
func grow(delta: float, night: float, rain: float) -> void:
	var open := openness()
	var quick := pace(night)
	if rain > 0.0 and barrel < 1.0:
		barrel = minf(barrel + rain * RAIN_FILLS * delta, 1.0)
		_show_water()
	for i in bed_count():
		var bed := beds[i]
		var was := stage(i)
		var moist: float = bed["water"]
		if bed["crop"] != "" and moist > 0.0 and bed["grown"] < 1.0:
			# Only for as long as the water lasts.
			var wet_for := minf(delta, moist * DRIES_IN)
			bed["grown"] = minf(bed["grown"] + wet_for * quick / Crops.CROPS[bed["crop"]]["seconds"], 1.0)
		moist -= delta / DRIES_IN * (LAMPS_DRY if lit else 1.0)
		moist += delta * rain * lerpf(RAIN_SEEPS, RAIN_POURS, open)
		bed["water"] = clampf(moist, 0.0, 1.0)
		if stage(i) != was:
			show_bed(i)
		else:
			Look.wet_soil(_soils[i], bed["water"])


# Showing

func refresh() -> void:
	for i in beds.size():
		var built := i < bed_count()
		_bed_nodes[i].visible = built
		_lamps[i].visible = built
		(_bed_nodes[i].get_node(^"Body") as StaticBody3D).collision_layer = 1 if built else 0
		show_bed(i)
	_show_water()


func show_bed(i: int) -> void:
	(_bed_nodes[i].get_node(^"Crop") as MeshInstance3D).mesh = Plants.in_bed(beds[i]["crop"], stage(i))
	Look.wet_soil(_soils[i], beds[i]["water"])


func crop_mesh(i: int) -> Mesh:
	return (_bed_nodes[i].get_node(^"Crop") as MeshInstance3D).mesh


func soil_color(i: int) -> Color:
	return _soils[i].albedo_color


## `near` says that somebody could see the light fall on anything.
func burn(on: bool, night: float, near: bool) -> void:
	lit = on
	for lamp in _lamps:
		(lamp.get_node(^"Tube") as MeshInstance3D).material_override = Look.lamp_paint(on)
	_light.visible = on and near
	_light.light_energy = 0.8 + 1.4 * night if _light.visible else 0.0
	_lever.rotation.x = 0.0 if switched else PI
	_led.material_override = Base.lit(Base.GREEN) if on else Base.dull(Base.RED, 0.7)


func _show_water() -> void:
	_water.position.y = lerpf(Look.BARREL_LOW, Look.BARREL_FULL, barrel)


# Keeping

func pack_state() -> Dictionary:
	var rows: Array = beds.map(func(bed: Dictionary) -> Array: return [bed["crop"], snappedf(bed["grown"], 0.0001), snappedf(bed["water"], 0.0001)])
	var out: Array = panes.filter(func(pane: Pane) -> bool: return pane.broken).map(func(pane: Pane) -> int: return pane.slot)
	return {"tier": tier, "switched": switched, "barrel": snappedf(barrel, 0.0001), "beds": rows, "glass_out": out}


func load_state(data: Variant) -> void:
	var from: Dictionary = data if data is Dictionary else {}
	tier = int(Crops.number(from.get("tier"), 1, 1, MOST_TIER))
	switched = from.get("switched") != false
	barrel = Crops.number(from.get("barrel"), 0.5, 0.0, 1.0)
	var rows: Array = from.get("beds") if from.get("beds") is Array else []
	for i in beds.size():
		var row: Array = rows[i] if i < rows.size() and rows[i] is Array and rows[i].size() == 3 else ["", 0.0, 0.0]
		var crop: String = row[0] if row[0] is String and Crops.CROPS.has(row[0]) else ""
		beds[i] = {"crop": crop, "grown": Crops.number(row[1], 0.0, 0.0, 1.0) if crop != "" else 0.0, "water": Crops.number(row[2], 0.0, 0.0, 1.0)}
	var out: Array = from.get("glass_out") if from.get("glass_out") is Array else []
	for pane in panes:
		var gone := out.any(func(slot: Variant) -> bool: return (slot is float or slot is int) and int(slot) == pane.slot)
		if gone != pane.broken:
			if gone:
				pane.knock_out()
			else:
				pane.mend()
	refresh()
