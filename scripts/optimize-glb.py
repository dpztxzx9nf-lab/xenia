#!/usr/bin/env python3
"""Shrink GLB models with gltfpack, and prove that Godot still imports the same thing.

  GODOT=/path/to/godot python3 scripts/optimize-glb.py model.glb              # only report
  GODOT=/path/to/godot python3 scripts/optimize-glb.py --write godot/assets/new/*.glb

Run it on a new model before committing it. Each model is packed, then the original and the packed
one are imported side by side in a temporary project, with the model's own import settings. Nodes,
meshes, materials, skins, animations and collision must match. A model that differs, or that would
not get smaller, is left alone.

"game" in the report is what Godot makes of the model, which is what players download. The GLB
itself is never shipped, so a smaller file mostly saves repository size and import time.

The flags are for Godot 4.8, which has no reader for mesh quantization or meshopt compression:
  -noq            plain floats, so no KHR_mesh_quantization (and never -c, which needs a decoder)
  -kn -km -ke     keep node names, material names and extras (scripts and "-col" suffixes use them)
  -kv             keep vertex colours and extra UVs that no material mentions
  -ac -af 0       keep still tracks, and keep the authored keys instead of resampling them
  -at -ar -as     the finest steps for the keys

gltfpack is part of meshoptimizer (MIT, https://github.com/zeux/meshoptimizer). It is downloaded
once, checked against the hash below and kept outside the repository. GLTFPACK=/path uses another.
"""
import argparse
import hashlib
import io
import json
import os
import platform
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import urllib.request
import zipfile
from pathlib import Path

GODOT = os.environ.get("GODOT", "godot")
VERSION = "v1.3"
BUILDS = {
    "Linux": ("gltfpack-ubuntu.zip", "0666d9dc40d60fe5b9a45f3fc24f8e6ca87112974bd5de9ca57152aa13d06017"),
    "Darwin": ("gltfpack-macos.zip", "1002fe6a437aa005eca541502c27b8d2b184f91f4ad0c6d282e3614a1e35e75a"),
    "Windows": ("gltfpack-windows.zip", "f6e9c09d66af23da3da71b86f0652d2413e81c734e0aecd1cd3d0e6e6e8645c0"),
}
FLAGS = ["-noq", "-kn", "-km", "-ke", "-kv", "-ac", "-af", "0", "-at", "24", "-ar", "16", "-as", "24"]
# What this Godot can read among the things gltfpack may write.
READABLE = {"KHR_texture_transform", "KHR_materials_unlit", "KHR_materials_emissive_strength", "KHR_lights_punctual"}

