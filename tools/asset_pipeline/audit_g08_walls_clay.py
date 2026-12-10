"""Headless Blender clay audit renderer for Amaterasu Phase 2 wall-top assets.

Run with:
    /opt/homebrew/bin/blender -b --python tools/asset_pipeline/audit_g08_walls_clay.py -- <slug>...
"""

import json
import math
import os
import shutil
import struct
import subprocess
import sys
import bpy
from mathutils import Matrix, Vector

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
COMP = os.path.join(ROOT, "tools/asset_pipeline/work/g08_walls_components")
OUT = "/tmp/tsuma_g08_walls_clay"
os.makedirs(OUT, exist_ok=True)

# (slug, label, (X_len, Y_depth, Z_height) in meters)
SPECS = [
    ("w1_01_gallery_straight", "W1-01 Gallery Straight (8.0x4.4x4.4m)", (8.0, 4.4, 4.4)),
    ("w1_02_gallery_doorway", "W1-02 Gallery Doorway (8.0x4.4x4.4m)", (8.0, 4.4, 4.4)),
    ("w1_03_gallery_corner", "W1-03 Gallery Corner (4.4x4.4x4.4m)", (4.4, 4.4, 4.4)),
    ("w1_04_gallery_endcap", "W1-04 Gallery Endcap (4.0x4.4x4.4m)", (4.0, 4.4, 4.4)),
    ("w1_05_sw_gatehouse", "W1-05 SW Gatehouse (7.2x4.4x5.8m)", (7.2, 4.4, 5.8)),
    ("w1_06_nw_mid_gate", "W1-06 NW Mid Gate (9.0x4.4x6.0m)", (9.0, 4.4, 6.0)),
    ("w1_07_nw_belfry_gate", "W1-07 NW Belfry Gate (9.0x9.0x9.8m)", (9.0, 9.0, 9.8)),
    ("w1_08_east_portal_gate", "W1-08 East Portal Gate (8.5x4.4x6.2m)", (8.5, 4.4, 6.2)),
    ("w1_09_se_keep", "W1-09 SE Watchtower Keep (11.5x11.5x13.8m)", (11.5, 11.5, 13.8)),
    ("w1_10_forecourt_wall", "W1-10 Forecourt Wall (8.0x0.85x2.4m)", (8.0, 0.85, 2.4)),
    ("w2_01_parapet_straight", "W2-01 Parapet Straight (8.0x0.85x1.45m)", (8.0, 0.85, 1.45)),
    ("w2_02_parapet_corner", "W2-02 Parapet Corner (2.2x2.2x1.45m)", (2.2, 2.2, 1.45)),
    ("w2_03_parapet_endpier", "W2-03 Parapet End-Pier (1.1x1.1x1.75m)", (1.1, 1.1, 1.75)),
    ("w2_04_corner_turret", "W2-04 Corner Turret (3.6x3.6x5.8m)", (3.6, 3.6, 5.8)),
    ("w2_05_stair_portal", "W2-05 Stair Portal (5.2x2.2x4.2m)", (5.2, 2.2, 4.2)),
    ("w2_06_rear_cloister", "W2-06 Rear Cloister (8.0x2.2x3.8m)", (8.0, 2.2, 3.8)),
]


def inspect_glb_header(path):
    with open(path, "rb") as f:
        magic, version, _length = struct.unpack("<III", f.read(12))
        assert magic == 0x46546C67 and version == 2, f"Not GLB v2: {path}"
        chunk_len, chunk_type = struct.unpack("<II", f.read(8))
        assert chunk_type == 0x4E4F534A, f"Missing JSON chunk in {path}"
        return json.loads(f.read(chunk_len).decode("utf-8"))


def resolve_glb(slug):
    src = os.path.join(COMP, f"{slug}_remesh.glb")
    if not os.path.exists(src):
        return None
    j = inspect_glb_header(src)
    if "EXT_meshopt_compression" in j.get("extensionsRequired", []):
        decoded = os.path.join(COMP, f"{slug}_remesh_decoded.glb")
        if os.path.exists(decoded) and os.path.getmtime(decoded) >= os.path.getmtime(src):
            return decoded
        gt = shutil.which("gltf-transform") or "/opt/homebrew/bin/gltf-transform"
        if gt and os.path.exists(gt):
            subprocess.run([gt, "copy", src, decoded], check=True)
            return decoded
    return src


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


def stitch_sheet(panel_paths, header_title, out_path):
    py = f"""
from PIL import Image, ImageDraw
panels = {panel_paths!r}
title = {header_title!r}
imgs = [Image.open(p).convert("RGB") for p, _ in panels]
pw, ph = imgs[0].size
pad = 12
header_h = 40
label_h = 28
W = pw * 3 + pad * 4
H = header_h + (ph + label_h) * 2 + pad * 3
canvas = Image.new("RGB", (W, H), (22, 24, 30))
draw = ImageDraw.Draw(canvas)
draw.text((pad + 4, 12), title, fill=(238, 234, 224))
coords = [(0, 0), (1, 0), (2, 0), (0, 1), (1, 1), (2, 1)]
for (im, (_, lbl)), (cx, cy) in zip(zip(imgs, panels), coords):
    x0 = pad + cx * (pw + pad)
    y0 = header_h + pad + cy * (ph + label_h + pad)
    draw.rectangle([x0, y0, x0 + pw, y0 + label_h], fill=(38, 41, 49))
    draw.text((x0 + 10, y0 + 7), lbl, fill=(228, 224, 212))
    canvas.paste(im, (x0, y0 + label_h))
canvas.save({out_path!r})
"""
    uv = next(
        (
            p
            for p in [
                shutil.which("uv"),
                "/opt/homebrew/bin/uv",
                os.path.expanduser("~/.local/bin/uv"),
            ]
            if p and os.path.exists(p)
        ),
        "uv",
    )
    subprocess.run([uv, "run", "--with", "pillow", "python3", "-c", py], check=True)


