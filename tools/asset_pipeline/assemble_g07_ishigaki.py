"""Assemble, normalize, ground-skirt, verify, and studio-render G07 Ishigaki retaining wall base kit.

Run with:
    /opt/homebrew/bin/blender -b --python tools/asset_pipeline/assemble_g07_ishigaki.py -- --style option_a_white_stone --out-dir /tmp/tsuma_g07_opt_a
"""

import argparse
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
import numpy as np

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
COMP = os.path.join(ROOT, "tools/asset_pipeline/work/g07_ishigaki")
ASSETS = os.path.join(ROOT, "assets/models")
DEFAULT_OUT_DIR = "/tmp/tsuma_g07_studio_renders"


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(description="Assemble G07 Ishigaki & Shikkui retaining wall kits")
    parser.add_argument(
        "--style",
        choices=["option_a_white_stone", "option_b_white_plaster", "both"],
        default="both",
        help="Material and surface finish preset (both keeps stone & shikkui kits separate)",
    )
    parser.add_argument(
        "--out-dir",
        default=DEFAULT_OUT_DIR,
        help="Directory for studio verification renders and metrics JSON",
    )
    return parser.parse_args(argv)


def inspect_glb_header(path):
    with open(path, "rb") as f:
        magic, version, _length = struct.unpack("<III", f.read(12))
        assert magic == 0x46546C67 and version == 2, f"Not GLB v2: {path}"
        chunk_len, chunk_type = struct.unpack("<II", f.read(8))
        assert chunk_type == 0x4E4F534A, f"Missing JSON chunk in {path}"
        return json.loads(f.read(chunk_len).decode("utf-8"))


def verify_glb(path):
    j = inspect_glb_header(path)
    ext_req = j.get("extensionsRequired", [])
    assert ext_req == [], f"{path} has extensionsRequired={ext_req}"
    mats = len(j.get("materials", []))
    assert mats == 1, f"{path} expected 1 material, got {mats}"
    sz = os.path.getsize(path)
    sz_mb = sz / (1024 * 1024)
    assert sz_mb < 15.0, f"{path} too large: {sz_mb:.2f} MB!"
    return j.get("extensionsUsed", []), mats, sz, sz_mb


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


def strip_loose_islands_preserve_uv(obj, code, min_vert_fraction=0.05):
    """Strip ONLY spatially disconnected tiny loose islands (<5% verts) without
    running remove_doubles across PBR UV seams.
    """
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.verts.ensure_lookup_table()
    bm.edges.ensure_lookup_table()
    bm.faces.ensure_lookup_table()

    n_verts = len(bm.verts)
    if n_verts == 0:
        bm.free()
        return

    parent = list(range(n_verts))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    def union(a, b):
        ra, rb = find(a), find(b)
        if ra != rb:
            parent[ra] = rb

    pos_buckets = defaultdict(list)
    for v in bm.verts:
        key = (round(v.co.x, 4), round(v.co.y, 4), round(v.co.z, 4))
        pos_buckets[key].append(v.index)
    for idxs in pos_buckets.values():
        first = idxs[0]
        for other in idxs[1:]:
            union(first, other)
    for e in bm.edges:
        union(e.verts[0].index, e.verts[1].index)

    comp_verts = defaultdict(list)
    for v in bm.verts:
        comp_verts[find(v.index)].append(v)

    sizes = sorted((len(vs) for vs in comp_verts.values()), reverse=True)
    threshold = max(1, int(n_verts * min_vert_fraction))
    remove_verts = []
    removed_islands = 0
    for vs in comp_verts.values():
        if len(vs) < threshold:
            remove_verts.extend(vs)
            removed_islands += 1

    if remove_verts:
        bmesh.ops.delete(bm, geom=remove_verts, context="VERTS")
        bm.edges.ensure_lookup_table()
        for e in [e for e in bm.edges if not e.link_faces]:
            bm.edges.remove(e)
        bm.verts.ensure_lookup_table()
        for v in [v for v in bm.verts if not v.link_faces]:
            bm.verts.remove(v)
        bm.to_mesh(mesh)
        mesh.update()

    bm.free()
    print(
        f"ISLANDS_CLEAN {code}: spatial_comps={sizes[:8]}, "
        f"removed_islands={removed_islands}, removed_verts={len(remove_verts)}, "
        f"remaining_verts={len(mesh.vertices)}"
    )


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
    r = dict(retreats)
    for _ in range(steps_90 % 4):
        r = {"+Y": r["+X"], "-X": r["+Y"], "-Y": r["-X"], "+X": r["-Y"]}
    return r


def _get_material_image_by_socket(obj, socket_names):
    for slot in obj.material_slots:
        mat = slot.material
        if not mat or not mat.use_nodes:
            continue
        bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if not bsdf:
            continue
        for sname in socket_names:
            inp = bsdf.inputs.get(sname)
            if not inp or not inp.is_linked:
                continue
            queue = [lnk.from_node for lnk in inp.links]
            visited = set()
            while queue:
                node = queue.pop(0)
                if node in visited:
                    continue
                visited.add(node)
                if node.type == "TEX_IMAGE" and node.image:
                    return node.image
                for sub in node.inputs:
                    if sub.is_linked:
                        queue.extend(lnk.from_node for lnk in sub.links)
    return None


def _get_base_color_image(obj):
    return _get_material_image_by_socket(obj, ["Base Color"])


def calibrate_wall_material(obj, code, style):
    """Calibrate Tripo stone PBR textures into Crane Option A white stone or Option B shikkui plaster."""
    img = _get_base_color_image(obj)
    assert img is not None, f"{code}: missing Base Color image!"
    w, h = img.size
    arr = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(arr)
    arr = arr.reshape(-1, 4)

    rgb = arr[:, :3]
    luma = 0.299 * rgb[:, 0:1] + 0.587 * rgb[:, 1:2] + 0.114 * rgb[:, 2:3]

    if style == "option_a_white_stone":
        rgb_desat = luma + (rgb - luma) * 0.15
        stone_luma = 0.820 + (luma - 0.58) * 0.18
        stone_rgb = stone_luma + (rgb_desat - luma) * 0.18

        mortar_t = np.clip((luma - 0.14) / 0.14, 0.0, 1.0)
        mortar_luma = 0.59 + mortar_t * 0.08
        mortar_rgb = mortar_luma + (rgb_desat - luma) * 0.12

        blend_stone = np.clip((luma - 0.24) / 0.06, 0.0, 1.0)
        blend_stone = blend_stone * blend_stone * (3.0 - 2.0 * blend_stone)
        mid_rgb = mortar_rgb * (1.0 - blend_stone) + stone_rgb * blend_stone

        weep_mask = luma < 0.14
        weep_rgb = 0.34 + (luma / 0.14) * 0.12
        out_rgb = np.where(weep_mask, weep_rgb, mid_rgb)
        out_rgb = out_rgb * np.array([1.01, 1.00, 0.965], dtype=np.float32)
        arr[:, :3] = np.clip(out_rgb, 0.32, 0.89)
    elif style == "option_b_white_plaster":
        plaster_luma = 0.895 + (luma - 0.58) * 0.06
        plaster_rgb = plaster_luma + (rgb - luma) * 0.10
        weep_mask = luma < 0.14
        weep_rgb = 0.36 + (luma / 0.14) * 0.10
        out_rgb = np.where(weep_mask, weep_rgb, plaster_rgb)
        out_rgb = out_rgb * np.array([1.005, 1.00, 0.978], dtype=np.float32)
        arr[:, :3] = np.clip(out_rgb, 0.34, 0.93)

        norm_img = _get_material_image_by_socket(obj, ["Normal", "Normal Map"])
        if norm_img is not None:
            nw, nh = norm_img.size
            narr = np.empty(nw * nh * 4, dtype=np.float32)
            norm_img.pixels.foreach_get(narr)
            narr = narr.reshape(-1, 4)
            nx = (narr[:, 0] - 0.5) * 2.0 * 0.16
            ny = (narr[:, 1] - 0.5) * 2.0 * 0.16
            nz = np.sqrt(np.clip(1.0 - nx * nx - ny * ny, 0.0, 1.0))
            narr[:, 0] = np.clip(0.5 + 0.5 * nx, 0.0, 1.0)
            narr[:, 1] = np.clip(0.5 + 0.5 * ny, 0.0, 1.0)
            narr[:, 2] = np.clip(0.5 + 0.5 * nz, 0.0, 1.0)
            norm_img.pixels.foreach_set(narr.ravel())
            norm_img.update()
            norm_img.pack()

        mr_img = _get_material_image_by_socket(obj, ["Roughness", "Metallic"])
        if mr_img is not None:
            mw, mh = mr_img.size
            marr = np.empty(mw * mh * 4, dtype=np.float32)
            mr_img.pixels.foreach_get(marr)
            marr = marr.reshape(-1, 4)
            marr[:, 1] = np.clip(marr[:, 1] * 0.35 + 0.84 * 0.65, 0.0, 1.0)
            mr_img.pixels.foreach_set(marr.ravel())
            mr_img.update()
            mr_img.pack()
    else:
        raise ValueError(f"Unknown style: {style}")

    img.pixels.foreach_set(arr.ravel())
    img.update()
    img.pack()
    print(
        f"MATERIAL_CALIBRATED {code} ({style}): size={w}x{h}, "
        f"mean_rgb={arr[:, :3].mean(axis=0).round(3).tolist()}"
    )


