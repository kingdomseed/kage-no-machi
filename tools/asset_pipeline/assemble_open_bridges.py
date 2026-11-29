import bpy
import bmesh
import math
import os
import statistics
from mathutils import Matrix, Vector

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
COMP = os.path.join(ROOT, "tools/asset_pipeline/work/components")
ASSETS = os.path.join(ROOT, "assets/models")
OUT_DIR = "/tmp/tsuma_assembled_renders"
os.makedirs(OUT_DIR, exist_ok=True)


def import_component_clean(filepath, name, target_dims, rotate_long_to_x=True, flatten_bottom_frac=0.0):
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

    (x0, x1), (y0, y1), (z0, z1) = bounds(obj.data)
    sx, sy, sz = x1 - x0, y1 - y0, z1 - z0
    if rotate_long_to_x and sy > sx:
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

    if obj.data.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38.0))
    return obj


def clone_obj_shared_mat(src_obj, name):
    new_mesh = src_obj.data.copy()
    # Keep exact shared material datablocks (zero duplicate textures!)
    new_mesh.materials.clear()
    for m in src_obj.data.materials:
        new_mesh.materials.append(m)
    new_obj = bpy.data.objects.new(name, new_mesh)
    bpy.context.scene.collection.objects.link(new_obj)
    return new_obj


