extends "res://scripts/world_gen/loot_hud.gd"
## One of the two places that matches have in the queue for the use key, see open_world.gd: an
## answer to a challenge comes before everything, and making one after everything else.

var speak: Callable  # (free, key, pressed), which makes the offer.
var screen: Callable = func() -> bool: return false


func tick(free: bool, button: String, pressed: bool) -> void:
	speak.call(free, button, pressed)


func ui_open() -> bool:
	return screen.call()
