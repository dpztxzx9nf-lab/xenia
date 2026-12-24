#!/usr/bin/env python3
"""Tailor protective gear to the sculpted zombie bodies.

Every piece is lofted around a real body: rays from inside the body find its surface, the
gear is laid over that surface, and it takes the skin weights of the cloth underneath. So
it bends with the body and never needs a rig of its own. Everything here, shapes and
paint, is made from scratch for this game.

  godot --headless --path godot -s res://tools/export_zombie_bodies.gd -- /tmp/bodies
  python3 godot/tools/make_zombie_gear.py /tmp/bodies /tmp/gear [police fire ...]
  godot --headless --path godot -s res://tools/bake_zombies.gd -- gear /tmp/gear

Needs numpy, scipy and pillow. Units are meters: +X is the wearer's left, +Y up, +Z ahead.
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage
from scipy.spatial import cKDTree

SIZE = 1024
SEAM = -np.pi / 2  # Where the wrap round the torso starts: the right side, away from any lettering.
SHELL_V = 0.60  # The torso takes this much of the texture, from the top.
SLEEVE_V = (0.60, 0.78)
SPARE_V = 0.78  # Pouches, belts and helmets use the rest. See SPARE.
SPARE = {"cloth": (0.0, 0.25), "plastic": (0.25, 0.5), "strap": (0.5, 0.75), "metal": (0.75, 1.0)}


# Bodies

class Body:
    def __init__(self, path):
        data = json.loads(Path(path).read_text())
        self.points = np.array(data["p"]).reshape(-1, 3)
        count = len(self.points)
        self.bones = np.array(data["b"], int).reshape(count, -1)
        self.weights = np.array(data["w"]).reshape(count, -1)
        self.tris = np.array(data["i"], int).reshape(-1, 3)
        self.names = data["binds"]
        self.skeleton = data["bones"]
        self.at = {b["name"]: np.array(b["bind"][9:]) for b in data["bones"]}
        self.main = self.bones[np.arange(count), self.weights.argmax(1)]
        self._soft = {}

    def of(self, *names):
        """Vertices moved mostly by these bones."""
        return np.isin(self.main, [i for i, n in enumerate(self.names) if n in names])

    def faces(self, keep):
        return self.points[self.tris[keep[self.tris].all(1)]]

    def weigh(self, points, keep, near=14):
        """Skin weights for new points, blended from the nearest kept vertices."""
        ids = np.flatnonzero(keep)
        gap, close = cKDTree(self.points[ids]).query(points, k=near)
        pull = 1.0 / (gap ** 2 + 0.0004)
        full = np.zeros((len(points), len(self.names)))
        for n in range(near):
            v = ids[close[:, n]]
            for k in range(self.bones.shape[1]):
                np.add.at(full, (np.arange(len(points)), self.bones[v, k]), self.weights[v, k] * pull[:, n])
        return four_best(full)


def four_best(full):
    order = np.argsort(-full, 1)[:, :4]
    share = np.take_along_axis(full, order, 1)
    return order, share / share.sum(1, keepdims=True)


def reach(origins, ways, faces):
    """How far each ray goes before it leaves the body for the last time, or nan."""
    a, e1, e2 = faces[:, 0], faces[:, 1] - faces[:, 0], faces[:, 2] - faces[:, 0]
    far = np.full(len(origins), np.nan)
    for i in range(len(origins)):
        p = np.cross(ways[i], e2)
        det = (e1 * p).sum(1)
        with np.errstate(all="ignore"):
            s = origins[i] - a
            u = (s * p).sum(1) / det
            q = np.cross(s, e1)
            v = (q @ ways[i]) / det
            t = (e2 * q).sum(1) / det
            across = u + v
        hit = (np.abs(det) > 1e-12) & (u >= -1e-6) & (v >= -1e-6) & (across <= 1 + 1e-6) & (t > 0)
        if hit.any():
            far[i] = t[hit].max()
    return far


def fill(field, wrap):
    """Close gaps from the nearest known values."""
    lost = np.isnan(field)
    if lost.any():
        wide = np.concatenate([field] * 3, 1) if wrap else field
        near = ndimage.distance_transform_edt(np.isnan(wide), return_distances=False, return_indices=True)
        wide = wide[tuple(near)]
        field = wide[:, field.shape[1]:2 * field.shape[1]] if wrap else wide
    return field


def soften(field, down, across, wrap=True):
    return ndimage.gaussian_filter(field, (down, across), mode=("nearest", "wrap" if wrap else "nearest"))


# Pieces of mesh

class Piece:
    """A part under construction: points, texture places and triangles."""

    def __init__(self, points, uv, tris, skin, out=None):
        self.p, self.uv, self.t = np.asarray(points, float), np.asarray(uv, float), np.asarray(tris, int)
        self.skin = skin  # (bones, weights)
        self.n = self._normals(out)

    def _normals(self, out):
        a, b, c = (self.p[self.t[:, k]] for k in range(3))
        face = np.cross(b - a, c - a)
        n = np.zeros_like(self.p)
        for k in range(3):
            np.add.at(n, self.t[:, k], face)
        # Points that share a place share a normal, across texture seams too.
        _, same = np.unique(np.round(self.p, 5), axis=0, return_inverse=True)
        same = same.reshape(-1)
        whole = np.zeros((same.max() + 1, 3))
        np.add.at(whole, same, n)
        n = whole[same]
        n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
        if out is not None and (n * out).sum() < 0:
            n = -n
            self.t = self.t[:, ::-1]
        # The engine draws clockwise faces.
        self.t = self.t[:, ::-1]
        return n


def join(pieces):
    p, n, uv, b, w, t = [], [], [], [], [], []
    start = 0
    for piece in pieces:
        p.append(piece.p); n.append(piece.n); uv.append(piece.uv); b.append(piece.skin[0]); w.append(piece.skin[1])
        t.append(piece.t + start)
        start += len(piece.p)
    return {"p": np.concatenate(p), "n": np.concatenate(n), "uv": np.concatenate(uv), "b": np.concatenate(b),
            "w": np.concatenate(w), "i": np.concatenate(t)}


def clip(tris, inside):
    """Cut triangles along the line where `inside` is zero. Returns mixing rows and triangles."""
    rows, made, out = {}, [], []

    def spot(i, j=None):
        if j is None:
            key, mix = (i,), (i, i, 0.0)
        else:
            i, j = min(i, j), max(i, j)
            key, mix = (i, j), (i, j, inside[i] / (inside[i] - inside[j]))
        if key not in rows:
            rows[key] = len(made)
            made.append(mix)
        return rows[key]

    for tri in tris:
        ring = []
        for k in range(3):
            i, j = tri[k], tri[(k + 1) % 3]
            if inside[i] >= 0:
                ring.append(spot(i))
            if (inside[i] >= 0) != (inside[j] >= 0):
                ring.append(spot(i, j))
        for k in range(1, len(ring) - 1):
            if len({ring[0], ring[k], ring[k + 1]}) == 3:
                out.append([ring[0], ring[k], ring[k + 1]])
    mix = np.array(made)
    return mix[:, 0].astype(int), mix[:, 1].astype(int), mix[:, 2], np.array(out, int)


def grid(rows, columns):
    r, c = np.meshgrid(np.arange(rows - 1), np.arange(columns - 1), indexing="ij")
    a = (r * columns + c).ravel()
    return np.concatenate([np.stack([a, a + 1, a + columns], 1), np.stack([a + 1, a + columns + 1, a + columns], 1)])


def rim(points, uv, tris, inward, depth):
    """Turn the open edges in, so a panel reads as thick. Edges of a texture seam stay shut."""
    _, same = np.unique(np.round(points, 5), axis=0, return_inverse=True)
    same = same.reshape(-1)
    count = {}
    for tri in tris:
        for k in range(3):
            i, j = tri[k], tri[(k + 1) % 3]
            key = (min(same[i], same[j]), max(same[i], same[j]))
            if key[0] != key[1]:
                count.setdefault(key, []).append((i, j))
    more_p, more_uv, more_t = [], [], []
    start = len(points)
    for pair in count.values():
        if len(pair) != 1:
            continue
        i, j = pair[0]
        base = start + len(more_p)
        for v in (i, j):
            more_p.append(points[v]); more_uv.append(uv[v])
        for v in (i, j):
            more_p.append(points[v] - inward[v] * depth); more_uv.append(uv[v] + np.array([0.0, 0.004]))
        more_t += [[base + 1, base, base + 2], [base + 1, base + 2, base + 3]]
    if not more_p:
        return points, uv, tris, np.arange(start)
    source = [v for pair in count.values() if len(pair) == 1 for v in (*pair[0], *pair[0])]
    return (np.concatenate([points, more_p]), np.concatenate([uv, more_uv]), np.concatenate([tris, more_t]),
            np.concatenate([np.arange(start), source]))


# The torso: level rays up to the armpits, then rays that fan up over the shoulders.

class Torso:
    COLUMNS = 97

    def __init__(self, body, low, rise=68.0, rows=(30, 22)):
        self.body = body
        self.arm = body.at["upperarm_l"][1]
        self.turn = self.arm - 0.085  # Rays fan upwards from this height.
        self.side = body.at["upperarm_l"][0] + 0.012
        self.cloth = body.of("pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "clavicle_l", "clavicle_r", "thigh_l", "thigh_r", "upperarm_l", "upperarm_r")
        faces = body.faces(self.cloth & (np.abs(body.points[:, 0]) < self.side + 0.03))
        self.theta = np.linspace(SEAM, SEAM + 2 * np.pi, self.COLUMNS)
        level = np.linspace(low, self.turn, rows[0])
        lift = np.radians(np.linspace(0.0, rise, rows[1] + 1)[1:])
        self.level = level
        # One number for how far up each row is, in meters along the cloth.
        self.height = np.concatenate([level, self.turn + lift * 0.165])
        trunk = body.points[self.cloth & (np.abs(body.points[:, 0]) < 0.08)]
        middle = []
        for y in level:
            band = trunk[np.abs(trunk[:, 1] - y) < 0.03]
            middle.append((band[:, 2].min() + band[:, 2].max()) * 0.5)
        middle = ndimage.gaussian_filter1d(np.array(middle), 3, mode="nearest")
        origins, ways = [], []
        for row in range(len(self.height)):
            flat = row < len(level)
            y, z, e = (level[row], middle[row], 0.0) if flat else (self.turn, middle[-1], lift[row - len(level)])
            for th in self.theta:
                origins.append([0, y, z])
                ways.append([np.sin(th) * np.cos(e), np.sin(e), np.cos(th) * np.cos(e)])
        self.origins, self.ways = np.array(origins), np.array(ways)
        far = reach(self.origins, self.ways, faces)
        with np.errstate(divide="ignore"):
            # Do not follow the arms outwards.
            wall = self.side / np.abs(self.ways[:, 0])
        # A ray through an armhole stops there. One between the legs copies its neighbours.
        high = self.origins[:, 1] + self.ways[:, 1] * 0.1 > self.arm - 0.12
        far = np.minimum(np.where(np.isnan(far), np.where((np.abs(self.ways[:, 0]) > 0.35) & high, wall, np.nan), far), wall)
        shape = (len(self.height), self.COLUMNS)
        self.raw = fill(far.reshape(shape), True)
        self.raw[:, -1] = self.raw[:, 0]
        # Bridge the hollows, the way stiff cloth does.
        wide = self.raw.copy()
        for _ in range(3):
            wide = np.maximum(wide, soften(wide, 1.6, 5.0))
        self.easy = soften(wide, 1.3, 1.8)
        self.shape = shape
        self.T, self.H = np.meshgrid(self.theta, self.height)

    def over(self, offset, gap=0.007):
        """Points of a layer this far off the body."""
        far = np.maximum(self.easy + offset, self.raw + gap)
        far = soften(far, 0.6, 0.6)
        far = np.maximum(far, self.raw + gap * 0.7)
        far[:, -1] = far[:, 0]
        return (self.origins + self.ways * far.reshape(-1, 1)).reshape(*self.shape, 3)

    def uv(self):
        u = (self.T - SEAM) / (2 * np.pi)
        v = SHELL_V * (1.0 - (self.H - self.height[0]) / (self.height[-1] - self.height[0]))
        return np.stack([u, v], -1)

    def panel(self, offset, inside, depth=0.016, keep=None):
        """A layer over the body, cut to where `inside` is positive."""
        points = self.over(offset).reshape(-1, 3)
        flat = np.asarray(inside).reshape(-1)
        i, j, mix, tris = clip(grid(*self.shape), flat)
        mix = mix[:, None]
        p = points[i] * (1 - mix) + points[j] * mix
        uv = self.uv().reshape(-1, 2)
        uv = uv[i] * (1 - mix) + uv[j] * mix
        out = self.ways[i] * (1 - mix) + self.ways[j] * mix
        full_p, full_uv, full_t, source = rim(p, uv, tris, out, depth)
        skin = self.body.weigh(p, self.cloth if keep is None else keep)
        return Piece(full_p, full_uv, full_t, (skin[0][source], skin[1][source]), out[source])

    def spot(self, points, theta, height):
        """Where a thing sits on a layer: place and its own axes."""
        row = np.interp(height, self.height, np.arange(len(self.height)))
        column = np.interp(theta, self.theta, np.arange(self.COLUMNS))

        def at(r, c):
            return np.array([ndimage.map_coordinates(points[..., k], [[r], [c]], order=1)[0] for k in range(3)])
        here = at(row, column)
        across = at(row, column + 1.5) - at(row, column - 1.5)
        up = at(row + 1.0, column) - at(row - 1.0, column)
        across /= np.linalg.norm(across)
        out = np.cross(across, up)
        out /= np.linalg.norm(out)
        return here, across, np.cross(out, across), out


def spare(name, u, v):
    """Place inside one of the shared patches of the texture."""
    a, b = SPARE[name]
    return np.stack([a + (b - a) * (0.04 + 0.92 * np.clip(u, 0, 1)), SPARE_V + (1 - SPARE_V) * (0.04 + 0.92 * np.clip(v, 0, 1))], -1)


def rounded(half, cut, name, sag=0.0):
    """A soft-cornered box, as (points, uv, tris, out), standing on its back face."""
    w, h, d = half
    rings = [(1.0, 1.0, 0.0), (1.0, 1.0, 0.45), (1.0, 1.0, 1.0 - cut / d * 0.5), (1 - cut / w, 1 - cut / h, 1.0)]
    outline = []
    for cx, cy, start in [(1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)]:
        for a in np.radians([start, start + 30, start + 60, start + 90]):
            outline.append((cx * (w - cut) + cut * np.cos(a), cy * (h - cut) + cut * np.sin(a)))
    outline = np.array(outline)
    p, uv = [], []
    for sx, sy, z in rings:
        bulge = 1.0 + (0.05 if 0 < z < 1 else 0.0)
        for x, y in outline:
            p.append([x * sx * bulge, y * sy * bulge - sag * z, z * 2 * d])
            uv.append([0.5 + 0.5 * x / w * (0.8 + 0.2 * (1 - z)), 0.5 - 0.5 * y / h * (0.8 + 0.2 * (1 - z))])
    count = len(outline)
    tris = []
    for r in range(len(rings) - 1):
        for k in range(count):
            a, b = r * count + k, r * count + (k + 1) % count
            tris += [[a, b, a + count], [b, b + count, a + count]]
    top = (len(rings) - 1) * count
    p.append([0, -sag, 2 * d]); uv.append([0.5, 0.5])
    for k in range(count):
        tris.append([top + k, top + (k + 1) % count, len(p) - 1])
    p = np.array(p)
    return p, spare(name, np.array(uv)[:, 0], np.array(uv)[:, 1]), np.array(tris), p - np.array([0, 0, 0])


def attach(shape, frame, body, keep, turn=0.0, sink=0.004):
    """Put a small part on a layer. It moves as one with the cloth under its middle."""
    p, uv, tris, out = shape
    here, across, up, ahead = frame
    c, s = np.cos(turn), np.sin(turn)
    axes = np.stack([across * c + up * s, up * c - across * s, ahead])
    placed = p @ axes + here - ahead * sink
    middle = p.mean(0)
    skin = body.weigh(here[None], keep, 24)
    skin = (np.repeat(skin[0], len(p), 0), np.repeat(skin[1], len(p), 0))
    return Piece(placed, uv, tris, skin, (p - middle) @ axes)


def tube(path, radius, name, skin, sides=8, flat=1.0):
    """A round or flattened cord along a path."""
    path = np.array(path, float)
    way = np.gradient(path, axis=0)
    way /= np.linalg.norm(way, axis=1, keepdims=True)
    side = np.cross(way, [0.13, 0.2, 1.0])
    side /= np.linalg.norm(side, axis=1, keepdims=True)
    lift = np.cross(way, side)
    turn = np.linspace(0, 2 * np.pi, sides + 1)
    p = (path[:, None] + radius * (np.cos(turn)[None, :, None] * side[:, None] + flat * np.sin(turn)[None, :, None] * lift[:, None]))
    out = p - path[:, None]
    v, u = np.meshgrid(np.linspace(0, 1, len(path)), turn / (2 * np.pi), indexing="ij")
    return Piece(p.reshape(-1, 3), spare(name, u.ravel(), v.ravel()), grid(len(path), sides + 1),
                 (np.repeat(skin[0], p.shape[0] * p.shape[1], 0), np.repeat(skin[1], p.shape[0] * p.shape[1], 0)), out.reshape(-1, 3))


def one_bone(body, name):
    return np.array([[body.names.index(name), 0, 0, 0]]), np.array([[1.0, 0, 0, 0]])


def sleeve(body, tag, start, end, offset, strip, rows=26, sides=29, folds=0.006, seed=1, keep=None):
    """A tube of cloth along one straight arm."""
    sign = 1.0 if tag == "_l" else -1.0
    here, there = body.at["upperarm" + tag], body.at["hand" + tag]
    keep = body.of("clavicle" + tag, "upperarm" + tag, "lowerarm" + tag) if keep is None else keep
    faces = body.faces(keep)
    along = np.linspace(start, end, rows)
    turn = np.linspace(-np.pi / 2, 1.5 * np.pi, sides)  # The seam is underneath.
    origins, ways = [], []
    for x in along:
        t = np.clip((x - abs(here[0])) / (abs(there[0]) - abs(here[0])), 0, 1)
        middle = here * (1 - t) + there * t
        for a in turn:
            origins.append([sign * x, middle[1], middle[2]])
            ways.append([0, np.sin(a), np.cos(a)])
    origins, ways = np.array(origins), np.array(ways)
    raw = reach(origins, ways, faces).reshape(rows, sides)
    raw = fill(np.where(raw > 0.16, np.nan, raw), True)
    raw[:, -1] = raw[:, 0]
    wide = raw.copy()
    for _ in range(3):
        wide = np.maximum(wide, soften(wide, 2.0, 2.5))
    dice = np.random.default_rng(seed)
    crease = soften(dice.normal(size=(rows, sides)), 0.75, 3.2)
    crease /= np.abs(crease).max()
    # Cloth bunches at the elbow and the cuff.
    bend = np.exp(-((along - abs(body.at["lowerarm" + tag][0])) / 0.07) ** 2) + 0.7 * np.exp(-((along - end + 0.04) / 0.05) ** 2) + 0.35
    off = np.interp(along, np.linspace(start, end, len(offset)), offset)
    far = np.maximum(soften(wide, 1.0, 1.0) + off[:, None] + crease * folds * bend[:, None], raw + 0.006)
    far[:, -1] = far[:, 0]
    p = origins + ways * far.reshape(-1, 1)
    v = strip[0] + (strip[1] - strip[0]) * (turn - turn[0]) / (2 * np.pi)
    u = np.linspace(0.01, 0.49, rows) + (0.0 if sign > 0 else 0.5)
    uv = np.stack(np.broadcast_arrays(u[:, None], v[None]), -1).reshape(-1, 2)
    full_p, full_uv, full_t, source = rim(p, uv, grid(rows, sides), ways, 0.012)
    skin = body.weigh(p, keep, 10)
    return Piece(full_p, full_uv, full_t, (skin[0][source], skin[1][source]), ways[source])


# Heads

def dome(center, size, inside, columns=65, rows=33, low=-62.0, name="plastic", power=1.0):
    """A shell around the head, cut to where `inside(turn, lift)` is positive."""
    th = np.linspace(-np.pi, np.pi, columns)
    el = np.radians(np.linspace(low, 90.0, rows))
    E, T = np.meshgrid(el, th, indexing="ij")
    way = np.stack([np.sin(T) * np.cos(E), np.sin(E), np.cos(T) * np.cos(E)], -1)
    if power != 1.0:
        # Fuller than an egg.
        way = np.sign(way) * np.abs(way) ** power
    p = center + way * size
    i, j, mix, tris = clip(grid(rows, columns), inside(T, E).ravel())
    mix = mix[:, None]
    flat = p.reshape(-1, 3)
    uv = np.stack([(T / (2 * np.pi) + 0.5), 1.0 - (E - el[0]) / (el[-1] - el[0])], -1).reshape(-1, 2)
    q = flat[i] * (1 - mix) + flat[j] * mix
    quv = uv[i] * (1 - mix) + uv[j] * mix
    out = way.reshape(-1, 3)
    out = out[i] * (1 - mix) + out[j] * mix
    return q, quv, tris, out


def head_box(body):
    top = body.points[body.of("Head")]
    skull = top[top[:, 1] > body.at["Head"][1] + 0.02]
    low, high = np.percentile(skull, 0.5, 0), np.percentile(skull, 99.5, 0)
    # The skull behind the nose.
    return np.array([(low[0] + high[0]) * 0.5, 0, low[2] + 0.098]), high[1]


def riot_helmet(body):
    center, top = head_box(body)
    center[1] = top - 0.112
    size = np.array([0.116, 0.140, 0.136])
    skin = one_bone(body, "Head")

    def shape(t, e):
        # Down over the ears and nape, open from the brow to the chin.
        ahead = np.cos(t)
        low = np.radians(np.interp(ahead, [-1, -0.35, 0.05, 0.42, 0.62, 1.0], [-54, -56, -50, -34, 15, 19]))
        return e - low
    q, uv, tris, out = dome(center, size, shape, power=0.94)
    p, uv2, t, source = rim(q, spare("plastic", uv[:, 0], uv[:, 1]), tris, out, 0.012)
    pieces = [Piece(p, uv2, t, repeat(skin, len(p)), out[source])]
    # A raised guard along the brow and a rubber edge.
    brow = [center + size * 1.04 * np.array([np.sin(a) * np.cos(0.33), np.sin(0.33), np.cos(a) * np.cos(0.33)]) for a in np.linspace(-1.05, 1.05, 17)]
    pieces.append(tube(brow, 0.0085, "strap", skin, 8, 1.6))
    # Padded neck guard.
    nape = [center + np.array([np.sin(a) * 0.116, -0.108 + 0.012 * np.cos(a), np.cos(a) * 0.128]) for a in np.linspace(np.pi * 0.62, np.pi * 1.38, 15)]
    pieces.append(tube(nape, 0.019, "cloth", skin, 8, 1.5))
    # Visor hinges.
    for sign in (-1.0, 1.0):
        hinge = lathe([(0.0, 0.012), (0.017, 0.011), (0.021, 0.004), (0.022, 0.0)], 12, "metal")
        at = center + np.array([sign * 0.1165, 0.018, 0.012])
        pieces.append(turned(hinge, at, np.array([sign, 0, 0.05]), skin))
    # The chin strap hangs undone.
    for sign, long in ((-1.0, 0.075), (1.0, 0.11)):
        start = center + np.array([sign * 0.103, -0.072, 0.052])
        line = [start + np.array([-sign * 0.010 * t, -long * t, 0.012 * np.sin(t * 2.4)]) for t in np.linspace(0, 1, 7)]
        pieces.append(tube(line, 0.007, "strap", skin, 6, 0.28))
    return pieces


def riot_visor(body):
    """Clear plate, pushed up out of the way."""
    center, top = head_box(body)
    center[1] = top - 0.112
    skin = one_bone(body, "Head")
    turn = np.linspace(-1.18, 1.18, 25)
    rise = np.linspace(0, 1, 12)
    R, T = np.meshgrid(rise, turn, indexing="ij")
    p = np.stack([np.sin(T) * 0.137, 0.055 - R * 0.155, np.cos(T) * 0.150 + 0.006], -1)
    lift = np.radians(-56.0)
    pivot = np.array([0, 0.018, 0.012])
    c, s = np.cos(lift), np.sin(lift)
    q = p - pivot
    p = np.stack([q[..., 0], q[..., 1] * c - q[..., 2] * s, q[..., 1] * s + q[..., 2] * c], -1) + pivot + center
    flat = p.reshape(-1, 3)
    # Cut the lower corners round and leave one bite out of the edge, where it broke.
    keep = np.minimum(1.0 - (np.maximum(np.abs(T) - 0.75, 0) / 0.46) ** 2 - np.maximum(R - 0.62, 0) / 0.38, 1.0)
    bite = np.hypot((T - 0.62) * 0.9, (R - 1.0) * 1.1) - 0.24 - 0.05 * np.sin(T * 23.0)
    i, j, mix, tris = clip(grid(*T.shape), np.minimum(keep + 0.02, bite).ravel())
    mix = mix[:, None]
    uv = np.stack([(T - turn[0]) / (turn[-1] - turn[0]), R], -1).reshape(-1, 2)
    return [Piece(flat[i] * (1 - mix) + flat[j] * mix, uv[i] * (1 - mix) + uv[j] * mix, tris, repeat(skin, len(i)),
                  (flat - center)[i])]


def fire_helmet(body):
    center, top = head_box(body)
    center[1] = top - 0.092
    skin = one_bone(body, "Head")
    size = np.array([0.112, 0.128, 0.134])
    q, uv, tris, out = dome(center, size, lambda t, e: e - np.radians(6.0), low=0.0, name="plastic", power=0.93)
    pieces = [Piece(q, spare("plastic", uv[:, 0], uv[:, 1]), tris, repeat(skin, len(q)), out)]
    # The brim: short ahead, long behind, turned down.
    turn = np.linspace(-np.pi, np.pi, 49)
    rows = []
    for t in np.linspace(0, 1, 6):
        behind = 0.5 - 0.5 * np.cos(turn)
        wide = 0.030 + 0.012 * np.abs(np.sin(turn)) + 0.056 * behind ** 2
        edge = 1.0 + 0.0 * turn
        x = np.sin(turn) * (size[0] * 0.985 + wide * t * edge)
        z = np.cos(turn) * (size[2] * 0.985 + wide * t * edge)
        y = 0.016 - 0.020 * t ** 1.5 - 0.030 * behind ** 2 * t ** 1.4 + 0.004 * np.sin(turn * 5) * t
        rows.append(np.stack([x, y, z], -1))
    p = np.array(rows) + center
    v, u = np.meshgrid(np.linspace(0.88, 0.98, 6), turn / (2 * np.pi) + 0.5, indexing="ij")
    up = np.tile([0.0, 1.0, 0.0], (p.shape[0] * p.shape[1], 1))
    fp, fuv, ft, source = rim(p.reshape(-1, 3), spare("plastic", u.ravel(), v.ravel()), grid(6, 49), up, 0.006)
    pieces.append(Piece(fp, fuv, ft, repeat(skin, len(fp)), up[source]))
    # Leather combs over the crown.
    for a in np.linspace(0, np.pi, 4, endpoint=False):
        line = []
        for e in np.radians(np.linspace(14, 166, 17)):
            way = np.array([np.sin(a) * np.cos(e), np.sin(e), np.cos(a) * np.cos(e)])
            way = np.sign(way) * np.abs(way) ** 0.93
            line.append(center + way * size * 1.012)
        pieces.append(tube(line, 0.0062, "strap", skin, 6, 1.0))
    # Front shield, with the holder above it.
    shield = rounded((0.040, 0.050, 0.004), 0.016, "metal")
    lean = np.radians(16.0)
    axes = (center + np.array([0, 0.062, size[2] * 0.93]), np.array([1.0, 0, 0]), np.array([0, np.cos(lean), -np.sin(lean)]), np.array([0, np.sin(lean), np.cos(lean)]))
    piece = attach(shield, axes, body, body.of("Head"))
    piece.skin = repeat(skin, len(piece.p))
    pieces.append(piece)
    # Ear and neck flap of dark cloth, behind only.
    turn = np.linspace(np.pi * 0.40, np.pi * 1.60, 25)
    rows = []
    for t in np.linspace(0, 1, 6):
        rows.append(np.stack([np.sin(turn) * (0.103 + 0.012 * t), 0.004 - (0.098 + 0.010 * np.sin(turn * 7)) * t, np.cos(turn) * (0.122 + 0.006 * t)], -1))
    p = np.array(rows) + center
    v, u = np.meshgrid(np.linspace(0.05, 0.95, 6), np.linspace(0, 1, 25), indexing="ij")
    out = (p - center).reshape(-1, 3)
    pieces.append(Piece(p.reshape(-1, 3), spare("cloth", u.ravel(), v.ravel()), grid(6, 25), repeat(skin, 150), out))
    return pieces


def lathe(profile, sides, name):
    turn = np.linspace(0, 2 * np.pi, sides + 1)
    p = np.array([[r * np.cos(a), r * np.sin(a), h] for r, h in profile for a in turn])
    v, u = np.meshgrid(np.linspace(0, 1, len(profile)), turn / (2 * np.pi), indexing="ij")
    return p, spare(name, u.ravel(), v.ravel()), grid(len(profile), sides + 1), p + np.array([0, 0, 0.001])


def turned(shape, at, ahead, skin):
    p, uv, tris, out = shape
    ahead = ahead / np.linalg.norm(ahead)
    across = np.cross([0, 1.0, 0], ahead)
    across /= np.linalg.norm(across)
    axes = np.stack([across, np.cross(ahead, across), ahead])
    return Piece(p @ axes + at, uv, tris, repeat(skin, len(p)), out @ axes)


def repeat(skin, count):
    return np.repeat(skin[0], count, 0), np.repeat(skin[1], count, 0)


# Outfits

def vest_shape(torso, low, scoop, back, armhole):
    """Positive inside a vest: hem, neck and arm openings."""
    T, H = torso.T, torso.H
    turn = np.abs((T + np.pi) % (2 * np.pi) - np.pi)  # 0 ahead, pi behind
    ahead, behind = np.cos(turn) > 0, np.cos(turn) <= 0
    across = np.sin(turn) * 0.16
    top = torso.height[-1]
    neck = np.where(ahead, scoop + (across / 0.075) ** 2 * 0.055, back + (across / 0.085) ** 2 * 0.05)
    # The arm opening is an ellipse at each side.
    gap = np.hypot((turn - np.pi * 0.5) / armhole[0], np.maximum(H - armhole[1], 0) / 0.05) - 1.0
    hole = np.where(H > armhole[1], gap, 1.0)
    return np.minimum.reduce([(H - low) * 12.0, (neck - H) * 12.0, hole * 0.6, (top - H + 0.001) * 12.0])


def step(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def around(torso):
    return np.abs((torso.T + np.pi) % (2 * np.pi) - np.pi)


def plates(torso, thick):
    """Extra depth where a hard plate sits in front and behind."""
    turn, H, arm = around(torso), torso.H, torso.arm
    tall = step(H, arm - 0.30, arm - 0.27) * (1 - step(H, arm - 0.035, arm - 0.005))
    ahead = (1 - step(turn, 0.70, 0.86)) * tall
    behind = step(turn, np.pi - 0.92, np.pi - 0.76) * tall
    return thick * (ahead + behind)


def police(body):
    arm = body.at["upperarm_l"][1]
    torso = Torso(body, arm - 0.52)
    shape = vest_shape(torso, arm - 0.355, arm + 0.012, arm + 0.066, (0.60, arm - 0.095))
    layer = 0.012 + plates(torso, 0.012)
    pieces = [torso.panel(layer, shape)]
    points = torso.over(layer)
    keep = torso.cloth
    # Magazines low in front, a radio high on the left, a small pouch, cuffs at the side.
    for th in (-0.62, -0.32, -0.02):
        pieces.append(attach(rounded((0.024, 0.052, 0.015), 0.007, "cloth"), torso.spot(points, th, arm - 0.285), body, keep, 0.03 * th))
    pieces.append(attach(rounded((0.044, 0.040, 0.019), 0.009, "cloth"), torso.spot(points, 0.42, arm - 0.295), body, keep, -0.02))
    radio = torso.spot(points, 0.60, arm - 0.120)
    pieces.append(attach(rounded((0.025, 0.045, 0.015), 0.006, "plastic"), radio, body, keep, -0.06))
    here, across, up, out = radio
    line = [here + across * 0.013 + up * (0.040 + 0.10 * t) + out * (0.016 + 0.012 * t * t) for t in np.linspace(0, 1, 6)]
    pieces.append(tube(line, 0.0036, "plastic", body.weigh(here[None], keep, 24), 6))
    # A curled lead to the shoulder microphone.
    line = [here + across * (-0.004 - 0.02 * t) + up * (0.044 + 0.085 * t) + out * (0.020 + 0.006 * np.sin(t * 40)) for t in np.linspace(0, 1, 26)]
    pieces.append(tube(line, 0.0026, "plastic", body.weigh(here[None], keep, 24), 5))
    pieces += belt(body, torso, arm - 0.435, True)
    for tag in ("_l", "_r"):
        pieces.append(shoulder_cap(body, tag))
    return {"vest": pieces}


def belt(body, torso, height, holster):
    turn = around(torso)
    band = np.minimum(torso.H - (height - 0.024), (height + 0.024) - torso.H) * 12.0
    layer = np.full(torso.shape, 0.010)
    piece = torso.panel(layer, band, 0.010)
    # The band has its own stretch of webbing in the texture.
    u = (piece.uv[:, 0] * 2.0) % 1.0
    v = np.interp(piece.p[:, 1], [piece.p[:, 1].min(), piece.p[:, 1].max()], [0.9, 0.1])
    piece.uv = spare("strap", u, v)
    points = torso.over(layer)
    pieces = [piece, attach(rounded((0.026, 0.021, 0.005), 0.005, "metal"), torso.spot(points, 0.0, height), body, torso.cloth)]
    for th, half in ((0.95, (0.024, 0.036, 0.016)), (1.35, (0.022, 0.034, 0.017)), (2.45, (0.034, 0.032, 0.018))):
        pieces.append(attach(rounded(half, 0.008, "cloth"), torso.spot(points, th, height - 0.004), body, torso.cloth))
    if holster:
        # Empty: whoever wore it had drawn.
        pieces.append(attach(rounded((0.026, 0.066, 0.017), 0.010, "plastic"), torso.spot(points, -1.42, height - 0.045), body, torso.cloth, 0.10))
    return pieces


def riot(body):
    arm = body.at["upperarm_l"][1]
    torso = Torso(body, arm - 0.52)
    shape = vest_shape(torso, arm - 0.40, arm + 0.030, arm + 0.075, (0.50, arm - 0.080))
    # Two hard chest shells and a ribbed belly.
    turn, H = around(torso), torso.H
    ribs = 0.0045 * (0.5 + 0.5 * np.cos((H - arm) / 0.052 * 2 * np.pi)) * (1 - step(H, arm - 0.23, arm - 0.20))
    split = np.exp(-(turn / 0.055) ** 2) * step(H, arm - 0.21, arm - 0.18)
    layer = 0.016 + plates(torso, 0.012) * (1 - 0.75 * split) + ribs
    pieces = [torso.panel(layer, shape, 0.020)]
    points = torso.over(layer)
    for th in (-0.75, 0.75):
        pieces.append(attach(rounded((0.030, 0.034, 0.014), 0.008, "cloth"), torso.spot(points, th, arm - 0.33), body, torso.cloth))
    pieces += belt(body, torso, arm - 0.455, False)
    for tag in ("_l", "_r"):
        pieces.append(shoulder_cap(body, tag))
        pieces.append(forearm_guard(body, tag))
    return {"vest": pieces, "helmet": riot_helmet(body), "visor": riot_visor(body)}


def shoulder_cap(body, tag):
    """A hard cup over the top of the arm."""
    sign = 1.0 if tag == "_l" else -1.0
    joint = body.at["upperarm" + tag]
    along = np.linspace(0, 1, 9)
    turn = np.radians(np.linspace(-34, 214, 25))
    p, uv, out = [], [], []
    for t in along:
        x = abs(joint[0]) - 0.018 + 0.150 * t
        wide = 0.079 - 0.010 * t + 0.010 * np.sin(np.pi * min(t * 3.0, 1.0)) + 0.003 * (np.sin(t * 9.42) > 0.55)
        for a in turn:
            p.append([sign * x, joint[1] + 0.004 + np.sin(a) * wide * 0.98, joint[2] + np.cos(a) * wide * 1.04])
            uv.append([(a - turn[0]) / (turn[-1] - turn[0]), t]); out.append([0, np.sin(a), np.cos(a)])
    p, uv, out = np.array(p), np.array(uv), np.array(out)
    keep = body.of("clavicle" + tag, "upperarm" + tag)
    fp, fuv, ft, source = rim(p, spare("plastic", uv[:, 0], uv[:, 1]), grid(9, 25), out, 0.010)
    arm = one_bone(body, "upperarm" + tag)
    share = np.clip((uv[:, 1] + 0.15) * 1.6, 0.45, 1.0)
    bones = np.tile([arm[0][0, 0], body.names.index("clavicle" + tag), 0, 0], (len(p), 1))
    skin = (bones, np.stack([share, 1 - share, 0 * share, 0 * share], 1))
    return Piece(fp, fuv, ft, (skin[0][source], skin[1][source]), out[source])


def forearm_guard(body, tag):
    sign = 1.0 if tag == "_l" else -1.0
    here, there = body.at["lowerarm" + tag], body.at["hand" + tag]
    turn = np.radians(np.linspace(-20, 200, 19))
    p, uv, out = [], [], []
    for t in np.linspace(0, 1, 8):
        spot = here + (there - here) * (0.10 + 0.66 * t)
        wide = 0.064 - 0.012 * t + 0.004 * np.sin(t * 12.0)
        for a in turn:
            p.append([spot[0], spot[1] + np.sin(a) * wide, spot[2] + np.cos(a) * wide * 1.02])
            uv.append([(a - turn[0]) / (turn[-1] - turn[0]), t]); out.append([0, np.sin(a), np.cos(a)])
    p, uv, out = np.array(p), np.array(uv), np.array(out)
    fp, fuv, ft, source = rim(p, spare("plastic", uv[:, 0], uv[:, 1]), grid(8, 19), out, 0.008)
    return Piece(fp, fuv, ft, repeat(one_bone(body, "lowerarm" + tag), len(fp)), out[source])


def fire(body):
    arm = body.at["upperarm_l"][1]
    torso = Torso(body, arm - 0.66, rise=70.0, rows=(36, 22))
    turn, H, T = around(torso), torso.H, torso.T
    dice = np.random.default_rng(5)
    # Heavy cloth: it hangs away from the hips and folds along its length.
    drop = 1 - step(H, arm - 0.64, arm - 0.30)
    folds = soften(dice.normal(size=torso.shape), 5.0, 2.2)
    folds /= np.abs(folds).max()
    creases = soften(dice.normal(size=torso.shape), 1.2, 5.0)
    creases /= np.abs(creases).max()
    flap = 0.004 * (1 - step(np.abs((T - 0.10 + np.pi) % (2 * np.pi) - np.pi), 0.20, 0.23))
    layer = 0.016 + 0.024 * drop + folds * (0.004 + 0.012 * drop) + creases * 0.0045 + flap
    layer[:, -1] = layer[:, 0]
    across = np.sin(turn) * 0.16
    ahead = np.cos(turn) > 0
    neck = np.where(ahead, arm + 0.028 + (across / 0.075) ** 2 * 0.055, arm + 0.105)
    # Torn along the hem.
    ragged = ndimage.gaussian_filter1d(dice.normal(size=torso.COLUMNS), 1.4, mode="wrap") * 0.030
    ragged[-1] = ragged[0]
    shape = np.minimum((neck - H) * 12.0, (H - (torso.height[0] + 0.030 + ragged[None])) * 12.0)
    pieces = [skirt(body, torso.panel(layer, shape, 0.014))]
    points = torso.over(layer)
    for th in (-0.72, 0.72):
        pieces.append(attach(rounded((0.062, 0.062, 0.010), 0.008, "cloth"), torso.spot(points, th, arm - 0.50), body, torso.cloth))
    pieces.append(attach(rounded((0.030, 0.048, 0.013), 0.007, "cloth"), torso.spot(points, 0.62, arm - 0.13), body, torso.cloth, -0.05))
    for k in range(5):
        # Closing clips down the front.
        pieces.append(attach(rounded((0.015, 0.008, 0.004), 0.003, "metal"), torso.spot(points, 0.09, arm - 0.055 - 0.095 * k), body, torso.cloth))
    side = abs(body.at["upperarm_l"][0])
    wrist = abs(body.at["hand_l"][0])
    mid = (SLEEVE_V[0] + 0.004, SLEEVE_V[1] - 0.004)
    for tag, seed in (("_l", 3), ("_r", 8)):
        pieces.append(sleeve(body, tag, side - 0.045, wrist - 0.030, [0.020, 0.018, 0.016, 0.018, 0.015], mid, seed=seed, folds=0.008))
    pieces.append(collar(body, torso))
    pieces += air_bottle(body, torso, points)
    return {"vest": pieces, "helmet": fire_helmet(body)}


def air_bottle(body, torso, points):
    """The breathing set: a steel bottle on a back plate, and its two shoulder straps."""
    arm = torso.arm
    here, _, _, out = torso.spot(points, np.pi, arm - 0.20)
    skin = body.weigh(here[None], torso.cloth, 24)
    pieces = [attach(rounded((0.088, 0.190, 0.008), 0.020, "plastic"), torso.spot(points, np.pi, arm - 0.20), body, torso.cloth)]
    middle = np.array([0.0, here[1], here[2]]) + np.array([0, 0, -0.076])
    # Domed at the bottom, with a neck and a valve at the top.
    profile = [(0.004, -0.205), (0.036, -0.198), (0.054, -0.178), (0.059, -0.150), (0.059, 0.130), (0.054, 0.160), (0.034, 0.182), (0.018, 0.190), (0.018, 0.212), (0.003, 0.214)]
    pieces.append(turned(lathe(profile, 20, "plastic"), middle, np.array([0.0, 1.0, 0.04]), skin))
    for y in (-0.10, 0.09):
        ring = [middle + np.array([np.sin(a) * 0.061, y, np.cos(a) * 0.061]) for a in np.linspace(0, 2 * np.pi, 21)]
        pieces.append(tube(ring, 0.010, "metal", skin, 6, 0.35))
    for sign in (-1.0, 1.0):
        # Up the back, over the shoulder and down the chest.
        line = [torso.spot(points, sign * np.pi * 0.84, y) for y in np.linspace(arm - 0.24, arm + 0.075, 7)]
        line += [torso.spot(points, sign * th, torso.height[-1] - 0.004) for th in np.linspace(np.pi * 0.68, np.pi * 0.34, 5)]
        line += [torso.spot(points, sign * 0.62, y) for y in np.linspace(arm + 0.060, arm - 0.27, 8)]
        path = np.array([place[0] + place[3] * 0.016 for place in line])
        fine = np.linspace(0, len(path) - 1, 40)
        path = ndimage.gaussian_filter1d(np.stack([np.interp(fine, np.arange(len(path)), path[:, k]) for k in range(3)], 1), 1.2, axis=0, mode="nearest")
        ways = np.array([place[3] for place in line])
        ways = np.stack([np.interp(fine, np.arange(len(ways)), ways[:, k]) for k in range(3)], 1)
        pieces.append(ribbon(body, torso.cloth, path, ways, 0.021, "strap"))
    return pieces


def ribbon(body, keep, path, out, half, name):
    """A flat strap that lies on a layer and bends with the cloth beneath it."""
    way = np.gradient(path, axis=0)
    side = np.cross(way, out)
    side /= np.linalg.norm(side, axis=1, keepdims=True) + 1e-9
    p = np.stack([path - side * half, path + out * 0.004, path + side * half], 1).reshape(-1, 3)
    v, u = np.meshgrid(np.linspace(0, 1, len(path)), [0.0, 0.5, 1.0], indexing="ij")
    ways = np.repeat(out, 3, 0)
    fp, fuv, ft, source = rim(p, spare(name, u.ravel(), v.ravel()), grid(len(path), 3), ways, 0.008)
    skin = body.weigh(p, keep)
    return Piece(fp, fuv, ft, (skin[0][source], skin[1][source]), ways[source])


# Work clothes. Nothing here stops a shot: a howler wears it so it can be told from afar.

def hivis(body):
    """A road crew's vest, hanging open."""
    arm = body.at["upperarm_l"][1]
    torso = Torso(body, arm - 0.52)
    dice = np.random.default_rng(17)
    folds = soften(dice.normal(size=torso.shape), 4.0, 2.4)
    folds /= np.abs(folds).max()
    drop = 1 - step(torso.H, arm - 0.46, arm - 0.20)
    layer = 0.010 + 0.012 * drop + folds * (0.003 + 0.007 * drop)
    layer[:, -1] = layer[:, 0]
    turn = around(torso)
    ragged = ndimage.gaussian_filter1d(dice.normal(size=torso.COLUMNS), 1.3, mode="wrap") * 0.022
    ragged[-1] = ragged[0]
    shape = vest_shape(torso, arm - 0.42 + ragged[None], arm + 0.020, arm + 0.072, (0.52, arm - 0.100))
    # Unzipped, and wider apart towards the hem.
    gap = 0.16 + 0.55 * np.clip(arm - torso.H, 0, 0.5)
    pieces = [torso.panel(layer, np.minimum(shape, turn - gap), 0.007)]
    points = torso.over(layer)
    pieces.append(attach(rounded((0.030, 0.042, 0.006), 0.006, "cloth"), torso.spot(points, 0.72, arm - 0.120), body, torso.cloth, -0.05))
    pieces.append(attach(rounded((0.017, 0.040, 0.012), 0.005, "plastic"), torso.spot(points, 0.70, arm - 0.100), body, torso.cloth, -0.09))
    return {"vest": pieces}


