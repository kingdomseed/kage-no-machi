import bpy
import bmesh
import math
import os
from mathutils import Matrix, Vector

ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
COMP = os.path.join(ROOT, "tools/asset_pipeline/work/g04_components")
ASSETS = os.path.join(ROOT, "assets/models")
OUT_DIR = "/tmp/tsuma_g04_studio_renders"
os.makedirs(OUT_DIR, exist_ok=True)


def remove_small_loose_islands(obj, min_face_frac=0.005):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    visited = set()
    islands = []
    for f in bm.faces:
        if f.index in visited:
            continue
        stack = [f]
        comp = []
        visited.add(f.index)
        while stack:
            cur = stack.pop()
            comp.append(cur)
            for e in cur.edges:
                for nf in e.link_faces:
                    if nf.index not in visited:
                        visited.add(nf.index)
                        stack.append(nf)
        islands.append(comp)
    total = len(bm.faces)
    if len(islands) > 1:
        islands.sort(key=len, reverse=True)
        to_del = []
        for isl in islands[1:]:
            if len(isl) / max(1, total) < min_face_frac:
                to_del.extend(isl)
        if to_del:
            bmesh.ops.delete(bm, geom=to_del, context="FACES")
            bm.to_mesh(obj.data)
            obj.data.update()
            print(f"CLEAN_ISLANDS {obj.name}: removed {len(to_del)} tiny stray faces")
    bm.free()


def verify_and_fix_bow_plus_x(obj, code, check_rudder=True):
    """Ensure boat length runs along X and bow points +X (stern/rudder at -X)."""
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    sx, sy = max(xs) - min(xs), max(ys) - min(ys)
    if sy > sx * 1.15:
        obj.data.transform(Matrix.Rotation(math.pi * 0.5, 4, "Z"))
        obj.data.update()

    # Check stern (rudder blade dips lowest near x_end OR fuller stern width)
    xs = [v.co.x for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    cx = 0.5 * (min(xs) + max(xs))
    sx = max(xs) - min(xs)
    min_z, max_z = min(zs), max(zs)
    sz = max_z - min_z

    if check_rudder:
        # Rudder blade descends lowest at the stern end! Check lowest 8% Z verts near ends.
        low_end_xs = [
            v.co.x - cx
            for v in obj.data.vertices
            if v.co.z < min_z + sz * 0.14 and abs(v.co.x - cx) > sx * 0.28
        ]
        if low_end_xs:
            avg_rudder_x = sum(low_end_xs) / len(low_end_xs)
            if avg_rudder_x > 0.0:
                obj.data.transform(Matrix.Rotation(math.pi, 4, "Z"))
                obj.data.update()
                print(f"BOW_ORIENTATION_CHECK {code}: flipped 180° so rudder/stern is at -X and bow at +X")
            else:
                print(f"BOW_ORIENTATION_CHECK {code}: rudder/stern confirmed at -X (avg_x={avg_rudder_x:.3f}), bow at +X")
    else:
        # For B1 skiff: pointed bow tip is narrower in Y near the end than stern transom
        neg_ys = [abs(v.co.y) for v in obj.data.vertices if v.co.x - cx < -sx * 0.36]
        pos_ys = [abs(v.co.y) for v in obj.data.vertices if v.co.x - cx > sx * 0.36]
        if neg_ys and pos_ys:
            w_neg = max(neg_ys)
            w_pos = max(pos_ys)
            if w_pos > w_neg * 1.05:
                obj.data.transform(Matrix.Rotation(math.pi, 4, "Z"))
                obj.data.update()
                print(f"BOW_ORIENTATION_CHECK {code}: flipped 180° so narrower pointed bow is at +X")
            else:
                print(f"BOW_ORIENTATION_CHECK {code}: narrower bow confirmed at +X (w_pos={w_pos:.3f} vs w_neg={w_neg:.3f})")


def apply_clean_normals(obj, code):
    if obj.data.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(22.0))
    wn = obj.modifiers.new("WN", "WEIGHTED_NORMAL")
    wn.mode = "FACE_AREA"
    wn.weight = 50
    wn.keep_sharp = True
    bpy.ops.object.modifier_apply(modifier=wn.name)
    obj.data.update()
    # Sanity check: no NaN or zero-length vertex normals
    bad = sum(1 for v in obj.data.vertices if v.normal.length < 0.5)
    assert bad == 0, f"{code} has {bad} degenerate normals!"
    print(f"NORMALS_OK {code}: verts={len(obj.data.vertices)}, polys={len(obj.data.polygons)}, bad_normals=0")