def render_audit_sheet(slug, label, dims):
    glb = resolve_glb(slug)
    if not glb:
        print(f"SKIP {slug}: missing remeshed GLB")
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
    obj.name = f"Audit_{slug}"

    # Preserve raw orientation without guessing 180-degree flips; center XY and sit on Z=0
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    raw_sx, raw_sy, raw_sz = max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)
    cx, cy = 0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys))
    obj.data.transform(Matrix.Translation((-cx, -cy, -min(zs))))

    tx, ty, tz = dims
    uni_s = tz / max(raw_sz, 1e-5)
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
        f"AUDIT {slug}: tris={tris}, verts={len(obj.data.vertices)}, islands={islands}, "
        f"raw_dims=({raw_sx:.3f},{raw_sy:.3f},{raw_sz:.3f}), norm_h_bbox=({nx:.2f},{ny:.2f},{nz:.2f})"
    )

    clay_mat = bpy.data.materials.new("StudioClay")
    clay_mat.use_nodes = True
    bsdf = clay_mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.72, 0.70, 0.66, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.56
    obj.data.materials.clear()
    obj.data.materials.append(clay_mat)

    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 800
    scene.render.resolution_y = 480
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Base Contrast"

    world = bpy.data.worlds.new("AuditWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (0.18, 0.21, 0.26, 1.0)
    bg.inputs[1].default_value = 0.75

    tgt = Vector((0.0, 0.0, nz * 0.48))
    dist = max(nx * 1.15, ny * 1.15, nz * 1.45)

    def add_light(name, ltype, loc, energy, color=(1, 1, 1), size=6.0):
        ld = bpy.data.lights.new(name, type=ltype)
        ld.energy = energy
        ld.color = color
        if ltype == "AREA":
            ld.size = size
        lo = bpy.data.objects.new(name, ld)
        lo.location = Vector(loc)
        lo.rotation_euler = (tgt - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(lo)

    add_light("KeySun", "SUN", (dist * 0.8, -dist * 1.1, dist * 1.4), 2.8, (1.0, 0.97, 0.92))
    add_light("FillBack", "AREA", (-dist * 0.9, dist * 1.1, dist * 0.8), 420.0 * (dist / 8.0) ** 2, (0.85, 0.91, 1.0), size=dist * 0.9)
    add_light("RimSide", "AREA", (dist * 1.2, 0.0, dist * 0.8), 320.0 * (dist / 8.0) ** 2, (1.0, 0.95, 0.88), size=dist * 0.8)

    cam_d = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    scene.camera = cam

    def point_cam(loc, target=tgt, lens=42):
        cam.location = Vector(loc)
        cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        cam.data.type = "PERSP"
        cam.data.lens = lens

    r = max(nx * 1.18, ny * 1.18, nz * 1.55)
    views = [
        ("p0_neg_y", "Raw -Y (glTF +Z / Expected Front)", (0.0, -r * 1.85, nz * 0.48), tgt, 42),
        ("p1_pos_y", "Raw +Y (glTF -Z / Expected Back)", (0.0, r * 1.85, nz * 0.48), tgt, 42),
        ("p2_neg_x", "Raw -X Side", (-r * 1.85, 0.0, nz * 0.48), tgt, 42),
        ("p3_pos_x", "Raw +X Side", (r * 1.85, 0.0, nz * 0.48), tgt, 42),
        ("p4_front3q", "Raw -Y/-X 3/4", (-r * 1.22, -r * 1.38, nz * 0.48 + r * 0.55), tgt, 42),
        ("p5_game_iso", "Raw +Y/+X Game Iso", (r * 1.28, -r * 1.28, nz * 0.50 + r * 1.18), tgt, 42),
    ]

    panel_paths = []
    for vtag, vlabel, loc, t, lens in views:
        point_cam(loc, t, lens=lens)
        p = os.path.join(OUT, f"{slug}_{vtag}.png")
        scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        panel_paths.append((p, vlabel))

    sheet_path = os.path.join(OUT, f"{slug}_clay_sheet.png")
    header = f"{label} | raw=({raw_sx:.2f},{raw_sy:.2f},{raw_sz:.2f}) normH=({nx:.2f},{ny:.2f},{nz:.2f}) | tris={tris} islands={islands}"
    stitch_sheet(panel_paths, header, sheet_path)
    print(f"CLAY_SHEET {sheet_path}")
    return True


def main():
    only = set(sys.argv[sys.argv.index("--") + 1 :]) if "--" in sys.argv else None
    for slug, label, dims in SPECS:
        if only and slug not in only:
            continue
        render_audit_sheet(slug, label, dims)
    print("BLENDER G08 WALLS CLAY AUDIT RENDERS COMPLETE")


if __name__ == "__main__":
    main()
