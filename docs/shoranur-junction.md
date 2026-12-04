# Shoranur junction (M1): the real yard, the triangle and where the game puts it

Shoranur Junction (SRR) as the OpenStreetMap extract of 1 October 2026 maps it, against SRR as the
game builds it today (`lines/kozhikode.json`, R73), and the data that makes it real behind the new
switches. Generator: `tools/maps/shoranur_lines.py` (`survey`, `nilambur`, `chord`, `check`).
The Nilambur branch itself is in `docs/nilambur-line.md`.

**Nothing here has been looked at in the game.** (Positions below are measured on the built railway against the map by `tests/test_rest_of_map.gd`.) This PC cannot render: every position below is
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

## The real Shoranur end in the game (5 December: `palakkad_line`, `shoranur_chord`)

The user (4 December): "as close to real life as we can do". The game now holds the mapped
arrangement: the **Thrissur-Palakkad main line is double all the way** (over both
Bharathapuzha bridges and the chord), and **Shoranur hangs off it on two single legs**. The
coast axis still runs through the Shoranur platforms (Kozhikode side) and on along the Thrissur
leg, so with every switch off nothing changes (bit-identical; A/B and the second-line/north-line
signatures). The real east end is built whenever `palakkad_line` is on (the chord needs it);
with `nilambur_line` alone the east end is as before (double, fans RD/RU).

| Place (OSM node/way) | Mapped | Game | Off by |
|---|---|---|---:|
| East split: the Palakkad leg leaves the Thrissur leg (5996298187) | +597.8 m from SRR | `SRR_PJ` +597.8 (the Palakkad junction's joint, on the single line) | 0.7 m (the coast axis is 0.7 m from the node) |
| Thrissur leg, split to B cabin (635768015, 635768027) | 628 m, single | coast single section `SRR_SRRB_M*` 625.5 m | track within 2.8 m |
| Palakkad leg, split to E (1180723011, 827738579, crossover 635768007) | 869 m, single | lead `SRR_PLEAD` + single section `SRR_SRRA_M*` 869.2 m | track within 1.1 m |
| B cabin junction (571782439): the leg meets the west bridge track (Up) and the chord's west track | +1223.3 m (official 1.23 km) | `SRRB_LM` +1223.3 | 0.74 m |
| B cabin crossover, west to east track (380928876) | +1550 .. +1718 | `SRRB_XOVER_L0` | 0.07 / 0.05 m at its ends |
| East Bharathapuzha bridge track (380920567) | 15-16 m east of the west track | B cabin's Down throat knots | within 1.5 m |
| A cabin junction E (5996297904): the leg lands on the north track (Down) | palakkad s 828.4 (869 m from the split) | `SRRA_LM` | 0.02 m |
| A cabin crossover, south to north track (514576194) | E+51 .. E+118 | `SRRA_XOVER_L0` | 0.05 / 0.03 m |
| The chord: double, B cabin to E (west track 827738577/827738576/380921196; east 827738575/827738574/380920566) | 799 m (west track) | `SRRB_SRRA_D*` 799.3 m, `SRRB_SRRA_U*` 783.5 m | within 3.6 m |

**How it is built** (docs/rest-of-map.md, "Plain-line junctions"):
- **Shoranur's east end is single** (`station_overrides/SRR.json` `switch_fields.palakkad_line`):
  the east fan 440 m out, the single line's node `SRR_RM` 100 m beyond (`single_lead_R`), and the
  Palakkad junction (`lines/palakkad.json` `junctions[0]`, lane `M`) with its joint at the split.
  The Palakkad axis starts on the mapped leg 40 m beyond the split and runs single to A cabin as
  one block, its lateral eased onto the north track by the builder's smoothstep (the axis was
  generated so that track = mapped leg).