def weld_coincident_vertices(obj, code, dist=1e-4):
    """Merge coincident UV-split vertices while preserving BMLoop per-corner UVs."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=dist)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    print(f"WELDED {code}: verts={len(obj.data.vertices)}, polys={len(obj.data.polygons)}")


def decimate_clean(obj, code, ratio=0.45):
    bpy.context.view_layer.objects.active = obj
    mod = obj.modifiers.new("DecimateClean", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = ratio
    mod.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.data.update()
    print(f"DECIMATED {code}: polys={len(obj.data.polygons)}, verts={len(obj.data.vertices)}")


def _bisect_and_cap(bm, uv_layer, plane_co, plane_no, stone_uv):
    res = bmesh.ops.bisect_plane(
        bm,
        geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
        dist=1e-5,
        plane_co=plane_co,
        plane_no=plane_no,
        use_snap_center=False,
        clear_outer=True,
        clear_inner=False,
    )
    cut_edges = [
        g for g in res["geom_cut"]
        if isinstance(g, bmesh.types.BMEdge) and g.is_valid and g.is_boundary
    ]
    assert cut_edges, f"Missing boundary cut edges at {plane_co}"
    fill_res = bmesh.ops.triangle_fill(
        bm,
        use_beauty=True,
        use_dissolve=False,
        edges=cut_edges,
        normal=Vector(plane_no),
    )
    cap_faces = [f for f in fill_res["geom"] if isinstance(f, bmesh.types.BMFace) and f.is_valid]
    assert cap_faces, f"triangle_fill created 0 faces at {plane_co} from {len(cut_edges)} edges"
    n_target = Vector(plane_no).normalized()
    d = 0.0004
    corner_uvs = [
        Vector((stone_uv.x - d, stone_uv.y - d)),
        Vector((stone_uv.x + d, stone_uv.y - d)),
        Vector((stone_uv.x + d, stone_uv.y + d)),
    ]
    for f in cap_faces:
        f.normal_update()
        if f.normal.dot(n_target) < 0.0:
            f.normal_flip()
        f.material_index = 0
        for k, loop in enumerate(f.loops):
            loop[uv_layer].uv = corner_uvs[k % 3]
    return len(cap_faces)


def trim_join_ends(obj, code, mode):
    """Slice rounded loaf ends into razor-flush vertical join planes."""
    mesh = obj.data
    stone_uv = sample_stone_uv(obj, z_lo=0.30, z_hi=2.20, lum_lo=0.72, lum_hi=0.92)

    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.verts.ensure_lookup_table()
    bm.edges.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    uv_layer = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")

    if mode == "single_front":
        caps_l = _bisect_and_cap(bm, uv_layer, (-3.82, 0.0, 0.0), (-1.0, 0.0, 0.0), stone_uv)
        caps_r = _bisect_and_cap(bm, uv_layer, (3.82, 0.0, 0.0), (1.0, 0.0, 0.0), stone_uv)
        open_bnd = sum(1 for e in bm.edges if e.is_boundary)
        assert open_bnd == 0, f"{code}: {open_bnd} open boundary edges remain after slicing!"
        bm.to_mesh(mesh)
        bm.free()
        mesh.transform(Matrix.Diagonal((8.00 / 7.64, 1.0, 1.0, 1.0)))
        mesh.update()
        print(f"JOIN_ENDS_SLICED {code} (single_front): caps_l={caps_l}, caps_r={caps_r}, open_bnd={open_bnd}")
    else:
        caps_x = _bisect_and_cap(bm, uv_layer, (-2.34, 0.0, 0.0), (-1.0, 0.0, 0.0), stone_uv)
        caps_y = _bisect_and_cap(bm, uv_layer, (0.0, 2.34, 0.0), (0.0, 1.0, 0.0), stone_uv)
        bm.verts.ensure_lookup_table()
        for v in bm.verts:
            if v.co.x <= -2.338:
                v.co.x = -2.50
            if v.co.y >= 2.338:
                v.co.y = 2.50
        open_bnd = sum(1 for e in bm.edges if e.is_boundary)
        assert open_bnd == 0, f"{code}: {open_bnd} open boundary edges remain after slicing!"
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        print(f"JOIN_ENDS_SLICED {code} (corner_outer): caps_x={caps_x}, caps_y={caps_y}, open_bnd={open_bnd}")

    # Re-lock exact [0.00, 4.60] Z bounds after decimate/bisect
    zs = [v.co.z for v in mesh.vertices]
    z0, z1 = min(zs), max(zs)
    mesh.transform(Matrix.Translation((0.0, 0.0, -z0)))
    mesh.transform(Matrix.Diagonal((1.0, 1.0, 4.60 / max(z1 - z0, 1e-5), 1.0)))
    mesh.update()


def sample_stone_uv(obj, z_lo=0.30, z_hi=2.20, lum_lo=0.18, lum_hi=0.68):
    mesh = obj.data
    uv_layer = mesh.uv_layers.active
    if not uv_layer:
        return Vector((0.5, 0.5))
    im = _get_base_color_image(obj)
    if not im:
        return Vector((0.5, 0.5))

    w, h = im.size
    px = [0.0] * len(im.pixels)
    im.pixels.foreach_get(px)

    cands = []
    for p in mesh.polygons:
        c = p.center
        if not (z_lo <= c.z <= z_hi and abs(p.normal.z) < 0.45):
            continue
        lis = p.loop_indices
        if not lis:
            continue
        u = sum(uv_layer.data[li].uv.x for li in lis) / len(lis)
        v = sum(uv_layer.data[li].uv.y for li in lis) / len(lis)
        u_mod, v_mod = u % 1.0, v % 1.0
        ix = max(0, min(w - 1, int(u_mod * w)))
        iy = max(0, min(h - 1, int(v_mod * h)))
        idx = (iy * w + ix) * 4
        r, g, b = px[idx], px[idx + 1], px[idx + 2]
        lum = 0.299 * r + 0.587 * g + 0.114 * b
        cands.append((lum, Vector((u_mod, v_mod))))

    pool = [(lum, uv) for lum, uv in cands if lum_lo <= lum <= lum_hi] or cands
    if not pool:
        return Vector((0.5, 0.5))

    lums = sorted(lum for lum, _ in pool)
    med = lums[len(lums) // 2]
    chosen = min(pool, key=lambda item: abs(item[0] - med))[1]
    return Vector((max(0.01, min(0.99, chosen.x)), max(0.01, min(0.99, chosen.y))))


def widen_coping_keep_batter(obj, code, mode, target_coping=4.40):
    """Widen flat top coping & plumb back to target_coping while preserving the front batter."""
    mesh = obj.data
    base_coping = 2.50 - (-0.32)
    stretch = target_coping / base_coping
    delta = 0.5 * (target_coping - base_coping)

    for v in mesh.vertices:
        if v.co.y > -0.32:
            v.co.y = -0.32 + (v.co.y + 0.32) * stretch
        if mode != "single_front" and v.co.x < 0.32:
            v.co.x = 0.32 - (0.32 - v.co.x) * stretch

    if mode == "single_front":
        mesh.transform(Matrix.Translation((0.0, -delta, 0.0)))
    else:
        mesh.transform(Matrix.Translation((delta, -delta, 0.0)))
    mesh.update()

    bm = bmesh.new()
    bm.from_mesh(mesh)
    open_bnd = sum(1 for e in bm.edges if e.is_boundary)
    bm.free()
    assert open_bnd == 0, f"{code}: {open_bnd} open boundary edges after widening!"

    xs = [v.co.x for v in mesh.vertices]
    ys = [v.co.y for v in mesh.vertices]
    top_v = [v.co for v in mesh.vertices if v.co.z >= 4.45]
    top_y = (min(c.y for c in top_v), max(c.y for c in top_v))
    expected_depth = 5.00 + (target_coping - base_coping)
    assert abs((max(ys) - min(ys)) - expected_depth) < 0.06, (
        f"{code}: unexpected Y depth {max(ys) - min(ys):.3f} != {expected_depth:.3f}"
    )
    if mode == "single_front":
        assert abs(min(xs) + 4.00) < 0.03 and abs(max(xs) - 4.00) < 0.03
    else:
        assert abs((max(xs) - min(xs)) - expected_depth) < 0.06
    print(
        f"WIDENED_COPING {code} ({mode}): "
        f"X=[{min(xs):.3f}, {max(xs):.3f}] Y=[{min(ys):.3f}, {max(ys):.3f}] "
        f"top_Y=[{top_y[0]:.3f}, {top_y[1]:.3f}]"
    )


def _tile_value_noise(rng, grid_n, out_n):
    """Periodic bilinear value noise in [-1, 1] wrapping smoothly across U and V."""
    g = rng.uniform(-1.0, 1.0, (grid_n, grid_n)).astype(np.float32)
    coords = np.linspace(0.0, float(grid_n), out_n, endpoint=False, dtype=np.float32)
    x0 = np.floor(coords).astype(np.int32) % grid_n
    x1 = (x0 + 1) % grid_n
    fx = coords - np.floor(coords)
    fx = fx * fx * (3.0 - 2.0 * fx)
    y0, y1, fy = x0[:, None], x1[:, None], fx[:, None]
    v00 = g[y0, x0[None, :]]
    v10 = g[y0, x1[None, :]]
    v01 = g[y1, x0[None, :]]
    v11 = g[y1, x1[None, :]]
    top = v00 * (1.0 - fx[None, :]) + v10 * fx[None, :]
    bot = v01 * (1.0 - fx[None, :]) + v11 * fx[None, :]
    return top * (1.0 - fy) + bot * fy


def _load_repo_texture_array(rel_path):
    """Load an image under ROOT via Blender and return (H, W, 3) float32 array in [0, 1]."""
    full_path = os.path.join(ROOT, rel_path)
    assert os.path.exists(full_path), f"Missing repo texture: {full_path}"
    im = bpy.data.images.load(full_path, check_existing=False)
    w, h = im.size
    px = np.empty(w * h * 4, dtype=np.float32)
    im.pixels.foreach_get(px)
    arr = px.reshape(h, w, 4)[..., :3].copy()
    bpy.data.images.remove(im)
    return arr


def _create_shikkui_material(size=2048):
    """Synthesize a 2K Midjourney-backed shikkui plaster PBR material (BaseColor + Normal + MR)."""
    rng = np.random.default_rng(20261202)
    broad_noise = _tile_value_noise(rng, 6, size)
    mottle_noise = 0.65 * _tile_value_noise(rng, 14, size) + 0.35 * _tile_value_noise(rng, 36, size)

    # Load repo painted Midjourney textures (bottom-to-top row order matching Blender pixels)
    shk_bc = _load_repo_texture_array("assets/textures/shikkui_plaster.png")      # 1024x1024
    shk_nm = _load_repo_texture_array("assets/textures/shikkui_plaster_normal.png")
    ash_bc = _load_repo_texture_array("assets/textures/ashlar_terrace_stone.png") # 2048x2048
    ash_nm = _load_repo_texture_array("assets/textures/ashlar_terrace_stone_normal.png")

    u = (np.arange(size, dtype=np.float32) + 0.5) / size
    v = (np.arange(size, dtype=np.float32) + 0.5) / size
    vv = np.broadcast_to(v[:, None], (size, size))

    # Build 2048x2048 non-repeating shikkui plaster (smoothly crossfades to 180-deg rotated
    # seamless patch across the right half so an 8 m wall bay never shows twin ovals)
    sh_h, sh_w, _ = shk_bc.shape
    tile_a_bc = np.tile(shk_bc, (size // sh_h + 1, size // sh_w + 1, 1))[:size, :size, :]
    tile_a_nm = np.tile(shk_nm, (size // sh_h + 1, size // sh_w + 1, 1))[:size, :size, :]

    alt_bc = np.roll(shk_bc[::-1, ::-1, :], shift=(370, 512), axis=(0, 1))
    alt_nm_raw = np.roll(shk_nm[::-1, ::-1, :], shift=(370, 512), axis=(0, 1))
    tile_b_bc = np.tile(alt_bc, (size // sh_h + 1, size // sh_w + 1, 1))[:size, :size, :]
    tile_b_nm = np.tile(alt_nm_raw, (size // sh_h + 1, size // sh_w + 1, 1))[:size, :size, :]

    # Periodic horizontal mix weight (0 at u=0 and u=1 so bay-to-bay seams remain 100% continuous)
    alt_w = np.clip(0.5 - 0.5 * np.cos(2.0 * np.pi * u) + broad_noise * 0.25, 0.0, 1.0)
    alt_w = alt_w * alt_w * (3.0 - 2.0 * alt_w)

    shk_tiled_bc = tile_a_bc * (1.0 - alt_w[..., None]) + tile_b_bc * alt_w[..., None]
    nm_a_x = (tile_a_nm[..., 0] - 0.5) * 2.0
    nm_a_y = (tile_a_nm[..., 1] - 0.5) * 2.0
    # 180-deg image rotation negates both X and Y tangent-space derivatives
    nm_b_x = -(tile_b_nm[..., 0] - 0.5) * 2.0
    nm_b_y = -(tile_b_nm[..., 1] - 0.5) * 2.0
    raw_nx = nm_a_x * (1.0 - alt_w) + nm_b_x * alt_w
    raw_ny = nm_a_y * (1.0 - alt_w) + nm_b_y * alt_w

    p_luma = (
        0.299 * shk_tiled_bc[..., 0]
        + 0.587 * shk_tiled_bc[..., 1]
        + 0.114 * shk_tiled_bc[..., 2]
    )
    p_dev = p_luma - float(p_luma.mean())

    # Base shikkui white lime plaster across V in [0.12, 0.68] (isotropic 8.0m x 4.4m wall)
    plaster_l = 0.845 + p_dev * 1.45 + broad_noise * 0.028

    # Subtle underlying 5-course stone pillowing beneath hand-troweled lime mortar
    course_phase = ((vv - 0.12) / 0.56) * 5.0 * 2.0 * np.pi
    plaster_l = plaster_l + 0.012 * np.sin(course_phase)

    # Rain-runoff streaks descending from coping overhang (V = 0.68 down to 0.48)
    g1d_a = rng.uniform(-1.0, 1.0, 48).astype(np.float32)
    g1d_b = rng.uniform(-1.0, 1.0, 112).astype(np.float32)
    def interp_1d(g):
        n = len(g)
        coords = u * n
        i0 = np.floor(coords).astype(np.int32) % n
        i1 = (i0 + 1) % n
        fx = coords - np.floor(coords)
        fx = fx * fx * (3.0 - 2.0 * fx)
        return g[i0] * (1.0 - fx) + g[i1] * fx
    streak_signal = np.clip(0.60 * interp_1d(g1d_a) + 0.40 * interp_1d(g1d_b), 0.0, 1.0)
    rain_fade = np.clip((vv - 0.48) / 0.20, 0.0, 1.0) ** 2
    plaster_l = plaster_l - 0.085 * rain_fade * streak_signal[None, :]
    # Crisp shadow AO directly under projecting limestone coping soffit
    eave_ao = np.clip((vv - 0.655) / 0.025, 0.0, 1.0)
    plaster_l = plaster_l - 0.090 * eave_ao

    # Earth-splash & dampness patina rising above base plinth (V = 0.12..0.24)
    damp_t = np.clip((0.24 - vv) / 0.12, 0.0, 1.0)
    damp_mask = damp_t * np.clip(0.60 + 0.40 * mottle_noise, 0.25, 1.0)
    plaster_l = plaster_l - 0.085 * (damp_mask ** 1.2)

    # Tint: bright Crane ivory on crests, subtly warmer buff inside troweled hollows
    hollow_w = np.clip((0.845 - plaster_l) / 0.14, 0.0, 1.0)
    tint_r = 1.010 * (1.0 - hollow_w) + 1.015 * hollow_w
    tint_g = 1.000 * (1.0 - hollow_w) + 0.995 * hollow_w
    tint_b = 0.968 * (1.0 - hollow_w) + 0.950 * hollow_w
    rgb = np.stack([plaster_l * tint_r, plaster_l * tint_g, plaster_l * tint_b], axis=-1)
    rgb = np.clip(rgb, 0.42, 0.905)

    # Helper to color-grade ashlar stone bands
    ah, aw, _ = ash_bc.shape
    ash_tiled_bc = np.tile(ash_bc, (size // ah + 1, size // aw + 1, 1))[:size, :size, :]
    ash_tiled_nm = np.tile(ash_nm, (size // ah + 1, size // aw + 1, 1))[:size, :size, :]
    a_luma = (
        0.299 * ash_tiled_bc[..., 0:1]
        + 0.587 * ash_tiled_bc[..., 1:2]
        + 0.114 * ash_tiled_bc[..., 2:3]
    )
    ash_desat = a_luma + (ash_tiled_bc - a_luma) * 0.22

    # Zone 1: V < 0.12 kiso-ishi pale granite plinth & skirt
    plinth_mask = vv < 0.12
    plinth_rgb = np.clip(
        (0.75 + (ash_desat - 0.55) * 0.42) * np.array([1.01, 1.00, 0.96], dtype=np.float32),
        0.38,
        0.85,
    )
    rgb = np.where(plinth_mask[..., None], plinth_rgb, rgb)

    # Zone 3: 0.68 <= V < 0.96 pale dressed limestone coping, cornice & weep frame
    coping_mask = (vv >= 0.68) & (vv < 0.96)
    coping_rgb = np.clip(
        (0.79 + (ash_desat - 0.55) * 0.40) * np.array([1.01, 1.00, 0.965], dtype=np.float32),
        0.45,
        0.89,
    )
    rgb = np.where(coping_mask[..., None], coping_rgb, rgb)

    # Zone 4: V >= 0.96 recessed dark bronze/slate weep-hole sleeve
    weep_mask = vv >= 0.96
    weep_l = 0.370 + p_dev * 0.18
    weep_rgb = np.stack([weep_l * 1.00, weep_l * 0.97, weep_l * 0.89], axis=-1)
    rgb = np.where(weep_mask[..., None], np.clip(weep_rgb, 0.25, 0.55), rgb)

    # Normal map (2048x2048): boosted shikkui trowel + subtle pillowing vs ashlar stone zones
    grad_x = np.roll(p_dev, -1, axis=1) - np.roll(p_dev, 1, axis=1)
    grad_y = np.roll(p_dev, -1, axis=0) - np.roll(p_dev, 1, axis=0)
    sh_nx = raw_nx * 2.4 + (-grad_x * 1.15)
    sh_ny = (
        raw_ny * 2.4
        + (-grad_y * 1.15)
        + 0.035 * np.cos(course_phase)
    )
    sh_nx = np.clip(sh_nx, -0.65, 0.65)
    sh_ny = np.clip(sh_ny, -0.65, 0.65)
    sh_nz = np.sqrt(np.clip(1.0 - sh_nx * sh_nx - sh_ny * sh_ny, 0.05, 1.0))
    n_plaster = np.stack([0.5 + 0.5 * sh_nx, 0.5 + 0.5 * sh_ny, 0.5 + 0.5 * sh_nz], axis=-1)

    stone_gain = np.where(plinth_mask, 1.35, 1.25)
    st_nx = np.clip((ash_tiled_nm[..., 0] - 0.5) * 2.0 * stone_gain, -0.65, 0.65)
    st_ny = np.clip((ash_tiled_nm[..., 1] - 0.5) * 2.0 * stone_gain, -0.65, 0.65)
    st_nz = np.sqrt(np.clip(1.0 - st_nx * st_nx - st_ny * st_ny, 0.05, 1.0))
    n_stone = np.stack([0.5 + 0.5 * st_nx, 0.5 + 0.5 * st_ny, 0.5 + 0.5 * st_nz], axis=-1)

    n_flat = np.broadcast_to(np.array([0.5, 0.5, 1.0], dtype=np.float32), (size, size, 3))
    n_rgb = np.where(
        weep_mask[..., None],
        n_flat,
        np.where((plinth_mask | coping_mask)[..., None], n_stone, n_plaster),
    )

    # MetallicRoughness (G=roughness, B=metallic)
    plaster_rough = np.clip(0.84 - p_dev * 0.95 + damp_t * 0.05, 0.72, 0.95)
    rough = np.where(
        weep_mask,
        0.66,
        np.where(plinth_mask | coping_mask, 0.86 + p_dev * 0.12, plaster_rough),
    )
    rough = np.clip(rough, 0.05, 0.98)
    metal = np.where(weep_mask, 0.20, 0.0).astype(np.float32)
    mr_rgb = np.stack([np.ones_like(rough), rough, metal], axis=-1)

    def make_img(name, arr_rgb, colorspace):
        im = bpy.data.images.new(name, width=size, height=size, alpha=True)
        im.colorspace_settings.name = colorspace
        rgba = np.ones((size, size, 4), dtype=np.float32)
        rgba[..., :3] = arr_rgb
        im.pixels.foreach_set(rgba.ravel())
        im.update()
        im.pack()
        return im

    im_bc = make_img("shikkui_base_color", rgb, "sRGB")
    im_nm = make_img("shikkui_normal", n_rgb, "Non-Color")
    im_mr = make_img("shikkui_mr", mr_rgb, "Non-Color")

    mat = bpy.data.materials.new("tsuma_shikkui_plaster")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tex_bc = nt.nodes.new("ShaderNodeTexImage")
    tex_bc.image = im_bc
    nt.links.new(tex_bc.outputs["Color"], bsdf.inputs["Base Color"])

    tex_mr = nt.nodes.new("ShaderNodeTexImage")
    tex_mr.image = im_mr
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tex_mr.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])

    tex_nm = nt.nodes.new("ShaderNodeTexImage")
    tex_nm.image = im_nm
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nmap.inputs["Strength"].default_value = 1.0
    nt.links.new(tex_nm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def _add_uv_quad(bm, uv_layer, coords_3d, uvs_2d):
    verts = [bm.verts.new(c) for c in coords_3d]
    face = bm.faces.new(verts)
    face.material_index = 0
    for loop, uv in zip(face.loops, uvs_2d):
        loop[uv_layer].uv = uv
    return face


def build_shikkui_plaster_piece(code, mode):
    """Build clean beveled 2K shikkui plaster masonry wall matching G07 envelope."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    has_weep = code == "rw02_straight_b"
    # Profile (offset_out, z): -Y front = -offset_out, +X right = +offset_out
    # Plaster batter runs linearly from (-3.12, 0.36) to (-1.23, 4.34).
    z_a, z_b = 0.36, 4.34
    y_a, y_b = -3.12, -1.23

    def plaster_y(z):
        t = (z - z_a) / (z_b - z_a)
        return y_a + t * (y_b - y_a)

    # Isotropic V zones for 2048x2048 map:
    # plinth=[0.02,0.11], plaster=[0.13,0.67], cornice=[0.69,0.74], top coping=[0.74,0.95]
    def plaster_v(z):
        t = (z - z_a) / (z_b - z_a)
        return 0.13 + t * (0.67 - 0.13)

    if mode == "single_front":
        xs = [-4.00, 0.78, 0.85, 1.45, 1.52, 4.00] if has_weep else [-4.00, 4.00]
        zb = [0.36, 1.38, 1.45, 1.95, 2.02, 4.34] if has_weep else [0.36, 4.34]

        for xi in range(len(xs) - 1):
            x0, x1 = xs[xi], xs[xi + 1]
            u0, u1 = (x0 + 4.00) / 8.00, (x1 + 4.00) / 8.00

            bands = [
                (-3.29, 0.00, -3.16, 0.36, 0.02, 0.11),
                (-3.16, 0.36, -3.12, 0.36, 0.10, 0.12),
            ]
            for ya, za, yb, zb_i, v0, v1 in bands:
                _add_uv_quad(
                    bm, uv_layer,
                    [(x0, ya, za), (x1, ya, za), (x1, yb, zb_i), (x0, yb, zb_i)],
                    [(u0, v0), (u1, v0), (u1, v1), (u0, v1)],
                )

            for zi in range(len(zb) - 1):
                z0, z1 = zb[zi], zb[zi + 1]
                yf0, yf1 = plaster_y(z0), plaster_y(z1)
                v0, v1 = plaster_v(z0), plaster_v(z1)
                in_collar_x = has_weep and 1 <= xi <= 3
                in_collar_z = has_weep and 1 <= zi <= 3
                if has_weep and xi == 2 and zi == 2:
                    yc0, yc1 = yf0 - 0.035, yf1 - 0.035
                    y_back = yf1 + 0.30
                    _add_uv_quad(
                        bm, uv_layer,
                        [(x0, y_back, z0), (x1, y_back, z0), (x1, y_back, z1), (x0, y_back, z1)],
                        [(u0, 0.97), (u1, 0.97), (u1, 0.99), (u0, 0.99)],
                    )
                    _add_uv_quad(
                        bm, uv_layer,
                        [(x0, yc0, z0), (x1, yc0, z0), (x1, y_back, z0), (x0, y_back, z0)],
                        [(u0, 0.97), (u1, 0.97), (u1, 0.99), (u0, 0.99)],
                    )
                    _add_uv_quad(
                        bm, uv_layer,
                        [(x0, y_back, z1), (x1, y_back, z1), (x1, yc1, z1), (x0, yc1, z1)],
                        [(u0, 0.97), (u1, 0.97), (u1, 0.99), (u0, 0.99)],
                    )
                    _add_uv_quad(
                        bm, uv_layer,
                        [(x0, yc0, z0), (x0, y_back, z0), (x0, y_back, z1), (x0, yc1, z1)],
                        [(u0, 0.97), (u1, 0.97), (u1, 0.99), (u0, 0.99)],
                    )
                    _add_uv_quad(
                        bm, uv_layer,
                        [(x1, y_back, z0), (x1, yc0, z0), (x1, yc1, z1), (x1, y_back, z1)],
                        [(u0, 0.97), (u1, 0.97), (u1, 0.99), (u0, 0.99)],
                    )
                elif in_collar_x and in_collar_z:
                    # Proud 0.035 m carved pale-limestone collar around the weep hole
                    yc0, yc1 = yf0 - 0.035, yf1 - 0.035
                    cv0 = 0.71 + 0.07 * ((z0 - 1.38) / (2.02 - 1.38))
                    cv1 = 0.71 + 0.07 * ((z1 - 1.38) / (2.02 - 1.38))
                    _add_uv_quad(
                        bm, uv_layer,
                        [(x0, yc0, z0), (x1, yc0, z0), (x1, yc1, z1), (x0, yc1, z1)],
                        [(u0, cv0), (u1, cv0), (u1, cv1), (u0, cv1)],
                    )
                    if zi == 1:
                        _add_uv_quad(
                            bm, uv_layer,
                            [(x0, yf0, z0), (x1, yf0, z0), (x1, yc0, z0), (x0, yc0, z0)],
                            [(u0, 0.71), (u1, 0.71), (u1, 0.74), (u0, 0.74)],
                        )
                    if zi == 3:
                        _add_uv_quad(
                            bm, uv_layer,
                            [(x0, yc1, z1), (x1, yc1, z1), (x1, yf1, z1), (x0, yf1, z1)],
                            [(u0, 0.74), (u1, 0.74), (u1, 0.77), (u0, 0.77)],
                        )
                    if xi == 1:
                        _add_uv_quad(
                            bm, uv_layer,
                            [(x0, yf0, z0), (x0, yc0, z0), (x0, yc1, z1), (x0, yf1, z1)],
                            [(u0, 0.71), (u1, 0.71), (u1, 0.77), (u0, 0.77)],
                        )
                    if xi == 3:
                        _add_uv_quad(
                            bm, uv_layer,
                            [(x1, yc0, z0), (x1, yf0, z0), (x1, yf1, z1), (x1, yc1, z1)],
                            [(u0, 0.71), (u1, 0.71), (u1, 0.77), (u0, 0.77)],
                        )
                else:
                    _add_uv_quad(
                        bm, uv_layer,
                        [(x0, yf0, z0), (x1, yf0, z0), (x1, yf1, z1), (x0, yf1, z1)],
                        [(u0, v0), (u1, v0), (u1, v1), (u0, v1)],
                    )

            upper_bands = [
                (-1.23, 4.34, -1.27, 4.34, 0.69, 0.70),
                (-1.27, 4.34, -1.11, 4.60, 0.70, 0.74),
                (-1.11, 4.60,  3.29, 4.60, 0.74, 0.95),
                ( 3.29, 4.60,  3.29, 4.34, 0.67, 0.63),
            ]
            for zi in range(len(zb) - 1, 0, -1):
                z_hi, z_lo = zb[zi], zb[zi - 1]
                upper_bands.append(
                    (3.29, z_hi, 3.29, z_lo, plaster_v(z_hi), plaster_v(z_lo))
                )
            upper_bands.extend([
                ( 3.29, 0.36,  3.29, 0.00, 0.11, 0.02),
                ( 3.29, 0.00, -3.29, 0.00, 0.02, 0.06),
            ])
            for ya, za, yb, zb_i, v0, v1 in upper_bands:
                _add_uv_quad(
                    bm, uv_layer,
                    [(x0, ya, za), (x1, ya, za), (x1, yb, zb_i), (x0, yb, zb_i)],
                    [(u0, v0), (u1, v0), (u1, v1), (u0, v1)],
                )

        cap_polys = [
            [(-3.29, 0.00), (-3.16, 0.36), (3.29, 0.36), (3.29, 0.00)],
            [(-3.16, 0.36), (-3.12, 0.36), (3.29, 0.36)],
        ]
        for zi in range(len(zb) - 1):
            z0, z1 = zb[zi], zb[zi + 1]
            cap_polys.append([(plaster_y(z0), z0), (plaster_y(z1), z1), (3.29, z1), (3.29, z0)])
        cap_polys.extend([
            [(-1.23, 4.34), (-1.27, 4.34), (3.29, 4.34)],
            [(-1.27, 4.34), (-1.11, 4.60), (3.29, 4.60), (3.29, 4.34)],
        ])
        for x_end, flip in [(-4.00, True), (4.00, False)]:
            for poly in cap_polys:
                pts = [(x_end, yy, zz) for yy, zz in (reversed(poly) if flip else poly)]
                uvs = [(0.1 + 0.8 * ((yy + 3.29) / 6.58), 0.76 + 0.16 * (zz / 4.60)) for _, yy, zz in pts]
                _add_uv_quad(bm, uv_layer, pts, uvs)
    else:
        prof = [
            ( 3.29, 0.00, 0.02),
            ( 3.16, 0.36, 0.11),
            ( 3.12, 0.36, 0.13),
            ( 1.23, 4.34, 0.67),
            ( 1.27, 4.34, 0.70),
            ( 1.11, 4.60, 0.74),
        ]
        back_top = (-3.29, 3.29, 4.60)
        back_bot = (-3.29, 3.29, 0.00)

        for k in range(len(prof) - 1):
            d0, z0, v0 = prof[k]
            d1, z1, v1 = prof[k + 1]
            l0 = (-3.29, -d0, z0)
            c0 = (d0, -d0, z0)
            c1 = (d1, -d1, z1)
            l1 = (-3.29, -d1, z1)
            u_sw = (3.29 + d0) / 8.00
            _add_uv_quad(bm, uv_layer, [l0, c0, c1, l1], [(0.0, v0), (u_sw, v0), (u_sw, v1), (0.0, v1)])
            r0 = (d0, 3.29, z0)
            r1 = (d1, 3.29, z1)
            u_se = u_sw + (d0 + 3.29) / 8.00
            _add_uv_quad(
                bm, uv_layer, [c0, r0, r1, c1], [(u_sw, v0), (u_se, v0), (u_se, v1), (u_sw, v1)]
            )

        _add_uv_quad(
            bm, uv_layer,
            [(-3.29, -1.11, 4.60), (1.11, -1.11, 4.60), (1.11, 3.29, 4.60), back_top],
            [(0.0, 0.74), (0.55, 0.74), (0.55, 0.95), (0.0, 0.95)],
        )
        _add_uv_quad(
            bm, uv_layer,
            [back_bot, (3.29, 3.29, 0.00), (3.29, -3.29, 0.00), (-3.29, -3.29, 0.00)],
            [(0.0, 0.02), (0.82, 0.02), (0.82, 0.08), (0.0, 0.08)],
        )
        cap_dz = [
            [(3.29, 0.00), (3.16, 0.36), (-3.29, 0.36), (-3.29, 0.00)],
            [(3.16, 0.36), (3.12, 0.36), (-3.29, 0.36)],
            [(3.12, 0.36), (1.23, 4.34), (-3.29, 4.34), (-3.29, 0.36)],
            [(1.23, 4.34), (1.27, 4.34), (-3.29, 4.34)],
            [(1.27, 4.34), (1.11, 4.60), (-3.29, 4.60), (-3.29, 4.34)],
        ]
        for poly in cap_dz:
            pts_x = [(-3.29, -dd, zz) for dd, zz in reversed(poly)]
            uvs_x = [(0.1 + 0.8 * ((3.29 - dd) / 6.58), 0.76 + 0.16 * (zz / 4.60)) for dd, zz in reversed(poly)]
            _add_uv_quad(bm, uv_layer, pts_x, uvs_x)
            pts_y = [(dd, 3.29, zz) for dd, zz in poly]
            uvs_y = [(0.1 + 0.8 * ((dd + 3.29) / 6.58), 0.76 + 0.16 * (zz / 4.60)) for dd, zz in poly]
            _add_uv_quad(bm, uv_layer, pts_y, uvs_y)

    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-4)
    if mode != "single_front":
        miter_edges = [
            e for e in bm.edges
            if abs(e.verts[0].co.x + e.verts[0].co.y) < 1e-3
            and abs(e.verts[1].co.x + e.verts[1].co.y) < 1e-3
            and e.verts[0].co.x > 0.5
            and e.verts[1].co.x > 0.5
        ]
        if miter_edges:
            bmesh.ops.bevel(
                bm,
                geom=miter_edges,
                offset=0.055,
                offset_type="OFFSET",
                segments=1,
                profile=0.5,
                affect="EDGES",
                clamp_overlap=True,
            )

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    open_bnd = sum(1 for e in bm.edges if e.is_boundary)
    assert open_bnd == 0, f"{code}: {open_bnd} open boundary edges on shikkui mesh!"

    mesh = bpy.data.meshes.new(code)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()

    obj = bpy.data.objects.new(code, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.data.materials.append(_create_shikkui_material(size=2048))

    add_retaining_skirt(obj, code, skirt_depth=1.80, tuck=0.06, forced_uv=Vector((0.50, 0.06)))
    apply_clean_normals(obj, code)

    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    bbox = (max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))
    z_range = (min(zs), max(zs))
    retreats = measure_retreats(obj.data)
    print(
        f"SHIKKUI_READY {code}: tris={tris}, verts={len(obj.data.vertices)}, mats={len(obj.data.materials)}, "
        f"bbox=({bbox[0]:.2f}, {bbox[1]:.2f}, {bbox[2]:.2f}), z_range=[{z_range[0]:.2f}, {z_range[1]:.2f}]"
    )
    return obj, bbox, z_range, tris, retreats


