"""Assemble A-16 (#069) Temple to Amaterasu Sun Rotunda (v4 — Tripo End-to-End 4K PBR).

Combines 4 sculpted Tripo 4K delit PBR exterior modules (twin_portal, window_bay,
roof_sector, honden_tower), 2 Tripo-textured precision Blender interior layers
(interior_base, interior_chukai), and the 4 existing calibrated Tripo hero props
(sun_orb, shinkyo_mirror, toro_lantern, tsuridorou) into the 4-layer cutaway GLB
while keeping all architectural textures 100% Tripo-generated (no procedural noise).
"""

import json
import math
import os
import shutil
import subprocess
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
ASSETS = os.path.join(ROOT, "assets/models")
PROPS_DIR = os.path.join(ROOT, "tools/asset_pipeline/work/a16_props")
TRIPO_V4_DIR = os.path.join(ROOT, "tools/asset_pipeline/work/a16_tripo_v4")
BAKED_TEX_DIR = os.path.join(TRIPO_V4_DIR, "baked_tex")
OUT_DIR = "/tmp/tsuma_a16_v4"
PROP_TEX_SRC = "/tmp/tsuma_a16_rotunda/_prop_tex"
OUT_GLB = os.path.join(ASSETS, "tsuma_069_amaterasu_sun_rotunda.glb")

os.makedirs(ASSETS, exist_ok=True)
os.makedirs(BAKED_TEX_DIR, exist_ok=True)
os.makedirs(OUT_DIR, exist_ok=True)

TRIPO_MODULE_SLUGS = (
    "twin_portal",
    "window_bay",
    "roof_sector",
    "honden_tower",
    "interior_base",
    "interior_chukai",
)

PROP_ATLAS_QUADS = {
    "sun_orb": (0, 0, 0.25),
    "shinkyo_mirror": (1, 0, 0.00),
    "toro_lantern": (0, 1, 0.70),
    "tsuridorou": (1, 1, 0.85),
}


def _find_uv_bin():
    return shutil.which("uv") or os.path.expanduser("~/.local/bin/uv") or "/opt/homebrew/bin/uv"


