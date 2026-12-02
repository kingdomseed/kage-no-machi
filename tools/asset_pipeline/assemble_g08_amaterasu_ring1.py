"""Assemble, normalize, ground-skirt, verify, and studio-render G08 Ring 1
Temple to Amaterasu base assets (A-01 Curved-Top Torii & A-04 SW Base Stone Stair).

Run with:
    /opt/homebrew/bin/blender -b --python tools/asset_pipeline/assemble_g08_amaterasu_ring1.py
"""

from collections import defaultdict
import json
import math
import os
import shutil
import struct
import subprocess
import bpy
import bmesh
from mathutils import Matrix, Vector

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
COMP = os.path.join(ROOT, "tools/asset_pipeline/work/g08_components")
ASSETS = os.path.join(ROOT, "assets/models")
OUT_DIR = "/tmp/tsuma_g08_studio_renders"
BRAIN_DIR = "/Users/jasonholt/.gemini/antigravity/brain/2d25a10e-61a2-454b-a14f-5691722ee387"
os.makedirs(OUT_DIR, exist_ok=True)
os.makedirs(BRAIN_DIR, exist_ok=True)


def inspect_glb_header(path):
    with open(path, "rb") as f:
        magic, version, _length = struct.unpack("<III", f.read(12))
        assert magic == 0x46546C67 and version == 2, f"Not GLB v2: {path}"
        chunk_len, chunk_type = struct.unpack("<II", f.read(8))
        assert chunk_type == 0x4E4F534A, f"Missing JSON chunk in {path}"
        j = json.loads(f.read(chunk_len).decode("utf-8"))
    return j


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
    ext_req = j.get("extensionsRequired", [])
    if "EXT_meshopt_compression" not in ext_req:
        return src_glb
    decoded = src_glb.replace(".glb", "_decoded.glb")
    if os.path.exists(decoded) and os.path.getmtime(decoded) >= os.path.getmtime(src_glb):
        return decoded
    gt = shutil.which("gltf-transform") or "/opt/homebrew/bin/gltf-transform"
    if os.path.exists(gt):
        subprocess.run([gt, "copy", src_glb, decoded], check=True)
        return decoded
    # Blender 5.3 can also import meshopt directly if gltf-transform is absent.
    return src_glb


