extends Node3D
## Wrecked hulls on the shore and salvage that floats: every one can be searched, every one pays, and
## every one shows that it has been. A searched hull stands with its hatch open and its beacon out; a
## searched crate sits low with its lid up. They fill again after a while.
##
## Each player finds their own, as with the junk cars. Lies over the zone, in world metres.

signal searched(site: Dictionary, found: Dictionary)

const Sea := preload("res://scripts/water/sea.gd")
const Meshes := preload("res://scripts/water/marine_meshes.gd")
const Audio := preload("res://scripts/water/water_audio.gd")
const Wrecks := preload("res://scripts/world_gen/searchable_wrecks.gd")
const Loot := preload("res://scripts/world_gen/world_loot_crates.gd")

const REFILL_SECONDS := 300.0
const PART := "marine_part"
const MEDKIT := "medkit"
const HEAL := 25.0
const PART_SCRAP := 25  # What a part is worth in scrap when the pack is full.

## [name, kind, x, z, yaw degrees, lean degrees, how far it is sunk into the floor]
const HULLS: Array[Array] = [
	["Beached Trawler", "trawler", 620.0, 3786.0, 24.0, 13.0, 0.55],
	["Sunken Trawler", "trawler", 330.0, 3721.0, -62.0, -17.0, 0.60],
	["Wrecked Trawler", "trawler", 1000.0, 3778.0, 105.0, 11.0, 0.50],
	["Cove Trawler", "trawler", -1000.0, 5200.0, 200.0, -12.0, 0.55],
	["Broken Skiff", "skiff", 2425.0, 5512.0, 40.0, 14.0, 0.12],
	["Broken Skiff", "skiff", 668.0, 3776.0, -35.0, -12.0, 0.12],
]
## [name, kind, x, z]
const FLOATERS: Array[Array] = [
	["Floating Crate", "crate", 580.0, 3890.0], ["Floating Crate", "crate", 520.5, 3838.0], ["Floating Crate", "crate", 350.0, 3880.0],
	["Floating Crate", "crate", 900.0, 3930.0], ["Salvage Buoy", "buoy", 430.0, 3950.0], ["Salvage Buoy", "buoy", 620.0, 3960.0],
	["Salvage Buoy", "buoy", 2560.0, 5480.0], ["Floating Crate", "crate", -1010.0, 5275.0],
]
## What each kind may hold: [least, most] scrap and cash, then the odds of the rest.
const PAY := {
	"trawler": {"scrap": [18, 30], "cash": [70, 130], "ammo": 0.75, "medkit": 0.45, "part": 0.35},
	"skiff": {"scrap": [12, 20], "cash": [40, 75], "ammo": 0.55, "medkit": 0.30, "part": 0.18},
	"crate": {"scrap": [8, 16], "cash": [30, 60], "ammo": 0.60, "medkit": 0.30, "part": 0.12},
	"buoy": {"scrap": [10, 18], "cash": [35, 70], "ammo": 0.40, "medkit": 0.20, "part": 0.28},
}
const REACH := {"trawler": 4.2, "skiff": 3.0, "crate": 2.7, "buoy": 2.7}

@export_range(1.0, 1800.0) var refill_seconds := REFILL_SECONDS

var sites: Array[Dictionary] = []
var dice := RandomNumberGenerator.new()

var _zone: Node3D
var _player: CharacterBody3D
var _world: Node
var _creak: AudioStreamPlayer3D


func setup(world: Node, zone: Node3D, player: CharacterBody3D) -> void:
	name = "MarineSalvage"
	_world = world
	_zone = zone
	_player = player
	dice.randomize()
	for row in HULLS:
		_raise_hull(row)
	for row in FLOATERS:
		_raise_floater(row)
	if not WorldSfx.silent:
		_creak = Audio.voice(self, "creak", 7.0, 45.0)


