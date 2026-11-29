import bpy
import bmesh
import math
import os
import statistics
import sys
from mathutils import Matrix, Vector

WORK = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city/tools/asset_pipeline/work"
OUT_GLB = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city/assets/models/tsuma_001_bridge_gate_of_tsuma.glb"
IN_GLB = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.path.join(WORK, "tsuma_001_v2_pbr_decoded.glb")
OUT_DIR = sys.argv[sys.argv.index("--") + 2] if "--" in sys.argv and len(sys.argv) > sys.argv.index("--") + 2 else "/tmp/tsuma_001_v2_renders"
SKIP_EXPORT = ("--skip-export" in sys.argv)

os.makedirs(OUT_DIR, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=IN_GLB)

meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
assert meshes, "No meshes imported!"

for obj in meshes:
    wm = obj.matrix_world.copy()
    obj.parent = None
    obj.data.transform(wm)
    obj.matrix_world = Matrix.Identity(4)

for obj in list(bpy.context.scene.objects):
    if obj.type != "MESH":
        bpy.data.objects.remove(obj, do_unlink=True)

bpy.ops.object.select_all(action="DESELECT")
for obj in meshes:
    obj.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
if len(meshes) > 1:
    bpy.ops.object.join()
bridge = bpy.context.view_layer.objects.active
bridge.name = "tsuma_001_bridge_gate_of_tsuma"

def get_bounds(obj):
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    return (min(xs), max(xs)), (min(ys), max(ys)), (min(zs), max(zs))

(x0, x1), (y0, y1), (z0, z1) = get_bounds(bridge)
sx, sy, sz = x1 - x0, y1 - y0, z1 - z0
print(f"RAW bounds: X={sx:.3f} Y={sy:.3f} Z={sz:.3f}")

if sy > sx:
    bridge.data.transform(Matrix.Rotation(math.pi * 0.5, 4, "Z"))
    (x0, x1), (y0, y1), (z0, z1) = get_bounds(bridge)
    sx, sy, sz = x1 - x0, y1 - y0, z1 - z0
    print(f"ROTATED bounds: X={sx:.3f} Y={sy:.3f} Z={sz:.3f}")

target_x, target_y, target_z = 32.60, 7.80, 9.00
cx, cy = 0.5 * (x0 + x1), 0.5 * (y0 + y1)
bridge.data.transform(Matrix.Translation((-cx, -cy, -z0)))
scale_mat = Matrix.Diagonal((target_x / sx, target_y / sy, target_z / sz, 1.0))
bridge.data.transform(scale_mat)

# Flatten bottom 4% abutment fringe cleanly onto z=0 without touching UVs
z_thresh = target_z * 0.04
flat_count = 0
for v in bridge.data.vertices:
    if v.co.z < z_thresh:
        v.co.z = 0.0
        flat_count += 1
bridge.data.update()

# Seal tiny remesh seam holes at abutment/deck transition (x ≈ ±11.75 m) with flush
# flagstone backing strips seated 2.5 cm below the deck surface (zero coplanar overlap)
# and UV-mapped to a clean adjacent limestone flagstone polygon from the bridge's own 4K map.
mesh = bridge.data
uv_layer = mesh.uv_layers.active.data
donor_uvs = None
best_area = 0.0
for p in mesh.polygons:
    if p.normal.z > 0.98 and abs(p.center.x) < 3.0 and abs(p.center.y) < 1.0 and p.center.z > 5.8:
        if p.area > best_area:
            best_area = p.area
            donor_uvs = [uv_layer[li].uv.copy() for li in p.loop_indices]
assert donor_uvs is not None, "Could not find clean donor flagstone UVs!"
du_min = min(u.x for u in donor_uvs)
du_max = max(u.x for u in donor_uvs)
dv_min = min(u.y for u in donor_uvs)
dv_max = max(u.y for u in donor_uvs)
# Inset 15% toward centroid of donor triangle to guarantee pure limestone interior pixels
du_c = sum(u.x for u in donor_uvs) / len(donor_uvs)
dv_c = sum(u.y for u in donor_uvs) / len(donor_uvs)
patch_uvs = [
    (du_c + (du_min - du_c) * 0.45, dv_c + (dv_min - dv_c) * 0.45),
    (du_c + (du_max - du_c) * 0.45, dv_c + (dv_min - dv_c) * 0.45),
    (du_c + (du_max - du_c) * 0.45, dv_c + (dv_max - dv_c) * 0.45),
    (du_c + (du_min - du_c) * 0.45, dv_c + (dv_max - dv_c) * 0.45),
]
print(f"Donor flagstone UV center=({du_c:.4f}, {dv_c:.4f}), area={best_area:.4f}")

