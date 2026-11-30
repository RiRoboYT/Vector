"""Facial expression shape keys for the fighters (used by build_fighters.py).

The Universal Base Characters have no face rig, so we sculpt the shapes
procedurally from landmarks found on each head (eyeballs, the lip line):

    Blink    - upper lids close over the eyes (lower lids rise a little)
    JawOpen  - the jaw drops, hinged near the ears
    Angry    - brows down and in, squint, lips pressed, nostrils flared
    Pain     - brows knotted up, eyes squeezed, cheeks up, teeth bared
    Grin     - mouth corners up and back, cheeks raised, slight squint

Every head-attached mesh (body, eyebrows, beard, the new mouth interior and
teeth) gets the same keys so they move together.
"""
import bpy, bmesh, math
from mathutils import Vector, Matrix

KEYS = ["Blink", "JawOpen", "Angry", "Pain", "Grin"]


def smooth(e0, e1, x):
    if e0 == e1:
        return 1.0 if x >= e1 else 0.0
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


class Face:
    def __init__(self, body, eyes_obj):
        mw = body.matrix_world
        # eyeballs: one sphere per side
        self.eyes = []
        ev = [eyes_obj.matrix_world @ v.co for v in eyes_obj.data.vertices]
        for side in (-1, 1):
            pts = [p for p in ev if p.x * side > 0]
            c = sum(pts, Vector()) / len(pts)
            r = sum((p - c).length for p in pts) / len(pts)
            self.eyes.append((c, r))
        # lip line: the two small boundary loops at the front of the face
        bm = bmesh.new()
        bm.from_mesh(body.data)
        bm.verts.ensure_lookup_table()
        ec = self.eyes[0][0]
        cand = []
        for e in bm.edges:
            if not e.is_boundary:
                continue
            for v in e.verts:
                p = mw @ v.co
                if abs(p.x) < 0.04 and p.z < ec.z - 0.03 and p.z > ec.z - 0.12 and p.y < ec.y + 0.0:
                    cand.append((v.index, p))
        self.mz = sum(p.z for _, p in cand) / len(cand)
        self.my = min(p.y for _, p in cand)
        self.mw = max(abs(p.x) for _, p in cand)
        # which lip-edge verts belong to the lower lip (their faces lie below)
        self.lower_ids = set()
        seeds = {}
        for i, p in cand:
            v = bm.verts[i]
            fz = [(mw @ f.calc_center_median()).z for f in v.link_faces]
            seeds[i] = bool(fz and sum(fz) / len(fz) < p.z)
        # every vertex of the lips / mouth corner region takes the side of
        # the nearest lip edge (by walking the mesh), so the inner lip
        # surfaces follow the right lip
        mz, my, mwid = None, None, None
        zs = [p.z for _, p in cand]
        mz = sum(zs) / len(zs)
        mwid = max(abs(p.x) for _, p in cand)
        import heapq
        dist = {}
        side = {}
        heap = []
        for i, lo in seeds.items():
            dist[i] = 0.0
            side[i] = lo
            heapq.heappush(heap, (0.0, i))
        while heap:
            d, i = heapq.heappop(heap)
            if d > dist.get(i, 1e9):
                continue
            v = bm.verts[i]
            for e in v.link_edges:
                o = e.other_vert(v)
                po = mw @ o.co
                if abs(po.x) > mwid + 0.02 or abs(po.z - mz) > 0.02:
                    continue
                nd = d + e.calc_length()
                if nd < dist.get(o.index, 1e9) and nd < 0.02:
                    dist[o.index] = nd
                    side[o.index] = side[i]
                    heapq.heappush(heap, (nd, o.index))
        self.lip_side = side  # index -> True for the lower lip
        self.lower_ids = {i for i, lo in side.items() if lo}
        bm.free()
        self.no_lids = False
        self.eye_z = ec.z
        self.eye_y = ec.y
        # jaw hinge: behind the cheek, a little above the lip line
        self.hinge = Vector((0.0, ec.y + 0.075, self.mz + 0.03))
        print("FACE eyes", [tuple(round(x, 3) for x in c) for c, _ in self.eyes], "r", round(self.eyes[0][1], 4),
              "mouth z", round(self.mz, 4), "y", round(self.my, 4), "half width", round(self.mw, 4))

    # ---------------------------------------------------------------- pieces
    def jaw(self, p, amt, lower=None):
        """Rotate the chin / lower lip about the hinge."""
        if lower is None:
            below = smooth(self.mz + 0.0015, self.mz - 0.0015, p.z)
        else:
            below = 1.0 if lower else 0.0
        lat = 1.0 - smooth(self.mw + 0.02, 0.085, abs(p.x))
        neck = smooth(self.mz - 0.11, self.mz - 0.07, p.z)
        front = smooth(self.hinge.y + 0.01, self.hinge.y - 0.03, p.y)
        w = below * lat * neck * front
        if w <= 0:
            return Vector()
        ang = math.radians(15.0) * amt * w
        rel = p - self.hinge
        rot = Matrix.Rotation(ang, 3, "X")  # front (-y) of the chin goes down
        return (rot @ rel + self.hinge) - p

    def lids(self, p, close, lower_up=0.0):
        d = Vector()
        if self.no_lids:
            return d
        for c, r in self.eyes:
            dx = p.x - c.x
            if abs(dx) > r * 1.6 or p.y > c.y + r * 0.2:
                continue
            lat = 1.0 - smooth(r * 0.9, r * 1.6, abs(dx))
            lat *= 1.0 - smooth(r * 1.35, r * 1.75, (p - c).length)
            if lat <= 0:
                continue
            h = p.z - c.z
            if 0.0 <= h < r * 2.0:
                w = 1.0 - smooth(r * 0.7, r * 1.4, h)
                d.z -= close * r * 1.25 * w * lat
                d.y -= close * r * 0.12 * w * lat
            elif -r * 1.6 < h < 0.0:
                w = 1.0 - smooth(r * 0.6, r * 1.6, -h)
                d.z += lower_up * r * 0.35 * w * lat
            # keep the lid on top of the eyeball
            if d.length > 0:
                q = p + d
                v = q - c
                if v.length < r + 0.0012 and v.y < 0:
                    d = (c + v.normalized() * (r + 0.0012)) - p
        return d

    def region(self, p, cx, cz, rx, rz, front=0.0):
        """Soft ellipse weight on the front of the face."""
        if p.y > self.eye_y + 0.03 + front:
            return 0.0
        k = ((p.x - cx) / rx) ** 2 + ((p.z - cz) / rz) ** 2
        return 1.0 - smooth(0.35, 1.0, k)

    def brows(self, p, inner_up, inner_in, outer_up=0.0):
        d = Vector()
        bz = self.eye_z + 0.022
        for side in (-1, 1):
            w = self.region(p, side * 0.035, bz, 0.065, 0.04)
            if w <= 0:
                continue
            inner = 1.0 - smooth(0.0, 0.05, abs(p.x))
            d.z += w * (inner_up * inner + outer_up * (1 - inner))
            d.x -= side * w * inner_in * inner
        return d

    def corners(self, p, out, up, back):
        d = Vector()
        for side in (-1, 1):
            w = self.region(p, side * self.mw, self.mz, 0.028, 0.022)
            if w <= 0:
                continue
            d += Vector((side * out, back, up)) * w
        return d

    def cheeks(self, p, up):
        d = Vector()
        for side in (-1, 1):
            w = self.region(p, side * 0.04, (self.mz + self.eye_z) * 0.5, 0.03, 0.025)
            d.z += up * w
        return d

    def lips(self, p, upper_up, lower_down, lower=None):
        w = self.region(p, 0.0, self.mz, self.mw + 0.012, 0.012)
        if w <= 0:
            return Vector()
        if lower is None:
            lo = p.z < self.mz
        else:
            lo = lower
        return Vector((0, 0, -lower_down * w if lo else upper_up * w))

    def nose(self, p, flare, wrinkle):
        d = Vector()
        nz = self.mz + 0.025
        w = self.region(p, 0.0, nz, 0.025, 0.014)
        if w > 0:
            d.x += math.copysign(flare * w * min(1.0, abs(p.x) / 0.015), p.x)
            d.z += wrinkle * w
        return d

    # --------------------------------------------------------------- keys
    def offset(self, key, p, lower=None):
        if key == "Blink":
            return self.lids(p, 1.0, 0.25)
        if key == "JawOpen":
            return self.jaw(p, 1.0, lower)
        if key == "Angry":
            return (self.brows(p, -0.0055, 0.003, 0.0015) + self.lids(p, 0.22, 0.6)
                    + self.lips(p, -0.0008, -0.0008, lower) + self.nose(p, 0.0015, 0.001)
                    + self.corners(p, -0.001, -0.0015, 0.0))
        if key == "Pain":
            return (self.brows(p, 0.0035, 0.0035, -0.002) + self.lids(p, 0.75, 1.0)
                    + self.cheeks(p, 0.003) + self.corners(p, 0.006, -0.001, 0.002)
                    + self.lips(p, 0.0025, 0.0, lower) + self.jaw(p, 0.35, lower) + self.nose(p, 0.001, 0.0015))
        if key == "Grin":
            return (self.corners(p, 0.006, 0.0055, 0.004) + self.cheeks(p, 0.003) + self.lids(p, 0.15, 0.9)
                    + self.jaw(p, 0.18, lower) + self.lips(p, 0.0012, 0.0, lower))
        return Vector()


