# Prototype 001 — Progress

Development started 2026-12-10 01:37 UTC on branch `Prototype001`.

## Done
1. Simulation core: map, track and road geometry, calendar, finances, stations,
   industries, towns, cargo packets with origin and transfer credit.
2. Seeded world generation: terrain, river, woodland, 4 towns with streets and roads
   between them, 10 industries placed by distance rules.
3. Construction: road, rail (45° curves, junctions), bridges, stations, stops, depots,
   signals, demolition; previews with cost and validity; limited auto-levelling.
4. Rendering: chunked terrain, water, trees, buildings, industries with smoke,
   infrastructure, MultiMesh vehicles, day/night with lamps and headlights.
5. Vehicles: trains with block signalling and reservations, road vehicles with lanes,
   junction rules and level crossings; orders, load modes, transfers, depots.
6. UI: HUD, toolbar, windows (vehicle, depot/consist editor, station, industry, town,
   lists, finances, messages), minimap, guide, main/pause menus, settings.
7. Save/load (manual + autosave), procedural audio, benchmark, tests and scenarios.

## Bugs found and fixed by the tests
- Drag-built road/rail/bridge/demolish committed nothing (UI test).
- Depots could sit at a different height from the track or road they face (scenario 5).
- Rail plans could pass through a depot's closed back wall (scenario 6).

8. Visual pass with rendered screenshots (`docs/screenshots/`), final benchmark runs,
   CI build of the branch (run 48464855847: export and Windows smoke test passed).

Finished 2026-12-10 03:31 UTC.

## Known limitations
- Rendered FPS could only be measured under software Vulkan in the container
  (capped at 7.5 FPS); run the in-game benchmark on real hardware for FPS figures.
- At 500 vehicles the simulation costs about 270 ms per game day, so 8x cannot be
  sustained there; 1x and 2x can.
- Headlights are faint at night; audio was not heard (dummy audio driver here).
- Path signals are not implemented (out of scope).
