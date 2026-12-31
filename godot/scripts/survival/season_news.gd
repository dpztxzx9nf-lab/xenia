extends Node
## Says once which season it is, a little after somebody arrives, and again when the next one begins.

const News := preload("res://scripts/world_gen/world_news.gd")
const AFTER := 14.0
const LINES := {
	Climate.Season.SPRING: ["Spring is here", "The snow is melting. Plant potatoes, berries and greens"],
	Climate.Season.SUMMER: ["Summer is here", "The desert burns by day. Corn and tomatoes grow best now"],
	Climate.Season.AUTUMN: ["Autumn is here", "Nights are getting cold. Bring in the harvest before the frost"],
	Climate.Season.WINTER: ["Winter is here", "Snow in the valley. Stay near a fire or a roof"],
}

var _told := -1
var _wait := AFTER


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 2.0
	var now := Climate.season()
	if now == _told:
		return
	_told = now
	News.over(&"season", LINES[now][0], LINES[now][1])
