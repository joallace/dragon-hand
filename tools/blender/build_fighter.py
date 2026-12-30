"""Builds the low-poly fighter model (rigid segments) and exports it as glTF.

Run headless (Blender 4.2+ / 5.x):
    blender --background --factory-startup --python tools/blender/build_fighter.py -- \
        [char=brawler|bulk|titan|sprite|<those>_cpu|dragon|dragon_<style>] [out=assets/models/fighter_<char>.glb]
        [preview=<dir>]
    (<fighter>_cpu: the clan's henchman with that body, see "the CPU variants".
    dragon_<style>: one story general's body, DRAGON_STYLES; dragon_emperor:
    the final boss. char=greatsword: his sword, a prop, not a body.)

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
# The Grappler's championship belt (FighterVisual._update_belt: off for a lasso).
PIECE_BELT = 1
# Not a piece but a material: `with armour(part, GEM)` cuts jewels (facets and
# glints in toon.gdshader, in the slot's colour). Never in a hidden_pieces mask.
GEM = 4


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

    def bore(self, rings, slot, sides=10, square=1.0, smooth=True, arc=None):
        """`loft` lying down, for a muzzle: rings (z, half width, half height, y
        centre), ends open (finish on a tiny ring). `arc` (start, end in
        degrees, 0 = top and 90 = +x): only that part of the way round."""
        a, b = (0.0, 360.0) if arc is None else arc
        n = sides if arc is None else sides + 1
        verts = []
        for z, w, h, y in rings:
            for i in range(n):
                t = math.radians(a + (b - a) * i / sides)
                verts.append((w * _pow(math.sin(t), square), y + h * _pow(math.cos(t), square), z))
        faces = []
        for r in range(len(rings) - 1):
            for i in range(sides):
                j = (i + 1) % n
                lo, hi = r * n, (r + 1) * n
                faces.append((lo + i, lo + j, hi + j, hi + i))
        self._finish(verts, faces, slot, smooth)

    def _caps(self, verts, caps, slot):
        """Flat end faces with their own vertices, so the sides stay smooth."""
        for cap in caps:
            self._finish([verts[i] for i in cap], [tuple(range(len(cap)))], slot, False)

    def shell(self, rings, slot, segments=12, thick=0.012, span=None, lined=False):
        """Open garment: a sheet `thick` deep round the back, over rings (y,
        half width, half depth, z centre, half the front opening in metres).
        With `span`, only a strip that wide along both edges of the opening.
        `lined`: with its inside too (a coloured cape seen from the front)."""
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
                    if r == 0 or lined:  # the lining shows at the hem only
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


# --- the CPU variants ---------------------------------------------------------------
# The clan's henchmen: each roster body built with `cpu=True` (char=<fighter>_cpu,
# fighter_<fighter>_cpu.glb, worn by co-op and story enemies). Same body, hair
# and clothes without the accessories that make the fighter (headband, gauntlet,
# beads, goggles, scarf, pauldron...), a gold collar with its leash hanging down
# the front, and the Dragon Hand on the back. GOLD is used for the clan's things
# only, so the game can draw the slot in metallic gold.

def _dragon_hand(part, at, size, slot=GOLD, lift=0.045):
    """The clan's emblem: palm and five talons, about `at` (the palm's back
    face), standing `lift` out of it toward +z."""
    x, y, z = at
    part.prism((x, y, z), (x, y, z + lift), 0.098 * size, 0.084 * size, slot, sides=8, smooth=False)
    for bx, by, tx, ty in ((-0.080, 0.065, -0.150, 0.205), (-0.028, 0.085, -0.052, 0.260), (0.028, 0.085, 0.052, 0.260),
                           (0.080, 0.065, 0.150, 0.205), (0.080, -0.030, 0.200, 0.025)):
        part.cone((x + bx * size, y + by * size, z + lift * 0.578), (x + tx * size, y + ty * size, z + lift * 0.756),
                  0.034 * size, slot, sides=4)


def _clan_mark(c, y, z0, z1, r):
    """The Dragon Hand in gold on a black disc, on the back (chest pivot):
    disc centre height, its depth from z0 (inside the body) to z1, radius."""
    c.prism((0.0, y, z0), (0.0, y, z1), r * 1.05, r, HAIR, sides=14, smooth=False)
    size = r / 0.215
    _dragon_hand(c, (-0.020 * size, y - 0.085 * size, z1 - 0.006), size, lift=0.016)


def _link(part, a, b, half, r, side_on):
    """One chain link from a to b: a closed ring `half` wide each way, lying
    flat on the body or, `side_on`, turned edge out."""
    a, b = Vector(a), Vector(b)
    along = b - a
    out = Vector((0.0, 0.0, -1.0))
    out = (out - along * (out.dot(along) / along.length_squared)).normalized()
    wide = out if side_on else along.cross(out).normalized()
    pts = [a + along * k + wide * half * w for k, w in
           ((0.0, 0.0), (0.18, 1.0), (0.82, 1.0), (1.0, 0.0), (0.82, -1.0), (0.18, -1.0), (0.0, 0.0))]
    _chain(part, [tuple(p) for p in pts], [r] * len(pts), GOLD, sides=4)


def _collar_and_leash(c, rings, path, links=7):
    """Gold collar (`rings` as in `loft`, chest pivot) with a ring at the
    throat, its leash along `path` (points down the front) ending in a hand
    loop. All on the chest bone: it hangs close, so no pose swings it away."""
    c.loft(rings, GOLD, sides=14, smooth=False)
    for y, w, d, z in (rings[1], rings[-2]):  # rims
        c.loft([(y - 0.007, w + 0.007, d + 0.007, z), (y + 0.007, w + 0.007, d + 0.007, z)], GOLD, sides=14)
    pts = [Vector(p) for p in path]
    lengths = [(q - p).length for p, q in zip(pts, pts[1:])]

    def along(s):
        for p, q, n in zip(pts, pts[1:], lengths):
            if s <= n:
                return p + (q - p) * (s / n)
            s -= n
        return pts[-1]

    step = sum(lengths) / links
    for i in range(links):
        a, b = along(step * i), along(step * (i + 1))
        lap = (b - a) * 0.14  # links run through each other
        # Chunky, or the outline shader's black swallows it at fight distance.
        _link(c, a - lap, b + lap, 0.027, 0.0155, i % 2 == 1)
    end = pts[-1]
    _link(c, end + Vector((0.0, 0.012, 0.0)), end + Vector((0.0, -0.105, 0.0)), 0.046, 0.017, False)  # hand loop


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
# The CPU variant's collar (as BRAWLER_CHEST), round the jacket's neckline.
BRAWLER_COLLAR = ((0.350, 0.142, 0.136, 0.006), (0.363, 0.162, 0.154, 0.006), (0.402, 0.158, 0.148, 0.004),
                  (0.414, 0.142, 0.132, 0.004))


def _spike(part, base, tip, r, slot, bend=(0.0, 0.0, 0.0), sides=5):
    """Curved hair spike: a tapered tube to a point, its middle pushed by `bend`."""
    mid = tuple(base[k] + (tip[k] - base[k]) * 0.5 + bend[k] for k in range(3))
    part.prism(base, mid, r, r * 0.68, slot, sides=sides, smooth=False, cap=False)
    part.cone(mid, tip, r * 0.68, slot, sides=sides)


def _brawler_head(h, cpu=False):
    _face(h)
    if not cpu:
        h.loft([(0.150, 0.121, 0.131, 0.002), (0.190, 0.121, 0.131, 0.004)], TRIM, sides=12)  # headband
        h.blob((0.0, 0.165, 0.135), (0.030, 0.024, 0.020), TRIM)                # its knot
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


def _brawler_arm(parts, side, sfx, cpu=False):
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
    if cpu:
        return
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


def build_brawler(cpu=False):
    parts = {name: Part(name) for name in JOINTS if name != "belly"}

    p = parts["pelvis"]
    p.loft([(-0.150, 0.130, 0.095, 0.0), (-0.090, 0.186, 0.134, 0.0), (0.0, 0.190, 0.142, 0.0),
            (0.050, 0.172, 0.126, 0.0)], CLOTH, sides=12)                        # seat
    for x, low, w in () if cpu else ((-0.085, -0.27, 0.060), (-0.135, -0.20, 0.052)):  # sash tails off the left hip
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
    if not cpu:
        t.loft([(0.036, 0.210, 0.162, 0.0), (0.050, 0.209, 0.161, 0.0)], GOLD, sides=12)  # its cord
        t.blob((-0.100, 0.042, -0.150), (0.046, 0.040, 0.030), PRIMARY_DARK)      # knot over the tails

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
    if cpu:
        _clan_mark(c, 0.165, 0.165, 0.212, 0.140)
        _collar_and_leash(c, BRAWLER_COLLAR, ((0.0, 0.352, -0.158), (0.004, 0.270, -0.182), (0.010, 0.190, -0.188),
                                              (0.018, 0.090, -0.176), (0.024, -0.060, -0.168)))
    else:  # three claw marks across the back
        c.prism((0.0, 0.185, 0.185), (0.0, 0.185, 0.2115), 0.105, 0.100, TRIM, sides=12, smooth=False)
        for i in range(3):
            x = -0.045 + 0.045 * i
            c.prism((x + 0.028, 0.250 - 0.012 * abs(i - 1), 0.2105), (x - 0.028, 0.120 + 0.012 * abs(i - 1), 0.2105),
                    0.017, 0.006, PRIMARY_DARK, sides=4, smooth=False, squash=0.5)
    _brawler_head(parts["head"], cpu)
    for side, sfx in ((-1.0, "_l"), (1.0, "_r")):
        _brawler_arm(parts, side, sfx, cpu)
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


# The CPU variant's collar.
BULK_COLLAR = ((0.366, 0.160, 0.148, 0.008), (0.379, 0.184, 0.170, 0.008), (0.420, 0.180, 0.164, 0.006),
               (0.432, 0.160, 0.146, 0.006))


def _bulk_head(h, cpu=False):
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
        if not cpu:
            h.blob((0.126 * side, 0.066, 0.008), (0.013, 0.019, 0.015), GOLD)   # earrings
    if not cpu:
        h.prism((0.0, -0.030, -0.106), (0.0, -0.105, -0.122), 0.040, 0.026, HAIR, sides=6)  # beard's braid
        h.prism((0.0, -0.098, -0.120), (0.0, -0.122, -0.124), 0.031, 0.031, GOLD, sides=6)
        h.cone((0.0, -0.120, -0.124), (0.0, -0.165, -0.126), 0.028, HAIR, sides=5)
    h.prism((0.0, 0.265, 0.030), (0.0, 0.290, 0.034), 0.034, 0.030, HAIR if cpu else TRIM, sides=6)  # topknot's tie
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


def build_bulk(cpu=False):
    parts = {name: Part(name) for name in JOINTS if name != "belly"}

    p = parts["pelvis"]
    p.loft([(-0.155, 0.140, 0.108, 0.0), (-0.095, 0.196, 0.158, 0.0), (-0.02, 0.202, 0.172, -0.004),
            (0.020, 0.186, 0.160, -0.004)], CLOTH, sides=12)                     # seat
    for x, low, w in () if cpu else ((0.080, -0.300, 0.062), (0.130, -0.235, 0.054)):  # sash tails off the right hip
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
    if not cpu:
        t.loft([(-0.022, 0.221, 0.206, -0.013), (-0.004, 0.222, 0.209, -0.015)], GOLD, sides=14)  # its cord
        t.blob((0.100, -0.014, -0.200), (0.048, 0.044, 0.034), PRIMARY_DARK)      # knot over the tails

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
    if cpu:
        with scaled(c, (KX, 1.0, 1.0)):  # round on the wide body
            _clan_mark(c, 0.150, 0.160, 0.2235, 0.145)
        _collar_and_leash(c, BULK_COLLAR, ((0.0, 0.385, -0.176), (0.004, 0.270, -0.204), (0.010, 0.160, -0.216),
                                           (0.018, 0.060, -0.236), (0.026, -0.040, -0.300)))
    else:
        for i in range(14):  # prayer beads, low on the chest and high on the nape
            a = math.tau * (i + 0.5) / 14
            front, back = max(math.cos(a), 0.0), max(-math.cos(a), 0.0)
            y = 0.388 - 0.150 * front ** 1.5 - 0.050 * back
            c.blob(on_body(BULK_VEST, y, a, 0.018 + 0.006 * front), (0.033, 0.033, 0.033), TRIM)
        x, y, z = on_body(BULK_VEST, 0.200, 0.0, 0.024)
        c.blob((x, y, z), (0.042, 0.048, 0.024), GOLD)                          # their medallion
        # A mountain on the back.
        c.prism((0.0, 0.150, 0.185), (0.0, 0.150, 0.2235), 0.105, 0.100, TRIM, sides=12, smooth=False)
        for x, top, w in ((0.026, 0.205, 0.105), (-0.036, 0.170, 0.085)):
            c.frustum(0.095, top, (w, 0.010), (0.006, 0.010), PRIMARY_DARK, (x, 0.0, 0.2225))

    with scaled(parts["head"], (KX * BULK_BIG, BULK_BIG * 0.95, KZ * BULK_BIG)):
        _bulk_head(parts["head"], cpu)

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
        if not cpu:
            f.loft([(-0.228, 0.082, 0.085, 0.0), (-0.125, 0.099, 0.103, 0.0)], TRIM, sides=8)  # wrist wrap
            for y, r in ((-0.150, 0.099), (-0.190, 0.093)):
                f.loft([(y - 0.008, r, r + 0.004, 0.0), (y + 0.008, r + 0.002, r + 0.006, 0.0)], PRIMARY_DARK, sides=8)
        w = parts["wr" + sfx]
        with scaled(w, (KX * BULK_BIG, 1.0, KZ * BULK_BIG)):
            _hand(w, side, PRIMARY_DARK)
            if not cpu:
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


SPRITE_COLLAR = ((0.348, 0.128, 0.120, 0.004), (0.358, 0.144, 0.134, 0.003), (0.396, 0.140, 0.130, 0.0),
                 (0.408, 0.124, 0.116, 0.0))


def _sprite_head(h, cpu=False):
    _face(h, 0.92)
    # Hair under the locks (a full hairline where the goggles were).
    h.blob((0.0, 0.198, 0.004 if cpu else 0.018), (0.128 if cpu else 0.122, 0.082, 0.138 if cpu else 0.128), HAIR)
    if not cpu:
        h.loft([(0.158, 0.120, 0.130, 0.002), (0.186, 0.120, 0.130, 0.004)], CLOTH, sides=12)  # goggle strap
    for side in (-1.0, 1.0):
        x = 0.046 * side
        if not cpu:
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
    h.prism((0.0, 0.215, 0.100), (0.0, 0.196, 0.136), 0.034, 0.036, HAIR if cpu else TRIM, sides=6)  # tie
    h.prism((0.0, 0.200, 0.128), (0.006, 0.110, 0.150), 0.034, 0.046, HAIR, sides=6)
    h.prism((0.006, 0.110, 0.150), (-0.006, 0.000, 0.148), 0.046, 0.034, HAIR, sides=6)
    h.cone((-0.006, 0.002, 0.148), (0.014, -0.125, 0.150), 0.034, HAIR, sides=6)


def _sprite_leg(parts, side, sfx, cpu=False):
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
        ft.loft([(-0.047, 0.108, 0.157, -0.055), (-0.030, 0.107, 0.155, -0.055)], PRIMARY_DARK if cpu else GOLD, sides=10,
                square=0.6)                                                    # stripe
    for up, out, r in () if cpu else ((0.026, 0.0, 0.034), (-0.004, 0.012, 0.028)):  # wing at the heel, outside
        ft.cone((0.070 * side, up - 0.005, 0.020), ((0.098 + out) * side, up + 0.070, 0.130), r, GOLD)


def build_sprite(cpu=False):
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
    if not cpu:
        t.blob((0.0, 0.046, -0.134), (0.026, 0.020, 0.016), GOLD)                # cord knot
    for side in () if cpu else (-1.0, 1.0):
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
    for x0, y0, x1, y1, r in () if cpu else ((0.098, 0.245, 0.062, 0.165, 0.018), (0.052, 0.172, 0.106, 0.152, 0.013),
                              (0.098, 0.160, 0.058, 0.060, 0.016)):
        c.prism((x0, y0, 0.166), (x1, y1, 0.162), r, r * 0.7, TRIM, sides=4, smooth=False, squash=0.5)
    c.loft([(0.350 if cpu else 0.420, 0.068, 0.070, 0.0), (0.450, 0.062, 0.064, 0.0)], SKIN, sides=8,
           caps=False)                                                         # neck, out of the scarf
    if cpu:
        _clan_mark(c, 0.150, 0.135, 0.176, 0.120)
        _collar_and_leash(c, SPRITE_COLLAR, ((0.0, 0.362, -0.146), (0.004, 0.280, -0.176), (0.010, 0.180, -0.188),
                                             (0.016, 0.060, -0.184), (0.020, -0.050, -0.188)))
    else:
        # Scarf: a thick collar ON the top's neckline; the knot and its short front
        # tail lie on the chest, the long tails down the back just off it (close
        # enough that the body still lies flat, character_model_test).
        c.loft([(0.318, 0.152, 0.140, 0.006), (0.345, 0.172, 0.158, 0.004), (0.378, 0.160, 0.148, 0.0),
                (0.408, 0.128, 0.120, 0.0)], PRIMARY_DARK, sides=10)
        c.loft([(0.396, 0.138, 0.130, 0.0), (0.418, 0.128, 0.122, 0.0)], PRIMARY_DARK, sides=10)  # its fold
        c.blob((0.066, 0.330, -0.160), (0.052, 0.044, 0.034), PRIMARY_DARK)      # knot
        c.prism((0.072, 0.315, -0.170), (0.090, 0.165, -0.176), 0.034, 0.040, PRIMARY_DARK, sides=4, squash=0.3)
        c.prism((0.090, 0.180, -0.176), (0.094, 0.155, -0.177), 0.043, 0.043, GOLD, sides=4, squash=0.36)
        for pts in (((-0.010, 0.345, 0.150), (-0.052, 0.190, 0.184), (-0.104, 0.000, 0.186)),
                    ((-0.045, 0.340, 0.146), (-0.110, 0.220, 0.168), (-0.158, 0.090, 0.160))):
            c.prism(pts[0], pts[1], 0.036, 0.042, PRIMARY_DARK, sides=4, squash=0.3)
            c.prism(pts[1], pts[2], 0.042, 0.034, PRIMARY_DARK, sides=4, squash=0.3)
            tip = tuple(pts[2][k] + (pts[2][k] - pts[1][k]) * 0.13 for k in range(3))
            c.prism(pts[2], tip, 0.037, 0.035, GOLD, sides=4, squash=0.36)       # gold ends

    with scaled(parts["head"], (SG, SG, SG)):  # the body_scale shrink brings it back down
        _sprite_head(parts["head"], cpu)

    for side, sfx in ((-1.0, "_l"), (1.0, "_r")):
        a = parts["sh" + sfx]
        a.loft([(-0.33, 0.056, 0.056, 0.0), (-0.25, 0.068, 0.070, -0.003), (-0.17, 0.076, 0.080, -0.005),
                (-0.08, 0.086, 0.088, 0.0), (0.0, 0.080, 0.082, 0.0)], SKIN, sides=8, caps=False)  # lean upper arm
        a.blob((0.008 * side, -0.012, 0.0), (0.090, 0.090, 0.090), SKIN)          # deltoid
        if side < 0 and not cpu:  # one shoulder guard
            a.rag_cap((-0.012, -0.022, 0.0), (0.106, 0.100, 0.108), PRIMARY_DARK, side, rag=False, sides=10)
            a.loft([(-0.038, 0.104, 0.106, 0.0), (-0.020, 0.108, 0.110, 0.0)], GOLD, sides=10, at_x=-0.012)
        f = parts["el" + sfx]
        f.blob((0.0, 0.0, 0.0), (0.060, 0.058, 0.060), SKIN)                      # elbow: no gap when bent
        if cpu:  # bare forearm
            f.loft([(-0.23, 0.056, 0.056, 0.0), (-0.12, 0.076, 0.076, 0.0), (-0.05, 0.072, 0.072, 0.0),
                    (0.01, 0.060, 0.060, 0.0)], SKIN, sides=8, caps=False)
        else:
            f.loft([(-0.08, 0.070, 0.070, 0.0), (0.01, 0.060, 0.060, 0.0)], SKIN, sides=8, caps=False)
            f.loft([(-0.226, 0.072, 0.072, 0.0), (-0.13, 0.090, 0.090, 0.0), (-0.055, 0.082, 0.082, 0.0)],
                   PRIMARY_DARK, sides=8)                                      # arm guard
            f.loft([(-0.070, 0.087, 0.087, 0.0), (-0.050, 0.086, 0.086, 0.0)], TRIM, sides=8)
            f.prism((0.082 * side, -0.205, 0.0), (0.094 * side, -0.085, 0.0), 0.014, 0.020, GOLD, sides=4, smooth=False)
        w = parts["wr" + sfx]
        with scaled(w, (SG * 0.80, SG * 0.90, SG * 0.86)):
            _hand(w, side, PRIMARY_DARK if cpu else TRIM)
            if not cpu:
                _hand_band(w, PRIMARY_DARK)
        _sprite_leg(parts, side, sfx, cpu)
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


TITAN_COLLAR = ((0.350, 0.128, 0.118, 0.004), (0.362, 0.146, 0.134, 0.004), (0.404, 0.140, 0.128, 0.0),
                (0.416, 0.122, 0.112, 0.0))


def _titan_head(h, cpu=False):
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
    h.prism((0, 0.19, 0.115), (0, 0.15, 0.155), 0.036, 0.036, HAIR if cpu else TRIM, sides=6)  # braid tie
    for i, (y, z) in enumerate(((0.12, 0.165), (0.065, 0.180), (0.010, 0.190), (-0.040, 0.194))):
        h.blob((0.0, y, z), (0.036 - 0.003 * i, 0.038, 0.034 - 0.003 * i), HAIR)  # braid
    if cpu:
        return
    h.blob((0.0, -0.085, 0.196), (0.022, 0.024, 0.022), GOLD)                    # braid bead
    for side in (-1.0, 1.0):
        h.blob((0.124 * side, 0.062, 0.006), (0.012, 0.018, 0.014), GOLD)       # earrings


def _titan_leg(parts, side, sfx, cpu=False):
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
    if not cpu:
        sh.loft([(-0.370, 0.056, 0.030, -0.050), (-0.22, 0.076, 0.040, -0.058), (-0.075, 0.074, 0.038, -0.060),
                 (-0.045, 0.050, 0.026, -0.060)], PRIMARY_DARK, sides=8, square=0.75)  # shin guard
        sh.prism((0.0, -0.355, -0.080), (0.0, -0.085, -0.099), 0.012, 0.018, GOLD, sides=4, smooth=False)  # its ridge
        sh.blob((0.0, 0.004, -0.050), (0.070, 0.062, 0.048), PRIMARY_DARK)        # knee pad
        for y, r in ((-0.130, 0.090), (-0.300, 0.075)):                          # guard straps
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


def build_titan(cpu=False):
    parts = {name: Part(name) for name in JOINTS if name != "belly"}

    p = parts["pelvis"]
    p.loft([(-0.150, 0.128, 0.094, 0.0), (-0.090, 0.182, 0.132, 0.0), (0.0, 0.186, 0.140, 0.0),
            (0.050, 0.170, 0.128, 0.0)], PRIMARY, sides=12)                      # trunks
    if not cpu:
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
    if not cpu:
        t.blob((0.0, 0.062, -0.158), (0.040, 0.034, 0.022), GOLD)                # clasp

    c = parts["chest"]  # from the chest pivot (CHEST above the waist)
    c.loft(TITAN_CHEST, SKIN, sides=12, caps=False)
    c.loft([(0.33, 0.090, 0.088, 0.008), (0.44, 0.068, 0.070, 0.0)], SKIN, sides=8, caps=False)  # neck
    for side in (-1.0, 1.0):
        c.blob((0.082 * side, 0.215, -0.112), (0.092, 0.072, 0.060), SKIN, subdiv=2)  # pecs
        c.blob((0.105 * side, 0.350, 0.020), (0.100, 0.050, 0.080), SKIN)        # traps
        for low, reach in () if cpu else ((0.245, 62), (0.170, 56), (0.095, 48)):  # tiger stripes, from the spine out
            c.strap(TITAN_CHEST, [(180 - 14 * side, low, 0.006), (180 - (14 + reach) * 0.5 * side, low + 0.012, 0.034),
                                  (180 - reach * side, low + 0.045, 0.006)], PRIMARY_DARK, lift=0.005)
    if cpu:
        _clan_mark(c, 0.170, 0.130, 0.180, 0.130)
        _collar_and_leash(c, TITAN_COLLAR, ((0.0, 0.366, -0.146), (0.004, 0.290, -0.176), (0.008, 0.200, -0.190),
                                            (0.014, 0.080, -0.176), (0.020, -0.060, -0.160)))
    else:
        # Strap: from under the pauldron across the chest to the right flank, and
        # round the back; proud of the pecs.
        loop = [(a, 0.175 - 0.095 * math.sin(math.radians(a)), 0.052, 0.027 if abs(a) < 60 else 0.008)
                for a in range(-90, 271, 20)]
        c.strap(TITAN_CHEST, loop, PRIMARY)
        x, y, z = on_body(TITAN_CHEST, 0.105, math.radians(32), 0.018)
        c.blob((x, y, z), (0.036, 0.040, 0.018), GOLD)                          # buckle
        # Pauldron: a dome over two smaller plates, the dome and the last gold-edged.
        for x, y, r, tall, slot in ((-0.338, 0.190, 0.122, 0.090, PRIMARY_DARK), (-0.330, 0.232, 0.138, 0.100, PRIMARY),
                                    (-0.318, 0.282, 0.158, 0.122, PRIMARY_DARK)):
            c.rag_cap((x, y, 0.0), (r, tall, r), slot, -1.0, rag=False, sides=10)
            if slot == PRIMARY_DARK:
                c.loft([(y - 0.012, r, r + 0.002, 0.0), (y + 0.006, r + 0.003, r + 0.005, 0.0)], GOLD, sides=10, at_x=x)
        for z in (-0.075, 0.0, 0.075):  # studs along the top
            c.cone((-0.355, 0.385 - 0.3 * abs(z), z), (-0.400, 0.450 - 0.3 * abs(z), z * 1.2), 0.026, GOLD)

    with scaled(parts["head"], (TX, TY, TZ)):
        _titan_head(parts["head"], cpu)

    for side, sfx in ((-1.0, "_l"), (1.0, "_r")):
        a = parts["sh" + sfx]
        a.loft([(-0.33, 0.060, 0.060, 0.0), (-0.25, 0.074, 0.076, -0.004), (-0.17, 0.084, 0.088, -0.006),
                (-0.08, 0.098, 0.098, 0.0), (0.0, 0.094, 0.094, 0.0)], SKIN, sides=8, caps=False)  # upper arm
        a.blob((0.012 * side, -0.010, 0.0), (0.104, 0.104, 0.104), SKIN)          # deltoid
        if not cpu:
            a.loft([(-0.160, 0.093, 0.098, -0.005), (-0.124, 0.098, 0.102, -0.004)], GOLD, sides=8)  # armband
        f = parts["el" + sfx]
        f.blob((0.0, 0.0, 0.0), (0.064, 0.062, 0.064), SKIN)                      # elbow: no gap when bent
        if cpu:  # bare forearm
            f.loft([(-0.23, 0.060, 0.060, 0.0), (-0.12, 0.084, 0.084, 0.0), (-0.05, 0.080, 0.080, 0.0),
                    (0.01, 0.064, 0.064, 0.0)], SKIN, sides=8, caps=False)
        else:
            f.loft([(-0.05, 0.080, 0.080, 0.0), (0.01, 0.064, 0.064, 0.0)], SKIN, sides=8, caps=False)
            f.loft([(-0.230, 0.070, 0.070, 0.0), (-0.12, 0.092, 0.092, 0.0), (-0.045, 0.088, 0.088, 0.0)],
                   TRIM, sides=8)                                              # wrapped forearm
            for y, r in ((-0.075, 0.095), (-0.130, 0.095), (-0.185, 0.085)):
                f.loft([(y - 0.009, r, r, 0.0), (y + 0.009, r + 0.001, r + 0.001, 0.0)], PRIMARY_DARK, sides=8)
        w = parts["wr" + sfx]
        with scaled(w, (TX, TY, TZ)):
            _hand(w, side, PRIMARY_DARK if cpu else TRIM)
            if not cpu:
                _hand_band(w, PRIMARY_DARK)
        _titan_leg(parts, side, sfx, cpu)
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
DRAGON_STYLES = ("grappler", "zoner", "clawer", "warden", "phantom", "bulwark", "emperor")
# The final boss (SPEC_story.md 10.3): over every general, the tallest being the
# bulwark's 1.32.
EMPEROR_SCALE = (1.5, 1.5, 1.5)

# The trunk is nested shells like the Brawler's: the waist's dome turns inside
# the chest, and what a general wears on the chest (coat, cape, cuirass,
# straps) stays a gap outside both (tests/body_clip_test).
# (y, half width, half depth, z) from the waist / chest pivot.
DRAGON_WAIST = ((0.035, 0.184, 0.151, 0.0),(0.08, 0.188, 0.154, 0.0), (0.18, 0.196, 0.160, 0.0),
                (0.27, 0.202, 0.164, 0.0), (0.34, 0.178, 0.142, 0.0), (0.38, 0.11, 0.09, 0.0))
DRAGON_CHEST = ((-0.04, 0.208, 0.168, 0.004), (0.02, 0.234, 0.182, 0.010), (0.11, 0.272, 0.200, 0.014),
                (0.21, 0.312, 0.212, 0.018), (0.30, 0.302, 0.196, 0.018), (0.365, 0.215, 0.150, 0.012),
                (0.41, 0.120, 0.115, 0.002))
DRAGON_SASH = ((0.0, 0.212, 0.176, 0.0), (0.022, 0.220, 0.184, 0.0), (0.070, 0.212, 0.176, 0.0),
               (0.088, 0.198, 0.163, 0.0))
DRAGON_BELT = ((-0.004, 0.216, 0.180, 0.0), (0.012, 0.224, 0.188, 0.0), (0.112, 0.222, 0.186, 0.0),
               (0.128, 0.208, 0.172, 0.0))
# The zoner's coat: the same and half the front opening in metres.
DRAGON_COAT = ((-0.075, 0.268, 0.240, 0.006, 0.160), (0.00, 0.270, 0.240, 0.008, 0.156),
               (0.10, 0.304, 0.248, 0.014, 0.148), (0.21, 0.342, 0.258, 0.018, 0.140),
               (0.30, 0.332, 0.236, 0.018, 0.124), (0.37, 0.242, 0.180, 0.012, 0.104),
               (0.405, 0.160, 0.142, 0.006, 0.092))
# Head, back to snout: (z, half width, half height, y), see `bore`.
DRAGON_SKULL = ((0.168, 0.003, 0.003, 0.115), (0.160, 0.045, 0.043, 0.115),
                (0.135, 0.088, 0.082, 0.112), (0.070, 0.124, 0.114, 0.108),
                (0.0, 0.130, 0.118, 0.108), (-0.070, 0.116, 0.098, 0.106), (-0.120, 0.092, 0.068, 0.100),
                (-0.190, 0.072, 0.046, 0.092), (-0.260, 0.062, 0.040, 0.086), (-0.295, 0.046, 0.030, 0.082),
                (-0.306, 0.010, 0.008, 0.080))


def _grown(rings, lift):
    """Loft rings `lift` further out."""
    return [(r[0], r[1] + lift, r[2] + lift) + tuple(r[3:]) for r in rings]


def _curve(pts, rads, n=3):
    """`pts` and `rads` resampled `n` times finer along a Catmull-Rom curve."""
    out, out_r = [], []
    for i in range(len(pts) - 1):
        p = [pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]]
        for s in range(n):
            t = s / n
            out.append(tuple(0.5 * (2 * p[1][k] + (p[2][k] - p[0][k]) * t
                                    + (2 * p[0][k] - 5 * p[1][k] + 4 * p[2][k] - p[3][k]) * t * t
                                    + (3 * p[1][k] - p[0][k] - 3 * p[2][k] + p[3][k]) * t ** 3) for k in range(3)))
            out_r.append(rads[i] + (rads[i + 1] - rads[i]) * t)
    return out + [pts[-1]], out_r + [rads[-1]]


def _horn(h, pts, rads, sides=7, ring=True):
    """Curved horn, a gold ring round its root."""
    fine, fine_r = _curve(pts, rads)
    _chain(h, fine, fine_r, TRIM, sides=sides)
    if ring:
        h.prism(fine[0], fine[1], rads[0] * 1.25, rads[0] * 1.10, GOLD, sides=sides)


def _scutes(part, rings, rows, slot=SKIN):
    """Belly plates: a raised band across the front per (y, height, reach in degrees)."""
    for y, tall, reach in rows:
        part.strap(rings, [(reach * k / 2.0, y, tall * (1.0 - 0.07 * abs(k)), 0.022 - 0.008 * abs(k))
                           for k in range(-2, 3)], slot)


def _back_ridge(part, rings, rows):
    """Blades down the spine: (y, height, base radius)."""
    for y, tall, r in rows:
        z = on_body(rings, y, math.pi)[2]
        part.cone((0.0, y, z - 0.012), (0.0, y + tall * 0.55, z + tall), r, PRIMARY_DARK, sides=4)


def _chain(part, pts, rads, slot, sides=6):
    """One smooth tapered tube through `pts` (radius per point), ends open:
    the root hides in the body, the tip closes on a tiny radius."""
    ps = [Vector(p) for p in pts]
    v = None
    verts = []
    for i, (p, r) in enumerate(zip(ps, rads)):
        axis = (ps[min(i + 1, len(ps) - 1)] - ps[max(i - 1, 0)]).normalized()
        if v is None:
            v = Vector((0, 0, 1)) if abs(axis.z) < 0.9 else Vector((1, 0, 0))
        v = (v - axis * v.dot(axis)).normalized()  # carried along, so the tube doesn't twist
        u = v.cross(axis)
        for k in range(sides):
            t = math.tau * k / sides
            verts.append(tuple(p + (u * math.cos(t) + v * math.sin(t)) * r))
    faces = []
    for i in range(len(ps) - 1):
        for k in range(sides):
            j = (k + 1) % sides
            faces.append((i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k))
    part._finish(verts, faces, slot, True)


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
            r = rads[i] * 0.99
            tp.blob((0.0, 0.0, 0.0), (r, r, r), PRIMARY, subdiv=2, smooth=True)
        a, b = _sub(pts[i], org), _sub(pts[i + 1], org)
        tp.prism(a, b, rads[i], rads[i + 1], PRIMARY, sides=10, cap=False)
        long = math.hypot(b[1] - a[1], b[2] - a[2])
        under = (0.0, -(b[2] - a[2]) / long, (b[1] - a[1]) / long)         # square to the segment, down
        # Short of both joints, so its ends don't stick out where the tail bends.
        tp.prism(tuple(a[k] + (b[k] - a[k]) * 0.05 + under[k] * rads[i] * 0.30 for k in range(3)),
                 tuple(b[k] - (b[k] - a[k]) * 0.05 + under[k] * rads[i + 1] * 0.30 for k in range(3)),
                 rads[i] * 0.72, rads[i + 1] * 0.72, SKIN, sides=8, cap=False)  # belly plates' colour below
        if style == "phantom":
            continue  # smooth, no spines
        if style == "emperor":  # jewelled bands
            m0, m1 = (tuple(a[k] + (b[k] - a[k]) * t for k in range(3)) for t in (0.42, 0.62))
            r = rads[i] + (rads[i + 1] - rads[i]) * 0.5
            tp.prism(m0, m1, r * 1.16, r * 1.12, GOLD, sides=12)
            _gem(tp, tuple((m0[k] + m1[k]) / 2 - under[k] * r * 1.16 for k in range(3)), (0.026, 0.026, 0.026),
                 CLOTH if i % 2 else SOLE)
        tall = 0.09 if style != "clawer" else 0.15
        for t in (0.25, 0.75):  # tail spines
            r = rads[i] + (rads[i + 1] - rads[i]) * t
            at = tuple(a[k] + (b[k] - a[k]) * t - under[k] * r * 0.85 for k in range(3))
            tp.cone(at, (0.0, at[1] - under[1] * tall, at[2] - under[2] * tall + 0.05), 0.034,
                    TRIM if style == "clawer" else GOLD if style == "emperor" else PRIMARY_DARK)
    tip_org = TAIL_POINTS[-1]
    tip = parts[TAIL_JOINTS[-1]]
    end = pts[-1]
    if style == "grappler":  # tail tuft
        root = _sub(end, tip_org)
        tip.blob(root, (0.085, 0.080, 0.085), HAIR)
        for dx, dy, dz in ((0.0, 0.05, 0.17), (0.09, 0.0, 0.13), (-0.09, 0.0, 0.13), (0.0, -0.03, 0.16)):
            tip.cone(root, (root[0] + dx, root[1] + dy, root[2] + dz), 0.060, HAIR, sides=5)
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
    elif style == "emperor":  # gold spearhead, a sapphire in it
        tip.blob(_sub((0.0, -0.84, 1.08), tip_org), (0.075, 0.045, 0.060), GOLD)
        tip.cone(_sub((0.0, -0.84, 1.08), tip_org), _sub((0.0, -0.78, 1.42), tip_org), 0.085, GOLD)
        for side in (-1.0, 1.0):
            tip.cone(_sub((0.0, -0.84, 1.10), tip_org), _sub((0.20 * side, -0.80, 1.20), tip_org), 0.05, GOLD)
        _gem(tip, _sub((0.0, -0.785, 1.10), tip_org), (0.032, 0.024, 0.040), SOLE)
    else:
        tip.cone(_sub((0.0, -0.84, 1.06), tip_org), _sub((0.0, -0.80, 1.26), tip_org), 0.07, TRIM)  # tail blade
        tip.blob(_sub((0.0, -0.83, 1.10), tip_org), (0.10, 0.03, 0.07), HAIR)  # tail tuft


def _dragon_leg(parts, side, sfx, style):
    talon = GOLD if style == "emperor" else TRIM
    th = parts["hip" + sfx]
    th.blob((0.0, -0.010, 0.0), (0.142, 0.115, 0.144), CLOTH)                    # hip: no gap in a kick
    th.loft([(-0.46, 0.114, 0.118, 0.0), (-0.36, 0.140, 0.146, 0.0), (-0.20, 0.148, 0.154, 0.0),
             (-0.06, 0.140, 0.144, 0.0)], CLOTH, sides=10, caps=False)            # baggy thigh
    sh = parts["kn" + sfx]
    sh.blob((0.0, 0.0, 0.0), (0.108, 0.104, 0.112), CLOTH)                        # knee
    if style == "clawer":  # pants torn at the knee: bare scaly shins
        sh.loft([(-0.100, 0.128, 0.132, 0.0), (-0.05, 0.126, 0.130, 0.0), (0.0, 0.114, 0.118, 0.0)], CLOTH, sides=10,
                caps=False)
        for i in range(8):  # rags
            t = math.tau * i / 8
            x, z = 0.112 * math.sin(t), 0.116 * math.cos(t)
            sh.cone((x, -0.085, z), (x * 1.06, -0.165 - 0.025 * (i % 2), z * 1.06), 0.042, CLOTH, sides=4)
        sh.loft([(-0.42, 0.074, 0.078, 0.0), (-0.30, 0.084, 0.092, 0.006), (-0.17, 0.100, 0.114, 0.014),
                 (-0.06, 0.098, 0.104, 0.004)], PRIMARY, sides=10, caps=False)    # calf
        for y, r in ((-0.345, 0.028), (-0.270, 0.032), (-0.195, 0.036)):         # shin plates
            sh.blob((0.0, y, -0.076 - 0.1 * (r - 0.028)), (0.046, 0.044, 0.026), SKIN)
        sh.cone((0.0, -0.20, 0.105), (0.0, -0.10, 0.225), 0.036, TRIM, sides=5)    # calf spur
    else:
        sh.loft([(-0.322, 0.094, 0.098, 0.0), (-0.285, 0.136, 0.142, 0.0), (-0.21, 0.136, 0.142, 0.0),
                 (-0.10, 0.122, 0.128, 0.0), (0.0, 0.114, 0.118, 0.0)], CLOTH, sides=10, caps=False)  # bagged pant leg
        sh.loft([(-0.348, 0.104, 0.108, 0.0), (-0.330, 0.112, 0.116, 0.0), (-0.308, 0.110, 0.114, 0.0)], GOLD,
                sides=10)                                                      # cuff band
        sh.loft([(-0.42, 0.078, 0.082, 0.0), (-0.33, 0.090, 0.094, 0.0)], PRIMARY, sides=10, caps=False)  # scaly ankle
    if style == "bulwark":  # greaves over the shin
        with armour(sh, PIECE_GREAVES):
            sh.loft([(-0.355, 0.106, 0.062, -0.068), (-0.24, 0.132, 0.076, -0.088), (-0.10, 0.134, 0.078, -0.088),
                     (-0.045, 0.118, 0.064, -0.086)], TRIM, sides=10, square=0.8)
            sh.loft([(-0.362, 0.111, 0.067, -0.068), (-0.334, 0.114, 0.070, -0.072)], GOLD, sides=10, square=0.8)  # hem
            sh.prism((0.0, -0.330, -0.138), (0.0, -0.080, -0.166), 0.014, 0.024, GOLD, sides=4, smooth=False)  # ridge
            sh.blob((0.0, 0.0, -0.092), (0.104, 0.084, 0.064), TRIM)             # knee cop
            sh.cone((0.0, 0.010, -0.140), (0.0, 0.040, -0.215), 0.036, GOLD, sides=6)
    elif style == "emperor":  # gilded greaves, a ruby on each knee
        sh.loft([(-0.355, 0.108, 0.064, -0.068), (-0.24, 0.134, 0.078, -0.088), (-0.10, 0.136, 0.080, -0.088),
                 (-0.045, 0.120, 0.066, -0.086)], GOLD, sides=10, square=0.8)
        for y, w, d, z in ((-0.300, 0.124, 0.074, -0.079), (-0.110, 0.138, 0.082, -0.088)):
            sh.loft([(y - 0.011, w, d, z), (y + 0.011, w, d, z)], CLOTH, sides=10, square=0.8, caps=False)  # enamel
        sh.cone((0.0, -0.330, -0.150), (0.0, -0.085, -0.186), 0.030, GOLD, sides=4)  # ridge
        sh.blob((0.0, 0.0, -0.092), (0.108, 0.090, 0.066), GOLD)                 # knee cop
        # Its wing, outside only: an inner one stabs the tabard and the other leg.
        sh.cone((0.085 * side, 0.0, -0.090), (0.165 * side, 0.075, -0.070), 0.040, GOLD, sides=4)
        _gem(sh, (0.0, 0.004, -0.156), (0.034, 0.042, 0.022), CLOTH)
    ft = parts["an" + sfx]
    ft.loft([(-0.045, 0.100, 0.130, -0.042), (0.0, 0.097, 0.120, -0.040), (0.035, 0.088, 0.100, -0.020),
             (0.070, 0.080, 0.084, -0.002)], PRIMARY, sides=10, square=0.8, caps=False)  # clawed foot
    for i in range(3):  # toes and their talons
        x = -0.066 + 0.066 * i
        ft.blob((x, -0.018, -0.170), (0.037, 0.034, 0.062), PRIMARY)
        ft.cone((x, -0.022, -0.212), (x, -0.064, -0.296), 0.025, talon, sides=5)
    ft.cone((0.0, -0.015, 0.070), (0.0, -0.060, 0.155), 0.026, talon, sides=5)     # heel spur
    if style == "emperor":  # anklet over the instep
        ft.loft([(0.012, 0.106, 0.122, -0.032), (0.040, 0.100, 0.112, -0.020)], GOLD, sides=10, square=0.8)
    # Sole (floor at -0.0725): see _boot.
    ft.loft([(-0.0725, 0.100, 0.150, -0.060), (-0.038, 0.102, 0.152, -0.060)],
            GOLD if style == "emperor" else SOLE, sides=8, square=0.18)


def build_dragon(style=""):
    talon = GOLD if style == "emperor" else TRIM
    mane = PRIMARY_DARK if style == "emperor" else HAIR  # his hair slot is only the dark of eyes and mouth
    parts = {name: Part(name) for name in JOINTS if name != "belly"}
    for name in TAIL_JOINTS:
        parts[name] = Part(name)

    p = parts["pelvis"]
    p.loft([(-0.155, 0.140, 0.105, 0.0), (-0.095, 0.198, 0.150, 0.0), (0.0, 0.204, 0.158, 0.0),
            (0.050, 0.186, 0.144, 0.0)], CLOTH, sides=12)                        # baggy war pants top
    # Belt and sash ride the pelvis with the tail's root, not the waist: a
    # fallen general's tail lies against them (dragon_tail_test).
    if style == "grappler":  # championship belt instead of the sash
        with armour(p, PIECE_BELT):  # it takes it off to lasso you
            p.loft(DRAGON_BELT, PRIMARY_DARK, sides=14)
            for y in (0.014, 0.110):
                p.loft([(y - 0.009, 0.227, 0.191, 0.0), (y + 0.009, 0.227, 0.191, 0.0)], GOLD, sides=14,
                       caps=False)                                                 # its edges
            p.prism((0.0, 0.062, -0.170), (0.0, 0.062, -0.208), 0.122, 0.112, GOLD, sides=12, smooth=False)  # big plate
            p.prism((0.0, 0.062, -0.206), (0.0, 0.062, -0.218), 0.082, 0.074, PRIMARY_DARK, sides=12, smooth=False)
            p.blob((0.0, 0.062, -0.218), (0.046, 0.046, 0.020), TRIM)                  # its jewel
            for deg in (62, 104, -62, -104):  # side plates
                a = math.radians(deg)
                p.prism(on_body(DRAGON_BELT, 0.062, a, -0.01), on_body(DRAGON_BELT, 0.062, a, 0.016), 0.050, 0.044,
                        GOLD, sides=8, smooth=False)
    elif style != "emperor":  # his belt: _emperor_extras
        p.loft(DRAGON_SASH, PRIMARY_DARK, sides=14)                              # sash
        p.loft([(0.036, 0.223, 0.187, 0.0), (0.052, 0.222, 0.186, 0.0)], GOLD, sides=14, caps=False)  # its cord
        p.prism((0.0, 0.044, -0.172), (0.0, 0.044, -0.204), 0.054, 0.046, GOLD, sides=8, smooth=False)  # clasp
        # Tails off the right hip; the warden's one hangs in the skirt's opening.
        for x, low, w in (((0.0, -0.36, 0.070),) if style == "warden" else ((0.070, -0.29, 0.062), (0.124, -0.22, 0.054))):
            z = -0.206 if style == "warden" else -0.182 + 0.4 * (x - 0.070)
            p.frustum(low, 0.03, (w * 1.2, 0.016), (w, 0.020), PRIMARY_DARK, (x, 0.0, z))
            p.frustum(low - 0.004, low + 0.024, (w * 1.25, 0.022), (w * 1.25, 0.022), GOLD, (x, 0.0, z))
    _dragon_tail(parts, style)

    t = parts["torso"]
    t.loft(DRAGON_WAIST, PRIMARY, sides=12, caps=False)
    _scutes(t, DRAGON_WAIST, ((0.118, 0.062, 40), (0.182, 0.062, 42), (0.244, 0.060, 42)))
    if style not in ("phantom", "emperor"):  # the cape covers the back
        _back_ridge(t, DRAGON_WAIST, ((0.21, 0.085, 0.042), (0.13, 0.075, 0.038)))

    c = parts["chest"]
    c.loft(DRAGON_CHEST, PRIMARY, sides=14, caps=False)                           # massive chest
    c.loft([(0.34, 0.142, 0.136, 0.006), (0.47, 0.112, 0.112, -0.018)], PRIMARY, sides=10, caps=False)  # neck
    c.loft([(0.34, 0.082, 0.062, -0.084), (0.47, 0.068, 0.050, -0.088)], SKIN, sides=8, caps=False)  # throat
    _scutes(c, DRAGON_CHEST, ((0.010, 0.060, 38), (0.074, 0.062, 36), (0.136, 0.056, 32), (0.290, 0.050, 26)))
    for side in (-1.0, 1.0):
        c.blob((0.100 * side, 0.212, -0.122), (0.136, 0.084, 0.080), SKIN, subdiv=2)  # plated pecs
        if style not in ("zoner", "bulwark", "emperor"):  # traps (under the coat / the cuirass)
            c.blob((0.165 * side, 0.350, 0.030), (0.150, 0.080, 0.110), PRIMARY)
        if style in ("", "clawer", "warden"):  # shoulder spikes
            c.cone((0.27 * side, 0.36, 0.05), (0.39 * side, 0.54, 0.13), 0.050, TRIM, sides=6)
            c.cone((0.20 * side, 0.38, 0.09), (0.27 * side, 0.50, 0.19), 0.038, TRIM, sides=6)
    if style not in ("phantom", "emperor"):
        _back_ridge(c, DRAGON_CHEST, ((0.375, 0.120, 0.052), (0.295, 0.150, 0.062), (0.205, 0.140, 0.058),
                                      (0.115, 0.120, 0.052), (0.030, 0.100, 0.046)))
    c.loft([(0.366, 0.168, 0.160, 0.002), (0.384, 0.180, 0.172, 0.0), (0.404, 0.166, 0.158, -0.002)], GOLD,
           sides=14)                                                           # gold torc
    c.blob((0.0, 0.362, -0.176), (0.040, 0.044, 0.024), GOLD)                    # torc jewel

    h = parts["head"]
    h.bore(DRAGON_SKULL, PRIMARY, sides=12)                                     # skull and snout in one
    h.bore([(0.030, 0.040, 0.020, 0.012), (-0.040, 0.092, 0.036, 0.016), (-0.120, 0.078, 0.028, 0.014),
            (-0.200, 0.058, 0.022, 0.012), (-0.255, 0.046, 0.018, 0.012), (-0.276, 0.010, 0.006, 0.014)], SKIN)  # jaw
    h.bore([(-0.080, 0.070, 0.016, 0.040), (-0.200, 0.056, 0.014, 0.040), (-0.262, 0.040, 0.010, 0.040),
            (-0.268, 0.008, 0.004, 0.040)], HAIR, sides=8)                       # the dark of the mouth
    for side in (-1.0, 1.0):
        h.prism((0.030 * side, 0.146, -0.172), (0.104 * side, 0.174, -0.062), 0.012, 0.019, HAIR, sides=5)  # brow
        if style == "emperor":
            _gem(h, (0.068 * side, 0.134, -0.130), (0.021, 0.017, 0.027), CLOTH)
        else:
            h.blob((0.066 * side, 0.134, -0.128), (0.020, 0.016, 0.026), GOLD)    # eyes
        h.blob((0.030 * side, 0.112, -0.284), (0.015, 0.011, 0.014), HAIR)        # nostrils
        for x, z, low in ((0.038, -0.268, 0.006), (0.052, -0.226, 0.020), (0.060, -0.180, 0.016)):  # fangs
            h.cone((x * side, 0.056, z), (x * side, low, z - 0.004), 0.013, TRIM, sides=4)
        _dragon_horns(h, side, style)
        # Whiskers (barbels) from the snout, sweeping out and back (the zoner's
        # long and drooping, the phantom's under its mask).
        if style == "zoner":
            pts, rads = _curve([(0.05 * side, 0.09, -0.27), (0.22 * side, 0.04, -0.22), (0.36 * side, -0.10, -0.06),
                                (0.40 * side, -0.30, 0.06)], [0.014, 0.011, 0.008, 0.003], 2)
            _chain(h, pts, rads, HAIR, sides=4)
        elif style == "emperor":  # thin gold ones, curling up at the ends
            pts, rads = _curve([(0.045 * side, 0.080, -0.275), (0.130 * side, 0.030, -0.285), (0.225 * side, 0.020, -0.215),
                                (0.300 * side, 0.085, -0.130), (0.335 * side, 0.185, -0.090)],
                               [0.010, 0.010, 0.009, 0.007, 0.002], 3)
            _chain(h, pts, rads, GOLD, sides=5)
        elif style not in ("phantom", "bulwark"):  # under a mask / helm
            pts, rads = _curve([(0.05 * side, 0.09, -0.27), (0.20 * side, 0.03, -0.18), (0.32 * side, -0.08, 0.02)],
                               [0.013, 0.010, 0.004], 2)
            _chain(h, pts, rads, HAIR, sides=4)
        if style not in ("phantom", "bulwark"):  # ear fins
            h.cone((0.112 * side, 0.130, 0.010), (0.215 * side, 0.195, 0.100), 0.034, PRIMARY_DARK)
            h.cone((0.112 * side, 0.085, 0.015), (0.190 * side, 0.105, 0.105), 0.028, PRIMARY_DARK)
    if style == "grappler":  # shaggy lion mane round the back and sides of the head, two layers
        for n, drop, out in ((11, 0.0, 1.0), (9, -0.085, 0.92)):
            for i in range(n):
                a = math.pi * (-0.64 + 1.28 * i / (n - 1.0))  # 0 = straight back (+z)
                x, z = math.sin(a) * 0.15 * out, 0.05 + math.cos(a) * 0.13 * out
                h.cone((x * 0.6, 0.115 + drop, z * 0.6), (x * 1.55, 0.015 + drop + 0.06 * math.cos(a), z * 1.4 + 0.05),
                       0.068, HAIR, sides=5)
    elif style not in ("phantom", "bulwark"):  # hood / helm instead
        for i, (y, z) in enumerate(((0.20, 0.09), (0.13, 0.14), (0.05, 0.145), (-0.03, 0.125))):  # mane
            _spike(h, (0.0, y, z - 0.02), (0.0, y - 0.09, z + 0.17), 0.070 - 0.007 * i, mane, (0.0, 0.025, 0.0))
            for side in (-1.0, 1.0):
                h.cone((0.050 * side, y - 0.02, z - 0.04), (0.105 * side, y - 0.13, z + 0.09), 0.052 - 0.005 * i, mane,
                       sides=5)
    if style == "warden":  # long sage's beard, a lock each side
        pts, rads = _curve([(0.0, -0.005, -0.17), (0.0, -0.14, -0.17), (0.0, -0.29, -0.12)], [0.050, 0.046, 0.008])
        _chain(h, pts, rads, HAIR, sides=6)
        h.prism((0.0, -0.165, -0.166), (0.0, -0.190, -0.160), 0.050, 0.047, GOLD, sides=6)  # its ring
        for side in (-1.0, 1.0):
            _spike(h, (0.045 * side, 0.0, -0.13), (0.070 * side, -0.15, -0.11), 0.030, HAIR, (0.012 * side, 0.0, 0.0))
    elif style != "phantom":
        _spike(h, (0.0, 0.0, -0.17), (0.0, -0.145, -0.135), 0.036, mane, (0.0, 0.0, -0.015))  # chin beard

    for side, sfx in ((-1.0, "_l"), (1.0, "_r")):
        a = parts["sh" + sfx]
        a.blob((0.022 * side, -0.018, 0.0), (0.142, 0.138, 0.138), PRIMARY, subdiv=2)  # huge deltoid
        a.loft([(-0.33, 0.088, 0.088, 0.0), (-0.25, 0.102, 0.104, -0.004), (-0.17, 0.112, 0.116, -0.006),
                (-0.08, 0.122, 0.124, 0.0)], PRIMARY, sides=10, caps=False)
        if style not in ("phantom", "bulwark", "emperor"):  # spurs down the outside
            for y, r in ((0.030, 0.040), (-0.050, 0.036), (-0.125, 0.030)):
                a.cone((0.118 * side, y, 0.020), (0.215 * side, y + 0.055, 0.075), r, PRIMARY_DARK)
        f = parts["el" + sfx]
        f.blob((0.0, 0.0, 0.0), (0.094, 0.090, 0.094), PRIMARY)                   # elbow: no gap when bent
        f.loft([(-0.235, 0.088, 0.088, 0.0), (-0.14, 0.110, 0.110, 0.0), (-0.06, 0.106, 0.106, 0.0),
                (0.01, 0.090, 0.090, 0.0)], PRIMARY, sides=10, caps=False)
        if style == "grappler":  # wrestler's wrist wraps
            f.loft([(-0.235, 0.108, 0.108, 0.0), (-0.15, 0.121, 0.121, 0.0), (-0.065, 0.118, 0.118, 0.0)], CLOTH,
                   sides=10)
            for y in (-0.090, -0.145, -0.200):
                f.loft([(y - 0.009, 0.121, 0.121, 0.0), (y + 0.009, 0.124, 0.124, 0.0)], TRIM, sides=10, caps=False)
        elif style == "bulwark":  # plated gauntlet, flared over the elbow
            f.loft([(-0.240, 0.116, 0.116, 0.0), (-0.13, 0.130, 0.130, 0.0), (-0.030, 0.138, 0.138, 0.0),
                    (0.005, 0.152, 0.152, 0.0)], TRIM, sides=10)
            for y, r in ((-0.226, 0.122), (-0.120, 0.135), (-0.004, 0.155)):
                f.loft([(y - 0.012, r, r, 0.0), (y + 0.012, r + 0.001, r + 0.001, 0.0)], GOLD, sides=10, caps=False)
            for y in (-0.175, -0.065):
                f.cone((0.118 * side, y, 0.0), (0.200 * side, y + 0.055, 0.0), 0.036, GOLD, sides=5)
        elif style == "emperor":  # gilded gauntlet, enamel bands, a sapphire outside
            f.loft([(-0.240, 0.112, 0.112, 0.0), (-0.13, 0.126, 0.126, 0.0), (-0.030, 0.136, 0.136, 0.0),
                    (0.010, 0.158, 0.158, 0.0)], GOLD, sides=12)
            for y, r in ((-0.222, 0.118), (-0.030, 0.140)):
                f.loft([(y - 0.011, r, r, 0.0), (y + 0.011, r + 0.001, r + 0.001, 0.0)], CLOTH, sides=12, caps=False)
            f.prism((0.118 * side, -0.125, 0.0), (0.140 * side, -0.125, 0.0), 0.050, 0.042, GOLD, sides=8, smooth=False)
            _gem(f, (0.140 * side, -0.125, 0.0), (0.020, 0.034, 0.030), SOLE)
            _spike(f, (0.0, -0.060, 0.115), (0.0, 0.110, 0.225), 0.044, GOLD, (0.0, -0.01, 0.03))  # elbow fin
        else:
            f.loft([(-0.236, 0.106, 0.106, 0.0), (-0.215, 0.121, 0.121, 0.0), (-0.100, 0.124, 0.124, 0.0),
                    (-0.078, 0.114, 0.114, 0.0)], GOLD, sides=10)                  # gold bracer
            f.loft([(-0.175, 0.126, 0.126, 0.0), (-0.140, 0.127, 0.127, 0.0)], PRIMARY_DARK, sides=10,
                   caps=False)                                                 # its band
        if style == "clawer":  # long forearm blades, swept back past the elbow
            for y, tip, r in ((-0.18, 0.14, 0.040), (-0.10, 0.10, 0.032)):
                _spike(f, (0.07 * side, y, 0.080), (0.045 * side, tip, 0.210), r, TRIM, (0.0, -0.02, 0.035))
        elif style == "warden" and side < 0:  # round shield on the guard arm
            with armour(f, PIECE_SHIELD):  # off the arm once thrown / broken
                f.prism((-0.128, -0.12, 0.0), (-0.170, -0.12, 0.0), 0.245, 0.225, GOLD, sides=16)
                f.prism((-0.140, -0.12, 0.0), (-0.168, -0.12, 0.0), 0.262, 0.254, PRIMARY_DARK, sides=16)  # rim
                f.prism((-0.168, -0.12, 0.0), (-0.171, -0.12, 0.0), 0.205, 0.202, PRIMARY_DARK, sides=16)
                f.prism((-0.169, -0.12, 0.0), (-0.1725, -0.12, 0.0), 0.190, 0.187, GOLD, sides=16)  # ringed face
                f.prism((-0.170, -0.12, 0.0), (-0.184, -0.12, 0.0), 0.092, 0.082, TRIM, sides=12)  # boss
                f.blob((-0.182, -0.12, 0.0), (0.012, 0.052, 0.052), GOLD)  # short of FighterVisual.SHIELD_AT's glow
                for i in range(6):  # rivets round the rim
                    t = math.tau * (i + 0.5) / 6
                    f.blob((-0.168, -0.12 + 0.240 * math.cos(t), 0.240 * math.sin(t)), (0.010, 0.013, 0.013), TRIM)
            # Cracks across its face, one zig-zag per piece (hidden until cracked).
            for piece, line in ((PIECE_CRACK_1, ((0.09, 0.03), (0.13, 0.08), (0.16, 0.05), (0.215, 0.09))),
                                (PIECE_CRACK_2, ((-0.05, -0.08), (-0.10, -0.10), (-0.11, -0.15), (-0.17, -0.14)))):
                with armour(f, piece):
                    for (y0, z0), (y1, z1) in zip(line, line[1:]):
                        f.prism((-0.174, -0.12 + y0, z0), (-0.174, -0.12 + y1, z1), 0.013, 0.013, SOLE, sides=4,
                                smooth=False)
        elif style not in ("phantom", "grappler", "bulwark", "emperor"):
            for y, r in ((-0.045, 0.034), (0.015, 0.030)):  # forearm fins
                f.cone((0.0, y, 0.078), (0.0, y + 0.060, 0.185), r, PRIMARY_DARK)
        w = parts["wr" + sfx]
        w.loft([(-0.158, 0.082, 0.062, -0.006), (-0.110, 0.096, 0.080, 0.0), (-0.050, 0.094, 0.080, 0.0),
                (0.015, 0.076, 0.076, 0.0)], TRIM if style == "bulwark" else PRIMARY, sides=10, square=0.65)  # claw hand
        w.blob((0.0, -0.092, -0.068), (0.060, 0.050, 0.020), SKIN)                # palm plate
        for i in range(3):  # fingers and talons
            x = -0.060 + 0.060 * i
            w.prism((x, -0.135, -0.018), (x * 1.08, -0.196, -0.046), 0.030, 0.025, PRIMARY, sides=6)
            if style == "clawer":  # long and hooked
                pts, rads = _curve([(x * 1.08, -0.185, -0.042), (x * 1.12, -0.28, -0.085), (x * 1.12, -0.36, -0.17)],
                                   [0.028, 0.021, 0.003], 2)
                _chain(w, pts, rads, TRIM, sides=5)
            else:
                w.cone((x * 1.08, -0.188, -0.042), (x * 1.12, -0.262, -0.086), 0.023, talon, sides=5)
            if style == "emperor":  # a ring on every finger
                w.prism((x * 1.03, -0.152, -0.026), (x * 1.05, -0.172, -0.035), 0.036, 0.035, GOLD, sides=8)
                _gem(w, (x * 1.04, -0.156, 0.010), (0.017, 0.017, 0.013), (CLOTH, SOLE, CLOTH)[i])
        w.prism((-0.076 * side, -0.060, -0.030), (-0.112 * side, -0.112, -0.064), 0.030, 0.024, PRIMARY, sides=6)
        w.cone((-0.110 * side, -0.108, -0.062), (-0.132 * side, -0.170, -0.096), 0.022, talon, sides=5)  # thumb claw
        _dragon_leg(parts, side, sfx, style)
    _dragon_extras(parts, style)
    # The head is drawn at a human size: grow it and lift it off the neck.
    for v in parts["head"].bm.verts:
        v.co = v.co * DRAGON_HEAD_GROW + gd((0.0, DRAGON_HEAD_LIFT, 0.0))
    return parts


def _dragon_horns(h, side, style):
    """One side's horns (head coordinates, before DRAGON_HEAD_GROW)."""
    if style == "grappler":  # bull horns: out to the side, then forward and up
        _horn(h, [(0.10 * side, 0.17, 0.0), (0.22 * side, 0.20, -0.01), (0.30 * side, 0.27, -0.07),
                  (0.30 * side, 0.36, -0.13)], [0.052, 0.044, 0.028, 0.004], sides=8)
    elif style == "zoner":  # long, straight, swept far back
        _horn(h, [(0.07 * side, 0.19, 0.03), (0.11 * side, 0.29, 0.22), (0.13 * side, 0.36, 0.44)],
              [0.036, 0.024, 0.003])
    elif style == "clawer":  # short, hooked, forward
        _horn(h, [(0.08 * side, 0.19, 0.02), (0.12 * side, 0.30, 0.04), (0.12 * side, 0.34, -0.04)],
              [0.032, 0.020, 0.003], ring=False)
    elif style == "phantom":  # thin, back along the hood
        _horn(h, [(0.06 * side, 0.24, 0.05), (0.08 * side, 0.31, 0.20), (0.07 * side, 0.30, 0.36)],
              [0.024, 0.016, 0.003], sides=6)
    elif style == "bulwark":  # ram horns curled at the sides of the helm
        # Bone (the plates' slot is his dark steel), out of the helm, back, down
        # and round to a point beside the jaw.
        pts, rads = _curve([(x * side, y, z) for x, y, z in (
            (0.070, 0.205, -0.030), (0.145, 0.245, 0.010), (0.195, 0.215, 0.105), (0.205, 0.110, 0.150),
            (0.205, 0.020, 0.085), (0.220, 0.015, -0.020), (0.255, 0.075, -0.085))],
            [0.050, 0.050, 0.046, 0.040, 0.031, 0.020, 0.003], 2)
        _chain(h, pts, rads, SKIN, sides=8)
        for i in (2, 5, 8):  # gold bands
            h.prism(pts[i], pts[i + 1], rads[i] * 1.14, rads[i + 1] * 1.14, GOLD, sides=8)
    elif style == "emperor":  # lyre horns up past the crown, a second pair swept back
        for path, rads, bands in (
                (((0.090, 0.185, 0.030), (0.185, 0.290, 0.110), (0.215, 0.430, 0.180), (0.165, 0.590, 0.170)),
                 (0.046, 0.040, 0.027, 0.003), (2, 4)),
                (((0.105, 0.140, 0.060), (0.225, 0.150, 0.150), (0.320, 0.225, 0.270)), (0.034, 0.026, 0.003), (2,))):
            path = [(x * side, y, z) for x, y, z in path]
            _horn(h, path, rads, sides=8)
            fine, fine_r = _curve(path, rads)
            for i in bands:
                h.prism(fine[i], fine[i + 1], fine_r[i] * 1.18, fine_r[i + 1] * 1.18, GOLD, sides=8)
            _chain(h, fine[-3:], [r + 0.004 for r in fine_r[-3:]], GOLD, sides=8)  # gilded tip
    else:  # Chinese-dragon antlers: a beam back and up, two tines (the warden's wider, three).
        w = 1.35 if style == "warden" else 1.0
        a0, a1, a2 = (0.08 * side, 0.18, 0.03), (0.16 * w * side, 0.34, 0.16), (0.20 * w * side, 0.46, 0.30)
        _horn(h, [a0, a1, a2], [0.032, 0.025, 0.006], sides=6)
        h.cone(a1, (0.20 * w * side, 0.46, 0.08), 0.018, TRIM)
        h.cone((0.18 * w * side, 0.40, 0.23), (0.27 * w * side, 0.48, 0.20), 0.012, TRIM)
        if style == "warden":
            h.cone((0.19 * w * side, 0.43, 0.26), (0.30 * w * side, 0.42, 0.34), 0.011, TRIM)