# Measure exact deck surface height around x = ±11.75 m via top-down raycast
bm = bmesh.new()
bm.from_mesh(mesh)
uv_bm = bm.loops.layers.uv.active
for sign in (-1.0, 1.0):
    zs = []
    for dx in (-0.35, -0.20, 0.20, 0.35):
        for y in (-1.6, -0.8, 0.0, 0.8, 1.6):
            hit, loc, norm, _ = bridge.ray_cast(Vector((sign * 11.75 + dx, y, 20.0)), Vector((0, 0, -1)))
            if hit and loc.z > 4.2 and norm.z > 0.8:
                zs.append(loc.z)
    z_top = statistics.median(zs) - 0.025
    x_a = sign * 11.75 - 0.42
    x_b = sign * 11.75 + 0.42
    y_a, y_b = -2.40, 2.40
    # Add two triangles forming a clean top-facing flagstone backing plate
    v0 = bm.verts.new((x_a, y_a, z_top))
    v1 = bm.verts.new((x_b, y_a, z_top))
    v2 = bm.verts.new((x_b, y_b, z_top))
    v3 = bm.verts.new((x_a, y_b, z_top))
    f1 = bm.faces.new((v0, v1, v2))
    f2 = bm.faces.new((v0, v2, v3))
    for loop, uv in zip(f1.loops, (patch_uvs[0], patch_uvs[1], patch_uvs[2])):
        loop[uv_bm].uv = uv
    for loop, uv in zip(f2.loops, (patch_uvs[0], patch_uvs[2], patch_uvs[3])):
        loop[uv_bm].uv = uv
    print(f"Sealed deck seam at x={sign*11.75:.2f} with backing plate at z={z_top:.3f}")

bm.to_mesh(mesh)
bm.free()
mesh.update()

# Verify ZERO deck holes remain via top-down raycast
holes = 0
for ix in range(124):
    x = -15.5 + ix * 0.25
    for iy in range(18):
        y = -2.1 + iy * 0.25
        hit, loc, norm, _ = bridge.ray_cast(Vector((x, y, 20.0)), Vector((0, 0, -1)))
        if (not hit) or loc.z < 3.6:
            holes += 1
print(f"POST-SEAL DECK HOLES: {holes}")
assert holes == 0, f"Expected 0 deck holes, found {holes}"

# Remap the dark blemish polygons around (x ≈ 9.9..10.6, y ≈ 0.1..0.6) onto clean
# adjacent flagstone UVs so no stray dark trapezoid appears on the top-down deck.
uv_layer2 = mesh.uv_layers.active.data
healed_polys = 0
for p in mesh.polygons:
    c = p.center
    if 9.8 < c.x < 10.65 and 0.10 < c.y < 0.65 and c.z > 4.75 and p.normal.z > 0.3:
        # Check if its UV centroid is near the dark island (u≈0.20..0.22, v≈0.47..0.48 -> 1-v≈0.52)
        uvs = [uv_layer2[li].uv for li in p.loop_indices]
        avg_u = sum(u.x for u in uvs) / len(uvs)
        avg_v = sum(u.y for u in uvs) / len(uvs)
        if 0.19 < avg_u < 0.23 and 0.45 < avg_v < 0.50:
            for k, li in enumerate(p.loop_indices):
                uv_layer2[li].uv = patch_uvs[k % 4]
            healed_polys += 1
print(f"Healed dark deck blemish polys via clean flagstone UV remap: {healed_polys}")

# Clear imported custom split normals and recompute smooth-by-angle normals so
# curved parapet walls and deck surfaces have zero diagonal triangle creases.
bpy.ops.object.select_all(action="DESELECT")
bridge.select_set(True)
bpy.context.view_layer.objects.active = bridge
if mesh.has_custom_normals:
    bpy.ops.mesh.customdata_custom_splitnormals_clear()
bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38.0))

# Measure exact walking-surface median endDeckZ and crownZ
end_zs = [
    p.center.z for p in mesh.polygons
    if p.normal.z > 0.7 and 13.5 < abs(p.center.x) < 15.6 and abs(p.center.y) < 1.5 and p.center.z > 3.2
]
end_deck_z = statistics.median(end_zs) if end_zs else 4.01
mid_zs = [
    p.center.z for p in mesh.polygons
    if p.normal.z > 0.7 and abs(p.center.x) < 2.0 and abs(p.center.y) < 1.5 and p.center.z > 4.5
]
crown_z = statistics.median(mid_zs) if mid_zs else 6.10
tri_count = sum(len(p.vertices) - 2 for p in mesh.polygons)
print(f"NORMALIZED: X={target_x:.2f} Y={target_y:.2f} Z={target_z:.2f}, flattened={flat_count}, tris={tri_count}, verts={len(mesh.vertices)}, endDeckZ={end_deck_z:.2f}, crownZ={crown_z:.2f}")

