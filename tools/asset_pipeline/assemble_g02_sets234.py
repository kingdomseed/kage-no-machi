import bpy
import bmesh
from collections import deque
import math
import os
import statistics
import sys
from mathutils import Matrix, Vector

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
COMP = os.path.join(ROOT, "tools/asset_pipeline/work/components_g02")
ASSETS = os.path.join(ROOT, "assets/models")
OUT_DIR = "/tmp/tsuma_g02_sets234_renders"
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
            if p.normal.z > 0.93 and p.center.z > flat_deck_z - 0.28:
                p.use_smooth = False
        obj.data.update()
    mod = obj.modifiers.new("WN", "WEIGHTED_NORMAL")
    mod.mode = "FACE_AREA"
    mod.weight = 50
    mod.keep_sharp = True
    bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.data.update()


def remove_small_loose_islands(obj, min_face_frac=0.02):
    """Strip genuinely floating spatially disconnected mesh crumbs without
    breaking UV seams (Tripo PBR GLBs split vertices along UV seams)."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    # Build spatial adjacency via quantized vertex coordinates (1 mm grid)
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
    print(f"CLEANUP {obj.name}: stripped {len(to_del)}/{total_faces} spatially loose faces across {len(islands)} spatial islands (largest={largest})")
    return len(to_del)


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


def make_beveled_prism_mesh(name, prisms_uv, mat):
    """prisms_uv: list of (pts8, bevel_amt, (u0, u1, v0, v1), block_idx)."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    for pts8, bevel_amt, (u_min, u_max, v_min, v_max), block_idx in prisms_uv:
        sub = bmesh.new()
        vs = [sub.verts.new(p) for p in pts8]
        for q in (
            (0, 3, 2, 1),
            (4, 5, 6, 7),
            (0, 1, 5, 4),
            (1, 2, 6, 5),
            (2, 3, 7, 6),
            (3, 0, 4, 7),
        ):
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

    mesh = bpy.data.meshes.new(name + "Mesh")
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def sample_wood_uv_patch(obj, center_pt, radius=0.55):
    """Sample median UV of faces near center_pt so procedural axle timber matches C4-W seamlessly."""
    uv_layer = obj.data.uv_layers.active
    if uv_layer is None:
        return (0.45, 0.55, 0.45, 0.55)
    us, vs = [], []
    for p in obj.data.polygons:
        if (p.center - center_pt).length < radius:
            for li in p.loop_indices:
                uv = uv_layer.data[li].uv
                us.append(uv.x)
                vs.append(uv.y)
    if not us:
        for p in obj.data.polygons:
            for li in p.loop_indices:
                uv = uv_layer.data[li].uv
                us.append(uv.x)
                vs.append(uv.y)
    cu = statistics.median(us)
    cv = statistics.median(vs)
    pad = 0.008
    return (max(0.01, cu - pad), min(0.99, cu + pad), max(0.01, cv - pad), min(0.99, cv + pad))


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


def verify_flat_deck_normals(bridge, deck_z, min_abs_x=0.0):
    bad = [
        (p.index, min(bridge.data.loops[li].normal.dot(p.normal) for li in p.loop_indices))
        for p in bridge.data.polygons
        if p.material_index == 0
        and abs(p.center.x) >= min_abs_x
        and abs(p.center.y) < 2.6
        and p.center.z > deck_z - 0.10
        and p.normal.z > 0.95
        and p.area > 0.15
        and min(bridge.data.loops[li].normal.dot(p.normal) for li in p.loop_indices) < 0.995
    ]
    assert not bad, f"Slanted loop normals on flat deck of {bridge.name}: {bad[:5]}"


