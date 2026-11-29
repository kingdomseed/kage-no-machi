---
status: accepted
---

# 0001 — Build Tsuma land-first with Tripo-generated 3D assets

We are moving *Kage no Machi*'s flagship focus from its procedural Edo technical demos (Shukuba Valley and Minato-jō, which will eventually be retired) to a map-faithful 3D recreation of **Tsuma** (`Beginner_Game_Map_Tsuma.pdf`). Rather than extending custom procedural Blender models, every 3D asset in Tsuma—including buildings, gates, bridges, walls, docks, boats, props, interior furniture, animated characters, trees, and rocks—will be generated fresh in Tripo from Tsuma-specific Midjourney references, leaving only the terrain heightfield and water shaders engine-rendered and restricting Blender to specialized tasks (cutaway hollowing/assembly, scale and pivot normalization, precision joints, NLA skeletal animation merges, and approved post-review material adjustments).

## Land-first canvas & empirical scale

Before generating buildings, we craft the bare playable Tsuma land (northern mountains, terraced ridges, northeast rocky knoll, branching river delta, islands, and southern harbor mouth) so opening the empty map reads like a SimCity/Anno terrain map directly matching `Beginner_Game_Map_Tsuma.pdf`. World scale and relative feature proportions are derived by slicing and measuring the high-resolution PDF map rather than assuming an upfront meter box.

## Verification & quality gates

1. **Map-tile self-verification:** Every land feature, structure, bridge, tree, rock, and section layout must be compared side by side against the exact cropped/zoomed tile of `Beginner_Game_Map_Tsuma.pdf` from a matching camera angle. Obscured details are inferred contextually from neighboring structures, street/canal frontage, and Crane architectural continuity.
2. **Raw color review before grading:** Raw Tripo textures are inspected side by side in both Daylight/Golden Dusk and Blue-Hour Night before any Blender color-grading is applied, preserving Tsuma's Crane blue-slate roofs, cream plaster, crimson *Poisoned Water Sake House*, and golden *Temple to Amaterasu* orb.
3. **West Approach calibration gate:** After the bare land and scale are approved, we run the **West Approach** (*Gate of Tsuma / Main Gate*, western river bridge, riverbank pines and rocks, 3–4 west-gate townhouses including 1 cutaway-peekable house, and 1 animated character) end to end before spending credits across the rest of the city.

## Considered options

- **Keep procedural Blender kits for filler houses and trees:** Rejected because hand-built procedural placeholders have hit a visual ceiling well below the target painted-diorama concept art.
- **Guess world scale upfront and build dense city center first:** Rejected because scale errors compound across 15+ compounds; crafting recognizable bare geography first and calibrating at the city's West Approach isolates scale early.

## Consequences

- `ShowcaseRealm.tsuma` will own its own map-derived terrain dimensions and water mask rather than inheriting Shukuba Valley's `176 m x 176 m` bounds.
- Every Tsuma production step requires high-resolution cropped reference tiles from `Beginner_Game_Map_Tsuma.pdf` stored alongside the rendered verification screenshots.
