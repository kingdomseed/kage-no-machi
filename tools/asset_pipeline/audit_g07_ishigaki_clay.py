"""Headless Blender Stage 2A clay geometry audit for G07 Ishigaki retaining base kit.

Run with:
    /opt/homebrew/bin/blender -b --python tools/asset_pipeline/audit_g07_ishigaki_clay.py
"""

from collections import defaultdict
import json
import math
import os
import shutil
import struct
import subprocess
import sys
import bpy
import bmesh
from mathutils import Matrix, Vector

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
COMP = os.path.join(ROOT, "tools/asset_pipeline/work/g07_ishigaki")
OUT = "/tmp/tsuma_g07_clay_audit"
os.makedirs(OUT, exist_ok=True)

SPECS = [
    ("rw01_straight_a", "rw01", "RW-01 Straight Base A (8.0 x 5.0 x 4.6 m)", (8.0, 5.0, 4.6), "single_front"),
    ("rw02_straight_b", "rw02", "RW-02 Straight Base B w/ Weep (8.0 x 5.0 x 4.6 m)", (8.0, 5.0, 4.6), "single_front"),
    ("rw03_corner_outer", "rw03", "RW-03 90-deg Outer Corner Bastion (5.0 x 5.0 x 4.6 m)", (5.0, 5.0, 4.6), "corner_outer"),
]


def inspect_glb_header(path):
    with open(path, "rb") as f:
        magic, version, _ = struct.unpack("<III", f.read(12))
        assert magic == 0x46546C67 and version == 2, f"Not GLB v2: {path}"
        chunk_len, chunk_type = struct.unpack("<II", f.read(8))
        assert chunk_type == 0x4E4F534A, f"Missing JSON chunk in {path}"
        return json.loads(f.read(chunk_len).decode("utf-8"))


def maybe_decode_meshopt(src_glb):
    j = inspect_glb_header(src_glb)
    if "EXT_meshopt_compression" not in j.get("extensionsRequired", []):
        return src_glb
    decoded = src_glb.replace(".glb", "_decoded.glb")
    if os.path.exists(decoded) and os.path.getmtime(decoded) >= os.path.getmtime(src_glb):
        return decoded
    gt = shutil.which("gltf-transform") or "/opt/homebrew/bin/gltf-transform"
    if os.path.exists(gt):
        subprocess.run([gt, "copy", src_glb, decoded], check=True)
        return decoded
    return src_glb


def count_spatial_islands(mesh):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.verts.ensure_lookup_table()
    bm.edges.ensure_lookup_table()
    n = len(bm.verts)
    if n == 0:
        bm.free()
        return []
    parent = list(range(n))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    def union(a, b):
        ra, rb = find(a), find(b)
        if ra != rb:
            parent[ra] = rb

    buckets = defaultdict(list)
    for v in bm.verts:
        buckets[(round(v.co.x, 4), round(v.co.y, 4), round(v.co.z, 4))].append(v.index)
    for idxs in buckets.values():
        for o in idxs[1:]:
            union(idxs[0], o)
    for e in bm.edges:
        union(e.verts[0].index, e.verts[1].index)

    counts = defaultdict(int)
    for i in range(n):
        counts[find(i)] += 1
    bm.free()
    return sorted(counts.values(), reverse=True)


def measure_retreats(mesh):
    """Measure inward horizontal retreat from bottom 15% to top 15% along +X, -X, +Y, -Y."""
    zs = [v.co.z for v in mesh.vertices]
    z0, z1 = min(zs), max(zs)
    span = max(z1 - z0, 1e-5)
    bot_v = [v.co for v in mesh.vertices if v.co.z <= z0 + 0.15 * span]
    top_v = [v.co for v in mesh.vertices if v.co.z >= z1 - 0.15 * span]
    if not bot_v or not top_v:
        return {"+X": 0.0, "-X": 0.0, "+Y": 0.0, "-Y": 0.0}
    return {
        "+X": max(c.x for c in bot_v) - max(c.x for c in top_v),
        "-X": min(c.x for c in top_v) - min(c.x for c in bot_v),
        "+Y": max(c.y for c in bot_v) - max(c.y for c in top_v),
        "-Y": min(c.y for c in top_v) - min(c.y for c in bot_v),
    }


