# Shoranur junction (M1): the real yard, the triangle and where the game puts it

Shoranur Junction (SRR) as the OpenStreetMap extract of 1 October 2026 maps it, against SRR as the
game builds it today (`lines/kozhikode.json`, R73), and the data that makes it real behind the new
switches. Generator: `tools/maps/shoranur_lines.py` (`survey`, `nilambur`, `chord`, `check`).
The Nilambur branch itself is in `docs/nilambur-line.md`.

**Nothing here has been looked at in the game.** This PC cannot render: every position below is
from the map and the layout arithmetic of `sim/layouts/kerala_coast.gd`, checked by the generator's
`check` step, not by `tools/look.gd`. The main PC must look at SRR, the chord, B cabin, the
Bharathapuzha bridges and the Nilambur junction.

Positions: "from SRR" is metres along the coast axis from the SRR station node (coast s -106033.0);
lateral + is right of increasing coast chainage, so at Shoranur's east end lateral - is north and
east. World x/z are the game's (UTM 43N, origin 642000/1102000, z southwards).

## What the map shows

| Mapped node | What | From SRR | Lateral | Heading |
|---|---|---:|---:|---|
| 5026951315 | last link from the west yard onto the Nilambur branch (57373433) | -537 | -7 | |
| 5996297963 | the branch way starts at the yard's **east** end and runs past platform 1 | +425 | -13 | |
| 5996298187 | end of the platform roads: the **Thrissur leg** and the **Palakkad leg** part | +598 | -1 | 100 / 95 |
| 5996987806 | Palakkad leg becomes **single** (827738579) | +738 | -78 | 84 |
| 571782439 | **B cabin**: the single Thrissur leg meets the chord's west track and the west Bharathapuzha bridge track | **+1223** (official 1.23 km) | -1 | chord leaves at 2 |
| 3842161530 | the chord's east track meets the **east** Bharathapuzha bridge (380920567) | +1240 | -16 | |
| 5996297904 | "E": the Palakkad leg, by crossover 635768007, joins the chord/Palakkad north track 380921196 | 1.47 km east of SRR | | |