def add_retaining_skirt(obj, code, skirt_depth=1.80, tuck=0.06, forced_uv=None):
    """Add vertical-only below-grade granite skirt (z=-1.80..+0.02, NO top/bottom caps)."""
    mesh = obj.data
    stone_uv = forced_uv if forced_uv is not None else sample_stone_uv(
        obj, z_lo=0.30, z_hi=2.20, lum_lo=0.72, lum_hi=0.92
    )

    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    uv_layer = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")

    base_verts = [v for v in bm.verts if -0.02 <= v.co.z <= 0.35]
    if len(base_verts) < 8:
        base_verts = [v for v in bm.verts if -0.02 <= v.co.z <= 0.70]
    assert base_verts, f"{code}: no base footprint verts found for skirt!"

    xs = [v.co.x for v in base_verts]
    ys = [v.co.y for v in base_verts]
    x0, x1 = min(xs) + tuck, max(xs) - tuck
    y0, y1 = min(ys) + tuck, max(ys) - tuck
    assert x1 > x0 + 0.1 and y1 > y0 + 0.1, f"{code}: degenerate skirt box!"

    z0, z1 = -skirt_depth, 0.02
    cx, cy, cz = 0.5 * (x0 + x1), 0.5 * (y0 + y1), 0.5 * (z0 + z1)
    sx, sy, sz = x1 - x0, y1 - y0, z1 - z0
    mat = Matrix.Translation((cx, cy, cz)) @ Matrix.Diagonal((sx, sy, sz, 1.0))
    res = bmesh.ops.create_cube(bm, size=1.0, matrix=mat)
    cube_verts = set(res["verts"])
    cube_faces = [f for f in bm.faces if all(v in cube_verts for v in f.verts)]
    bmesh.ops.recalc_face_normals(bm, faces=cube_faces)
    for f in [f for f in cube_faces if abs(f.normal.z) > 0.8]:
        bm.faces.remove(f)

    d = 0.004
    corner_uvs = [
        Vector((stone_uv.x - d, stone_uv.y - d)),
        Vector((stone_uv.x + d, stone_uv.y - d)),
        Vector((stone_uv.x + d, stone_uv.y + d)),
        Vector((stone_uv.x - d, stone_uv.y + d)),
    ]
    for f in cube_faces:
        if not f.is_valid:
            continue
        f.material_index = 0
        for k, loop in enumerate(f.loops):
            loop[uv_layer].uv = corner_uvs[k % 4]

    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    print(
        f"SKIRTS_ADDED {code}: vertical-only granite skirt "
        f"x=[{x0:.3f},{x1:.3f}] y=[{y0:.3f},{y1:.3f}] z=[-{skirt_depth:.2f},+0.02], "
        f"tuck={tuck:.2f}, stone_uv=({stone_uv.x:.3f}, {stone_uv.y:.3f})"
    )


