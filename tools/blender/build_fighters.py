"""VectorSports fighters: four original fighters assembled from Quaternius'
Universal Base Characters + Modular Character Outfits (both CC0).

    blender -b -P tools/blender/build_fighters.py -- <ubc_dir> <outfits_dir> <out_dir>

For each fighter: a base body (male / female), recoloured skin and kit
textures (numpy), optional outfit pieces, hair, eyebrows, beard - all bound to
one armature (the Universal Animation Library skeleton) and exported as a GLB
without animations (the game plays the UAL animations on it).
"""
import bpy, sys, os, re
import numpy as np
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import face_shapes

argv = sys.argv[sys.argv.index("--") + 1:]
UBC, OUT_FITS, OUT = argv[0], argv[1], argv[2]
BODY = os.path.join(UBC, "Base Characters", "Godot - UE")
HAIR = os.path.join(UBC, "Hairstyles", "Rigged to Head Bone", "glTF (Godot -Unreal)")
OUTFIT = os.path.join(OUT_FITS, "Exports", "glTF (Godot-Unreal)", "Modular Parts")
TEX = 1024

FIGHTERS = {
    "ryo": {"body": "Male", "skin": (1.0, 0.97, 0.94), "kit": (0.08, 0.08, 0.09),
            "hair": ["Hair_SimpleParted", "Eyebrows_Regular"], "hair_col": (0.07, 0.05, 0.04),
            "outfit": ["Male_Peasant_Legs"], "cloth": (0.07, 0.07, 0.08)},
    "darius": {"body": "Male", "skin": (0.42, 0.29, 0.22), "kit": (0.75, 0.06, 0.07),
               "hair": ["Hair_Buzzed", "Hair_Beard", "Eyebrows_Regular"], "hair_col": (0.03, 0.025, 0.02),
               "outfit": [], "cloth": None},
    "mei": {"body": "Female", "skin": (1.02, 0.95, 0.9), "kit": (0.9, 0.9, 0.88),
            "hair": ["Hair_Buns", "Eyebrows_Female"], "hair_col": (0.05, 0.04, 0.035),
            "outfit": ["Female_Peasant_Body", "Female_Peasant_Legs"], "cloth": (0.93, 0.92, 0.88)},
    "nia": {"body": "Female", "skin": (0.5, 0.35, 0.27), "kit": (0.08, 0.35, 0.85),
            "hair": ["Hair_Long", "Eyebrows_Female"], "hair_col": (0.06, 0.035, 0.025),
            "outfit": ["Female_Peasant_Legs"], "cloth": (0.16, 0.32, 0.72)},
}


# ----------------------------------------------------------- textures

def load_np(path):
    img = bpy.data.images.load(path, check_existing=False)
    w, h = img.size
    a = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    bpy.data.images.remove(img)
    return a


def make_image(name, arr):
    h, w = arr.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=True)
    img.pixels = arr.ravel().tolist()
    img.file_format = "PNG"
    if w > TEX:
        img.scale(TEX, TEX)
    img.pack()
    return img


def skin_texture(sex, tone, kit):
    """Body texture: skin tinted to `tone` (multiplier of the base skin),
    the underwear recoloured to `kit` (keeps its shading)."""
    light = os.path.join(UBC, "Base Characters", "Textures",
                         "T_Superhero_Male_Ligh.png" if sex == "Male" else "T_Superhero_Female_Light_BaseColor.png")
    a = load_np(light)
    rgb = a[..., :3]
    mx = rgb.max(-1)
    mn = rgb.min(-1)
    sat = (mx - mn) / np.maximum(mx, 1e-4)
    under = (sat < 0.16) & (mx > 0.35)
    out = rgb * np.array(tone, dtype=np.float32)
    lum = rgb.mean(-1, keepdims=True)
    ref = np.median(lum[under]) if under.any() else 0.7
    kitc = np.array(kit, dtype=np.float32) * np.clip(lum / max(ref, 1e-3), 0.25, 1.4) ** 0.9
    out = np.where(under[..., None], kitc, out)
    a[..., :3] = np.clip(out, 0, 1)
    return a


def cloth_texture(col):
    """Outfit texture recoloured by brightness (keeps folds and seams)."""
    a = load_np(os.path.join(OUT_FITS, "Textures", "Peasant", "T_Peasant_BaseColor.png"))
    lum = a[..., :3] @ np.array([0.3, 0.55, 0.15], dtype=np.float32)
    hi = np.percentile(lum, 92)
    n = np.clip(lum / max(hi, 1e-3), 0, 1.15)
    shade = 0.45 + 0.55 * n ** 0.8
    a[..., :3] = np.clip(np.array(col, dtype=np.float32) * shade[..., None], 0, 1)
    return a


# ------------------------------------------------------------- assembly

