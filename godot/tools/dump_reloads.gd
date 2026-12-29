extends SceneTree
## Writes when every contact and stroke of every reload happens, for audio/weapons/reload/make_reloads.py:
## godot --headless --path godot -s tools/dump_reloads.gd -- plans.json

const TRACKS := ["action", "lift", "handle", "pump", "cover", "swing", "eject", "draw"]


func _init() -> void:
	await process_frame
	var handling: GDScript = load("res://scripts/weapon_handling.gd")
	var made := {}
	for kind: String in handling.DEFS:
		for dry: bool in [true, false]:
			var plan: Dictionary = handling.plan(kind, dry)
			var row := {"seconds": plan["seconds"], "cues": plan["cues"]}
			for track: String in TRACKS:
				row[track] = plan[track]
			made["%s_%d" % [kind, int(dry)]] = row
	FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE).store_string(JSON.stringify(made))
	quit()