def _gem(part, center, radii, slot):
    """Cut jewel in the slot's colour (GEM shading), or a pearl in PRIMARY."""
    with armour(part, GEM):
        part.blob(center, radii, slot, subdiv=2 if slot == PRIMARY else 1, smooth=slot == PRIMARY)


def _emperor_extras(parts):
    """The final boss's regalia: the most adorned of all the dragons. Gold plate
    with crimson enamel, crown, pearls, an ermine-collared cape. Jewels are
    rubies (CLOTH) and sapphires (SOLE)."""
    c, h, p = parts["chest"], parts["head"], parts["pelvis"]
    h.blob((0.0, 0.080, -0.300), (0.022, 0.018, 0.012), PRIMARY)  # the snout's and the jaw's open tips,
    h.blob((0.0, 0.014, -0.268), (0.022, 0.012, 0.014), SKIN)     # dark dots on a white dragon
    # Crown: a jewelled band and points leaning out, the front one tallest.
    h.loft([(0.172, 0.134, 0.142, 0.002), (0.184, 0.142, 0.150, 0.002), (0.222, 0.140, 0.148, 0.004),
            (0.232, 0.132, 0.140, 0.004)], GOLD, sides=14)
    for i in range(10):
        a = math.tau * i / 10
        tall = 0.165 if i == 0 else 0.085 + 0.030 * (i % 2)
        x, z = math.sin(a), -math.cos(a)
        h.cone((0.130 * x, 0.222, 0.004 + 0.138 * z), (0.162 * x, 0.222 + tall, 0.004 + 0.172 * z), 0.036, GOLD, sides=4)
        if i != 0:
            _gem(h, (0.142 * x, 0.203, 0.003 + 0.150 * z), (0.016, 0.016, 0.016), SOLE if i % 2 else CLOTH)
        if i % 2 or i == 0:
            _gem(h, (0.163 * x, 0.225 + tall, 0.004 + 0.173 * z), (0.014, 0.014, 0.014), PRIMARY)
    h.prism((0.0, 0.212, -0.140), (0.0, 0.212, -0.160), 0.042, 0.036, GOLD, sides=8, smooth=False)
    _gem(h, (0.0, 0.212, -0.162), (0.025, 0.031, 0.018), CLOTH)
    h.prism((0.0, -0.062, -0.162), (0.0, -0.086, -0.156), 0.033, 0.030, GOLD, sides=8)  # beard ring
    for side in (-1.0, 1.0):  # earrings: a hoop and a sapphire drop
        ring = [(0.165 * side, 0.070 + 0.034 * math.cos(math.tau * k / 8), 0.055 + 0.034 * math.sin(math.tau * k / 8))
                for k in range(9)]
        _chain(h, ring, [0.008] * 9, GOLD, sides=5)
        _gem(h, (0.165 * side, 0.008, 0.055), (0.015, 0.028, 0.015), SOLE)

    if GOLDEN:
        _golden_maw(c)
    else:
        _emperor_chest(c)
    _emperor_plate(parts)


