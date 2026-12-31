extends "res://scripts/world_gen/storm_drains/drain_cache.gd"
## What a flood has washed down and left in the mouth of a drain: somebody's crate among driftwood.
## It is there once the water has gone, for everybody who comes to look, until the next flood.

const Sites := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const WOOD := Color("8A7458")
const WET_WOOD := Color("5C4D3C")
const FROM_WALL := 0.75
const FROM_END := 1.1
const TELLS_APART := 17  # So many crates count as different ones. No multiple of the weather round.

## Where stock_keeper.gd takes it to stand. A crate from another flood is another crate, so it goes
## by a place of its own above this one, and is full although the one before it was emptied.
var spot := Vector3.ZERO

var _flood := -1

static var _drift: ArrayMesh


func stand_in_mouth(way: Dictionary) -> void:
	var run: Dictionary = way["runs"][0]
	var at := Sites.level_in(run, Vector3(float(run["half"]) - FROM_WALL, 0, float(run["long"]) - FROM_END), -PI * 0.5 + 0.35)
	setup(900, &"crate", at * Transform3D(Basis(Vector3.BACK, 0.12), Vector3(0, 0.03, 0)))
	name = "FloodWreck"
	if _drift == null:
		_drift = _bake(func(kit: Kit) -> void:
			for k in 6:
				var a := k * 2.4
				kit.frame = Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.BACK, 0.16 + 0.05 * (k % 3)), Vector3(cos(a) * 0.55, 0.1 + 0.05 * (k % 2), -0.1 + sin(a) * 0.4))
				kit.box(Vector3.ZERO, Vector3(1.1 + 0.25 * (k % 3), 0.06 + 0.03 * (k % 2), 0.1), WOOD if k % 2 == 0 else WET_WOOD))
	_piece(self, _drift, null)
	settle(-1)


## After this flood, or none.
func settle(flood: int) -> void:
	if flood == _flood and there == (flood >= 0):
		return
	_flood = flood
	there = flood >= 0
	visible = there
	collision_layer = 1 if there else 0
	spot = position + Vector3.UP * 0.25 * (maxi(flood, 0) % TELLS_APART)
	remove_meta(&"stock")
	remove_meta(&"not_mine")
	shut()


func title() -> String:
	return "Washed-Up Crate"


static func forget() -> void:
	_drift = null
