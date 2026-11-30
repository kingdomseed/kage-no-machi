import math
import os
import bpy
import bmesh
from mathutils import Matrix, Vector

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
TEX_DIR = os.path.join(ROOT, "assets/textures")
ASSETS = os.path.join(ROOT, "assets/models")
OUT_DIR = "/tmp/tsuma_g07_st_w2_prototype"
os.makedirs(OUT_DIR, exist_ok=True)


# ---------------------------------------------------------------------------
# MATERIALS (Seamless 2K textures + Normal Maps, calibrated to #047 & st-07)
# ---------------------------------------------------------------------------
def load_image_pair(albedo_name, normal_name=None):
    alb = bpy.data.images.load(os.path.join(TEX_DIR, albedo_name), check_existing=True)
    alb.colorspace_settings.name = "sRGB"
    nrm = None
    if normal_name:
        nrm = bpy.data.images.load(os.path.join(TEX_DIR, normal_name), check_existing=True)
        nrm.colorspace_settings.name = "Non-Color"
    return alb, nrm


def make_graded_pbr_mat(
    name,
    albedo_name,
    normal_name=None,
    tint=(1.0, 1.0, 1.0, 1.0),
    hue=0.5,
    sat=1.0,
    val=1.0,
    roughness=0.80,
    normal_strength=0.85,
    specular=0.40,
):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = roughness
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = specular
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    alb_img, nrm_img = load_image_pair(albedo_name, normal_name)
    tex_alb = nt.nodes.new("ShaderNodeTexImage")
    tex_alb.image = alb_img

    hsv = nt.nodes.new("ShaderNodeHueSaturation")
    hsv.inputs["Hue"].default_value = hue
    hsv.inputs["Saturation"].default_value = sat
    hsv.inputs["Value"].default_value = val
    nt.links.new(tex_alb.outputs["Color"], hsv.inputs["Color"])

    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    mix.inputs["B"].default_value = tint
    nt.links.new(hsv.outputs["Color"], mix.inputs["A"])
    nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])

    if nrm_img:
        tex_nrm = nt.nodes.new("ShaderNodeTexImage")
        tex_nrm.image = nrm_img
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.inputs["Strength"].default_value = normal_strength
        nt.links.new(tex_nrm.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    return mat


def make_smooth_slate_mat(name):
    """Smooth matte ibushi-gawara dark slate ceramic for ridge beams & onigawara finials."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.44
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.55
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    alb_img, nrm_img = load_image_pair("shikkui_plaster.png", "shikkui_plaster_normal.png")
    tex_alb = nt.nodes.new("ShaderNodeTexImage")
    tex_alb.image = alb_img

    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    mix.inputs["B"].default_value = (0.048, 0.078, 0.132, 1.0)
    nt.links.new(tex_alb.outputs["Color"], mix.inputs["A"])
    nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])

    tex_nrm = nt.nodes.new("ShaderNodeTexImage")
    tex_nrm.image = nrm_img
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nmap.inputs["Strength"].default_value = 0.28
    nt.links.new(tex_nrm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def make_solid_mat(name, color, roughness=0.95, specular=0.05):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = roughness
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = specular
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def build_materials():
    castle_ishigaki = make_graded_pbr_mat(
        "ST_CastleIshigaki",
        "castle_ishigaki.png",
        "castle_ishigaki_normal.png",
        tint=(0.98, 0.87, 0.67, 1.0),
        sat=0.88,
        val=1.46,
        roughness=0.88,
        normal_strength=1.12,
        specular=0.24,
    )
    stone_quoin_coping = make_graded_pbr_mat(
        "ST_StoneQuoinCoping",
        "castle_ishigaki.png",
        "castle_ishigaki_normal.png",
        tint=(0.94, 0.86, 0.72, 1.0),
        sat=0.42,
        val=1.28,
        roughness=0.84,
        normal_strength=0.92,
        specular=0.28,
    )
    charred_cedar = make_graded_pbr_mat(
        "ST_CharredCedar",
        "cedar_timber.png",
        "cedar_timber_normal.png",
        tint=(0.30, 0.25, 0.22, 1.0),
        sat=0.45,
        val=0.70,
        roughness=0.78,
        normal_strength=0.90,
        specular=0.32,
    )
    shikkui = make_graded_pbr_mat(
        "ST_ShikkuiPlaster",
        "shikkui_plaster.png",
        "shikkui_plaster_normal.png",
        tint=(0.98, 0.93, 0.82, 1.0),
        sat=0.88,
        val=0.96,
        roughness=0.86,
        normal_strength=0.55,
        specular=0.20,
    )
    kawara = make_graded_pbr_mat(
        "ST_KawaraTile",
        "kawara_tile.png",
        "kawara_tile_normal.png",
        tint=(0.68, 0.80, 0.96, 1.0),
        hue=0.51,
        sat=1.18,
        val=0.82,
        roughness=0.52,
        normal_strength=1.10,
        specular=0.52,
    )
    smooth_slate = make_smooth_slate_mat("ST_SmoothSlate")
    window_shadow = make_solid_mat("ST_WindowShadow", (0.025, 0.022, 0.020, 1.0), roughness=0.95, specular=0.05)
    return {
        "ishigaki": castle_ishigaki,
        "coping": stone_quoin_coping,
        "cedar": charred_cedar,
        "plaster": shikkui,
        "kawara": kawara,
        "ridge": smooth_slate,
        "shadow": window_shadow,
    }


# ---------------------------------------------------------------------------
# GEOMETRY HELPERS (BMesh Mitered Sweeps, Sangi-zumi Quoins & Architectural Details)
# ---------------------------------------------------------------------------
def add_swept_closed_strip(
    bm, nodes_xy, profile_pts, mat_idx, u_scale=0.5, v_scale=0.5, cap_ends=True, swap_uv=False, uv_box=None
):
    """Sweep a closed 2D cross-section profile [(w, z), ...] along a mitered XY polyline."""
    n_pts = len(nodes_xy)
    n_prof = len(profile_pts)
    assert n_pts >= 2 and n_prof >= 3

    tangents = []
    normals = []
    cum_s = [0.0]
    for i in range(n_pts - 1):
        d = nodes_xy[i + 1] - nodes_xy[i]
        L = d.length
        assert L > 1e-4
        t = d / L
        tangents.append(t)
        normals.append(Vector((t.y, -t.x)))
        cum_s.append(cum_s[-1] + L)

    miters = []
    for i in range(n_pts):
        if i == 0:
            miters.append(normals[0].copy())
        elif i == n_pts - 1:
            miters.append(normals[-1].copy())
        else:
            navg = (normals[i - 1] + normals[i]).normalized()
            denom = max(0.35, navg.dot(normals[i - 1]))
            miters.append(navg / denom)

    sweep_pts = []
    sweep_miters = []
    sweep_s = []
    if uv_box is not None:
        for i in range(n_pts - 1):
            p_a = nodes_xy[i]
            p_b = nodes_xy[i + 1]
            L = (p_b - p_a).length
            n_sub = max(1, round(L / 1.6))
            for sub in range(n_sub):
                t_sub = sub / n_sub
                sweep_pts.append(p_a.lerp(p_b, t_sub))
                sweep_miters.append(miters[i] if sub == 0 else normals[i])
                sweep_s.append(cum_s[i] + L * t_sub)
        sweep_pts.append(nodes_xy[-1])
        sweep_miters.append(miters[-1])
        sweep_s.append(cum_s[-1])
    else:
        sweep_pts = list(nodes_xy)
        sweep_miters = miters
        sweep_s = cum_s

    rings = []
    for i in range(len(sweep_pts)):
        px, py = sweep_pts[i].x, sweep_pts[i].y
        mx, my = sweep_miters[i].x, sweep_miters[i].y
        ring = [bm.verts.new((px + w * mx, py + w * my, z)) for w, z in profile_pts]
        rings.append(ring)

    prof_u = [0.0]
    for k in range(1, n_prof + 1):
        w0, z0 = profile_pts[k - 1]
        w1, z1 = profile_pts[k % n_prof]
        prof_u.append(prof_u[-1] + math.hypot(w1 - w0, z1 - z0))

    uv_layer = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")
    created_faces = []

    def make_uv(su, pv):
        return Vector((pv, su)) if swap_uv else Vector((su, pv))

    for i in range(len(sweep_pts) - 1):
        r0 = rings[i]
        r1 = rings[i + 1]
        s0, s1 = sweep_s[i], sweep_s[i + 1]
        for k in range(n_prof):
            k2 = (k + 1) % n_prof
            f = bm.faces.new((r0[k], r1[k], r1[k2], r0[k2]))
            f.material_index = mat_idx
            if uv_box is not None:
                u0, b_v0, u1, b_v1 = uv_box
                su0 = u0 if (i % 2 == 0) else u1
                su1 = u1 if (i % 2 == 0) else u0
                tv0 = 1.0 - abs(2.0 * (prof_u[k] / prof_u[-1]) - 1.0)
                tv1 = 1.0 - abs(2.0 * (prof_u[k2] / prof_u[-1]) - 1.0)
                v0 = b_v0 + (b_v1 - b_v0) * tv0
                v1 = b_v0 + (b_v1 - b_v0) * tv1
                uvs = [make_uv(su0, v0), make_uv(su1, v0), make_uv(su1, v1), make_uv(su0, v1)]
            else:
                v0 = prof_u[k] * v_scale
                v1 = prof_u[k2] * v_scale
                uvs = [
                    make_uv(s0 * u_scale, v0),
                    make_uv(s1 * u_scale, v0),
                    make_uv(s1 * u_scale, v1),
                    make_uv(s0 * u_scale, v1),
                ]
            for loop, uv in zip(f.loops, uvs):
                loop[uv_layer].uv = uv
            created_faces.append(f)

    if cap_ends:
        for ring, s_pos in ((rings[0], 0.0), (list(reversed(rings[-1])), sweep_s[-1])):
            f = bm.faces.new(ring)
            f.material_index = mat_idx
            pts_list = profile_pts if s_pos == 0.0 else list(reversed(profile_pts))
            if uv_box is not None:
                u0, b_v0, u1, b_v1 = uv_box
                ws = [pt[0] for pt in profile_pts]
                zs = [pt[1] for pt in profile_pts]
                w_min, w_max = min(ws), max(ws)
                z_min, z_max = min(zs), max(zs)
                for loop, (w, z) in zip(f.loops, pts_list):
                    tu = (w - w_min) / max(1e-4, w_max - w_min)
                    tv = (z - z_min) / max(1e-4, z_max - z_min)
                    loop[uv_layer].uv = make_uv(u0 + (u1 - u0) * tu, b_v0 + (b_v1 - b_v0) * tv)
            else:
                for loop, (w, z) in zip(f.loops, pts_list):
                    loop[uv_layer].uv = make_uv((w + 1.0) * u_scale, z * v_scale)
            created_faces.append(f)

    bmesh.ops.recalc_face_normals(bm, faces=created_faces)
    return miters, tangents, normals, cum_s


def add_oriented_box(bm, center, x_axis, y_axis, z_axis, sx, sy, sz, mat_idx, uv_scale=0.5, vertical_grain=False):
    hx, hy, hz = sx * 0.5, sy * 0.5, sz * 0.5
    mat = Matrix((
        (x_axis.x * hx, y_axis.x * hy, z_axis.x * hz, center.x),
        (x_axis.y * hx, y_axis.y * hy, z_axis.y * hz, center.y),
        (x_axis.z * hx, y_axis.z * hy, z_axis.z * hz, center.z),
        (0.0, 0.0, 0.0, 1.0),
    ))
    res = bmesh.ops.create_cube(bm, size=2.0, matrix=mat)
    cverts = set(res["verts"])
    cfaces = [f for f in bm.faces if all(v in cverts for v in f.verts)]
    bmesh.ops.recalc_face_normals(bm, faces=cfaces)
    uv_layer = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")
    for f in cfaces:
        f.material_index = mat_idx
        n = f.normal
        for loop in f.loops:
            p = loop.vert.co - center
            lx, ly, lz = p.dot(x_axis), p.dot(y_axis), p.dot(z_axis)
            if abs(n.dot(z_axis)) > 0.7:
                loop[uv_layer].uv = Vector((lx * uv_scale + 0.5, ly * uv_scale + 0.5))
            elif abs(n.dot(y_axis)) > 0.7:
                loop[uv_layer].uv = (
                    Vector((lz * uv_scale + 0.5, lx * uv_scale + 0.5))
                    if vertical_grain
                    else Vector((lx * uv_scale + 0.5, lz * uv_scale + 0.5))
                )
            else:
                loop[uv_layer].uv = (
                    Vector((lz * uv_scale + 0.5, ly * uv_scale + 0.5))
                    if vertical_grain
                    else Vector((ly * uv_scale + 0.5, lz * uv_scale + 0.5))
                )


def add_battered_quad_prism(bm, bot_xy, top_xy, z_bot, z_top, mat_idx, uv_scale=0.45, uv_box=None):
    """Build a watertight 6-face hexahedron from 4 bottom XY points to 4 top XY points."""
    assert len(bot_xy) == 4 and len(top_xy) == 4
    vb = [bm.verts.new((p.x, p.y, z_bot)) for p in bot_xy]
    vt = [bm.verts.new((p.x, p.y, z_top)) for p in top_xy]
    faces = [
        bm.faces.new((vb[3], vb[2], vb[1], vb[0])),
        bm.faces.new((vt[0], vt[1], vt[2], vt[3])),
    ]
    for k in range(4):
        k2 = (k + 1) % 4
        faces.append(bm.faces.new((vb[k], vb[k2], vt[k2], vt[k])))
    bmesh.ops.recalc_face_normals(bm, faces=faces)
    uv_layer = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")
    for f in faces:
        f.material_index = mat_idx
        if uv_box is not None:
            u0, v0, u1, v1 = uv_box
            box_uvs = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
            for loop, uv in zip(f.loops, box_uvs):
                loop[uv_layer].uv = Vector(uv)
        else:
            n = f.normal
            for loop in f.loops:
                co = loop.vert.co
                if abs(n.z) > 0.7:
                    loop[uv_layer].uv = Vector((co.x * uv_scale, co.y * uv_scale))
                elif abs(n.x) >= abs(n.y):
                    loop[uv_layer].uv = Vector((co.y * uv_scale, co.z * uv_scale))
                else:
                    loop[uv_layer].uv = Vector((co.x * uv_scale, co.z * uv_scale))


def add_cylinder_segment(bm, p0, p1, radius, sides, mat_idx):
    """Build a crisp cylindrical drum (e.g., nokimarugawara eave medallion or ridge cap)."""
    axis = p1 - p0
    L = axis.length
    if L < 1e-5:
        return
    z_ax = axis / L
    ref = Vector((0.0, 0.0, 1.0)) if abs(z_ax.z) < 0.9 else Vector((1.0, 0.0, 0.0))
    x_ax = z_ax.cross(ref).normalized()
    y_ax = z_ax.cross(x_ax).normalized()
    uv_layer = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")

    ring0, ring1 = [], []
    for i in range(sides):
        a = 2.0 * math.pi * i / sides
        off = x_ax * (math.cos(a) * radius) + y_ax * (math.sin(a) * radius)
        ring0.append(bm.verts.new(p0 + off))
        ring1.append(bm.verts.new(p1 + off))

    faces = []
    for i in range(sides):
        j = (i + 1) % sides
        f = bm.faces.new((ring0[i], ring1[i], ring1[j], ring0[j]))
        f.material_index = mat_idx
        for loop in f.loops:
            loop[uv_layer].uv = Vector((i / sides, 0.5))
        faces.append(f)

    f0 = bm.faces.new(list(reversed(ring0)))
    f1 = bm.faces.new(ring1)
    for f in (f0, f1):
        f.material_index = mat_idx
        for k, loop in enumerate(f.loops):
            ang = 2.0 * math.pi * k / sides
            loop[uv_layer].uv = Vector((0.5 + 0.3 * math.cos(ang), 0.5 + 0.3 * math.sin(ang)))
        faces.append(f)
    bmesh.ops.recalc_face_normals(bm, faces=faces)


def add_swept_tube_along_3d(bm, pts3, half_profile_yz, mat_idx, u_scale=0.5, v_scale=0.5, closed_loop=True):
    assert len(pts3) >= 2
    n_p = len(pts3)
    uv_layer = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")
    rings = []
    cum_s = [0.0]
    for i in range(1, n_p):
        cum_s.append(cum_s[-1] + (pts3[i] - pts3[i - 1]).length)

    up_ref = Vector((0.0, 0.0, 1.0))
    for i in range(n_p):
        if i == 0:
            t = (pts3[1] - pts3[0]).normalized()
        elif i == n_p - 1:
            t = (pts3[-1] - pts3[-2]).normalized()
        else:
            t = ((pts3[i] - pts3[i - 1]).normalized() + (pts3[i + 1] - pts3[i]).normalized()).normalized()
        right = t.cross(up_ref)
        if right.length < 1e-4:
            right = Vector((1.0, 0.0, 0.0))
        else:
            right.normalize()
        up = right.cross(t).normalized()
        ring = [bm.verts.new(pts3[i] + right * rw + up * ru) for rw, ru in half_profile_yz]
        rings.append(ring)

    m = len(half_profile_yz)
    faces = []
    for i in range(n_p - 1):
        r0, r1 = rings[i], rings[i + 1]
        s0, s1 = cum_s[i], cum_s[i + 1]
        end_k = m if closed_loop else m - 1
        for k in range(end_k):
            k2 = (k + 1) % m
            f = bm.faces.new((r0[k], r1[k], r1[k2], r0[k2]))
            f.material_index = mat_idx
            for loop, uv in zip(
                f.loops,
                [
                    Vector((s0 * u_scale, k / max(1, m - 1) * v_scale)),
                    Vector((s1 * u_scale, k / max(1, m - 1) * v_scale)),
                    Vector((s1 * u_scale, (k + 1) / max(1, m - 1) * v_scale)),
                    Vector((s0 * u_scale, (k + 1) / max(1, m - 1) * v_scale)),
                ],
            ):
                loop[uv_layer].uv = uv
            faces.append(f)

    if closed_loop:
        f_start = bm.faces.new(rings[0])
        f_start.material_index = mat_idx
        f_end = bm.faces.new(list(reversed(rings[-1])))
        f_end.material_index = mat_idx
        faces.extend((f_start, f_end))

    bmesh.ops.recalc_face_normals(bm, faces=faces)


def add_onigawara(bm, pos3, dir_xy, mat_idx, scale=1.0):
    """Sculpt a curved Japanese crescent saddle onigawara crest with corner ears
    and a cylindrical central medallion disc."""
    fwd = Vector((dir_xy.x, dir_xy.y, 0.0)).normalized()
    right = Vector((fwd.y, -fwd.x, 0.0))
    up = Vector((0.0, 0.0, 1.0))

    shield_xy = [
        (-0.115 * scale, -0.02 * scale),
        ( 0.115 * scale, -0.02 * scale),
        ( 0.135 * scale,  0.14 * scale),
        ( 0.155 * scale,  0.24 * scale),
        ( 0.085 * scale,  0.20 * scale),
        ( 0.000,          0.22 * scale),
        (-0.085 * scale,  0.20 * scale),
        (-0.155 * scale,  0.24 * scale),
        (-0.135 * scale,  0.14 * scale),
    ]
    uv_layer = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")
    v_front, v_back = [], []
    half_t = 0.055 * scale
    for sx, sz in shield_xy:
        p_base = pos3 + right * sx + up * sz
        v_front.append(bm.verts.new(p_base - fwd * half_t))
        v_back.append(bm.verts.new(p_base + fwd * half_t))

    faces = []
    n_s = len(shield_xy)
    for i in range(n_s):
        j = (i + 1) % n_s
        f = bm.faces.new((v_front[i], v_back[i], v_back[j], v_front[j]))
        f.material_index = mat_idx
        for loop in f.loops:
            loop[uv_layer].uv = Vector((0.5, 0.5))
        faces.append(f)
    ff = bm.faces.new(list(reversed(v_front)))
    fb = bm.faces.new(v_back)
    for f in (ff, fb):
        f.material_index = mat_idx
        for loop in f.loops:
            loop[uv_layer].uv = Vector((0.5, 0.5))
        faces.append(f)
    bmesh.ops.recalc_face_normals(bm, faces=faces)

    boss_c = pos3 + up * (0.11 * scale)
    add_cylinder_segment(
        bm,
        boss_c - fwd * (0.072 * scale),
        boss_c + fwd * (0.072 * scale),
        0.058 * scale,
        12,
        mat_idx,
    )


def add_corner_hip_cap(bm, base_pos3, dir_xy, mat_idx):
    """Curved corner hip terminal finial with round medallion end-cap."""
    fwd = Vector((dir_xy.x, dir_xy.y, 0.0)).normalized()
    up = Vector((0.0, 0.0, 1.0))
    add_cylinder_segment(
        bm,
        base_pos3 - fwd * 0.05 + up * 0.03,
        base_pos3 + fwd * 0.09 + up * 0.06,
        0.064,
        10,
        mat_idx,
    )


# ---------------------------------------------------------------------------
# CONTINUOUS SHADOW TACTICS AMATERASU ISHIGAKI BASTION FLIGHT BUILDER (W2)
# ---------------------------------------------------------------------------
def ishigaki_half_w(dz):
    """Piecewise-linear fortress ogi-no-kobai batter width at height dz."""
    knots = [(-3.60, 1.42), (0.00, 0.98), (1.08, 0.81), (2.16, 0.69)]
    if dz <= knots[0][0]:
        return knots[0][1]
    if dz >= knots[-1][0]:
        return knots[-1][1]
    for i in range(len(knots) - 1):
        z0, w0 = knots[i]
        z1, w1 = knots[i + 1]
        if z0 <= dz <= z1:
            t = (dz - z0) / (z1 - z0)
            return w0 + (w1 - w0) * t
    return knots[-1][1]


def build_st_bastion_flight(name, points_xy, base_z, mats, start_open=True, end_open=True):
    mat_list = [
        mats["ishigaki"],  # 0
        mats["coping"],    # 1
        mats["cedar"],     # 2
        mats["plaster"],   # 3
        mats["kawara"],    # 4
        mats["ridge"],     # 5
        mats["shadow"],    # 6
    ]
    bm = bmesh.new()
    bm.loops.layers.uv.new("UVMap")

    # 1. Monumental Full-Depth Battered Ishigaki Rampart (-3.60 .. +2.16 m)
    ishigaki_prof = [
        (-1.42, base_z - 3.60),
        ( 1.42, base_z - 3.60),
        ( 0.98, base_z + 0.00),
        ( 0.81, base_z + 1.08),
        ( 0.69, base_z + 2.16),
        (-0.69, base_z + 2.16),
        (-0.81, base_z + 1.08),
        (-0.98, base_z + 0.00),
    ]
    miters, tangents, normals, cum_s = add_swept_closed_strip(
        bm, points_xy, ishigaki_prof, mat_idx=0, u_scale=0.40, v_scale=0.40, cap_ends=True
    )

    # 2. Heavy Beveled Dressed Granite Parapet Coping (+2.16 .. +2.30 m)
    coping_prof = [
        (-0.76, base_z + 2.16),
        ( 0.76, base_z + 2.16),
        ( 0.75, base_z + 2.25),
        ( 0.66, base_z + 2.30),
        (-0.66, base_z + 2.30),
        (-0.75, base_z + 2.25),
    ]
    add_swept_closed_strip(bm, points_xy, coping_prof, mat_idx=1, uv_box=(0.73, 0.70, 0.91, 0.83))

    # 3. Fortified Shikkui Plaster Parapet & Heavy Cedar Framing (+2.30 .. +3.58 m)
    dodai_prof = [
        (-0.54, base_z + 2.30),
        ( 0.54, base_z + 2.30),
        ( 0.54, base_z + 2.48),
        (-0.54, base_z + 2.48),
    ]
    add_swept_closed_strip(bm, points_xy, dodai_prof, mat_idx=2, u_scale=0.55, v_scale=0.55)

    plaster_prof = [
        (-0.46, base_z + 2.48),
        ( 0.46, base_z + 2.48),
        ( 0.46, base_z + 3.54),
        ( 0.00, base_z + 4.28),
        (-0.46, base_z + 3.54),
    ]
    add_swept_closed_strip(bm, points_xy, plaster_prof, mat_idx=3, u_scale=0.34, v_scale=0.34)

    nuki_prof = [
        (-0.50, base_z + 3.20),
        ( 0.50, base_z + 3.20),
        ( 0.50, base_z + 3.31),
        (-0.50, base_z + 3.31),
    ]
    add_swept_closed_strip(bm, points_xy, nuki_prof, mat_idx=2, u_scale=0.55, v_scale=0.55)

    keta_prof = [
        (-0.52, base_z + 3.44),
        ( 0.52, base_z + 3.44),
        ( 0.52, base_z + 3.58),
        (-0.52, base_z + 3.58),
    ]
    add_swept_closed_strip(bm, points_xy, keta_prof, mat_idx=2, u_scale=0.55, v_scale=0.55)

    n_pts = len(points_xy)
    for i, p in enumerate(points_xy):
        if i == 0:
            if not start_open:
                continue
            t_dir = tangents[0]
            n_dir = Vector((t_dir.y, -t_dir.x, 0.0))
            add_oriented_box(
                bm,
                Vector((p.x, p.y, base_z + 2.96)),
                Vector((t_dir.x, t_dir.y, 0.0)),
                n_dir,
                Vector((0.0, 0.0, 1.0)),
                0.22, 1.04, 1.24,
                mat_idx=2, uv_scale=0.55, vertical_grain=True,
            )
        elif i == n_pts - 1:
            if not end_open:
                continue
            t_dir = tangents[-1]
            n_dir = Vector((t_dir.y, -t_dir.x, 0.0))
            add_oriented_box(
                bm,
                Vector((p.x, p.y, base_z + 2.96)),
                Vector((t_dir.x, t_dir.y, 0.0)),
                n_dir,
                Vector((0.0, 0.0, 1.0)),
                0.22, 1.04, 1.24,
                mat_idx=2, uv_scale=0.55, vertical_grain=True,
            )
        else:
            m_vec = miters[i]
            m_unit = m_vec.normalized()
            t_bisect = Vector((-m_unit.y, m_unit.x, 0.0))
            m3 = Vector((m_unit.x, m_unit.y, 0.0))
            for side in (-1.0, 1.0):
                c_xy = p + m_vec * (side * 0.46) - m_unit * (side * 0.05)
                add_oriented_box(
                    bm,
                    Vector((c_xy.x, c_xy.y, base_z + 2.96)),
                    t_bisect,
                    m3,
                    Vector((0.0, 0.0, 1.0)),
                    0.22, 0.18, 1.24,
                    mat_idx=2, uv_scale=0.55, vertical_grain=True,
                )

    # Precompute corner turn metrics
    turn_signs = [0.0] * n_pts
    half_angles = [0.0] * n_pts
    miter_proj = [0.0] * n_pts
    for i in range(1, n_pts - 1):
        t0, t1 = tangents[i - 1], tangents[i]
        cz = t0.x * t1.y - t0.y * t1.x
        dt = max(-0.999, min(0.999, t0.dot(t1)))
        ang = math.acos(dt)
        turn_signs[i] = 1.0 if cz >= 0 else -1.0
        half_angles[i] = ang * 0.5
        miter_proj[i] = math.tan(half_angles[i])

    # 4. Interlocking Alternating Sangi-zumi Corner Quoins at outer convex corners
    QUOIN_UV_PATCHES = [
        (0.73, 0.70, 0.91, 0.83),
        (0.27, 0.43, 0.45, 0.56),
        (0.73, 0.44, 0.90, 0.57),
        (0.45, 0.23, 0.62, 0.35),
        (0.46, 0.86, 0.65, 0.96),
    ]
    for i in range(1, n_pts - 1):
        p = points_xy[i]
        t_in = tangents[i - 1]
        t_out = tangents[i]
        len_in = (points_xy[i] - points_xy[i - 1]).length
        len_out = (points_xy[i + 1] - points_xy[i]).length
        out_sign = turn_signs[i]
        m_out = miters[i] * out_sign
        n_in_out = normals[i - 1] * out_sign
        n_out_out = normals[i] * out_sign

        for c in range(6):
            dz_bot = -0.36 + c * 0.42 + 0.015
            dz_top = min(2.16, -0.36 + (c + 1) * 0.42 - (0.0 if c == 5 else 0.015))
            L_in, L_out = (0.94, 0.48) if (c % 2 == 0) else (0.48, 0.94)
            L_in = min(L_in, 0.35 * len_in)
            L_out = min(L_out, 0.35 * len_out)

            wb_ext = ishigaki_half_w(dz_bot) + 0.044
            wb_bur = ishigaki_half_w(dz_bot) - 0.34
            wt_ext = ishigaki_half_w(dz_top) + 0.044
            wt_bur = ishigaki_half_w(dz_top) - 0.34

            patch_a = QUOIN_UV_PATCHES[(c + i) % len(QUOIN_UV_PATCHES)]
            patch_b = QUOIN_UV_PATCHES[(c + i + 2) % len(QUOIN_UV_PATCHES)]

            q0b = p + m_out * wb_ext
            q3b = p + m_out * wb_bur
            q1b = p - t_in * L_in + n_in_out * wb_ext
            q2b = p - t_in * L_in + n_in_out * wb_bur

            q0t = p + m_out * wt_ext
            q3t = p + m_out * wt_bur
            q1t = p - t_in * L_in + n_in_out * wt_ext
            q2t = p - t_in * L_in + n_in_out * wt_bur
            add_battered_quad_prism(
                bm, [q0b, q1b, q2b, q3b], [q0t, q1t, q2t, q3t], base_z + dz_bot, base_z + dz_top, mat_idx=1, uv_box=patch_a
            )

            q5b = p + t_out * L_out + n_out_out * wb_ext
            q4b = p + t_out * L_out + n_out_out * wb_bur
            q5t = p + t_out * L_out + n_out_out * wt_ext
            q4t = p + t_out * L_out + n_out_out * wt_bur
            add_battered_quad_prism(
                bm, [q0b, q3b, q4b, q5b], [q0t, q3t, q4t, q5t], base_z + dz_bot, base_z + dz_top, mat_idx=1, uv_box=patch_b
            )

    # 5. Monumental Crane Blue-Slate Kawara Bastion Roof (+-1.18 m eaves, +0.26 m gable overhang)
    roof_pts = [p.copy() for p in points_xy]
    if start_open:
        roof_pts[0] = roof_pts[0] - tangents[0] * 0.26
    if end_open:
        roof_pts[-1] = roof_pts[-1] + tangents[-1] * 0.26

    fascia_prof = [
        (-1.15, base_z + 3.53),
        (-0.44, base_z + 3.54),
        ( 0.00, base_z + 4.21),
        ( 0.44, base_z + 3.54),
        ( 1.15, base_z + 3.53),
        ( 1.16, base_z + 3.59),
        ( 0.78, base_z + 3.74),
        ( 0.41, base_z + 3.97),
        ( 0.00, base_z + 4.26),
        (-0.41, base_z + 3.97),
        (-0.78, base_z + 3.74),
        (-1.16, base_z + 3.59),
    ]
    add_swept_closed_strip(bm, roof_pts, fascia_prof, mat_idx=2, u_scale=0.55, v_scale=0.55)

    kawara_prof = [
        (-1.18, base_z + 3.56),
        (-0.79, base_z + 3.73),
        (-0.41, base_z + 3.97),
        ( 0.00, base_z + 4.28),
        ( 0.41, base_z + 3.97),
        ( 0.79, base_z + 3.73),
        ( 1.18, base_z + 3.56),
        ( 1.18, base_z + 3.61),
        ( 0.79, base_z + 3.79),
        ( 0.41, base_z + 4.03),
        ( 0.00, base_z + 4.33),
        (-0.41, base_z + 4.03),
        (-0.79, base_z + 3.79),
        (-1.18, base_z + 3.61),
    ]
    add_swept_closed_strip(bm, roof_pts, kawara_prof, mat_idx=4, u_scale=0.45, v_scale=0.75)

    mune_pts = [p.copy() for p in points_xy]
    if start_open:
        mune_pts[0] = mune_pts[0] - tangents[0] * 0.29
    if end_open:
        mune_pts[-1] = mune_pts[-1] + tangents[-1] * 0.29

    mune_prof = [
        (-0.145, base_z + 4.30),
        ( 0.145, base_z + 4.30),
        ( 0.135, base_z + 4.395),
        ( 0.108, base_z + 4.415),
        ( 0.095, base_z + 4.450),
        ( 0.068, base_z + 4.510),
        ( 0.000, base_z + 4.540),
        (-0.068, base_z + 4.510),
        (-0.095, base_z + 4.450),
        (-0.108, base_z + 4.415),
        (-0.135, base_z + 4.395),
    ]
    add_swept_closed_strip(bm, mune_pts, mune_prof, mat_idx=5, u_scale=0.60, v_scale=0.60)

    def safe_s_bounds(seg_i, w_lat, margin=0.18):
        L = (points_xy[seg_i + 1] - points_xy[seg_i]).length
        s_lo = margin
        if seg_i > 0:
            proj_start = (-turn_signs[seg_i] * w_lat) * miter_proj[seg_i]
            s_lo = max(s_lo, abs(proj_start) + margin)
        s_hi = L - margin
        if seg_i + 1 < n_pts - 1:
            proj_end = (-turn_signs[seg_i + 1] * w_lat) * miter_proj[seg_i + 1]
            s_hi = min(s_hi, L - abs(proj_end) - margin)
        return s_lo, s_hi

    def slope_z_at(w):
        knots = [(0.07, 4.305), (0.42, 4.020), (0.80, 3.780), (1.20, 3.595)]
        if w <= knots[0][0]:
            return knots[0][1]
        if w >= knots[-1][0]:
            return knots[-1][1]
        for idx in range(len(knots) - 1):
            w0, z0 = knots[idx]
            w1, z1 = knots[idx + 1]
            if w0 <= w <= w1:
                t = (w - w0) / (w1 - w0)
                return z0 + (z1 - z0) * t
        return knots[-1][1]

    def hip_clipped_w_range(seg_i, side, s, w_lo_cap=0.07, w_hi_cap=1.20, clearance=0.065):
        L = (points_xy[seg_i + 1] - points_xy[seg_i]).length
        w0, w1 = w_lo_cap, w_hi_cap

        if seg_i > 0:
            alpha = side * miters[seg_i].dot(tangents[seg_i])
            if alpha > 1e-4:
                if s <= 0.0:
                    return None
                w1 = min(w1, s / alpha - clearance)
            elif alpha < -1e-4:
                if s < 0.0:
                    w0 = max(w0, s / alpha + clearance)
        else:
            if start_open and s < -0.18:
                return None
            if not start_open and s < 0.05:
                return None

        if seg_i + 1 < n_pts - 1:
            beta = side * miters[seg_i + 1].dot(tangents[seg_i])
            if beta < -1e-4:
                if s >= L:
                    return None
                w1 = min(w1, (s - L) / beta - clearance)
            elif beta > 1e-4:
                if s > L:
                    w0 = max(w0, (s - L) / beta + clearance)
        else:
            if end_open and s > L + 0.18:
                return None
            if not end_open and s > L - 0.05:
                return None

        if w1 <= w0 + 0.15:
            return None
        return (w0, w1)

    rib_prof = [
        (-0.040, 0.0),
        (-0.028, 0.028),
        ( 0.000, 0.040),
        ( 0.028, 0.028),
        ( 0.040, 0.0),
        ( 0.000, -0.012),
    ]

    # 6. Bay Hashira Posts, Barred Fortress Windows (Renji-koshi), Taruki Rafters & Marugawara Tiles
    for k in range(n_pts - 1):
        p0 = points_xy[k]
        t_k = tangents[k]
        n_k = normals[k]
        L = (points_xy[k + 1] - p0).length
        t3 = Vector((t_k.x, t_k.y, 0.0))
        n3 = Vector((n_k.x, n_k.y, 0.0))
        up3 = Vector((0.0, 0.0, 1.0))

        # 6a. Bay hashira posts & barred fortress windows
        p_lo, p_hi = safe_s_bounds(k, 0.56, margin=0.45)
        if p_hi > p_lo + 0.6:
            n_bays = max(1, round((p_hi - p_lo) / 2.8))
            bay_len = (p_hi - p_lo) / n_bays
            for b in range(1, n_bays):
                s = p_lo + bay_len * b
                pos = p0 + t_k * s
                add_oriented_box(
                    bm,
                    Vector((pos.x, pos.y, base_z + 2.96)),
                    t3, n3, up3,
                    0.18, 1.02, 1.24,
                    mat_idx=2, uv_scale=0.55, vertical_grain=True,
                )

            if bay_len >= 1.85:
                for b in range(n_bays):
                    s_mid = p_lo + (b + 0.5) * bay_len
                    mid_xy = p0 + t_k * s_mid
                    for side in (-1.0, 1.0):
                        # Shadow recess backing inside window aperture
                        add_oriented_box(
                            bm,
                            Vector((mid_xy.x + n_k.x * side * 0.470, mid_xy.y + n_k.y * side * 0.470, base_z + 2.94)),
                            t3, n3, up3, 0.78, 0.016, 0.40, mat_idx=6,
                        )
                        # 5 vertical dark-cedar lattice bars
                        for ds in (-0.26, -0.13, 0.0, 0.13, 0.26):
                            bar_xy = mid_xy + t_k * ds + n_k * (side * 0.492)
                            add_oriented_box(
                                bm,
                                Vector((bar_xy.x, bar_xy.y, base_z + 2.94)),
                                t3, n3, up3, 0.036, 0.036, 0.40, mat_idx=2, uv_scale=0.75, vertical_grain=True,
                            )
                        # Top lintel, projecting sill & left/right jambs
                        add_oriented_box(
                            bm,
                            Vector((mid_xy.x + n_k.x * side * 0.498, mid_xy.y + n_k.y * side * 0.498, base_z + 3.16)),
                            t3, n3, up3, 0.94, 0.078, 0.068, mat_idx=2, uv_scale=0.65,
                        )
                        add_oriented_box(
                            bm,
                            Vector((mid_xy.x + n_k.x * side * 0.506, mid_xy.y + n_k.y * side * 0.506, base_z + 2.71)),
                            t3, n3, up3, 0.98, 0.095, 0.072, mat_idx=2, uv_scale=0.65,
                        )
                        for ds in (-0.43, 0.43):
                            j_xy = mid_xy + t_k * ds + n_k * (side * 0.495)
                            add_oriented_box(
                                bm,
                                Vector((j_xy.x, j_xy.y, base_z + 2.94)),
                                t3, n3, up3, 0.072, 0.072, 0.44, mat_idx=2, uv_scale=0.65, vertical_grain=True,
                            )

        # 6b. Hip-clipped taruki rafters, 3D marugawara ribs & eave drums
        for side in (-1.0, 1.0):
            s_min = -0.18 if (k == 0 and start_open) else 0.0
            if k > 0:
                alpha = side * miters[k].dot(t_k)
                if alpha < -1e-4:
                    s_min = 1.20 * alpha
            s_max = (L + 0.18) if (k == n_pts - 2 and end_open) else L
            if k + 1 < n_pts - 1:
                beta = side * miters[k + 1].dot(t_k)
                if beta > 1e-4:
                    s_max = L + 1.20 * beta

            i_raf_start = int(math.ceil((s_min + 0.08) / 0.42))
            i_raf_end = int(math.floor((s_max - 0.08) / 0.42))
            for ir in range(i_raf_start, i_raf_end + 1):
                s = ir * 0.42
                rng = hip_clipped_w_range(k, side, s, w_lo_cap=0.48, w_hi_cap=1.13, clearance=0.065)
                if not rng:
                    continue
                rw0, rw1 = rng
                p_start = Vector((p0.x + t_k.x * s + n_k.x * (side * rw0), p0.y + t_k.y * s + n_k.y * (side * rw0), base_z + slope_z_at(rw0) - 0.10))
                p_end = Vector((p0.x + t_k.x * s + n_k.x * (side * rw1), p0.y + t_k.y * s + n_k.y * (side * rw1), base_z + slope_z_at(rw1) - 0.10))
                rvec = p_end - p_start
                rlen = rvec.length
                if rlen < 0.16:
                    continue
                rdir = rvec / rlen
                rperp = t3.cross(rdir).normalized()
                if rperp.z < 0:
                    rperp = -rperp
                add_oriented_box(bm, p_start.lerp(p_end, 0.5), t3, rdir, rperp, 0.064, rlen, 0.076, mat_idx=2, uv_scale=0.65)

            i_rib_start = int(math.ceil((s_min + 0.06) / 0.32))
            i_rib_end = int(math.floor((s_max - 0.06) / 0.32))
            for it in range(i_rib_start, i_rib_end + 1):
                s = it * 0.32
                rng = hip_clipped_w_range(k, side, s, w_lo_cap=0.07, w_hi_cap=1.20, clearance=0.070)
                if not rng:
                    continue
                rw0, rw1 = rng
                knots = [rw0] + [wk for wk in (0.42, 0.80) if rw0 + 0.05 < wk < rw1 - 0.05] + [rw1]
                base_xy = p0 + t_k * s
                pts3 = [
                    Vector((base_xy.x + n_k.x * (side * wk), base_xy.y + n_k.y * (side * wk), base_z + slope_z_at(wk)))
                    for wk in knots
                ]
                add_swept_tube_along_3d(bm, pts3, rib_prof, mat_idx=4, u_scale=0.6, v_scale=0.6)

                if rw1 >= 1.18:
                    eave_t = (pts3[-1] - pts3[-2]).normalized()
                    eave_p = pts3[-1] + Vector((0.0, 0.0, 0.008))
                    add_cylinder_segment(bm, eave_p - eave_t * 0.015, eave_p + eave_t * 0.028, 0.048, 10, mat_idx=5)

    # 7. Corner Diagonal Hip Ridges (Kudari-mune) + Bold Outward Crescent Onigawara
    for i in range(1, n_pts - 1):
        p = points_xy[i]
        m = miters[i]
        out_sign = turn_signs[i]
        out_hip_xy = (m * out_sign).normalized()
        ridge_p = Vector((p.x, p.y, base_z + 4.46))
        corner_eave_p = Vector((p.x + out_sign * m.x * 1.20, p.y + out_sign * m.y * 1.20, base_z + 3.63))
        mid1 = ridge_p.lerp(corner_eave_p, 0.33) + Vector((0, 0, -0.060))
        mid2 = ridge_p.lerp(corner_eave_p, 0.66) + Vector((0, 0, -0.055))
        hip_prof = [
            (-0.092, -0.025),
            ( 0.092, -0.025),
            ( 0.080,  0.052),
            ( 0.052,  0.090),
            ( 0.000,  0.108),
            (-0.052,  0.090),
            (-0.080,  0.052),
        ]
        add_swept_tube_along_3d(bm, [ridge_p, mid1, mid2, corner_eave_p], hip_prof, mat_idx=5, u_scale=0.6, v_scale=0.6)
        add_corner_hip_cap(bm, corner_eave_p, corner_eave_p - ridge_p, mat_idx=5)
        add_onigawara(bm, Vector((p.x, p.y, base_z + 4.46)), out_hip_xy, mat_idx=5, scale=1.22)

    # 8. Closed Overhanging Gable Bargeboards (Hafu), King-Post (Tsuka) & Crescent Onigawaras
    def build_open_gable_end(p_wall, t_outward, n_dir):
        p_gable = p_wall + t_outward * 0.25
        t3 = Vector((t_outward.x, t_outward.y, 0.0))
        n3 = Vector((n_dir.x, n_dir.y, 0.0))
        up3 = Vector((0.0, 0.0, 1.0))

        add_onigawara(bm, Vector((p_wall.x + t_outward.x * 0.27, p_wall.y + t_outward.y * 0.27, base_z + 4.42)), t_outward, mat_idx=5, scale=1.14)

        add_oriented_box(
            bm,
            Vector((p_wall.x + t_outward.x * 0.11, p_wall.y + t_outward.y * 0.11, base_z + 3.55)),
            t3, n3, up3, 0.22, 1.04, 0.13, mat_idx=2, uv_scale=0.65,
        )
        add_oriented_box(
            bm,
            Vector((p_wall.x + t_outward.x * 0.11, p_wall.y + t_outward.y * 0.11, base_z + 3.90)),
            t3, n3, up3, 0.18, 0.12, 0.62, mat_idx=2, uv_scale=0.65, vertical_grain=True,
        )
        add_oriented_box(
            bm,
            Vector((p_wall.x + t_outward.x * 0.13, p_wall.y + t_outward.y * 0.13, base_z + 4.22)),
            t3, n3, up3, 0.24, 0.14, 0.14, mat_idx=2, uv_scale=0.65,
        )

        for side in (-1.0, 1.0):
            top = Vector((p_gable.x, p_gable.y, base_z + 4.24))
            bot = Vector((p_gable.x + n_dir.x * side * 1.19, p_gable.y + n_dir.y * side * 1.19, base_z + 3.55))
            d_slope = (bot - top).normalized()
            up_b = d_slope.cross(t3).normalized()
            if up_b.z < 0:
                up_b = -up_b
            add_oriented_box(bm, top.lerp(bot, 0.5), t3, d_slope, up_b, 0.072, (bot - top).length + 0.05, 0.13, mat_idx=2, uv_scale=0.65)

    if start_open:
        build_open_gable_end(points_xy[0], -tangents[0], normals[0])
    if end_open:
        build_open_gable_end(points_xy[-1], tangents[-1], normals[-1])

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    for m in mat_list:
        obj.data.materials.append(m)

    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(32.0))
    wn = obj.modifiers.new("WN", "WEIGHTED_NORMAL")
    wn.mode = "FACE_AREA"
    wn.weight = 50
    wn.keep_sharp = True
    bpy.ops.object.modifier_apply(modifier=wn.name)
    obj.data.update()

    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    print(f"PROTOTYPE {name}: verts={len(obj.data.vertices)}, tris={tris}")
    return obj, tris


# ---------------------------------------------------------------------------
# DIORAMA SCENE & CAMERAS
# ---------------------------------------------------------------------------
def build_terrain_mesh(name):
    """Create kaido-earth courtyard blending into mossy hillside rising +1.00 m."""
    bm = bmesh.new()
    nx, ny = 84, 64
    x0, x1 = -18.0, 38.0
    y0, y1 = -20.0, 28.0
    grid = []
    grass_weights = []
    for iy in range(ny + 1):
        row = []
        grow = []
        y = y0 + (y1 - y0) * (iy / ny)
        for ix in range(nx + 1):
            x = x0 + (x1 - x0) * (ix / nx)
            t_hill = max(0.0, min(1.0, (y - 6.5) / 5.0))
            s_hill = t_hill * t_hill * (3.0 - 2.0 * t_hill)
            z = 1.00 * s_hill
            t_east = max(0.0, min(1.0, (x - 11.0) / 5.0)) * 0.65
            row.append(bm.verts.new((x, y, z)))
            grow.append(min(1.0, max(s_hill, t_east)))
        grid.append(row)
        grass_weights.append(grow)

    for iy in range(ny):
        for ix in range(nx):
            f = bm.faces.new((grid[iy][ix], grid[iy][ix + 1], grid[iy + 1][ix + 1], grid[iy + 1][ix]))
            f.smooth = True

    uv_layer = bm.loops.layers.uv.new("UVMap")
    col_layer = bm.loops.layers.float_color.new("GrassBlend")
    v_w = {}
    for iy in range(ny + 1):
        for ix in range(nx + 1):
            v_w[grid[iy][ix]] = grass_weights[iy][ix]
    for f in bm.faces:
        for loop in f.loops:
            p = loop.vert.co
            loop[uv_layer].uv = Vector((p.x * 0.18, p.y * 0.18))
            w = v_w[loop.vert]
            loop[col_layer] = (w, w, w, 1.0)

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()

    mat = bpy.data.materials.new("GroundEarthGrass")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.90
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.18
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    earth_img = bpy.data.images.load(os.path.join(TEX_DIR, "kaido_earth.png"), check_existing=True)
    earth_img.colorspace_settings.name = "sRGB"
    moss_img = bpy.data.images.load(os.path.join(TEX_DIR, "meadow_moss.png"), check_existing=True)
    moss_img.colorspace_settings.name = "sRGB"

    tex_e = nt.nodes.new("ShaderNodeTexImage")
    tex_e.image = earth_img
    tex_m = nt.nodes.new("ShaderNodeTexImage")
    tex_m.image = moss_img
    attr = nt.nodes.new("ShaderNodeAttribute")
    attr.attribute_name = "GrassBlend"

    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    nt.links.new(attr.outputs["Fac"], mix.inputs["Factor"])
    nt.links.new(tex_e.outputs["Color"], mix.inputs["A"])
    nt.links.new(tex_m.outputs["Color"], mix.inputs["B"])
    nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])

    obj = bpy.data.objects.new(name, mesh)
    obj.data.materials.append(mat)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def import_reference_asset(glb_path, loc, rot_z_deg=0.0):
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=glb_path)
    for o in bpy.context.scene.objects:
        if o not in before and o.parent is None:
            o.rotation_mode = "XYZ"
            o.location = Vector(loc)
            o.rotation_euler = (0.0, 0.0, math.radians(rot_z_deg))


def setup_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Base Contrast"

    world = bpy.data.worlds.new("STWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (0.64, 0.72, 0.82, 1.0)
    bg.inputs[1].default_value = 0.85

    def add_light(name, ltype, loc, rot_deg, energy, color=(1, 1, 1), size=12.0):
        ld = bpy.data.lights.new(name, type=ltype)
        ld.energy = energy
        ld.color = color
        if ltype == "AREA":
            ld.size = size
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        lo.rotation_euler = tuple(math.radians(a) for a in rot_deg)
        scene.collection.objects.link(lo)

    add_light("KeySun", "SUN", (20, -20, 28), (46, 10, 36), 3.1, (1.0, 0.96, 0.89))
    add_light("SkyFill", "AREA", (-14, 18, 22), (52, 0, -140), 1200.0, (0.80, 0.88, 1.0), size=20.0)
    add_light("WarmRim", "AREA", (22, 24, 16), (62, 0, 145), 700.0, (1.0, 0.94, 0.84), size=18.0)

    cam_d = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    scene.camera = cam
    return scene, cam


def render_shot(scene, cam, fname, loc, tgt, w, h, lens=40):
    scene.render.resolution_x = w
    scene.render.resolution_y = h
    cam.location = Vector(loc)
    cam.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    cam.data.type = "PERSP"
    cam.data.lens = lens
    scene.render.filepath = os.path.join(OUT_DIR, fname)
    bpy.ops.render.render(write_still=True)


def main():
    scene, cam = setup_scene()
    mats = build_materials()
    build_terrain_mesh("DioramaGround")

    # Reference anchors: #047 Gorge Watch-Gate, #032 Amaterasu Torii & Akodo Masako
    import_reference_asset(os.path.join(ASSETS, "tsuma_047_gate_gorge_watch.glb"), (-10.8, -3.5, 0.0), 0.0)
    import_reference_asset(os.path.join(ASSETS, "tsuma_032_torii_amaterasu.glb"), (-6.8, -12.5, 0.0), -12.0)
    import_reference_asset(os.path.join(ASSETS, "tsuma_hero_akodo_masako.glb"), (-1.2, -6.5, 0.0), -15.0)

    flight1_pts = [
        Vector((-4.2, -3.5)),
        Vector((11.5, -3.5)),   # 90deg L corner with sangi-zumi quoins
        Vector((11.5,  5.5)),   # 135deg obtuse turn with sangi-zumi quoins
        Vector((16.5, 10.75)),  # tucks cleanly into Flight 2 upper bastion
    ]
    _, tris1 = build_st_bastion_flight("W2_Flight1", flight1_pts, 0.0, mats, start_open=True, end_open=False)

    d_seg2 = (flight1_pts[-1] - flight1_pts[-2]).normalized()
    flight2_pts = [
        flight1_pts[-1] - d_seg2 * 0.30,
        flight1_pts[-1] + d_seg2 * 10.5,
    ]
    _, tris2 = build_st_bastion_flight("W2_Flight2_Step", flight2_pts, 1.00, mats, start_open=True, end_open=True)

    total_len = (
        (flight1_pts[1] - flight1_pts[0]).length
        + (flight1_pts[2] - flight1_pts[1]).length
        + (flight1_pts[3] - flight1_pts[2]).length
        + (flight2_pts[1] - flight2_pts[0]).length
    )
    print(f"TOTAL W2 LENGTH: {total_len:.1f}m | TOTAL TRIS: {tris1 + tris2} | TRIS/METER: {(tris1 + tris2)/total_len:.1f}")

    # 1. Overview alongside #047 Gorge Watch-Gate, #032 Amaterasu Torii & Akodo Masako
    render_shot(scene, cam, "w2_overview.png", (-7.5, -32.0, 20.5), (3.5, 1.5, 2.8), 1600, 900, lens=33)

    # 2. Tight Close-Up: Straight bastion craftsmanship (ishigaki batter, renji-koshi, kawara)
    render_shot(scene, cam, "w2_closeup_straight.png", (2.8, -12.2, 4.4), (4.2, -3.5, 2.4), 1280, 720, lens=44)

    # 3. Tight Close-Up: 90deg outer L-corner (sangi-zumi corner quoins + hip ridge + onigawara)
    render_shot(scene, cam, "w2_closeup_90_miter.png", (18.8, -11.4, 6.2), (11.2, -3.2, 2.5), 1280, 720, lens=44)

    # 4. Tight Close-Up: 135deg outer obtuse bend (sangi-zumi quoins + mitered hip)
    render_shot(scene, cam, "w2_closeup_135_miter.png", (4.2, 2.2, 6.6), (11.5, 5.5, 2.6), 1280, 720, lens=44)

    # 5. Tight 3/4 Side Close-Up: +1.00m hillside dan-chigai step & full-depth ishigaki
    render_shot(scene, cam, "w2_closeup_step_hillside.png", (21.0, 1.0, 5.5), (15.8, 10.4, 3.3), 1280, 720, lens=35)
    print("BLENDER PROTOTYPE RENDERS COMPLETE")


if __name__ == "__main__":
    main()
