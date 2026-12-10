# VisualPass01 — Progress

Branch `VisualPass01`, created from the frozen Prototype 001 commit
`5b5048d377db2c4b46886ce54db593d822d0ca1a`. Started 2026-12-10 20:58 UTC.

## Preservation of Prototype 001
- Prototype 001 is commit `5b5048d` on branch `Prototype001` (untouched by this pass).
- Its Windows build is the CI artifact **TransportTycoon-windows-x64** of run
  48464855847 (commit 7118db8; later commits only changed PROGRESS.md), exe SHA256
  `a40b1f828817d38351cd98eae1ff7fd5efe1d5add943c0f347eea2e27db04747`. The artifact
  expires 2027-03-10.
- The tag `Prototype001_Frozen` and a GitHub release holding that exe could not be
  created from this session: tag pushes and release/ref API writes are refused by the
  session's git proxy. See the final report for the two commands that create them.

## Done
1. **Lighting and atmosphere**: AgX tone mapping; procedural sky with sun disc, moon,
   stars and drifting clouds; sun/moon colour and energy keyed to sun elevation (warm
   low sun, blue moonlight); depth fog with aerial perspective; SSAO (Medium+), SSIL
   (High), glow; drifting cloud shadows on every lit surface; shadow distance follows
   the zoom.
2. **Terrain**: smooth lattice normals, noisy per-tile colour blending, macro colour
   variation, crisp fields with per-block crops and furrows, forest floor, sand/mud
   shores, rock strata on steep faces, dressed-stone retaining walls on levelled tiles,
   map surroundings that continue the edge heights.
3. **Water**: depth-tinted shallows, refraction, bank foam, ripples.
4. **Vegetation and dressing**: six tree species placed by terrain (spruce, oak, birch,
   poplar, pine, bush) with tint variation and autumn crowns, wind sway and
   back-lighting; hedgerows with hedge trees around fields; boulder outcrops; near-camera
   grass tufts, flowers, reeds, ferns, logs and hay bales.
5. **Towns**: cottages (stone/whitewash/half-timber/thatch), brick and rendered houses
   with bay windows and driveways, shops with fascias and striped awnings, apartments
   with balconies, offices; gardens, fences, hedges, parked cars; plazas, fountains,
   parks, allotments, car parks, playgrounds, chapels; town growth raises a puff of
   construction dust.
6. **Industries**: all seven rebuilt as recognisable facilities (see the list in
   `src/render/industry_view.gd`); stockpiles scale with real stock; smoke, moving
   machinery, furnace glow and lit windows only while working; yard floodlights with
   light pools; masonry retaining walls round levelled plots.
7. **Infrastructure**: ballasted track with sleepers and railheads, asphalt roads with
   markings, kerbs, sidewalks, zebra crossings and street lamps; stations with canopies,
   lamps, benches and name boards; brick depots and engine sheds; Pratt truss bridges
   with masonry piers; detailed semaphore-style signal posts; light pools at night.
8. **Vehicles**: lined steam locomotive with brass bands, animated spoked driving wheels,
   coupling and connecting rods; road-switcher diesel with 3-axle bogies, walkways and
   handrails; buffered bogie wagons and a crimson-and-cream coach; detailed bus and
   trucks; metal/brass/clearcoat materials; three-quarter chase camera when following.
9. **UI**: "heritage enamel" identity: winged-wheel emblem, title screen over a
   golden-hour orbit with a cinematic grade, themed windows with a brass rule and
   spaced-capital headings, HUD bar with money/date pills, coloured toasts.
10. Tooling: `tools/shotset.sh` comparison shots, `tests/where.gd`, render CPU/GPU time,
    draw calls and primitives in the benchmark report, `--quality=0..2`.
11. Performance: vehicles further than 12 tiles from the camera use reduced meshes
    (half the sides on round parts, plain disc driving wheels, no small fittings, no
    coupling rods), which cuts the 500-vehicle primitive count by 37 %.
12. `docs/.gdignore`: screenshots under `docs/` are no longer imported by Godot or packed
    into the exe (the stale `.import` files were removed).

## Architecture changes
- New: `Nature` (vegetation placement and meshes), `Emblem` (UI mark),
  `shaders/common.gdshaderinc`, `sky.gdshader`, `foliage.gdshader`, `pool.gdshader`.
- Global shader uniforms `cloud_amount` and `sun_dir` added.
- Object shader material flags extended (see CLAUDE.md, "Rendering notes") and a
  per-instance `active` uniform for industries.
- Terrain colour moved from vertex colours to two per-tile data textures updated
  incrementally when tiles change.