def strip_loose_islands_preserve_uv(obj, code, min_vert_fraction=0.05):
    """Strip ONLY spatially disconnected tiny loose islands (<5% verts) via
    bmesh connected components without running remove_doubles across PBR UV seams.

    Because glTF splits vertices along UV/normal seams, we build a read-only
    spatial union-find over coincident positions (1e-4 tolerance) plus bmesh
    edges so UV-seam-split triangles on the main shell stay grouped together,
    while true spatially detached floaters are cleanly removed.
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
        # Clean up any orphaned edges/verts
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
        f"ISLANDS_CLEAN {code}: spatial_comps={sizes[:10]}, "
        f"removed_islands={removed_islands}, removed_verts={len(remove_verts)}, "
        f"remaining_verts={len(mesh.vertices)}"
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
    print(
        f"NORMALS_OK {code}: verts={len(obj.data.vertices)}, "
        f"polys={len(obj.data.polygons)}, bad_normals=0"
    )


def _get_base_color_image(obj):
    for slot in obj.material_slots:
        mat = slot.material
        if not mat or not mat.use_nodes:
            continue
        bsdf = next(
            (n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"),
            None,
        )
        if not bsdf:
            continue
        bc = bsdf.inputs["Base Color"]
        if bc.is_linked and bc.links[0].from_node.type == "TEX_IMAGE":
            im = bc.links[0].from_node.image
            if im:
                return im
    return None


def sample_stone_uv(obj, z_lo, z_hi, min_abs_x=0.0, lum_lo=0.14, lum_hi=0.68):
    """Sample median-luminance stone UV coordinate from vertical masonry faces."""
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
        if not (z_lo <= c.z <= z_hi and abs(c.x) >= min_abs_x and abs(p.normal.z) < 0.45):
            continue
        lis = p.loop_indices
        if not lis:
            continue
        u = sum(uv_layer.data[li].uv.x for li in lis) / len(lis)
        v = sum(uv_layer.data[li].uv.y for li in lis) / len(lis)
        u_mod = u % 1.0
        v_mod = v % 1.0
        ix = max(0, min(w - 1, int(u_mod * w)))
        iy = max(0, min(h - 1, int(v_mod * h)))
        idx = (iy * w + ix) * 4
        r, g, b = px[idx], px[idx + 1], px[idx + 2]
        lum = 0.299 * r + 0.587 * g + 0.114 * b
        cands.append((lum, Vector((u_mod, v_mod))))

    pool = [(lum, uv) for lum, uv in cands if lum_lo <= lum <= lum_hi]
    if not pool:
        pool = cands
    if not pool:
        return Vector((0.5, 0.5))

    lums = sorted(lum for lum, _ in pool)
    med = lums[len(lums) // 2]
    chosen = min(pool, key=lambda item: abs(item[0] - med))[1]
    return Vector((
        max(0.01, min(0.99, chosen.x)),
        max(0.01, min(0.99, chosen.y)),
    ))


def add_torii_pier_skirts(obj, code, skirt_depth=1.40, min_abs_x=0.35):
    """Add vertical-only granite pier skirts beneath left and right piers
    (central archway strictly open, no top/bottom caps)."""
    mesh = obj.data
    stone_uv = sample_stone_uv(obj, z_lo=0.12, z_hi=0.95, min_abs_x=0.50, lum_lo=0.10, lum_hi=0.65)

    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    uv_layer = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")

    added = 0
    for side in ("L", "R"):
        side_verts = [
            v for v in bm.verts
            if (v.co.x < -min_abs_x if side == "L" else v.co.x > min_abs_x)
            and 0.08 <= v.co.z <= 0.55
        ]
        if len(side_verts) < 3:
            side_verts = [
                v for v in bm.verts
                if (v.co.x < -min_abs_x if side == "L" else v.co.x > min_abs_x)
                and 0.04 <= v.co.z <= 0.90
            ]
        if not side_verts:
            continue
        xs_all = [v.co.x for v in side_verts]
        x_lo, x_hi = min(xs_all), max(xs_all)
        bin_w = 1.2
        num_bins = max(1, int(math.ceil((x_hi - x_lo) / bin_w)))
        step_x = (x_hi - x_lo) / num_bins
        for b in range(num_bins):
            bx0 = x_lo + b * step_x
            bx1 = bx0 + step_x + 1e-4
            bverts = [v for v in side_verts if bx0 <= v.co.x <= bx1]
            if len(bverts) < 2:
                continue
            xs = [v.co.x for v in bverts]
            ys = [v.co.y for v in bverts]
            inset_x = min(0.10, 0.12 * (max(xs) - min(xs)))
            inset_y = min(0.14, 0.15 * (max(ys) - min(ys)))
            x0, x1 = min(xs) + inset_x, max(xs) - inset_x
            y0, y1 = min(ys) + inset_y, max(ys) - inset_y
            if x1 <= x0 + 0.04 or y1 <= y0 + 0.04:
                continue
            z0, z1 = -skirt_depth, 0.02
            cx, cy, cz = 0.5 * (x0 + x1), 0.5 * (y0 + y1), 0.5 * (z0 + z1)
            sx, sy, sz = x1 - x0, y1 - y0, z1 - z0
            mat = Matrix.Translation((cx, cy, cz)) @ Matrix.Diagonal((sx, sy, sz, 1.0))
            res = bmesh.ops.create_cube(bm, size=1.0, matrix=mat)
            cube_verts = set(res["verts"])
            cube_faces = [f for f in bm.faces if all(v in cube_verts for v in f.verts)]
            bmesh.ops.recalc_face_normals(bm, faces=cube_faces)
            cap_faces = [f for f in cube_faces if abs(f.normal.z) > 0.8]
            side_faces = [f for f in cube_faces if abs(f.normal.z) <= 0.8]
            for f in cap_faces:
                bm.faces.remove(f)
            d = 0.004
            corner_uvs = [
                Vector((stone_uv.x - d, stone_uv.y - d)),
                Vector((stone_uv.x + d, stone_uv.y - d)),
                Vector((stone_uv.x + d, stone_uv.y + d)),
                Vector((stone_uv.x - d, stone_uv.y + d)),
            ]
            for f in side_faces:
                f.material_index = 0
                for k, loop in enumerate(f.loops):
                    loop[uv_layer].uv = corner_uvs[k % 4]
            added += 1

    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    print(
        f"SKIRTS_ADDED {code}: {added} vertical-only granite pier skirts "
        f"z=[-{skirt_depth:.2f}, +0.02], min_abs_x={min_abs_x:.2f}, "
        f"stone_uv=({stone_uv.x:.3f}, {stone_uv.y:.3f})"
    )


def add_stair_perimeter_skirt(obj, code, skirt_depth=2.20, tuck=0.06):
    """Add vertical-only coursed-stone perimeter skirt tucked 0.06 m inside
    base footprint (z=-2.20..+0.02, no top/bottom caps, median stone UV from
    0.3 <= c.z <= 2.2)."""
    mesh = obj.data
    stone_uv = sample_stone_uv(obj, z_lo=0.30, z_hi=2.20, min_abs_x=0.0, lum_lo=0.18, lum_hi=0.68)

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
    cap_faces = [f for f in cube_faces if abs(f.normal.z) > 0.8]
    side_faces = [f for f in cube_faces if abs(f.normal.z) <= 0.8]
    for f in cap_faces:
        bm.faces.remove(f)

    d = 0.004
    corner_uvs = [
        Vector((stone_uv.x - d, stone_uv.y - d)),
        Vector((stone_uv.x + d, stone_uv.y - d)),
        Vector((stone_uv.x + d, stone_uv.y + d)),
        Vector((stone_uv.x - d, stone_uv.y + d)),
    ]
    for f in side_faces:
        f.material_index = 0
        for k, loop in enumerate(f.loops):
            loop[uv_layer].uv = corner_uvs[k % 4]

    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    print(
        f"SKIRTS_ADDED {code}: vertical-only perimeter skirt "
        f"x=[{x0:.3f},{x1:.3f}] y=[{y0:.3f},{y1:.3f}] z=[-{skirt_depth:.2f},+0.02], "
        f"tuck={tuck:.2f}, stone_uv=({stone_uv.x:.3f}, {stone_uv.y:.3f})"
    )


def load_and_normalize_asset(src_glb, code, target_dims, y_long, skirt_kind):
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

    # 1. Strip ONLY tiny disconnected loose islands (<5% verts) without merging UV seams
    strip_loose_islands_preserve_uv(obj, code, min_vert_fraction=0.05)

    # 2. Align major axis so front faces -Y in Blender (= +Z in glTF -> -Z in
    #    left-handed flutter_scene), which rotates to SW downhill under positive
    #    yaw (0.68 for A-01, 1.005 for A-04). Raw Tripo front is on +X, so a
    #    -90 deg Z rotation ((x, y) -> (+y, -x)) maps +X -> -Y cleanly.
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    sx, sy = max(xs) - min(xs), max(ys) - min(ys)
    if (not y_long and sy > sx * 1.15) or (y_long and sx > sy * 1.15):
        obj.data.transform(Matrix.Rotation(-math.pi * 0.5, 4, "Z"))
        obj.data.update()
        print(f"ROTATED_Z_NEG90 {code}: raw ({sx:.3f}, {sy:.3f}) -> aligned (y_long={y_long})")
    else:
        print(f"KEPT_AXIS {code}: raw ({sx:.3f}, {sy:.3f}) (y_long={y_long})")

    # 3. Center XY, place bottom strictly at Z=0, scale to target_dims above grade
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    sx, sy, sz = max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)
    cx, cy = 0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys))
    obj.data.transform(Matrix.Translation((-cx, -cy, -min(zs))))

    tx, ty, tz = target_dims
    obj.data.transform(Matrix.Diagonal((tx / sx, ty / sy, tz / sz, 1.0)))
    obj.data.update()

    # Re-center XY & clamp bottom strictly to Z = 0.0
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    cx, cy = 0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys))
    obj.data.transform(Matrix.Translation((-cx, -cy, -min(zs))))
    obj.data.update()

    # Orientation sanity assertions (-Y Blender = +Z glTF = -Z flutter_scene = SW downhill front)
    if skirt_kind == "stair_perimeter":
        zy_neg = [v.co.z for v in obj.data.vertices if v.co.y < 0.0]
        zy_pos = [v.co.z for v in obj.data.vertices if v.co.y >= 0.0]
        avg_neg = sum(zy_neg) / max(1, len(zy_neg))
        avg_pos = sum(zy_pos) / max(1, len(zy_pos))
        print(f"FACING_CHECK {code}: avg_z(-Y front)={avg_neg:.3f} vs avg_z(+Y back)={avg_pos:.3f}")
        assert avg_neg < avg_pos, (
            f"{code} facing inverted! Expected -Y (glTF +Z / flutter_scene -Z) lower front entrance, "
            f"got avg_z(-Y)={avg_neg:.3f} >= avg_z(+Y)={avg_pos:.3f}"
        )
    elif skirt_kind == "torii_piers":
        plaque_vs = [
            v.co for v in obj.data.vertices
            if abs(v.co.x) < 0.65 and 3.4 <= v.co.z <= 5.2
        ]
        front_y = [v for v in plaque_vs if v.y < -0.20]
        back_y = [v for v in plaque_vs if v.y > 0.20]
        print(
            f"FACING_CHECK {code}: central plaque verts y<-0.20 (front): {len(front_y)}, "
            f"y>0.20 (back): {len(back_y)}"
        )
        assert len(front_y) > len(back_y), (
            f"{code} plaque facing inverted! Expected more plaque verts at y<-0.20 (-Y front)"
        )

    # 4. Add vertical-only ground skirts
    if skirt_kind == "torii_piers":
        add_torii_pier_skirts(obj, code, skirt_depth=1.40, min_abs_x=0.35)
    elif skirt_kind == "stair_perimeter":
        add_stair_perimeter_skirt(obj, code, skirt_depth=2.20, tuck=0.06)

    # 5. Clean normals (22 deg shade_smooth_by_angle + Face-Area WEIGHTED_NORMAL)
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
        f"bbox=({bbox[0]:.2f}, {bbox[1]:.2f}, {bbox[2]:.2f}), "
        f"z_range=[{z_range[0]:.2f}, {z_range[1]:.2f}] (grade=0.00)"
    )
    return obj, bbox, z_range, tris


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

    # Key illuminates -Y front face cleanly; cool fill covers +Y back face
    add_light("KeySun", "SUN", (dist * 0.9, -dist * 1.1, dist * 1.4), 2.8, (1.0, 0.96, 0.90))
    add_light("FillBack", "AREA", (-dist * 0.9, dist * 1.2, dist * 0.9), 420.0 * (dist / 10.0) ** 2, (0.86, 0.92, 1.0), size=dist * 0.9)
    add_light("RimSide", "AREA", (-dist * 1.1, -dist * 0.7, dist * 0.9), 260.0 * (dist / 10.0) ** 2, (1.0, 0.95, 0.88), size=dist * 0.8)

    cam_d = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    scene.camera = cam
    return scene, cam


def render_pbr_studio_sheet(obj, short_code, title, bbox, z_range):
    nx, ny, _nz = bbox
    above_h = z_range[1]
    horiz = max(nx, ny)
    dist = max(horiz * 1.18, above_h * 1.48)
    tgt_z = above_h * 0.46
    tgt = Vector((0.0, 0.0, tgt_z))
    scene, cam = setup_studio_scene(dist, tgt_z)

    # Matte packed-earth ground plane at Z = 0 so below-grade skirts sit cleanly buried
    bpy.ops.mesh.primitive_plane_add(size=max(horiz * 6.0, 50.0), location=(0.0, 0.0, 0.0))
    ground = bpy.context.active_object
    gmat = bpy.data.materials.new("KaidoEarth")
    gmat.use_nodes = True
    gbsdf = gmat.node_tree.nodes["Principled BSDF"]
    gbsdf.inputs["Base Color"].default_value = (0.44, 0.40, 0.33, 1.0)
    gbsdf.inputs["Roughness"].default_value = 0.90
    ground.data.materials.append(gmat)

    views = [
        ("front",    "Front (-Y / glTF +Z / Engine -Z)", (0.0, -dist * 1.55, tgt_z + dist * 0.08), 42),
        ("back",     "Back (+Y / glTF -Z / Engine +Z)",  (0.0,  dist * 1.55, tgt_z + dist * 0.08), 42),
        ("front3q",  "Front 3/4 (-Y)",                   (-dist * 0.98, -dist * 1.25, tgt_z + dist * 0.42), 42),
        ("game_iso", "Game Iso (Z=0 Ground)",            (-dist * 1.18, -dist * 1.18, tgt_z + dist * 1.02), 42),
    ]

    panel_paths = []
    for tag, label, loc, lens in views:
        point_obj(cam, loc, tgt)
        cam.data.type = "PERSP"
        cam.data.lens = lens
        p = os.path.join(OUT_DIR, f"{short_code}_{tag}.png")
        scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        panel_paths.append((p, label))

    out_tmp = os.path.join(OUT_DIR, f"{short_code}_pbr_sheet.png")
    out_brain = os.path.join(BRAIN_DIR, f"{short_code}_pbr_sheet.png")

    stitch_py = f"""
