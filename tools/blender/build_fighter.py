"""Builds the low-poly fighter model (rigid segments) and exports it as glTF.

Run headless (Blender 4.2+ / 5.x):
    blender --background --factory-startup --python tools/blender/build_fighter.py -- \
        [char=brawler|bulk|titan|sprite|dragon|dragon_<style>] [out=assets/models/fighter_<char>.glb]
        [preview=<dir>]
    (dragon_<style>: one story general's body, DRAGON_STYLES.)

One body per `char` (BUILDERS), all on the same rig and palette slots; a
character picks its file with CharacterDef.model_path (empty = the Brawler).

One mesh object per FighterVisual joint, named after it (torso, head, sh_l,
el_l, hip_l, kn_l, ...), its origin on the joint pivot and parented like the
visual's rig, so the game can rebuild the pose rig from the file and merge
the parts into one rigidly skinned mesh (every vertex follows one bone).
Extra parts: `pelvis` (on the hips, no rotation of its own) and, optional,
`belly` (unit sphere, scaled per character by CharacterDef.belly_radius; no
body has one now).

Colours are palette slots, not textures: every vertex's UV.x is the slot
centre ((slot + 0.5) / PALETTE_SIZE). The game's toon shader looks the slot
up in a per-fighter colour array, so team colours are a shader parameter.
Materials are exported only so a viewer (and `preview=`) shows colours.

Coordinates below are Godot's (x right, y up, forward = -z, metres),
converted to Blender's z-up on vertex creation; the glTF exporter's +Y up
conversion turns them back exactly.

Proportions: chunky heroic (big chest, fists and boots, small head).
The game scales every model by CharacterDef.body_scale, so a body made for
a wide character (Bulk) is written narrower where it should not widen
(head, fists, feet): see BULK_SCALE. A small one (Sprite) draws them
a little larger: SPRITE_GROW. A tall one (Titan) gets its head and
fists shrunk on every axis: see TITAN_SCALE.
"""

import math
import os
import re
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

# --- palette slots (keep in sync with presentation/fighter/fighter_model.gd) ---
PALETTE_SIZE = 8
PRIMARY, PRIMARY_DARK, SKIN, CLOTH, TRIM, HAIR, GOLD, SOLE = range(8)
# Preview colours only (the game assigns its own per fighter).
PREVIEW = {
    PRIMARY: (0.80, 0.40, 0.20), PRIMARY_DARK: (0.42, 0.18, 0.08), SKIN: (0.93, 0.74, 0.58),
    CLOTH: (0.16, 0.17, 0.24), TRIM: (0.95, 0.93, 0.86), HAIR: (0.07, 0.06, 0.08),
    GOLD: (0.95, 0.72, 0.20), SOLE: (0.22, 0.20, 0.20),
}

# --- joint layout: name -> (parent, pivot relative to the parent) ----------------
# Mirrors FighterVisual's rig (pelvis 0.95 m up; waist "torso" + "chest";
# shoulders, elbows, wrists; hips, knees, ankles: CHEST_AT, HEAD_AT,
# SHOULDER_AT, WRIST_AT, ANKLE_AT there).
CHEST = (0.0, 0.30, 0.0)
SHOULDER = (0.29, 0.28, 0.0)
WRIST = (0.0, -0.22, 0.0)
ANKLE = (0.0, -0.42, 0.0)
JOINTS = {
    "pelvis": (None, (0.0, 0.95, 0.0)),
    "torso": ("pelvis", (0.0, 0.0, 0.0)),
    "chest": ("torso", CHEST),
    "head": ("chest", (0.0, 0.38, 0.0)),
    "belly": ("torso", (0.0, 0.0, 0.0)),
}
for _side, _sfx in ((-1.0, "_l"), (1.0, "_r")):
    JOINTS["sh" + _sfx] = ("chest", (SHOULDER[0] * _side, SHOULDER[1], 0.0))
    JOINTS["el" + _sfx] = ("sh" + _sfx, (0.0, -0.32, 0.0))
    JOINTS["wr" + _sfx] = ("el" + _sfx, WRIST)
    JOINTS["hip" + _sfx] = ("pelvis", (0.12 * _side, 0.0, 0.0))
    JOINTS["kn" + _sfx] = ("hip" + _sfx, (0.0, -0.46, 0.0))
    JOINTS["an" + _sfx] = ("kn" + _sfx, ANKLE)

# Dragon tail: 5 chained bones out the back of the pelvis (keep in sync with
# FighterVisual.TAIL_JOINTS / TAIL_PIVOTS). Only dragon bodies carry these parts.
TAIL_JOINTS = ("tail_1", "tail_2", "tail_3", "tail_4", "tail_5")
TAIL_POINTS = (
    (0.0, -0.02, 0.12),
    (0.0, -0.16, 0.36),
    (0.0, -0.38, 0.56),
    (0.0, -0.62, 0.70),
    (0.0, -0.80, 0.86),
)
TAIL_PARENTS = {TAIL_JOINTS[0]: ("pelvis", TAIL_POINTS[0])}
for _i in range(1, len(TAIL_JOINTS)):
    _prev, _cur = TAIL_POINTS[_i - 1], TAIL_POINTS[_i]
    TAIL_PARENTS[TAIL_JOINTS[_i]] = (
        TAIL_JOINTS[_i - 1],
        (_cur[0] - _prev[0], _cur[1] - _prev[1], _cur[2] - _prev[2]),
    )


def gd(v):
    """Godot (x, y, z) -> Blender (x, -z, y)."""
    return Vector((v[0], -v[2], v[1]))


# --- armour pieces the game can hide (the Bulwark's plates) --------------------
# A primitive drawn inside `armour(part, PIECE_*)` carries the piece in its
# UV.y (0.5 + step * piece; 0.5 = not a piece; the glTF export flips V, so
# the game reads |UV.y - 0.5|). FighterModel / toon.gdshader discard a piece
# the sim says is broken. Keep in sync with Fighter.PIECE_* (+ 1).
PIECE_UV_STEP = 0.1
PIECE_HELM, PIECE_BREAST, PIECE_GREAVES = 1, 2, 3
# The Warden's body (FighterVisual._update_shield): its shield and two cracks.
PIECE_SHIELD, PIECE_CRACK_1, PIECE_CRACK_2 = 1, 2, 3


class armour:
    """`with armour(part, PIECE_HELM): part.blob(...)` tags those primitives."""

    def __init__(self, part, piece):
        self.part, self.piece = part, piece

    def __enter__(self):
        self.part.piece = self.piece
        return self.part

    def __exit__(self, *exc):
        self.part.piece = 0
        return False


class scaled:
    """`with scaled(part, (x, y, z)):` multiplies those primitives' coordinates
    about the part's pivot (to undo a body_scale, or draw a part bigger)."""

    def __init__(self, part, grow):
        self.part, self.grow = part, grow

    def __enter__(self):
        self.part.grow = self.grow
        return self.part

    def __exit__(self, *exc):
        self.part.grow = (1.0, 1.0, 1.0)
        return False


def _pow(v, e):
    """|v|^e keeping the sign (superellipse)."""
    return math.copysign(abs(v) ** e, v)


class Part:
    """Accumulates primitives for one joint's mesh."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.piece = 0  # armour piece tag for the next primitives (see PIECE_*)
        self.grow = (1.0, 1.0, 1.0)  # see `scaled`

    def _finish(self, verts, faces, slot, smooth):
        gx, gy, gz = self.grow
        bv = [self.bm.verts.new(gd((x * gx, y * gy, z * gz))) for x, y, z in verts]
        for f in faces:
            face = self.bm.faces.new([bv[i] for i in f])
            face.smooth = smooth
            face.material_index = slot
            for loop in face.loops:
                loop[self.uv].uv = ((slot + 0.5) / PALETTE_SIZE, 0.5 + PIECE_UV_STEP * self.piece)

    def frustum(self, y0, y1, bottom, top, slot, offset=(0.0, 0.0, 0.0), smooth=False):
        """Tapered box from y0 to y1; bottom/top = (width, depth)."""
        ox, oy, oz = offset
        verts = []
        for y, (w, d) in ((y0, bottom), (y1, top)):
            for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                verts.append((ox + sx * w / 2, oy + y, oz + sz * d / 2))
        faces = [(0, 1, 2, 3)[::-1], (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        self._finish(verts, faces, slot, smooth)

    def box(self, center, size, slot, smooth=False):
        cx, cy, cz = center
        w, h, d = size
        self.frustum(-h / 2, h / 2, (w, d), (w, d), slot, (cx, cy, cz), smooth)

    def prism(self, p0, p1, r0, r1, slot, sides=6, smooth=True, cap=True, squash=1.0, twist=0.0):
        """Tapered n-gon prism from p0 (radius r0) to p1 (radius r1).
        squash scales the cross-section depth (z of the local frame)."""
        a, b = Vector(p0), Vector(p1)
        axis = (b - a).normalized()
        ref = Vector((0, 0, 1)) if abs(axis.z) < 0.9 else Vector((1, 0, 0))
        u = axis.cross(ref).normalized()
        v = axis.cross(u).normalized()
        verts = []
        for c, r in ((a, r0), (b, r1)):
            for i in range(sides):
                t = math.tau * i / sides + twist
                p = c + (u * math.cos(t) + v * math.sin(t) * squash) * r
                verts.append(tuple(p))
        faces = []
        for i in range(sides):
            j = (i + 1) % sides
            faces.append((i, j, sides + j, sides + i))
        if cap:
            faces.append(tuple(range(sides))[::-1])
            faces.append(tuple(range(sides, 2 * sides)))
        # Winding: make faces point away from the axis.
        self._finish(verts, faces, slot, smooth)

    def cone(self, base, tip, r, slot, sides=4):
        a, b = Vector(base), Vector(tip)
        axis = (b - a).normalized()
        ref = Vector((0, 0, 1)) if abs(axis.z) < 0.9 else Vector((1, 0, 0))
        u = axis.cross(ref).normalized()
        v = axis.cross(u).normalized()
        verts = [tuple(a + (u * math.cos(math.tau * i / sides) + v * math.sin(math.tau * i / sides)) * r)
                 for i in range(sides)]
        verts.append(tuple(b))
        faces = [(i, (i + 1) % sides, sides) for i in range(sides)]
        faces.append(tuple(range(sides))[::-1])
        self._finish(verts, faces, slot, False)

    def blob(self, center, radii, slot, subdiv=1, smooth=True):
        """Low-poly ellipsoid (icosphere)."""
        tmp = bmesh.new()
        bmesh.ops.create_icosphere(tmp, subdivisions=subdiv, radius=1.0)
        verts = [(center[0] + v.co.x * radii[0], center[1] + v.co.y * radii[1],
                  center[2] + v.co.z * radii[2]) for v in tmp.verts]
        faces = [tuple(v.index for v in f.verts) for f in tmp.faces]
        tmp.free()
        self._finish(verts, faces, slot, smooth)

    def loft(self, rings, slot, sides=12, square=1.0, smooth=True, caps=True, at_x=0.0):
        """Skin over stacked oval rings (y, half width, half depth, z centre),
        bottom to top; `square` < 1 squares the ovals off. `caps=False` leaves
        the ends open (hidden inside another shape). `at_x`: their x centre."""
        verts = []
        for y, w, d, z in rings:
            for i in range(sides):
                t = math.tau * (i + 0.5) / sides
                verts.append((at_x + w * _pow(math.sin(t), square), y, z - d * _pow(math.cos(t), square)))
        faces = []
        for r in range(len(rings) - 1):
            for i in range(sides):
                j = (i + 1) % sides
                a, b = r * sides, (r + 1) * sides
                faces.append((a + i, a + j, b + j, b + i))
        self._finish(verts, faces, slot, smooth)
        if not caps:
            return
        last = (len(rings) - 1) * sides
        self._caps(verts, [tuple(range(sides))[::-1], tuple(range(last, last + sides))], slot)

    def _caps(self, verts, caps, slot):
        """Flat end faces with their own vertices, so the sides stay smooth."""
        for cap in caps:
            self._finish([verts[i] for i in cap], [tuple(range(len(cap)))], slot, False)

    def shell(self, rings, slot, segments=12, thick=0.012, span=None):
        """Open garment: a sheet `thick` deep round the back, over rings (y,
        half width, half depth, z centre, half the front opening in metres).
        With `span`, only a strip that wide along both edges of the opening."""
        arcs = []  # per strip: (start, end) angle of each ring, 0 = straight ahead
        full = [(math.asin(o / w), math.tau - math.asin(o / w)) for _y, w, _d, _z, o in rings]
        if span is None:
            arcs.append(full)
        else:
            wide = [span / w for _y, w, _d, _z, _o in rings]
            arcs.append([(a, a + s) for (a, _b), s in zip(full, wide)])
            arcs.append([(b - s, b) for (_a, b), s in zip(full, wide)])
        n = segments + 1
        for arc in arcs:
            verts = []
            for inset in (0.0, thick):
                for (y, w, d, z, _o), (a, b) in zip(rings, arc):
                    for i in range(n):
                        t = a + (b - a) * i / segments
                        verts.append(((w - inset) * math.sin(t), y, z - (d - inset) * math.cos(t)))
            inner = len(rings) * n
            faces = []
            for r in range(len(rings) - 1):
                for i in range(segments):
                    q = (r * n + i, r * n + i + 1, (r + 1) * n + i + 1, (r + 1) * n + i)
                    faces.append(q)
                    if r == 0:  # the lining shows at the hem only
                        faces.append(tuple(k + inner for k in q[::-1]))
                for i in (0, segments):  # the opening's edges
                    faces.append((r * n + i, (r + 1) * n + i, (r + 1) * n + i + inner, r * n + i + inner))
            for r in (0, len(rings) - 1):  # hem and collar edges
                for i in range(segments):
                    k = r * n + i
                    faces.append((k, k + 1, k + 1 + inner, k + inner))
            self._finish(verts, faces, slot, True)

    def strap(self, rings, path, slot, lift=0.012):
        """Flat band lying `lift` off a lofted body: `rings` as in `loft`, `path`
        of (angle in degrees, 0 = front and 90 = +x; y; height of the band; and,
        optional, its own lift)."""
        verts = []
        for deg, y, tall, *own in path:
            t = math.radians(deg)
            off = own[0] if own else lift
            for h, out in ((-0.5, 0.0), (-0.5, off), (0.5, off), (0.5, 0.0)):
                verts.append(on_body(rings, y + h * tall, t, out))
        faces = [(0, 1, 2, 3)]
        for k in range(len(path) - 1):
            a, b = 4 * k, 4 * (k + 1)
            faces += [(a + i, a + i + 1, b + i + 1, b + i) for i in range(3)]
        last = 4 * (len(path) - 1)
        faces.append((last + 3, last + 2, last + 1, last))
        self._finish(verts, faces, slot, False)

    def rag_cap(self, center, radii, slot, side, sides=12, rag=True):
        """Torn sleeve: the top of an ellipsoid, its lower edge in points
        (`rag=False`: a clean edge, for a sleeve or a shoulder plate)."""
        rows = (0.35, 0.8, 1.2)  # polar angle (rad) of each full ring
        verts = [(center[0], center[1] + radii[1], center[2])]
        for row in rows + (None,):
            for i in range(sides):
                t = math.tau * i / sides
                p = row if row is not None else 1.65 if not rag else (1.95 if i % 2 else 1.5)
                verts.append((center[0] + side * radii[0] * math.sin(p) * math.cos(t), center[1] + radii[1] * math.cos(p),
                              center[2] + radii[2] * math.sin(p) * math.sin(t)))
        faces = [(0, 1 + i, 1 + (i + 1) % sides) for i in range(sides)]
        for r in range(len(rows)):
            for i in range(sides):
                j = (i + 1) % sides
                a, b = 1 + r * sides, 1 + (r + 1) * sides
                faces.append((a + i, a + j, b + j, b + i))
        self._finish(verts, faces, slot, True)

    def to_object(self, materials):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        for m in materials:
            me.materials.append(m)
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def on_body(rings, y, t, lift=0.0):
    """Point `lift` outside a lofted body's surface at height y, angle t (rad)."""
    lo, hi = rings[0], rings[-1]
    for a, b in zip(rings, rings[1:]):
        if a[0] <= y <= b[0]:
            lo, hi = a, b
            break
    k = min(max((y - lo[0]) / (hi[0] - lo[0]), 0.0), 1.0)
    w, d, z = (lo[i] + (hi[i] - lo[i]) * k for i in (1, 2, 3))
    return ((w + lift) * math.sin(t), y, z - (d + lift) * math.cos(t))