def mouth_parts(face, arm, mat_dark, mat_teeth):
    """A dark mouth cavity and two rows of teeth behind the lips."""
    objs = []
    # cavity: a squashed sphere behind the lips
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=1.0)
    cav = bpy.context.object
    cav.name = "MouthCavity"
    cav.scale = (face.mw * 1.1, 0.03, 0.016)
    cav.location = (0, face.my + 0.047, face.mz - 0.002)
    cav.data.materials.append(mat_dark)
    objs.append(cav)
    for upper in (True, False):
        verts, faces = [], []
        n = 12
        for i in range(n + 1):
            u = -1 + 2 * i / n
            x = u * face.mw * 0.82
            y = face.my + 0.007 + 0.022 * u * u
            z0 = face.mz + (0.0005 if upper else -0.0085)
            z1 = z0 + 0.008
            verts += [(x, y, z0), (x, y, z1), (x, y + 0.004, z0), (x, y + 0.004, z1)]
        for i in range(n):
            a = i * 4
            b = a + 4
            faces += [(a, b, b + 1, a + 1), (a + 2, a + 3, b + 3, b + 2), (a, a + 2, b + 2, b), (a + 1, b + 1, b + 3, a + 3)]
        me = bpy.data.meshes.new("Teeth")
        me.from_pydata(verts, [], faces)
        o = bpy.data.objects.new("TeethUpper" if upper else "TeethLower", me)
        bpy.context.scene.collection.objects.link(o)
        me.materials.append(mat_teeth)
        o["lower"] = not upper
        objs.append(o)
    for o in objs:
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        bpy.ops.object.shade_smooth()
        g = o.vertex_groups.new(name="Head")
        g.add(list(range(len(o.data.vertices))), 1.0, "REPLACE")
        mod = o.modifiers.new("Armature", "ARMATURE")
        mod.object = arm
        o.parent = arm
        o.select_set(False)
    return objs


