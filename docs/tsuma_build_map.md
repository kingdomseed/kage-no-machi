# Tsuma Master Build Map & Tripo Production Process

This document is the living production map for building **Tsuma** (`ShowcaseRealm.tsuma`) one untextured, high-quality 3D model at a time — starting with small pieces first (**G01 Open Bridges -> G02 Covered Bridges -> G03 Docks & Quays**) and working upward to landmarks and modular district houses.

- **Visual 305-Item Cutout Gallery & Locator Maps:** https://scratch.binaryloom.io/tsuma-asset-catalog/
- **Whole-City Numbered Progress Map (`#001`–`#305`):** https://scratch.binaryloom.io/tsuma-city-progress-map/
- **Machine-Readable Catalog & Status Manifest:** [tsuma_asset_catalog.json](tsuma_asset_catalog.json)
- **Tripo Workflow Reference:** https://scratch.binaryloom.io/tripo-game-assets/

---

## 1. Tripo Studio Production Standard (Aligned to `/tripo-game-assets` & Tripo MCP)

Every Tsuma asset runs through the 6 gated stages of `.agents/skills/tripo-game-assets/SKILL.md` (**Track C — Props & Architecture**, with Track A/B reserved for characters).

- **Guardrails:** Always get explicit user approval of the pilot or batch (track, model family, and reference credit estimate) before calling any Tripo write tool. Never log or commit `upload_url`, `download_url`, `model_url`, `required_headers`, or tokens (pipe signed URLs into `curl --disable --http2 --fail --config -` over stdin). Use one stable `idempotency_key` per asset and stage (`tsuma-<num>-s<stage>-<step>-v<n>`), pace calls to 1–2 concurrent tasks, and never skip visual gates.

### Stage 0 — Spec & Pilot Approval
- Read dimensions, archetype, and target triangle budget from `tsuma_asset_catalog.json`.
- Confirm 2D reference backend (built-in `image-generator` subagent, Midjourney in Helium, or approved front view + Tripo `tripo_generate_multiview_images`), Track C sub-path (`C1` Smart Mesh P2 vs `C2` Untextured HD -> Remesh vs `C3` HD -> Blender decimate & bake), and reference credit estimate before any paid call.

