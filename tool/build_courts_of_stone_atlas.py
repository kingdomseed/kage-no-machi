#!/usr/bin/env python3
"""Offline 1:1 cartographic extractor for Courts of Stone p. 69.

Produces:
- assets/tsuma_2d/region/courts_of_stone_land.png (1152x1496 RGBA)
- assets/tsuma_2d/region/courts_of_stone_sdf.bin.gz (576x748 int16+uint8)
And inspection verification overlays in the brain scratch folder.
"""

from __future__ import annotations

import gzip
import math
import os
import struct
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

SRC_MAP = Path(
    "/Users/jasonholt/.gemini/antigravity/brain/4a5c9ba3-4cb8-4096-8561-ebd6c498a083"
    "/scratch/tsuma_2d/l5r_research/courts_of_stone_p69.png"
)
REPO_WT = Path(
    "/Users/jasonholt/repos/shadow-tactics-return-of-the-shogun/.worktrees/feat-tsuma-2d"
)
OUT_DIR = REPO_WT / "assets/tsuma_2d/region"
VERIFY_DIR = Path(
    "/Users/jasonholt/.gemini/antigravity/brain/4a5c9ba3-4cb8-4096-8561-ebd6c498a083"
    "/scratch/tsuma_2d/cos_inspect"
)

# Source image dimensions & world coordinate frame
SRC_W = 1843
SRC_H = 2393
COS_METERS_PER_PX = 15.0
WORLD_SPAN_X = SRC_W * COS_METERS_PER_PX  # 27645.0 m
WORLD_SPAN_Z = SRC_H * COS_METERS_PER_PX  # 35895.0 m
TSUMA_FX = 0.538
TSUMA_FY = 0.138
TSUMA_YAW = 140.0 * math.pi / 180.0

LAND_W = 1152
LAND_H = 1496
SDF_W = 576
SDF_H = 748


def world_to_fx_fy(wx: float, wz: float) -> tuple[float, float]:
    return wx / WORLD_SPAN_X + TSUMA_FX, TSUMA_FY - wz / WORLD_SPAN_Z


