"""Build freestanding double-battered Amaterasu v2 wall bases, 3-piece NW Belfry,
and wide-pillar Grand Torii GLBs for the 1.35x Tsuma + Amaterasu rebuild.

Run with:
    /Applications/Blender.app/Contents/MacOS/Blender --background \
        --python tools/asset_pipeline/build_amaterasu_v2_walls.py
"""

import json
import math
import os
import struct
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
import numpy as np

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
ASSETS = os.path.join(ROOT, "assets/models")
PIPE_DIR = os.path.join(ROOT, "tools/asset_pipeline")
if PIPE_DIR not in sys.path:
    sys.path.insert(0, PIPE_DIR)

import assemble_g07_ishigaki as g07  # noqa: E402


def _export_selected_glb(obj, dst_path):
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
    sz = os.path.getsize(dst_path)
    sz_mb = sz / (1024.0 * 1024.0)
    assert sz_mb < 15.0, f"{dst_path} exceeds 15 MB budget: {sz_mb:.2f} MB"
    j = g07.inspect_glb_header(dst_path)
    assert j.get("extensionsRequired", []) == [], (
        f"{dst_path} has extensionsRequired={j.get('extensionsRequired')}"
    )
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    print(
        f"EXPORTED {os.path.basename(dst_path)}: {sz_mb:.2f} MB, tris={tris}, "
        f"mats={len(j.get('materials', []))}, "
        f"glTF X=[{min(xs):.2f},{max(xs):.2f}] "
        f"Y=[{min(zs):.2f},{max(zs):.2f}] "
        f"Z=[{-max(ys):.2f},{-min(ys):.2f}]"
    )
    if os.path.basename(dst_path) in {
        "tsuma_shikkui_freestanding_a.glb",
        "tsuma_shikkui_freestanding_b.glb",
        "tsuma_shikkui_freestanding_corner.glb",
        "tsuma_w1_07_nw_belfry_3piece.glb",
    }:
        _assert_no_upward_y0_tris(dst_path)


def _assert_no_upward_y0_tris(glb_path):
    with open(glb_path, "rb") as f:
        struct.unpack("<3I", f.read(12))
        jlen, _ = struct.unpack("<2I", f.read(8))
        gltf = json.loads(f.read(jlen))
        blen, _ = struct.unpack("<2I", f.read(8))
        bin_data = f.read(blen)

    def read_acc(idx):
        acc = gltf["accessors"][idx]
        bv = gltf["bufferViews"][acc["bufferView"]]
        off = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
        cnt = acc["count"]
        comp = {5126: "f", 5123: "H", 5125: "I"}[acc["componentType"]]
        n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[acc["type"]]
        sz = struct.calcsize(f"<{n}{comp}")
        stride = bv.get("byteStride", sz)
        return [struct.unpack_from(f"<{n}{comp}", bin_data, off + i * stride) for i in range(cnt)]

    up_tris = []
    for mesh in gltf["meshes"]:
        for pi, prim in enumerate(mesh["primitives"]):
            pos = read_acc(prim["attributes"]["POSITION"])
            idxs = [x[0] for x in read_acc(prim["indices"])]
            for i in range(0, len(idxs), 3):
                p0, p1, p2 = pos[idxs[i]], pos[idxs[i + 1]], pos[idxs[i + 2]]
                ex, ey, ez = p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2]
                fx, fy, fz = p2[0] - p0[0], p2[1] - p0[1], p2[2] - p0[2]
                nx, ny, nz = ey * fz - ez * fy, ez * fx - ex * fz, ex * fy - ey * fx
                length = math.sqrt(nx * nx + ny * ny + nz * nz)
                if length < 1e-9:
                    continue
                ny /= length
                yavg = (p0[1] + p1[1] + p2[1]) / 3.0
                if ny > 0.5 and abs(yavg) < 0.15:
                    up_tris.append((pi, yavg, p0))
    assert not up_tris, f"{os.path.basename(glb_path)} has upward tris near y=0: {up_tris}"