# Building the final boss's last form (char=dragon_emperor_gold): the emperor's
# body and plate, a maw where the cuirass and the cape were.
GOLDEN = False


def build_golden_emperor():
    global GOLDEN
    GOLDEN = True
    return build_dragon("emperor")


def _golden_maw(c):
    """A dragon's maw open across the chest: gold lips, two rows of teeth, the
    throat black with an ember at the back, eyes over it, gold running off."""
    def front(x, y, out):  # on the chest's front at (x, y), `out` m off it
        return (x, y, 0.014 - 0.205 * math.sqrt(max(1.0 - (x / 0.31) ** 2, 0.0)) - out)
    cy, rx, ry = 0.135, 0.205, 0.125
    c.blob((0.0, cy, -0.165), (rx, ry, 0.062), HAIR, subdiv=2)                       # throat
    c.blob((0.0, cy - 0.050, -0.205), (0.085, 0.034, 0.040), CLOTH, subdiv=2)        # tongue
    c.blob((0.0, cy + 0.020, -0.214), (0.040, 0.034, 0.020), SOLE)                   # ember
    n = 18
    ring = [front(rx * 1.04 * math.sin(math.tau * k / n), cy + ry * 1.08 * math.cos(math.tau * k / n), 0.016)
            for k in range(n + 1)]
    _chain(c, ring, [0.036] * (n + 1), GOLD, sides=7)                                 # lips
    for i in range(7):  # teeth, the outer ones longest
        x = -0.150 + 0.050 * i
        arch = ry * math.sqrt(max(1.0 - (x / rx) ** 2, 0.0))
        tall = 0.066 if i in (1, 5) else 0.044
        for way in (1.0, -1.0):
            root = front(x, cy + way * arch, 0.026)
            c.cone(root, (x * 0.96, root[1] - way * tall, root[2] - 0.012), 0.018, TRIM, sides=5)
    for side in (-1.0, 1.0):  # its eyes under heavy brows
        eye = front(0.120 * side, 0.300, 0.012)
        _gem(c, eye, (0.030, 0.018, 0.018), CLOTH)
        _spike(c, front(0.060 * side, 0.318, 0.010), front(0.215 * side, 0.372, 0.050), 0.030, GOLD, (0.0, 0.0, 0.0))
        c.blob(front(0.030 * side, 0.284, 0.020), (0.018, 0.013, 0.014), HAIR)        # nostrils
    for x, y, tall in ((-0.17, 0.02, 0.10), (-0.06, -0.01, 0.13), (0.05, -0.01, 0.09), (0.15, 0.02, 0.14)):  # it runs
        top = front(x, y, 0.010)
        c.blob(top, (0.022, 0.026, 0.018), GOLD)
        c.cone(top, (x, y - tall, top[2]), 0.017, GOLD, sides=6)
    for i in range(5):  # slabs of the hoard down the back
        y = 0.330 - 0.085 * i
        _spike(c, (0.0, y, 0.190), (0.0, y + 0.10, 0.340 - 0.020 * i), 0.052, GOLD, (0.0, 0.0, 0.0))


