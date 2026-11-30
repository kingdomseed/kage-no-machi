import bpy
import bmesh
import json
import math
import os
import struct
from mathutils import Matrix, Vector

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
COMP = os.path.join(ROOT, "tools/asset_pipeline/work/g07_components")
ASSETS = os.path.join(ROOT, "assets/models")
OUT_DIR = "/tmp/tsuma_g07_studio_renders"
os.makedirs(OUT_DIR, exist_ok=True)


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


def sample_stone_uv_rect(obj, z_lo, z_hi):
    """Find a clean rectangular UV patch inside vertical stone masonry faces so
    stacked foundation skirts inherit painted granite block texture without
    dark timber, plaster, or blue roof bleed."""
    mesh = obj.data
    uv_layer = mesh.uv_layers.active
    if not uv_layer:
        return (0.45, 0.45, 0.55, 0.55)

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
        return (0.45, 0.45, 0.55, 0.55)

    w, h = im.size
    px = [0.0] * len(im.pixels)
    im.pixels.foreach_get(px)

    def sample_rgb(u, v):
        ix = max(0, min(w - 1, int((u % 1.0) * w)))
        iy = max(0, min(h - 1, int((v % 1.0) * h)))
        idx = (iy * w + ix) * 4
        r, g, b = px[idx], px[idx + 1], px[idx + 2]
        lum = 0.299 * r + 0.587 * g + 0.114 * b
        return r, g, b, lum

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
        r, g, b, lum = sample_rgb(u, v)
        if (r - b) >= 0.012 and 0.34 <= lum <= 0.72:
            cands.append((lum, u, v))

    if not cands:
        for p in mesh.polygons:
            c = p.center
            if not (z_lo <= c.z <= z_hi and abs(p.normal.z) < 0.45):
                continue
            lis = p.loop_indices
            if not lis:
                continue
            u = sum(uv_layer.data[li].uv.x for li in lis) / len(lis)
            v = sum(uv_layer.data[li].uv.y for li in lis) / len(lis)
            r, g, b, lum = sample_rgb(u, v)
            if (r - b) >= 0.0 and 0.30 <= lum <= 0.72:
                cands.append((lum, u, v))

    assert cands, f"No clean granite stone polygon candidates found in z=[{z_lo},{z_hi}]"
    cands.sort(key=lambda item: item[0])
    lo_i = len(cands) // 6
    hi_i = max(lo_i + 1, (5 * len(cands)) // 6)
    step_seed = max(1, (hi_i - lo_i) // 36)
    seeds = cands[lo_i:hi_i:step_seed]

    def eval_rect(u0, v0, u1, v1):
        ix0 = max(0, min(w - 1, int(u0 * w)))
        ix1 = max(0, min(w - 1, int(u1 * w)))
        iy0 = max(0, min(h - 1, int(v0 * h)))
        iy1 = max(0, min(h - 1, int(v1 * h)))
        if ix1 <= ix0 or iy1 <= iy0:
            return False, 1.0, 0.0, -1.0
        min_l, max_l, min_rb = 1.0, 0.0, 1.0
        for iy in range(iy0, iy1 + 1, 2):
            row_off = iy * w * 4
            for ix in range(ix0, ix1 + 1, 2):
                idx = row_off + ix * 4
                r, g, b = px[idx], px[idx + 1], px[idx + 2]
                lum = 0.299 * r + 0.587 * g + 0.114 * b
                rb = r - b
                if lum < min_l:
                    min_l = lum
                if lum > max_l:
                    max_l = lum
                if rb < min_rb:
                    min_rb = rb
                if not (0.34 <= lum <= 0.72 and rb >= 0.012):
                    return False, min_l, max_l, min_rb
        return True, min_l, max_l, min_rb

    best = None  # (score, rect, stats)
    for du, dv in [
        (0.055, 0.026),
        (0.040, 0.020),
        (0.028, 0.015),
        (0.018, 0.010),
        (0.010, 0.008),
        (0.004, 0.004),
    ]:
        for _, uc, vc in seeds:
            u0 = uc % 1.0 - du
            u1 = uc % 1.0 + du
            v0 = vc % 1.0 - dv
            v1 = vc % 1.0 + dv
            if u0 < 0.01 or u1 > 0.99 or v0 < 0.01 or v1 > 0.99:
                continue
            ok, min_l, max_l, min_rb = eval_rect(u0, v0, u1, v1)
            if ok:
                contrast = min(0.16, max_l - min_l)
                score = (du * dv) * 100.0 + contrast * 2.0
                if best is None or score > best[0]:
                    best = (score, (u0, v0, u1, v1), (min_l, max_l, min_rb))
        if best is not None:
            rect = best[1]
            min_l, max_l, min_rb = best[2]
            assert min_l >= 0.30, f"Selected rect has min_lum={min_l:.3f} < 0.30!"
            print(
                f"STONE_RECT: rect=({rect[0]:.3f},{rect[1]:.3f})..({rect[2]:.3f},{rect[3]:.3f}), "
                f"min_lum={min_l:.3f}, max_lum={max_l:.3f}, min_rb={min_rb:.3f}"
            )
            return rect

    med_u, med_v = cands[len(cands) // 2][1] % 1.0, cands[len(cands) // 2][2] % 1.0
    d = 0.004
    rect = (max(0.01, med_u - d), max(0.01, med_v - d), min(0.99, med_u + d), min(0.99, med_v + d))
    _, min_l, max_l, min_rb = eval_rect(*rect)
    assert min_l >= 0.30, f"Fallback stone rect has min_lum={min_l:.3f} < 0.30!"
    print(
        f"STONE_RECT_FALLBACK: rect=({rect[0]:.3f},{rect[1]:.3f})..({rect[2]:.3f},{rect[3]:.3f}), "
        f"min_lum={min_l:.3f}, max_lum={max_l:.3f}, min_rb={min_rb:.3f}"
    )
    return rect


def clean_orphans(bm):
    bm.edges.ensure_lookup_table()
    for e in [e for e in bm.edges if not e.link_faces]:
        bm.edges.remove(e)
    bm.verts.ensure_lookup_table()
    for v in [v for v in bm.verts if not v.link_faces]:
        bm.verts.remove(v)


def flush_bisect_bay_ends(obj, code, tz):
    """Trim X edges flush along vertical masonry shaft bounds so adjacent bays
    tile end-to-end with zero overhanging eave lips or rounded Tripo seams."""
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.verts.ensure_lookup_table()

    body_verts = [v for v in bm.verts if 0.12 * tz <= v.co.z <= 0.62 * tz]
    assert len(body_verts) >= 8, f"{code}: insufficient wall-body verts for bisect"
    x_body_lo = min(v.co.x for v in body_verts)
    x_body_hi = max(v.co.x for v in body_verts)
    x_cut_lo = x_body_lo + 0.03
    x_cut_hi = x_body_hi - 0.03
    assert x_cut_hi > x_cut_lo + 1.0, f"{code}: degenerate body span [{x_cut_lo}, {x_cut_hi}]"

    # Left cut: clear x < x_cut_lo -> plane normal (-1, 0, 0)
    bmesh.ops.bisect_plane(
        bm,
        geom=list(bm.verts) + list(bm.edges) + list(bm.faces),
        dist=1e-5,
        plane_co=(x_cut_lo, 0.0, 0.0),
        plane_no=(-1.0, 0.0, 0.0),
        use_snap_center=False,
        clear_outer=True,
        clear_inner=False,
    )
    # Right cut: clear x > x_cut_hi -> plane normal (+1, 0, 0)
    bmesh.ops.bisect_plane(
        bm,
        geom=list(bm.verts) + list(bm.edges) + list(bm.faces),
        dist=1e-5,
        plane_co=(x_cut_hi, 0.0, 0.0),
        plane_no=(1.0, 0.0, 0.0),
        use_snap_center=False,
        clear_outer=True,
        clear_inner=False,
    )
    clean_orphans(bm)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    print(f"FLUSH_BISECT {code}: body=[{x_body_lo:.3f},{x_body_hi:.3f}] -> cut=[{x_cut_lo:.3f},{x_cut_hi:.3f}]")


def add_wall_foundation_skirt(obj, code, is_bay, skirt_depth, stone_z_lo, stone_z_hi):
    """Add stacked, textured vertical-only masonry foundation skirt down to
    -skirt_depth (ZERO horizontal caps, ZERO bay +-X end caps)."""
    mesh = obj.data
    u0, v0, u1, v1 = sample_stone_uv_rect(obj, stone_z_lo, stone_z_hi)

    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    uv_layer = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")

    base_verts = [v for v in bm.verts if 0.06 <= v.co.z <= 0.45]
    if len(base_verts) < 6:
        base_verts = [v for v in bm.verts if 0.02 <= v.co.z <= 0.85]
    assert base_verts, f"{code}: no base masonry vertices found"

    ys = [v.co.y for v in base_verts]
    xs = [v.co.x for v in base_verts]

    if is_bay:
        x0, x1 = -4.000, 4.000
        y0, y1 = min(ys) + 0.05, max(ys) - 0.05
    else:
        x0, x1 = min(xs) + 0.06, max(xs) - 0.06
        y0, y1 = min(ys) + 0.06, max(ys) - 0.06

    assert x1 > x0 + 0.2 and y1 > y0 + 0.2, f"{code}: invalid skirt footprint ({x0:.2f}..{x1:.2f}, {y0:.2f}..{y1:.2f})"

    z_lo, z_hi = -skirt_depth, 0.02
    n_tiers = max(1, int(round((z_hi - z_lo) / 0.80)))
    n_panels = 4 if is_bay else 1
    kept_sides = 0

    def add_quad(p0, p1, p2, p3, flip_u=False):
        nonlocal kept_sides
        verts = [bm.verts.new(p0), bm.verts.new(p1), bm.verts.new(p2), bm.verts.new(p3)]
        f = bm.faces.new(verts)
        f.material_index = 0
        ua, ub = (u1, u0) if flip_u else (u0, u1)
        uvs = [Vector((ua, v0)), Vector((ub, v0)), Vector((ub, v1)), Vector((ua, v1))]
        for loop, uv in zip(f.loops, uvs):
            loop[uv_layer].uv = uv
        kept_sides += 1

    for ti in range(n_tiers):
        za = z_lo + (z_hi - z_lo) * (ti / n_tiers)
        zb = z_lo + (z_hi - z_lo) * ((ti + 1) / n_tiers)
        for pi in range(n_panels):
            xa = x0 + (x1 - x0) * (pi / n_panels)
            xb = x0 + (x1 - x0) * ((pi + 1) / n_panels)
            flip = ((ti + pi) % 2) == 1
            # Front (-Y facing outward)
            add_quad((xa, y0, za), (xb, y0, za), (xb, y0, zb), (xa, y0, zb), flip_u=flip)
            # Back (+Y facing outward)
            add_quad((xb, y1, za), (xa, y1, za), (xa, y1, zb), (xb, y1, zb), flip_u=flip)
        if not is_bay:
            # Piers also need closed vertical -X and +X side faces
            add_quad((x0, y1, za), (x0, y0, za), (x0, y0, zb), (x0, y1, zb), flip_u=(ti % 2 == 1))
            add_quad((x1, y0, za), (x1, y1, za), (x1, y1, zb), (x1, y0, zb), flip_u=(ti % 2 == 1))

    clean_orphans(bm)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    print(
        f"SKIRT_OK {code}: quads={kept_sides}, x=[{x0:.3f},{x1:.3f}], "
        f"y=[{y0:.3f},{y1:.3f}], z=[{z_lo:.2f},{z_hi:.2f}], "
        f"uv_rect=({u0:.3f},{v0:.3f})..({u1:.3f},{v1:.3f})"
    )


def strip_buried_horizontal_faces(obj, code, z_thresh=-0.02, nz_thresh=0.70):
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.faces.ensure_lookup_table()
    to_remove = [
        f for f in bm.faces
        if f.calc_center_median().z < z_thresh and abs(f.normal.z) > nz_thresh
    ]
    for f in to_remove:
        bm.faces.remove(f)
    clean_orphans(bm)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    if to_remove:
        print(f"STRIPPED_BURIED_HORIZ {code}: removed {len(to_remove)} faces")


def load_and_normalize_wall(src_glb, code, target_dims, is_bay, skirt_depth, stone_z_range):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src_glb)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    assert meshes, f"No meshes in {src_glb}"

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

    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    sx, sy = max(xs) - min(xs), max(ys) - min(ys)
    if sy > sx * 1.15:
        obj.data.transform(Matrix.Rotation(math.pi * 0.5, 4, "Z"))
        obj.data.update()

    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    sx, sy, sz = max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)
    cx, cy = 0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys))
    obj.data.transform(Matrix.Translation((-cx, -cy, -min(zs))))

    tx, ty, tz = target_dims
    if is_bay:
        uni_s = tz / max(sz, 1e-5)
        obj.data.transform(Matrix.Diagonal((uni_s, uni_s, uni_s, 1.0)))
        obj.data.update()
        flush_bisect_bay_ends(obj, code, tz)
        xs = [v.co.x for v in obj.data.vertices]
        ys = [v.co.y for v in obj.data.vertices]
        zs = [v.co.z for v in obj.data.vertices]
        sx, sy, sz = max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)
        cx, cy = 0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys))
        obj.data.transform(Matrix.Translation((-cx, -cy, -min(zs))))

    obj.data.transform(Matrix.Diagonal((tx / sx, ty / sy, tz / sz, 1.0)))
    obj.data.update()

    # Final exact XY centering and grade bottom Z=0.00 before skirt insertion
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    cx, cy = 0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys))
    obj.data.transform(Matrix.Translation((-cx, -cy, -min(zs))))
    obj.data.update()

    if is_bay:
        xs_chk = [v.co.x for v in obj.data.vertices]
        assert abs(min(xs_chk) + 4.0) < 0.005 and abs(max(xs_chk) - 4.0) < 0.005, (
            f"{code} X span not flush [-4,+4]: [{min(xs_chk):.4f}, {max(xs_chk):.4f}]"
        )

    shaft_verts = [v for v in obj.data.vertices if 0.15 * tz <= v.co.z <= 0.55 * tz]
    shaft_y = (max(v.co.y for v in shaft_verts) - min(v.co.y for v in shaft_verts)) if shaft_verts else ty
    eave_y = max(v.co.y for v in obj.data.vertices) - min(v.co.y for v in obj.data.vertices)
    print(f"THICKNESS {code}: shaft_y={shaft_y:.3f}m, eave_y={eave_y:.3f}m, height_z={tz:.3f}m")

    strip_buried_horizontal_faces(obj, code)
    add_wall_foundation_skirt(obj, code, is_bay, skirt_depth, stone_z_range[0], stone_z_range[1])
    apply_clean_normals(obj, code)

    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    mats = len(obj.data.materials)
    assert mats == 1, f"{code} expected 1 shared mat, got {mats}"
    print(
        f"EXPORT_READY {code}: tris={tris}, mats={mats}, "
        f"bbox=({max(xs)-min(xs):.2f}, {max(ys)-min(ys):.2f}, {max(zs)-min(zs):.2f}), "
        f"z_range=[{min(zs):.2f}, {max(zs):.2f}]"
    )
    return obj, (max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)), (min(zs), max(zs))