def _create_charred_cedar_material():
    alb = g07._load_repo_texture_array("assets/textures/cedar_timber.png")[::2, ::2, :]
    nrm = g07._load_repo_texture_array("assets/textures/cedar_timber_normal.png")[::2, ::2, :]
    dark_rgb = np.clip(alb * np.array([0.24, 0.20, 0.17], dtype=np.float32), 0.03, 0.25)
    h, w, _ = dark_rgb.shape

    def make_im(name, arr, colorspace):
        im = bpy.data.images.new(name, width=w, height=h, alpha=True)
        im.colorspace_settings.name = colorspace
        rgba = np.ones((h, w, 4), dtype=np.float32)
        rgba[..., :3] = arr
        im.pixels.foreach_set(rgba.ravel())
        im.update()
        im.pack()
        return im

    mat = bpy.data.materials.new("tsuma_amaterasu_charred_cedar")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.80
    bsdf.inputs["Metallic"].default_value = 0.0
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tex_bc = nt.nodes.new("ShaderNodeTexImage")
    tex_bc.image = make_im("charred_cedar_bc", dark_rgb, "sRGB")
    nt.links.new(tex_bc.outputs["Color"], bsdf.inputs["Base Color"])

    tex_nm = nt.nodes.new("ShaderNodeTexImage")
    tex_nm.image = make_im("charred_cedar_nm", nrm, "Non-Color")
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nmap.inputs["Strength"].default_value = 0.85
    nt.links.new(tex_nm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def _create_kawara_material():
    alb = g07._load_repo_texture_array("assets/textures/kawara_tile.png")[::2, ::2, :]
    nrm = g07._load_repo_texture_array("assets/textures/kawara_tile_normal.png")[::2, ::2, :]
    # Calibrate to Amaterasu gallery matte dark slate-indigo tiles matching w1_01
    gray = alb.mean(axis=-1, keepdims=True)
    slate_rgb = np.clip(
        (alb * 0.35 + gray * 0.65) * np.array([0.22, 0.27, 0.36], dtype=np.float32),
        0.02,
        0.30,
    )
    h, w, _ = slate_rgb.shape

    def make_im(name, arr, colorspace):
        im = bpy.data.images.new(name, width=w, height=h, alpha=True)
        im.colorspace_settings.name = colorspace
        rgba = np.ones((h, w, 4), dtype=np.float32)
        rgba[..., :3] = arr
        im.pixels.foreach_set(rgba.ravel())
        im.update()
        im.pack()
        return im

    mat = bpy.data.materials.new("tsuma_amaterasu_kawara_eave")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.74
    bsdf.inputs["Metallic"].default_value = 0.0
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tex_bc = nt.nodes.new("ShaderNodeTexImage")
    tex_bc.image = make_im("kawara_eave_bc", slate_rgb, "sRGB")
    nt.links.new(tex_bc.outputs["Color"], bsdf.inputs["Base Color"])

    tex_nm = nt.nodes.new("ShaderNodeTexImage")
    tex_nm.image = make_im("kawara_eave_nm", nrm, "Non-Color")
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nmap.inputs["Strength"].default_value = 1.05
    nt.links.new(tex_nm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def _quad(bm, uv_layer, coords, uvs, mat_idx=0):
    verts = [bm.verts.new(c) for c in coords]
    face = bm.faces.new(verts)
    face.material_index = mat_idx
    for loop, uv in zip(face.loops, uvs):
        loop[uv_layer].uv = uv
    return face


def _add_recessed_portal_cell(
    bm,
    uv_layer,
    x0,
    x1,
    z_list,
    y_fn,
    y_dir,
    recess_depth,
    mat_interior=1,
    mat_jamb=1,
    include_bottom=True,
):
    """Build a watertight recessed opening sharing every z vertex in z_list."""
    z0, z1 = z_list[0], z_list[-1]
    yf_list = [y_fn(z) for z in z_list]
    yb_list = [yf - y_dir * recess_depth for yf in yf_list]
    door_uvs = [(0.15, 0.15), (0.85, 0.15), (0.85, 0.85), (0.15, 0.85)]

    # Segmented back panel & left/right reveals so adjacent plaster loops share vertices cleanly
    for k in range(len(z_list) - 1):
        za, zb = z_list[k], z_list[k + 1]
        yfa, yfb = yf_list[k], yf_list[k + 1]
        yba, ybb = yb_list[k], yb_list[k + 1]
        _quad(bm, uv_layer, [(x0, yba, za), (x1, yba, za), (x1, ybb, zb), (x0, ybb, zb)], door_uvs, mat_interior)
        _quad(bm, uv_layer, [(x0, yfa, za), (x0, yba, za), (x0, ybb, zb), (x0, yfb, zb)], door_uvs, mat_jamb)
        _quad(bm, uv_layer, [(x1, yba, za), (x1, yfa, za), (x1, yfb, zb), (x1, ybb, zb)], door_uvs, mat_jamb)

    if include_bottom:
        _quad(bm, uv_layer, [(x0, yf_list[0], z0), (x1, yf_list[0], z0), (x1, yb_list[0], z0), (x0, yb_list[0], z0)], door_uvs, mat_jamb)
    _quad(bm, uv_layer, [(x0, yb_list[-1], z1), (x1, yb_list[-1], z1), (x1, yf_list[-1], z1), (x0, yf_list[-1], z1)], door_uvs, mat_jamb)


def build_freestanding_straight(variant):
    """Symmetric double-battered 8.00m x 5.00m->4.40m x 4.60m freestanding shikkui wall."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    has_details = variant == "b"
    z_a, z_b = 0.36, 4.34
    y_base = 2.50
    y_sill = 2.40
    y_wall_bot = 2.40
    y_wall_top = 2.05
    y_cope = 2.20

    def plaster_mag(z):
        if z <= z_a:
            return y_base + (z / z_a) * (y_wall_bot - y_base)
        t = (z - z_a) / (z_b - z_a)
        return y_wall_bot + t * (y_wall_top - y_wall_bot)

    def plaster_v(z):
        t = (z - z_a) / (z_b - z_a)
        return 0.13 + t * (0.67 - 0.13)

    if has_details:
        # Subgrid supports:
        # - Courtyard side (-Y, glTF +Z): central service doorway [-0.68, +0.68], z in [0.00, 2.18]
        #   plus two small square high vents [-2.68, -2.14] & [2.14, 2.68], z in [3.15, 3.65]
        # - Exterior side (+Y, glTF -Z): limestone weep hole [0.85, 1.45], z in [1.45, 1.95]
        xs = [-4.00, -2.68, -2.14, -0.68, 0.68, 0.78, 0.85, 1.45, 1.52, 2.14, 2.68, 4.00]
        zb = [0.36, 1.38, 1.45, 1.95, 2.02, 2.18, 3.15, 3.65, 4.34]
    else:
        xs = [-4.00, 4.00]
        zb = [0.36, 4.34]

    for xi in range(len(xs) - 1):
        x0, x1 = xs[xi], xs[xi + 1]
        u0, u1 = (x0 + 4.00) / 8.00, (x1 + 4.00) / 8.00
        in_door_x = has_details and (x0 >= -0.68 - 1e-4 and x1 <= 0.68 + 1e-4)

        # Granite plinth on both -Y (courtyard) and +Y (exterior)
        for sign_y in (-1.0, 1.0):
            if sign_y < 0 and in_door_x:
                # Recessed threshold under doorway connects bottom closure directly to -y_base + 0.26 at z=0
                _quad(
                    bm, uv_layer,
                    [(x0, y_base, 0.0), (x1, y_base, 0.0), (x1, -y_base + 0.26, 0.0), (x0, -y_base + 0.26, 0.0)],
                    [(u0, 0.02), (u1, 0.02), (u1, 0.08), (u0, 0.08)],
                )
            else:
                _quad(
                    bm, uv_layer,
                    [(x0, sign_y * y_base, 0.00), (x1, sign_y * y_base, 0.00), (x1, sign_y * y_wall_bot, 0.36), (x0, sign_y * y_wall_bot, 0.36)],
                    [(u0, 0.02), (u1, 0.02), (u1, 0.11), (u0, 0.11)],
                )

        # Courtyard (-Y) main battered plaster wall
        for zi in range(len(zb) - 1):
            z0, z1 = zb[zi], zb[zi + 1]
            ym0, ym1 = -plaster_mag(z0), -plaster_mag(z1)
            v0, v1 = plaster_v(z0), plaster_v(z1)
            in_door_z = has_details and z1 <= 2.18 + 1e-4
            in_vent_x = has_details and (
                (x0 >= -2.68 - 1e-4 and x1 <= -2.14 + 1e-4) or
                (x0 >= 2.14 - 1e-4 and x1 <= 2.68 + 1e-4)
            )
            in_vent_z = has_details and (z0 >= 3.15 - 1e-4 and z1 <= 3.65 + 1e-4)

            if in_door_x and in_door_z:
                if zi == 0:
                    door_zs = [z for z in zb if z <= 2.18 + 1e-4]
                    _add_recessed_portal_cell(
                        bm, uv_layer, x0, x1, [0.00] + door_zs,
                        lambda z: -plaster_mag(z),
                        y_dir=-1.0,
                        recess_depth=0.26,
                        mat_interior=1,
                        mat_jamb=1,
                        include_bottom=False,
                    )
            elif in_vent_x and in_vent_z:
                _add_recessed_portal_cell(
                    bm, uv_layer, x0, x1, [z0, z1],
                    lambda z: -plaster_mag(z),
                    y_dir=-1.0,
                    recess_depth=0.18,
                    mat_interior=1,
                    mat_jamb=1,
                )
            else:
                _quad(
                    bm, uv_layer,
                    [(x0, ym0, z0), (x1, ym0, z0), (x1, ym1, z1), (x0, ym1, z1)],
                    [(u0, v0), (u1, v0), (u1, v1), (u0, v1)],
                )

        # Exterior (+Y) main battered plaster wall (with optional weep hole)
        for zi in range(len(zb) - 1):
            z0, z1 = zb[zi], zb[zi + 1]
            yp0, yp1 = plaster_mag(z0), plaster_mag(z1)
            v0, v1 = plaster_v(z0), plaster_v(z1)
            in_collar_x = has_details and (x0 >= 0.78 - 1e-4 and x1 <= 1.52 + 1e-4)
            in_collar_z = has_details and (z0 >= 1.38 - 1e-4 and z1 <= 2.02 + 1e-4)
            in_weep_x = has_details and (x0 >= 0.85 - 1e-4 and x1 <= 1.45 + 1e-4)
            in_weep_z = has_details and (z0 >= 1.45 - 1e-4 and z1 <= 1.95 + 1e-4)
            if in_weep_x and in_weep_z:
                yc0, yc1 = yp0 + 0.035, yp1 + 0.035
                y_back = yp1 - 0.28
                w_uv = [(u0, 0.97), (u1, 0.97), (u1, 0.99), (u0, 0.99)]
                _quad(bm, uv_layer, [(x0, y_back, z0), (x1, y_back, z0), (x1, y_back, z1), (x0, y_back, z1)], w_uv)
                _quad(bm, uv_layer, [(x0, yc0, z0), (x1, yc0, z0), (x1, y_back, z0), (x0, y_back, z0)], w_uv)
                _quad(bm, uv_layer, [(x0, y_back, z1), (x1, y_back, z1), (x1, yc1, z1), (x0, yc1, z1)], w_uv)
                _quad(bm, uv_layer, [(x0, yc0, z0), (x0, y_back, z0), (x0, y_back, z1), (x0, yc1, z1)], w_uv)
                _quad(bm, uv_layer, [(x1, y_back, z0), (x1, yc0, z0), (x1, yc1, z1), (x1, y_back, z1)], w_uv)
            elif in_collar_x and in_collar_z:
                yc0, yc1 = yp0 + 0.035, yp1 + 0.035
                cv0 = 0.71 + 0.07 * ((z0 - 1.38) / (2.02 - 1.38))
                cv1 = 0.71 + 0.07 * ((z1 - 1.38) / (2.02 - 1.38))
                _quad(bm, uv_layer, [(x0, yc0, z0), (x1, yc0, z0), (x1, yc1, z1), (x0, yc1, z1)], [(u0, cv0), (u1, cv0), (u1, cv1), (u0, cv1)])
                if z0 < 1.45:
                    _quad(bm, uv_layer, [(x0, yp0, z0), (x1, yp0, z0), (x1, yc0, z0), (x0, yc0, z0)], [(u0, 0.71), (u1, 0.71), (u1, 0.74), (u0, 0.74)])
                if z1 > 1.95:
                    _quad(bm, uv_layer, [(x0, yc1, z1), (x1, yc1, z1), (x1, yp1, z1), (x0, yp1, z1)], [(u0, 0.74), (u1, 0.74), (u1, 0.77), (u0, 0.77)])
                if x0 < 0.85:
                    _quad(bm, uv_layer, [(x0, yp0, z0), (x0, yc0, z0), (x0, yc1, z1), (x0, yp1, z1)], [(u0, 0.71), (u1, 0.71), (u1, 0.77), (u0, 0.77)])
                if x1 > 1.45:
                    _quad(bm, uv_layer, [(x1, yc0, z0), (x1, yp0, z0), (x1, yp1, z1), (x1, yc1, z1)], [(u0, 0.71), (u1, 0.71), (u1, 0.77), (u0, 0.77)])
            else:
                _quad(bm, uv_layer, [(x0, yp0, z0), (x1, yp0, z0), (x1, yp1, z1), (x0, yp1, z1)], [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])

        # Symmetric upper limestone cornice, top coping (-2.20..+2.20 @ z=4.60), and closed bottom
        for ya, za, yb, zb_i, v0, v1 in [
            (-y_wall_top, 4.34, -y_cope, 4.60, 0.70, 0.74),
            (-y_cope, 4.60, y_cope, 4.60, 0.74, 0.95),
            (y_cope, 4.60, y_wall_top, 4.34, 0.74, 0.70),
        ]:
            _quad(bm, uv_layer, [(x0, ya, za), (x1, ya, za), (x1, yb, zb_i), (x0, yb, zb_i)], [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
        if not in_door_x:
            if has_details:
                yr = -y_base + 0.26
                _quad(bm, uv_layer, [(x0, y_base, 0.00), (x1, y_base, 0.00), (x1, yr, 0.00), (x0, yr, 0.00)], [(u0, 0.02), (u1, 0.02), (u1, 0.08), (u0, 0.08)])
                _quad(bm, uv_layer, [(x0, yr, 0.00), (x1, yr, 0.00), (x1, -y_base, 0.00), (x0, -y_base, 0.00)], [(u0, 0.02), (u1, 0.02), (u1, 0.08), (u0, 0.08)])
            else:
                _quad(bm, uv_layer, [(x0, y_base, 0.00), (x1, y_base, 0.00), (x1, -y_base, 0.00), (x0, -y_base, 0.00)], [(u0, 0.02), (u1, 0.02), (u1, 0.08), (u0, 0.08)])

    # End caps at x = -4.00 and x = +4.00 (symmetric closed cross-section)
    if has_details:
        cap_polys = [
            [(-y_base, 0.00), (-y_wall_bot, 0.36), (-y_base + 0.26, 0.00)],
            [(-y_base + 0.26, 0.00), (-y_wall_bot, 0.36), (y_wall_bot, 0.36), (y_base, 0.00)],
        ]
    else:
        cap_polys = [
            [(-y_base, 0.00), (-y_wall_bot, 0.36), (y_wall_bot, 0.36), (y_base, 0.00)],
        ]
    for zi in range(len(zb) - 1):
        z0, z1 = zb[zi], zb[zi + 1]
        cap_polys.append([(-plaster_mag(z0), z0), (-plaster_mag(z1), z1), (plaster_mag(z1), z1), (plaster_mag(z0), z0)])
    cap_polys.append([(-y_wall_top, 4.34), (-y_cope, 4.60), (y_cope, 4.60), (y_wall_top, 4.34)])

    for x_end, flip in [(-4.00, True), (4.00, False)]:
        for poly in cap_polys:
            pts = [(x_end, yy, zz) for yy, zz in (reversed(poly) if flip else poly)]
            uvs = [(0.1 + 0.8 * ((yy + y_base) / (2.0 * y_base)), 0.76 + 0.16 * (zz / 4.60)) for _, yy, zz in pts]
            _quad(bm, uv_layer, pts, uvs)

    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    open_bnd = sum(1 for e in bm.edges if e.is_boundary)
    assert open_bnd == 0, f"freestanding_{variant}: {open_bnd} open boundary edges!"

    code = f"tsuma_shikkui_freestanding_{variant}"
    mesh = bpy.data.meshes.new(code)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()

    obj = bpy.data.objects.new(code, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.data.materials.append(g07._create_shikkui_material(size=1536))
    if has_details:
        obj.data.materials.append(_create_charred_cedar_material())

    g07.add_retaining_skirt(obj, code, skirt_depth=1.80, tuck=0.06, forced_uv=Vector((0.50, 0.06)))
    if has_details:
        # Rotate 180° around Z so courtyard doorway + high vents face glTF -Z
        # (inside W1/W2/W3/W4) while the exterior face stays smooth + weep hole.
        obj.data.transform(Matrix.Rotation(math.pi, 4, "Z"))
        obj.data.update()
    g07.apply_clean_normals(obj, code)
    _export_selected_glb(obj, os.path.join(ASSETS, f"{code}.glb"))


def build_freestanding_corner():
    """Symmetric 5.00x5.00m->4.40x4.40m corner bastion pier (batter on ALL 4 sides)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    # Rings (half_width, z, v) matching straight_a profile on every side
    rings = [
        (2.50, 0.00, 0.02),
        (2.42, 0.36, 0.11),
        (2.40, 0.36, 0.13),
        (2.05, 4.34, 0.67),
        (2.20, 4.60, 0.74),
    ]
    for k in range(len(rings) - 1):
        d0, z0, v0 = rings[k]
        d1, z1, v1 = rings[k + 1]
        c0 = [(-d0, -d0, z0), (d0, -d0, z0), (d0, d0, z0), (-d0, d0, z0)]
        c1 = [(-d1, -d1, z1), (d1, -d1, z1), (d1, d1, z1), (-d1, d1, z1)]
        for s in range(4):
            sn = (s + 1) % 4
            _quad(
                bm, uv_layer,
                [c0[s], c0[sn], c1[sn], c1[s]],
                [(0.18, v0), (0.82, v0), (0.82, v1), (0.18, v1)],
            )

    # Top flat coping at z=4.60 & bottom closure at z=0.00
    d_top = 2.20
    _quad(bm, uv_layer, [(-d_top, -d_top, 4.60), (d_top, -d_top, 4.60), (d_top, d_top, 4.60), (-d_top, d_top, 4.60)], [(0.15, 0.74), (0.85, 0.74), (0.85, 0.95), (0.15, 0.95)])
    d_bot = 2.50
    _quad(bm, uv_layer, [(-d_bot, d_bot, 0.00), (d_bot, d_bot, 0.00), (d_bot, -d_bot, 0.00), (-d_bot, -d_bot, 0.00)], [(0.15, 0.02), (0.85, 0.02), (0.85, 0.08), (0.15, 0.08)])

    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-4)
    # Bevel vertical corner edges subtly for painted diorama crispness
    corner_edges = [
        e for e in bm.edges
        if abs(abs(e.verts[0].co.x) - abs(e.verts[0].co.y)) < 1e-3
        and abs(abs(e.verts[1].co.x) - abs(e.verts[1].co.y)) < 1e-3
        and abs(e.verts[0].co.z - e.verts[1].co.z) > 0.2
    ]
    if corner_edges:
        bmesh.ops.bevel(
            bm, geom=corner_edges, offset=0.045, offset_type="OFFSET",
            segments=1, profile=0.5, affect="EDGES", clamp_overlap=True,
        )

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    open_bnd = sum(1 for e in bm.edges if e.is_boundary)
    assert open_bnd == 0, f"freestanding_corner: {open_bnd} open boundary edges!"

    code = "tsuma_shikkui_freestanding_corner"
    mesh = bpy.data.meshes.new(code)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()

    obj = bpy.data.objects.new(code, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.data.materials.append(g07._create_shikkui_material(size=1536))

    g07.add_retaining_skirt(obj, code, skirt_depth=1.80, tuck=0.06, forced_uv=Vector((0.50, 0.06)))
    g07.apply_clean_normals(obj, code)
    _export_selected_glb(obj, os.path.join(ASSETS, f"{code}.glb"))


def build_nw_belfry_3piece():
    """3-piece stacked NW Corner Belfry:
    1) Proud battered shikkui ground base (9.8x7.1m->8.8x6.1m, z=[0,4.60])
       with courtyard-facing doorway, 2 square windows, and kawara hisashi drip eave.
    2) + 3) Scaled w1_07 mid gallery + 3-bay dark timber upper belfry + gable roof atop z=4.60.
    """
    bpy.ops.wm.read_factory_settings(use_empty=True)

    # First import Piece 2+3 from existing tsuma_w1_07_nw_belfry_gate.glb
    src_belfry = os.path.join(ASSETS, "tsuma_w1_07_nw_belfry_gate.glb")
    bpy.ops.import_scene.gltf(filepath=src_belfry)
    imp_meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    assert imp_meshes, "Missing imported w1_07 mesh"

    for o in imp_meshes:
        wm = o.matrix_world.copy()
        o.parent = None
        o.data.transform(wm)
        o.matrix_world = Matrix.Identity(4)

    upper = imp_meshes[0]
    for extra in imp_meshes[1:]:
        bpy.ops.object.select_all(action="DESELECT")
        extra.select_set(True)
        upper.select_set(True)
        bpy.context.view_layer.objects.active = upper
        bpy.ops.object.join()

    # Clamp bottom skirt of upper (Blender Z = glTF Y) above -0.25m, scale cleanly,
    # then lift +4.60m so Piece 2 sits atop Piece 1's 4.60m masonry base.
    sx, sy_depth, sz_height = 0.96, 0.62, 0.96
    for v in upper.data.vertices:
        if v.co.z < -0.25:
            v.co.z = -0.25
        v.co.x *= sx
        v.co.y *= sy_depth
        v.co.z = 4.60 + v.co.z * sz_height
    upper.data.update()

    # Build Piece 1 (battered ground masonry base + doorway + 2 windows + kawara hisashi)
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    # Horizontal half-sizes along X and Y (symmetric batter on all 4 sides)
    x_bot, x_top = 4.90, 4.40
    y_bot, y_top = 3.55, 3.05
    z_plinth = 0.36
    z_cornice = 4.34
    z_top = 4.60

    def bx(z):
        if z <= z_plinth:
            return x_bot - (z / z_plinth) * 0.10
        t = (z - z_plinth) / (z_cornice - z_plinth)
        return (x_bot - 0.10) + t * (x_top - 0.14 - (x_bot - 0.10))

    def by(z):
        if z <= z_plinth:
            return y_bot - (z / z_plinth) * 0.10
        t = (z - z_plinth) / (z_cornice - z_plinth)
        return (y_bot - 0.10) + t * (y_top - 0.14 - (y_bot - 0.10))

    # Build courtyard (-Y -> glTF +Z) wall with doorway & 2 windows
    z_levels = [0.36, 2.28, 2.86, 3.46, 4.34]
    x_cols = [-1.72, -1.10, -0.82, 0.82, 1.10, 1.72]

    def x_row_at(z):
        w = bx(z)
        return [-w] + x_cols + [w]

    # Plinth bands (0.00..0.36) on -Y face (leave central [-0.82..0.82] doorway open)
    x_p0 = [-x_bot] + x_cols + [x_bot]
    x_p2 = [-(x_bot - 0.10)] + x_cols + [x_bot - 0.10]
    y_p0, y_p2 = y_bot, y_bot - 0.10

    for ci in range(len(x_p0) - 1):
        xa, xb = x_p0[ci], x_p0[ci + 1]
        xe, xf = x_p2[ci], x_p2[ci + 1]
        u0, u1 = (xa + x_bot) / (2 * x_bot), (xb + x_bot) / (2 * x_bot)
        yr = -y_p0 + 0.34
        if abs(xa - (-0.82)) < 1e-4 and abs(xb - 0.82) < 1e-4:
            _quad(bm, uv_layer, [(xa, y_p0, 0.0), (xb, y_p0, 0.0), (xb, yr, 0.0), (xa, yr, 0.0)], [(u0, 0.02), (u1, 0.02), (u1, 0.08), (u0, 0.08)])
        else:
            _quad(bm, uv_layer, [(xa, -y_p0, 0.0), (xb, -y_p0, 0.0), (xf, -y_p2, z_plinth), (xe, -y_p2, z_plinth)], [(u0, 0.02), (u1, 0.02), (u1, 0.11), (u0, 0.11)])
            _quad(bm, uv_layer, [(xa, y_p0, 0.0), (xb, y_p0, 0.0), (xb, yr, 0.0), (xa, yr, 0.0)], [(u0, 0.02), (u1, 0.02), (u1, 0.08), (u0, 0.08)])
            _quad(bm, uv_layer, [(xa, yr, 0.0), (xb, yr, 0.0), (xb, -y_p0, 0.0), (xa, -y_p0, 0.0)], [(u0, 0.02), (u1, 0.02), (u1, 0.08), (u0, 0.08)])

    # Courtyard plaster (-Y) with centered doorway ([-0.82..0.82], z=[0..2.28]) and 2 windows ([-1.72..-1.10] & [1.10..1.72], z=[2.86..3.46])
    for zi in range(len(z_levels) - 1):
        za, zb = z_levels[zi], z_levels[zi + 1]
        xa_row = x_row_at(za)
        xb_row = x_row_at(zb)
        ya, yb = -by(za), -by(zb)
        va = 0.13 + (za - z_plinth) / (z_cornice - z_plinth) * 0.54
        vb = 0.13 + (zb - z_plinth) / (z_cornice - z_plinth) * 0.54
        for ci in range(len(xa_row) - 1):
            x0a, x1a = xa_row[ci], xa_row[ci + 1]
            x0b, x1b = xb_row[ci], xb_row[ci + 1]
            u0 = (x0a + x_bot) / (2 * x_bot)
            u1 = (x1a + x_bot) / (2 * x_bot)
            is_door = abs(x0a - (-0.82)) < 1e-4 and abs(x1a - 0.82) < 1e-4 and zb <= 2.28 + 1e-4
            is_win = (
                (abs(x0a - (-1.72)) < 1e-4 and abs(x1a - (-1.10)) < 1e-4) or
                (abs(x0a - 1.10) < 1e-4 and abs(x1a - 1.72) < 1e-4)
            ) and za >= 2.86 - 1e-4 and zb <= 3.46 + 1e-4
            if is_door:
                if zi == 0:
                    _add_recessed_portal_cell(
                        bm, uv_layer, -0.82, 0.82, [0.0, 0.36, 2.28],
                        lambda z: -by(z),
                        y_dir=-1.0, recess_depth=0.34, mat_interior=2, mat_jamb=2,
                        include_bottom=False,
                    )
            elif is_win:
                _add_recessed_portal_cell(
                    bm, uv_layer, x0a, x1a, [za, zb],
                    lambda z: -by(z),
                    y_dir=-1.0, recess_depth=0.22, mat_interior=2, mat_jamb=2,
                )
            else:
                _quad(bm, uv_layer, [(x0a, ya, za), (x1a, ya, za), (x1b, yb, zb), (x0b, yb, zb)], [(u0, va), (u1, va), (u1, vb), (u0, vb)])

    # Matching split plinth +X/-X/+Y so edges share vertices with zero T-junctions
    yr_p = -y_bot + 0.34
    yr_top = by(z_plinth)
    _quad(bm, uv_layer, [(x_bot, -y_bot, 0.0), (x_bot, yr_p, 0.0), (bx(z_plinth), 0.0, z_plinth), (bx(z_plinth), -yr_top, z_plinth)], [(0.05, 0.02), (0.30, 0.02), (0.50, 0.11), (0.05, 0.11)])
    _quad(bm, uv_layer, [(x_bot, yr_p, 0.0), (x_bot, y_bot, 0.0), (bx(z_plinth), yr_top, z_plinth), (bx(z_plinth), 0.0, z_plinth)], [(0.30, 0.02), (0.95, 0.02), (0.95, 0.11), (0.50, 0.11)])
    _quad(bm, uv_layer, [(-x_bot, y_bot, 0.0), (-x_bot, yr_p, 0.0), (-bx(z_plinth), 0.0, z_plinth), (-bx(z_plinth), yr_top, z_plinth)], [(0.05, 0.02), (0.70, 0.02), (0.50, 0.11), (0.05, 0.11)])
    _quad(bm, uv_layer, [(-x_bot, yr_p, 0.0), (-x_bot, -y_bot, 0.0), (-bx(z_plinth), -yr_top, z_plinth), (-bx(z_plinth), 0.0, z_plinth)], [(0.70, 0.02), (0.95, 0.02), (0.95, 0.11), (0.50, 0.11)])
    for ci in range(len(x_p0) - 1):
        xa, xb = x_p0[ci], x_p0[ci + 1]
        xe, xf = x_p2[ci], x_p2[ci + 1]
        _quad(bm, uv_layer, [(xb, y_p0, 0.0), (xa, y_p0, 0.0), (xe, y_p2, z_plinth), (xf, y_p2, z_plinth)], [(0.05, 0.02), (0.95, 0.02), (0.95, 0.11), (0.05, 0.11)])

    # Other 3 solid battered faces (+X, +Y, -X) split across exact z_levels & +Y split across x_cols
    for zi in range(len(z_levels) - 1):
        za, zb = z_levels[zi], z_levels[zi + 1]
        ax0, ay0 = bx(za), by(za)
        ax1, ay1 = bx(zb), by(zb)
        v0 = 0.13 + (za - z_plinth) / (z_cornice - z_plinth) * 0.54
        v1 = 0.13 + (zb - z_plinth) / (z_cornice - z_plinth) * 0.54
        _quad(bm, uv_layer, [(ax0, -ay0, za), (ax0, 0.0, za), (ax1, 0.0, zb), (ax1, -ay1, zb)], [(0.05, v0), (0.50, v0), (0.50, v1), (0.05, v1)])
        _quad(bm, uv_layer, [(ax0, 0.0, za), (ax0, ay0, za), (ax1, ay1, zb), (ax1, 0.0, zb)], [(0.50, v0), (0.95, v0), (0.95, v1), (0.50, v1)])
        _quad(bm, uv_layer, [(-ax0, ay0, za), (-ax0, 0.0, za), (-ax1, 0.0, zb), (-ax1, ay1, zb)], [(0.05, v0), (0.50, v0), (0.50, v1), (0.05, v1)])
        _quad(bm, uv_layer, [(-ax0, 0.0, za), (-ax0, -ay0, za), (-ax1, -ay1, zb), (-ax1, 0.0, zb)], [(0.50, v0), (0.95, v0), (0.95, v1), (0.50, v1)])
        xa_r = [-ax0] + x_cols + [ax0]
        xb_r = [-ax1] + x_cols + [ax1]
        for ci in range(len(xa_r) - 1):
            _quad(bm, uv_layer, [(xa_r[ci + 1], ay0, za), (xa_r[ci], ay0, za), (xb_r[ci], ay1, zb), (xb_r[ci + 1], ay1, zb)], [(0.05, v0), (0.95, v0), (0.95, v1), (0.05, v1)])

    # Upper cornice band (4.34 -> 4.60) on all 4 sides + top cap (both -Y and +Y split across x_cols)
    ax0, ay0 = bx(z_cornice), by(z_cornice)
    ax1, ay1 = x_top, y_top
    _quad(bm, uv_layer, [(ax0, -ay0, z_cornice), (ax0, 0.0, z_cornice), (ax1, 0.0, z_top), (ax1, -ay1, z_top)], [(0.05, 0.70), (0.50, 0.70), (0.50, 0.74), (0.05, 0.74)])
    _quad(bm, uv_layer, [(ax0, 0.0, z_cornice), (ax0, ay0, z_cornice), (ax1, ay1, z_top), (ax1, 0.0, z_top)], [(0.50, 0.70), (0.95, 0.70), (0.95, 0.74), (0.50, 0.74)])
    _quad(bm, uv_layer, [(-ax0, ay0, z_cornice), (-ax0, 0.0, z_cornice), (-ax1, 0.0, z_top), (-ax1, ay1, z_top)], [(0.05, 0.70), (0.50, 0.70), (0.50, 0.74), (0.05, 0.74)])
    _quad(bm, uv_layer, [(-ax0, 0.0, z_cornice), (-ax0, -ay0, z_cornice), (-ax1, -ay1, z_top), (-ax1, 0.0, z_top)], [(0.50, 0.70), (0.95, 0.70), (0.95, 0.74), (0.50, 0.74)])
    xa_top = [-ax0] + x_cols + [ax0]
    xb_top = [-ax1] + x_cols + [ax1]
    for ci in range(len(xa_top) - 1):
        _quad(bm, uv_layer, [(xa_top[ci], -ay0, z_cornice), (xa_top[ci + 1], -ay0, z_cornice), (xb_top[ci + 1], -ay1, z_top), (xb_top[ci], -ay1, z_top)], [(0.0, 0.70), (1.0, 0.70), (1.0, 0.74), (0.0, 0.74)])
        _quad(bm, uv_layer, [(xa_top[ci + 1], ay0, z_cornice), (xa_top[ci], ay0, z_cornice), (xb_top[ci], ay1, z_top), (xb_top[ci + 1], ay1, z_top)], [(0.0, 0.70), (1.0, 0.70), (1.0, 0.74), (0.0, 0.74)])
        _quad(bm, uv_layer, [(xb_top[ci], -ay1, z_top), (xb_top[ci + 1], -ay1, z_top), (xb_top[ci + 1], 0.0, z_top), (xb_top[ci], 0.0, z_top)], [(0.0, 0.74), (1.0, 0.74), (1.0, 0.85), (0.0, 0.85)])
        _quad(bm, uv_layer, [(xb_top[ci], 0.0, z_top), (xb_top[ci + 1], 0.0, z_top), (xb_top[ci + 1], ay1, z_top), (xb_top[ci], ay1, z_top)], [(0.0, 0.85), (1.0, 0.85), (1.0, 0.95), (0.0, 0.95)])

    # Blue-slate Kawara tiled hisashi drip-eave skirt projecting around z=[4.34..4.78] (material index 1)
    ex_in, ey_in = x_top - 0.25, y_top - 0.25
    ex_out, ey_out = x_top + 0.62, y_top + 0.62
    ez_hi, ez_lo, ez_thick = 4.78, 4.38, 0.14
    r_in = [(-ex_in, -ey_in), (ex_in, -ey_in), (ex_in, ey_in), (-ex_in, ey_in)]
    r_out = [(-ex_out, -ey_out), (ex_out, -ey_out), (ex_out, ey_out), (-ex_out, ey_out)]
    for s in range(4):
        sn = (s + 1) % 4
        _quad(
            bm, uv_layer,
            [(r_out[s][0], r_out[s][1], ez_lo), (r_out[sn][0], r_out[sn][1], ez_lo), (r_in[sn][0], r_in[sn][1], ez_hi), (r_in[s][0], r_in[s][1], ez_hi)],
            [(0.0, 0.0), (2.5, 0.0), (2.2, 1.0), (0.3, 1.0)],
            mat_idx=1,
        )
        # Eave fascia edge
        _quad(
            bm, uv_layer,
            [(r_out[s][0], r_out[s][1], ez_lo - ez_thick), (r_out[sn][0], r_out[sn][1], ez_lo - ez_thick), (r_out[sn][0], r_out[sn][1], ez_lo), (r_out[s][0], r_out[s][1], ez_lo)],
            [(0.0, 0.0), (2.5, 0.0), (2.5, 0.15), (0.0, 0.15)],
            mat_idx=1,
        )
        # Eave soffit
        _quad(
            bm, uv_layer,
            [(r_in[s][0], r_in[s][1], ez_lo), (r_in[sn][0], r_in[sn][1], ez_lo), (r_out[sn][0], r_out[sn][1], ez_lo - ez_thick), (r_out[s][0], r_out[s][1], ez_lo - ez_thick)],
            [(0.3, 0.0), (2.2, 0.0), (2.5, 1.0), (0.0, 1.0)],
            mat_idx=1,
        )
        # Inner ring backing closure so hisashi skirt is strictly watertight
        _quad(
            bm, uv_layer,
            [(r_in[s][0], r_in[s][1], ez_hi), (r_in[sn][0], r_in[sn][1], ez_hi), (r_in[sn][0], r_in[sn][1], ez_lo), (r_in[s][0], r_in[s][1], ez_lo)],
            [(0.3, 0.0), (2.2, 0.0), (2.2, 0.2), (0.3, 0.2)],
            mat_idx=1,
        )

    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    open_bnd = sum(1 for e in bm.edges if e.is_boundary)
    assert open_bnd == 0, f"nw_belfry piece1 has {open_bnd} open boundary edges!"

    base_mesh = bpy.data.meshes.new("nw_belfry_piece1_base")
    bm.to_mesh(base_mesh)
    bm.free()
    base_mesh.update()

    base_obj = bpy.data.objects.new("nw_belfry_piece1_base", base_mesh)
    bpy.context.scene.collection.objects.link(base_obj)
    base_obj.data.materials.append(g07._create_shikkui_material(size=1024))
    base_obj.data.materials.append(_create_kawara_material())
    base_obj.data.materials.append(_create_charred_cedar_material())

    g07.add_retaining_skirt(base_obj, "nw_belfry_piece1", skirt_depth=1.80, tuck=0.06, forced_uv=Vector((0.50, 0.06)))
    # Rotate ONLY Piece 1 180° around Z so its courtyard doorway & 2 windows
    # face glTF -Z (inside C1), matching Piece 2 (upper).
    base_obj.data.transform(Matrix.Rotation(math.pi, 4, "Z"))
    base_obj.data.update()
    g07.apply_clean_normals(base_obj, "nw_belfry_piece1")

    # Add a flush battered shikkui patch prism covering ONLY Piece 2's lower
    # doorway on upper's courtyard (+Y -> glTF -Z) face (X in [-1.25, 1.25],
    # Z in [4.62, 7.82]) while leaving Piece 2's 2 upper windows untouched.
    lo_ys = [
        v.co.y for v in upper.data.vertices
        if 1.4 <= abs(v.co.x) <= 2.2 and 5.0 <= v.co.z <= 5.6 and 2.4 <= v.co.y <= 3.05
    ]
    hi_ys = [
        v.co.y for v in upper.data.vertices
        if 1.4 <= abs(v.co.x) <= 2.2 and 7.1 <= v.co.z <= 7.6 and 2.4 <= v.co.y <= 3.05
    ]
    y_lo_ref = (sum(lo_ys) / len(lo_ys)) if lo_ys else 2.80
    y_hi_ref = (sum(hi_ys) / len(hi_ys)) if hi_ys else 2.68
    z_lo_ref, z_hi_ref = 5.30, 7.35
    slope_yz = (y_hi_ref - y_lo_ref) / (z_hi_ref - z_lo_ref)
    pz0, pz1 = 4.62, 7.82
    py0 = y_lo_ref + (pz0 - z_lo_ref) * slope_yz + 0.028
    py1 = y_lo_ref + (pz1 - z_lo_ref) * slope_yz + 0.028
    py_back = min(py0, py1) - 0.35
    px0, px1 = -1.25, 1.25

    u_p, v_p = 0.2986, 0.3883
    if upper.data.uv_layers.active is not None:
        u_uv = upper.data.uv_layers.active.data
        for poly in upper.data.polygons:
            c = poly.center
            if 1.4 <= abs(c.x) <= 2.3 and 5.5 <= c.z <= 6.8 and 2.4 <= c.y <= 3.05:
                uvs = [u_uv[li].uv for li in poly.loop_indices]
                if uvs:
                    u_p = sum(uv.x for uv in uvs) / len(uvs)
                    v_p = sum(uv.y for uv in uvs) / len(uvs)
                    break

    patch_uv = [
        (u_p - 0.002, v_p - 0.002),
        (u_p + 0.002, v_p - 0.002),
        (u_p + 0.002, v_p + 0.002),
        (u_p - 0.002, v_p + 0.002),
    ]

    p_bm = bmesh.new()
    p_uv = p_bm.loops.layers.uv.new("UVMap")
    _quad(p_bm, p_uv, [(px0, py0, pz0), (px1, py0, pz0), (px1, py1, pz1), (px0, py1, pz1)], patch_uv)
    _quad(p_bm, p_uv, [(px1, py_back, pz0), (px0, py_back, pz0), (px0, py_back, pz1), (px1, py_back, pz1)], patch_uv)
    _quad(p_bm, p_uv, [(px0, py_back, pz0), (px0, py0, pz0), (px0, py1, pz1), (px0, py_back, pz1)], patch_uv)
    _quad(p_bm, p_uv, [(px1, py0, pz0), (px1, py_back, pz0), (px1, py_back, pz1), (px1, py1, pz1)], patch_uv)
    _quad(p_bm, p_uv, [(px0, py_back, pz0), (px1, py_back, pz0), (px1, py0, pz0), (px0, py0, pz0)], patch_uv)
    _quad(p_bm, p_uv, [(px0, py1, pz1), (px1, py1, pz1), (px1, py_back, pz1), (px0, py_back, pz1)], patch_uv)
    bmesh.ops.remove_doubles(p_bm, verts=p_bm.verts[:], dist=1e-4)
    bmesh.ops.recalc_face_normals(p_bm, faces=p_bm.faces[:])
    assert sum(1 for e in p_bm.edges if e.is_boundary) == 0, "Piece 2 patch not watertight!"
    p_mesh = bpy.data.meshes.new("nw_belfry_piece2_patch")
    p_bm.to_mesh(p_mesh)
    p_bm.free()
    p_mesh.update()
    patch_obj = bpy.data.objects.new("nw_belfry_piece2_patch", p_mesh)
    bpy.context.scene.collection.objects.link(patch_obj)
    patch_obj.data.materials.append(upper.data.materials[0])
    g07.apply_clean_normals(patch_obj, "nw_belfry_piece2_patch")

    # Join Pieces 2+3 and Piece 2 doorway patch with Piece 1 into a single GLB
    bpy.ops.object.select_all(action="DESELECT")
    base_obj.select_set(True)
    patch_obj.select_set(True)
    upper.select_set(True)
    bpy.context.view_layer.objects.active = base_obj
    bpy.ops.object.join()
    base_obj.name = "w1_07_nw_belfry_3piece"

    _export_selected_glb(base_obj, os.path.join(ASSETS, "tsuma_w1_07_nw_belfry_3piece.glb"))


def build_wide_torii():
    """Clone tsuma_032_torii_amaterasu.glb and stretch only center horizontal beam spans
    between 0.35 < |x| <= 1.20 so pillars shift cleanly outward while keeping tablet,
    pillars, and kasagi tips rigid and undistorted.
    """
    bpy.ops.wm.read_factory_settings(use_empty=True)
    src = os.path.join(ASSETS, "tsuma_032_torii_amaterasu.glb")
    bpy.ops.import_scene.gltf(filepath=src)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    assert meshes, f"No mesh in {src}"

    for o in meshes:
        wm = o.matrix_world.copy()
        o.parent = None
        o.data.transform(wm)
        o.matrix_world = Matrix.Identity(4)

    obj = meshes[0]
    for extra in meshes[1:]:
        bpy.ops.object.select_all(action="DESELECT")
        extra.select_set(True)
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.join()

    scale_mid = (0.85 + 1.38) / 0.85
    for v in obj.data.vertices:
        ax = abs(v.co.x)
        sx = 1.0 if v.co.x >= 0.0 else -1.0
        if ax <= 0.35:
            pass
        elif ax <= 1.20:
            v.co.x = sx * (0.35 + (ax - 0.35) * scale_mid)
        else:
            v.co.x = v.co.x + sx * 1.38
    obj.data.update()
    obj.name = "a01_curved_torii_wide"

    # Measure inner/outer base pillar X in Blender Z in [0.0, 3.0]
    xs_pos = [v.co.x for v in obj.data.vertices if 0.0 <= v.co.z <= 3.0 and v.co.x > 0.0]
    print(f"WIDE_TORII pillar X+: [{min(xs_pos):.3f}, {max(xs_pos):.3f}]")

    _export_selected_glb(obj, os.path.join(ASSETS, "tsuma_032_torii_amaterasu_wide.glb"))


def main():
    os.makedirs(ASSETS, exist_ok=True)
    build_freestanding_straight("a")
    build_freestanding_straight("b")
    build_freestanding_corner()
    build_nw_belfry_3piece()
    build_wide_torii()
    print("ALL_AMATERASU_V2_ASSETS_BUILT_OK")


if __name__ == "__main__":
    main()