COMPARE = r'''extends Node
## Written by scripts/optimize-glb.py into its temporary project only.

const NEAR := 0.0005
var _bad: Array[String] = []


func _ready() -> void:
	for file in DirAccess.get_files_at("res://before"):
		if file.get_extension() != "glb":
			continue
		_bad = []
		var a := _open("res://before/" + file)
		var b := _open("res://after/" + file)
		if a and b:
			_compare(a, b)
		for scene: Node in [a, b]:
			if scene:
				scene.free()
		print("GLB-RESULT ", JSON.stringify({"file": file, "bad": _bad.slice(0, 12)}))
	get_tree().quit()


func _open(path: String) -> Node:
	var scene := load(path) as PackedScene
	if scene == null:
		_bad.append("cannot load " + path)
		return null
	return scene.instantiate()


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_bad.append(what)


func _tree(root: Node) -> Dictionary:
	var found := {}
	var open: Array[Node] = [root]
	while not open.is_empty():
		var node: Node = open.pop_back()
		found["." if node == root else String(root.get_path_to(node))] = node
		open.append_array(node.get_children())
	return found


func _compare(a: Node, b: Node) -> void:
	var left := _tree(a)
	var right := _tree(b)
	for path: String in right:
		_expect(left.has(path), "new node " + path)
	for path: String in left:
		if not right.has(path):
			_bad.append("lost node " + path)
			continue
		var one: Node = left[path]
		var two: Node = right[path]
		_expect(one.get_class() == two.get_class(), "%s is a %s, was a %s" % [path, two.get_class(), one.get_class()])
		if one.get_class() != two.get_class():
			continue
		_expect(str(_metas(one)) == str(_metas(two)), path + ": extras")
		if one is Node3D:
			_expect(_same_place(one.transform, two.transform), path + ": place")
		if one is MeshInstance3D:
			_expect(one.skeleton == two.skeleton, path + ": skeleton")
			_same_mesh(path, one, two)
		if one is Skeleton3D:
			_same_bones(path, one, two)
		if one is CollisionShape3D:
			_same_shape(path, one.shape, two.shape)
		if one is AnimationPlayer:
			_same_animations(path, one, two, a, b)


func _metas(node: Object) -> Dictionary:
	var found := {}
	for key in node.get_meta_list():
		found[key] = node.get_meta(key)
	return found


func _same_place(a: Transform3D, b: Transform3D) -> bool:
	for gap: Vector3 in [a.basis.x - b.basis.x, a.basis.y - b.basis.y, a.basis.z - b.basis.z, a.origin - b.origin]:
		if gap.length() > NEAR:
			return false
	return true


func _same_bones(path: String, a: Skeleton3D, b: Skeleton3D) -> void:
	_expect(a.get_bone_count() == b.get_bone_count(), path + ": bone count")
	for i in a.get_bone_count():
		var bone := a.get_bone_name(i)
		var other := b.find_bone(bone)
		if other < 0:
			_bad.append("%s: lost bone %s" % [path, bone])
			continue
		var above := a.get_bone_parent(i)
		var other_above := b.get_bone_parent(other)
		_expect((a.get_bone_name(above) if above >= 0 else "") == (b.get_bone_name(other_above) if other_above >= 0 else ""), "%s: parent of %s" % [path, bone])
		_expect(_same_place(a.get_bone_rest(i), b.get_bone_rest(other)), "%s: rest of %s" % [path, bone])


func _same_shape(path: String, a: Shape3D, b: Shape3D) -> void:
	if a == null or b == null or a.get_class() != b.get_class():
		_expect(a == b, path + ": shape")
		return
	var one := a.get_debug_mesh().get_aabb()
	var two := b.get_debug_mesh().get_aabb()
	_expect(one.position.distance_to(two.position) < NEAR and one.size.distance_to(two.size) < NEAR, path + ": shape size")
	if a is ConcavePolygonShape3D:
		_expect(a.get_faces().size() == b.get_faces().size(), path + ": shape faces")


func _bind_name(skin: Skin, bind: int, bones: Skeleton3D) -> String:
	var called := String(skin.get_bind_name(bind))
	return called if called != "" else bones.get_bone_name(skin.get_bind_bone(bind))


func _same_mesh(path: String, a: MeshInstance3D, b: MeshInstance3D) -> void:
	var one := a.mesh as ArrayMesh
	var two := b.mesh as ArrayMesh
	if one == null or two == null:
		_expect(one == two, path + ": mesh")
		return
	_expect((a.skin == null) == (b.skin == null), path + ": skin")
	if a.skin and b.skin:
		_same_skin(path, a, b)
	_expect(one.get_blend_shape_count() == two.get_blend_shape_count(), path + ": blend shapes")
	for i in mini(one.get_blend_shape_count(), two.get_blend_shape_count()):
		_expect(one.get_blend_shape_name(i) == two.get_blend_shape_name(i), path + ": blend shape names")
	if one.get_surface_count() != two.get_surface_count():
		_bad.append("%s: %d surfaces, was %d" % [path, two.get_surface_count(), one.get_surface_count()])
		return
	for i in one.get_surface_count():
		var at := "%s surface %d" % [path, i]
		_same_material(at, one.surface_get_material(i), two.surface_get_material(i))
		if one.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES or two.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
			_bad.append(at + ": only plain triangles can be compared")
			continue
		# Blend shapes move the same corners, so each corner is compared in all of them at once.
		_same_surface(at, [one.surface_get_arrays(i)] + one.surface_get_blend_shape_arrays(i),
			[two.surface_get_arrays(i)] + two.surface_get_blend_shape_arrays(i), _names(a), _names(b))


func _names(mesh: MeshInstance3D) -> Array:
	var found := []
	var bones := mesh.get_node_or_null(mesh.skeleton) as Skeleton3D
	if mesh.skin and bones:
		for i in mesh.skin.get_bind_count():
			found.append(_bind_name(mesh.skin, i, bones))
	return found


func _same_skin(path: String, a: MeshInstance3D, b: MeshInstance3D) -> void:
	var one := _names(a)
	var two := _names(b)
	_expect(one.size() == two.size(), path + ": skin binds")
	for i in one.size():
		var other := two.find(one[i])
		_expect(other >= 0 and _same_place(a.skin.get_bind_pose(i), b.skin.get_bind_pose(other)), "%s: bind of %s" % [path, one[i]])


## The order of vertices and triangles may change, doubles may go, and a triangle may start at
## another corner. Every triangle must have its own twin in the other mesh, facing the same way,
## with the same place, normal, UVs, colour and weights at each corner. The first of the arrays is
## the surface, the others are its blend shapes.
func _same_surface(at: String, a: Array, b: Array, bones_a: Array, bones_b: Array) -> void:
	if a.size() != b.size():
		return  # Already reported as different blend shapes.
	for layer in a.size():
		for kind in Mesh.ARRAY_MAX:
			if kind != Mesh.ARRAY_INDEX and (a[layer][kind] == null) != (b[layer][kind] == null):
				_bad.append("%s: vertex data %d" % [at, kind])
				return
	var one := _order(a[0])
	var two := _order(b[0])
	if one.size() != two.size():
		_bad.append("%s: %d triangles, was %d" % [at, two.size() / 3, one.size() / 3])
		return
	var cell := NEAR * 4.0
	var spots: PackedVector3Array = b[0][Mesh.ARRAY_VERTEX]
	var free: Dictionary[Vector3i, PackedInt32Array] = {}  # Triangles without a twin yet, by their middle.
	for k in range(0, two.size(), 3):
		var key := Vector3i((_middle(spots, two, k) / cell).floor())
		if not free.has(key):
			free[key] = PackedInt32Array()
		free[key].append(k)
	var mine: PackedVector3Array = a[0][Mesh.ARRAY_VERTEX]
	var strays := 0
	for i in range(0, one.size(), 3):
		strays += int(not _take_twin(a, one, i, b, two, free, _middle(mine, one, i), cell, bones_a, bones_b))
	_expect(strays == 0, "%s: %d triangles without a twin facing the same way" % [at, strays])


func _middle(spots: PackedVector3Array, order: PackedInt32Array, i: int) -> Vector3:
	return (spots[order[i]] + spots[order[i + 1]] + spots[order[i + 2]]) / 3.0


func _order(a: Array) -> PackedInt32Array:
	if a[Mesh.ARRAY_INDEX] != null and not a[Mesh.ARRAY_INDEX].is_empty():
		return a[Mesh.ARRAY_INDEX]
	return PackedInt32Array(range(a[Mesh.ARRAY_VERTEX].size()))


## Finds the twin of one triangle and takes it out of `free`, so that no other can have it too.
## Some triangles are smaller than NEAR, so it takes the closest one that fits, not the first.
func _take_twin(a: Array, one: PackedInt32Array, i: int, b: Array, two: PackedInt32Array, free: Dictionary[Vector3i, PackedInt32Array], middle: Vector3, cell: float, bones_a: Array, bones_b: Array) -> bool:
	var low := Vector3i(((middle - Vector3.ONE * NEAR) / cell).floor())
	var high := Vector3i(((middle + Vector3.ONE * NEAR) / cell).floor())
	var mine: PackedVector3Array = a[0][Mesh.ARRAY_VERTEX]
	var spots: PackedVector3Array = b[0][Mesh.ARRAY_VERTEX]
	var best := INF
	var best_key := Vector3i.ZERO
	var best_at := -1
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			for z in range(low.z, high.z + 1):
				var key := Vector3i(x, y, z)
				if not free.has(key):
					continue
				var near := free[key]
				for n in near.size():
					for turn in 3:
						var gap := 0.0
						for corner in 3:
							gap += mine[one[i + corner]].distance_to(spots[two[near[n] + (corner + turn) % 3]])
						if gap >= best or gap > NEAR * 3.0:
							continue
						var met := true
						for corner in 3:
							met = met and _twins(a, one[i + corner], b, two[near[n] + (corner + turn) % 3], bones_a, bones_b)
						if met:
							best = gap
							best_key = key
							best_at = n
	if best_at < 0:
		return false
	var left := free[best_key]
	left.remove_at(best_at)
	free[best_key] = left
	return true


func _twins(a: Array, i: int, b: Array, k: int, bones_a: Array, bones_b: Array) -> bool:
	for layer in a.size():
		if not _same_corner(a[layer], i, b[layer], k, bones_a, bones_b):
			return false
	return true


func _same_corner(a: Array, i: int, b: Array, k: int, bones_a: Array, bones_b: Array) -> bool:
	if a[Mesh.ARRAY_VERTEX][i].distance_to(b[Mesh.ARRAY_VERTEX][k]) > NEAR:
		return false
	if a[Mesh.ARRAY_NORMAL] != null and a[Mesh.ARRAY_NORMAL][i].distance_to(b[Mesh.ARRAY_NORMAL][k]) > 0.02:
		return false
	for kind: int in [Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		if a[kind] != null and a[kind][i].distance_to(b[kind][k]) > 0.001:
			return false
	if a[Mesh.ARRAY_COLOR] != null:
		var gap: Color = a[Mesh.ARRAY_COLOR][i] - b[Mesh.ARRAY_COLOR][k]
		if maxf(maxf(absf(gap.r), absf(gap.g)), maxf(absf(gap.b), absf(gap.a))) > 0.01:
			return false
	for kind in range(Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM3 + 1):
		if a[kind] != null:
			var wide: int = a[kind].size() / a[Mesh.ARRAY_VERTEX].size()
			for j in wide:
				if absf(a[kind][i * wide + j] - b[kind][k * wide + j]) > 0.001:
					return false
	if a[Mesh.ARRAY_BONES] != null:
		var one := _weights(a, i, bones_a)
		var two := _weights(b, k, bones_b)
		for bone: Variant in one.merged(two):
			if absf(one.get(bone, 0.0) - two.get(bone, 0.0)) > 0.01:
				return false
	return true


func _weights(a: Array, i: int, bones: Array) -> Dictionary:
	var found := {}
	var wide: int = a[Mesh.ARRAY_BONES].size() / a[Mesh.ARRAY_VERTEX].size()
	for j in range(i * wide, (i + 1) * wide):
		var weight: float = a[Mesh.ARRAY_WEIGHTS][j]
		if weight > 0.0:
			var bone: int = a[Mesh.ARRAY_BONES][j]
			var called: Variant = bones[bone] if bone < bones.size() else bone
			found[called] = found.get(called, 0.0) + weight
	return found


func _same_material(at: String, a: Material, b: Material) -> void:
	if a == null or b == null:
		_expect(a == b, at + ": material")
		return
	for row in a.get_property_list():
		if not row["usage"] & PROPERTY_USAGE_STORAGE or row["name"] == "resource_path":
			continue
		var one: Variant = a.get(row["name"])
		var two: Variant = b.get(row["name"])
		if one is Texture2D and two is Texture2D:
			_expect(one.get_image().get_data() == two.get_image().get_data(), "%s: %s" % [at, row["name"]])
		elif one is float or one is Color or one is Vector3:
			_expect(is_equal_approx(one, two) if one is float else one.is_equal_approx(two), "%s: %s" % [at, row["name"]])
		else:
			_expect(one == two, "%s: %s" % [at, row["name"]])


func _same_animations(path: String, a: AnimationPlayer, b: AnimationPlayer, root_a: Node, root_b: Node) -> void:
	_expect(a.get_animation_list() == b.get_animation_list(), path + ": animation names")
	for called in a.get_animation_list():
		if not b.has_animation(called):
			continue
		var one := a.get_animation(called)
		var two := b.get_animation(called)
		var at := "%s %s" % [path, called]
		_expect(absf(one.length - two.length) < 0.001, "%s: %.3f s, was %.3f s" % [at, two.length, one.length])
		_expect(one.loop_mode == two.loop_mode, at + ": loop")
		var tracks := {}
		for clip: Animation in [one, two]:
			for i in clip.get_track_count():
				tracks[[clip.track_get_path(i), clip.track_get_type(i)]] = true
		for track: Array in tracks:
			var i := one.find_track(track[0], track[1])
			var k := two.find_track(track[0], track[1])
			var off := 0.0
			for step in ceili(one.length * 60.0) + 1:
				var time := minf(step / 60.0, one.length)
				off = maxf(off, _gap(_value(one, i, time, track, root_a), _value(two, k, time, track, root_b)))
			_expect(off < 0.002, "%s: %s is off by %.4f" % [at, track[0], off])


## A track that is not there leaves the bone or node at rest.
func _value(clip: Animation, i: int, time: float, track: Array, root: Node) -> Variant:
	if i >= 0:
		match track[1]:
			Animation.TYPE_POSITION_3D: return clip.position_track_interpolate(i, time)
			Animation.TYPE_ROTATION_3D: return clip.rotation_track_interpolate(i, time)
			Animation.TYPE_SCALE_3D: return clip.scale_track_interpolate(i, time)
			Animation.TYPE_BLEND_SHAPE: return clip.blend_shape_track_interpolate(i, time)
		return clip.value_track_interpolate(i, time) if track[1] == Animation.TYPE_VALUE else null
	var node := root.get_node_or_null(NodePath(track[0].get_concatenated_names()))
	var rest := Transform3D.IDENTITY
	if node is Skeleton3D and track[0].get_subname_count() > 0:
		rest = node.get_bone_rest(node.find_bone(track[0].get_subname(0)))
	elif node is Node3D:
		rest = node.transform
	match track[1]:
		Animation.TYPE_POSITION_3D: return rest.origin
		Animation.TYPE_ROTATION_3D: return rest.basis.get_rotation_quaternion()
		Animation.TYPE_SCALE_3D: return rest.basis.get_scale()
		Animation.TYPE_BLEND_SHAPE: return 0.0
	return null


func _gap(a: Variant, b: Variant) -> float:
	if a is Vector3 and b is Vector3:
		return a.distance_to(b)
	if a is Quaternion and b is Quaternion:
		return minf((a - b).length(), (a + b).length())
	if a is float and b is float:
		return absf(a - b)
	return 0.0 if a == b else INF
'''