- **B cabin and A cabin are plain-line junctions** (`cabins` in `lines/palakkad.json`): the leg
  ends at the junction point on the mapped node; each lane follows its mapped knots to the
  cabin's roads; the one mapped crossover; nothing else (no station crossovers). A line running
  on through the junction (`kind: "through"`, the chord) continues the lanes: at B the chord's
  Down line (west track) continues the coast's Up line, its Up line (east track) the coast's Down
  line over the east bridge; at A both lanes run on as the Palakkad line's.
- **Through trains**: Thrissur-Palakkad trains run B cabin, the chord and A cabin on double track
  and never touch Shoranur station or the legs (tested: route and a run). Trains into Shoranur
  from either end use the legs (tested both ways; the reversing logic is rest/shoranur's).
- The cabins' **roads** (a game cabin needs room for a train to wait: 2 x 520 m) are the running
  lines just beyond the crossover: B cabin +1798..+2838 m from SRR (Vallathol Nagar's throat
  starts at +3317), A cabin 142..1182 m beyond E. Their station points (`s`) are the middle of
  those roads, not the junction; the junction node holds the real position.
- **Stabling**: no fan can hang off a single leg: with the Palakkad line Shoranur keeps the two
  west fans (LD, set back 1510 m with the branch; LU), both with exit signals (`depots.exits`).

### Still departs from the map (with every switch on)

| What | Map | Game | By | Why |
|---|---|---|---:|---|
| Shoranur east throat topology | Down/Up mains converge near +560 m; the Palakkad leg is also fed directly by the north roads (1316519436, joins at +738 m); a second track (827738582) joins the Thrissur leg at about +690 m | all roads converge at `SRR_RM` (+540 m), then the split (+597.8) | one convergence instead of two feeds per leg | the builder's single end is one lead per lane to one node; every road still reaches both legs |
| Inner east platform roads (6, 8) | platforms end +212..+274 m | ladder from +177.5 m (fan +440) | 35-97 m | the east fan must stand before the split |
| B cabin roads, Down lateral | east track -5.5..-11 m beyond the crossover | -8.54 (median) | up to 3.1 m | a cabin road has one lateral |
| Coast Down line south of B cabin to Vallathol Nagar | -8..-10 m | -5.3 (kozhikode.json, R73) | 3-5 m | the coast's own spacing, not changed here |
| Chord Up line near A cabin | south track 5.9 m from the north track at E | ends on the palakkad axis (5.2 m) | up to 3.6 m | the chord ends exactly on the Palakkad line's Up line |
| Stabling | coaching/goods yard roads south of the mains (roads 9-12), the west yard | reconstructed 4-road fans LD (1510 m out with the branch) and LU; RD/RU only with the branch alone | (reconstructed) | the builder has no stabling off station ladders; mapped yard roads stay unconnected storage |
| A/B cabin station points | the cabin is the junction | the middle of the roads, 1095 m (B) / 662 m (A) beyond the junction | (label only) | dispatcher arithmetic works on a station's point and half-length |

Superseded by this (4 December): B cabin 831 m south of the river, the single chord, the Palakkad
link from the east fan with a 300 m arc, the double Palakkad start, the dropped RD fan with the chord.

## Nilambur

`lines/nilambur.json`: a Kottayam-style single junction at the west throat on the Down line
(north side, where the branch runs). The LD stabling fan stands beyond where the branch turns
north (`depot_setback` 1510 m, computed so no fan track comes within 10 m of the branch): a
reconstruction, kept (the real stabling is in the yard, see above).

## Sources

- Map data © OpenStreetMap contributors, ODbL 1.0 (Geofabrik Southern Zone, 1 October 2026, MD5
  ee478a7d5581b887625f8fc792c23fd4). Terrain NASA/USGS SRTM GL1 (public domain).
- The user's route research (`kozhikode-extension.md` 1.4, `station-layouts.md` 1) and
  `C:/w/shared/research/stations.md` (section D): official 1.23 km for SRRB, single triangle legs,
  platform use, SRRA's existence.