- **The Kozhikode line enters from the west**; the coast axis runs on through the platforms.
- **The Nilambur branch leaves the west end on the north side.** It is the track of platform 1 (its
  OSM way starts at the yard's east end), swings in to 5.7 m beside the Down main 400-500 m west of
  the station, then runs beside the Kozhikode line 16-20 m to the north for 2.4 km (to -2370 m) and
  turns north between -2690 and -2940 m.
- **East of the platforms** the line runs about 600 m to the split (the brief said ~650 m): the
  **Thrissur leg** (single, 628 m) curves south to B cabin; the **Palakkad leg** runs straight on east
  (single, 869 m to E). The **chord** B cabin -> E (799 m) is mapped **double**: its two tracks are
  the Thrissur-Palakkad double line (two Bharathapuzha bridges, 15 m apart, +1237..+1534 m) that
  continues east as the Palakkad double line. Research (Kerala Kaumudi 2024): the triangle legs are
  "single for more than one kilometre"; doubling is sanctioned.
- So the brief's description holds with one correction: the real chord is not a short curve beside
  two double lines but the Thrissur-Palakkad main line itself; Shoranur hangs off it on two single legs.

### The real yard (transect at the station node, mapped offsets)

| Mapped offset | Track (OSM) | Platform |
|---:|---|---|
| -60.5..-55.9 | | **PF1**, side platform, the station building north of it |
| -53.9 | Nilambur branch track (57373433) | faces PF1 |
| -48.9 | siding 514576193 | faces PF2 (island -46.7..-23.7, 23 m wide) |
| -19.7 | siding 48504974 | faces PF2 |
| -14.7 | siding 514576190 | faces PF3 (island -11.4..-2.1) |
| +0.2 | Down main 331726226 | faces PF3 |
| +6.5 | Up main 827738572 | faces PF4 (island +10.6..+19.1) |
| +23.4 | siding 635768036 | faces PF4 |
| +27.6..+50.8 | 4 yard roads, 2 sidings (goods and coaching) | |

Platform areas run -50..+212 (PF1), -170..+274 (PF2), -236..+272 (PF3), -304..+239 (PF4) from
SRR. 7 platform faces, as the research says (PF 1-3 mainly for starting and terminating trains,
4-7 long distance; one terminal building on the north side). Wikipedia's 14 tracks is about what
the transect shows (14 within 60 m).

## SRR as the game builds it today

`kozhikode.json`: 7 roads, all 1.7-30.3 m from the axis: D main -5.3, U main 0, loops +12.5 (U),
-17.8 (D), +17.8 (U), -23.1 (D), +30.3 (U); islands at 0|12.5, 17.8|30.3 and -5.3|-17.8. Throats
782.5 m each way, crossovers to 1027.5 m; four stabling fans (LD, LU, RD, RU), exits LU and RD.
Platform numbers are the road order. Compared with the map: four of the real platform roads are
north of the mains, one south; today's yard has three south of the U main and two north of D, and
no platform at the building's side.

## The real yard in the game: `station_overrides/SRR.json`

Built **only when `nilambur_line`, `palakkad_line` or `shoranur_chord` is on** (it changes today's
railway, so it must not touch the prepared day with every new switch off). Game laterals are the
mapped ones minus 5.8 m (so the mapped Down main lies on the game's Down line).

| Road | Lateral | Lane | Real PF | Mapped | Evidence |
|---:|---:|---|---|---:|---|
| 1 | -5.3 | D main | 5 | +0.2 | Down main, PF3 island north of it |
| 2 | 0.0 | U main | 6 | +6.5 | Up main, PF4 island south of it |
| 4 | -17.8 | D loop | 4 | -14.7 | PF3 island south of it |
| 6 | -23.1 | D loop | 3 | -19.7 | PF2 island north of it |
| 8 | -54.8 | D loop, faces both sides | 1 (north) and 2 (south) | -53.8 / -48.9 | two mapped roads 4.9 m apart made one game road |
| 5 | +17.8 | U loop | 7 | +23.4 | PF4 island north of it |
| 9-12 | +23.1..+39.0 | storage | - | +27.6..+42.4 | goods and coaching roads (unconnected in the game) |

- **Throat lengths.** The west throat keeps 782.5 m (the Down side has four laddered roads; the last
  pair shares the outer ladder node, so road 8's 31.7 m slew is inside its 195 m transition). A
  fifth Down road would lengthen both throats by at least 100 m. PF1 and PF2 therefore share road 8.
- **The east fan moves in to 600 m** (`yard_half_R`), where the mapped platform roads end (+598 m).
  The east ladder's innermost node is then at +337.5 m, beyond the mapped platform ends (+274 m).
  East crossovers end at +745 (D) / +845 (U) instead of +927.5 / +1027.5. This is what makes room
  for the Palakkad junction (below).
- `platform_numbers` gives each face its real number (schema addition).

## The throats with every new line (from SRR, metres along the coast axis)

| From SRR | West (Kozhikode, L) | | From SRR | East (Thrissur, R) |
|---:|---|---|---:|---|
| -782.5 | west fan | | +600 | east fan (was 782.5) |
| -1027.5 | outer crossover, Down | | +640 | **Palakkad junction** joint on the Down line (`anchor: fan`) |
| -1087.5 | Nilambur junction joint (stem 60) | | +700 | Palakkad junction point, 5.3 m outside the Down line |
| -1225.5 | **Nilambur junction point**, lateral -10.6 | | +745 / +845 | outer crossovers D / U |
| -2537.5 | LD stabling fan junction (setback 1510 m) | | +965 | RD fan junction (palakkad_line only) |
| -4237.5 | LD fan roads end (Karakad's throat -4719) | | +1065 | RU fan junction |
| | | | +1237..+1534 | Bharathapuzha bridge |
| | | | +1351.5 | **chord junction point** (on the bridge, lateral -10.6) |
| | | | +1549 | B cabin north outer crossover |
| | | | **+2054** | **B cabin (SRRB)**, real +1223: **moved 831 m south** |
| | | | +2559 | B cabin south outer crossover (Vallathol Nagar's: +3317) |

- **Nilambur** (`lines/nilambur.json`): a Kottayam-style single junction at the west throat on the
  Down line (north side, where the branch runs). The LD stabling fan stands beyond where the branch
  turns north (`depot_setback` 1510 m, computed so no fan track comes within 10 m of the branch).
- **Palakkad** (recommendation in `lines/shoranur_chord.json` -> `palakkad_junction`; the palakkad
  engineer owns the line from the point east). A standard junction beyond the outer crossovers is
  already on the Thrissur curve, inside the triangle: every link from there to the east crosses the
  chord, or hooks back with 30-80 m radii (tried). With the east fan at 600 m and the joint 40 m
  beyond the Down fan node, a 60 m lead, a 300 m left arc and a transition join the mapped single
  leg at world (-1764.7, -87607.9), 420 m along it from node 5996987806 (the palakkad axis
  origin today); tightest 300 m, 43 m from the chord at the closest. Recommended **double**: A cabin's
  west throat hosts the chord junction and the builder puts junctions on double throats only.
- **B cabin** moves south of the river: the east throat (to +845 m) and the bridge (from +1237 m)
  leave no room for a cabin's 260 m roads and 245 m crossovers north of it. Its north crossovers
  start just off the bridge; the chord's stem, lead and point run back onto the bridge, where the
  mapped chord track is the east bridge. With crossovers only at its south end (a schema option; a
  northbound train crosses to the Down line there for the chord, nothing uses the north ones) it
  could stand 245 m nearer, 586 m from the real place.
- **Stabling.** RD: kept with palakkad_line (clear of the link); **not built with shoranur_chord**
  (its lead would cross the chord at the north end of the bridge, and B cabin leaves no room to set
  it back): exits then LU and RU instead of LU and RD. RU unchanged in position (+1065), west side.

## The chord (`lines/shoranur_chord.json`, slot 5, switch `shoranur_chord`, requires coast and palakkad)

972 m from the junction point on the bridge: 100 m easing out to the mapped east bridge track (16 m
east of the axis), the east bridge's north end, the mapped chord curve (827738575, 827738574) and
380920566 to beside the Palakkad line's north track, 61 m east of E. Tightest radius 343 m; 60 km/h.
Bridges: the east Bharathapuzha bridge (first 118 m, OSM 380920567) and a 32 m bridge (827738574).

- **Single in the game, double on the map.** Both ends are junctions with one turnout each; the
  coast already carries the chord's west track traffic on its double line; a second chord track
  would need a second bridge beside the coast's. At 60 km/h a train occupies it for about a minute.
- **A cabin (SRRA)** on the palakkad axis, s 1461.3 on the palakkad engineer's axis of 4 December
  (world -731, -87530), just east of the abandoned Bharathapuzha halt; the chord joins its west
  throat on the Up side at s 758.3, 4.92 m right of the axis (where the mapped chord track runs).
  The real A cabin's km was not found.
- Self-checks (`check`): the chord starts exactly on the coast junction point (0.00 m, heading 0.4 deg
  off), ends exactly on the palakkad junction point (0.00 m) and on the mapped chord track (0.00 m).

## Code needed from core (not in the as-built M0)

1. `station_overrides/SRR.json`: replace SRR's roads when any of the three switches is on; honour
   `yard_half_R` (a per-end fan distance) and `platform_numbers`/`platform_sides` per road.
2. Junction `anchor: "fan"`: the joint `stem` m beyond the station's lane fan node, before the
   crossovers (the Down crossover chain then starts from the joint).
3. Optional `crossovers: ["R"]` on a cabin (B cabin 245 m nearer its real place).
4. Depot changes per switch: `no_depot RD` and DEPOT_EXITS SRR `["LU","RU"]` with shoranur_chord.
5. Nilambur: `capacity_loops: false` per line (the branch's halts must stay halts),
   `line_speed` per line/section and `speed_zones` (mapped OSM maxspeed), `class` on stations.

## Sources

- Map data © OpenStreetMap contributors, ODbL 1.0 (Geofabrik Southern Zone, 1 October 2026, MD5
  ee478a7d5581b887625f8fc792c23fd4). Terrain NASA/USGS SRTM GL1 (public domain).
- The user's route research (`kozhikode-extension.md` 1.4, `station-layouts.md` 1) and
  `C:/w/shared/research/stations.md` (section D): official 1.23 km for SRRB, single triangle legs,
  platform use, SRRA's existence.