def apply_clean_normals(obj, code):
    bpy.context.view_layer.objects.active = obj
    if obj.data.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(22.0))
    wn = obj.modifiers.new("WN", "WEIGHTED_NORMAL")
    wn.mode = "FACE_AREA"
    wn.weight = 50
    wn.keep_sharp = True
    bpy.ops.object.modifier_apply(modifier=wn.name)
    obj.data.update()
    bad = sum(1 for v in obj.data.vertices if v.normal.length < 0.5)
    assert bad == 0, f"{code} has {bad} degenerate normals!"
    print(f"NORMALS_OK {code}: verts={len(obj.data.vertices)}, polys={len(obj.data.polygons)}, bad_normals=0")


def load_and_normalize(src_glb, code, target_dims, mode, style):
    resolved = maybe_decode_meshopt(src_glb)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=resolved)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    assert meshes, f"No meshes in {resolved}"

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
    obj.name = code

    strip_loose_islands_preserve_uv(obj, code, min_vert_fraction=0.05)

    raw_retreats = measure_retreats(obj.data)
    best_k, best_score = 0, -1e9
    for k in range(4):
        cand = rotate_vec_z90(raw_retreats, k)
        if mode == "single_front":
            score = cand["-Y"] - 0.5 * abs(cand["+Y"]) - 0.5 * (abs(cand["+X"]) + abs(cand["-X"]))
        else:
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
    cx, cy = 0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys))
    obj.data.transform(Matrix.Translation((-cx, -cy, -min(zs))))

    tx, ty, tz = target_dims
    obj.data.transform(Matrix.Diagonal((tx / sx, ty / sy, tz / sz, 1.0)))
    obj.data.update()

    # Exact XY recenter + Z=0 grade toe lock
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    cx, cy = 0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys))
    obj.data.transform(Matrix.Translation((-cx, -cy, -min(zs))))
    obj.data.update()

    post_retreats = measure_retreats(obj.data)
    print(
        f"BATTER_CHECK {code}: -Y={post_retreats['-Y']:.2f}m, +X={post_retreats['+X']:.2f}m, "
        f"+Y={post_retreats['+Y']:.2f}m, -X={post_retreats['-X']:.2f}m"
    )
    assert post_retreats["-Y"] > 1.50, f"{code}: front -Y batter too small ({post_retreats['-Y']:.2f}m)"
    assert abs(post_retreats["+Y"]) < 0.25, f"{code}: back +Y not plumb ({post_retreats['+Y']:.2f}m)"
    assert abs(post_retreats["-X"]) < 0.25, f"{code}: left -X not plumb ({post_retreats['-X']:.2f}m)"
    if mode == "single_front":
        assert abs(post_retreats["+X"]) < 0.25, f"{code}: right +X not plumb ({post_retreats['+X']:.2f}m)"
    else:
        assert post_retreats["+X"] > 1.50, f"{code}: outer corner +X batter too small ({post_retreats['+X']:.2f}m)"

    calibrate_wall_material(obj, code, style)
    weld_coincident_vertices(obj, code, dist=1e-4)
    decimate_clean(obj, code, ratio=0.45)
    trim_join_ends(obj, code, mode)
    poly_count = len(obj.data.polygons)
    assert 2500 <= poly_count <= 6500, f"{code}: unexpected decimated poly_count={poly_count}"

    widen_coping_keep_batter(obj, code, mode, target_coping=4.40)

    top_v = [v.co for v in obj.data.vertices if v.co.z >= 4.45]
    top_x = (min(c.x for c in top_v), max(c.x for c in top_v))
    top_y = (min(c.y for c in top_v), max(c.y for c in top_v))
    print(f"TOP_BOUNDS {code} (z>=4.45): X=[{top_x[0]:.3f}, {top_x[1]:.3f}] Y=[{top_y[0]:.3f}, {top_y[1]:.3f}]")

    add_retaining_skirt(obj, code, skirt_depth=1.80, tuck=0.06)
    apply_clean_normals(obj, code)

    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    mats = len(obj.data.materials)
    assert mats == 1, f"{code} expected 1 material, got {mats}"
    bbox = (max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))
    z_range = (min(zs), max(zs))
    print(
        f"EXPORT_READY {code}: tris={tris}, verts={len(obj.data.vertices)}, mats={mats}, "
        f"bbox=({bbox[0]:.2f}, {bbox[1]:.2f}, {bbox[2]:.2f}), z_range=[{z_range[0]:.2f}, {z_range[1]:.2f}]"
    )
    return obj, bbox, z_range, tris, post_retreats