# --- shared by the roster ------------------------------------------------------------

def _face(h, jaw=1.0):
    """Skull and jaw. A generic face on purpose, no features: one dark brow
    line for the eyes. `jaw` widens the lower half."""
    h.loft([(-0.012, 0.050 * jaw, 0.052, -0.045), (0.02, 0.072 * jaw, 0.080, -0.032),
            (0.07, 0.098 * (1.0 + (jaw - 1.0) * 0.6), 0.108, -0.014),
            (0.13, 0.112, 0.122, 0.0), (0.19, 0.110, 0.120, 0.004), (0.245, 0.070, 0.080, 0.01)],
           SKIN, sides=10)
    h.box((0.0, 0.122, -0.108), (0.124, 0.024, 0.034), HAIR)
    for side in (-1.0, 1.0):
        h.blob((0.112 * side, 0.105, 0.008), (0.020, 0.036, 0.026), SKIN)      # ears


def _hand(w, side, glove):
    """Fist in a fingerless glove, from the wrist pivot."""
    w.loft([(-0.150, 0.098, 0.088, 0.0), (-0.115, 0.112, 0.098, 0.0), (-0.060, 0.108, 0.094, 0.0),
            (0.015, 0.070, 0.070, 0.0)], glove, sides=10, square=0.6)
    for i in range(4):  # the fist's fingers, out of the glove
        x = (-0.0735 + 0.049 * i)
        w.box((x, -0.150, -0.010), (0.045, 0.080, 0.150 - 0.012 * abs(i - 1.5)), SKIN)
    w.prism((-0.088 * side, -0.070, -0.070), (-0.020 * side, -0.142, -0.096), 0.030, 0.024, SKIN, sides=5)  # thumb


def _hand_band(w, slot):
    """Band round the glove, behind the knuckles."""
    w.loft([(-0.108, 0.117, 0.103, 0.0), (-0.072, 0.116, 0.102, 0.0)], slot, sides=10, square=0.6)


def _boot(ft, upper, toe):
    """Boot from the ankle pivot (ANKLE below the knee)."""
    ft.loft([(-0.045, 0.102, 0.152, -0.055), (0.00, 0.098, 0.140, -0.050), (0.035, 0.084, 0.108, -0.026),
             (0.070, 0.076, 0.084, -0.002)], upper, sides=10, square=0.75, caps=False)
    ft.loft([(-0.045, 0.106, 0.060, -0.152), (0.005, 0.098, 0.048, -0.148)], toe, sides=8, square=0.7)  # toe cap
    # Sole (floor at -0.0725): a rectangle with cut corners, because the leg IK
    # finds the floor from the few points of FighterModel.SUPPORT_DIRS, which
    # miss a round one's lowest point (fighter_feet_test).
    ft.loft([(-0.0725, 0.104, 0.154, -0.055), (-0.038, 0.106, 0.156, -0.055)], SOLE, sides=8, square=0.18)


# --- the Brawler -------------------------------------------------------------------
# Street martial artist and the game's face: tall spiky hair over a knotted
# headband, a torn sleeveless jacket hanging open on a bare chest and abs, a
# knotted sash, baggy pants tucked into boots. His right arm is the Dragon
# Hand: a gold scaled gauntlet with a clawed knuckle guard; the left is only
# wrapped. The camera is mostly behind him, so the back carries the three claw
# marks, the sash and the headband's tails.
#
# The trunk is nested shells, so nothing pokes through anything: skin rings
# (BRAWLER_WAIST on the torso, BRAWLER_CHEST on the chest), the jacket a set
# gap outside them. The waist ends in a dome round the chest pivot and the
# pants in a ball round the hips, so a lean or a twist slides one inside the
# other (tests/body_clip_test).

# (y, half width, half depth, z) from the waist pivot.
BRAWLER_WAIST = ((-0.02, 0.160, 0.122, 0.0), (0.08, 0.166, 0.126, 0.0), (0.18, 0.168, 0.128, 0.0),
                 (0.27, 0.172, 0.132, 0.0), (0.34, 0.150, 0.116, 0.0), (0.38, 0.09, 0.07, 0.0))
# The same from the chest pivot.
BRAWLER_CHEST = ((0.00, 0.190, 0.148, 0.004), (0.09, 0.222, 0.156, 0.004), (0.20, 0.268, 0.168, 0.004),
                 (0.29, 0.262, 0.158, 0.006), (0.35, 0.185, 0.116, 0.010), (0.385, 0.09, 0.085, 0.010))
# Jacket: (y, half width, half depth, z, half the front opening in metres).
BRAWLER_JACKET = ((-0.075, 0.232, 0.190, 0.004, 0.125), (0.00, 0.224, 0.184, 0.006, 0.118),
                  (0.09, 0.252, 0.192, 0.004, 0.108), (0.20, 0.302, 0.204, 0.004, 0.098),
                  (0.29, 0.300, 0.194, 0.006, 0.088), (0.355, 0.215, 0.150, 0.010, 0.080),
                  (0.395, 0.125, 0.112, 0.016, 0.076))


def _spike(part, base, tip, r, slot, bend=(0.0, 0.0, 0.0), sides=5):
    """Curved hair spike: a tapered tube to a point, its middle pushed by `bend`."""
    mid = tuple(base[k] + (tip[k] - base[k]) * 0.5 + bend[k] for k in range(3))
    part.prism(base, mid, r, r * 0.68, slot, sides=sides, smooth=False, cap=False)
    part.cone(mid, tip, r * 0.68, slot, sides=sides)


def _brawler_head(h):
    _face(h)
    h.loft([(0.150, 0.121, 0.131, 0.002), (0.190, 0.121, 0.131, 0.004)], TRIM, sides=12)  # headband
    h.blob((0.0, 0.165, 0.135), (0.030, 0.024, 0.020), TRIM)                    # its knot
    for side, low in ((-1.0, -0.13), (1.0, -0.06)):  # tails down the nape
        h.prism((0.012 * side, 0.16, 0.140), (0.050 * side, 0.05, 0.165), 0.026, 0.028, TRIM, sides=4, squash=0.3)
        h.prism((0.050 * side, 0.05, 0.165), (0.070 * side, low, 0.175), 0.028, 0.018, TRIM, sides=4, squash=0.3)
    h.blob((0.0, 0.205, 0.012), (0.124, 0.080, 0.130), HAIR)                    # hair under the spikes
    for base, tip, r, bend in (
            ((0.0, 0.225, -0.060), (0.030, 0.335, -0.155), 0.058, (0.0, 0.030, 0.0)),   # quiff over the brow
            ((-0.060, 0.220, -0.055), (-0.105, 0.300, -0.140), 0.048, (0.0, 0.022, 0.0)),
            ((0.065, 0.220, -0.050), (0.135, 0.290, -0.110), 0.046, (0.0, 0.022, 0.0)),
            ((0.0, 0.240, 0.010), (-0.020, 0.365, 0.020), 0.066, (0.0, 0.0, 0.015)),    # crown
            ((-0.075, 0.215, 0.010), (-0.185, 0.310, 0.030), 0.054, (0.0, 0.020, 0.0)),
            ((0.075, 0.215, 0.010), (0.185, 0.310, 0.030), 0.054, (0.0, 0.020, 0.0)),
            ((0.0, 0.225, 0.070), (0.015, 0.325, 0.150), 0.060, (0.0, 0.020, 0.0)),     # back of the head
            ((-0.070, 0.200, 0.065), (-0.150, 0.250, 0.145), 0.050, (0.0, 0.015, 0.0)),
            ((0.070, 0.200, 0.065), (0.150, 0.250, 0.145), 0.050, (0.0, 0.015, 0.0))):
        _spike(h, base, tip, r, HAIR, bend)
    for side in (-1.0, 1.0):  # sideburns
        h.cone((0.108 * side, 0.155, -0.040), (0.104 * side, 0.060, -0.052), 0.022, HAIR)


def _brawler_arm(parts, side, sfx):
    a = parts["sh" + sfx]
    a.loft([(-0.33, 0.066, 0.066, 0.0), (-0.25, 0.082, 0.082, -0.004), (-0.17, 0.092, 0.094, -0.006),
            (-0.08, 0.104, 0.104, 0.0), (0.0, 0.100, 0.100, 0.0)], SKIN,
           sides=8, caps=False)                                                  # biceps, deltoid
    f = parts["el" + sfx]
    f.blob((0.0, 0.0, 0.0), (0.070, 0.066, 0.070), SKIN)                          # elbow: no gap when bent
    f.loft([(-0.23, 0.066, 0.066, 0.0), (-0.12, 0.092, 0.092, 0.0), (-0.05, 0.086, 0.086, 0.0),
            (0.01, 0.070, 0.070, 0.0)], SKIN, sides=8, caps=False)                          # forearm
    w = parts["wr" + sfx]  # from the wrist pivot (WRIST below the elbow)
    _hand(w, side, PRIMARY_DARK)
    if side < 0:  # wrapped arm
        f.loft([(-0.225, 0.086, 0.086, 0.0), (-0.11, 0.103, 0.103, 0.0)], TRIM, sides=8)
        for y in (-0.145, -0.190):
            f.loft([(y - 0.008, 0.103, 0.103, 0.0), (y + 0.008, 0.106, 0.106, 0.0)], PRIMARY_DARK, sides=8)
        _hand_band(w, TRIM)
        return
    # The Dragon Hand.
    f.loft([(-0.230, 0.092, 0.092, 0.0), (-0.13, 0.112, 0.112, 0.0), (-0.035, 0.110, 0.110, 0.0)], GOLD, sides=8)
    f.loft([(-0.232, 0.103, 0.103, 0.0), (-0.200, 0.108, 0.108, 0.0)], PRIMARY_DARK, sides=8)  # cuffs
    f.loft([(-0.050, 0.115, 0.115, 0.0), (-0.022, 0.118, 0.118, 0.0)], PRIMARY_DARK, sides=8)
    for i, y in enumerate((-0.17, -0.115, -0.06)):  # scale ridge down the outside, swept to the elbow
        f.cone((0.095, y, 0.0), (0.165, y + 0.085, 0.0), 0.036 - 0.003 * i, GOLD)
    w.loft([(-0.128, 0.120, 0.106, 0.0), (-0.050, 0.118, 0.104, 0.0)], GOLD, sides=10, square=0.6)  # hand plate
    for i in range(4):  # knuckle claws
        x = (-0.0735 + 0.049 * i)
        w.cone((x, -0.120, -0.090), (x, -0.180, -0.108), 0.020, GOLD)