def render_bridge_views(bridge, prefix, deck_z, views, pillar_positions, top_ortho_scale=35.0):
    scene, cam, key_sun, top_area = setup_studio(32.0)

    pmat = bpy.data.materials.new("CrimsonScale")
    pmat.use_nodes = True
    pmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.72, 0.14, 0.14, 1.0)
    pmat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.45

    pillars = {}
    for pname, ploc in pillar_positions.items():
        bpy.ops.mesh.primitive_cylinder_add(radius=0.22, depth=1.85, location=ploc)
        p = bpy.context.active_object
        p.name = f"Scale_{pname}"
        p.data.materials.append(pmat)
        pillars[pname] = p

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

    for mode in ("pbr", "clay"):
        for slot_idx, orig_m in enumerate(orig_mats):
            bridge.material_slots[slot_idx].material = orig_m if mode == "pbr" else clay_mat

        for vname, loc, tgt, lens, oscale, active_pillars in views:
            for pname, p in pillars.items():
                p.hide_render = pname not in active_pillars
            if vname == "06_top_down":
                key_sun.data.use_shadow = False
                key_sun.data.energy = 1.6
                top_area.data.energy = 2600.0
                scene.render.resolution_x = 1600
                scene.render.resolution_y = 640
                cam.location = Vector((0.0, 0.0, 42.0))
                cam.rotation_euler = (0.0, 0.0, 0.0)
                cam.data.type = "ORTHO"
                cam.data.ortho_scale = top_ortho_scale
            else:
                key_sun.data.use_shadow = True
                key_sun.data.energy = 2.8
                top_area.data.energy = 0.0
                scene.render.resolution_x = 1280
                scene.render.resolution_y = 720
                point_at(loc, tgt, lens=lens, ortho_scale=oscale)
            scene.render.filepath = os.path.join(OUT_DIR, f"{prefix}_{mode}_{vname}.png")
            bpy.ops.render.render(write_still=True)
            print(f"Rendered {prefix}_{mode}_{vname}.png")


def export_glb(obj, out_glb):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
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


def render_individual_components():
    specs = [
        ("c2ae", (16.0, 7.6, 7.80), 0.0, True),
        ("c2e", (4.2, 6.8, 2.10), 0.0, False),
        ("c3a", (27.0, 7.0, 6.20), 0.0, True),
        ("c3b", (21.5, 7.2, 6.20), 0.0, True),
        ("c4a", (30.5, 7.8, 6.20), 0.0, True),
        ("c4be", (22.0, 8.2, 8.20), 0.0, True),
        ("c4w", (2.0, 6.2, 6.20), 0.0, False),
    ]
    for code, dims, rot_z, auto_x in specs:
        for mode in ("clay", "pbr"):
            glb = os.path.join(COMP, f"{code}_{mode}.glb")
            bpy.ops.wm.read_factory_settings(use_empty=True)
            obj = import_component_clean(glb, f"Comp_{code}", dims, rotate_z_deg=rot_z, auto_long_to_x=auto_x)
            if code == "c2e":
                remove_small_loose_islands(obj, min_face_frac=0.02)
            if mode == "clay":
                cm = make_clay_mat()
                obj.data.materials.clear()
                obj.data.materials.append(cm)
            tx, ty, tz = dims
            dist = max(tx, ty * 1.4, tz * 1.8)
            scene, cam, _, _ = setup_studio(dist)
            scene.render.resolution_x = 960
            scene.render.resolution_y = 600
            if code == "c4w":
                cam_loc = Vector((9.5, -6.5, tz * 0.72))
            elif code == "c2e":
                cam_loc = Vector((8.2, -6.8, tz * 1.85))
            elif tx > 15.0:
                cam_loc = Vector((tx * 0.78, -tx * 0.96, tz * 1.75))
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