func _raise_hull(row: Array) -> void:
	var trawler: bool = row[1] == "trawler"
	var plan: Dictionary = Meshes.TRAWLER if trawler else Meshes.SKIFF
	var yaw := deg_to_rad(row[4])
	var ahead := Vector3(-sin(yaw), 0, -cos(yaw))
	var half: float = plan["length"] * 0.36
	var bow: float = _zone.field.height_at(row[2] + ahead.x * half, row[3] + ahead.z * half)
	var stern: float = _zone.field.height_at(row[2] - ahead.x * half, row[3] - ahead.z * half)
	var middle: float = maxf(_zone.field.height_at(row[2], row[3]), (bow + stern) * 0.5)
	var node := Node3D.new()
	node.position = Vector3(row[2], middle + plan["draft"] - row[6], row[3])
	node.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, atan2(bow - stern, half * 2.0)) * Basis(Vector3.BACK, deg_to_rad(row[5]))
	var mesh := Meshes.trawler() if trawler else Meshes.broken_skiff()
	Meshes.piece(node, mesh, "Hull", 900.0 if trawler else 420.0)
	_make_solid(node, mesh)
	var lid := Node3D.new()
	node.add_child(lid)
	var lamp_at := Vector3(0.62, 1.42, 1.0)
	if trawler:
		lid.position = Vector3(0, 1.39, 1.3)
		Meshes.piece(lid, Meshes.hatch_lid(), "Lid", 260.0)
	else:
		# What is worth taking from a small boat is in the locker thrown out beside it.
		var chest := Meshes.piece(node, Meshes.chest(Meshes.ORANGE), "Locker", 200.0)
		chest.position = Vector3(0, 0.22, 0.95)
		lid.position = chest.position + Vector3(0, 0.53, -0.39)
		Meshes.piece(lid, Meshes.chest_lid(Meshes.ORANGE), "Lid", 200.0)
		lamp_at = Vector3(0.0, 0.70, 1.80)
	_add_site(row, node, lid, lamp_at, Vector3(0, 1.3, 2.15) if trawler else Vector3(0, 0.6, 0.95), false)


func _raise_floater(row: Array) -> void:
	var node := Node3D.new()
	node.position = Vector3(row[2], Sea.LEVEL, row[3])
	node.rotation.y = sites.size() * 1.3
	var model := Node3D.new()
	model.name = "Model"
	node.add_child(model)
	var crate: bool = row[1] == "crate"
	var body := Meshes.raft() if crate else Meshes.buoy()
	Meshes.piece(model, body, "Float", 420.0)
	_make_solid(node, body)
	var tint := Meshes.YELLOW if crate else Meshes.ORANGE
	var chest := Meshes.piece(model, Meshes.chest(tint), "Chest", 260.0)
	chest.position = Vector3(0.08, 0.27, 0.0) if crate else Vector3(0, 0.26, 0.28)
	if not crate:
		chest.scale = Vector3.ONE * 0.72
	var lid := Node3D.new()
	lid.position = chest.transform * Vector3(0, 0.53, -0.39)
	lid.scale = chest.scale
	model.add_child(lid)
	Meshes.piece(lid, Meshes.chest_lid(tint), "Lid", 260.0)
	_add_site(row, node, lid, Vector3(-0.68, 1.47, -0.62) if crate else Vector3(0, 2.12, -0.46), Vector3(0, 0.6, 0), true)


func _make_solid(node: Node3D, mesh: Mesh) -> void:
	var solid := StaticBody3D.new()
	solid.name = "Solid"
	solid.add_to_group(&"step_wood")
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	(shape.shape as ConcavePolygonShape3D).backface_collision = true
	solid.add_child(shape)
	node.add_child(solid)


func _add_site(row: Array, node: Node3D, lid: Node3D, lamp_at: Vector3, mouth: Vector3, floats: bool) -> void:
	node.name = "%s%d" % [String(row[1]).to_pascal_case(), sites.size()]
	add_child(node)
	var holder: Node3D = node.get_node("Model") if floats else node
	var bulb := SphereMesh.new()
	bulb.radius = 0.10
	bulb.height = 0.20
	bulb.radial_segments = 12
	bulb.rings = 6
	var glow := Meshes.lamp(Meshes.BEACON)
	var beacon := Meshes.piece(holder, bulb, "Beacon", 900.0, glow)
	beacon.position = lamp_at
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sites.append({"id": sites.size(), "title": row[0], "kind": row[1], "node": node, "model": holder, "lid": lid, "glow": glow, "mouth": mouth,
		"spot": node.position, "floats": floats, "looted": false, "left": 0.0, "low": 0.0, "near": false})


# Every frame

func tick(delta: float, clock: float, here: Vector3) -> void:
	for site in sites:
		if site["looted"]:
			site["left"] = float(site["left"]) - delta
			if site["left"] <= 0.0:
				refill(site)
		var spot: Vector3 = site["spot"]
		if Vector2(here.x - spot.x, here.z - spot.z).length() > 500.0:
			continue
		if site["floats"]:
			var model: Node3D = site["model"]
			var low: float = site["low"]
			model.position.y = Sea.wave(spot.x, spot.z, clock) - low * 0.16
			model.rotation = Vector3(sin(clock * 1.1 + spot.x) * 0.045, 0, sin(clock * 0.9 + spot.z) * 0.05 + low * 0.20)
		if not site["looted"]:
			# A slow blink, never fully out.
			Meshes.shut_off(site["glow"], Meshes.BEACON, 1.0 if fmod(clock + float(site["id"]) * 0.37, 1.8) < 1.1 else 0.35)


