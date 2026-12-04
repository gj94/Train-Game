# The Ernakulam C cabin – D cabin chord (M4, line `ernakulam_chord`, slot 6)

Status (4 December 2026, branches agent): generator and line data only. Nothing in `sim/` or
`game/` is changed; the switch `ernakulam_chord` and everything below the "Code needed" heading
are for the core. **Nothing here has been looked at in pictures: this PC cannot render.**

```
python tools/maps/ernakulam_chord.py plan     # -> data/routes/kerala_coast/lines/ernakulam_chord.json
```
(`KERALA_ROUTE_CACHE` at the main checkout's `.local/kerala-route`; the 64-bit Python 3.12.)

## What the map says (OSM, Geofabrik Southern Zone 1 October 2026)

Measured on the game's coast axis (coast chainage, metres; negative is north of chainage 0,
which is 744 m north of Ernakulam Jn's station node; lateral positive is west):

| Mapped feature | OSM | Coast chainage | Notes |
|---|---|---:|---|
| Ernakulam Jn station node | node 4760378949 | +744 | |
| Kottayam leg leaves the east track | way 640487672 | -53 | single way, R about 205 m, 1.1 km to D |
| Chord, first track, leaves the east track | way 640487631 / 640487666 | -706 | 0.29 + 0.77 km |
| Chord, second track (`passenger_lines=2`), leaves the east track | way 640487634 | -906 | 1,232 m to D; crossover 640487629 to the west track here |
| Chord and Kottayam leg meet the double Kottayam line (D) | ways 640487634 / 640487672 end | -390..-400, 884 m east | the three tracks run side by side for about 0.6 km before D |
| Ernakulam D Cabin station node | node 9924628170 (`ref=ERSD`) | -204, 1.4 km east | 570 m east of where the tracks meet |
| Ernakulam Town station node | node 4760378948 | -1,811 | |

So: C cabin is 1.45–1.65 km north of Ernakulam Jn and 0.9–1.1 km south of Ernakulam Town
(research: "about 1.0 km south of ERN"); the chord is **double** (one way tagged two tracks, plus
a separate track; IRI lists both cabins as double electric line) and about 1.2 km long with a
tightest radius of about 200 m; D is about 2.5 km from ERS along the Kottayam leg (research: 2.5 km).
Both legs run east; they do not cross.

## What the game has there

- Ernakulam's north throat is longer than the real one: its Up-side (east) crossovers end at
  -301, the Kottayam junction stem joint is at -361 and the Kottayam junction point at -499.
- The game's **Kottayam leg** (`lines/kottayam.json`, reconstructed) leaves 0.45 km further north
  than the real leg and loops north to coast chainage -913 (lateral up to 350 m east) before
  heading east. It runs where the real chord runs (its chainage 200–600 is within 0.2 km of
  the real chord's west half).
- Ernakulam's **east stabling fan** (depot_setback 740): junction -1101 on the east track, lead
  to its gate at -1481 (96 m east), four roads to -2711..-2801. The west fan: junction -729,
  roads to -2339..-2429, 89–116 m west.
- **Ernakulam Town** is a through halt at -1811 with 1 km platform roads (-2311..-1311).

## Where the chord can go (checked by the generator)

A train from the north to Kottayam runs south and must end up heading east along the Kottayam
line, so the chord leaves the coast line heading south and turns east (left). The game's Kottayam
leg encloses the strip between the coast line and its loop from -499 to -913: a chord that turns
east south of about -1100 is caught inside it and would have to cross the leg. The generator tries
constant-radius curve–straight–curve paths of 190–300 m radius to every point of the Kottayam
line from chainage 300 to 1,800:

- from Ernakulam Town's ordinary south outer node (junction point -948): **nothing fits**;
- from Ernakulam Town's south platform-road end (stem 20 m, junction point -1133): a chord of
  **378 m, radius 200 m**, joining the Kottayam line at its chainage **525** from the north side.

So **C cabin is worked from Ernakulam Town's south throat**, and the chord leaves inside ERN's
crossovers. This is also how the real chord is used: trains from the north to Kottayam skip ERS
and call at ERN (12626 Kerala Express: ERN → ERSC → ERSD → Tripunithura, stations.md D).

| | Real | Game | Moved |
|---|---|---|---|
| C (chord leaves the coast line) | -706 (first track), -906 (second) | joint -1271, junction point -1133 | 227–427 m north |
| Chord | double, 1.2 km, R about 200 m | double, 378 m, R 200 m | shorter: the game's Kottayam leg already covers its west half |
| D (chord meets the Kottayam line) | Kottayam axis 1,378 (241 m off the game's leg) | junction point 525 | 853 m west along the game's leg |
| D cabin (ERSD) | node at Kottayam axis 1,905 | cabin centre **1,488** (2.73 km from ERS) | 417 m west of the node |

### C: Ernakulam Town as the junction station (only with `ernakulam_chord` on)
- ERN becomes a block station (`station_changes`: `through: false`): its two roads keep their
  offsets (Down -5.3 m east, Up 0) and gain crossovers at both ends; roads end at ±520 m instead
  of ±500. North crossovers reach -2576, south ones -1046.
- Junction: `{end: start, station: ERN, throat: R, lane: D, stem: 20, anchor: fan, other_s:
  -1133.4, other_lateral: -15.9, heading: 1, tag: C, single: false}`. `anchor: fan` is new: the
  stem starts at the Down road's south end node (`ERN_RD`, -1291.4), not at the outer crossover
  node, so the turnout (joint -1271.4) stands between the road end and the crossovers XRD0/XRD1
  (-1166/-1146). A train from the chord to the north runs onto ERN's Down road (station roads
  are worked both ways), calls, and crosses to the Up line at ERN's north inner crossover
  (Down at 25 m to Up at 125 m beyond the north road end). A train from the north to the chord
  calls on the Down road and runs straight onto the chord.

### D: a cabin inserted into the Kottayam line (only with `ernakulam_chord` on)
- `cabins: [{code: ERSD, name: Ernakulam D Cabin, line: kottayam, s: 1488.0, yard_half: 520}]`:
  a block station with the two running lines only (signals and crossovers at both ends, no
  platforms, never a call), on the Kottayam axis (slot 1, positions 400,000 + s).
- Junction: `{end: end, station: ERSD, throat: L, lane: D, stem: 60, other_line: kottayam,
  other_s: 525.0, other_lateral: -15.9, heading: 1, tag: D, single: false}`: on the Kottayam
  Down line (the north track, -5.3), at the cabin's west end. Its L outer node is at 723, its R
  outer at 2,253; the Kottayam junction's own turnouts at Ernakulam are at 100, Thrippunithura's
  throat starts about 7.6 km further on.
- **Inserting ERSD changes today's railway** (the ERS–Thrippunithura section splits in two, with
  new signals and crossovers), so it must be built **only when `ernakulam_chord` is on**; with it
  off the Kottayam line is exactly today's (sections `kottayam_sections_when_on` in the file).
- A train from Kottayam to the north runs on the Up line (south track), crosses to the Down line
  at the cabin's west-end inner crossover, and takes the chord.

### What must move: Ernakulam's east stabling fan
The chord crosses the east fan's lead (junction -1101, 16 m east of the chord's point at
-1133), and ERN's new outer Down crossover (-1146) would stand only 45 m from that junction. With `ernakulam_chord` on, **`ERS` gets `no_depot: [LU]`** and
the fan is rebuilt elsewhere (`station_changes[1].replacement`): proposed as a four-road fan off
**D cabin's Kottayam-side (R) end, Up side (south)**, where the real Ernakulam marshalling yard and
coaching lines lie (OSM yard ways along the Kottayam line east of ERSD). Trains that end at
Ernakulam from the north reach it from ERS's north throat through the Kottayam junction (about
3 km). Dropping the fan instead is known to fail: in R71 terminating trains then crossed the
throat to the other fan and the single line jammed by mid-afternoon (`docs/kottayam-line.md`).
**The day must be re-checked with the fan moved** (M5).

