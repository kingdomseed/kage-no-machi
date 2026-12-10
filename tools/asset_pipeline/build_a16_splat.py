"""Build Gaussian Splat assets (.ply and .splat) for A-16 (#069) Temple to Amaterasu.

Pipeline:
1. Render 64 golden-hour multi-view RGBA frames (800x800, Cycles + OpenImageDenoise)
   from the assembled temple GLB in Blender, alongside ~40,000 surface-sampled
   initial RGB points (`init.ply`) and a Nerfstudio `transforms.json` dataset.
2. Train a 3D Gaussian Splat model headless with Brush CLI (`brush_app`).
3. Post-process the raw Brush export into canonical `flutter_scene`-compatible
   `.ply` (numeric `f_rest_0..23` order, SH-2, <= 22 MB) and 32-byte `.splat`
   aligned 1:1 with the temple GLB's runtime coordinates in `EdoWorldDriver`.

Usage (from shell):
    uv run --with numpy python3 tools/asset_pipeline/build_a16_splat.py \\
        --input-glb assets/models/tsuma_069_amaterasu_sun_rotunda.glb \\
        --out-dir /tmp/tsuma_a16_splat

Usage (inside Blender):
    blender --background --python tools/asset_pipeline/build_a16_splat.py -- \\
        --input-glb assets/models/tsuma_069_amaterasu_sun_rotunda.glb \\
        --out-dir /tmp/tsuma_a16_splat --stage render
"""

from __future__ import annotations

import argparse
import json
import math
import os
import shutil
import subprocess
import sys

K_SH_C0 = 0.28209479177387814
DEFAULT_REPO_ROOT = "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-city"
DEFAULT_INPUT_GLB = os.path.join(DEFAULT_REPO_ROOT, "assets/models/tsuma_069_amaterasu_sun_rotunda.glb")
DEFAULT_OUT_DIR = "/tmp/tsuma_a16_splat"
DEFAULT_BRUSH_BIN = "/tmp/brush_cli/brush-app-aarch64-apple-darwin/brush_app"


def _inside_blender() -> bool:
    try:
        import bpy  # noqa: F401
        return True
    except ImportError:
        return False


def _parse_args(argv: list[str]) -> argparse.Namespace:
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    parser = argparse.ArgumentParser(description="Build A-16 Amaterasu Gaussian Splat (.ply + .splat).")
    parser.add_argument("--input-glb", default=DEFAULT_INPUT_GLB, help="Path to assembled temple GLB.")
    parser.add_argument("--out-dir", default=DEFAULT_OUT_DIR, help="Output directory for dataset, raw, and final splats.")
    parser.add_argument("--brush-bin", default=DEFAULT_BRUSH_BIN, help="Path to Brush CLI executable.")
    parser.add_argument("--blender-bin", default=shutil.which("blender") or "/opt/homebrew/bin/blender", help="Path to Blender 5.3+ executable.")
    parser.add_argument("--stage", choices=("all", "render", "train", "convert"), default="all", help="Pipeline stage to execute.")
    parser.add_argument("--samples", type=int, default=32, help="Cycles samples per view.")
    parser.add_argument("--res", type=int, default=800, help="Square render resolution in pixels.")
    parser.add_argument("--init-points", type=int, default=40000, help="Initial surface points sampled for init.ply.")
    parser.add_argument("--total-steps", type=int, default=12000, help="Brush training iterations.")
    parser.add_argument("--sh-degree", type=int, default=2, choices=(0, 1, 2), help="Spherical harmonic degree.")
    parser.add_argument("--max-splats", type=int, default=150000, help="Brush max splats cap.")
    parser.add_argument("--max-ply-mb", type=float, default=22.0, help="Maximum output .ply file size in MB.")
    parser.add_argument("--alpha-cull", type=float, default=1.0 / 255.0, help="Minimum sigmoid opacity to keep.")
    parser.add_argument(
        "--coord-space",
        choices=("native", "gltf"),
        default="native",
        help=(
            "Output coordinate convention. 'native' applies flutter_scene runtimeBoundary Z-flip "
            "(matching EdoWorldDriver when SplatComponent is attached directly to archNode); "
            "'gltf' keeps raw glTF Y-up (+Z twin portals)."
        ),
    )
    return parser.parse_args(argv)


# ---------------------------------------------------------------------------
# Stage 1: Blender Cycles Multi-View Rendering & Surface Point Sampling
# ---------------------------------------------------------------------------
def _configure_cycles_device(scene) -> str:
    import bpy

    scene.render.engine = "CYCLES"
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "METAL"
        prefs.get_devices()
        metal_used = False
        for dev in prefs.devices:
            if dev.type == "METAL":
                dev.use = True
                metal_used = True
            else:
                dev.use = False
        if metal_used:
            scene.cycles.device = "GPU"
            return "METAL_GPU"
    except (AttributeError, KeyError, RuntimeError, TypeError) as exc:
        print(f"Cycles METAL init skipped ({exc}); falling back to CPU.")
    scene.cycles.device = "CPU"
    return "CPU"