def add_keys(face, obj, only_head=True):
    """Add every expression key to one mesh (no-op where nothing moves)."""
    mw = obj.matrix_world
    inv = mw.inverted().to_3x3()
    head_g = obj.vertex_groups.get("Head")
    gi = head_g.index if head_g else -1
    is_lower_teeth = obj.get("lower", None)
    body_lower = face.lower_ids if obj.get("is_body", False) else set()
    if obj.data.shape_keys is None:
        obj.shape_key_add(name="Basis", from_mix=False)
    basis = obj.data.shape_keys.key_blocks["Basis"]
    # eyebrow strands ride on the brow, never on the eyelid
    brow_verts = set()
    for poly in obj.data.polygons:
        m = obj.data.materials[poly.material_index] if obj.data.materials else None
        if m and ("Hair" in m.name or "Eyebrow" in m.name):
            brow_verts.update(poly.vertices)
    all_brow = obj.name.startswith("Eyebrow")
    for key in KEYS:
        sk = obj.shape_key_add(name=key, from_mix=False)
        for v in obj.data.vertices:
            face.no_lids = all_brow or v.index in brow_verts
            if only_head and gi >= 0:
                w = 0.0
                for g in v.groups:
                    if g.group == gi:
                        w = g.weight
                # the chin and jaw are weighted partly to the neck
                if w < 0.05 and (mw @ v.co).z < face.mz - 0.12:
                    continue
            p = mw @ basis.data[v.index].co
            lower = None
            if is_lower_teeth is not None:
                lower = bool(is_lower_teeth)
                if obj.name.startswith("MouthCavity"):
                    lower = None
            elif obj.get("is_body", False) and v.index in face.lip_side:
                lower = face.lip_side[v.index]
            d = face.offset(key, p, lower)
            face.no_lids = False
            if d.length_squared > 0:
                sk.data[v.index].co = basis.data[v.index].co + inv @ d
