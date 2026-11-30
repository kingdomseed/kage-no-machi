import math
import os
import bpy
import bmesh
from mathutils import Matrix, Vector

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
TEX_DIR = os.path.join(ROOT, "assets/textures")
ASSETS = os.path.join(ROOT, "assets/models")
OUT_DIR = "/tmp/tsuma_g07_st_prototype"
os.makedirs(OUT_DIR, exist_ok=True)


# ---------------------------------------------------------------------------
# MATERIALS (Seamless 2K textures + Normal Maps, calibrated to Tsuma Crane)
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
    """Smooth matte ibushi-gawara dark slate ceramic for ridge beams & onigawara
    finials (no corrugated tile stripes stretched across vertical cap faces)."""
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
    # Smoked charcoal-indigo ibushi-gawara ceramic tone matching Nagayamon ridge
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


def build_materials():
    stone_plinth = make_graded_pbr_mat(
        "ST_StonePlinth",
        "ishigaki_stone.png",
        "ishigaki_stone_normal.png",
        tint=(0.94, 0.89, 0.80, 1.0),
        sat=0.72,
        val=0.88,
        roughness=0.88,
        normal_strength=1.05,
        specular=0.25,
    )
    stone_coping = make_graded_pbr_mat(
        "ST_StoneCoping",
        "castle_ishigaki.png",
        "castle_ishigaki_normal.png",
        tint=(0.96, 0.90, 0.80, 1.0),
        sat=0.35,
        val=0.82,
        roughness=0.84,
        normal_strength=0.65,
        specular=0.30,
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
    return {
        "stone_plinth": stone_plinth,
        "stone_coping": stone_coping,
        "cedar": charred_cedar,
        "plaster": shikkui,
        "kawara": kawara,
        "ridge": smooth_slate,
    }


# ---------------------------------------------------------------------------
# GEOMETRY HELPERS (BMesh Mitered Sweeps & Architectural Details)
# ---------------------------------------------------------------------------
def add_swept_closed_strip(
    bm, nodes_xy, profile_pts, mat_idx, u_scale=0.5, v_scale=0.5, cap_ends=True, swap_uv=False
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

    rings = []
    for i in range(n_pts):
        px, py = nodes_xy[i].x, nodes_xy[i].y
        mx, my = miters[i].x, miters[i].y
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

    for i in range(n_pts - 1):
        r0 = rings[i]
        r1 = rings[i + 1]
        s0, s1 = cum_s[i], cum_s[i + 1]
        for k in range(n_prof):
            k2 = (k + 1) % n_prof
            f = bm.faces.new((r0[k], r1[k], r1[k2], r0[k2]))
            f.material_index = mat_idx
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
        for ring, s_pos in ((rings[0], 0.0), (list(reversed(rings[-1])), cum_s[-1])):
            f = bm.faces.new(ring)
            f.material_index = mat_idx
            pts_list = profile_pts if s_pos == 0.0 else list(reversed(profile_pts))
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

    # Concave arched crescent shield extruded slightly forward/back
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

    # Raised smooth cylindrical center medallion boss on both faces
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
        0.058,
        10,
        mat_idx,
    )


# ---------------------------------------------------------------------------
# CONTINUOUS SHADOW TACTICS TSUJIBEI FLIGHT BUILDER
# ---------------------------------------------------------------------------
def build_st_wall_flight(name, points_xy, base_z, mats, start_open=True, end_open=True):
    mat_list = [
        mats["stone_plinth"],  # 0
        mats["stone_coping"],  # 1
        mats["cedar"],         # 2
        mats["plaster"],       # 3
        mats["kawara"],        # 4
        mats["ridge"],         # 5 (smooth dark slate)
    ]
    bm = bmesh.new()
    bm.loops.layers.uv.new("UVMap")

    # 1. Full-depth battered stone foundation (-2.60 .. +0.64 m)
    stone_prof = [
        (-0.56, base_z - 2.60),
        ( 0.56, base_z - 2.60),
        ( 0.48, base_z + 0.64),
        (-0.48, base_z + 0.64),
    ]
    miters, tangents, normals, cum_s = add_swept_closed_strip(
        bm, points_xy, stone_prof, mat_idx=0, u_scale=0.45, v_scale=0.45, cap_ends=True
    )

    # 2. Cut granite water-table coping (+0.64 .. +0.74 m)
    coping_prof = [
        (-0.53, base_z + 0.64),
        ( 0.53, base_z + 0.64),
        ( 0.51, base_z + 0.71),
        ( 0.46, base_z + 0.74),
        (-0.46, base_z + 0.74),
        (-0.51, base_z + 0.71),
    ]
    add_swept_closed_strip(bm, points_xy, coping_prof, mat_idx=1, u_scale=0.50, v_scale=0.50)

    # 3. Dark charred-cedar lower wainscotting (vertical boards swap_uv=True!)
    sill_prof = [
        (-0.44, base_z + 0.74),
        ( 0.44, base_z + 0.74),
        ( 0.44, base_z + 0.86),
        (-0.44, base_z + 0.86),
    ]
    add_swept_closed_strip(bm, points_xy, sill_prof, mat_idx=2, u_scale=0.55, v_scale=0.55)

    wainscot_prof = [
        (-0.40, base_z + 0.86),
        ( 0.40, base_z + 0.86),
        ( 0.40, base_z + 1.44),
        (-0.40, base_z + 1.44),
    ]
    add_swept_closed_strip(
        bm, points_xy, wainscot_prof, mat_idx=2, u_scale=0.80, v_scale=0.80, swap_uv=True
    )

    chair_rail_prof = [
        (-0.46, base_z + 1.43),
        ( 0.46, base_z + 1.43),
        ( 0.46, base_z + 1.49),
        ( 0.42, base_z + 1.53),
        (-0.42, base_z + 1.53),
        (-0.46, base_z + 1.49),
    ]
    add_swept_closed_strip(bm, points_xy, chair_rail_prof, mat_idx=2, u_scale=0.55, v_scale=0.55)

    # 4. Cream-ochre shikkui plaster core + gable ridge triangle
    plaster_prof = [
        (-0.37, base_z + 1.52),
        ( 0.37, base_z + 1.52),
        ( 0.37, base_z + 2.74),
        ( 0.00, base_z + 3.42),
        (-0.37, base_z + 2.74),
    ]
    add_swept_closed_strip(bm, points_xy, plaster_prof, mat_idx=3, u_scale=0.34, v_scale=0.34)

    tie_prof = [
        (-0.41, base_z + 2.40),
        ( 0.41, base_z + 2.40),
        ( 0.41, base_z + 2.50),
        (-0.41, base_z + 2.50),
    ]
    add_swept_closed_strip(bm, points_xy, tie_prof, mat_idx=2, u_scale=0.55, v_scale=0.55)

    plate_prof = [
        (-0.43, base_z + 2.66),
        ( 0.43, base_z + 2.66),
        ( 0.43, base_z + 2.78),
        (-0.43, base_z + 2.78),
    ]
    add_swept_closed_strip(bm, points_xy, plate_prof, mat_idx=2, u_scale=0.55, v_scale=0.55)

    # Corner hashira posts
    for i, p in enumerate(points_xy):
        t_dir = tangents[0] if i == 0 else (tangents[-1] if i == len(points_xy) - 1 else (tangents[i - 1] + tangents[i]).normalized())
        n_dir = Vector((t_dir.y, -t_dir.x, 0.0))
        add_oriented_box(
            bm,
            Vector((p.x, p.y, base_z + 1.72)),
            Vector((t_dir.x, t_dir.y, 0.0)),
            n_dir,
            Vector((0.0, 0.0, 1.0)),
            0.20, 0.86, 1.98,
            mat_idx=2, uv_scale=0.55, vertical_grain=True,
        )

    # 5. Swept kawara roof deck (+0.22 m gable overhang on open ends)
    roof_pts = [p.copy() for p in points_xy]
    if start_open:
        roof_pts[0] = roof_pts[0] - tangents[0] * 0.22
    if end_open:
        roof_pts[-1] = roof_pts[-1] + tangents[-1] * 0.22

    fascia_prof = [
        (-0.95, base_z + 2.75),
        (-0.36, base_z + 2.74),
        ( 0.00, base_z + 3.36),
        ( 0.36, base_z + 2.74),
        ( 0.95, base_z + 2.75),
        ( 0.96, base_z + 2.81),
        ( 0.65, base_z + 2.96),
        ( 0.34, base_z + 3.17),
        ( 0.00, base_z + 3.41),
        (-0.34, base_z + 3.17),
        (-0.65, base_z + 2.96),
        (-0.96, base_z + 2.81),
    ]
    add_swept_closed_strip(bm, roof_pts, fascia_prof, mat_idx=2, u_scale=0.55, v_scale=0.55)

    kawara_prof = [
        (-0.98, base_z + 2.80),
        (-0.66, base_z + 2.95),
        (-0.34, base_z + 3.17),
        ( 0.00, base_z + 3.43),
        ( 0.34, base_z + 3.17),
        ( 0.66, base_z + 2.95),
        ( 0.98, base_z + 2.80),
        ( 0.98, base_z + 2.85),
        ( 0.66, base_z + 3.01),
        ( 0.34, base_z + 3.22),
        ( 0.00, base_z + 3.47),
        (-0.34, base_z + 3.22),
        (-0.66, base_z + 3.01),
        (-0.98, base_z + 2.85),
    ]
    add_swept_closed_strip(bm, roof_pts, kawara_prof, mat_idx=4, u_scale=0.45, v_scale=0.75)

    # Mune main ridge beam with smooth dark slate finish (mat_idx=5)
    mune_pts = [p.copy() for p in points_xy]
    if start_open:
        mune_pts[0] = mune_pts[0] - tangents[0] * 0.25
    if end_open:
        mune_pts[-1] = mune_pts[-1] + tangents[-1] * 0.25

    mune_prof = [
        (-0.115, base_z + 3.44),
        ( 0.115, base_z + 3.44),
        ( 0.108, base_z + 3.515),
        ( 0.088, base_z + 3.530),
        ( 0.078, base_z + 3.555),
        ( 0.056, base_z + 3.600),
        ( 0.000, base_z + 3.622),
        (-0.056, base_z + 3.600),
        (-0.078, base_z + 3.555),
        (-0.088, base_z + 3.530),
        (-0.108, base_z + 3.515),
    ]
    add_swept_closed_strip(bm, mune_pts, mune_prof, mat_idx=5, u_scale=0.60, v_scale=0.60)

    # 6. Precompute per-vertex corner turn metrics
    n_pts = len(points_xy)
    turn_signs = [0.0] * n_pts
    half_angles = [0.0] * n_pts
    miter_proj = [0.0] * n_pts  # dot(M_i, T_i) / dot(M_i, T_{i-1})
    for i in range(1, n_pts - 1):
        t0, t1 = tangents[i - 1], tangents[i]
        cz = t0.x * t1.y - t0.y * t1.x
        dt = max(-0.999, min(0.999, t0.dot(t1)))
        ang = math.acos(dt)
        turn_signs[i] = 1.0 if cz >= 0 else -1.0
        half_angles[i] = ang * 0.5
        miter_proj[i] = math.tan(half_angles[i])

    def safe_s_bounds(seg_i, w_lat, margin=0.14):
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
        # Smooth concave terimukuri roof height lookup for w in [0.06..1.01]
        knots = [(0.06, 3.455), (0.35, 3.225), (0.67, 3.010), (1.01, 2.845)]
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

    def hip_clipped_w_range(seg_i, side, s, w_lo_cap=0.06, w_hi_cap=1.01, clearance=0.055):
        """Return clipped lateral reach (w_start, w_end) at station s so ribs and
        rafters fill outer hip corner fans cleanly without ever crossing miter seams."""
        L = (points_xy[seg_i + 1] - points_xy[seg_i]).length
        w0, w1 = w_lo_cap, w_hi_cap

        # Start corner constraint
        if seg_i > 0:
            alpha = side * miters[seg_i].dot(tangents[seg_i])
            if alpha > 1e-4:  # Inner valley at start: stops at w <= s / alpha
                if s <= 0.0:
                    return None
                w1 = min(w1, s / alpha - clearance)
            elif alpha < -1e-4:  # Outer hip fan at start: extends to s < 0
                if s < 0.0:
                    w0 = max(w0, s / alpha + clearance)
        else:
            if start_open and s < -0.14:
                return None
            if not start_open and s < 0.05:
                return None

        # End corner constraint
        if seg_i + 1 < n_pts - 1:
            beta = side * miters[seg_i + 1].dot(tangents[seg_i])
            if beta < -1e-4:  # Inner valley at end: stops at w <= (s - L) / beta
                if s >= L:
                    return None
                w1 = min(w1, (s - L) / beta - clearance)
            elif beta > 1e-4:  # Outer hip fan at end: extends past L
                if s > L:
                    w0 = max(w0, (s - L) / beta + clearance)
        else:
            if end_open and s > L + 0.14:
                return None
            if not end_open and s > L - 0.05:
                return None

        if w1 <= w0 + 0.14:
            return None
        return (w0, w1)

    rib_prof = [
        (-0.036, 0.0),
        (-0.026, 0.026),
        ( 0.000, 0.036),
        ( 0.026, 0.026),
        ( 0.036, 0.0),
        ( 0.000, -0.012),
    ]

    # 7. Populate segment-level crisp architectural details
    for k in range(n_pts - 1):
        p0 = points_xy[k]
        t_k = tangents[k]
        n_k = normals[k]
        L = (points_xy[k + 1] - p0).length
        t3 = Vector((t_k.x, t_k.y, 0.0))
        n3 = Vector((n_k.x, n_k.y, 0.0))
        up3 = Vector((0.0, 0.0, 1.0))

        # 7a. Vertical cedar structural hashira posts (~2.6 m bay pitch)
        p_lo, p_hi = safe_s_bounds(k, 0.44, margin=0.35)
        if p_hi > p_lo + 0.5:
            n_bays = max(1, round((p_hi - p_lo) / 2.6))
            for b in range(1, n_bays):
                s = p_lo + (p_hi - p_lo) * (b / n_bays)
                pos = p0 + t_k * s
                add_oriented_box(
                    bm,
                    Vector((pos.x, pos.y, base_z + 2.10)),
                    t3, n3, up3,
                    0.16, 0.84, 1.24,
                    mat_idx=2, uv_scale=0.55, vertical_grain=True,
                )

        # 7b. Vertical wainscot battens
        for side in (-1.0, 1.0):
            b_lo, b_hi = safe_s_bounds(k, side * 0.42, margin=0.22)
            if b_hi > b_lo + 0.3:
                cnt = max(2, int((b_hi - b_lo) / 0.44))
                for i_b in range(cnt + 1):
                    s = b_lo + (b_hi - b_lo) * (i_b / cnt)
                    pos = p0 + t_k * s + n_k * (side * 0.412)
                    add_oriented_box(
                        bm,
                        Vector((pos.x, pos.y, base_z + 1.15)),
                        t3, n3, up3,
                        0.042, 0.028, 0.58,
                        mat_idx=2, uv_scale=0.75, vertical_grain=True,
                    )

        # 7c. Hip-clipped marugawara roof ribs, round eave drums & exposed taruki rafters
        for side in (-1.0, 1.0):
            # Extended s sweep covers both inner spans AND outer corner hip fans cleanly!
            s_min = -0.14 if (k == 0 and start_open) else 0.0
            if k > 0:
                alpha = side * miters[k].dot(t_k)
                if alpha < -1e-4:
                    s_min = 1.01 * alpha
            s_max = (L + 0.14) if (k == n_pts - 2 and end_open) else L
            if k + 1 < n_pts - 1:
                beta = side * miters[k + 1].dot(t_k)
                if beta > 1e-4:
                    s_max = L + 1.01 * beta

            # Taruki rafters (spaced every 0.40 m aligned cleanly to s grid)
            i_raf_start = int(math.ceil((s_min + 0.08) / 0.40))
            i_raf_end = int(math.floor((s_max - 0.08) / 0.40))
            for ir in range(i_raf_start, i_raf_end + 1):
                s = ir * 0.40
                rng = hip_clipped_w_range(k, side, s, w_lo_cap=0.38, w_hi_cap=0.93, clearance=0.06)
                if not rng:
                    continue
                rw0, rw1 = rng
                p_start = Vector((p0.x + t_k.x * s + n_k.x * (side * rw0), p0.y + t_k.y * s + n_k.y * (side * rw0), base_z + slope_z_at(rw0) - 0.09))
                p_end = Vector((p0.x + t_k.x * s + n_k.x * (side * rw1), p0.y + t_k.y * s + n_k.y * (side * rw1), base_z + slope_z_at(rw1) - 0.09))
                rvec = p_end - p_start
                rlen = rvec.length
                if rlen < 0.15:
                    continue
                rdir = rvec / rlen
                rperp = t3.cross(rdir).normalized()
                if rperp.z < 0:
                    rperp = -rperp
                add_oriented_box(bm, p_start.lerp(p_end, 0.5), t3, rdir, rperp, 0.058, rlen, 0.068, mat_idx=2, uv_scale=0.65)

            # Cylindrical 3D marugawara roof tile courses (every 0.30 m)
            i_rib_start = int(math.ceil((s_min + 0.06) / 0.30))
            i_rib_end = int(math.floor((s_max - 0.06) / 0.30))
            for it in range(i_rib_start, i_rib_end + 1):
                s = it * 0.30
                rng = hip_clipped_w_range(k, side, s, w_lo_cap=0.06, w_hi_cap=1.01, clearance=0.065)
                if not rng:
                    continue
                rw0, rw1 = rng
                knots = [rw0] + [wk for wk in (0.35, 0.67) if rw0 + 0.04 < wk < rw1 - 0.04] + [rw1]
                base_xy = p0 + t_k * s
                pts3 = [
                    Vector((base_xy.x + n_k.x * (side * wk), base_xy.y + n_k.y * (side * wk), base_z + slope_z_at(wk)))
                    for wk in knots
                ]
                add_swept_tube_along_3d(bm, pts3, rib_prof, mat_idx=4, u_scale=0.6, v_scale=0.6)

                # Nokimarugawara round eave medallion seal if the rib reaches the eave
                if rw1 >= 0.99:
                    eave_t = (pts3[-1] - pts3[-2]).normalized()
                    eave_p = pts3[-1] + Vector((0.0, 0.0, 0.008))
                    add_cylinder_segment(bm, eave_p - eave_t * 0.015, eave_p + eave_t * 0.025, 0.044, 10, mat_idx=5)

    # 8. Corner Diagonal Hip Ridges (Kudari-mune) + Smooth Sculpted Crescent Onigawara
    for i in range(1, n_pts - 1):
        p = points_xy[i]
        m = miters[i]
        out_sign = turn_signs[i]
        out_hip_xy = (m * out_sign).normalized()
        ridge_p = Vector((p.x, p.y, base_z + 3.56))
        corner_eave_p = Vector((p.x + out_sign * m.x * 1.01, p.y + out_sign * m.y * 1.01, base_z + 2.88))
        mid1 = ridge_p.lerp(corner_eave_p, 0.33) + Vector((0, 0, -0.045))
        mid2 = ridge_p.lerp(corner_eave_p, 0.66) + Vector((0, 0, -0.040))
        hip_prof = [
            (-0.082, -0.025),
            ( 0.082, -0.025),
            ( 0.072,  0.048),
            ( 0.046,  0.082),
            ( 0.000,  0.098),
            (-0.046,  0.082),
            (-0.072,  0.048),
        ]
        add_swept_tube_along_3d(bm, [ridge_p, mid1, mid2, corner_eave_p], hip_prof, mat_idx=5, u_scale=0.6, v_scale=0.6)
        add_corner_hip_cap(bm, corner_eave_p, corner_eave_p - ridge_p, mat_idx=5)

        add_onigawara(bm, Vector((p.x, p.y, base_z + 3.56)), out_hip_xy, mat_idx=5, scale=1.10)

    # 9. Closed Overhanging Gable Bargeboards (Hafu), King-Post (Tsuka) & Crescent Onigawaras
    def build_open_gable_end(p_wall, t_outward, n_dir):
        p_gable = p_wall + t_outward * 0.21
        t3 = Vector((t_outward.x, t_outward.y, 0.0))
        n3 = Vector((n_dir.x, n_dir.y, 0.0))
        up3 = Vector((0.0, 0.0, 1.0))

        # Onigawara crest over gable peak
        add_onigawara(bm, Vector((p_wall.x + t_outward.x * 0.23, p_wall.y + t_outward.y * 0.23, base_z + 3.52)), t_outward, mat_idx=5, scale=1.0)

        # Horizontal gable tie beam (koya-bari) + central king-post (tsuka) + ridge beam end (munagi)
        add_oriented_box(
            bm,
            Vector((p_wall.x + t_outward.x * 0.09, p_wall.y + t_outward.y * 0.09, base_z + 2.75)),
            t3, n3, up3, 0.20, 0.88, 0.12, mat_idx=2, uv_scale=0.65,
        )
        add_oriented_box(
            bm,
            Vector((p_wall.x + t_outward.x * 0.09, p_wall.y + t_outward.y * 0.09, base_z + 3.06)),
            t3, n3, up3, 0.16, 0.11, 0.56, mat_idx=2, uv_scale=0.65, vertical_grain=True,
        )
        add_oriented_box(
            bm,
            Vector((p_wall.x + t_outward.x * 0.11, p_wall.y + t_outward.y * 0.11, base_z + 3.35)),
            t3, n3, up3, 0.22, 0.13, 0.13, mat_idx=2, uv_scale=0.65,
        )

        # Sloped cedar bargeboards (hafu) cleanly meeting at the ridge
        for side in (-1.0, 1.0):
            top = Vector((p_gable.x, p_gable.y, base_z + 3.38))
            bot = Vector((p_gable.x + n_dir.x * side * 0.99, p_gable.y + n_dir.y * side * 0.99, base_z + 2.77))
            d_slope = (bot - top).normalized()
            up_b = d_slope.cross(t3).normalized()
            if up_b.z < 0:
                up_b = -up_b
            add_oriented_box(bm, top.lerp(bot, 0.5), t3, d_slope, up_b, 0.065, (bot - top).length + 0.04, 0.115, mat_idx=2, uv_scale=0.65)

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
    """Create kaido-earth courtyard blending into mossy hillside grass up +0.75 m."""
    bm = bmesh.new()
    nx, ny = 80, 60
    x0, x1 = -16.0, 36.0
    y0, y1 = -18.0, 26.0
    grid = []
    grass_weights = []
    for iy in range(ny + 1):
        row = []
        grow = []
        y = y0 + (y1 - y0) * (iy / ny)
        for ix in range(nx + 1):
            x = x0 + (x1 - x0) * (ix / nx)
            t_hill = max(0.0, min(1.0, (y - 6.0) / 5.0))
            s_hill = t_hill * t_hill * (3.0 - 2.0 * t_hill)
            z = 0.75 * s_hill
            # Also blend green moss outward beyond the courtyard lane on the east/north
            t_east = max(0.0, min(1.0, (x - 10.5) / 5.0)) * 0.65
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
    bm.verts.ensure_lookup_table()
    # Map weights per grid vert index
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

    # Reference anchors: #040 Estate Nagayamon + Akodo Masako beside free gable end
    import_reference_asset(os.path.join(ASSETS, "tsuma_040_gate_estate_nagayamon.glb"), (-10.3, -3.5, 0.0), 0.0)
    import_reference_asset(os.path.join(ASSETS, "tsuma_hero_akodo_masako.glb"), (-0.6, -5.6, 0.0), -15.0)

    flight1_pts = [
        Vector((-2.2, -3.5)),
        Vector((11.0, -3.5)),   # 90deg L corner
        Vector((11.0,  5.0)),   # 135deg obtuse turn
        Vector((16.0, 10.25)),  # tucks cleanly into Flight 2 solid end wall
    ]
    _, tris1 = build_st_wall_flight("W1_Flight1", flight1_pts, 0.0, mats, start_open=True, end_open=False)

    d_seg2 = (flight1_pts[-1] - flight1_pts[-2]).normalized()
    flight2_pts = [
        flight1_pts[-1] - d_seg2 * 0.35,
        flight1_pts[-1] + d_seg2 * 10.5,
    ]
    _, tris2 = build_st_wall_flight("W1_Flight2_Step", flight2_pts, 0.75, mats, start_open=True, end_open=True)

    total_len = (
        (flight1_pts[1] - flight1_pts[0]).length
        + (flight1_pts[2] - flight1_pts[1]).length
        + (flight1_pts[3] - flight1_pts[2]).length
        + (flight2_pts[1] - flight2_pts[0]).length
    )
    print(f"TOTAL WALL LENGTH: {total_len:.1f}m | TOTAL TRIS: {tris1 + tris2} | TRIS/METER: {(tris1 + tris2)/total_len:.1f}")

    # 1. Overview alongside Nagayamon #040 & Akodo Masako
    render_shot(scene, cam, "w1_overview.png", (-6.0, -26.0, 17.0), (5.5, 4.0, 2.2), 1600, 900, lens=35)

    # 2. Tight Close-Up: Straight bay craftsmanship
    render_shot(scene, cam, "w1_closeup_straight.png", (3.2, -10.8, 3.8), (4.5, -3.5, 1.9), 1280, 720, lens=44)

    # 3. Tight Close-Up: 90deg clean mitered L-corner
    render_shot(scene, cam, "w1_closeup_90_miter.png", (5.5, -10.2, 6.4), (10.6, -3.2, 2.5), 1280, 720, lens=45)

    # 4. Tight Close-Up: 135deg obtuse mitered bend
    render_shot(scene, cam, "w1_closeup_135_miter.png", (5.2, 2.0, 6.2), (11.2, 5.2, 2.5), 1280, 720, lens=45)

    # 5. Tight 3/4 Side Close-Up: +0.75m hillside dan-chigai step & mossy stone plinth
    render_shot(scene, cam, "w1_closeup_step_hillside.png", (17.4, 3.8, 4.3), (15.8, 10.3, 2.15), 1280, 720, lens=42)
    print("BLENDER PROTOTYPE RENDERS COMPLETE")


if __name__ == "__main__":
    main()
