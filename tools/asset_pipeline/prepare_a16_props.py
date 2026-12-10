import json
import math
import os
import shutil
import subprocess
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
PROPS_DIR = os.path.join(ROOT, "tools/asset_pipeline/work/a16_props")
OUT_DIR = "/tmp/tsuma_a16_rotunda"
TEX_DIR = os.path.join(OUT_DIR, "_prop_tex")
os.makedirs(PROPS_DIR, exist_ok=True)
os.makedirs(OUT_DIR, exist_ok=True)
os.makedirs(TEX_DIR, exist_ok=True)


def find_uv_bin():
    return shutil.which("uv") or "/opt/homebrew/bin/uv"


def find_gltf_transform():
    return shutil.which("gltf-transform") or "/opt/homebrew/bin/gltf-transform"


def maybe_decode_meshopt(src_glb):
    with open(src_glb, "rb") as f:
        header = f.read(8192)
    if b"EXT_meshopt_compression" not in header:
        return src_glb
    gt = shutil.which("gltf-transform") or "/opt/homebrew/bin/gltf-transform"
    if gt and os.path.exists(gt):
        decoded = os.path.join(OUT_DIR, os.path.basename(src_glb).replace(".glb", "_decoded.glb"))
        subprocess.run([gt, "copy", src_glb, decoded], check=True)
        return decoded
    return src_glb


def extract_textures_from_glb(src_glb, slug):
    """Extract embedded PBR images from GLB using python pillow/struct so calibration is exact."""
    out_paths = {}
    py = f"""
import json, struct, os, io
from PIL import Image

with open({src_glb!r}, "rb") as f:
    f.read(12)
    c0, _ = struct.unpack("<II", f.read(8))
    gltf = json.loads(f.read(c0).decode("utf-8"))
    c1, _ = struct.unpack("<II", f.read(8))
    bin_data = f.read(c1)

mat = gltf.get("materials", [{{}}])[0]
pbr = mat.get("pbrMetallicRoughness", {{}})

def dump_tex(tex_ref, tag):
    if not tex_ref:
        return None
    img_idx = gltf["textures"][tex_ref["index"]]["source"]
    im_def = gltf["images"][img_idx]
    bv = gltf["bufferViews"][im_def["bufferView"]]
    raw = bin_data[bv.get("byteOffset", 0):bv.get("byteOffset", 0) + bv["byteLength"]]
    im = Image.open(io.BytesIO(raw)).convert("RGB")
    if im.size != (1024, 1024):
        im = im.resize((1024, 1024), Image.Resampling.LANCZOS)
    p = os.path.join({TEX_DIR!r}, f"{slug}_{{tag}}.png")
    im.save(p, optimize=True)
    return p

res = {{
    "bc": dump_tex(pbr.get("baseColorTexture"), "raw_bc"),
    "mr": dump_tex(pbr.get("metallicRoughnessTexture"), "raw_mr"),
    "nm": dump_tex(mat.get("normalTexture"), "raw_nm"),
}}
print(json.dumps(res))
"""
    proc = subprocess.run(
        [find_uv_bin(), "run", "--with", "pillow", "python3", "-c", py],
        check=True,
        capture_output=True,
        text=True,
    )
    return json.loads(proc.stdout.strip().splitlines()[-1])