def _emperor_chest(c):
    # Cuirass: the bulwark's shell, gold, with enamel chevrons and a great ruby.
    plate = [(-0.045, 0.274, 0.238, 0.008)] + _grown(DRAGON_CHEST[1:6], 0.046)
    c.loft(plate, GOLD, sides=14, caps=False)
    c.loft([(-0.054, 0.282, 0.246, 0.008), (-0.014, 0.286, 0.246, 0.009)], CLOTH, sides=14)
    for y in (-0.054, -0.014):
        c.loft([(y - 0.007, 0.289, 0.250, 0.008), (y + 0.007, 0.289, 0.250, 0.008)], GOLD, sides=14)
    for side in (-1.0, 1.0):
        for deg, tall, slot, lift in ((0, 0.062, CLOTH, 0.006), (0, 0.022, GOLD, 0.014)):
            c.strap(plate, [(deg, 0.165, tall, lift), (26 * side, 0.200, tall, lift), (56 * side, 0.265, tall * 0.8, lift)],
                    slot)
            c.strap(plate, [(deg, 0.060, tall * 0.8, lift), (24 * side, 0.082, tall * 0.8, lift),
                            (50 * side, 0.125, tall * 0.5, lift)], slot)
    c.prism((0.0, 0.165, -0.225), (0.0, 0.165, -0.274), 0.082, 0.068, GOLD, sides=8, smooth=False)
    _gem(c, (0.0, 0.165, -0.276), (0.050, 0.050, 0.028), CLOTH)
    for i in range(8):  # pearls round it
        a = math.tau * i / 8
        _gem(c, (0.066 * math.sin(a), 0.165 + 0.066 * math.cos(a), -0.268), (0.011, 0.011, 0.011), PRIMARY)
    _gem(c, on_body(plate, 0.060, 0.0, 0.016), (0.022, 0.028, 0.014), SOLE)
    # Necklaces: two strands of pearls and gold beads, jewels hung from the lower.
    for drop, n, r in ((0.024, 11, 0.019), (0.082, 13, 0.021)):
        for i in range(n):
            a = math.radians(-62 + 124 * i / (n - 1.0))
            y = 0.345 - drop * math.cos(a * 1.45)
            _gem(c, on_body(plate, y, a, 0.012), (r, r, r), PRIMARY)
            if drop > 0.05 and i % 3 == 1:
                _gem(c, on_body(plate, y - 0.034, a, 0.014), (0.015, 0.022, 0.012), SOLE)
    # Cape with an ermine collar, split round the tail below (as the phantom's).
    cape = ((-0.21, 0.375, 0.200, 0.140, 0.368), (0.05, 0.352, 0.182, 0.138, 0.345), (0.22, 0.340, 0.170, 0.135, 0.333),
            (0.33, 0.300, 0.172, 0.115, 0.293), (0.40, 0.215, 0.150, 0.075, 0.209))
    c.shell(cape, CLOTH, segments=12, thick=0.012)
    low = ((-0.86, 0.460, 0.300, 0.190, 0.452), (-0.50, 0.415, 0.245, 0.160, 0.408), (-0.21, 0.375, 0.200, 0.140, 0.368))
    c.shell(low, CLOTH, segments=6, thick=0.012, span=0.50, lined=True)
    c.shell([(y, w + 0.007, d + 0.007, z, o + 0.005) for y, w, d, z, o in
             ((-0.868, 0.461, 0.301, 0.190, 0.453), (-0.800, 0.4525, 0.290, 0.184, 0.4445))], GOLD, segments=6, thick=0.026,
            span=0.51)                                                         # gold hem
    fur = ((-0.800, 0.4525, 0.290, 0.184, 0.4445), (-0.690, 0.438, 0.273, 0.176, 0.430))
    c.shell([(y, w + 0.012, d + 0.012, z, o + 0.009) for y, w, d, z, o in fur], PRIMARY, segments=6, thick=0.036, span=0.51)
    for side in (-1.0, 1.0):  # ermine over the hem, and its black tails
        for i in range(6):
            a = math.radians(88 + 9.5 * i) * side
            y = -0.722 - 0.036 * (i % 2)
            x, z = 0.457 * math.sin(a), 0.180 - 0.292 * math.cos(a)
            c.cone((x, y + 0.016, z), (x * 1.01, y - 0.030, z + 0.004), 0.013, HAIR, sides=4)
    for i in range(13):  # ermine collar
        a = math.radians(62 + 236 * i / 12.0)
        x, y, z = 0.262 * math.sin(a), 0.405 - 0.030 * math.cos(a), 0.045 - 0.245 * math.cos(a)
        c.blob((x, y, z), (0.086, 0.076, 0.080), PRIMARY, subdiv=2)
        for up, out in ((0.034, 0.060), (-0.030, 0.066)):
            b = a + (0.10 if up > 0 else -0.10)
            n = (math.sin(b), -math.cos(b))
            c.cone((x + n[0] * out, y + up, z + n[1] * out), (x + n[0] * (out + 0.026), y + up - 0.034, z + n[1] * (out + 0.026)),
                   0.015, HAIR, sides=4)
    # The clan's emblem on the back, the Dragon Hand: palm and talons in gold.
    _dragon_hand(c, (0.0, 0.010, 0.300), 1.0)
    _gem(c, (0.0, 0.010, 0.347), (0.046, 0.046, 0.024), CLOTH)
    for side in (-1.0, 1.0):  # brooches at the cape's corners
        c.prism((0.205 * side, 0.350, -0.115), (0.225 * side, 0.350, -0.160), 0.048, 0.040, GOLD, sides=8, smooth=False)
        _gem(c, (0.226 * side, 0.350, -0.164), (0.027, 0.027, 0.020), SOLE)