def ranger(body):
    """A park ranger's field vest and flat hat."""
    arm = body.at["upperarm_l"][1]
    torso = Torso(body, arm - 0.52)
    dice = np.random.default_rng(23)
    folds = soften(dice.normal(size=torso.shape), 3.0, 3.0)
    folds /= np.abs(folds).max()
    layer = 0.012 + folds * 0.005
    layer[:, -1] = layer[:, 0]
    shape = vest_shape(torso, arm - 0.40, arm + 0.012, arm + 0.070, (0.54, arm - 0.095))
    pieces = [torso.panel(layer, np.minimum(shape, around(torso) - 0.07), 0.010)]
    points = torso.over(layer)
    for th in (-0.62, 0.62):
        pieces.append(attach(rounded((0.042, 0.044, 0.010), 0.008, "cloth"), torso.spot(points, th, arm - 0.13), body, torso.cloth, -0.08 * th))
        pieces.append(attach(rounded((0.052, 0.056, 0.015), 0.010, "cloth"), torso.spot(points, th * 1.05, arm - 0.30), body, torso.cloth, -0.04 * th))
    pieces.append(attach(lathe([(0.024, 0.0), (0.024, 0.003), (0.017, 0.006), (0.002, 0.008)], 7, "metal"), torso.spot(points, 0.52, arm - 0.050), body, torso.cloth))
    pieces += belt(body, torso, arm - 0.435, False)
    return {"vest": pieces, "helmet": ranger_hat(body)}


