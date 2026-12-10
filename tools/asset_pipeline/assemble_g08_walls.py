"""Assemble, normalize, miter, skirt, verify, and studio-render Amaterasu Phase 2 wall-top GLBs.

Run with:
    /opt/homebrew/bin/blender -b --python tools/asset_pipeline/assemble_g08_walls.py -- --assembly-check w1_01_gallery_straight ...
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
import numpy as np

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
COMP = os.path.join(ROOT, "tools/asset_pipeline/work/g08_walls_components")
ASSETS = os.path.join(ROOT, "assets/models")
OUT_DIR = "/tmp/tsuma_g08_walls_pbr"
TEX_DIR = os.path.join(OUT_DIR, "_tex")
os.makedirs(OUT_DIR, exist_ok=True)
os.makedirs(TEX_DIR, exist_ok=True)
os.makedirs(ASSETS, exist_ok=True)
_CALIBRATED_TEX_PATHS = {}

# (slug, out_glb, dims=(tx, ty, tz), z_rot_deg, body_mode, trim_mode, skirt_mode, label)
SPECS = [
    ("w1_01_gallery_straight", "tsuma_w1_01_gallery_straight.glb", (8.00, 4.40, 4.40), -90.0, "depth_wall", "both", "coping_06", "W1-01 Gallery Straight (8.0x4.4x4.4m)"),
    ("w1_02_gallery_doorway", "tsuma_w1_02_gallery_doorway.glb", (8.00, 4.40, 4.40), 90.0, "derived_l1_doorway", "none", "coping_06", "W1-02 Gallery Doorway (8.0x4.4x4.4m)"),
    ("w1_03_gallery_corner", "tsuma_w1_03_gallery_corner.glb", (6.00, 6.00, 4.40), 0.0, "miter_l1", "none", "coping_06_corner", "W1-03 Gallery Corner Miter (4.4m wall)"),
    ("w1_04_gallery_endcap", "tsuma_w1_04_gallery_endcap.glb", (4.00, 4.40, 4.40), 0.0, "derived_l1_endcap", "none", "coping_06", "W1-04 Gallery Endcap (4.0x4.4x4.4m)"),
    ("w1_05_sw_gatehouse", "tsuma_w1_05_sw_gatehouse.glb", (7.20, 4.40, 6.95), -90.0, "derived_l1_gatehouse_sw", "none", "coping_06", "W1-05 SW Gatehouse 2-Tier (7.2x4.4x6.95m)"),
    ("w1_06_nw_mid_gate", "tsuma_w1_06_nw_mid_gate.glb", (9.00, 4.40, 7.20), -90.0, "derived_l1_gatehouse_nw", "none", "coping_06", "W1-06 NW Mid Gate 2-Tier (9.0x4.4x7.20m)"),
    ("w1_07_nw_belfry_gate", "tsuma_w1_07_nw_belfry_gate.glb", (9.00, 9.00, 9.80), 90.0, "square_pier", "none", "ground_140", "W1-07 NW Belfry Gate (9.0x9.0x10.9m)"),
    ("w1_08_east_portal_gate", "tsuma_w1_08_east_portal_gate.glb", (8.50, 4.40, 6.20), -90.0, "hero_wall", "none", "portal_piers_06", "W1-08 East Portal Gate (8.5x4.4x6.2m)"),
    ("w1_09_se_keep", "tsuma_w1_09_se_keep.glb", (11.50, 11.50, 13.80), 90.0, "square_pier", "none", "ground_320", "W1-09 SE Keep (11.5x11.5x13.8m)"),
    ("w1_10_forecourt_wall", "tsuma_w1_10_forecourt_wall.glb", (8.00, 0.85, 2.60), -90.0, "depth_wall", "both", "ground_60", "W1-10 Forecourt Wall (8.0x0.85x2.6m)"),
    ("w1_10_forecourt_corner", "tsuma_w1_10_forecourt_corner.glb", (2.20, 2.20, 2.60), 0.0, "miter_l1_forecourt", "none", "ground_60_corner", "W1-10 Forecourt Corner Miter (0.85m wall)"),
    ("w2_01_parapet_straight", "tsuma_w2_01_parapet_straight.glb", (8.00, 0.85, 1.45), -90.0, "depth_wall", "both", "coping_06", "W2-01 Parapet Straight (8.0x0.85x1.45m)"),
    ("w2_02_parapet_corner", "tsuma_w2_02_parapet_corner.glb", (2.20, 2.20, 1.45), 0.0, "miter_l2", "none", "coping_06_corner", "W2-02 Parapet Corner Miter (0.85m wall)"),
    ("w2_03_parapet_endpier", "tsuma_w2_03_parapet_endpier.glb", (1.10, 1.10, 1.75), -90.0, "square_pier", "none", "coping_06", "W2-03 Parapet End-Pier (1.1x1.1x1.75m)"),
    ("w2_04_corner_turret", "tsuma_w2_04_corner_turret.glb", (3.44, 3.44, 5.80), -90.0, "square_pier", "none", "coping_06", "W2-04 Corner Turret (3.44x3.44x7.05m)"),
    ("w2_05_stair_portal", "tsuma_w2_05_stair_portal.glb", (5.20, 2.20, 4.20), -90.0, "portal_slender", "none", "portal_piers_06", "W2-05 Stair Portal (5.2x2.2x4.2m)"),
    ("w2_06_rear_cloister", "tsuma_w2_06_rear_cloister.glb", (8.00, 1.90, 2.85), 90.0, "depth_wall", "both", "coping_06", "W2-06 Rear Cloister (8.0x1.9x2.85m)"),
]
SPEC_BY_SLUG = {s[0]: s for s in SPECS}


def find_uv_bin():
    return next(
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
    if gt and os.path.exists(gt):
        subprocess.run([gt, "copy", src_glb, decoded], check=True)
        return decoded
    return src_glb


def strip_loose_islands_preserve_uv(obj, code, min_vert_fraction=0.05):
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
        f"removed_islands={removed_islands}, removed_verts={len(remove_verts)}"
    )


def _get_material_tex_node_by_socket(obj, socket_names):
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
                if node.type == "TEX_IMAGE":
                    return node
                for sub in node.inputs:
                    if sub.is_linked:
                        queue.extend(lnk.from_node for lnk in sub.links)
    return None


def _get_base_color_image(obj):
    node = _get_material_tex_node_by_socket(obj, ["Base Color"])
    return node.image if node else None


def _run_tex_calibration_worker(src_glb, slug, bc_out, mr_out, nm_out):
    py = f"""
import io, json, struct
import numpy as np
from PIL import Image

src_glb = {src_glb!r}
slug = {slug!r}
with open(src_glb, "rb") as f:
    f.read(12)
    c0_len, _ = struct.unpack("<II", f.read(8))
    gltf = json.loads(f.read(c0_len).decode("utf-8"))
    c1_len, _ = struct.unpack("<II", f.read(8))
    bin_data = f.read(c1_len)

mat = gltf["materials"][0]
pbr = mat["pbrMetallicRoughness"]

def load_raw_rgb(tex_ref):
    img_idx = gltf["textures"][tex_ref["index"]]["source"]
    im_def = gltf["images"][img_idx]
    bv = gltf["bufferViews"][im_def["bufferView"]]
    raw = bin_data[bv.get("byteOffset", 0):bv.get("byteOffset", 0) + bv["byteLength"]]
    return Image.open(io.BytesIO(raw)).convert("RGB")

bc_im = load_raw_rgb(pbr["baseColorTexture"])
mr_im = load_raw_rgb(pbr["metallicRoughnessTexture"])
nm_im = load_raw_rgb(mat["normalTexture"])

bc = np.asarray(bc_im, dtype=np.float32) / 255.0
mr = np.asarray(mr_im, dtype=np.float32) / 255.0
if bc.shape != mr.shape:
    bc_m = np.asarray(bc_im.resize((mr.shape[1], mr.shape[0]), Image.Resampling.BILINEAR), dtype=np.float32) / 255.0
else:
    bc_m = bc