def trim_right_post(obj, keep_max_x):
    """Remove redundant right end-post faces on interior railing bays so posts never overlap."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    to_del = [f for f in bm.faces if f.calc_center_median().x > keep_max_x]
    bmesh.ops.delete(bm, geom=to_del, context="FACES")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def raycast_z(objs, x, y, fallback_z):
    best_z = None
    for o in objs:
        hit, loc, norm, _ = o.ray_cast(Vector((x, y, 20.0)), Vector((0.0, 0.0, -1.0)))
        if hit and norm.z > 0.2:
            if best_z is None or loc.z > best_z:
                best_z = loc.z
    return best_z if best_z is not None else fallback_z


def render_bridge_views(bridge_obj, prefix, total_len, end_deck_z, rail_y):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Base Contrast"

    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (0.62, 0.65, 0.69, 1.0)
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
        return lo

    key_sun = add_light("KeySun", "SUN", (20, -25, 35), (42, 12, 32), 2.8, (1.0, 0.97, 0.92))
    add_light("FillArea", "AREA", (-22, 20, 18), (58, 0, -140), 900.0, (0.85, 0.91, 1.0), size=14.0)
    add_light("RimArea", "AREA", (0, 26, 16), (62, 0, 180), 650.0, (1.0, 0.95, 0.88), size=16.0)
    top_area = add_light("TopEvenArea", "AREA", (0, 0, 32), (0, 0, 0), 0.0, (1.0, 0.99, 0.97), size=34.0)
    top_area.data.use_shadow = False

    bpy.ops.mesh.primitive_cylinder_add(radius=0.22, depth=1.85, location=(-total_len * 0.43, 0.0, end_deck_z + 0.925))
    pillar = bpy.context.active_object
    pmat = bpy.data.materials.new("CrimsonScale")
    pmat.use_nodes = True
    pmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.72, 0.14, 0.14, 1.0)
    pmat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.45
    pillar.data.materials.append(pmat)

    cam_d = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    scene.camera = cam

    def point_at(loc, target, lens=45):
        cam.location = Vector(loc)
        cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        cam.data.type = "PERSP"
        cam.data.lens = lens

    orig_mats = list(bridge_obj.data.materials)
    clay_mat = bpy.data.materials.new("StudioClay")
    clay_mat.use_nodes = True
    bsdf = clay_mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.64, 0.62, 0.59, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.62

    views = [
        ("01_front_3q", (total_len * 0.80, -total_len * 0.78, 12.2), (0.0, 0.0, 3.2), 45, True),
        ("02_back_3q", (-total_len * 0.80, total_len * 0.78, 12.2), (0.0, 0.0, 3.2), 45, True),
        ("03_side_elev", (0.0, -total_len * 1.15, 3.8), (0.0, 0.0, 3.2), 52, True),
        ("04_top_down", None, None, 50, False),
        ("05_seam_closeup", (-2.4, -rail_y - 7.8, end_deck_z + 2.2), (-2.0, -rail_y, end_deck_z + 1.0), 58, False),
    ]

    for mode in ("pbr", "clay"):
        for slot_idx, orig_m in enumerate(orig_mats):
            bridge_obj.material_slots[slot_idx].material = orig_m if mode == "pbr" else clay_mat

        for vname, loc, tgt, lens, show_pillar in views:
            pillar.hide_render = not show_pillar
            if vname == "04_top_down":
                key_sun.data.use_shadow = False
                key_sun.data.energy = 1.6
                top_area.data.energy = 2400.0
                scene.render.resolution_x = 1600
                scene.render.resolution_y = 640
                cam.location = Vector((0.0, 0.0, 34.0))
                cam.rotation_euler = (0.0, 0.0, 0.0)
                cam.data.type = "ORTHO"
                cam.data.ortho_scale = total_len + 2.2
            else:
                key_sun.data.use_shadow = True
                key_sun.data.energy = 2.8
                top_area.data.energy = 0.0
                scene.render.resolution_x = 1280
                scene.render.resolution_y = 720
                point_at(loc, tgt, lens=lens)
            scene.render.filepath = os.path.join(OUT_DIR, f"{prefix}_{mode}_{vname}.png")
            bpy.ops.render.render(write_still=True)


def assemble_b_open_2():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    # 1. Import 3 reusable components ONCE (only 3 materials total!)
    # B2-A: raw battered face is +X, width is Y
    abut_proto = import_component_clean(
        os.path.join(COMP, "b2a_pbr.glb"), "B2A_Proto", (4.00, 5.80, 3.55),
        rotate_long_to_x=False, flatten_bottom_frac=0.04
    )
    deck = import_component_clean(
        os.path.join(COMP, "b2b_pbr.glb"), "B2B_Deck", (20.80, 5.20, 5.25),
        rotate_long_to_x=True, flatten_bottom_frac=0.0
    )
    rail_proto = import_component_clean(
        os.path.join(COMP, "b2c_pbr.glb"), "B2C_RailProto", (4.10, 0.34, 1.25),
        rotate_long_to_x=True, flatten_bottom_frac=0.0
    )

    # Measure deck ends vs abutment top (~3.45 m) so ends seat flush and arch feet enter battered stone
    end_deck_z_raw = statistics.median([
        raycast_z([deck], sx * 9.4, y, 2.5) for sx in (-1.0, 1.0) for y in (-1.4, 0.0, 1.4)
    ])
    abut_top_z = statistics.median([
        raycast_z([abut_proto], x, y, 3.4) for x in (-1.2, 0.0, 0.8) for y in (-1.4, 0.0, 1.4)
    ])
    deck_z_shift = (abut_top_z + 0.12) - end_deck_z_raw
    deck.data.transform(Matrix.Translation((0.0, 0.0, deck_z_shift)))
    deck.data.update()
    print(f"B-OPEN-2: abut_top_z={abut_top_z:.3f}, end_deck_raw={end_deck_z_raw:.3f}, deck_z_shift={deck_z_shift:.3f}")

    # Place LEFT & RIGHT abutments at x = ±10.20 so timber arch feet anchor solidly into battered inner faces
    abut_l = clone_obj_shared_mat(abut_proto, "B2A_Left")
    abut_l.data.transform(Matrix.Translation((-10.20, 0.0, 0.0)))
    abut_r = clone_obj_shared_mat(abut_proto, "B2A_Right")
    abut_r.data.transform(Matrix.Rotation(math.pi, 4, "Z"))
    abut_r.data.transform(Matrix.Translation((10.20, 0.0, 0.0)))
    bpy.data.objects.remove(abut_proto, do_unlink=True)

    # Measure deck width near edges and inset railing cleanly inside outer fascia (~15 cm margin)
    deck_ys = [abs(v.co.y) for v in deck.data.vertices if v.co.z > abut_top_z - 0.2]
    rail_y = (max(deck_ys) if deck_ys else 2.60) - 0.36

    # Array 5 railing bays per side spanning x = -10.30 to +10.30 (step = 4.12 m)
    n_bays = 5
    x_start, x_end = -10.30, 10.30
    step = (x_end - x_start) / n_bays  # 4.12 m
    bay_len = step + 0.34              # 4.46 m (post center-to-center = step)
    scale_bay_x = bay_len / 4.10

    support_objs = [deck, abut_l, abut_r]
    parts = [abut_l, abut_r, deck]

    for side_sign in (-1.0, 1.0):
        y_pos = side_sign * rail_y
        for i in range(n_bays):
            xa = x_start + i * step
            xb = xa + step
            xm = 0.5 * (xa + xb)
            za = raycast_z(support_objs, xa, y_pos * 0.95, abut_top_z)
            zb = raycast_z(support_objs, xb, y_pos * 0.95, abut_top_z)
            z_mid = raycast_z(support_objs, xm, y_pos * 0.95, abut_top_z)
            zm = max(0.5 * (za + zb), z_mid + 0.02) - 0.015

            r = clone_obj_shared_mat(rail_proto, f"B2C_{'R' if side_sign > 0 else 'L'}_{i}")
            r.data.transform(Matrix.Diagonal((scale_bay_x, 1.0, 1.0, 1.0)))
            if i < n_bays - 1:
                trim_right_post(r, 0.5 * step - 0.13)
                for v in r.data.vertices:
                    if v.co.x > 0.5 * step - 0.40:
                        v.co.y *= 0.90
            slope = (zb - za) / step
            for v in r.data.vertices:
                v.co.z += v.co.x * slope
            y_offset = 0.005 if (i % 2 == 0) else -0.005
            r.data.transform(Matrix.Translation((xm, y_pos + y_offset, zm)))
            r.data.update()
            parts.append(r)

    bpy.data.objects.remove(rail_proto, do_unlink=True)

    # Join all parts into one unified multi-material mesh (3 materials total!)
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    bridge = bpy.context.view_layer.objects.active
    bridge.name = "tsuma_002_bridge_canal_arch"

    xs = [v.co.x for v in bridge.data.vertices]
    ys = [v.co.y for v in bridge.data.vertices]
    zs = [v.co.z for v in bridge.data.vertices]
    sx, sy, sz = max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)
    # Re-center X/Y and clamp min Z to 0
    bridge.data.transform(Matrix.Translation((-0.5 * (min(xs) + max(xs)), -0.5 * (min(ys) + max(ys)), -min(zs))))
    bridge.data.update()

    end_zs = [
        p.center.z for p in bridge.data.polygons
        if p.normal.z > 0.75 and 9.5 < abs(p.center.x) < 12.2 and abs(p.center.y) < 1.8 and p.center.z > 2.5
    ]
    end_deck_z = statistics.median(end_zs) if end_zs else 3.25
    tris = sum(len(p.vertices) - 2 for p in bridge.data.polygons)
    out_glb = os.path.join(ASSETS, "tsuma_002_bridge_canal_arch.glb")

    bpy.ops.object.select_all(action="DESELECT")
    bridge.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )
    print(f"B-OPEN-2 EXPORTED: {out_glb} ({os.path.getsize(out_glb)} bytes), bbox=({sx:.2f},{sy:.2f},{sz:.2f}), mats={len(bridge.data.materials)}, tris={tris}, endDeckZ={end_deck_z:.3f}")
    render_bridge_views(bridge, "b_open_2", sx, end_deck_z, rail_y)


def assemble_b_open_3():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    abut_proto = import_component_clean(
        os.path.join(COMP, "b2a_pbr.glb"), "B2A_Proto", (3.80, 5.80, 3.50),
        rotate_long_to_x=False, flatten_bottom_frac=0.04
    )
    deck = import_component_clean(
        os.path.join(COMP, "b3a_pbr.glb"), "B3A_Deck", (20.80, 5.30, 3.55),
        rotate_long_to_x=True, flatten_bottom_frac=0.0
    )
    rail_proto = import_component_clean(
        os.path.join(COMP, "b3b_pbr.glb"), "B3B_RailProto", (4.30, 0.36, 1.15),
        rotate_long_to_x=True, flatten_bottom_frac=0.0
    )

    # Align deck top ends flush with stone abutments (~3.25 m) while keeping pilings
    # cleanly separated (+8 cm) from B2-A's z=0.0 underwater bottom plane (zero coplanar overlap).
    abut_top_z = statistics.median([
        raycast_z([abut_proto], x, y, 3.2) for x in (-1.2, 0.0, 0.8) for y in (-1.4, 0.0, 1.4)
    ])
    end_deck_z_raw = statistics.median([
        raycast_z([deck], sx * 9.5, y, 3.2) for sx in (-1.0, 1.0) for y in (-1.4, 0.0, 1.4)
    ])
    z_scale = (abut_top_z - 0.04) / max(0.5, end_deck_z_raw)
    deck.data.transform(Matrix.Diagonal((1.0, 1.0, z_scale, 1.0)))
    for v in deck.data.vertices:
        if v.co.z < 0.10:
            v.co.z = 0.08
    deck.data.update()
    print(f"B-OPEN-3: abut_top_z={abut_top_z:.3f}, end_deck_raw={end_deck_z_raw:.3f}, z_scale={z_scale:.3f}")

    abut_l = clone_obj_shared_mat(abut_proto, "B2A_Left")
    abut_l.data.transform(Matrix.Translation((-11.50, 0.0, 0.0)))
    abut_r = clone_obj_shared_mat(abut_proto, "B2A_Right")
    abut_r.data.transform(Matrix.Rotation(math.pi, 4, "Z"))
    abut_r.data.transform(Matrix.Translation((11.50, 0.0, 0.0)))
    bpy.data.objects.remove(abut_proto, do_unlink=True)

    deck_ys = [abs(v.co.y) for v in deck.data.vertices if v.co.z > abut_top_z - 0.5]
    rail_y = (max(deck_ys) if deck_ys else 2.65) - 0.22

    n_bays = 5
    x_start, x_end = -10.50, 10.50
    step = (x_end - x_start) / n_bays  # 4.20 m
    bay_len = step + 0.46              # 4.66 m (post center-to-center = step)
    scale_bay_x = bay_len / 4.30

    support_objs = [deck, abut_l, abut_r]
    parts = [abut_l, abut_r, deck]

    for side_sign in (-1.0, 1.0):
        y_pos = side_sign * rail_y
        for i in range(n_bays):
            xa = x_start + i * step
            xb = xa + step
            za = raycast_z(support_objs, xa, y_pos * 0.90, abut_top_z)
            zb = raycast_z(support_objs, xb, y_pos * 0.90, abut_top_z)
            xm = 0.5 * (xa + xb)
            zm = 0.5 * (za + zb) - 0.04

            r = clone_obj_shared_mat(rail_proto, f"B3B_{'R' if side_sign > 0 else 'L'}_{i}")
            r.data.transform(Matrix.Diagonal((scale_bay_x, 1.0, 1.0, 1.0)))
            if i < n_bays - 1:
                # Delete the entire right bollard post + rope cleanly, then extend remaining rails
                # 6 cm into the next bay's left bollard post (anchored at left post center -0.5*step).
                trim_right_post(r, 0.5 * bay_len - 0.50)
                pivot_x = -0.5 * step
                stretch = (step - 0.14) / (step - 0.27)
                for v in r.data.vertices:
                    if v.co.x > pivot_x + 0.25:
                        v.co.x = pivot_x + (v.co.x - pivot_x) * stretch
            slope = (zb - za) / step
            for v in r.data.vertices:
                v.co.z += v.co.x * slope
            r.data.transform(Matrix.Translation((xm, y_pos, zm)))
            r.data.update()
            parts.append(r)

    bpy.data.objects.remove(rail_proto, do_unlink=True)

    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    bridge = bpy.context.view_layer.objects.active
    bridge.name = "tsuma_008_bridge_harbor_footbridge"

    xs = [v.co.x for v in bridge.data.vertices]
    ys = [v.co.y for v in bridge.data.vertices]
    zs = [v.co.z for v in bridge.data.vertices]
    sx, sy, sz = max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)
    bridge.data.transform(Matrix.Translation((-0.5 * (min(xs) + max(xs)), -0.5 * (min(ys) + max(ys)), -min(zs))))
    bridge.data.update()

    end_zs = [
        p.center.z for p in bridge.data.polygons
        if p.normal.z > 0.75 and 10.2 < abs(p.center.x) < 13.0 and abs(p.center.y) < 1.8 and p.center.z > 2.5
    ]
    end_deck_z = statistics.median(end_zs) if end_zs else 3.25
    tris = sum(len(p.vertices) - 2 for p in bridge.data.polygons)
    out_glb = os.path.join(ASSETS, "tsuma_008_bridge_harbor_footbridge.glb")

    bpy.ops.object.select_all(action="DESELECT")
    bridge.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )
    print(f"B-OPEN-3 EXPORTED: {out_glb} ({os.path.getsize(out_glb)} bytes), bbox=({sx:.2f},{sy:.2f},{sz:.2f}), mats={len(bridge.data.materials)}, tris={tris}, endDeckZ={end_deck_z:.3f}")
    render_bridge_views(bridge, "b_open_3", sx, end_deck_z, rail_y)


if __name__ == "__main__":
    assemble_b_open_2()
    assemble_b_open_3()
    print("ALL ASSEMBLIES COMPLETE")
