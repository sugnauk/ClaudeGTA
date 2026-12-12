# Roadmap

The phases follow §28 of the design spec. The browser build on GitHub Pages is the continuous playtest target. The long-term target is a native PC (Steam) build exported from the same project.

## Phase 1 — Technical foundation ✅ (prototype)
Player movement, third-person camera, interaction framework, voxel mesher, arcade vehicle controller, entering/exiting, saves, test scenes.
**Next:** tune handling per vehicle class with playtesters; add input remapping UI.

## Phase 2 — London vertical slice ✅ (prototype)
Walworth / South London streets with terraces, estates, shops, starter flat, garage, police station, traffic, peds, day/night, weather.
**Next:** a hand-detailing pass on the starting neighbourhood (more props, alley clutter, shop interiors with stock shelves).

## Phase 3 — Crime sandbox ✅ (prototype)
Theft, chop shop, gang contacts, package drop-offs, hold-ups, wanted 1–5, pursuits, escape, arrest, playable prison, combat. The full first loop is verified by `tests/play_test.gd`.
**Next:** better police pursuit tactics (PIT manoeuvres, boxing in) and more on-foot pursuit variety.

## Phase 4 — Economic progression ✅ (prototype)
Persistent money, dealerships, ownership, customisation, property, inventory, faction rep, 8 legal jobs, procedural contracts.
**Next:** a balancing pass using telemetry from the dev console `economy` readout; custom number plates.

## Phase 5 — Expanded gameplay ✅ (prototype)
11 businesses, 9 race types with leaderboards, 12 dynamic events, 6 factions, heists, 11 properties, 33 vehicles.
**Next:** grow to about 60 vehicles; add business-specific mini-missions for each category.

## Phase 6 — London expansion 🟡 (partial)
All seven districts exist at prototype density across about 1.4 km².
**Next:**
- Grow the map toward 5–8 km² (streaming already supports it).
- Add tunnels and the Underground.
- Add more interiors (hotel, bank vault, office floors).
- Add more architectural variety for West End and Canary Wharf, and more endgame missions.

## Phase 7 — Commercial release ⬜
- Profiling to 60 FPS @1080p on mid-range hardware; MultiMesh for props.
- Animation quality (keyframed reloads, vehicle entry).
- Recorded voice acting.
- Full controller UI navigation, accessibility (colour-blind modes, text size).
- Steam integration (GodotSteam: achievements, cloud saves).
- Save robustness fuzzing and extensive QA.

## Engineering backlog
- Threaded web build once Pages supports COOP/COEP (or via a service-worker shim).
- Traffic rerouting around blocked roads and closures.
- Fix 3D sign labels reading mirrored from behind.
- Automated CI play test (needs a GPU-less renderer path; currently run locally under xvfb).
