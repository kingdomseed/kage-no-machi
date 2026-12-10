# Tsuma 2D Building Architecture Pipeline

This runbook drives quadrant-by-quadrant exterior and interior architectural upgrades (zero furniture yet) across all 238 buildings of Tsuma in hand-inked Sea Chart style.

## Quadrant Waves

- **Wave 0:** Waterwheel Mill Bridge SE-end parity (`bridge_waterwheel`).
- **Wave 1 (`q1` — NW Estates):** 26 buildings across Town Magistrate Estate & Kakita Estate (`magistrate_main_hall`, `magistrate_watchtower`, `kakita_main_hall`, `kakita_se_keep`, 5 garden structures, 17 estate wings, 6 compound yards).
- **Wave 2 (`q2` — Temple to Amaterasu):** 22 buildings (`temple_amaterasu_sun_rotunda`, gatehouses, flanking turrets, cloisters).
- **Wave 3 (`q3` — West Town):** 42 buildings (`gate_of_tsuma`, `red_lotus` compound halls, inns, west townhouses).
- **Wave 4 (`q4` — NE Shrine):** 22 buildings (`shrine_fortunes_sanctuary`, `shrine_east_priest_hall`, `gate_of_horizons`, tea pavilions).
- **Wave 5 (`q5` — Central West) & Wave 6 (`q6` — Central East):** 59 buildings (`poisoned_water_sake_house`, `laughing_carp_main_inn`, merchant shops, *machiya* rows).
- **Wave 7 (`q7` — East Academy):** 17 buildings (`kakita_dueling_academy`, *dojo* halls, sparring grounds).
- **Wave 8 (`q8` — South Harbor):** 50 buildings (`little_khanbulak`, *kura* harbor warehouses, dockside guildhalls).

## Per-Wave Multi-Pass Workflow

1. **Pass 1 — Reference Audit & Debate:** Inspect orthographic PNGs in `.worktrees/feat-tsuma-city/assets/concept_art/` and cutouts in `tools/asset_pipeline/work/concept_cutouts/` alongside `lib/tsuma_2d/data/quadrants/`. Run competing architects arguing WRONG versus RIGHT geometry for every landmark and compound yard.
2. **Pass 2 — Structural Implementation:** Encode the synthesized blueprint in `lib/tsuma_2d/data/tsuma_building_architecture.dart` (one bay grid driving both exterior elevations and interior cutaways) and render with `TsumaBuildingDetailRenderer`.
3. **Pass 3 — Render & Compose Review Sheets:**
   ```bash
   TSUMA_RENDER_OUT_DIR=/path/to/out \
   TSUMA_RENDER_QUADRANTS=q1 \
   TSUMA_RENDER_INTERIORS=true \
   TSUMA_RENDER_WATERWHEEL=true \
   TSUMA_RENDER_BUILDINGS=magistrate_main_hall,magistrate_watchtower,kakita_main_hall,kakita_se_keep \
   TSUMA_RENDER_TAG=wave1 \
   flutter test test/tsuma_2d/tsuma_quadrant_render_test.dart
   ```
   Compose multi-panel judge sheets:
   ```bash
   uv run --with pillow python3 tools/tsuma_2d_pipeline/compose_review_sheet.py \
     --mode hero --title "..." --out sheet.png --panel "Concept Front=..." ...
   ```
4. **Final Visual Judge Rubric (Pass/Fail per Panel):**
   1. Plinth & stair fidelity (courses, batter, stair location & cheek style).
   2. Bay rhythm, door/window/shoji/koshi/renji-mado accuracy.
   3. Story setbacks vs flush stacks and roof tier count/ridge/finials.
   4. Exterior vs interior structural consistency (poché cuts, partitions never crossing open windows, stair continuity, zero furniture).
   5. Sea Chart clarity (camera-yaw-aware cutaway wall height, legible *tatami*/cedar/flagstone/*doma* floors, yard walkways, zero seams/overlaps).
   6. Visual parity against 3D reference / orthographic front+left+cutout.