def point_obj(o, loc, target):
    o.location = Vector(loc)
    o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()


def setup_studio_scene(dist, tgt_z):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 960
    scene.render.resolution_y = 540
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Base Contrast"

    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (0.62, 0.65, 0.70, 1.0)
    bg.inputs[1].default_value = 0.95

    tgt = Vector((0.0, 0.0, tgt_z))

    def add_light(name, ltype, loc, energy, color=(1, 1, 1), size=8.0):
        ld = bpy.data.lights.new(name, type=ltype)
        ld.energy = energy
        ld.color = color
        if ltype == "AREA":
            ld.size = size
        lo = bpy.data.objects.new(name, ld)
        scene.collection.objects.link(lo)
        point_obj(lo, loc, tgt)

    add_light("KeySun", "SUN", (dist * 0.9, -dist * 1.1, dist * 1.4), 2.8, (1.0, 0.96, 0.90))
    add_light("FillBack", "AREA", (-dist * 0.9, dist * 1.2, dist * 0.9), 420.0 * (dist / 10.0) ** 2, (0.86, 0.92, 1.0), size=dist * 0.9)
    add_light("RimSide", "AREA", (dist * 1.1, -dist * 0.7, dist * 0.9), 260.0 * (dist / 10.0) ** 2, (1.0, 0.95, 0.88), size=dist * 0.8)

    cam_d = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    scene.camera = cam
    return scene, cam