def smoothstep(edge0, edge1, x):
    t = np.clip((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)

lum = 0.2126 * bc_m[:, :, 0] + 0.7152 * bc_m[:, :, 1] + 0.0722 * bc_m[:, :, 2]
sat = bc_m.max(axis=2) - bc_m.min(axis=2)
cool = bc_m[:, :, 2] - bc_m[:, :, 0]

m_gold = (
    smoothstep(0.10, 0.16, bc_m[:, :, 0] - bc_m[:, :, 2])
    * smoothstep(0.02, 0.06, bc_m[:, :, 1] - bc_m[:, :, 2])
    * smoothstep(0.12, 0.20, lum)
)
if slug == "w1_07_nw_belfry_gate":
    m_patina = (
        smoothstep(0.025, 0.06, bc_m[:, :, 1] - bc_m[:, :, 0])
        * smoothstep(0.005, 0.03, bc_m[:, :, 1] - bc_m[:, :, 2])
        * (1.0 - smoothstep(0.40, 0.50, lum))
    )
    m_gold = np.maximum(m_gold, m_patina)

non_gold = 1.0 - m_gold
m_plaster = non_gold * smoothstep(0.46, 0.56, lum) * (1.0 - smoothstep(0.13, 0.20, sat))
m_roof = (
    non_gold
    * (1.0 - m_plaster)
    * smoothstep(0.03, 0.06, lum)
    * (1.0 - smoothstep(0.34, 0.44, lum))
    * smoothstep(-0.035, 0.005, cool)
)
m_wood = np.clip(non_gold - m_plaster - m_roof, 0.0, 1.0)

r = mr[:, :, 1]
m = mr[:, :, 2]

r_roof_med = float(np.median(r[m_roof > 0.5])) if (m_roof > 0.5).sum() > 50 else 0.72
r_plas_med = float(np.median(r[m_plaster > 0.5])) if (m_plaster > 0.5).sum() > 50 else 0.86
r_wood_med = float(np.median(r[m_wood > 0.5])) if (m_wood > 0.5).sum() > 50 else 0.78

r_roof_cal = np.clip(0.72 + (r - r_roof_med) * 0.22, 0.64, 0.82)
r_plas_cal = np.clip(0.86 + (r - r_plas_med) * 0.20, 0.80, 0.92)
r_wood_cal = np.clip(0.78 + (r - r_wood_med) * 0.22, 0.70, 0.88)

w_sum = np.maximum(m_roof + m_plaster + m_wood, 1e-6)
r_non_gold = (m_roof * r_roof_cal + m_plaster * r_plas_cal + m_wood * r_wood_cal) / w_sum
r_out = r * m_gold + r_non_gold * (1.0 - m_gold)
m_out = m * m_gold + np.clip(m * 0.15, 0.0, 0.04) * (1.0 - m_gold)

mr_out = np.stack([mr[:, :, 0], r_out, m_out], axis=2)

# Harmonize Base Color using full-res masks matching bc
if bc.shape != mr.shape:
    lum_b = 0.2126 * bc[:, :, 0] + 0.7152 * bc[:, :, 1] + 0.0722 * bc[:, :, 2]
    sat_b = bc.max(axis=2) - bc.min(axis=2)
    cool_b = bc[:, :, 2] - bc[:, :, 0]
    m_gold_b = smoothstep(0.10, 0.16, bc[:, :, 0] - bc[:, :, 2]) * smoothstep(0.02, 0.06, bc[:, :, 1] - bc[:, :, 2]) * smoothstep(0.12, 0.20, lum_b)
    if slug == "w1_07_nw_belfry_gate":
        m_pat_b = smoothstep(0.025, 0.06, bc[:, :, 1] - bc[:, :, 0]) * smoothstep(0.005, 0.03, bc[:, :, 1] - bc[:, :, 2]) * (1.0 - smoothstep(0.40, 0.50, lum_b))
        m_gold_b = np.maximum(m_gold_b, m_pat_b)
    ng_b = 1.0 - m_gold_b
    m_plas_b = ng_b * smoothstep(0.46, 0.56, lum_b) * (1.0 - smoothstep(0.13, 0.20, sat_b))
    m_roof_b = ng_b * (1.0 - m_plas_b) * smoothstep(0.03, 0.06, lum_b) * (1.0 - smoothstep(0.34, 0.44, lum_b)) * smoothstep(-0.035, 0.005, cool_b)
else:
    lum_b, sat_b, m_roof_b, m_plas_b = lum, sat, m_roof, m_plaster

bc_out = bc.copy()
if (m_roof_b > 0.5).sum() > 50:
    med_roof = np.median(bc[m_roof_b > 0.5], axis=0)
    ratio_r = np.clip(np.array([0.225, 0.250, 0.285], dtype=np.float32) / np.maximum(med_roof, 0.05), 0.75, 1.35)
    roof_adj = np.clip(bc * ratio_r[None, None, :], 0.0, 1.0)
    bc_out = bc_out * (1.0 - 0.80 * m_roof_b[:, :, None]) + roof_adj * (0.80 * m_roof_b[:, :, None])

pm_sample = (m_plas_b > 0.5) & (lum_b > 0.55) & (lum_b < 0.95) & (sat_b < 0.14)
if pm_sample.sum() < 50:
    pm_sample = m_plas_b > 0.5
if pm_sample.sum() > 50:
    med_plas = np.median(bc[pm_sample], axis=0)
    ratio_p = np.clip(np.array([0.830, 0.820, 0.790], dtype=np.float32) / np.maximum(med_plas, 0.05), 0.85, 1.25)
    plas_adj = np.clip(bc * ratio_p[None, None, :], 0.0, 0.935)
    bc_out = bc_out * (1.0 - 0.85 * m_plas_b[:, :, None]) + plas_adj * (0.85 * m_plas_b[:, :, None])

Image.fromarray((np.clip(bc_out, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)).save({bc_out!r}, quality=95)
Image.fromarray((np.clip(mr_out, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)).save({mr_out!r}, optimize=True)
nm_im.save({nm_out!r}, quality=95)
print(f"CAL_TEX {slug}: oldRoofR={{r_roof_med:.3f}}->med={{np.median(r_out[m_roof>0.5]):.3f}}, oldPlasR={{r_plas_med:.3f}}->med={{np.median(r_out[m_plaster>0.5]):.3f}}")
"""
    subprocess.run([find_uv_bin(), "run", "--with", "pillow", "--with", "numpy", "python3", "-c", py], check=True)


def _bind_image_paths_to_material(mat, bc_path, mr_path, nm_path, obj_dummy=None):
    def _set_node(node, path, colorspace):
        if not node:
            return
        img = bpy.data.images.load(path, check_existing=False)
        img.colorspace_settings.name = colorspace
        img.pack()
        node.image = img

    class _MatWrap:
        def __init__(self, m):
            self.material_slots = [type("Slot", (), {"material": m})()]

    wrap = obj_dummy or _MatWrap(mat)
    _set_node(_get_material_tex_node_by_socket(wrap, ["Base Color"]), bc_path, "sRGB")
    _set_node(_get_material_tex_node_by_socket(wrap, ["Roughness", "Metallic"]), mr_path, "Non-Color")
    _set_node(_get_material_tex_node_by_socket(wrap, ["Normal", "Normal Map"]), nm_path, "Non-Color")


def calibrate_kit_pbr_material(obj, slug, src_glb):
    bc_out = os.path.join(TEX_DIR, f"{slug}_bc.jpg")
    mr_out = os.path.join(TEX_DIR, f"{slug}_mr.png")
    nm_out = os.path.join(TEX_DIR, f"{slug}_nm.jpg")
    if slug not in _CALIBRATED_TEX_PATHS:
        _run_tex_calibration_worker(src_glb, slug, bc_out, mr_out, nm_out)
        _CALIBRATED_TEX_PATHS[slug] = (bc_out, mr_out, nm_out)
    else:
        bc_out, mr_out, nm_out = _CALIBRATED_TEX_PATHS[slug]
    mat = obj.data.materials[0]
    _bind_image_paths_to_material(mat, bc_out, mr_out, nm_out, obj_dummy=obj)


def sample_wall_uv(obj, z_lo=0.15, z_hi=1.80, lum_lo=0.35, lum_hi=0.92):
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
        if not (z_lo <= c.z <= z_hi and abs(p.normal.z) < 0.55):
            continue
        lis = p.loop_indices
        if not lis:
            continue
        u = (sum(uv_layer.data[li].uv.x for li in lis) / len(lis)) % 1.0
        v = (sum(uv_layer.data[li].uv.y for li in lis) / len(lis)) % 1.0
        ix = max(0, min(w - 1, int(u * w)))
        iy = max(0, min(h - 1, int(v * h)))
        idx = (iy * w + ix) * 4
        r, g, b = px[idx], px[idx + 1], px[idx + 2]
        lum = 0.299 * r + 0.587 * g + 0.114 * b
        cands.append((lum, Vector((u, v))))

    pool = [(lum, uv) for lum, uv in cands if lum_lo <= lum <= lum_hi] or cands
    if not pool:
        return Vector((0.5, 0.5))
    lums = sorted(lum for lum, _ in pool)
    med = lums[len(lums) // 2]
    chosen = min(pool, key=lambda item: abs(item[0] - med))[1]
    return Vector((max(0.01, min(0.99, chosen.x)), max(0.01, min(0.99, chosen.y))))


def _bisect_and_cap(bm, uv_layer, plane_co, plane_no, fill_uv, strict=True):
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
        g
        for g in res["geom_cut"]
        if isinstance(g, bmesh.types.BMEdge) and g.is_valid and g.is_boundary
    ]
    if not cut_edges:
        if strict:
            raise RuntimeError(f"Missing boundary cut edges at {plane_co} normal={plane_no}")
        return 0

    # Weld coincident UV-seam verts ONLY inside a scratch bmesh to cap cleanly
    bm_cap = bmesh.new()
    v_map = {}

    def get_cap_vert(co):
        key = (round(co.x, 4), round(co.y, 4), round(co.z, 4))
        v = v_map.get(key)
        if v is None:
            v = bm_cap.verts.new(co.copy())
            v_map[key] = v
        return v

    for e in cut_edges:
        v0 = get_cap_vert(e.verts[0].co)
        v1 = get_cap_vert(e.verts[1].co)
        if v0 != v1 and not bm_cap.edges.get((v0, v1)):
            bm_cap.edges.new((v0, v1))

    bmesh.ops.triangle_fill(
        bm_cap,
        use_beauty=True,
        use_dissolve=False,
        edges=bm_cap.edges[:],
        normal=Vector(plane_no),
    )
    if not bm_cap.faces:
        bmesh.ops.holes_fill(bm_cap, edges=bm_cap.edges[:], sides=0)
    bmesh.ops.triangulate(bm_cap, faces=bm_cap.faces[:])
    cap_count = len(bm_cap.faces)
    if cap_count == 0 and strict:
        bm_cap.free()
        raise RuntimeError(f"triangle_fill created 0 faces at {plane_co} from {len(cut_edges)} edges")

    n_target = Vector(plane_no).normalized()
    d = 0.0005
    corner_uvs = [
        Vector((fill_uv.x - d, fill_uv.y - d)),
        Vector((fill_uv.x + d, fill_uv.y - d)),
        Vector((fill_uv.x + d, fill_uv.y + d)),
    ]
    bm_out_verts = {}
    for cf in bm_cap.faces:
        if not cf.is_valid or len(cf.verts) < 3:
            continue
        fverts = []
        for cv in cf.verts:
            key = (round(cv.co.x, 4), round(cv.co.y, 4), round(cv.co.z, 4))
            mv = bm_out_verts.get(key)
            if mv is None:
                mv = bm.verts.new(cv.co.copy())
                bm_out_verts[key] = mv
            fverts.append(mv)
        try:
            nf = bm.faces.new(fverts)
        except ValueError:
            continue
        nf.normal_update()
        if nf.normal.dot(n_target) < 0.0:
            nf.normal_flip()
        nf.material_index = 0
        for k, loop in enumerate(nf.loops):
            loop[uv_layer].uv = corner_uvs[k % 3]
    bm_cap.free()
    bmesh.ops.dissolve_degenerate(bm, dist=1e-4, edges=bm.edges[:])
    for e in [e for e in bm.edges if not e.link_faces]:
        bm.edges.remove(e)
    for v in [v for v in bm.verts if not v.link_faces]:
        bm.verts.remove(v)
    return cap_count


def apply_clean_normals(obj, code):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.dissolve_degenerate(bm, dist=5e-4, edges=bm.edges[:])
    slivers = [f for f in bm.faces if not f.is_valid or f.calc_area() < 1e-5]
    if slivers:
        bmesh.ops.delete(bm, geom=slivers, context="FACES")
    for e in [e for e in bm.edges if not e.link_faces]:
        bm.edges.remove(e)
    for v in [v for v in bm.verts if not v.link_faces]:
        bm.verts.remove(v)
    bm.normal_update()
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()

    bpy.context.view_layer.objects.active = obj
    if obj.data.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(42.0))
    wn = obj.modifiers.new("WN", "WEIGHTED_NORMAL")
    wn.mode = "FACE_AREA"
    wn.weight = 50
    wn.keep_sharp = True
    bpy.ops.object.modifier_apply(modifier=wn.name)
    obj.data.update()
    # Refresh BM vertex normals cleanly in case any split-seam single-face vert stayed 0
    bad_idxs = [v.index for v in obj.data.vertices if v.normal.length < 0.5]
    if bad_idxs:
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bm.verts.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[bm.verts[i] for i in bad_idxs], context="VERTS")
        bm.normal_update()
        bm.to_mesh(obj.data)
        bm.free()
        obj.data.update()
    bad = sum(1 for v in obj.data.vertices if v.normal.length < 0.5)
    assert bad == 0, f"{code} has {bad} degenerate normals!"
    print(f"NORMALS_OK {code}: verts={len(obj.data.vertices)}, polys={len(obj.data.polygons)}")


def _import_joined_mesh(src_glb, name):
    resolved = maybe_decode_meshopt(src_glb)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=resolved)
    new_objs = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new_objs if o.type == "MESH"]
    assert meshes, f"No meshes in {resolved}"
    for o in meshes:
        wm = o.matrix_world.copy()
        o.parent = None
        o.data.transform(wm)
        o.matrix_world = Matrix.Identity(4)
    for o in new_objs:
        if o.type != "MESH":
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = name
    return obj


def _normalize_single_pbr(
    slug,
    keep_in_scene=True,
    trim_override=None,
    src_slug_override=None,
    cal_slug_override=None,
    dims_override=None,
    z_rot_override=None,
    body_mode_override=None,
):
    if slug in SPEC_BY_SLUG:
        _, _out_glb, dims, z_rot_deg, body_mode, trim_mode, _skirt_mode, _label = SPEC_BY_SLUG[slug]
    else:
        dims = dims_override
        z_rot_deg = z_rot_override if z_rot_override is not None else -90.0
        body_mode = body_mode_override or "hero_wall"
        trim_mode = "none"
    if dims_override is not None:
        dims = dims_override
    if z_rot_override is not None:
        z_rot_deg = z_rot_override
    if body_mode_override is not None:
        body_mode = body_mode_override
    if trim_override is not None:
        trim_mode = trim_override
    src_name = src_slug_override or slug
    cal_slug = cal_slug_override or src_name
    src_glb = os.path.join(COMP, f"{src_name}_pbr.glb")
    assert os.path.exists(src_glb), f"Missing PBR source GLB: {src_glb}"

    if keep_in_scene:
        bpy.ops.wm.read_factory_settings(use_empty=True)
    obj = _import_joined_mesh(src_glb, slug)
    strip_loose_islands_preserve_uv(obj, slug, min_vert_fraction=0.05)
    calibrate_kit_pbr_material(obj, cal_slug, src_glb)

    if abs(z_rot_deg) > 1e-3:
        obj.data.transform(Matrix.Rotation(math.radians(z_rot_deg), 4, "Z"))
        obj.data.update()

    # Center XY and rest min_z at 0.00
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    cx, cy = 0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys))
    raw_sz = max(zs) - min(zs)
    obj.data.transform(Matrix.Translation((-cx, -cy, -min(zs))))

    tx, ty, tz = dims
    sz_scale = tz / max(raw_sz, 1e-5)
    # Initial uniform height scale so z measurements are already in meters
    obj.data.transform(Matrix.Diagonal((sz_scale, sz_scale, sz_scale, 1.0)))
    obj.data.update()

    # Measure wall-body XY extents vs total bbox so overhanging roof eaves stay overhanging!
    if body_mode in ("depth_wall", "derived_l1_doorway", "derived_l1_endcap"):
        body_v = [v.co for v in obj.data.vertices if 0.15 * tz <= v.co.z <= 0.42 * tz]
        body_y = max(c.y for c in body_v) - min(c.y for c in body_v)
        sy_scale = ty / max(body_y, 1e-4)
        obj.data.transform(Matrix.Diagonal((1.0, sy_scale, 1.0, 1.0)))
    elif body_mode == "hero_wall":
        body_v = [v.co for v in obj.data.vertices if 0.08 * tz <= v.co.z <= 0.28 * tz]
        body_x = max(c.x for c in body_v) - min(c.x for c in body_v)
        body_y = max(c.y for c in body_v) - min(c.y for c in body_v)
        obj.data.transform(Matrix.Diagonal((tx / max(body_x, 1e-4), ty / max(body_y, 1e-4), 1.0, 1.0)))
    elif body_mode == "square_pier":
        body_v = [v.co for v in obj.data.vertices if 0.12 * tz <= v.co.z <= 0.35 * tz]
        body_x = max(c.x for c in body_v) - min(c.x for c in body_v)
        body_y = max(c.y for c in body_v) - min(c.y for c in body_v)
        obj.data.transform(Matrix.Diagonal((tx / max(body_x, 1e-4), ty / max(body_y, 1e-4), 1.0, 1.0)))
    elif body_mode == "portal_slender":
        total_x = max(v.co.x for v in obj.data.vertices) - min(v.co.x for v in obj.data.vertices)
        obj.data.transform(Matrix.Diagonal((tx / max(total_x, 1e-4), 1.0, 1.0, 1.0)))
    obj.data.update()

    # Recenter wall body XY around (0, 0) & clamp min_z == 0.0
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    body_z_hi = 0.28 * tz if body_mode == "hero_wall" else 0.42 * tz
    body_v = [v.co for v in obj.data.vertices if 0.08 * tz <= v.co.z <= body_z_hi]
    cx = 0.5 * (min(c.x for c in body_v) + max(c.x for c in body_v))
    cy = 0.5 * (min(c.y for c in body_v) + max(c.y for c in body_v))
    obj.data.transform(Matrix.Translation((-cx, -cy, -min(zs))))
    obj.data.update()

    # Trim modular join ends cleanly inside upturned ridge end-finials
    TRIM_FRACS = {
        "w1_01_gallery_straight": 0.055,
        "w1_02_gallery_doorway": 0.095,
        "w1_04_gallery_endcap": 0.140,
        "w1_10_forecourt_wall": 0.055,
        "w2_01_parapet_straight": 0.055,
        "w2_06_rear_cloister": 0.065,
    }
    if trim_mode in ("both", "neg_x"):
        fill_uv = sample_wall_uv(obj, z_lo=0.18 * tz, z_hi=0.55 * tz)
        xs = [v.co.x for v in obj.data.vertices]
        cur_w = max(xs) - min(xs)
        trim_x = cur_w * TRIM_FRACS.get(slug, 0.055)
        x_lo = min(xs) + trim_x
        x_hi = max(xs) - trim_x if trim_mode == "both" else max(xs)
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bm.verts.ensure_lookup_table()
        bm.edges.ensure_lookup_table()
        bm.faces.ensure_lookup_table()
        uv_layer = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")
        _bisect_and_cap(bm, uv_layer, (x_lo, 0.0, 0.0), (-1.0, 0.0, 0.0), fill_uv, strict=True)
        if trim_mode == "both":
            _bisect_and_cap(bm, uv_layer, (x_hi, 0.0, 0.0), (1.0, 0.0, 0.0), fill_uv, strict=True)
        bm.to_mesh(obj.data)
        obj.data.update()
        bm.free()

        xs = [v.co.x for v in obj.data.vertices]
        cur_cx = 0.5 * (min(xs) + max(xs))
        obj.data.transform(Matrix.Translation((-cur_cx, 0.0, 0.0)))
        cur_len = max(xs) - min(xs)
        obj.data.transform(Matrix.Diagonal((tx / max(cur_len, 1e-4), 1.0, 1.0, 1.0)))
        obj.data.update()

        # Re-normalize Z height AFTER trimming upturned ridge end-finials so modular runs stay flush
        zs_post = [v.co.z for v in obj.data.vertices]
        obj.data.transform(Matrix.Translation((0.0, 0.0, -min(zs_post))))
        obj.data.update()
        if slug == "w1_04_gallery_endcap":
            neg_zs = [v.co.z for v in obj.data.vertices if v.co.x < 0.0]
            cur_h = (max(neg_zs) if neg_zs else max(zs_post)) - min(v.co.z for v in obj.data.vertices)
        else:
            cur_h = max(v.co.z for v in obj.data.vertices) - min(v.co.z for v in obj.data.vertices)
        obj.data.transform(Matrix.Diagonal((1.0, 1.0, tz / max(cur_h, 1e-4), 1.0)))
        obj.data.update()

    if slug == "w1_04_gallery_endcap":
        ys = [v.co.y for v in obj.data.vertices]
        cur_y = max(ys) - min(ys)
        if cur_y > 6.45:
            obj.data.transform(Matrix.Diagonal((1.0, 6.42 / cur_y, 1.0, 1.0)))
            obj.data.update()

    plinth_v = [v.co for v in obj.data.vertices if 0.02 <= v.co.z <= 0.45]
    if plinth_v:
        px = max(c.x for c in plinth_v) - min(c.x for c in plinth_v)
        py = max(c.y for c in plinth_v) - min(c.y for c in plinth_v)
        print(f"PLINTH_EXTENTS {slug}: plinth_x={px:.2f}m, plinth_y={py:.2f}m")

    return obj


def symmetrize_modular_straight(obj, slug, dims):
    """Mirror a clean half of a modular straight wall across X=0 so -X and +X join ends match 1:1."""
    tx, _ty, tz = dims
    fill_uv = sample_wall_uv(obj, z_lo=0.18 * tz, z_hi=0.55 * tz)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    bm.edges.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    uv_layer = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")

    if slug in ("w1_01_gallery_straight", "w1_10_forecourt_wall", "w2_06_rear_cloister"):
        # Keep x in [0.00, +3.18]: cuts dead-center on center post at X=0 (OPEN, no cap)
        # and dead-center inside the outer plaster bay at +3.18 (= 1.5 * 2.12m, CAPPED).
        x_outer = 3.18
        bmesh.ops.bisect_plane(
            bm,
            geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
            dist=1e-5,
            plane_co=(0.0, 0.0, 0.0),
            plane_no=(-1.0, 0.0, 0.0),
            use_snap_center=False,
            clear_outer=True,
            clear_inner=False,
        )
        _bisect_and_cap(bm, uv_layer, (x_outer, 0.0, 0.0), (1.0, 0.0, 0.0), fill_uv, strict=True)
    elif slug == "w2_01_parapet_straight":
        # Keep x in [-4.00, 0.00]: clean plaster center at X=0 (OPEN, no cap), outer cap preserved at -4.00
        x_outer = 4.00
        bmesh.ops.bisect_plane(
            bm,
            geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
            dist=1e-5,
            plane_co=(0.0, 0.0, 0.0),
            plane_no=(1.0, 0.0, 0.0),
            use_snap_center=False,
            clear_outer=True,
            clear_inner=False,
        )
    else:
        bm.free()
        return obj

    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()

    # Duplicate half, mirror X, reverse winding so normals stay outward, join without cross-seam weld
    half_b_data = obj.data.copy()
    bm_b = bmesh.new()
    bm_b.from_mesh(half_b_data)
    for v in bm_b.verts:
        v.co.x = -v.co.x
    bmesh.ops.reverse_faces(bm_b, faces=bm_b.faces[:])
    bm_b.normal_update()
    bm_b.to_mesh(half_b_data)
    bm_b.free()
    half_b_data.update()

    half_b = bpy.data.objects.new(f"{slug}_sym_b", half_b_data)
    bpy.context.scene.collection.objects.link(half_b)

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    half_b.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.join()
    obj.name = slug

    xs = [v.co.x for v in obj.data.vertices]
    cur_len = max(xs) - min(xs)
    sx = tx / max(cur_len, 1e-4)
    obj.data.transform(Matrix.Diagonal((sx, 1.0, 1.0, 1.0)))
    zs = [v.co.z for v in obj.data.vertices]
    obj.data.transform(Matrix.Translation((0.0, 0.0, -min(zs))))
    cur_h = max(v.co.z for v in obj.data.vertices) - min(v.co.z for v in obj.data.vertices)
    obj.data.transform(Matrix.Diagonal((1.0, 1.0, tz / max(cur_h, 1e-4), 1.0)))
    obj.data.update()
    xs2 = [v.co.x for v in obj.data.vertices]
    zs2 = [v.co.z for v in obj.data.vertices]
    print(f"SYMMETRIZED {slug}: x_outer={x_outer:.2f}m -> X=[{min(xs2):.4f},{max(xs2):.4f}], Z=[{min(zs2):.4f},{max(zs2):.4f}]")
    return obj


def _pack_dual_atlas(base_obj, patch_obj, base_slug, patch_slug, out_slug):
    """Pack calibrated base + patch 2048x2048 maps 1:1 side-by-side into 4096x2048 with ONE shared material."""
    base_bc, base_mr, base_nm = _CALIBRATED_TEX_PATHS[base_slug]
    patch_bc, patch_mr, patch_nm = _CALIBRATED_TEX_PATHS[patch_slug]
    out_bc = os.path.join(TEX_DIR, f"{out_slug}_atlas_bc.jpg")
    out_mr = os.path.join(TEX_DIR, f"{out_slug}_atlas_mr.png")
    out_nm = os.path.join(TEX_DIR, f"{out_slug}_atlas_nm.jpg")

    py = f"""
from PIL import Image

def pack_pair(p0, p1, out_path, is_png=False):
    im0 = Image.open(p0).convert("RGB")
    im1 = Image.open(p1).convert("RGB")
    w0, h0 = im0.size
    w1, h1 = im1.size
    if (w0, h0) != (2048, 2048):
        im0 = im0.resize((2048, 2048), Image.Resampling.BILINEAR)
    if (w1, h1) != (2048, 2048):
        im1 = im1.resize((2048, 2048), Image.Resampling.BILINEAR)
    canvas = Image.new("RGB", (4096, 2048))
    canvas.paste(im0, (0, 0))
    canvas.paste(im1, (2048, 0))
    if is_png:
        canvas.save(out_path, optimize=True)
    else:
        canvas.save(out_path, quality=94)

pack_pair({base_bc!r}, {patch_bc!r}, {out_bc!r}, is_png=False)
pack_pair({base_mr!r}, {patch_mr!r}, {out_mr!r}, is_png=True)
pack_pair({base_nm!r}, {patch_nm!r}, {out_nm!r}, is_png=False)
print("DUAL_ATLAS_PACKED_4K", {out_slug!r})
"""
    subprocess.run([find_uv_bin(), "run", "--with", "pillow", "python3", "-c", py], check=True)

    # Zero-offset exact half-width U mapping (V untouched, zero bleed across U=0.5)
    for o, offset_u in ((base_obj, 0.0), (patch_obj, 0.5)):
        uv_layer = o.data.uv_layers.active
        if uv_layer:
            for d in uv_layer.data:
                d.uv.x = offset_u + max(0.0, min(1.0, d.uv.x)) * 0.5

    # Assign shared atlas material (clone base_obj material) onto both meshes before join
    mat = base_obj.data.materials[0]
    mat.name = f"tripo_atlas_{out_slug}"
    _bind_image_paths_to_material(mat, out_bc, out_mr, out_nm, obj_dummy=base_obj)
    base_obj.data.materials.clear()
    base_obj.data.materials.append(mat)
    for f in base_obj.data.polygons:
        f.material_index = 0
    patch_obj.data.materials.clear()
    patch_obj.data.materials.append(mat)
    for f in patch_obj.data.polygons:
        f.material_index = 0

    bpy.ops.object.select_all(action="DESELECT")
    base_obj.select_set(True)
    patch_obj.select_set(True)
    bpy.context.view_layer.objects.active = base_obj
    bpy.ops.object.join()
    base_obj.name = out_slug
    base_obj.data.update()
    return base_obj


def _build_derived_l1_doorway():
    """Derive W1-02 (Doorway) from Master W1-01 shell + calibrated W1-02 courtyard doorway facade."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    base_obj = build_base_geometry("w1_01_gallery_straight", keep_in_scene=False)
    base_obj.name = "w1_02_base"
    src_door = _normalize_single_pbr("w1_02_gallery_doorway", keep_in_scene=False, trim_override="both")
    src_door.name = "w1_02_patch"

    # Measure Master W1-01 courtyard (+Y) wall plane
    pts1 = np.array([v.co[:] for v in base_obj.data.vertices])
    m1_court = (pts1[:, 2] >= 0.30) & (pts1[:, 2] <= 2.00) & (pts1[:, 1] > 1.0) & (np.abs(pts1[:, 0]) < 3.60)
    y_wall_pos = float(np.percentile(pts1[m1_court, 1], 95))
    z_transom = 2.20

    # Bisect ONLY courtyard lower wall band cleanly at x=-3.66, x=+3.66, z=z_transom, then delete interior rectangle
    bm1 = bmesh.new()
    bm1.from_mesh(base_obj.data)
    bm1.verts.ensure_lookup_table()
    bm1.edges.ensure_lookup_table()
    bm1.faces.ensure_lookup_table()
    for plane_co, plane_no in [
        ((0.0, 0.0, z_transom), (0.0, 0.0, 1.0)),
        ((-3.66, 0.0, 0.0), (-1.0, 0.0, 0.0)),
        ((3.66, 0.0, 0.0), (1.0, 0.0, 0.0)),
    ]:
        cfaces = [
            f for f in bm1.faces
            if f.calc_center_median().y >= 0.80 and f.calc_center_median().z <= 2.45
        ]
        cedges = list({e for f in cfaces for e in f.edges})
        cverts = list({v for f in cfaces for v in f.verts})
        bmesh.ops.bisect_plane(
            bm1,
            geom=cverts + cedges + cfaces,
            dist=1e-5,
            plane_co=plane_co,
            plane_no=plane_no,
            use_snap_center=False,
            clear_outer=False,
            clear_inner=False,
        )
    bm1.faces.ensure_lookup_table()
    del1 = [
        f for f in bm1.faces
        if abs(f.calc_center_median().x) <= 3.66
        and f.calc_center_median().y >= 0.80
        and f.calc_center_median().z <= z_transom
    ]
    if del1:
        bmesh.ops.delete(bm1, geom=del1, context="FACES")
        for e in [e for e in bm1.edges if not e.link_faces]:
            bm1.edges.remove(e)
        for v in [v for v in bm1.verts if not v.link_faces]:
            bm1.verts.remove(v)
    bm1.to_mesh(base_obj.data)
    bm1.free()
    base_obj.data.update()

    # Slice W1-02 cleanly along straight planes (y>=0.80 preserves deep doorway recess & jambs!)
    bm2 = bmesh.new()
    bm2.from_mesh(src_door.data)
    bm2.verts.ensure_lookup_table()
    for plane_co, plane_no in [
        ((0.0, 0.0, 2.22), (0.0, 0.0, 1.0)),
        ((0.0, 0.80, 0.0), (0.0, -1.0, 0.0)),
        ((-3.70, 0.0, 0.0), (-1.0, 0.0, 0.0)),
        ((3.70, 0.0, 0.0), (1.0, 0.0, 0.0)),
    ]:
        bmesh.ops.bisect_plane(
            bm2,
            geom=bm2.verts[:] + bm2.edges[:] + bm2.faces[:],
            dist=1e-5,
            plane_co=plane_co,
            plane_no=plane_no,
            use_snap_center=False,
            clear_outer=True,
            clear_inner=False,
        )
    bm2.to_mesh(src_door.data)
    bm2.free()
    src_door.data.update()

    # Align doorway facade Y plane to Master W1-01 courtyard plane, Z=[0.0, 2.22], X=[-3.70, +3.70]
    pts2 = np.array([v.co[:] for v in src_door.data.vertices])
    z0, z1 = float(pts2[:, 2].min()), float(pts2[:, 2].max())
    x0, x1 = float(pts2[:, 0].min()), float(pts2[:, 0].max())
    m2_court = (pts2[:, 2] >= 0.30) & (pts2[:, 2] <= 2.00) & (pts2[:, 1] > 1.0)
    y2_pos = float(np.percentile(pts2[m2_court, 1], 95))

    src_door.data.transform(Matrix.Translation((-0.5 * (x0 + x1), y_wall_pos - y2_pos, -z0)))
    src_door.data.transform(Matrix.Diagonal((7.40 / max(x1 - x0, 1e-4), 1.0, 2.22 / max(z1 - z0, 1e-4), 1.0)))
    src_door.data.update()

    out = _pack_dual_atlas(base_obj, src_door, "w1_01_gallery_straight", "w1_02_gallery_doorway", "w1_02_gallery_doorway")
    print(f"DERIVED_DOORWAY w1_02: verts={len(out.data.vertices)}, y_wall={y_wall_pos:.3f}")
    return out


def _build_derived_l1_endcap():
    """Derive W1-04 (Endcap) from Master W1-01 [-2.00,+1.64] + piecewise-matched W1-04 +X gable verge."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    base_obj = build_base_geometry("w1_01_gallery_straight", keep_in_scene=False)
    base_obj.name = "w1_04_base"

    pts1 = np.array([v.co[:] for v in base_obj.data.vertices])
    wall_y1 = float(np.percentile(np.abs(pts1[(pts1[:, 2] >= 0.30) & (pts1[:, 2] <= 2.00), 1]), 98))
    eave_pts1 = pts1[(np.abs(pts1[:, 1]) > 2.90) & (pts1[:, 2] > 2.50)]
    eave_y1 = float(np.percentile(np.abs(eave_pts1[:, 1]), 98))
    max_y1 = float(np.abs(pts1[:, 1]).max())
    eave_z1 = float(eave_pts1[:, 2].mean())
    ridge_z1 = float(pts1[:, 2].max())

    # Clip Master W1-01 OPEN at x=-0.42 (keeps [-4.00, -0.42]) and shift +2.00 -> [-2.00, +1.58]
    bm1 = bmesh.new()
    bm1.from_mesh(base_obj.data)
    bmesh.ops.bisect_plane(
        bm1,
        geom=bm1.verts[:] + bm1.edges[:] + bm1.faces[:],
        dist=1e-5,
        plane_co=(-0.42, 0.0, 0.0),
        plane_no=(1.0, 0.0, 0.0),
        use_snap_center=False,
        clear_outer=True,
        clear_inner=False,
    )
    bm1.to_mesh(base_obj.data)
    bm1.free()
    base_obj.data.transform(Matrix.Translation((2.00, 0.0, 0.0)))
    base_obj.data.update()

    # Load W1-04 source calibrated + scaled with neg_x trim -> free gable at +2.00
    src_cap = _normalize_single_pbr("w1_04_gallery_endcap", keep_in_scene=False, trim_override="neg_x")
    src_cap.name = "w1_04_cap"

    # Bisect cleanly along vertical plane x=1.48 (OPEN, keeping entire x>=1.48 gable end + verge intact!)
    bm4 = bmesh.new()
    bm4.from_mesh(src_cap.data)
    bmesh.ops.bisect_plane(
        bm4,
        geom=bm4.verts[:] + bm4.edges[:] + bm4.faces[:],
        dist=1e-5,
        plane_co=(1.48, 0.0, 0.0),
        plane_no=(-1.0, 0.0, 0.0),
        use_snap_center=False,
        clear_outer=True,
        clear_inner=False,
    )
    bm4.to_mesh(src_cap.data)
    bm4.free()
    src_cap.data.update()

    pts4 = np.array([v.co[:] for v in src_cap.data.vertices])
    cap_wall_y = float(np.percentile(np.abs(pts4[(pts4[:, 2] >= 0.30) & (pts4[:, 2] <= 2.00), 1]), 98))
    cap_eave_pts = pts4[(np.abs(pts4[:, 1]) > 2.75) & (pts4[:, 2] > 2.40)]
    cap_eave_y = float(np.percentile(np.abs(cap_eave_pts[:, 1]), 98))
    cap_max_y = float(np.abs(pts4[:, 1]).max())
    cap_eave_z = float(cap_eave_pts[:, 2].mean())
    cap_ridge_z = float(pts4[:, 2].max())

    # Piecewise-linear Y & Z match so gable wall, eave tips (<=6.44m), slope, and ridge lock onto W1-01
    src_y_bp = [0.0, cap_wall_y, cap_eave_y, max(cap_max_y, cap_eave_y + 1e-3)]
    dst_y_bp = [0.0, wall_y1 + 0.003, eave_y1 + 0.01, max_y1 + 0.01]
    src_bp = [0.0, 2.20, cap_eave_z, cap_ridge_z]
    dst_bp = [0.0, 2.20, eave_z1, ridge_z1]
    max_x4 = float(pts4[:, 0].max())
    shift_x = 2.000 - max_x4
    for v in src_cap.data.vertices:
        v.co.x += shift_x
        y_abs = abs(v.co.y)
        y_new = float(np.interp(y_abs, src_y_bp, dst_y_bp))
        v.co.y = math.copysign(y_new, v.co.y) if y_abs > 1e-6 else 0.0
        v.co.z = float(np.interp(v.co.z, src_bp, dst_bp))
    src_cap.data.update()

    out = _pack_dual_atlas(base_obj, src_cap, "w1_01_gallery_straight", "w1_04_gallery_endcap", "w1_04_gallery_endcap")
    print(f"DERIVED_ENDCAP w1_04: verts={len(out.data.vertices)}, eaveZ={eave_z1:.3f}, wallY={wall_y1:.3f}")
    return out


def _bisect_slice_copy(src_obj, name, planes):
    """Duplicate src_obj and clip strictly by a list of (point, outward_normal) planes."""
    d = src_obj.data.copy()
    bm = bmesh.new()
    bm.from_mesh(d)
    for plane_co, plane_no in planes:
        bm.verts.ensure_lookup_table()
        bm.edges.ensure_lookup_table()
        bm.faces.ensure_lookup_table()
        if not bm.faces:
            break
        bmesh.ops.bisect_plane(
            bm,
            geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
            dist=1e-5,
            plane_co=plane_co,
            plane_no=plane_no,
            use_snap_center=False,
            clear_outer=True,
            clear_inner=False,
        )
    bm.to_mesh(d)
    bm.free()
    d.update()
    o = bpy.data.objects.new(name, d)
    bpy.context.scene.collection.objects.link(o)
    return o


def _build_derived_l1_gatehouse(slug, v2_src_slug, dims, connect_both_ends):
    """Build 2-tier yaguramon gatehouse by splicing Tripo v2 gate doors, free ends,
    and raised upper watchroom onto Master W1-01 lower gallery shell + 1:1 4K dual atlas."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    tx, _ty, tz = dims

    if not connect_both_ends:
        # W1-05 (7.20m): Master W1-01 cut at -1.80 shifted -0.40 -> [-2.20, +3.60]
        base_obj = build_base_geometry("w1_01_gallery_straight", keep_in_scene=False)
        bm_b = bmesh.new()
        bm_b.from_mesh(base_obj.data)
        bmesh.ops.bisect_plane(
            bm_b,
            geom=bm_b.verts[:] + bm_b.edges[:] + bm_b.faces[:],
            dist=1e-5,
            plane_co=(-1.80, 0.0, 0.0),
            plane_no=(-1.0, 0.0, 0.0),
            use_snap_center=False,
            clear_outer=True,
            clear_inner=False,
        )
        bm_b.to_mesh(base_obj.data)
        bm_b.free()
        base_obj.data.transform(Matrix.Translation((-0.40, 0.0, 0.0)))
        base_obj.data.update()
        cut_lo, cut_hi = -2.20, 3.16
    else:
        # W1-06 (9.00m): two Master W1-01 halves -> exact 0.0000m W1-01 join at BOTH -4.50 & +4.50
        base_l = build_base_geometry("w1_01_gallery_straight", keep_in_scene=False)
        bm_l = bmesh.new()
        bm_l.from_mesh(base_l.data)
        bmesh.ops.bisect_plane(
            bm_l,
            geom=bm_l.verts[:] + bm_l.edges[:] + bm_l.faces[:],
            dist=1e-5,
            plane_co=(0.50, 0.0, 0.0),
            plane_no=(1.0, 0.0, 0.0),
            use_snap_center=False,
            clear_outer=True,
            clear_inner=False,
        )
        bm_l.to_mesh(base_l.data)
        bm_l.free()
        base_l.data.transform(Matrix.Translation((-0.50, 0.0, 0.0)))
        base_l.data.update()

        base_r = build_base_geometry("w1_01_gallery_straight", keep_in_scene=False)
        bm_r = bmesh.new()
        bm_r.from_mesh(base_r.data)
        bmesh.ops.bisect_plane(
            bm_r,
            geom=bm_r.verts[:] + bm_r.edges[:] + bm_r.faces[:],
            dist=1e-5,
            plane_co=(-0.50, 0.0, 0.0),
            plane_no=(-1.0, 0.0, 0.0),
            use_snap_center=False,
            clear_outer=True,
            clear_inner=False,
        )
        bm_r.to_mesh(base_r.data)
        bm_r.free()
        base_r.data.transform(Matrix.Translation((0.50, 0.0, 0.0)))
        base_r.data.update()

        bpy.ops.object.select_all(action="DESELECT")
        base_l.select_set(True)
        base_r.select_set(True)
        bpy.context.view_layer.objects.active = base_l
        bpy.ops.object.join()
        base_obj = base_l
        cut_lo, cut_hi = -3.48, 3.48

    base_obj.name = f"{slug}_base"
    pts1 = np.array([v.co[:] for v in base_obj.data.vertices])
    wall_y1 = float(np.percentile(np.abs(pts1[(pts1[:, 2] >= 0.30) & (pts1[:, 2] <= 2.00), 1]), 98))
    eave_pts1 = pts1[(np.abs(pts1[:, 1]) > 2.90) & (pts1[:, 2] > 2.50)]
    eave_y1 = float(np.percentile(np.abs(eave_pts1[:, 1]), 98))
    max_y1 = float(np.abs(pts1[:, 1]).max())
    eave_z1 = float(eave_pts1[:, 2].mean())
    ridge_z1 = float(pts1[:, 2].max())

    # Remove ONLY lower front (-Y) and back (+Y) facade panels on base_obj where gate doors sit
    bm1 = bmesh.new()
    bm1.from_mesh(base_obj.data)
    z_transom = 2.22
    for plane_co, plane_no in [
        ((0.0, 0.0, z_transom), (0.0, 0.0, 1.0)),
        ((cut_lo, 0.0, 0.0), (-1.0, 0.0, 0.0)),
        ((cut_hi, 0.0, 0.0), (1.0, 0.0, 0.0)),
    ]:
        bm1.faces.ensure_lookup_table()
        cfaces = [
            f for f in bm1.faces
            if abs(f.calc_center_median().y) >= 0.80 and f.calc_center_median().z <= 2.45
        ]
        cedges = list({e for f in cfaces for e in f.edges})
        cverts = list({v for f in cfaces for v in f.verts})
        if cfaces:
            bmesh.ops.bisect_plane(
                bm1,
                geom=cverts + cedges + cfaces,
                dist=1e-5,
                plane_co=plane_co,
                plane_no=plane_no,
                use_snap_center=False,
                clear_outer=False,
                clear_inner=False,
            )
    bm1.faces.ensure_lookup_table()
    del1 = [
        f for f in bm1.faces
        if cut_lo <= f.calc_center_median().x <= cut_hi
        and abs(f.calc_center_median().y) >= 0.80
        and f.calc_center_median().z <= z_transom
    ]
    if del1:
        bmesh.ops.delete(bm1, geom=del1, context="FACES")
        for e in [e for e in bm1.edges if not e.link_faces]:
            bm1.edges.remove(e)
        for v in [v for v in bm1.verts if not v.link_faces]:
            bm1.verts.remove(v)
    bm1.to_mesh(base_obj.data)
    bm1.free()
    base_obj.data.update()

    # Load and normalize calibrated Tripo v2 2-tier yaguramon source
    hero_src = _normalize_single_pbr(
        f"{slug}_src_v2",
        keep_in_scene=False,
        trim_override="none",
        src_slug_override=v2_src_slug,
        cal_slug_override=v2_src_slug,
        dims_override=dims,
        z_rot_override=-90.0,
        body_mode_override="hero_wall",
    )

    # Guarantee upper flared irimoya roof overhang strictly clears W1-01 ridge (minZ >= 4.88m)
    up_eave_pts = [
        v.co.z for v in hero_src.data.vertices
        if v.co.z > 4.55 and (abs(v.co.y) > 2.05 or abs(v.co.x) > (2.55 if not connect_both_ends else 3.35))
    ]
    if up_eave_pts:
        up_min_z = min(up_eave_pts)
        target_up_z = 4.92 if not connect_both_ends else 4.95
        if up_min_z < target_up_z:
            lift = target_up_z - up_min_z
            for v in hero_src.data.vertices:
                if v.co.z >= 4.55:
                    v.co.z += lift
                elif v.co.z > 3.55:
                    t = (v.co.z - 3.55) / 1.00
                    v.co.z += lift * t
            hero_src.data.update()

    # Cleanly slice hero_src into disjoint watertight sub-patches
    patches = []

    # Piece 1: Lower gate doors & guard wings aligned flush to base_obj +-2.20 walls
    fac_hi = 2.24
    fac_hi_x = cut_hi
    p_facade_planes = [
        ((0.0, 0.0, fac_hi), (0.0, 0.0, 1.0)),
        ((fac_hi_x, 0.0, 0.0), (1.0, 0.0, 0.0)),
    ] + ([((cut_lo, 0.0, 0.0), (-1.0, 0.0, 0.0))] if connect_both_ends else [])
    p_facade = _bisect_slice_copy(hero_src, f"{slug}_p_facade", p_facade_planes)
    pts_f = np.array([v.co[:] for v in p_facade.data.vertices])
    yf_pos = float(np.percentile(pts_f[pts_f[:, 1] > 1.0, 1], 98)) if (pts_f[:, 1] > 1.0).any() else wall_y1
    yf_neg = float(np.percentile(np.abs(pts_f[pts_f[:, 1] < -1.0, 1]), 98)) if (pts_f[:, 1] < -1.0).any() else wall_y1
    zf_max = float(pts_f[:, 2].max())
    for v in p_facade.data.vertices:
        if v.co.y > 0.80:
            v.co.y *= (wall_y1 + 0.004) / max(yf_pos, 1e-4)
        elif v.co.y < -0.80:
            v.co.y *= (wall_y1 + 0.004) / max(yf_neg, 1e-4)
        if zf_max > 0.1:
            v.co.z *= 2.22 / zf_max
        if v.co.z <= 0.30 and abs(v.co.y) > wall_y1 + 0.02:
            v.co.y = math.copysign(wall_y1 + 0.02, v.co.y)
        if 0.0 <= v.co.z < 0.020:
            v.co.z = 0.020
    p_facade.data.update()
    patches.append(p_facade)

    # Piece 2 (W1-05 only): finished -X free end [-inf, -2.18] gable/eaves (2.20 <= z <= 4.75)
    if not connect_both_ends:
        p_end = _bisect_slice_copy(
            hero_src,
            f"{slug}_p_free_end",
            [
                ((-2.18, 0.0, 0.0), (1.0, 0.0, 0.0)),
                ((0.0, 0.0, 2.20), (0.0, 0.0, -1.0)),
                ((0.0, 0.0, 4.75), (0.0, 0.0, 1.0)),
            ],
        )
        pts_e = np.array([v.co[:] for v in p_end.data.vertices])
        pts_h_end = np.array([v.co[:] for v in hero_src.data.vertices if v.co.x <= -2.18 and 0.30 <= v.co.z <= 2.00])
        end_wall_y = float(np.percentile(np.abs(pts_h_end[:, 1]), 98)) if len(pts_h_end) else float(yf_pos)
        end_eave_pts = pts_e[(np.abs(pts_e[:, 1]) > 2.65) & (pts_e[:, 2] > 2.20)]
        end_eave_y = float(np.percentile(np.abs(end_eave_pts[:, 1]), 98))
        end_max_y = float(np.abs(pts_e[:, 1]).max())
        end_eave_z = float(end_eave_pts[:, 2].mean())
        end_ridge_z = float(pts_e[:, 2].max())
        src_y_bp = [0.0, end_wall_y, end_eave_y, max(end_max_y, end_eave_y + 1e-3)]
        dst_y_bp = [0.0, wall_y1 + 0.003, eave_y1 + 0.005, max_y1 + 0.005]
        src_z_bp = [0.0, 2.20, end_eave_z, end_ridge_z]
        dst_z_bp = [0.0, 2.20, eave_z1, ridge_z1]
        for v in p_end.data.vertices:
            y_abs = abs(v.co.y)
            y_new = float(np.interp(y_abs, src_y_bp, dst_y_bp))
            v.co.y = math.copysign(y_new, v.co.y) if y_abs > 1e-6 else 0.0
            v.co.z = float(np.interp(v.co.z, src_z_bp, dst_z_bp))
        p_end.data.update()
        patches.append(p_end)

    # Piece 3: Upper yagura watchroom shaft (inset inside +-x_watch, z in [3.45, 4.92])
    x_watch = 2.35 if not connect_both_ends else 3.20
    p_watch = _bisect_slice_copy(
        hero_src,
        f"{slug}_p_watch",
        [
            ((0.0, 0.0, 3.45), (0.0, 0.0, -1.0)),
            ((0.0, 0.0, 4.92), (0.0, 0.0, 1.0)),
            ((-x_watch, 0.0, 0.0), (-1.0, 0.0, 0.0)),
            ((x_watch, 0.0, 0.0), (1.0, 0.0, 0.0)),
        ],
    )
    patches.append(p_watch)

    # Piece 4: Grand upper irimoya roof & finial crown (z >= 4.90)
    p_upper_roof = _bisect_slice_copy(
        hero_src,
        f"{slug}_p_upper_roof",
        [((0.0, 0.0, 4.90), (0.0, 0.0, -1.0))],
    )
    patches.append(p_upper_roof)

    # Remove full un-sliced hero_src & join patches into one clean hero_patch
    bpy.data.objects.remove(hero_src, do_unlink=True)
    bpy.ops.object.select_all(action="DESELECT")
    for p in patches:
        p.select_set(True)
    bpy.context.view_layer.objects.active = patches[0]
    if len(patches) > 1:
        bpy.ops.object.join()
    hero_patch = patches[0]
    hero_patch.name = f"{slug}_hero_patch"

    bm_join = bmesh.new()
    bm_join.from_mesh(base_obj.data)
    bm_join.normal_update()
    if not connect_both_ends:
        cap_faces = [
            f for f in bm_join.faces
            if f.calc_center_median().x > 3.595 and f.normal.x > 0.90
        ]
    else:
        cap_faces = [
            f for f in bm_join.faces
            if abs(f.calc_center_median().x) > 4.495 and abs(f.normal.x) > 0.90
        ]
    if cap_faces:
        bmesh.ops.delete(bm_join, geom=cap_faces, context="FACES")
        orphan_edges = [e for e in bm_join.edges if not e.link_faces]
        if orphan_edges:
            bmesh.ops.delete(bm_join, geom=orphan_edges, context="EDGES")
        orphan_verts = [v for v in bm_join.verts if not v.link_faces]
        if orphan_verts:
            bmesh.ops.delete(bm_join, geom=orphan_verts, context="VERTS")
        bm_join.to_mesh(base_obj.data)
        base_obj.data.update()
    bm_join.free()

    out = _pack_dual_atlas(base_obj, hero_patch, "w1_01_gallery_straight", v2_src_slug, slug)
    print(f"DERIVED_GATEHOUSE {slug}: verts={len(out.data.vertices)}, connect_both={connect_both_ends}")
    return out


def _build_miter_corner(slug, src_straight_slug, leg_end, wall_depth):
    """Build 100% Tripo-sculpted 45-degree concave L-corner from normalized straight PBR mesh.
    Outer faces lie along -Y (y = -wall_depth/2) and +X (x = +wall_depth/2);
    flush join planes lie at x = -leg_end and y = +leg_end.
    """
    bpy.ops.wm.read_factory_settings(use_empty=True)
    leg_a = build_base_geometry(src_straight_slug, keep_in_scene=False)
    leg_a.name = f"{slug}_leg_a"
    fill_uv = sample_wall_uv(leg_a, z_lo=0.20, z_hi=1.60)

    # Duplicate mesh data for Leg B BEFORE clipping Leg A
    leg_b_data = leg_a.data.copy()
    leg_b = bpy.data.objects.new(f"{slug}_leg_b", leg_b_data)
    bpy.context.scene.collection.objects.link(leg_b)

    # Clip Leg A: keep x + y <= 0 and x >= -leg_end
    bm_a = bmesh.new()
    bm_a.from_mesh(leg_a.data)
    bm_a.verts.ensure_lookup_table()
    uv_a = bm_a.loops.layers.uv.active or bm_a.loops.layers.uv.new("UVMap")
    _bisect_and_cap(bm_a, uv_a, (0.0, 0.0, 0.0), (1.0, 1.0, 0.0), fill_uv, strict=False)
    _bisect_and_cap(bm_a, uv_a, (-leg_end, 0.0, 0.0), (-1.0, 0.0, 0.0), fill_uv, strict=True)
    bm_a.to_mesh(leg_a.data)
    bm_a.free()
    leg_a.data.update()

    # Rotate Leg B +90 deg CCW around Z, clip x + y >= 0 and y <= +leg_end
    leg_b.data.transform(Matrix.Rotation(math.pi * 0.5, 4, "Z"))
    leg_b.data.update()
    bm_b = bmesh.new()
    bm_b.from_mesh(leg_b.data)
    bm_b.verts.ensure_lookup_table()
    uv_b = bm_b.loops.layers.uv.active or bm_b.loops.layers.uv.new("UVMap")
    _bisect_and_cap(bm_b, uv_b, (0.0, 0.0, 0.0), (-1.0, -1.0, 0.0), fill_uv, strict=False)
    _bisect_and_cap(bm_b, uv_b, (0.0, leg_end, 0.0), (0.0, 1.0, 0.0), fill_uv, strict=True)
    bm_b.to_mesh(leg_b.data)
    bm_b.free()
    leg_b.data.update()

    bpy.ops.object.select_all(action="DESELECT")
    leg_a.select_set(True)
    leg_b.select_set(True)
    bpy.context.view_layer.objects.active = leg_a
    bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = slug

    # Keep exact world corner alignment: miter line x + y = 0, join planes x = -leg_end, y = +leg_end
    zs = [v.co.z for v in obj.data.vertices]
    obj.data.transform(Matrix.Translation((0.0, 0.0, -min(zs))))
    obj.data.update()
    print(f"MITER_CORNER_BUILT {slug}: from {src_straight_slug}, leg_end={leg_end:.2f}m, wall_depth={wall_depth:.2f}m")
    return obj


def build_base_geometry(slug, keep_in_scene=True):
    slug, _out_glb, dims, _z_rot_deg, body_mode, _trim_mode, _skirt_mode, _label = SPEC_BY_SLUG[slug]
    if body_mode == "miter_l1":
        return _build_miter_corner(slug, "w1_01_gallery_straight", leg_end=3.30, wall_depth=4.40)
    if body_mode == "miter_l2":
        return _build_miter_corner(slug, "w2_01_parapet_straight", leg_end=1.10, wall_depth=0.85)
    if body_mode == "miter_l1_forecourt":
        return _build_miter_corner(slug, "w1_10_forecourt_wall", leg_end=1.10, wall_depth=0.85)
    if body_mode == "derived_l1_doorway":
        return _build_derived_l1_doorway()
    if body_mode == "derived_l1_endcap":
        return _build_derived_l1_endcap()
    if body_mode == "derived_l1_gatehouse_sw":
        return _build_derived_l1_gatehouse(slug, "w1_05_sw_gatehouse_v2", dims, connect_both_ends=False)
    if body_mode == "derived_l1_gatehouse_nw":
        return _build_derived_l1_gatehouse(slug, "w1_06_nw_mid_gate_v2", dims, connect_both_ends=True)
    obj = _normalize_single_pbr(slug, keep_in_scene=keep_in_scene)
    if slug in ("w1_01_gallery_straight", "w1_10_forecourt_wall", "w2_01_parapet_straight", "w2_06_rear_cloister"):
        obj = symmetrize_modular_straight(obj, slug, dims)
    elif slug == "w1_07_nw_belfry_gate":
        # Rigid lower shikkui shaft lift (+1.10 m -> 10.90 m total) so balcony clears W1-01 ridge
        for v in obj.data.vertices:
            if v.co.z > 3.55:
                v.co.z += 1.10
            elif v.co.z >= 0.50:
                t = (v.co.z - 0.50) / (3.55 - 0.50)
                v.co.z = 0.50 + t * (4.65 - 0.50)
        obj.data.update()
    elif slug == "w2_04_corner_turret":
        # Rigid lower shikkui shaft lift (+1.25 m -> 7.05 m total) so balcony clears W2-06 2.85 m ridge
        for v in obj.data.vertices:
            if v.co.z > 1.85:
                v.co.z += 1.25
            elif v.co.z >= 0.35:
                t = (v.co.z - 0.35) / (1.85 - 0.35)
                v.co.z = 0.35 + t * (3.10 - 0.35)
        obj.data.update()
    return obj


def _add_skirt_box(bm, uv_layer, x0, x1, y0, y1, z0, z1, wall_uv):
    cx, cy, cz = 0.5 * (x0 + x1), 0.5 * (y0 + y1), 0.5 * (z0 + z1)
    sx, sy, sz = x1 - x0, y1 - y0, z1 - z0
    if sx <= 0.05 or sy <= 0.05 or sz <= 0.02:
        return
    mat = Matrix.Translation((cx, cy, cz)) @ Matrix.Diagonal((sx, sy, sz, 1.0))
    res = bmesh.ops.create_cube(bm, size=1.0, matrix=mat)
    cverts = set(res["verts"])
    cfaces = [f for f in bm.faces if all(v in cverts for v in f.verts)]
    bmesh.ops.recalc_face_normals(bm, faces=cfaces)
    for f in [f for f in cfaces if abs(f.normal.z) > 0.8]:
        bm.faces.remove(f)
    d = 0.004
    c_uvs = [
        Vector((wall_uv.x - d, wall_uv.y - d)),
        Vector((wall_uv.x + d, wall_uv.y - d)),
        Vector((wall_uv.x + d, wall_uv.y + d)),
        Vector((wall_uv.x - d, wall_uv.y + d)),
    ]
    for f in [f for f in bm.faces if f.is_valid and all(v in cverts for v in f.verts)]:
        f.material_index = 0
        for k, loop in enumerate(f.loops):
            loop[uv_layer].uv = c_uvs[k % 4]


def add_vertical_skirt(obj, slug, dims, skirt_mode):
    tx, ty, tz = dims
    wall_uv = sample_wall_uv(obj, z_lo=0.10 * tz, z_hi=0.50 * tz)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    uv_layer = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")

    depth_map = {
        "coping_06": 0.06,
        "coping_06_corner": 0.06,
        "portal_piers_06": 0.06,
        "ground_60": 0.60,
        "ground_60_corner": 0.60,
        "ground_140": 1.40,
        "ground_320": 3.20,
    }
    depth = depth_map[skirt_mode]
    tuck = 0.08 if min(tx, ty) > 1.2 else 0.05

    if slug in ("w1_05_sw_gatehouse", "w1_06_nw_mid_gate", "w2_04_corner_turret"):
        bm.normal_update()
        coping_bottom_faces = [
            f for f in bm.faces
            if f.normal.z < -0.85 and f.calc_center_median().z <= 0.025
        ]
        if coping_bottom_faces:
            bmesh.ops.delete(bm, geom=coping_bottom_faces, context="FACES")
            orphan_edges = [e for e in bm.edges if not e.link_faces]
            if orphan_edges:
                bmesh.ops.delete(bm, geom=orphan_edges, context="EDGES")
            orphan_verts = [v for v in bm.verts if not v.link_faces]
            if orphan_verts:
                bmesh.ops.delete(bm, geom=orphan_verts, context="VERTS")
        if slug == "w2_04_corner_turret":
            for v in bm.verts:
                if 0.0 <= v.co.z < 0.020:
                    v.co.z = 0.020
            bm.normal_update()

    base_vs = [v.co for v in bm.verts if -0.02 <= v.co.z <= 0.18 * tz]
    bx0 = min(c.x for c in base_vs)
    bx1 = max(c.x for c in base_vs)
    by0 = min(c.y for c in base_vs)
    by1 = max(c.y for c in base_vs)

    if skirt_mode in ("coping_06_corner", "ground_60_corner"):
        # L-shaped two-leg skirt matching corner footprint cleanly
        half_d = 2.20 if tx > 3.0 else 0.425
        _add_skirt_box(bm, uv_layer, bx0 + 0.02, half_d - tuck, -half_d + tuck, half_d - tuck, -depth, 0.02, wall_uv)
        _add_skirt_box(bm, uv_layer, -half_d + tuck, half_d - tuck, half_d - tuck, by1 - 0.02, -depth, 0.02, wall_uv)
    elif skirt_mode == "portal_piers_06":
        # Two flanking pier skirts keeping central walkthrough archway strictly open
        span_x = bx1 - bx0
        pier_w = max(0.60, span_x * 0.24)
        _add_skirt_box(bm, uv_layer, bx0 + tuck, bx0 + tuck + pier_w, by0 + tuck, by1 - tuck, -depth, 0.02, wall_uv)
        _add_skirt_box(bm, uv_layer, bx1 - tuck - pier_w, bx1 - tuck, by0 + tuck, by1 - tuck, -depth, 0.02, wall_uv)
    else:
        _add_skirt_box(bm, uv_layer, bx0 + tuck, bx1 - tuck, by0 + tuck, by1 - tuck, -depth, 0.02, wall_uv)

    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def point_obj(o, loc, target):
    o.location = Vector(loc)
    o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()


def setup_studio_scene(dist, tgt_z, sun_loc=None, sun_energy=2.7):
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
    bg.inputs[0].default_value = (0.62, 0.66, 0.72, 1.0)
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

    s_loc = sun_loc or (dist * 0.9, -dist * 1.1, dist * 1.4)
    add_light("KeySun", "SUN", s_loc, sun_energy, (1.0, 0.96, 0.90))
    add_light("FillBack", "AREA", (-dist * 0.9, dist * 1.2, dist * 0.9), 420.0 * (dist / 10.0) ** 2, (0.86, 0.92, 1.0), size=dist * 0.9)
    add_light("RimSide", "AREA", (dist * 1.1, -dist * 0.6, dist * 0.9), 260.0 * (dist / 10.0) ** 2, (1.0, 0.95, 0.88), size=dist * 0.8)

    cam_d = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    scene.camera = cam
    return scene, cam


def stitch_2x2(panels, title, out_path):
    py = f"""
from PIL import Image, ImageDraw
panels = {panels!r}
title = {title!r}
imgs = [Image.open(p).convert("RGB") for p, _ in panels]
pw, ph = imgs[0].size
pad = 12
header_h = 40
label_h = 28
W = pw * 2 + pad * 3
H = header_h + (ph + label_h) * 2 + pad * 3
canvas = Image.new("RGB", (W, H), (24, 26, 32))
draw = ImageDraw.Draw(canvas)
draw.text((pad + 4, 12), title, fill=(238, 234, 224))
coords = [(0, 0), (1, 0), (0, 1), (1, 1)]
for (im, (_, lbl)), (cx, cy) in zip(zip(imgs, panels), coords):
    x0 = pad + cx * (pw + pad)
    y0 = header_h + pad + cy * (ph + label_h + pad)
    draw.rectangle([x0, y0, x0 + pw, y0 + label_h], fill=(38, 41, 49))
    draw.text((x0 + 10, y0 + 7), lbl, fill=(228, 224, 212))
    canvas.paste(im, (x0, y0 + label_h))
canvas.save({out_path!r})
"""
    subprocess.run([find_uv_bin(), "run", "--with", "pillow", "python3", "-c", py], check=True)


def render_pbr_studio_sheet(obj, slug, title, bbox, z_range):
    nx, ny, _nz = bbox
    above_h = z_range[1]
    horiz = max(nx, ny)
    dist = max(horiz * 1.18, above_h * 1.48)
    tgt_z = above_h * 0.46
    tgt = Vector((0.0, 0.0, tgt_z))
    scene, cam = setup_studio_scene(dist, tgt_z)

    bpy.ops.mesh.primitive_plane_add(size=max(horiz * 6.0, 40.0), location=(0.0, 0.0, 0.0))
    ground = bpy.context.active_object
    gmat = bpy.data.materials.new("GraniteCoping")
    gmat.use_nodes = True
    gbsdf = gmat.node_tree.nodes["Principled BSDF"]
    gbsdf.inputs["Base Color"].default_value = (0.52, 0.51, 0.49, 1.0)
    gbsdf.inputs["Roughness"].default_value = 0.85
    ground.data.materials.append(gmat)

    views = [
        ("front", "Outer Front (-Y / glTF +Z)", (0.0, -dist * 1.55, tgt_z + dist * 0.08), 42),
        ("back", "Courtyard Back (+Y / glTF -Z)", (0.0, dist * 1.55, tgt_z + dist * 0.08), 42),
        ("front3q", "Front 3/4", (-dist * 1.05, -dist * 1.25, tgt_z + dist * 0.45), 42),
        ("game_iso", "Game Iso", (dist * 1.15, -dist * 1.15, tgt_z + dist * 1.05), 42),
    ]
    panels = []
    for tag, lbl, loc, lens in views:
        point_obj(cam, loc, tgt)
        cam.data.type = "PERSP"
        cam.data.lens = lens
        p = os.path.join(OUT_DIR, f"{slug}_{tag}.png")
        scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        panels.append((p, lbl))

    sheet_path = os.path.join(OUT_DIR, f"{slug}_pbr_sheet.png")
    stitch_2x2(panels, title, sheet_path)
    print(f"PBR_SHEET {sheet_path}")


def process_slug(slug):
    slug, out_glb, dims, _z_rot_deg, _body_mode, _trim_mode, skirt_mode, label = SPEC_BY_SLUG[slug]
    obj = build_base_geometry(slug, keep_in_scene=True)

    add_vertical_skirt(obj, slug, dims, skirt_mode)
    apply_clean_normals(obj, slug)

    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    mats = len(obj.data.materials)
    assert mats == 1, f"{slug} expected 1 material, got {mats}"
    bbox = (max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))
    z_range = (min(zs), max(zs))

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
        f"EXPORTED {out_glb}: {sz_mb:.2f} MB, tris={tris}, mats={glb_mats}, "
        f"bbox=({bbox[0]:.2f},{bbox[1]:.2f},{bbox[2]:.2f}), z=[{z_range[0]:.2f},{z_range[1]:.2f}]"
    )
    title = f"{label} | {sz_mb:.2f} MB, {tris} tris, bbox=({bbox[0]:.2f}x{bbox[1]:.2f}x{bbox[2]:.2f}m)"
    render_pbr_studio_sheet(obj, slug, title, bbox, z_range)
    return {
        "out_glb": dst,
        "mb": round(sz_mb, 3),
        "tris": tris,
        "verts": len(obj.data.vertices),
        "bbox_m": [round(x, 3) for x in bbox],
        "z_range_m": [round(x, 3) for x in z_range],
    }


def _import_placed(glb_path, name, loc, rot_z_deg=0.0, scale=(1.0, 1.0, 1.0)):
    bpy.ops.import_scene.gltf(filepath=glb_path)
    objs = [o for o in bpy.context.selected_objects if o.type == "MESH"]
    for i, o in enumerate(objs):
        o.name = f"{name}_{i}"
    root = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(root)
    for o in objs:
        o.parent = root
    root.location = Vector(loc)
    root.rotation_euler = (0.0, 0.0, math.radians(rot_z_deg))
    root.scale = Vector(scale)
    return root


def _add_scale_human(loc, name):
    bpy.ops.mesh.primitive_cylinder_add(radius=0.28, depth=1.85, location=(loc[0], loc[1], loc[2] + 0.925))
    h = bpy.context.active_object
    h.name = name
    mat = bpy.data.materials.new(f"{name}_mat")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.88, 0.18, 0.14, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.65
    h.data.materials.append(mat)


def render_seam_fit_check(out_name="seam_fit_wave1.png"):
    """Mount exported wall-tops onto Phase 1 shikkui retaining walls at 1:1 metric scale under grazing sun."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    base_c = os.path.join(ASSETS, "tsuma_shikkui_corner_outer.glb")
    base_a = os.path.join(ASSETS, "tsuma_shikkui_straight_a.glb")
    base_b = os.path.join(ASSETS, "tsuma_shikkui_straight_b.glb")

    if os.path.exists(base_c):
        _import_placed(base_c, "BaseL1_C", (0.0, 0.0, 0.0))
        _import_placed(base_a, "BaseL1_S1", (-7.30, 0.0, 0.0))
        _import_placed(base_b, "BaseL1_S2", (-15.30, 0.0, 0.0))
        _import_placed(base_a, "BaseL1_S3", (-23.30, 0.0, 0.0))
        _import_placed(base_b, "BaseL1_S4", (-31.30, 0.0, 0.0))
        _import_placed(base_a, "BaseL1_N1", (0.0, 7.30, 0.0), rot_z_deg=-90.0)

    # Shikkui L1 coping top sits at Z=4.60, centerline Y=+1.09
    _import_placed(os.path.join(ASSETS, "tsuma_w1_03_gallery_corner.glb"), "TopL1_Corner", (-1.09, 1.09, 4.60))
    _import_placed(os.path.join(ASSETS, "tsuma_w1_01_gallery_straight.glb"), "TopL1_S1", (-8.39, 1.09, 4.60))
    _import_placed(os.path.join(ASSETS, "tsuma_w1_02_gallery_doorway.glb"), "TopL1_S2", (-16.39, 1.09, 4.60))
    _import_placed(os.path.join(ASSETS, "tsuma_w1_01_gallery_straight.glb"), "TopL1_S1b", (-24.39, 1.09, 4.60))
    _import_placed(os.path.join(ASSETS, "tsuma_w1_04_gallery_endcap.glb"), "TopL1_End", (-1.09, 6.39, 4.60), rot_z_deg=90.0)

    # Level 2 assembly behind L1 on raised 2.2m base (Z=4.60..10.20)
    if os.path.exists(base_a):
        _import_placed(base_a, "BaseL2_S1", (-7.30, 14.0, 4.60), scale=(1.0, 0.50, 5.60 / 4.60))
        _import_placed(base_b, "BaseL2_S2", (-15.30, 14.0, 4.60), scale=(1.0, 0.50, 5.60 / 4.60))
        _import_placed(base_c, "BaseL2_C", (0.0, 14.0, 4.60), scale=(0.50, 0.50, 5.60 / 4.60))
    _import_placed(os.path.join(ASSETS, "tsuma_w2_02_parapet_corner.glb"), "TopL2_Corner", (-0.545, 14.545, 10.20))
    _import_placed(os.path.join(ASSETS, "tsuma_w2_01_parapet_straight.glb"), "TopL2_Par_a", (-5.645, 13.97, 10.20))
    _import_placed(os.path.join(ASSETS, "tsuma_w2_01_parapet_straight.glb"), "TopL2_Par_b", (-13.645, 13.97, 10.20))
    if os.path.exists(os.path.join(ASSETS, "tsuma_w2_04_corner_turret.glb")):
        _import_placed(os.path.join(ASSETS, "tsuma_w2_04_corner_turret.glb"), "TopL2_Turret", (-18.60, 14.00, 10.20))
    else:
        _import_placed(os.path.join(ASSETS, "tsuma_w2_03_parapet_endpier.glb"), "TopL2_Pier", (-18.00, 14.00, 10.20))
    if os.path.exists(os.path.join(ASSETS, "tsuma_w2_06_rear_cloister.glb")):
        _import_placed(os.path.join(ASSETS, "tsuma_w2_06_rear_cloister.glb"), "TopL2_Cloister_a", (-6.0, 21.0, 10.20))
        _import_placed(os.path.join(ASSETS, "tsuma_w2_06_rear_cloister.glb"), "TopL2_Cloister_b", (2.0, 21.0, 10.20))
        if os.path.exists(os.path.join(ASSETS, "tsuma_w2_04_corner_turret.glb")):
            _import_placed(os.path.join(ASSETS, "tsuma_w2_04_corner_turret.glb"), "TopL2_Turret_Cloister", (-11.60, 21.0, 10.20))

    if os.path.exists(os.path.join(ASSETS, "tsuma_w1_05_sw_gatehouse.glb")):
        _import_placed(os.path.join(ASSETS, "tsuma_w1_05_sw_gatehouse.glb"), "TopL1_SWGate", (-31.99, 1.09, 4.60))
    if os.path.exists(os.path.join(ASSETS, "tsuma_w1_09_se_keep.glb")):
        _import_placed(os.path.join(ASSETS, "tsuma_w1_09_se_keep.glb"), "TopL1_SEKeep", (12.0, 8.0, 0.0))

    _add_scale_human((-16.09, 4.20, 4.60), "ScaleGuard_L1_Doorway")
    _add_scale_human((-8.09, 4.20, 4.60), "ScaleGuard_L1_Gallery")
    _add_scale_human((-5.65, 15.20, 10.20), "ScaleGuard_L2_Patrol")

    # Grazing afternoon directional sun to expose any roof sheen or facet mismatch
    scene, cam = setup_studio_scene(28.0, 6.5, sun_loc=(-32.0, -24.0, 21.0), sun_energy=4.2)
    bpy.ops.mesh.primitive_plane_add(size=140.0, location=(-10.0, 8.0, 0.0))
    g = bpy.context.active_object
    gm = bpy.data.materials.new("CourtEarth")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.45, 0.42, 0.36, 1.0)
    g.data.materials.append(gm)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-15.0, 12.0, 2.30))
    d1 = bpy.context.active_object
    d1.scale = (38.0, 16.0, 4.60)
    d1.data.materials.append(gm)

    views = [
        ("outer3q", "Outer Shikkui Base + L1/L2 Wall-Tops", (-28.0, -26.0, 24.0), (-12.0, 6.0, 5.5), 38),
        ("courtyard", "Inner Courtyard Doorway + 1.85m Scale Guards", (-24.0, 26.0, 22.0), (-12.0, 6.0, 6.0), 38),
        ("miter_close", "Miter Corner Seam + Coping Fit", (-14.0, -14.0, 14.0), (-4.0, 1.5, 6.2), 45),
        ("l2_close", "L2 Parapet + Patrol Walk + Cloister", (-18.0, 2.0, 20.0), (-8.0, 14.5, 10.8), 42),
    ]
    panels = []
    for tag, lbl, loc, t, lens in views:
        point_obj(cam, loc, t)
        cam.data.type = "PERSP"
        cam.data.lens = lens
        p = os.path.join(OUT_DIR, f"{out_name}_{tag}.png")
        scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        panels.append((p, lbl))

    sheet_path = os.path.join(OUT_DIR, out_name)
    stitch_2x2(panels, f"Amaterasu Phase 2 Seam-Fit & 1.85m Scale Check ({out_name})", sheet_path)
    print(f"SEAM_FIT_SHEET {sheet_path}")

    # Close-up 2x2 seam & roof sheen inspection sheet under grazing afternoon sun
    close_views = [
        ("sw_run", "Outer SW Wall Run (W1-05+01+02+01+03 Grazing Sun)", (-30.0, -22.0, 16.5), (-16.0, 1.1, 6.5), 44),
        ("court_seams", "Courtyard Seams (W1-01 + W1-02 + W1-01 + Corner)", (-11.0, 10.5, 8.6), (-16.0, 2.2, 6.2), 45),
        ("endcap_seam", "Outer Endcap Seam (W1-04 + W1-03 + W1-01)", (9.5, 10.0, 12.5), (-1.1, 5.0, 6.8), 48),
        ("l2_seams", "L2 Seams (W2-04+01+01+02 & W2-06+06)", (-20.0, 4.0, 20.0), (-8.0, 17.0, 12.0), 46),
    ]
    close_panels = []
    for tag, lbl, loc, t, lens in close_views:
        point_obj(cam, loc, t)
        cam.data.type = "PERSP"
        cam.data.lens = lens
        p = os.path.join(OUT_DIR, f"seam_closeup_{tag}.png")
        scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        close_panels.append((p, lbl))
    close_sheet = os.path.join(OUT_DIR, "seam_closeups.png")
    stitch_2x2(close_panels, "Amaterasu Wall Kit Close-Up Seam & Roof Sheen Audit", close_sheet)
    print(f"SEAM_CLOSEUPS_SHEET {close_sheet}")


def audit_kit_pbr_parity():
    """Verify PBR uniformity across all 17 exported GLBs in assets/models/."""
    py = f"""
import glob, json, struct, os, io
import numpy as np
from PIL import Image

glbs = sorted(glob.glob(os.path.join({ASSETS!r}, "tsuma_w*.glb")))
assert len(glbs) == 17, f"Expected 17 GLBs, found {{len(glbs)}}"

rows = []
print(f"{{'Asset':<34}} | {{'RoofR p10/p50/p90':<18}} | {{'RoofM90':>7}} | {{'PlasR p50':>9}} | {{'Roof RGB':<17}} | {{'Plas RGB':<17}} | {{'MB':>5}}")
print("-" * 124)
for path in glbs:
    name = os.path.basename(path)
    sz_mb = os.path.getsize(path) / (1024 * 1024)
    assert sz_mb < 12.0, f"{{name}} exceeds 12 MB: {{sz_mb:.2f}}"
    with open(path, "rb") as f:
        f.read(12)
        c0_len, _ = struct.unpack("<II", f.read(8))
        gltf = json.loads(f.read(c0_len).decode("utf-8"))
        c1_len, _ = struct.unpack("<II", f.read(8))
        bin_data = f.read(c1_len)
    mat = gltf["materials"][0]
    pbr = mat["pbrMetallicRoughness"]
    def load_img(tex_ref):
        img_idx = gltf["textures"][tex_ref["index"]]["source"]
        im_def = gltf["images"][img_idx]
        bv = gltf["bufferViews"][im_def["bufferView"]]
        raw = bin_data[bv.get("byteOffset", 0):bv.get("byteOffset", 0) + bv["byteLength"]]
        return np.asarray(Image.open(io.BytesIO(raw)).convert("RGB"), dtype=np.float32) / 255.0

    bc = load_img(pbr["baseColorTexture"])
    mr = load_img(pbr["metallicRoughnessTexture"])
    if bc.shape != mr.shape:
        bc = np.asarray(Image.fromarray((bc * 255).astype(np.uint8)).resize((mr.shape[1], mr.shape[0])), dtype=np.float32) / 255.0
    lum = 0.2126 * bc[:, :, 0] + 0.7152 * bc[:, :, 1] + 0.0722 * bc[:, :, 2]
    sat = bc.max(axis=2) - bc.min(axis=2)
    rm = (lum > 0.05) & (lum < 0.30) & (bc[:, :, 2] >= bc[:, :, 0] - 0.02)
    pm = (lum > 0.55) & (lum < 0.96) & (sat < 0.14)
    rr10, rr50, rr90 = np.percentile(mr[:, :, 1][rm], [10, 50, 90])
    rm90 = float(np.percentile(mr[:, :, 2][rm], 90))
    pr50 = float(np.median(mr[:, :, 1][pm]))
    rrgb = np.median(bc[rm], axis=0)
    prgb = np.median(bc[pm], axis=0)
    rows.append((name, float(rr10), float(rr50), float(rr90), rm90, pr50, rrgb, prgb))
    print(f"{{name:<34}} | {{rr10:.3f}}/{{rr50:.3f}}/{{rr90:.3f}}  | {{rm90:7.3f}} | {{pr50:9.3f}} | "
          f"({{rrgb[0]:.2f}},{{rrgb[1]:.2f}},{{rrgb[2]:.2f}}) | ({{prgb[0]:.2f}},{{prgb[1]:.2f}},{{prgb[2]:.2f}}) | {{sz_mb:5.2f}}")

rr50s = [r[2] for r in rows]
spread = max(rr50s) - min(rr50s)
kit_med_roof_rgb = np.median(np.array([r[6] for r in rows]), axis=0)
print(f"KIT_PBR_SPREAD: roofRough_p50=[{{min(rr50s):.3f}}..{{max(rr50s):.3f}}] (spread={{spread:.3f}}), kitMedRoofRGB={{kit_med_roof_rgb.round(3).tolist()}}")
assert spread <= 0.08, f"Roof roughness spread too high: {{spread:.3f}}"
for name, rr10, rr50, _rr90, rm90, pr50, rrgb, prgb in rows:
    assert 0.66 <= rr50 <= 0.78, f"{{name}} roof rough p50 out of range: {{rr50:.3f}}"
    assert rr10 >= 0.58, f"{{name}} roof rough p10 too glossy: {{rr10:.3f}}"
    assert rm90 <= 0.06, f"{{name}} roof metallic p90 too high: {{rm90:.3f}}"
    assert 0.80 <= pr50 <= 0.92, f"{{name}} plaster rough p50 out of range: {{pr50:.3f}}"
    assert np.max(np.abs(rrgb - kit_med_roof_rgb)) <= 0.045, f"{{name}} roof RGB drift: {{rrgb}}"
    assert np.max(np.abs(prgb - np.array([0.83, 0.82, 0.79]))) <= 0.055, f"{{name}} plaster RGB drift: {{prgb}}"
print("AUDIT_KIT_PBR_PARITY PASS (17/17)")
"""
    subprocess.run([find_uv_bin(), "run", "--with", "pillow", "--with", "numpy", "python3", "-c", py], check=True)


def audit_modular_seams():
    """Verify modular cross-section alignment across straight -X/+X, derived W1-02/04, and miter corners."""
    py = f"""
import json, struct, os
import numpy as np

def load_verts(glb_name):
    path = os.path.join({ASSETS!r}, glb_name)
    with open(path, "rb") as f:
        f.read(12)
        c0_len, _ = struct.unpack("<II", f.read(8))
        gltf = json.loads(f.read(c0_len).decode("utf-8"))
        c1_len, _ = struct.unpack("<II", f.read(8))
        bin_data = f.read(c1_len)
    prim = gltf["meshes"][0]["primitives"][0]
    acc = gltf["accessors"][prim["attributes"]["POSITION"]]
    bv = gltf["bufferViews"][acc["bufferView"]]
    off = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    return np.frombuffer(bin_data, dtype=np.float32, count=acc["count"] * 3, offset=off).reshape(-1, 3)

def slice_sig(v, axis=0, target=None, tol=0.22, wall_y_lo=0.20, wall_y_hi=1.60):
    if target < 0:
        m = (v[:, axis] >= target) & (v[:, axis] <= target + tol)
    else:
        m = (v[:, axis] >= target - tol) & (v[:, axis] <= target)
    sv = v[m]
    assert len(sv) > 10, f"Empty slice at axis={{axis}} target={{target}}"
    other = 2 if axis == 0 else 0
    ridge_y = float(sv[:, 1].max())
    e_out = sv[sv[:, other] >= np.percentile(sv[:, other], 97)]
    e_in = sv[sv[:, other] <= np.percentile(sv[:, other], 3)]
    wb = sv[(sv[:, 1] >= wall_y_lo) & (sv[:, 1] <= wall_y_hi)]
    w_min = float(np.percentile(wb[:, other], 2)) if len(wb) else 0.0
    w_max = float(np.percentile(wb[:, other], 98)) if len(wb) else 0.0
    return np.array([ridge_y, float(e_out[:, 1].mean()), float(e_out[:, other].mean()), float(e_in[:, 1].mean()), float(e_in[:, other].mean()), w_min, w_max])

def max_diff(a, b, lbl, limit):
    d = np.max(np.abs(a - b))
    print(f"SEAM_CHECK {{lbl:<36}}: max_delta={{d:.4f}}m (limit={{limit:.4f}}m)")
    assert d <= limit, f"{{lbl}} mismatch: delta={{d:.4f}}m > {{limit:.4f}}m | a={{a.round(3)}} b={{b.round(3)}}"

for glb, x_half, y_lo, y_hi in [
    ("tsuma_w1_01_gallery_straight.glb", 4.00, 0.30, 1.80),
    ("tsuma_w1_10_forecourt_wall.glb", 4.00, 0.60, 1.60),
    ("tsuma_w2_01_parapet_straight.glb", 4.00, 0.30, 0.85),
    ("tsuma_w2_06_rear_cloister.glb", 4.00, 0.60, 1.80),
]:
    v = load_verts(glb)
    s_neg = slice_sig(v, 0, -x_half, wall_y_lo=y_lo, wall_y_hi=y_hi)
    s_pos = slice_sig(v, 0, +x_half, wall_y_lo=y_lo, wall_y_hi=y_hi)
    max_diff(s_neg, s_pos, f"{{glb}} (-X vs +X)", 0.005)

v1 = load_verts("tsuma_w1_01_gallery_straight.glb")
s1_neg = slice_sig(v1, 0, -4.00)
s1_pos = slice_sig(v1, 0, +4.00)
v2 = load_verts("tsuma_w1_02_gallery_doorway.glb")
max_diff(slice_sig(v2, 0, -4.00), s1_neg, "w1_02 vs w1_01 (-X)", 0.008)
max_diff(slice_sig(v2, 0, +4.00), s1_pos, "w1_02 vs w1_01 (+X)", 0.008)
v3 = load_verts("tsuma_w1_03_gallery_corner.glb")
s3_leg = slice_sig(v3, 0, -3.30, tol=0.05)
s3_orth = slice_sig(v3, 2, -3.30, tol=0.05)
# Compare [ridge_y, w_min, w_max] at exact bisected join plane (-3.30) vs W1-01 join plane (-4.00) and check 90-deg leg symmetry
max_diff(s3_leg[[0, 5, 6]], s1_neg[[0, 5, 6]], "w1_03 (-X leg) vs w1_01", 0.008)
max_diff(np.array([s3_leg[0], s3_leg[1], s3_leg[2], -s3_leg[6], -s3_leg[5]]), np.array([s3_orth[0], s3_orth[1], s3_orth[2], s3_orth[5], s3_orth[6]]), "w1_03 90deg leg symmetry", 0.005)
v4 = load_verts("tsuma_w1_04_gallery_endcap.glb")
max_diff(slice_sig(v4, 0, -2.00), s1_neg, "w1_04 (-X join) vs w1_01", 0.008)
vw2 = load_verts("tsuma_w2_01_parapet_straight.glb")
sw2_neg = slice_sig(vw2, 0, -4.00, wall_y_lo=0.30, wall_y_hi=0.85)
vw2c = load_verts("tsuma_w2_02_parapet_corner.glb")
vw2c_leg = slice_sig(vw2c, 0, -1.10, tol=0.05, wall_y_lo=0.30, wall_y_hi=0.85)
vw2c_orth = slice_sig(vw2c, 2, -1.10, tol=0.05, wall_y_lo=0.30, wall_y_hi=0.85)
# Compare ridge & outer eave vs W2-01 (-4.00) within 2.5cm tile undulation, plus 90-deg leg symmetry <=5mm
max_diff(vw2c_leg[[0, 1, 2]], sw2_neg[[0, 1, 2]], "w2_02 (-X leg) vs w2_01", 0.025)
max_diff(np.array([vw2c_leg[0], vw2c_leg[1], vw2c_leg[2], -vw2c_leg[6], -vw2c_leg[5]]), np.array([vw2c_orth[0], vw2c_orth[1], vw2c_orth[2], vw2c_orth[5], vw2c_orth[6]]), "w2_02 90deg leg symmetry", 0.005)

# Permanent 2-tier gatehouse, lifted turret/belfry, and forecourt corner gates
def check_exact_boundary(v, target, ref_v, ref_target, lbl, limit=0.001):
    sv = v[np.abs(v[:, 0] - target) <= 0.01]
    rv = ref_v[np.abs(ref_v[:, 0] - ref_target) <= 0.01]
    d = max(
        abs(float(sv[:, 1].max() - rv[:, 1].max())),
        abs(float(sv[:, 2].max() - rv[:, 2].max())),
        abs(float(sv[:, 2].min() - rv[:, 2].min())),
    )
    print(f"EXACT_BOUNDARY {{lbl:<31}}: max_delta={{d:.5f}}m (limit={{limit:.5f}}m)")
    assert d <= limit, f"{{lbl}} boundary mismatch: delta={{d:.5f}}m > {{limit:.5f}}m"

v5 = load_verts("tsuma_w1_05_sw_gatehouse.glb")
v5_low = v5[v5[:, 1] <= 4.45]
max_diff(slice_sig(v5_low, 0, +3.60), s1_pos, "w1_05 (+X lower) vs w1_01", 0.012)
check_exact_boundary(v5_low, +3.60, v1, +4.00, "w1_05 (+X) boundary")
v5_over = v5[(v5[:, 0] > 3.60) & (v5[:, 1] > 4.45)]
if len(v5_over):
    assert float(v5_over[:, 1].min()) >= 4.75, f"w1_05 upper overhang dips below 4.75m: {{float(v5_over[:, 1].min()):.3f}}"
print(f"CLEARANCE_CHECK w1_05 upper overhang (+X>3.60): n={{len(v5_over)}}, minY={{float(v5_over[:,1].min()) if len(v5_over) else 9.99:.3f}}m")

v6 = load_verts("tsuma_w1_06_nw_mid_gate.glb")
v6_low = v6[v6[:, 1] <= 4.45]
max_diff(slice_sig(v6_low, 0, -4.50), s1_neg, "w1_06 (-X lower) vs w1_01", 0.012)
check_exact_boundary(v6_low, -4.50, v1, -4.00, "w1_06 (-X) boundary")
max_diff(slice_sig(v6_low, 0, +4.50), s1_pos, "w1_06 (+X lower) vs w1_01", 0.012)
check_exact_boundary(v6_low, +4.50, v1, +4.00, "w1_06 (+X) boundary")
v6_over = v6[(np.abs(v6[:, 0]) > 4.50) & (v6[:, 1] > 4.45)]
if len(v6_over):
    assert float(v6_over[:, 1].min()) >= 4.80, f"w1_06 upper overhang dips below 4.80m: {{float(v6_over[:, 1].min())}}"
print(f"CLEARANCE_CHECK w1_06 upper overhang (|X|>4.50): n={{len(v6_over)}}, minY={{float(v6_over[:,1].min()) if len(v6_over) else 9.99:.3f}}m")

v7 = load_verts("tsuma_w1_07_nw_belfry_gate.glb")
v7_bal = v7[((np.abs(v7[:, 0]) > 4.60) | (np.abs(v7[:, 2]) > 4.60)) & (v7[:, 1] > 1.0)]
assert len(v7_bal) > 0 and float(v7_bal[:, 1].min()) >= 4.65, f"w1_07 balcony too low: {{float(v7_bal[:, 1].min()) if len(v7_bal) else 0.0:.3f}}"
print(f"CLEARANCE_CHECK w1_07 balcony minY={{float(v7_bal[:, 1].min()):.3f}}m (>=4.65m)")

vw4 = load_verts("tsuma_w2_04_corner_turret.glb")
vw4_bal = vw4[((np.abs(vw4[:, 0]) > 1.82) | (np.abs(vw4[:, 2]) > 1.82)) & (vw4[:, 1] > 1.0)]
assert len(vw4_bal) > 0 and float(vw4_bal[:, 1].min()) >= 3.15, f"w2_04 balcony too low: {{float(vw4_bal[:, 1].min()) if len(vw4_bal) else 0.0:.3f}}"
vw4_shaft = vw4[(vw4[:, 1] >= 0.50) & (vw4[:, 1] <= 2.80)]
shaft_half = min(float(np.percentile(np.abs(vw4_shaft[:, 0]), 98)), float(np.percentile(np.abs(vw4_shaft[:, 2]), 98)))
assert shaft_half >= 1.60, f"w2_04 shaft half-width too narrow: {{shaft_half:.3f}}"
vw6 = load_verts("tsuma_w2_06_rear_cloister.glb")
w6_eave_half = float(np.abs(vw6[:, 2]).max())
assert w6_eave_half <= shaft_half - 0.05 and w6_eave_half <= 1.58, f"w2_06 eave half-width ({{w6_eave_half:.3f}}) exceeds 1.58m or not inside shaft ({{shaft_half:.3f}})"
print(f"CLEARANCE_CHECK w2_04 balcony minY={{float(vw4_bal[:, 1].min()):.3f}}m (>=3.15m), shaftHalf={{shaft_half:.3f}}m >= cloisterHalf={{w6_eave_half:.3f}}m")

v10 = load_verts("tsuma_w1_10_forecourt_wall.glb")
s10_neg = slice_sig(v10, 0, -4.00, wall_y_lo=0.60, wall_y_hi=1.60)
v10c = load_verts("tsuma_w1_10_forecourt_corner.glb")
v10c_leg = slice_sig(v10c, 0, -1.10, tol=0.05, wall_y_lo=0.60, wall_y_hi=1.60)
v10c_orth = slice_sig(v10c, 2, -1.10, tol=0.05, wall_y_lo=0.60, wall_y_hi=1.60)
max_diff(v10c_leg[[0, 1, 2]], s10_neg[[0, 1, 2]], "w1_10_corner (-X leg) vs w1_10", 0.025)
max_diff(np.array([v10c_leg[0], v10c_leg[1], v10c_leg[2], -v10c_leg[6], -v10c_leg[5]]), np.array([v10c_orth[0], v10c_orth[1], v10c_orth[2], v10c_orth[5], v10c_orth[6]]), "w1_10_corner 90deg leg symmetry", 0.005)
print("AUDIT_MODULAR_SEAMS PASS")
"""
    subprocess.run([find_uv_bin(), "run", "--with", "numpy", "python3", "-c", py], check=True)


def main():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    do_check = "--assembly-check" in argv
    audit_only = "--audit-kit" in argv
    only = [a for a in argv if not a.startswith("--")]
    targets = only if only else [s[0] for s in SPECS]

    if not audit_only:
        summary = {}
        for slug in targets:
            summary[slug] = process_slug(slug)

        if do_check:
            out_name = "seam_fit_full.png" if len(targets) >= 12 or "w1_09_se_keep" in targets else "seam_fit_wave1.png"
            render_seam_fit_check(out_name=out_name)

        with open(os.path.join(OUT_DIR, "walls_assembly_metrics.json"), "w", encoding="utf-8") as f:
            json.dump(summary, f, indent=2)

    if audit_only or do_check or not only:
        audit_kit_pbr_parity()
        audit_modular_seams()

    print("ALL G08 WALLS ASSEMBLY COMPLETE")


if __name__ == "__main__":
    main()
