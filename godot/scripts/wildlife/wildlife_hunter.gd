extends "res://scripts/wildlife/wildlife_wolf.gd"
## The hunters that are no wolves. Coyotes trot about in twos and threes, take rabbits and whatever
## others left, and only follow people. A fox is gone before you are close. A cougar is alone, makes no
## sound, and comes from behind.

const KINDS := {
	"coyote": {"name": "Coyote", "health": 1.7, "sight": 34.0, "ring": 17.0, "charge": 11.2, "chase": 15.6, "bite": 7.0, "zombie_bite": 0.4, "hunts": &"small", "scraps": true, "timid": 11.0, "bold": false, "call": "yip", "voice": 1.35, "scrap": 7, "hide": "Coyote Pelt", "pelt": "coyote_pelt"},
	"fox": {"name": "Red Fox", "health": 0.8, "sight": 0.0, "ring": 12.0, "charge": 11.0, "bite": 3.0, "zombie_bite": 0.0, "hunts": &"small", "scraps": true, "timid": 22.0, "bold": false, "call": "yelp", "voice": 1.7, "scrap": 6, "hide": "Fox Pelt", "pelt": "fox_pelt"},
	"cougar": {"name": "Cougar", "health": 3.8, "sight": 40.0, "ring": 13.0, "charge": 13.4, "bite": 27.0, "zombie_bite": 1.4, "hunts": &"large", "scraps": false, "timid": 0.0, "bold": true, "call": "scream", "voice": 1.0, "scrap": 20, "hide": "Cougar Pelt", "pelt": "cougar_pelt"},
}


func _nature_of(kind: String) -> Dictionary:
	return KINDS[kind]


func _ready() -> void:
	super()
	agile = 6.5 if coat == "cougar" else 7.0
	_acceleration = 16.0
