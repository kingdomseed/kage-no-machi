import bpy
import math
import os
import statistics
import sys
from mathutils import Matrix, Vector

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
sys.path.insert(0, os.path.join(ROOT, "tools/asset_pipeline"))
import assemble_g02_sets234 as g2

COMP = g2.COMP
VAR_GLB = os.path.join(ROOT, "tools/asset_pipeline/work/variants_g02")
OUT_DIR = "/tmp/tsuma_g02_variants_renders"
os.makedirs(VAR_GLB, exist_ok=True)
os.makedirs(OUT_DIR, exist_ok=True)
g2.OUT_DIR = OUT_DIR


def render_variant_components():
    specs = [
        ("c1a", (12.2, 7.1, 7.20), 0.0, True),
        ("c1b", (6.2, 5.9, 4.45), 90.0, False),
        ("c2a", (16.0, 7.6, 7.60), 0.0, True),
        ("c4b", (22.0, 8.2, 8.00), 0.0, True),
    ]
    for code, dims, rot_z, auto_x in specs:
        for mode in ("clay", "pbr"):
            glb = os.path.join(COMP, f"{code}_{mode}.glb")
            bpy.ops.wm.read_factory_settings(use_empty=True)
            obj = g2.import_component_clean(glb, f"Comp_{code}", dims, rotate_z_deg=rot_z, auto_long_to_x=auto_x)
            if mode == "clay":
                cm = g2.make_clay_mat()
                obj.data.materials.clear()
                obj.data.materials.append(cm)
            tx, ty, tz = dims
            dist = max(tx, ty * 1.4, tz * 1.8)
            scene, cam, _, _ = g2.setup_studio(dist)
            scene.render.resolution_x = 960
            scene.render.resolution_y = 600
            if tx > 15.0:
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


def assemble_bcov1_open():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    c1s = g2.import_component_clean(
        os.path.join(COMP, "c1s_pbr.glb"), "C1S", (25.8, 6.5, 4.60), auto_long_to_x=True, flatten_bottom_frac=0.03
    )
    c1a = g2.import_component_clean(
        os.path.join(COMP, "c1a_pbr.glb"), "C1A", (12.2, 7.1, 7.20), auto_long_to_x=True
    )
    c1b_proto = g2.import_component_clean(
        os.path.join(COMP, "c1b_pbr.glb"), "C1B_Proto", (6.2, 5.9, 4.45), rotate_z_deg=90.0, auto_long_to_x=False
    )
    c2p_proto = g2.import_component_clean(
        os.path.join(COMP, "c2p_pbr.glb"), "C2P_Proto", (3.25, 0.48, 1.25), auto_long_to_x=True
    )

    deck_z = statistics.median(
        g2.raycast_z([c1s], x, y, 4.55) for x in (-10.0, -5.0, 0.0, 5.0, 10.0) for y in (-1.5, 0.0, 1.5)
    )
    x_end = max(abs(v.co.x) for v in c1s.data.vertices if v.co.z > deck_z - 0.35)

    c1a.data.transform(Matrix.Translation((0.0, 0.0, deck_z - 0.05)))
    c1a.data.update()
    wall_hx_a = max(abs(v.co.x) for v in c1a.data.vertices if (deck_z + 0.30) < v.co.z < (deck_z + 2.20))
    wall_hx_b = max(abs(v.co.x) for v in c1b_proto.data.vertices if 0.30 < v.co.z < 2.20)
    wall_hy_b = max(abs(v.co.y) for v in c1b_proto.data.vertices if 0.30 < v.co.z < 2.20)

    wing_cx = wall_hx_a + wall_hx_b - 0.14
    c1b_l = g2.clone_obj_shared_mat(c1b_proto, "C1B_Left")
    c1b_l.data.transform(Matrix.Translation((-wing_cx, 0.0, deck_z - 0.05)))
    c1b_r = g2.clone_obj_shared_mat(c1b_proto, "C1B_Right")
    c1b_r.data.transform(Matrix.Rotation(math.pi, 4, "Z"))
    c1b_r.data.transform(Matrix.Translation((+wing_cx, 0.0, deck_z - 0.05)))
    bpy.data.objects.remove(c1b_proto, do_unlink=True)

    x_inner = wing_cx + wall_hx_b - 0.10
    x_outer = x_end - 0.04
    parapet_len = max(1.8, x_outer - x_inner)
    parapet_cx = 0.5 * (x_inner + x_outer)
    parapet_y = min(wall_hy_b - 0.06, 2.55)
    c2p_proto.data.transform(Matrix.Diagonal((parapet_len / 3.25, 1.0, 1.0, 1.0)))
    c2p_proto.data.update()

    parts = [c1s, c1a, c1b_l, c1b_r]
    for sx_label, sx in (("L", -1.0), ("R", 1.0)):
        for sy_label, sy in (("F", -1.0), ("B", 1.0)):
            p = g2.clone_obj_shared_mat(c2p_proto, f"C2P_{sx_label}_{sy_label}")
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
    bridge.name = "B_COV_1_Open_Variant"
    g2.apply_clean_arch_normals(bridge, smooth_angle_deg=22.0, flat_deck_z=deck_z)
    g2.export_glb(bridge, os.path.join(VAR_GLB, "tsuma_009_bridge_twin_open_variant.glb"))

    views = [
        ("01_front_3q", (27.0, -28.5, 16.0), (0.0, 0.0, 4.6), 44, None, {"deck"}),
        ("03_side_elev", (0.0, -38.5, 5.8), (0.0, 0.0, 5.4), 52, None, {"deck"}),
        ("04_end_portal", (21.5, 0.0, deck_z + 1.55), (0.0, 0.0, deck_z + 1.45), 55, None, {"portal"}),
    ]
    pillars = {
        "deck": (-parapet_cx, 0.0, deck_z + 0.925),
        "portal": (wing_cx + wall_hx_b + 0.5, 0.0, deck_z + 0.925),
    }
    g2.render_bridge_views(bridge, "bcov1_open", deck_z, views, pillars)


