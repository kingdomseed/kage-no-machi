import bpy
import math
import os
import sys
from mathutils import Matrix, Vector

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
COMP = os.path.join(ROOT, "tools/asset_pipeline/work/g05_components")
OUT = "/tmp/tsuma_g05_clay_audit"
os.makedirs(OUT, exist_ok=True)

# (code, label, (X_width, Y_depth, Z_height) in Blender Z-up)
SPECS = [
    ("g1_torii_amaterasu", "G1 Crane Torii (6.4x1.4x6.2m)", (6.4, 1.4, 6.2)),
    ("g2_gate_of_tsuma", "G2 Gate of Tsuma (22.0x8.8x7.6m)", (22.0, 8.8, 7.6)),
    ("g3_gorge_watch_gate", "G3 Gorge Watch-Gate (12.0x5.2x8.2m)", (12.0, 5.2, 8.2)),
    ("g4_estate_nagayamon", "G4 Estate Nagayamon (16.5x7.6x7.4m)", (16.5, 7.6, 7.4)),
    ("g5_compound_yakuimon", "G5 Compound Yakuimon (9.5x4.4x6.8m)", (9.5, 4.4, 6.8)),
    ("g6_kabukimon_lane_gate", "G6 Kabukimon Lane (5.8x2.6x4.8m)", (5.8, 2.6, 4.8)),
]


def count_loose_islands(bm_mesh):
    adj = [set() for _ in range(len(bm_mesh.vertices))]
    for e in bm_mesh.edges:
        a, b = e.vertices
        adj[a].add(b)
        adj[b].add(a)
    seen = [False] * len(bm_mesh.vertices)
    islands = 0
    for i in range(len(bm_mesh.vertices)):
        if seen[i]:
            continue
        islands += 1
        stack = [i]
        seen[i] = True
        while stack:
            u = stack.pop()
            for v in adj[u]:
                if not seen[v]:
                    seen[v] = True
                    stack.append(v)
    return islands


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
    if sy > sx * 1.15:
        obj.data.transform(Matrix.Rotation(math.pi * 0.5, 4, "Z"))
        xs = [v.co.x for v in obj.data.vertices]
        ys = [v.co.y for v in obj.data.vertices]
        zs = [v.co.z for v in obj.data.vertices]
        sx, sy, sz = max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)

    cx, cy = 0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys))
    obj.data.transform(Matrix.Translation((-cx, -cy, -min(zs))))
    tx, ty, tz = dims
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
    islands = count_loose_islands(obj.data)
    xs2 = [v.co.x for v in obj.data.vertices]
    ys2 = [v.co.y for v in obj.data.vertices]
    zs2 = [v.co.z for v in obj.data.vertices]
    nx, ny, nz = max(xs2) - min(xs2), max(ys2) - min(ys2), max(zs2) - min(zs2)
    print(
        f"AUDIT {code}: tris={tris}, verts={len(obj.data.vertices)}, islands={islands}, "
        f"raw_dims=({sx:.3f},{sy:.3f},{sz:.3f}), uniform_bbox=({nx:.2f},{ny:.2f},{nz:.2f})"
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

    dist = max(nx, ny * 1.4, nz * 1.4)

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

    tgt = Vector((0.0, 0.0, nz * 0.48))

    def point_cam(loc, target=tgt, lens=42):
        cam.location = Vector(loc)
        cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        cam.data.type = "PERSP"
        cam.data.lens = lens

    r = max(nx * 0.95, nz * 1.45)
    views = [
        ("p0_front",   (0.0, -r * 1.18, nz * 0.46), tgt, 42),
        ("p1_back",    (0.0,  r * 1.18, nz * 0.46), tgt, 42),
        ("p2_front3q", (-r * 0.72, -r * 0.92, nz * 0.48 + r * 0.36), tgt, 42),
        ("p3_rear3q",  ( r * 0.72,  r * 0.92, nz * 0.48 + r * 0.36), tgt, 42),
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
    print("BLENDER G05 CLAY AUDIT RENDERS COMPLETE")


if __name__ == "__main__":
    main()
