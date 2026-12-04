# The Guruvayur branch (M3, line `guruvayur`, slot 4)

Status (4 December 2026, branches agent): generator, line data and scenery root. Nothing in
`sim/` or `game/` is changed; the switch `guruvayur_line` and "Code needed" below are for the
core. **Nothing here has been looked at in pictures: this PC cannot render.**

```
python tools/maps/guruvayur_line.py plan       # -> data/routes/kerala_coast/lines/guruvayur.json
python tools/maps/guruvayur_line.py terrain    # -> data/routes/kerala_guruvayur/elevation  (heavy lock)
python tools/maps/guruvayur_line.py features   # OSM features in the corridor               (heavy lock)
python tools/maps/guruvayur_line.py tiles      # -> data/routes/kerala_guruvayur/tiles      (heavy lock)
```
`KERALA_ROUTE_CACHE` at the main checkout's `.local/kerala-route`; 64-bit Python 3.12; the
1 October 2026 extract (`southern-zone-261001.osm.pbf`, set in `tools/maps/branch_common.py`).

## What the map says

From the mapped track (`.local/rest/rails.json`, OSM 1 October 2026), measured on the game's coast
axis (the northern continuation: chainage negative northwards, lateral positive west):

- **The turnout** (OSM node 6031155665) is on the **west track** of the main line (the game's Up
  line, lateral 0) at coast chainage **-75,955**, **642 m north of Punkunnam's station node**
  (-75,313) and 2.65 km north of Thrissur's. A crossover (way 640191736, 137 m) runs from it
  south-east to the east (Down) track: trains from Guruvayur reach the Down line through it.
  Between Thrissur and the turnout there are only the two main tracks (transects every 250 m).
- **It leaves to the west at once**: 5.5 m off the main line 100 m out, 12 m at 200 m, 36 m at
  300 m, 131 m at 500 m (tightest radius about 430 m). It does not run beside the main line.
- **Single line throughout** (`passenger_lines=1`, `usage=branch`, electrified 25 kV), 20.9 km
  from the turnout to the buffer stop (OSM node 1166965713) beyond Guruvayur.
- **Stations**: Amala Nagar (AMLR, OSM node 10252989480) and Guruvayur (GUV, node 4760378950).
  No other station or halt is mapped, and the research found none (stations.md C). Official
  Thrissur–Guruvayur 22.63 km; the game's 22.76.
- **No crossing loop**: the AMLR transects (every 100 m over ±500 m) find one track only.

| Code | Name | Malayalam (OSM `name:ml`) | Hindi (draft) | Line chainage | km from TCR (official) | Height | Roads | Class |
|---|---|---|---|---:|---:|---:|---|---|
| (PNQ) | Punkunnam (junction) | പൂങ്കുന്നം | (on the Kozhikode line) | junction at 0 | 2.0 | | 2, unchanged | |
| AMLR | Amala Nagar | അമല നഗർ | अमला नगर | 4,699 | 7.57 (–) | 12.9 m | 1 (halt, face on the south-west side, where the station node is) | `halt` |
| GUV | Guruvayur | ഗുരുവായൂർ | गुरुवायूर | 19,895 | 22.76 (22.63) | 10.4 m | 3 platform roads, terminus | `roadside` |

### Guruvayur terminus (OSM transects and platform way)
| Road | Offset | Evidence |
|---|---:|---|
| 1 (main) | 0 | running line 1214493080; island platform (way 374730610, 508 m, laterals -0.3..+12) on its north-east side |
| 2 | +13.0 | siding 374730609 at +12.6..+13.8 m beside the island for 0.4 km |
| 3 | -5.4 | siding 640807377, 1,084 m, joined to the main at both ends (run-round); **its platform face on the south-west (building) side is reconstructed**: Wikipedia has 3 platforms / 4 tracks, OSM maps one island; the station node is 20 m south-west |

The fourth track (Wikipedia) is not mapped. The buffer stays where it is mapped (line chainage
20,715): the game's roads are 1,040 m long against a 508 m real platform, so the station centre
(19,895) stands 300 m + 520 m short of the buffer, 71 m south-east of the station node.
`terminus: {kind: buffer, station: GUV, end: R, buffer_s: 20714.8, road_end_s: 20414.8,
crossovers: false}`. Trains that end here need a depot (as Shoranur and Thrissur did,
`docs/kozhikode-line.md`): proposed a reconstructed `DEPOT_STATIONS` fan off the L-end single
line on the north-east side (`terminus.depot`), until real sidings are mapped.