if not SKIP_EXPORT:
    bpy.ops.object.select_all(action="DESELECT")
    bridge.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )
    print(f"EXPORTED: {OUT_GLB} ({os.path.getsize(OUT_GLB)} bytes)")

# --- Studio Render Setup ---
scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x = 1280
scene.render.resolution_y = 720
scene.render.film_transparent = False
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
    obj = bpy.data.objects.new(name, ld)
    obj.location = loc
    obj.rotation_euler = tuple(math.radians(a) for a in rot_deg)
    scene.collection.objects.link(obj)
    return obj

key_sun = add_light("KeySun", "SUN", (20, -25, 35), (42, 12, 32), 2.8, (1.0, 0.97, 0.92))
add_light("FillArea", "AREA", (-22, 20, 18), (58, 0, -140), 900.0, (0.85, 0.91, 1.0), size=14.0)
add_light("RimArea", "AREA", (0, 26, 16), (62, 0, 180), 650.0, (1.0, 0.95, 0.88), size=16.0)
top_area = add_light("TopEvenArea", "AREA", (0, 0, 32), (0, 0, 0), 0.0, (1.0, 0.99, 0.97), size=36.0)
top_area.data.use_shadow = False

bpy.ops.mesh.primitive_cylinder_add(radius=0.22, depth=1.85, location=(-14.6, 0.0, end_deck_z + 0.925))
pillar = bpy.context.active_object
pillar.name = "ScalePillar_185cm"
pmat = bpy.data.materials.new("CrimsonScale")
pmat.use_nodes = True
pmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.72, 0.14, 0.14, 1.0)
pmat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.45
pillar.data.materials.append(pmat)

cam_data = bpy.data.cameras.new("Cam")
cam = bpy.data.objects.new("Cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam

def point_at(obj, loc, target, lens=42, ortho_scale=None):
    obj.location = Vector(loc)
    direction = Vector(target) - Vector(loc)
    rot_quat = direction.to_track_quat("-Z", "Y")
    obj.rotation_euler = rot_quat.to_euler()
    if ortho_scale is not None:
        obj.data.type = "ORTHO"
        obj.data.ortho_scale = ortho_scale
    else:
        obj.data.type = "PERSP"
        obj.data.lens = lens

orig_mats = list(bridge.data.materials)
clay_mat = bpy.data.materials.new("StudioClay")
clay_mat.use_nodes = True
bsdf = clay_mat.node_tree.nodes["Principled BSDF"]
bsdf.inputs["Base Color"].default_value = (0.64, 0.62, 0.59, 1.0)
bsdf.inputs["Roughness"].default_value = 0.62
bsdf.inputs["Metallic"].default_value = 0.0

views = [
    ("01_front_3q", (26.0, -24.0, 14.5), (0.0, 0.0, 4.2), 45, None, True),
    ("02_back_3q", (-26.0, 24.0, 14.5), (0.0, 0.0, 4.2), 45, None, True),
    ("03_side_elev", (0.0, -34.0, 5.2), (0.0, 0.0, 4.4), 52, None, True),
    ("04_top_down", (0.0, 0.0, 38.0), (0.0, 0.0, 4.5), 50, 34.5, False),
    ("05_parapet_closeup", (-5.5, -16.5, 6.2), (-5.5, -3.2, 5.8), 55, None, False),
    ("06_deck_detail", (9.5, -6.5, 11.2), (6.0, 0.0, 4.8), 55, None, False),
]

for mode in ("pbr", "clay"):
    bridge.data.materials.clear()
    if mode == "pbr":
        for m in orig_mats:
            bridge.data.materials.append(m)
    else:
        bridge.data.materials.append(clay_mat)

    for vname, loc, tgt, lens, ortho, show_pillar in views:
        pillar.hide_render = not show_pillar
        if vname == "04_top_down":
            key_sun.data.use_shadow = False
            key_sun.data.energy = 1.6
            top_area.data.energy = 2400.0
            scene.render.resolution_x = 1600
            scene.render.resolution_y = 640
            cam.location = Vector((0.0, 0.0, 38.0))
            cam.rotation_euler = (0.0, 0.0, 0.0)
            cam.data.type = "ORTHO"
            cam.data.ortho_scale = 34.5
        else:
            key_sun.data.use_shadow = True
            key_sun.data.energy = 2.8
            top_area.data.energy = 0.0
            scene.render.resolution_x = 1280
            scene.render.resolution_y = 720
            point_at(cam, loc, tgt, lens=lens, ortho_scale=ortho)
        scene.render.filepath = os.path.join(OUT_DIR, f"{mode}_{vname}.png")
        bpy.ops.render.render(write_still=True)

print("ALL RENDERS COMPLETE:", OUT_DIR)