def _setup_lighting(scene) -> None:
    import bpy
    from mathutils import Euler

    # Cool Crane sky fill for shadow luminosity while keeping film background transparent.
    world = bpy.data.worlds.new("TsumaCraneSky")
    scene.world = world
    world.use_nodes = True
    wnodes = world.node_tree.nodes
    wlinks = world.node_tree.links
    wnodes.clear()
    wout = wnodes.new("ShaderNodeOutputWorld")
    wbg = wnodes.new("ShaderNodeBackground")
    wbg.inputs["Color"].default_value = (0.36, 0.54, 0.84, 1.0)
    wbg.inputs["Strength"].default_value = 0.85
    wlinks.new(wbg.outputs["Background"], wout.inputs["Surface"])

    # Warm golden-hour key directional sun (SW-SE grazing angle so twin portals & roof tiers gleam).
    sun_data = bpy.data.lights.new("TsumaGoldenSun", type="SUN")
    sun_data.color = (1.0, 0.78, 0.50)
    sun_data.energy = 4.2
    sun_data.angle = math.radians(3.0)
    sun_obj = bpy.data.objects.new("TsumaGoldenSun", sun_data)
    scene.collection.objects.link(sun_obj)
    # Sun shines along local -Z; tilt ~62 deg from zenith -> 28 deg elevation from SW-SE.
    sun_obj.rotation_euler = Euler((math.radians(62.0), 0.0, math.radians(-38.0)), "XYZ")

    # Gentle warm rim/fill sun from opposite side so rear cloister & NE window bays read cleanly.
    fill_data = bpy.data.lights.new("TsumaWarmBounce", type="SUN")
    fill_data.color = (0.95, 0.72, 0.48)
    fill_data.energy = 0.75
    fill_data.angle = math.radians(18.0)
    if hasattr(fill_data, "use_shadow"):
        fill_data.use_shadow = False
    fill_obj = bpy.data.objects.new("TsumaWarmBounce", fill_data)
    scene.collection.objects.link(fill_obj)
    fill_obj.rotation_euler = Euler((math.radians(52.0), 0.0, math.radians(142.0)), "XYZ")


def _generate_camera_specs() -> list[tuple[str, tuple[float, float, float], tuple[float, float, float], float]]:
    """Return 64 camera specs (label, eye_blender, target_blender, lens_mm).

    Blender scene is Z-up with SW twin portals facing -Y.
    """
    specs: list[tuple[str, tuple[float, float, float], tuple[float, float, float], float]] = []

    def add_orbital_ring(tag: str, count: int, elev_deg: float, radius: float, target_z: float, az_offset_deg: float, lens_mm: float) -> None:
        el = math.radians(elev_deg)
        for i in range(count):
            az = math.radians(az_offset_deg + (360.0 * i) / count)
            ex = radius * math.cos(el) * math.cos(az)
            ey = radius * math.cos(el) * math.sin(az)
            ez = target_z + radius * math.sin(el)
            specs.append((f"{tag}_{i:02d}", (ex, ey, ez), (0.0, 0.0, target_z), lens_mm))

    # Ring 1: 20 views @ 24 deg elevation (full 360 plinth, twin portals, window bays, eaves)
    add_orbital_ring("ring24", 20, elev_deg=24.0, radius=48.0, target_z=12.0, az_offset_deg=-90.0, lens_mm=38.0)
    # Ring 2: 18 views @ 46 deg elevation (Shadow Tactics diorama hero elevation)
    add_orbital_ring("ring46", 18, elev_deg=46.0, radius=44.0, target_z=12.5, az_offset_deg=-80.0, lens_mm=38.0)
    # Ring 3: 12 views @ 70 deg elevation (upper roof tiers, chukai, honden tower, orb finial)
    add_orbital_ring("ring70", 12, elev_deg=70.0, radius=42.0, target_z=13.5, az_offset_deg=-75.0, lens_mm=38.0)

    # Ring 4a: 6 close-up views of SW Twin Portals & front stair (-Y in Blender)
    portal_offsets = (-28.0, -16.0, -5.0, 5.0, 16.0, 28.0)
    for idx, off_deg in enumerate(portal_offsets):
        az = math.radians(-90.0 + off_deg)
        el = math.radians(15.0 if idx % 2 == 0 else 22.0)
        rad = 27.5
        ex = rad * math.cos(el) * math.cos(az)
        ey = rad * math.cos(el) * math.sin(az)
        ez = 5.5 + rad * math.sin(el)
        tx = 3.5 * math.sin(math.radians(off_deg))
        specs.append((f"portal_{idx:02d}", (ex, ey, ez), (tx, -10.5, 5.5), 42.0))

    # Ring 4b: 8 close-up views of the 14 sculpted 3D Window Bays around the perimeter (-67.5..+247.5 deg)
    for idx in range(8):
        az = math.radians(-52.0 + idx * (284.0 / 7.0))
        el = math.radians(18.0 if idx % 2 == 0 else 25.0)
        rad = 29.5
        ex = rad * math.cos(el) * math.cos(az)
        ey = rad * math.cos(el) * math.sin(az)
        ez = 6.2 + rad * math.sin(el)
        tx = 8.0 * math.cos(az)
        ty = 8.0 * math.sin(az)
        specs.append((f"window_{idx:02d}", (ex, ey, ez), (tx, ty, 6.2), 42.0))

    assert len(specs) == 64, f"Expected 64 camera specs, got {len(specs)}"
    return specs