def _brawler_leg(parts, side, sfx):
    th = parts["hip" + sfx]
    th.blob((0.0, 0.0, 0.0), (0.122, 0.115, 0.122), CLOTH)                        # hip: no gap in a kick
    th.loft([(-0.46, 0.100, 0.104, 0.0), (-0.36, 0.122, 0.126, 0.0), (-0.20, 0.128, 0.132, 0.0),
             (0.0, 0.118, 0.120, 0.0)], CLOTH, sides=8, caps=False)                         # baggy thigh
    sh = parts["kn" + sfx]
    sh.blob((0.0, 0.0, 0.0), (0.094, 0.094, 0.098), CLOTH)                        # knee
    sh.loft([(-0.300, 0.098, 0.100, 0.0), (-0.265, 0.134, 0.138, 0.0), (-0.20, 0.132, 0.136, 0.0),
             (-0.10, 0.112, 0.116, 0.0), (0.0, 0.100, 0.104, 0.0)], CLOTH, sides=8, caps=False)  # pant leg bagging over the boot
    sh.loft([(-0.420, 0.080, 0.086, 0.0), (-0.33, 0.094, 0.100, 0.0), (-0.275, 0.104, 0.110, 0.0)],
            PRIMARY, sides=8, caps=False)                                                  # boot shaft
    sh.loft([(-0.322, 0.106, 0.112, 0.0), (-0.292, 0.110, 0.116, 0.0)], TRIM, sides=8)  # boot cuff
    _boot(parts["an" + sfx], PRIMARY, PRIMARY_DARK)


def build_brawler():
    parts = {name: Part(name) for name in JOINTS if name != "belly"}

    p = parts["pelvis"]
    p.loft([(-0.150, 0.130, 0.095, 0.0), (-0.090, 0.186, 0.134, 0.0), (0.0, 0.190, 0.142, 0.0),
            (0.050, 0.172, 0.126, 0.0)], CLOTH, sides=12)                        # seat
    for x, low, w in ((-0.085, -0.27, 0.060), (-0.135, -0.20, 0.052)):  # sash tails off the left hip
        p.frustum(low, 0.02, (w * 1.2, 0.016), (w, 0.020), PRIMARY_DARK, (x, 0.0, -0.158 + 0.25 * (abs(x) - 0.085)))
        p.frustum(low - 0.004, low + 0.022, (w * 1.25, 0.022), (w * 1.25, 0.022), GOLD,
                  (x, 0.0, -0.158 + 0.25 * (abs(x) - 0.085)))                   # their gold hems

    t = parts["torso"]
    t.loft(BRAWLER_WAIST, SKIN, sides=12, caps=False)
    for y in (0.112, 0.168, 0.224):  # abs
        for side in (-1.0, 1.0):
            t.frustum(-0.024, 0.024, (0.066, 0.024), (0.066, 0.024), SKIN, (0.037 * side, y, -0.119), smooth=True)
    t.loft([(0.0, 0.202, 0.154, 0.0), (0.022, 0.208, 0.160, 0.0), (0.068, 0.200, 0.153, 0.0),
            (0.085, 0.186, 0.142, 0.0)], PRIMARY_DARK, sides=12)                 # sash
    t.loft([(0.036, 0.210, 0.162, 0.0), (0.050, 0.209, 0.161, 0.0)], GOLD, sides=12)  # its cord
    t.blob((-0.100, 0.042, -0.150), (0.046, 0.040, 0.030), PRIMARY_DARK)          # knot over the tails

    c = parts["chest"]  # from the chest pivot (CHEST above the waist)
    c.loft(BRAWLER_CHEST, SKIN, sides=12, caps=False)
    c.loft([(0.33, 0.092, 0.090, 0.008), (0.44, 0.072, 0.074, 0.0)], SKIN, sides=8, caps=False)  # neck
    for side in (-1.0, 1.0):
        c.blob((0.076 * side, 0.212, -0.110), (0.084, 0.070, 0.062), SKIN, subdiv=2)  # pecs
    c.shell(BRAWLER_JACKET, PRIMARY, segments=10, thick=0.012)
    c.shell([(y, w + 0.008, d + 0.008, z, o - 0.004) for y, w, d, z, o in BRAWLER_JACKET], PRIMARY_DARK,
            segments=1, thick=0.022, span=0.045)                                # lapels
    hem = BRAWLER_JACKET[0]
    c.shell([(-0.082, 0.240, 0.198, hem[3], hem[4]), (-0.045, 0.238, 0.196, hem[3], hem[4] - 0.003)],
            PRIMARY_DARK, segments=10, thick=0.018)                             # hem band
    # Three claw marks across the back.
    c.prism((0.0, 0.185, 0.185), (0.0, 0.185, 0.2115), 0.105, 0.100, TRIM, sides=12, smooth=False)
    for i in range(3):
        x = -0.045 + 0.045 * i
        c.prism((x + 0.028, 0.250 - 0.012 * abs(i - 1), 0.2105), (x - 0.028, 0.120 + 0.012 * abs(i - 1), 0.2105),
                0.017, 0.006, PRIMARY_DARK, sides=4, smooth=False, squash=0.5)
    _brawler_head(parts["head"])
    for side, sfx in ((-1.0, "_l"), (1.0, "_r")):
        _brawler_arm(parts, side, sfx)
        # Torn sleeve: a cap over the shoulder, its edge in rags.
        parts["sh" + sfx].rag_cap((0.014 * side, -0.030, 0.0), (0.126, 0.128, 0.126), PRIMARY, side)
        _brawler_leg(parts, side, sfx)
    return parts


# --- Bulk ---------------------------------------------------------------------------
# Fat bruiser: shaved head with a topknot, braided full beard, a short open
# vest over a bare chest, big prayer beads, a gut that hangs over the top of a
# wide sash, heavy arms in wrist wraps, baggy pants wrapped from the shin
# down, flat heavy boots. A mountain on the vest's back.
# The gut is part of the waist, so there is no unit belly part. Same pivots
# and floor line as the Brawler (soles at -0.0725 under the ankle), so poses
# and floor checks hold.
#
# Nested shells like the Brawler's: the vest's hem ends where the gut starts to
# bulge and is wider than everything above that, so the vest turns freely over
# the gut (tests/body_clip_test).

def body_scale_of(char):
    """CharacterDef.body_scale from data/characters/<char>.tres (written by
    tools/generate_moves.gd), so the model follows a retuned profile."""
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "data", "characters",
                        char + ".tres")
    with open(path) as f:
        m = re.search(r"^body_scale = Vector3\(([^)]*)\)", f.read(), re.M)
    if m is None:
        sys.exit("BUILD_FIGHTER no body_scale in %s" % path)
    return tuple(float(v) for v in m.group(1).split(","))


# Bulk's body_scale: parts that should keep a normal size are divided by it
# (x, z) before export. Rerun this script after changing it.
BULK_SCALE = body_scale_of("bulk")
KX, KZ = 1.0 / BULK_SCALE[0], 1.0 / BULK_SCALE[2]


# Head, fists and boots over the Brawler's by this much, in game.
BULK_BIG = 1.15

# (y, half width, half depth, z) from the waist / chest pivot.
BULK_GUT = ((-0.03, 0.180, 0.160, -0.008), (0.03, 0.205, 0.206, -0.034), (0.09, 0.222, 0.236, -0.050),
            (0.15, 0.222, 0.236, -0.049), (0.205, 0.204, 0.202, -0.028), (0.26, 0.180, 0.170, -0.008),
            (0.32, 0.154, 0.142, 0.0), (0.37, 0.10, 0.09, 0.0))
BULK_CHEST = ((-0.02, 0.170, 0.150, 0.0), (0.03, 0.206, 0.168, 0.002), (0.11, 0.232, 0.168, 0.004),
              (0.20, 0.262, 0.172, 0.004), (0.29, 0.258, 0.160, 0.006), (0.35, 0.190, 0.125, 0.010),
              (0.385, 0.11, 0.10, 0.010))
# Vest: the same and half the front opening in metres.
BULK_VEST = ((-0.056, 0.264, 0.254, 0.0, 0.165), (0.00, 0.258, 0.236, 0.0, 0.160), (0.09, 0.272, 0.216, 0.003, 0.152),
             (0.20, 0.306, 0.212, 0.004, 0.142), (0.29, 0.304, 0.200, 0.006, 0.126), (0.355, 0.225, 0.158, 0.010, 0.105),
             (0.395, 0.145, 0.124, 0.016, 0.090))


def _bulk_head(h):
    _face(h, 1.25)
    h.loft([(0.225, 0.090, 0.100, 0.006), (0.258, 0.066, 0.076, 0.008), (0.278, 0.030, 0.036, 0.010)], SKIN,
           sides=10)                                                           # shaved crown
    h.loft([(-0.045, 0.062, 0.050, -0.066), (-0.010, 0.092, 0.080, -0.052), (0.040, 0.112, 0.104, -0.030),
            (0.072, 0.112, 0.106, -0.020)], HAIR, sides=10)                     # full beard
    h.box((0.0, 0.078, -0.126), (0.110, 0.020, 0.022), HAIR)                    # moustache
    for side in (-1.0, 1.0):
        h.cone((0.040 * side, 0.078, -0.126), (0.092 * side, 0.030, -0.138), 0.017, HAIR)  # its ends
        h.cone((0.050 * side, -0.020, -0.090), (0.066 * side, -0.090, -0.104), 0.034, HAIR, sides=5)
        h.prism((0.108 * side, 0.060, -0.020), (0.110 * side, 0.140, -0.012), 0.024, 0.012, HAIR, sides=5)  # sideburns
        h.blob((0.126 * side, 0.066, 0.008), (0.013, 0.019, 0.015), GOLD)       # earrings
    h.prism((0.0, -0.030, -0.106), (0.0, -0.105, -0.122), 0.040, 0.026, HAIR, sides=6)  # beard's braid
    h.prism((0.0, -0.098, -0.120), (0.0, -0.122, -0.124), 0.031, 0.031, GOLD, sides=6)
    h.cone((0.0, -0.120, -0.124), (0.0, -0.165, -0.126), 0.028, HAIR, sides=5)
    h.prism((0.0, 0.265, 0.030), (0.0, 0.290, 0.034), 0.034, 0.030, TRIM, sides=6)  # topknot's tie
    h.blob((0.0, 0.325, 0.040), (0.046, 0.044, 0.046), HAIR)                    # topknot


def _bulk_leg(parts, side, sfx):
    th = parts["hip" + sfx]
    th.blob((0.0, -0.035, 0.0), (0.108, 0.090, 0.124), CLOTH)                     # hip: no gap in a kick
    th.loft([(-0.46, 0.100, 0.106, 0.0), (-0.36, 0.126, 0.134, 0.0), (-0.20, 0.136, 0.146, 0.0),
             (-0.09, 0.124, 0.140, 0.0), (-0.02, 0.098, 0.120, 0.0)], CLOTH, sides=8, caps=False)  # baggy thigh
    sh = parts["kn" + sfx]
    sh.blob((0.0, 0.0, 0.0), (0.096, 0.094, 0.102), CLOTH)                        # knee
    sh.loft([(-0.265, 0.088, 0.092, 0.0), (-0.235, 0.126, 0.134, 0.0), (-0.17, 0.126, 0.134, 0.0),
             (-0.08, 0.110, 0.116, 0.0), (0.0, 0.100, 0.106, 0.0)], CLOTH, sides=8, caps=False)  # pant leg
    sh.loft([(-0.420, 0.070, 0.074, 0.0), (-0.33, 0.082, 0.087, 0.0), (-0.25, 0.092, 0.097, 0.0)], TRIM,
            sides=8, caps=False)                                               # shin wraps
    for y, r in ((-0.285, 0.092), (-0.325, 0.087), (-0.365, 0.081)):
        sh.loft([(y - 0.008, r, r + 0.005, 0.0), (y + 0.008, r + 0.001, r + 0.006, 0.0)], PRIMARY_DARK, sides=8)
    ft = parts["an" + sfx]
    with scaled(ft, (KX * BULK_BIG, 1.0, KZ * BULK_BIG)):
        _boot(ft, PRIMARY, PRIMARY_DARK)
        ft.loft([(0.040, 0.092, 0.110, -0.022), (0.072, 0.092, 0.100, -0.006)], PRIMARY_DARK, sides=10)  # cuff