def render_pbr_studio_sheet(short_code, title, bbox, z_range, out_dir, style):
    nx, ny, _ = bbox
    above_h = z_range[1]
    horiz = max(nx, ny)
    dist = max(horiz * 1.18, above_h * 1.48)
    tgt_z = above_h * 0.46
    tgt = Vector((0.0, 0.0, tgt_z))
    scene, cam = setup_studio_scene(dist, tgt_z)

    bpy.ops.mesh.primitive_plane_add(size=max(horiz * 6.0, 50.0), location=(0.0, 0.0, 0.0))
    ground = bpy.context.active_object
    gmat = bpy.data.materials.new("TsumaEarth")
    gmat.use_nodes = True
    gbsdf = gmat.node_tree.nodes["Principled BSDF"]
    gbsdf.inputs["Base Color"].default_value = (0.34, 0.41, 0.29, 1.0)
    gbsdf.inputs["Roughness"].default_value = 0.90
    ground.data.materials.append(gmat)

    views = [
        ("front",    "Front (-Y / Battered Outer Face)", (0.0, -dist * 1.55, tgt_z + dist * 0.08), 42),
        ("back",     "Back (+Y / Structural Rear Face)", (0.0,  dist * 1.55, tgt_z + dist * 0.08), 42),
        ("front3q",  "3/4 Outer Corner (+X, -Y)",        ( dist * 1.05, -dist * 1.25, tgt_z + dist * 0.42), 42),
        ("game_iso", "High Game Iso (Z=0 Grade + Coping)", ( dist * 1.18, -dist * 1.18, tgt_z + dist * 1.02), 42),
    ]

    panel_paths = []
    for tag, label, loc, lens in views:
        point_obj(cam, loc, tgt)
        cam.data.type = "PERSP"
        cam.data.lens = lens
        p = os.path.join(out_dir, f"{short_code}_{tag}.png")
        scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        panel_paths.append((p, label))

    if short_code == "rw02" and style == "option_b_white_plaster":
        key_sun = bpy.data.objects.get("KeySun")
        if key_sun:
            point_obj(key_sun, (dist * 1.5, -dist * 0.35, dist * 0.85), tgt)
        scene.render.resolution_x = 1920
        scene.render.resolution_y = 1080
        point_obj(cam, (0.6, -5.4, 2.5), Vector((0.3, -2.2, 2.2)))
        cam.data.lens = 55
        closeup_path = os.path.join(out_dir, "rw02_plaster_closeup.png")
        scene.render.filepath = closeup_path
        bpy.ops.render.render(write_still=True)
        print(f"RENDERED_CLOSEUP {closeup_path}")

    out_png = os.path.join(out_dir, f"{short_code}_pbr_sheet.png")
    stitch_py = f"""
from PIL import Image, ImageDraw, ImageFont
panels = {panel_paths!r}
title = {title!r}
imgs = [Image.open(p).convert("RGB") for p, _ in panels]
pw, ph = imgs[0].size
pad, header_h, label_h = 12, 42, 28
W = pw * 2 + pad * 3
H = header_h + (ph + label_h) * 2 + pad * 3
canvas = Image.new("RGB", (W, H), (15, 23, 42))
draw = ImageDraw.Draw(canvas)
try:
    font = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial Bold.ttf", 18)
    f2 = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial.ttf", 14)
except OSError:
    font = ImageFont.load_default()
    f2 = font
draw.rectangle([0, 0, W, header_h], fill=(22, 32, 51))
draw.text((14, 11), title, fill=(241, 245, 249), font=font)
coords = [(0, 0), (1, 0), (0, 1), (1, 1)]
for (im, (_, lbl)), (cx, cy) in zip(zip(imgs, panels), coords):
    x0 = pad + cx * (pw + pad)
    y0 = header_h + pad + cy * (ph + label_h + pad)
    draw.rectangle([x0, y0, x0 + pw, y0 + label_h], fill=(30, 41, 59))
    draw.text((x0 + 10, y0 + 6), lbl, fill=(226, 232, 240), font=f2)
    canvas.paste(im, (x0, y0 + label_h))
canvas.save({out_png!r})
print("STITCHED", {out_png!r})
"""
    subprocess.run(["python3", "-c", stitch_py], check=True)
    return out_png