def recolor_b2_sail_canvas(obj, mode):
    """Recolor ONLY the cool slate-blue sail canvas pixels on B2's Base Color
    image while preserving dark brown cedar hull, bamboo battens, and cream trim."""
    for slot in obj.material_slots:
        mat = slot.material
        if not mat or not mat.use_nodes:
            continue
        bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if not bsdf:
            continue
        bc = bsdf.inputs["Base Color"]
        if not bc.is_linked:
            continue
        src = bc.links[0].from_node
        if src.type != "TEX_IMAGE" or not src.image:
            continue
        im = src.image.copy()
        im.name = f"{src.image.name}_{mode}"
        src.image = im
        n = len(im.pixels)
        px = [0.0] * n
        im.pixels.foreach_get(px)
        recolored = 0
        for i in range(0, n, 4):
            r, g, b = px[i], px[i + 1], px[i + 2]
            # Cool Crane indigo-slate sail mask: blue exceeds red clearly (cedar wood has r > b!)
            cool = b - r
            if cool > 0.008 and b > 0.045:
                # Smooth mask ramp from cool=0.008..0.045 so seams blend organically
                w = min(1.0, max(0.0, (cool - 0.008) / 0.032))
                # Preserve original fold/seam shading luminance
                lum = 0.25 * r + 0.45 * g + 0.30 * b
                if mode == "russet":
                    # Rich weathered Edo russet-terracotta / burnt-ochre canvas (#030 SW Estuary)
                    tr = min(1.0, lum * 1.65 + 0.035)
                    tg = min(1.0, lum * 0.78 + 0.010)
                    tb = min(1.0, lum * 0.52 + 0.005)
                elif mode == "cream_hemp":
                    # Warm weathered unbleached cream-tan hempen canvas (#031 East Inner Lighter)
                    tr = min(1.0, lum * 1.62 + 0.14)
                    tg = min(1.0, lum * 1.46 + 0.11)
                    tb = min(1.0, lum * 1.14 + 0.06)
                else:
                    continue
                px[i] = r + (tr - r) * w
                px[i + 1] = g + (tg - g) * w
                px[i + 2] = b + (tb - b) * w
                recolored += 1
        im.pixels.foreach_set(px)
        im.update()
        im.pack()
        print(f"SAIL_RECOLOR {obj.name} ({mode}): recolored {recolored}/{n // 4} cool-slate canvas pixels")


def deform_b2_estuary_billow(obj):
    """Give B2-R (#030 SW Estuary) fuller wind-billowed broader sails & slightly deeper hull."""
    zs = [v.co.z for v in obj.data.vertices]
    max_z = max(zs)
    sail_base_z = 1.65
    sail_span = max(0.5, max_z - sail_base_z)
    for v in obj.data.vertices:
        if v.co.z > sail_base_z:
            t = min(1.0, (v.co.z - sail_base_z) / sail_span)
            # Smoothly broaden sail chord (+11%) and add graceful wind belly along +Y
            chord_boost = 1.0 + 0.11 * math.sin(t * math.pi)
            belly_y = 0.52 * math.sin(t * math.pi)
            v.co.x *= chord_boost
            v.co.y += belly_y
        else:
            # Slightly fuller estuary hull beam (+5% below gunwale)
            v.co.y *= 1.05
    obj.data.update()
    print("DEFORM_VARIANT b2r_estuary_sail: applied fuller wind belly (+0.52m) & +11% broader sail chord")


def deform_b2_harbor_lighter_reefed(obj):
    """Give B2-L (#031 East Inner Basin) a stocky lower half-reefed dockside cargo-lighter silhouette."""
    sail_base_z = 1.60
    for v in obj.data.vertices:
        if v.co.z > sail_base_z:
            dz = v.co.z - sail_base_z
            # Smoothly compress upper sail span to ~52% height for a stocky reefed harbor lighter
            v.co.z = sail_base_z + dz * 0.52
            # Broaden slightly along Y for fuller bundled cloth appearance
            v.co.y *= 1.12
    obj.data.update()
    print("DEFORM_VARIANT b2l_harbor_lighter: compressed sail to 52% reefed dockside cargo-lighter height")