**Building.** The research found **no source for a temple-style building** (stations.md C:
"Modern" in Wikipedia's infobox). GUV is `roadside` (a 3-platform terminus); a temple-town
facade would need new building data in `game/kerala_station_building.gd` once photos confirm it.

## How it joins the game

Punkunnam is a through halt in the game (platform roads at ±500 m, no crossovers), so a train from
Guruvayur could not reach the Down line. With `guruvayur_line` on:

- **Punkunnam becomes a block station** (`station_changes`: `through: false`): its two roads keep
  their offsets (Down -5.3 m east, Up 0), gain crossovers at both ends and end at ±520 m.
  Crossovers reach -76,078 (north) and -74,548 (south); the south ones end **354 m short of
  Thrissur's north stabling junctions** (Down -74,294, Up -74,194), which do not move. Thrissur's
  north fans (roads to -75,804..-75,994, 80–116 m either side) end south of the junction point.
- **Junction** `{end: start, station: PNQ, throat: L, lane: U, stem: 60, other_s: -76176.2,
  other_lateral: +10.6, heading: -1, tag: G, single: true}`: on the Up (west) line just outside
  the north crossovers, the branch on the outside (west), as the Kottayam line leaves Ernakulam.
  The junction point is **221 m north of the mapped turnout**. Trains from Thrissur run north on
  the Up line and diverge without crossing anything; trains from Guruvayur join the Up road
  southbound and cross to the Down line at Punkunnam's north crossovers (the real crossover is
  just south of the turnout).
- A 115 m turnout straight, then a reconstructed link (tightest radius 421 m, up to 112 m from the
  mapped curve) joins the mapped branch 1,475 m from the real turnout; from there the alignment
  is the mapped track (40 m Gaussian smoothing, largest shift 2.0 m).

## Line data (`lines/guruvayur.json`)

- `slot 4`, `base 1,600,000`, `switch guruvayur_line`, `requires [""]`, `tracks 1`,
  `line_speed_kmh 90` (Wikipedia: 90 km/h); `length_m 20,735`.
- Sections PNQ–AMLR and AMLR–GUV, single, `tracks: 1`.
- **Amala Nagar: `capacity_loop: false`** (schema addition). The game gives every single-line
  halt a crossing loop (`kerala_coast.gd` `_capacity_loop`); the real halt has none, so the
  branch is one block section from Punkunnam to Guruvayur (about 25 min end to end), as in
  reality (7 trains each way a day). Turning the rule on here would be a deliberate unreal loop.
- `curves`: one zone, line chainage 130–280, R 441 m, **85 km/h** (the reconstructed junction
  curve); the rest of the mapped branch is above 90 km/h.
- `gradients`: SRTM-derived, grade-limited at 1.25% (the same rule as the other lines): rail
  4.5–17.1 m. Several 200–800 m stretches sit on the 1.25% limit around Amala Nagar (chainage
  4.0–6.2 km, 8.8–10.6 km) and near Guruvayur (13.8–17.8 km), where the line crosses low
  laterite ridges between the kole paddies. **The real branch's gradients are not published:
  these are not surveyed.**
- Spans (OSM): bridges of 51, 20, 46, 2, 13 and 22 m (ways 561523470, 806351797, 560922637,
  970103598, 827274630, 826895541) and a 14 m `tunnel=yes` (way 1214493081: a road over the
  line, at 17.3 km). **Bridge types not researched**: nothing added to
  `data/terrain/bridge_types.json`; they keep the generic concrete deck.
- `transects`: the raw OSM cross-sections at AMLR and GUV every 100 m, as evidence.

Self-checks: station order rises; the alignment's first sample is the junction point on the coast
axis (within 5 cm); chainage equals the alignment length; the buffer lies beyond the last road.

## Scenery (`data/routes/kerala_guruvayur/`)

Elevation tiles (4096 m) only where no earlier root has one; scenery tiles (512 m) within 1.7 km
of the branch from OSM (land cover: paddy and kole wetland, coconut and other plantations,
towns, buildings, roads, streams, water). Near Punkunnam the corridor also holds the main line's
corridor (1.8 km), because a tile here **replaces the `kerala_north` tile of the same key**;
those keys are listed in `index.json` (`replaces_north_tiles`). The features come from the
1 October extract, the north root's from the 6 October one: a few days' OSM edits may differ
in the replaced tiles. **Not visually checked.**

## Code needed (core)

1. A line whose junction is on the **coast axis below zero** (the northern continuation) at a
   station's L throat, `single: true` (one lead, no Down/Up split).
2. `station_changes` applied only with the switch on: PNQ `through: false`.
3. `capacity_loop: false` on a line station's operations.
4. `terminus` `buffer` at the R end of the line's last station without crossovers, and a depot
   fan for GUV (`DEPOT_STATIONS`/`DEPOT_EXITS`), reconstructed.
5. Kilometre posts on the branch: `km_from_tcr` (official datum: Thrissur).

## Not verified / reconstructed

- Junction 221 m north of the real turnout; the first 1.5 km of the branch is a reconstructed link.
- Guruvayur's third platform face, its depot, its road lengths; Amala Nagar's platform side
  (from the station node, no platform way mapped).
- Rail heights (SRTM, grade-limited), bridge types, the station building style, Hindi names
  (drafts), Malayalam names are OSM's `name:ml` (not checked against nameboards).
- No pictures of anything.

Sources: OpenStreetMap contributors (ODbL 1.0), Geofabrik Southern Zone extract of 1 October 2026;
SRTM GL1 (NASA/USGS, public domain); the user's route research (`kozhikode-extension.md` 1.4/1.5,
`station-layouts.md`); `C:\w\shared\research\stations.md` section C (Wikipedia, erail.in,
Onmanorama).