def calibrate_prop_textures(raw_paths, slug):
    """Calibrate extracted PBR maps cleanly for metal, lacquer, granite, and lantern glow."""
    out_bc = os.path.join(TEX_DIR, f"{slug}_cal_bc.jpg")
    out_mr = os.path.join(TEX_DIR, f"{slug}_cal_mr.png")
    out_nm = os.path.join(TEX_DIR, f"{slug}_cal_nm.jpg")
    out_em = os.path.join(TEX_DIR, f"{slug}_cal_em.jpg")

    py = f"""
import json, os, numpy as np
from PIL import Image

raw = {json.dumps(raw_paths)}
bc = np.asarray(Image.open(raw["bc"]).convert("RGB"), dtype=np.float32) / 255.0
if raw.get("mr"):
    mr = np.asarray(Image.open(raw["mr"]).convert("RGB"), dtype=np.float32) / 255.0
else:
    mr = np.zeros_like(bc); mr[:, :, 1] = 0.55

rough = mr[:, :, 1].copy()
metal = mr[:, :, 2].copy()
lum = 0.2126 * bc[:, :, 0] + 0.7152 * bc[:, :, 1] + 0.0722 * bc[:, :, 2]
sat = bc.max(axis=2) - bc.min(axis=2)
em = np.zeros_like(bc)

slug = {slug!r}
if slug == "sun_orb":
    # Outer ring pale gold/silver, inner flame dark bronze
    bright = lum > 0.42
    bc[bright] = np.clip(bc[bright] * 1.05 + np.array([0.04, 0.03, 0.0]), 0.15, 0.94)
    metal = np.where(bright, np.clip(np.maximum(metal, 0.80), 0.78, 0.95), np.clip(np.maximum(metal, 0.58), 0.45, 0.82))
    rough = np.where(bright, np.clip(rough, 0.20, 0.34), np.clip(rough, 0.32, 0.48))
    em = np.where(bright[:, :, None], bc * 0.22, bc * 0.05)
elif slug == "shinkyo_mirror":
    # Center silver-gold mirror face vs gilded crane stand vs dark lacquer altar
    mirror_like = (lum > 0.56) & (sat < 0.22)
    gold_like = (lum > 0.32) & (bc[:, :, 0] > bc[:, :, 2] + 0.08)
    metal = np.where(mirror_like, 0.92, np.where(gold_like, np.maximum(metal, 0.45), np.clip(metal, 0.0, 0.25)))
    rough = np.where(mirror_like, 0.16, np.where(gold_like, np.clip(rough, 0.38, 0.56), np.clip(rough, 0.52, 0.74)))
    bc = np.clip(bc, 0.04, 0.93)
elif slug == "toro_lantern":
    # Pale ashlar granite parity ([0.76, 0.74, 0.69], rough ~0.84) + warm firebox glow
    warm_pane = (lum > 0.72) & (bc[:, :, 0] > bc[:, :, 2] + 0.10)
    stone = ~warm_pane
    s_med = np.median(bc[stone], axis=0)
    bc[stone] = np.clip(bc[stone] - s_med + np.array([0.75, 0.73, 0.68]), 0.32, 0.92)
    metal = np.where(stone, np.clip(metal, 0.0, 0.04), 0.0)
    rough = np.where(stone, np.clip(rough * 0.4 + 0.50, 0.74, 0.92), 0.84)
    em = np.where(warm_pane[:, :, None], np.array([0.95, 0.68, 0.28]), 0.0)
elif slug == "tsuridorou":
    # Patinated aged bronze cage + bright glowing cream-amber firebox core
    warm_pane = (lum > 0.62) & (bc[:, :, 0] > bc[:, :, 2] + 0.12)
    bronze = ~warm_pane
    metal = np.where(bronze, np.clip(np.maximum(metal, 0.72), 0.55, 0.85), 0.0)
    rough = np.where(bronze, np.clip(rough * 0.45 + 0.18, 0.30, 0.52), 0.84)
    bc = np.clip(bc, 0.05, 0.93)
    em = np.where(warm_pane[:, :, None], np.array([0.98, 0.72, 0.30]), 0.0)

Image.fromarray((np.clip(bc, 0, 1) * 255).astype(np.uint8)).save({out_bc!r}, quality=92)
mr_out = np.zeros_like(bc)
mr_out[:, :, 1] = np.clip(rough, 0, 1)
mr_out[:, :, 2] = np.clip(metal, 0, 1)
Image.fromarray((mr_out * 255).astype(np.uint8)).save({out_mr!r}, optimize=True)
if raw.get("nm"):
    nm = Image.open(raw["nm"]).convert("RGB")
    nm.save({out_nm!r}, quality=90)
has_em = float(em.max()) > 0.02
if has_em:
    Image.fromarray((np.clip(em, 0, 1) * 255).astype(np.uint8)).save({out_em!r}, quality=90)
print(json.dumps({{
    "bc": {out_bc!r},
    "mr": {out_mr!r},
    "nm": {out_nm!r} if raw.get("nm") else None,
    "em": {out_em!r} if has_em else None,
    "rough_med": round(float(np.median(rough)), 3),
    "metal_p90": round(float(np.percentile(metal, 90)), 3),
}}))
"""
    proc = subprocess.run(
        [find_uv_bin(), "run", "--with", "pillow", "--with", "numpy", "python3", "-c", py],
        check=True,
        capture_output=True,
        text=True,
    )
    return json.loads(proc.stdout.strip().splitlines()[-1])