def load_and_normalize_boat(
    src_glb,
    code,
    target_dims,
    submerge_z,
    check_rudder=True,
    variant_mode=None,
):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src_glb)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    assert meshes, f"No meshes in {src_glb}"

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
    obj.name = code

    verify_and_fix_bow_plus_x(obj, code, check_rudder=check_rudder)

    # Center X/Y and seat bottom keel at z = 0 temporarily, scale to target_dims
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    sx, sy, sz = max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)
    cx, cy = 0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys))
    obj.data.transform(Matrix.Translation((-cx, -cy, -min(zs))))

    tx, ty, tz = target_dims
    if variant_mode == "cream_hemp":
        # First scale to B2's natural proportions (11.0 x 3.1 x 9.6), then reef sails cleanly!
        obj.data.transform(Matrix.Diagonal((tx / sx, ty / sy, (tz * 1.48) / sz, 1.0)))
        obj.data.update()
        deform_b2_harbor_lighter_reefed(obj)
        recolor_b2_sail_canvas(obj, "cream_hemp")
    elif variant_mode == "russet":
        obj.data.transform(Matrix.Diagonal((tx / sx, ty / sy, tz / sz, 1.0)))
        obj.data.update()
        deform_b2_estuary_billow(obj)
        recolor_b2_sail_canvas(obj, "russet")
    else:
        obj.data.transform(Matrix.Diagonal((tx / sx, ty / sy, tz / sz, 1.0)))
        obj.data.update()

    # Re-center X/Y and place waterline at Z = 0 (keel bottom at -submerge_z)
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    cx, cy = 0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys))
    obj.data.transform(Matrix.Translation((-cx, -cy, -min(zs) - submerge_z)))
    obj.data.update()

    apply_clean_normals(obj, code)

    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    mats = len(obj.data.materials)
    print(
        f"EXPORT_READY {code}: tris={tris}, mats={mats}, "
        f"bbox=({max(xs)-min(xs):.2f}, {max(ys)-min(ys):.2f}, {max(zs)-min(zs):.2f}), "
        f"z_range=[{min(zs):.2f}, {max(zs):.2f}] (waterline=0.00)"
    )
    return obj, (max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)), (min(zs), max(zs))


def setup_studio_scene(dist, center):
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
    bg.inputs[0].default_value = (0.62, 0.68, 0.74, 1.0)
    bg.inputs[1].default_value = 1.05

    def add_light(name, ltype, loc, rot_deg, energy, color=(1, 1, 1), size=8.0):
        ld = bpy.data.lights.new(name, type=ltype)
        ld.energy = energy
        ld.color = color
        if ltype == "AREA":
            ld.size = size
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        lo.rotation_euler = tuple(math.radians(a) for a in rot_deg)
        scene.collection.objects.link(lo)

    add_light("KeySun", "SUN", (dist, -dist, dist * 1.4), (44, 10, 34), 3.0, (1.0, 0.96, 0.90))
    add_light("Fill", "AREA", (-dist, dist, dist * 0.9), (58, 0, -140), 420.0 * (dist / 10.0) ** 2, (0.85, 0.92, 1.0), size=dist * 0.8)
    add_light("Rim", "AREA", (0, dist * 1.2, dist * 0.8), (62, 0, 180), 300.0 * (dist / 10.0) ** 2, (1.0, 0.95, 0.86), size=dist * 0.9)

    cam_d = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam)
    scene.camera = cam
    return scene, cam


def point_cam(cam, loc, target, lens=42):
    cam.location = Vector(loc)
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    cam.data.type = "PERSP"
    cam.data.lens = lens


def render_turnarounds(obj, code, bbox, z_range):
    nx, ny, nz = bbox
    z_mid = 0.5 * (z_range[0] + z_range[1])
    dist = max(nx * 0.95, nz * 1.25)
    scene, cam = setup_studio_scene(dist, Vector((0, 0, z_mid)))

    # Add translucent turquoise studio water plane at Z = 0 so waterline seating is directly visible!
    bpy.ops.mesh.primitive_plane_add(size=max(nx * 5.0, 60.0), location=(0.0, 0.0, 0.0))
    water = bpy.context.active_object
    wmat = bpy.data.materials.new("Water")
    wmat.use_nodes = True
    wbsdf = wmat.node_tree.nodes["Principled BSDF"]
    wbsdf.inputs["Base Color"].default_value = (0.09, 0.27, 0.33, 1.0)
    wbsdf.inputs["Roughness"].default_value = 0.14
    water.data.materials.append(wmat)

    tgt = Vector((0.0, 0.0, max(0.4, z_range[1] * 0.45)))
    point_cam(cam, (dist * 0.72, -dist * 0.95, tgt.z + dist * 0.34), tgt, lens=42)
    scene.render.filepath = os.path.join(OUT_DIR, f"{code}_pbr_starboard3q.png")
    bpy.ops.render.render(write_still=True)

    point_cam(cam, (-dist * 0.72, dist * 0.95, tgt.z + dist * 0.34), tgt, lens=42)
    scene.render.filepath = os.path.join(OUT_DIR, f"{code}_pbr_port3q.png")
    bpy.ops.render.render(write_still=True)

    # Clay bow 3/4 view (hide water plane briefly so lower keel/rudder silhouette is inspectable too!)
    water.hide_render = True
    orig_mats = list(obj.data.materials)
    clay_mat = bpy.data.materials.new("Clay")
    clay_mat.use_nodes = True
    clay_mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.64, 0.62, 0.59, 1.0)
    clay_mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.60
    obj.data.materials.clear()
    obj.data.materials.append(clay_mat)

    point_cam(cam, (dist * 0.95, -dist * 0.55, tgt.z + dist * 0.30), tgt, lens=42)
    scene.render.filepath = os.path.join(OUT_DIR, f"{code}_clay_bow3q.png")
    bpy.ops.render.render(write_still=True)

    obj.data.materials.clear()
    for m in orig_mats:
        obj.data.materials.append(m)