def _look_at_blender(cam_obj, eye: tuple[float, float, float], target: tuple[float, float, float]) -> None:
    from mathutils import Vector

    eye_v = Vector(eye)
    target_v = Vector(target)
    direction = target_v - eye_v
    rot_quat = direction.to_track_quat("-Z", "Y")
    cam_obj.location = eye_v
    cam_obj.rotation_mode = "QUATERNION"
    cam_obj.rotation_quaternion = rot_quat


def _sample_initial_points_ply(mesh_objs: list, out_ply_path: str, target_count: int) -> dict:
    import bmesh
    import bpy
    import numpy as np

    # Cache base-color images as uint8 (H, W, 3) numpy arrays keyed by image name.
    image_cache: dict[str, np.ndarray] = {}
    mat_textures: dict[str, tuple[str | None, tuple[int, int, int]]] = {}

    for mat in bpy.data.materials:
        fallback_rgb = (180, 175, 165)
        tex_name = None
        if mat.use_nodes and mat.node_tree:
            bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if bsdf:
                bc_inp = bsdf.inputs.get("Base Color")
                if bc_inp:
                    val = bc_inp.default_value
                    fallback_rgb = (
                        int(max(0.0, min(1.0, val[0])) * 255.0),
                        int(max(0.0, min(1.0, val[1])) * 255.0),
                        int(max(0.0, min(1.0, val[2])) * 255.0),
                    )
                    if bc_inp.is_linked:
                        src_node = bc_inp.links[0].from_node
                        if src_node.type == "TEX_IMAGE" and src_node.image:
                            img = src_node.image
                            tex_name = img.name
                            if tex_name not in image_cache:
                                w, h = img.size[0], img.size[1]
                                if w > 0 and h > 0:
                                    px = np.asarray(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[:, :, :3]
                                    image_cache[tex_name] = np.clip(px * 255.0 + 0.5, 0.0, 255.0).astype(np.uint8)
                                else:
                                    tex_name = None
        mat_textures[mat.name] = (tex_name, fallback_rgb)

    depsgraph = bpy.context.evaluated_depsgraph_get()
    tri_p0 = []
    tri_p1 = []
    tri_p2 = []
    tri_uv0 = []
    tri_uv1 = []
    tri_uv2 = []
    tri_mat = []

    bmin_b = np.array([math.inf, math.inf, math.inf], dtype=np.float64)
    bmax_b = np.array([-math.inf, -math.inf, -math.inf], dtype=np.float64)

    for obj in mesh_objs:
        eval_obj = obj.evaluated_get(depsgraph)
        me = eval_obj.to_mesh()
        wm = eval_obj.matrix_world.copy()

        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.transform(bm, matrix=wm, verts=bm.verts)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        bm.verts.ensure_lookup_table()
        bm.faces.ensure_lookup_table()

        uv_layer = bm.loops.layers.uv.active
        mats = obj.data.materials
        for face in bm.faces:
            if len(face.verts) != 3:
                continue
            v0, v1, v2 = face.verts[0].co, face.verts[1].co, face.verts[2].co
            pts = np.array([[v0.x, v0.y, v0.z], [v1.x, v1.y, v1.z], [v2.x, v2.y, v2.z]], dtype=np.float64)
            bmin_b = np.minimum(bmin_b, pts.min(axis=0))
            bmax_b = np.maximum(bmax_b, pts.max(axis=0))
            tri_p0.append(pts[0])
            tri_p1.append(pts[1])
            tri_p2.append(pts[2])
            if uv_layer:
                l0, l1, l2 = face.loops[0][uv_layer].uv, face.loops[1][uv_layer].uv, face.loops[2][uv_layer].uv
                tri_uv0.append([l0.x, l0.y])
                tri_uv1.append([l1.x, l1.y])
                tri_uv2.append([l2.x, l2.y])
            else:
                tri_uv0.append([0.5, 0.5])
                tri_uv1.append([0.5, 0.5])
                tri_uv2.append([0.5, 0.5])
            mname = mats[face.material_index].name if (0 <= face.material_index < len(mats) and mats[face.material_index]) else ""
            tri_mat.append(mname)

        bm.free()
        eval_obj.to_mesh_clear()

    p0 = np.asarray(tri_p0, dtype=np.float64)
    p1 = np.asarray(tri_p1, dtype=np.float64)
    p2 = np.asarray(tri_p2, dtype=np.float64)
    uv0 = np.asarray(tri_uv0, dtype=np.float64)
    uv1 = np.asarray(tri_uv1, dtype=np.float64)
    uv2 = np.asarray(tri_uv2, dtype=np.float64)

    areas = 0.5 * np.linalg.norm(np.cross(p1 - p0, p2 - p0), axis=1)
    total_area = float(areas.sum())
    assert total_area > 0.0, "Imported GLB has zero surface area"

    cdf = np.cumsum(areas / total_area)
    cdf[-1] = 1.0
    rng = np.random.default_rng(42)
    tri_ids = np.searchsorted(cdf, rng.random(target_count), side="right")
    tri_ids = np.clip(tri_ids, 0, len(areas) - 1)

    r1 = np.sqrt(rng.random(target_count))
    r2 = rng.random(target_count)
    w0 = 1.0 - r1
    w1 = r1 * (1.0 - r2)
    w2 = r1 * r2

    pts_b = w0[:, None] * p0[tri_ids] + w1[:, None] * p1[tri_ids] + w2[:, None] * p2[tri_ids]
    uvs = w0[:, None] * uv0[tri_ids] + w1[:, None] * uv1[tri_ids] + w2[:, None] * uv2[tri_ids]

    # Convert Blender Z-up -> glTF Y-up (Brush Nerfstudio training space): (x_b, z_b, -y_b).
    pts_gltf = np.stack([pts_b[:, 0], pts_b[:, 2], -pts_b[:, 1]], axis=1).astype(np.float32)

    colors = np.empty((target_count, 3), dtype=np.uint8)
    mat_arr = np.asarray(tri_mat, dtype=object)[tri_ids]
    for mname in np.unique(mat_arr):
        mask = mat_arr == mname
        tex_name, fallback_rgb = mat_textures.get(mname, (None, (180, 175, 165)))
        if tex_name and tex_name in image_cache:
            img_arr = image_cache[tex_name]
            h, w, _ = img_arr.shape
            u = np.mod(uvs[mask, 0], 1.0)
            v = np.mod(uvs[mask, 1], 1.0)
            ix = np.clip((u * (w - 1)).astype(np.int32), 0, w - 1)
            iy = np.clip((v * (h - 1)).astype(np.int32), 0, h - 1)
            colors[mask] = img_arr[iy, ix]
        else:
            colors[mask] = fallback_rgb

    header = (
        "ply\n"
        "format binary_little_endian 1.0\n"
        f"element vertex {target_count}\n"
        "property float x\n"
        "property float y\n"
        "property float z\n"
        "property uchar red\n"
        "property uchar green\n"
        "property uchar blue\n"
        "end_header\n"
    ).encode("ascii")

    rec_dtype = np.dtype([("x", "<f4"), ("y", "<f4"), ("z", "<f4"), ("red", "u1"), ("green", "u1"), ("blue", "u1")])
    recs = np.empty(target_count, dtype=rec_dtype)
    recs["x"] = pts_gltf[:, 0]
    recs["y"] = pts_gltf[:, 1]
    recs["z"] = pts_gltf[:, 2]
    recs["red"] = colors[:, 0]
    recs["green"] = colors[:, 1]
    recs["blue"] = colors[:, 2]

    with open(out_ply_path, "wb") as f:
        f.write(header)
        f.write(recs.tobytes())

    bmin_gltf = [round(float(bmin_b[0]), 4), round(float(bmin_b[2]), 4), round(float(-bmax_b[1]), 4)]
    bmax_gltf = [round(float(bmax_b[0]), 4), round(float(bmax_b[2]), 4), round(float(-bmin_b[1]), 4)]
    return {
        "init_points": target_count,
        "surface_area_m2": round(total_area, 2),
        "glb_bbox_min_blender": np.round(bmin_b, 4).tolist(),
        "glb_bbox_max_blender": np.round(bmax_b, 4).tolist(),
        "glb_bbox_min_gltf_yup": bmin_gltf,
        "glb_bbox_max_gltf_yup": bmax_gltf,
    }


def run_blender_render_stage(args: argparse.Namespace) -> dict:
    import bpy
    import numpy as np

    input_glb = os.path.abspath(args.input_glb)
    assert os.path.exists(input_glb), f"Missing input GLB: {input_glb}"

    dataset_dir = os.path.join(args.out_dir, "dataset")
    images_dir = os.path.join(dataset_dir, "images")
    os.makedirs(images_dir, exist_ok=True)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=input_glb)
    mesh_objs = [o for o in bpy.data.objects if o.type == "MESH"]
    assert mesh_objs, f"No meshes imported from {input_glb}"

    scene = bpy.context.scene
    dev_mode = _configure_cycles_device(scene)
    scene.cycles.samples = args.samples
    scene.cycles.use_denoising = True
    try:
        scene.cycles.denoiser = "OPENIMAGEDENOISE"
    except (AttributeError, TypeError, ValueError) as exc:
        print(f"Cycles denoiser selection skipped ({exc}); using default.")
    scene.cycles.max_bounces = 6
    scene.cycles.diffuse_bounces = 3
    scene.cycles.glossy_bounces = 3
    scene.cycles.transmission_bounces = 4
    scene.cycles.transparent_max_bounces = 6

    scene.render.film_transparent = True
    scene.render.resolution_x = args.res
    scene.render.resolution_y = args.res
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "8"
    scene.render.image_settings.compression = 15

    scene.display_settings.display_device = "sRGB"
    try:
        scene.view_settings.view_transform = "AgX"
        scene.view_settings.look = "AgX - Medium High Contrast"
    except (AttributeError, TypeError, ValueError):
        scene.view_settings.view_transform = "Filmic"
        scene.view_settings.look = "Medium High Contrast"
    scene.view_settings.exposure = 0.0

    _setup_lighting(scene)

    init_ply_path = os.path.join(dataset_dir, "init.ply")
    geom_info = _sample_initial_points_ply(mesh_objs, init_ply_path, args.init_points)
    print(f"GLB_GEOM_AUDIT device={dev_mode} {json.dumps(geom_info)}")

    cam_data = bpy.data.cameras.new("SplatCam")
    cam_data.sensor_fit = "HORIZONTAL"
    cam_data.sensor_width = 36.0
    cam_data.clip_start = 0.2
    cam_data.clip_end = 300.0
    cam_obj = bpy.data.objects.new("SplatCam", cam_data)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    # Pure proper rotation (+90 deg around X inverted -> -90 deg around X) from Blender Z-up -> glTF Y-up:
    # x_g = x_b, y_g = z_b, z_g = -y_b.
    t_b2g = np.array(
        [
            [1.0, 0.0, 0.0, 0.0],
            [0.0, 0.0, 1.0, 0.0],
            [0.0, -1.0, 0.0, 0.0],
            [0.0, 0.0, 0.0, 1.0],
        ],
        dtype=np.float64,
    )

    specs = _generate_camera_specs()
    frames = []
    for idx, (label, eye, target, lens_mm) in enumerate(specs):
        cam_data.lens = lens_mm
        _look_at_blender(cam_obj, eye, target)
        bpy.context.view_layer.update()

        rel_path = os.path.join("images", f"view_{idx:03d}_{label}.png")
        scene.render.filepath = os.path.join(dataset_dir, rel_path)
        bpy.ops.render.render(write_still=True)

        c2w_blender = np.array(cam_obj.matrix_world, dtype=np.float64)
        c2w_gltf = t_b2g @ c2w_blender
        frames.append(
            {
                "file_path": rel_path.replace("\\", "/"),
                "camera_angle_x": float(cam_data.angle_x),
                "transform_matrix": c2w_gltf.tolist(),
            }
        )
        if (idx + 1) % 8 == 0 or idx == len(specs) - 1:
            print(f"RENDERED {idx + 1}/{len(specs)}: {rel_path}")

    transforms = {
        "w": args.res,
        "h": args.res,
        "camera_angle_x": frames[0]["camera_angle_x"],
        "ply_file_path": "init.ply",
        "frames": frames,
    }
    transforms_path = os.path.join(dataset_dir, "transforms.json")
    with open(transforms_path, "w") as f:
        json.dump(transforms, f, indent=2)

    meta_path = os.path.join(args.out_dir, "render_meta.json")
    with open(meta_path, "w") as f:
        json.dump({"device": dev_mode, "views": len(frames), **geom_info}, f, indent=2)
    return geom_info