def world_to_tsuma_local(wx: np.ndarray, wz: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    ca = math.cos(TSUMA_YAW)
    sa = math.sin(TSUMA_YAW)
    return wx * ca + wz * sa, -wx * sa + wz * ca


def tsuma_local_to_fx_fy(tx: float, tz: float) -> tuple[float, float]:
    ca = math.cos(TSUMA_YAW)
    sa = math.sin(TSUMA_YAW)
    wx = tx * ca - tz * sa
    wz = tx * sa + tz * ca
    return world_to_fx_fy(wx, wz)


def _norm_box(mask_shape: tuple[int, int], fx0: float, fy0: float, fx1: float, fy1: float):
    h, w = mask_shape
    x0 = max(0, min(w, int(round(fx0 * w))))
    x1 = max(0, min(w, int(round(fx1 * w))))
    y0 = max(0, min(h, int(round(fy0 * h))))
    y1 = max(0, min(h, int(round(fy1 * h))))
    return slice(y0, y1), slice(x0, x1)


def _catmull_rom_chain(
    pts: list[tuple[float, float]],
    samples_per_seg: int = 10,
) -> list[tuple[float, float]]:
    if len(pts) < 3:
        return pts
    ext = [pts[0], *pts, pts[-1]]
    out: list[tuple[float, float]] = []
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        for s in range(samples_per_seg):
            t = s / samples_per_seg
            t2 = t * t
            t3 = t2 * t
            x = 0.5 * (
                (2 * p1[0])
                + (-p0[0] + p2[0]) * t
                + (2 * p0[0] - 5 * p1[0] + 4 * p2[0] - p3[0]) * t2
                + (-p0[0] + 3 * p1[0] - 3 * p2[0] + p3[0]) * t3
            )
            y = 0.5 * (
                (2 * p1[1])
                + (-p0[1] + p2[1]) * t
                + (2 * p0[1] - 5 * p1[1] + 4 * p2[1] - p3[1]) * t2
                + (-p0[1] + 3 * p1[1] - 3 * p2[1] + p3[1]) * t3
            )
            out.append((x, y))
    out.append(pts[-1])
    return out


def _draw_organic_river(
    mask: np.ndarray,
    ctrl_pts_fx_fy: list[tuple[float, float]],
    radius_start_m: float,
    radius_end_m: float,
    world_per_px_x: float,
    meander_fx: float = 0.0022,
    phase: float = 0.0,
) -> None:
    h, w = mask.shape
    chain = _catmull_rom_chain(ctrl_pts_fx_fy, samples_per_seg=14)
    img = Image.new("L", (w, h), 0)
    draw = ImageDraw.Draw(img)
    n = len(chain)
    displaced: list[tuple[float, float]] = []
    for i, (fx, fy) in enumerate(chain):
        t = i / max(1, n - 1)
        i0 = max(0, i - 1)
        i1 = min(n - 1, i + 1)
        tx = (chain[i1][0] - chain[i0][0]) * w
        ty = (chain[i1][1] - chain[i0][1]) * h
        tlen = max(1e-5, math.hypot(tx, ty))
        nx, ny = -ty / tlen, tx / tlen
        wob = (
            math.sin(t * math.pi * 6.5 + phase) * 0.65
            + math.cos(t * math.pi * 13.0 - phase * 1.3) * 0.35
        )
        # Keep endpoints pinned so connections match Tsuma portals & confluence points cleanly
        taper_ends = math.sin(min(1.0, t * 4.5) * math.pi * 0.5) * math.sin(
            min(1.0, (1.0 - t) * 4.5) * math.pi * 0.5
        )
        disp_px = wob * meander_fx * w * taper_ends
        displaced.append((fx * w + nx * disp_px, fy * h + ny * disp_px))

    for i in range(n - 1):
        t = i / max(1, n - 2)
        r_m = radius_start_m + (radius_end_m - radius_start_m) * t
        r_px = max(1.0, r_m / world_per_px_x)
        p0, p1 = displaced[i], displaced[i + 1]
        draw.line([p0, p1], fill=255, width=max(2, int(round(r_px * 2.0))))
        draw.ellipse((p1[0] - r_px, p1[1] - r_px, p1[0] + r_px, p1[1] + r_px), fill=255)
    mask |= np.array(img) > 127


def _draw_poly_mask(
    shape: tuple[int, int],
    pts_fx_fy: list[tuple[float, float]],
) -> np.ndarray:
    h, w = shape
    img = Image.new("L", (w, h), 0)
    draw = ImageDraw.Draw(img)
    draw.polygon([(p[0] * w, p[1] * h) for p in pts_fx_fy], fill=255)
    return np.array(img) > 127


def _draw_ellipse_mask(
    shape: tuple[int, int],
    cx_fx: float,
    cy_fy: float,
    rx_fx: float,
    ry_fy: float,
) -> np.ndarray:
    h, w = shape
    img = Image.new("L", (w, h), 0)
    draw = ImageDraw.Draw(img)
    draw.ellipse(
        (
            (cx_fx - rx_fx) * w,
            (cy_fy - ry_fy) * h,
            (cx_fx + rx_fx) * w,
            (cy_fy + ry_fy) * h,
        ),
        fill=255,
    )
    return np.array(img) > 127


def _smooth_noise_2d(h: int, w: int, scale: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    gh = max(2, h // scale + 2)
    gw = max(2, w // scale + 2)
    grid = rng.random((gh, gw), dtype=np.float32)
    img = Image.fromarray((grid * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
    return np.asarray(img, dtype=np.float32) / 255.0


def build() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    os.makedirs(VERIFY_DIR, exist_ok=True)

    src_full = Image.open(SRC_MAP).convert("RGB")
    assert src_full.size == (SRC_W, SRC_H), f"Unexpected map size: {src_full.size}"

    src_img = src_full.resize((LAND_W, LAND_H), Image.Resampling.LANCZOS)
    rgb = np.asarray(src_img, dtype=np.int16)
    R = rgb[:, :, 0]
    G = rgb[:, :, 1]
    B = rgb[:, :, 2]
    sh = R.shape

    # 1. Warm earth / foliage vs Cool sea segmentation calibrated on Courts of Stone p. 69
    # Land & islands have warm tan/olive/forest pixels (R > B - 1 or G > B + 2) plus ink outlines;
    # Sea & pale wave crests are cool blue/silver-grey (B >= R + 2 and B > 125).
    is_warm_earth = (R - B >= 1) | ((G - B >= 3) & (G > R - 2))
    is_cool_sea = (B - R >= 2) & (B > 122)

    # Start with warm/non-cool land pixels, removing cool teal ink shadows from sea
    land = (~is_cool_sea) & (is_warm_earth | (((R + G + B) < 400) & (R - B >= -3)))
    land = ndimage.binary_closing(land, iterations=2)
    holes_lbl, _ = ndimage.label(~land)
    hole_sizes = np.bincount(holes_lbl.ravel())
    small_holes = hole_sizes < 1200
    small_holes[0] = False
    land |= small_holes[holes_lbl]
    land = ndimage.binary_opening(land, iterations=1)

    # 2. Clean non-cartographic artwork & smooth natural coastlines (NO boxy cutouts)
    # Top-left blue serpent corner: force solid mainland Plains/Forest
    tl_dragon = _draw_poly_mask(
        sh,
        [(0.0, 0.0), (0.375, 0.0), (0.365, 0.145), (0.295, 0.205), (0.145, 0.245), (0.0, 0.295)],
    )
    land[tl_dragon] = True

    # Top-right clouds & orange dragon: strictly OUTSIDE Kakita delta/barrier islands
    tr_dragon = _draw_poly_mask(
        sh,
        [(0.675, 0.0), (1.0, 0.0), (1.0, 0.34), (0.82, 0.32), (0.715, 0.23), (0.695, 0.10), (0.665, 0.04)],
    )
    land[tr_dragon] = False

    # Open Northern Crane Bay 1:1 east of Kyuden Doji & Daughter Village while preserving Kakita Peninsula
    northern_crane_bay_sea = _draw_poly_mask(
        sh,
        [
            (0.620, 0.172),
            (0.750, 0.168),
            (0.860, 0.340),
            (0.572, 0.345),
            (0.575, 0.275),
            (0.585, 0.245),
            (0.578, 0.215),
            (0.595, 0.198),
            (0.615, 0.188),
        ],
    )
    land[northern_crane_bay_sea] = False

    # Bottom-left parchment title scroll: smoothly extend Asahina coastline to southern border
    scroll_box = _draw_poly_mask(sh, [(0.0, 0.875), (0.455, 0.875), (0.455, 1.0), (0.0, 1.0)])
    asahina_south_poly = _draw_poly_mask(
        sh,
        [(0.0, 0.85), (0.215, 0.855), (0.205, 0.895), (0.192, 0.945), (0.182, 1.0), (0.0, 1.0)],
    )
    land[scroll_box] = False
    land[asahina_south_poly] = True

    # Keep extreme left inland border (fx < 0.045, above southern bay) solid land
    left_edge = _draw_poly_mask(sh, [(0.0, 0.0), (0.045, 0.0), (0.045, 0.85), (0.0, 0.85)])
    land[left_edge] = True
    cartouche_land_ovals = [
        (0.540, 0.028, 0.045, 0.018),  # Yojin no Shiro / Loyalty Castle
        (0.442, 0.052, 0.032, 0.015),  # Kyuden Shika
        (0.555, 0.102, 0.038, 0.010),  # Otosan Uchi
        (0.498, 0.123, 0.036, 0.010),  # Kyuden Kakita
        (0.435, 0.142, 0.028, 0.012),  # Son of the Crane
        (0.538, 0.140, 0.022, 0.010),  # Tsuma
        (0.470, 0.155, 0.028, 0.009),  # Shizuka Toshi
        (0.526, 0.194, 0.038, 0.018),  # Kyuden Doji / Esteemed Palaces fortress
        (0.556, 0.245, 0.018, 0.008),  # Daughter Village (west half)
        (0.422, 0.270, 0.022, 0.012),  # Castle of the Wasp
        (0.486, 0.283, 0.028, 0.010),  # Benten Seido
        (0.142, 0.391, 0.026, 0.010),  # Tangled Path Village
        (0.515, 0.386, 0.024, 0.010),  # Cave of the Stone Children (west half)
        (0.142, 0.433, 0.024, 0.012),  # Kaori Tea Farm
        (0.495, 0.478, 0.030, 0.012),  # Wall Above Ocean Village (west half)
        (0.190, 0.546, 0.034, 0.010),  # The Summerlands
        (0.248, 0.652, 0.024, 0.010),  # Port That Never Sleeps (west half)
        (0.184, 0.703, 0.032, 0.012),  # Heaven's Wisdom Temple
        (0.068, 0.720, 0.034, 0.014),  # Black Crane Estates
        (0.184, 0.818, 0.034, 0.010),  # Temple of the Morning Sun
        (0.625, 0.718, 0.028, 0.012),  # Palace of the Mantis (inside main island)
        (0.484, 0.798, 0.026, 0.010),  # City of Lightning (inside main island)
    ]
    for cx, cy, rx, ry in cartouche_land_ovals:
        land |= _draw_ellipse_mask(sh, cx, cy, rx, ry)

    # Clear protruding sea-side halves of coastal text labels cleanly
    cartouche_sea_ovals = [
        (0.596, 0.245, 0.020, 0.011),  # East tip of Daughter Village tag
        (0.568, 0.386, 0.016, 0.011),  # East tip of Cave of Stone Children tag
        (0.556, 0.478, 0.018, 0.012),  # East tip of Wall Above Ocean Village tag
        (0.292, 0.652, 0.015, 0.011),  # East tip of Port That Never Sleeps tag
    ]
    for cx, cy, rx, ry in cartouche_sea_ovals:
        land[_draw_ellipse_mask(sh, cx, cy, rx, ry)] = False

    # Open sea text/wave trough false detections & creature exclusions -> SEA
    sea_creature_masks = [
        _draw_ellipse_mask(sh, 0.745, 0.275, 0.045, 0.032),  # Sea turtle
        _draw_ellipse_mask(sh, 0.880, 0.440, 0.115, 0.140),  # Flying cranes E
        _draw_ellipse_mask(sh, 0.620, 0.495, 0.042, 0.032),  # Mid-east ship
        _draw_ellipse_mask(sh, 0.560, 0.635, 0.055, 0.028),  # Whale
        _draw_ellipse_mask(sh, 0.420, 0.680, 0.145, 0.048),  # Southern Crane Bay & Great Sea Spider sea lane
        _draw_ellipse_mask(sh, 0.540, 0.695, 0.035, 0.028),  # "Mantis Lands" text waves NW of Mantis Isle
        _draw_ellipse_mask(sh, 0.330, 0.662, 0.045, 0.036),  # SW Mantis galley
        _draw_ellipse_mask(sh, 0.338, 0.842, 0.052, 0.040),  # South galleon
        _draw_ellipse_mask(sh, 0.415, 0.835, 0.042, 0.030),  # South smaller boats
        _draw_ellipse_mask(sh, 0.676, 0.806, 0.046, 0.038),  # White Mantis maelstrom
        _draw_ellipse_mask(sh, 0.742, 0.750, 0.038, 0.070),  # "and Spice" calligraphic waves
        _draw_ellipse_mask(sh, 0.880, 0.875, 0.090, 0.068),  # SE sea dragon
        _draw_ellipse_mask(sh, 0.920, 0.955, 0.085, 0.050),  # SE corner waves
        _draw_ellipse_mask(sh, 0.365, 0.775, 0.075, 0.045),  # Open water W of City of Lightning
    ]
    for m in sea_creature_masks:
        land[m] = False

    # Component filter: remove wave crests / ink specks (< 75 px), keep genuine islands (>= 75 px)
    # Note: mainland is ~750,000 px, even small Mantis islets are ~90..600 px!
    lbl_land, n_comp = ndimage.label(land)
    comp_sizes = np.bincount(lbl_land.ravel())
    keep_comp = comp_sizes >= 75
    keep_comp[0] = False
    # Also prune any tiny noise component sitting well outside island corridors in open sea
    # (east of fx > 0.845, or extreme bottom-right fx > 0.72 & fy > 0.88, or open sea fx > 0.64 & 0.25 < fy < 0.56)
    cy_coords = ndimage.center_of_mass(land, lbl_land, range(1, n_comp + 1))
    for idx_c, (my, mx) in enumerate(cy_coords, start=1):
        if not keep_comp[idx_c]:
            continue
        fx_c = mx / LAND_W
        fy_c = my / LAND_H
        if fx_c > 0.845:
            keep_comp[idx_c] = False
        elif fx_c > 0.66 and 0.22 < fy_c < 0.56:
            keep_comp[idx_c] = False
        elif fx_c > 0.74 and fy_c > 0.89:
            keep_comp[idx_c] = False
        elif comp_sizes[idx_c] < 160 and fy_c < 0.10 and fx_c > 0.62:
            keep_comp[idx_c] = False
    land = keep_comp[lbl_land]

    # Identify open ocean via connected-component flood from eastern & southern sea border BEFORE carving rivers
    water_pre = ~land
    ocean_seed = np.zeros_like(water_pre)
    ocean_seed[:, -1] = True
    ocean_seed[-1, int(LAND_W * 0.22):] = True
    ocean_mask = water_pre & ndimage.binary_propagation(ocean_seed, mask=water_pre)

    # 3. Traced 1:1 Organic Rivers, Lakes & Deltas (smooth Catmull-Rom + natural taper)
    wx_per_px = WORLD_SPAN_X / LAND_W
    inland_water = np.zeros_like(land)
    rivers = [
        # Loyalty Castle -> Otosan Uchi northern estuary inlet
        (65.0, 125.0, 0.0020, 0.4, [(0.592, 0.0), (0.578, 0.034), (0.564, 0.056), (0.580, 0.078), (0.596, 0.094)]),
        # Otosan Uchi 4 braided delta arms fanning SE across peninsula into open sea
        (72.0, 58.0, 0.0018, 1.1, [(0.595, 0.094), (0.622, 0.096), (0.648, 0.092), (0.682, 0.095)]),
        (68.0, 56.0, 0.0018, 2.3, [(0.594, 0.098), (0.622, 0.114), (0.650, 0.125), (0.690, 0.132)]),
        (60.0, 54.0, 0.0018, 3.4, [(0.590, 0.102), (0.614, 0.132), (0.638, 0.155), (0.674, 0.182)]),
        (56.0, 54.0, 0.0015, 0.8, [(0.586, 0.106), (0.600, 0.140), (0.612, 0.168), (0.630, 0.198)]),
        # Continuous Tangu River: highland headwaters -> Kyuden Kakita -> Tsuma NE waterfront -> Northern Crane Bay
        (56.0, 96.0, 0.0014, 1.7, [
            (0.440, 0.068),
            (0.456, 0.094),
            (0.486, 0.104),
            (0.512, 0.112),
            (0.535, 0.118),
            (0.552, 0.129),
            (0.566, 0.139),
            (0.576, 0.156),
            (0.585, 0.174),
            (0.596, 0.190),
            (0.614, 0.205),
        ]),
        # Western Northern River: highland source -> Kyuden Shika -> Son of the Crane -> Lake of Sorrows
        (54.0, 68.0, 0.0022, 0.9, [(0.440, 0.068), (0.422, 0.098), (0.408, 0.128), (0.408, 0.154), (0.398, 0.172)]),
        # River of the Blind Monk: Lake of Sorrows -> sea mouth below Kyuden Doji into Northern Crane Bay
        (58.0, 88.0, 0.0024, 1.5, [(0.408, 0.188), (0.448, 0.208), (0.474, 0.222), (0.514, 0.226), (0.562, 0.224), (0.596, 0.224)]),
        # SW Castle of the Wasp (skirts west & south of Castle of the Wasp) -> Benten Seido -> sea
        (54.0, 72.0, 0.0020, 2.7, [(0.398, 0.194), (0.394, 0.246), (0.415, 0.286), (0.468, 0.302), (0.514, 0.304), (0.558, 0.314), (0.588, 0.314)]),
        # Great Western Boundary River: mountain headwaters -> Uebe Marshes -> Castle of the Fox
        (54.0, 86.0, 0.0028, 1.2, [(0.0, 0.215), (0.065, 0.272), (0.106, 0.336), (0.120, 0.408), (0.114, 0.470), (0.120, 0.530)]),
        # Castle of the Fox organic braided delta arms
        (72.0, 82.0, 0.0032, 0.5, [(0.120, 0.530), (0.092, 0.578), (0.072, 0.625), (0.058, 0.678)]),
        (70.0, 88.0, 0.0030, 1.9, [(0.120, 0.530), (0.145, 0.576), (0.160, 0.624), (0.168, 0.675)]),
        (66.0, 86.0, 0.0030, 3.1, [(0.120, 0.530), (0.182, 0.562), (0.215, 0.608), (0.236, 0.654)]),
        # Central Doji & Daidoji mountain-fed streams starting inside foothills -> open sea
        (54.0, 64.0, 0.0018, 2.0, [(0.385, 0.415), (0.415, 0.418), (0.468, 0.422), (0.520, 0.422), (0.562, 0.422)]),
        (54.0, 64.0, 0.0018, 0.7, [(0.340, 0.565), (0.365, 0.570), (0.412, 0.578), (0.458, 0.586), (0.492, 0.586)]),
        # Asahina southern inlet
        (54.0, 78.0, 0.0020, 1.4, [(0.108, 0.718), (0.130, 0.752), (0.152, 0.788)]),
    ]
    for r0, r1, meand, ph, pts in rivers:
        _draw_organic_river(inland_water, pts, r0, r1, wx_per_px, meander_fx=meand, phase=ph)

    # Lake of Sorrows crescent mountain lake basin
    lake_poly = _draw_poly_mask(
        sh,
        [(0.374, 0.175), (0.386, 0.165), (0.406, 0.167), (0.412, 0.180), (0.404, 0.192), (0.388, 0.190), (0.376, 0.183)],
    )
    inland_water |= lake_poly

    combined_water = ocean_mask | inland_water | water_pre

    # Protect Tsuma's verified town core (v <= 0.945 -> tz > -360) while letting Tangu River flow NE of town (tz ~ -440..-500)
    yy_idx, xx_idx = np.mgrid[0:LAND_H, 0:LAND_W]
    fx_grid = (xx_idx + 0.5) / LAND_W
    fy_grid = (yy_idx + 0.5) / LAND_H
    wx_grid = (fx_grid - TSUMA_FX) * WORLD_SPAN_X
    wz_grid = (TSUMA_FY - fy_grid) * WORLD_SPAN_Z
    tx_grid, tz_grid = world_to_tsuma_local(wx_grid, wz_grid)
    tsuma_core = (np.abs(tx_grid) < 515.0) & (tz_grid > -360.0) & (tz_grid < 395.0)
    combined_water[tsuma_core] = False

    # 4. Biome masks: 1:1 Forest & FBM-broken organic Marsh extraction
    n_macro = _smooth_noise_2d(LAND_H, LAND_W, 28, seed=101)
    n_med = _smooth_noise_2d(LAND_H, LAND_W, 9, seed=202)
    n_tooth = _smooth_noise_2d(LAND_H, LAND_W, 2, seed=303) - 0.5

    dry_land = ~combined_water
    forest_raw = dry_land & ((G - R > 6) | ((G > B + 6) & (G > R + 2)))
    # Replace top-left dragon's false pixels with noisy organic Aokami woodland
    organic_patch = (0.65 * n_macro + 0.35 * n_med) > 0.44
    forest_raw[tl_dragon] = False
    forest_raw |= dry_land & organic_patch & _draw_ellipse_mask(sh, 0.30, 0.08, 0.085, 0.065)
    forest_raw |= dry_land & organic_patch & _draw_ellipse_mask(sh, 0.16, 0.24, 0.095, 0.060)
    forest_raw = ndimage.binary_closing(forest_raw, iterations=1)
    forest_raw = ndimage.binary_opening(forest_raw, iterations=1)

    # Organic feathered Uebe Marshes & Castle of the Fox wetlands with FBM breakup (zero oval circles)
    marsh_seed = dry_land & (
        _draw_ellipse_mask(sh, 0.190, 0.390, 0.095, 0.110)
        | _draw_ellipse_mask(sh, 0.145, 0.600, 0.125, 0.082)
    )
    marsh_blur = ndimage.gaussian_filter(marsh_seed.astype(np.float32), sigma=20.0)
    marsh_field = np.clip(marsh_blur * (0.62 + 0.72 * n_med), 0.0, 1.0)
    marsh_mask = dry_land & (marsh_field > 0.34)
    forest_mask = forest_raw & (~marsh_mask)

    # 5. Compute continuous hi-res SDF & downsample to 576x748 so SDF and PNG alpha match 1:1
    dist_land_hi = ndimage.distance_transform_edt(~combined_water) * (WORLD_SPAN_X / LAND_W)
    dist_water_hi = ndimage.distance_transform_edt(combined_water) * (WORLD_SPAN_X / LAND_W)
    signed_dist_hi = ndimage.gaussian_filter((dist_land_hi - dist_water_hi).astype(np.float32), sigma=0.75)
    signed_dist_m = ndimage.zoom(signed_dist_hi, (SDF_H / LAND_H, SDF_W / LAND_W), order=1)
    signed_dist_dm = np.clip(np.round(signed_dist_m * 10.0), -32767, 32767).astype("<i2")

    water_sdf_img = signed_dist_dm <= 0
    ocean_sdf_img = np.array(
        Image.fromarray((ocean_mask.astype(np.uint8) * 255)).resize(
            (SDF_W, SDF_H), Image.Resampling.BILINEAR
        )
    ) > 127
    forest_sdf = np.array(
        Image.fromarray((forest_mask.astype(np.uint8) * 255)).resize(
            (SDF_W, SDF_H), Image.Resampling.BILINEAR
        )
    ) > 127
    marsh_sdf = np.array(
        Image.fromarray((marsh_mask.astype(np.uint8) * 255)).resize(
            (SDF_W, SDF_H), Image.Resampling.BILINEAR
        )
    ) > 127

    flags = np.full((SDF_H, SDF_W), 2, dtype=np.uint8)
    flags[water_sdf_img & (~ocean_sdf_img)] = 1
    flags[ocean_sdf_img] = 0
    flags[(~water_sdf_img) & forest_sdf] = 3
    flags[(~water_sdf_img) & marsh_sdf] = 4

    sdf_path = OUT_DIR / "courts_of_stone_sdf.bin.gz"
    header = struct.pack("<HH", SDF_W, SDF_H)
    with gzip.open(sdf_path, "wb", compresslevel=9) as f:
        f.write(header)
        f.write(signed_dist_dm.tobytes())
        f.write(flags.tobytes())
    print(f"Wrote {sdf_path} ({sdf_path.stat().st_size} bytes)")

    # 6. Paint 1152x1496 Kage No Machi sea-chart RGBA landmass image driven by the EXACT quantized SDF
    sdf_up = ndimage.zoom(signed_dist_dm.astype(np.float32) * 0.1, (LAND_H / SDF_H, LAND_W / SDF_W), order=1)
    dist_sea_hi = ndimage.distance_transform_edt(~ocean_mask) * (WORLD_SPAN_X / LAND_W)

    mottle = np.clip(0.55 * n_macro + 0.45 * n_med, 0.0, 1.0)
    cr = 196.0 + 15.0 * mottle
    cg = 204.0 + 13.0 * mottle
    cb = 166.0 + 15.0 * mottle

    f_blur = ndimage.gaussian_filter(forest_mask.astype(np.float32), sigma=4.0)
    f_w = np.clip(f_blur * 0.70, 0.0, 0.70)
    cr = cr * (1.0 - f_w) + 154.0 * f_w
    cg = cg * (1.0 - f_w) + 174.0 * f_w
    cb = cb * (1.0 - f_w) + 130.0 * f_w

    m_w = np.clip(marsh_field * 0.62, 0.0, 0.62)
    cr = cr * (1.0 - m_w) + 144.0 * m_w
    cg = cg * (1.0 - m_w) + 166.0 * m_w
    cb = cb * (1.0 - m_w) + 136.0 * m_w

    # Pale Crane beaches along real ocean coast & islands
    sea_shore = (dist_sea_hi < 130.0) & dry_land
    beach_w = np.where(sea_shore, np.clip((1.0 - dist_sea_hi / 130.0) * 0.78, 0.0, 0.78), 0.0)
    cr = cr * (1.0 - beach_w) + 223.0 * beach_w
    cg = cg * (1.0 - beach_w) + 212.0 * beach_w
    cb = cb * (1.0 - beach_w) + 181.0 * beach_w

    # Olive-moss riverbanks along inland rivers
    bank_w = np.clip((1.0 - np.maximum(0.0, sdf_up) / 85.0) * 0.55, 0.0, 0.55) * (1.0 - beach_w)
    cr = cr * (1.0 - bank_w) + 178.0 * bank_w
    cg = cg * (1.0 - bank_w) + 193.0 * bank_w
    cb = cb * (1.0 - bank_w) + 148.0 * bank_w

    cr = np.clip(np.round(cr + n_tooth * 10.0), 0, 255).astype(np.uint8)
    cg = np.clip(np.round(cg + n_tooth * 9.5), 0, 255).astype(np.uint8)
    cb = np.clip(np.round(cb + n_tooth * 8.5), 0, 255).astype(np.uint8)

    # 4 m dry inset prevents bilinear texture filtering from bleeding green into sdf <= 0 water
    alpha_f = np.clip((sdf_up - 4.0) / 16.0, 0.0, 1.0)
    alpha = np.round(alpha_f * 255.0).astype(np.uint8)

    rgba = np.dstack([cr, cg, cb, alpha])
    land_path = OUT_DIR / "courts_of_stone_land.png"
    Image.fromarray(rgba, mode="RGBA").save(land_path, optimize=True)
    print(f"Wrote {land_path} ({land_path.stat().st_size} bytes)")

    # 7. Verification overlays
    water_bg = np.zeros((LAND_H, LAND_W, 4), dtype=np.uint8)
    water_bg[:, :, 0] = 128
    water_bg[:, :, 1] = 158
    water_bg[:, :, 2] = 174
    water_bg[:, :, 3] = 255
    comp = Image.alpha_composite(Image.fromarray(water_bg), Image.fromarray(rgba))
    blend = Image.blend(src_img.convert("RGBA"), comp, 0.50).convert("RGB")
    side = Image.new("RGB", (LAND_W * 2, LAND_H))
    side.paste(src_img, (0, 0))
    side.paste(comp.convert("RGB"), (LAND_W, 0))
    side.resize((LAND_W, LAND_H // 2), Image.Resampling.LANCZOS).save(
        VERIFY_DIR / "atlas_overlay_verify.png"
    )

    north_crop = blend.crop((int(LAND_W * 0.34), 0, int(LAND_W * 0.72), int(LAND_H * 0.30))).copy()
    d = ImageDraw.Draw(north_crop)
    cw_off = int(LAND_W * 0.34)
    corners = [tsuma_local_to_fx_fy(tx, tz) for tx, tz in [(-490, -390), (490, -390), (490, 390), (-490, 390)]]
    box_px = [(fx * LAND_W - cw_off, fy * LAND_H) for fx, fy in corners]
    d.polygon(box_px, outline=(220, 30, 30), width=3)
    for name, pfx, pfy in [
        ("TSUMA", 0.538, 0.138),
        ("K.Kakita", 0.504, 0.118),
        ("K.Doji", 0.530, 0.184),
        ("Otosan", 0.562, 0.088),
        ("Shizuka", 0.464, 0.150),
        ("SonCrane", 0.434, 0.136),
        ("Daughter", 0.558, 0.244),
        ("Benten", 0.480, 0.280),
        ("Wasp", 0.415, 0.268),
    ]:
        px = pfx * LAND_W - cw_off
        py = pfy * LAND_H
        d.ellipse((px - 4, py - 4, px + 4, py + 4), fill=(255, 220, 40), outline=(0, 0, 0))
        d.text((px + 6, py - 6), name, fill=(10, 10, 10))
    north_crop.save(VERIFY_DIR / "atlas_north_overlay.png")
    print("Saved updated verification overlays")


if __name__ == "__main__":
    build()