def gltfpack():
    """The path of gltfpack, downloaded and checked on first use."""
    own = os.environ.get("GLTFPACK")
    if own:
        return own
    name, digest = BUILDS[platform.system()]
    cache = Path(os.environ.get("LOCALAPPDATA") or os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache")
    program = cache / f"gltfpack-{VERSION}" / ("gltfpack.exe" if os.name == "nt" else "gltfpack")
    if not program.exists():
        url = f"https://github.com/zeux/meshoptimizer/releases/download/{VERSION}/{name}"
        with urllib.request.urlopen(url, timeout=60) as reply:
            data = reply.read()
        if hashlib.sha256(data).hexdigest() != digest:
            raise SystemExit(f"{name} does not have the expected hash.")
        program.parent.mkdir(parents=True, exist_ok=True)
        part = program.with_suffix(".part")
        part.write_bytes(zipfile.ZipFile(io.BytesIO(data)).read(program.name))
        part.chmod(0o755)
        part.replace(program)
    return str(program)


def header(path):
    """The JSON part of a GLB."""
    data = path.read_bytes()
    if data[:4] != b"glTF" or data[16:20] != b"JSON":
        raise SystemExit(f"{path} is not a GLB file.")
    return json.loads(data[20:20 + struct.unpack("<I", data[12:16])[0]])


def outside_files(gltf):
    """The files a GLB needs besides itself."""
    uris = [part["uri"] for kind in ("buffers", "images") for part in gltf.get(kind, []) if "uri" in part]
    return [uri for uri in uris if not uri.startswith("data:")]


def settings(model):
    """The model's own import settings, without the paths and id that belong to the real file."""
    source = Path(f"{model}.import")
    text = source.read_text(encoding="utf-8") if source.exists() else ""
    params = re.search(r"^\[params\].*", text, re.S | re.M)
    return '[remap]\n\nimporter="scene"\ntype="PackedScene"\n\n' + (params.group(0) if params else "[params]\n")


def godot(project, home, *args):
    env = dict(os.environ, HOME=str(home), XDG_DATA_HOME=str(home), XDG_CONFIG_HOME=str(home),
               XDG_CACHE_HOME=str(home), APPDATA=str(home), LOCALAPPDATA=str(home))
    done = subprocess.run([GODOT, "--headless", "--path", str(project), *args], env=env, timeout=900,
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
    if done.returncode:
        raise SystemExit(f"Godot failed (exit {done.returncode}):\n{done.stdout[-3000:]}")
    return done.stdout


def imported_size(folder, stem):
    """Bytes Godot made for one model and the textures it took out of it."""
    made = set()
    for note in folder.glob(f"{stem}*.import"):
        made.update(re.findall(r'"res://(\.godot/imported/[^"]+)"', note.read_text(encoding="utf-8")))
    return sum((folder.parent / path).stat().st_size for path in made if (folder.parent / path).exists())


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("models", nargs="+", type=Path)
    parser.add_argument("--write", action="store_true", help="replace the models that passed")
    args = parser.parse_args()
    for model in args.models:
        outside = outside_files(header(model))
        if outside:
            raise SystemExit(f"{model.name} needs other files ({', '.join(outside)}). Export it again as one "
                             "self-contained GLB with its textures inside. Nothing was changed.")
    program = gltfpack()
    failed = False
    with tempfile.TemporaryDirectory() as tmp:
        project, home = Path(tmp) / "project", Path(tmp) / "home"
        before, after = project / "before", project / "after"
        for folder in (before, after, home):
            folder.mkdir(parents=True)
        (project / "project.godot").write_text('config_version=5\n\n[rendering]\n\nrenderer/rendering_method="gl_compatibility"\n')
        (project / "compare.gd").write_text(COMPARE, encoding="utf-8")
        (project / "compare.tscn").write_text(
            '[gd_scene load_steps=2 format=3]\n\n[ext_resource type="Script" path="res://compare.gd" id="1"]\n\n'
            '[node name="Compare" type="Node"]\nscript = ExtResource("1")\n')
        copies = {}
        for i, model in enumerate(args.models):
            # Numbered, so that models with the same name in different folders do not meet.
            name = f"m{i:03}x.glb"
            source = header(model)
            shutil.copyfile(model, before / name)
            subprocess.run([program, "-i", str(before / name), "-o", str(after / name), *FLAGS], check=True)
            odd = set(header(after / name).get("extensionsUsed", [])) - READABLE
            gone = set(source.get("extensionsUsed", [])) - set(header(after / name).get("extensionsUsed", []))
            copies[name] = (model, odd, gone)
            for folder in (before, after):
                (folder / f"{name}.import").write_text(settings(model), encoding="utf-8")
        godot(project, home, "--import")
        out = godot(project, home, "res://compare.tscn")
        if "SCRIPT ERROR" in out:
            raise SystemExit("The comparison itself failed:\n" + "\n".join(re.findall(r"SCRIPT ERROR.*\n.*", out)[:10]))
        results = {row["file"]: row["bad"] for row in map(json.loads, re.findall(r"^GLB-RESULT (.*)$", out, re.M))}
        for name, (model, odd, gone) in copies.items():
            old, new = (before / name).stat().st_size, (after / name).stat().st_size
            game_old, game_new = (imported_size(folder, name[:-4]) for folder in (before, after))
            bad = [f"uses {what}" for what in sorted(odd)] + results.get(name, ["was not compared"])
            verdict = "DIFFERENT" if bad else "same in Godot" if new < old else "already small"
            print(f"{model.name}: {old:,} -> {new:,} bytes ({100 * (new - old) / old:+.1f}%), "
                  f"game {game_old:,} -> {game_new:,}, {verdict}")
            if gone and not bad:
                print(f"  drops {', '.join(sorted(gone))}, which made no difference in Godot")
            for line in bad:
                print("  " + line)
            failed = failed or bool(bad)
            if args.write and not bad and new < old:
                shutil.copyfile(after / name, model)
                print("  written")
    sys.exit(int(failed))


if __name__ == "__main__":
    main()