### Stage 1 — 2D Orthographic Views & Visual Gate
Never prompt Tripo blind from text for Tsuma architecture.
1. Pull the exact **numbered map cutout** (`#001`–`#305`) and real-world dimensions from `tsuma_asset_catalog.json`.
2. Generate matched orthographic elevations (`front`, `back`, `left`, `right`) on a **solid neutral light-grey backdrop** with **flat diffused studio lighting** and zero water/terrain/trees/ground shadows.
   - Keep separable or moving parts out of the monolithic pass (e.g., generate `#013`'s waterwheel separately from the bridge structure; generate boats separately from loose cargo).
3. **Mandatory visual gate (`read_file`):** Verify consistent height, span, arch curve, railings, and left/right symmetry across all 4 views, and confirm each view's pixels match its Tripo direction slot before uploading.

### Stage 2 — Untextured High-Quality Geometry First (Phase 2A: Track C Clay)
We build **untextured high-quality geometry first** so silhouette, proportion, and scale are judged cleanly without texture noise, AND so we preserve Tripo's cheapest/cleanest retopology path:

- **Default Sub-Path (`C2` — Untextured HD `v3.1` -> `tripo_remesh_model`):**
  1. Upload approved views via `tripo_create_image_upload_grant` + HTTP/2 `PUT` (re-upload any Tripo-generated multiview images first).
  2. Call `tripo_multiview_to_model` with `family: "hd"`, `model_version: "v3.1-20260211"`, `texture: false`, `geometry_quality: "standard"` (`15` ref credits) or `"detailed"` (`30` ref credits total). **Omit** `pbr`, `texture_quality`, and `delight` completely when `texture: false`.
  3. Inspect raw clay form (Blender 4-angle sheet + in-Tsuma placement).
  4. Once clay form is approved, run **`tripo_remesh_model`** **WHILE STILL UNTEXTURED & UNSEGMENTED** *(hard Tripo lock: rejects textured, segmented, or rigged models; `5` ref credits tris / `10` quads)* with explicit `face_limit` (`2.5k–6k` tris small props/piers, `6k–14k` tris bridges/gates/boats, `12k–25k` hero landmarks).
- **Symmetry Sub-Path (`C1` — Direct Smart Mesh P2 `Nexus-v2.0-20260801`):**
  - Use when strict bilateral `symmetry: true` is worth the higher base cost (`100` ref credits on paid plans). Always pass explicit `face_limit` (omitting it falls back to 500 faces!) and `quad: false` (rigid) or `true` (editable).
- **HD Bake Sub-Path (`C3` — HD Master -> Blender Decimate & Bake):**
  - Use for ornate multi-part heroes or modular kits needing exact Blender snap seams (`D-PIER-1`, `D-QUAY-1`, `WALL-KIT`, `HOUSE-KIT`).

### Stage 3 & Stage 4 — Headless Blender Cleanup, Automated GLB Audit & 4-Angle Clay Review Sheet
1. Download `model_url` from `tripo_get_model_asset` via HTTP/2 `curl` (no `tripo_export_model` needed for GLB). Decode `_meshopt.glb` via `gltf-transform copy`/`dequantize` if Blender or `flutter_scene` rejects Meshopt/quantized extensions.
2. Clear parent transforms (`CLEAR_KEEP_TRANSFORM`, assert `det > 0`), align `+Z` forward / `+Y` up in glTF, scale to exact spec meters, and place pivot at bottom-center / bridge abutment centerline (`min_y ≈ 0`).
3. Strip floating shards and interior junk, merge by distance, verify outward normals, apply smooth shading + `WEIGHTED_NORMAL` (`weight = 50`, `keep_sharp = True`), extend bridge abutments/pier pilings cleanly below ground/waterline, and assign a clean neutral matte clay material for Phase 2A review.
4. Run automated GLB audit (triangle count, bounding box in meters, `extensionsRequired`) and render a **4-angle Blender review sheet** (`front`, `back`, `3/4 left`, `3/4 right`) inspected via `read_file`.

### Stage 5 — `flutter_scene` Engine Import, Live Metal GPU Verification & Phase 2B Texturing
1. Mount the clean clay `.glb` in `assets/models/tsuma/` at the exact `(u, v, yaw)` in `tsuma_city_plan.dart`.
2. Run `flutter analyze`, `flutter test`, and macOS Metal capture confirming `coplanarOverlapCount == 0` and `depthConflictCount == 0`. Inspect live GPU captures via `read_file` side-by-side against the map cutout and Akodo Masako (`1.85 m`).
3. **Phase 2B (After Clay Sign-Off):** Run `tripo_texture_model` on the remeshed `source_model_id` with **`delight: true`** (OFF by default!) + `texture_quality: "standard"` (2K, `10` ref credits) or `"detailed"` (4K, `20` ref credits) + `tripo_generate_pbr` (`5` ref credits). Check OpenGL Normal-Y orientation in `flutter_scene`, patch localized flaws with **Magic Brush (Camera Locked)**, and verify raw un-graded colors in Daylight and Blue-Hour Night before any Blender grading.

---

## 2. Master Build Order & Archetype Deduplication Plan (305 Map Placements -> ~78 Unique Models)

Instead of generating 305 separate meshes, repeated architectural forms share a curated **Master Archetype** (scaled/mirrored/varied cleanly in Blender) while signature landmarks get bespoke hero sculpts.

| Build Order | Group | Map Placements | Planned Unique Models | Default Tripo Path | Target Face Budget | Status |
| --- | --- | ---: | ---: | --- | --- | --- |
| **1** | **G01 — Open Bridges (No Roofs)** (`#001`–`#008`) | 8 | **3 archetypes** (1 monolithic v2 + 5 modular components) | Path B (`HD v3.1` -> `Remesh` -> Delit PBR + Blender assembly) | 12k–44k tris | **Verified & committed (8/8 live in Metal)** |
| **2** | **G02 — Covered Bridges & Waterwheel** (`#009`–`#013`) | 5 | **4 enclosed archetypes** (+ 3 archived open-pavilion variants; 15 modular components) | Path B (`HD v3.1` -> `Remesh` -> 2K Delit PBR + Blender assembly) | 55k–88k tris | **Verified (13/13 Tsuma bridges live in Metal; 4 enclosed archetypes + 3 kept open-pavilion variants)** |
| **3** | **G03 — Docks, Wooden Piers & Stone Quays** (`#014`–`#024`) | 11 | **3 modular kits (6 GLBs)** | Path B + Blender normalization (`22°` + Face-Area `WN`) | 3.5k–5.5k tris/module | Verified (11/11 Live) |
| **4** | **G04 — River & Harbor Boats** (`#025`–`#031`) | 7 | **5 craft GLBs (3 Tripo masters + 2 Blender sail/hull variants)** | Path B (`HD v3.1` -> `Remesh` -> `2K Delit PBR`) + Blender sail/hull variants | 5.5k–10k tris | **Verified (7/7 Live)** |
| **5** | **G05 — Torii, Estate Gates & City Gates** (`#032`–`#048`) | 17 | **8 gate GLBs (6 Tripo masters + 2 Blender variants)** | Path B (`HD v3.1` -> `Remesh` -> `2K Delit PBR`) + Blender variants | 5k–14k tris | **Verified (17/17 Live)** |
| **6** | **G06 — Monuments, Wells, Koi Pond & Skybridge** (`#049`–`#061`) | 13 | **6 accent props** | Path B / Path A (`P2 symmetry`) | 2.5k–8k tris | Queued |
| **7** | **G07 — Compound Walls, Sanctuary Terrace & Academy Boardwalk** (`#062`–`#068`) | 7 | **4 continuous architectural styles in pure Dart** (`lib/shukuba/world/tsuma_wall_chain.dart`, 9 shadow-static 2K PBR buckets, 0 GLBs) | Headless Blender 5.3.0 look-dev (`prototype_g07_v2_compare.py`) + pure-Dart smooth terrain-following horizontal-curve & vertical-elevation-sweep `GeometryBuilder` (`steppedFlights: false` default, `steppedFlights: true` preserved for explicit exceptions) | `137.7k` tris total (`7` smooth runs / `~723.3 m`) | **Verified (`7/7` Runs, `~723.3 m` Live)** |
| **8** | **G08 — Sacred Sanctuaries** (`#069`–`#075`) | 7 | **5 sacred heroes** + **17 wall-top kit GLBs** | Hybrid Blender 4-Layer + Path B Tripo Props / 17-Shape Kit | 14k–55.6k tris | **In Progress — Amaterasu Retaining Walls, 17-Shape Wall-Top Kit & A-16 (#069) 3-Story Central Sun Rotunda Live (`60/305` verified); 3/7 G08 items done (`#069`–`#071`), 4 remaining (`#072`–`#075`)** |
| **9** | **G09 — Hero Landmarks, Inns, Estates & Pagodas** (`#076`–`#113`) | 38 | **~24 hero landmarks** | Path B + Blender cutaway pass | 12k–25k tris | **1/38 done (`#091` SE Keep), 37 queued** |
| **10** | **G10 — Houses, Machiya, Wings & Warehouses** (`#114`–`#305`) | 192 | **~18 modular kit variants** | Path B + Blender cutaway kit | 6k–12k tris | **1/192 done (`#277` SW Gatehouse), 191 queued** |
| | **TOTAL** | **305** | **~74 unique assets** | | | |

---

## 3. Completed Waves Detail: G01, G02, G03, G04, G05 & G07

### G01 — Open Bridges (No Roofs) — 8 Placements, 3 Archetypes (Verified & Committed, 8/8 Live)
Verified 2D concept art and orthographic views for all committed Tsuma assets (heroes, flora/rocks, and verified bridge archetypes/components) are archived alongside models in `assets/concept_art/` (excluded from runtime app bundles by `pubspec.yaml` and `hook/build.dart`).
1. **`B-OPEN-1` — Ceremonial Stone-Deck Entry Arch Bridge (`tsuma_001_bridge_gate_of_tsuma.glb`, v2 4K PBR, 12k tris)** (`#001` master, reused for `#006`, `#007`):
   - `#001` **Gate of Tsuma Bridge** (`31.8 m × 6.2 m`) — polished v2 with joined dressed-stone ashlar parapet panels, smooth angle-split normals, and sealed deck seam (`v1` backed up in `tools/asset_pipeline/work/tsuma_001_bridge_v1_backup.glb`).
   - `#006` **Gate of Horizons Bridge** (`28.1 m × 5.8 m`) & `#007` **Gate of Duels Bridge** (`26.0 m × 6.2 m`).
2. **`B-OPEN-2` — Componentized Edo Timber Canal Arch Bridge (`tsuma_002_bridge_canal_arch.glb`, 3 shared 2K PBR materials, 44k tris)** (`#002` master, reused for `#003`, `#004`, `#005`):
   - Assembled in headless Blender from 3 standalone Tripo components: **`B2-A`** (Coursed Edo Stone Bank Abutment Pier, `4k` tris, reused `2x`), **`B2-B`** (Rail-Free Arched Cedar Canal Deck & ribs, `7k` tris), and **`B2-C`** (Modular `4.2 m` Open *Ran-Kan* Timber Railing Bay with *giboshi* finials, `3.5k` tris, Z-sheared `5` bays/side with plumb vertical posts and trimmed interior end posts).
   - Mounted on `#002` **Shrine Upper Moat Bridge**, `#003` **Shrine Lower Moat Bridge**, `#004` **Central Arched Bridge**, and `#005` **Little Khanbulak Bridge**.
3. **`B-OPEN-3` — Componentized Low Harbor Timber Footbridge (`tsuma_008_bridge_harbor_footbridge.glb`, 3 shared 2K PBR materials, 31.8k tris)** (`#008`):
   - Assembled in headless Blender from 3 standalone Tripo components: **`B2-A`** (reused stone bank abutments, `2x`), **`B3-A`** (Rail-Free Low Harbor Timber Plank Trestle Deck & X-Braced Pilings, `7k` tris), and **`B3-B`** (Modular `4.5 m` Harbor Guardrail & Iron-Capped Mooring Bollard Bay with rope coil, `2.5k` tris, arrayed `5` bays/side).
   - Mounted on `#008` **East Inner Basin Mid Bridge** (`25.9 m × 5.2 m`).

### G02 — Covered Bridges (With Roofs & Waterwheel) — 5 Placements, 4 Enclosed Archetypes + 3 Open-Pavilion Variants (Verified, 13/13 Tsuma Map Bridges Live in Metal)
Assembled in headless Blender 5.3.0 from **15 sculpted 2K Delit PBR modular Tripo components** (**11 enclosed primary components:** `C1-S`, `C1-A-E`, `C1-B-E`, `C2-P`, `C2-A-E`, `C2-E v2`, `C3-A v2`, `C3-B v2`, `C4-A`, `C4-B-E`, `C4-W`; plus **4 kept open-pavilion variant components:** `C1-A`, `C1-B`, `C2-A`, `C4-B`). Every assembled bridge enforces the permanent **`22°` auto-smooth + Face-Area `WEIGHTED_NORMAL` + flat-deck loop-normal assertion (`dot >= 0.995`)** and strictly shared PBR materials (`3`–`4` per bridge):
1. **`B-COV-1` Enclosed — Twin Tiered-Roof Covered Bridge (`assets/models/tsuma_009_bridge_twin_covered.glb`, 4 shared 2K PBR materials, 88.4k tris)** (`#009` & `#010`):
   - `#009` **SW Twin Upper Covered Bridge** (`25.7 m × 5.5 m`) & `#010` **SW Twin Lower Covered Bridge** (`26.5 m × 5.5 m`) — assembled from **`C1-S`** (Deep-Arch Cedar Truss & Granite Substructure) + **`C1-A-E`** (Enclosed Central *Irimoya* Bridge-House) + `2x` **`C1-B-E`** (Enclosed Flanking Bridge-House Wings) + `4x` **`C2-P`** (Solid Gap-Free Granite & Cedar Parapets) + gentle 4-step running-bond dressed-granite approach stairs (`8 mm` rainwater pitch, sloped curbs, battered plinths).
2. **`B-COV-2` Enclosed — Grand Central Covered Crane Bridge (`assets/models/tsuma_011_bridge_central_covered.glb`, 4 shared 2K PBR materials, 69.2k tris)** (`#011`):
   - `#011` **Central Covered Bridge** (`26.0 m × 6.2 m`) — assembled from **`C1-S`** + **`C2-A-E`** (Enclosed Grand Crane *Karahafu* Bridge-House) + `4x` **`C2-P`** + `2x` **`C2-E v2`** (Modest Flared Granite Approach Stairs with recessed curved-contour foundation plinths).
3. **`B-COV-3` Enclosed — East Gorge Wide-Arch Covered Bridge (`assets/models/tsuma_012_bridge_east_covered_arch.glb`, 3 shared 2K PBR materials, 55.0k tris)** (`#012`):
   - `#012` **East Covered Arch Bridge** (`27.0 m × 6.4 m`) — assembled from **`C3-A v2`** (Wide Semicircular Stone Gorge Arch Substructure) + **`C3-B v2`** (Tall 5-Bay Enclosed Bridge-House Gallery, `6.85 m` ridge for generous walkthrough portal clearance) + `4x` **`C2-P`** solid approach parapets.
4. **`B-COV-4` Enclosed — Harbor Covered Waterwheel Mill Bridge (`assets/models/tsuma_013_bridge_waterwheel.glb`, 4 shared 2K PBR materials, 60.0k tris)** (`#013`):
   - `#013` **Covered Waterwheel Bridge** (`30.5 m × 7.2 m`) — assembled from **`C4-A`** (Heavy Multi-Pier Harbor Stone & Timber Substructure) + **`C4-B-E`** (Enclosed 2-Story Mill-House) + `2x` **`C2-P`** (NW approach parapets) + **`C4-W`** (Standalone `6.2 m` Timber Waterwheel mounted on the **SE end gable face facing outward**, anchored via a beveled horizontal cedar drive shaft with its bottom third dipping cleanly into open harbor water).
5. **Archived Open-Pavilion Option A+ Variants (`tools/asset_pipeline/work/variants_g02/`, excluded from runtime app bundle):**
   - `tsuma_009_bridge_twin_open_variant.glb` (`C1-S + C1-A + 2x C1-B + 4x C2-P`), `tsuma_011_bridge_central_open_variant.glb` (`C1-S + C2-A + 4x C2-P + 2x C2-E`), and `tsuma_013_bridge_waterwheel_open_variant.glb` (`C4-A + C4-B + C4-W + 2x C2-P`).
   - Verified G02 aligned orthographic concept art archived in `assets/concept_art/g02_covered_bridges/` (`60` PNGs).

#### Future Craftsmanship Backlog Notes (from Jason — Post-G02 Polish)
1. **Real interior visibility behind windows:** Give *koshi* lattice windows and open shutters real recessed interior depth/rooms visible inside the bridge-house rather than shallow exterior cutouts.
2. **Wider interior corridor space inside covered bridges:** Keep enclosed bridge walls strictly on the exterior perimeter so the walkable interior corridor feels spacious left-to-right rather than narrowed by thick inner tunnel walls.

### G03 — Docks, Wooden Piers & Stone Quays — 11 Placements, 3 Modular Kits / 6 Compact GLBs (Verified, 11/11 Live in Metal)
Normalized in headless Blender 5.3.0 (`tools/asset_pipeline/assemble_g03_docks_quays.py`) from **6 sculpted 2K Delit PBR modular Tripo components** (`4.85–12.35 MB` each, `38.13 MB` combined, automated flat-deck loop-normal assertion `min_dot = 1.00000` across all 6 GLBs). Verified live across **all `34/34` Tsuma Metal presets** (`shukuba_cap_g03_v5`: `allPassed: true`, `coplanarOverlapCount == 0`, `depthConflictCount == 0`) with all `21/21` map spans (`13` bridges + `8` piers) and all `3/3` stone seawalls replaced:
1. **`D-PIER-1` — Heavy Timber Harbor Wharf Pier Kit** (`#014`, `#015`, `#017`, `#018`, `#019`, `#020`):
   - **`D1-A` (`assets/models/tsuma_014_pier_wharf_span.glb`, `4.86 MB`, `4,996` tris, `8.0 × 3.2 × 3.80 m`, `deck_z = 3.800 m`):** Rail-free heavy dark weathered cedar plank wharf span on 3 pairs of mossy X-braced pilings with forged black iron edge straps and flush modular ends.
   - **`D1-B` (`assets/models/tsuma_014_pier_wharf_head.glb`, `12.35 MB`, `4,726` tris, `2` mats, `3.6 × 3.6 × 4.55 m`, `deck_z = 3.769 m`):** Square heavy mooring pier-head & T/L junction hub (`+3 cm` proud deck for zero z-fighting) with color-matched weathered cedar matching `D1-A` seamlessly, a watertight sculpted `3.40 × 3.40 m` inlaid `D1-A` cedar plank cap with vertical perimeter fascia skirt, 4 iron-banded corner bollards, coiled tan hemp mooring ropes, beveled bumper skirting, and mossy X-braced corner pilings. Joins `#014+#015` Pagoda Peninsula T-pier, `#017+#018` East Dogleg elbow, and caps the harbor tips of `#015`, `#017`, `#018`, `#019`, and `#020`.
2. **`D-PIER-2` — Rustic Riverside Skiff Landing Jetty** (`#016`, `#021`):
   - **`D2-A` (`assets/models/tsuma_016_pier_rustic_jetty.glb`, `4.85 MB`, `5,500` tris, `11.6 × 3.1 × 3.80 m`, `deck_z = 2.986 m`):** Standalone weathered driftwood-brown cedar skiff jetty with hand-hewn mossy pilings, notched stringers, and 4 low rope-lashed end mooring posts. Live on `#016` North Harbor Torii Pier (aligned parallel to `seawall_north_harbor_quay` `s1_b0` directly below the centered vermilion Torii gate and bridged to Step 2 via a waterward-aligned cedar stair-landing apron) and `#021` SW Outer Bank Skiff Dock (grounded `1.45 m` SW onto the dry riverbank sand at `deckY = 0.62 m` with zero water visible beneath its landward edge).
3. **`D-QUAY-1` — Coursed Edo Stone Quay Retaining Seawall Kit** (`#022`, `#023`, `#024`):
   - **`D3-A` (`assets/models/tsuma_022_quay_wall_segment.glb`, `5.93 MB`, `4,500` tris, `8.0 × 2.0 × 3.20 m`, `coping_z = 3.200 m`):** Battered coursed warm buff-grey Edo dressed-granite *ishigaki* retaining wall with mossy lower tidal staining and 4 vertical dark-cedar fender pilings iron-strapped along the waterward face.
   - **`D3-B` (`assets/models/tsuma_022_quay_corner_bastion.glb`, `5.14 MB`, `3,500` tris, `2.6 × 2.6 × 3.45 m`, `coping_z = 3.450 m`):** Interlocked *sangi-zumi* granite corner bastion pier (`+14 cm` proud chamfered capstone, waterward forged-iron mooring ring) joining all `11` polyline vertices of `#022`, `#023`, and `#024` cleanly with zero miter gaps or overlaps.
   - **`D3-C` (`assets/models/tsuma_022_quay_water_steps.glb`, `4.99 MB`, `5,500` tris, `8.0 × 2.4 × 3.75 m`, `coping_z = 3.129 m`):** Recessed 6-step flat-tread granite *kawa-kaidan* water-steps descending into the harbor between battered granite cheeks with 2 iron-banded cedar shoulder posts, placed at `7` bays across `#022`, `#023`, and `#024`: `3` open-water boat landings + `4` flush stair-connected pier access bays (`#014+#015` at `s1_b0`, `#016` Torii Skiff Jetty at `s1_b0`, `#017+#018` East Dogleg gangway at `s2_b1`, and `#020` East Inner Wharf gangway at `s0_b1`).
   - Verified G03 aligned orthographic concept art archived in `assets/concept_art/g03_docks_and_quays/components/` (`24` PNGs).

#### Future Craftsmanship Backlog Notes (from Jason — Post-G03 Polish)
1. **Tighten `D1-A ↔ D1-B` pier joint seams:** Close the thin ~10 cm water gap between `D1-A` wharf spans and `D1-B` junction/mooring hubs (reducing `hubHalf` / end trim while keeping `+3 cm` vertical separation for zero z-fighting).
2. **Close angled `D3-A ↔ D3-B` quay bastion corner seams:** Tuck `D3-A` seawall ends slightly deeper into `D3-B` bastions (or adjust per-bend corner trim) so angled polyline bends show zero wedge gap.
3. **Curved docks & continuous long riverbank wharves:** Add curved wooden wharf segments and longer continuous riverbank dock strips (such as along the East Inner Harbor and South Dockland banks in the Rokugan map reference).

### G04 — River & Harbor Boats — 7 Placements, 5 Distinct Craft GLBs (Verified, 7/7 Live in Metal)
Normalized in headless Blender 5.3.0 (`tools/asset_pipeline/assemble_g04_boats.py`) from **3 bespoke Tripo HD v3.1 + Remesh + 2K Delit PBR craft masters** (`~105` reference credits total, `0` retries) plus **2 zero-credit Blender sail-and-hull variants** (`5` distinct craft GLBs, `33.17 MB` combined, `1` shared 2K PBR material per GLB, `22°` auto-smooth + Face-Area `WEIGHTED_NORMAL`, `bad_normals == 0`, waterline pivot at `Z = 0` with submerged keel/rudder depth `-0.42 m` to `-1.05 m`). All `7/7` boats are hooked into live harbor wave heave/roll (`_vesselRigs`, `shadowStatic: false`) in `lib/shukuba/world/edo_world_driver.dart` and verified live across **all `38/38` Tsuma Metal presets** (`shukuba_cap_g04_v2`: `allPassed: true`, `coplanarOverlapCount == 0`, `depthConflictCount == 0`):
1. **`B1-SKIFF` — Open *Wasen* River Skiff** (`assets/models/tsuma_025_boat_river_skiff.glb`, `5.21 MB` / `5,458,640 B`, `5,500` tris, `8.00 × 2.20 × 1.90 m`, `z = [-0.42, 1.48]`):
   - Sleek dark-cedar double-ended river skiff with upturned bow, sculling *ro* stern oar, wooden cargo crates, and burlap rice sacks. Live on **`#025` West River Skiff** (`8.0 × 2.0 m`) and scaled to **`#029` East Pier Skiff** (`7.0 × 1.9 m`, tucked beside `#017` East Dogleg Pier).
2. **`B2-MERCHANT` — Crane Indigo-Slate Twin-Sail Merchant** (`assets/models/tsuma_027_boat_merchant_sail.glb`, `4.72 MB` / `4,948,128 B`, `8,000` tris, `13.50 × 3.50 × 10.80 m`, `z = [-0.85, 9.95]`):
   - Curved-hull harbor merchant with twin bamboo-battened indigo-slate lug sails, deck cargo barrels, lashed white rice bales, central cargo hatch, and submerged rudder. Live on **`#027` Central Merchant Sail** (`13.5 × 3.4 m`, open central harbor channel) and scaled to **`#026` Peninsula South Sailer** (`10.5 × 2.6 m`, moored cleanly along the open waterward south berth of `#015` Pagoda Peninsula T-Pier).
3. **`B2-R-ESTUARY` — SW Estuary Broad-Billow Russet-Terracotta Sailer** (`assets/models/tsuma_030_boat_estuary_sail.glb`, `8.55 MB` / `8,969,136 B`, `8,000` tris, `16.85 × 4.30 × 11.40 m`, `z = [-0.95, 10.45]`, zero-credit Blender variant):
   - Larger open-water estuary trader with broadened sail chord (`+11%`), deeper wind belly (`+0.52 m`), and weathered russet-terracotta bamboo-battened sails contrasting strongly against the Crane blue harbor palette. Live on **`#030` SW Estuary Sail** (`16.0 × 3.8 m`).
4. **`B2-L-LIGHTER` — East Inner Basin Reefed Cream-Hemp Cargo Lighter** (`assets/models/tsuma_031_boat_harbor_lighter.glb`, `8.61 MB` / `9,032,432 B`, `8,000` tris, `11.00 × 3.10 × 6.00 m`, `z = [-0.75, 5.25]`, zero-credit Blender variant):
   - Compact dockside cargo lighter with `52%`-reefed warm cream-hemp battened sails lowered for berthing clearance. Live on **`#031` East Inner Basin** (`11.0 × 2.8 m`, moored cleanly alongside `#020` East Inner Harbor North Wharf).
5. **`B3-BARGE` — Noble Crane Covered *Yakatabune* Pleasure Barge** (`assets/models/tsuma_028_boat_covered_barge.glb`, `6.07 MB` / `6,369,124 B`, `10,000` tris, `26.00 × 6.20 × 6.60 m`, `z = [-1.05, 5.55]`):
   - Grand `26 m` noble river barge with twin-beam upturned prow (facing WSW toward the harbor mouth, matching the Tsuma map 1:1), full-length enclosed cabin with Crane blue-slate *kawara* tile roof, *koshi* lattice shutters, warm hanging paper eaves lanterns, and trailing stern rudder. Live on **`#028` South Covered Barge** (`26.0 × 5.4 m`).
   - Verified G04 aligned orthographic concept art archived in `assets/concept_art/g04_boats/components/` (`12` PNGs).
   - Public review gallery: https://scratch.binaryloom.io/tsuma-g04-boats/

#### Future Craftsmanship Backlog Notes (from Jason — Post-G04 Polish)
1. **Declutter deck cargo & crew the boats:** Remove some of the bags/boxes from the boat decks and populate them with boatmen/passengers once Tsuma character/NPC passes are ready.

### G05 — Torii, Estate Gates & City Gates — 17 Placements, 8 Distinct Gate GLBs (Verified, 17/17 Live in Metal)
Normalized in headless Blender 5.3.0 (`tools/asset_pipeline/assemble_g05_gates.py`) from **6 bespoke Tripo HD v3.1 + Remesh + 2K Delit PBR gate masters** (`~210` reference credits total, `0` retries) plus **2 zero-credit Blender material-and-scale variants** (`8` distinct gate GLBs, `56.75 MB` combined, `1` shared 2K PBR material per GLB, `22°` auto-smooth + Face-Area `WEIGHTED_NORMAL`, `bad_normals == 0`, vertical-only stone pier skirts extending `-1.20 m` below grade while keeping all central archways completely open). All `17/17` gates are live across Tsuma in `lib/shukuba/world/tsuma_city_plan.dart` and verified across **all `47/47` Tsuma Metal presets** (`shukuba_cap_g05_v5`: `allPassed: true`, `coplanarOverlapCount == 0`, `depthConflictCount == 0`):
1. **`G1-A` — Crane Stone-Pillar Shimenawa Torii** (`assets/models/tsuma_032_torii_amaterasu.glb`, `5.26 MB` / `5,512,336 B`, `5,016` tris, `6.40 × 1.35 × 6.20 m` above grade):
   - Weathered silver-hinoki sacred *myojin* torii with charcoal-slate *kasagi* cap, stone base collars, and rope *shimenawa* medallion plaque. Live along the **Temple to Amaterasu ascending colonnade (`#032`–`#035`)** and **East Torii approach (`#036`, `6.0 × 5.8 m`)**.
2. **`G1-B` — Vermilion Cinnabar Torii Variant** (`assets/models/tsuma_038_torii_vermilion.glb`, `8.39 MB` / `8,800,760 B`, `5,016` tris, `5.80 × 1.25 × 5.60 m` above grade, zero-credit Blender variant):
   - Weathered Edo cinnabar-vermilion pillars and beam cleanly meeting dark granite pedestal collars with a charcoal-slate *kasagi* top beam. Live on **`#037` Shrine of Fortunes Torii** (nudged onto the flat paved shrine terrace clear of the moat lip) and **`#038` North Harbor Waterfront Torii** (`5.8 × 5.2 m`) directly overlooking `#016` North Harbor Torii Skiff Jetty and `#023` seawall stairs.
3. **`G2` — Gate of Tsuma Two-Tier Fortified Portal** (`assets/models/tsuma_046_gate_of_tsuma.glb`, `7.07 MB` / `7,412,380 B`, `13,807` tris, `22.00 × 8.80 × 8.60 m` above grade):
   - Flagship `22 m` western city entrance *yagura* gatehouse with *irimoya* Crane blue-*kawara* tiled main roof, overhanging flanking timber guardhouse wings, warm eaves *chochin* lanterns, coursed granite foundation bases, and open road archway. Mounted cleanly at **`#046` Gate of Tsuma Portal** right behind `#001` Gate of Tsuma Bridge and Akodo Masako (`1.85 m`).
4. **`G3` — Gorge Stone-Bastion Yagura Watch-Gate** (`assets/models/tsuma_047_gate_gorge_watch.glb`, `6.86 MB` / `7,197,528 B`, `12,064` tris, `12.00 × 6.00 × 9.20 m` above grade):
   - Tall `9.2 m` fortified bridgehead portal with heavy battered tan *ishigaki* stone wing piers, whitewashed timber upper watch gallery, and heavy plank gateway doors. Live on **`#047` Gate of Horizons Portal** (`12.0 × 5.2 × 8.2 m`) and **`#048` Gate of Duels Portal** (`12.0 × 5.0 × 8.8 m`), with `gate_of_duels_flank_n` tucked north for clean approach road clearance.
5. **`G4-A` — Noble Estate Nagayamon Long-Gatehouse** (`assets/models/tsuma_040_gate_estate_nagayamon.glb`, `6.63 MB` / `6,954,376 B`, `12,016` tris, `16.50 × 7.60 × 7.40 m` above grade):
   - Aristocratic compound *nagayamon* long-gatehouse with Crane blue-*kawara* hip-and-gable roof, timber *namako*/wainscot skirting over stone base plinths, slatted lattice guard windows, and paired entry lanterns. Live on **`#040` Town Magistrate's Main Gate** (`16.5 × 7.6 × 7.4 m`) and **`#041` Kakita SE Estate Gate** (`13.8 × 7.4 m`).
6. **`G4-B` — House of the Red Lotus Plum-Slate Nagayamon** (`assets/models/tsuma_042_gate_red_lotus.glb`, `10.57 MB` / `11,079,436 B`, `12,016` tris, `17.00 × 6.60 × 6.80 m` above grade, zero-credit Blender variant):
   - Distinct plum-charcoal *kawara* roof tiles and deep burgundy-lacquered structural timber distinguishing **`#042` House of the Red Lotus South Gate** across the southern avenue.
7. **`G5` — Walled-Compound Yakuimon Courtyard Gate** (`assets/models/tsuma_043_gate_compound_yakuimon.glb`, `6.21 MB` / `6,511,884 B`, `8,546` tris, `9.50 × 5.40 × 6.80 m` above grade):
   - Ornate single-bay *yakuimon* estate gate with sweeping Crane blue-*kawara* tiled roof, plastered flanking wing walls, and timber portal. Live on **`#043` Kakita Academy West Gate** (aligned cleanly to the paved avenue), **`#044` Kakita Academy South Gate**, and **`#045` SE Docks Warehouse Compound Gate**.
8. **`G6` — Open-Timber Lane Kabukimon Gate** (`assets/models/tsuma_039_gate_kabukimon_lane.glb`, `5.76 MB` / `6,035,452 B`, `6,016` tris, `5.80 × 2.60 × 5.00 m` above grade):
   - Delicate slender dark-cedar pedestrian lane gate with narrow blue-*kawara* lintel roof, twin warm inscribed lanterns, and stone pillar shoes. Live on **`#039` West Inner Lane Gate** just inside the Gate of Tsuma ward.
- Verified G05 aligned orthographic concept art archived in `assets/concept_art/g05_gates/components/` (`24` PNGs).
- Public review gallery: https://scratch.binaryloom.io/tsuma-g05-gates/

### G07 — Compound Walls, Sanctuary Terrace & Academy Boardwalk — 7 Smooth Runs (`723.3 m`), 4 Continuous Architectural Styles in Pure Dart (Verified, 7/7 Live in Metal)
Redesigned in G07 v2 as **smooth terrain-following continuous horizontal curves and vertical elevation sweeps** (`steppedFlights: false` default, while retaining `steppedFlights: true` for future explicit *dan-chigai* exceptions) inside [`tsuma_wall_chain.dart`](../lib/shukuba/world/tsuma_wall_chain.dart) + unit tests [`tsuma_wall_chain_test.dart`](../test/shukuba/tsuma_wall_chain_test.dart). Batched across **9 shadow-static `GeometryBuilder` PBR buckets** (`288,876` verts / `137,696` tris across all `7` runs, `0` GLBs) with explicit `metallicFactor = 0` and 2K seamless albedo+normal textures (`ashlar_terrace_stone`, `harbor_planks`, `cedar_timber`, `shikkui_plaster`, `kawara_tile`). Validated via headless Blender 5.3.0 look-dev (`tools/asset_pipeline/prototype_g07_v2_compare.py`) and verified live across **all `51/51` Tsuma Metal presets** (`shukuba_cap_g07_v2d`: `allPassed: true`, `coplanarOverlapCount == 0`, `depthConflictCount == 0`):
1. **`Kit W1A` Kakita Estate Full *Shikkui* Plaster *Tsujibei* (`21.4 m` across `#063`–`#064`, `8,120` tris):**
   - Slim ~22 cm fine cut-ashlar curb (`-1.50 .. +0.24 m`), dark cedar sill, full-height cream *shikkui* plaster panels, tie beams, equal-bay *hashira* posts, exposed *taruki* rafters, 3D *marugawara* tiles, and valley-clipped corners. Live on **`#063` Kakita North Wall** (`12.2 m`, `4,556` tris) and **`#064` Kakita East Wall** (`9.2 m`, `3,564` tris).
2. **`Kit W1B` Magistrate's Wainscoted *Tsujibei* (`67.0 m` on `#062`, `26,658` tris):**
   - Same slim ~22 cm fine-ashlar curb and smoothly sweeping roofline, adding a short ~0.60 m charred-cedar battened *tate-ita* vertical wainscot below the *shikkui* upper register. Live on **`#062` Magistrate's West Garden** (`67.0 m`, `26,658` tris, bluff & pavilion cleared).
3. **`Kit W2` Temple to Amaterasu Elevated Fine-Ashlar Terrace (`190.6 m` across `#065`–`#066`, `80,298` tris):**
   - Towering `5.5–6.2 m` battered outer retaining escarpment in warm weathered fine-coursed castle ashlar (`ashlar_terrace_stone.png`) with solid dressed-granite *sangi-zumi* corner quoins, coping, and a recessed paved perimeter walkway meeting the flush upper sanctuary courtyard in `tsuma_terrain.dart`, crowned by a sleek *shikkui*-and-timber parapet pierced by centered barred *renji-koshi* windows. Live on **`#065` Amaterasu South Bastion** (`163.5 m`, `68,470` tris) and **`#066` Amaterasu West Bastion** (`27.1 m`, `11,828` tris).
4. **`Kit B3` Kakita Dueling Academy Curved Piling Boardwalk (`444.3 m` across `#067`–`#068`, `22,620` tris):**
   - Continuous `2.8 m`-wide weathered timber plank promenade (`harbor_planks.png`) carried on marsh pilings, bolted X-braced bents, exterior *ran-kan* railings, iron-capped newels, rounded corners sweeping cleanly outside the west round tower and Academy buildings, and integrated open-head marsh access stairs. Live on **`#067` Academy West-South Boardwalk** (`264.4 m`, `13,600` tris) and **`#068` Academy North-East Boardwalk** (`179.9 m`, `9,020` tris).
- Public review gallery: https://scratch.binaryloom.io/tsuma-g07-walls/

### G08 (In Progress) — Temple to Amaterasu Phase 1 & 2 (Retaining Walls + 17-Shape Wall-Top Kit)
Two-level hillside retaining walls and the **17-shape wall-top kit (`tsuma_w1_01`..`tsuma_w2_06`)** are verified live across `54/54` Tsuma Metal presets (`coplanarOverlapCount == 0`, `depthConflictCount == 0`; v6 public review: https://scratch.binaryloom.io/tsuma-amaterasu-walls-v6/):
- **Done in Amaterasu precinct:** **`#069` Temple to Amaterasu 3-Story Central Sun Rotunda** (`assets/models/tsuma_069_amaterasu_sun_rotunda.glb`, 4-layer cutaway compatible with `I` Interiors toggle, `55,624` tris, `10.25 MB`, `36.5 m` diameter × `16.0 m` oculus crown / `26.2 m` orb peak — taller than Colossal Torii `#7`, twin equal SW arched doors facing the 7-torii staircase, unbroken 360° triple-tiered *kawara* ring with ~57% open oculus, *Gejin* ambulatory & curved stairs, *Niwa* jade reflecting moat & bronze sunbeams, 3-story open *Honden* with Tripo *shinkyō* mirror, sun-fire orb finial, 4 granite *tōrō* & 8 bronze *tsuridōrō*); upgraded `#065` & `#066` bastions to 2K textured shikkui retaining walls + 17-shape wall-top kit; replaced `#070` West Cloister, `#071` NW Belfry Gate (lifted `10.90 m`), `#091` SE Keep (`W1-09`), `#277` SW Gatehouse (2-tier *yaguramon* `W1-05`), plus the 7-torii grand staircase (`#032`–`#035` + colonnade).
- **Remaining in G08:** `#072` **South Pavilion**, `#073` **East Hall**, auxiliary precinct annexes (`#275`–`#276`, `#278`–`#280`), then `#074`–`#075` (**Shrine to the Fortunes**).

#### Future Craftsmanship Backlog Notes (from Jason — Post-G07 & Cross-Cutting Ground-to-Structure Polish)
1. **Eliminate the razor-straight terrain-to-wall / terrain-to-building seam (5-layer grounding pass across walls, gates, and buildings):**
   - **Terrain contact-AO & soil/gravel footprint mask (`tsuma_terrain.dart` + `DecalNode`):** Bake a distance-to-footprint darkening (`25–40%` damp soil/moss contact shadow) within `0.4–1.0 m` of every wall polyline and building base in `tsuma_terrain.dart` (plus projected `DecalNode` aprons for dynamically placed structures).
   - **Height-above-ground moisture & moss gradient on lower masonry (`.fmat` / per-vertex ramp):** Darken albedo (`0.55–0.75×`), blend subtle cool moss/damp earth tint, and raise roughness across the bottom `0.00–0.45 m` above local `sampleGroundY(x, z)` so stonework visually absorbs ground dampness even on slopes.
   - **Architectural *inubashiri* drip-aprons & stone curbs on street/plaza edges:** Add narrow `0.35–0.65 m` gravel drip-strips, flagstone curbs, or rainwater drainage gutters along urban walls and building bases (matching *Shadow Tactics* street fronts in `st-03.jpg`).
   - **Automated seam-dressing scatter (`flora_scatter_builder.dart`):** Procedurally scatter low silhouette-breaking accents every `1.5–3.0 m` right across wall/building creases — sparse weed/grass tufts and mossy fieldstones on hillside/garden runs (`#062`, `#065`–`#068`), and pebbles/cobbles/props on urban street runs — to break up long straight CG knife-edge intersections.
   - **Tighter sunlit contact AO crease (`edo_look_driver.dart`):** Modestly increase `ambientOcclusionDirectLightAffect` (currently `0.08` -> test `0.22–0.32`) and fine-radius GTAO detail so sunlit ground-to-wall corners still hold a crisp 15–30 cm contact crease.