- `MB.lod` (static) halves the sides of round solids while vehicle LOD meshes are built;
  `VehicleView` keeps a `key~` MultiMesh beside each vehicle model.
- No simulation, economy or save-format changes.

## Screenshots
`docs/screenshots/visualpass01/`: `compare_<name>.jpg` puts Prototype 001 (left) and
VisualPass01 (right) side by side with identical cameras, save and time of day
(`tools/shotset.sh`); `after_<name>.jpg` are full-size VisualPass01 shots.

## Performance (before → after)
Measured with `BENCH_ARGS=--quality=N tools/bench.sh 1280x720 30 <n>` on the
container's software Vulkan (llvmpipe, 4 CPU threads), frozen tree vs this branch.
FPS is pinned at 7.5 by the software rasteriser in both trees, so the comparable
figures are the render cost columns. GPU time under llvmpipe is CPU rasterisation
time summed over threads, not a real GPU figure.

| Preset, vehicles | Draw calls | Primitives / frame | GPU ms / frame | Render CPU ms |
|---|---|---|---|---|
| Low, 100    | 221 → 281 | 208 k → 565 k   | 274 → 399   | 0.65 → 0.75 |
| Medium, 100 | 326 → 642 | 387 k → 1236 k  | 374 → 685   | 0.77 → 1.10 |
| High, 100   | 408 → 813 | 532 k → 2559 k  | 547 → 1126  | 0.85 → 1.24 |
| Medium, 500 | 326 → 642 | 1105 k → 3370 k | 410 → 1000  | 0.74 → 1.08 |

(Low/High at 100 were measured before the vehicle LOD; Medium rows after it. Before the
LOD, Medium was 1628 k / 728 ms at 100 vehicles and 5317 k / 1346 ms at 500.)

**This is a real regression in render cost**: roughly 2–3x the primitives and
1.5–2.5x the rasteriser time. Most of it is vegetation (six species, hedgerows,
near-camera dressing), detailed buildings and industries, SSAO/SSIL on Medium/High and
shadow passes over far more geometry. On a discrete GPU this is a modest load (a few
million triangles), but it has not been measured on real hardware; low-end
integrated GPUs should use Low. Simulation cost is unchanged (45 vs 47 ms per game day
at 100 vehicles, 243 vs 232 ms at 500: run-to-run noise).

Headless simulation cost (`tests/test_bench_sim.gd`): 13.5 / 25.3 / 68.0 / 160.9 ms per
game day at 50 / 100 / 250 / 500 vehicles (Prototype 001: 15.3 / 31.4 / 85.4 / 199.5,
measured on a busier container): no simulation regression.

## Tests (after the last change)
- `test_signals`: PASS; `test_road`: PASS; `test_save`: PASS.
- `scenarios.gd`: 1, 2, 4, 5, 6, 7, 9 all PASS (bus profit $32,587; train income
  $67,716; transfer credit; steel; goods; town growth +19/+49/+5/+8 %; frame-rate
  independence 0.0 % difference). Same figures as Prototype 001: gameplay unchanged.
- UI flow test (rendered, synthesized input): PASS, 0 failures.
- `tools/check.sh`: 0 failures.

## Known limitations
- Render cost is 2–3x Prototype 001 (see Performance); not measured on real GPU hardware.
- The container renders with llvmpipe, which pins FPS at 7.5 and may differ slightly
  from a GPU in post-processing.
- Steam wheel rotation jumps when a train reverses (the odometer restarts).
- Dusk at sun-down is atmospheric but still fairly dark on Medium.
- Vehicle LOD switches per vehicle at 12 tiles with no blend; the swap is visible
  only on close inspection.
- `tests/test_save.gd` writes its test game into the manual save slot (pre-existing);
  rebuild the demo save with `tests/make_demo_save.gd` before running `tools/shotset.sh`.
- Tag `Prototype001_Frozen` and the release with the frozen exe still need to be created
  by someone with push rights (see Preservation).

## Build
- CI run 48668747457 (workflow_dispatch on `VisualPass01` at commit 0517111): Windows
  export and Windows smoke test passed. Artifact **TransportTycoon-windows-x64**
  (id 16465912244, expires 2027-03-10): exe 110,014,704 bytes, SHA256
  `42ccd4658d629c9be48f813f3b9dbe1836b060e7ee28f4e03ecc3676d40d203e`.
  Later commits only change PROGRESS.md.
- The Prototype 001 artifact (id 16363605059) is untouched and still available.

Finished 2026-12-10 23:08 UTC (about 2 h 10 min after the start).

## History
The Prototype 001 progress log is `PROGRESS.md` at commit `5b5048d`.
