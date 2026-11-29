import bpy
import bmesh
import math
import os
import statistics
from mathutils import Matrix, Vector

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
COMP = os.path.join(ROOT, "tools/asset_pipeline/work/components_g02")
ASSETS = os.path.join(ROOT, "assets/models")
OUT_DIR = "/tmp/tsuma_g02_set1_renders"
os.makedirs(OUT_DIR, exist_ok=True)


def apply_clean_arch_normals(obj, smooth_angle_deg=22.0, flat_deck_z=None):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    if obj.data.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(smooth_angle_deg))
    if flat_deck_z is not None:
        for p in obj.data.polygons:
            if p.normal.z > 0.95 and p.center.z > flat_deck_z - 0.14:
                p.use_smooth = False
        obj.data.update()
    mod = obj.modifiers.new("WN", "WEIGHTED_NORMAL")
    mod.mode = "FACE_AREA"
    mod.weight = 50
    mod.keep_sharp = True
    bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.data.update()


def build_granite_approach_stairs(c1s_obj, x_end, deck_z, inner_hy):
    """Build 4 gentle beveled dressed-granite approach steps, sleek continuous
    sloped granite stringer curbs, and a grounded battered landing plinth at
    both outer ends of C1-S using C1-S's exact granite material (0 extra mats)."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    # Pixel-verified 100% pure warm-granite interior rectangle in C1-S texture
    # (min_R=0.702, min_normalZ=0.980, meanRGB=(0.751, 0.727, 0.679))
    u_min, u_max = 0.222, 0.268
    v_min, v_max = 0.582, 0.628

    def add_prism(pts8, bevel_amt, block_idx):
        """pts8: 4 bottom corners (CCW) then 4 matching top corners (CCW)."""
        sub = bmesh.new()
        vs = [sub.verts.new(p) for p in pts8]
        # Bottom, top, and 4 side quads
        quad_defs = [
            (0, 3, 2, 1),
            (4, 5, 6, 7),
            (0, 1, 5, 4),
            (1, 2, 6, 5),
            (2, 3, 7, 6),
            (3, 0, 4, 7),
        ]
        for q in quad_defs:
            sub.faces.new([vs[k] for k in q])
        bmesh.ops.recalc_face_normals(sub, faces=list(sub.faces))
        if bevel_amt > 0.0:
            bmesh.ops.bevel(
                sub,
                geom=list(sub.edges),
                offset=bevel_amt,
                segments=1,
                affect="EDGES",
                clamp_overlap=True,
            )
        sub_uv = sub.loops.layers.uv.new("UVMap")
        flip_u = (block_idx % 2) == 1
        flip_v = ((block_idx // 2) % 2) == 1
        for f in sub.faces:
            f.smooth = False
            n = f.normal
            ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
            coords = []
            for l in f.loops:
                co = l.vert.co
                if az >= ax and az >= ay:
                    coords.append((co.x, co.y))
                elif ax >= ay:
                    coords.append((co.y, co.z))
                else:
                    coords.append((co.x, co.z))
            c0s = [c[0] for c in coords]
            c1s = [c[1] for c in coords]
            mn0, mx0 = min(c0s), max(c0s)
            mn1, mx1 = min(c1s), max(c1s)
            d0 = max(1e-5, mx0 - mn0)
            d1 = max(1e-5, mx1 - mn1)
            for l, (c0, c1) in zip(f.loops, coords):
                tu = (c0 - mn0) / d0
                tv = (c1 - mn1) / d1
                if flip_u:
                    tu = 1.0 - tu
                if flip_v:
                    tv = 1.0 - tv
                l[sub_uv].uv = (
                    u_min + tu * (u_max - u_min),
                    v_min + tv * (v_max - v_min),
                )

        vmap = {v: bm.verts.new(v.co) for v in sub.verts}
        for f in sub.faces:
            nf = bm.faces.new([vmap[l.vert] for l in f.loops])
            nf.smooth = False
            for nl, ol in zip(nf.loops, f.loops):
                nl[uv_layer].uv = ol[sub_uv].uv
        sub.free()

    def make_box_pts(x_in, x_out, y0, y1, z_bot, z_top_in, z_top_out):
        lo_y, hi_y = min(y0, y1), max(y0, y1)
        return [
            (x_in, lo_y, z_bot),
            (x_out, lo_y, z_bot),
            (x_out, hi_y, z_bot),
            (x_in, hi_y, z_bot),
            (x_in, lo_y, z_top_in),
            (x_out, lo_y, z_top_out),
            (x_out, hi_y, z_top_out),
            (x_in, hi_y, z_top_in),
        ]

    riser = 0.175
    tread = 0.46
    drain_drop = 0.008  # 8 mm rainwater drainage pitch outward per tread
    x_start = x_end - 0.08
    x_flight_end = x_start + 4 * tread
    half_y = 2.22  # Uniform clear tread width aligned between C2-P parapets
    curb_outer_y = 2.54
    step4_top = deck_z - 4 * riser
    block_counter = 0

    for sign in (-1.0, 1.0):
        # 1. Grounded slightly battered granite landing plinth (z=0.0 up to step4_top - 0.02)
        z_plinth_top = step4_top - 0.02
        px_in_top = sign * (x_end - 0.25)
        px_out_top = sign * (x_flight_end + 0.05)
        px_out_bot = sign * (x_flight_end + 0.22)
        py_top = curb_outer_y
        py_bot = curb_outer_y + 0.22
        plinth_pts = [
            (px_in_top, -py_bot, 0.0),
            (px_out_bot, -py_bot, 0.0),
            (px_out_bot, py_bot, 0.0),
            (px_in_top, py_bot, 0.0),
            (px_in_top, -py_top, z_plinth_top),
            (px_out_top, -py_top, z_plinth_top),
            (px_out_top, py_top, z_plinth_top),
            (px_in_top, py_top, z_plinth_top),
        ]
        add_prism(plinth_pts, 0.014, block_counter)
        block_counter += 1

        # 2. Gentle 4-step staggered dressed-granite treads with 8 mm rainwater slope
        for i in range(4):
            z_top = deck_z - (i + 1) * riser
            xa = sign * (x_start + i * tread)
            xb = sign * (x_start + (i + 1) * tread + 0.02)

            # Solid recessed inner core behind joints down to plinth top
            core_pts = make_box_pts(
                xa, xb, -(half_y - 0.02), (half_y - 0.02),
                z_plinth_top - 0.04, z_top - 0.03, z_top - 0.03 - drain_drop,
            )
            add_prism(core_pts, 0.0, block_counter)
            block_counter += 1

            # Alternating 4 / 5 running-bond dressed-granite tread blocks
            n_blocks = 4 if (i % 2 == 0) else 5
            gap = 0.012
            total_w = 2.0 * half_y
            bw = (total_w - gap * (n_blocks - 1)) / n_blocks
            for b in range(n_blocks):
                yb0 = -half_y + b * (bw + gap)
                yb1 = yb0 + bw
                step_pts = make_box_pts(
                    xa, xb, yb0, yb1,
                    z_top - riser - 0.04, z_top, z_top - drain_drop,
                )
                add_prism(step_pts, 0.012, block_counter)
                block_counter += 1

        # 3. Sleek continuous sloped granite stringer/cheek curbs (no jagged teeth!)
        cx_in = sign * (x_end - 0.10)
        cx_out = sign * (x_flight_end + 0.06)
        cz_in_top = deck_z + 0.16
        cz_out_top = step4_top + 0.12
        for sy in (-1.0, 1.0):
            cy0 = sy * (half_y - 0.02)
            cy1 = sy * curb_outer_y
            curb_pts = make_box_pts(
                cx_in, cx_out, cy0, cy1,
                z_plinth_top - 0.04, cz_in_top, cz_out_top,
            )
            add_prism(curb_pts, 0.014, block_counter)
            block_counter += 1

    mesh = bpy.data.meshes.new("C1S_ApproachStairsMesh")
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(c1s_obj.data.materials[0])
    mesh.update()
    stairs_obj = bpy.data.objects.new("C1S_ApproachStairs", mesh)
    bpy.context.scene.collection.objects.link(stairs_obj)
    return stairs_obj


def import_component_clean(filepath, name, target_dims, rotate_z_deg=0.0, auto_long_to_x=False, flatten_bottom_frac=0.0):
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=filepath)
    added = [o for o in bpy.context.scene.objects if o not in before]
    meshes = [o for o in added if o.type == "MESH"]
    assert meshes, f"No meshes in {filepath}"

    for o in meshes:
        wm = o.matrix_world.copy()
        o.parent = None
        o.data.transform(wm)
        o.matrix_world = Matrix.Identity(4)
    for o in added:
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

    def bounds(m):
        xs = [v.co.x for v in m.vertices]
        ys = [v.co.y for v in m.vertices]
        zs = [v.co.z for v in m.vertices]
        return (min(xs), max(xs)), (min(ys), max(ys)), (min(zs), max(zs))

    if rotate_z_deg != 0.0:
        obj.data.transform(Matrix.Rotation(math.radians(rotate_z_deg), 4, "Z"))

    (x0, x1), (y0, y1), (z0, z1) = bounds(obj.data)
    sx, sy, sz = x1 - x0, y1 - y0, z1 - z0
    if auto_long_to_x and sy > sx:
        obj.data.transform(Matrix.Rotation(math.pi * 0.5, 4, "Z"))
        (x0, x1), (y0, y1), (z0, z1) = bounds(obj.data)
        sx, sy, sz = x1 - x0, y1 - y0, z1 - z0

    cx, cy = 0.5 * (x0 + x1), 0.5 * (y0 + y1)
    obj.data.transform(Matrix.Translation((-cx, -cy, -z0)))
    tx, ty, tz = target_dims
    obj.data.transform(Matrix.Diagonal((tx / sx, ty / sy, tz / sz, 1.0)))

    if flatten_bottom_frac > 0.0:
        z_cut = tz * flatten_bottom_frac
        for v in obj.data.vertices:
            if v.co.z < z_cut:
                v.co.z = 0.0
    obj.data.update()

    apply_clean_arch_normals(obj, smooth_angle_deg=22.0)
    return obj


def clone_obj_shared_mat(src_obj, name):
    new_mesh = src_obj.data.copy()
    new_mesh.materials.clear()
    for m in src_obj.data.materials:
        new_mesh.materials.append(m)
    new_obj = bpy.data.objects.new(name, new_mesh)
    bpy.context.scene.collection.objects.link(new_obj)
    return new_obj


def raycast_z(objs, x, y, fallback_z):
    best_z = None
    for o in objs:
        hit, loc, norm, _ = o.ray_cast(Vector((x, y, 25.0)), Vector((0.0, 0.0, -1.0)))
        if hit and norm.z > 0.25:
            if best_z is None or loc.z > best_z:
                best_z = loc.z
    return best_z if best_z is not None else fallback_z


def setup_studio(dist):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Base Contrast"

    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (0.62, 0.65, 0.69, 1.0)
    bg.inputs[1].default_value = 0.88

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
        return lo

    key_sun = add_light("KeySun", "SUN", (dist, -dist, dist * 1.4), (42, 12, 32), 2.8, (1.0, 0.97, 0.92))
    add_light("FillArea", "AREA", (-dist, dist, dist * 0.8), (58, 0, -140), 420.0 * (dist / 8.0) ** 2, (0.85, 0.91, 1.0), size=dist * 0.8)
    add_light("RimArea", "AREA", (0, dist * 1.2, dist * 0.7), (62, 0, 180), 320.0 * (dist / 8.0) ** 2, (1.0, 0.95, 0.88), size=dist * 0.9)
    top_area = add_light("TopEvenArea", "AREA", (0, 0, dist * 1.3), (0, 0, 0), 0.0, (1.0, 0.99, 0.97), size=dist * 1.2)
    top_area.data.use_shadow = False

    cam_d = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    scene.camera = cam
    return scene, cam, key_sun, top_area


def make_clay_mat():
    clay_mat = bpy.data.materials.new("StudioClay")
    clay_mat.use_nodes = True
    bsdf = clay_mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.64, 0.62, 0.59, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.60
    return clay_mat


def render_individual_components():
    specs = [
        ("c1s", (25.8, 6.5, 4.60), 0.0, True),
        ("c1ae", (12.2, 7.1, 7.45), 0.0, True),
        ("c1be", (6.2, 5.9, 4.45), 90.0, False),
        ("c2p", (4.6, 0.48, 1.25), 0.0, True),
    ]
    for code, dims, rot_z, auto_x in specs:
        for mode in ("clay", "pbr"):
            glb = os.path.join(COMP, f"{code}_{mode}.glb")
            bpy.ops.wm.read_factory_settings(use_empty=True)
            obj = import_component_clean(glb, f"Comp_{code}", dims, rotate_z_deg=rot_z, auto_long_to_x=auto_x)
            if mode == "clay":
                cm = make_clay_mat()
                obj.data.materials.clear()
                obj.data.materials.append(cm)
            tx, ty, tz = dims
            dist = max(tx, ty * 1.4, tz * 1.8)
            scene, cam, _, _ = setup_studio(dist)
            scene.render.resolution_x = 960
            scene.render.resolution_y = 600
            if tx > 15.0:
                cam_loc = Vector((tx * 0.78, -tx * 0.96, tz * 1.75))
            elif ty < 0.8:
                cam_loc = Vector((tx * 0.42, -tx * 1.45, tz * 1.00))
            else:
                cam_loc = Vector((tx * 1.15, -tx * 1.38, tz * 1.18))
            tgt = Vector((0.0, 0.0, tz * 0.48))
            cam.location = cam_loc
            cam.rotation_euler = (tgt - cam_loc).to_track_quat("-Z", "Y").to_euler()
            cam.data.type = "PERSP"
            cam.data.lens = 42
            scene.render.filepath = os.path.join(OUT_DIR, f"comp_{code}_{mode}.png")
            bpy.ops.render.render(write_still=True)
            print(f"Rendered comp_{code}_{mode}.png")


def assemble_b_cov_1():
    bpy.ops.wm.read_factory_settings(use_empty=True)

    # 1. Import 4 components ONCE (strictly 4 shared materials total!)
    c1s = import_component_clean(
        os.path.join(COMP, "c1s_pbr.glb"), "C1S_Substructure", (25.8, 6.5, 4.60),
        rotate_z_deg=0.0, auto_long_to_x=True, flatten_bottom_frac=0.03
    )
    c1ae = import_component_clean(
        os.path.join(COMP, "c1ae_pbr.glb"), "C1AE_CenterHouse", (12.2, 7.1, 7.45),
        rotate_z_deg=0.0, auto_long_to_x=True
    )
    c1be_proto = import_component_clean(
        os.path.join(COMP, "c1be_pbr.glb"), "C1BE_Proto", (6.2, 5.9, 4.45),
        rotate_z_deg=90.0, auto_long_to_x=False
    )
    c2p_proto = import_component_clean(
        os.path.join(COMP, "c2p_pbr.glb"), "C2P_Proto", (3.25, 0.48, 1.25),
        rotate_z_deg=0.0, auto_long_to_x=True
    )

    # Measure C1-S exact top deck Z and stone end X
    deck_samples = [
        raycast_z([c1s], x, y, 4.50)
        for x in (-10.5, -8.0, -4.0, 0.0, 4.0, 8.0, 10.5)
        for y in (-1.6, 0.0, 1.6)
    ]
    deck_z = statistics.median(deck_samples)
    top_xs = [abs(v.co.x) for v in c1s.data.vertices if v.co.z > deck_z - 0.35]
    x_end_c1s = max(top_xs) if top_xs else 12.60

    # Seat C1-A-E flush on deck_z - 0.05
    c1ae.data.transform(Matrix.Translation((0.0, 0.0, deck_z - 0.05)))
    c1ae.data.update()
    c1ae_wall_xs = [abs(v.co.x) for v in c1ae.data.vertices if (deck_z + 0.30) < v.co.z < (deck_z + 2.20)]
    wall_hx_c1ae = max(c1ae_wall_xs) if c1ae_wall_xs else 4.65

    # Measure C1-B-E wall half-extents (before translation, z in [0.3, 2.2])
    c1be_wall_xs = [abs(v.co.x) for v in c1be_proto.data.vertices if 0.30 < v.co.z < 2.20]
    c1be_wall_ys = [abs(v.co.y) for v in c1be_proto.data.vertices if 0.30 < v.co.z < 2.20]
    wall_hx_c1be = max(c1be_wall_xs) if c1be_wall_xs else 2.65
    wall_hy_c1be = max(c1be_wall_ys) if c1be_wall_ys else 2.55

    # Place Left & Right C1-B-E wings tucked 14 cm flush into C1-A-E outer walls (zero gap!)
    wing_cx = wall_hx_c1ae + wall_hx_c1be - 0.14
    c1be_l = clone_obj_shared_mat(c1be_proto, "C1BE_Left")
    c1be_l.data.transform(Matrix.Translation((-wing_cx, 0.0, deck_z - 0.05)))
    c1be_r = clone_obj_shared_mat(c1be_proto, "C1BE_Right")
    c1be_r.data.transform(Matrix.Rotation(math.pi, 4, "Z"))
    c1be_r.data.transform(Matrix.Translation((+wing_cx, 0.0, deck_z - 0.05)))
    bpy.data.objects.remove(c1be_proto, do_unlink=True)

    # Compute exact approach apron span for 4x C2-P parapets
    x_outer_c1be = wing_cx + wall_hx_c1be
    x_inner = x_outer_c1be - 0.10
    x_outer = x_end_c1s - 0.04
    parapet_len = max(1.8, x_outer - x_inner)
    parapet_cx = 0.5 * (x_inner + x_outer)
    parapet_y = wall_hy_c1be - 0.08

    c2p_proto.data.transform(Matrix.Diagonal((parapet_len / 3.25, 1.0, 1.0, 1.0)))
    c2p_proto.data.update()

    parts = [c1s, c1ae, c1be_l, c1be_r]
    for sx_label, sx in (("L", -1.0), ("R", 1.0)):
        for sy_label, sy in (("F", -1.0), ("B", 1.0)):
            p = clone_obj_shared_mat(c2p_proto, f"C2P_{sx_label}_{sy_label}")
            if sx > 0:
                p.data.transform(Matrix.Rotation(math.pi, 4, "Z"))
            p.data.transform(Matrix.Translation((sx * parapet_cx, sy * parapet_y, deck_z - 0.04)))
            parts.append(p)
    bpy.data.objects.remove(c2p_proto, do_unlink=True)

    # Add 4 gentle beveled dressed-granite approach steps + cheek curbs at both ends (shared C1-S mat)
    stairs_obj = build_granite_approach_stairs(c1s, x_end_c1s, deck_z, parapet_y - 0.24)
    parts.append(stairs_obj)

    # Join into single unified asset with strictly 4 materials
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    bridge = bpy.context.view_layer.objects.active
    bridge.name = "B_COV_1_Twin_Covered"

    apply_clean_arch_normals(bridge, smooth_angle_deg=22.0, flat_deck_z=deck_z)

    bad_deck_normals = [
        (p.index, min(bridge.data.loops[li].normal.z for li in p.loop_indices))
        for p in bridge.data.polygons
        if p.material_index == 0
        and abs(p.center.x) > 9.5
        and abs(p.center.y) < 2.3
        and p.center.z > deck_z - 0.08
        and p.normal.z > 0.95
        and p.area > 0.15
        and min(bridge.data.loops[li].normal.z for li in p.loop_indices) < 0.995
    ]
    assert not bad_deck_normals, f"Slanted loop normals on flat deck: {bad_deck_normals[:5]}"

    tris = sum(len(p.vertices) - 2 for p in bridge.data.polygons)
    verts = len(bridge.data.vertices)
    mat_count = len(bridge.data.materials)
    xs = [v.co.x for v in bridge.data.vertices]
    ys = [v.co.y for v in bridge.data.vertices]
    zs = [v.co.z for v in bridge.data.vertices]
    bbox = (max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))
    print(
        f"ASSEMBLED B-COV-1: tris={tris}, verts={verts}, materials={mat_count}, "
        f"bbox=({bbox[0]:.2f},{bbox[1]:.2f},{bbox[2]:.2f}), deck_z={deck_z:.3f}, "
        f"wall_hx_c1ae={wall_hx_c1ae:.3f}, wall_hx_c1be={wall_hx_c1be:.3f}, "
        f"wing_cx={wing_cx:.3f}, parapet_len={parapet_len:.3f}, parapet_y={parapet_y:.3f}"
    )
    assert mat_count == 4, f"Expected strictly 4 shared materials, got {mat_count}"

    out_glb = os.path.join(ASSETS, "tsuma_009_bridge_twin_covered.glb")
    bpy.ops.object.select_all(action="DESELECT")
    bridge.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format="GLB",
        use_selection=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_yup=True,
    )
    print(f"EXPORTED {out_glb} ({os.path.getsize(out_glb):,} bytes)")

    # Studio renders in BOTH pbr and clay
    scene, cam, key_sun, top_area = setup_studio(28.0)

    # 1.85m crimson scale figure
    bpy.ops.mesh.primitive_cylinder_add(radius=0.22, depth=1.85, location=(-parapet_cx, 0.0, deck_z + 0.925))
    pillar_deck = bpy.context.active_object
    pmat = bpy.data.materials.new("CrimsonScale")
    pmat.use_nodes = True
    pmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.72, 0.14, 0.14, 1.0)
    pmat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.45
    pillar_deck.data.materials.append(pmat)

    bpy.ops.mesh.primitive_cylinder_add(radius=0.22, depth=1.85, location=(x_outer_c1be + 0.6, 0.0, deck_z + 0.925))
    pillar_portal = bpy.context.active_object
    pillar_portal.data.materials.append(pmat)

    orig_mats = list(bridge.data.materials)
    clay_mat = make_clay_mat()

    def point_at(loc, target, lens=45, ortho_scale=None):
        cam.location = Vector(loc)
        cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        if ortho_scale is not None:
            cam.data.type = "ORTHO"
            cam.data.ortho_scale = ortho_scale
        else:
            cam.data.type = "PERSP"
            cam.data.lens = lens

    views = [
        ("01_front_3q", (27.0, -28.5, 16.0), (0.0, 0.0, 4.6), 44, None, True, False),
        ("02_back_3q", (-27.0, 28.5, 16.0), (0.0, 0.0, 4.6), 44, None, True, False),
        ("03_side_elev", (0.0, -38.5, 5.8), (0.0, 0.0, 5.4), 52, None, True, False),
        ("04_end_portal", (21.5, 0.0, deck_z + 1.55), (0.0, 0.0, deck_z + 1.45), 55, None, False, True),
        ("05_shutter_roof_closeup", (3.6, -12.8, deck_z + 3.4), (2.2, -3.2, deck_z + 2.6), 54, None, False, False),
        ("06_parapet_seam_closeup", (-parapet_cx - 3.6, -parapet_y - 6.8, deck_z + 2.2), (-x_outer_c1be, -parapet_y, deck_z + 0.9), 52, None, False, False),
        ("07_top_down", (0.0, 0.0, 38.0), (0.0, 0.0, 5.0), 50, 31.5, False, False),
        ("08_approach_stairs_closeup", (19.6, -6.4, deck_z + 3.4), (12.8, 0.0, deck_z - 0.15), 50, None, False, False),
    ]

    for mode in ("pbr", "clay"):
        for slot_idx, orig_m in enumerate(orig_mats):
            bridge.material_slots[slot_idx].material = orig_m if mode == "pbr" else clay_mat

        for vname, loc, tgt, lens, oscale, show_deck_p, show_portal_p in views:
            pillar_deck.hide_render = not show_deck_p
            pillar_portal.hide_render = not show_portal_p
            if vname == "07_top_down":
                key_sun.data.use_shadow = False
                key_sun.data.energy = 1.6
                top_area.data.energy = 2600.0
                scene.render.resolution_x = 1600
                scene.render.resolution_y = 640
                cam.location = Vector((0.0, 0.0, 38.0))
                cam.rotation_euler = (0.0, 0.0, 0.0)
                cam.data.type = "ORTHO"
                cam.data.ortho_scale = 31.5
            else:
                key_sun.data.use_shadow = True
                key_sun.data.energy = 2.8
                top_area.data.energy = 0.0
                scene.render.resolution_x = 1280
                scene.render.resolution_y = 720
                point_at(loc, tgt, lens=lens, ortho_scale=oscale)
            scene.render.filepath = os.path.join(OUT_DIR, f"bcov1_{mode}_{vname}.png")
            bpy.ops.render.render(write_still=True)
            print(f"Rendered bcov1_{mode}_{vname}.png")


if __name__ == "__main__":
    render_individual_components()
    assemble_b_cov_1()
    print("G02 SET 1 ASSEMBLY & RENDERS COMPLETE")