def _emperor_plate(parts):
    p = parts["pelvis"]
    for side, sfx in ((-1.0, "_l"), (1.0, "_r")):
        a = parts["sh" + sfx]  # layered pauldrons, enamel-edged, winged
        for x, y, r, tall in ((0.052, -0.110, 0.174, 0.110), (0.056, -0.045, 0.192, 0.130), (0.050, 0.025, 0.206, 0.155)):
            a.rag_cap((x * side, y, 0.0), (r, tall, r), GOLD, side, rag=False, sides=12)
            a.loft([(y - 0.020, r + 0.007, r + 0.007, 0.0), (y + 0.006, r + 0.008, r + 0.008, 0.0)], CLOTH, sides=12, caps=False,
                   at_x=x * side)
        for z, up in ((-0.075, 0.24), (0.010, 0.32), (0.095, 0.26)):
            _spike(a, (0.135 * side, 0.090, z), (0.290 * side, up, z * 1.5 + 0.03), 0.046, GOLD, (0.035 * side, -0.02, 0.0))
        a.prism((0.105 * side, 0.060, -0.165), (0.118 * side, 0.066, -0.206), 0.054, 0.044, GOLD, sides=8, smooth=False)
        _gem(a, (0.119 * side, 0.066, -0.208), (0.031, 0.031, 0.021), CLOTH)
        a.loft([(-0.262, 0.112, 0.114, -0.004), (-0.232, 0.116, 0.118, -0.004)], GOLD, sides=12)  # armlet

    # Belt, tassets, tabard and a swag of chain with coins.
    p.loft(DRAGON_BELT, CLOTH, sides=14)
    for y in (0.012, 0.112):
        p.loft([(y - 0.011, 0.229, 0.193, 0.0), (y + 0.011, 0.229, 0.193, 0.0)], GOLD, sides=14, caps=False)
    p.prism((0.0, 0.062, -0.170), (0.0, 0.062, -0.214), 0.104, 0.092, GOLD, sides=8, smooth=False)
    _gem(p, (0.0, 0.062, -0.216), (0.054, 0.054, 0.030), SOLE)
    for i, deg in enumerate((44, 78, 112, -44, -78, -112)):
        a = math.radians(deg)
        p.prism(on_body(DRAGON_BELT, 0.062, a, -0.01), on_body(DRAGON_BELT, 0.062, a, 0.016), 0.040, 0.034, GOLD, sides=8,
                smooth=False)
        _gem(p, on_body(DRAGON_BELT, 0.062, a, 0.018), (0.019, 0.019, 0.019), CLOTH)
    # Tassets ride the thighs, not the belt: a leg stepping forward would
    # swallow plates hung from the pelvis.
    guard = ((-0.360, 0.182, 0.188, 0.0), (0.020, 0.164, 0.170, 0.0))
    for side, sfx in ((-1.0, "_l"), (1.0, "_r")):
        th = parts["hip" + sfx]
        for y, tall, lift in ((-0.255, 0.150, 0.012), (-0.110, 0.190, 0.024)):
            def band(at, high, off):
                th.strap(guard, [(deg * side, at, high, off) for deg in range(32, 149, 13)], CLOTH if high < 0.03 else GOLD)
            band(y, tall, lift)
            band(y - tall / 2 + 0.034, 0.024, lift + 0.006)  # enamel
        _gem(th, on_body(guard, -0.095, math.radians(90 * side), 0.026), (0.016, 0.028, 0.028), SOLE)
    # Tabard, leaning out to its hem, which ends above the knees.
    for hem, w0, w1, z, thick, slot in ((-0.375, 0.200, 0.150, 0.0, 0.010, GOLD), (-0.350, 0.164, 0.118, -0.004, 0.018, CLOTH)):
        verts = []
        for y, w, at in ((hem, w0, -0.212 + 0.18 * hem), (0.02, w1, -0.212)):
            for x, d in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                verts.append((x * w / 2, y, at + z + d * thick / 2))
        p._finish(verts, [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], slot, False)
    p.prism((0.0, -0.270, -0.266), (0.0, -0.270, -0.284), 0.054, 0.046, GOLD, sides=4, smooth=False)
    _gem(p, (0.0, -0.270, -0.284), (0.022, 0.022, 0.014), CLOTH)
    for side in (-1.0, 1.0):
        for i in range(9):
            a = math.radians(20 + 4.5 * i)
            sag = 0.095 * math.sin(math.pi * i / 8.0)
            at = (0.262 * math.sin(a) * side, 0.005 - sag, -0.232 * math.cos(a))
            p.blob(at, (0.014, 0.014, 0.014), GOLD)
            if i in (2, 4, 6):  # coins
                n = (math.sin(a) * side, 0.0, -math.cos(a))
                p.prism((at[0], at[1] - 0.036, at[2]), (at[0] + 0.010 * n[0], at[1] - 0.036, at[2] + 0.010 * n[2]), 0.028,
                        0.028, GOLD, sides=10, smooth=False)