def render_fleet_lineup():
    """Render all 5 normalized G04 boats floating together at Z=0 on turquoise
    water at true 1:1 relative scale beside Akodo Masako (1.845m) on a D1-A pier."""
    bpy.ops.wm.read_factory_settings(use_empty=True)

    def place_glb(path, loc, rot_z_deg=0.0):
        before = set(bpy.context.scene.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        for o in bpy.context.scene.objects:
            if o not in before and o.parent is None:
                o.rotation_mode = "XYZ"
                o.location = Vector(loc)
                o.rotation_euler = (0.0, 0.0, math.radians(rot_z_deg))

    # Sample G03 wharf span + Akodo Masako hero scale anchor at foreground left
    place_glb(os.path.join(ASSETS, "tsuma_014_pier_wharf_span.glb"), (-16.0, -7.5, 0.88 - 3.800), 0.0)
    place_glb(os.path.join(ASSETS, "tsuma_hero_akodo_masako.glb"), (-14.5, -7.5, 0.88), -25.0)

    # All 5 G04 craft floating at Z = 0, arranged cleanly front-to-back & left-to-right
    place_glb(os.path.join(ASSETS, "tsuma_025_boat_river_skiff.glb"),     (-14.5, -2.0, 0.0), 8.0)
    place_glb(os.path.join(ASSETS, "tsuma_031_boat_harbor_lighter.glb"),  ( -5.0, -3.5, 0.0), 12.0)
    place_glb(os.path.join(ASSETS, "tsuma_027_boat_merchant_sail.glb"),   (  5.5, -3.5, 0.0), 10.0)
    place_glb(os.path.join(ASSETS, "tsuma_030_boat_estuary_sail.glb"),    ( 18.0, -1.5, 0.0), 6.0)
    place_glb(os.path.join(ASSETS, "tsuma_028_boat_covered_barge.glb"),   ( -1.0,  7.5, 0.0), 4.0)

    bpy.ops.mesh.primitive_plane_add(size=180.0, location=(0.0, 0.0, 0.0))
    water = bpy.context.active_object
    wmat = bpy.data.materials.new("Water")
    wmat.use_nodes = True
    wbsdf = wmat.node_tree.nodes["Principled BSDF"]
    wbsdf.inputs["Base Color"].default_value = (0.08, 0.27, 0.34, 1.0)
    wbsdf.inputs["Roughness"].default_value = 0.14
    water.data.materials.append(wmat)

    scene, cam = setup_studio_scene(54.0, Vector((2.0, 1.0, 2.8)))
    scene.render.resolution_x = 1440
    scene.render.resolution_y = 778
    point_cam(cam, (16.0, -45.0, 21.0), Vector((2.0, 1.0, 2.8)), lens=35)
    scene.render.filepath = os.path.join(OUT_DIR, "g04_fleet_lineup.png")
    bpy.ops.render.render(write_still=True)


SPECS = [
    ("b1_river_skiff",     "b1_river_skiff_pbr.glb",   "tsuma_025_boat_river_skiff.glb",    ( 8.0, 2.2,  1.9), 0.42, False, None),
    ("b2_merchant_sail",   "b2_merchant_sail_pbr.glb", "tsuma_027_boat_merchant_sail.glb",  (13.5, 3.5, 10.8), 0.85, True,  None),
    ("b2r_estuary_sail",   "b2_merchant_sail_pbr.glb", "tsuma_030_boat_estuary_sail.glb",   (16.0, 4.1, 11.4), 0.95, True,  "russet"),
    ("b2l_harbor_lighter", "b2_merchant_sail_pbr.glb", "tsuma_031_boat_harbor_lighter.glb", (11.0, 3.1,  6.8), 0.75, True,  "cream_hemp"),
    ("b3_covered_barge",   "b3_covered_barge_pbr.glb", "tsuma_028_boat_covered_barge.glb",  (26.0, 6.2,  6.6), 1.05, True,  None),
]


def main():
    for code, src_name, out_glb, dims, submerge, chk_rudder, vmode in SPECS:
        src = os.path.join(COMP, src_name)
        obj, bbox, z_range = load_and_normalize_boat(
            src,
            code,
            dims,
            submerge,
            check_rudder=chk_rudder,
            variant_mode=vmode,
        )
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
        assert sz_mb < 15.0, f"{dst} too large: {sz_mb:.2f} MB!"
        render_turnarounds(obj, code, bbox, z_range)

    render_fleet_lineup()
    print("ALL G04 NORMALIZATION & STUDIO RENDERS COMPLETE")


if __name__ == "__main__":
    main()
