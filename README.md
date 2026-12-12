# The Big Smoke

A third-person open-world voxel crime sandbox set in a fictional, condensed London. Built in **Godot 4.8** (GDScript, Jolt physics, GL Compatibility renderer). It ships first as a **web build on GitHub Pages**, with PC (Windows/Linux) export presets ready for a later Steam build.

> Steal a hatchback in Walworth, flip it at a chop yard under the railway arches, run a package for the Borough Syndicate, lose the Met in the back streets, or do a stretch in HMP Wandle and break out. Then buy your first legit motor.

## Play

* **Browser:** every push to `main` builds and deploys automatically through `.github/workflows/deploy.yml`.
  One-time setup: in the repo's **Settings → Pages**, set **Source: GitHub Actions**. The game is then served at `https://<owner>.github.io/<repo>/`.
* **Desktop:** open the project in Godot 4.8 and press F5. You can also export the `Windows Desktop` / `Linux` presets.

On web, click the game once to capture the mouse. Esc releases it.

**Phones & tablets:** touch controls appear automatically on a touchscreen; you can also force them on or off in Settings. Play in landscape and tap **FULL** for fullscreen.
* Left side: a floating stick for walking or steering.
* Drag anywhere free on the right to look around.
* On foot: HIT, JUMP, RUN, AIM (toggle), USE (lights up green when there's something to interact with), ROLL, BLOCK, DUCK, RLD, SWAP, RIDE.
* Driving: GAS, BRAKE, DRIFT (handbrake), EXIT, HORN, LIGHT, RADIO, BACK (look behind), FLIP, plus FIRE when armed.
* Top-left: PHONE, MAP and pause. On the map, tap to set a waypoint; pinch or use +/− to zoom.

## Controls (keyboard / mouse; controller also mapped)

| Context | Keys |
|---|---|
| On foot | WASD move · Shift sprint · Space jump/vault/climb · C crouch · F interact / enter vehicle · G enter as passenger |
| Combat | RMB aim · LMB attack/fire · R reload · Q block · Alt dodge · V cover · wheel / 1-2 weapons · H hands up (surrender) |
| Driving | W/S throttle/brake · A/D steer · Space handbrake · H horn · L lights/siren · `[` `]` indicators · `,` `.` radio · B look behind · T flip · F exit |
| UI | Tab / ↑ phone · M map (right-click sets waypoint) · Esc pause · F5 quick save · `` ` `` dev console |

## Project layout

```
scenes/main.tscn            entry scene (menu → world)
scripts/autoload/           30 singleton managers (economy, wanted, police, prison, missions, save, UI…)
scripts/world/              procedural London: layout graph, chunk meshing, buildings, landmarks, prison
scripts/player|vehicle|npc/ controllers, AI drivers, pedestrians, voxel models
scripts/core/               VoxelBuilder (greedy-ish voxel mesher), DataDB (resource registry)
data/                       .tres data: vehicles, items, factions, missions, properties, businesses, races
audio/                      original synthesised music & SFX (tools/gen_audio.py)
tools/                      check.sh (parse check), generate_data.gd, gen_audio.py, fix_infer.py
tests/                      runner, play_test.gd (first loop), events_test.gd, touch_test.gd
docs/                       ROADMAP.md, CHECKLIST.md (spec → implementation status)
```

## Development

```bash
tools/check.sh                                      # import + parse-check every script
godot --headless res://tests/runner.tscn -- res://tools/generate_data.gd  # regen data
python3 tools/gen_audio.py                          # regenerate audio/*.ogg (numpy + ffmpeg)
xvfb-run -a godot --rendering-driver opengl3 res://tests/runner.tscn -- res://tests/play_test.gd
godot --headless --export-release "Web" build/web/index.html
```

You can also start with `--autostart` (desktop) or `?autostart` (web) to skip the menu.
The dev console (`` ` ``) has `help`, `money`, `wanted`, `spawn`, `tp`, `time`, `weather`, `mission`, `race`, `job`, `event`, `jail`, `god`, `save`, `fps` and more.

All brands, places, people, music and voices are fictional or original.