def build_greatsword():
    """The final boss's golden greatsword (phase 1): a prop at rig size, its
    origin in the middle of the grip, blade along +y, flat facing z."""
    s = Part("sword")
    s.prism((0.0, -0.22, 0.0), (0.0, 0.17, 0.0), 0.030, 0.034, CLOTH, sides=8)     # grip
    for i in range(5):
        y = -0.17 + 0.075 * i
        s.prism((0.0, y - 0.008, 0.0), (0.0, y + 0.008, 0.0), 0.038, 0.038, GOLD, sides=8)
    s.blob((0.0, -0.265, 0.0), (0.062, 0.062, 0.052), GOLD, subdiv=2)              # pommel
    # Blade: a slab with ground edges, widening to a chisel point.
    verts, faces = [], []
    rows = ((0.20, 0.150, 0.034), (0.34, 0.165, 0.036), (1.45, 0.200, 0.030), (1.72, 0.190, 0.026), (2.02, 0.012, 0.006))
    for y, w, d in rows:
        verts += [(x * w, y, z * d) for x, z in ((-1, 0), (-0.62, -1), (0.62, -1), (1, 0), (0.62, 1), (-0.62, 1))]
    for r in range(len(rows) - 1):
        faces += [(r * 6 + i, r * 6 + (i + 1) % 6, r * 6 + 6 + (i + 1) % 6, r * 6 + 6 + i) for i in range(6)]
    faces += [tuple(range(6))[::-1], tuple(range(len(verts) - 6, len(verts)))]
    s._finish(verts, faces, GOLD, False)
    for z in (-1.0, 1.0):
        s.frustum(0.30, 1.40, (0.075, 0.010), (0.050, 0.010), CLOTH, (0.0, 0.0, 0.032 * z))  # enamel fuller
        for i in range(4):
            y = 0.50 + 0.25 * i
            s.prism((0.0, y, 0.030 * z), (0.0, y, 0.046 * z), 0.050, 0.042, GOLD, sides=4, smooth=False)
            _gem(s, (0.0, y, 0.046 * z), (0.021, 0.027, 0.013), SOLE if i % 2 else PRIMARY)
        s.prism((0.0, 0.20, 0.030 * z), (0.0, 0.20, 0.078 * z), 0.082, 0.066, GOLD, sides=8, smooth=False)
        _gem(s, (0.0, 0.20, 0.080 * z), (0.046, 0.046, 0.026), CLOTH)
    _gem(s, (0.0, -0.325, 0.0), (0.030, 0.034, 0.030), CLOTH)
    s.box((0.0, 0.195, 0.0), (0.30, 0.085, 0.090), GOLD)                          # guard: dragon wings
    for side in (-1.0, 1.0):
        for tip, r in (((0.42, 0.34), 0.050), ((0.40, 0.20), 0.044), ((0.32, 0.08), 0.036)):
            _spike(s, (0.11 * side, 0.195, 0.0), (tip[0] * side, tip[1], 0.0), r, GOLD, (0.02 * side, -0.03, 0.0))
    return {"sword": s}