# ---------------------------------------------------------------------------
# Stage 2: Brush Headless Training
# ---------------------------------------------------------------------------
def run_brush_train_stage(args: argparse.Namespace) -> str:
    dataset_dir = os.path.join(args.out_dir, "dataset")
    brush_out = os.path.join(args.out_dir, "brush_out")
    os.makedirs(brush_out, exist_ok=True)
    assert os.path.exists(os.path.join(dataset_dir, "transforms.json")), f"Missing dataset in {dataset_dir}"
    assert os.path.exists(args.brush_bin), f"Missing Brush CLI executable: {args.brush_bin}"

    cmd = [
        args.brush_bin,
        dataset_dir,
        "--total-steps", str(args.total_steps),
        "--sh-degree", str(args.sh_degree),
        "--max-splats", str(args.max_splats),
        "--refine-every", "200",
        "--growth-stop-iter", str(max(1000, int(args.total_steps * 0.75))),
        "--eval-split-every", "16",
        "--eval-every", "2000",
        "--eval-save-to-disk",
        "--export-every", str(args.total_steps),
        "--export-path", brush_out,
        "--export-name", "raw_{iter}.ply",
        "--seed", "42",
    ]
    print("RUNNING_BRUSH:", " ".join(cmd))
    subprocess.run(cmd, check=True)
    raw_ply = os.path.join(brush_out, f"raw_{args.total_steps}.ply")
    assert os.path.exists(raw_ply), f"Brush did not produce expected export: {raw_ply}"
    return raw_ply