def build_bulk():
    parts = {name: Part(name) for name in JOINTS if name != "belly"}

    p = parts["pelvis"]
    p.loft([(-0.155, 0.140, 0.108, 0.0), (-0.095, 0.196, 0.158, 0.0), (-0.02, 0.202, 0.172, -0.004),
            (0.020, 0.186, 0.160, -0.004)], CLOTH, sides=12)                     # seat
    for x, low, w in ((0.080, -0.300, 0.062), (0.130, -0.235, 0.054)):  # sash tails off the right hip
        z = -0.212 + 0.45 * (x - 0.080)
        p.frustum(low, 0.0, (w * 1.2, 0.016), (w, 0.020), PRIMARY_DARK, (x, 0.0, z))
        p.frustum(low - 0.004, low + 0.024, (w * 1.25, 0.022), (w * 1.25, 0.022), GOLD, (x, 0.0, z))

    t = parts["torso"]
    t.loft(BULK_GUT, SKIN, sides=14, caps=False)
    navel = on_body(BULK_GUT, 0.105, 0.0)
    t.blob(navel, (0.012, 0.017, 0.006), HAIR, smooth=False)
    # Wide sash, low: the gut hangs over its top edge.
    t.loft([(-0.058, 0.206, 0.186, -0.008), (-0.040, 0.216, 0.200, -0.012), (0.018, 0.218, 0.208, -0.018),
            (0.036, 0.206, 0.196, -0.016)], PRIMARY_DARK, sides=14)
    t.loft([(-0.022, 0.221, 0.206, -0.013), (-0.004, 0.222, 0.209, -0.015)], GOLD, sides=14)  # its cord
    t.blob((0.100, -0.014, -0.200), (0.048, 0.044, 0.034), PRIMARY_DARK)          # knot over the tails

    c = parts["chest"]  # from the chest pivot (CHEST above the waist)
    c.loft(BULK_CHEST, SKIN, sides=12, caps=False)
    c.loft([(0.33, 0.104, 0.104, 0.008), (0.43, 0.084, 0.088, 0.0)], SKIN, sides=8, caps=False)  # thick neck
    for side in (-1.0, 1.0):
        c.blob((0.076 * side, 0.150, -0.120), (0.082, 0.074, 0.068), SKIN, subdiv=2)  # heavy chest
    c.shell(BULK_VEST, PRIMARY, segments=12, thick=0.012)
    c.shell([(y, w + 0.007, d + 0.007, z, o - 0.004) for y, w, d, z, o in BULK_VEST], PRIMARY_DARK,
            segments=1, thick=0.020, span=0.042)                                # its edges
    hem = BULK_VEST[0]
    c.shell([(-0.064, 0.272, 0.262, 0.0, hem[4]), (-0.028, 0.269, 0.252, 0.0, hem[4] - 0.003)],
            PRIMARY_DARK, segments=12, thick=0.018)                             # hem band
    for i in range(14):  # prayer beads, low on the chest and high on the nape
        a = math.tau * (i + 0.5) / 14
        front, back = max(math.cos(a), 0.0), max(-math.cos(a), 0.0)
        y = 0.388 - 0.150 * front ** 1.5 - 0.050 * back
        c.blob(on_body(BULK_VEST, y, a, 0.018 + 0.006 * front), (0.033, 0.033, 0.033), TRIM)
    x, y, z = on_body(BULK_VEST, 0.200, 0.0, 0.024)
    c.blob((x, y, z), (0.042, 0.048, 0.024), GOLD)                              # their medallion
    # A mountain on the back.
    c.prism((0.0, 0.150, 0.185), (0.0, 0.150, 0.2235), 0.105, 0.100, TRIM, sides=12, smooth=False)
    for x, top, w in ((0.026, 0.205, 0.105), (-0.036, 0.170, 0.085)):
        c.frustum(0.095, top, (w, 0.010), (0.006, 0.010), PRIMARY_DARK, (x, 0.0, 0.2225))

    with scaled(parts["head"], (KX * BULK_BIG, BULK_BIG * 0.95, KZ * BULK_BIG)):
        _bulk_head(parts["head"])

    for side, sfx in ((-1.0, "_l"), (1.0, "_r")):
        a = parts["sh" + sfx]
        a.loft([(-0.33, 0.066, 0.068, 0.0), (-0.25, 0.082, 0.086, -0.004), (-0.17, 0.092, 0.096, -0.006),
                (-0.08, 0.100, 0.106, 0.0), (0.0, 0.092, 0.098, 0.0)], SKIN, sides=8, caps=False)  # upper arm
        # The vest's short sleeve goes with the arm, so no pose bares the shoulder.
        a.rag_cap((0.006 * side, -0.034, 0.0), (0.112, 0.120, 0.122), PRIMARY, side, rag=False, sides=10)
        a.loft([(-0.054, 0.110, 0.120, 0.0), (-0.030, 0.115, 0.125, 0.0)], PRIMARY_DARK, sides=10, at_x=0.006 * side)
        f = parts["el" + sfx]
        f.blob((0.0, 0.0, 0.0), (0.070, 0.068, 0.072), SKIN)                      # elbow: no gap when bent
        f.loft([(-0.23, 0.066, 0.068, 0.0), (-0.12, 0.092, 0.096, 0.0), (-0.05, 0.086, 0.090, 0.0),
                (0.01, 0.070, 0.072, 0.0)], SKIN, sides=8, caps=False)            # forearm
        f.loft([(-0.228, 0.082, 0.085, 0.0), (-0.125, 0.099, 0.103, 0.0)], TRIM, sides=8)  # wrist wrap
        for y, r in ((-0.150, 0.099), (-0.190, 0.093)):
            f.loft([(y - 0.008, r, r + 0.004, 0.0), (y + 0.008, r + 0.002, r + 0.006, 0.0)], PRIMARY_DARK, sides=8)
        w = parts["wr" + sfx]
        with scaled(w, (KX * BULK_BIG, 1.0, KZ * BULK_BIG)):
            _hand(w, side, PRIMARY_DARK)
            _hand_band(w, TRIM)
        _bulk_leg(parts, side, sfx)
    return parts


# --- Sprite -------------------------------------------------------------------------
# Small, lean speedster: swept-back hair with a long ponytail, goggles pushed
# up on the forehead, a scarf whose tails stream behind, a cropped sleeveless
# top (a bolt on its back) over a bare midriff, arm guards and fingerless
# gloves, shorts over bare thighs, shin bindings and light running shoes with
# a wing at the heel. Same pivots and floor line as the Brawler (soles at
# -0.0725 under the ankle).
# The top is a shell round the midriff with a gap, like the Brawler's jacket
# (tests/body_clip_test).
# The game shrinks it by body_scale (~0.8), so the head, hands and feet are
# drawn a little larger here (SPRITE_GROW) to keep it readable on screen:
# a big head on a small body also reads as young and quick.

SPRITE_SCALE = body_scale_of("sprite")
# Head / hands / feet grow by this much of what body_scale takes away.
SPRITE_GROW = 0.5
SG = 1.0 + (1.0 / SPRITE_SCALE[0] - 1.0) * SPRITE_GROW


# (y, half width, half depth, z) from the waist pivot.
SPRITE_WAIST = ((-0.02, 0.134, 0.100, 0.0), (0.08, 0.130, 0.098, 0.0), (0.18, 0.134, 0.102, 0.0),
                (0.26, 0.142, 0.108, 0.0), (0.33, 0.122, 0.094, 0.0), (0.37, 0.07, 0.055, 0.0))
# The crop top, from the chest pivot.
SPRITE_TOP = ((-0.060, 0.188, 0.166, 0.002), (0.00, 0.184, 0.158, 0.003), (0.09, 0.206, 0.160, 0.004),
              (0.20, 0.240, 0.166, 0.004), (0.28, 0.236, 0.154, 0.006), (0.345, 0.168, 0.122, 0.010),
              (0.375, 0.105, 0.096, 0.012))


def _sprite_head(h):
    _face(h, 0.92)
    h.blob((0.0, 0.198, 0.018), (0.122, 0.082, 0.128), HAIR)                    # hair under the locks
    h.loft([(0.158, 0.120, 0.130, 0.002), (0.186, 0.120, 0.130, 0.004)], CLOTH, sides=12)  # goggle strap
    for side in (-1.0, 1.0):
        x = 0.046 * side
        h.prism((x, 0.200, -0.095), (x * 1.05, 0.208, -0.136), 0.040, 0.038, CLOTH, sides=8, smooth=False)  # rims
        h.prism((x * 1.05, 0.207, -0.130), (x * 1.05, 0.209, -0.143), 0.030, 0.027, GOLD, sides=8, smooth=False)
        h.cone((0.104 * side, 0.165, -0.050), (0.106 * side, 0.050, -0.062), 0.024, HAIR)  # side locks
    # Hair swept back by the wind of its own speed.
    for base, tip, r, bend in (
            ((0.012, 0.250, -0.070), (0.060, 0.315, -0.135), 0.036, (0.0, 0.018, 0.0)),   # cowlick over the goggles
            ((-0.030, 0.250, -0.060), (-0.050, 0.345, 0.045), 0.050, (0.0, 0.025, -0.020)),
            ((0.030, 0.245, -0.020), (0.045, 0.335, 0.130), 0.056, (0.0, 0.030, 0.0)),
            ((-0.070, 0.220, -0.010), (-0.140, 0.290, 0.130), 0.050, (0.0, 0.025, 0.0)),
            ((0.080, 0.215, -0.005), (0.150, 0.270, 0.140), 0.050, (0.0, 0.025, 0.0)),
            ((-0.075, 0.165, 0.050), (-0.145, 0.170, 0.165), 0.044, (0.0, 0.012, 0.0)),
            ((0.075, 0.165, 0.050), (0.145, 0.160, 0.165), 0.044, (0.0, 0.012, 0.0))):
        _spike(h, base, tip, r, HAIR, bend)
    # Ponytail: tied high at the back, falls close to the neck (it may not
    # stick out past the hair, or the head sinks into the floor lying down).
    h.prism((0.0, 0.215, 0.100), (0.0, 0.196, 0.136), 0.034, 0.036, TRIM, sides=6)  # tie
    h.prism((0.0, 0.200, 0.128), (0.006, 0.110, 0.150), 0.034, 0.046, HAIR, sides=6)
    h.prism((0.006, 0.110, 0.150), (-0.006, 0.000, 0.148), 0.046, 0.034, HAIR, sides=6)
    h.cone((-0.006, 0.002, 0.148), (0.014, -0.125, 0.150), 0.034, HAIR, sides=6)


def _sprite_leg(parts, side, sfx):
    th = parts["hip" + sfx]
    th.blob((0.0, -0.02, 0.0), (0.100, 0.084, 0.104), CLOTH)                      # hip: no gap in a kick
    th.loft([(-0.215, 0.130, 0.134, 0.0), (-0.10, 0.120, 0.124, 0.0), (-0.01, 0.094, 0.104, 0.0)], CLOTH,
            sides=10)                                                          # shorts leg
    th.loft([(-0.226, 0.134, 0.138, 0.0), (-0.194, 0.133, 0.137, 0.0)], PRIMARY_DARK, sides=10)  # its hem
    th.loft([(-0.46, 0.070, 0.074, 0.0), (-0.37, 0.084, 0.090, -0.003), (-0.24, 0.098, 0.104, -0.004),
             (-0.14, 0.098, 0.102, 0.0)], SKIN, sides=8, caps=False)              # bare thigh
    sh = parts["kn" + sfx]
    sh.blob((0.0, 0.0, 0.0), (0.072, 0.072, 0.076), SKIN)                         # knee
    sh.loft([(-0.20, 0.070, 0.076, 0.008), (-0.12, 0.076, 0.084, 0.008), (0.0, 0.068, 0.072, 0.0)], SKIN,
            sides=8, caps=False)                                               # calf
    sh.loft([(-0.36, 0.062, 0.064, 0.002), (-0.25, 0.076, 0.082, 0.007), (-0.155, 0.082, 0.090, 0.008)], TRIM,
            sides=8)                                                           # shin bindings
    for y, r in ((-0.180, 0.084), (-0.225, 0.081), (-0.270, 0.077)):
        sh.loft([(y - 0.008, r - 0.001, r + 0.006, 0.007), (y + 0.008, r, r + 0.007, 0.007)], PRIMARY_DARK, sides=8)
    sh.loft([(-0.420, 0.070, 0.076, 0.0), (-0.335, 0.078, 0.084, 0.002)], PRIMARY, sides=8)  # shoe collar
    sh.loft([(-0.348, 0.083, 0.089, 0.002), (-0.322, 0.084, 0.090, 0.002)], PRIMARY_DARK, sides=8)
    ft = parts["an" + sfx]
    with scaled(ft, (SG * 0.80, 1.0, SG * 0.94)):
        _boot(ft, PRIMARY, TRIM)
        ft.loft([(-0.047, 0.108, 0.157, -0.055), (-0.030, 0.107, 0.155, -0.055)], GOLD, sides=10, square=0.6)  # stripe
    for up, out, r in ((0.026, 0.0, 0.034), (-0.004, 0.012, 0.028)):  # wing at the heel, outside
        ft.cone((0.070 * side, up - 0.005, 0.020), ((0.098 + out) * side, up + 0.070, 0.130), r, GOLD)


