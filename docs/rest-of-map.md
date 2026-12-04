# The rest of the researched map (other PC, from 4 December 2026)

Branch `route/rest-of-map`, from `route/lines-and-kottayam` at `21ef86f1`. The job, from
`docs/handover-2026-12-04-rest-of-map.md`: build what is researched and not built, each part
behind a layout switch, each leaving the game buildable. The user (4 December, evening): use
several agents to build; research how the ghat really looks and recreate it well; model the
stations on real life.

## Milestones

| # | Part | What it adds |
|---|---|---|
| M0 | Several lines | The layout, the dispatcher's frames and the maps learn any number of lines. Nothing moves: with every new line off, the railway's layout signature and every train's behaviour are what they are today (A/B IDENTICAL) |
| M1 | Shoranur junction | Shoranur yard as it really is; the Palakkad line from Shoranur to Palakkad Jn; the Nilambur branch to Nilambur Road (single line); the triangle chord at B cabin |
| M2 | Palakkad Gap | Palakkad Jn to Coimbatore Jn through the Walayar ghat: two single lines on their own alignments between Kanjikode and Madukarai, real gradients, forest, the elephant limits |
| M3 | Guruvayur branch | Thrissur–Guruvayur (single line, terminus) |
| M4 | Ernakulam chord | C cabin to D cabin, so trains between the north and the Kottayam line need not reverse at Ernakulam Jn |
| M5 | The day | Kerala Round the Clock extended with services on the new lines; trial runs normal and delayed, audit table |

## Inputs on this PC (not committed, `.local`)

- OSM: Geofabrik Southern Zone `southern-zone-261001.osm.pbf` (1 October 2026, MD5
  `ee478a7d5581b887625f8fc792c23fd4`). The 6 October extract the built lines came from is no
  longer served; 1 October is the nearest. User-approved download, 4 December.
- SRTM GL1 (NASA/USGS, public domain) from OpenTopography's public archive: N09E076, N10E075,
  N10E076, N10E077, N11E075, N11E076, N11E077. User-approved, 4 December.
- Map libraries pinned in `tools/maps/requirements.txt`, in `.local/kerala-route/python`.
- `.local/rest/rails.json`: every railway way and station node in (75.55, 9.85)–(77.10, 11.45).
- The user's research: `gj94/route-research-` at `681ff87` (`kozhikode-extension.md` parts 1.4,
  1.5, 3; `station-layouts.md`), cloned in `.local/route-research`.

## What the mapped track says (checked 4 December)

- **Shoranur.** The Kozhikode line enters from the west. The **Nilambur branch leaves the west
  end** beside it, runs alongside for about 1.5 km, then turns north. East of the platforms the
  line runs on about 650 m, then splits: the **Thrissur line** curves south to the Bharathapuzha
  bridge, the **Palakkad line** runs on east. The **chord** is a short curve, about 0.5 km, from
  the Thrissur line about 1 km out (B cabin) to the Palakkad line about 1.5 km east of the
  station. Kozhikode–Palakkad trains run straight through; Thrissur–Palakkad trains use the
  chord or reverse; Kozhikode–Nilambur trains reverse.
- **Walayar ghat.** Two single lines on separate alignments, up to about 2.5 km apart, meeting
  at Walayar and Ettimadai (and at Kanjikode and Madukarai).
- **Ernakulam.** The Kottayam leg leaves the coast line about 0.9 km north of Ernakulam Jn; the
  C cabin chord leaves about 1.4 km north and both run east to D cabin.

## The several-lines model (M0)

### Axes
- Every line has its own chainage axis in a **slot**: the coast line (with its continuation north
  of Ernakulam) is slot 0, chainage about -197 km to +280 km. Slot k >= 1 starts at
  `base = 400 000 * k` metres; a line's positions are `base .. base + length` (length < 380 km).
- The slot of a position: `0 if s < 380 000 else floor((s + 20 000) / 400 000)`.
- Slots: 1 Kottayam (as today), 2 Palakkad, 3 Nilambur, 4 Guruvayur, 5 Shoranur chord,
  6 Ernakulam chord, 7-9 the ghat's second-line legs (below), 10+ spare.

### Switches
Each new line is behind a static switch on `Kerala` (`sim/layouts/kerala_coast.gd`), like
`north_line` and `branch_lines`: `palakkad_line`, `nilambur_line`, `guruvayur_line`,
`shoranur_chord`, `ernakulam_chord`. A line is built only when the lines it joins are built.
With all of them off the railway is today's, bit for bit.