# ---------------------------------------------------------------------------
# Stage 3: Canonical PLY + 32-byte .splat Export & Verification
# ---------------------------------------------------------------------------
def _read_brush_ply(path: str):
    import numpy as np

    with open(path, "rb") as f:
        raw = f.read()
    marker = b"end_header\n"
    hdr_end = raw.find(marker)
    assert hdr_end >= 0, f"Invalid PLY header in {path}"
    hdr_text = raw[:hdr_end].decode("ascii")
    lines = hdr_text.splitlines()

    vertex_count = -1
    in_vertex = False
    props: list[tuple[str, str]] = []
    ply_types = {
        "float": "<f4",
        "float32": "<f4",
        "double": "<f8",
        "float64": "<f8",
        "uchar": "u1",
        "uint8": "u1",
        "int": "<i4",
        "int32": "<i4",
    }
    for line in lines:
        s = line.strip()
        if not s or s.startswith("comment"):
            continue
        parts = s.split()
        if parts[0] == "element":
            in_vertex = len(parts) >= 3 and parts[1] == "vertex"
            if in_vertex:
                vertex_count = int(parts[2])
        elif parts[0] == "property" and in_vertex:
            props.append((parts[2], ply_types[parts[1]]))

    assert vertex_count > 0, f"No vertices in {path}"
    dtype = np.dtype([(name, dt) for name, dt in props])
    arr = np.frombuffer(raw, dtype=dtype, count=vertex_count, offset=hdr_end + len(marker))
    return arr, [name for name, _ in props]


