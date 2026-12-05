# Train Game — Claude working notes

3D train game aiming for realistic trains and permanent way: dispatcher + driver modes, jump into any cab and back.
Full design: `docs/design-brief.md`. Current state: `docs/progress.md`.

## Start / end of every session
- **Start:** read `docs/design-brief.md` and `docs/progress.md`.
- **End:** update `docs/progress.md` (what was done, what's next, what the user should playtest).

## Stack
- Godot 4.7.2 (standard build, GDScript). Windows 11. Project root = this folder.
- Godot exe (not on PATH):
  `C:\Users\Gokul Jayaraj\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe`
  (`..._win64.exe` without `_console` is the GUI build for the user.)
- Blender 5.2: `C:\Program Files\Blender Foundation\Blender 5.2\blender.exe`
- Node 24 LTS, Python 3.13 (use `py`, not `python`), git, gh.
- Godot MCP: `godot-mcp-bridge@1.2.1` (project `.mcp.json`, port 6505) + addon `addons/godot_mcp`. Edits the live
  editor tree (undo works) — needs the Godot editor open on this project. Diagnose with `npx.cmd godot-mcp-bridge@1.2.1 doctor`.
  Use it for scene/editor work; keep `sim/` logic in plain scripts + headless tests.
- Blender MCP connector (`mcp__Blender__*`) needs Blender open with the MCP add-on server started.
- PowerShell execution policy blocks `npm.ps1`/`npx.ps1`; call `npm.cmd` / `npx.cmd` instead.

Fresh launches open Home, with journeys, saved games, time exploration and settings.
Only one operating day ships: Kerala Round the Clock (448 services since 5 Dec 2026, busy through the night,
Predictive V2 dispatcher; id `round_the_clock`, `docs/round-the-clock-timetable.md`; it replaced
Coastal Overtakes on 3 Dec 2026); the service browser defaults to K1. Rendering data never goes
in `data/routes/kerala_coast/` (every file there seals the prepared day). The map has two
lines since R71: the coast line and Ernakulam–Kottayam–Kayamkulam
(`docs/kottayam-line.md`); `Kerala.branch_lines = false` builds the coast alone.
Since R73 the coast line continues north of Ernakulam to Kozhikode on the same
chainage axis, below zero (`docs/kozhikode-line.md`); Kozhikode is `w.stations[0]`
and `Kerala.north_line = false` builds the R72 map. Since 5 Dec 2026 five further
lines are on by default: the Palakkad line to Coimbatore, the Nilambur and Guruvayur branches
and the Shoranur and Ernakulam chords, with services that reverse at Shoranur and Ernakulam
(`docs/new-day.md`, `docs/rest-of-map.md`, `docs/reversing.md`); `TRAIN_GAME_TODAYS_RAILWAY=1` or
`Kerala.todays_railway()` builds the R101 map, and the test runner starts every test on it
(a test that loads the shipped day calls `todays_railway(false)` first). Since R72 the
fleet includes the gj94 passenger stock (`docs/passenger-stock.md`); a timetabled train can be
`booked` as another family and then runs to that family's performance. Every platform at a double-line
station is reachable from both lines through station crossovers
(`docs/station-crossovers.md`). Prepared service departures and the
five-minute baseline browser are described in `docs/service-selection.md`.
Future trains enter from depot supply near departure; see `docs/busy-timetable.md`.
Since R81 every screen draws from one visual system, `game/menu_theme.gd` (palette, type,
panels, key caps, chips, the yellow nameboard): new UI takes its colours and parts from
there, never its own. The dispatcher desk and Explore by time open on a map in plan on the
surveyed alignment (`docs/dispatcher-map.md`, `game/dispatch_plan_map.gd`); the
straightened diagram is one button away. Home has "Benchmark this PC" with a results page
(`game/performance_benchmark.gd`, reports in `user://benchmarks`).
The driver's card under the toolbar is a drawing of the line ahead: stations, the road
taken through each among its platform roads, the next stop and lateness
(`docs/line-ahead-card.md`).
Auto dispatch includes the selected manual driver. F1 explains the current
scenario; PROGRESS/F12 shows stop counts and next-stop estimates. F9 offers
a new random assignment or a solo fleet drive.

## Commands (run from project root, `$g` = Godot console exe above)
- Import / refresh: `& $g --headless --path . --import`
- Tests (parallel, ~5 min): set `TRAIN_GAME_NATIVE_CORE=1`, then `powershell -NoProfile -ExecutionPolicy Bypass -File tools/run-tests-parallel.ps1` (exit 0 = all pass; logs in `.local/test-shards/`). Without the variable the same tests run on the script core, which is no longer run as a pass of its own.
- Tests (serial, ~8 min, or one file): `& $g --headless --path . --script res://tests/run_tests.gd [-- --filter=name]`
- Open editor (user): `& "<...>_win64.exe" --path . -e`

## Git
- Branch `main`, no remote yet (gh is installed if a GitHub backup is wanted — ask first).
- E: is **exFAT** (no file ownership), so the repo relies on a global `safe.directory` entry for `E:/ClaudeWS/train-game`.
  If git reports "dubious ownership" (e.g. repo moved), ask the user to re-add it — don't change global git config yourself.
- Author identity is set in the repo's local config. `.godot/` (import cache) and `export/` are ignored; `.uid` files are committed.
- Commit after each working step; test first, as much as the change calls for (next section).

## How much to test (agreed with the user, 1 December 2026)
- **While working:** parse-check the changed scripts and run only the tests of the feature
  (`--filter=name`, a few seconds).
- **UI-only changes** (nothing under `sim/` or `tools/native/`): no full run for each commit.
  One full run before a build is enough.
- **A full run is the native core** (`TRAIN_GAME_NATIVE_CORE=1`), the one the game ships
  with. **Only the native core is supported** (the user, 1 December 2026): never run the
  script core, as a test pass or as a proof.
- **Changes under `sim/` or to the native library:** a full run before the commit, native
  core.
- **The day seal is behavioural (since 4 Dec 2026, `docs/day-seal.md`).** An exact change to
  `sim/` or the native core (a speed-up, a player-only feature) needs no re-make: run
  `node tools/reseal-day.mjs` on the main PC (64 replays, about 5 minutes) and commit
  `data/timetables/round_the_clock/replay-proof.json`. If any replay differs, the change is a
  behaviour change: re-make the day (`tools/prepare_timetable_variant.gd ... --native-core
  --snapshots --defer-verify`, `node tools/verify-checkpoints.mjs <folder>`, the delayed run
  beside it), compare it with the installed day call for call (`tools/native/railcore/compare-day.py`),
  install, then `node tools/service-traffic.mjs <normal run> data/timetables/round_the_clock`
  (the browser's traffic sorts and depot starts) and `node tools/reseal-day.mjs --bootstrap`. Route data (`data/routes/kerala_coast/`)
  and the save format still need a re-make.
  The script code path stays in the game; removing it would be a refactor to ask about.

## Layout
- `addons/godot_mcp/` — third-party MCP bridge addon (MIT). Don't edit; upgrade by re-running its installer.
- `sim/` — pure simulation logic: track graph, switches, signals, interlocking, timetables, train physics. **No rendering, no scene-tree dependencies**, so it tests headless.
- `game/` — rendering, cameras, HUD, input (main scene `game/main.tscn`). Built procedurally in code from the sim.
- `tests/` — `test_*.gd` files extending RefCounted; `test_*` methods return `true` or a failure string.
- `docs/` — design brief, progress log, asset licence register.
- Rendering/scenes/UI go in their own folders and read from `sim/`, never the other way round.

## Conventions
- Small, testable increments. Commit after each working step with a clear message.
- Write tests for interlocking and signal rules before expanding them.
- Prefer shell + headless Godot over GUI clicking; screenshots only to verify visuals.
- The game runs *embedded* in the editor window ("Train Game (DEBUG)"). Its MCPRuntime screenshot helper doesn't
  connect, so capture the window with Win32 instead, and click inside the game view before sending keys (otherwise
  they go to the embed toolbar).
- Active train sound = the enhanced benchmark website port, `game/platform_audio.gd`.
  Latest source: `platform-squeal-benchmark-src-md-20261006-221237` (replaces the
  earlier three-tone curve-squeal source). Read `docs/enhanced-audio.md` first.
  The sibling lab's `tools/export-platform-enhanced.mjs` owns the periodic squeal
  banks and energy bins. Committed lab recovery sources: `tools/sound-lab/enhanced/`.
  The unchanged BODY V2 impact/rolling bank is still owned by the prior exporter.
  Contact metadata is shared with rendered rail gaps/point interfaces through
  `game/track_contacts.gd`; do not restore ordinary periodic gaps inside points.
  First/middle/last passenger views: Alt+1/2/3 (or 1/2/3 while riding).
- Original approved BODY V2 reference and source lab:
  `D:\ClaudeWS\railway-clang-simulator`; see `docs/pc-setup.md` and `docs/body-v2-audio.md`.
  `node tools/export-body-v2-godot.mjs D:/ClaudeWS/train-game` exports the unchanged bank
  to `assets/sounds/body_v2/` and `game/body_v2_data.gd` (generated, don't hand-edit).
  `game/axle_joint.gd` and `game/body_v2_audio.gd` retain the older reference tests.
  `train_audio.gd`, joint-video and physical-ICF profiles are historical.
  Preserve full decays, native impact pitch and the single-joint regression mode.
- To look at UI with nobody at the PC (it also works with the PC locked, when the screen
  cannot be captured): `-- --ui-tour=<file>` walks the game through a list of steps and
  saves the game's own picture after each (`tools/ui_tour.gd` has the step names;
  `tools/capture_plan_map.gd` does the same for the dispatcher's map alone). Run at
  `--resolution 1600x900`, the size the UI is laid out for.
- To look at one place on the map without starting a journey (scenery checks, about 30 s):
  `tools/look.gd` builds only the railway and the scenery around it and saves pictures
  (crossings `lc#n`, stations by code, `between:A-B`, `board#n`, `edge:E:s`, `xz:x,z`;
  views aerial/wide/top/low/side/road/cab/cab@m; `--time=HH:MM`). Windowed; its header
  has the full usage. Several can run at once (about 5 GB RAM each).
- A run from source shares the packaged game's user folder (saves, preferences,
  benchmark reports). Some `tools/check_*.gd` board a journey or return to the menu, and
  the game then writes a recovery checkpoint: point `APPDATA` at a scratch folder for
  those runs, so nothing lands in the player's real saves. Several of them are also stale
  against the shipped day (they expect a 100-service day, `B007`, the `intensive`
  timetable).
- Parse-check scripts with `& $g --headless --path . --check-only --script res://<file>.gd` — the MCP
  `validate_scripts` tool misses errors (e.g. `var x := untyped.call()` "cannot infer type"). Values from untyped
  vars (like `_wv` in train_view.gd) need an explicit type: `var m: Material = _wv.mat(...)`.
- To drive/screenshot the game without touching the user's editor, launch it standalone:
  `Start-Process <..._win64.exe> -ArgumentList '--path','"E:\ClaudeWS\train-game"'` (window "Train Game (DEBUG)").
- Don't run headless Godot while the editor is importing (colliding imports get cancelled).
- Blender models are built by scripts in `tools/blender/`, run in a *background* Blender
  (`blender.exe --background --factory-startup --python tools/blender/build_memu.py`), never inside the
  user's open Blender (deleting/rebuilding objects there crashed it once). Materials need
  `use_backface_culling = True` or glTF exports them double-sided.
- Downloads from Poly Haven: use curl (Python urllib gets 403); beware `\r` from Windows `py` output in shell loops.
- Set project settings via the Godot MCP (`set_main_scene`, `update_project_settings`) while the editor is open —
  it overwrites text edits to `project.godot`.
- After each playable build, list exactly what the user should test. The user is the playtester.
- No assets without a confirmed licence (CC0 preferred). Record every source in `docs/assets.md`.
- Ask before large refactors or scope changes.