func mouth_of(site: Dictionary) -> Vector3:
	return (site["node"] as Node3D).transform * (site["mouth"] as Vector3)


## For aim_use.gd.
func weigh(look: RefCounted) -> void:
	for site in sites:
		var node: Node3D = site["node"]
		look.place(site, node.global_transform * (site["mouth"] as Vector3), 0.5, look.REACH + (0.8 if site["kind"] == "trawler" else 0.0), node)


## The nearest site in reach of a place, or {}.
func near(here: Vector3) -> Dictionary:
	var best := {}
	var least := INF
	for site in sites:
		var mouth := mouth_of(site)
		var gap := Vector2(mouth.x - here.x, mouth.z - here.z).length()
		if gap < REACH[site["kind"]] and absf(mouth.y - here.y) < 3.2 and gap < least:
			least = gap
			best = site
	return best


static func offer_for(site: Dictionary) -> String:
	return ("Search " if not site["looted"] else "Already Searched  ·  ") + String(site["title"])


# Searching

func search(site: Dictionary) -> Dictionary:
	if site.is_empty() or site["looted"]:
		return {}
	site["looted"] = true
	site["left"] = refill_seconds
	var found := _grant(site["kind"])
	_show(site, true)
	if _creak:
		_creak.position = mouth_of(site)
		_creak.play()
	WorldStimuli.footstep(to_global(mouth_of(site)), false, false, _player)
	Career.note_loot("wreck")
	searched.emit(site, found)
	return found


## Scrap and cash every time. The rest is luck, and a full pack turns a part into scrap.
func _grant(kind: String) -> Dictionary:
	var pay: Dictionary = PAY[kind]
	var found := {"scrap": dice.randi_range(pay["scrap"][0], pay["scrap"][1]), "cash": dice.randi_range(pay["cash"][0], pay["cash"][1]), "ammo": 0, MEDKIT: 0, PART: 0, "heal": 0.0}
	var words: PackedStringArray = []
	if dice.randf() < pay["ammo"]:
		var got: Dictionary = _world.wrecks._add_ammo(Wrecks.AMMO)
		found["ammo"] = int(got["amount"])
		if found["ammo"] > 0:
			words.append("+%d %s" % [found["ammo"], Loot.ammo_name(got["weapon"])])
	var pack: Object = _world.logistics.pack
	if dice.randf() < pay["medkit"]:
		found[MEDKIT] = pack.add(MEDKIT)
		if found[MEDKIT] > 0:
			words.append("+1 Medkit")
		elif not Net.using_dedicated:
			found["heal"] = _player.heal(HEAL)
	if dice.randf() < pay["part"]:
		found[PART] = pack.add(PART)
		if found[PART] > 0:
			words.append("+1 Marine Parts")
		else:
			found["scrap"] += PART_SCRAP
	if found[MEDKIT] > 0 or found[PART] > 0:
		_world.logistics._changed()
	_world.trading.add_scrap(found["scrap"], "Shipwreck")
	_world.trading.add_cash(found["cash"], "Shipwreck")
	_world.trading.note_loot()
	if not words.is_empty():
		_world.trading.prompt.toast("  ·  ".join(words), Color("8FE3C8"))
	return found


## Lid up and lamp out for one that is empty, or the other way round.
func _show(site: Dictionary, open: bool) -> void:
	var swing := create_tween().set_parallel()
	swing.tween_property(site["lid"], "rotation:x", deg_to_rad(-108.0) if open else 0.0, 0.55 if open else 0.3).set_trans(Tween.TRANS_BACK if open else Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	swing.tween_method(func(part: float) -> void: site["low"] = part, float(site["low"]), 1.0 if open else 0.0, 0.9)
	if open:
		Meshes.shut_off(site["glow"], Meshes.BEACON, 0.0)


func refill(site: Dictionary) -> void:
	site["looted"] = false
	site["left"] = 0.0
	_show(site, false)


func looks_looted(site: Dictionary) -> bool:
	return (site["lid"] as Node3D).rotation.x < -1.0 and (site["glow"] as StandardMaterial3D).albedo_color.r < 1.0