def ranger_hat(body):
    center, top = head_box(body)
    center[1] = top - 0.070
    skin = one_bone(body, "Head")
    size = np.array([0.104, 0.142, 0.126])
    q, uv, tris, out = dome(center, size, lambda t, e: e + 0.02, low=-4.0, name="plastic", power=0.80)
    # Four dents pinch the crown to a point.
    way = q - center
    rise = np.clip(way[:, 1] / size[1], 0, 1)
    pinch = 1.0 - 0.20 * step(rise, 0.35, 0.95) * np.abs(np.sin(2 * np.arctan2(way[:, 0], way[:, 2]))) ** 1.5
    q = center + way * np.stack([pinch, np.ones_like(pinch), pinch], 1)
    pieces = [Piece(q, spare("plastic", uv[:, 0], uv[:, 1]), tris, repeat(skin, len(q)), out)]
    turn = np.linspace(-np.pi, np.pi, 49)
    rows = []
    for t in np.linspace(0, 1, 6):
        wide = 0.078 * t
        # Flat, a little warped, with one side trodden down.
        y = 0.004 + 0.006 * np.sin(turn * 2 + 0.6) * t - 0.024 * t ** 2 * step(np.cos(turn - 2.1), 0.3, 1.0)
        rows.append(np.stack([np.sin(turn) * (size[0] * 0.97 + wide), y, np.cos(turn) * (size[2] * 0.97 + wide)], -1))
    p = np.array(rows) + center
    v, u = np.meshgrid(np.linspace(0.70, 0.98, 6), turn / (2 * np.pi) + 0.5, indexing="ij")
    up = np.tile([0.0, 1.0, 0.0], (p.shape[0] * p.shape[1], 1))
    fp, fuv, ft, source = rim(p.reshape(-1, 3), spare("plastic", u.ravel(), v.ravel()), grid(6, 49), up, 0.005)
    pieces.append(Piece(fp, fuv, ft, repeat(skin, len(fp)), up[source]))
    band = [center + np.array([np.sin(a) * size[0] * 1.015, 0.018, np.cos(a) * size[2] * 1.015]) for a in turn]
    pieces.append(tube(band, 0.011, "strap", skin, 8, 0.45))
    return pieces