def setup_studio_scene(dist):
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
    bg.inputs[0].default_value = (0.64, 0.67, 0.72, 1.0)
    bg.inputs[1].default_value = 1.00

    def add_light(name, ltype, loc, rot_deg, energy, color=(1, 1, 1), size=8.0):
        ld = bpy.data.lights.new(name, type=ltype)
        ld.energy = energy
        ld.color = color
        if ltype == "AREA":
            ld.size = size
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        lo.rotation_euler = tuple(math.radians(a) for a in rot_deg)
        scene.collection.objects.link(lo)

    add_light("KeySun", "SUN", (dist, -dist, dist * 1.4), (44, 12, 34), 2.9, (1.0, 0.96, 0.90))
    add_light("Fill", "AREA", (-dist, dist, dist * 0.9), (58, 0, -140), 420.0 * (dist / 10.0) ** 2, (0.86, 0.92, 1.0), size=dist * 0.8)
    add_light("Rim", "AREA", (0, dist * 1.2, dist * 0.8), (62, 0, 180), 300.0 * (dist / 10.0) ** 2, (1.0, 0.95, 0.88), size=dist * 0.9)

    cam_d = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    scene.camera = cam
    return scene, cam


def point_cam(cam, loc, target, lens=42):
    cam.location = Vector(loc)
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    cam.data.type = "PERSP"
    cam.data.lens = lens


