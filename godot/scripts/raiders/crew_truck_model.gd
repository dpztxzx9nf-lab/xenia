extends "res://scripts/vehicles/pickup_model.gd"
## The truck that a crew of raiders comes in: the pickup that players drive, years older, in flat
## primer with rust along the sills.

const WORN := {
	"body": Color("4A4B45"), "deep": Color("33342F"), "stripe": Color("6B4A33"), "seat": Color("3B352E"), "seat_deep": Color("2A2621"),
	"rim": Color("5A564D"), "spoke": Color("2B2A27"), "cap": Color("6B4A33"),
}


func _init() -> void:
	super()
	kind = "pickup_truck"
	variant = "mountain_trail"  # With what somebody needs who sleeps in it.


## Whoever is on the wall sees them come by their headlamps, so those do not wait for a turn among
## the lamps of the base.
func _ready() -> void:
	super()
	mount.queue_free()  # They fire none, so none is up there.
	mount = null
	for beam in _beams:
		beam.set_meta(&"unshared", true)


func looks() -> Dictionary:
	return {"mountain_trail": WORN, "town_patrol": WORN}


## Players may drive one with the same things on it, and that has other paint.
func _part(title: String, draw: Callable) -> Mesh:
	return super("Crew" + title, draw)