def _dragon_extras(parts, style):
    """A general's own pieces on top of the shared body."""
    if style == "emperor":
        return _emperor_extras(parts)
    c, h, p, t = parts["chest"], parts["head"], parts["pelvis"], parts["torso"]
    if style == "grappler":
        for side in (-1.0, 1.0):  # bulging traps and a broad back
            c.blob((0.235 * side, 0.325, 0.02), (0.135, 0.105, 0.135), PRIMARY, subdiv=2)
        for deg in (-52, -26, 0, 26, 52):  # tusks hung from the torc
            t_ = math.radians(deg)
            x, z = 0.176 * math.sin(t_), -0.168 * math.cos(t_)
            c.cone((x, 0.372, z), (x * 1.18, 0.285 + 0.02 * abs(deg) / 26.0, z - 0.040), 0.024, TRIM, sides=5)
        ring = [(0.030 * math.sin(math.tau * k / 8), 0.062 + 0.032 * math.cos(math.tau * k / 8), -0.306)
                for k in range(9)]
        _chain(h, ring, [0.008] * 9, GOLD, sides=5)                             # nose ring
    elif style == "zoner":
        # Fire-breather: a gold gorget over the throat, a fin frill behind the
        # jaw, a long sleeveless coat, open in front and split round the tail.
        c.loft([(0.345, 0.186, 0.172, 0.0), (0.385, 0.158, 0.152, -0.004), (0.455, 0.136, 0.136, -0.016),
                (0.468, 0.146, 0.146, -0.018)], GOLD, sides=12)
        c.shell(DRAGON_COAT, CLOTH, segments=12, thick=0.012)
        c.shell([r[:4] + (r[4] - 0.004,) for r in _grown(DRAGON_COAT, 0.007)], GOLD, segments=1, thick=0.020,
                span=0.026)                                                    # its edging
        skirt = ((-0.60, 0.325, 0.290, 0.010, 0.190), (-0.30, 0.292, 0.246, 0.006, 0.180),
                 (-0.02, 0.236, 0.200, 0.0, 0.160), (0.02, 0.228, 0.192, 0.0, 0.156))
        p.shell(skirt, CLOTH, segments=7, thick=0.012, span=0.50)
        p.shell([(y, w + 0.006, d + 0.006, z, o - 0.002) for y, w, d, z, o in
                 ((-0.606, 0.326, 0.291, 0.010, 0.190), (-0.565, 0.321, 0.285, 0.010, 0.189))], GOLD, segments=7,
                thick=0.020, span=0.51)                                        # gold hem
        for side in (-1.0, 1.0):
            for i in range(4):
                y = 0.185 - 0.050 * i
                h.cone((0.108 * side, y, 0.045), (0.255 * side, y + 0.075 - 0.035 * i, 0.135), 0.036, PRIMARY_DARK,
                       sides=4)
            c.rag_cap((0.292 * side, 0.300, 0.012), (0.150, 0.110, 0.160), PRIMARY_DARK, side, rag=False, sides=10)
            c.loft([(0.286, 0.150, 0.160, 0.012), (0.302, 0.154, 0.164, 0.012)], GOLD, sides=10, at_x=0.292 * side)
    elif style == "clawer":
        for i in range(6):  # raptor crest down the skull
            z = -0.075 + 0.045 * i
            y = 0.108 + 0.112 * (1.0 - (z / 0.19) ** 2) ** 0.5 - 0.012
            tall = (0.075, 0.110, 0.130, 0.125, 0.110, 0.090)[i]
            h.cone((0.0, y, z), (0.0, y + tall * 0.75, z + tall * 0.75), 0.030, PRIMARY_DARK, sides=4)
        for side in (-1.0, 1.0):
            # Raider's harness: two crossed straps, and stripes on the flanks.
            loop = [(a, 0.170 + 0.115 * side * math.sin(math.radians(a)), 0.044, 0.034 if abs(a) < 65 else 0.012)
                    for a in range(-90, 271, 20)]
            c.strap(DRAGON_CHEST, loop, CLOTH)
            for low, reach in ((0.235, 60), (0.150, 56), (0.070, 48)):
                c.strap(DRAGON_CHEST, [(180 - 22 * side, low, 0.006), (180 - (22 + reach) * 0.5 * side, low + 0.012, 0.034),
                                       (180 - reach * side, low + 0.045, 0.006)], PRIMARY_DARK, lift=0.006)
        c.prism((0.0, 0.170, -0.205), (0.0, 0.170, -0.238), 0.044, 0.038, GOLD, sides=10, smooth=False)  # harness ring
    elif style == "warden":
        h.loft([(0.176, 0.128, 0.134, 0.004), (0.190, 0.134, 0.140, 0.004), (0.212, 0.112, 0.118, 0.006)], GOLD,
               sides=12)                                                       # circlet
        h.cone((0.0, 0.196, -0.120), (0.0, 0.285, -0.128), 0.034, GOLD, sides=4)
        h.blob((0.0, 0.200, -0.140), (0.024, 0.028, 0.014), TRIM)                 # circlet gem
        # Monk's sash: shoulder to hip across the chest, and a split cloth skirt.
        loop = [(a, 0.185 + 0.125 * math.sin(math.radians(a)), 0.085, 0.030 if abs(a) < 65 else 0.014)
                for a in range(-90, 271, 20)]
        c.strap(DRAGON_CHEST, loop, CLOTH)
        for off in (-0.046, 0.046):  # its edges
            c.strap(DRAGON_CHEST, [(a, y + off, 0.012, lift + 0.003) for a, y, _tall, lift in loop], GOLD)
        c.blob(on_body(DRAGON_CHEST, 0.245, math.radians(30), 0.034), (0.034, 0.034, 0.018), GOLD)  # brooch
        skirt = ((-0.40, 0.305, 0.262, 0.0, 0.050), (-0.20, 0.276, 0.228, 0.0, 0.050), (-0.02, 0.232, 0.190, 0.0, 0.050),
                 (0.02, 0.226, 0.184, 0.0, 0.050))
        p.shell(skirt, CLOTH, segments=8, thick=0.012, span=0.60)
        p.shell([(-0.406, 0.312, 0.269, 0.0, 0.048), (-0.368, 0.307, 0.263, 0.0, 0.048)], GOLD, segments=8, thick=0.020,
                span=0.61)                                                     # gold hem
    elif style == "phantom":
        # Hood over the skull, a gold mask over the snout, a tattered cape.
        h.bore([(0.250, 0.002, 0.002, 0.095), (0.205, 0.062, 0.064, 0.115), (0.150, 0.118, 0.116, 0.126),
                (0.070, 0.152, 0.146, 0.126), (-0.010, 0.158, 0.154, 0.124), (-0.080, 0.150, 0.146, 0.122),
                (-0.098, 0.138, 0.134, 0.120), (-0.070, 0.112, 0.104, 0.112)], CLOTH, sides=14)
        # The mask in two halves: its left one cracks off Unmasked (a tagged piece,
        # FighterVisual.MASK_HALF).
        mask = [(z, w + 0.009, hh + 0.009, y) for z, w, hh, y in DRAGON_SKULL[5:10]]
        for side in (-1.0, 1.0):
            with armour(h, PIECE_HELM if side < 0.0 else 0):
                h.bore(mask, GOLD, sides=6, arc=(0.0, 112.0 * side))
                h.prism((0.034 * side, 0.142, -0.176), (0.092 * side, 0.142, -0.106), 0.014, 0.020, HAIR, sides=6,
                        squash=0.7)                                            # mask eye slits
                h.cone((0.060 * side, 0.165, -0.085), (0.085 * side, 0.255, -0.105), 0.026, GOLD, sides=4)  # its crown
        c.loft([(0.300, 0.300, 0.222, 0.018), (0.345, 0.262, 0.196, 0.016), (0.410, 0.176, 0.166, 0.004),
                (0.462, 0.142, 0.144, -0.010), (0.452, 0.118, 0.120, -0.012)], CLOTH, sides=14, caps=False)  # cowl
        c.loft([(0.292, 0.303, 0.225, 0.018), (0.310, 0.299, 0.221, 0.018)], PRIMARY_DARK, sides=14)
        c.blob((0.0, 0.330, -0.196), (0.036, 0.044, 0.022), GOLD)                  # brooch
        # Cape: one curved sheet from the shoulders, split round the tail below.
        c.shell(((-0.21, 0.325, 0.165, 0.125, 0.320), (0.05, 0.310, 0.150, 0.122, 0.305), (0.22, 0.305, 0.140, 0.118, 0.300),
                 (0.33, 0.268, 0.168, 0.092, 0.263), (0.39, 0.190, 0.146, 0.060, 0.186)), CLOTH, segments=10, thick=0.012)
        c.shell(((-0.60, 0.370, 0.220, 0.150, 0.364), (-0.20, 0.325, 0.165, 0.125, 0.320)), CLOTH, segments=5, thick=0.012,
                span=0.42)
        for side in (-1.0, 1.0):  # its tatters
            for deg, low in ((88, -0.74), (106, -0.68), (124, -0.78), (141, -0.70)):
                t_ = math.radians(deg)
                x, z = 0.364 * math.sin(t_) * side, 0.150 - 0.214 * math.cos(t_)
                wide = (0.012, 0.100) if deg < 115 else (0.115, 0.012)  # flat, along the sheet
                c.frustum(low, -0.590, (wide[0] * 0.15, wide[1] * 0.15), wide, CLOTH, (x, 0.0, z))
    elif style == "bulwark":
        # Three plates the sim breaks off piece by piece (Plate skill): the
        # breastplate with the pauldrons, the greaves with the side tassets,
        # the helm (the ram horns and gauntlets stay).
        for side, sfx in ((-1.0, "_l"), (1.0, "_r")):  # layered pauldrons
            a = parts["sh" + sfx]
            with armour(a, PIECE_BREAST):  # a dome over two smaller plates, gold-edged
                for x, y, r, tall in ((0.052, -0.110, 0.172, 0.110), (0.056, -0.050, 0.188, 0.130),
                                      (0.050, 0.015, 0.200, 0.155)):
                    a.rag_cap((x * side, y, 0.0), (r, tall, r), TRIM, side, rag=False, sides=12)
                    a.loft([(y - 0.018, r, r, 0.0), (y + 0.006, r + 0.004, r + 0.004, 0.0)], GOLD, sides=12,
                           caps=False, at_x=x * side)
                for z in (-0.085, 0.0, 0.085):  # studs
                    a.cone((0.120 * side, 0.130 - 0.3 * abs(z), z), (0.195 * side, 0.225 - 0.3 * abs(z), z * 1.3), 0.034,
                           GOLD, sides=5)
        with armour(p, PIECE_GREAVES):  # side tassets, two lames
            for low, high, out, o in ((-0.330, -0.140, 0.0, 0.215), (-0.190, 0.010, 0.012, 0.205)):
                rings = [(y, 0.262 - 0.17 * y + out, 0.200 - 0.10 * y + out, 0.0, o) for y in (low, high)]
                p.shell(rings, TRIM, segments=4, thick=0.016, span=0.26)
                p.shell([(y, w + 0.006, d + 0.006, z, o) for y, w, d, z, o in
                         [(low - 0.006,) + rings[0][1:], (low + 0.022,) + rings[0][1:]]], GOLD, segments=4, thick=0.026,
                        span=0.26)
        with armour(c, PIECE_BREAST):  # cuirass, front and back
            plate = _grown(DRAGON_CHEST[1:6], 0.046)
            plate = [(-0.045, 0.274, 0.238, 0.008)] + plate
            c.loft(plate, TRIM, sides=14, caps=False)
            c.loft([(-0.052, 0.280, 0.244, 0.008), (-0.022, 0.282, 0.244, 0.009)], GOLD, sides=14)  # its hem
            c.loft([(0.346, 0.292, 0.218, 0.014), (0.372, 0.262, 0.196, 0.012)], GOLD, sides=14)  # its collar
            c.prism((0.0, -0.02, -0.226), (0.0, 0.215, -0.240), 0.014, 0.026, GOLD, sides=4, smooth=False)  # keel
            for side in (-1.0, 1.0):  # gold chevrons from the boss to the shoulders
                c.strap(plate, [(0.0, 0.195, 0.036, 0.008), (24 * side, 0.225, 0.032, 0.008),
                                (50 * side, 0.275, 0.026, 0.008)], GOLD)
            c.prism((0.0, 0.195, -0.225), (0.0, 0.195, -0.264), 0.074, 0.062, GOLD, sides=8, smooth=False)  # boss
            c.blob((0.0, 0.195, -0.264),(0.034, 0.034, 0.016), PRIMARY_DARK)
        with armour(h, PIECE_HELM):
            h.bore([(0.186, 0.002, 0.002, 0.120), (0.176, 0.050, 0.048, 0.120),
                    (0.150, 0.100, 0.096, 0.120), (0.075, 0.140, 0.132, 0.116),
                    (0.0, 0.147, 0.137, 0.116), (-0.065, 0.136, 0.120, 0.114), (-0.095, 0.120, 0.098, 0.112),
                    (-0.085, 0.100, 0.080, 0.108)], TRIM, sides=12)              # helm
            h.bore([(-0.078, 0.139, 0.121, 0.114), (-0.100, 0.127, 0.106, 0.112)], GOLD, sides=12)  # its rim
            h.prism((0.0, 0.212, -0.088), (0.0, 0.138, -0.255), 0.034, 0.018, TRIM, sides=4, smooth=False)  # nose guard
            h.bore([(0.215, 0.006, 0.030, 0.150), (0.150, 0.016, 0.062, 0.190), (0.050, 0.018, 0.070, 0.238),
                    (-0.050, 0.018, 0.060, 0.232), (-0.105, 0.006, 0.020, 0.215)], GOLD, sides=8)  # helm crest


