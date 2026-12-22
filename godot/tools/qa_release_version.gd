extends Node

func _ready() -> void:
	var lobby := preload("res://scenes/lobby.tscn").instantiate()
	add_child(lobby)
	await get_tree().process_frame
	var label := lobby.find_child("BuildVersion", true, false) as Label
	var expected := OS.get_environment("XENIA_EXPECTED_VERSION")
	var passed := label != null and label.text == ("VERSION " + expected if not expected.is_empty() else "DEVELOPMENT")
	if passed:
		print("PASS RELEASE VERSION: ", label.text)
	else:
		push_error("Lobby version mismatch")
	get_tree().quit(int(not passed))
