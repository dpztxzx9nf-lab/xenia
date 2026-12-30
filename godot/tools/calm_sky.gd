## Clear, dry weather that stays, for the tools that measure frame rate. The dev_weather setting
## only counts with Dev Mode on, and storms and showers follow the shared clock, so without this a
## run in the rain is compared with one in the sun.


static func hold(tree: SceneTree) -> void:
	for n in tree.root.find_children("*", "", true, false):
		if n is StormHazardManager:
			n.process_mode = Node.PROCESS_MODE_DISABLED
	for n in tree.root.find_children("*", "", true, false):
		if n is WorldAtmosphere:
			n.climate.set_hazard_weather(0.0, 0.0, 0.0, 0.0, StormHazardManager.FOG_CLEAR_END)
			n.climate.force_state(WorldWeather.State.CLEAR, 0.0)
			n.climate.wetness = 0.0
			n.weather.shower_mode = RegionalWeather.Shower.OFF
			n.snap()
