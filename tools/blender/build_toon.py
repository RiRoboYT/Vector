# Builds the VectorSports "toon" player: an original big-head stylised
# character rigged to the Universal Animation Library skeleton (CC0, Quaternius)
# so its animations play on it.
#   blender -b -P build_toon.py -- <UAL1_Standard.glb> <out.glb>
# The skeleton is shortened (legs, body, arms) with every bone keeping its
# direction and roll, so animation rotations still fit; the game drops the
# per-bone position tracks except the pelvis (scaled).
# Materials: Skin, Shirt, Shorts, Socks, Shoes, Head (painted face via shader
# in the game), Hair_<style> (one mesh per hairstyle, toggled in the game).
import bpy, bmesh, math, sys
from mathutils import Vector, Matrix

src, out = sys.argv[-2], sys.argv[-1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
arm = next(o for o in bpy.context.scene.objects if o.type == 'ARMATURE')
for o in list(bpy.context.scene.objects):
    if o.type == 'MESH':
        bpy.data.objects.remove(o, do_unlink=True)
for a in list(bpy.data.actions):
    bpy.data.actions.remove(a)
arm.animation_data_clear()

LEG = 0.5
BODY = 0.6
ARM = 0.58
HAND = 0.8
FOOT = 0.8


def scale_for(name):
    if name.startswith(("thigh", "calf")):
        return LEG
    if name.startswith(("foot", "ball")):
        return FOOT
    if name.startswith(("pelvis", "spine", "neck")):
        return BODY
    if name.startswith("clavicle"):
        return 0.78
    if name.startswith(("upperarm", "lowerarm")):
        return ARM
    if name == "Head":
        return 1.0
    return HAND  # hands and fingers


bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode='EDIT')
eb = arm.data.edit_bones
old = {b.name: (b.head.copy(), b.tail.copy(), b.roll) for b in eb}
done = {}


def place(b):
    if b.name in done:
        return
    h, t, roll = old[b.name]
    s = scale_for(b.name)
    if b.parent is None:
        nh = h.copy()
    else:
        place(b.parent)
        ph, _pt, _ = old[b.parent.name]
        nph, npt = done[b.parent.name]
        if b.use_connect:
            nh = npt.copy()
        else:
            off_s = s if b.name.startswith(("thigh", "clavicle", "neck", "Head")) or b.parent.name.startswith(("hand", "index", "middle", "ring", "pinky", "thumb")) else scale_for(b.parent.name)
            if b.name == "pelvis":
                off_s = LEG  # the hips come down with the shorter legs
            if b.name.startswith("thigh"):
                off_s = 0.85
            if b.name.startswith("clavicle"):
                off_s = BODY
            nh = nph + (h - ph) * off_s
    nt = nh + (t - h) * s
    done[b.name] = (nh, nt)


for b in eb:
    place(b)
for b in eb:
    nh, nt = done[b.name]
    b.head = nh
    b.tail = nt
    b.roll = old[b.name][2]
bpy.ops.object.mode_set(mode='OBJECT')


def bone_head(n):
    return arm.matrix_world @ arm.data.bones[n].head_local


def bone_tail(n):
    return arm.matrix_world @ arm.data.bones[n].tail_local


for n in ["pelvis", "spine_03", "neck_01", "Head", "upperarm_l", "hand_l", "thigh_l", "calf_l", "foot_l", "ball_l"]:
    print("NEW", n, tuple(round(v, 3) for v in bone_head(n)), tuple(round(v, 3) for v in bone_tail(n)))

# --------------------------------------------------------------- body
# metaballs along the bones fuse into one smooth, soft body
mb = bpy.data.metaballs.new("BodyMB")
mb.resolution = 0.012
mb.render_resolution = 0.012
mb.threshold = 0.6
mbo = bpy.data.objects.new("BodyMB", mb)
bpy.context.collection.objects.link(mbo)


def ball(p, r, stiff=2.0):
    e = mb.elements.new()
    e.type = 'BALL'
    e.co = p
    e.radius = r
    e.stiffness = stiff


def capsule(a, b, r, stiff=2.0):
    a, b = Vector(a), Vector(b)
    e = mb.elements.new()
    e.type = 'CAPSULE'
    e.co = (a + b) / 2
    d = b - a
    e.size_x = d.length / 2
    e.radius = r
    e.stiffness = stiff
    e.rotation = d.to_track_quat('X', 'Z')