def strip_loose_islands_preserve_uv(obj, min_vert_fraction=0.015):
    """Find disconnected components in 3D spatial space (across UV seams) without welding UVs."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    # Map spatial position key -> list of UV-split vertex indices
    pos_groups = {}
    vert_key = {}
    for v in bm.verts:
        k = (round(v.co.x, 4), round(v.co.y, 4), round(v.co.z, 4))
        vert_key[v.index] = k
        pos_groups.setdefault(k, []).append(v)

    visited = set()
    comps = []
    for v in bm.verts:
        if v.index in visited:
            continue
        stack = [v]
        comp = []
        visited.add(v.index)
        while stack:
            cur = stack.pop()
            comp.append(cur)
            # Traverse mesh edges AND co-located UV-seam vertices
            for e in cur.link_edges:
                ov = e.other_vert(cur)
                if ov.index not in visited:
                    visited.add(ov.index)
                    stack.append(ov)
            for sibling in pos_groups[vert_key[cur.index]]:
                if sibling.index not in visited:
                    visited.add(sibling.index)
                    stack.append(sibling)
        comps.append(comp)

    if len(comps) > 1:
        comps.sort(key=len, reverse=True)
        cutoff = max(12, int(len(comps[0]) * min_vert_fraction))
        del_verts = [v for c in comps[1:] if len(c) < cutoff for v in c]
        if del_verts:
            bmesh.ops.delete(bm, geom=del_verts, context="VERTS")
    bmesh.ops.dissolve_degenerate(bm, dist=1e-5, edges=bm.edges[:])
    slivers = [f for f in bm.faces if not f.is_valid or f.calc_area() < 1e-8]
    if slivers:
        bmesh.ops.delete(bm, geom=slivers, context="FACES")
    bm.normal_update()
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def bind_pbr_material(obj, slug, cal_paths, emission_strength=0.0):
    mat = bpy.data.materials.new(f"a16_{slug}")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tex_bc = nt.nodes.new("ShaderNodeTexImage")
    tex_bc.image = bpy.data.images.load(cal_paths["bc"], check_existing=False)
    tex_bc.image.colorspace_settings.name = "sRGB"
    nt.links.new(tex_bc.outputs["Color"], bsdf.inputs["Base Color"])

    tex_mr = nt.nodes.new("ShaderNodeTexImage")
    tex_mr.image = bpy.data.images.load(cal_paths["mr"], check_existing=False)
    tex_mr.image.colorspace_settings.name = "Non-Color"
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tex_mr.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])

    if cal_paths.get("nm"):
        tex_nm = nt.nodes.new("ShaderNodeTexImage")
        tex_nm.image = bpy.data.images.load(cal_paths["nm"], check_existing=False)
        tex_nm.image.colorspace_settings.name = "Non-Color"
        nm_node = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(tex_nm.outputs["Color"], nm_node.inputs["Color"])
        nt.links.new(nm_node.outputs["Normal"], bsdf.inputs["Normal"])

    if cal_paths.get("em") and emission_strength > 0.01:
        tex_em = nt.nodes.new("ShaderNodeTexImage")
        tex_em.image = bpy.data.images.load(cal_paths["em"], check_existing=False)
        tex_em.image.colorspace_settings.name = "sRGB"
        nt.links.new(tex_em.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = emission_strength

    obj.data.materials.clear()
    obj.data.materials.append(mat)
    for p in obj.data.polygons:
        p.material_index = 0


def apply_clean_normals(obj):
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


# Spec: slug, target_height_m, anchor_top (True for hanging lantern), rot_z_deg, emission_strength
PROP_SPECS = [
    ("sun_orb", 6.80, False, -90.0, 0.25),
    ("shinkyo_mirror", 2.55, False, -90.0, 0.0),
    ("toro_lantern", 2.15, False, -90.0, 0.70),
    ("tsuridorou", 0.85, True, -90.0, 0.85),
]


def prepare_one_prop(slug, target_h, anchor_top, rot_z_deg, em_strength):
    raw_glb = os.path.join(PROPS_DIR, f"{slug}_raw_pbr.glb")
    if not os.path.exists(raw_glb):
        raise FileNotFoundError(f"Missing {raw_glb}")
    decoded_glb = maybe_decode_meshopt(raw_glb)
    raw_tex = extract_textures_from_glb(decoded_glb, slug)
    cal_tex = calibrate_prop_textures(raw_tex, slug)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=decoded_glb)
    meshes = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    for o in meshes:
        wm = o.matrix_world.copy()
        o.parent = None
        o.data.transform(wm)
        o.matrix_world = Matrix.Identity(4)
    for o in list(bpy.data.objects):
        if o.type != "MESH":
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = f"a16_prop_{slug}"

    strip_loose_islands_preserve_uv(obj)
    if abs(rot_z_deg) > 1e-3:
        obj.data.transform(Matrix.Rotation(math.radians(rot_z_deg), 4, "Z"))
        obj.data.update()

    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    cx, cy = 0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys))
    raw_h = max(zs) - min(zs)
    s = target_h / max(raw_h, 1e-5)
    z_ref = max(zs) if anchor_top else min(zs)
    obj.data.transform(Matrix.Translation((-cx, -cy, -z_ref)))
    obj.data.transform(Matrix.Diagonal((s, s, s, 1.0)))
    obj.data.update()

    bind_pbr_material(obj, slug, cal_tex, emission_strength=em_strength)
    apply_clean_normals(obj)

    xs2 = [v.co.x for v in obj.data.vertices]
    ys2 = [v.co.y for v in obj.data.vertices]
    zs2 = [v.co.z for v in obj.data.vertices]
    tris = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)
    out_glb = os.path.join(PROPS_DIR, f"{slug}_clean.glb")
    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_normals=True,
        export_texcoords=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )
    info = {
        "slug": slug,
        "tris": tris,
        "size_mb": round(os.path.getsize(out_glb) / (1024 * 1024), 2),
        "bbox": [round(max(xs2) - min(xs2), 3), round(max(ys2) - min(ys2), 3), round(max(zs2) - min(zs2), 3)],
        "z_range": [round(min(zs2), 3), round(max(zs2), 3)],
        "cal_tex": cal_tex,
    }
    print("PROP_CLEAN", json.dumps(info))
    return info


def point_obj(obj, loc, target):
    d = Vector(target) - Vector(loc)
    obj.location = Vector(loc)
    obj.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


def setup_studio(sun_energy=3.8):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = 16
    scene.render.resolution_x = 900
    scene.render.resolution_y = 660
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("PropStudio")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.38, 0.42, 0.47, 1.0)
    bg.inputs["Strength"].default_value = 0.85

    sun = bpy.data.lights.new("KeySun", "SUN")
    sun.energy = sun_energy
    sun.color = (1.0, 0.96, 0.90)
    so = bpy.data.objects.new("KeySun", sun)
    scene.collection.objects.link(so)
    point_obj(so, (-8.0, -10.0, 12.0), (0, 0, 1.5))

    fill = bpy.data.lights.new("FillSun", "SUN")
    fill.energy = 1.2
    fill.color = (0.78, 0.86, 1.0)
    fo = bpy.data.objects.new("FillSun", fill)
    scene.collection.objects.link(fo)
    point_obj(fo, (10.0, 8.0, 7.0), (0, 0, 1.5))

    cam_d = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    scene.camera = cam
    return scene, cam


def render_review_sheet():
    panels = []
    for slug, _h, anchor_top, _rz, _em in PROP_SPECS:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        scene, cam = setup_studio()
        glb = os.path.join(PROPS_DIR, f"{slug}_clean.glb")
        bpy.ops.import_scene.gltf(filepath=glb)
        objs = [o for o in bpy.data.objects if o.type == "MESH"]
        zs = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
        z_min = min(c.z for c in zs)
        z_max = max(c.z for c in zs)
        z_mid = 0.5 * (z_min + z_max)
        h = max(0.5, z_max - z_min)
        dist = h * 1.95

        # Reference 1.85m human cylinder off to side (+X)
        bpy.ops.mesh.primitive_cylinder_add(radius=0.20, depth=1.85, location=(max(1.2, h * 0.55), 0.0, z_min + 0.925))
        pole = bpy.context.active_object
        pm = bpy.data.materials.new("ScalePole")
        pm.use_nodes = True
        pm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.85, 0.22, 0.16, 1.0)
        pole.data.materials.append(pm)

        # Render 3/4 view from Blender -Y side (front)
        point_obj(cam, (dist * 0.55, -dist * 0.90, z_mid + h * 0.22), (h * 0.12, 0.0, z_mid))
        cam.data.lens = 42
        p = os.path.join(OUT_DIR, f"prop_{slug}_review.png")
        scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        panels.append((p, f"{slug} (H={h:.2f}m, front=-Y)"))

    sheet = os.path.join(OUT_DIR, "props_review_sheet.png")
    py = f"""