def render_turnarounds(obj, code, bbox, z_range):
    nx, ny, nz = bbox
    above_h = z_range[1]
    dist = max(nx * 0.95, above_h * 1.45)
    scene, cam = setup_studio_scene(dist)

    bpy.ops.mesh.primitive_plane_add(size=max(nx * 4.5, 45.0), location=(0.0, 0.0, 0.0))
    ground = bpy.context.active_object
    gmat = bpy.data.materials.new("KaidoEarth")
    gmat.use_nodes = True
    gbsdf = gmat.node_tree.nodes["Principled BSDF"]
    gbsdf.inputs["Base Color"].default_value = (0.46, 0.42, 0.34, 1.0)
    gbsdf.inputs["Roughness"].default_value = 0.88
    ground.data.materials.append(gmat)

    tgt = Vector((0.0, 0.0, above_h * 0.48))

    point_cam(cam, (-dist * 0.62, -dist * 1.02, tgt.z + dist * 0.32), tgt, lens=42)
    scene.render.filepath = os.path.join(OUT_DIR, f"{code}_pbr_front3q.png")
    bpy.ops.render.render(write_still=True)

    point_cam(cam, (dist * 0.62, dist * 1.02, tgt.z + dist * 0.32), tgt, lens=42)
    scene.render.filepath = os.path.join(OUT_DIR, f"{code}_pbr_rear3q.png")
    bpy.ops.render.render(write_still=True)

    ground.hide_render = True
    orig_mats = list(obj.data.materials)
    clay_mat = bpy.data.materials.new("Clay")
    clay_mat.use_nodes = True
    clay_mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.64, 0.62, 0.59, 1.0)
    clay_mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.60
    obj.data.materials.clear()
    obj.data.materials.append(clay_mat)

    point_cam(cam, (-dist * 0.62, -dist * 1.02, tgt.z + dist * 0.32), tgt, lens=42)
    scene.render.filepath = os.path.join(OUT_DIR, f"{code}_clay_front3q.png")
    bpy.ops.render.render(write_still=True)

    obj.data.materials.clear()
    for m in orig_mats:
        obj.data.materials.append(m)


