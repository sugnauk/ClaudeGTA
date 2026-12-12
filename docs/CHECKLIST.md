# Development Checklist — spec → implementation

This is the persistent checklist required by §32. Each line maps a section of the design spec ("THE BIG SMOKE — Full Game Development Prompt") to the code that implements it.

* `[x]` working in the current prototype
* `[~]` partly done or simplified (the notes say what is missing)
* `[ ]` not started

Re-verify with `tools/check.sh`, `tests/play_test.gd` (first-loop end-to-end), `tests/events_test.gd` and `tests/touch_test.gd`.

## §2 Technical
- [x] Godot 4.8, GDScript, Jolt physics (`project.godot`)
- [x] Third person, voxel meshes built by `scripts/core/voxel_builder.gd`: merged per-chunk meshes, not per-voxel nodes
- [x] Modular, data-driven: 30 autoload managers; Godot Resources in `data/` (vehicles, items, factions, missions, properties, businesses, races)
- [x] Chunk streaming (`world_streaming_manager.gd`), visibility-range LOD on buildings/props, pooled ambient peds/traffic, distance-based simulation (NPC think LOD, AI only near player), simplified box collision
- [x] Keyboard + mouse + controller bindings (`project.godot` input map; listed in Controls menu)
- [x] Mobile touch controls for the web build (`scripts/ui/touch_controls.gd`): multi-touch stick, drag-look, context buttons for walking and driving, touch-friendly map, lighter graphics defaults on phones
- [x] Persistent local saves
- [~] PC/Steam: Windows/Linux export presets exist; Steam integration is Phase 7
- [~] 60 FPS @1080p: quality presets (Low/Med/High) in Settings; not yet profiled on mid-range hardware
- [x] Web build (nothreads, GL Compatibility) auto-deployed by GitHub Actions → Pages

## §3 Art direction
- [x] Consistent voxel scale/palette; terraces, council estates, shops, offices, towers (`building_gen.gd`)
- [x] Road markings (double yellows, zebra-style crossings, give-way), bus stops, phone boxes, post boxes, bollards, lamp posts (`props_gen.gd`)
- [x] Red double-deckers (Routeliner), black cabs
- [x] Day/night, rain, fog, thunderstorm, sun (`weather_manager.gd`, `world.gd`); wet-road roughness/reflection tint when raining
- [x] Neon/illuminated shopfronts at night; working traffic lights and street lights
- [x] Visible vehicle damage (vertex deformation + smoke/fire), animated characters (procedural) and vehicles (wheels, suspension, doors)
- [x] Fictional brands (vehicles: Fiestro, Golfer GTI, Range Rogue…; shops, pubs, clubs)
- [~] Detailed interiors: player flat, shops, pub, club, prison, garages; most other buildings are not enterable (allowed by §30)

## §4 Open world
- [x] All 7 districts: South (start), Central, West, North, East, Canary Wharf, Docklands, each with its own building mix, ground colour and spawn tables
- [x] Thames with bridges, railway viaduct/arches, parks (Kensington Gardens, Hampstead Heath…), alleys, car park, roundabouts, irregular non-grid road network
- [x] Landmarks: parliament & clock tower, cathedral, square, stadium, power station, spire, "pickle", wharf tower, port cranes, observation wheel, race circuit, viaduct
- [x] Hybrid: hand-placed arterial roads and landmarks, procedural fill
- [~] Size: about 1.4 × 1.0 km (≈1.4 km²). That meets the §29 release target of 1–2 km², not yet the long-term 5–8 km²
- [~] Tunnels: none yet (bridges and the viaduct only)

## §5 Core loop / §32 first deliverable
- [x] Leave flat → explore → steal car → sell at chop shop → gang delivery contract → police pursuit → escape or prison → paid → buy own car. Guided by the 5-stage first-loop guide (`mission_manager.gd` GUIDE) and verified by `tests/play_test.gd`

## §6 Character controller (`player_controller.gd`, `camera_controller.gd`)
- [x] Walk/run/sprint/crouch/jump, stamina, vault & climb, ladders, swimming
- [x] Enter/exit vehicles (jack driver, pick lock, smash window), passenger seat, bail out at speed
- [x] Third-person orbit camera with aim/cover/vehicle modes, collision, speed FOV, shake
- [x] Ragdoll-style knockdown and get-up; appearance customisation (wardrobe)

