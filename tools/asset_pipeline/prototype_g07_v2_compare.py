import math
import os
import bpy
import bmesh
from mathutils import Matrix, Vector

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
TEX_DIR = os.path.join(ROOT, "assets/textures")
ASSETS = os.path.join(ROOT, "assets/models")
OUT_DIR = "/tmp/tsuma_g07_v2_compare"
os.makedirs(OUT_DIR, exist_ok=True)


# ---------------------------------------------------------------------------
# MATERIALS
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
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.58
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.26
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    alb_img, nrm_img = load_image_pair("shikkui_plaster.png", "shikkui_plaster_normal.png")
    tex_alb = nt.nodes.new("ShaderNodeTexImage")
    tex_alb.image = alb_img

    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    mix.inputs["B"].default_value = (0.036, 0.062, 0.112, 1.0)
    nt.links.new(tex_alb.outputs["Color"], mix.inputs["A"])
    nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])

    tex_nrm = nt.nodes.new("ShaderNodeTexImage")
    tex_nrm.image = nrm_img
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nmap.inputs["Strength"].default_value = 0.28
    nt.links.new(tex_nrm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def make_window_shadow_mat(name):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (0.025, 0.022, 0.020, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.95
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def build_materials():
    return {
        "ashlar": make_graded_pbr_mat(
            "ST_AshlarTerrace",
            "ashlar_terrace_stone.png",
            "ashlar_terrace_stone_normal.png",
            tint=(1.00, 0.91, 0.77, 1.0),
            sat=0.95,
            val=0.80,
            roughness=0.88,
            normal_strength=1.18,
            specular=0.22,
        ),
        "quoin_coping": make_graded_pbr_mat(
            "ST_QuoinCoping",
            "shikkui_plaster.png",
            "shikkui_plaster_normal.png",
            tint=(0.56, 0.52, 0.46, 1.0),
            sat=0.45,
            val=0.86,
            roughness=0.86,
            normal_strength=0.80,
            specular=0.24,
        ),
        "cedar": make_graded_pbr_mat(
            "ST_CharredCedar",
            "cedar_timber.png",
            "cedar_timber_normal.png",
            tint=(0.30, 0.25, 0.22, 1.0),
            sat=0.45,
            val=0.70,
            roughness=0.78,
            normal_strength=0.90,
            specular=0.32,
        ),
        "warm_timber": make_graded_pbr_mat(
            "ST_WarmCedarTimber",
            "cedar_timber.png",
            "cedar_timber_normal.png",
            tint=(0.66, 0.50, 0.36, 1.0),
            sat=0.82,
            val=0.82,
            roughness=0.80,
            normal_strength=0.92,
            specular=0.30,
        ),
        "planks": make_graded_pbr_mat(
            "ST_BoardwalkPlanks",
            "harbor_planks.png",
            "harbor_planks_normal.png",
            tint=(0.88, 0.74, 0.56, 1.0),
            sat=0.85,
            val=0.86,
            roughness=0.82,
            normal_strength=0.95,
            specular=0.28,
        ),
        "plaster": make_graded_pbr_mat(
            "ST_ShikkuiPlaster",
            "shikkui_plaster.png",
            "shikkui_plaster_normal.png",
            tint=(0.98, 0.93, 0.82, 1.0),
            sat=0.88,
            val=0.96,
            roughness=0.86,
            normal_strength=0.55,
            specular=0.20,
        ),
        "kawara": make_graded_pbr_mat(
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
        ),
        "ridge": make_smooth_slate_mat("ST_SmoothSlate"),
        "win_shadow": make_window_shadow_mat("ST_WindowShadow"),
    }


# ---------------------------------------------------------------------------
# GEOMETRY HELPERS (Terrain-Following Continuous Mitered Engine)
# ---------------------------------------------------------------------------
def smoothstep(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def polyline_metrics(nodes_xy):
    n_pts = len(nodes_xy)
    tangents, normals, cum_s = [], [], [0.0]
    for i in range(n_pts - 1):
        d = nodes_xy[i + 1] - nodes_xy[i]
        L = max(1e-4, d.length)
        t = d / L
        tangents.append(t)
        normals.append(Vector((t.y, -t.x)))
        cum_s.append(cum_s[-1] + L)

    miters = []
    turn_signs = [0.0] * n_pts
    half_angles = [0.0] * n_pts
    miter_proj = [0.0] * n_pts
    sharp_corner = [False] * n_pts
    for i in range(n_pts):
        if i == 0:
            miters.append(normals[0].copy())
        elif i == n_pts - 1:
            miters.append(normals[-1].copy())
        else:
            navg = normals[i - 1] + normals[i]
            navg = navg.normalized() if navg.length > 1e-5 else normals[i - 1].copy()
            denom = max(0.35, navg.dot(normals[i - 1]))
            miters.append(navg / denom)
            t0, t1 = tangents[i - 1], tangents[i]
            cz = t0.x * t1.y - t0.y * t1.x
            dt = max(-0.999, min(0.999, t0.dot(t1)))
            ang = math.acos(dt)
            turn_signs[i] = 1.0 if cz >= 0 else -1.0
            half_angles[i] = ang * 0.5
            miter_proj[i] = math.tan(half_angles[i])
            sharp_corner[i] = math.degrees(ang) > 32.0
    return tangents, normals, miters, cum_s, turn_signs, miter_proj, sharp_corner


def subdivide_smooth_polyline(anchor_pts_xy, sharp_indices=(), max_step=1.6):
    """Subdivide long runs and round corners on non-sharp vertices cleanly."""
    out = [anchor_pts_xy[0].copy()]
    sharp_set = set(sharp_indices)
    sharp_out = [0]
    for i in range(len(anchor_pts_xy) - 1):
        a = anchor_pts_xy[i]
        b = anchor_pts_xy[i + 1]
        L = (b - a).length
        n_sub = max(1, int(math.ceil(L / max_step)))
        for k in range(1, n_sub):
            out.append(a.lerp(b, k / n_sub))
        out.append(b.copy())
        if (i + 1) in sharp_set:
            sharp_out.append(len(out) - 1)
    return out, sharp_out


def add_terrain_swept_strip(
    bm,
    nodes_xy,
    z_base_list,
    profile_pts_fn,
    mat_idx,
    u_scale=0.5,
    v_scale=0.5,
    cap_ends=True,
    swap_uv=False,
    level_world_v=False,
    v_ref_list=None,
):
    """Sweep a closed cross-section along nodes_xy cleanly following terrain heights."""
    n_pts = len(nodes_xy)
    tangents, normals, miters, cum_s, _, _, _ = polyline_metrics(nodes_xy)
    rings = []
    profiles = []
    for i in range(n_pts):
        px, py = nodes_xy[i].x, nodes_xy[i].y
        mx, my = miters[i].x, miters[i].y
        prof = profile_pts_fn(i, nodes_xy[i], z_base_list[i])
        profiles.append(prof)
        rings.append([bm.verts.new((px + w * mx, py + w * my, z)) for w, z in prof])

    n_prof = len(profiles[0])
    prof_u = [0.0]
    for k in range(1, n_prof + 1):
        w0, z0 = profiles[0][k - 1]
        w1, z1 = profiles[0][k % n_prof]
        prof_u.append(prof_u[-1] + math.hypot(w1 - w0, z1 - z0))

    uv_layer = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")
    created_faces = []

    def make_uv(su, pv):
        return Vector((pv, su)) if swap_uv else Vector((su, pv))

    for i in range(n_pts - 1):
        r0, r1 = rings[i], rings[i + 1]
        s0, s1 = cum_s[i], cum_s[i + 1]
        for k in range(n_prof):
            k2 = (k + 1) % n_prof
            f = bm.faces.new((r0[k], r1[k], r1[k2], r0[k2]))
            f.material_index = mat_idx
            if level_world_v:
                ref0 = v_ref_list[i] if v_ref_list is not None else 0.0
                ref1 = v_ref_list[i + 1] if v_ref_list is not None else 0.0
                v00 = (r0[k].co.z - ref0) * v_scale
                v10 = (r1[k].co.z - ref1) * v_scale
                v11 = (r1[k2].co.z - ref1) * v_scale
                v01 = (r0[k2].co.z - ref0) * v_scale
                uvs = [
                    make_uv(s0 * u_scale, v00),
                    make_uv(s1 * u_scale, v10),
                    make_uv(s1 * u_scale, v11),
                    make_uv(s0 * u_scale, v01),
                ]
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
        for idx, (ring, s_pos) in enumerate(((rings[0], 0.0), (list(reversed(rings[-1])), cum_s[-1]))):
            f = bm.faces.new(ring)
            f.material_index = mat_idx
            pts_list = profiles[0] if idx == 0 else list(reversed(profiles[-1]))
            for loop, (w, z) in zip(f.loops, pts_list):
                loop[uv_layer].uv = make_uv((w + 1.0) * u_scale, z * v_scale)
            created_faces.append(f)

    bmesh.ops.recalc_face_normals(bm, faces=created_faces)
    return tangents, normals, miters, cum_s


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
        right = Vector((1.0, 0.0, 0.0)) if right.length < 1e-4 else right.normalized()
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


def add_battered_quad_prism(bm, bot_xy, top_xy, z_bot, z_top, mat_idx, uv_scale=0.68):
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
        n = f.normal
        for loop in f.loops:
            co = loop.vert.co
            if abs(n.z) > 0.7:
                loop[uv_layer].uv = Vector((co.x * uv_scale, co.y * uv_scale))
            elif abs(n.x) >= abs(n.y):
                loop[uv_layer].uv = Vector((co.y * uv_scale, co.z * uv_scale))
            else:
                loop[uv_layer].uv = Vector((co.x * uv_scale, co.z * uv_scale))


def finalize_bmesh_object(bm, name, mat_list, smooth_deg=26.0):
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
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(smooth_deg))
    wn = obj.modifiers.new("WN", "WEIGHTED_NORMAL")
    wn.mode = "FACE_AREA"
    wn.weight = 50
    wn.keep_sharp = True
    bpy.ops.object.modifier_apply(modifier=wn.name)
    obj.data.update()
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    print(f"STUDY {name}: verts={len(obj.data.vertices)}, tris={tris}")
    return obj


# ---------------------------------------------------------------------------
# ROOF & UPPER PARAPET SHARED CONTINUOUS SWEEPER (SMOOTH CURVES + SHARP HIPS)
# ---------------------------------------------------------------------------
def append_continuous_roof_and_details(
    bm,
    nodes_xy,
    z_eave_base,
    mats_idx,
    eave_half_w=0.98,
    eave_base_z=2.76,
    ridge_z=3.45,
    mune_h=0.19,
    post_w=0.40,
    post_bot_z=0.32,
    post_top_z=2.73,
    bay_pitch=2.55,
    rafter_pitch=0.44,
    rib_pitch=0.32,
    start_open=True,
    end_open=True,
    gable_scale=1.0,
):
    tangents, normals, miters, cum_s, turn_signs, miter_proj, sharp_corner = polyline_metrics(nodes_xy)
    n_pts = len(nodes_xy)
    cedar_i = mats_idx["cedar"]
    kawara_i = mats_idx["kawara"]
    ridge_i = mats_idx["ridge"]

    # Roof & fascia overhang along open start/end tangents
    def extend_pts(d_start, d_end):
        rpts = [p.copy() for p in nodes_xy]
        rz = list(z_eave_base)
        if start_open:
            rpts[0] = rpts[0] - tangents[0] * d_start
        if end_open:
            rpts[-1] = rpts[-1] + tangents[-1] * d_end
        return rpts, rz

    ew = eave_half_w
    w1 = ew * 0.67
    w2 = ew * 0.35
    zb = eave_base_z
    zr = ridge_z

    def lerp_slope_z(w):
        frac = min(1.0, max(0.0, w / ew))
        # Concave Japanese curve (faster rise near ridge)
        t_curve = frac ** 0.78
        return zr - (zr - zb) * t_curve + 0.04

    fascia_pts, fascia_z = extend_pts(0.18 if start_open else 0.0, 0.18 if end_open else 0.0)
    add_terrain_swept_strip(
        bm,
        fascia_pts,
        fascia_z,
        lambda i, p, bz: [
            (-(ew - 0.03), bz + zb - 0.03),
            (-w2,          bz + lerp_slope_z(w2) - 0.13),
            ( 0.00,        bz + zr - 0.10),
            ( w2,          bz + lerp_slope_z(w2) - 0.13),
            ( (ew - 0.03), bz + zb - 0.03),
            ( (ew - 0.02), bz + zb + 0.02),
            ( w1,          bz + lerp_slope_z(w1) - 0.04),
            ( w2,          bz + lerp_slope_z(w2) - 0.04),
            ( 0.00,        bz + zr - 0.04),
            (-w2,          bz + lerp_slope_z(w2) - 0.04),
            (-w1,          bz + lerp_slope_z(w1) - 0.04),
            (-(ew - 0.02), bz + zb + 0.02),
        ],
        mat_idx=cedar_i,
        u_scale=0.55,
        v_scale=0.55,
    )

    roof_pts, roof_z = extend_pts(0.24 if start_open else 0.0, 0.24 if end_open else 0.0)
    add_terrain_swept_strip(
        bm,
        roof_pts,
        roof_z,
        lambda i, p, bz: [
            (-ew,   bz + zb + 0.02),
            (-w1,   bz + lerp_slope_z(w1) - 0.05),
            (-w2,   bz + lerp_slope_z(w2) - 0.05),
            ( 0.00, bz + zr - 0.02),
            ( w2,   bz + lerp_slope_z(w2) - 0.05),
            ( w1,   bz + lerp_slope_z(w1) - 0.05),
            ( ew,   bz + zb + 0.02),
            ( ew,   bz + zb + 0.07),
            ( w1,   bz + lerp_slope_z(w1)),
            ( w2,   bz + lerp_slope_z(w2)),
            ( 0.00, bz + zr + 0.03),
            (-w2,   bz + lerp_slope_z(w2)),
            (-w1,   bz + lerp_slope_z(w1)),
            (-ew,   bz + zb + 0.07),
        ],
        mat_idx=kawara_i,
        u_scale=0.45,
        v_scale=0.75,
    )

    mune_pts, mune_z = extend_pts(0.27 if start_open else 0.0, 0.27 if end_open else 0.0)
    mw = 0.115 * gable_scale
    add_terrain_swept_strip(
        bm,
        mune_pts,
        mune_z,
        lambda i, p, bz: [
            (-mw,        bz + zr),
            ( mw,        bz + zr),
            ( mw * 0.93, bz + zr + mune_h * 0.42),
            ( mw * 0.72, bz + zr + mune_h * 0.56),
            ( mw * 0.50, bz + zr + mune_h * 0.85),
            ( 0.00,      bz + zr + mune_h),
            (-mw * 0.50, bz + zr + mune_h * 0.85),
            (-mw * 0.72, bz + zr + mune_h * 0.56),
            (-mw * 0.93, bz + zr + mune_h * 0.42),
        ],
        mat_idx=ridge_i,
        u_scale=0.60,
        v_scale=0.60,
    )

    # Plumb corner & regular bay posts anchored along total arc length cum_s
    def sample_at_s(s_query):
        s_clamped = max(0.0, min(cum_s[-1], s_query))
        for seg_i in range(n_pts - 1):
            if cum_s[seg_i] - 1e-5 <= s_clamped <= cum_s[seg_i + 1] + 1e-5:
                seg_l = max(1e-5, cum_s[seg_i + 1] - cum_s[seg_i])
                u = (s_clamped - cum_s[seg_i]) / seg_l
                pos = nodes_xy[seg_i].lerp(nodes_xy[seg_i + 1], u)
                bz = z_eave_base[seg_i] * (1.0 - u) + z_eave_base[seg_i + 1] * u
                m = miters[seg_i].lerp(miters[seg_i + 1], u)
                n_dir = m.normalized()
                t_dir = Vector((-n_dir.y, n_dir.x))
                return pos, bz, t_dir, n_dir, seg_i, u
        return nodes_xy[-1], z_eave_base[-1], tangents[-1], normals[-1], n_pts - 2, 1.0

    # End posts & sharp corner paired hashira
    up3 = Vector((0.0, 0.0, 1.0))
    post_h = post_top_z - post_bot_z
    post_cy = 0.5 * (post_bot_z + post_top_z)
    for i in range(n_pts):
        p = nodes_xy[i]
        bz = z_eave_base[i]
        if i == 0 and start_open:
            t_out = -tangents[0]
            n = normals[0]
            for side in (-1.0, 1.0):
                c = p + t_out * 0.015 + n * (side * post_w)
                add_oriented_box(
                    bm, Vector((c.x, c.y, bz + post_cy)),
                    Vector((t_out.x, t_out.y, 0.0)), Vector((n.x, n.y, 0.0)), up3,
                    0.16, 0.16, post_h, cedar_i, uv_scale=0.55, vertical_grain=True,
                )
        elif i == n_pts - 1 and end_open:
            t_out = tangents[-1]
            n = normals[-1]
            for side in (-1.0, 1.0):
                c = p + t_out * 0.015 + n * (side * post_w)
                add_oriented_box(
                    bm, Vector((c.x, c.y, bz + post_cy)),
                    Vector((t_out.x, t_out.y, 0.0)), Vector((n.x, n.y, 0.0)), up3,
                    0.16, 0.16, post_h, cedar_i, uv_scale=0.55, vertical_grain=True,
                )
        elif sharp_corner[i]:
            m = miters[i]
            m_unit = m.normalized()
            t_bisect = Vector((-m_unit.y, m_unit.x, 0.0))
            for side in (-1.0, 1.0):
                is_conv = (side == turn_signs[i])
                c = p + m * (side * post_w) + m_unit * (side * (-0.01 if is_conv else 0.02))
                add_oriented_box(
                    bm, Vector((c.x, c.y, bz + post_cy)),
                    t_bisect, Vector((m_unit.x, m_unit.y, 0.0)), up3,
                    0.16, 0.16, post_h, cedar_i, uv_scale=0.55, vertical_grain=True,
                )

    # Regular plumb bay posts spaced evenly between sharp corners/ends
    marks = [0] + [i for i in range(1, n_pts - 1) if sharp_corner[i]] + [n_pts - 1]
    for m_idx in range(len(marks) - 1):
        s_a = cum_s[marks[m_idx]]
        s_b = cum_s[marks[m_idx + 1]]
        span = s_b - s_a
        if span <= 1.2:
            continue
        n_bays = max(1, round(span / bay_pitch))
        for b in range(1, n_bays):
            sq = s_a + span * (b / n_bays)
            pos, bz, td, nd, _, _ = sample_at_s(sq)
            add_oriented_box(
                bm, Vector((pos.x, pos.y, bz + post_cy)),
                Vector((td.x, td.y, 0.0)), Vector((nd.x, nd.y, 0.0)), up3,
                0.15, post_w * 2.15, post_h, cedar_i, uv_scale=0.55, vertical_grain=True,
            )

    # Smooth arc-length tile ribs & rafters across gentle bends + hip-clipped near sharp corners!
    rib_prof = [(-0.036, -0.005), (-0.022, 0.028), (0.022, 0.028), (0.036, -0.005)]

    def sharp_hip_w_limit(s_q, side):
        w0, w1 = 0.06, ew + 0.02
        for ci in range(1, n_pts - 1):
            if not sharp_corner[ci]:
                continue
            ds = s_q - cum_s[ci]
            if abs(ds) > ew * 2.5:
                continue
            seg_t = tangents[ci] if ds >= 0 else tangents[ci - 1]
            alpha = abs(side * miters[ci].dot(seg_t))
            if alpha < 1e-4:
                continue
            if side != turn_signs[ci]:  # inside valley
                w1 = min(w1, abs(ds) / alpha - 0.04)
        return w0, w1

    # Rafters along smooth cum_s
    s_start_r = -0.14 if start_open else 0.08
    s_end_r = cum_s[-1] + (0.14 if end_open else -0.08)
    n_raf = max(2, int((s_end_r - s_start_r) / rafter_pitch))
    for ir in range(n_raf + 1):
        sq = s_start_r + (s_end_r - s_start_r) * (ir / n_raf)
        pos, bz, td, nd, _, _ = sample_at_s(max(0.0, min(cum_s[-1], sq)))
        if sq < 0.0:
            pos = nodes_xy[0] + tangents[0] * sq
            bz = z_eave_base[0]
            td, nd = tangents[0], normals[0]
        elif sq > cum_s[-1]:
            pos = nodes_xy[-1] + tangents[-1] * (sq - cum_s[-1])
            bz = z_eave_base[-1]
            td, nd = tangents[-1], normals[-1]
        t3 = Vector((td.x, td.y, 0.0))
        for side in (-1.0, 1.0):
            w0, w1 = sharp_hip_w_limit(sq, side)
            rw0, rw1 = max(w0, post_w * 0.92), min(w1, ew - 0.06)
            if rw1 <= rw0 + 0.16:
                continue
            p_start = Vector((pos.x + nd.x * side * rw0, pos.y + nd.y * side * rw0, bz + lerp_slope_z(rw0) - 0.095))
            p_end = Vector((pos.x + nd.x * side * rw1, pos.y + nd.y * side * rw1, bz + lerp_slope_z(rw1) - 0.095))
            rvec = p_end - p_start
            rlen = rvec.length
            if rlen < 0.14:
                continue
            rdir = rvec / rlen
            rperp = t3.cross(rdir).normalized()
            if rperp.z < 0:
                rperp = -rperp
            add_oriented_box(bm, p_start.lerp(p_end, 0.5), t3, rdir, rperp, 0.056, rlen, 0.066, cedar_i, uv_scale=0.65)

    # 3D Marugawara tile ribs + nokimarugawara eave drums
    n_rib = max(3, int((s_end_r - s_start_r) / rib_pitch))
    for it in range(n_rib + 1):
        sq = s_start_r + (s_end_r - s_start_r) * (it / n_rib)
        pos, bz, td, nd, _, _ = sample_at_s(max(0.0, min(cum_s[-1], sq)))
        if sq < 0.0:
            pos = nodes_xy[0] + tangents[0] * sq
            bz = z_eave_base[0]
            td, nd = tangents[0], normals[0]
        elif sq > cum_s[-1]:
            pos = nodes_xy[-1] + tangents[-1] * (sq - cum_s[-1])
            bz = z_eave_base[-1]
            td, nd = tangents[-1], normals[-1]
        for side in (-1.0, 1.0):
            rw0, rw1 = sharp_hip_w_limit(sq, side)
            if rw1 <= rw0 + 0.14:
                continue
            knots = [rw0] + [wk for wk in (w2, w1) if rw0 + 0.05 < wk < rw1 - 0.05] + [rw1]
            pts3 = [Vector((pos.x + nd.x * side * wk, pos.y + nd.y * side * wk, bz + lerp_slope_z(wk))) for wk in knots]
            add_swept_tube_along_3d(bm, pts3, rib_prof, kawara_i, u_scale=0.6, v_scale=0.6, closed_loop=False)
            if rw1 >= ew - 0.02:
                eave_t = (pts3[-1] - pts3[-2]).normalized()
                eave_p = pts3[-1] + Vector((0.0, 0.0, 0.008))
                add_cylinder_segment(bm, eave_p + eave_t * 0.002, eave_p + eave_t * 0.044, 0.044, 8, ridge_i)

    # Outer convex triangular hip-fan tile ribs & rafters at sharp corners
    for ci in range(1, n_pts - 1):
        if not sharp_corner[ci]:
            continue
        out_sign = turn_signs[ci]
        p = nodes_xy[ci]
        bz = z_eave_base[ci]
        m_out = miters[ci] * out_sign
        for leg_dir, leg_n in (
            (tangents[ci - 1], normals[ci - 1] * out_sign),
            (-tangents[ci], normals[ci] * out_sign),
        ):
            alpha_leg = m_out.dot(leg_dir)
            if alpha_leg < 0.08:
                continue
            d_max = ew * alpha_leg

            d = rib_pitch * 0.85
            while d <= d_max - 0.10:
                rw0 = d / alpha_leg + 0.05
                rw1 = ew + 0.02
                if rw1 > rw0 + 0.12:
                    base_xy = p + leg_dir * d
                    knots = [rw0] + [wk for wk in (w2, w1) if rw0 + 0.05 < wk < rw1 - 0.05] + [rw1]
                    pts3 = [Vector((base_xy.x + leg_n.x * wk, base_xy.y + leg_n.y * wk, bz + lerp_slope_z(wk))) for wk in knots]
                    add_swept_tube_along_3d(bm, pts3, rib_prof, kawara_i, u_scale=0.6, v_scale=0.6, closed_loop=False)
                    eave_t = (pts3[-1] - pts3[-2]).normalized()
                    eave_p = pts3[-1] + Vector((0.0, 0.0, 0.008))
                    add_cylinder_segment(bm, eave_p + eave_t * 0.002, eave_p + eave_t * 0.044, 0.044, 8, ridge_i)
                d += rib_pitch

            d = rafter_pitch
            t3 = Vector((leg_dir.x, leg_dir.y, 0.0))
            while d <= d_max - 0.14:
                rw0 = max(post_w * 0.92, d / alpha_leg + 0.06)
                rw1 = ew - 0.06
                if rw1 > rw0 + 0.14:
                    base_xy = p + leg_dir * d
                    p_start = Vector((base_xy.x + leg_n.x * rw0, base_xy.y + leg_n.y * rw0, bz + lerp_slope_z(rw0) - 0.095))
                    p_end = Vector((base_xy.x + leg_n.x * rw1, base_xy.y + leg_n.y * rw1, bz + lerp_slope_z(rw1) - 0.095))
                    rvec = p_end - p_start
                    rlen = rvec.length
                    if rlen >= 0.14:
                        rdir = rvec / rlen
                        rperp = t3.cross(rdir).normalized()
                        if rperp.z < 0:
                            rperp = -rperp
                        add_oriented_box(bm, p_start.lerp(p_end, 0.5), t3, rdir, rperp, 0.056, rlen, 0.066, cedar_i, uv_scale=0.65)
                d += rafter_pitch

    # Diagonal hip ridges & crescent onigawara ONLY at sharp corners!
    hip_prof = [(-0.072, -0.045), (0.072, -0.045), (0.068, 0.042), (0.000, 0.085), (-0.068, 0.042)]
    for i in range(1, n_pts - 1):
        if not sharp_corner[i]:
            continue
        p = nodes_xy[i]
        bz = z_eave_base[i]
        m = miters[i]
        out_sign = turn_signs[i]
        out_hip_xy = (m * out_sign).normalized()
        hip_pts = []
        for frac in (0.0, 0.25, 0.50, 0.75, 1.0):
            wf = frac * ew
            xy_f = p + m * (out_sign * wf)
            zf = bz + lerp_slope_z(wf) + 0.040 * (1.0 - frac) + 0.012
            hip_pts.append(Vector((xy_f.x, xy_f.y, zf)))
        add_swept_tube_along_3d(bm, hip_pts, hip_prof, ridge_i, u_scale=0.6, v_scale=0.6)
        eave_p = hip_pts[-1]
        eave_dir = (hip_pts[-1] - hip_pts[-2]).normalized()
        add_cylinder_segment(
            bm,
            eave_p - eave_dir * 0.04 + Vector((0, 0, 0.03)),
            eave_p + eave_dir * 0.08 + Vector((0, 0, 0.05)),
            0.058, 10, ridge_i,
        )
        add_onigawara(bm, Vector((p.x, p.y, bz + zr + mune_h * 0.48)), out_hip_xy, ridge_i, scale=1.08 * gable_scale)

    # Open overhanging gables (hafu, tsuka, munagi & crescent onigawara)
    def build_gable(p_wall, bz, t_out, n_dir):
        p_gable = p_wall + t_out * 0.22
        t3 = Vector((t_out.x, t_out.y, 0.0))
        n3 = Vector((n_dir.x, n_dir.y, 0.0))
        add_onigawara(bm, Vector((p_wall.x + t_out.x * 0.25, p_wall.y + t_out.y * 0.25, bz + zr + mune_h * 0.58)), t_out, ridge_i, scale=gable_scale)
        add_oriented_box(bm, Vector((p_wall.x + t_out.x * 0.12, p_wall.y + t_out.y * 0.12, bz + post_top_z)), t3, n3, up3, 0.13, post_w * 2.25, 0.12, cedar_i, uv_scale=0.65)
        add_oriented_box(bm, Vector((p_wall.x + t_out.x * 0.12, p_wall.y + t_out.y * 0.12, bz + 0.5 * (post_top_z + zr))), t3, n3, up3, 0.13, 0.11, (zr - post_top_z) * 0.85, cedar_i, uv_scale=0.65, vertical_grain=True)
        add_oriented_box(bm, Vector((p_wall.x + t_out.x * 0.13, p_wall.y + t_out.y * 0.13, bz + zr - 0.06)), t3, n3, up3, 0.15, 0.13, 0.13, cedar_i, uv_scale=0.65)
        for side in (-1.0, 1.0):
            top = Vector((p_gable.x, p_gable.y, bz + zr - 0.01))
            bot = Vector((p_gable.x + n_dir.x * side * ew, p_gable.y + n_dir.y * side * ew, bz + zb + 0.02))
            d_slope = (bot - top).normalized()
            up_b = d_slope.cross(t3).normalized()
            if up_b.z < 0:
                up_b = -up_b
            add_oriented_box(bm, top.lerp(bot, 0.5), t3, d_slope, up_b, 0.065, (bot - top).length + 0.04, 0.115, cedar_i, uv_scale=0.65)

    if start_open:
        build_gable(nodes_xy[0], z_eave_base[0], -tangents[0], normals[0])
    if end_open:
        build_gable(nodes_xy[-1], z_eave_base[-1], tangents[-1], normals[-1])


# ---------------------------------------------------------------------------
# SCENE INFRASTRUCTURE
# ---------------------------------------------------------------------------
def clear_and_setup_scene():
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
    return scene, cam, build_materials()


def render_shot(scene, cam, fname, loc, tgt, w, h, lens=40):
    scene.render.resolution_x = w
    scene.render.resolution_y = h
    cam.location = Vector(loc)
    cam.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    cam.data.type = "PERSP"
    cam.data.lens = lens
    scene.render.filepath = os.path.join(OUT_DIR, fname)
    bpy.ops.render.render(write_still=True)


def build_terrain_grid(name, x0, x1, y0, y1, nx, ny, z_and_blend_fn):
    bm = bmesh.new()
    grid = []
    weights = {}
    for iy in range(ny + 1):
        row = []
        y = y0 + (y1 - y0) * (iy / ny)
        for ix in range(nx + 1):
            x = x0 + (x1 - x0) * (ix / nx)
            z, gw = z_and_blend_fn(x, y)
            v = bm.verts.new((x, y, z))
            row.append(v)
            weights[v] = gw
        grid.append(row)

    for iy in range(ny):
        for ix in range(nx):
            f = bm.faces.new((grid[iy][ix], grid[iy][ix + 1], grid[iy + 1][ix + 1], grid[iy + 1][ix]))
            f.smooth = True

    uv_layer = bm.loops.layers.uv.new("UVMap")
    col_layer = bm.loops.layers.float_color.new("GrassBlend")
    for f in bm.faces:
        for loop in f.loops:
            p = loop.vert.co
            loop[uv_layer].uv = Vector((p.x * 0.18, p.y * 0.18))
            w = weights[loop.vert]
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


# ---------------------------------------------------------------------------
# STUDY 1A & 1B — ESTATE TSUJIBEI OPTIONS (SMOOTH CURVE + HILL CLIMB)
# ---------------------------------------------------------------------------
def estate_ground_z(x, y):
    # Level front lane beside #040 Nagayamon rising smoothly up an S-curve hill to +1.70 m
    t_east = smoothstep((x - 1.5) / 15.0)
    t_north = smoothstep((y - 0.5) / 15.0)
    z = 0.60 * t_east + 1.15 * t_north
    grass = min(1.0, max(0.75 * t_north, 0.55 * smoothstep((x - 7.5) / 5.0)))
    return z, grass


def build_estate_study(mats, with_wainscot=False):
    # Smooth S-curve along front -> crisp 90deg L-corner -> smooth curved uphill climb
    raw_front = [
        Vector((-2.6, -3.5)),
        Vector((1.0, -3.5)),
        Vector((4.6, -3.1)),
        Vector((8.2, -2.5)),
        Vector((12.8, -2.4)),  # crisp 90deg corner!
        Vector((12.8, 2.2)),
        Vector((13.3, 6.4)),
        Vector((14.4, 10.6)),
        Vector((15.8, 14.8)),
        Vector((17.0, 18.2)),
    ]
    pts, _ = subdivide_smooth_polyline(raw_front, sharp_indices=[4], max_step=1.4)
    z_base = [estate_ground_z(p.x, p.y)[0] - 0.04 for p in pts]

    mat_list = [
        mats["ashlar"],     # 0
        mats["cedar"],      # 1
        mats["plaster"],    # 2
        mats["kawara"],     # 3
        mats["ridge"],      # 4
    ]
    mats_idx = {"cedar": 1, "kawara": 3, "ridge": 4}
    bm = bmesh.new()
    bm.loops.layers.uv.new("UVMap")

    # 1. Slim ~22 cm fine cut-stone foundation curb
    add_terrain_swept_strip(
        bm, pts, z_base,
        lambda i, p, bz: [
            (-0.46, bz - 1.30),
            ( 0.46, bz - 1.30),
            ( 0.44, bz + 0.19),
            ( 0.39, bz + 0.24),
            (-0.39, bz + 0.24),
            (-0.44, bz + 0.19),
        ],
        mat_idx=0, u_scale=0.52, v_scale=0.52, level_world_v=True, v_ref_list=z_base,
    )

    # 2. Cedar ground sill (+0.24 .. +0.34 m)
    add_terrain_swept_strip(
        bm, pts, z_base,
        lambda i, p, bz: [
            (-0.43, bz + 0.24),
            ( 0.43, bz + 0.24),
            ( 0.43, bz + 0.34),
            (-0.43, bz + 0.34),
        ],
        mat_idx=1, u_scale=0.55, v_scale=0.55,
    )

    if with_wainscot:
        # Option 1B: short ~0.60 m charred-cedar vertical wainscot + chair rail
        add_terrain_swept_strip(
            bm, pts, z_base,
            lambda i, p, bz: [
                (-0.40, bz + 0.34),
                ( 0.40, bz + 0.34),
                ( 0.40, bz + 0.90),
                (-0.40, bz + 0.90),
            ],
            mat_idx=1, u_scale=0.80, v_scale=0.80, swap_uv=True,
        )
        add_terrain_swept_strip(
            bm, pts, z_base,
            lambda i, p, bz: [
                (-0.44, bz + 0.89),
                ( 0.44, bz + 0.89),
                ( 0.44, bz + 0.94),
                ( 0.40, bz + 0.98),
                (-0.40, bz + 0.98),
                (-0.44, bz + 0.94),
            ],
            mat_idx=1, u_scale=0.55, v_scale=0.55,
        )
        plaster_bot = 0.97
        # Wainscot battens along arcs
        tangents, normals, miters, cum_s, _, _, sharp_corner = polyline_metrics(pts)
        up3 = Vector((0.0, 0.0, 1.0))
        n_bat = max(6, int(cum_s[-1] / 0.50))
        for ib in range(1, n_bat):
            sq = cum_s[-1] * (ib / n_bat)
            if any(sharp_corner[c] and abs(sq - cum_s[c]) < 0.32 for c in range(len(pts))):
                continue
            for seg_i in range(len(pts) - 1):
                if cum_s[seg_i] <= sq <= cum_s[seg_i + 1]:
                    u = (sq - cum_s[seg_i]) / max(1e-5, cum_s[seg_i + 1] - cum_s[seg_i])
                    pos = pts[seg_i].lerp(pts[seg_i + 1], u)
                    bz = z_base[seg_i] * (1 - u) + z_base[seg_i + 1] * u
                    nd = miters[seg_i].lerp(miters[seg_i + 1], u).normalized()
                    td = Vector((-nd.y, nd.x))
                    for side in (-1.0, 1.0):
                        bp = pos + nd * (side * 0.412)
                        add_oriented_box(
                            bm, Vector((bp.x, bp.y, bz + 0.62)),
                            Vector((td.x, td.y, 0.0)), Vector((nd.x, nd.y, 0.0)), up3,
                            0.040, 0.026, 0.54, mat_idx=1, uv_scale=0.75, vertical_grain=True,
                        )
                    break
    else:
        plaster_bot = 0.34

    # 3. Warm cream shikkui plaster + tie-beam + top plate
    add_terrain_swept_strip(
        bm, pts, z_base,
        lambda i, p, bz: [
            (-0.37, bz + plaster_bot),
            ( 0.37, bz + plaster_bot),
            ( 0.37, bz + 2.74),
            ( 0.00, bz + 3.28),
            (-0.37, bz + 2.74),
        ],
        mat_idx=2, u_scale=0.34, v_scale=0.34, level_world_v=True, v_ref_list=z_base,
    )
    add_terrain_swept_strip(
        bm, pts, z_base,
        lambda i, p, bz: [
            (-0.41, bz + 2.18),
            ( 0.41, bz + 2.18),
            ( 0.41, bz + 2.28),
            (-0.41, bz + 2.28),
        ],
        mat_idx=1, u_scale=0.55, v_scale=0.55,
    )
    add_terrain_swept_strip(
        bm, pts, z_base,
        lambda i, p, bz: [
            (-0.43, bz + 2.66),
            ( 0.43, bz + 2.66),
            ( 0.43, bz + 2.78),
            (-0.43, bz + 2.78),
        ],
        mat_idx=1, u_scale=0.55, v_scale=0.55,
    )

    append_continuous_roof_and_details(
        bm, pts, z_base, mats_idx,
        eave_half_w=0.98, eave_base_z=2.76, ridge_z=3.45, mune_h=0.18,
        post_w=0.38, post_bot_z=0.33, post_top_z=2.73,
        bay_pitch=2.55, rafter_pitch=0.44, rib_pitch=0.32,
        start_open=True, end_open=True,
    )
    finalize_bmesh_object(bm, "EstateTsujibei", mat_list)


def run_estate_study(with_wainscot, prefix):
    scene, cam, mats = clear_and_setup_scene()
    build_terrain_grid("DioramaGround", -18.0, 28.0, -14.0, 26.0, 96, 80, estate_ground_z)
    import_reference_asset(os.path.join(ASSETS, "tsuma_040_gate_estate_nagayamon.glb"), (-10.6, -3.5, 0.0), 0.0)
    masako_z, _ = estate_ground_z(0.6, -5.2)
    import_reference_asset(os.path.join(ASSETS, "tsuma_hero_akodo_masako.glb"), (0.6, -5.2, masako_z), -20.0)
    build_estate_study(mats, with_wainscot=with_wainscot)

    render_shot(scene, cam, f"{prefix}_overview.png", (-5.8, -25.8, 16.0), (6.5, 3.0, 2.0), 1600, 900, lens=35)
    render_shot(scene, cam, f"{prefix}_closeup.png", (4.8, -11.5, 4.6), (11.5, -0.5, 1.9), 1280, 720, lens=42)


# ---------------------------------------------------------------------------
# STUDY 2 — TEMPLE TO AMATERASU ELEVATED FINE-ASHLAR TERRACE + PARAPET
# ---------------------------------------------------------------------------
def amaterasu_bastion_pts():
    # CCW around interior NE sanctuary courtyard -> +normal points OUTSIDE downhill (SW -> S -> SE)!
    anchors = [
        Vector((-12.0,  7.5)),
        Vector((-6.5,   3.0)),
        Vector((-1.5,  -1.0)),
        Vector(( 4.0,  -4.5)),  # sharp 90-ish corner!
        Vector(( 8.5,  -0.5)),
        Vector((12.5,   4.0)),
        Vector((16.0,   9.5)),
    ]
    return subdivide_smooth_polyline(anchors, sharp_indices=[3], max_step=1.6)


def signed_dist_to_bastion_out(x, y):
    """Negative inside courtyard (NE side), positive outside downhill (SW/SE side)."""
    pts, _ = amaterasu_bastion_pts()
    tangents, normals, _, _, _, _, _ = polyline_metrics(pts)
    best_d2 = 1e9
    best_sign = 1.0
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        ab = b - a
        ab2 = ab.length_squared
        t = max(0.0, min(1.0, (Vector((x, y)) - a).dot(ab) / max(1e-6, ab2)))
        proj = a + ab * t
        dvec = Vector((x, y)) - proj
        d2 = dvec.length_squared
        if d2 < best_d2:
            best_d2 = d2
            # Inside vs outside using outward normal normals[i] (which points toward +w = OUTSIDE)
            best_sign = 1.0 if dvec.dot(normals[i]) >= 0 else -1.0
    return best_sign * math.sqrt(best_d2)


def amaterasu_ground_z(x, y):
    # Subtle natural hill climb westward toward mountain spurs (-x -> +0.9 m)
    hill_rise = 0.85 * smoothstep((-x + 4.0) / 22.0)
    sd = signed_dist_to_bastion_out(x, y)
    # Inside sanctuary courtyard (sd < 0.2): terrain sits UP at elevated terrace (+2.35 m)!
    # Outside (sd > 0.8): terrain drops cleanly down to approach path (hill_rise)!
    t_terrace = smoothstep((0.85 - sd) / 1.10)
    z = hill_rise + 2.35 * t_terrace
    grass = max(0.30, 0.80 * smoothstep((-y - 1.5) / 8.0))
    return z, grass


def run_amaterasu_study():
    scene, cam, mats = clear_and_setup_scene()
    build_terrain_grid("AmaterasuTerrain", -20.0, 24.0, -16.0, 20.0, 110, 96, amaterasu_ground_z)

    pts, sharp_out = amaterasu_bastion_pts()
    n_pts = len(pts)
    # Exterior base follows gentle natural hill_rise; interior top rim rides +2.35 m higher continuously!
    outer_z = [0.85 * smoothstep((-p.x + 4.0) / 22.0) - 0.05 for p in pts]
    rim_z = [oz + 2.40 for oz in outer_z]

    # Courtyard Torii & Masako (exterior base + interior courtyard!)
    torii_z, _ = amaterasu_ground_z(3.8, 7.2)
    import_reference_asset(os.path.join(ASSETS, "tsuma_032_torii_amaterasu.glb"), (3.8, 7.2, torii_z - 0.05), -42.0)
    m_ext_z, _ = amaterasu_ground_z(0.4, -5.8)
    import_reference_asset(os.path.join(ASSETS, "tsuma_hero_akodo_masako.glb"), (0.4, -5.8, m_ext_z), 135.0)
    m_int_z, _ = amaterasu_ground_z(2.4, 2.2)
    import_reference_asset(os.path.join(ASSETS, "tsuma_hero_akodo_masako.glb"), (2.4, 2.2, m_int_z), -35.0)

    mat_list = [
        mats["ashlar"],       # 0 fine coursed castle ashlar
        mats["quoin_coping"], # 1 granite coping & subtle quoins
        mats["cedar"],        # 2
        mats["plaster"],      # 3
        mats["kawara"],       # 4
        mats["ridge"],        # 5
        mats["win_shadow"],   # 6
    ]
    mats_idx = {"cedar": 2, "kawara": 4, "ridge": 5}
    bm = bmesh.new()
    bm.loops.layers.uv.new("UVMap")

    def terrace_outer_w(z_val, oz_val, rz_val):
        z_bot_ref = oz_val - 1.20
        t = max(0.0, min(1.0, (z_val - z_bot_ref) / max(1e-4, rz_val - z_bot_ref)))
        return 0.56 + 0.78 * ((1.0 - t) ** 1.35)

    # 1. Elevated asymmetric fine-ashlar retaining base (+w is OUTER downhill, -w is INNER courtyard!)
    def amaterasu_terrace_profile(i, p, rz):
        oz = outer_z[i]
        z_bot = oz - 1.20
        outer_pts = []
        for tf in (0.0, 0.25, 0.50, 0.75, 1.0):
            zv = z_bot + (rz - z_bot) * tf
            outer_pts.append((terrace_outer_w(zv, oz, rz), zv))
        return [(-0.56, z_bot)] + outer_pts + [(-0.52, rz)]

    add_terrain_swept_strip(
        bm, pts, rim_z,
        amaterasu_terrace_profile,
        mat_idx=0, u_scale=0.68, v_scale=0.68, level_world_v=True, v_ref_list=rim_z,
    )

    # 2. Granite rim coping flush along top of terrace escarpment (rz .. rz + 0.14)
    add_terrain_swept_strip(
        bm, pts, rim_z,
        lambda i, p, rz: [
            (-0.56, rz),
            ( 0.62, rz),
            ( 0.60, rz + 0.09),
            ( 0.52, rz + 0.14),
            (-0.48, rz + 0.14),
            (-0.54, rz + 0.09),
        ],
        mat_idx=1, u_scale=0.55, v_scale=0.55,
    )

    # 3. Subtle low-relief sangi-zumi corner quoins at outer sharp corner
    tangents, normals, miters, cum_s, turn_signs, _, sharp_corner = polyline_metrics(pts)
    for ci in sharp_out:
        if not (0 < ci < n_pts - 1):
            continue
        p = pts[ci]
        rz = rim_z[ci]
        oz = outer_z[ci]
        m_out = miters[ci] * turn_signs[ci]
        n_in = normals[ci - 1] * turn_signs[ci]
        n_out = normals[ci] * turn_signs[ci]
        t_in = tangents[ci - 1]
        t_out = tangents[ci]
        z_q_bot = oz - 0.18
        total_h = (rz - 0.01) - z_q_bot
        n_courses = 8
        course_h = total_h / n_courses
        for c in range(n_courses):
            z0 = z_q_bot + c * course_h + 0.010
            z1 = min(rz - 0.01, z_q_bot + (c + 1) * course_h - 0.010)
            wb = terrace_outer_w(z0, oz, rz) + 0.038
            wt = terrace_outer_w(z1, oz, rz) + 0.038
            w_bur = 0.22
            l_in = 0.78 if c % 2 == 0 else 0.42
            l_out = 0.42 if c % 2 == 0 else 0.78

            q0b, q3b = p + m_out * wb, p + m_out * w_bur
            q1b, q2b = p - t_in * l_in + n_in * wb, p - t_in * l_in + n_in * w_bur
            q0t, q3t = p + m_out * wt, p + m_out * w_bur
            q1t, q2t = p - t_in * l_in + n_in * wt, p - t_in * l_in + n_in * w_bur
            add_battered_quad_prism(bm, [q0b, q1b, q2b, q3b], [q0t, q1t, q2t, q3t], z0, z1, mat_idx=1, uv_scale=0.68)

            q5b, q4b = p + t_out * l_out + n_out * wb, p + t_out * l_out + n_out * w_bur
            q5t, q4t = p + t_out * l_out + n_out * wt, p + t_out * l_out + n_out * w_bur
            add_battered_quad_prism(bm, [q0b, q3b, q4b, q5b], [q0t, q3t, q4t, q5t], z0, z1, mat_idx=1, uv_scale=0.68)

    # 4. Upper continuous parapet wall riding smoothly on the courtyard rim!
    add_terrain_swept_strip(
        bm, pts, rim_z,
        lambda i, p, rz: [
            (-0.46, rz + 0.14),
            ( 0.46, rz + 0.14),
            ( 0.46, rz + 0.28),
            (-0.46, rz + 0.28),
        ],
        mat_idx=2, u_scale=0.55, v_scale=0.55,
    )
    add_terrain_swept_strip(
        bm, pts, rim_z,
        lambda i, p, rz: [
            (-0.40, rz + 0.28),
            ( 0.40, rz + 0.28),
            ( 0.40, rz + 1.48),
            ( 0.00, rz + 2.02),
            (-0.40, rz + 1.48),
        ],
        mat_idx=3, u_scale=0.34, v_scale=0.34, level_world_v=True, v_ref_list=rim_z,
    )
    add_terrain_swept_strip(
        bm, pts, rim_z,
        lambda i, p, rz: [
            (-0.44, rz + 1.12),
            ( 0.44, rz + 1.12),
            ( 0.44, rz + 1.22),
            (-0.44, rz + 1.22),
        ],
        mat_idx=2, u_scale=0.55, v_scale=0.55,
    )
    add_terrain_swept_strip(
        bm, pts, rim_z,
        lambda i, p, rz: [
            (-0.46, rz + 1.40),
            ( 0.46, rz + 1.40),
            ( 0.46, rz + 1.52),
            (-0.46, rz + 1.52),
        ],
        mat_idx=2, u_scale=0.55, v_scale=0.55,
    )

    # Recessed barred renji-koshi sanctuary windows centered in each 2.65 m bay
    up3 = Vector((0.0, 0.0, 1.0))
    marks = [0] + [i for i in range(1, n_pts - 1) if sharp_corner[i]] + [n_pts - 1]
    for m_idx in range(len(marks) - 1):
        s_a = cum_s[marks[m_idx]]
        s_b = cum_s[marks[m_idx + 1]]
        if s_b <= s_a + 1.2:
            continue
        n_bays = max(1, round((s_b - s_a) / 2.65))
        bay_l = (s_b - s_a) / n_bays
        if bay_l < 1.85:
            continue
        for bi in range(n_bays):
            sq = s_a + (bi + 0.5) * bay_l
            for seg_i in range(n_pts - 1):
                if cum_s[seg_i] <= sq <= cum_s[seg_i + 1]:
                    u = (sq - cum_s[seg_i]) / max(1e-5, cum_s[seg_i + 1] - cum_s[seg_i])
                    pos = pts[seg_i].lerp(pts[seg_i + 1], u)
                    rz = rim_z[seg_i] * (1 - u) + rim_z[seg_i + 1] * u
                    nd = miters[seg_i].lerp(miters[seg_i + 1], u).normalized()
                    td = Vector((-nd.y, nd.x))
                    t3 = Vector((td.x, td.y, 0.0))
                    n3 = Vector((nd.x, nd.y, 0.0))
                    for side in (-1.0, 1.0):
                        wc = pos + nd * (side * 0.410)
                        add_oriented_box(bm, Vector((wc.x, wc.y, rz + 0.80)), t3, n3, up3, 0.78, 0.016, 0.40, 6, uv_scale=1.0)
                        for ds in (-0.26, -0.13, 0.0, 0.13, 0.26):
                            bc = pos + td * ds + nd * (side * 0.434)
                            add_oriented_box(bm, Vector((bc.x, bc.y, rz + 0.80)), t3, n3, up3, 0.036, 0.032, 0.40, 2, uv_scale=0.75, vertical_grain=True)
                        lc = pos + nd * (side * 0.440)
                        add_oriented_box(bm, Vector((lc.x, lc.y, rz + 1.02)), t3, n3, up3, 0.94, 0.072, 0.068, 2, uv_scale=0.65)
                        sc = pos + nd * (side * 0.446)
                        add_oriented_box(bm, Vector((sc.x, sc.y, rz + 0.57)), t3, n3, up3, 0.98, 0.088, 0.072, 2, uv_scale=0.65)
                        for ds in (-0.43, 0.43):
                            jc = pos + td * ds + nd * (side * 0.436)
                            add_oriented_box(bm, Vector((jc.x, jc.y, rz + 0.80)), t3, n3, up3, 0.072, 0.068, 0.44, 2, uv_scale=0.65, vertical_grain=True)
                    break

    append_continuous_roof_and_details(
        bm, pts, rim_z, mats_idx,
        eave_half_w=1.08, eave_base_z=1.50, ridge_z=2.22, mune_h=0.20,
        post_w=0.41, post_bot_z=0.27, post_top_z=1.47,
        bay_pitch=2.65, rafter_pitch=0.46, rib_pitch=0.33,
        start_open=True, end_open=True, gable_scale=1.08,
    )
    finalize_bmesh_object(bm, "AmaterasuTerraceBastion", mat_list)

    render_shot(scene, cam, "opt2_amaterasu_exterior.png", (-7.2, -21.2, 11.8), (2.2, 1.2, 2.7), 1600, 900, lens=34)
    render_shot(scene, cam, "opt2_amaterasu_stone_closeup.png", (-2.2, -12.0, 3.6), (3.5, -3.5, 2.1), 1280, 720, lens=42)
    render_shot(scene, cam, "opt2_amaterasu_interior.png", (10.6, 4.8, 7.0), (0.4, 0.4, 3.4), 1280, 720, lens=35)


# ---------------------------------------------------------------------------
# STUDY 3 — KAKITA DUELING ACADEMY: WOODEN PILING BOARDWALK PROMENADE
# ---------------------------------------------------------------------------
def academy_ground_z(x, y):
    # Plateau inside NW courtyard (x > -2 & y > -2 with curved bastion edge around (-2, 4)) dropping down 1.50 m to marsh!
    # Arc center around (-2, 5) vs corner
    d_in_y = y - (-2.0)
    d_in_x = x - (-7.5)
    t_plat = min(smoothstep((d_in_y + 1.2) / 3.5), smoothstep((d_in_x + 1.2) / 3.5))
    z = 1.50 * t_plat - 0.12 * smoothstep((-y - 6.0) / 5.0)
    grass = 1.0 - 0.65 * t_plat
    return z, grass


def run_academy_boardwalk_study():
    scene, cam, mats = clear_and_setup_scene()
    build_terrain_grid("AcademyMarshGround", -18.0, 22.0, -16.0, 20.0, 96, 84, academy_ground_z)

    # Low marsh water plane outside edge
    water_bm = bmesh.new()
    v0 = water_bm.verts.new((-18.0, -16.0, -0.05))
    v1 = water_bm.verts.new(( 22.0, -16.0, -0.05))
    v2 = water_bm.verts.new(( 22.0, -4.5, -0.05))
    v3 = water_bm.verts.new((-18.0, -4.5, -0.05))
    water_bm.faces.new((v0, v1, v2, v3))
    wm = bpy.data.meshes.new("MarshWater")
    water_bm.to_mesh(wm)
    water_bm.free()
    wmat = bpy.data.materials.new("WaterMat")
    wmat.use_nodes = True
    bsdf = wmat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (0.09, 0.22, 0.24, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.10
    wo = bpy.data.objects.new("MarshWater", wm)
    wo.data.materials.append(wmat)
    scene.collection.objects.link(wo)

    # Academy Yakuimon gate & Masako standing right on the boardwalk!
    gate_z, _ = academy_ground_z(6.0, 4.5)
    import_reference_asset(os.path.join(ASSETS, "tsuma_043_gate_compound_yakuimon.glb"), (6.0, 4.5, gate_z), 0.0)
    import_reference_asset(os.path.join(ASSETS, "tsuma_hero_akodo_masako.glb"), (2.8, -2.5, 1.56), -15.0)

    # Curved SE-SW Academy piling boardwalk centerline: outer side (+normal) overlooks marsh (-y / -x), deck top = +1.56 m
    bw_pts = [
        Vector((-8.2, 13.5)),
        Vector((-8.2,  8.5)),
    ]
    # Sweep smooth 90deg curved arc (like Kakita Academy left bastion in tsuma_ref_academy.png!) around (-2.2, 3.5), R=6.0 -> y=-2.5
    cx, cy, rad = -2.2, 3.5, 6.0
    for k in range(1, 9):
        ang = math.pi + (0.5 * math.pi) * (k / 8.0)  # 180 -> 270 deg
        bw_pts.append(Vector((cx + rad * math.cos(ang), cy + rad * math.sin(ang))))
    bw_pts.extend([
        Vector(( 2.5, -2.5)),
        Vector(( 8.0, -2.5)),
        Vector((14.0, -2.5)),
    ])
    pts, _ = subdivide_smooth_polyline(bw_pts, sharp_indices=[], max_step=1.8)
    deck_z = [1.56] * len(pts)

    mat_list = [
        mats["planks"],      # 0 plank decking
        mats["warm_timber"], # 1 pilings, beams, X-braces, railings
        mats["cedar"],       # 2 iron caps / darker hardware / dark shadow treads
    ]
    bm = bmesh.new()
    bm.loops.layers.uv.new("UVMap")

    # 1. Continuous 2.8 m-wide plank boardwalk deck (top at +1.56 m)
    half_w = 1.40
    add_terrain_swept_strip(
        bm, pts, deck_z,
        lambda i, p, dz: [
            (-half_w, dz - 0.10),
            ( half_w, dz - 0.10),
            ( half_w, dz),
            (-half_w, dz),
        ],
        mat_idx=0, u_scale=0.55, v_scale=0.55,
    )

    # 2. Inner/outer longitudinal ledger girders & outer edge curb beam
    for lat in (-half_w + 0.12, half_w - 0.12):
        add_terrain_swept_strip(
            bm, pts, deck_z,
            lambda i, p, dz, l=lat: [
                (l - 0.10, dz - 0.34),
                (l + 0.10, dz - 0.34),
                (l + 0.10, dz - 0.10),
                (l - 0.10, dz - 0.10),
            ],
            mat_idx=1, u_scale=0.55, v_scale=0.55,
        )

    # Outer handrail + mid-rail along +normal edge (lat = +half_w - 0.10), split cleanly around stairhead
    tangents, normals, miters, cum_s, _, _, _ = polyline_metrics(pts)
    up3 = Vector((0.0, 0.0, 1.0))
    s_stair = cum_s[-1] * 0.76
    stair_half_open = 1.12
    rail_w = half_w - 0.10

    def slice_polyline_by_s(pts_in, cum_s_in, s0, s1):
        out_pts = []
        s0 = max(0.0, s0)
        s1 = min(cum_s_in[-1], s1)
        if s1 <= s0 + 1e-4:
            return out_pts
        for idx_s, sv in enumerate((s0, s1)):
            for seg_i in range(len(pts_in) - 1):
                if cum_s_in[seg_i] - 1e-5 <= sv <= cum_s_in[seg_i + 1] + 1e-5:
                    u = (sv - cum_s_in[seg_i]) / max(1e-5, cum_s_in[seg_i + 1] - cum_s_in[seg_i])
                    p_interp = pts_in[seg_i].lerp(pts_in[seg_i + 1], u)
                    if idx_s == 0:
                        out_pts.append(p_interp)
                        for k in range(seg_i + 1, len(pts_in)):
                            if s0 + 1e-4 < cum_s_in[k] < s1 - 1e-4:
                                out_pts.append(pts_in[k].copy())
                    else:
                        out_pts.append(p_interp)
                    break
        return out_pts

    for seg_s0, seg_s1 in ((0.0, s_stair - stair_half_open), (s_stair + stair_half_open, cum_s[-1])):
        rail_pts = slice_polyline_by_s(pts, cum_s, seg_s0, seg_s1)
        if len(rail_pts) < 2:
            continue
        rail_z = [1.56] * len(rail_pts)
        for rz_off, rh, rw in ((0.98, 0.08, 0.10), (0.48, 0.055, 0.06)):
            add_terrain_swept_strip(
                bm, rail_pts, rail_z,
                lambda i, p, dz, zo=rz_off, h=rh, w=rw: [
                    (rail_w - w * 0.5, dz + zo - h * 0.5),
                    (rail_w + w * 0.5, dz + zo - h * 0.5),
                    (rail_w + w * 0.5, dz + zo + h * 0.5),
                    (rail_w - w * 0.5, dz + zo + h * 0.5),
                ],
                mat_idx=1, u_scale=0.55, v_scale=0.55,
            )

    # 3. Pilings, cross-girders, X-bracing, and vertical newels along arc length!
    def sample_bw(sq):
        sq = max(0.0, min(cum_s[-1], sq))
        for seg_i in range(len(pts) - 1):
            if cum_s[seg_i] - 1e-5 <= sq <= cum_s[seg_i + 1] + 1e-5:
                u = (sq - cum_s[seg_i]) / max(1e-5, cum_s[seg_i + 1] - cum_s[seg_i])
                pos = pts[seg_i].lerp(pts[seg_i + 1], u)
                nd = miters[seg_i].lerp(miters[seg_i + 1], u).normalized()
                td = Vector((-nd.y, nd.x))
                return pos, td, nd
        return pts[-1], tangents[-1], normals[-1]

    # Flanking stair-head newel posts + dark iron caps right at the open stair gap
    for sq_edge in (s_stair - stair_half_open, s_stair + stair_half_open):
        ep, et, en = sample_bw(sq_edge)
        t3_e = Vector((et.x, et.y, 0.0))
        n3_e = Vector((en.x, en.y, 0.0))
        newel_e = ep + en * rail_w
        add_oriented_box(bm, Vector((newel_e.x, newel_e.y, 1.56 + 0.54)), t3_e, n3_e, up3, 0.12, 0.12, 1.08, 1, uv_scale=0.55, vertical_grain=True)
        add_oriented_box(bm, Vector((newel_e.x, newel_e.y, 1.56 + 1.10)), t3_e, n3_e, up3, 0.14, 0.14, 0.05, 2, uv_scale=0.6)

    n_bents = max(4, round(cum_s[-1] / 2.5))
    bents = []
    for ib in range(n_bents + 1):
        sq = cum_s[-1] * (ib / n_bents)
        pos, td, nd = sample_bw(sq)
        t3 = Vector((td.x, td.y, 0.0))
        n3 = Vector((nd.x, nd.y, 0.0))
        p_out = pos + nd * (half_w - 0.14)
        p_in = pos - nd * (half_w - 0.14)

        # Pair of pilings extending down -1.10 m into marsh + cross-beam
        for px in (p_in, p_out):
            add_oriented_box(bm, Vector((px.x, px.y, 0.18)), t3, n3, up3, 0.21, 0.21, 2.56, 1, uv_scale=0.55, vertical_grain=True)
        add_oriented_box(bm, Vector((pos.x, pos.y, 1.30)), t3, n3, up3, 0.18, half_w * 2.0 + 0.14, 0.20, 1, uv_scale=0.55)

        # Newel post on outer railing + dark iron post cap (skip inside open stairhead gap)
        if abs(sq - s_stair) >= stair_half_open + 0.18:
            newel = pos + nd * rail_w
            add_oriented_box(bm, Vector((newel.x, newel.y, 1.56 + 0.54)), t3, n3, up3, 0.12, 0.12, 1.08, 1, uv_scale=0.55, vertical_grain=True)
            add_oriented_box(bm, Vector((newel.x, newel.y, 1.56 + 1.10)), t3, n3, up3, 0.14, 0.14, 0.05, 2, uv_scale=0.6)
        bents.append((pos, td, nd, p_out))

        # Fine balusters inside bay (skip inside open stairhead gap)
        if ib < n_bents:
            next_sq = cum_s[-1] * ((ib + 1) / n_bents)
            for frac in (0.25, 0.50, 0.75):
                bsq = sq + (next_sq - sq) * frac
                if abs(bsq - s_stair) < stair_half_open + 0.18:
                    continue
                bp, bt, bn = sample_bw(bsq)
                bw_p = bp + bn * rail_w
                add_oriented_box(
                    bm, Vector((bw_p.x, bw_p.y, 1.56 + 0.49)),
                    Vector((bt.x, bt.y, 0.0)), Vector((bn.x, bn.y, 0.0)), up3,
                    0.055, 0.055, 0.94, 1, uv_scale=0.6, vertical_grain=True,
                )

    # Diagonal X-bracing between adjacent outer pilings!
    for ib in range(len(bents) - 1):
        _, _, _, pA = bents[ib]
        _, _, _, pB = bents[ib + 1]
        gA = academy_ground_z(pA.x, pA.y)[0]
        gB = academy_ground_z(pB.x, pB.y)[0]
        z_lo = min(0.85, max(0.18, max(gA, gB) + 0.14))
        for z_a, z_b in ((z_lo, 1.30), (1.30, z_lo)):
            a3 = Vector((pA.x, pA.y, z_a))
            b3 = Vector((pB.x, pB.y, z_b))
            dv = b3 - a3
            L = dv.length
            d_ax = dv / L
            # normal sideways
            n_out = Vector((d_ax.y, -d_ax.x, 0.0)).normalized()
            y_perp = d_ax.cross(n_out).normalized()
            add_oriented_box(bm, a3.lerp(b3, 0.5), d_ax, n_out, y_perp, L + 0.06, 0.09, 0.11, 1, uv_scale=0.6)

    # 4. Integrated wooden access stair descending to marsh edge (at sq ~ 28.0 -> outer side +normal)
    st_pos, st_td, st_nd = sample_bw(s_stair)
    t3 = Vector((st_td.x, st_td.y, 0.0))
    n3 = Vector((st_nd.x, st_nd.y, 0.0))
    stair_top = Vector((st_pos.x, st_pos.y, 1.52)) + n3 * half_w
    stair_bot = Vector((st_pos.x, st_pos.y, -0.05)) + n3 * (half_w + 3.0)
    stair_dir = (stair_bot - stair_top).normalized()
    stair_len = (stair_bot - stair_top).length
    stair_up = t3.cross(stair_dir).normalized()
    if stair_up.z < 0:
        stair_up = -stair_up
    for side in (-1.12, 1.12):
        sc = stair_top.lerp(stair_bot, 0.5) + t3 * side
        add_oriented_box(bm, sc, t3, stair_dir, stair_up, 0.12, stair_len + 0.15, 0.24, 1, uv_scale=0.6)
        hr = sc + Vector((0, 0, 0.92))
        add_oriented_box(bm, hr, t3, stair_dir, stair_up, 0.09, stair_len + 0.10, 0.08, 1, uv_scale=0.6)
        mr = sc + Vector((0, 0, 0.47))
        add_oriented_box(bm, mr, t3, stair_dir, stair_up, 0.06, stair_len + 0.08, 0.055, 1, uv_scale=0.6)
        for f_bal in (0.33, 0.67):
            sb = stair_top.lerp(stair_bot, f_bal) + t3 * side
            add_oriented_box(bm, sb + Vector((0, 0, 0.46)), t3, n3, up3, 0.055, 0.055, 0.92, 1, uv_scale=0.6, vertical_grain=True)
        # Bottom stair newels + iron post caps
        bn = stair_bot + t3 * side
        add_oriented_box(bm, bn + Vector((0, 0, 0.50)), t3, n3, up3, 0.12, 0.12, 1.06, 1, uv_scale=0.6, vertical_grain=True)
        add_oriented_box(bm, bn + Vector((0, 0, 1.04)), t3, n3, up3, 0.14, 0.14, 0.05, 2, uv_scale=0.6)
    for step_i in range(7):
        f = (step_i + 0.5) / 7.0
        tc = stair_top.lerp(stair_bot, f)
        add_oriented_box(bm, tc, t3, n3, up3, 2.16, 0.36, 0.08, 0, uv_scale=0.6)

    finalize_bmesh_object(bm, "AcademyBoardwalk", mat_list)

    render_shot(scene, cam, "opt3_academy_boardwalk_overview.png", (-12.5, -16.5, 9.2), (1.0, 1.0, 1.4), 1600, 900, lens=35)
    render_shot(scene, cam, "opt3_academy_boardwalk_closeup.png", (1.0, -11.8, 3.7), (4.6, -2.5, 1.65), 1280, 720, lens=40)


def main():
    # Scene 1A & 1B: identical terrain, curve, and cameras
    run_estate_study(with_wainscot=False, prefix="opt1a_estate_plaster")
    run_estate_study(with_wainscot=True, prefix="opt1b_estate_wainscot")

    # Scene 2: Amaterasu elevated ashlar terrace
    run_amaterasu_study()

    # Scene 3: Kakita Academy curved boardwalk
    run_academy_boardwalk_study()
    print("ALL 9 COMPARISON RENDERS COMPLETE!")


if __name__ == "__main__":
    main()
