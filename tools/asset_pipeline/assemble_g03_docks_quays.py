import bpy
import bmesh
from collections import deque
import math
import os
import statistics
import sys
from mathutils import Matrix, Vector

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
COMP = os.path.join(ROOT, "tools/asset_pipeline/work/components_g03")
ASSETS = os.path.join(ROOT, "assets/models")
OUT_DIR = "/tmp/tsuma_g03_studio_renders"
os.makedirs(OUT_DIR, exist_ok=True)


def remove_small_loose_islands(obj, min_face_frac=0.02):
    """Strip genuinely floating spatially disconnected mesh crumbs without
    breaking UV seams (Tripo PBR GLBs split vertices along UV seams)."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    pos_to_faces = {}
    for f in bm.faces:
        for v in f.verts:
            key = (round(v.co.x, 3), round(v.co.y, 3), round(v.co.z, 3))
            pos_to_faces.setdefault(key, []).append(f.index)

    adj = [[] for _ in range(len(bm.faces))]
    for flist in pos_to_faces.values():
        if len(flist) > 1:
            f0 = flist[0]
            for fk in flist[1:]:
                adj[f0].append(fk)
                adj[fk].append(f0)

    visited = set()
    islands = []
    for f in bm.faces:
        if f.index in visited:
            continue
        island = []
        q = deque([f.index])
        visited.add(f.index)
        while q:
            cur = q.popleft()
            island.append(cur)
            for nb in adj[cur]:
                if nb not in visited:
                    visited.add(nb)
                    q.append(nb)
        islands.append(island)

    total_faces = len(bm.faces)
    if len(islands) <= 1:
        bm.free()
        return 0

    largest = max(len(isl) for isl in islands)
    threshold = max(20, min(int(total_faces * min_face_frac), largest // 2))
    to_del = [bm.faces[fi] for isl in islands if len(isl) < threshold for fi in isl]
    if to_del:
        bmesh.ops.delete(bm, geom=to_del, context="FACES")
        orphan_edges = [e for e in bm.edges if not e.link_faces]
        if orphan_edges:
            bmesh.ops.delete(bm, geom=orphan_edges, context="EDGES")
        orphan_verts = [v for v in bm.verts if not v.link_faces]
        if orphan_verts:
            bmesh.ops.delete(bm, geom=orphan_verts, context="VERTS")
        bm.to_mesh(obj.data)
        obj.data.update()
    bm.free()
    print(
        f"CLEANUP {obj.name}: stripped {len(to_del)}/{total_faces} spatially loose faces "
        f"across {len(islands)} spatial islands (largest={largest})"
    )
    return len(to_del)


def apply_clean_arch_normals(obj, smooth_angle_deg=22.0, flat_z_min=None, flat_z_max=None):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    if obj.data.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(smooth_angle_deg))
    flat_count = 0
    if flat_z_min is not None:
        for p in obj.data.polygons:
            if p.normal.z > 0.93 and p.center.z >= flat_z_min:
                if flat_z_max is None or p.center.z <= flat_z_max:
                    p.use_smooth = False
                    flat_count += 1
        obj.data.update()
    mod = obj.modifiers.new("WN", "WEIGHTED_NORMAL")
    mod.mode = "FACE_AREA"
    mod.weight = 50
    mod.keep_sharp = True
    bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.data.update()
    return flat_count


def verify_flat_deck_normals(obj, flat_z_min, flat_z_max=None):
    mesh = obj.data
    min_dot = 1.0
    checked = 0
    for p in mesh.polygons:
        if p.normal.z > 0.93 and p.center.z >= flat_z_min:
            if flat_z_max is not None and p.center.z > flat_z_max:
                continue
            for li in p.loop_indices:
                d = mesh.loops[li].normal.dot(p.normal)
                if d < min_dot:
                    min_dot = d
                checked += 1
    assert checked > 0, f"{obj.name}: no horizontal deck/coping faces found in Z range"
    assert min_dot >= 0.995, f"{obj.name}: flat deck normal dot={min_dot:.4f} < 0.995!"
    print(f"NORMALS_OK {obj.name}: checked={checked} flat loops, min_dot={min_dot:.5f}")


def measure_dominant_deck_z(obj, z_lo, z_hi):
    """Area-weighted dominant horizontal surface height in [z_lo, z_hi]."""
    bins = {}
    for p in obj.data.polygons:
        if p.normal.z > 0.93 and z_lo <= p.center.z <= z_hi:
            b = round(p.center.z, 2)
            bins[b] = bins.get(b, 0.0) + p.area
    if not bins:
        return None
    best_bin = max(bins.items(), key=lambda kv: kv[1])[0]
    zs = [
        p.center.z
        for p in obj.data.polygons
        if p.normal.z > 0.93 and abs(p.center.z - best_bin) <= 0.08
    ]
    return statistics.median(zs) if zs else best_bin


def color_match_d1b_wood_to_d1a(obj):
    """Lift D1-B weathered cedar wood albedo to match D1-A (0.273->0.330 linear)
    while preserving black iron caps, mossy green bases, and tan hemp ropes."""
    mat = obj.data.materials[0]
    for node in mat.node_tree.nodes:
        if node.type != "TEX_IMAGE" or not node.image:
            continue
        out_names = [l.to_socket.name for l in node.outputs[0].links]
        if "Base Color" not in out_names:
            continue
        im = node.image
        px = list(im.pixels)
        n = len(px)
        adjusted = 0
        for i in range(0, n, 4):
            r, g, b = px[i], px[i + 1], px[i + 2]
            # Exclude dark iron, green moss, and bright tan hemp rope
            is_iron = max(r, g, b) < 0.11
            is_moss = (g - r) >= 0.020
            is_rope = (r > 0.44 and (r - b) > 0.13)
            if not is_iron and not is_moss and not is_rope and r > 0.07:
                # Smooth blend factor near boundaries
                w_iron = min(1.0, max(0.0, (max(r, g, b) - 0.10) / 0.06))
                w_moss = min(1.0, max(0.0, (0.025 - (g - r)) / 0.02))
                w_rope = min(1.0, max(0.0, (0.48 - r) / 0.08)) if (r - b) > 0.11 else 1.0
                w = w_iron * w_moss * w_rope
                px[i] = min(1.0, r * (1.0 + 0.21 * w))
                px[i + 1] = min(1.0, g * (1.0 + 0.22 * w))
                px[i + 2] = min(1.0, b * (1.0 + 0.22 * w))
                adjusted += 1
        im.pixels.foreach_set(px)
        im.update()
        im.pack()
        print(f"COLOR_MATCH d1b_wharf_head: lifted {adjusted}/{n//4} cedar pixels to match D1-A")


def inlay_d1a_planks_into_d1b(d1b_obj, d1a_glb_path):
    """Replace D1-B's smooth solid top slab with real sculpted strap-free cedar
    planks sliced directly from normalized D1-A (100% identical plank seams &
    weathered cedar PBR texture across the wharf joint)."""
    # 1. Delete D1-B old top-slab upward faces inside |x|,|y| < 1.62 so the
    # 3.40x3.40m raised plank cap overlaps the outer curb cleanly (+2.5 cm above
    # mat-0 rim) with zero cyan water slit and zero coplanar self-overlap.
    bm_b = bmesh.new()
    bm_b.from_mesh(d1b_obj.data)
    bm_b.faces.ensure_lookup_table()
    to_del = [
        f
        for f in bm_b.faces
        if f.normal.z > 0.55
        and 3.60 < f.calc_center_median().z < 3.82
        and abs(f.calc_center_median().x) < 1.62
        and abs(f.calc_center_median().y) < 1.62
    ]
    if to_del:
        bmesh.ops.delete(bm_b, geom=to_del, context="FACES")
        orphan_edges = [e for e in bm_b.edges if not e.link_faces]
        if orphan_edges:
            bmesh.ops.delete(bm_b, geom=orphan_edges, context="EDGES")
        orphan_verts = [v for v in bm_b.verts if not v.link_faces]
        if orphan_verts:
            bmesh.ops.delete(bm_b, geom=orphan_verts, context="VERTS")
        bm_b.to_mesh(d1b_obj.data)
        d1b_obj.data.update()
    bm_b.free()
    print(f"INLAY_PREP d1b_wharf_head: removed {len(to_del)} old solid top-slab faces")

    # 2. Import normalized D1-A and cleanly bisect its central strap-free plank deck
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=d1a_glb_path)
    added = [o for o in bpy.context.scene.objects if o not in before]
    d1a_meshes = [o for o in added if o.type == "MESH"]
    assert d1a_meshes, f"No mesh in {d1a_glb_path}"
    for o in d1a_meshes:
        wm = o.matrix_world.copy()
        o.parent = None
        o.data.transform(wm)
        o.matrix_world = Matrix.Identity(4)
    for o in added:
        if o.type != "MESH":
            bpy.data.objects.remove(o, do_unlink=True)
    plank_obj = d1a_meshes[0]
    if len(d1a_meshes) > 1:
        bpy.ops.object.select_all(action="DESELECT")
        for o in d1a_meshes:
            o.select_set(True)
        bpy.context.view_layer.objects.active = d1a_meshes[0]
        bpy.ops.object.join()
        plank_obj = bpy.context.view_layer.objects.active

    bm = bmesh.new()
    bm.from_mesh(plank_obj.data)
    cuts = [
        (Vector((-1.62, 0.0, 0.0)), Vector((1.0, 0.0, 0.0)), True, False),
        (Vector((1.62, 0.0, 0.0)), Vector((1.0, 0.0, 0.0)), False, True),
        (Vector((0.0, -1.52, 0.0)), Vector((0.0, 1.0, 0.0)), True, False),
        (Vector((0.0, 1.52, 0.0)), Vector((0.0, 1.0, 0.0)), False, True),
        (Vector((0.0, 0.0, 3.74)), Vector((0.0, 0.0, 1.0)), True, False),
    ]
    for co, no, clr_in, clr_out in cuts:
        geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
        bmesh.ops.bisect_plane(
            bm,
            geom=geom,
            plane_co=co,
            plane_no=no,
            clear_inner=clr_in,
            clear_outer=clr_out,
        )
    # Remove any underside / non-upward faces so zero mat-1 horizontal faces
    # exist near mat-0's z = 3.73 m outer rim.
    bm.normal_update()
    non_top = [f for f in bm.faces if f.normal.z <= 0.35]
    if non_top:
        bmesh.ops.delete(bm, geom=non_top, context="FACES")
        orphan_e = [e for e in bm.edges if not e.link_faces]
        if orphan_e:
            bmesh.ops.delete(bm, geom=orphan_e, context="EDGES")
        orphan_v = [v for v in bm.verts if not v.link_faces]
        if orphan_v:
            bmesh.ops.delete(bm, geom=orphan_v, context="VERTS")
    bm.to_mesh(plank_obj.data)
    plank_obj.data.update()
    bm.free()

    # Scale bisected plank skin cleanly to 3.40 x 3.40 m (overlaps the 3.24 m
    # cleared cutout by 8 cm on every side) with top at z = 3.785 m.
    xs = [v.co.x for v in plank_obj.data.vertices]
    ys = [v.co.y for v in plank_obj.data.vertices]
    zs = [v.co.z for v in plank_obj.data.vertices]
    cx, cy, max_z = 0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys)), max(zs)
    sx, sy = max(xs) - min(xs), max(ys) - min(ys)
    plank_obj.data.transform(Matrix.Translation((-cx, -cy, -max_z)))
    plank_obj.data.transform(Matrix.Diagonal((3.40 / sx, 3.40 / sy, 1.0, 1.0)))
    plank_obj.data.transform(Matrix.Translation((0.0, 0.0, 3.785)))
    plank_obj.data.update()

    # Extrude ONLY the open outer boundary edges straight down by -0.075 m
    # (purely vertical side fascia walls, normal.z == 0) to seal the perimeter.
    bm_skirt = bmesh.new()
    bm_skirt.from_mesh(plank_obj.data)
    outer_edges = [
        e
        for e in bm_skirt.edges
        if len(e.link_faces) == 1
        and all(abs(v.co.x) > 1.66 or abs(v.co.y) > 1.66 for v in e.verts)
    ]
    if outer_edges:
        ret = bmesh.ops.extrude_edge_only(bm_skirt, edges=outer_edges)
        ext_verts = [g for g in ret["geom"] if isinstance(g, bmesh.types.BMVert)]
        bmesh.ops.translate(bm_skirt, verts=ext_verts, vec=Vector((0.0, 0.0, -0.075)))
        bmesh.ops.recalc_face_normals(bm_skirt, faces=bm_skirt.faces)
    bm_skirt.to_mesh(plank_obj.data)
    plank_obj.data.update()
    bm_skirt.free()
    print(
        f"INLAY_SLICE d1b_wharf_head: sliced {len(plank_obj.data.polygons)} watertight "
        f"D1-A plank+skirt faces -> 3.40x3.40m @ z=3.785m (outer_edges={len(outer_edges)})"
    )

    # 3. Join plank inlay into D1-B
    bpy.ops.object.select_all(action="DESELECT")
    d1b_obj.select_set(True)
    plank_obj.select_set(True)
    bpy.context.view_layer.objects.active = d1b_obj
    bpy.ops.object.join()
    d1b_obj.data.update()
    return d1b_obj


def import_and_normalize(
    filepath,
    name,
    dims,
    rotate_z_deg=0.0,
    midwall_x_norm=False,
    clamp_x=None,
    flat_mode="top",
    d1a_inlay_glb=None,
):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=filepath)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    assert meshes, f"No meshes in {filepath}"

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
    obj.name = name

    remove_small_loose_islands(obj, min_face_frac=0.02)

    tx, ty, tz = dims
    # Ensure elongated assets run along X before optional explicit rotation
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    if tx > ty * 1.3 and (max(ys) - min(ys)) > (max(xs) - min(xs)):
        obj.data.transform(Matrix.Rotation(math.pi * 0.5, 4, "Z"))
    if rotate_z_deg != 0.0:
        obj.data.transform(Matrix.Rotation(math.radians(rotate_z_deg), 4, "Z"))

    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    min_z, max_z = min(zs), max(zs)
    sz = max_z - min_z
    sy = max(ys) - min(ys)

    if midwall_x_norm:
        mid_xs = [
            v.co.x
            for v in obj.data.vertices
            if (min_z + 0.55 * sz) <= v.co.z <= (min_z + 0.80 * sz)
        ]
        min_x, max_x = min(mid_xs), max(mid_xs)
    else:
        min_x, max_x = min(xs), max(xs)
    sx = max_x - min_x
    cx = 0.5 * (min_x + max_x)
    cy = 0.5 * (min(ys) + max(ys))

    obj.data.transform(Matrix.Translation((-cx, -cy, -min_z)))
    obj.data.transform(Matrix.Diagonal((tx / sx, ty / sy, tz / sz, 1.0)))

    if clamp_x is not None:
        clamped = 0
        for v in obj.data.vertices:
            if v.co.x < -clamp_x:
                v.co.x = -clamp_x
                clamped += 1
            elif v.co.x > clamp_x:
                v.co.x = clamp_x
                clamped += 1
        print(f"CLAMP_X {name}: clamped {clamped} side-ear verts to [-{clamp_x:.2f}, +{clamp_x:.2f}]")
    obj.data.update()

    if d1a_inlay_glb is not None:
        color_match_d1b_wood_to_d1a(obj)
        obj = inlay_d1a_planks_into_d1b(obj, d1a_inlay_glb)

    # Determine dominant walkable deck/coping height and apply clean arch normals
    if flat_mode == "top":
        deck_z = tz
        flat_z_min = tz - 0.28
        flat_z_max = None
    elif flat_mode == "deck_below_posts":
        deck_z = measure_dominant_deck_z(obj, tz * 0.62, tz * 0.90)
        flat_z_min = deck_z - 0.22
        flat_z_max = None
    elif flat_mode == "steps_and_coping":
        deck_z = measure_dominant_deck_z(obj, tz * 0.72, tz * 0.92)
        flat_z_min = 0.90
        flat_z_max = None
    else:
        deck_z = tz
        flat_z_min = tz - 0.28
        flat_z_max = None

    flat_cnt = apply_clean_arch_normals(
        obj, smooth_angle_deg=22.0, flat_z_min=flat_z_min, flat_z_max=flat_z_max
    )
    verify_flat_deck_normals(obj, flat_z_min=flat_z_min, flat_z_max=flat_z_max)

    # Verify waterward orientation for asymmetric stone quay pieces
    if name in ("d3a_quay_wall", "d3c_quay_water_steps"):
        # For d3a: fender pilings bulge slightly further on waterward +Y than landward -Y.
        # For d3c: mid-height recessed water-step faces (|x|<1.8, 1.0<z<2.8) have average normal.y > 0 (facing Blender +Y = glTF -Z).
        if name == "d3c_quay_water_steps":
            step_ny = [
                p.normal.y
                for p in obj.data.polygons
                if abs(p.center.x) < 1.8 and 1.0 < p.center.z < (deck_z - 0.15) and p.center.y > -0.1
            ]
            avg_ny = sum(step_ny) / max(1, len(step_ny))
            print(f"WATERWARD_CHECK {name}: recessed step faces avg normal.y = {avg_ny:+.3f} (expect > 0 -> Blender +Y = glTF -Z)")
            assert avg_ny > 0.15, f"{name}: steps not facing Blender +Y (glTF -Z)! avg_ny={avg_ny}"
        elif name == "d3a_quay_wall":
            # Battered waterward face tilts upward (+Z) on +Y side, so faces on +Y have larger positive normal.z than faces on -Y
            pos_y_nz = [p.normal.z for p in obj.data.polygons if p.center.y > 0.55 and abs(p.normal.y) > 0.5]
            neg_y_nz = [p.normal.z for p in obj.data.polygons if p.center.y < -0.55 and abs(p.normal.y) > 0.5]
            ap = sum(pos_y_nz) / max(1, len(pos_y_nz))
            an = sum(neg_y_nz) / max(1, len(neg_y_nz))
            print(f"WATERWARD_CHECK {name}: +Y batter avg normal.z={ap:+.3f} vs -Y landward avg normal.z={an:+.3f}")

    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    mats = len(obj.data.materials)
    xs2 = [v.co.x for v in obj.data.vertices]
    ys2 = [v.co.y for v in obj.data.vertices]
    zs2 = [v.co.z for v in obj.data.vertices]
    print(
        f"EXPORT_READY {name}: tris={tris}, mats={mats}, flat_polys={flat_cnt}, "
        f"deck_or_coping_z={deck_z:.3f}m, "
        f"bbox=({max(xs2)-min(xs2):.2f}, {max(ys2)-min(ys2):.2f}, {max(zs2)-min(zs2):.2f})"
    )
    max_mats = 2 if d1a_inlay_glb is not None else 1
    assert mats <= max_mats, f"{name}: expected <= {max_mats} shared materials, got {mats}"
    return obj, deck_z


def setup_studio_scene(dist, view_target):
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
    bg.inputs[1].default_value = 0.85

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

    # Strong warm sun from +Y/+X waterward angle so waterward faces are crisply lit
    add_light("KeySun", "SUN", (dist, dist, dist * 1.4), (42, 12, 145), 3.0, (1.0, 0.96, 0.90))
    add_light("Fill", "AREA", (-dist, -dist, dist * 0.9), (58, 0, -35), 480.0 * (dist / 8.0) ** 2, (0.85, 0.92, 1.0), size=dist * 0.9)
    add_light("Rim", "AREA", (0, -dist * 1.2, dist * 0.7), (62, 0, 0), 280.0 * (dist / 8.0) ** 2, (1.0, 0.95, 0.88), size=dist * 0.9)

    cam_d = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    scene.camera = cam
    return scene, cam


def point_cam(cam, loc, target, lens=42, ortho_scale=None):
    cam.location = Vector(loc)
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    if ortho_scale is not None:
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = ortho_scale
    else:
        cam.data.type = "PERSP"
        cam.data.lens = lens


def render_clay_vs_pbr(obj, code, dims):
    tx, ty, tz = dims
    dist = max(tx, ty * 1.4, tz * 1.8)
    tgt = Vector((0.0, 0.0, tz * 0.48))
    scene, cam = setup_studio_scene(dist, tgt)

    # Frame WATERWARD (+Y Blender = -Z glTF) 3/4 as primary hero view!
    waterward_3q = (tx * 0.72 + ty * 0.70, (tx * 0.82 + ty * 0.85), tz * 1.15 + 0.7)
    landward_3q = (-(tx * 0.72 + ty * 0.70), -(tx * 0.82 + ty * 0.85), tz * 1.15 + 0.7)

    # 1. PBR renders
    point_cam(cam, waterward_3q, tgt, lens=42)
    scene.render.filepath = os.path.join(OUT_DIR, f"{code}_pbr_waterward3q.png")
    bpy.ops.render.render(write_still=True)

    point_cam(cam, landward_3q, tgt, lens=42)
    scene.render.filepath = os.path.join(OUT_DIR, f"{code}_pbr_landward3q.png")
    bpy.ops.render.render(write_still=True)

    # 2. Raw Clay render from exact same waterward 3/4
    orig_mats = list(obj.data.materials)
    clay_mat = bpy.data.materials.new("StudioClay")
    clay_mat.use_nodes = True
    bsdf = clay_mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.64, 0.62, 0.59, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.60
    obj.data.materials.clear()
    obj.data.materials.append(clay_mat)

    point_cam(cam, waterward_3q, tgt, lens=42)
    scene.render.filepath = os.path.join(OUT_DIR, f"{code}_clay_waterward3q.png")
    bpy.ops.render.render(write_still=True)

    # Restore PBR material
    obj.data.materials.clear()
    for m in orig_mats:
        obj.data.materials.append(m)


def render_assembly_previews(deck_zs):
    # 1. Assembled T-Pier preview (D1-A stem + D1-B hub + 2x D1-A crossbar + D1-B tip)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    def place_glb(path, loc, rot_z_deg=0.0):
        before = set(bpy.context.scene.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        added = [o for o in bpy.context.scene.objects if o not in before]
        for o in added:
            if o.parent is None:
                o.rotation_mode = "XYZ"
                o.location = Vector(loc)
                o.rotation_euler = (0.0, 0.0, math.radians(rot_z_deg))
    span_glb = os.path.join(ASSETS, "tsuma_014_pier_wharf_span.glb")
    head_glb = os.path.join(ASSETS, "tsuma_014_pier_wharf_head.glb")
    d1a_z = deck_zs["d1a_wharf_span"]
    d1b_z = deck_zs["d1b_wharf_head"]
    z_span = 0.88 - d1a_z
    z_head = 0.91 - d1b_z  # +3 cm proud!
    place_glb(head_glb, (0.0, 0.0, z_head), 0.0)
    place_glb(span_glb, (0.0, -5.80, z_span), 90.0)   # stem flush to hub
    place_glb(span_glb, (5.80, 0.0, z_span), 0.0)     # crossbar bay 1
    place_glb(span_glb, (13.82, 0.0, z_span), 0.0)    # crossbar bay 2
    place_glb(head_glb, (19.62, 0.0, z_head), 0.0)    # tip cap
    # Add water plane at z=0
    bpy.ops.mesh.primitive_plane_add(size=80.0, location=(6.0, 0.0, 0.0))
    water = bpy.context.active_object
    wmat = bpy.data.materials.new("Water")
    wmat.use_nodes = True
    wmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.09, 0.25, 0.30, 1.0)
    wmat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.12
    water.data.materials.append(wmat)

    scene, cam = setup_studio_scene(24.0, Vector((8.0, -1.0, 1.0)))
    point_cam(cam, (18.0, 16.0, 11.0), Vector((7.5, -1.2, 0.8)), lens=38)
    scene.render.filepath = os.path.join(OUT_DIR, "preview_t_pier_assembly.png")
    bpy.ops.render.render(write_still=True)

    # Close-up of D1-A <-> D1-B plank seam & color match
    point_cam(cam, (5.5, 6.8, 5.2), Vector((1.6, -0.5, 0.9)), lens=48)
    scene.render.filepath = os.path.join(OUT_DIR, "preview_d1a_d1b_joint.png")
    bpy.ops.render.render(write_still=True)

    # 2. Assembled Curved Stone Quay preview (D3-B + D3-A + D3-C water-steps + D3-A + D3-B)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    wall_glb = os.path.join(ASSETS, "tsuma_022_quay_wall_segment.glb")
    bast_glb = os.path.join(ASSETS, "tsuma_022_quay_corner_bastion.glb")
    step_glb = os.path.join(ASSETS, "tsuma_022_quay_water_steps.glb")
    c_wall = deck_zs["d3a_quay_wall"]
    c_bast = deck_zs["d3b_quay_bastion"]
    c_step = deck_zs["d3c_quay_water_steps"]
    quay_y = 1.22
    place_glb(bast_glb, (-13.28, 0.0, quay_y + 0.14 - c_bast), 0.0)
    place_glb(wall_glb, (-8.02, 0.0, quay_y - c_wall), 0.0)
    place_glb(step_glb, (0.0, 0.0, quay_y - c_step), 0.0)
    place_glb(wall_glb, (8.02, 0.0, quay_y - c_wall), 0.0)
    place_glb(bast_glb, (13.28, 0.0, quay_y + 0.14 - c_bast), -12.0)

    bpy.ops.mesh.primitive_plane_add(size=80.0, location=(0.0, 0.0, 0.0))
    water = bpy.context.active_object
    wmat = bpy.data.materials.new("Water")
    wmat.use_nodes = True
    wmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.09, 0.25, 0.30, 1.0)
    wmat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.12
    water.data.materials.append(wmat)

    scene, cam = setup_studio_scene(26.0, Vector((0.0, 0.0, 0.8)))
    # Camera on WATERWARD (+Y Blender) side looking South-to-North toward quay!
    point_cam(cam, (12.0, 20.0, 9.5), Vector((0.0, 0.0, 0.7)), lens=40)
    scene.render.filepath = os.path.join(OUT_DIR, "preview_quay_assembly.png")
    bpy.ops.render.render(write_still=True)


SPECS = [
    ("d1a_wharf_span", "tsuma_014_pier_wharf_span.glb", (8.0, 3.2, 3.80), 0.0, False, None, "top"),
    ("d1b_wharf_head", "tsuma_014_pier_wharf_head.glb", (3.6, 3.6, 4.55), 0.0, False, None, "deck_below_posts"),
    ("d2a_rustic_jetty", "tsuma_016_pier_rustic_jetty.glb", (11.6, 3.1, 3.80), 0.0, False, None, "deck_below_posts"),
    ("d3a_quay_wall", "tsuma_022_quay_wall_segment.glb", (8.0, 2.0, 3.20), 0.0, False, None, "top"),
    ("d3b_quay_bastion", "tsuma_022_quay_corner_bastion.glb", (2.6, 2.6, 3.45), 90.0, False, None, "top"),
    ("d3c_quay_water_steps", "tsuma_022_quay_water_steps.glb", (8.0, 2.4, 3.75), 0.0, True, 4.00, "steps_and_coping"),
]


def main():
    deck_zs = {}
    for code, out_glb, dims, rot_z, mid_x, clamp_x, fmode in SPECS:
        src = os.path.join(COMP, f"{code}_pbr.glb")
        inlay_glb = (
            os.path.join(ASSETS, "tsuma_014_pier_wharf_span.glb")
            if code == "d1b_wharf_head"
            else None
        )
        obj, dz = import_and_normalize(
            src,
            code,
            dims,
            rotate_z_deg=rot_z,
            midwall_x_norm=mid_x,
            clamp_x=clamp_x,
            flat_mode=fmode,
            d1a_inlay_glb=inlay_glb,
        )
        deck_zs[code] = dz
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
        sz_mb = os.path.getsize(dst) / (1024 * 1024)
        print(f"EXPORTED {dst} ({sz_mb:.2f} MB)")
        assert sz_mb < 45.0, f"{dst} too large: {sz_mb:.2f} MB!"
        render_clay_vs_pbr(obj, code, dims)

    render_assembly_previews(deck_zs)
    print("G03_DECK_ZS:", {k: round(v, 4) for k, v in deck_zs.items()})
    print("ALL G03 NORMALIZATION & STUDIO RENDERS COMPLETE")


if __name__ == "__main__":
    main()