pel = bone_head("pelvis")
sp3 = bone_tail("spine_03")
# torso: a soft bean, a little wider at the chest
# simple tapered torso: broad shoulders, narrower waist, rounded hips
ball(pel + Vector((0, 0.0, 0.05)), 0.142)
ball(pel + Vector((0, 0.0, 0.15)), 0.15)
capsule(sp3 + Vector((-0.1, 0.01, -0.06)), sp3 + Vector((0.1, 0.01, -0.06)), 0.14)
ball(sp3 + Vector((0, 0.01, -0.13)), 0.16)
capsule(bone_head("neck_01"), bone_head("Head") + Vector((0, 0, 0.02)), 0.06)
for s in ("l", "r"):
    sh = bone_head("upperarm_" + s)
    capsule(sh, bone_tail("upperarm_" + s), 0.058)
    capsule(bone_head("lowerarm_" + s), bone_tail("lowerarm_" + s), 0.054)
    # mitten hand with a thumb
    hc = bone_head("hand_" + s) + (bone_tail("hand_" + s) - bone_head("hand_" + s)).normalized() * 0.055
    ball(hc, 0.085, 3.0) # round ball hand
    capsule(bone_head("thigh_" + s), bone_tail("thigh_" + s), 0.07)
    capsule(bone_head("calf_" + s), bone_tail("calf_" + s) + Vector((0, 0, 0.02)), 0.064)
    # trainers: rounded and a bit chunky
    ft = bone_head("foot_" + s)
    capsule(ft + Vector((0, 0.035, -0.03)), bone_tail("ball_" + s) + Vector((0, 0.025, 0.0)), 0.068)

bpy.context.view_layer.objects.active = mbo
mbo.select_set(True)
bpy.ops.object.convert(target='MESH')
body = bpy.context.view_layer.objects.active
body.name = "Body"
bpy.ops.object.shade_smooth()
dec = body.modifiers.new("dec", 'DECIMATE')
dec.ratio = 0.35
bpy.ops.object.modifier_apply(modifier="dec")
bpy.ops.object.shade_smooth()

# --------------------------------------------------------------- head
head_c = bone_head("Head") + Vector((0, -0.005, 0.17))
HEAD_R = 0.21
EGG = (0.86, 0.9, 1.12) # egg-shaped head, taller than wide
bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=28, radius=HEAD_R, location=head_c)
head = bpy.context.active_object
head.name = "Head"
head.scale = EGG
bpy.ops.object.transform_apply(scale=True)
# nose and ears
# just a soft bump for the nose (the shape is drawn on the face)
bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=0.02, location=head_c + Vector((0, -HEAD_R * EGG[1] + 0.012, -0.03)))
nose = bpy.context.active_object
nose.scale = (1.1, 0.5, 0.9)
ears = []
for s in (-1, 1):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=0.042, location=head_c + Vector((s * HEAD_R * EGG[0] * 0.98, 0.0, -0.01)))
    e = bpy.context.active_object
    e.scale = (0.45, 0.8, 1.0)
    ears.append(e)
for o in [nose] + ears:
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(scale=True)
    bpy.ops.object.shade_smooth()
bpy.ops.object.select_all(action='DESELECT')
head.select_set(True)
bpy.context.view_layer.objects.active = head
bpy.ops.object.shade_smooth()
# face UVs: u = around the head (0.5 = front), v = up/down
me = head.data
uvl = me.uv_layers.active or me.uv_layers.new()
for poly in me.polygons:
    for li in poly.loop_indices:
        v = me.vertices[me.loops[li].vertex_index].co - (head_c - head.location) if False else (head.matrix_world @ me.vertices[me.loops[li].vertex_index].co) - head_c
        u = 0.5 + math.atan2(v.x, -v.y) / (2 * math.pi)
        vv = 0.5 - math.asin(max(-1.0, min(1.0, v.z / (HEAD_R * EGG[2])))) / math.pi
        uvl.data[li].uv = (u, vv)

# --------------------------------------------------------------- hair
hair_objs = []


def hair_mat(name):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    return m


def finish_hair(o, style):
    o.name = "Hair_" + style
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.ops.object.shade_smooth()
    o.data.materials.clear()
    o.data.materials.append(hair_mat("Hair"))
    hair_objs.append(o)


