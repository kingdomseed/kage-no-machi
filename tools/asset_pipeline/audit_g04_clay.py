import bpy
import math
import os
import sys
from mathutils import Matrix, Vector

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
COMP = os.path.join(ROOT, "tools/asset_pipeline/work/g04_components")
OUT = "/tmp/tsuma_g04_clay_audit"
os.makedirs(OUT, exist_ok=True)

# (code, label, (X_len, Y_beam, Z_height) in Blender Z-up)
SPECS = [
    ("b1_river_skiff", "B1 River Skiff (8.0x2.0x2.1m)", (8.0, 2.0, 2.1)),
    ("b2_merchant_sail", "B2 Twin-Sail Merchant (13.5x3.4x10.5m)", (13.5, 3.4, 10.5)),
    ("b3_covered_barge", "B3 Noble Covered Barge (26.0x5.0x6.4m)", (26.0, 5.0, 6.4)),
]


def render_audit_panels(code, label, dims):
    glb = os.path.join(COMP, f"{code}_remesh.glb")
    if not os.path.exists(glb):
        print(f"SKIP {code}: missing {glb}")
        return False

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glb)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    assert meshes, f"No meshes imported from {glb}"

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
    obj.name = f"Audit_{code}"

    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    sx, sy, sz = max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)
    # Orient elongated boat hulls so length runs along X
    if sy > sx * 1.15:
        obj.data.transform(Matrix.Rotation(math.pi * 0.5, 4, "Z"))
        xs = [v.co.x for v in obj.data.vertices]
        ys = [v.co.y for v in obj.data.vertices]
        zs = [v.co.z for v in obj.data.vertices]
        sx, sy, sz = max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)

    raw_aspect = (sx / max(sz, 1e-5), sy / max(sz, 1e-5))
    cx, cy = 0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys))
    obj.data.transform(Matrix.Translation((-cx, -cy, -min(zs))))
    tx, ty, tz = dims
    # Preserve natural Tripo aspect along X/Z, scale uniformly by X length (report actual norm bbox)
    uni_s = tx / max(sx, 1e-5)
    obj.data.transform(Matrix.Diagonal((uni_s, uni_s, uni_s, 1.0)))
    obj.data.update()

    if obj.data.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(22.0))
    wn = obj.modifiers.new("WN", "WEIGHTED_NORMAL")
    wn.mode = "FACE_AREA"
    wn.weight = 50
    wn.keep_sharp = True
    bpy.ops.object.modifier_apply(modifier=wn.name)
    obj.data.update()

    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    xs2 = [v.co.x for v in obj.data.vertices]
    ys2 = [v.co.y for v in obj.data.vertices]
    zs2 = [v.co.z for v in obj.data.vertices]
    nx, ny, nz = max(xs2) - min(xs2), max(ys2) - min(ys2), max(zs2) - min(zs2)
    print(
        f"AUDIT {code}: tris={tris}, verts={len(obj.data.vertices)}, "
        f"raw_dims=({sx:.3f},{sy:.3f},{sz:.3f}), raw_xy_over_z=({raw_aspect[0]:.3f},{raw_aspect[1]:.3f}), "
        f"uniform_scaled_bbox=({nx:.2f},{ny:.2f},{nz:.2f})"
    )

    clay_mat = bpy.data.materials.new("StudioClay")
    clay_mat.use_nodes = True
    bsdf = clay_mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.64, 0.62, 0.59, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.58
    obj.data.materials.clear()
    obj.data.materials.append(clay_mat)

    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 960
    scene.render.resolution_y = 540
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Base Contrast"

    world = bpy.data.worlds.new("AuditWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (0.62, 0.65, 0.69, 1.0)
    bg.inputs[1].default_value = 0.90

    dist = max(nx, ny * 1.6, nz * 1.5)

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

    add_light("KeySun", "SUN", (dist, -dist, dist * 1.4), (42, 12, 32), 2.8, (1.0, 0.97, 0.92))
    add_light("Fill", "AREA", (-dist, dist, dist * 0.8), (58, 0, -140), 450.0 * (dist / 8.0) ** 2, (0.85, 0.91, 1.0), size=dist * 0.8)
    add_light("Rim", "AREA", (0, dist * 1.2, dist * 0.7), (62, 0, 180), 320.0 * (dist / 8.0) ** 2, (1.0, 0.95, 0.88), size=dist * 0.9)

    cam_d = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    scene.camera = cam

    tgt = Vector((0.0, 0.0, nz * 0.46))

    def point_cam(loc, target=tgt, lens=42):
        cam.location = Vector(loc)
        cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        cam.data.type = "PERSP"
        cam.data.lens = lens

    r = max(nx * 0.92, nz * 1.25)
    views = [
        ("p0_starboard3q", (r * 0.72, -r * 0.92, nz * 0.46 + r * 0.34), tgt, 42),
        ("p1_port3q",      (-r * 0.72, r * 0.92, nz * 0.46 + r * 0.34), tgt, 42),
        ("p2_bow3q",       (r * 1.05, -r * 0.42, nz * 0.46 + r * 0.28), tgt, 42),
        ("p3_top3q",       (r * 0.45, -r * 0.65, nz * 0.46 + r * 0.95), tgt, 40),
    ]

    for vtag, loc, t, lens in views:
        point_cam(loc, t, lens=lens)
        scene.render.filepath = os.path.join(OUT, f"{code}_{vtag}.png")
        bpy.ops.render.render(write_still=True)

    return True


def main():
    only = set(sys.argv[sys.argv.index("--") + 1 :]) if "--" in sys.argv else None
    for code, label, dims in SPECS:
        if only and code not in only:
            continue
        render_audit_panels(code, label, dims)
    print("BLENDER G04 CLAY AUDIT RENDERS COMPLETE")


if __name__ == "__main__":
    main()