def assemble_bcov2_open():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    c1s = g2.import_component_clean(
        os.path.join(COMP, "c1s_pbr.glb"), "C1S", (25.8, 6.5, 4.60), auto_long_to_x=True, flatten_bottom_frac=0.03
    )
    c2a = g2.import_component_clean(
        os.path.join(COMP, "c2a_pbr.glb"), "C2A", (16.0, 7.6, 7.60), auto_long_to_x=True
    )
    c2p_proto = g2.import_component_clean(
        os.path.join(COMP, "c2p_pbr.glb"), "C2P_Proto", (4.6, 0.48, 1.25), auto_long_to_x=True
    )
    c2e_proto = g2.import_component_clean(
        os.path.join(COMP, "c2e_pbr.glb"), "C2E_Proto", (4.2, 7.6, 2.15), auto_long_to_x=False
    )
    g2.remove_small_loose_islands(c2e_proto, min_face_frac=0.02)

    deck_z = statistics.median(
        g2.raycast_z([c1s], x, y, 4.55) for x in (-10.0, -5.0, 0.0, 5.0, 10.0) for y in (-1.5, 0.0, 1.5)
    )
    x_end = max(abs(v.co.x) for v in c1s.data.vertices if v.co.z > deck_z - 0.35)

    c2a.data.transform(Matrix.Translation((0.0, 0.0, deck_z - 0.05)))
    c2a.data.update()
    wall_hx = max(abs(v.co.x) for v in c2a.data.vertices if (deck_z + 0.30) < v.co.z < (deck_z + 2.20))
    wall_hy = max(abs(v.co.y) for v in c2a.data.vertices if (deck_z + 0.30) < v.co.z < (deck_z + 2.20))

    x_inner = wall_hx - 0.12
    x_outer = x_end - 0.04
    parapet_len = max(2.2, x_outer - x_inner)
    parapet_cx = 0.5 * (x_inner + x_outer)
    parapet_y = min(wall_hy - 0.06, 2.55)
    c2p_proto.data.transform(Matrix.Diagonal((parapet_len / 4.6, 1.0, 1.0, 1.0)))
    c2p_proto.data.update()

    parts = [c1s, c2a]
    for sx_label, sx in (("L", -1.0), ("R", 1.0)):
        for sy_label, sy in (("F", -1.0), ("B", 1.0)):
            p = g2.clone_obj_shared_mat(c2p_proto, f"C2P_{sx_label}_{sy_label}")
            if sx > 0:
                p.data.transform(Matrix.Rotation(math.pi, 4, "Z"))
            p.data.transform(Matrix.Translation((sx * parapet_cx, sy * parapet_y, deck_z - 0.04)))
            parts.append(p)
    bpy.data.objects.remove(c2p_proto, do_unlink=True)

    c2e_min_x = min(v.co.x for v in c2e_proto.data.vertices)
    c2e_top_z = statistics.median(
        g2.raycast_z([c2e_proto], x, y, 1.55)
        for x in (c2e_min_x + 0.35, c2e_min_x + 0.55)
        for y in (-0.8, 0.0, 0.8)
    )
    x_shift_r = (x_end - 0.25) - c2e_min_x
    z_shift = deck_z - c2e_top_z

    c2e_r = g2.clone_obj_shared_mat(c2e_proto, "C2E_Right")
    c2e_r.data.transform(Matrix.Translation((x_shift_r, 0.0, z_shift)))
    c2e_l = g2.clone_obj_shared_mat(c2e_proto, "C2E_Left")
    c2e_l.data.transform(Matrix.Translation((x_shift_r, 0.0, z_shift)))
    c2e_l.data.transform(Matrix.Rotation(math.pi, 4, "Z"))
    bpy.data.objects.remove(c2e_proto, do_unlink=True)
    parts.extend([c2e_l, c2e_r])

    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    bridge = bpy.context.view_layer.objects.active
    bridge.name = "B_COV_2_Open_Variant"
    g2.apply_clean_arch_normals(bridge, smooth_angle_deg=22.0, flat_deck_z=deck_z)
    g2.export_glb(bridge, os.path.join(VAR_GLB, "tsuma_011_bridge_central_open_variant.glb"))

    views = [
        ("01_front_3q", (29.0, -31.0, 17.0), (0.0, 0.0, 4.8), 44, None, {"deck"}),
        ("03_side_elev", (0.0, -42.0, 6.2), (0.0, 0.0, 5.6), 52, None, {"deck"}),
        ("04_end_portal", (24.5, 0.0, deck_z + 1.65), (0.0, 0.0, deck_z + 1.35), 52, None, {"portal"}),
    ]
    pillars = {
        "deck": (-parapet_cx, 0.0, deck_z + 0.925),
        "portal": (x_end - 1.2, 0.0, deck_z + 0.925),
    }
    g2.render_bridge_views(bridge, "bcov2_open", deck_z, views, pillars)


