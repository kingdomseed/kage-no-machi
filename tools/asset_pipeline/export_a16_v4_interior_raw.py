"""Export clean, untextured interior GLB layers for A-16 v4 Tripo 4K texturing.

Outputs in tools/asset_pipeline/work/a16_tripo_v4/:
- a16_v4_interior_base_raw.glb  (Ground podium, gejin ambulatory, curved stairs,
  niwa sun court & moat, and open ground-level Honden sanctum up to Z = 10.20m)
- a16_v4_interior_chukai_raw.glb (Story-2 circular mezzanine gallery Z = 6.20..10.60m,
  balustrades, stairwell railings, 16 inner upper columns & ring lintel)

Run with:
  /Applications/Blender.app/Contents/MacOS/Blender --background \
    --python tools/asset_pipeline/export_a16_v4_interior_raw.py
"""

import math
import os
import sys

import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DIR = os.path.join(REPO_ROOT, "tools", "asset_pipeline", "work", "a16_tripo_v4")


class RawMeshBuilder:
    def __init__(self, name, mat):
        self.name = name
        self.bm = bmesh.new()
        self.mat = mat

    def add_box(self, size, center=(0.0, 0.0, 0.0), rot_euler=(0.0, 0.0, 0.0)):
        sx, sy, sz = size
        xform = (
            Matrix.Translation(center)
            @ Euler(rot_euler, "XYZ").to_matrix().to_4x4()
            @ Matrix.Diagonal((sx, sy, sz, 1.0))
        )
        ret = bmesh.ops.create_cube(self.bm, size=1.0, matrix=xform)
        vset = set(ret["verts"])
        faces = [f for f in self.bm.faces if all(v in vset for v in f.verts)]
        bmesh.ops.recalc_face_normals(self.bm, faces=faces)
        return faces

    def add_cylinder(self, r_bot, r_top, depth, center=(0.0, 0.0, 0.0), rot_euler=(0.0, 0.0, 0.0), segs=12):
        xform = Matrix.Translation(center) @ Euler(rot_euler, "XYZ").to_matrix().to_4x4()
        ret = bmesh.ops.create_cone(
            self.bm,
            cap_ends=True,
            cap_tris=True,
            segments=segs,
            radius1=r_bot,
            radius2=r_top,
            depth=depth,
            matrix=xform,
        )
        vset = set(ret["verts"])
        faces = [f for f in self.bm.faces if all(v in vset for v in f.verts)]
        bmesh.ops.recalc_face_normals(self.bm, faces=faces)
        return faces

    def add_curved_beam(self, r0, r1, z0, z1, th0, th1, segs=16):
        rings = []
        for i in range(segs + 1):
            t = i / segs
            th = th0 + (th1 - th0) * t
            ct, st = math.cos(th), math.sin(th)
            pts = [
                self.bm.verts.new((r0 * ct, r0 * st, z0)),
                self.bm.verts.new((r1 * ct, r1 * st, z0)),
                self.bm.verts.new((r1 * ct, r1 * st, z1)),
                self.bm.verts.new((r0 * ct, r0 * st, z1)),
            ]
            rings.append(pts)
        faces = []
        is_full_loop = abs((th1 - th0) - 2.0 * math.pi) <= 1e-3
        for i in range(segs):
            a, b = rings[i], rings[i + 1]
            for k in range(4):
                kn = (k + 1) % 4
                try:
                    faces.append(self.bm.faces.new((a[k], a[kn], b[kn], b[k])))
                except ValueError:
                    pass
        if not is_full_loop:
            for pts in (rings[0], list(reversed(rings[-1]))):
                try:
                    faces.append(self.bm.faces.new(pts))
                except ValueError:
                    pass
        bmesh.ops.recalc_face_normals(self.bm, faces=faces)
        return faces

    def add_octagonal_slab(self, r_bot, r_top, z0, z1, angle_offset_deg=-112.5):
        segs = 8
        off = math.radians(angle_offset_deg)
        bot_v, top_v = [], []
        for k in range(segs):
            th = off + k * (2.0 * math.pi / segs)
            ct, st = math.cos(th), math.sin(th)
            bot_v.append(self.bm.verts.new((r_bot * ct, r_bot * st, z0)))
            top_v.append(self.bm.verts.new((r_top * ct, r_top * st, z1)))
        faces = []
        for k in range(segs):
            kn = (k + 1) % segs
            faces.append(self.bm.faces.new((bot_v[k], bot_v[kn], top_v[kn], top_v[k])))
        faces.append(self.bm.faces.new(list(reversed(bot_v))))
        faces.append(self.bm.faces.new(top_v))
        bmesh.ops.recalc_face_normals(self.bm, faces=faces)
        return faces

    def add_hollow_octagonal_apron(self, r_in, r_oct_bot, r_oct_top, z0, z1, angle_offset_deg=-112.5, sub_per_side=6):
        off = math.radians(angle_offset_deg)
        in_b, in_t, out_b, out_t = [], [], [], []
        for side in range(8):
            a0 = off + side * (math.pi / 4.0)
            a1 = a0 + (math.pi / 4.0)
            pb0 = Vector((r_oct_bot * math.cos(a0), r_oct_bot * math.sin(a0), z0))
            pb1 = Vector((r_oct_bot * math.cos(a1), r_oct_bot * math.sin(a1), z0))
            pt0 = Vector((r_oct_top * math.cos(a0), r_oct_top * math.sin(a0), z1))
            pt1 = Vector((r_oct_top * math.cos(a1), r_oct_top * math.sin(a1), z1))
            for s in range(sub_per_side):
                t = s / sub_per_side
                th = a0 + (a1 - a0) * t
                in_b.append(self.bm.verts.new((r_in * math.cos(th), r_in * math.sin(th), z0)))
                in_t.append(self.bm.verts.new((r_in * math.cos(th), r_in * math.sin(th), z1)))
                ob = pb0.lerp(pb1, t)
                ot = pt0.lerp(pt1, t)
                out_b.append(self.bm.verts.new((ob.x, ob.y, z0)))
                out_t.append(self.bm.verts.new((ot.x, ot.y, z1)))
        n = len(in_b)
        faces = []
        for i in range(n):
            j = (i + 1) % n
            faces.append(self.bm.faces.new((in_t[i], out_t[i], out_t[j], in_t[j])))
            faces.append(self.bm.faces.new((in_b[j], out_b[j], out_b[i], in_b[i])))
            faces.append(self.bm.faces.new((out_b[i], out_b[j], out_t[j], out_t[i])))
            faces.append(self.bm.faces.new((in_b[j], in_b[i], in_t[i], in_t[j])))
        bmesh.ops.recalc_face_normals(self.bm, faces=faces)
        return faces

    def export_glb(self, out_path):
        bmesh.ops.triangulate(self.bm, faces=self.bm.faces[:])
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces[:])
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        mesh.materials.append(self.mat)
        tri_count = len(mesh.polygons)

        bpy.ops.object.select_all(action="DESELECT")
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)

        bpy.ops.export_scene.gltf(
            filepath=out_path,
            export_format="GLB",
            use_selection=True,
            export_yup=True,
            export_materials="EXPORT",
            export_normals=True,
            export_texcoords=False,
        )
        print(f"Exported {out_path} ({tri_count} tris)")
        return tri_count


