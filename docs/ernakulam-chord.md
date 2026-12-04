# The Ernakulam chord (M4) and the Kottayam line's real north end

Status (5 December 2026, branches-real, branch `rest/branches`): **builds and runs** behind
`Kerala.ernakulam_chord` (off in committed code) on the mapped track. With the switch off the
Kottayam line is today's, to the bit. Tests: `tests/test_branches.gd`; trial:
`tools/trial_new_lines.gd --on=ernakulam_chord`. **Nothing here has been looked at in pictures:
this PC cannot render.**

```
python tools/maps/ernakulam_chord.py plan   # -> lines/ernakulam_chord.json (+ kottayam_north), lines/ernakulam_chord_up.json
```
(`KERALA_ROUTE_CACHE` at the main checkout's `.local/kerala-route`; 64-bit Python 3.12 with `-I`.)

## What the map says (OSM, Geofabrik Southern Zone 1 October 2026)

On the game's coast axis (chainage negative north of 0, which is 744 m north of Ernakulam Jn's
station node; lateral positive west):

| Mapped feature | OSM | Coast chainage | Notes |
|---|---|---:|---|
| Kottayam leg leaves Ernakulam Jn's east platform track | way 640487672 | **-53.1** | single, 1,107 m, R about 196 m |
| Chord's southbound track leaves the east (Down) main | way 640487634 | **-906.0** | 1,232 m, R about 199 m |
| Crossover, east (Down) end -> west (Up) end | way 640487629 | **-841.6 -> -909.9** | northbound trains off the chord |
| Chord's northbound track joins the east (Down) main | ways 640487631 + 640487666 | **-705.9** | 1,052 m, R about 193 m |
| Leg and chord meet the double Kottayam line | ways 640487672 / 640487634 / 640487666 end | -390..-400, 884 m east | the chord's tracks continue as the double line; the leg joins its Up (south) track through crossover 640487664; crossover 640487670 (Up to Down) just east |
| Ernakulam D Cabin | node 9924628170 (`ref=ERSD`) | Kottayam (new) **1,581.0** | 68 m south of the line, in the yard; 577 m east of the meeting |

Left-hand running: the east track is the Down (southbound) line, the west track the Up. A train
from the north to Kottayam turns off the Down line at -906; one from Kottayam to the north comes
off the chord onto the Down line at -706, runs north on it to -842 and crosses to the Up line at
-910.

## What the game builds (`ernakulam_chord` on)

- **The Kottayam line's north end re-laid** (`kottayam_north` in `lines/ernakulam_chord.json`,
  applied by `Kerala._kottayam_north`): the leg leaves Ernakulam Jn's Up-side (east) fan at the
  mapped turnout (fan junction `ERS_KJ`, stem 5 m: **-53.4**, mapped -53.1), single, along the
  mapped leg to D cabin; from there the mapped double line to old Kottayam chainage 2,400 (the
  old alignment is the mapped track from there, within 1 m). The new end is 313.2 m shorter:
  every Kottayam position beyond moves 313.2 m down the axis, in space not at all (test). The
  game's old leg, reconstructed in a loop to coast -913 where the real chord runs, is gone.
- **D cabin (`ERSD`)** a block station of the Kottayam line at its mapped node (0 m along the
  line): two roads, 520 m fans, crossovers at its east end only, never a call. Its west end
  takes the single leg (`single_lanes: [U]`: onto the Up road, as the mapped leg joins the Up
  track) and the chord's two tracks straight into its fan nodes (`anchor: "road"`); the fan is
  57 m east of the mapped meeting point.
- **The chord as two one-way lines on their own mapped tracks**: `ernakulam_chord` (slot 6,
  southbound, C -> D, 1,148 m + leads) and `ernakulam_chord_up` (slot 10, northbound, D -> C,
  966 m + leads), each `one_way` (one track of a double line: signals one way, not a single line
  to the dispatcher), line speed 55 km/h (R about 200 m).
- **C: two junctions on plain line** (`plain: true`) on the Down line between Ernakulam Town
  and Ernakulam Jn at the mapped turnouts (**-906.0** and **-705.9**) with the mapped crossover
  (**-841.6 -> -909.9**), the Down line between -841.6 and -705.9 worked both ways. Controlled
  signals: `ERN_ERS_D0-H` (Down, before -906), `ERN_ERS_U1-H` (Up, before the crossover),
  `ERSC_ERSD_U_M0-NH` (off the chord); the Down line's next signal is Ernakulam Jn's home.
- **Ernakulam Town stays the through halt it is.**
- **Ernakulam Jn's east stabling fan is not built** (`depot_rules: ERS no_depot LU`): it was a
  reconstruction north of the throat on the east side, where the real chord runs. Its west fan
  stays.