def build_sprite():
    parts = {name: Part(name) for name in JOINTS if name != "belly"}

    p = parts["pelvis"]
    p.loft([(-0.145, 0.116, 0.086, 0.0), (-0.090, 0.164, 0.120, 0.0), (0.0, 0.166, 0.124, 0.0),
            (0.045, 0.150, 0.112, 0.0)], CLOTH, sides=12)                        # shorts seat

    t = parts["torso"]
    t.loft(SPRITE_WAIST, SKIN, sides=12, caps=False)
    for y in (0.118, 0.166, 0.214):  # abs
        for side in (-1.0, 1.0):
            t.frustum(-0.020, 0.020, (0.052, 0.020), (0.052, 0.020), SKIN,
                      (0.029 * side, y, 0.006 - on_body(SPRITE_WAIST, y, math.pi)[2]), smooth=True)
    t.loft([(0.010, 0.170, 0.128, 0.0), (0.026, 0.174, 0.132, 0.0), (0.066, 0.168, 0.127, 0.0),
            (0.078, 0.152, 0.114, 0.0)], PRIMARY_DARK, sides=12)                 # waistband
    t.blob((0.0, 0.046, -0.134), (0.026, 0.020, 0.016), GOLD)                    # cord knot
    for side in (-1.0, 1.0):
        t.prism((0.010 * side, 0.040, -0.140), (0.030 * side, -0.052, -0.146), 0.009, 0.009, TRIM, sides=4)  # cord ends

    c = parts["chest"]  # from the chest pivot (CHEST above the waist)
    c.shell([(*ring, 0.0005) for ring in SPRITE_TOP], PRIMARY, segments=12, thick=0.012)
    c.shell([(y, w + 0.006, d + 0.006, z, 0.007) for y, w, d, z in SPRITE_TOP[:-1]], TRIM, segments=1,
            thick=0.014, span=0.018)                                            # zip
    c.shell([(-0.067, 0.195, 0.173, 0.002, 0.007), (-0.022, 0.193, 0.168, 0.002, 0.007)], PRIMARY_DARK,
            segments=12, thick=0.018)                                           # hem band
    for side in (-1.0, 1.0):  # piping from the arm to the hem
        c.strap(SPRITE_TOP, [(62 * side, 0.215, 0.018), (50 * side, 0.120, 0.022), (56 * side, 0.020, 0.018)],
                PRIMARY_DARK, lift=0.005)
    # A bolt on the back, on the side the scarf's tails leave free.
    for x0, y0, x1, y1, r in ((0.098, 0.245, 0.062, 0.165, 0.018), (0.052, 0.172, 0.106, 0.152, 0.013),
                              (0.098, 0.160, 0.058, 0.060, 0.016)):
        c.prism((x0, y0, 0.166), (x1, y1, 0.162), r, r * 0.7, TRIM, sides=4, smooth=False, squash=0.5)
    c.loft([(0.420, 0.068, 0.070, 0.0), (0.450, 0.062, 0.064, 0.0)], SKIN, sides=8, caps=False)  # neck, out of the scarf
    # Scarf: a thick collar ON the top's neckline; the knot and its short front
    # tail lie on the chest, the long tails down the back just off it (close
    # enough that the body still lies flat, character_model_test).
    c.loft([(0.318, 0.152, 0.140, 0.006), (0.345, 0.172, 0.158, 0.004), (0.378, 0.160, 0.148, 0.0),
            (0.408, 0.128, 0.120, 0.0)], PRIMARY_DARK, sides=10)
    c.loft([(0.396, 0.138, 0.130, 0.0), (0.418, 0.128, 0.122, 0.0)], PRIMARY_DARK, sides=10)  # its fold
    c.blob((0.066, 0.330, -0.160), (0.052, 0.044, 0.034), PRIMARY_DARK)          # knot
    c.prism((0.072, 0.315, -0.170), (0.090, 0.165, -0.176), 0.034, 0.040, PRIMARY_DARK, sides=4, squash=0.3)
    c.prism((0.090, 0.180, -0.176), (0.094, 0.155, -0.177), 0.043, 0.043, GOLD, sides=4, squash=0.36)
    for pts in (((-0.010, 0.345, 0.150), (-0.052, 0.190, 0.184), (-0.104, 0.000, 0.186)),
                ((-0.045, 0.340, 0.146), (-0.110, 0.220, 0.168), (-0.158, 0.090, 0.160))):
        c.prism(pts[0], pts[1], 0.036, 0.042, PRIMARY_DARK, sides=4, squash=0.3)
        c.prism(pts[1], pts[2], 0.042, 0.034, PRIMARY_DARK, sides=4, squash=0.3)
        tip = tuple(pts[2][k] + (pts[2][k] - pts[1][k]) * 0.13 for k in range(3))
        c.prism(pts[2], tip, 0.037, 0.035, GOLD, sides=4, squash=0.36)           # gold ends

    with scaled(parts["head"], (SG, SG, SG)):  # the body_scale shrink brings it back down
        _sprite_head(parts["head"])

    for side, sfx in ((-1.0, "_l"), (1.0, "_r")):
        a = parts["sh" + sfx]
        a.loft([(-0.33, 0.056, 0.056, 0.0), (-0.25, 0.068, 0.070, -0.003), (-0.17, 0.076, 0.080, -0.005),
                (-0.08, 0.086, 0.088, 0.0), (0.0, 0.080, 0.082, 0.0)], SKIN, sides=8, caps=False)  # lean upper arm
        a.blob((0.008 * side, -0.012, 0.0), (0.090, 0.090, 0.090), SKIN)          # deltoid
        if side < 0:  # one shoulder guard
            a.rag_cap((-0.012, -0.022, 0.0), (0.106, 0.100, 0.108), PRIMARY_DARK, side, rag=False, sides=10)
            a.loft([(-0.038, 0.104, 0.106, 0.0), (-0.020, 0.108, 0.110, 0.0)], GOLD, sides=10, at_x=-0.012)
        f = parts["el" + sfx]
        f.blob((0.0, 0.0, 0.0), (0.060, 0.058, 0.060), SKIN)                      # elbow: no gap when bent
        f.loft([(-0.08, 0.070, 0.070, 0.0), (0.01, 0.060, 0.060, 0.0)], SKIN, sides=8, caps=False)
        f.loft([(-0.226, 0.072, 0.072, 0.0), (-0.13, 0.090, 0.090, 0.0), (-0.055, 0.082, 0.082, 0.0)],
               PRIMARY_DARK, sides=8)                                          # arm guard
        f.loft([(-0.070, 0.087, 0.087, 0.0), (-0.050, 0.086, 0.086, 0.0)], TRIM, sides=8)
        f.prism((0.082 * side, -0.205, 0.0), (0.094 * side, -0.085, 0.0), 0.014, 0.020, GOLD, sides=4, smooth=False)
        w = parts["wr" + sfx]
        with scaled(w, (SG * 0.80, SG * 0.90, SG * 0.86)):
            _hand(w, side, TRIM)
            _hand_band(w, PRIMARY_DARK)
        _sprite_leg(parts, side, sfx)
    return parts


# --- Titan --------------------------------------------------------------------------
# Tall, lean kickboxer: bare V-taper trunk with abs, tiger stripes across the
# back, a plated pauldron on the left shoulder held by a strap across the
# chest, team-colour trunks with a front flap, gold armbands, wrapped forearms
# and fists, shin guards over bare shins, wrapped bare feet. A small head
# (swept-back crest, braid, goatee) on the tall body. Same pivots and floor
# line as the Brawler.
#
# Waist and chest are nested like the Brawler's: the chest starts inside the
# waist's dome, so the bare trunk stays closed when it twists, and the strap
# rides `lift` off the chest (tests/body_clip_test).

# Titan's body_scale stretches the model 1.25 tall: the head and fists are
# divided by it on every axis so they keep a normal size in game (the tall
# body then reads as tall), feet only on x/z (the sole line must not move).
TITAN_SCALE = body_scale_of("titan")
TX, TY, TZ = (1.0 / k for k in TITAN_SCALE)

# (y, half width, half depth, z) from the waist / chest pivot.
TITAN_WAIST = ((-0.02, 0.150, 0.115, 0.0), (0.08, 0.150, 0.116, 0.0), (0.18, 0.156, 0.121, 0.0),
               (0.27, 0.166, 0.128, 0.0), (0.34, 0.148, 0.114, 0.0), (0.38, 0.09, 0.07, 0.0))
TITAN_CHEST = ((-0.03, 0.155, 0.118, 0.0), (0.02, 0.182, 0.140, 0.004), (0.10, 0.224, 0.154, 0.004),
               (0.20, 0.274, 0.168, 0.004), (0.29, 0.268, 0.158, 0.006), (0.35, 0.190, 0.118, 0.010),
               (0.385, 0.09, 0.085, 0.010))


def _titan_head(h):
    _face(h, 1.12)
    h.loft([(0.225, 0.088, 0.098, 0.006), (0.262, 0.050, 0.060, 0.008)], SKIN, sides=10)  # shaved crown
    h.cone((0.0, 0.020, -0.100), (0.0, -0.060, -0.118), 0.034, HAIR, sides=5)     # goatee
    h.blob((0.0, 0.215, 0.015), (0.050, 0.075, 0.125), HAIR)                    # crest
    for base, tip, r, bend in (
            ((0.0, 0.225, -0.085), (0.0, 0.335, -0.045), 0.040, (0.0, 0.0, -0.020)),
            ((0.0, 0.250, -0.025), (0.0, 0.355, 0.055), 0.046, (0.0, 0.015, -0.010)),
            ((0.0, 0.250, 0.040), (0.0, 0.325, 0.140), 0.044, (0.0, 0.020, 0.0)),
            ((0.0, 0.215, 0.085), (0.0, 0.250, 0.190), 0.040, (0.0, 0.015, 0.0))):
        _spike(h, base, tip, r, HAIR, bend)                                    # swept back
    h.prism((0, 0.19, 0.115), (0, 0.15, 0.155), 0.036, 0.036, TRIM, sides=6)      # braid tie
    for i, (y, z) in enumerate(((0.12, 0.165), (0.065, 0.180), (0.010, 0.190), (-0.040, 0.194))):
        h.blob((0.0, y, z), (0.036 - 0.003 * i, 0.038, 0.034 - 0.003 * i), HAIR)  # braid
    h.blob((0.0, -0.085, 0.196), (0.022, 0.024, 0.022), GOLD)                    # braid bead
    for side in (-1.0, 1.0):
        h.blob((0.124 * side, 0.062, 0.006), (0.012, 0.018, 0.014), GOLD)       # earrings