def assemble_bcov4_open():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    c4a = g2.import_component_clean(
        os.path.join(COMP, "c4a_pbr.glb"), "C4A", (30.5, 7.8, 6.20), auto_long_to_x=True, flatten_bottom_frac=0.03
    )
    c4b = g2.import_component_clean(
        os.path.join(COMP, "c4b_pbr.glb"), "C4B", (22.0, 8.2, 8.00), auto_long_to_x=True
    )
    c4w = g2.import_component_clean(
        os.path.join(COMP, "c4w_pbr.glb"), "C4W", (2.0, 6.2, 6.20), auto_long_to_x=False
    )
    c2p_proto = g2.import_component_clean(
        os.path.join(COMP, "c2p_pbr.glb"), "C2P_Proto", (4.6, 0.48, 1.25), auto_long_to_x=True
    )

    deck_z = statistics.median(
        g2.raycast_z([c4a], x, y, 6.05) for x in (-12.0, -6.0, 0.0, 6.0, 12.0) for y in (-1.6, 0.0, 1.6)
    )
    x_end_se = max(v.co.x for v in c4a.data.vertices if v.co.z > deck_z - 0.40 and v.co.x > 0)
    x_end_nw = min(v.co.x for v in c4a.data.vertices if v.co.z > deck_z - 0.40 and v.co.x < 0)
    x_pier_se_max = max(v.co.x for v in c4a.data.vertices if abs(v.co.y) < 3.2)

    wall_hx = max(abs(v.co.x) for v in c4b.data.vertices if 0.35 < v.co.z < 2.60)
    wall_hy = max(abs(v.co.y) for v in c4b.data.vertices if 0.35 < v.co.z < 2.60)
    x_house_cx = (x_end_se - 0.70) - wall_hx
    c4b.data.transform(Matrix.Translation((x_house_cx, 0.0, deck_z - 0.06)))
    c4b.data.update()

    x_p_outer = x_end_nw + 0.08
    x_p_inner = (x_house_cx - wall_hx) + 0.14
    parapet_len = max(2.0, x_p_inner - x_p_outer)
    parapet_cx = 0.5 * (x_p_outer + x_p_inner)
    parapet_y = min(wall_hy - 0.08, 3.10)
    c2p_proto.data.transform(Matrix.Diagonal((parapet_len / 4.6, 1.0, 1.0, 1.0)))
    c2p_proto.data.update()

    parts = [c4a, c4b]
    for sy_label, sy in (("F", -1.0), ("B", 1.0)):
        p = g2.clone_obj_shared_mat(c2p_proto, f"C2P_NW_{sy_label}")
        p.data.transform(Matrix.Translation((parapet_cx, sy * parapet_y, deck_z - 0.04)))
        parts.append(p)
    bpy.data.objects.remove(c2p_proto, do_unlink=True)

    x_wheel = max(x_pier_se_max, x_end_se) + 0.92
    z_wheel_bottom = 1.75
    z_wheel_center = z_wheel_bottom + 3.10
    c4w.data.transform(Matrix.Translation((x_wheel, 0.0, z_wheel_bottom)))
    c4w.data.update()
    parts.append(c4w)

    wood_uv = g2.sample_wood_uv_patch(c4w, Vector((x_wheel, 0.0, z_wheel_center)), radius=0.80)
    ax_x0 = x_end_se - 0.80
    ax_x1 = x_wheel + 0.15
    ah = 0.21
    axle_obj = g2.make_beveled_prism_mesh(
        "C4W_AxleShaft",
        [(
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
        )],
        c4w.data.materials[0],
    )
    parts.append(axle_obj)

    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    bridge = bpy.context.view_layer.objects.active
    bridge.name = "B_COV_4_Open_Variant"
    g2.apply_clean_arch_normals(bridge, smooth_angle_deg=22.0, flat_deck_z=deck_z)
    g2.export_glb(bridge, os.path.join(VAR_GLB, "tsuma_013_bridge_waterwheel_open_variant.glb"))

    views = [
        ("01_front_3q", (32.0, -30.0, 17.5), (2.0, 0.0, 6.2), 44, None, {"deck"}),
        ("03_side_elev", (1.0, -45.0, 6.8), (1.0, 0.0, 6.5), 50, None, {"deck"}),
        ("04_end_portal", (x_wheel + 13.5, -5.5, 6.2), (x_wheel - 1.5, 0.0, 4.8), 48, None, set()),
    ]
    pillars = {"deck": (parapet_cx, 0.0, deck_z + 0.925)}
    g2.render_bridge_views(bridge, "bcov4_open", deck_z, views, pillars)


if __name__ == "__main__":
    render_variant_components()
    assemble_bcov1_open()
    assemble_bcov2_open()
    assemble_bcov4_open()
    print("G02 OPEN-PAVILION VARIANTS ASSEMBLY & RENDERS COMPLETE")