def cap(z_cut, grow=1.07, front_cut=0.25):
    """A hair cap: a slightly bigger sphere with the face area cut away."""
    bpy.ops.mesh.primitive_uv_sphere_add(segments=40, ring_count=24, radius=HEAD_R * grow, location=head_c)
    o = bpy.context.active_object
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.scale(bm, vec=Vector(EGG), verts=bm.verts)
    z_cut *= EGG[2]
    # front: cut at the forehead line; back: hair comes down to the nape
    back_cut = min(z_cut, -HEAD_R * EGG[2] * 0.62)
    def cut_z(v):
        t = max(0.0, min(1.0, (v.co.y + HEAD_R * 0.3) / (HEAD_R * 0.9)))  # 0 front .. 1 back
        return z_cut + (back_cut - z_cut) * t
    kill = [v for v in bm.verts if v.co.z < cut_z(v) or (v.co.y < -HEAD_R * EGG[1] * 0.55 and v.co.z < HEAD_R * EGG[2] * front_cut)]
    bmesh.ops.delete(bm, geom=kill, context='VERTS')
    bm.to_mesh(o.data)
    bm.free()
    sol = o.modifiers.new("s", 'SOLIDIFY')
    sol.thickness = 0.012
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier="s")
    return o


# 1 short: neat cap with a side fringe
o = cap(-HEAD_R * 0.15, 1.06, 0.38)
finish_hair(o, "short")
# 2 spiky: cap + cones
o = cap(-HEAD_R * 0.05, 1.05, 0.45)
parts = [o]
for i in range(9):
    a = -1.2 + i * 0.3
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=0.045, depth=0.1, location=head_c + Vector((math.sin(a) * 0.1, 0.02 + math.cos(a) * 0.03, HEAD_R * 0.98)))
    c = bpy.context.active_object
    c.rotation_euler = (0.5 - abs(a) * 0.1, math.sin(a) * 0.6, 0)
    parts.append(c)
bpy.ops.object.select_all(action='DESELECT')
for p in parts:
    p.select_set(True)
bpy.context.view_layer.objects.active = o
bpy.ops.object.join()
finish_hair(o, "spiky")
# 3 ponytail
o = cap(-HEAD_R * 0.2, 1.06, 0.4)
bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=0.05, location=head_c + Vector((0, HEAD_R * 1.02, 0.05)))
t1 = bpy.context.active_object
bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, radius=0.06, location=head_c + Vector((0, HEAD_R * 1.15, -0.1)))
t2 = bpy.context.active_object
t2.scale = (0.8, 0.8, 1.9)
bpy.ops.object.select_all(action='DESELECT')
for p in (o, t1, t2):
    p.select_set(True)
bpy.context.view_layer.objects.active = o
bpy.ops.object.join()
finish_hair(o, "ponytail")
# 4 bob: longer at the sides and back
o = cap(-HEAD_R * 0.62, 1.09, 0.42)
finish_hair(o, "bob")
# 5 buns
o = cap(-HEAD_R * 0.15, 1.06, 0.4)
bun = [o]
for s in (-1, 1):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=0.065, location=head_c + Vector((s * 0.11, 0.03, HEAD_R * 0.9)))
    bun.append(bpy.context.active_object)
bpy.ops.object.select_all(action='DESELECT')
for p in bun:
    p.select_set(True)
bpy.context.view_layer.objects.active = o
bpy.ops.object.join()
finish_hair(o, "buns")
# 6 curly: bumpy cap of little spheres
o = cap(-HEAD_R * 0.1, 1.05, 0.45)
curls = [o]
for i in range(22):
    a = i * 2.39996
    z = 1.0 - (i + 0.5) / 22 * 1.1
    r = math.sqrt(max(0.0, 1 - z * z))
    p = Vector((math.cos(a) * r, math.sin(a) * r, z))
    if p.y < -0.5 and p.z < 0.45:
        continue
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.055, location=head_c + p * HEAD_R * 1.05)
    curls.append(bpy.context.active_object)
bpy.ops.object.select_all(action='DESELECT')
for p in curls:
    p.select_set(True)
bpy.context.view_layer.objects.active = o
bpy.ops.object.join()
finish_hair(o, "curly")

# --------------------------------------------------------------- materials
def mat(name, col):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*col, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.6
    return m


M = {n: mat(n, c) for n, c in [("Skin", (0.95, 0.72, 0.55)), ("Shirt", (0.15, 0.5, 0.9)), ("Shorts", (0.95, 0.95, 0.95)),
                                 ("Socks", (0.98, 0.98, 0.98)), ("Shoes", (0.95, 0.95, 0.97)), ("Head", (0.95, 0.72, 0.55))]}