def _titan_leg(parts, side, sfx):
    th = parts["hip" + sfx]
    th.blob((0.0, -0.015, 0.0), (0.112, 0.092, 0.112), PRIMARY)                   # hip: no gap in a kick
    th.loft([(-0.225, 0.142, 0.144, 0.0), (-0.10, 0.132, 0.136, 0.0), (-0.01, 0.108, 0.116, 0.0)],
            PRIMARY, sides=10)                                                 # trunk leg
    th.loft([(-0.236, 0.147, 0.149, 0.0), (-0.200, 0.146, 0.148, 0.0)], TRIM, sides=10)  # its hem
    th.loft([(-0.46, 0.076, 0.080, 0.0), (-0.37, 0.092, 0.098, -0.004), (-0.24, 0.108, 0.114, -0.006),
             (-0.14, 0.110, 0.114, 0.0)], SKIN, sides=8, caps=False)              # long thigh
    sh = parts["kn" + sfx]
    sh.blob((0.0, 0.0, 0.0), (0.078, 0.078, 0.082), SKIN)                         # knee
    sh.loft([(-0.42, 0.056, 0.058, 0.0), (-0.30, 0.064, 0.068, 0.004), (-0.17, 0.080, 0.090, 0.014),
             (-0.07, 0.076, 0.082, 0.006), (0.0, 0.074, 0.078, 0.0)], SKIN, sides=8, caps=False)  # calf
    sh.loft([(-0.370, 0.056, 0.030, -0.050), (-0.22, 0.076, 0.040, -0.058), (-0.075, 0.074, 0.038, -0.060),
             (-0.045, 0.050, 0.026, -0.060)], PRIMARY_DARK, sides=8, square=0.75)  # shin guard
    sh.prism((0.0, -0.355, -0.080), (0.0, -0.085, -0.099), 0.012, 0.018, GOLD, sides=4, smooth=False)  # its ridge
    sh.blob((0.0, 0.004, -0.050), (0.070, 0.062, 0.048), PRIMARY_DARK)            # knee pad
    for y, r in ((-0.130, 0.090), (-0.300, 0.075)):                              # guard straps
        sh.loft([(y - 0.013, r, r + 0.007, 0.008), (y + 0.013, r, r + 0.007, 0.008)], TRIM, sides=8)
    ft = parts["an" + sfx]  # from the ankle pivot
    with scaled(ft, (TX, 1.0, TZ)):
        ft.loft([(0.0, 0.080, 0.086, -0.004), (0.075, 0.072, 0.074, 0.0)], TRIM, sides=8)  # ankle wrap
        ft.loft([(-0.045, 0.086, 0.130, -0.050), (-0.005, 0.084, 0.120, -0.046), (0.030, 0.070, 0.088, -0.022),
                 (0.060, 0.062, 0.066, 0.0)], SKIN, sides=10, square=0.75, caps=False)  # bare foot
        for i in range(4):  # toes, the big one inside
            r = 0.027 - 0.003 * i
            ft.blob((side * (-0.060 + 0.041 * i), -0.022, -0.176 + 0.008 * i), (r, 0.022, 0.032), SKIN)
        ft.loft([(-0.040, 0.091, 0.050, -0.075), (0.012, 0.086, 0.044, -0.072)], TRIM, sides=8, square=0.7)  # wrap
        ft.loft([(-0.0725, 0.092, 0.150, -0.055), (-0.038, 0.092, 0.150, -0.055)], SOLE, sides=8, square=0.18)


def build_titan():
    parts = {name: Part(name) for name in JOINTS if name != "belly"}

    p = parts["pelvis"]
    p.loft([(-0.150, 0.128, 0.094, 0.0), (-0.090, 0.182, 0.132, 0.0), (0.0, 0.186, 0.140, 0.0),
            (0.050, 0.170, 0.128, 0.0)], PRIMARY, sides=12)                      # trunks
    p.frustum(-0.215, 0.05, (0.150, 0.016), (0.130, 0.018), PRIMARY_DARK, (0.0, 0.0, -0.152))  # front flap
    p.frustum(-0.222, -0.190, (0.158, 0.022), (0.156, 0.022), GOLD, (0.0, 0.0, -0.152))  # its hem

    t = parts["torso"]
    t.loft(TITAN_WAIST, SKIN, sides=12, caps=False)
    for y in (0.120, 0.180, 0.240):  # abs
        for side in (-1.0, 1.0):
            t.frustum(-0.026, 0.026, (0.064, 0.024), (0.064, 0.024), SKIN,
                      (0.036 * side, y, 0.007 - on_body(TITAN_WAIST, y, math.pi)[2]), smooth=True)
    t.loft([(0.020, 0.190, 0.146, 0.0), (0.040, 0.194, 0.150, 0.0), (0.088, 0.188, 0.145, 0.0),
            (0.100, 0.172, 0.132, 0.0)], TRIM, sides=12)                         # waistband
    t.loft([(0.055, 0.198, 0.154, 0.0), (0.072, 0.197, 0.153, 0.0)], PRIMARY_DARK, sides=12)  # its cord
    t.blob((0.0, 0.062, -0.158), (0.040, 0.034, 0.022), GOLD)                    # clasp

    c = parts["chest"]  # from the chest pivot (CHEST above the waist)
    c.loft(TITAN_CHEST, SKIN, sides=12, caps=False)
    c.loft([(0.33, 0.090, 0.088, 0.008), (0.44, 0.068, 0.070, 0.0)], SKIN, sides=8, caps=False)  # neck
    for side in (-1.0, 1.0):
        c.blob((0.082 * side, 0.215, -0.112), (0.092, 0.072, 0.060), SKIN, subdiv=2)  # pecs
        c.blob((0.105 * side, 0.350, 0.020), (0.100, 0.050, 0.080), SKIN)        # traps
        for low, reach in ((0.245, 62), (0.170, 56), (0.095, 48)):  # tiger stripes, from the spine out
            c.strap(TITAN_CHEST, [(180 - 14 * side, low, 0.006), (180 - (14 + reach) * 0.5 * side, low + 0.012, 0.034),
                                  (180 - reach * side, low + 0.045, 0.006)], PRIMARY_DARK, lift=0.005)
    # Strap: from under the pauldron across the chest to the right flank, and
    # round the back; proud of the pecs.
    loop = [(a, 0.175 - 0.095 * math.sin(math.radians(a)), 0.052, 0.027 if abs(a) < 60 else 0.008)
            for a in range(-90, 271, 20)]
    c.strap(TITAN_CHEST, loop, PRIMARY)
    x, y, z = on_body(TITAN_CHEST, 0.105, math.radians(32), 0.018)
    c.blob((x, y, z), (0.036, 0.040, 0.018), GOLD)                              # buckle
    # Pauldron: a dome over two smaller plates, the dome and the last gold-edged.
    for x, y, r, tall, slot in ((-0.338, 0.190, 0.122, 0.090, PRIMARY_DARK), (-0.330, 0.232, 0.138, 0.100, PRIMARY),
                                (-0.318, 0.282, 0.158, 0.122, PRIMARY_DARK)):
        c.rag_cap((x, y, 0.0), (r, tall, r), slot, -1.0, rag=False, sides=10)
        if slot == PRIMARY_DARK:
            c.loft([(y - 0.012, r, r + 0.002, 0.0), (y + 0.006, r + 0.003, r + 0.005, 0.0)], GOLD, sides=10, at_x=x)
    for z in (-0.075, 0.0, 0.075):  # studs along the top
        c.cone((-0.355, 0.385 - 0.3 * abs(z), z), (-0.400, 0.450 - 0.3 * abs(z), z * 1.2), 0.026, GOLD)

    with scaled(parts["head"], (TX, TY, TZ)):
        _titan_head(parts["head"])

    for side, sfx in ((-1.0, "_l"), (1.0, "_r")):
        a = parts["sh" + sfx]
        a.loft([(-0.33, 0.060, 0.060, 0.0), (-0.25, 0.074, 0.076, -0.004), (-0.17, 0.084, 0.088, -0.006),
                (-0.08, 0.098, 0.098, 0.0), (0.0, 0.094, 0.094, 0.0)], SKIN, sides=8, caps=False)  # upper arm
        a.blob((0.012 * side, -0.010, 0.0), (0.104, 0.104, 0.104), SKIN)          # deltoid
        a.loft([(-0.160, 0.093, 0.098, -0.005), (-0.124, 0.098, 0.102, -0.004)], GOLD, sides=8)  # armband
        f = parts["el" + sfx]
        f.blob((0.0, 0.0, 0.0), (0.064, 0.062, 0.064), SKIN)                      # elbow: no gap when bent
        f.loft([(-0.05, 0.080, 0.080, 0.0), (0.01, 0.064, 0.064, 0.0)], SKIN, sides=8, caps=False)
        f.loft([(-0.230, 0.070, 0.070, 0.0), (-0.12, 0.092, 0.092, 0.0), (-0.045, 0.088, 0.088, 0.0)],
               TRIM, sides=8)                                                  # wrapped forearm
        for y, r in ((-0.075, 0.095), (-0.130, 0.095), (-0.185, 0.085)):
            f.loft([(y - 0.009, r, r, 0.0), (y + 0.009, r + 0.001, r + 0.001, 0.0)], PRIMARY_DARK, sides=8)
        w = parts["wr" + sfx]
        with scaled(w, (TX, TY, TZ)):
            _hand(w, side, TRIM)
            _hand_band(w, PRIMARY_DARK)
        _titan_leg(parts, side, sfx)
    return parts


# --- the Dragon (boss) ---------------------------------------------------------------
# A hulking dragonkin (raw monster x D&D dragonborn x Chinese dragon), drawn at
# rig size: the story's dragon generals (tools/generate_moves.gd _generals),
# each made large (not giant) by its own uniform CharacterDef.body_scale
# (1.1-1.32); DRAGON_SCALE only frames previews. The tail is split across the
# 5 chained TAIL_JOINTS bones (tail_1..tail_5) so it can wiggle and animate.
#
# char=dragon is the shared body; char=dragon_<style> (DRAGON_STYLES) is one
# general's: the same body with its own horns, armour, clothes, claws and
# tail end, so the six read apart by silhouette, not just by colour (their
# palettes come from each profile's "palette" in generate_moves.gd).
DRAGON_SCALE = (1.3, 1.3, 1.3)
DRAGON_HEAD_GROW = 1.35
DRAGON_HEAD_LIFT = 0.04
DRAGON_STYLES = ("grappler", "zoner", "clawer", "warden", "phantom", "bulwark")


def _chain(part, pts, rads, slot, sides=6):
    """Tapered tube through `pts` (radius per point)."""
    for i in range(len(pts) - 1):
        part.prism(pts[i], pts[i + 1], rads[i], rads[i + 1], slot, sides=sides)


def _sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def _dragon_tail(parts, style):
    """Tail out the back and down across tail_1..tail_5; its end by style."""
    pts = list(TAIL_POINTS) + [(0.0, -0.84, 1.08)]
    rads = [0.15, 0.13, 0.105, 0.08, 0.055, 0.03]
    if style == "grappler":  # short and thick, a stub that ends in a tuft
        pts, rads = pts[:5], [0.17, 0.15, 0.125, 0.10, 0.07]
    elif style == "bulwark":  # thick all the way, for the club
        rads = [0.17, 0.155, 0.135, 0.115, 0.10, 0.09]
    elif style == "phantom":  # long and thin, a whip
        rads = [0.13, 0.10, 0.08, 0.06, 0.04, 0.02]
        pts = pts[:-1] + [(0.0, -0.86, 1.16), (0.0, -0.80, 1.40)]
        rads = rads + [0.012]
    for i in range(len(pts) - 1):
        bone = min(i, len(TAIL_JOINTS) - 1)
        org = TAIL_POINTS[bone]
        tp = parts[TAIL_JOINTS[bone]]
        if i == bone:  # smooth joint cap at each pivot so sharp bends don't gap
            r = rads[i] * 0.96
            tp.blob((0.0, 0.0, 0.0), (r, r, r), PRIMARY, subdiv=1, smooth=True)
        tp.prism(_sub(pts[i], org), _sub(pts[i + 1], org), rads[i], rads[i + 1], PRIMARY, sides=7)
        if style == "phantom":
            continue  # smooth, no spines
        mid = [(pts[i][k] + pts[i + 1][k]) / 2 for k in range(3)]
        tall = 0.09 if style != "clawer" else 0.15
        tp.cone(_sub((0.0, mid[1] + rads[i] * 0.7, mid[2]), org),
                _sub((0.0, mid[1] + rads[i] + tall, mid[2] + 0.06), org),
                0.035, PRIMARY_DARK if style != "clawer" else TRIM)       # tail spines
    tip_org = TAIL_POINTS[-1]
    tip = parts[TAIL_JOINTS[-1]]
    end = pts[-1]
    if style == "grappler":
        tip.blob(_sub(end, tip_org), (0.10, 0.09, 0.10), HAIR)             # tail tuft
    elif style == "bulwark":
        club = (0.0, -0.84, 1.12)
        tip.blob(_sub(club, tip_org), (0.17, 0.13, 0.17), TRIM, subdiv=1, smooth=False)  # tail club
        for d in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, 0, 1)):
            tip.cone(_sub((club[0] + d[0] * 0.12, club[1] + d[1] * 0.09, club[2] + d[2] * 0.12), tip_org),
                     _sub((club[0] + d[0] * 0.26, club[1] + d[1] * 0.20, club[2] + d[2] * 0.26), tip_org),
                     0.04, GOLD)                                           # club studs
    elif style == "clawer":
        tip.cone(_sub((0.0, -0.84, 1.06), tip_org), _sub((0.0, -0.78, 1.36), tip_org), 0.08, TRIM)  # long blade
        for side in (-1.0, 1.0):
            tip.cone(_sub((0.0, -0.84, 1.02), tip_org), _sub((0.16 * side, -0.82, 1.20), tip_org),
                     0.04, TRIM)                                           # side blades
    elif style == "phantom":
        tip.blob(_sub((0.0, -0.80, 1.40), tip_org), (0.06, 0.02, 0.10), HAIR)  # wisp
    else:
        tip.cone(_sub((0.0, -0.84, 1.06), tip_org), _sub((0.0, -0.80, 1.26), tip_org), 0.07, TRIM)  # tail blade
        tip.blob(_sub((0.0, -0.83, 1.10), tip_org), (0.10, 0.03, 0.07), HAIR)  # tail tuft