## §7 Vehicles (`vehicle_controller.gd`, `vehicle_model.gd`, `vehicle_ai.gd`)
- [x] Custom arcade raycast controller: suspension, weight transfer, handbrake turns, drift, surface traction, per-vehicle handling and gears
- [x] Collision damage, doors, headlights/brake lights/indicators, horn, engine audio, radio (5 stations), passengers, boot storage, fuel (toggle in Settings), recovery, repair/servicing
- [x] UK left-hand traffic everywhere (lane graph, clockwise roundabouts)
- [~] 33 vehicles across all 13 categories (target about 60; §29 asks for 20)
- [x] Buy, sell, store (garages/properties), repair, recover (impound + insurance); owned vehicles persist
- [x] Customisation: paint, wheels, body kit, spoiler, suspension, engine, transmission, brakes, tyres, exhaust, tint, interior, armour. Mods change handling/damage and are visible
- [~] Number plates: shown on vehicles; custom plate text not yet editable

## §8 Theft & resale (`vehicle_market_manager.gd`, `crime_manager.gd`)
- [x] Steal parked or occupied vehicles with abstract pick/smash/jack interactions; hot-vehicle flag; respray clears it
- [x] Value depends on category, condition, rarity, demand (decays per sale) and reputation; rotating wanted list with bonuses
- [x] Underground chop shop (daily limit), scrapyard, acquisition contracts (proc_steal, h_hot_wheels), rare-vehicle and tip-off events, buyable salvage business (Southside Motors)
- [x] High-value thefts raise more heat

## §9 Crime (opportunistic + contracts)
- [x] Vehicle theft/resale, shop robbery (hold-up), contraband/package deliveries, multi drop-offs, courier, cargo retrieval, street racing, gang fights, warehouse, jewellery heist (case smashing), bank heist, armoured van (mission + street event), prison break mission, Consortium high-value jobs
- [x] Varying difficulty, pay, rep requirements, police probability per template

## §10 Factions (`gang_manager.gd`, `reputation_manager.gd`, `data/factions`)
- [x] All 6: Borough Syndicate, Docklands Collective, Underground Motor Club, Night Network, Consortium, Independents. Each has a territory, leader contact, colours, vehicles, specialities, standing tiers, mission pool, rivalries and rewards
- [x] No forced membership; hostility stays local to territory/activity and decays

## §11 Package contracts
- [x] Collect/deliver/multi-drop/transport/retrieve/protect/recover with variable location, count, timer, value, rival ambushes, police, vehicle needs and rep. Pay scales with standing. Fictional "packages" only

## §12 Police & wanted (`wanted_manager.gd`, `police_manager.gd`)
- [x] 1–5 stars with the escalation described: investigate → pursuit → more units → roadblocks/specialists → armed response + helicopter
- [x] Patrols, witness 999 calls, line-of-sight detection, car and foot pursuits, search state with radius, arrests, surrender (H), impound, confiscation
- [x] Escape + cooldown clears everything; nothing restarts; wanted is never saved or restored
- [x] History kept only as statistics

## §13 Prison (`prison_manager.gd`, `prison_builder.gd`)
- [x] Fine (low stars) or HMP Wandle sentence (short, accelerated). Cells, canteen, yard, gym, laundry work reduces time, inmates, guards, contacts (Big Tel, the Fixer), contraband contracts, two escape routes. Sentence served = wanted cleared; escape = new 3★ event that resolves normally. Option to serve the remaining time instantly

## §14 Combat (`combat.gd`)
- [x] Unarmed combos, block, dodge, melee weapons, third-person aiming, firearms with recoil/spread, ammo/reload, cover, armour
- [x] NPC morale (hurt goons flee or give up), non-lethal options (surrender, hands-up hold-ups)
- [x] Guns are rare and costly (gunsmith contact only)
- [x] Death → hospital with fee + cash share, no progression lost
- [~] Reload has a timed pose, not a full animation

## §15 Legal work (`job_manager.gd`)
- [x] Taxi, bus, parcel, cargo, vehicle recovery, mechanic, chauffeur, security, organised racing, business management

## §16 Economy (`economy_manager.gd`)
- [x] £500 start; prices near the spec anchors (hatchback about £2.5k, starter flat about £25k, sports car about £65k, small business about £150k, luxury flat about £500k, supercar about £1.5M, Riverside Plaza about £5M)
- [x] Every income and expense source in the spec; cash/bank/dirty money and laundering

## §17 Property (`property_manager.gd`)
- [x] 11 properties: flats, houses, luxury apartment, penthouse, mansion, lock-up garages, warehouse, commercial plaza. Safehouse spawn, stash, garage slots, wardrobe, planning board, rental income