def assemble_b_cov_2():
    bpy.ops.wm.read_factory_settings(use_empty=True)

    c1s = import_component_clean(
        os.path.join(COMP, "c1s_pbr.glb"), "C1S_Substructure", (25.8, 6.5, 4.60),
        rotate_z_deg=0.0, auto_long_to_x=True, flatten_bottom_frac=0.03
    )
    c2ae = import_component_clean(
        os.path.join(COMP, "c2ae_pbr.glb"), "C2AE_CraneHouse", (16.0, 7.6, 7.80),
        rotate_z_deg=0.0, auto_long_to_x=True
    )
    c2p_proto = import_component_clean(
        os.path.join(COMP, "c2p_pbr.glb"), "C2P_Proto", (4.6, 0.48, 1.25),
        rotate_z_deg=0.0, auto_long_to_x=True
    )
    c2e_proto = import_component_clean(
        os.path.join(COMP, "c2e_pbr.glb"), "C2E_Proto", (4.2, 7.6, 2.15),
        rotate_z_deg=0.0, auto_long_to_x=False
    )
    remove_small_loose_islands(c2e_proto, min_face_frac=0.02)

    deck_samples = [
        raycast_z([c1s], x, y, 4.55)
        for x in (-10.5, -8.0, -4.0, 0.0, 4.0, 8.0, 10.5)
        for y in (-1.6, 0.0, 1.6)
    ]
    deck_z = statistics.median(deck_samples)
    top_xs = [abs(v.co.x) for v in c1s.data.vertices if v.co.z > deck_z - 0.35]
    x_end_c1s = max(top_xs) if top_xs else 12.60

    c2ae.data.transform(Matrix.Translation((0.0, 0.0, deck_z - 0.05)))
    c2ae.data.update()
    c2ae_wall_xs = [abs(v.co.x) for v in c2ae.data.vertices if (deck_z + 0.30) < v.co.z < (deck_z + 2.20)]
    c2ae_wall_ys = [abs(v.co.y) for v in c2ae.data.vertices if (deck_z + 0.30) < v.co.z < (deck_z + 2.20)]
    wall_hx = max(c2ae_wall_xs) if c2ae_wall_xs else 6.40
    wall_hy = max(c2ae_wall_ys) if c2ae_wall_ys else 2.65

    x_inner = wall_hx - 0.12
    x_outer = x_end_c1s - 0.04
    parapet_len = max(2.2, x_outer - x_inner)
    parapet_cx = 0.5 * (x_inner + x_outer)
    parapet_y = min(wall_hy - 0.08, 2.55)
    c2p_proto.data.transform(Matrix.Diagonal((parapet_len / 4.6, 1.0, 1.0, 1.0)))
    c2p_proto.data.update()

    parts = [c1s, c2ae]
    for sx_label, sx in (("L", -1.0), ("R", 1.0)):
        for sy_label, sy in (("F", -1.0), ("B", 1.0)):
            p = clone_obj_shared_mat(c2p_proto, f"C2P_{sx_label}_{sy_label}")
            if sx > 0:
                p.data.transform(Matrix.Rotation(math.pi, 4, "Z"))
            p.data.transform(Matrix.Translation((sx * parapet_cx, sy * parapet_y, deck_z - 0.04)))
            parts.append(p)
    bpy.data.objects.remove(c2p_proto, do_unlink=True)

    # Align C2-E v2 flared approach stairs (native: -X flat back, +X descending stairs)
    c2e_xs = [v.co.x for v in c2e_proto.data.vertices]
    c2e_min_x, c2e_max_x = min(c2e_xs), max(c2e_xs)
    c2e_top_samples = [
        raycast_z([c2e_proto], x, y, 1.55)
        for x in (c2e_min_x + 0.35, c2e_min_x + 0.55)
        for y in (-0.8, 0.0, 0.8)
    ]
    c2e_top_z = statistics.median(c2e_top_samples)
    x_shift_r = (x_end_c1s - 0.25) - c2e_min_x
    z_shift = deck_z - c2e_top_z

    c2e_r = clone_obj_shared_mat(c2e_proto, "C2E_Right")
    c2e_r.data.transform(Matrix.Translation((x_shift_r, 0.0, z_shift)))
    c2e_l = clone_obj_shared_mat(c2e_proto, "C2E_Left")
    c2e_l.data.transform(Matrix.Translation((x_shift_r, 0.0, z_shift)))
    c2e_l.data.transform(Matrix.Rotation(math.pi, 4, "Z"))
    bpy.data.objects.remove(c2e_proto, do_unlink=True)
    parts.extend([c2e_l, c2e_r])

    # Recessed curved-contour granite plinth under each C2-E down to z = 0.0 (shared C1-S mat)
    if z_shift > 0.05:
        granite_uv = (0.222, 0.268, 0.582, 0.628)
        plinth_prisms = []
        z_pl_top = z_shift + 0.02
        # Sample C2-E_Right's actual concave max(|y|) along 5 X stations and shrink inward 0.18 m
        r_verts = [(v.co.x, abs(v.co.y), v.co.z) for v in c2e_r.data.vertices]
        x_lo = x_end_c1s - 0.30
        x_hi = max(vx for vx, _, _ in r_verts) - 0.14
        n_seg = 4
        stations = []
        for s_i in range(n_seg + 1):
            tx = x_lo + (x_hi - x_lo) * (s_i / n_seg)
            band = [vy for vx, vy, vz in r_verts if abs(vx - tx) < 0.60 and vz < z_shift + 0.85]
            hy = max(1.90, (max(band) if band else 2.20) - 0.18)
            stations.append((tx, hy))
        block_i = 0
        for sign in (-1.0, 1.0):
            for s_i in range(n_seg):
                xa, hya = stations[s_i]
                xb, hyb = stations[s_i + 1]
                pts8 = [
                    (sign * xa, -hya, 0.0),
                    (sign * xb, -hyb, 0.0),
                    (sign * xb, hyb, 0.0),
                    (sign * xa, hya, 0.0),
                    (sign * xa, -hya, z_pl_top),
                    (sign * xb, -hyb, z_pl_top),
                    (sign * xb, hyb, z_pl_top),
                    (sign * xa, hya, z_pl_top),
                ]
                plinth_prisms.append((pts8, 0.012, granite_uv, block_i))
                block_i += 1
        plinth_obj = make_beveled_prism_mesh("C2E_GranitePlinths", plinth_prisms, c1s.data.materials[0])
        parts.append(plinth_obj)

    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    bridge = bpy.context.view_layer.objects.active
    bridge.name = "B_COV_2_Central_Covered"

    apply_clean_arch_normals(bridge, smooth_angle_deg=22.0, flat_deck_z=deck_z)
    verify_flat_deck_normals(bridge, deck_z, min_abs_x=7.0)

    tris = sum(len(p.vertices) - 2 for p in bridge.data.polygons)
    verts = len(bridge.data.vertices)
    mat_count = len(bridge.data.materials)
    xs = [v.co.x for v in bridge.data.vertices]
    ys = [v.co.y for v in bridge.data.vertices]
    zs = [v.co.z for v in bridge.data.vertices]
    bbox = (max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))
    print(
        f"ASSEMBLED B-COV-2: tris={tris}, verts={verts}, materials={mat_count}, "
        f"bbox=({bbox[0]:.2f},{bbox[1]:.2f},{bbox[2]:.2f}), deck_z={deck_z:.3f}, "
        f"wall_hx={wall_hx:.3f}, parapet_len={parapet_len:.3f}, c2e_top_z={c2e_top_z:.3f}, z_shift={z_shift:.3f}"
    )
    assert mat_count == 4, f"Expected strictly 4 shared materials for B-COV-2, got {mat_count}"
    export_glb(bridge, os.path.join(ASSETS, "tsuma_011_bridge_central_covered.glb"))

    views = [
        ("01_front_3q", (29.0, -31.0, 17.0), (0.0, 0.0, 4.8), 44, None, {"deck"}),
        ("02_back_3q", (-29.0, 31.0, 17.0), (0.0, 0.0, 4.8), 44, None, {"deck"}),
        ("03_side_elev", (0.0, -42.0, 6.2), (0.0, 0.0, 5.6), 52, None, {"deck"}),
        ("04_end_portal", (24.5, 0.0, deck_z + 1.65), (0.0, 0.0, deck_z + 1.35), 52, None, {"portal"}),
        ("05_closeup", (20.8, -8.5, deck_z + 3.4), (13.4, 0.0, deck_z - 0.1), 50, None, {"portal"}),
        ("06_top_down", (0.0, 0.0, 42.0), (0.0, 0.0, 5.0), 50, 36.0, set()),
    ]
    pillars = {
        "deck": (-parapet_cx, 0.0, deck_z + 0.925),
        "portal": (x_end_c1s - 1.2, 0.0, deck_z + 0.925),
    }
    render_bridge_views(bridge, "bcov2", deck_z, views, pillars, top_ortho_scale=36.0)


