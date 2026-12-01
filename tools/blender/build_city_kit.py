"""Pack the pieces of Quaternius' Downtown City MegaKit (CC0) that the kart
track uses into one compact GLB: three ready-made buildings plus facade
modules (2 m x 3 m) for procedural glass towers and brick blocks, roofs and
street props. Duplicate materials are merged and textures downscaled.

blender -b -P tools/blender/build_city_kit.py -- "<kit>/Exports/glTF (Godot)" godot_project/assets/city/city_kit.glb
"""
import bpy, sys, os, re

argv = sys.argv[sys.argv.index("--") + 1:]
src, out = argv[0], argv[1]
PIECES = [
    "Building_Large_2", "Building_Medium_2_001", "Building_Small_1",
    "Metal_FullWindow", "Metal_Plain_3", "Metal_FirstFloor_Window", "Metal_FirstFloor_Wall",
    "Metal_Column_Center", "Metal_Column_Bottom", "Metal_Column_Top", "Cornice_Metal_Center",
    "Brick_Plain_3", "Brick_Window_Square_Single", "Brick_RedWhite_DoubleWindow", "Brick_Window_CurvedDouble",
    "Brick_CornerColumn_Center", "Brick_CornerColumn_Bottom", "Brick_CornerColumn_Top", "Brick_TopTrim",
    "Cornice_Brick_Center", "Trim_FirstFloor_Window_001", "Trim_FirstFloor_Wall", "Trim_Window",
    "Roof_4x4", "Prop_ACUnit", "Prop_Bollard", "Prop_Planter_Single", "Sidewalk_Straight_3m",
]
MAX_TEX = 1024

bpy.ops.wm.read_factory_settings(use_empty=True)
for name in PIECES:
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(src, name + ".gltf"))
    new = [o for o in bpy.data.objects if o not in before]
    roots = [o for o in new if o.parent is None]
    root = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(root)
    for o in roots:
        o.parent = root

# merge duplicate materials (MI_RedBrick.001 -> MI_RedBrick)
base = {}
for m in bpy.data.materials:
    b = re.sub(r"\.\d{3}$", "", m.name)
    base.setdefault(b, m)
for o in bpy.data.objects:
    if o.type == "MESH":
        for slot in o.material_slots:
            if slot.material:
                b = re.sub(r"\.\d{3}$", "", slot.material.name)
                slot.material = base[b]
# merge duplicate images, downscale
img_base = {}
for im in bpy.data.images:
    b = re.sub(r"\.\d{3}$", "", im.name)
    img_base.setdefault(b, im)
for m in bpy.data.materials:
    if m.node_tree:
        for n in m.node_tree.nodes:
            if n.type == "TEX_IMAGE" and n.image:
                n.image = img_base[re.sub(r"\.\d{3}$", "", n.image.name)]
for im in set(img_base.values()):
    if im.size[0] > MAX_TEX:
        im.scale(MAX_TEX, MAX_TEX)
bpy.ops.outliner.orphans_purge(do_recursive=True)
os.makedirs(os.path.dirname(out), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_image_format="AUTO", export_apply=True)
print("EXPORTED", out, os.path.getsize(out) // 1024, "KB", len(PIECES), "pieces")
