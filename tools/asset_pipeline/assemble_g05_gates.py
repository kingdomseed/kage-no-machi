import bpy
import bmesh
import json
import math
import os
import struct
from mathutils import Matrix, Vector

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
COMP = os.path.join(ROOT, "tools/asset_pipeline/work/g05_components")
ASSETS = os.path.join(ROOT, "assets/models")
OUT_DIR = "/tmp/tsuma_g05_studio_renders"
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


def sample_stone_uv(obj):
    """Sample median-luminance warm/neutral stone UV coordinate from vertical pier faces."""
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
        if not (0.15 <= c.z <= 1.20 and abs(c.x) > 0.5 and abs(p.normal.z) < 0.45):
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
        cands.append((lum, r - b, Vector((u, v))))

    warm = [(lum, uv) for lum, rb, uv in cands if rb >= -0.025 and 0.24 <= lum <= 0.72]
    pool = warm if warm else [(lum, uv) for lum, _, uv in cands if 0.20 <= lum <= 0.60]
    if not pool:
        pool = [(lum, uv) for lum, _, uv in cands]
    if not pool:
        return Vector((0.5, 0.5))
    lums = sorted(lum for lum, _ in pool)
    med = lums[len(lums) // 2]
    return min(pool, key=lambda item: abs(item[0] - med))[1]


def add_pier_foundation_skirts(obj, code, skirt_depth=1.20, min_abs_x=0.35, z_min_sample=-0.02):
    """Add clean closed stone-foundation skirt pedestals strictly beneath
    binned segments of the left and right pier footprints (never blocking the
    open central archway or forming a protruding flat floor shelf)."""
    mesh = obj.data
    stone_uv = sample_stone_uv(obj)

    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    uv_layer = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")

    # Gather above-grade stone masonry footprint verts strictly beneath left and right piers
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
            inset_x = min(0.12, 0.12 * (max(xs) - min(xs)))
            inset_y = min(0.22, 0.15 * (max(ys) - min(ys)))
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
    print(f"SKIRTS_ADDED {code}: {added} vertical-only pier skirts at z=+0.02m down to z=-{skirt_depth:.2f}m (stone_uv=({stone_uv.x:.3f},{stone_uv.y:.3f}))")


def strip_buried_horizontal_faces(obj, code, z_thresh=-0.02, nz_thresh=0.70):
    """Remove buried horizontal slab polygons (median Z < z_thresh and |nz| > nz_thresh)
    along with any orphaned edges/vertices so buried plinth slabs never fight sloping terrain."""
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.faces.ensure_lookup_table()
    to_remove = [
        f for f in bm.faces
        if f.calc_center_median().z < z_thresh and abs(f.normal.z) > nz_thresh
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
    print(f"STRIPPED_BURIED_HORIZ {code}: removed {removed} faces (z<{z_thresh:.2f}, |nz|>{nz_thresh:.2f})")


def build_uv_spatial_grid(obj, grid_res=256):
    """Map UV texel cells on a coarse 256x256 grid to world (x, z) coordinates
    so texture variant recoloring can target pillars/archways vs bases cleanly."""
    mesh = obj.data
    uv_layer = mesh.uv_layers.active
    grid_x = [0.0] * (grid_res * grid_res)
    grid_z = [0.0] * (grid_res * grid_res)
    grid_w = [0.0] * (grid_res * grid_res)
    if not uv_layer:
        return grid_x, grid_z, grid_w, grid_res

    for p in mesh.polygons:
        lis = p.loop_indices
        if len(lis) < 3:
            continue
        vs = [mesh.vertices[mesh.loops[li].vertex_index].co for li in lis]
        uvs = [uv_layer.data[li].uv for li in lis]
        # Fan triangulate
        for t in range(1, len(lis) - 1):
            v0, v1, v2 = vs[0], vs[t], vs[t + 1]
            u0, u1, u2 = uvs[0], uvs[t], uvs[t + 1]
            cx = (v0.x + v1.x + v2.x) / 3.0
            cz = (v0.z + v1.z + v2.z) / 3.0
            # Sample vertices + midpoint + centroid in UV space
            samples = [
                (u0.x, u0.y), (u1.x, u1.y), (u2.x, u2.y),
                ((u0.x + u1.x + u2.x) / 3.0, (u0.y + u1.y + u2.y) / 3.0),
            ]
            # Also rasterize tiny bbox if triangle covers multiple coarse cells
            gx0 = max(0, min(grid_res - 1, int(min(u0.x, u1.x, u2.x) * grid_res)))
            gx1 = max(0, min(grid_res - 1, int(max(u0.x, u1.x, u2.x) * grid_res)))
            gy0 = max(0, min(grid_res - 1, int(min(u0.y, u1.y, u2.y) * grid_res)))
            gy1 = max(0, min(grid_res - 1, int(max(u0.y, u1.y, u2.y) * grid_res)))
            if (gx1 - gx0) * (gy1 - gy0) <= 64:
                for gy in range(gy0, gy1 + 1):
                    for gx in range(gx0, gx1 + 1):
                        idx = gy * grid_res + gx
                        grid_x[idx] += cx
                        grid_z[idx] += cz
                        grid_w[idx] += 1.0
            else:
                for ux, uy in samples:
                    gx = max(0, min(grid_res - 1, int((ux % 1.0) * grid_res)))
                    gy = max(0, min(grid_res - 1, int((uy % 1.0) * grid_res)))
                    idx = gy * grid_res + gx
                    grid_x[idx] += cx
                    grid_z[idx] += cz
                    grid_w[idx] += 1.0

    for idx in range(grid_res * grid_res):
        if grid_w[idx] > 0:
            grid_x[idx] /= grid_w[idx]
            grid_z[idx] /= grid_w[idx]
    return grid_x, grid_z, grid_w, grid_res


def recolor_gate_variant(obj, mode):
    """Apply zero-credit material/color variant to Base Color image using 3D spatial UV awareness."""
    gx_arr, gz_arr, gw_arr, gres = build_uv_spatial_grid(obj, grid_res=256)
    for slot in obj.material_slots:
        mat = slot.material
        if not mat or not mat.use_nodes:
            continue
        bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if not bsdf:
            continue
        bc = bsdf.inputs["Base Color"]
        if not bc.is_linked:
            continue
        src = bc.links[0].from_node
        if src.type != "TEX_IMAGE" or not src.image:
            continue
        im = src.image.copy()
        im.name = f"{src.image.name}_{mode}"
        src.image = im
        w, h = im.size
        n = len(im.pixels)
        px = [0.0] * n
        im.pixels.foreach_get(px)
        recolored = 0

        for py in range(h):
            gy = min(gres - 1, (py * gres) // h)
            row_off = py * w * 4
            grow_off = gy * gres
            for pxx in range(w):
                gx = min(gres - 1, (pxx * gres) // w)
                gidx = grow_off + gx
                if gw_arr[gidx] <= 0.0:
                    continue
                wx = gx_arr[gidx]
                wz = gz_arr[gidx]
                i = row_off + pxx * 4
                r, g, b = px[i], px[i + 1], px[i + 2]
                lum = 0.299 * r + 0.587 * g + 0.114 * b

                if mode == "vermilion_torii":
                    # Protect granite base (z < 0.80m) cleanly while meeting the stone collar
                    if wz < 0.80:
                        continue
                    if wz >= 4.72 and (b - r > 0.005 or lum < 0.28):
                        # Weathered charcoal-slate kasagi cap
                        px[i] = max(0.03, lum * 0.72)
                        px[i + 1] = max(0.03, lum * 0.72)
                        px[i + 2] = max(0.035, lum * 0.76)
                        recolored += 1
                    elif (r - b) > 0.006 and lum > 0.22:
                        # Rich grounded weathered Edo cinnabar-vermilion timber
                        w_wood = min(1.0, max(0.0, (r - b - 0.006) / 0.030))
                        tr = min(1.0, lum * 0.92 + 0.10)
                        tg = min(1.0, lum * 0.21 + 0.008)
                        tb = min(1.0, lum * 0.14 + 0.005)
                        px[i] = r + (tr - r) * w_wood
                        px[i + 1] = g + (tg - g) * w_wood
                        px[i + 2] = b + (tb - b) * w_wood
                        recolored += 1

                elif mode == "red_lotus":
                    # Preserve granite base (z < 0.75m)
                    if wz < 0.75:
                        continue
                    # Deep plum-charcoal slate roof tiles (cool blue roof pixels above eaves)
                    if wz >= 3.25 and (b - r) > 0.006:
                        cool_w = min(1.0, max(0.0, (b - r - 0.006) / 0.030))
                        tr = min(1.0, lum * 0.94 + 0.015)
                        tg = min(1.0, lum * 0.70 + 0.005)
                        tb = min(1.0, lum * 0.78 + 0.010)
                        px[i] = r + (tr - r) * cool_w
                        px[i + 1] = g + (tg - g) * cool_w
                        px[i + 2] = b + (tb - b) * cool_w
                        recolored += 1
                    # Subtle deep burgundy-lacquer timber tint (smooth ramp, zero hard blotches)
                    elif wz >= 1.05 and lum < 0.26 and (r - b) > 0.015:
                        w_timber = min(1.0, max(0.0, (0.26 - lum) / 0.08))
                        tr = min(1.0, r * 1.20 + 0.02)
                        tg = g * 0.72
                        tb = b * 0.68
                        px[i] = r + (tr - r) * w_timber
                        px[i + 1] = g + (tg - g) * w_timber
                        px[i + 2] = b + (tb - b) * w_timber
                        recolored += 1

        im.pixels.foreach_set(px)
        im.update()
        im.pack()
        print(f"VARIANT_RECOLOR {obj.name} ({mode}): recolored {recolored}/{w * h} texels")


def load_and_normalize_gate(src_glb, code, target_dims, variant_mode=None, sink_z=0.0):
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
    obj.data.transform(Matrix.Diagonal((tx / sx, ty / sy, (tz + sink_z) / sz, 1.0)))
    obj.data.update()

    # Re-center XY & clamp base bottom strictly to Z = -sink_z before adding skirts / recoloring
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    cx, cy = 0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys))
    obj.data.transform(Matrix.Translation((-cx, -cy, -min(zs) - sink_z)))
    obj.data.update()

    if variant_mode:
        recolor_gate_variant(obj, variant_mode)

    if sink_z > 0.0:
        strip_buried_horizontal_faces(obj, code, z_thresh=-0.02, nz_thresh=0.70)

    min_abs_x = 2.40 if code == "g2_gate_of_tsuma" else 0.35
    add_pier_foundation_skirts(
        obj,
        code,
        skirt_depth=1.20,
        min_abs_x=min_abs_x,
        z_min_sample=-sink_z - 0.02,
    )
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
        f"z_range=[{min(zs):.2f}, {max(zs):.2f}] (grade=0.00)"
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
    dist = max(nx * 0.95, above_h * 1.38)
    scene, cam = setup_studio_scene(dist)

    # Matte packed-earth kaido ground plane at Z = 0 so -1.20m slope skirts sit cleanly buried
    bpy.ops.mesh.primitive_plane_add(size=max(nx * 4.5, 50.0), location=(0.0, 0.0, 0.0))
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

    # Clay front 3/4 with ground hidden so sloped-terrain foundation skirts are inspectable too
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


def render_gate_lineup():
    """Render all 8 normalized G05 gates together on level ground at true 1:1
    relative scale alongside Akodo Masako (1.845 m) in two staggered rows."""
    bpy.ops.wm.read_factory_settings(use_empty=True)

    def place_glb(path, loc, rot_z_deg=0.0):
        before = set(bpy.context.scene.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        for o in bpy.context.scene.objects:
            if o not in before and o.parent is None:
                o.rotation_mode = "XYZ"
                o.location = Vector(loc)
                o.rotation_euler = (0.0, 0.0, math.radians(rot_z_deg))

    # Row 1 (foreground): smaller torii + lane gate + yakuimon + Masako scale anchor
    place_glb(os.path.join(ASSETS, "tsuma_hero_akodo_masako.glb"),         (-24.5, -13.0, 0.0), -20.0)
    place_glb(os.path.join(ASSETS, "tsuma_039_gate_kabukimon_lane.glb"),   (-18.0, -13.0, 0.0), 0.0)
    place_glb(os.path.join(ASSETS, "tsuma_032_torii_amaterasu.glb"),       ( -8.5, -13.0, 0.0), 0.0)
    place_glb(os.path.join(ASSETS, "tsuma_038_torii_vermilion.glb"),       (  2.0, -13.0, 0.0), 0.0)
    place_glb(os.path.join(ASSETS, "tsuma_043_gate_compound_yakuimon.glb"),( 14.5, -13.0, 0.0), 0.0)

    # Row 2 (mid-ground): gorge watch-gate & twin estate long-gatehouses
    place_glb(os.path.join(ASSETS, "tsuma_047_gate_gorge_watch.glb"),      (-23.0,   4.0, 0.0), 0.0)
    place_glb(os.path.join(ASSETS, "tsuma_040_gate_estate_nagayamon.glb"), ( -4.0,   4.0, 0.0), 0.0)
    place_glb(os.path.join(ASSETS, "tsuma_042_gate_red_lotus.glb"),        ( 17.5,   4.0, 0.0), 0.0)

    # Row 3 (background centerpiece): 22m Flagship Gate of Tsuma cleanly unobstructed above Row 2
    place_glb(os.path.join(ASSETS, "tsuma_046_gate_of_tsuma.glb"),         ( -2.5,  22.0, 0.0), 0.0)

    bpy.ops.mesh.primitive_plane_add(size=180.0, location=(0.0, 4.0, 0.0))
    ground = bpy.context.active_object
    gmat = bpy.data.materials.new("KaidoEarth")
    gmat.use_nodes = True
    gbsdf = gmat.node_tree.nodes["Principled BSDF"]
    gbsdf.inputs["Base Color"].default_value = (0.45, 0.41, 0.34, 1.0)
    gbsdf.inputs["Roughness"].default_value = 0.88
    ground.data.materials.append(gmat)

    scene, cam = setup_studio_scene(70.0)
    scene.render.resolution_x = 1440
    scene.render.resolution_y = 778
    point_cam(cam, (-10.0, -66.0, 32.0), Vector((-1.0, 4.0, 3.8)), lens=35)
    scene.render.filepath = os.path.join(OUT_DIR, "g05_gate_lineup.png")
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
    ("g1a_torii_amaterasu",    "g1_torii_amaterasu_pbr.glb",    "tsuma_032_torii_amaterasu.glb",      ( 6.40, 1.35, 6.20), None,              0.0),
    ("g1b_torii_vermilion",    "g1_torii_amaterasu_pbr.glb",    "tsuma_038_torii_vermilion.glb",      ( 5.80, 1.25, 5.60), "vermilion_torii", 0.0),
    ("g2_gate_of_tsuma",       "g2_gate_of_tsuma_pbr.glb",      "tsuma_046_gate_of_tsuma.glb",        (22.00, 8.80, 8.60), None,              0.35),
    ("g3_gorge_watch_gate",    "g3_gorge_watch_gate_pbr.glb",   "tsuma_047_gate_gorge_watch.glb",     (12.00, 6.00, 9.20), None,              0.0),
    ("g4a_estate_nagayamon",   "g4_estate_nagayamon_pbr.glb",   "tsuma_040_gate_estate_nagayamon.glb",(16.50, 7.60, 7.40), None,              0.0),
    ("g4b_gate_red_lotus",     "g4_estate_nagayamon_pbr.glb",   "tsuma_042_gate_red_lotus.glb",       (17.00, 6.60, 6.80), "red_lotus",       0.0),
    ("g5_compound_yakuimon",   "g5_compound_yakuimon_pbr.glb",  "tsuma_043_gate_compound_yakuimon.glb",( 9.50, 5.40, 6.80), None,              0.0),
    ("g6_kabukimon_lane_gate", "g6_kabukimon_lane_gate_pbr.glb","tsuma_039_gate_kabukimon_lane.glb",  ( 5.80, 2.60, 5.00), None,              0.0),
]


def main():
    for code, src_name, out_glb, dims, vmode, sink_z in SPECS:
        src = os.path.join(COMP, src_name)
        obj, bbox, z_range = load_and_normalize_gate(
            src, code, dims, variant_mode=vmode, sink_z=sink_z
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

    render_gate_lineup()
    print("ALL G05 NORMALIZATION & STUDIO RENDERS COMPLETE")


if __name__ == "__main__":
    main()
