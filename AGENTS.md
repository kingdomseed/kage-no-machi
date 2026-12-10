# Agent instructions for Kage no Machi

Read [docs/direction.md](docs/direction.md) and [docs/glossary.md](docs/glossary.md) before changing code, shaders, UI labels, or documentation. Keep both files updated whenever product direction or terminology changes.

## Model division of labor

Only Carbon, Argon, and Flash 3.8 are used in this workspace:

- **Carbon (`inherit` on Gemini 4 Carbon High):** Owns all visual art direction, 3D procedural geometry, `.fmat` and post-processing shaders, screenshot evaluation against `docs/references/shadow-tactics/`, UX design, deep research, and orchestration. Never delegate visual taste or complex 3D spatial work away from Carbon.
- **Argon (`pro` on Gemini 4 Argon High):** Assists with bounded systems plumbing, tests, and static or runtime verification. Carbon inspects every Argon diff and visually verifies rendered results.
- **Flash 3.8 (`flash`):** Performs fast search and file retrieval.

## Active scope

- Focus on **tactile Edo city building** and **pushing the painted diorama look** toward `docs/references/shadow-tactics/st-01.jpg` through `st-10.jpg`.
- Keep watchtowers, sightcones, and stealth mechanics parked out of the active HUD and gameplay loop until explicitly resumed in [docs/direction.md](docs/direction.md).
- **Zero procedural art assets (hard ban):** Never use procedural generation or procedural/sculpted hybrids for architectural art assets (walls, stonework, stairs, roofs, or buildings). All architectural art assets must be **100% Tripo-sculpted** from 4-view orthographic concept art to 2K delit PBR meshes, then curved or terrain-conformed in Blender as needed.
- Never modify `macos/Runner/DebugProfile.entitlements`.

## Mandatory verification

1. Run `flutter analyze` and `flutter test` to zero warnings and zero failures.
2. Run Tsuma macOS Metal captures only (`flutter run -d macos --enable-flutter-gpu --dart-define=SHUKUBA_REALM=tsuma --dart-define=SHUKUBA_CAPTURE_FILTER=<filter> --dart-define=SHUKUBA_CAPTURE_DIR=/tmp/tsuma_cap --dart-define=SHUKUBA_AUTO_EXIT=true`). Never run legacy Shukuba Valley or Minato-jō Metal captures.
3. Confirm `coplanarOverlapCount == 0` and `depthConflictCount == 0` across all presets in `summary.json`, and have Carbon visually inspect the captured PNGs directly against `docs/references/shadow-tactics/`.