def assemble_b_cov_3():
    bpy.ops.wm.read_factory_settings(use_empty=True)

    c3a = import_component_clean(
        os.path.join(COMP, "c3a_pbr.glb"), "C3A_WideArchSub", (27.0, 7.0, 6.20),
        rotate_z_deg=0.0, auto_long_to_x=True, flatten_bottom_frac=0.03
    )
    c3b = import_component_clean(
        os.path.join(COMP, "c3b_pbr.glb"), "C3B_BridgeHouse", (21.5, 7.2, 6.85),
        rotate_z_deg=0.0, auto_long_to_x=True
    )
    c2p_proto = import_component_clean(
        os.path.join(COMP, "c2p_pbr.glb"), "C2P_Proto", (3.2, 0.48, 1.25),
        rotate_z_deg=0.0, auto_long_to_x=True
    )

    deck_samples = [
        raycast_z([c3a], x, y, 6.05)
        for x in (-11.0, -8.0, -4.0, 0.0, 4.0, 8.0, 11.0)
        for y in (-1.6, 0.0, 1.6)
    ]
    deck_z = statistics.median(deck_samples)
    top_xs = [abs(v.co.x) for v in c3a.data.vertices if v.co.z > deck_z - 0.35]
    x_end_c3a = max(top_xs) if top_xs else 13.40

    c3b.data.transform(Matrix.Translation((0.0, 0.0, deck_z - 0.06)))
    c3b.data.update()
    c3b_wall_xs = [abs(v.co.x) for v in c3b.data.vertices if (deck_z + 0.35) < v.co.z < (deck_z + 2.40)]
    c3b_wall_ys = [abs(v.co.y) for v in c3b.data.vertices if (deck_z + 0.35) < v.co.z < (deck_z + 2.40)]
    wall_hx = max(c3b_wall_xs) if c3b_wall_xs else 9.60
    wall_hy = max(c3b_wall_ys) if c3b_wall_ys else 2.85

    x_inner = wall_hx - 0.12
    x_outer = x_end_c3a - 0.08
    parapet_len = max(1.6, x_outer - x_inner)
    parapet_cx = 0.5 * (x_inner + x_outer)
    parapet_y = min(wall_hy - 0.08, 2.75)
    c2p_proto.data.transform(Matrix.Diagonal((parapet_len / 3.2, 1.0, 1.0, 1.0)))
    c2p_proto.data.update()

    parts = [c3a, c3b]
    for sx_label, sx in (("L", -1.0), ("R", 1.0)):
        for sy_label, sy in (("F", -1.0), ("B", 1.0)):
            p = clone_obj_shared_mat(c2p_proto, f"C2P_{sx_label}_{sy_label}")
            if sx > 0:
                p.data.transform(Matrix.Rotation(math.pi, 4, "Z"))
            p.data.transform(Matrix.Translation((sx * parapet_cx, sy * parapet_y, deck_z - 0.04)))
            parts.append(p)
    bpy.data.objects.remove(c2p_proto, do_unlink=True)

    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    bridge = bpy.context.view_layer.objects.active
    bridge.name = "B_COV_3_East_Covered_Arch"

    apply_clean_arch_normals(bridge, smooth_angle_deg=22.0, flat_deck_z=deck_z)
    verify_flat_deck_normals(bridge, deck_z, min_abs_x=9.5)

    tris = sum(len(p.vertices) - 2 for p in bridge.data.polygons)
    verts = len(bridge.data.vertices)
    mat_count = len(bridge.data.materials)
    xs = [v.co.x for v in bridge.data.vertices]
    ys = [v.co.y for v in bridge.data.vertices]
    zs = [v.co.z for v in bridge.data.vertices]
    bbox = (max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))
    print(
        f"ASSEMBLED B-COV-3: tris={tris}, verts={verts}, materials={mat_count}, "
        f"bbox=({bbox[0]:.2f},{bbox[1]:.2f},{bbox[2]:.2f}), deck_z={deck_z:.3f}, "
        f"wall_hx={wall_hx:.3f}, parapet_len={parapet_len:.3f}, parapet_y={parapet_y:.3f}"
    )
    assert mat_count == 3, f"Expected strictly 3 shared materials for B-COV-3, got {mat_count}"
    export_glb(bridge, os.path.join(ASSETS, "tsuma_012_bridge_east_covered_arch.glb"))

    views = [
        ("01_front_3q", (27.5, -29.5, 17.5), (0.0, 0.0, 5.8), 44, None, {"deck"}),
        ("02_back_3q", (-27.5, 29.5, 17.5), (0.0, 0.0, 5.8), 44, None, {"deck"}),
        ("03_side_elev", (0.0, -40.0, 6.4), (0.0, 0.0, 6.0), 52, None, {"deck"}),
        ("04_end_portal", (22.5, 0.0, deck_z + 1.65), (0.0, 0.0, deck_z + 1.45), 52, None, {"portal"}),
        ("05_closeup", (5.5, -14.0, deck_z + 2.8), (2.5, -3.2, deck_z + 1.8), 52, None, set()),
        ("06_top_down", (0.0, 0.0, 42.0), (0.0, 0.0, 6.0), 50, 31.0, set()),
    ]
    pillars = {
        "deck": (-parapet_cx, 0.0, deck_z + 0.925),
        "portal": (parapet_cx, 0.0, deck_z + 0.925),
    }
    render_bridge_views(bridge, "bcov3", deck_z, views, pillars, top_ortho_scale=31.0)