hm = bpy.data.materials["Hair"]
hm.use_nodes = True
hm.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (0.2, 0.12, 0.07, 1)

# body regions by height and distance from the arm/leg bones
body.data.materials.clear()
M["Arms"] = mat("Arms", (0.95, 0.72, 0.55))
M["Legs"] = mat("Legs", (0.95, 0.72, 0.55))
for n in ("Skin", "Shirt", "Shorts", "Socks", "Shoes", "Arms", "Legs"):
    body.data.materials.append(M[n])
idx = {n: i for i, n in enumerate(["Skin", "Shirt", "Shorts", "Socks", "Shoes", "Arms", "Legs"])}


def seg_t(p, a, b):
    d = b - a
    return max(0.0, min(1.0, (p - a).dot(d) / d.length_squared))


def seg_dist(p, a, b):
    t = seg_t(p, a, b)
    return (p - (a + (b - a) * t)).length


hip_z = bone_head("thigh_l").z
knee_z = bone_tail("thigh_l").z
ankle_z = bone_head("foot_l").z
sleeve_x = bone_head("upperarm_l").x + (bone_tail("upperarm_l").x - bone_head("upperarm_l").x) * 0.6
cuts = [((0, 0, ankle_z + 0.04), (0, 0, 1)), ((0, 0, ankle_z + 0.11), (0, 0, 1)),
        ((0, 0, knee_z + (hip_z - knee_z) * 0.35), (0, 0, 1)), ((0, 0, hip_z + 0.09), (0, 0, 1)),
        ((sleeve_x, 0, 0), (1, 0, 0)), ((-sleeve_x, 0, 0), (1, 0, 0)),
        ((bone_head("hand_l").x - 0.01, 0, 0), (1, 0, 0)), ((-bone_head("hand_l").x + 0.01, 0, 0), (1, 0, 0))]
bm = bmesh.new()
bm.from_mesh(body.data)
for co, no in cuts:
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=Vector(co), plane_no=Vector(no))
bm.to_mesh(body.data)
bm.free()
for poly in body.data.polygons:
    c = body.matrix_world @ poly.center
    region = "Skin"
    near_arm = min(seg_dist(c, bone_head("upperarm_" + s), bone_tail("lowerarm_" + s)) for s in ("l", "r"))
    on_arm = abs(c.x) > bone_head("upperarm_l").x + 0.02
    if c.z < ankle_z + 0.04:
        region = "Shoes"
    elif c.z < ankle_z + 0.11:
        region = "Socks"
    elif c.z < knee_z + (hip_z - knee_z) * 0.35:
        region = "Legs"
    elif c.z < hip_z + 0.09:
        region = "Shorts"
    elif on_arm:
        hand_x = bone_head("hand_l").x
        region = "Shirt" if abs(c.x) < sleeve_x else ("Arms" if abs(c.x) < hand_x - 0.01 else "Skin")
    elif c.z < bone_head("neck_01").z + 0.01:
        region = "Shirt"
    poly.material_index = idx[region]

head.data.materials.clear()
head.data.materials.append(M["Head"])
for o in [nose] + ears:
    o.data.materials.clear()
    o.data.materials.append(M["Skin"])
# join nose and ears into a separate "Features" mesh (skin coloured)
bpy.ops.object.select_all(action='DESELECT')
for o in [nose] + ears:
    o.select_set(True)
bpy.context.view_layer.objects.active = nose
bpy.ops.object.join()
nose.name = "Features"

# --------------------------------------------------------------- skinning
def parent_auto(o):
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type='ARMATURE_AUTO')


def parent_bone_only(o, bone):
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type='ARMATURE_NAME')
    for vg in list(o.vertex_groups):
        if vg.name != bone:
            o.vertex_groups.remove(vg)
    vg = o.vertex_groups.get(bone) or o.vertex_groups.new(name=bone)
    vg.add([v.index for v in o.data.vertices], 1.0, 'REPLACE')


parent_auto(body)
# hands and fingers: keep the mitten rigid on the hand bone
for vg in body.vertex_groups:
    pass
for o in [head, nose] + hair_objs:
    parent_bone_only(o, "Head")
print("GROUPS body", len(body.vertex_groups), "verts", len(body.data.vertices), "faces", len(body.data.polygons))

bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_animations=False, export_skins=True, export_apply=False, export_yup=True)
print("EXPORTED", out)