from PIL import Image, ImageDraw
panels = {panel_paths!r}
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
canvas.save({out_tmp!r})
canvas.save({out_brain!r})
print("STITCHED", {out_tmp!r}, "and", {out_brain!r})
"""
    subprocess.run(["python3", "-c", stitch_py], check=True)


SPECS = [
    (
        "a01",
        "a01_curved_torii",
        "a01_curved_torii_pbr.glb",
        "tsuma_032_torii_amaterasu.glb",
        (6.40, 1.30, 6.20),
        False,
        "torii_piers",
        "A-01 Curved-Top Amaterasu Torii - PBR Studio Sheet (6.40 x 1.30 x 6.20 m + 1.40 m pier skirts)",
    ),
    (
        "a04",
        "a04_base_stone_stair",
        "a04_base_stone_stair_pbr.glb",
        "tsuma_a04_base_stone_stair.glb",
        (3.40, 6.40, 4.60),
        True,
        "stair_perimeter",
        "A-04 SW Base Stone Retaining Staircase - PBR Studio Sheet (3.40 x 6.40 x 4.60 m + 2.20 m stone skirt)",
    ),
]


def main():
    summary = {}
    for short_code, code, src_name, out_glb, dims, y_long, skirt_kind, title in SPECS:
        src = os.path.join(COMP, src_name)
        assert os.path.exists(src), f"Missing Stage 2B PBR source: {src}"
        obj, bbox, z_range, tris = load_and_normalize_asset(
            src, code, dims, y_long=y_long, skirt_kind=skirt_kind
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
            f"EXPORTED {out_glb}: {sz} B ({sz_mb:.2f} MB), tris={tris}, "
            f"glb_mats={glb_mats}, ext_req=[], ext_used={ext_used}"
        )
        render_pbr_studio_sheet(obj, short_code, title, bbox, z_range)
        summary[short_code] = {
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
            "studio_sheet_tmp": os.path.join(OUT_DIR, f"{short_code}_pbr_sheet.png"),
            "studio_sheet_brain": os.path.join(BRAIN_DIR, f"{short_code}_pbr_sheet.png"),
        }

    with open(os.path.join(OUT_DIR, "ring1_assembly_metrics.json"), "w", encoding="utf-8") as f:
        json.dump(summary, f, indent=2)
    print("ALL G08 RING 1 NORMALIZATION & STUDIO RENDERS COMPLETE")


if __name__ == "__main__":
    main()