def render_aoe_tiling_tests():
    """Stress-test AoE drag-wall assembly across both W1 and W2 kits:
    End Pier -> 2 flush straight bays -> 90deg corner -> stretched bay (1.15x)
    -> 135deg corner -> stepped-up bay (+0.80m / +1.00m) -> End Pier."""
    bpy.ops.wm.read_factory_settings(use_empty=True)

    def place_glb(path, loc, rot_z_deg=0.0, scale=(1.0, 1.0, 1.0)):
        before = set(bpy.context.scene.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        for o in bpy.context.scene.objects:
            if o not in before and o.parent is None:
                o.rotation_mode = "XYZ"
                o.location = Vector(loc)
                o.rotation_euler = (0.0, 0.0, math.radians(rot_z_deg))
                o.scale = Vector(scale)

    def build_drag_course(bay_glb, pier_glb, origin_xy, step_dz):
        ox, oy = origin_xy
        # Polyline: P0 -> P1 (16.4m straight east) -> P2 (9.6m north, 90deg L) -> P3 (8.6m NE 45deg, stepped +step_dz)
        pts = [
            Vector((ox + 0.0, oy + 0.0, 0.0)),
            Vector((ox + 16.4, oy + 0.0, 0.0)),
            Vector((ox + 16.4, oy + 9.6, 0.0)),
            Vector((ox + 22.4, oy + 15.6, step_dz)),
        ]
        # Place piers at all 4 vertices:
        # - P1 (90deg L corner) sits square (0deg)
        # - P2 (step pier connecting Z=0.0 to Z=step_dz) sits at max(0, step_dz) = step_dz!
        for i, p in enumerate(pts):
            yaw = 0.0
            if i == 2:
                yaw = 67.5
            elif i == 3:
                yaw = 45.0
            place_glb(pier_glb, (p.x, p.y, p.z), yaw)

        # Segment 0: P0 -> P1 (2 flush straight bays with tiny +0.20m pier tuck)
        # Clear bay-to-bay center distance = 16.00m -> each bay sits at x=+4.0 and x=+12.0
        # Slight alternating Y offset (+/- 0.004m) prevents theoretical coplanar overlap on faces
        place_glb(bay_glb, (ox + 4.10, oy + 0.004, 0.0), 0.0, (1.025, 1.0, 1.0))
        place_glb(bay_glb, (ox + 12.10, oy - 0.004, 0.0), 0.0, (1.025, 1.0, 1.0))

        # Segment 1: P1 -> P2 (90deg North, length=9.6m, stretched bay scaleX=1.15)
        mid1 = 0.5 * (pts[1] + pts[2])
        place_glb(bay_glb, (mid1.x, mid1.y, 0.0), 90.0, (1.15, 1.0, 1.0))

        # Segment 2: P2 -> P3 (135deg obtuse turn, stepped up to Z=step_dz!)
        # Bay sits at stepped-up elevation (supported cleanly by pier skirt down to 0)
        mid2 = 0.5 * (pts[2] + pts[3])
        dx, dy = pts[3].x - pts[2].x, pts[3].y - pts[2].y
        ang = math.degrees(math.atan2(dy, dx))
        seg2_len = math.hypot(dx, dy)
        sx2 = (seg2_len - 0.6) / 8.0
        place_glb(bay_glb, (mid2.x, mid2.y, step_dz), ang, (max(0.8, sx2), 1.0, 1.0))

    w1_bay = os.path.join(ASSETS, "tsuma_062_wall_estate_bay.glb")
    w1_pier = os.path.join(ASSETS, "tsuma_062_wall_estate_pier.glb")
    w2_bay = os.path.join(ASSETS, "tsuma_065_wall_sanctuary_bay.glb")
    w2_pier = os.path.join(ASSETS, "tsuma_065_wall_sanctuary_pier.glb")

    # Hero scale anchor front center-left
    place_glb(os.path.join(ASSETS, "tsuma_hero_akodo_masako.glb"), (-14.0, -7.5, 0.0), -25.0)
    # Front course: W1 Estate Tsujibei
    build_drag_course(w1_bay, w1_pier, (-11.0, -9.0), 0.80)
    # Back course: W2 Sanctuary Ishigaki
    build_drag_course(w2_bay, w2_pier, (-11.0, 11.0), 1.00)

    # Flat ground plane + subtle stepped terrace box under the stepped-up last spans
    bpy.ops.mesh.primitive_plane_add(size=140.0, location=(4.0, 6.0, 0.0))
    ground = bpy.context.active_object
    gmat = bpy.data.materials.new("KaidoEarth")
    gmat.use_nodes = True
    gbsdf = gmat.node_tree.nodes["Principled BSDF"]
    gbsdf.inputs["Base Color"].default_value = (0.45, 0.41, 0.34, 1.0)
    gbsdf.inputs["Roughness"].default_value = 0.88
    ground.data.materials.append(gmat)

    scene, cam = setup_studio_scene(48.0)

    # 1. Overview stress test 1600x900
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 900
    point_cam(cam, (-10.0, -34.0, 22.0), Vector((2.5, 5.5, 2.5)), lens=34)
    scene.render.filepath = os.path.join(OUT_DIR, "g07_aoe_tiling_test.png")
    bpy.ops.render.render(write_still=True)

    # 2. Four close-ups for g07_aoe_joints_closeup.png (720x360 each -> 1440x720 grid)
    scene.render.resolution_x = 720
    scene.render.resolution_y = 360
    closeups = [
        ("c0_w1_bay_seam",    (-2.9, -18.5, 4.8), Vector((-2.9, -9.0, 1.8))),
        ("c1_w1_corner_step", ( 7.8,  -7.5, 6.8), Vector(( 8.2,  3.2, 2.2))),
        ("c2_w2_bay_seam",    (-2.9,   0.5, 5.6), Vector((-2.9, 11.0, 2.3))),
        ("c3_w2_corner_step", ( 7.5,  12.0, 7.6), Vector(( 8.2, 23.2, 2.8))),
    ]
    for cname, loc, tgt in closeups:
        point_cam(cam, loc, tgt, lens=40)
        scene.render.filepath = os.path.join(OUT_DIR, f"{cname}.png")
        bpy.ops.render.render(write_still=True)


def verify_glb(path):
    with open(path, "rb") as f:
        magic, version, length = struct.unpack("<III", f.read(12))
        assert magic == 0x46546C67 and version == 2
        chunk_len, chunk_type = struct.unpack("<II", f.read(8))
        assert chunk_type == 0x4E4F534A
        j = json.loads(f.read(chunk_len).decode("utf-8"))
    ext_req = j.get("extensionsRequired", [])
    assert ext_req == [], f"{path} has extensionsRequired={ext_req}"
    return j.get("extensionsUsed", []), len(j.get("materials", []))


SPECS = [
    ("w1a_estate_wall_bay",        "w1a_estate_wall_bay_pbr.glb",        "tsuma_062_wall_estate_bay.glb",     (8.00, 1.85, 3.50), True,  2.40, (0.12, 0.80)),
    ("w1b_estate_wall_pier",       "w1b_estate_wall_pier_pbr.glb",       "tsuma_062_wall_estate_pier.glb",    (2.40, 2.40, 3.95), False, 2.40, (0.12, 0.80)),
    ("w2a_sanctuary_bastion_wall", "w2a_sanctuary_bastion_wall_pbr.glb", "tsuma_065_wall_sanctuary_bay.glb",  (8.00, 2.15, 4.55), True,  3.20, (0.15, 1.80)),
    ("w2b_sanctuary_bastion_pier", "w2b_sanctuary_bastion_pier_pbr.glb", "tsuma_065_wall_sanctuary_pier.glb", (3.00, 3.00, 5.10), False, 3.20, (0.15, 1.80)),
]


def main():
    for code, src_name, out_glb, dims, is_bay, skirt_depth, z_rng in SPECS:
        src = os.path.join(COMP, src_name)
        obj, bbox, z_range = load_and_normalize_wall(
            src, code, dims, is_bay=is_bay, skirt_depth=skirt_depth, stone_z_range=z_rng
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
        sz = os.path.getsize(dst)
        sz_mb = sz / (1024 * 1024)
        ext_used, glb_mats = verify_glb(dst)
        print(f"EXPORTED {out_glb}: {sz} B ({sz_mb:.2f} MB), glb_mats={glb_mats}, ext_req=[], ext_used={ext_used}")
        assert sz_mb < 15.0, f"{dst} too large: {sz_mb:.2f} MB!"
        render_turnarounds(obj, code, bbox, z_range)

    render_aoe_tiling_tests()
    print("ALL G07 NORMALIZATION & STUDIO RENDERS COMPLETE")


if __name__ == "__main__":
    main()