SPECS = [
    (
        "rw01",
        "rw01_straight_a",
        "rw01_straight_a_pbr.glb",
        "tsuma_ishigaki_straight_a.glb",
        "tsuma_shikkui_straight_a.glb",
        (8.00, 5.00, 4.60),
        "single_front",
        "RW-01 Straight Base A (8.00 x 6.58 x 4.60 m, 4.40 m coping)",
    ),
    (
        "rw02",
        "rw02_straight_b",
        "rw02_straight_b_pbr.glb",
        "tsuma_ishigaki_straight_b.glb",
        "tsuma_shikkui_straight_b.glb",
        (8.00, 5.00, 4.60),
        "single_front",
        "RW-02 Straight Base B w/ Weep (8.00 x 6.58 x 4.60 m, 4.40 m coping)",
    ),
    (
        "rw03",
        "rw03_corner_outer",
        "rw03_corner_outer_pbr.glb",
        "tsuma_ishigaki_corner_outer.glb",
        "tsuma_shikkui_corner_outer.glb",
        (5.00, 5.00, 4.60),
        "corner_outer",
        "RW-03 Outer Corner Bastion (6.58 x 6.58 x 4.60 m, 4.40 m coping)",
    ),
]


def build_kit_style(style, out_dir):
    os.makedirs(out_dir, exist_ok=True)
    summary = {}
    for short_code, code, src_name, stone_glb, shikkui_glb, dims, mode, title in SPECS:
        if style == "option_b_white_plaster":
            out_glb = shikkui_glb
            obj, bbox, z_range, tris, retreats = build_shikkui_plaster_piece(code, mode)
        else:
            out_glb = stone_glb
            src = os.path.join(COMP, src_name)
            assert os.path.exists(src), f"Missing Stage 2B PBR source: {src}"
            obj, bbox, z_range, tris, retreats = load_and_normalize(
                src, code, dims, mode, style
            )
        dst = os.path.join(ASSETS, out_glb)
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.export_scene.gltf(
            filepath=dst,
            export_format="GLB",
            use_selection=True,
            export_yup=True,
            export_apply=True,
            export_normals=True,
            export_tangents=False,
            export_texcoords=True,
            export_materials="EXPORT",
            export_image_format="AUTO",
        )
        ext_used, glb_mats, sz, sz_mb = verify_glb(dst)
        print(
            f"EXPORTED {out_glb} ({style}): {sz} B ({sz_mb:.2f} MB), tris={tris}, "
            f"glb_mats={glb_mats}, ext_req=[], ext_used={ext_used}"
        )
        sheet_path = render_pbr_studio_sheet(
            short_code, f"{title} [{style}]", bbox, z_range, out_dir, style
        )
        summary[short_code] = {
            "style": style,
            "out_glb": dst,
            "bytes": sz,
            "mb": round(sz_mb, 3),
            "tris": tris,
            "verts": len(obj.data.vertices),
            "mats": glb_mats,
            "ext_req": [],
            "ext_used": ext_used,
            "bbox_m": [round(x, 3) for x in bbox],
            "z_range_m": [round(x, 3) for x in z_range],
            "retreats_m": {k: round(v, 3) for k, v in retreats.items()},
            "studio_sheet": sheet_path,
        }

    with open(os.path.join(out_dir, "ishigaki_assembly_metrics.json"), "w", encoding="utf-8") as f:
        json.dump(summary, f, indent=2)
    print(f"ALL G07 RETAINING ({style}) NORMALIZATION & STUDIO RENDERS COMPLETE")


def main():
    args = parse_args()
    os.makedirs(ASSETS, exist_ok=True)
    if args.style == "both":
        for st in ["option_a_white_stone", "option_b_white_plaster"]:
            build_kit_style(st, os.path.join(args.out_dir, st))
    else:
        build_kit_style(args.style, args.out_dir)


if __name__ == "__main__":
    main()