def import_gltf(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def set_image(mat, img, socket="Base Color"):
    """Swap the material's base-colour texture (any image node that is not a
    normal / roughness / ORM map)."""
    if not mat or not mat.node_tree:
        return
    for n in mat.node_tree.nodes:
        if n.type == "TEX_IMAGE" and n.image:
            nm = n.image.name.lower()
            if any(k in nm for k in ("normal", "rough", "orm", "metal")):
                continue
            n.image = img


def tint(mat, col):
    if not mat or not mat.node_tree:
        return
    bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        return
    # multiply the base-colour texture by col (glTF baseColorFactor)
    nt = mat.node_tree
    inp = bsdf.inputs["Base Color"]
    if inp.links:
        src = inp.links[0].from_socket
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs[0].default_value = 1.0
        nt.links.new(src, mix.inputs[6])
        mix.inputs[7].default_value = (*col, 1)
        nt.links.new(mix.outputs[2], inp)
    else:
        inp.default_value = (*col, 1)


def principled(name, col, rough):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*col, 1)
    b.inputs["Roughness"].default_value = rough
    return m


def add_face(arm):
    """Mouth interior, teeth and the expression shape keys."""
    meshes = [o for o in bpy.data.objects if o.type == "MESH" and any(m.type == "ARMATURE" and m.object == arm for m in o.modifiers)]
    body = max((o for o in meshes if "Peasant" not in o.name and not o.name.startswith(("Hair", "Eye"))), key=lambda o: len(o.data.vertices))
    eyes = next(o for o in meshes if o.name.startswith("Eyes"))
    body["is_body"] = True
    face = face_shapes.Face(body, eyes)
    extra = face_shapes.mouth_parts(face, arm, principled("MI_Mouth", (0.09, 0.02, 0.025), 0.6),
                                    principled("MI_Teeth", (0.86, 0.82, 0.74), 0.35))
    for o in meshes + extra:
        if "Peasant" in o.name or o.name.startswith("Eyes"):
            continue
        face_shapes.add_keys(face, o)
    del body["is_body"]


def build(name, spec):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    body_objs = import_gltf(os.path.join(BODY, "Superhero_%s_FullBody.gltf" % spec["body"]))
    arm = next(o for o in body_objs if o.type == "ARMATURE")
    arm.name = "Armature"
    skin_img = make_image("T_%s_Skin" % name, skin_texture(spec["body"], spec["skin"], spec["kit"]))
    for o in body_objs:
        if o.type == "MESH":
            for m in o.data.materials:
                if m and m.name.startswith("MI_Superhero"):
                    set_image(m, skin_img)
                    m.name = "MI_%s_Skin" % name
                elif m and m.name.startswith("MI_Hair"):
                    tint(m, spec["hair_col"]) # the body's own eyebrows
    extra = []
    for part in spec["outfit"]:
        extra += import_gltf(os.path.join(OUTFIT, part + ".gltf"))
    for h in spec["hair"]:
        extra += import_gltf(os.path.join(HAIR, h + ".gltf"))
    cloth_img = make_image("T_%s_Cloth" % name, cloth_texture(spec["cloth"])) if spec["cloth"] else None
    # bind every extra skinned mesh to the body armature, drop the others
    for o in extra:
        if o.type != "MESH":
            continue
        # clothes sit a little off the (muscular) body so skin never pokes through
        if any(m and m.name.startswith("MI_Peasant") for m in o.data.materials):
            bpy.context.view_layer.objects.active = o
            d = o.modifiers.new("inflate", "DISPLACE")
            d.direction = "NORMAL"
            d.strength = 0.034
            d.mid_level = 0.0
            bpy.ops.object.modifier_move_to_index(modifier="inflate", index=0)
            bpy.ops.object.modifier_apply(modifier="inflate")
        for mod in o.modifiers:
            if mod.type == "ARMATURE":
                mod.object = arm
        mw = o.matrix_world.copy()
        o.parent = arm
        o.matrix_world = mw
        for m in o.data.materials:
            if not m:
                continue
            if m.name.startswith("MI_Peasant") and cloth_img:
                set_image(m, cloth_img)
                m.name = "MI_%s_Cloth" % name
            elif m.name.startswith("MI_Regular"):
                set_image(m, skin_img)
            elif m.name.startswith("MI_Hair") or "Eyebrow" in m.name or "Beard" in m.name:
                tint(m, spec["hair_col"])
    for o in extra:
        if o.type == "ARMATURE":
            bpy.data.objects.remove(o, do_unlink=True)
    add_face(arm)
    for o in list(bpy.data.objects):
        if o.type == "EMPTY" and not o.children:
            bpy.data.objects.remove(o, do_unlink=True)
    for im in bpy.data.images:
        if im.size[0] > TEX:
            im.scale(TEX, TEX)
    bpy.ops.outliner.orphans_purge(do_recursive=True)
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_animations=False, export_apply=False)
    print("FIGHTER", name, os.path.getsize(path) // 1024, "KB")


os.makedirs(OUT, exist_ok=True)
only = argv[3:]
for n, sp in FIGHTERS.items():
    if only and n not in only:
        continue
    build(n, sp)