## Data (`lines/ernakulam_chord.json`)

`slot 6`, `base 2,400,000`, `switch ernakulam_chord`, `requires ["", "kottayam"]`, `tracks 2`,
`length_m 378.3`, alignment/chainage from the C junction point to the D junction point
(heights pinned to both lines, 4.5–5.0 m), one double section ERN–ERSD (Down -5.3, Up 0), no
stations, no bridges (none mapped on the chord), `curves` (the game's curve rule: R 200 m is
55 km/h), `mapped` (every real point above, on both axes), `reconstruction`.

Self-checks in the generator: both ends lie on their lines' junction points to 0.000 m (laterals
-15.90 on both axes); the chord never crosses the Kottayam line before its end and keeps 12 m
from the coast tracks once diverged; D cabin stays clear of Thrippunithura; chainage matches the
alignment length.

## Scenery

No new root. The chord lies inside the corridors already in `kerala_north`/`kerala_inland`/
`kerala_coast`; it crosses scenery tiles **-2_-5, -2_-4, -1_-4** (512 m), identical in all three
roots. Like the Kottayam leg's reconstruction, it runs through mapped city blocks. **Not visually
checked.** If the main PC sees buildings on the chord, the fix is a root
`data/routes/kerala_ernakulam_chord/` holding complete copies of those three keys (coast,
Kottayam, north and chord features) with the buildings on the chord's formation removed: a later
root's tile replaces same-key tiles. Rendering data stays out of `data/routes/kerala_coast/`.

## Code needed (core)

1. `junctions` with `anchor: "fan"` (stem from the road-end node, inside the crossovers) and
   `other_line` (a junction onto a line other than the coast: here the Kottayam axis).
2. `cabins` on the Kottayam axis, built only with the switch on, splitting that line's section.
3. `station_changes`: `through: false` for ERN (crossovers, signals) and `no_depot` for ERS
   with the replacement fan off ERSD's R end (a depot fan at a cabin: `DEPOT_STATIONS`-style
   with `DEPOT_EXITS` towards ERS).
4. Frames: the chord is a two-ended line (coast at the start, Kottayam at the end); positions on
   it unfold onto either neighbour. At C the sense is coast +1 = chord +1; at D chord +1 =
   Kottayam +1.

## Not verified

- Everything about the game chord is reconstructed; only the real points in the table are
  mapped. The chord's real length and its side-by-side run with the leg cannot be kept because
  the game's Kottayam leg is where the real chord is.
- ERSD's cabin position is chosen by the game's throat lengths, not the real cabin's.
- No pictures: the chord's look, the buildings it runs through and the moved fan are unchecked.

Sources: OpenStreetMap contributors (ODbL 1.0), Geofabrik Southern Zone extract of 1 October
2026; SRTM GL1 (NASA/USGS, public domain); the user's route research (`station-layouts.md`) and
`C:\w\shared\research\stations.md` section D (India Rail Info via the user's notes, Onmanorama).
