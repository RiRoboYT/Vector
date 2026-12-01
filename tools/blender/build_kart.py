"""VectorSports go-kart (original model), built procedurally in Blender.

blender -b -P tools/blender/build_kart.py -- godot_project/assets/kart/kart.glb [preview.png]

Blender axes: +Y forward, +Z up, +X right (glTF export turns this into
Godot's -Z forward). Origin on the ground between the axles. Objects named
Wheel_FL / Wheel_FR / Wheel_RL / Wheel_RR and SteeringWheel have their origin
at their own centre so the game can spin / turn them. The material "Paint" is
recoloured per player in the game; "Accent" is a second colour.
"""
import bpy, bmesh, math, sys, os
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else "/tmp/kart.glb"
PREVIEW = argv[1] if len(argv) > 1 else ""

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


# ------------------------------------------------------------- materials

def mat(name, color, metal=0.0, rough=0.5, coat=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if "Coat Weight" in b.inputs:
        b.inputs["Coat Weight"].default_value = coat
    return m


M = {
    "Paint": mat("Paint", (0.9, 0.9, 0.9), 0.35, 0.22, 1.0),
    "Accent": mat("Accent", (0.95, 0.95, 0.95), 0.2, 0.3, 0.5),
    "Plastic": mat("Plastic", (0.03, 0.03, 0.035), 0.0, 0.45),
    "Frame": mat("Frame", (0.12, 0.13, 0.15), 0.85, 0.3),
    "Chrome": mat("Chrome", (0.85, 0.86, 0.88), 1.0, 0.12),
    "Alu": mat("Alu", (0.62, 0.63, 0.65), 1.0, 0.35),
    "Rubber": mat("Rubber", (0.025, 0.025, 0.028), 0.0, 0.88),
    "Rim": mat("Rim", (0.16, 0.17, 0.19), 1.0, 0.28),
    "Seat": mat("Seat", (0.035, 0.035, 0.04), 0.0, 0.62),
    "Number": mat("Number", (0.97, 0.97, 0.95), 0.0, 0.4),
    "Exhaust": mat("Exhaust", (0.3, 0.22, 0.16), 0.9, 0.45),
}


def assign(o, m):
    o.data.materials.clear()
    o.data.materials.append(M[m])


def smooth(o, angle=40):
    for p in o.data.polygons:
        p.use_smooth = True
    if hasattr(o.data, "set_sharp_from_angle"):
        o.data.set_sharp_from_angle(angle=math.radians(angle))


def apply_mods(o):
    bpy.context.view_layer.objects.active = o
    for mod in list(o.modifiers):
        bpy.ops.object.modifier_apply(modifier=mod.name)


def rounded_box(name, loc, size, m, bevel=0.03, subsurf=2, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    bv = o.modifiers.new("b", "BEVEL")
    bv.width = bevel
    bv.segments = 3
    if subsurf:
        ss = o.modifiers.new("s", "SUBSURF")
        ss.levels = subsurf
    apply_mods(o)
    smooth(o, 60)
    assign(o, m)
    return o


def tube(name, pts, r, m, closed=False):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    sp = cu.splines.new("POLY")
    sp.points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        sp.points[i].co = (*p, 1)
    sp.use_cyclic_u = closed
    cu.bevel_depth = r
    cu.bevel_resolution = 3
    cu.use_fill_caps = True
    o = bpy.data.objects.new(name, cu)
    scene.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.convert(target="MESH")
    o = bpy.context.active_object
    smooth(o, 70)
    assign(o, m)
    return o


def cyl(name, loc, r, depth, m, rot=(0, 0, 0), verts=24):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    smooth(o, 35)
    assign(o, m)
    return o


parts = []

# ------------------------------------------------------------- chassis
FR_Y, RR_Y = 0.56, -0.5  # axles
FT, RT = 0.6, 0.64  # half track
parts.append(tube("FrameL", [(-0.27, -0.62, 0.08), (-0.28, 0.2, 0.08), (-0.2, 0.62, 0.09), (-0.12, 0.8, 0.12)], 0.016, "Frame"))
parts.append(tube("FrameR", [(0.27, -0.62, 0.08), (0.28, 0.2, 0.08), (0.2, 0.62, 0.09), (0.12, 0.8, 0.12)], 0.016, "Frame"))
for y in (-0.45, -0.1, 0.35):
    parts.append(tube("Cross%d" % int(y * 100), [(-0.28, y, 0.08), (0.28, y, 0.08)], 0.014, "Frame"))
parts.append(tube("FrontBar", [(-0.12, 0.8, 0.12), (0.12, 0.8, 0.12)], 0.016, "Frame"))
# front stub axles + kingpins
for s in (-1, 1):
    parts.append(tube("Stub%d" % s, [(0.2 * s, FR_Y, 0.11), (FT * s - 0.06 * s, FR_Y, 0.13)], 0.013, "Frame"))
    parts.append(cyl("King%d" % s, (FT * s - 0.08 * s, FR_Y, 0.13), 0.02, 0.09, "Alu"))
    # side nerf bars
    parts.append(tube("Nerf%d" % s, [(0.27 * s, -0.33, 0.09), (0.52 * s, -0.3, 0.1), (0.55 * s, 0.32, 0.1), (0.27 * s, 0.38, 0.09)], 0.013, "Frame"))
# rear axle
parts.append(cyl("RearAxle", (0, RR_Y, 0.14), 0.022, RT * 2 - 0.1, "Chrome", rot=(0, math.pi / 2, 0)))
# floor tray
parts.append(rounded_box("Floor", (0, 0.32, 0.06), (0.4, 0.62, 0.012), "Plastic", bevel=0.005, subsurf=0))

# ------------------------------------------------------------- bodywork
nose = rounded_box("Nose", (0, 0.9, 0.12), (0.82, 0.3, 0.15), "Paint", bevel=0.06, subsurf=2)
parts.append(nose)
parts.append(rounded_box("NoseLip", (0, 1.02, 0.07), (0.86, 0.08, 0.05), "Plastic", bevel=0.02, subsurf=1))
parts.append(rounded_box("NumberPanel", (0, 0.95, 0.24), (0.34, 0.04, 0.12), "Number", bevel=0.015, subsurf=1, rot=(math.radians(-55), 0, 0)))
parts.append(rounded_box("Cowl", (0, 0.58, 0.2), (0.4, 0.42, 0.035), "Paint", bevel=0.03, subsurf=2, rot=(math.radians(18), 0, 0)))
for s in (-1, 1):
    pod = rounded_box("Pod%d" % s, (0.47 * s, 0.03, 0.14), (0.17, 0.66, 0.15), "Paint", bevel=0.05, subsurf=2)
    parts.append(pod)
    parts.append(rounded_box("PodStripe%d" % s, (0.47 * s + 0.002 * s, 0.03, 0.2), (0.172, 0.5, 0.025), "Accent", bevel=0.008, subsurf=1))
parts.append(rounded_box("RearBumper", (0, -0.8, 0.15), (1.2, 0.12, 0.14), "Plastic", bevel=0.05, subsurf=2))
parts.append(tube("BumperBar", [(-0.55, -0.74, 0.15), (-0.3, -0.66, 0.12), (0.3, -0.66, 0.12), (0.55, -0.74, 0.15)], 0.014, "Frame"))

# ------------------------------------------------------------- seat
parts.append(rounded_box("SeatPan", (0, -0.14, 0.13), (0.36, 0.36, 0.06), "Seat", bevel=0.04, subsurf=2))
parts.append(rounded_box("SeatBack", (0, -0.33, 0.36), (0.38, 0.07, 0.42), "Seat", bevel=0.04, subsurf=2, rot=(math.radians(-22), 0, 0)))
for s in (-1, 1):
    parts.append(rounded_box("Bolster%d" % s, (0.19 * s, -0.22, 0.24), (0.06, 0.3, 0.24), "Seat", bevel=0.03, subsurf=2, rot=(math.radians(-15), 0, 0)))
    parts.append(tube("SeatStay%d" % s, [(0.15 * s, -0.42, 0.3), (0.2 * s, -0.55, 0.12)], 0.01, "Frame"))

# ------------------------------------------------------------- steering
parts.append(tube("Column", [(0, 0.62, 0.12), (0, 0.42, 0.28), (0, 0.24, 0.42)], 0.015, "Chrome"))
for s in (-1, 1):
    parts.append(tube("TieRod%d" % s, [(0.02 * s, 0.6, 0.11), (FT * s - 0.1 * s, FR_Y + 0.05, 0.12)], 0.008, "Chrome"))


def join_at(name, objs, loc, rot=(0, 0, 0)):
    """Join objs (built around the origin) into one mesh, then place it."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()
    o = bpy.context.active_object
    o.name = name
    bpy.context.scene.cursor.location = (0, 0, 0)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    o.rotation_euler = rot
    o.location = loc
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    return o


# steering wheel: built flat (facing +Z) at the origin, then tilted towards the driver
sw_parts = []
bpy.ops.mesh.primitive_torus_add(major_radius=0.13, minor_radius=0.017, major_segments=40, minor_segments=10)
t_ = bpy.context.active_object
smooth(t_)
assign(t_, "Seat")
sw_parts.append(t_)
sw_parts.append(cyl("SteeringHub", (0, 0, 0), 0.035, 0.03, "Alu"))
for k in range(3):
    a_ = math.radians(90 + k * 120)
    sp = rounded_box("SWSpoke%d" % k, (math.cos(a_) * 0.065, math.sin(a_) * 0.065, 0), (0.11, 0.025, 0.008), "Alu", bevel=0.004, subsurf=0, rot=(0, 0, a_))
    sw_parts.append(sp)
sw = join_at("SteeringWheel", sw_parts, (0, 0.22, 0.44), (math.radians(-58) + math.pi / 2 - math.pi / 2 + math.radians(32), 0, 0))

# ------------------------------------------------------------- engine
eng = rounded_box("Engine", (0.33, -0.4, 0.24), (0.2, 0.22, 0.2), "Alu", bevel=0.02, subsurf=1)
parts.append(eng)
for k in range(6):
    parts.append(rounded_box("Fin%d" % k, (0.33, -0.4, 0.33 + k * 0.022), (0.24, 0.24, 0.008), "Alu", bevel=0.003, subsurf=0))
parts.append(cyl("Head", (0.33, -0.4, 0.48), 0.05, 0.06, "Plastic"))
parts.append(tube("Exhaust", [(0.43, -0.36, 0.3), (0.5, -0.45, 0.38), (0.48, -0.62, 0.36)], 0.022, "Exhaust"))
parts.append(cyl("Muffler", (0.46, -0.72, 0.36), 0.05, 0.22, "Chrome", rot=(math.pi / 2, 0, 0)))
parts.append(cyl("Tip", (0.46, -0.85, 0.36), 0.022, 0.06, "Plastic", rot=(math.pi / 2, 0, 0)))
parts.append(rounded_box("ChainGuard", (0.2, -0.5, 0.17), (0.04, 0.22, 0.12), "Plastic", bevel=0.02, subsurf=1))
parts.append(cyl("Tank", (0, 0.4, 0.16), 0.07, 0.24, "Number", rot=(0, math.pi / 2, 0)))
for s in (-1, 1):
    parts.append(rounded_box("Pedal%d" % s, (0.08 * s, 0.7, 0.13), (0.06, 0.02, 0.09), "Alu", bevel=0.005, subsurf=0, rot=(math.radians(-25), 0, 0)))


# ------------------------------------------------------------- wheels
def wheel(name, x, y, r, w):
    """A wheel built around the origin (axle along X), then moved to (x, y, r)."""
    side = 1 if x > 0 else -1
    tyre = cyl(name + "_Tyre", (0, 0, 0), r, w, "Rubber", rot=(0, math.pi / 2, 0), verts=40)
    bv = tyre.modifiers.new("b", "BEVEL")
    bv.width = r * 0.28
    bv.segments = 5
    apply_mods(tyre)
    smooth(tyre, 50)
    kids = [tyre]
    kids.append(cyl(name + "_Rim", (side * 0.004, 0, 0), r * 0.66, w * 1.02, "Rim", rot=(0, math.pi / 2, 0), verts=32))
    kids.append(cyl(name + "_Lip", (side * (w * 0.5 + 0.002), 0, 0), r * 0.68, 0.012, "Chrome", rot=(0, math.pi / 2, 0), verts=32))
    kids.append(cyl(name + "_Face", (side * (w * 0.5 + 0.006), 0, 0), r * 0.6, 0.008, "Rim", rot=(0, math.pi / 2, 0), verts=32))
    for k in range(5):
        a = k * math.tau / 5
        kids.append(rounded_box(name + "_Spoke%d" % k, (side * (w * 0.5 + 0.012), math.cos(a) * r * 0.3, math.sin(a) * r * 0.3),
                                (0.014, r * 0.52, r * 0.14), "Alu", bevel=0.004, subsurf=0, rot=(a, 0, 0)))
    kids.append(cyl(name + "_Hub", (side * (w * 0.5 + 0.018), 0, 0), r * 0.14, 0.02, "Chrome", rot=(0, math.pi / 2, 0)))
    return join_at(name, kids, (x, y, r))


wheel("Wheel_FL", -FT, FR_Y, 0.135, 0.13)
wheel("Wheel_FR", FT, FR_Y, 0.135, 0.13)
wheel("Wheel_RL", -RT, RR_Y, 0.145, 0.2)
wheel("Wheel_RR", RT, RR_Y, 0.145, 0.2)

# join the static body into one mesh (fewer draw calls)
bpy.ops.object.select_all(action="DESELECT")
for o in parts:
    o.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
body = bpy.context.active_object
body.name = "Body"
bpy.ops.object.origin_set(type="ORIGIN_CURSOR")

tris = sum(len(o.data.polygons) for o in bpy.data.objects if o.type == "MESH")
print("KART faces:", tris)
os.makedirs(os.path.dirname(OUT) or ".", exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True)
print("EXPORTED", OUT)

if PREVIEW:
    for o in bpy.data.objects:
        if o.type == "MESH" and "Paint" in [m.name for m in o.data.materials]:
            pass
    M["Paint"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.9, 0.12, 0.1, 1)
    M["Accent"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.95, 0.85, 0.1, 1)
    bpy.ops.object.light_add(type="SUN", rotation=(math.radians(50), math.radians(10), math.radians(30)))
    bpy.context.active_object.data.energy = 3.5
    bpy.ops.object.light_add(type="AREA", location=(-2, -2, 2))
    bpy.context.active_object.data.energy = 300
    bpy.ops.object.camera_add(location=(2.3, 2.1, 1.25))
    cam = bpy.context.active_object
    direction = Vector((0, 0.05, 0.22)) - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = 50
    scene.camera = cam
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.6, 0.65, 0.75, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    scene.world = world
    scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 800
    scene.render.filepath = PREVIEW
    bpy.ops.render.render(write_still=True)
    print("PREVIEW", PREVIEW)
