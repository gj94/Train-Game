# The new day: Kerala Round the Clock on the whole researched map (M5, 5 December 2026)

Branch `rest/shoranur` (other PC), from `route/rest-of-map`. The user: "Deliver the whole thing
by 10AM including a new timetable with more trains and coverage of new routes"; standing goals:
lively, plenty of overtakes, no pointless holds, "as close to real life as we can do".

## The railway of the new day

The five further lines are **on by default** (`sim/layouts/kerala_coast.gd`: `palakkad_line`,
`nilambur_line`, `shoranur_chord`, `guruvayur_line`, `ernakulam_chord`), in one commit of its
own. Today's (R101) railway:

- environment variable `TRAIN_GAME_TODAYS_RAILWAY=1` (every tool and the game), or
- `Kerala.todays_railway()` in code (tests and tools; `todays_railway(false)` turns them on).

`tests/run_tests.gd` calls `Kerala.todays_railway()` before every test: the suite pins the R101
railway's signatures and behaviour; the tests of the new lines switch them on themselves. That
is the only test change.

## How the day is authored

`tools/author_round_the_clock_timetable.gd` as before (`--check` prints REPRODUCED). With the five
lines on it adds the new day's rows (`tools/timetables/kerala_round_the_clock.gd`):

- `EXTRA_PATTERN`: more trains on the lines of the day, in the old row form.
- `ROUTES`: trains over any of the lines, as waypoints ("X" calls, "~X" passes, "X!" calls
  and reverses, `@N`/`@S`/`@C` the portals beyond Kozhikode, Nagercoil and Coimbatore Jn),
  with their other calls ("all", a class, or a list).
- `GENERAL_TERMINALS`: platform limits at the new termini for those trains.

Planning (`tools/timetables/kerala_overtakes.gd`, `path_planner.gd`):

- **Phases.** The 356 services of the day are planned first, exactly as before (same rows,
  same order, same rules); the new trains (phase 1) are numbered after them and planned after
  them, in precedence order, around them. So the day's own trains keep their plan except where
  the railway itself changed (below).
- **Several lines in the planner.** A route row's nodes are every station it passes over any
  line (shortest way over the station graph: each line's stations in order plus the junction
  links SRR-SRRA, SRRB-SRRA (Shoranur chord), SRR-VDKS, PNQ-AMLR, ERN-ERSD (Ernakulam chord),
  ERS-ERSD and MVLK-KYJ). Each node carries its running direction on its own axis; a junction
  leg is timed as given. Same-direction rules (headway, overtakes in loops, catching) apply
  where two trains run the same way at a station; single-line blocks are compared by the
  station pairs they cover, so crossings on the Nilambur and Guruvayur branches and Shoranur's
  single legs are planned, and a single block holds one train at a time either way. The new
  lines' sections get their own line speeds (Palakkad 110, Nilambur 85, Guruvayur 90 km/h).
- **The Walayar ghat:** the elephant limits by the clock (65 km/h 06:00-18:00, 45 at night)
  are booked 8% under the limit (a margin, and line B's ETAs are up to 2 km off until the frames
  fix), line B (eastbound) 12% longer than line A.
- **Reversing calls** (`docs/reversing.md`): booked with `reverse: true`, a dwell of the
  reversal time plus 2 minutes (5 min a unit, 15 min a run-round); at Shoranur on PF 4-7.