BUILDERS = {"brawler": build_brawler, "bulk": build_bulk, "sprite": build_sprite, "titan": build_titan,
            "dragon": build_dragon, "greatsword": build_greatsword}
OUT_FILES = {"greatsword": "assets/models/greatsword.glb"}  # else fighter_<char>.glb
for _style in DRAGON_STYLES:
    BUILDERS["dragon_" + _style] = (lambda s: (lambda: build_dragon(s)))(_style)
# body_scale applied to `preview=` renders only (the game applies its own).
# Extra room in the preview frame for horns and tails.
PREVIEW_ZOOM_OUT = {"dragon": 1.25}
PREVIEW_SCALE = {"bulk": BULK_SCALE, "sprite": SPRITE_SCALE, "titan": TITAN_SCALE, "dragon": DRAGON_SCALE}
for _style in DRAGON_STYLES:
    PREVIEW_ZOOM_OUT["dragon_" + _style] = 1.25
    PREVIEW_SCALE["dragon_" + _style] = DRAGON_SCALE
PREVIEW_SCALE["dragon_emperor"] = EMPEROR_SCALE
for _name in ("brawler", "bulk", "sprite", "titan"):  # the CPU variants
    BUILDERS[_name + "_cpu"] = (lambda build: (lambda: build(cpu=True)))(BUILDERS[_name])
    if _name in PREVIEW_SCALE:
        PREVIEW_SCALE[_name + "_cpu"] = PREVIEW_SCALE[_name]
# Preview colours of the final boss (and his sword): white scales, silver mane,
# ivory plates and horns, crimson and rubies, sapphires.
EMPEROR_PREVIEW = {
    PRIMARY: (0.95, 0.95, 0.97), PRIMARY_DARK: (0.68, 0.71, 0.80), SKIN: (0.93, 0.86, 0.72), CLOTH: (0.62, 0.03, 0.09),
    TRIM: (0.96, 0.92, 0.82), HAIR: (0.10, 0.08, 0.11), GOLD: (0.95, 0.72, 0.20), SOLE: (0.07, 0.25, 0.85),
}
BUILDERS["dragon_emperor_gold"] = build_golden_emperor
PREVIEW_ZOOM_OUT["dragon_emperor_gold"] = 1.25
PREVIEW_SCALE["dragon_emperor_gold"] = (2.2, 2.2, 2.2)
GOLDEN_PREVIEW = {
    PRIMARY: (0.98, 0.72, 0.16), PRIMARY_DARK: (0.78, 0.46, 0.07), SKIN: (1.0, 0.86, 0.42), CLOTH: (0.95, 0.2, 0.04),
    TRIM: (1.0, 0.9, 0.6), HAIR: (0.12, 0.03, 0.02), GOLD: (0.95, 0.72, 0.20), SOLE: (1.0, 0.45, 0.05),
}
PREVIEW_COLORS = {"dragon_emperor": EMPEROR_PREVIEW, "greatsword": EMPEROR_PREVIEW,
                  "dragon_emperor_gold": GOLDEN_PREVIEW}


def make_materials(char):
    mats = []
    for slot in range(PALETTE_SIZE):
        m = bpy.data.materials.new("slot_%d" % slot)
        c = PREVIEW_COLORS.get(char, PREVIEW)[slot]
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
    out = args.get("out", OUT_FILES.get(char, "assets/models/fighter_%s.glb" % char))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = make_materials(char)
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
