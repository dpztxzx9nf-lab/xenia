extends Node
## One system's voice in the shared prompt: the key to press at a crate, a door or a weapon, and
## short notes for what was just picked up. It draws nothing itself. hud/interact_prompt.gd shows
## what all of these say, in one place.

const Prompt := preload("res://scripts/hud/interact_prompt.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const INK := Prompt.INK
const GOLD := Prompt.GOLD

var key := ""
var words := ""
var detail := ""
var tint := GOLD
## The weapon it is about: its kind and its rarity. The prompt then says how it compares.
var gun: Array = []
var share := -1.0  # Of a key that has to be held, from 0 to 1. Below 0 there is no bar.
## A line without a key of its own, for prompts that name it in the sentence.
var text: String:
	get:
		return words if key == "" else ""
	set(line):
		_set_offer("", line, GOLD, "")


func _init() -> void:
	name = "LootHud"


func _enter_tree() -> void:
	if asking():
		Prompt.of(self).heed(self)


func _exit_tree() -> void:
	offer("", "")


## "" for the key puts the prompt away. `more` is the rarity stat line on a pickup card.
func offer(button: String, line: String, colour := GOLD, more := "") -> void:
	if button == "":
		_set_offer("", "", GOLD, "")
	else:
		_set_offer(button, line, colour, more)


## A weapon that lies here, and what the key does with it.
func offer_gun(button: String, line: String, colour: Color, more: String, kind: String, rarity: int) -> void:
	if gun.size() != 2 or gun[0] != kind or gun[1] != rarity or key == "":
		_set_offer("", "", GOLD, "")
		gun = [kind, rarity]
	_set_offer(button, line, colour, more, gun)


## Words without a key, such as why something cannot be done here.
func say(line: String, colour := GOLD, more := "") -> void:
	_set_offer("", line, colour, more)


## A hold-to-work bar under the prompt, from 0 to 1. Negative hides it.
func progress(part: float) -> void:
	if not asking() or part < 0.0:
		part = -1.0
	if part != share:
		share = part
		_speak()


func asking() -> bool:
	return words != ""


## Another voice already asks for this key, and a press can only do one of the two.
func key_is_wanted(button: String) -> bool:
	return is_inside_tree() and Prompt.of(self).wants(button, self)


func offered() -> String:
	return "[%s] %s" % [key, words] if key != "" else words


func offered_detail() -> String:
	return detail


func toast(line: String, colour: Color) -> void:
	if is_inside_tree():
		Prompt.of(self).note(self, line, colour)


## What this voice's notes say now, oldest first.
func toasts() -> PackedStringArray:
	return Prompt.of(self).notes_of(self) if is_inside_tree() else PackedStringArray()


## Most systems say the same thing in every frame, and that costs nothing.
func _set_offer(button: String, line: String, colour: Color, more: String, about: Array = []) -> void:
	if button == key and line == words and more == detail and colour == tint and share < 0.0:
		return
	gun = about
	key = button
	words = line
	detail = more
	tint = colour
	share = -1.0
	_speak()


func _speak() -> void:
	if is_inside_tree():
		Prompt.of(self).heed(self)


static func _plate(colour: Color) -> PanelContainer:
	return Prompt.plate(colour)


static func _label(into: Control, size: int, colour: Color) -> Label:
	return Prompt.label(into, size, colour)