def _make_tex_mat(name, bc_path, mr_path=None, nm_path=None, em_path=None, rough=0.80, metal=0.0, em_strength=1.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tex_bc = nt.nodes.new("ShaderNodeTexImage")
    tex_bc.image = bpy.data.images.load(bc_path, check_existing=True)
    tex_bc.image.colorspace_settings.name = "sRGB"
    nt.links.new(tex_bc.outputs["Color"], bsdf.inputs["Base Color"])

    if mr_path and os.path.exists(mr_path):
        tex_mr = nt.nodes.new("ShaderNodeTexImage")
        tex_mr.image = bpy.data.images.load(mr_path, check_existing=True)
        tex_mr.image.colorspace_settings.name = "Non-Color"
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(tex_mr.outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
        nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    else:
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal

    if nm_path and os.path.exists(nm_path):
        tex_nm = nt.nodes.new("ShaderNodeTexImage")
        tex_nm.image = bpy.data.images.load(nm_path, check_existing=True)
        tex_nm.image.colorspace_settings.name = "Non-Color"
        nm_node = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(tex_nm.outputs["Color"], nm_node.inputs["Color"])
        nt.links.new(nm_node.outputs["Normal"], bsdf.inputs["Normal"])

    if em_path and os.path.exists(em_path):
        tex_em = nt.nodes.new("ShaderNodeTexImage")
        tex_em.image = bpy.data.images.load(em_path, check_existing=True)
        tex_em.image.colorspace_settings.name = "sRGB"
        nt.links.new(tex_em.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = em_strength
    return mat


def _collect_interior_base_uv_masks():
    """Import interior_base_raw_pbr.glb in Blender (decodes meshopt) and extract UV polys for moat & rays."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(TRIPO_V4_DIR, "interior_base_raw_pbr.glb"))
    meshes = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    moat_polys, ray_polys = [], []
    for o in meshes:
        me = o.data
        uv_l = me.uv_layers.active
        wm = o.matrix_world
        nrm_m = wm.to_3x3()
        for p in me.polygons:
            n = (nrm_m @ p.normal).normalized()
            if n.z <= 0.85:
                continue
            c = wm @ p.center
            r = math.hypot(c.x, c.y)
            z = c.z
            is_moat = (4.76 <= r <= 5.88 and 1.14 <= z <= 1.21)
            is_rays = (6.12 <= r <= 10.08 and 1.368 <= z <= 1.395)
            if not (is_moat or is_rays):
                continue
            pts = []
            for li in p.loop_indices:
                uv = uv_l.data[li].uv
                pts.append([float(uv.x) * 2048.0, (1.0 - float(uv.y)) * 2048.0])
            if is_moat:
                moat_polys.append(pts)
            else:
                ray_polys.append(pts)
    for o in list(bpy.data.objects):
        if o not in before:
            bpy.data.objects.remove(o, do_unlink=True)
    mask_json = os.path.join(OUT_DIR, "interior_masks.json")
    with open(mask_json, "w") as f:
        json.dump({"moat": moat_polys, "rays": ray_polys}, f)
    print(f"COLLECTED UV MASKS: moat_polys={len(moat_polys)} ray_polys={len(ray_polys)}")
    return mask_json


def extract_and_bake_tripo_textures():
    """Extract 4K Tripo textures -> 2048 BC/NM + 1024 MR, with UV-mask glaze on interior_base."""
    mask_json = _collect_interior_base_uv_masks()
    py = f"""
import io, json, os, struct
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

TRIPO_DIR = {TRIPO_V4_DIR!r}
OUT_DIR = {BAKED_TEX_DIR!r}
SLUGS = {list(TRIPO_MODULE_SLUGS)!r}
MASK_JSON = {mask_json!r}

def load_glb(path):
    with open(path, "rb") as f:
        data = f.read()
    magic, _, _ = struct.unpack_from("<III", data, 0)
    assert magic == 0x46546C67
    c0, _ = struct.unpack_from("<II", data, 12)
    gltf = json.loads(data[20:20+c0].decode("utf-8"))
    c1, _ = struct.unpack_from("<II", data, 20 + c0)
    bin_blob = data[20 + c0 + 8 : 20 + c0 + 8 + c1]
    return gltf, bin_blob

def extract_img(gltf, bin_blob, tex_ref):
    im_def = gltf["images"][gltf["textures"][tex_ref["index"]]["source"]]
    bv = gltf["bufferViews"][im_def["bufferView"]]
    raw = bin_blob[bv.get("byteOffset", 0) : bv.get("byteOffset", 0) + bv["byteLength"]]
    return Image.open(io.BytesIO(raw)).convert("RGB")

with open(MASK_JSON) as f:
    masks_data = json.load(f)

for slug in SLUGS:
    glb_path = os.path.join(TRIPO_DIR, f"{{slug}}_raw_pbr.glb")
    gltf, bin_blob = load_glb(glb_path)
    mat = gltf["materials"][0]
    pbr = mat["pbrMetallicRoughness"]
    bc_img = extract_img(gltf, bin_blob, pbr["baseColorTexture"]).resize((2048, 2048), Image.Resampling.LANCZOS)
    mr_img = extract_img(gltf, bin_blob, pbr["metallicRoughnessTexture"]).resize((256, 256), Image.Resampling.LANCZOS)
    nm_img = extract_img(gltf, bin_blob, mat["normalTexture"]).resize((2048, 2048), Image.Resampling.LANCZOS)

    if slug == "interior_base":
        m_moat = Image.new("L", (2048, 2048), 0)
        m_rays = Image.new("L", (2048, 2048), 0)
        d_moat = ImageDraw.Draw(m_moat)
        d_rays = ImageDraw.Draw(m_rays)
        for poly in masks_data["moat"]:
            d_moat.polygon([tuple(pt) for pt in poly], fill=255)
        for poly in masks_data["rays"]:
            d_rays.polygon([tuple(pt) for pt in poly], fill=255)

        m_moat = m_moat.filter(ImageFilter.MaxFilter(5))
        m_rays = m_rays.filter(ImageFilter.MaxFilter(5))

        bc_arr = np.asarray(bc_img, dtype=np.float32)
        lum = (0.299 * bc_arr[:, :, 0] + 0.587 * bc_arr[:, :, 1] + 0.114 * bc_arr[:, :, 2]) / 128.0
        tone = np.clip(0.45 + 0.55 * lum, 0.40, 1.30)[:, :, None]

        moat_alpha = (np.asarray(m_moat, dtype=np.float32) / 255.0)[:, :, None]
        rays_alpha = (np.asarray(m_rays, dtype=np.float32) / 255.0)[:, :, None]

        jade_rgb = np.array([42.0, 114.0, 118.0], dtype=np.float32)[None, None, :] * tone
        bronze_rgb = np.array([182.0, 140.0, 62.0], dtype=np.float32)[None, None, :] * tone

        bc_arr = bc_arr * (1.0 - 0.86 * moat_alpha) + jade_rgb * (0.86 * moat_alpha)
        bc_arr = bc_arr * (1.0 - 0.88 * rays_alpha) + bronze_rgb * (0.88 * rays_alpha)
        bc_img = Image.fromarray(np.clip(bc_arr + 0.5, 0.0, 255.0).astype(np.uint8))

        mr_arr = np.asarray(mr_img, dtype=np.uint8).copy()
        mm = np.asarray(m_moat.resize((256, 256), Image.Resampling.NEAREST)) > 128
        mr_m = np.asarray(m_rays.resize((256, 256), Image.Resampling.NEAREST)) > 128
        mr_arr[mm, 1] = 46
        mr_arr[mm, 2] = 15
        mr_arr[mr_m, 1] = 89
        mr_arr[mr_m, 2] = 166
        mr_img = Image.fromarray(mr_arr)
        print(f"GLAZED interior_base: moat_px={{int(mm.sum())}} rays_px={{int(mr_m.sum())}}")

    if slug in ("window_bay", "twin_portal"):
        bc_arr = np.asarray(bc_img, dtype=np.float32) / 255.0
        def _smoothstep(e0, e1, x):
            t = np.clip((x - e0) / max(1e-6, e1 - e0), 0.0, 1.0)
            return t * t * (3.0 - 2.0 * t)
        lum = 0.299 * bc_arr[:, :, 0] + 0.587 * bc_arr[:, :, 1] + 0.114 * bc_arr[:, :, 2]
        if slug == "window_bay":
            w_white = _smoothstep(0.58, 0.72, lum)
            scale = 1.0 + w_white[:, :, None] * np.array([-0.043, -0.029, 0.000], dtype=np.float32)
            bc_arr = np.clip(bc_arr * scale, 0.0, 0.96)
            mr_arr = np.asarray(mr_img, dtype=np.uint8).copy()
            mr_arr[:, :, 1] = np.clip(mr_arr[:, :, 1].astype(np.float32) * 0.92, 185.0, 240.0).astype(np.uint8)
            mr_img = Image.fromarray(mr_arr)
        else:
            w_white = _smoothstep(0.55, 0.70, lum)
            scale = 1.0 + w_white[:, :, None] * np.array([0.040, 0.048, 0.068], dtype=np.float32)
            bc_arr = np.clip(bc_arr * scale, 0.0, 0.96)
            mr_arr = np.asarray(mr_img, dtype=np.uint8).copy()
            mr_arr[:, :, 1] = np.clip(mr_arr[:, :, 1].astype(np.float32) * 1.46, 190.0, 240.0).astype(np.uint8)
            mr_img = Image.fromarray(mr_arr)
        bc_img = Image.fromarray(np.clip(bc_arr * 255.0 + 0.5, 0.0, 255.0).astype(np.uint8))

    bc_q = 88 if slug == "window_bay" else 80
    nm_q = 82 if slug == "window_bay" else 72
    bc_img.save(os.path.join(OUT_DIR, f"{{slug}}_bc.jpg"), quality=bc_q)
    mr_img.save(os.path.join(OUT_DIR, f"{{slug}}_mr.png"), optimize=True)
    nm_img.save(os.path.join(OUT_DIR, f"{{slug}}_nm.jpg"), quality=nm_q)
    print(f"BAKED {{slug}}: BC/NM=2048 MR=256 (bc_q={{bc_q}}, nm_q={{nm_q}})")

fc_bc = Image.open(os.path.join({ROOT!r}, "assets/textures/shikkui_plaster.png")).convert("RGB").resize((2048, 2048), Image.Resampling.LANCZOS)
fc_arr = np.asarray(fc_bc, dtype=np.float32) / 255.0
fc_arr = np.clip(fc_arr * np.array([0.904, 1.007, 1.201], dtype=np.float32)[None, None, :], 0.0, 0.95)
fc_arr = fc_arr * 0.35 + np.array([0.840, 0.832, 0.802], dtype=np.float32)[None, None, :] * 0.65
Image.fromarray(np.clip(fc_arr * 255.0 + 0.5, 0.0, 255.0).astype(np.uint8)).save(os.path.join(OUT_DIR, "forecourt_bc.jpg"), quality=85)
Image.new("RGB", (256, 256), (0, 214, 0)).save(os.path.join(OUT_DIR, "forecourt_mr.png"), optimize=True)
fc_nm = Image.open(os.path.join({ROOT!r}, "assets/textures/shikkui_plaster_normal.png")).convert("RGB").resize((2048, 2048), Image.Resampling.LANCZOS)
fc_nm.save(os.path.join(OUT_DIR, "forecourt_nm.jpg"), quality=80)
print("BAKED forecourt: BC/NM=2048 MR=256")
"""
    subprocess.run([_find_uv_bin(), "run", "--with", "pillow", "--with", "numpy", "python3", "-c", py], check=True)


def build_prop_atlas_textures():
    """Pack the 4 calibrated Tripo prop texture sets into 2048x2048 BC/NM/EM and 1024x1024 MR."""
    prop_tex_dir = os.path.join(OUT_DIR, "_prop_tex")
    os.makedirs(prop_tex_dir, exist_ok=True)
    out_bc = os.path.join(prop_tex_dir, "prop_atlas_bc.jpg")
    out_mr = os.path.join(prop_tex_dir, "prop_atlas_mr.png")
    out_nm = os.path.join(prop_tex_dir, "prop_atlas_nm.jpg")
    out_em = os.path.join(prop_tex_dir, "prop_atlas_em.jpg")

    py = f"""
import os, json
import numpy as np
from PIL import Image

SRC = {PROP_TEX_SRC!r}
S, Q = 2048, 1024
MS, MQ = 512, 256
bc_c = Image.new("RGB", (S, S), (128, 128, 128))
mr_c = Image.new("RGB", (MS, MS), (0, 180, 0))
nm_c = Image.new("RGB", (S, S), (128, 128, 255))
em_c = Image.new("RGB", (MS, MS), (0, 0, 0))

def srgb_to_lin(x):
    return np.where(x <= 0.04045, x / 12.92, ((x + 0.055) / 1.055) ** 2.4)

def lin_to_srgb(x):
    x = np.clip(x, 0.0, 1.0)
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * (x ** (1.0 / 2.4)) - 0.055)

quads = {json.dumps(PROP_ATLAS_QUADS)}
for slug, (col, row, em_strength) in quads.items():
    x0, y0 = col * Q, row * Q
    mx0, my0 = col * MQ, row * MQ
    for kind, ext, canvas, qsz, cx, cy in (
        ("bc", "jpg", bc_c, Q, x0, y0),
        ("mr", "png", mr_c, MQ, mx0, my0),
        ("nm", "jpg", nm_c, Q, x0, y0),
    ):
        p = os.path.join(SRC, f"{{slug}}_cal_{{kind}}.{{ext}}")
        assert os.path.exists(p), f"Missing calibrated prop texture: {{p}}"
        im = Image.open(p).convert("RGB").resize((qsz, qsz), Image.Resampling.LANCZOS)
        canvas.paste(im, (cx, cy))
    p_em = os.path.join(SRC, f"{{slug}}_cal_em.jpg")
    if em_strength > 0.01 and os.path.exists(p_em):
        raw = np.asarray(Image.open(p_em).convert("RGB").resize((MQ, MQ), Image.Resampling.LANCZOS), dtype=np.float32) / 255.0
        scaled = lin_to_srgb(srgb_to_lin(raw) * em_strength)
        em_c.paste(Image.fromarray((scaled * 255.0 + 0.5).astype(np.uint8)), (mx0, my0))

bc_c.save({out_bc!r}, quality=90)
mr_c.save({out_mr!r}, optimize=True)
nm_c.save({out_nm!r}, quality=88)
em_c.save({out_em!r}, quality=88)
print("BUILT_PROP_ATLAS", S, "MR", MS)
"""
    subprocess.run([_find_uv_bin(), "run", "--with", "pillow", "--with", "numpy", "python3", "-c", py], check=True)
    return out_bc, out_mr, out_nm, out_em


def build_material_palette():
    extract_and_bake_tripo_textures()
    mats = {}
    for slug in TRIPO_MODULE_SLUGS:
        mats[slug] = _make_tex_mat(
            f"a16_mat_{slug}",
            os.path.join(BAKED_TEX_DIR, f"{slug}_bc.jpg"),
            os.path.join(BAKED_TEX_DIR, f"{slug}_mr.png"),
            os.path.join(BAKED_TEX_DIR, f"{slug}_nm.jpg"),
            em_path=None,
        )
    prop_bc, prop_mr, prop_nm, prop_em = build_prop_atlas_textures()
    mats["prop_atlas"] = _make_tex_mat("a16_prop_atlas", prop_bc, prop_mr, prop_nm, prop_em, em_strength=1.00)
    mats["forecourt"] = _make_tex_mat(
        "a16_mat_forecourt",
        os.path.join(BAKED_TEX_DIR, "forecourt_bc.jpg"),
        os.path.join(BAKED_TEX_DIR, "forecourt_mr.png"),
        os.path.join(BAKED_TEX_DIR, "forecourt_nm.jpg"),
    )
    mats["window_glass"] = _make_window_glass_mat()
    return mats


def _make_window_glass_mat():
    mat = bpy.data.materials.new("a16_mat_window_glass")
    mat.use_nodes = True
    mat.use_backface_culling = False
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (0.52, 0.60, 0.66, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.07
    bsdf.inputs["Metallic"].default_value = 0.0
    bsdf.inputs["IOR"].default_value = 1.52
    bsdf.inputs["Transmission Weight"].default_value = 0.66
    bsdf.inputs["Coat Weight"].default_value = 0.90
    bsdf.inputs["Coat Roughness"].default_value = 0.04
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


# ---------------------------------------------------------------------------
# Prop Helpers (Existing 4 Sculpted Tripo Hero Props)
# ---------------------------------------------------------------------------
def load_clean_prop_template(slug, prop_atlas_mat, target_tris):
    glb_path = os.path.join(PROPS_DIR, f"{slug}_clean.glb")
    assert os.path.exists(glb_path), f"Missing clean prop GLB: {glb_path}"
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=glb_path)
    meshes = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    for o in list(bpy.data.objects):
        if o not in before and o.type != "MESH":
            bpy.data.objects.remove(o, do_unlink=True)
    assert len(meshes) == 1, f"Expected 1 mesh in {slug}_clean.glb, got {len(meshes)}"
    tmpl = meshes[0]
    wm = tmpl.matrix_world.copy()
    tmpl.parent = None
    tmpl.data.transform(wm)
    tmpl.matrix_world = Matrix.Identity(4)

    cur_tris = sum(max(1, len(p.vertices) - 2) for p in tmpl.data.polygons)
    if cur_tris > target_tris:
        bpy.context.view_layer.objects.active = tmpl
        bpy.ops.object.select_all(action="DESELECT")
        tmpl.select_set(True)
        dec = tmpl.modifiers.new("Dec", "DECIMATE")
        dec.decimate_type = "COLLAPSE"
        dec.ratio = max(0.05, float(target_tris) / float(cur_tris))
        dec.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=dec.name)

    col, row, _ = PROP_ATLAS_QUADS[slug]
    u0, u1 = col * 0.5, (col + 1) * 0.5
    v0, v1 = 1.0 - (row + 1) * 0.5, 1.0 - row * 0.5
    pad = 2.0 / 2048.0
    span_u = (u1 - u0) - 2.0 * pad
    span_v = (v1 - v0) - 2.0 * pad
    uv_layer = tmpl.data.uv_layers.active
    if uv_layer:
        for lp in uv_layer.data:
            u = max(0.0, min(1.0, lp.uv.x))
            v = max(0.0, min(1.0, lp.uv.y))
            lp.uv = (u0 + pad + u * span_u, v0 + pad + v * span_v)

    tmpl.data.materials.clear()
    tmpl.data.materials.append(prop_atlas_mat)
    for p in tmpl.data.polygons:
        p.material_index = 0

    bpy.context.view_layer.objects.active = tmpl
    bpy.ops.object.select_all(action="DESELECT")
    tmpl.select_set(True)
    if tmpl.data.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(42.0))
    wn = tmpl.modifiers.new("WN", "WEIGHTED_NORMAL")
    wn.mode = "FACE_AREA"
    wn.weight = 50
    wn.keep_sharp = True
    bpy.ops.object.modifier_apply(modifier=wn.name)
    mesh_data = tmpl.data
    mesh_data.name = f"mesh_prop_{slug}"
    mesh_data.update()
    bpy.data.objects.remove(tmpl, do_unlink=True)
    return mesh_data


def place_prop_instance(mesh_data, name, loc, rot_z_deg=0.0, scale=1.0, parent_obj=None):
    obj = bpy.data.objects.new(name, mesh_data)
    obj.location = Vector(loc)
    obj.rotation_euler = (0.0, 0.0, math.radians(rot_z_deg))
    obj.scale = (scale, scale, scale)
    bpy.context.scene.collection.objects.link(obj)
    if parent_obj is not None:
        obj.parent = parent_obj
    return obj


def bake_joined_props(specs, merged_name, parent_obj):
    objs = []
    for i, (mesh_data, loc, rot_z_deg, scale) in enumerate(specs):
        o = bpy.data.objects.new(f"{merged_name}_tmp_{i}", mesh_data.copy())
        xf = Matrix.Translation(loc) @ Matrix.Rotation(math.radians(rot_z_deg), 4, "Z") @ Matrix.Diagonal((scale, scale, scale, 1.0))
        o.data.transform(xf)
        o.data.update()
        bpy.context.scene.collection.objects.link(o)
        objs.append(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    merged = bpy.context.view_layer.objects.active
    merged.name = merged_name
    merged.data.name = merged_name
    merged.parent = parent_obj
    print(f"PROP_MERGED {merged_name}: tris={len(merged.data.polygons)} (from {len(specs)} instances)")
    return merged


# ---------------------------------------------------------------------------
# Tripo Module Import, Decimation & Cylindrical Warping Helpers
# ---------------------------------------------------------------------------
def _import_single_tripo_module(slug, mat, name=None, target_tris=None):
    glb_path = os.path.join(TRIPO_V4_DIR, f"{slug}_raw_pbr.glb")
    assert os.path.exists(glb_path), f"Missing Tripo GLB: {glb_path}"
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=glb_path)
    meshes = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    for o in list(bpy.data.objects):
        if o not in before and o.type != "MESH":
            bpy.data.objects.remove(o, do_unlink=True)
    assert len(meshes) == 1, f"Expected 1 mesh in {slug}_raw_pbr.glb, got {len(meshes)}"
    obj = meshes[0]
    wm = obj.matrix_world.copy()
    obj.parent = None
    obj.data.transform(wm)
    obj.matrix_world = Matrix.Identity(4)

    if name:
        obj.name = name
        obj.data.name = name

    if target_tris is not None:
        cur_tris = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)
        if cur_tris > target_tris:
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.select_all(action="DESELECT")
            obj.select_set(True)
            dec = obj.modifiers.new("Dec", "DECIMATE")
            dec.decimate_type = "COLLAPSE"
            dec.ratio = max(0.05, float(target_tris) / float(cur_tris))
            dec.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=dec.name)

    obj.data.materials.clear()
    obj.data.materials.append(mat)
    for p in obj.data.polygons:
        p.material_index = 0
    return obj


def _finish_normals(obj, smooth_angle_deg=42.0, weighted=True):
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    if obj.data.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(smooth_angle_deg))
    if weighted:
        wn = obj.modifiers.new("WN", "WEIGHTED_NORMAL")
        wn.mode = "FACE_AREA"
        wn.weight = 50
        wn.keep_sharp = True
        bpy.ops.object.modifier_apply(modifier=wn.name)
    obj.data.update()


def build_twin_portal(mat, parent_obj):
    obj = _import_single_tripo_module("twin_portal", mat, name="a16_twin_portal", target_tris=None)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()

    # Strip only outermost vertical end caps so stone pilasters stay whole
    to_del = [
        f for f in bm.faces
        if abs(f.calc_center_median().y) > 0.486 and abs(f.normal.y) > 0.90
    ]
    if to_del:
        bmesh.ops.delete(bm, geom=to_del, context="FACES")

    bm.verts.ensure_lookup_table()
    x_min = min(v.co.x for v in bm.verts)
    x_max = max(v.co.x for v in bm.verts)
    x_span = max(1e-5, x_max - x_min)
    y_half = max(1e-5, max(abs(v.co.y) for v in bm.verts))
    z_min = min(v.co.z for v in bm.verts)
    z_max = max(v.co.z for v in bm.verts)
    z_span = max(1e-5, z_max - z_min)

    for v in bm.verts:
        vx, vy, vz = v.co.x, v.co.y, v.co.z
        z = 1.32 + ((vz - z_min) / z_span) * (11.25 - 1.32)
        theta = -math.pi * 0.5 + (vy / y_half) * math.radians(22.65)
        r = 14.66 + ((vx - x_min) / x_span) * (15.56 - 14.66)
        v.co = Vector((r * math.cos(theta), r * math.sin(theta), z))

    bm.to_mesh(obj.data)
    bm.free()
    _finish_normals(obj)
    obj.parent = parent_obj
    print(f"MODULE_BUILT a16_twin_portal: tris={len(obj.data.polygons)}")
    return obj


def _add_extruded_poly_solid(bm, pts_xy, z0, z1):
    b_verts = [bm.verts.new((x, y, z0)) for (x, y) in pts_xy]
    t_verts = [bm.verts.new((x, y, z1)) for (x, y) in pts_xy]
    bm.faces.new(list(reversed(b_verts)))
    bm.faces.new(t_verts)
    n = len(pts_xy)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((b_verts[i], b_verts[j], t_verts[j], t_verts[i]))
    return t_verts


def build_portal_forecourt(forecourt_mat, parent_obj):
    bm = bmesh.new()

    # 1. Unified 4-step off-white stone landing & entry stair solid (no internal coplanar faces)
    x_l, x_r = -5.75, 5.75
    prof_yz = [
        (-14.48, -0.25),
        (-18.36, -0.25),
        (-18.36, 0.34),
        (-17.89, 0.34),
        (-17.89, 0.67),
        (-17.42, 0.67),
        (-17.42, 1.01),
        (-16.95, 1.01),
        (-16.95, 1.35),
        (-14.48, 1.35),
    ]
    v_l = [bm.verts.new((x_l, y, z)) for (y, z) in prof_yz]
    v_r = [bm.verts.new((x_r, y, z)) for (y, z) in prof_yz]
    bm.faces.new(list(reversed(v_l)))
    bm.faces.new(v_r)
    n_p = len(prof_yz)
    for i in range(n_p):
        j = (i + 1) % n_p
        bm.faces.new((v_l[i], v_l[j], v_r[j], v_r[i]))

    # 2. Left & Right L-shaped off-white forecourt wing-walls & monolithic coping caps
    for side in (-1.0, 1.0):
        def _pt(x_abs, y):
            return (side * x_abs, y)

        def _ord(ring):
            return ring if side > 0 else list(reversed(ring))

        # Back tall pier tucked cleanly to twin-portal outer pilaster (-14.35), interlocking cleanly with lower arm & cap
        pier_xy = _ord([_pt(5.76, -14.35), _pt(6.46, -14.35), _pt(6.46, -16.94), _pt(5.76, -16.94)])
        pier_cap_xy = _ord([_pt(5.71, -14.30), _pt(6.51, -14.30), _pt(6.51, -16.99), _pt(5.71, -16.99)])
        _add_extruded_poly_solid(bm, pier_xy, -0.25, 2.55)
        _add_extruded_poly_solid(bm, pier_cap_xy, 2.52, 2.71)

        # Forward stepped-down L-shaped wing-wall + inward return arm + unified L-cap
        arm_xy = _ord([
            _pt(5.77, -16.86),
            _pt(6.45, -16.86),
            _pt(6.45, -18.95),
            _pt(3.85, -18.95),
            _pt(3.85, -18.27),
            _pt(5.77, -18.27),
        ])
        arm_cap_xy = _ord([
            _pt(5.72, -16.84),
            _pt(6.50, -16.84),
            _pt(6.50, -19.00),
            _pt(3.80, -19.00),
            _pt(3.80, -18.22),
            _pt(5.72, -18.22),
        ])
        _add_extruded_poly_solid(bm, arm_xy, -0.25, 1.50)
        _add_extruded_poly_solid(bm, arm_cap_xy, 1.47, 1.66)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    uv_layer = bm.loops.layers.uv.new("UVMap")
    uv_scale = 0.25
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for lp in f.loops:
            co = lp.vert.co
            if az >= ax and az >= ay:
                u, v = co.x * uv_scale, co.y * uv_scale
            elif ax >= ay:
                u, v = co.y * uv_scale, co.z * uv_scale
            else:
                u, v = co.x * uv_scale, co.z * uv_scale
            lp[uv_layer].uv = (u % 1.0, v % 1.0)

    me = bpy.data.meshes.new("mesh_a16_portal_forecourt")
    bm.to_mesh(me)
    bm.free()
    me.materials.append(forecourt_mat)
    for p in me.polygons:
        p.material_index = 0
    obj = bpy.data.objects.new("a16_portal_forecourt", me)
    bpy.context.scene.collection.objects.link(obj)
    _finish_normals(obj, smooth_angle_deg=35.0)
    obj.parent = parent_obj
    print(f"MODULE_BUILT a16_portal_forecourt: tris={len(obj.data.polygons)}")
    return obj


def _open_window_aperture(tmpl):
    bpy.context.view_layer.objects.active = tmpl
    bpy.ops.object.select_all(action="DESELECT")
    tmpl.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bm = bmesh.from_edit_mesh(tmpl.data)
    bm.faces.ensure_lookup_table()
    bm.normal_update()
    uv_layer = bm.loops.layers.uv.active

    # Sample dark-cedar wood UV anchor from the front center mullion before editing faces
    wood_u, wood_v = 0.5, 0.5
    best_dist = 1e9
    for f in bm.faces:
        c = f.calc_center_median()
        if abs(c.y) < 0.02 and abs(c.z) < 0.08 and c.x > 0.115 and abs(f.normal.x) > 0.85 and uv_layer is not None:
            d = (c.x - 0.124) ** 2 + c.y ** 2 + c.z ** 2
            if d < best_dist:
                best_dist = d
                wood_u = sum(lp[uv_layer].uv.x for lp in f.loops) / len(f.loops)
                wood_v = sum(lp[uv_layer].uv.y for lp in f.loops) / len(f.loops)

    removed = 0
    for f in bm.faces:
        c = f.calc_center_median()
        in_x = (0.085 < c.x < 0.098) or (-0.102 < c.x < -0.088)
        in_arch = (c.z <= 0.110) or (math.hypot(c.y, c.z - 0.110) < 0.268)
        if abs(f.normal.x) > 0.85 and abs(c.y) < 0.272 and -0.305 < c.z < 0.378 and in_x and in_arch:
            f.select_set(True)
            removed += 1
        else:
            f.select_set(False)
    bmesh.update_edit_mesh(tmpl.data)
    assert removed >= 70, f"Expected >=70 recessed window backing faces, found {removed}"
    bpy.ops.mesh.delete(type="FACE")

    bm = bmesh.from_edit_mesh(tmpl.data)
    bm.edges.ensure_lookup_table()
    uv_layer = bm.loops.layers.uv.active
    front_bnd = [
        e for e in bm.edges
        if e.is_boundary and all(0.082 < v.co.x < 0.102 and abs(v.co.y) < 0.275 and -0.315 < v.co.z < 0.385 for v in e.verts)
    ]
    assert len(front_bnd) >= 80, f"Expected >=80 front aperture boundary edges, found {len(front_bnd)}"
    ret = bmesh.ops.extrude_edge_only(bm, edges=front_bnd)
    new_verts = [g for g in ret["geom"] if isinstance(g, bmesh.types.BMVert)]
    new_faces = [g for g in ret["geom"] if isinstance(g, bmesh.types.BMFace)]
    for v in new_verts:
        v.co.x = -0.096
    bmesh.ops.recalc_face_normals(bm, faces=new_faces)
    for f in new_faces:
        f.smooth = False
        if uv_layer is not None:
            for lp in f.loops:
                co = lp.vert.co
                du = ((abs(co.y) + abs(co.z)) % 0.04 - 0.02) * 0.12
                dv = ((co.x + 0.1) % 0.08 - 0.04) * 0.06
                lp[uv_layer].uv = (max(0.002, min(0.998, wood_u + du)), max(0.002, min(0.998, wood_v + dv)))
    bmesh.update_edit_mesh(tmpl.data)
    bpy.ops.object.mode_set(mode="OBJECT")
    tmpl.data.update()
    if not tmpl.data.has_custom_normals:
        _finish_normals(tmpl, smooth_angle_deg=38.0)
    print(f"WINDOW_APERTURE_OPENED: removed_faces={removed} jamb_faces={len(new_faces)} remaining_tris={len(tmpl.data.polygons)}")


def _build_window_glass_ring(glass_mat, bay_xf, r_center, parent_obj):
    # Single merged doubleSided arched glass ring across all 14 window bays (1 RenderItem, 1 scene-color batch).
    r_arch = 0.274
    z_spring = 0.110
    z_bot = -0.316
    n_seg = 24
    pane_verts = [
        (0.0, -r_arch, z_bot),
        (0.0, r_arch, z_bot),
        (0.0, 0.0, z_spring),
    ]
    for i in range(n_seg + 1):
        ang = math.pi * (1.0 - float(i) / float(n_seg))
        pane_verts.append((0.0, r_arch * math.cos(ang), z_spring + r_arch * math.sin(ang)))

    pane_faces = [
        (0, 1, 2),
        (0, 2, 3),
        (1, 3 + n_seg, 2),
    ]
    for i in range(n_seg):
        pane_faces.append((2, 3 + i + 1, 3 + i))

    pane_uvs = [
        ((co[1] + r_arch) / (2.0 * r_arch), (co[2] - z_bot) / (z_spring + r_arch - z_bot))
        for co in pane_verts
    ]

    all_verts = []
    all_faces = []
    stride = len(pane_verts)
    for k in range(14):
        theta_c = math.radians(-67.5 + (k + 0.5) * 22.5)
        r_k = r_center + (0.032 if (k % 2 == 1) else 0.0)
        z_k = 0.015 if (k % 2 == 1) else 0.0
        bay_m = Matrix.Translation((r_k * math.cos(theta_c), r_k * math.sin(theta_c), z_k)) @ Matrix.Rotation(
            theta_c, 4, "Z"
        )
        full_m = bay_m @ bay_xf
        base_idx = len(all_verts)
        for co in pane_verts:
            v = full_m @ Vector(co)
            all_verts.append((v.x, v.y, v.z))
        for face in pane_faces:
            all_faces.append(tuple(base_idx + vi for vi in face))

    g_mesh = bpy.data.meshes.new("mesh_a16_window_glass_ring")
    g_mesh.from_pydata(all_verts, [], all_faces)
    uv_l = g_mesh.uv_layers.new(name="UVMap")
    for p in g_mesh.polygons:
        for li in p.loop_indices:
            uv_l.data[li].uv = pane_uvs[g_mesh.loops[li].vertex_index % stride]
    g_mesh.materials.append(glass_mat)
    for p in g_mesh.polygons:
        p.material_index = 0
        p.use_smooth = False
    g_mesh.update()

    g_obj = bpy.data.objects.new("a16_window_glass_ring", g_mesh)
    bpy.context.scene.collection.objects.link(g_obj)
    g_obj.parent = parent_obj
    print(f"MODULE_BUILT a16_window_glass_ring: panes=14 tris={len(all_faces)}")
    return g_obj


def build_window_ring(mat, glass_mat, parent_obj):
    tmpl = _import_single_tripo_module("window_bay", mat, name="a16_window_bay_tmpl", target_tris=None)
    _open_window_aperture(tmpl)
    me = tmpl.data
    xs = [v.co.x for v in me.vertices]
    ys = [v.co.y for v in me.vertices]
    zs = [v.co.z for v in me.vertices]
    x_min, x_max = min(xs), max(xs)
    y_min, y_max = min(ys), max(ys)
    z_min, z_max = min(zs), max(zs)
    x_span = max(1e-5, x_max - x_min)
    y_span = max(1e-5, y_max - y_min)
    z_span = max(1e-5, z_max - z_min)

    # Rigid 16-gon normalization via Mesh.transform (preserves Tripo custom split normals, 0% bending/decimation).
    # Outer miter chord at r=15.60m is 6.206m; W_target=6.26m seals every corner seam cleanly without deep corner poke-through.
    w_target = 6.26
    h_target = 11.25 - 1.38
    sy = w_target / y_span
    sz = h_target / z_span
    x_target = max(0.82, min(1.05, x_span * 0.5 * (sy + sz)))
    sx = x_target / x_span

    cx = 0.5 * (x_min + x_max)
    cy = 0.5 * (y_min + y_max)
    xf = (
        Matrix.Translation((0.0, 0.0, 1.38))
        @ Matrix.Diagonal((sx, sy, sz, 1.0))
        @ Matrix.Translation((-cx, -cy, -z_min))
    )
    me.transform(xf)
    me.update()
    me.name = "mesh_a16_window_bay"
    shared_mesh = me

    # Innermost vertex at r=14.62m (>=16cm clear of base_rotunda_ground r=14.46m & chukai);
    # 32mm alternating parity stagger separates 11.25deg corner chamfers by >6.2mm (>3mm coplanar tol).
    r_center = 15.10
    bpy.data.objects.remove(tmpl, do_unlink=True)

    bays = []
    for k in range(14):
        theta_c = math.radians(-67.5 + (k + 0.5) * 22.5)
        r_k = r_center + (0.032 if (k % 2 == 1) else 0.0)
        z_k = 0.015 if (k % 2 == 1) else 0.0
        o = bpy.data.objects.new(f"a16_window_bay_{k:02d}", shared_mesh)
        bpy.context.scene.collection.objects.link(o)
        o.location = Vector((r_k * math.cos(theta_c), r_k * math.sin(theta_c), z_k))
        o.rotation_euler = (0.0, 0.0, theta_c)
        o.parent = parent_obj
        bays.append(o)

    tris_per_bay = sum(max(1, len(p.vertices) - 2) for p in shared_mesh.polygons)
    print(
        f"MODULE_BUILT a16_window_bay_instanced: count={len(bays)} "
        f"tris_per_bay={tris_per_bay} total_instanced_tris={len(bays) * tris_per_bay} "
        f"(0% decimation, custom normals preserved)"
    )
    _build_window_glass_ring(glass_mat, xf, r_center, parent_obj)
    return bays


def build_outer_roof_ring(mat):
    tmpl = _import_single_tripo_module("roof_sector", mat, name="a16_roof_sector_tmpl", target_tris=None)
    bm = bmesh.new()
    bm.from_mesh(tmpl.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])

    cx_v = -0.50
    verts_list = list(bm.verts)
    radii = [math.hypot(v.co.x - cx_v, v.co.y) for v in verts_list]
    r_min, r_max = min(radii), max(radii)
    r_span = max(1e-5, r_max - r_min)

    # Measure 98th percentile half-angle in 12 radial bins so BOTH oculus & eaves meet smoothly
    n_bins = 12
    bin_ang = []
    for b in range(n_bins):
        ra = r_min + r_span * (b / n_bins)
        rb = r_min + r_span * ((b + 1) / n_bins)
        sub = sorted(
            abs(math.atan2(v.co.y, v.co.x - cx_v))
            for v, rr in zip(verts_list, radii)
            if ra - 1e-6 <= rr <= rb + 1e-6
        )
        if sub:
            bin_ang.append(sub[min(len(sub) - 1, int(0.98 * len(sub)))])
        else:
            bin_ang.append(math.radians(38.0))
    smooth_bin = []
    for b in range(n_bins):
        lo, hi = max(0, b - 1), min(n_bins - 1, b + 1)
        smooth_bin.append(sum(bin_ang[lo : hi + 1]) / (hi - lo + 1))

    def ang_half_at(rr):
        t = max(0.0, min(n_bins - 1.0001, ((rr - r_min) / r_span) * n_bins))
        b0 = int(t)
        f = t - b0
        b1 = min(n_bins - 1, b0 + 1)
        return smooth_bin[b0] * (1.0 - f) + smooth_bin[b1] * f

    # Strip side-cap triangles at radial wedge edges (preserve inner oculus rim wall at t_r <= 0.16)
    to_del = []
    for f in bm.faces:
        c = f.calc_center_median()
        rr = math.hypot(c.x - cx_v, c.y)
        t_r = (rr - r_min) / r_span
        if t_r <= 0.16:
            continue
        ang = math.atan2(c.y, c.x - cx_v)
        ah = max(0.20, ang_half_at(rr))
        n = f.normal
        ntan = abs(-n.x * math.sin(ang) + n.y * math.cos(ang))
        if abs(ang) >= 0.94 * ah and ntan > 0.82 and abs(n.z) < 0.35:
            to_del.append(f)
    if to_del:
        bmesh.ops.delete(bm, geom=to_del, context="FACES")

    bm.verts.ensure_lookup_table()
    # Gentle parabolic Z leveling along inner oculus coping edges
    vz_adjusted = []
    for v in bm.verts:
        vx, vy, vz = v.co.x, v.co.y, v.co.z
        rr = math.hypot(vx - cx_v, vy)
        t_r = (rr - r_min) / r_span
        ang_raw = math.atan2(vy, vx - cx_v)
        ah = max(0.20, ang_half_at(rr))
        frac_ang = max(-1.02, min(1.02, ang_raw / ah))
        vz_adj = vz
        if t_r < 0.35 and vz > 0.05:
            vz_adj = vz + 0.015 * (frac_ang ** 2) * max(0.0, (0.35 - t_r) / 0.30)
        vz_adjusted.append((rr, t_r, frac_ang, vz_adj))

    z_min = min(item[3] for item in vz_adjusted)
    z_max = max(item[3] for item in vz_adjusted)
    z_span = max(1e-5, z_max - z_min)

    r_norm_pts = []
    for rr, t_r, frac_ang, vz_adj in vz_adjusted:
        r_out = max(9.95, 9.95 + t_r * (17.85 - 9.95))
        th_local = frac_ang * math.radians(23.15)
        z_out = 10.75 + ((vz_adj - z_min) / z_span) * (16.40 - 10.75)
        r_norm_pts.append((r_out, th_local, z_out))

    bm.to_mesh(tmpl.data)
    bm.free()

    sectors = []
    for k in range(8):
        theta_c = -math.pi * 0.5 + k * (math.pi / 4.0)
        z_off = 0.008 if (k % 2 == 1) else 0.0
        o = bpy.data.objects.new(f"a16_roof_sector_{k}", tmpl.data.copy())
        bpy.context.scene.collection.objects.link(o)
        me = o.data
        for i, v in enumerate(me.vertices):
            r_out, th_local, z_out = r_norm_pts[i]
            th = theta_c + th_local
            v.co = Vector((r_out * math.cos(th), r_out * math.sin(th), z_out + z_off))
        me.update()
        sectors.append(o)

    bpy.data.objects.remove(tmpl, do_unlink=True)
    outer_parent = bpy.data.objects.new("peek_roof_outer_ring", None)
    bpy.context.scene.collection.objects.link(outer_parent)
    for half_name, subset in (("peek_roof_outer_a", sectors[:4]), ("peek_roof_outer_b", sectors[4:])):
        bpy.ops.object.select_all(action="DESELECT")
        for o in subset:
            o.select_set(True)
        bpy.context.view_layer.objects.active = subset[0]
        bpy.ops.object.join()
        hobj = bpy.context.view_layer.objects.active
        hobj.name = half_name
        hobj.data.name = half_name
        _finish_normals(hobj, weighted=False)
        hobj.parent = outer_parent
        print(f"MODULE_BUILT {half_name}: tris={len(hobj.data.polygons)} (4 sectors, 0% decimation)")
    return outer_parent


def build_honden_tower(mat):
    obj = _import_single_tripo_module("honden_tower", mat, name="peek_roof_honden", target_tris=None)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    # Slice away lower ground pavilion (< -0.18) so sculpted tower cleanly crowns the interior_base sanctum top (Z=10.10m)
    to_del = [f for f in bm.faces if f.calc_center_median().z < -0.18]
    if to_del:
        bmesh.ops.delete(bm, geom=to_del, context="FACES")
    bm.to_mesh(obj.data)
    bm.free()

    me = obj.data
    z_min = min(v.co.z for v in me.vertices)
    z_max = max(v.co.z for v in me.vertices)
    z_span = max(1e-5, z_max - z_min)
    xy_scale = 20.2
    for v in me.vertices:
        vx, vy, vz = v.co.x, v.co.y, v.co.z
        # Rotate -90 deg around Z: Tripo +X front -> Blender -Y SW front
        nx = vy * xy_scale
        ny = -vx * xy_scale
        nz = 10.10 + ((vz - z_min) / z_span) * (25.45 - 10.10)
        v.co = Vector((nx, ny, nz))
    me.update()
    _finish_normals(obj)
    print(f"MODULE_BUILT peek_roof_honden: tris={len(me.polygons)}")
    return obj


# ---------------------------------------------------------------------------
# Scene Assembly
# ---------------------------------------------------------------------------
def build_rotunda_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = build_material_palette()
    prop_mat = mats["prop_atlas"]

    prop_sun_orb = load_clean_prop_template("sun_orb", prop_mat, target_tris=2400)
    prop_shinkyo = load_clean_prop_template("shinkyo_mirror", prop_mat, target_tris=1600)
    prop_toro = load_clean_prop_template("toro_lantern", prop_mat, target_tris=650)
    prop_tsuridorou = load_clean_prop_template("tsuridorou", prop_mat, target_tris=350)

    # Layer 1: base_rotunda_ground (Tripo-textured courtyard/ambulatory + Twin Portals + 14 Window Bays + Props)
    base_obj = _import_single_tripo_module("interior_base", mats["interior_base"], name="base_rotunda_ground")
    _finish_normals(base_obj)
    print(f"MODULE_BUILT base_rotunda_ground: tris={len(base_obj.data.polygons)}")

    build_twin_portal(mats["twin_portal"], base_obj)
    build_portal_forecourt(mats["forecourt"], base_obj)
    build_window_ring(mats["window_bay"], mats["window_glass"], base_obj)

    ground_prop_specs = [(prop_shinkyo, (0.0, 0.45, 2.175), 0.0, 1.35)]
    for deg in (-135.0, -45.0, 45.0, 135.0):
        th = math.radians(deg)
        ground_prop_specs.append((prop_toro, (8.05 * math.cos(th), 8.05 * math.sin(th), 1.330), deg + 90.0, 1.25))
    for idx in range(8):
        th = -math.pi * 0.5 + (idx + 0.5) * (math.pi / 4.0)
        ground_prop_specs.append((prop_tsuridorou, (10.45 * math.cos(th), 10.45 * math.sin(th), 5.735), math.degrees(th) + 90.0, 1.25))
    bake_joined_props(ground_prop_specs, "a16_ground_props", base_obj)

    # Layer 2: peek_upper_chukai (Tripo-textured circular mezzanine deck, balusters & interior columns)
    chukai_obj = _import_single_tripo_module("interior_chukai", mats["interior_chukai"], name="peek_upper_chukai")
    _finish_normals(chukai_obj)
    print(f"MODULE_BUILT peek_upper_chukai: tris={len(chukai_obj.data.polygons)}")

    # Layer 3: peek_roof_outer_ring (8 sculpted windowless double-tiered blue-slate roof sectors + 16 eave pendants)
    outer_roof_obj = build_outer_roof_ring(mats["roof_sector"])
    prop_tsuridorou_eave = load_clean_prop_template("tsuridorou", prop_mat, target_tris=280)
    eave_zs = []
    for child in outer_roof_obj.children:
        if child.type == "MESH":
            for v in child.data.vertices:
                rr = math.hypot(v.co.x, v.co.y)
                if 16.4 <= rr <= 17.5:
                    eave_zs.append(v.co.z)
    eave_z = min(eave_zs) if eave_zs else 10.85
    lantern_top_z = max(v.co.z for v in prop_tsuridorou_eave.vertices)
    eave_scale = 0.78
    eave_loc_z = eave_z + 0.12 - lantern_top_z * eave_scale
    eave_specs = []
    for k in range(16):
        th_deg = -90.0 + k * 22.5
        th = math.radians(th_deg)
        eave_specs.append((prop_tsuridorou_eave, (16.95 * math.cos(th), 16.95 * math.sin(th), eave_loc_z), th_deg + 90.0, eave_scale))
    bake_joined_props(eave_specs, "a16_eave_hangings", outer_roof_obj)

    # Layer 4: peek_roof_honden + sculpted Tripo Sun-Fire Orb finial mounted atop bronze lotus pedestal
    honden_roof_obj = build_honden_tower(mats["honden_tower"])
    place_prop_instance(prop_sun_orb, "a16_prop_sun_orb", (0.0, 0.0, 25.25), rot_z_deg=0.0, scale=1.15, parent_obj=honden_roof_obj)

    return base_obj, chukai_obj, outer_roof_obj, honden_roof_obj


def export_rotunda_glb():
    build_rotunda_scene()
    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_normals=True,
        export_texcoords=True,
    )
    mb = os.path.getsize(OUT_GLB) / (1024 * 1024)
    print(f"EXPORTED {OUT_GLB}: {mb:.2f} MB")


# ---------------------------------------------------------------------------
# Strict Structural, Coplanar Overlap & Tripo PBR Parity Audit
# ---------------------------------------------------------------------------
def audit_exported_glb():
    py = f"""
import json, struct, os, io, math
import numpy as np
from PIL import Image

path = {OUT_GLB!r}
sz_mb = os.path.getsize(path) / (1024 * 1024)
assert sz_mb < 15.0, f"GLB exceeds 15 MB engine cap: {{sz_mb:.2f}}"

with open(path, "rb") as f:
    f.read(12)
    c0, _ = struct.unpack("<II", f.read(8))
    gltf = json.loads(f.read(c0).decode("utf-8"))
    c1, _ = struct.unpack("<II", f.read(8))
    bin_data = f.read(c1)

ext_req = gltf.get("extensionsRequired", [])
assert ext_req == [], f"Forbidden extensionsRequired: {{ext_req}}"
assert len(gltf.get("materials", [])) == 9, f"Expected 9 materials, got {{len(gltf.get('materials', []))}}"

node_names = [n.get("name") for n in gltf.get("nodes", [])]
for req in (
    "base_rotunda_ground",
    "a16_twin_portal",
    "a16_portal_forecourt",
    *[f"a16_window_bay_{{k:02d}}" for k in range(14)],
    "a16_window_glass_ring",
    "a16_ground_props",
    "peek_upper_chukai",
    "peek_roof_outer_ring",
    "peek_roof_outer_a",
    "peek_roof_outer_b",
    "a16_eave_hangings",
    "peek_roof_honden",
    "a16_prop_sun_orb",
):
    assert req in node_names, f"Missing required node {{req}} in {{node_names}}"

unique_meshes = len(gltf.get("meshes", []))
assert unique_meshes == 12, f"Expected 12 unique meshes, got {{unique_meshes}}"

total_tris = 0
max_prim_tris = 0
render_items = 0
for n in gltf.get("nodes", []):
    if "mesh" not in n:
        continue
    m = gltf["meshes"][n["mesh"]]
    for p in m.get("primitives", []):
        render_items += 1
        t = (gltf["accessors"][p["indices"]]["count"] // 3) if "indices" in p else (gltf["accessors"][p["attributes"]["POSITION"]]["count"] // 3)
        total_tris += t
        max_prim_tris = max(max_prim_tris, t)

assert render_items == 25, f"Expected 25 RenderItems (14 shared window bays + 1 merged glass ring + forecourt + eave hangings), got {{render_items}}"
assert max_prim_tris <= 20000, f"Primitive exceeds flutter_scene 20k scan cap: {{max_prim_tris}}"

mats_by_idx = {{}}
for idx, n in enumerate(gltf["nodes"]):
    M = np.eye(4, dtype=np.float64)
    if "translation" in n:
        M[:3, 3] = n["translation"]
    if "rotation" in n:
        x, y, z, w = n["rotation"]
        R = np.array([
            [1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)],
            [2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)],
            [2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)],
        ])
        M[:3, :3] = R
    if "scale" in n:
        M[:3, :3] *= np.array(n["scale"])[None, :]
    mats_by_idx[idx] = M

