extends "res://scripts/screen_edge.gd"
## The edge of the screen when this player is hit: red, or blue while armor or a shield takes it
## all, and strongest on the side the hit came from. Ahead is the top and behind is the bottom.

const Prefs := preload("res://scripts/hud_preferences.gd")
const TIME := 0.6
const HOLD := 0.12  # Seconds at full strength before it fades.
const RED := Color(0.72, 0.02, 0.05)
const BLUE := Color(0.10, 0.52, 0.92)
const LEAST := 0.55
const MOST := 0.92
const HARD := 25.0  # A hit of this much, or more, shows the most.
const QUIET := 0.45  # What is left of it with reduced flashes.

var _player: CharacterBody3D
var _hud: Control  # combat_hud.gd, which knows where things lie from here.
var _age := TIME
var _peak := 0.0
var _color := RED
var _from := Vector3.INF  # Kept apart from the open world's moving origin.


func _init(player: CharacterBody3D, hud: Control) -> void:
	super()
	_player = player
	_hud = hud
	player.hurt.connect(_on_hurt)
	player.hurt_from.connect(_on_hurt_from)


func _on_hurt(amount: float, stopped: bool) -> void:
	# A nick right after a heavy blow does not cut it short.
	var fresh := lerpf(LEAST, MOST, clampf(amount / HARD, 0.0, 1.0)) * (0.7 if stopped else 1.0)
	_peak = maxf(fresh, _peak * _fade(_age))
	_age = 0.0
	_color = BLUE if stopped else RED
	_from = Vector3.INF
	set_process(true)


func _on_hurt_from(at: Vector3, _amount: float) -> void:
	_from = at - _player.world_shift


static func _fade(age: float) -> float:
	return 1.0 - smoothstep(HOLD, TIME, age)


func _process(delta: float) -> void:
	_warm -= 1
	_age += delta
	var how := 0.0 if _age >= TIME or _player.dying else _peak * _fade(_age) * (QUIET if Prefs.reduced_flashes() else 1.0)
	var toward := Vector2.ZERO
	if how > 0.0 and _from != Vector3.INF:
		toward = Vector2.UP.rotated(_hud.bearing_to(_from + _player.world_shift))
	show_edge(_color, how, toward)
	if how <= 0.0 and _warm <= 0:
		_rect.visible = false
		set_process(false)
