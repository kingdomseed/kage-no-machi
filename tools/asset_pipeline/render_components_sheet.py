import bpy
import math
import os
from mathutils import Matrix, Vector

COMP = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city/tools/asset_pipeline/work/components"
OUT = "/tmp/tsuma_components_renders"
os.makedirs(OUT, exist_ok=True)

SPECS = [
    ("b2a", "B2-A Stone Abutment Pier", (5.5, 3.8, 4.2)),
    ("b2b", "B2-B Arched Cedar Canal Deck", (19.4, 5.2, 4.6)),
    ("b2c", "B2-C Modular Ran-Kan Railing Bay", (4.2, 0.34, 1.25)),
    ("b3a", "B3-A Harbor Timber Trestle Deck", (20.6, 5.4, 4.2)),
    ("b3b", "B3-B Modular Harbor Guardrail Bay", (4.5, 0.36, 1.15)),
]

def render_one(code, mode, dims):
    glb = os.path.join(COMP, f"{code}_{mode}.glb")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glb)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    for o in meshes:
        wm = o.matrix_world.copy()
        o.parent = None
        o.data.transform(wm)
        o.matrix_world = Matrix.Identity(4)
    for o in list(bpy.context.scene.objects):
        if o.type != "MESH":
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active

    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    sx, sy, sz = max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)
    if sy > sx:
        obj.data.transform(Matrix.Rotation(math.pi * 0.5, 4, "Z"))
        xs = [v.co.x for v in obj.data.vertices]
        ys = [v.co.y for v in obj.data.vertices]
        zs = [v.co.z for v in obj.data.vertices]
        sx, sy, sz = max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)
    cx, cy = 0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys))
    obj.data.transform(Matrix.Translation((-cx, -cy, -min(zs))))
    tx, ty, tz = dims
    obj.data.transform(Matrix.Diagonal((tx / sx, ty / sy, tz / sz, 1.0)))
    obj.data.update()

    if obj.data.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38.0))

    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    print(f"{code} ({mode}): tris={tris}, verts={len(obj.data.vertices)}, raw_aspect=({sx:.3f},{sy:.3f},{sz:.3f})")

    if mode == "clay":
        clay_mat = bpy.data.materials.new("StudioClay")
        clay_mat.use_nodes = True
        bsdf = clay_mat.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (0.64, 0.62, 0.59, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.60
        obj.data.materials.clear()
        obj.data.materials.append(clay_mat)

    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 960
    scene.render.resolution_y = 600
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Base Contrast"

    world = bpy.data.worlds.new("W")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (0.62, 0.65, 0.69, 1.0)
    bg.inputs[1].default_value = 0.85

    def add_light(name, ltype, loc, rot_deg, energy, color=(1, 1, 1), size=6.0):
        ld = bpy.data.lights.new(name, type=ltype)
        ld.energy = energy
        ld.color = color
        if ltype == "AREA":
            ld.size = size
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        lo.rotation_euler = tuple(math.radians(a) for a in rot_deg)
        scene.collection.objects.link(lo)

    dist = max(tx, ty * 1.4, tz * 1.8)
    add_light("KeySun", "SUN", (dist, -dist, dist * 1.4), (42, 12, 32), 2.8, (1.0, 0.97, 0.92))
    add_light("Fill", "AREA", (-dist, dist, dist * 0.8), (58, 0, -140), 400.0 * (dist / 8.0) ** 2, (0.85, 0.91, 1.0), size=dist * 0.8)
    add_light("Rim", "AREA", (0, dist * 1.2, dist * 0.7), (62, 0, 180), 300.0 * (dist / 8.0) ** 2, (1.0, 0.95, 0.88), size=dist * 0.9)

    cam_d = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    scene.camera = cam

    # 3/4 view tailored to object proportions with comfortable margin
    if tx > 12.0:
        cam_loc = Vector((tx * 0.85, -tx * 1.05, tz * 1.75))
    elif ty < 0.8:
        # Narrow railing bay: full width in frame showing both end posts clearly
        cam_loc = Vector((tx * 0.42, -tx * 1.55, tz * 0.95))
    else:
        cam_loc = Vector((tx * 1.35, -tx * 1.60, tz * 1.25))

    tgt = Vector((0.0, 0.0, tz * 0.48))
    cam.location = cam_loc
    cam.rotation_euler = (tgt - cam_loc).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = 42

    scene.render.filepath = os.path.join(OUT, f"{code}_{mode}.png")
    bpy.ops.render.render(write_still=True)

for code, label, dims in SPECS:
    render_one(code, "clay", dims)
    render_one(code, "pbr", dims)

print("COMPONENT RENDERS COMPLETE")