parent_map = {{}}
for idx, n in enumerate(gltf["nodes"]):
    for ch in n.get("children", []):
        parent_map[ch] = idx

def world_m(idx):
    M = mats_by_idx[idx]
    cur = idx
    while cur in parent_map:
        cur = parent_map[cur]
        M = mats_by_idx[cur] @ M
    return M

def read_acc(idx):
    acc = gltf["accessors"][idx]
    bv = gltf["bufferViews"][acc["bufferView"]]
    off = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    dt = {{5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}}[acc["componentType"]]
    nc = {{"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}}[acc["type"]]
    arr = np.frombuffer(bin_data, dtype=dt, count=acc["count"] * nc, offset=off)
    return arr.reshape(acc["count"], nc) if nc > 1 else arr

all_pts = []
plane_groups = []
for idx, n in enumerate(gltf["nodes"]):
    if "mesh" not in n:
        continue
    M = world_m(idx)
    nm = n.get("name", f"node_{{idx}}")
    mesh = gltf["meshes"][n["mesh"]]
    for pi, p in enumerate(mesh["primitives"]):
        pts = read_acc(p["attributes"]["POSITION"])
        hom = np.concatenate([pts, np.ones((len(pts), 1), dtype=np.float32)], axis=1)
        wpts = (hom @ M.T)[:, :3]
        all_pts.append(wpts)
        idx_arr = read_acc(p["indices"]).reshape(-1, 3)
        p0 = wpts[idx_arr[:, 0]]
        p1 = wpts[idx_arr[:, 1]]
        p2 = wpts[idx_arr[:, 2]]
        cross = np.cross(p1 - p0, p2 - p0)
        lens = np.linalg.norm(cross, axis=1)
        valid = lens >= 1e-9
        item_key = (idx, pi)
        local_g = {{}}
        for ti in np.nonzero(valid)[0]:
            nv = cross[ti] / lens[ti]
            d = float(np.dot(nv, p0[ti]))
            gk = (round(float(nv[0]) * 30.0), round(float(nv[1]) * 30.0), round(float(nv[2]) * 30.0), round(d * 500.0))
            grp = local_g.get(gk)
            tri = (p0[ti], p1[ti], p2[ti])
            tpts = np.vstack(tri)
            if grp is None:
                local_g[gk] = [item_key, nm, nv, d, tpts.min(axis=0).copy(), tpts.max(axis=0).copy(), [tri]]
            else:
                grp[4] = np.minimum(grp[4], tpts.min(axis=0))
                grp[5] = np.maximum(grp[5], tpts.max(axis=0))
                grp[6].append(tri)
        plane_groups.extend(local_g.values())

for sign in (1.0, -1.0):
    pad_t1 = (np.array([-25.0, 0.0, -25.0]), np.array([25.0, 0.0, -25.0]), np.array([25.0, 0.0, 25.0]))
    pad_t2 = (np.array([-25.0, 0.0, -25.0]), np.array([25.0, 0.0, 25.0]), np.array([-25.0, 0.0, 25.0]))
    plane_groups.append([(-1, int(sign)), "tsuma_level2_pad", np.array([0.0, sign, 0.0]), 0.0, np.array([-25.0, 0.0, -25.0]), np.array([25.0, 0.0, 25.0]), [pad_t1, pad_t2]])

def clip_poly_2d(subj, clip):
    def sarea(pts):
        s = 0.0
        for i in range(len(pts)):
            ax, ay = pts[i]
            bx, by = pts[(i + 1) % len(pts)]
            s += ax * by - bx * ay
        return 0.5 * s
    cpts = list(clip)
    if sarea(cpts) < 0:
        cpts.reverse()
    out = list(subj)
    for i in range(len(cpts)):
        if not out:
            break
        ax, ay = cpts[i]
        bx, by = cpts[(i + 1) % len(cpts)]
        def inside(pt):
            return (bx - ax) * (pt[1] - ay) - (by - ay) * (pt[0] - ax) >= -1e-12
        inp = out
        out = []
        for j in range(len(inp)):
            p = inp[j]
            q = inp[(j + 1) % len(inp)]
            pi, qi = inside(p), inside(q)
            if pi:
                out.append(p)
            if pi != qi:
                dx, dy = q[0] - p[0], q[1] - p[1]
                ex, ey = bx - ax, by - ay
                den = ex * dy - ey * dx
                if abs(den) > 1e-18:
                    t = (ey * (p[0] - ax) - ex * (p[1] - ay)) / den
                    out.append((p[0] + dx * t, p[1] + dy * t))
    return out

def poly_area_2d(pts):
    if len(pts) < 3:
        return 0.0
    s = 0.0
    for i in range(len(pts)):
        ax, ay = pts[i]
        bx, by = pts[(i + 1) % len(pts)]
        s += ax * by - bx * ay
    return abs(s) * 0.5

plane_groups.sort(key=lambda g: g[4][0])
cos_ang = math.cos(math.radians(2.0))
sep_tol = 0.003
exact_overlaps = []
for i in range(len(plane_groups)):
    a = plane_groups[i]
    for j in range(i + 1, len(plane_groups)):
        b = plane_groups[j]
        if b[4][0] > a[5][0] + sep_tol:
            break
        if a[0] == b[0]:
            continue
        if float(np.dot(a[2], b[2])) < cos_ang:
            continue
        sep = abs(a[3] - b[3])
        if sep >= sep_tol:
            continue
        if b[4][1] > a[5][1] + sep_tol or b[5][1] < a[4][1] - sep_tol:
            continue
        if b[4][2] > a[5][2] + sep_tol or b[5][2] < a[4][2] - sep_tol:
            continue
        n = a[2]
        helper = np.array([1.0, 0.0, 0.0]) if abs(n[0]) < 0.9 else np.array([0.0, 1.0, 0.0])
        u = np.cross(n, helper)
        u /= np.linalg.norm(u)
        v = np.cross(n, u)
        v /= np.linalg.norm(v)
        def proj(tri):
            return [(float(np.dot(p, u)), float(np.dot(p, v))) for p in tri]
        area = 0.0
        if len(a[6]) * len(b[6]) <= 4096:
            for ta in a[6]:
                pa = proj(ta)
                ax0, ax1 = min(x for x, _ in pa), max(x for x, _ in pa)
                ay0, ay1 = min(y for _, y in pa), max(y for _, y in pa)
                for tb in b[6]:
                    pb = proj(tb)
                    if max(x for x, _ in pb) <= ax0 + 1e-6 or min(x for x, _ in pb) >= ax1 - 1e-6:
                        continue
                    if max(y for _, y in pb) <= ay0 + 1e-6 or min(y for _, y in pb) >= ay1 - 1e-6:
                        continue
                    area += poly_area_2d(clip_poly_2d(pa, pb))
        else:
            pts_a = [pt for ta in a[6] for pt in proj(ta)]
            pts_b = [pt for tb in b[6] for pt in proj(tb)]
            au0, au1 = min(x for x, _ in pts_a), max(x for x, _ in pts_a)
            av0, av1 = min(y for _, y in pts_a), max(y for _, y in pts_a)
            bu0, bu1 = min(x for x, _ in pts_b), max(x for x, _ in pts_b)
            bv0, bv1 = min(y for _, y in pts_b), max(y for _, y in pts_b)
            ow = max(0.0, min(au1, bu1) - max(au0, bu0))
            oh = max(0.0, min(av1, bv1) - max(av0, bv0))
            area = ow * oh
        if area >= 0.01:
            exact_overlaps.append((round(area, 3), round(sep * 1000.0, 2), a[1], b[1], tuple(np.round(n, 2).tolist()), round(a[3], 3)))

if exact_overlaps:
    print("COPLANAR_AUDIT_HITS:")
    for hit in sorted(exact_overlaps, reverse=True)[:25]:
        print(" ", hit)
assert len(exact_overlaps) == 0, f"Found {{len(exact_overlaps)}} exact coplanar overlaps!"

pts_all = np.vstack(all_pts)
bmin = pts_all.min(axis=0).round(3).tolist()
bmax = pts_all.max(axis=0).round(3).tolist()
assert 31.0 <= bmax[1] <= 35.5, f"Expected tall v4 peak in [31.0, 35.5], got {{bmax[1]:.2f}}"
assert pts_all[:, 2].max() > 16.8, f"SW front stair missing at glTF +Z: maxZ={{pts_all[:,2].max():.2f}}"
assert pts_all[:, 2].min() < -16.0 and pts_all[:, 2].min() > -19.5, f"Unexpected minZ={{pts_all[:,2].min():.2f}}"

mat_stats = {{}}
for m in gltf.get("materials", []):
    nm = m.get("name", "mat")
    pbr = m.get("pbrMetallicRoughness", {{}})
    if nm == "a16_mat_window_glass":
        ext = m.get("extensions", {{}})
        assert "KHR_materials_transmission" in ext, f"{{nm}} missing KHR_materials_transmission: {{m}}"
        assert m.get("doubleSided", False) is True, f"{{nm}} must be doubleSided"
        mat_stats[nm] = {{
            "transmission": round(float(ext["KHR_materials_transmission"].get("transmissionFactor", 0.0)), 3),
            "ior": round(float(ext.get("KHR_materials_ior", {{}}).get("ior", 1.5)), 3),
            "roughness": round(float(pbr.get("roughnessFactor", 0.0)), 3),
        }}
        continue
    def load_tex(ref):
        im_def = gltf["images"][gltf["textures"][ref["index"]]["source"]]
        bv = gltf["bufferViews"][im_def["bufferView"]]
        raw = bin_data[bv.get("byteOffset",0):bv.get("byteOffset",0)+bv["byteLength"]]
        return np.asarray(Image.open(io.BytesIO(raw)).convert("RGB"), dtype=np.float32) / 255.0
    bc = load_tex(pbr["baseColorTexture"])
    mr = load_tex(pbr["metallicRoughnessTexture"])
    assert bc.shape[0] >= 2048 and bc.shape[1] >= 2048, f"{{nm}} BC too small: {{bc.shape}}"
    assert "normalTexture" in m, f"{{nm}} missing normalTexture"
    mat_stats[nm] = {{
        "bc_shape": list(bc.shape[:2]),
        "mr_shape": list(mr.shape[:2]),
        "rgb_med": np.median(bc, axis=(0,1)).round(3).tolist(),
        "rough_med": round(float(np.median(mr[:,:,1])), 3),
    }}

summary = {{
    "size_mb": round(sz_mb, 2),
    "unique_meshes": int(unique_meshes),
    "tris": int(total_tris),
    "max_prim_tris": int(max_prim_tris),
    "render_items": int(render_items),
    "materials": len(gltf.get("materials", [])),
    "node_count": len(node_names),
    "extensionsRequired": ext_req,
    "exact_coplanar_overlaps": len(exact_overlaps),
    "bbox_min_yup": bmin,
    "bbox_max_yup": bmax,
    "materials_audit": mat_stats,
}}
print("A16_V4_AUDIT_PASS", json.dumps(summary, indent=2))
with open(os.path.join({OUT_DIR!r}, "rotunda_metrics.json"), "w") as f:
    json.dump(summary, f, indent=2)
"""
    subprocess.run([_find_uv_bin(), "run", "--with", "pillow", "--with", "numpy", "python3", "-c", py], check=True)


# ---------------------------------------------------------------------------
# Studio Multi-Angle & Exploded Verification Renders
# ---------------------------------------------------------------------------
def point_obj(obj, loc, target):
    d = Vector(target) - Vector(loc)
    obj.location = Vector(loc)
    obj.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


def setup_studio(res_x=1120, res_y=760):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in scene.render.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = 16
    scene.render.resolution_x = res_x
    scene.render.resolution_y = res_y
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("RotundaStudio")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.42, 0.46, 0.50, 1.0)
    bg.inputs["Strength"].default_value = 0.78

    sun = bpy.data.lights.new("SunKey", "SUN")
    sun.energy = 4.0
    sun.color = (1.0, 0.96, 0.90)
    so = bpy.data.objects.new("SunKey", sun)
    scene.collection.objects.link(so)
    point_obj(so, (-30.0, -38.0, 38.0), (0, 0, 10.0))

    fill = bpy.data.lights.new("SunFill", "SUN")
    fill.energy = 1.25
    fill.color = (0.76, 0.85, 1.0)
    fo = bpy.data.objects.new("SunFill", fill)
    scene.collection.objects.link(fo)
    point_obj(fo, (34.0, 30.0, 22.0), (0, 0, 8.0))

    cam_d = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    scene.camera = cam
    return scene, cam


def set_hide_tree(obj, hide):
    obj.hide_render = hide
    for ch in obj.children:
        set_hide_tree(ch, hide)


def render_studio_sheets():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene, cam = setup_studio()
    bpy.ops.import_scene.gltf(filepath=OUT_GLB)

    bpy.ops.mesh.primitive_plane_add(size=140.0, location=(0.0, 0.0, 0.0))
    g = bpy.context.active_object
    gm = bpy.data.materials.new("L2Pad")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.46, 0.45, 0.42, 1.0)
    gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.85
    g.data.materials.append(gm)

    bpy.ops.mesh.primitive_cylinder_add(radius=0.22, depth=1.85, location=(0.0, -19.5, 0.925))
    h = bpy.context.active_object
    hm = bpy.data.materials.new("Human")
    hm.use_nodes = True
    hm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.86, 0.18, 0.14, 1.0)
    h.data.materials.append(hm)

    chukai = bpy.data.objects["peek_upper_chukai"]
    outer_r = bpy.data.objects["peek_roof_outer_ring"]
    honden_r = bpy.data.objects["peek_roof_honden"]

    def place_kit(glb_name, name, f, r, z, rot_deg, scale=1.0):
        gp = os.path.join(ASSETS, glb_name)
        if not os.path.exists(gp):
            return None
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=gp)
        objs = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
        root = bpy.data.objects.new(name, None)
        bpy.context.scene.collection.objects.link(root)
        for o in objs:
            o.parent = root
        root.location = Vector((r, f, z))
        root.rotation_euler = (0.0, 0.0, math.radians(rot_deg))
        root.scale = (scale, scale, scale)
        return root

    # Sheet 1: Exterior Hero SW, Exterior Hero NE, Side Torii #7 Scale, Top-Down Oculus
    point_obj(cam, (-42.0, -52.0, 40.0), (0.0, 0.0, 14.5))
    cam.data.lens = 35
    p_sw = os.path.join(OUT_DIR, "studio_ext_sw.png")
    scene.render.filepath = p_sw
    bpy.ops.render.render(write_still=True)

    point_obj(cam, (42.0, 52.0, 40.0), (0.0, 0.0, 14.5))
    cam.data.lens = 35
    p_ne = os.path.join(OUT_DIR, "studio_ext_ne.png")
    scene.render.filepath = p_ne
    bpy.ops.render.render(write_still=True)

    point_obj(cam, (0.0, -1.5, 62.0), (0.0, 0.0, 12.0))
    cam.data.lens = 38
    p_top = os.path.join(OUT_DIR, "studio_ext_top.png")
    scene.render.filepath = p_top
    bpy.ops.render.render(write_still=True)

    torii = place_kit("tsuma_032_torii_amaterasu.glb", "Colossal_Torii_7", -29.0, 0.0, -1.05, 0.0, scale=2.25)
    c_a = place_kit("tsuma_w2_06_rear_cloister.glb", "W2_Cloister_a", 21.65, -4.0, 0.22, 180.0)
    c_b = place_kit("tsuma_w2_06_rear_cloister.glb", "W2_Cloister_b", 21.65, 4.0, 0.22, 180.0)
    point_obj(cam, (48.0, -58.0, 38.0), (0.0, -5.0, 14.5))
    cam.data.lens = 35
    p_torii = os.path.join(OUT_DIR, "studio_ext_torii.png")
    scene.render.filepath = p_torii
    bpy.ops.render.render(write_still=True)

    sheet_ext = os.path.join(OUT_DIR, "a16_v4_studio_ext.png")
    stitch_2x2(
        [
            (p_sw, "1. Exterior Hero SW (Tall 10m Walls + Twin Doors + Compact Roof)"),
            (p_ne, "2. Exterior Hero NE (Unbroken Window Bay Ring & Windowless Roof)"),
            (p_torii, "3. Scale Check vs Colossal Torii #7 (+12.9m) & W2 Kit"),
            (p_top, "4. Top-Down Oculus + Honden Tower & Lotus Finial"),
        ],
        "A-16 (#069) v4 Tripo End-to-End Exterior Verification",
        sheet_ext,
    )

    for extra in (torii, c_a, c_b):
        if extra is not None:
            set_hide_tree(extra, True)

    # Sheet 2: Cutaways & Exploded Verification
    set_hide_tree(outer_r, True)
    set_hide_tree(honden_r, True)
    point_obj(cam, (-26.0, -32.0, 34.0), (0.0, 0.0, 5.0))
    cam.data.lens = 36
    p_cut_mez = os.path.join(OUT_DIR, "studio_cut_mezzanine.png")
    scene.render.filepath = p_cut_mez
    bpy.ops.render.render(write_still=True)

    set_hide_tree(chukai, True)
    point_obj(cam, (-24.0, -28.0, 36.0), (0.0, 0.0, 3.0))
    cam.data.lens = 36
    p_cut_court = os.path.join(OUT_DIR, "studio_cut_courtyard.png")
    scene.render.filepath = p_cut_court
    bpy.ops.render.render(write_still=True)

    set_hide_tree(chukai, False)
    set_hide_tree(outer_r, False)
    set_hide_tree(honden_r, False)
    point_obj(cam, (-10.5, -29.0, 7.8), (0.0, -14.0, 5.0))
    cam.data.lens = 36
    p_doors = os.path.join(OUT_DIR, "studio_sw_doors.png")
    scene.render.filepath = p_doors
    bpy.ops.render.render(write_still=True)

    point_obj(cam, (15.5, -24.5, 7.2), (8.5, -12.5, 6.2))
    cam.data.lens = 38
    p_win_close = os.path.join(OUT_DIR, "a16_v4_window_closeup.png")
    scene.render.filepath = p_win_close
    bpy.ops.render.render(write_still=True)

    chukai.location.z += 12.0
    outer_r.location.z += 23.0
    honden_r.location.z += 30.0
    point_obj(cam, (-54.0, -68.0, 54.0), (0.0, 0.0, 26.0))
    cam.data.lens = 34
    p_exp = os.path.join(OUT_DIR, "studio_exploded.png")
    scene.render.filepath = p_exp
    bpy.ops.render.render(write_still=True)

    sheet_cut = os.path.join(OUT_DIR, "a16_v4_studio_cutaway.png")
    stitch_2x2(
        [
            (p_cut_mez, "1. Roof-Off Cutaway (Chukai Mezzanine & Stairs)"),
            (p_cut_court, "2. Courtyard Cutaway (Jade Moat + Bronze Rays + Mirror)"),
            (p_doors, "3. SW Twin Portals Detail vs 1.85m Guard Cylinder"),
            (p_exp, "4. 4-Layer Exploded Stack"),
        ],
        "A-16 (#069) v4 Tripo Interiors & 4-Layer Cutaway Verification",
        sheet_cut,
    )


def stitch_2x2(panels, title, out_path):
    py = f"""
import json
from PIL import Image, ImageDraw
panels = {json.dumps(panels)}
w, h = 1120, 760
canvas = Image.new("RGB", (w * 2, h * 2 + 52), (24, 28, 34))
dr = ImageDraw.Draw(canvas)
dr.text((24, 16), {title!r}, fill=(238, 242, 246))
pos = [(0, 52), (w, 52), (0, 52 + h), (w, 52 + h)]
for (p, lbl), (x, y) in zip(panels, pos):
    im = Image.open(p).convert("RGB").resize((w, h))
    canvas.paste(im, (x, y))
    dr.rectangle([x + 10, y + 10, x + 680, y + 40], fill=(16, 18, 22))
    dr.text((x + 18, y + 18), lbl, fill=(242, 246, 250))
canvas.save({out_path!r})
print("STITCHED", {out_path!r})
"""
    subprocess.run([_find_uv_bin(), "run", "--with", "pillow", "python3", "-c", py], check=True)


def main():
    export_rotunda_glb()
    audit_exported_glb()
    render_studio_sheets()


if __name__ == "__main__":
    main()