def build_dragon(style=""):
    parts = {name: Part(name) for name in JOINTS if name != "belly"}
    for name in TAIL_JOINTS:
        parts[name] = Part(name)

    p = parts["pelvis"]
    p.frustum(-0.16, 0.06, (0.38, 0.27), (0.40, 0.28), CLOTH)          # baggy war pants top
    if style == "grappler":  # championship belt instead of the sash
        p.frustum(0.0, 0.14, (0.43, 0.31), (0.42, 0.30), GOLD)
        p.blob((0.0, 0.07, -0.16), (0.14, 0.10, 0.03), GOLD, subdiv=1, smooth=False)  # belt plate
        p.blob((0.0, 0.07, -0.18), (0.05, 0.05, 0.02), TRIM)                         # plate jewel
    else:
        p.frustum(0.04, 0.12, (0.41, 0.29), (0.40, 0.28), PRIMARY_DARK)     # sash
        p.frustum(-0.26, 0.06, (0.13, 0.02), (0.11, 0.02), PRIMARY_DARK, (0.08, 0.0, -0.145))  # sash tail
        p.box((0.0, 0.08, -0.15), (0.09, 0.07, 0.025), GOLD)                 # sash clasp
    _dragon_tail(parts, style)

    t = parts["torso"]
    t.prism((0, 0.04, 0), (0, 0.34, 0), 0.19, 0.23, PRIMARY, sides=8, squash=0.85)
    for y in (0.10, 0.18, 0.26):  # belly plates
        t.box((0.0, y, -0.175 - 0.02 * (y - 0.1) / 0.16), (0.20, 0.07, 0.04), SKIN)
    t.cone((0.0, 0.18, 0.17), (0.0, 0.24, 0.30), 0.05, PRIMARY_DARK)

    c = parts["chest"]
    c.frustum(0.0, 0.36, (0.42, 0.32), (0.62, 0.42), PRIMARY, (0.0, 0.0, 0.02))  # massive chest
    c.prism((0, 0.30, 0.02), (0, 0.46, -0.02), 0.13, 0.10, PRIMARY, sides=7)      # thick neck
    for side in (-1.0, 1.0):
        c.blob((0.11 * side, 0.22, -0.15), (0.15, 0.10, 0.06), SKIN, subdiv=2)   # plated pecs
        c.blob((0.17 * side, 0.36, 0.06), (0.16, 0.09, 0.12), PRIMARY)          # traps
        if style in ("", "zoner", "clawer", "warden"):
            c.cone((0.30 * side, 0.38, 0.06), (0.40 * side, 0.55, 0.14), 0.05, TRIM)  # shoulder spikes
    c.box((0.0, 0.08, -0.17), (0.22, 0.10, 0.05), SKIN)                          # sternum plates
    if style != "phantom":  # the cape covers the back
        for i, y in enumerate((0.42, 0.30, 0.17, 0.04)):  # back ridge
            c.cone((0.0, y, 0.18), (0.0, y + 0.10, 0.36 - 0.03 * i), 0.07 - 0.008 * i, PRIMARY_DARK)
    c.prism((0, 0.36, 0.0), (0, 0.40, 0.0), 0.17, 0.17, GOLD, sides=8)           # gold torc
    c.blob((0.0, 0.32, -0.17), (0.05, 0.05, 0.025), GOLD)                        # torc jewel

    h = parts["head"]
    h.blob((0.0, 0.10, 0.02), (0.13, 0.12, 0.14), PRIMARY, subdiv=2)            # skull
    h.frustum(0.02, 0.13, (0.15, 0.10), (0.12, 0.08), PRIMARY, (0.0, 0.0, -0.17))  # upper snout
    h.box((0.0, 0.075, -0.25), (0.11, 0.08, 0.10), PRIMARY)                      # muzzle tip
    h.frustum(-0.03, 0.03, (0.14, 0.20), (0.15, 0.22), SKIN, (0.0, 0.0, -0.12))   # jaw plate
    h.box((0.0, 0.15, -0.10), (0.20, 0.035, 0.05), HAIR)                         # brow ridge
    for side in (-1.0, 1.0):
        h.box((0.06 * side, 0.135, -0.11), (0.04, 0.02, 0.02), GOLD)              # eyes
        h.blob((0.035 * side, 0.12, -0.30), (0.018, 0.014, 0.014), HAIR)          # nostrils
        for i in range(3):  # fangs
            x = (0.045 - 0.015 * i) * side
            h.cone((x, 0.03, -0.28 + 0.05 * i), (x, -0.02, -0.28 + 0.05 * i), 0.012, TRIM, sides=3)
        _dragon_horns(h, side, style)
        # Whiskers (barbels) from the snout, sweeping out and back (the zoner's
        # long and drooping, the phantom's under its mask).
        if style == "zoner":
            _chain(h, [(0.05 * side, 0.09, -0.27), (0.22 * side, 0.04, -0.22), (0.36 * side, -0.10, -0.06),
                       (0.40 * side, -0.30, 0.06)], [0.014, 0.011, 0.008, 0.003], HAIR, sides=4)
        elif style != "phantom":
            h.prism((0.05 * side, 0.09, -0.27), (0.20 * side, 0.03, -0.18), 0.012, 0.009, HAIR, sides=4)
            h.prism((0.20 * side, 0.03, -0.18), (0.32 * side, -0.08, 0.02), 0.009, 0.004, HAIR, sides=4)
        if style not in ("phantom", "bulwark"):
            h.cone((0.12 * side, 0.12, 0.02), (0.20 * side, 0.18, 0.10), 0.03, PRIMARY_DARK)  # ear fins
    if style == "grappler":  # shaggy lion mane round the back and sides of the head
        for i in range(9):
            a = math.pi * (-0.62 + 1.24 * i / 8.0)  # 0 = straight back (+z)
            x, z = math.sin(a) * 0.15, 0.05 + math.cos(a) * 0.13
            h.cone((x * 0.6, 0.10, z * 0.6), (x * 1.5, 0.0 + 0.06 * math.cos(a), z * 1.4 + 0.05), 0.07, HAIR, sides=5)
    elif style not in ("phantom", "bulwark"):  # hood / helm instead
        for i, (y, z) in enumerate(((0.20, 0.10), (0.12, 0.16), (0.03, 0.17), (-0.06, 0.15))):
            h.cone((0.0, y, z), (0.0, y - 0.12, z + 0.16), 0.08 - 0.008 * i, HAIR, sides=5)  # mane
    if style == "warden":  # long sage's beard
        _chain(h, [(0.0, -0.02, -0.16), (0.0, -0.14, -0.15), (0.0, -0.28, -0.10)], [0.06, 0.05, 0.015], HAIR,
               sides=5)
    elif style != "phantom":
        h.cone((0.0, -0.02, -0.14), (0.0, -0.16, -0.10), 0.045, HAIR, sides=5)      # chin beard

    for side, sfx in ((-1.0, "_l"), (1.0, "_r")):
        a = parts["sh" + sfx]
        a.blob((0.03 * side, -0.03, 0.0), (0.15, 0.14, 0.14), PRIMARY)            # huge deltoid
        a.prism((0.02 * side, -0.06, 0), (0, -0.31, 0), 0.115, 0.095, PRIMARY, sides=7)
        if style != "phantom":
            a.cone((0.10 * side, -0.02, 0.03), (0.20 * side, 0.02, 0.10), 0.04, PRIMARY_DARK)  # spur
        f = parts["el" + sfx]
        f.prism((0, 0.0, 0), (0, -0.23, 0), 0.095, 0.10, PRIMARY, sides=7)
        if style == "grappler":  # wrestler's wrist wraps
            for y in (-0.10, -0.16, -0.22):
                f.prism((0, y + 0.035, 0), (0, y - 0.025, 0), 0.118, 0.12, CLOTH, sides=7)
        elif style == "bulwark":  # plated gauntlet
            f.prism((0, -0.02, 0), (0, -0.24, 0), 0.125, 0.13, TRIM, sides=6, smooth=False)
            f.prism((0, -0.10, 0), (0, -0.14, 0), 0.135, 0.135, GOLD, sides=6, smooth=False)
        else:
            f.prism((0, -0.08, 0), (0, -0.23, 0), 0.115, 0.12, GOLD, sides=8)          # gold bracer
            f.prism((0, -0.13, 0), (0, -0.16, 0), 0.123, 0.123, PRIMARY_DARK, sides=8)  # bracer band
        if style == "clawer":  # long forearm blade, swept back past the elbow
            f.cone((0.06 * side, -0.16, 0.06), (0.04 * side, 0.12, 0.20), 0.04, TRIM)
            f.cone((0.06 * side, -0.08, 0.06), (0.05 * side, 0.08, 0.15), 0.03, TRIM)
        elif style == "warden" and side < 0:  # round shield on the guard arm
            with armour(f, PIECE_SHIELD):  # off the arm once thrown / broken
                f.prism((-0.13, -0.12, 0.0), (-0.17, -0.12, 0.0), 0.24, 0.22, GOLD, sides=10)
                f.prism((-0.17, -0.12, 0.0), (-0.19, -0.12, 0.0), 0.10, 0.07, TRIM, sides=10)  # shield boss
                f.prism((-0.155, -0.12, 0.0), (-0.165, -0.12, 0.0), 0.255, 0.255, PRIMARY_DARK, sides=10)  # rim
            # Cracks across its face, one zig-zag per piece (hidden until cracked).
            for piece, line in ((PIECE_CRACK_1, ((0.09, 0.03), (0.13, 0.08), (0.16, 0.05), (0.215, 0.09))),
                                (PIECE_CRACK_2, ((-0.05, -0.08), (-0.10, -0.10), (-0.11, -0.15), (-0.17, -0.14)))):
                with armour(f, piece):
                    for (y0, z0), (y1, z1) in zip(line, line[1:]):
                        f.prism((-0.172, -0.12 + y0, z0), (-0.172, -0.12 + y1, z1), 0.013, 0.013, SOLE, sides=4,
                                smooth=False)
        elif style != "phantom":
            f.cone((0.0, -0.06, 0.08), (0.0, -0.02, 0.20), 0.035, PRIMARY_DARK)         # forearm fin
        w = parts["wr" + sfx]
        w.frustum(-0.17, -0.02, (0.17, 0.15), (0.19, 0.17), PRIMARY)             # claw hand
        w.box((0.0, -0.09, -0.09), (0.18, 0.08, 0.03), SKIN)                      # palm plate
        for i in range(3):  # talons
            x = -0.06 + 0.06 * i
            if style == "clawer":  # long and hooked
                _chain(w, [(x, -0.15, -0.04), (x, -0.27, -0.08), (x, -0.36, -0.17)], [0.03, 0.022, 0.004], TRIM,
                       sides=4)
            else:
                w.cone((x, -0.16, -0.05), (x, -0.25, -0.08), 0.025, TRIM)
        w.cone((-0.09 * side, -0.08, -0.04), (-0.13 * side, -0.16, -0.09), 0.025, TRIM)  # thumb claw
        th = parts["hip" + sfx]
        th.prism((0, 0.04, 0), (0, -0.44, 0), 0.15, 0.13, CLOTH, sides=7)          # baggy pant leg
        sh = parts["kn" + sfx]
        sh.blob((0.0, -0.01, -0.03), (0.10, 0.08, 0.08), CLOTH)
        if style == "clawer":  # pants cut at the knee: bare scaly shins
            sh.prism((0, 0.0, 0), (0, -0.08, 0), 0.13, 0.12, CLOTH, sides=7)
            sh.prism((0, -0.04, 0), (0, -0.40, 0), 0.10, 0.075, PRIMARY, sides=7)
            sh.cone((0.0, -0.10, 0.07), (0.0, -0.02, 0.18), 0.03, TRIM)                # calf spur
        else:
            sh.prism((0, 0.0, 0), (0, -0.30, 0), 0.13, 0.11, CLOTH, sides=7)
            sh.prism((0, -0.25, 0), (0, -0.30, 0), 0.125, 0.115, GOLD, sides=7)         # cuff band
            sh.prism((0, -0.28, 0), (0, -0.40, 0), 0.085, 0.075, PRIMARY, sides=7)      # scaly ankle
        if style == "bulwark":  # greaves over the shin
            with armour(sh, PIECE_GREAVES):
                sh.frustum(-0.30, -0.04, (0.20, 0.06), (0.22, 0.06), TRIM, (0.0, 0.0, -0.10))
                sh.blob((0.0, -0.02, -0.11), (0.09, 0.07, 0.05), GOLD, subdiv=1, smooth=False)  # knee cop
        ft = parts["an" + sfx]
        ft.prism((0, -0.01, 0), (0, 0.06, 0), 0.08, 0.075, PRIMARY, sides=7)
        ft.frustum(-0.05, 0.05, (0.20, 0.30), (0.15, 0.20), PRIMARY, (0.0, 0.0, -0.06))  # clawed foot
        ft.box((0.0, -0.055, -0.06), (0.20, 0.035, 0.31), SOLE)                     # sole (floor at -0.0725)
        for i in range(3):  # toe talons
            x = -0.065 + 0.065 * i
            ft.cone((x, -0.04, -0.20), (x, -0.065, -0.29), 0.025, TRIM)
        ft.cone((0.0, -0.02, 0.07), (0.0, -0.06, 0.15), 0.025, TRIM)                # heel spur
    _dragon_extras(parts, style)
    # The head is drawn at a human size: grow it and lift it off the neck.
    for v in parts["head"].bm.verts:
        v.co = v.co * DRAGON_HEAD_GROW + gd((0.0, DRAGON_HEAD_LIFT, 0.0))
    return parts