def _make_neutral_mat():
    mat = bpy.data.materials.new("tripo_raw_clay")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (0.82, 0.80, 0.77, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.85
    return mat


def _add_curved_stair(b, th_start_deg, th_end_deg, r_in=12.68, r_out=13.88, z0=1.40, z1=6.18, steps=18):
    th0 = math.radians(th_start_deg)
    th1 = math.radians(th_end_deg)
    dz = (z1 - z0) / steps
    for i in range(steps):
        a0 = th0 + (th1 - th0) * (i / steps)
        a1 = th0 + (th1 - th0) * ((i + 1) / steps)
        z_bot = z0 + max(0, i - 1) * dz
        z_top = z0 + (i + 1) * dz
        b.add_curved_beam(r_in, r_out, z_bot, z_top, min(a0, a1), max(a0, a1), segs=2)

    for i in range(steps + 1):
        t = i / steps
        th = th0 + (th1 - th0) * t
        zz = z0 + t * (z1 - z0)
        cx, cy = r_in * math.cos(th), r_in * math.sin(th)
        b.add_box((0.11, 0.11, 0.92), center=(cx, cy, zz + 0.46), rot_euler=(0, 0, th))
        if i < steps:
            th_n = th0 + (th1 - th0) * ((i + 1) / steps)
            zz_n = z0 + ((i + 1) / steps) * (z1 - z0)
            p0 = Vector((r_in * math.cos(th), r_in * math.sin(th), zz + 0.92))
            p1 = Vector((r_in * math.cos(th_n), r_in * math.sin(th_n), zz_n + 0.92))
            dv = p1 - p0
            mid = 0.5 * (p0 + p1)
            q = dv.normalized().to_track_quat("X", "Z")
            xf = (
                Matrix.Translation(mid)
                @ q.to_matrix().to_4x4()
                @ Matrix.Diagonal((dv.length + 0.04, 0.13, 0.11, 1.0))
            )
            ret = bmesh.ops.create_cube(b.bm, size=1.0, matrix=xf)
            vset = set(ret["verts"])
            fs = [f for f in b.bm.faces if all(v in vset for v in f.verts)]
            bmesh.ops.recalc_face_normals(b.bm, faces=fs)


def build_interior_base(out_path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    b = RawMeshBuilder("interior_base", _make_neutral_mat())
    col_step = math.pi / 8.0

    # Podium base & octagonal perimeter terrace apron (Z = -0.35 .. 1.40m)
    b.add_octagonal_slab(16.50, 16.50, -0.35, 0.72, angle_offset_deg=-112.5)
    b.add_hollow_octagonal_apron(14.48, 16.10, 15.85, 0.74, 1.40, angle_offset_deg=-112.5, sub_per_side=5)

    # Zone A: Gejin outer ambulatory floor & inner stone/cedar curb (top walk Z = 1.40m)
    b.add_curved_beam(10.22, 14.46, 0.78, 1.40, 0.0, 2.0 * math.pi, segs=40)
    b.add_curved_beam(10.08, 10.22, 0.74, 1.42, 0.0, 2.0 * math.pi, segs=40)

    # Story-1 inner colonnade (16 hinoki columns + granite plinths + continuous ring beam Z=5.75..6.18m)
    for k in range(16):
        th_c = -math.pi * 0.5 + k * col_step
        cx, cy = 10.45 * math.cos(th_c), 10.45 * math.sin(th_c)
        b.add_cylinder(0.30, 0.27, 0.36, center=(cx, cy, 1.40 + 0.18), segs=10)
        b.add_cylinder(0.24, 0.22, 4.42, center=(cx, cy, 1.76 + 2.21), segs=10)
    b.add_curved_beam(10.22, 10.68, 5.75, 6.18, 0.0, 2.0 * math.pi, segs=40)

    # Twin symmetrical curved staircases ascending from Z=1.40m to mezzanine Z=6.18m
    _add_curved_stair(b, 204.0, 140.0, r_in=12.68, r_out=13.88, z0=1.40, z1=6.18, steps=18)
    _add_curved_stair(b, -24.0, 40.0, r_in=12.68, r_out=13.88, z0=1.40, z1=6.18, steps=18)

    # Crane-bordered tatami prayer mats along ambulatory
    for kb in (1, 2, 5, 6, 7, 8, 9, 10, 13, 14):
        th_m = -math.pi * 0.5 + (kb + 0.5) * col_step
        tx, ty = 12.25 * math.cos(th_m), 12.25 * math.sin(th_m)
        b.add_box((1.05, 2.10, 0.06), center=(tx, ty, 1.435), rot_euler=(0, 0, th_m + math.pi * 0.5))

    # Zone C: Unburied Niwa open courtyard paving, jade water moat & 4 stone bridges
    b.add_curved_beam(6.12, 10.08, 0.76, 1.36, 0.0, 2.0 * math.pi, segs=40)
    b.add_curved_beam(4.52, 4.76, 0.75, 1.42, 0.0, 2.0 * math.pi, segs=40)
    b.add_curved_beam(5.88, 6.12, 0.75, 1.42, 0.0, 2.0 * math.pi, segs=40)
    b.add_curved_beam(4.76, 5.88, 0.74, 1.18, 0.0, 2.0 * math.pi, segs=40)

    # 8 bronze sunbeam inlays set cleanly above courtyard stone (no coplanar z-fight)
    for m in range(8):
        th_ray = m * (math.pi / 4.0)
        rx, ry = 8.10 * math.cos(th_ray), 8.10 * math.sin(th_ray)
        b.add_box((3.88, 0.24, 0.024), center=(rx, ry, 1.375), rot_euler=(0, 0, th_ray))

    # 4 cardinal bridges over the moat
    for th_b, bw in ((-math.pi * 0.5, 2.65), (0.0, 1.75), (math.pi * 0.5, 1.75), (math.pi, 1.75)):
        bx, by = 5.32 * math.cos(th_b), 5.32 * math.sin(th_b)
        b.add_box((1.65, bw, 0.16), center=(bx, by, 1.32), rot_euler=(0, 0, th_b))
        for edge_s in (-1.0, 1.0):
            ct, st = math.cos(th_b), math.sin(th_b)
            ex = bx - edge_s * st * (0.5 * bw - 0.09)
            ey = by + edge_s * ct * (0.5 * bw - 0.09)
            b.add_box((1.60, 0.16, 0.11), center=(ex, ey, 1.455), rot_euler=(0, 0, th_b))

    # Zone D: Ground Honden octagonal sanctum (3-tier stone dais up to Z=2.20m,
    # 8 tall pillars rising to Z=10.20m to match soaring lower cathedral hall!)
    b.add_octagonal_slab(4.55, 4.55, 0.76, 1.60, angle_offset_deg=-112.5)
    b.add_octagonal_slab(4.25, 4.25, 1.60, 1.90, angle_offset_deg=-112.5)
    b.add_octagonal_slab(3.98, 3.98, 1.90, 2.20, angle_offset_deg=-112.5)
    for si in range(4):
        b.add_box((2.65 - si * 0.18, 0.36, 0.21), center=(0.0, -4.45 + si * 0.32, 1.47 + si * 0.21))

    honden_off = math.radians(-112.5)
    for k in range(8):
        th = honden_off + k * (math.pi / 4.0)
        hx, hy = 3.55 * math.cos(th), 3.55 * math.sin(th)
        b.add_cylinder(0.26, 0.22, 0.32, center=(hx, hy, 2.20 + 0.16), segs=10)
        b.add_cylinder(0.20, 0.18, 7.68, center=(hx, hy, 2.52 + 3.84), segs=10)

    for k in range(8):
        th0 = honden_off + k * (math.pi / 4.0)
        th1 = th0 + math.pi / 4.0
        p0 = Vector((3.55 * math.cos(th0), 3.55 * math.sin(th0), 0.0))
        p1 = Vector((3.55 * math.cos(th1), 3.55 * math.sin(th1), 0.0))
        mid_xy = 0.5 * (p0 + p1)
        chord = (p1 - p0).length
        yaw = 0.5 * (th0 + th1) + math.pi * 0.5
        b.add_box((chord + 0.16, 0.34, 0.45), center=(mid_xy.x, mid_xy.y, 9.975), rot_euler=(0, 0, yaw))
        if k >= 1:
            # Leave SW front archway (k=0) open into the shrine!
            b.add_box((chord - 0.32, 0.26, 1.40), center=(mid_xy.x, mid_xy.y, 2.20 + 0.70), rot_euler=(0, 0, yaw))
            b.add_box((chord - 0.32, 0.22, 6.15), center=(mid_xy.x, mid_xy.y, 3.60 + 3.075), rot_euler=(0, 0, yaw))

    # Shimenawa sacred rope & stepped shide across open SW entrance lintel
    y_shim = -3.28
    for i in range(10):
        tm = -1.25 + (i + 0.5) * 0.25
        sag = -0.26 * (1.0 - (tm / 1.25) ** 2)
        thick_r = 0.15 * (1.0 - 0.35 * (abs(tm) / 1.25))
        b.add_box((0.26, thick_r, thick_r), center=(tm, y_shim, 9.30 + sag))
    for sx in (-0.90, -0.45, 0.0, 0.45, 0.90):
        sag = -0.26 * (1.0 - (sx / 1.25) ** 2)
        for z_step, dx in ((0.0, 0.0), (-0.22, 0.05), (-0.44, -0.04)):
            b.add_box(
                (0.14, 0.05, 0.24),
                center=(sx + dx, y_shim - 0.04, 9.14 + sag + z_step),
                rot_euler=(0, 0.25 * (1 if dx >= 0 else -1), 0),
            )

    # Interior sanctum offering table & twin sakaki stands on dais (Z=2.20m)
    for side in (-1.0, 1.0):
        b.add_box((0.52, 0.52, 0.88), center=(side * 1.65, 0.15, 2.20 + 0.44))
        b.add_cylinder(0.20, 0.24, 0.34, center=(side * 1.65, 0.15, 2.20 + 1.05), segs=10)
        b.add_cylinder(0.42, 0.08, 0.85, center=(side * 1.65, 0.15, 2.20 + 1.64), segs=10)
    b.add_box((0.96, 0.58, 0.56), center=(0.0, -1.35, 2.20 + 0.28))

    return b.export_glb(out_path)


def build_interior_chukai(out_path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    b = RawMeshBuilder("interior_chukai", _make_neutral_mat())
    col_step = math.pi / 8.0

    # Mezzanine circular timber deck (Z = 6.20 .. 6.45m) + curved stairwell bridges
    b.add_curved_beam(10.20, 12.64, 6.20, 6.45, 0.0, 2.0 * math.pi, segs=44)
    for d0, d1 in ((40.2, 139.8), (204.2, 335.8)):
        seg_n = max(6, int((d1 - d0) / 8.0))
        b.add_curved_beam(12.64, 13.88, 6.20, 6.45, math.radians(d0), math.radians(d1), segs=seg_n)

    # Outer stairwell safety guardrails along the stair wells
    for d0, d1 in ((-23.2, 39.2), (140.8, 203.2)):
        th_a, th_b = math.radians(d0), math.radians(d1)
        b.add_curved_beam(12.56, 12.68, 7.25, 7.36, th_a, th_b, segs=10)
        b.add_curved_beam(12.58, 12.66, 6.45, 6.56, th_a, th_b, segs=10)
        for si in range(6):
            th_p = th_a + (th_b - th_a) * (si / 5.0)
            b.add_box((0.10, 0.10, 0.70), center=(12.62 * math.cos(th_p), 12.62 * math.sin(th_p), 6.91), rot_euler=(0, 0, th_p))

    # Inner oculus ran-kan balustrade around mezzanine gallery opening (r=10.29m, Z=6.45..7.46m)
    b.add_curved_beam(10.18, 10.42, 6.45, 6.56, 0.0, 2.0 * math.pi, segs=44)
    b.add_curved_beam(10.22, 10.36, 6.92, 7.00, 0.0, 2.0 * math.pi, segs=44)
    b.add_curved_beam(10.18, 10.40, 7.35, 7.46, 0.0, 2.0 * math.pi, segs=44)
    for kb in range(32):
        th_b = (2.0 * math.pi * kb) / 32.0
        b.add_box((0.09, 0.09, 0.78), center=(10.29 * math.cos(th_b), 10.29 * math.sin(th_b), 6.95), rot_euler=(0, 0, th_b))

    # 16 upper interior mezzanine columns (r=10.45m, Z=6.45..10.25m) + ring lintel (10.25..10.60m)
    # Tucked strictly inside r=14.48m lower wall & under 11.40m exterior eave (NO exterior drum!)
    for k in range(16):
        th_c = -math.pi * 0.5 + k * col_step
        b.add_cylinder(0.19, 0.18, 3.80, center=(10.45 * math.cos(th_c), 10.45 * math.sin(th_c), 6.45 + 1.90), segs=10)
    b.add_curved_beam(10.22, 10.65, 10.25, 10.60, 0.0, 2.0 * math.pi, segs=44)

    return b.export_glb(out_path)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    t_base = build_interior_base(os.path.join(OUT_DIR, "a16_v4_interior_base_raw.glb"))
    t_chukai = build_interior_chukai(os.path.join(OUT_DIR, "a16_v4_interior_chukai_raw.glb"))
    print(f"Done: interior_base={t_base} tris, interior_chukai={t_chukai} tris")


if __name__ == "__main__":
    main()
