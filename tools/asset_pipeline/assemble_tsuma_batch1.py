import bpy
import bmesh
import json
import math
import os
import struct
from mathutils import Matrix, Vector

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
RAW_DIR = os.path.join(ROOT, "tools/asset_pipeline/work/tripo_batch1_raw")
ASSETS_DIR = os.path.join(ROOT, "assets/models")
os.makedirs(ASSETS_DIR, exist_ok=True)

SPECS = [
    ("shrine_fortunes_sanctuary", "tsuma_g08_shrine_fortunes_sanctuary.glb", (24.30, 24.30, 22.80)),
    ("shrine_east_priest_hall", "tsuma_g08_shrine_east_priest_hall.glb", (19.58, 12.20, 11.40)),
    ("magistrate_watchtower", "tsuma_g09_magistrate_watchtower.glb", (12.15, 12.15, 14.20)),
    ("red_lotus_grand_hall", "tsuma_g09_red_lotus_grand_hall.glb", (50.00, 17.20, 16.00)),
    ("magistrate_main_hall", "tsuma_g09_magistrate_main_hall.glb", (33.08, 13.80, 14.20)),
    ("kakita_main_hall", "tsuma_g09_kakita_main_hall.glb", (36.00, 13.20, 13.80)),
    ("red_lotus_mid_return", "tsuma_g09_red_lotus_mid_return.glb", (17.55, 8.90, 10.60)),
    ("g10_gate_of_duels_court", "tsuma_g10_gate_of_duels_court.glb", (22.00, 9.30, 8.80)),
    ("g10_shrine_quarter_hall", "tsuma_g10_shrine_quarter_hall.glb", (18.90, 11.20, 8.90)),
    ("g10_central_market_shop", "tsuma_g10_central_market_shop.glb", (18.90, 10.20, 8.60)),
]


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