def assemble_b_cov_4():
    bpy.ops.wm.read_factory_settings(use_empty=True)

    c4a = import_component_clean(
        os.path.join(COMP, "c4a_pbr.glb"), "C4A_MillBridgeSub", (30.5, 7.8, 6.20),
        rotate_z_deg=0.0, auto_long_to_x=True, flatten_bottom_frac=0.03
    )
    c4be = import_component_clean(
        os.path.join(COMP, "c4be_pbr.glb"), "C4BE_MillHouse", (22.0, 8.2, 8.20),
        rotate_z_deg=0.0, auto_long_to_x=True
    )
    c4w = import_component_clean(
        os.path.join(COMP, "c4w_pbr.glb"), "C4W_Waterwheel", (2.0, 6.2, 6.20),
        rotate_z_deg=0.0, auto_long_to_x=False
    )
    c2p_proto = import_component_clean(
        os.path.join(COMP, "c2p_pbr.glb"), "C2P_Proto", (4.6, 0.48, 1.25),
        rotate_z_deg=0.0, auto_long_to_x=True
    )

    # Measure C4-A deck Z and SE (+X) / NW (-X) stone extents
    deck_samples = [
        raycast_z([c4a], x, y, 6.05)
        for x in (-12.0, -8.0, -4.0, 0.0, 4.0, 8.0, 12.0)
        for y in (-1.8, 0.0, 1.8)
    ]
    deck_z = statistics.median(deck_samples)
    top_xs_pos = [v.co.x for v in c4a.data.vertices if v.co.z > deck_z - 0.40 and v.co.x > 0]
    top_xs_neg = [v.co.x for v in c4a.data.vertices if v.co.z > deck_z - 0.40 and v.co.x < 0]
    x_end_se = max(top_xs_pos) if top_xs_pos else 15.10
    x_end_nw = min(top_xs_neg) if top_xs_neg else -15.10
    x_pier_se_max = max(v.co.x for v in c4a.data.vertices if abs(v.co.y) < 3.2)

    # Measure C4-B-E wall half-extents (before shifting)
    c4be_wall_xs = [abs(v.co.x) for v in c4be.data.vertices if 0.35 < v.co.z < 2.60]
    c4be_wall_ys = [abs(v.co.y) for v in c4be.data.vertices if 0.35 < v.co.z < 2.60]
    wall_hx = max(c4be_wall_xs) if c4be_wall_xs else 9.80
    wall_hy = max(c4be_wall_ys) if c4be_wall_ys else 3.15

    # Shift C4-B-E toward SE (+X) so its SE gable wall sits right above SE pier
    x_se_gable_target = x_end_se - 0.70
    x_house_cx = x_se_gable_target - wall_hx
    c4be.data.transform(Matrix.Translation((x_house_cx, 0.0, deck_z - 0.06)))
    c4be.data.update()
    x_nw_wall = x_house_cx - wall_hx
    x_se_wall = x_house_cx + wall_hx

    # NW (-X) solid gap-free C2-P parapets
    x_p_outer = x_end_nw + 0.08
    x_p_inner = x_nw_wall + 0.14
    parapet_len = max(2.0, x_p_inner - x_p_outer)
    parapet_cx = 0.5 * (x_p_outer + x_p_inner)
    parapet_y = min(wall_hy - 0.08, 3.10)
    c2p_proto.data.transform(Matrix.Diagonal((parapet_len / 4.6, 1.0, 1.0, 1.0)))
    c2p_proto.data.update()

    parts = [c4a, c4be]
    for sy_label, sy in (("F", -1.0), ("B", 1.0)):
        p = clone_obj_shared_mat(c2p_proto, f"C2P_NW_{sy_label}")
        p.data.transform(Matrix.Translation((parapet_cx, sy * parapet_y, deck_z - 0.04)))
        parts.append(p)
    bpy.data.objects.remove(c2p_proto, do_unlink=True)

    # Orient C4-W waterwheel so protruding hub/shaft faces -X (into SE gable wall) and crisp outer face faces +X
    hub_xs = [v.co.x for v in c4w.data.vertices if abs(v.co.y) < 0.70 and abs(v.co.z - 3.10) < 0.70]
    if hub_xs and abs(max(hub_xs)) > abs(min(hub_xs)) + 0.05:
        c4w.data.transform(Matrix.Rotation(math.pi, 4, "Z"))
        c4w.data.update()
        print("C4-W rotated 180 deg around Z so axle stub faces -X (into SE gable)")

    # Mount C4-W on SE (+X) end face facing outward at exact Tsuma waterline height
    # (z_bottom=1.75, z_center=4.85, z_top=7.95 -> bottom ~31% dips into y=0 harbor water!)
    x_wheel = max(x_pier_se_max, x_end_se) + 0.92
    z_wheel_bottom = 1.75
    z_wheel_center = z_wheel_bottom + 3.10  # 4.85 m
    c4w.data.transform(Matrix.Translation((x_wheel, 0.0, z_wheel_bottom)))
    c4w.data.update()
    parts.append(c4w)

    # Clean beveled horizontal cedar drive shaft anchored into SE stone pier (shared C4-W mat, 0 extra mats)
    wood_uv = sample_wood_uv_patch(c4w, Vector((x_wheel, 0.0, z_wheel_center)), radius=0.80)
    ax_x0 = x_end_se - 0.80
    ax_x1 = x_wheel + 0.15
    ah = 0.21
    axle_prisms = [(
        [
            (ax_x0, -ah, z_wheel_center - ah),
            (ax_x1, -ah, z_wheel_center - ah),
            (ax_x1, ah, z_wheel_center - ah),
            (ax_x0, ah, z_wheel_center - ah),
            (ax_x0, -ah, z_wheel_center + ah),
            (ax_x1, -ah, z_wheel_center + ah),
            (ax_x1, ah, z_wheel_center + ah),
            (ax_x0, ah, z_wheel_center + ah),
        ],
        0.035,
        wood_uv,
        0,
    )]
    axle_obj = make_beveled_prism_mesh("C4W_AxleShaft", axle_prisms, c4w.data.materials[0])
    parts.append(axle_obj)

    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    bridge = bpy.context.view_layer.objects.active
    bridge.name = "B_COV_4_Waterwheel_Bridge"

    apply_clean_arch_normals(bridge, smooth_angle_deg=22.0, flat_deck_z=deck_z)
    verify_flat_deck_normals(bridge, deck_z, min_abs_x=10.5)

    tris = sum(len(p.vertices) - 2 for p in bridge.data.polygons)
    verts = len(bridge.data.vertices)
    mat_count = len(bridge.data.materials)
    xs = [v.co.x for v in bridge.data.vertices]
    ys = [v.co.y for v in bridge.data.vertices]
    zs = [v.co.z for v in bridge.data.vertices]
    bbox = (max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))
    print(
        f"ASSEMBLED B-COV-4: tris={tris}, verts={verts}, materials={mat_count}, "
        f"bbox=({bbox[0]:.2f},{bbox[1]:.2f},{bbox[2]:.2f}), deck_z={deck_z:.3f}, "
        f"x_house_cx={x_house_cx:.3f}, x_se_wall={x_se_wall:.3f}, x_pier_se_max={x_pier_se_max:.3f}, "
        f"x_wheel={x_wheel:.3f}, z_wheel_center={z_wheel_center:.3f}, parapet_len={parapet_len:.3f}"
    )
    assert mat_count == 4, f"Expected strictly 4 shared materials for B-COV-4, got {mat_count}"
    export_glb(bridge, os.path.join(ASSETS, "tsuma_013_bridge_waterwheel.glb"))

    views = [
        ("01_front_3q", (32.0, -30.0, 17.5), (2.0, 0.0, 6.2), 44, None, {"deck"}),
        ("02_back_3q", (-31.0, 30.0, 17.5), (0.0, 0.0, 6.2), 44, None, {"deck"}),
        ("03_side_elev", (1.0, -45.0, 6.8), (1.0, 0.0, 6.5), 50, None, {"deck"}),
        ("04_se_waterwheel_end", (x_wheel + 13.5, -5.5, 6.2), (x_wheel - 1.5, 0.0, 4.4), 48, None, set()),
        ("05_closeup", (x_wheel + 8.5, -10.5, 6.8), (x_wheel - 0.5, 0.0, 4.2), 50, None, set()),
        ("06_top_down", (0.0, 0.0, 46.0), (1.0, 0.0, 6.0), 50, 38.0, set()),
    ]
    pillars = {
        "deck": (parapet_cx, 0.0, deck_z + 0.925),
    }
    render_bridge_views(bridge, "bcov4", deck_z, views, pillars, top_ortho_scale=38.0)


def main():
    only = set(sys.argv[sys.argv.index("--") + 1 :]) if "--" in sys.argv else None
    if not only or "comps" in only:
        render_individual_components()
    if not only or "bcov2" in only:
        assemble_b_cov_2()
    if not only or "bcov3" in only:
        assemble_b_cov_3()
    if not only or "bcov4" in only:
        assemble_b_cov_4()
    print("G02 SETS 2-4 ASSEMBLY & RENDERS COMPLETE")


if __name__ == "__main__":
    main()