def rotate_vec_z90(retreats, steps_90):
    """Return rotated retreat dict after steps_90 * +90 deg Z rotation."""
    r = dict(retreats)
    for _ in range(steps_90 % 4):
        # +90 deg Z: +X -> +Y, +Y -> -X, -X -> -Y, -Y -> +X
        r = {"+Y": r["+X"], "-X": r["+Y"], "-Y": r["-X"], "+X": r["-Y"]}
    return r


def render_audit(code, short, title, dims, mode):
    raw_glb = os.path.join(COMP, f"{code}_remesh.glb")
    if not os.path.exists(raw_glb):
        print(f"SKIP {code}: missing {raw_glb}")
        return False
    glb = maybe_decode_meshopt(raw_glb)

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

    raw_retreats = measure_retreats(obj.data)
    print(f"RAW_RETREATS {code}: " + ", ".join(f"{k}={v:.4f}" for k, v in raw_retreats.items()))

    best_k = 0
    best_score = -1e9
    for k in range(4):
        cand = rotate_vec_z90(raw_retreats, k)
        if mode == "single_front":
            score = cand["-Y"] - 0.5 * abs(cand["+Y"]) - 0.5 * (abs(cand["+X"]) + abs(cand["-X"]))
        else:
            # RW-03 outer corner: battered outer faces along -Y and +X; plumb inner joins along +Y and -X
            score = cand["-Y"] + cand["+X"] - cand["+Y"] - cand["-X"]
        if score > best_score:
            best_score = score
            best_k = k

    if best_k != 0:
        obj.data.transform(Matrix.Rotation(best_k * math.pi * 0.5, 4, "Z"))
        obj.data.update()
    print(f"ROTATED_Z_90x{best_k} ({best_k * 90} deg) {code}")

    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    sx, sy, sz = max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)
    tx, ty, tz = dims
    cx, cy = 0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys))
    obj.data.transform(Matrix.Translation((-cx, -cy, -min(zs))))
    scale_x, scale_y, scale_z = tx / max(sx, 1e-5), ty / max(sy, 1e-5), tz / max(sz, 1e-5)
    obj.data.transform(Matrix.Diagonal((scale_x, scale_y, scale_z, 1.0)))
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

    post_retreats = measure_retreats(obj.data)
    front_deg = math.degrees(math.atan2(max(0.0, post_retreats["-Y"]), 4.20))
    side_deg = math.degrees(math.atan2(max(0.0, post_retreats["+X"]), 4.20))

    zs2 = [v.co.z for v in obj.data.vertices]
    zmin, zmax = min(zs2), max(zs2)
    top_polys = [p for p in obj.data.polygons if p.center.z > 0.985 * zmax and p.normal.z > 0.5]
    mean_top_nz = sum(p.normal.z for p in top_polys) / max(1, len(top_polys))
    top_z_spread = max((p.center.z for p in top_polys), default=zmax) - min((p.center.z for p in top_polys), default=zmax)

    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    islands = count_spatial_islands(obj.data)
    print(
        f"CLAY_METRICS {code}: tris={tris}, verts={len(obj.data.vertices)}, islands={islands[:6]}, "
        f"raw_bbox=({sx:.3f},{sy:.3f},{sz:.3f}), scale_factors=({scale_x:.3f},{scale_y:.3f},{scale_z:.3f}), "
        f"post_retreats=(-Y:{post_retreats['-Y']:.2f}m,+X:{post_retreats['+X']:.2f}m,+Y:{post_retreats['+Y']:.2f}m,-X:{post_retreats['-X']:.2f}m), "
        f"front_deg={front_deg:.1f}, right_deg={side_deg:.1f}, "
        f"top_coping=(polys={len(top_polys)}, mean_nz={mean_top_nz:.4f}, z_spread={top_z_spread:.3f}m)"
    )

    clay_mat = bpy.data.materials.new("StudioClay")
    clay_mat.use_nodes = True
    bsdf = clay_mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.72, 0.71, 0.69, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.54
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
    bg.inputs[0].default_value = (0.17, 0.20, 0.25, 1.0)
    bg.inputs[1].default_value = 0.72

    dist = max(tx * 1.15, ty * 1.25, tz * 1.45)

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
    add_light("Fill", "AREA", (-dist, dist, dist * 0.8), (58, 0, -140), 460.0 * (dist / 8.0) ** 2, (0.85, 0.91, 1.0), size=dist * 0.8)
    add_light("Rim", "AREA", (dist * 0.8, dist * 1.2, dist * 0.8), (62, 0, 150), 340.0 * (dist / 8.0) ** 2, (1.0, 0.95, 0.88), size=dist * 0.9)

    cam_d = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    scene.camera = cam

    tgt = Vector((0.0, 0.0, tz * 0.48))

    def point_cam(loc, target=tgt, lens=42):
        cam.location = Vector(loc)
        cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        cam.data.type = "PERSP"
        cam.data.lens = lens

    r = max(tx * 1.05, ty * 1.05, tz * 1.35)
    views = [
        ("p0_front",         (0.0, -r * 1.75, tz * 0.48),            "1. Front (-Y battered)"),
        ("p1_back",          (0.0,  r * 1.75, tz * 0.48),            "2. Back (+Y structural)"),
        ("p2_left_profile",  ( r * 1.75, 0.0, tz * 0.48),            "3. Tripo Left (+X)"),
        ("p3_right_profile", (-r * 1.75, 0.0, tz * 0.48),            "4. Tripo Right (-X)"),
        ("p4_front3q",       ( r * 1.15, -r * 1.35, tz * 0.48 + r * 0.48), "5. 3/4 Corner/Front"),
        ("p5_top_iso",       ( r * 1.25, -r * 1.25, tz * 0.50 + r * 1.15), "6. High Game Iso (Coping)"),
    ]

    rendered = []
    for vtag, loc, lbl in views:
        point_cam(loc, tgt, lens=42)
        fp = os.path.join(OUT, f"{short}_{vtag}.png")
        scene.render.filepath = fp
        bpy.ops.render.render(write_still=True)
        rendered.append((fp, lbl))

    stitch_py = f"""
import os
from PIL import Image, ImageDraw, ImageFont
panels = {rendered!r}
title = {title!r}
imgs = [Image.open(p).convert("RGB") for p, _ in panels]
pw, ph = imgs[0].size
pad, header_h, label_h = 12, 46, 30
W = pw * 2 + pad * 3
H = header_h + (ph + label_h) * 3 + pad * 4
canvas = Image.new("RGB", (W, H), (15, 23, 42))
draw = ImageDraw.Draw(canvas)
try:
    font = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial Bold.ttf", 20)
    f2 = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial.ttf", 15)
except OSError:
    font = ImageFont.load_default()
    f2 = font
draw.rectangle([0, 0, W, header_h], fill=(22, 32, 51))
draw.text((16, 12), title, fill=(241, 245, 249), font=font)
for idx, (im, (_, lbl)) in enumerate(zip(imgs, panels)):
    col, row = idx % 2, idx // 2
    x0 = pad + col * (pw + pad)
    y0 = header_h + pad + row * (ph + label_h + pad)
    draw.rectangle([x0, y0, x0 + pw, y0 + label_h], fill=(30, 41, 59))
    draw.text((x0 + 10, y0 + 6), lbl, fill=(226, 232, 240), font=f2)
    canvas.paste(im, (x0, y0 + label_h))
out_jpg = os.path.join({OUT!r}, f"{short}_clay_sheet.jpg")
canvas.save(out_jpg, format="JPEG", quality=92)
print("STITCHED", out_jpg)
"""
    subprocess.run(["python3", "-c", stitch_py], check=True)
    return True


def main():
    only = set(sys.argv[sys.argv.index("--") + 1 :]) if "--" in sys.argv else None
    for code, short, title, dims, mode in SPECS:
        if only and code not in only and short not in only:
            continue
        render_audit(code, short, title, dims, mode)
    print("BLENDER G07 CLAY AUDIT COMPLETE")


if __name__ == "__main__":
    main()