def run_convert_stage(args: argparse.Namespace, raw_ply: str | None = None) -> dict:
    import numpy as np

    if raw_ply is None:
        raw_ply = os.path.join(args.out_dir, "brush_out", f"raw_{args.total_steps}.ply")
    assert os.path.exists(raw_ply), f"Missing raw Brush PLY: {raw_ply}"

    arr, prop_names = _read_brush_ply(raw_ply)
    n_raw = len(arr)

    rest_names = sorted(
        (p for p in prop_names if p.startswith("f_rest_")),
        key=lambda s: int(s.split("_")[-1]),
    )
    rest_per_ch = len(rest_names) // 3
    sh_degree = {0: 0, 3: 1, 8: 2, 15: 3}[rest_per_ch]
    out_sh_degree = min(sh_degree, args.sh_degree, 2)
    out_rest_per_ch = (out_sh_degree + 1) ** 2 - 1

    x = arr["x"].astype(np.float32)
    y = arr["y"].astype(np.float32)
    z = arr["z"].astype(np.float32)
    s0 = arr["scale_0"].astype(np.float32)
    s1 = arr["scale_1"].astype(np.float32)
    s2 = arr["scale_2"].astype(np.float32)
    op_raw = arr["opacity"].astype(np.float32)
    r0 = arr["rot_0"].astype(np.float32)
    r1 = arr["rot_1"].astype(np.float32)
    r2 = arr["rot_2"].astype(np.float32)
    r3 = arr["rot_3"].astype(np.float32)
    dc0 = arr["f_dc_0"].astype(np.float32)
    dc1 = arr["f_dc_1"].astype(np.float32)
    dc2 = arr["f_dc_2"].astype(np.float32)

    if rest_per_ch > 0:
        rest_full = np.stack([arr[n].astype(np.float32) for n in rest_names], axis=1)
    else:
        rest_full = np.zeros((n_raw, 0), dtype=np.float32)

    alpha = 1.0 / (1.0 + np.exp(-np.clip(op_raw, -40.0, 40.0)))
    lin_s = np.exp(np.clip(np.stack([s0, s1, s2], axis=1), -20.0, 10.0))

    finite = (
        np.isfinite(x) & np.isfinite(y) & np.isfinite(z)
        & np.isfinite(alpha) & np.all(np.isfinite(lin_s), axis=1)
        & np.isfinite(r0) & np.isfinite(r1) & np.isfinite(r2) & np.isfinite(r3)
    )
    in_bounds = (
        (np.abs(x) <= 20.0)
        & (y >= -0.45) & (y <= 34.0)
        & (np.abs(z) <= 20.0)
    )
    keep = finite & in_bounds & (alpha >= args.alpha_cull)

    # Sort descending by visual importance (alpha * mean linear scale) and cap to max_ply_mb.
    idx = np.nonzero(keep)[0]
    importance = alpha[idx] * np.cbrt(lin_s[idx, 0] * lin_s[idx, 1] * lin_s[idx, 2])
    order = idx[np.argsort(-importance)]

    # Canonical PLY record: x y z nx ny nz f_dc_0..2 f_rest_0..(3*out_rest_per_ch-1) opacity scale_0..2 rot_0..3
    floats_per_splat = 3 + 3 + 3 + (3 * out_rest_per_ch) + 1 + 3 + 4
    bytes_per_splat = floats_per_splat * 4
    max_bytes = int(args.max_ply_mb * 1024 * 1024)
    header_est = 1500
    max_kept = max(1, (max_bytes - header_est) // bytes_per_splat)
    if len(order) > max_kept:
        print(f"PRUNING splats from {len(order)} to {max_kept} to fit <= {args.max_ply_mb:.1f} MB PLY budget")
        order = order[:max_kept]

    x, y, z = x[order], y[order], z[order]
    s0, s1, s2 = s0[order], s1[order], s2[order]
    lin_s = lin_s[order]
    op_raw = op_raw[order]
    alpha = alpha[order]
    r0, r1, r2, r3 = r0[order], r1[order], r2[order], r3[order]
    dc0, dc1, dc2 = dc0[order], dc1[order], dc2[order]

    # Normalize quaternion (rot_0 = w, rot_1 = x, rot_2 = y, rot_3 = z)
    qn = np.sqrt(r0 * r0 + r1 * r1 + r2 * r2 + r3 * r3)
    inv_qn = np.where(qn > 0.0, 1.0 / np.maximum(qn, 1e-12), 0.0)
    qw = r0 * inv_qn
    qx = r1 * inv_qn
    qy = r2 * inv_qn
    qz = r3 * inv_qn

    # Extract and truncate channel-major SH rest coefficients to out_sh_degree.
    if out_rest_per_ch > 0:
        rest_out = np.concatenate(
            [rest_full[order, ch * rest_per_ch : ch * rest_per_ch + out_rest_per_ch] for ch in range(3)],
            axis=1,
        )
    else:
        rest_out = np.zeros((len(order), 0), dtype=np.float32)

    # Coordinate conversion:
    # Brush trained in glTF Y-up (+Z = twin portals).
    # flutter_scene runtimeBoundary flips Z on GLB import (setEntry(2, 2, -1.0)),
    # whereas SplatComponent has no root flip. Applying Z -> -Z here aligns the splat
    # 1:1 with the GLB in EdoWorldDriver without needing a child flip node.
    if args.coord_space == "native":
        z = -z
        qx = -qx
        qy = -qy
        for ch in range(3):
            base = ch * out_rest_per_ch
            if out_sh_degree >= 1:
                rest_out[:, base + 1] = -rest_out[:, base + 1]  # c1: +z
            if out_sh_degree >= 2:
                rest_out[:, base + 4] = -rest_out[:, base + 4]  # c4: -y*z
                rest_out[:, base + 6] = -rest_out[:, base + 6]  # c6: -x*z

    n_out = len(order)
    ply_path = os.path.join(args.out_dir, "tsuma_069_amaterasu_splat.ply")
    ply_props = [
        "x", "y", "z", "nx", "ny", "nz",
        "f_dc_0", "f_dc_1", "f_dc_2",
        *[f"f_rest_{i}" for i in range(3 * out_rest_per_ch)],
        "opacity", "scale_0", "scale_1", "scale_2",
        "rot_0", "rot_1", "rot_2", "rot_3",
    ]
    assert len(ply_props) == floats_per_splat
    ply_hdr = (
        "ply\n"
        "format binary_little_endian 1.0\n"
        f"comment A-16 Temple to Amaterasu ({args.coord_space} Y-up)\n"
        f"element vertex {n_out}\n"
        + "".join(f"property float {p}\n" for p in ply_props)
        + "end_header\n"
    ).encode("ascii")

    ply_mat = np.zeros((n_out, floats_per_splat), dtype="<f4")
    ply_mat[:, 0] = x
    ply_mat[:, 1] = y
    ply_mat[:, 2] = z
    # nx, ny, nz = 0
    ply_mat[:, 6] = dc0
    ply_mat[:, 7] = dc1
    ply_mat[:, 8] = dc2
    col_off = 9
    if out_rest_per_ch > 0:
        ply_mat[:, col_off : col_off + 3 * out_rest_per_ch] = rest_out
        col_off += 3 * out_rest_per_ch
    ply_mat[:, col_off] = op_raw
    ply_mat[:, col_off + 1] = s0
    ply_mat[:, col_off + 2] = s1
    ply_mat[:, col_off + 3] = s2
    ply_mat[:, col_off + 4] = qw
    ply_mat[:, col_off + 5] = qx
    ply_mat[:, col_off + 6] = qy
    ply_mat[:, col_off + 7] = qz

    with open(ply_path, "wb") as f:
        f.write(ply_hdr)
        f.write(ply_mat.tobytes())

    # 32-byte .splat format matching flutter_scene parseSplatFile():
    # pos(3*f32), scale(3*f32 linear), rgba(4*u8), rot(4*u8: w,x,y,z mapped as round(q*128 + 128)).
    splat_path = os.path.join(args.out_dir, "tsuma_069_amaterasu_splat.splat")
    splat_dtype = np.dtype(
        [
            ("px", "<f4"), ("py", "<f4"), ("pz", "<f4"),
            ("sx", "<f4"), ("sy", "<f4"), ("sz", "<f4"),
            ("r", "u1"), ("g", "u1"), ("b", "u1"), ("a", "u1"),
            ("rw", "u1"), ("rx", "u1"), ("ry", "u1"), ("rz", "u1"),
        ]
    )
    assert splat_dtype.itemsize == 32
    splat_arr = np.empty(n_out, dtype=splat_dtype)
    splat_arr["px"] = x
    splat_arr["py"] = y
    splat_arr["pz"] = z
    splat_arr["sx"] = lin_s[:, 0]
    splat_arr["sy"] = lin_s[:, 1]
    splat_arr["sz"] = lin_s[:, 2]

    rgb_f = np.stack([0.5 + K_SH_C0 * dc0, 0.5 + K_SH_C0 * dc1, 0.5 + K_SH_C0 * dc2], axis=1)
    rgb_u8 = np.clip(np.round(rgb_f * 255.0), 0.0, 255.0).astype(np.uint8)
    alpha_u8 = np.clip(np.round(alpha * 255.0), 0.0, 255.0).astype(np.uint8)
    splat_arr["r"] = rgb_u8[:, 0]
    splat_arr["g"] = rgb_u8[:, 1]
    splat_arr["b"] = rgb_u8[:, 2]
    splat_arr["a"] = alpha_u8

    splat_arr["rw"] = np.clip(np.round(qw * 128.0 + 128.0), 0.0, 255.0).astype(np.uint8)
    splat_arr["rx"] = np.clip(np.round(qx * 128.0 + 128.0), 0.0, 255.0).astype(np.uint8)
    splat_arr["ry"] = np.clip(np.round(qy * 128.0 + 128.0), 0.0, 255.0).astype(np.uint8)
    splat_arr["rz"] = np.clip(np.round(qz * 128.0 + 128.0), 0.0, 255.0).astype(np.uint8)

    with open(splat_path, "wb") as f:
        f.write(splat_arr.tobytes())

    bmin = [round(float(x.min()), 3), round(float(y.min()), 3), round(float(z.min()), 3)]
    bmax = [round(float(x.max()), 3), round(float(y.max()), 3), round(float(z.max()), 3)]
    metrics = {
        "coord_space": args.coord_space,
        "raw_splats": int(n_raw),
        "kept_splats": int(n_out),
        "sh_degree": int(out_sh_degree),
        "bbox_min": bmin,
        "bbox_max": bmax,
        "ply_path": ply_path,
        "ply_size_mb": round(os.path.getsize(ply_path) / (1024.0 * 1024.0), 2),
        "splat_path": splat_path,
        "splat_size_mb": round(os.path.getsize(splat_path) / (1024.0 * 1024.0), 2),
    }
    with open(os.path.join(args.out_dir, "splat_metrics.json"), "w") as f:
        json.dump(metrics, f, indent=2)
    print("A16_SPLAT_EXPORT_PASS", json.dumps(metrics, indent=2))
    return metrics


def main() -> None:
    args = _parse_args(sys.argv[1:])
    os.makedirs(args.out_dir, exist_ok=True)

    if _inside_blender():
        if args.stage in ("all", "render"):
            run_blender_render_stage(args)
        return

    if args.stage in ("all", "render"):
        cmd = [
            args.blender_bin,
            "--background",
            "--python",
            os.path.abspath(__file__),
            "--",
            "--input-glb", os.path.abspath(args.input_glb),
            "--out-dir", os.path.abspath(args.out_dir),
            "--stage", "render",
            "--samples", str(args.samples),
            "--res", str(args.res),
            "--init-points", str(args.init_points),
        ]
        print("RUNNING_BLENDER:", " ".join(cmd))
        subprocess.run(cmd, check=True)

    raw_ply = None
    if args.stage in ("all", "train"):
        raw_ply = run_brush_train_stage(args)

    if args.stage in ("all", "convert"):
        run_convert_stage(args, raw_ply=raw_ply)


if __name__ == "__main__":
    main()
