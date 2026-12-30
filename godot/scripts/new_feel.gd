extends RefCounted
## New mechanics that wait for the owner's verdict. The game plays as it always did; the motion gym
## turns these on for itself alone, and switches between the two while it is being played.
##
## When one is approved, take its old way out and leave only the new one.

static var cars := false  # Tyres that slip and slide by themselves, and settling into the seat.
static var jumps := false  # The quicker way down covers as much ground as the way up.
static var guns := false  # A kick that can be learnt and pulled against, clicks that count, guns with weight.


static func set_all(on: bool) -> void:
	cars = on
	jumps = on
	guns = on