def skirt(body, piece):
    """Cloth below the hips hangs from them and is only nudged by the legs."""
    hips = body.at["thigh_l"][1]
    drop = step(-piece.p[:, 1], -(hips + 0.06), -(hips - 0.06))
    left = step(piece.p[:, 0], -0.07, 0.07)
    full = np.zeros((len(piece.p), len(body.names)))
    for k in range(4):
        np.add.at(full, (np.arange(len(piece.p)), piece.skin[0][:, k]), piece.skin[1][:, k] * (1 - drop))
    follow = 0.62 * step(-piece.p[:, 1], -(hips + 0.02), -(hips - 0.16))
    full[:, body.names.index("pelvis")] += drop * (1 - follow)
    full[:, body.names.index("thigh_l")] += drop * follow * left
    full[:, body.names.index("thigh_r")] += drop * follow * (1 - left)
    piece.skin = four_best(full)
    return piece


def collar(body, torso):
    """Stands open around the neck, leaving throat and face bare."""
    neck = body.at["neck_01"]
    turn = np.linspace(np.pi * 0.22, np.pi * 1.78, 33)
    p = []
    for t in np.linspace(0, 1, 6):
        back = 0.5 - 0.5 * np.cos(turn)
        wide = 0.098 + 0.012 * t + 0.006 * np.sin(turn * 4)
        p.append(np.stack([np.sin(turn) * wide * 1.02, neck[1] - 0.052 + 0.024 * back + t * (0.034 + 0.022 * back), neck[2] + 0.004 + np.cos(turn) * wide * 0.98], -1))
    p = np.array(p)
    out = (p - np.array([0, 0, neck[2]])) * np.array([1, 0, 1])
    v, u = np.meshgrid(np.linspace(0.08, 0.92, 6), np.linspace(0, 1, 33), indexing="ij")
    fp, fuv, ft, source = rim(p.reshape(-1, 3), spare("cloth", u.ravel(), v.ravel()), grid(6, 33), out.reshape(-1, 3) / 0.1, 0.009)
    skin = body.weigh(p.reshape(-1, 3), body.of("spine_03", "neck_01", "clavicle_l", "clavicle_r"), 24)
    return Piece(fp, fuv, ft, (skin[0][source], skin[1][source]), out.reshape(-1, 3)[source])