Routes (tests): Aluva -> Ernakulam Town -> chord -> D cabin -> Thrippunithura -> Kottayam and
back without touching Ernakulam Jn; Ernakulam Jn -> leg -> Kottayam and back as today.

## Still departs from the map

| What | Game | Mapped | By |
|---|---|---|---:|
| The game's double line at C (coast axis) | Up 0, Down -5.3 | west +4.8, east -0.1 | about 5 m east |
| Ernakulam Jn's east road the leg leaves | lateral -16 | -9.8 | 6.2 m |
| Leg / chord tracks near their turnouts | moved sideways onto the game's tracks, tapering over 300 m | | 6.2 / 5.2 / 4.8 m at the turnout |
| The first 80 m of each chord track, 100 m of the leg | a lead on the coast axis | the mapped curve | < 1 m at its ends |
| The chord tracks' last 60 m | a lead into D cabin's fan, on the Kottayam axis | the mapped track | 2.4 / 2.0 m at the joint |
| D cabin's west fan | 57 m east of the meeting point | where the tracks meet | 57 m |
| The leg's join to the double line | D cabin's Up fan node (+ its single-line split 200 m west) | crossover 640487664, 0.1-0.2 km west of the meeting | about 0.1-0.2 km |
| Crossover Up <-> Down east of the meeting (640487670) | D cabin's east-end crossovers | just east of the meeting | about 1.1-1.3 km |
| The main line north of Ernakulam Jn (lines/kozhikode.json: a 2.2 km straight and a reconstructed curve) | on the game's coast axis | the mapped west track | 0-8 m to -2,000 (Ernakulam Town's tracks within 5 m; its station node stands 33 m west of the track); 52-124 m from -2,250 to -3,500 (where the game's west stabling roads are); under 1 m from -3,750 |
| Ernakulam Jn's north stabling | the reconstructed west fan (junction -729, roads to -2,339..-2,429, 89-116 m west) | none there; the coaching yard is east of the station, south of the leg | see below |
| Ernakulam Town's sidings (640487618, 640487624) | not built | mapped | |
| The Ernakulam marshalling yard at D | not built | mapped (about 30 yard roads) | |

**Why Ernakulam Town and the north stabling stay as they are.** The game's coast line north of
Ernakulam Jn is a 2.2 km straight with a reconstructed curve to 4.5 km (lines/kozhikode.json)
so that Ernakulam Jn's west stabling fan fits beside it; the mapped main line runs where that
fan is. Laying the coast axis on the mapped track between -2,100 and -3,700 (a switched override of the
continuation, as `kottayam_north` does for the Kottayam line) puts the line through that fan, and with the east fan gone
Ernakulam Jn would have no stabling at its north end. The real coaching yard lies east of the
station between its platforms and the leg (yard ways 285881579, 640552570-600) and the yard
line 640487681 along the leg to the marshalling yard at D; the builder has no yard of that
shape (its fans run 1.8 km out from a throat). That is the next step: a yard beside a station
or off the leg, then the coast override, then Ernakulam Town on its node. **The day (M5) must be
re-checked with the east fan gone** (R71: dropping a fan made terminating trains cross the
throat and jammed the single line).

## Data

- `lines/ernakulam_chord.json`: slot 6, `requires ["", "kottayam"]`, `companions
  ["ernakulam_chord_up"]`, one `one_way: 1` single section ERS -> ERSD (`edge_prefix`
  `ERSC_ERSD_D`), junctions `[plain at C (tag C1), road into ERSD_LD (tag CD)]`, `mapped`,
  `kottayam_north`, `depot_rules`, `reconstruction`.
- `lines/ernakulam_chord_up.json`: slot 10, `one_way: -1`, junctions `[plain at C (tag C2) with
  the crossover and the both-ways piece, road into ERSD_LU (tag CU)]`.
- Heights: SRTM-derived, pinned to both lines. No bridges mapped on the chord or the leg.
- Scenery: no new root. The re-laid leg and the chord run on the mapped formation inside the
  existing corridors (`kerala_north`, `kerala_inland`, `kerala_coast`); the old tiles were made
  around the game's old leg. **Not visually checked**: if buildings stand on the real leg or the
  chord, a root `data/routes/kerala_ernakulam_chord/` loaded only with the switch is the fix.

Sources: OpenStreetMap contributors (ODbL 1.0), Geofabrik Southern Zone extract of 1 October
2026; SRTM GL1 (NASA/USGS, public domain); the user's route research (`station-layouts.md`) and
`C:\w\shared\research\stations.md` section D (India Rail Info via the user's notes, Onmanorama).