def _dragon_horns(h, side, style):
    """One side's horns (head coordinates, before DRAGON_HEAD_GROW)."""
    if style == "grappler":  # bull horns: out to the side, then forward and up
        _chain(h, [(0.10 * side, 0.18, 0.0), (0.22 * side, 0.20, -0.01), (0.30 * side, 0.27, -0.07),
                   (0.30 * side, 0.36, -0.13)], [0.05, 0.04, 0.026, 0.006], TRIM, sides=6)
    elif style == "zoner":  # long, straight, swept far back
        _chain(h, [(0.07 * side, 0.20, 0.04), (0.11 * side, 0.30, 0.22), (0.13 * side, 0.36, 0.44)],
               [0.035, 0.022, 0.004], TRIM, sides=5)
    elif style == "clawer":  # short, hooked, forward
        _chain(h, [(0.08 * side, 0.21, 0.02), (0.12 * side, 0.30, 0.04), (0.12 * side, 0.34, -0.04)],
               [0.03, 0.018, 0.004], TRIM, sides=4)
    elif style == "phantom":  # thin, back along the hood
        _chain(h, [(0.06 * side, 0.22, 0.06), (0.08 * side, 0.30, 0.22), (0.07 * side, 0.30, 0.36)],
               [0.022, 0.014, 0.003], TRIM, sides=4)
    elif style == "bulwark":  # ram horns curled at the sides of the helm
        pts = []
        for i in range(9):
            a = math.tau * 0.85 * i / 8.0
            r = 0.10 * (1.0 - 0.55 * i / 8.0)
            pts.append(((0.15 + 0.02 * i / 8.0) * side, 0.14 + r * math.cos(a) * 0.9, 0.04 - r * math.sin(a)))
        _chain(h, pts, [0.05 - 0.004 * i for i in range(9)], TRIM, sides=6)
    else:  # Chinese-dragon antlers: a beam back and up, two tines (the warden's wider, three).
        w = 1.35 if style == "warden" else 1.0
        a0, a1, a2 = (0.08 * side, 0.20, 0.04), (0.16 * w * side, 0.34, 0.16), (0.20 * w * side, 0.46, 0.30)
        h.prism(a0, a1, 0.03, 0.024, TRIM, sides=5)
        h.prism(a1, a2, 0.024, 0.012, TRIM, sides=5)
        h.cone(a1, (0.20 * w * side, 0.46, 0.08), 0.016, TRIM)
        h.cone((0.18 * w * side, 0.40, 0.23), (0.27 * w * side, 0.48, 0.20), 0.012, TRIM)
        if style == "warden":
            h.cone((0.19 * w * side, 0.43, 0.26), (0.30 * w * side, 0.42, 0.34), 0.011, TRIM)


def _dragon_extras(parts, style):
    """A general's own pieces on top of the shared body."""
    c, h, p, t = parts["chest"], parts["head"], parts["pelvis"], parts["torso"]
    if style == "grappler":
        for side in (-1.0, 1.0):  # bulging traps and a broad back
            c.blob((0.24 * side, 0.34, 0.02), (0.13, 0.10, 0.13), PRIMARY)
    elif style == "zoner":
        # Fire-breather: a gold gorget over the throat, a fin frill behind the
        # jaw, coat tails down the back.
        c.prism((0, 0.30, -0.02), (0, 0.44, -0.04), 0.15, 0.12, GOLD, sides=8, smooth=False)
        for side in (-1.0, 1.0):
            for i in range(3):
                y = 0.16 - 0.05 * i
                h.cone((0.11 * side, y, 0.04), (0.24 * side, y + 0.06 - 0.02 * i, 0.12), 0.035, PRIMARY_DARK,
                       sides=3)
            p.frustum(-0.62, 0.0, (0.13, 0.04), (0.16, 0.04), CLOTH, (0.10 * side, 0.0, 0.17))  # coat tails
        p.box((0.0, -0.02, 0.16), (0.34, 0.06, 0.03), GOLD)                                    # coat band
    elif style == "clawer":
        for i in range(5):  # raptor crest down the skull
            z = -0.04 + 0.06 * i
            h.cone((0.0, 0.22 - 0.02 * i, z), (0.0, 0.34 - 0.03 * i, z + 0.06), 0.03, PRIMARY_DARK, sides=3)
    elif style == "warden":
        h.prism((0, 0.18, 0.02), (0, 0.22, 0.02), 0.145, 0.14, GOLD, sides=8)    # circlet
        h.blob((0.0, 0.21, -0.13), (0.03, 0.03, 0.015), TRIM)                     # circlet gem
        # Monk's sash: shoulder to hip across the chest, and a cloth skirt.
        c.prism((0.22, 0.38, -0.15), (-0.20, 0.0, -0.18), 0.045, 0.045, CLOTH, sides=4)
        c.prism((0.22, 0.38, 0.16), (-0.20, 0.0, 0.19), 0.045, 0.045, CLOTH, sides=4)
        p.frustum(-0.34, -0.02, (0.44, 0.33), (0.41, 0.30), CLOTH)
    elif style == "phantom":
        # Hood over the skull, a gold mask over the snout, a tattered cape.
        h.blob((0.0, 0.14, 0.06), (0.16, 0.15, 0.16), CLOTH, subdiv=2)
        h.frustum(0.05, 0.25, (0.30, 0.16), (0.24, 0.10), CLOTH, (0.0, 0.0, 0.10))
        # The mask in two halves: its left one cracks off Unmasked (a tagged piece,
        # FighterVisual.MASK_HALF).
        for side in (-1.0, 1.0):
            with armour(h, PIECE_HELM if side < 0.0 else 0):
                h.frustum(0.06, 0.15, (0.0775, 0.11), (0.065, 0.09), GOLD, (0.03875 * side, 0.0, -0.17))
                h.box((0.05 * side, 0.135, -0.205), (0.04, 0.015, 0.02), HAIR)    # mask eye slits
        c.frustum(0.32, 0.46, (0.58, 0.30), (0.40, 0.26), CLOTH, (0.0, 0.0, 0.03))  # cowl
        for i in range(5):  # cape in tatters, hanging from the shoulder blades
            x = -0.24 + 0.12 * i
            c.frustum(-0.62 - 0.06 * (i % 2), 0.40, (0.10, 0.04), (0.13, 0.04), CLOTH, (x, 0.0, 0.25))
    elif style == "bulwark":
        # Three plates the sim breaks off piece by piece (Plate skill): the
        # breastplate with the pauldrons, the greaves with the side tassets,
        # the helm (the ram horns and gauntlets stay).
        for side, sfx in ((-1.0, "_l"), (1.0, "_r")):  # layered pauldrons
            a = parts["sh" + sfx]
            with armour(a, PIECE_BREAST):
                a.frustum(0.0, 0.08, (0.34, 0.32), (0.26, 0.24), TRIM, (0.06 * side, 0.02, 0.0))
                a.frustum(-0.12, 0.0, (0.36, 0.33), (0.36, 0.33), TRIM, (0.07 * side, 0.02, 0.0))
                a.frustum(-0.17, -0.11, (0.34, 0.31), (0.36, 0.33), GOLD, (0.07 * side, 0.02, 0.0))
            with armour(p, PIECE_GREAVES):
                p.frustum(-0.30, 0.0, (0.15, 0.20), (0.13, 0.18), TRIM, (0.26 * side, 0.0, 0.0))  # side tassets
        with armour(c, PIECE_BREAST):
            c.frustum(0.02, 0.34, (0.40, 0.08), (0.56, 0.10), TRIM, (0.0, 0.0, -0.17))  # breastplate
            c.box((0.0, 0.20, -0.22), (0.12, 0.12, 0.03), GOLD)                         # breastplate boss
        with armour(h, PIECE_HELM):
            h.blob((0.0, 0.15, 0.02), (0.15, 0.10, 0.155), TRIM, subdiv=1, smooth=False)  # helm
            h.frustum(0.10, 0.16, (0.20, 0.10), (0.16, 0.08), TRIM, (0.0, 0.0, -0.14))   # nose guard
            h.box((0.0, 0.25, 0.02), (0.04, 0.05, 0.26), GOLD)                          # helm crest


BUILDERS = {"brawler": build_brawler, "bulk": build_bulk, "sprite": build_sprite, "titan": build_titan,
            "dragon": build_dragon}
for _style in DRAGON_STYLES:
    BUILDERS["dragon_" + _style] = (lambda s: (lambda: build_dragon(s)))(_style)
# body_scale applied to `preview=` renders only (the game applies its own).
# Extra room in the preview frame for horns and tails.
PREVIEW_ZOOM_OUT = {"dragon": 1.25}
PREVIEW_SCALE = {"bulk": BULK_SCALE, "sprite": SPRITE_SCALE, "titan": TITAN_SCALE, "dragon": DRAGON_SCALE}
for _style in DRAGON_STYLES:
    PREVIEW_ZOOM_OUT["dragon_" + _style] = 1.25
    PREVIEW_SCALE["dragon_" + _style] = DRAGON_SCALE


def make_materials():
    mats = []
    for slot in range(PALETTE_SIZE):
        m = bpy.data.materials.new("slot_%d" % slot)
        c = PREVIEW[slot]
        m.diffuse_color = (c[0], c[1], c[2], 1.0)
        m.use_nodes = True
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        if bsdf is not None:
            bsdf.inputs["Base Color"].default_value = (c[0], c[1], c[2], 1.0)
            bsdf.inputs["Roughness"].default_value = 0.8
        mats.append(m)
    return mats


def assemble(parts, mats):
    objs = {name: part.to_object(mats) for name, part in parts.items()}
    for name, (parent, pivot) in {**JOINTS, **TAIL_PARENTS}.items():
        ob = objs.get(name)
        if ob is None:  # optional part this body doesn't have (belly, tail_*)
            continue
        if parent is not None:
            ob.parent = objs[parent]
        ob.location = gd(pivot)
    bpy.context.view_layer.update()
    return objs


def render_preview(out_dir, char):
    """Workbench turnaround (front, 3/4, side, back) for review."""
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "MATERIAL"
    scene.display.shading.show_object_outline = True
    scene.render.resolution_x = 420
    scene.render.resolution_y = 620
    scene.render.film_transparent = False
    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 2.3
    cam = bpy.data.objects.new("cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    os.makedirs(out_dir, exist_ok=True)
    belly = bpy.data.objects.get("belly")
    if belly is not None:
        belly.hide_render = True  # unit sphere; the game scales it per character
    tall = PREVIEW_SCALE.get(char, (1.0, 1.0, 1.0))[1]  # frame a tall body whole
    cam_data.ortho_scale *= tall * PREVIEW_ZOOM_OUT.get(char, 1.0)
    if char in PREVIEW_SCALE:  # scale about the floor, like the game's body node
        root = bpy.data.objects.new("preview_root", None)
        scene.collection.objects.link(root)
        bpy.data.objects["pelvis"].parent = root
        sx, sy, sz = PREVIEW_SCALE[char]
        root.scale = (sx, sz, sy)  # Godot (x, y, z) scale in Blender axes
    target = gd((0.0, 1.0 * tall, 0.0))
    for label, yaw in (("front", 0.0), ("three_quarter", 35.0), ("side", 90.0), ("back", 180.0)):
        r = math.radians(yaw)
        # Godot forward is -z: the front view looks from -z toward +z.
        pos = gd((5.0 * math.sin(r), 1.15 * tall, -5.0 * math.cos(r)))
        cam.location = pos
        direction = target - pos
        cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(out_dir, "%s_%s.png" % (char, label))
        bpy.ops.render.render(write_still=True)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    args = dict(a.split("=", 1) for a in argv if "=" in a)
    char = args.get("char", "brawler")
    if char not in BUILDERS:
        sys.exit("BUILD_FIGHTER unknown char=%s (have %s)" % (char, ", ".join(BUILDERS)))
    out = args.get("out", "assets/models/fighter_%s.glb" % char)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = make_materials()
    assemble(BUILDERS[char](), mats)
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(out), export_format="GLB", export_yup=True,
                              export_apply=False, export_texcoords=True, export_normals=True,
                              export_materials="EXPORT")
    print("BUILD_FIGHTER wrote", out)
    if "preview" in args:
        render_preview(args["preview"], char)
        print("BUILD_FIGHTER preview in", args["preview"])


main()