from PIL import Image, ImageDraw
panels = {json.dumps(panels)}
w, h = 900, 660
canvas = Image.new("RGB", (w * 2, h * 2), (32, 36, 42))
dr = ImageDraw.Draw(canvas)
positions = [(0, 0), (w, 0), (0, h), (w, h)]
for (p, lbl), (x, y) in zip(panels, positions):
    im = Image.open(p).convert("RGB").resize((w, h))
    canvas.paste(im, (x, y))
    dr.rectangle([x + 8, y + 8, x + 460, y + 36], fill=(18, 20, 24))
    dr.text((x + 16, y + 15), lbl, fill=(240, 244, 248))
canvas.save({sheet!r})
print("SAVED_PROPS_SHEET", {sheet!r})
"""
    subprocess.run([find_uv_bin(), "run", "--with", "pillow", "python3", "-c", py], check=True)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    targets = [a for a in argv if not a.startswith("--")]
    specs = [s for s in PROP_SPECS if not targets or s[0] in targets]
    results = {}
    for slug, target_h, anchor_top, rot_z_deg, em_strength in specs:
        results[slug] = prepare_one_prop(slug, target_h, anchor_top, rot_z_deg, em_strength)
    render_review_sheet()
    with open(os.path.join(OUT_DIR, "props_metrics.json"), "w", encoding="utf-8") as f:
        json.dump(results, f, indent=2)


if __name__ == "__main__":
    main()