def sample_stone_uv(obj):
    """Sample median-luminance neutral stone UV coordinate from lower masonry plinth faces."""
    mesh = obj.data
    uv_layer = mesh.uv_layers.active
    if not uv_layer:
        return Vector((0.5, 0.5))

    im = None
    for slot in obj.material_slots:
        mat = slot.material
        if not mat or not mat.use_nodes:
            continue
        bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if not bsdf:
            continue
        bc = bsdf.inputs["Base Color"]
        if bc.is_linked and bc.links[0].from_node.type == "TEX_IMAGE":
            im = bc.links[0].from_node.image
            if im:
                break

    if not im:
        return Vector((0.5, 0.5))

    w, h = im.size
    px = [0.0] * len(im.pixels)
    im.pixels.foreach_get(px)

    cands = []
    for p in mesh.polygons:
        c = p.center
        if not (0.15 <= c.z <= 1.20 and abs(p.normal.z) < 0.45):
            continue
        lis = p.loop_indices
        if not lis:
            continue
        u = sum(uv_layer.data[li].uv.x for li in lis) / len(lis)
        v = sum(uv_layer.data[li].uv.y for li in lis) / len(lis)
        ix = max(0, min(w - 1, int((u % 1.0) * w)))
        iy = max(0, min(h - 1, int((v % 1.0) * h)))
        idx = (iy * w + ix) * 4
        r, g, b = px[idx], px[idx + 1], px[idx + 2]
        lum = 0.299 * r + 0.587 * g + 0.114 * b
        min_lum = lum
        max_lum = lum
        max_rb = abs(r - b)
        for dy in range(-2, 3):
            ny = max(0, min(h - 1, iy + dy))
            row_off = ny * w
            for dx in range(-2, 3):
                nx = max(0, min(w - 1, ix + dx))
                nidx = (row_off + nx) * 4
                nr, ng, nb = px[nidx], px[nidx + 1], px[nidx + 2]
                nlum = 0.299 * nr + 0.587 * ng + 0.114 * nb
                if nlum < min_lum:
                    min_lum = nlum
                if nlum > max_lum:
                    max_lum = nlum
                rb = abs(nr - nb)
                if rb > max_rb:
                    max_rb = rb
        patch_spread = max_lum - min_lum
        cands.append((lum, patch_spread, max_rb, Vector((u, v))))

    neutral = [
        (lum, uv)
        for lum, patch_spread, max_rb, uv in cands
        if patch_spread <= 0.08 and max_rb <= 0.08 and 0.18 <= lum <= 0.44
    ]
    pool = neutral if neutral else [
        (lum, uv)
        for lum, patch_spread, _, uv in cands
        if patch_spread <= 0.12 and 0.14 <= lum <= 0.55
    ]
    if not pool:
        pool = [(lum, uv) for lum, _, _, uv in cands]
    if not pool:
        return Vector((0.5, 0.5))
    pool.sort(key=lambda item: item[0])
    return pool[len(pool) * 40 // 100][1]


def strip_underside_cap(obj, code, z_thresh=0.14, nz_thresh=-0.75):
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.faces.ensure_lookup_table()
    to_remove = [
        f for f in bm.faces
        if f.calc_center_median().z < z_thresh and f.normal.z < nz_thresh
    ]
    removed = len(to_remove)
    for f in to_remove:
        bm.faces.remove(f)
    bm.edges.ensure_lookup_table()
    for e in [e for e in bm.edges if not e.link_faces]:
        bm.edges.remove(e)
    bm.verts.ensure_lookup_table()
    for v in [v for v in bm.verts if not v.link_faces]:
        bm.verts.remove(v)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    print(f"STRIPPED_UNDERSIDE {code}: removed {removed} downward cap faces (z<{z_thresh:.2f}, nz<{nz_thresh:.2f})")


def add_vertical_foundation_skirt(obj, code, skirt_depth=6.50, inset=0.15):
    mesh = obj.data
    stone_uv = sample_stone_uv(obj)

    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    uv_layer = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")

    plinth_verts = [v for v in bm.verts if 0.30 <= v.co.z <= 1.50]
    if len(plinth_verts) < 4:
        plinth_verts = [v for v in bm.verts if 0.08 <= v.co.z <= 1.20]
    assert plinth_verts, f"{code}: no plinth verts found for skirt!"

    xs = [v.co.x for v in plinth_verts]
    ys = [v.co.y for v in plinth_verts]
    x0 = min(xs) + inset
    x1 = max(xs) - inset
    y0 = min(ys) + inset
    y1 = max(ys) - inset
    assert x1 > x0 + 0.2 and y1 > y0 + 0.2, f"{code}: degenerate plinth bbox {(x0, x1, y0, y1)}"

    z0, z1 = -skirt_depth, 0.18
    cx, cy, cz = 0.5 * (x0 + x1), 0.5 * (y0 + y1), 0.5 * (z0 + z1)
    sx, sy, sz = x1 - x0, y1 - y0, z1 - z0
    mat = Matrix.Translation((cx, cy, cz)) @ Matrix.Diagonal((sx, sy, sz, 1.0))
    res = bmesh.ops.create_cube(bm, size=1.0, matrix=mat)
    cube_verts = set(res["verts"])
    cube_faces = [f for f in bm.faces if all(v in cube_verts for v in f.verts)]
    bmesh.ops.recalc_face_normals(bm, faces=cube_faces)

    for f in cube_faces:
        if abs(f.normal.z) > 0.8:
            bm.faces.remove(f)
        else:
            f.material_index = 0
            d = 0.0015
            u0 = max(0.01, min(0.99, stone_uv.x - d))
            u1 = max(0.01, min(0.99, stone_uv.x + d))
            v0 = max(0.01, min(0.99, stone_uv.y - d))
            v1 = max(0.01, min(0.99, stone_uv.y + d))
            corner_uvs = [
                Vector((u0, v0)),
                Vector((u1, v0)),
                Vector((u1, v1)),
                Vector((u0, v1)),
            ]
            for k, loop in enumerate(f.loops):
                loop[uv_layer].uv = corner_uvs[k % 4]

    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    print(f"SKIRT_ADDED {code}: ({sx:.2f}x{sy:.2f}m) from z=+0.18 down to z=-{skirt_depth:.2f}m stone_uv=({stone_uv.x:.3f},{stone_uv.y:.3f})")


def verify_glb(path):
    with open(path, "rb") as f:
        magic, version, _ = struct.unpack("<III", f.read(12))
        assert magic == 0x46546C67 and version == 2, f"Bad glTF header: {path}"
        chunk_len, chunk_type = struct.unpack("<II", f.read(8))
        assert chunk_type == 0x4E4F534A
        j = json.loads(f.read(chunk_len).decode("utf-8"))
    ext_req = j.get("extensionsRequired", [])
    mats = len(j.get("materials", []))
    imgs = len(j.get("images", []))
    assert ext_req == [], f"{path} has extensionsRequired={ext_req}"
    assert mats == 1, f"{path} materials={mats}, expected 1"
    assert imgs == 3, f"{path} images={imgs}, expected 3"
    return j.get("extensionsUsed", []), mats, imgs


def normalize_and_export(src_id, out_glb, target_dims):
    src_path = os.path.join(RAW_DIR, f"{src_id}_decoded.glb")
    assert os.path.exists(src_path), f"Missing {src_path}"

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src_path)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    assert meshes, f"No meshes imported from {src_path}"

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
    obj.name = src_id

    # Mandatory canonical +90 deg Z rotation: Tripo Front (+X_bl) -> +Y_bl -> glTF -Z
    obj.data.transform(Matrix.Rotation(math.pi * 0.5, 4, "Z"))
    obj.data.update()

    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    sx, sy, sz = max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)
    cx, cy = 0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys))
    obj.data.transform(Matrix.Translation((-cx, -cy, -min(zs))))

    tx, ty, tz = target_dims
    obj.data.transform(Matrix.Diagonal((tx / sx, ty / sy, tz / sz, 1.0)))

    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    cx, cy = 0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys))
    obj.data.transform(Matrix.Translation((-cx, -cy, -min(zs))))
    obj.data.update()

    strip_underside_cap(obj, src_id)
    add_vertical_foundation_skirt(obj, src_id, skirt_depth=6.50, inset=0.15)
    apply_clean_normals(obj, src_id)

    assert len(obj.data.materials) == 1, f"{src_id}: expected 1 material, got {len(obj.data.materials)}"

    dst_path = os.path.join(ASSETS_DIR, out_glb)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=dst_path,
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

    sz_b = os.path.getsize(dst_path)
    sz_mb = sz_b / (1024 * 1024)
    assert sz_mb < 15.0, f"{out_glb} too large: {sz_mb:.2f} MB"
    ext_used, mats, imgs = verify_glb(dst_path)
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    print(
        f"EXPORTED {out_glb}: {sz_b} B ({sz_mb:.2f} MB), tris={tris}, "
        f"mats={mats}, imgs={imgs}, ext_req=[], ext_used={ext_used}, "
        f"bbox=({max(xs)-min(xs):.2f}, {max(ys)-min(ys):.2f}, {max(zs)-min(zs):.2f}), "
        f"z=[{min(zs):.2f}, {max(zs):.2f}]"
    )


def main():
    for src_id, out_glb, dims in SPECS:
        normalize_and_export(src_id, out_glb, dims)
    print("ALL 10 BATCH 1 BUILDINGS NORMALIZED & EXPORTED")


if __name__ == "__main__":
    main()