### Line files (railway-defining, sealed with the day)
`data/routes/kerala_coast/lines/<id>.json`, as `kottayam.json`, plus:
- `slot`; `switch` (the static var's name); `requires` (line ids it joins: `""` is the coast).
- `junctions`: a list. Each joins one end of this line to a station throat on another line:
  `{end: "start"|"end", station, throat: "L"|"R", lane: "D"|"U", stem, other_s, other_lateral,
  heading, tag, single, depot_setback?}`. `tag` names the junction's nodes and is unique per
  line (Kottayam keeps `K`). `single`: the line leaves as a single line (no Down/Up split).
  Junctions on the same throat lane chain outwards (the second starts beyond the first).
- `cabins`: junction cabins inserted into another line where a junction is on plain line
  (Shoranur B cabin, Ernakulam C cabin and D cabin): `{code, name, line, s, yard_half}`. A cabin
  is a block station with only the running lines: signals, crossovers, no platforms, never a
  call. Its position may be moved from the real one where the game's throats need the room;
  say by how much.
- `terminus`: how the far end ends (`buffer` with a depot, or `portal`).
- `splits` (the ghat): `{lane, a, b, slot, diverge_s, converge_s, length_m, alignment,
  chainage, spans, bridges}`. Between stations `a` and `b` the section is an ordinary double
  line to the dispatcher (each track one way), but `lane`'s track follows its own alignment on
  its own slot, joined to the main axis at `diverge_s` and `converge_s`. Bridges and curves of
  that track are on its own axis.
- Stations carry `line`, `class` (`halt`, `roadside`, `large`, `heritage`; see
  `docs/station-buildings.md`), `state` (`KL`/`TN`), `local_name` in the local script
  (Malayalam in Kerala, Tamil in Tamil Nadu) and the Hindi name in `signs`.

### Frames
`sim/line_frames.gd` and its native copy (`RailTrack::frame_seen`) learn several frames. The
Kottayam frame keeps its exact arithmetic (so today's dispatching is unchanged). A position on
any other axis is seen through the shortest path of junction links between the two axes, unfolded
onto the observer's axis: beyond a junction the other line continues the observer's axis.

### Scenery
`data/routes/kerala_<line>/{elevation,tiles,index.json}`, as `kerala_north`. A tile there
replaces any earlier tile of the same key, so near a junction it must hold every corridor's
features. Rendering data never goes in `data/routes/kerala_coast/`. Researched bridge types go in
`data/terrain/bridge_types.json`.

## Stations on real life

For every new station: the mapped tracks at the station (running lines, loops, sidings, goods
lines, their spacing) from an OSM transect as `tools/maps/station_operations.py` does; platforms
from `railway=platform` ways (which roads they face, their length); platform counts and track
counts from the research and Wikipedia as checks; evidence recorded per road. Junctions with
the real arrangement (which end each line leaves, which side). Real station classes, sheds and
yards where the game can hold them. Where the game cannot hold the real thing, reconstruct and
say so in the line's doc.

## The ghat

The look is researched first (`docs/walayar-ghat.md`): forest type and density, cuttings and
their rock, streams and bridges, elephant underpasses and ramps, the reservoir, the state border,
Kanjikode industry, Madukarai cement works, the climb and the Western Ghats on both sides. Then
recreated from data: both real alignments, the real gradient, land cover from OSM, structures.

## Rules for the agents

- Each agent works in its own git worktree on its own branch (`C:\w\rest-<name>`, branch
  `rest/<name>`), commits there, never pushes. The lead merges.
- Heavy steps (reading the whole OSM extract with areas, scenery tiles, a full test run) take the
  lock: `mkdir C:\w\locks\heavy` succeeds -> run -> `rmdir`; otherwise wait.
- Native core only for tests and proofs (`TRAIN_GAME_NATIVE_CORE=1`); CPU only; no snapshot runs.
- Map pipeline: `.local/kerala-route/python` libraries with any 64-bit Python 3.12
  (`C:\Users\Gokul\.pyenv\pyenv-win\versions\3.12.0\python.exe`); `KERALA_ROUTE_CACHE` points a
  worktree at the main checkout's `.local/kerala-route` (read only: write your own work files
  under your worktree's `.local/`).
- Don't edit `game/main.gd`, `game/platform_audio.gd`, `game/geographic_world.gd`,
  `game/frame_trace.gd`, `game/launch.gd`, `game/depot_start.gd`, `game/door_control.gd`,
  `game/hud*.gd`, `game/world_view.gd`, `game/simulation_warmup.gd` (the main PC's).
