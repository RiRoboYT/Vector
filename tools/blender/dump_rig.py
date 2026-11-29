import bpy, sys
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=sys.argv[-1])
for ob in bpy.context.scene.objects:
    print("OBJ", ob.name, ob.type)
    if ob.type == 'ARMATURE':
        for b in ob.data.bones:
            h = ob.matrix_world @ b.head_local; t = ob.matrix_world @ b.tail_local
            print("BONE %-22s parent=%-18s head=(%.3f,%.3f,%.3f) tail=(%.3f,%.3f,%.3f)" % (b.name, b.parent.name if b.parent else "-", h.x, h.y, h.z, t.x, t.y, t.z))
print("ACTIONS", len(bpy.data.actions))
