import bpy
import math
import os
import sys
from mathutils import Matrix, Vector

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
COMP = os.path.join(ROOT, "tools/asset_pipeline/work/g08_components")
OUT = "/tmp/tsuma_g08_clay_audit"
os.makedirs(OUT, exist_ok=True)

# (code, label, (X_width, Y_depth, Z_height) in Blender Z-up, prefer_y_longer)
SPECS = [
    ("a01_curved_torii", "A-01 Curved-Top Amaterasu Torii (6.4x1.4x6.4m)", (6.4, 1.4, 6.4), False),
    ("a04_base_stone_stair", "A-04 Base Stone Retaining Staircase (3.6x6.5x4.0m)", (3.6, 6.5, 4.0), True),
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


def resolve_glb(code):
    decoded = os.path.join(COMP, f"{code}_remesh_decoded.glb")
    if os.path.exists(decoded):
        return decoded
    return os.path.join(COMP, f"{code}_remesh.glb")


def render_audit_panels(code, label, dims, prefer_y_longer):
    glb = resolve_glb(code)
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
    if (not prefer_y_longer and sy > sx * 1.15) or (prefer_y_longer and sx > sy * 1.15):
        obj.data.transform(Matrix.Rotation(math.pi * 0.5, 4, "Z"))
        xs = [v.co.x for v in obj.data.vertices]
        ys = [v.co.y for v in obj.data.vertices]
        zs = [v.co.z for v in obj.data.vertices]
        sx, sy, sz = max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)

    cx, cy = 0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys))
    obj.data.transform(Matrix.Translation((-cx, -cy, -min(zs))))
    obj.data.transform(Matrix.Rotation(math.pi, 4, "Z"))
    tx, ty, tz = dims
    uni_s = (ty / max(sy, 1e-5)) if prefer_y_longer else (tx / max(sx, 1e-5))
    obj.data.transform(Matrix.Diagonal((uni_s, uni_s, uni_s, 1.0)))
    obj.data.update()

    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=1e-4)
    bpy.ops.object.mode_set(mode="OBJECT")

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
    bsdf.inputs["Base Color"].default_value = (0.70, 0.67, 0.63, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.56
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
    bg.inputs[0].default_value = (0.18, 0.21, 0.26, 1.0)
    bg.inputs[1].default_value = 0.70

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

    r = max(nx * 1.15, ny * 1.15, nz * 1.55)
    views = [
        ("p0_front",        (0.0, -r * 1.85, nz * 0.48), tgt, 42),
        ("p1_back",         (0.0,  r * 1.85, nz * 0.48), tgt, 42),
        ("p2_front3q",      (-r * 1.15, -r * 1.45, nz * 0.48 + r * 0.52), tgt, 42),
        ("p3_rear3q",       ( r * 1.15,  r * 1.45, nz * 0.48 + r * 0.52), tgt, 42),
        ("p4_left_profile", (-r * 1.85, 0.0, nz * 0.48), tgt, 42),
        ("p5_game_iso",     (-r * 1.35, -r * 1.35, nz * 0.50 + r * 1.25), tgt, 42),
    ]

    for vtag, loc, t, lens in views:
        point_cam(loc, t, lens=lens)
        scene.render.filepath = os.path.join(OUT, f"{code}_{vtag}.png")
        bpy.ops.render.render(write_still=True)

    return True


def main():
    only = set(sys.argv[sys.argv.index("--") + 1 :]) if "--" in sys.argv else None
    for code, label, dims, prefer_y_longer in SPECS:
        if only and code not in only:
            continue
        render_audit_panels(code, label, dims, prefer_y_longer)
    print("BLENDER G08 CLAY AUDIT RENDERS COMPLETE")


if __name__ == "__main__":
    main()