## §18 Business (`business_manager.gd`)
- [x] 11 businesses: corner shop, garage, restaurant, pub, nightclub, taxi firm, haulage, dealership, salvage, storage warehouse, hotel. Staff, upgrades, stock, assigned vehicles, revenue/expenses, business contracts, random events

## §19 Racing (`racing_manager.gd`, `data/races`)
- [x] Street sprint, circuit, point-to-point, time trial, drag, drift, motorcycle, class championship; AI rivals; prize money; class restrictions; local leaderboards (top 10 per race)

## §20 NPCs & traffic (`npc.gd`, `pedestrian_manager.gd`, `traffic_manager.gd`, `vehicle_ai.gd`)
- [x] Peds walk pavements on the left, cross roads at corners, enter and leave buildings, use umbrellas and thin out in rain, react to and flee incidents, report crimes, cower; shopkeepers/bar staff/guards stay at their posts
- [x] Traffic: lane graph, junctions, signals, roundabouts, give-way, obstacle queueing and horns, pulling over for sirens, dynamic spawn
- [x] Named NPCs: faction leaders, contacts, dealers, racing rivals, police desk, prison characters
- [~] Traffic reacts to accidents by queueing and honking, not by rerouting

## §21 Dynamic events (`dynamic_event_manager.gd`)
- [x] Police chase, crash, gang fight, street race challenge, rare vehicle, cargo tip-off, pub brawl (business dispute), road closure, football crowds, mugging, armoured van, busker. Rain makes the world wetter and darker. Events are spaced 70–150 s apart and skipped during missions or wanted levels

## §22 Missions (`mission_manager.gd`, `data/missions`)
- [x] Data-driven step runner. Templates: transport, collect, deliver, retrieve, pursue, race, protect, escape, investigate, combat, steal, multi-drop (12)
- [x] Configurable contact, faction, location, objectives, items, vehicle, difficulty, timer, rewards, rep gate, police chance, complications, fail conditions
- [x] 10 handcrafted missions/heists, including the first job, diamonds, bank, armoured van, jailbreak

## §23 Progression
- [x] Five stages (Nobody → London Elite) gated by rep and net worth; legal and criminal routes both work; no ending

## §24 UI (`ui_manager.gd`, `hud.gd`, `map_view.gd`)
- [x] HUD: health, armour, stamina, money, stars + search bar, objective, minimap, prompts. Vehicle HUD: speed, gear, damage, fuel, navigation arrow/waypoint
- [x] Phone (15 apps): contacts, messages, contracts, map, bank, dealer, underground, property, business, factions, stats, jobs, races, garage, settings
- [x] Full-screen map with waypoints and POI legend; menus are all functional (no placeholders)

## §25 Audio (`audio_manager.gd`, `tools/gen_audio.py`)
- [x] Engines, tyres, traffic, sirens, rain/thunder, crowd chatter, shop/pub/club ambience, Big Ben-style bongs
- [x] 5 radio stations: garage, grime/D&B, house, rock/classical, talk (TTS)
- [x] British TTS voices where available
- [x] All audio is original or synthesised

## §26 Saves (`save_manager.gd`)
- [x] Everything listed in the spec is persisted
- [x] Versioned with migration, checksummed, 3 rotating backups, 3 manual slots + autosave
- [x] Anti-dupe: no saving mid-mission, while wanted or while selling, and reload rules
- [x] Wanted level is never restored

## §27 Architecture / dev tools
- [x] Every named manager exists as its own autoload
- [x] Resources for data
- [x] Dev console (`` ` ``): spawn NPC/vehicle, run missions, set wanted, regenerate city, economy readout, teleport, time and weather

## §28–29 Phases & release targets
See `docs/ROADMAP.md`. Phases 1–5 have prototype coverage, and Phase 6 is partly done (all districts exist at prototype density). Release targets: ≥20 vehicles ✓, 8 crime categories ✓, 4 jobs ✓, 3 gangs ✓, 10 properties ✓, 3 business types ✓, 10 handcrafted ✓, 6 procedural templates ✓, 5 wanted levels ✓, prison ✓, theft ✓, customisation ✓, persistence ✓, dynamic world ✓.

## §30 Scope restrictions — respected
No multiplayer, no full destruction, no 1:1 map, no aircraft (police helicopter is AI only), no licensed brands.

## Known issues
- 3D sign labels read mirrored from behind.
- On web, TTS voices depend on the browser; the first click captures the mouse.
- Web build has no threads (for Pages compatibility), so heavy streaming moments can stutter.
