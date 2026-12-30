extends Control
## The path a gun's aim takes through a burst when nobody pulls against it, drawn as it would lie on a
## wall: one dot for each shot, the first at the bottom.

const GunFeel := preload("res://scripts/gun_feel.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const SHOTS := 30
const TALL := 150.0

var kind := ""


func _init() -> void:
	custom_minimum_size.y = TALL
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var gun := Weapons.spec(kind)
	if not gun.has("recoil"):
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.22))
	var path := GunFeel.trace(kind, mini(SHOTS, int(gun["mag"])), float(gun["recoil"]), float(gun["recover"]), WeaponHandling.feel(kind), Weapons.cycle_time(kind))
	# Always whole, and always to the same measure to the sides as up.
	var most := 0.05
	for at in path:
		most = maxf(most, maxf(at.y, absf(at.x) * 2.0))
	var measure := (size.y - 24.0) / most
	var foot := Vector2(size.x * 0.5, size.y - 10.0)
	draw_line(Vector2(foot.x, 6.0), foot, Color(1, 1, 1, 0.12), 1.0)
	var before := foot
	for i in path.size():
		var spot := foot + Vector2(path[i].x, -path[i].y) * measure
		draw_line(before, spot, Color(1, 1, 1, 0.22), 1.0, true)
		before = spot
	for i in path.size():
		var spot := foot + Vector2(path[i].x, -path[i].y) * measure
		draw_circle(spot, 3.0, Glass.GOLD if i == 0 else Color(Glass.INK, 1.0 - 0.6 * float(i) / path.size()), true, -1.0, true)