# Paint. Each pixel of the torso part knows its place on the cloth, in meters.

def noise(shape, across, down=None, seed=0):
    dice = np.random.default_rng(seed)
    field = ndimage.gaussian_filter(dice.normal(size=shape), (down or across, across), mode="wrap")
    return field / (np.abs(field).max() + 1e-9)


def grain(shape, seed):
    """Blotches at several sizes, about -1 to 1."""
    return (noise(shape, 60, seed=seed) + 0.6 * noise(shape, 22, seed=seed + 1) + 0.4 * noise(shape, 7, seed=seed + 2)) / 1.6


def color(text):
    return np.array([int(text[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])


class Paint:
    def __init__(self, base, rough, seed):
        self.rgb = np.ones((SIZE, SIZE, 3)) * color(base)
        self.high = np.zeros((SIZE, SIZE))
        self.rough = np.full((SIZE, SIZE), rough)
        self.weak = np.ones((SIZE, SIZE))  # Where low, the piece tears or cracks first.
        self.seed = seed
        self.y, self.x = np.mgrid[0:SIZE, 0:SIZE] / SIZE

    def lay(self, mask, tint, high=0.0, rough=None, strength=1.0):
        m = np.clip(mask, 0, 1) * strength
        self.rgb = self.rgb * (1 - m[..., None]) + color(tint) * m[..., None]
        self.high = self.high + m * high
        if rough is not None:
            self.rough = self.rough * (1 - m) + rough * m

    def shade(self, mask, amount):
        self.rgb = self.rgb * (1 - np.clip(mask, 0, 1)[..., None] * amount)

    def words(self, text, middle, wide, tint, squash=1.0):
        """Worn block lettering, middle and width as parts of the texture."""
        font = ImageFont.truetype("DejaVuSans-Bold.ttf", 160)
        box = font.getbbox(text)
        stamp = Image.new("L", (box[2] - box[0] + 8, box[3] - box[1] + 8), 0)
        ImageDraw.Draw(stamp).text((4 - box[0], 4 - box[1]), text, 255, font)
        w = int(wide * SIZE)
        h = int(w * stamp.height / stamp.width * squash)
        sheet = Image.new("L", (SIZE, SIZE), 0)
        sheet.paste(stamp.resize((w, h), Image.LANCZOS), (int(middle[0] * SIZE - w / 2), int(middle[1] * SIZE - h / 2)))
        mask = np.asarray(sheet) / 255.0
        worn = np.clip(0.95 - 1.5 * np.clip(grain((SIZE, SIZE), self.seed + 40) + 0.12, 0, 1), 0.12, 1)
        self.lay(mask * worn, tint, 0.0, 0.75)

    def finish(self, blood, dirt):
        s = (SIZE, SIZE)
        mud = np.clip(grain(s, self.seed + 3) * 0.7 + 0.35, 0, 1)
        self.lay(mud, "5a4c39", 0, 0.95, dirt)
        fine = noise(s, 1.2, seed=self.seed + 9)
        self.rgb *= (1 + 0.10 * fine + 0.16 * grain(s, self.seed + 5))[..., None]
        # Old blood: soaked patches with spatter around them, dry and brown.
        soak = grain(s, self.seed + 21)
        spots = noise(s, 2.4, seed=self.seed + 23) * np.clip(soak + 0.35, 0, 1)
        self.lay(step(soak, 0.40 - blood, 0.52 - blood), "230d0a", 0, 0.62, 0.86)
        self.lay(step(spots, 0.36 - blood * 0.4, 0.42 - blood * 0.4), "2b100c", 0, 0.6, 0.8)
        return self

    def save(self, folder, title):
        shape = ndimage.gaussian_filter(self.high, 0.6)
        dx = (np.roll(shape, -1, 1) - np.roll(shape, 1, 1)) * 0.5
        dy = (np.roll(shape, -1, 0) - np.roll(shape, 1, 0)) * 0.5
        normal = np.stack([-dx, dy, np.ones_like(dx)], -1)
        normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
        relief = np.stack([normal[..., 0] * 0.5 + 0.5, normal[..., 1] * 0.5 + 0.5, np.clip(self.rough, 0.05, 1)], -1)
        # Hollows are darker, raised edges catch wear.
        hollow = np.clip((ndimage.gaussian_filter(shape, 5) - shape) * 0.10, 0, 0.45)
        rgb = np.clip(self.rgb * (1 - hollow[..., None]), 0, 1)
        paint = np.concatenate([rgb, np.clip(self.weak, 0, 1)[..., None]], -1)
        Image.fromarray((paint * 255).round().astype(np.uint8), "RGBA").save(folder / f"{title}_paint.webp", quality=90, method=6, exact=True)
        Image.fromarray((relief * 255).round().astype(np.uint8), "RGB").save(folder / f"{title}_relief.webp", quality=92, method=6)


def line(at, middle, half, soft=0.0012):
    return 1 - step(np.abs(at - middle), half, half + soft)


def weave(p, mask, size=3.0, depth=0.5):
    x, y = p.x * SIZE, p.y * SIZE
    p.high += mask * depth * np.sin(x * 2 * np.pi / size) * np.sin(y * 2 * np.pi / size)


def cracks(shape, count, seed, box, wide=1.6):
    """Distance to jagged cell edges, as 0 on a crack and 1 away from it."""
    dice = np.random.default_rng(seed)
    y, x = np.mgrid[box[1]:box[3], box[0]:box[2]].astype(float)
    spots = np.stack([dice.uniform(box[0], box[2], count), dice.uniform(box[1], box[3], count)], 1)
    warp = noise(x.shape, 9, seed=seed + 1) * 9
    gap, _ = cKDTree(spots).query(np.stack([x + warp, y + warp.T[:x.shape[0], :x.shape[1]] if warp.shape[0] == warp.shape[1] else y - warp], -1), k=2)
    out = np.ones(shape)
    out[box[1]:box[3], box[0]:box[2]] = np.clip((gap[..., 1] - gap[..., 0]) / wide, 0, 1)
    return out


def place(torso, p):
    """(turn from straight ahead, height) for every pixel of the torso part."""
    turn = SEAM + p.x * 2 * np.pi
    height = torso.height[0] + (1 - p.y / SHELL_V) * (torso.height[-1] - torso.height[0])
    return (turn + np.pi) % (2 * np.pi) - np.pi, height, p.y < SHELL_V


def v_of(torso, height):
    return SHELL_V * (1 - (height - torso.height[0]) / (torso.height[-1] - torso.height[0]))


def patches(p, cloth, plastic, strap, metal):
    """The shared corner of the texture: cordura, scuffed shell, webbing and worn steel."""
    low = p.y >= SPARE_V
    y = (p.y - SPARE_V) / (1 - SPARE_V)
    s = (SIZE, SIZE)
    for name, tint in (("cloth", cloth), ("plastic", plastic), ("strap", strap), ("metal", metal)):
        a, b = SPARE[name]
        m = (low & (p.x >= a) & (p.x < b)).astype(float)
        x = (p.x - a) / (b - a)
        p.lay(m, tint)
        edge = np.minimum.reduce([x, 1 - x, y, 1 - y])
        if name == "cloth":
            weave(p, m, 3.0, 0.55)
            p.lay(m * line(y, 0.36, 0.012, 0.01), cloth, -1.8)
            p.shade(m * line(y, 0.38, 0.02, 0.03), 0.4)
            p.high += m * (line(edge, 0.07, 0.006, 0.006) * 1.2)
            p.rough = np.where(m > 0, 0.92, p.rough)
            p.lay(m * (1 - step(edge, 0.0, 0.10)) * np.clip(0.5 + grain(s, p.seed + 60), 0, 1), "8a8475", 0, None, 0.35)
        elif name == "plastic":
            scratch = np.clip(noise(s, 9, 0.8, p.seed + 61) - 0.30, 0, 1) + np.clip(noise(s, 0.8, 11, p.seed + 62) - 0.34, 0, 1)
            p.rough = np.where(m > 0, 0.52 + 0.16 * grain(s, p.seed + 63), p.rough)
            p.lay(m * np.clip(scratch * 4, 0, 1), "8d8a83", -0.8, 0.8, 0.55)
            p.lay(m * step(grain(s, p.seed + 64), 0.18, 0.42), "7a7466", -0.4, 0.85, 0.42)
            box = [int(a * SIZE), int(SPARE_V * SIZE), int(b * SIZE), SIZE]
            p.weak = np.where(m > 0, 0.25 + 0.75 * cracks(s, 15, p.seed + 65, box), p.weak)
        elif name == "strap":
            p.high += m * 0.9 * np.sin(p.y * SIZE * 2 * np.pi / 6.0)
            p.shade(m * (0.5 + 0.5 * np.sin(p.y * SIZE * 2 * np.pi / 6.0)), 0.22)
            p.rough = np.where(m > 0, 0.85, p.rough)
        else:
            p.rough = np.where(m > 0, 0.48 + 0.2 * grain(s, p.seed + 66), p.rough)
            p.lay(m * step(grain(s, p.seed + 67), 0.12, 0.45), "4a3324", -0.5, 0.92, 0.75)


def rips(p, mask, seed):
    """Cloth gives along short slashes and round holes first."""
    s = (SIZE, SIZE)
    slash = np.maximum(noise(s, 3, 16, seed), noise(s, 15, 3, seed + 1))
    holes = noise(s, 9, seed=seed + 2)
    weak = 1 - np.clip(np.maximum(step(slash, 0.20, 0.50), step(holes, 0.28, 0.55)), 0, 1)
    p.weak = np.where(mask > 0, np.clip(weak + 0.15, 0, 1), p.weak)


def paint_police(torso, folder):
    p = Paint("20242b", 0.92, 11)
    turn, height, on = place(torso, p)
    arm = torso.arm
    m = on.astype(float)
    weave(p, m, 3.0, 0.5)
    size = 0.16
    # Webbing across the front and back, sewn down every few centimeters.
    front = (1 - step(np.abs(turn), 0.80, 0.84))
    rear = step(np.abs(turn), np.pi - 0.84, np.pi - 0.80)
    for k in range(7):
        y = arm - 0.335 + k * 0.038
        band = m * line(height, y, 0.0115, 0.0012)
        p.lay(band * (front * (k < 4) + rear * (k < 5) + (1 - front) * (1 - rear) * (k < 6)), "2b3038", 1.6)
        p.shade(m * line(height, y - 0.0145, 0.0012, 0.002), 0.45)
        tack = np.abs((turn * size / 0.038) % 1 - 0.5) > 0.455
        p.high -= band * tack * 2.2
        p.shade(band * tack, 0.4)
    # Seams round the plate pockets.
    for edge in (0.80, np.pi - 0.80):
        p.high -= m * line(np.abs(turn), edge, 0.010, 0.02) * 2.5
        p.shade(m * line(np.abs(turn), edge, 0.010, 0.03), 0.45)
    # Side straps with their hook and loop ends.
    side = m * line(np.abs(np.abs(turn) - np.pi / 2), 0.0, 0.42, 0.02)
    p.lay(side * (line(height, arm - 0.19, 0.018) + line(height, arm - 0.29, 0.018)), "2f343b", 2.0, 0.97)
    u = lambda th: ((th - SEAM) / (2 * np.pi)) % 1.0
    # Name plates: a dull panel with worn lettering.
    for th, y, wide, high in ((-0.10, arm - 0.075, 0.180, 0.052), (np.pi, arm - 0.050, 0.270, 0.080)):
        off = np.abs((turn - th + np.pi) % (2 * np.pi) - np.pi) * size
        p.lay(m * (1 - step(np.maximum(off - wide * 0.5, np.abs(height - y) - high * 0.5), 0, 0.002)), "15181d", 1.8, 0.88)
        p.words("POLICE", (u(th), v_of(torso, y)), wide * 0.86 / size / (2 * np.pi), "a9a89c", 1.0)
    # Rounds it has already stopped.
    dice = np.random.default_rng(4)
    for th, y in zip(dice.uniform(-0.6, 0.6, 5), dice.uniform(arm - 0.26, arm - 0.03, 5)):
        gap = np.hypot((turn - th) * size, height - y)
        p.lay(m * (1 - step(gap, 0.0035, 0.007)), "0b0b0c", -5.0, 0.9)
        p.lay(m * line(gap, 0.010, 0.003, 0.004), "4c4a42", 0.8, None, 0.5)
    patches(p, "23272e", "191b1e", "26292e", "57554f")
    rips(p, m, 31)
    p.finish(0.02, 0.24).save(folder, "police")


def paint_riot(torso, folder):
    p = Paint("191b1e", 0.70, 51)
    turn, height, on = place(torso, p)
    arm = torso.arm
    m = on.astype(float)
    s = (SIZE, SIZE)
    # Hard shell chest and back, padded cloth at the sides and between the ribs.
    hard = m * np.maximum(1 - step(np.abs(turn), 0.76, 0.80), step(np.abs(turn), np.pi - 0.86, np.pi - 0.82))
    p.lay(m * (1 - hard), "22252a", 0, 0.93)
    weave(p, m * (1 - hard), 3.0, 0.5)
    p.lay(hard, "1d1f22", 1.5, 0.50)
    scratch = np.clip(noise(s, 11, 0.8, 71) - 0.28, 0, 1) + np.clip(noise(s, 0.9, 13, 72) - 0.32, 0, 1)
    p.lay(hard * np.clip(scratch * 4, 0, 1), "8a867d", -0.9, 0.8, 0.55)
    p.lay(hard * step(grain(s, 73), 0.20, 0.45), "6d675a", -0.4, 0.85, 0.45)
    for k in range(5):
        y = arm - 0.21 - k * 0.052
        p.high -= hard * line(height, y, 0.003, 0.004) * 4.0
        p.shade(hard * line(height, y, 0.004, 0.006), 0.6)
    p.shade(hard * line(np.abs(turn), 0.78, 0.02, 0.03), 0.6)
    p.high -= hard * line(turn, 0.0, 0.018, 0.02) * (height > arm - 0.20) * 4.0
    p.shade(hard * line(turn, 0.0, 0.022, 0.03) * (height > arm - 0.20), 0.6)
    # Rivets.
    for th in (-0.66, 0.66, np.pi - 0.72, -np.pi + 0.72):
        for y in (arm - 0.035, arm - 0.175):
            gap = np.hypot((turn - th) * 0.16, height - y)
            p.lay(m * (1 - step(gap, 0.0055, 0.007)), "68655d", 3.0, 0.5)
    for th, y, wide in ((np.pi, arm - 0.095, 0.205), (-0.40, arm - 0.080, 0.085)):
        p.words("POLICE", (((th - SEAM) / (2 * np.pi)) % 1.0, v_of(torso, y)), wide / 0.16 / (2 * np.pi), "94938a", 1.0)
    for y in (arm - 0.16, arm - 0.27):
        p.lay(m * (1 - hard) * line(height, y, 0.020), "30343a", 2.2, 0.95)
    patches(p, "1c1f23", "202326", "26292d", "5a5852")
    box = [0, 0, SIZE, int(SHELL_V * SIZE)]
    shell = 0.25 + 0.75 * cracks(s, 60, 81, box)
    rips(p, m, 83)
    p.weak = np.where(hard > 0.5, shell, p.weak)
    p.finish(-0.01, 0.20).save(folder, "riot")


def paint_fire(torso, folder):
    p = Paint("5e4e34", 0.95, 91)
    turn, height, on = place(torso, p)
    arm = torso.arm
    m = on.astype(float)
    sleeve_part = ((p.y >= SLEEVE_V[0]) & (p.y < SPARE_V)).astype(float)
    cloth = m + sleeve_part
    weave(p, cloth, 4.0, 0.6)
    s = (SIZE, SIZE)

    def trim(where, at, middle):
        # Lime tape gone grey with soot, around one dull silver stripe.
        p.lay(where * line(at, middle, 0.0260, 0.0012), "66653f", 1.4, 0.75)
        p.lay(where * line(at, middle, 0.0110, 0.0010), "74756f", 0.4, 0.42)
        for edge in (-0.0245, 0.0245):
            p.shade(where * line(at, middle + edge, 0.0010, 0.001), 0.5)
    trim(m, height, arm - 0.150)
    trim(m, height, arm - 0.560)
    # Sleeves run left to right in the texture, shoulder first.
    along = (p.x % 0.5) / 0.5
    trim(sleeve_part, along * 0.45, 0.225)
    trim(sleeve_part, along * 0.45, 0.405)
    # The front closes under a flap.
    flap = np.abs(turn - 0.10)
    p.shade(m * line(flap, 0.225, 0.012, 0.03), 0.55)
    p.high -= m * line(flap, 0.225, 0.010, 0.012) * 3.0
    for edge in (0.205, 0.195):
        stitch = (np.sin(height * 2 * np.pi / 0.006) > -0.2)
        p.lay(m * line(flap, edge, 0.003, 0.004) * stitch, "9b8a62", 0.6, None, 0.6)
    # Leather at the shoulders and cuffs, seams at the yoke.
    p.lay(m * step(height, arm + 0.030, arm + 0.038), "2a231c", 1.0, 0.72)
    p.lay(sleeve_part * step(along, 0.945, 0.955), "2a231c", 1.0, 0.72)
    p.high -= cloth * line(height, arm + 0.030, 0.002, 0.003) * 2.0 * m
    # Soot, heaviest low down and on the forearms.
    soot = np.clip(0.50 + grain(s, 95) * 0.9 + 0.55 * step(-height, -(arm - 0.30), -(arm - 0.66)) * m + 0.4 * step(along, 0.45, 0.95) * sleeve_part, 0, 1)
    p.lay(cloth * soot, "1d1915", 0, 0.97, 0.62)
    scorch = step(grain(s, 97), 0.26, 0.55)
    p.lay(cloth * scorch, "120f0d", -0.8, 0.98, 0.75)
    # Lettering across the back.
    p.words("FIRE", (((np.pi - SEAM) / (2 * np.pi)) % 1.0, v_of(torso, arm - 0.055)), 0.165 / 0.16 / (2 * np.pi), "8b8a63", 1.0)
    patches(p, "56472f", "231c18", "17130f", "62532f")
    # The helmet is black leather. The shield keeps a little brass.
    rips(p, cloth, 99)
    p.finish(0.0, 0.10).save(folder, "fire")


def paint_hivis(torso, folder):
    # Road orange after weeks outdoors, with reflective tape that no longer shines.
    p = Paint("83401f", 0.92, 131)
    turn, height, on = place(torso, p)
    arm = torso.arm
    m = on.astype(float)
    weave(p, m, 4.0, 0.4)

    def tape(where, at, middle):
        p.lay(where * line(at, middle, 0.0290, 0.0012), "6f6c3a", 1.0, 0.85)
        p.lay(where * line(at, middle, 0.0190, 0.0010), "7f807a", 0.6, 0.50)
    # Two braces over the shoulders, and two rings below them.
    side = np.abs(np.abs((np.abs(turn) - np.pi / 2)) - 0.86) * 0.16
    tape(m * (height > arm - 0.20), side, 0.0)
    for y in (arm - 0.215, arm - 0.335):
        tape(m, height, y)
    p.lay(m * line(height, torso.height[-1], 0.004), "5c3420", 1.0)
    fade = np.clip(grain((SIZE, SIZE), 135) + 0.1, 0, 1)
    p.lay(m * fade, "8a6546", 0, None, 0.45)
    patches(p, "7a3c20", "1d1f21", "6b6a5c", "77766f")
    rips(p, m, 137)
    p.finish(0.02, 0.50).save(folder, "hivis")


def paint_ranger(torso, folder):
    p = Paint("49452f", 0.93, 151)
    turn, height, on = place(torso, p)
    arm = torso.arm
    m = on.astype(float)
    weave(p, m, 4.0, 0.6)
    # Double-stitched yoke, side seams and a zip that is long gone.
    for y in (arm - 0.010, arm - 0.016):
        p.lay(m * line(height, y, 0.0012, 0.001) * (np.sin(turn * 160) > -0.2), "7d7a58", 0.6)
    p.high -= m * line(height, arm - 0.004, 0.003, 0.003) * 3.0
    p.shade(m * line(height, arm - 0.004, 0.004, 0.006), 0.4)
    p.shade(m * line(np.abs(turn), np.pi / 2, 0.012, 0.03), 0.4)
    p.lay(m * line(np.abs(turn), 0.10, 0.035, 0.01), "33331f", 0.8)
    p.words("RANGER", (((np.pi - SEAM) / (2 * np.pi)) % 1.0, v_of(torso, arm - 0.070)), 0.215 / 0.16 / (2 * np.pi), "b3ab84", 1.0)
    patches(p, "44402b", "7a6545", "3a2718", "8a7440")
    rips(p, m, 157)
    p.finish(0.02, 0.26).save(folder, "ranger")


def paint_visor(folder):
    """Clear plate: scuffs, dried spatter and one spread of cracks, with how opaque each is."""
    n = 512
    y, x = np.mgrid[0:n, 0:n] / n
    haze = 0.10 + 0.10 * np.clip(grain((n, n), 7) + 0.2, 0, 1)
    scratch = np.clip(noise((n, n), 14, 0.7, 8) - 0.30, 0, 1) * 2.2
    web = np.zeros((n, n))
    turn, far = np.arctan2(y - 0.55, x - 0.30), np.hypot(x - 0.30, y - 0.55)
    dice = np.random.default_rng(9)
    for a in np.linspace(-np.pi, np.pi, 13)[:-1] + dice.uniform(-0.2, 0.2, 12):
        off = np.abs((turn - a - 0.25 * np.sin(far * 23 + a * 3) + np.pi) % (2 * np.pi) - np.pi) * far
        web = np.maximum(web, (1 - step(off, 0.0014, 0.004)) * (far < dice.uniform(0.2, 0.5)))
    for r in (0.05, 0.10, 0.17):
        web = np.maximum(web, (1 - step(np.abs(far - r * (1 + 0.12 * np.sin(turn * 6))), 0.001, 0.003)) * 0.8)
    edge = 1 - step(np.minimum.reduce([x, 1 - x, y, 1 - y]), 0.010, 0.022)
    gore = step(noise((n, n), 7, seed=12) * np.clip(grain((n, n), 13) + 0.45, 0, 1), 0.20, 0.30)
    rgb = np.ones((n, n, 3)) * color("8b9190")
    alpha = np.clip(haze + scratch * 0.35, 0, 0.5)
    for mask, tint, solid in ((web, "c9ccca", 0.72), (edge, "17191b", 0.95), (gore, "3a100c", 0.80)):
        rgb = rgb * (1 - mask[..., None]) + color(tint) * mask[..., None]
        alpha = np.maximum(alpha, mask * solid)
    image = np.concatenate([rgb, alpha[..., None]], -1)
    Image.fromarray((image * 255).round().astype(np.uint8), "RGBA").save(folder / "visor_paint.webp", quality=90, method=6, exact=True)


def save(folder, title, body, pieces):
    made = join(pieces)
    data = {
        "bones": body.skeleton,
        "binds": body.names,
        "surfaces": [{
            "p": made["p"].round(5).ravel().tolist(), "n": made["n"].round(4).ravel().tolist(), "uv": made["uv"].round(5).ravel().tolist(),
            "b": made["b"].ravel().tolist(), "w": made["w"].round(4).ravel().tolist(), "i": made["i"].ravel().tolist(),
        }],
    }
    (folder / f"{title}.json").write_text(json.dumps(data))
    print(f"{title}: {len(made['i'])} triangles")


# Which body wears what. The game keeps the same list in zombie_gear.gd.
WEARERS = {"police": (police, ["office", "shambler"]), "riot": (riot, ["runner"]), "fire": (fire, ["shambler"]),
           "hivis": (hivis, ["shambler", "jogger"]), "ranger": (ranger, ["office", "woman"])}


def main():
    source, folder = Path(sys.argv[1]), Path(sys.argv[2])
    folder.mkdir(parents=True, exist_ok=True)
    wanted = sys.argv[3:] or [*WEARERS, "visor"]
    for kind, (tailor, people) in WEARERS.items():
        if kind not in wanted:
            continue
        for who in people:
            body = Body(source / f"{who}.json")
            for part, pieces in tailor(body).items():
                save(folder, f"{kind}_{who}_{part}", body, pieces)
    office, runner, shambler = (Body(source / f"{n}.json") for n in ("office", "runner", "shambler"))
    paints = {
        "police": lambda: paint_police(Torso(office, office.at["upperarm_l"][1] - 0.52), folder),
        "riot": lambda: paint_riot(Torso(runner, runner.at["upperarm_l"][1] - 0.52), folder),
        "fire": lambda: paint_fire(Torso(shambler, shambler.at["upperarm_l"][1] - 0.66, rise=70.0, rows=(36, 22)), folder),
        "hivis": lambda: paint_hivis(Torso(shambler, shambler.at["upperarm_l"][1] - 0.52), folder),
        "ranger": lambda: paint_ranger(Torso(office, office.at["upperarm_l"][1] - 0.52), folder),
        "visor": lambda: paint_visor(folder),
    }
    for kind in wanted:
        paints[kind]()


if __name__ == "__main__":
    main()
