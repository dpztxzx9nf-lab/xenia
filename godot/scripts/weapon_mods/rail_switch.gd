extends RefCounted
## The switch for the laser and the light on the player's own weapon. Both start switched on.
## weapon_mod_system.gd turns it; every laser or light that is built asks it on the way in, so
## changing weapons does not switch anything back on.

const GROUP := &"rail_devices"

static var on := true


## A beam or a lamp that has just been made.
static func join(device: Node3D) -> void:
	device.add_to_group(GROUP)
	device.visible = on


## Only what is on the player's own weapon, in their hands or in front of their eye.
static func throw(tree: SceneTree, player: Node, state: bool) -> void:
	on = state
	for device: Node3D in tree.get_nodes_in_group(GROUP):
		if player.is_ancestor_of(device) or _in_view(device):
			device.visible = on


static func _in_view(device: Node) -> bool:
	var camera := device.get_viewport().get_camera_3d()
	return camera != null and camera.is_ancestor_of(device)
