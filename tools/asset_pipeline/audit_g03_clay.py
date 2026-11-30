import bpy
import math
import os
import sys
from mathutils import Matrix, Vector

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
COMP = os.path.join(ROOT, "tools/asset_pipeline/work/components_g03")
OUT = "/tmp/tsuma_g03_clay_audit"
os.makedirs(OUT, exist_ok=True)

# (code, label, (X_len, Y_depth, Z_height) in Blender Z-up)
SPECS = [
    ("d1a_wharf_span", "D1-A Heavy Wharf Span (8.0x3.2x3.80m)", (8.0, 3.2, 3.80)),
    ("d1b_wharf_head", "D1-B Wharf Head / Junction (3.6x3.6x4.55m)", (3.6, 3.6, 4.55)),
    ("d2a_rustic_jetty", "D2-A Rustic Skiff Jetty (11.6x3.1x3.80m)", (11.6, 3.1, 3.80)),
    ("d3a_quay_wall", "D3-A Stone Quay Wall (8.0x2.0x3.20m)", (8.0, 2.0, 3.20)),
    ("d3b_quay_bastion", "D3-B Granite Corner Bastion (2.6x2.6x3.45m)", (2.6, 2.6, 3.45)),
    ("d3c_quay_water_steps", "D3-C Recessed Water-Steps (8.0x2.4x3.75m)", (8.0, 2.4, 3.75)),
]


def render_audit_panels(code, label, dims):
    glb = os.path.join(COMP, f"{code}_clay.glb")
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
    # Orient elongated spans so long axis is along X
    if dims[0] > dims[1] * 1.3 and sy > sx:
        obj.data.transform(Matrix.Rotation(math.pi * 0.5, 4, "Z"))
        xs = [v.co.x for v in obj.data.vertices]
        ys = [v.co.y for v in obj.data.vertices]
        zs = [v.co.z for v in obj.data.vertices]
        sx, sy, sz = max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)

    raw_aspect = (sx / max(sz, 1e-5), sy / max(sz, 1e-5))
    cx, cy = 0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys))
    obj.data.transform(Matrix.Translation((-cx, -cy, -min(zs))))
    tx, ty, tz = dims
    obj.data.transform(Matrix.Diagonal((tx / sx, ty / sy, tz / sz, 1.0)))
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
    print(
        f"AUDIT {code}: tris={tris}, verts={len(obj.data.vertices)}, "
        f"raw_dims=({sx:.3f},{sy:.3f},{sz:.3f}), raw_xy_over_z=({raw_aspect[0]:.3f},{raw_aspect[1]:.3f}), "
        f"norm_bbox=({max(xs2)-min(xs2):.2f},{max(ys2)-min(ys2):.2f},{max(zs2)-min(zs2):.2f})"
    )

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
    scene.render.resolution_y = 540
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Base Contrast"

    world = bpy.data.worlds.new("AuditWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (0.62, 0.65, 0.69, 1.0)
    bg.inputs[1].default_value = 0.90

    dist = max(tx, ty * 1.4, tz * 1.8)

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

    tgt = Vector((0.0, 0.0, tz * 0.48))

    def point_cam(loc, target=tgt, lens=42, ortho_scale=None):
        cam.location = Vector(loc)
        cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        if ortho_scale is not None:
            cam.data.type = "ORTHO"
            cam.data.ortho_scale = ortho_scale
        else:
            cam.data.type = "PERSP"
            cam.data.lens = lens

    d_side = max(tx * 1.45, tz * 2.2)
    d_end = max(ty * 2.2, tz * 2.1, 3.2)
    views = [
        ("p0_front3q", (tx * 0.78 + ty * 0.65, -(tx * 0.85 + ty * 0.75), tz * 1.20 + 0.8), tgt, 42, None),
        ("p1_back3q",  (-(tx * 0.78 + ty * 0.65), (tx * 0.85 + ty * 0.75), tz * 1.20 + 0.8), tgt, 42, None),
        ("p2_side",    (0.0, -d_side, tz * 0.50), Vector((0.0, 0.0, tz * 0.50)), 50, max(tx * 1.18, tz * 1.95)),
        ("p3_end",     (tx * 0.5 + d_end, 0.0, tz * 0.48), Vector((0.0, 0.0, tz * 0.48)), 48, max(ty * 1.55, tz * 1.85)),
    ]

    for vtag, loc, t, lens, oscale in views:
        point_cam(loc, t, lens=lens, ortho_scale=oscale)
        scene.render.filepath = os.path.join(OUT, f"{code}_{vtag}.png")
        bpy.ops.render.render(write_still=True)

    return True


def main():
    only = set(sys.argv[sys.argv.index("--") + 1 :]) if "--" in sys.argv else None
    for code, label, dims in SPECS:
        if only and code not in only:
            continue
        render_audit_panels(code, label, dims)
    print("BLENDER G03 CLAY AUDIT RENDERS COMPLETE")


if __name__ == "__main__":
    main()