Classes and stock: expresses on LHB/ICF rakes (the day's fleet variety), MEMUs (`memu3`), the
Bengaluru Vande Bharat (`vb8`).

## What was added

Departures below are as authored (the first waypoint, a portal's entry time); the planner may
move a new train up to 90 minutes. Real trains guide the patterns (`docs/rest-of-map-stations.md`).

### More trains on the lines of the day (`EXTRA_PATTERN`, 18 services)

| Row | Southbound / outward | Northbound / return |
|---|---|---|
| Kozhikode-Shoranur MEMU/DEMU | 10:35, 18:55 | 11:45, 19:35 |
| Shoranur-Ernakulam MEMU/DEMU | 13:45, 19:05 | 09:25, 14:45 |
| Thrissur-Ernakulam MEMU/DEMU | 10:45, 16:25 | 09:05, 17:25 |
| Ernakulam-Kottayam MEMU (Kottayam line) | 12:15, 15:45 | 13:25, 16:55 |
| Kozhikode-Ernakulam Intercity | 13:15 | 08:45 |

### Over the new lines (`ROUTES`)

| Train (pattern) | Route | Out | Back | Line(s) |
|---|---|---|---|---|
| Kerala Express (SF), Thiruvananthapuram-New Delhi | TVC, Kollam, KYJ, **Kottayam line**, Ernakulam chord, **ERN** (not ERS), TCR, **Shoranur chord** (not SRR), PGT, ghat, beyond CBE | 11:25 | 06:05 | Ernakulam chord, Shoranur chord, Palakkad |
| Sabari Express, Thiruvananthapuram-Secunderabad | as above | 06:40 | 04:50 | as above |
| Trivandrum Mail (SF), -Chennai Central | as above | 14:50 | 01:40 | as above |
| Raptisagar Express, -Gorakhpur | as above | 16:40 | 02:15 | as above |
| Island Express, Kanniyakumari-KSR Bengaluru | beyond NCJ, TVC, Kottayam line, ERN, TCR, chord, PGT, beyond CBE | 09:35 | 20:40 | as above |
| Vande Bharat, Ernakulam Jn-KSR Bengaluru | ERS, ERN, TCR, chord, PGT, beyond CBE | 14:20 | 10:25 | Shoranur chord, Palakkad |
| Intercity Express (SF), Ernakulam Jn-KSR Bengaluru | as above | 09:10 | 18:35 | as above |
| Amritha Express, Thiruvananthapuram-Palakkad Jn | Kottayam line, ERN, TCR, **reverses at SRR** (PF 4-7), PGT | 20:35 | 23:05 | Ernakulam chord, Palakkad |
| Palaruvi Express, Tirunelveli-Palakkad Jn | beyond NCJ, TVC, Kottayam line, ERN, TCR, **reverses at SRR**, PGT | 19:10 | 16:05 | as above |
| MEMU Ernakulam Jn-Palakkad Jn (2 pairs) | all stations, **reverses at SRR** | 05:50, 15:40 | 09:20, 19:15 | Palakkad |
| Venad Express, Thiruvananthapuram-Shoranur | Kottayam line, **reverses at ERS**, TCR, SRR | 05:05 | 14:35 | (Kottayam leg) |
| Intercity Express, Thiruvananthapuram-Guruvayur | Kottayam line, **reverses at ERS**, TCR, Punkunnam, GUV | 15:30 | 06:25 | Guruvayur |
| West Coast Express, Mangaluru-Chennai Central | beyond CLT, CLT, **straight through SRR**, PGT, beyond CBE | 16:45 | 18:25 | Palakkad |
| Chennai Mail (SF), Mangaluru-Chennai Central | as above | 19:25 | 02:35 | Palakkad |
| Superfast Express, Mangaluru-Chennai Central | as above | 21:50 | 23:35 | Palakkad |
| Intercity Express, Mangaluru-Coimbatore Jn | beyond CLT, SRR, PGT, CBE | 07:20 | 14:40 | Palakkad |
| Express, Kannur-Coimbatore Jn | as above | 11:15 | 06:35 | Palakkad |
| Passenger Shoranur-Coimbatore Jn | all stations | 10:05 | 14:15 | Palakkad |
| MEMU Shoranur-Coimbatore Jn (3 pairs) | all stations | 05:35, 12:20, 17:45 | 07:50, 13:05, 19:30 | Palakkad |
| MEMU Palakkad Jn-Nilambur Road | all stations, through SRR (no reversal: the branch leaves the west end) | 05:30 | 17:05 | Palakkad, Nilambur |
| Rajya Rani Express, Kochuveli-Nilambur Road | Kottayam line, ERN, TCR, SRR, branch (AAM, VNB) | 22:50 | 20:00 | Ernakulam chord, Nilambur |
| Express, Kottayam-Nilambur Road | ERN, TCR, SRR, branch | 07:05 | 15:15 | Ernakulam chord, Nilambur |
| MEMU Shoranur-Nilambur Road (5 pairs) | all stations | 09:10, 14:20, 16:30, 18:00, 20:35 | 03:10, 05:30, 07:00, 12:00, 18:45 | Nilambur |
| Passenger Thrissur-Guruvayur (3 pairs) | all stations | 06:10, 12:40, 18:35 | 03:25, 09:15, 13:40 | Guruvayur |
| Passenger Ernakulam Jn-Guruvayur (2 pairs) | all stations | 07:20, 17:25 | 10:30, 20:05 | Guruvayur |
| Express, Chennai Egmore-Guruvayur | beyond NCJ, TVC, Kottayam line, ERN, TCR, GUV | 20:55 | 23:15 | Ernakulam chord, Guruvayur |
| Express, Madurai-Guruvayur | as above | 13:35 | 05:45 | as above |

Geometry note: on the mapped track the Nilambur branch leaves Shoranur's **west** end, so trains
from the Thrissur and Palakkad sides run into it straight through Shoranur (the research's
"Kottayam-Nilambur express reverses at Shoranur" does not hold on this track); trains from the
Kozhikode side would reverse (none are booked). Thrissur-side trains for Palakkad either take the
Shoranur chord or call at Shoranur and reverse there.

## The day's own services (356)

Same ids, same rows, planned first as before. The railway changed under them: the Thrissur
leg at Shoranur is single now (SRR-SRRB, B cabin a new block station), Ernakulam Jn's roads
and yard are the mapped ones, the Kottayam line is 313 m shorter at its north end with D cabin
on its single leg. So each is planned anew from its R101 departure
(`tools/timetables/round_the_clock_r101_departures.json`), allowed to move by up to 30 minutes
(a move costs two minutes of waiting a minute and earns no pass credit), its holds re-planned.

- **Departures:** 263 of 356 unchanged; 93 moved (most by 5-15 minutes; 9 by 30-40: L005,
  L009, L010, L011, L043, L053, L067, L089, L164). **K1 now leaves Ernakulam at 06:50**
  (07:10), so the delayed day's hold at 07:30 still finds it running.
- **Arrivals at the end:** within 2 minutes for 229, 3-15 minutes for 76, 16-30 for 29,
  over 30 for 22 (L005 and L012 +105, L067 +86, L164 -85, L010 +62, L009 and L089 +58, M029 +49,
  M067 -51, L103 -54; the rest 31-39): locals whose holds the greedy re-plan moved.
- Classes now: 226 locals and MEMUs, 150 mail/express, 56 superfast, 16 Vande Bharat.

## Dispatcher changes (sim/, guarded to the new railway)

1. **Cabins: room towards the train's own signal** (`berth_clearance.room_toward`, used in
   `receiving_berths.roads` and two checks in `dispatch_planner.gd` for cabins only). Ernakulam
   D cabin's roads have 516 m between both ways' signals but 732 m towards each way's own: a 548 m
   LHB express was never admitted onto the single leg from Ernakulam Jn, and the first trial
   stopped at 01:30 with every via-Kottayam express from Ernakulam standing. Test
   `test_full_length_express_over_the_leg_into_d_cabin`. **Layout note:** D cabin's starters
   stand 210 m into its roads; with them nearer the ends the cabin would hold a full rake both
   ways.
2. **The coast's own single lines keep their rules** (`dispatch_planner.old_coast_section`,
   `old_coast_station`): the several-lines rules of rest/core (keep_crossing_road, alternate,
   other_side_road, station_count and the network variants of the receiving claims) applied to
   Ernakulam-Ambalappuzha and Thiruvananthapuram-Eraniel too, and the planned successions
   (`future_clearance.gd`) were off everywhere on the new railway. Trials then stood 45 minutes
   and more on the coast (a road kept at Ezhupunna; a road kept at Kazhakuttam and a local at
   Murukkumpuzha with a queue behind it on the double line). Those lines and their stations
   now keep the rules they had; the new single lines, Shoranur's legs and the Ernakulam leg keep
   rest/core's. Test `test_coast_single_lines_keep_their_rules`.

Both are no-ops on today's railway (no cabins, no frame network). They are behaviour changes
on the new railway only, which needs a new day anyway.
