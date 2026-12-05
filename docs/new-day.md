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

### More trains on the lines of the day (`EXTRA_PATTERN`, 18 services; 15 since the waits pass)

| Row | Southbound / outward | Northbound / return |
|---|---|---|
| Kozhikode-Shoranur MEMU/DEMU | 10:35, 18:55 | 11:45, 19:35 |
| Shoranur-Ernakulam MEMU/DEMU | 13:45, 19:05 | 09:25, 14:45 |
| Thrissur-Ernakulam MEMU/DEMU | 10:45, 16:25 | 09:05, ~~17:25~~ (L188, cut in the waits pass) |
| Ernakulam-Kottayam MEMU (Kottayam line) | 12:15, ~~15:45~~ (L191, cut) | 13:25, ~~16:55~~ (L192, cut) |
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
| Passenger Ernakulam Jn-Guruvayur (2 pairs) | all stations | 07:20, 17:25 | 10:30, 20:05 (L226: Guruvayur-Thrissur only since the waits pass) | Guruvayur |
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

## What the main PC runs

From the merged branch, on the main PC (native core; this PC made no snapshot days):

```
# 0. Rebuild railcore if not already (frames fix, rest/core) and check the pack's source:
<godot> --headless --path . --script res://tools/author_round_the_clock_timetable.gd -- --check   # REPRODUCED
# 1. Make both days (about 45-60 minutes each here, 445 services since the waits pass):
<godot> --headless --path . --script res://tools/prepare_timetable_variant.gd -- --pack=res://art/timetables/kerala-round-the-clock.json --predictive --network --lively --native-core --snapshots --defer-verify --output=<normal>
<godot> --headless --path . --script res://tools/prepare_timetable_variant.gd -- --pack=res://art/timetables/kerala-round-the-clock.json --predictive --network --lively --native-core --delay=600 --delay-at=27000 --output=<delayed>
node tools/verify-checkpoints.mjs <normal>
# 2. Compare with the table below (finished, events, longest waits with ids):
python -I tools/new_day_audit.py normal=<normal> delayed=<delayed>
node tools/new_day_traffic.mjs <normal> <delayed>
# 3. Install, register, traffic, seal:
node tools/install_overtake_day.mjs --pack=art/timetables/kerala-round-the-clock.json <normal> <delayed> data/timetables/round_the_clock
#    persistence/operating_days.gd: count 356 -> 445, name "Kerala Round the Clock 445" and the description
node tools/service-traffic.mjs <normal> data/timetables/round_the_clock
node tools/reseal-day.mjs --bootstrap
# 4. Full suite (native core), then build.
```

The installed day stays R101's until then: `test_operating_days` checks the roster count only
once the installed catalogue has the pack's layout signature.

## Trials (native core, CPU, headless, no snapshots)

`tools/prepare_timetable_variant.gd -- --pack=<pack> --predictive --network --lively --native-core`
(delayed: `--delay=600 --delay-at=27000`, K1 held 10 minutes at 07:30), on the pack committed
here (448 services then; 445 since the waits pass, rows "waits r6" below; `--check` REPRODUCED). Tables: `tools/new_day_audit.py` (waits from the
audit, dispatcher-booked overtakes/crossings) and `tools/new_day_traffic.mjs` (overtakes and
crossings by the service browser's traffic detector, as the R101 entry counted them).

| Run | Finished | Safety events | Longest wait (min) | Five longest waits (min, service, place) | Calls waiting over 10 / 20 / 30 min | Overtakes (places, overnight) | Crossings | Peak trains | Last clock |
|---|---|---|---|---|---|---|---|---|---|
| normal | 448/448 | 0 | 60.7 | 60.7 (L196 at AWY), 48.7 (L188 at AFK), 46.1 (M134 at ERN_ERS_D3), 40.0 (M113 at SRR), 39.9 (M121 at ERN) | 110 / 20 / 6 | 125 (36, 109) | 3 | 94 | 08:05 |
| delayed | 448/448 | 0 | 60.5 | 60.5 (L188 at AFK), 44.2 (L100 at ERSD), 43.9 (S028 at ERSD), 42.5 (M012 at TNU), 39.3 (K1 at KVU) | 106 / 19 / 9 | 125 (35, 89) | 3 | 97 | 07:45 |
| waits r6 normal | 445/445 | 0 | 33.6 | 33.6 (L223 at AFK), 33.5 (M092 at TVC_DEPOT_RM_ROAD3), 29.1 (M009 at QLN), 29.1 (L027 at KYJ), 28.3 (M068 at KAVR) | 92 / 14 / 1 | 126 (36, 91) | 2 | 92 | 07:45 |
| waits r6 delayed | 445/445 | 0 | 39.4 | 39.4 (L089 at SRTL), 39.3 (K1 at KVU), 33.3 (M092 at TVC_DEPOT_RM_ROAD3), 30.8 (L106 at QLN), 29.7 (L136 at ERS_DEPOT_RK_ROAD1) | 96 / 13 / 3 | 125 (38, 98) | 3 | 90 | 07:45 |

Traffic detector: normal **538 overtakes at 52 places (142 overnight), 3,566 crossings**; delayed
**539 overtakes at 54 places (125 overnight), 3,528 crossings** (R101: 505 at 45 / 2,791 and 498 /
2,788). Waits pass, round 6 (445 services): normal **512 overtakes at 50 places (129 overnight),
3,542 crossings**; delayed **550 at 52 places (143 overnight), 3,540 crossings**. Waits are in minutes; "calls waiting over 10/20/30" counts station waits.

Per new line (services booked there, each way; detector's overtakes/crossings on the line):

| Line | Services | Outward | Inward | Overtakes (n / d) | Crossings (n / d) |
|---|---:|---:|---:|---:|---:|
| Palakkad line (SRR/chord-Palakkad-Coimbatore) | 42 | 21 | 21 | 3 / 4 (r6: 3 / 3) | 29 / 31 (r6: 32 / 31) |
| Nilambur branch | 16 | 8 | 8 | 0 / 0 (r6: 0 / 0) | 7 / 7 (r6: 7 / 7) |
| Guruvayur branch | 16 | 8 | 8 | 0 / 0 (r6: 0 / 0) | 1 / 1 (r6: 1 / 0) |
| Ernakulam chord (ERN and the Kottayam line, not ERS) | 22 | 11 | 11 | | |
| Shoranur chord (Thrissur side-Palakkad, not calling at SRR) | 14 | 7 | 7 | | |

Reversals: all 12 made, both days, each stood at least its reversal time. Waits pass round 6,
normal: L193@SRR 07:36-07:58, L194@SRR 10:20-10:47, L195@SRR 19:26-19:40, L196@SRR 19:36-19:50,
M129@SRR 03:34-03:51, M130@SRR 23:25-23:52, M131@SRR 02:40-02:57, M132@SRR 16:50-17:08, M133@ERS
07:58-08:30, M134@ERS 14:43-15:01, M135@ERS 21:12-21:29, M136@ERS 08:49-09:06 (all 12 made on the
delayed day too). The 448-service normal day:
Reversals booked: 12: L193@SRR 07:36-07:58, L194@SRR 10:20-10:47, L195@SRR 19:34-19:48, L196@SRR 20:24-20:47, M129@SRR 03:25-03:43, M130@SRR 23:25-23:52, M131@SRR 02:24-02:42, M132@SRR 17:10-17:27, M133@ERS 07:58-08:30, M134@ERS 16:57-17:20, M135@ERS 21:14-21:34, M136@ERS 08:49-09:06

### The iterations (what each trial found)

| Trial | Result | What it showed | Change |
|---|---|---|---|
| 1 (first authoring) | stopped 01:30 | LHB expresses never admitted onto the Ernakulam-D cabin leg | dispatcher fix 1 (cabin room) |
| 2 | stopped 09:58 (S002 45 min at Cherthala) | coast single line Ernakulam-Ambalappuzha jammed under the several-lines rules | dispatcher fix 2 (coast keeps its rules) |
| 3 | stopped 07:08 (S003 45 min before Murukkumpuzha) | a local waiting at Murukkumpuzha for overtakes with a queue behind (other_side_road) | fix 2 |
| 5 normal | 448/448, 0 events | depot rakes waited up to 69.5 min at Thiruvananthapuram Central | 5 trains start at Kochuveli |
| 5 delayed | stopped 11:21 (V006 45 min, Nagercoil single line) | empty rakes from a full TVC sent south | as above |
| 6 normal / delayed | 448/448 both, 0 events | TVC depot rakes still 64-92 min | 4 more start at Kochuveli |
| **7 normal / delayed** | **448/448 both, 0 events** | the pack committed | |

Day 5/6 tables, for comparison: day 6 normal longest 69.3 (M070, TVC depot), 579 overtakes,
3,617 crossings; delayed longest 91.9 (M070, TVC depot).

## The waits pass (5 December 2026, afternoon, `rest/waits`)

The brief: no train waits long, both days, without thinning the day. Tool:
`python -I tools/new_day_waits.py <run folder> [--over=20] [--top=4]` lists every wait over the
limit with the dispatcher's causes merged by the train they name, and each named train's own
lateness there.

### Every wait over 20 minutes in the 448-service trials, with its cause

Normal day (30 waits over 20 min, 9 over 30; minutes, train, where, cause):

| Wait | Train | Where | Cause |
|---:|---|---|---|
| 60.7 | L196 (new MEMU Palakkad-Ernakulam) | Aluva | 47 min late (Shoranur reversal and the single Thrissur leg), then held 46 min for M087 (22 late) to pass; one of four locals leaving Thrissur southbound within 21 min ahead of five expresses, booked to stand 18 + 26 min at Aluva and Kalamassery |
| 48.7 | L188 (new MEMU Ernakulam-Thrissur) | Angamaly | held for M020 (33 late) and V010; four locals among six expresses northbound out of Ernakulam 17:15-18:25 |
| 46.1 | M134 (new Venad, reverses at Ernakulam Jn) | outside Ernakulam Jn | its 22-minute reversal fell in the 16:00-17:20 crush on the single leg to D cabin; L098 and M064 were booked over the leg at the same time and waited for it at D cabin while it waited for them |
| 40.0 / 39.7 / 28.8 | M113, M021 / V014 | Shoranur / B cabin | V014 16 min late met the two southbound mails at Shoranur's single Thrissur leg: each held for the other (dispatcher) |
| 39.9 | M121 (new Kozhikode-Ernakulam DD) | Ernakulam Town | behind M134 for the road into Ernakulam Jn |
| 35.4 | L089 | Cherthala | coast single line: overtaken by V011, escape section held for L012 |
| 33.6 | L223 (new Ernakulam-Guruvayur) | Angamaly | booked to stand 36 min there and 24 at Karukutty for M122 and S051 (new) |
| 33.5 | M092 | Thiruvananthapuram depot | empty rake waits for a platform (depot working; also delayed day) |
| 28.7 / 25.7 | L098 / M064 | D cabin | M134 on the leg (above) |
| 28.3 / 26.8 | M068 / L082 | Kalavur / Aroor | coast single line crossings with late K1, L005, L083 |
| 26.5 / 25.7 | L172 / L144 | Chalakudi / Angamaly | overtaken by V014 (54 late), S010, M014 / S008, S020 |
| 25.1 / 23.7 | L226 (new Guruvayur-Ernakulam) | Thrissur / Guruvayur | the southbound local bunch at Thrissur (L196); crossing M149 (64 late) on the branch |
| 25.0 | L159 | Perunguzhi | L160 and M147 in the blocks ahead |
| 23.6 / 23.5 / 21.7 / 20.7 | L168 / L122 / L015 / M027 | Murukkampuzha / Pattambi / Karunagapalli / Thiruvananthapuram South | overtakes (S012, M106 / V002 71 late / M003, S050, S005 / V001) |
| 22.9 / 20.4 | L063 / L087 | Thiruvananthapuram Central / Ernakulam Jn | starters waiting for the throat |
| 22.3 | L057 | Thiruvananthapuram North | overtaken by M057 (46 late) |
| 21.9 | M149 (new) | Karukutty | L188 (66 late) ahead |
| 21.8 / 20.0 | V002 / S017 | B cabin / Shoranur | as M113/V014: each held for the other on the Thrissur leg |
| 20.6 | L181 (new) | Idappally | queue into Ernakulam Jn |

Delayed day (32 waits over 20 min, 15 over 30): L188 60.5 at Angamaly (V010, S049, M020, as
above); the Ernakulam D cabin leg twice, 16:30-17:30 (S028 43.9 at D cabin for M079 and M134,
M134 30.1, M079 24.2) and 20:00-21:30 (L100 44.2 at D cabin, M012 42.5 and L088 29.5 at
Tirunettur, S041 32.1, V011 32.0, L101 30.1, M052 22.5, M013 21.3: L100 inbound and S041/L101
outbound each waited for the other while the coast single line backed up behind them); K1 39.3
at Kadakavur (the delayed train itself, 110 late, overtaken by M063, M069, M007); the north
line's locals in the 17:00-19:00 bunch (L225 38.7 and 24.7, L140 35.1, L138 20.2) and L223 25.3;
the coast single line (V011 34.2 at Vayalar, S020 33.5 at Cherthala, M075 22.9, M005 26.0, L081
21.6, L106 30.8 at Kollam); depot rakes (M092 33.3 and S032 28.1 at Thiruvananthapuram, L136 29.7
at Ernakulam; M103 24.6 and M079 24.2 at Ernakulam's depot: "road cannot reach following call:
Thrippunithura"); L063 22.9, M032 22.7, L015 21.7, M149 20.6.

**Dispatcher behaviour, not timing** (left alone; this pass is timetable only): the mutual
waits on the two single legs (Shoranur-B cabin; Ernakulam Jn-D cabin), where a train at each
end waits for the other for 20-45 minutes; depot rakes at Ernakulam put on a road that cannot
reach the Kottayam line (24 min); Thiruvananthapuram's depot rakes waiting for a platform.

**Planner finding, left for later:** the planner books the Ernakulam Jn-D cabin leg as double
line (opposing trains are timed over it at once; `tools/new_day_leg_meets.py` lists 24 booked
opposing pairs within 6 minutes there and 20 on Shoranur's Thrissur leg).

### How the day was retimed

- **Fixed departures.** `tools/timetables/round_the_clock_fixed_departures.json` holds the time
  each of the 448 trains was planned from (the authored time plus the slot the planner chose);
  `author_round_the_clock_timetable.gd` plans every train from exactly that time (`--check`
  REPRODUCED the 448-service pack with it unchanged), so a hand move changes that train and the
  holds of the trains planned after it, not every departure of the day. `--dump-departures=<file>`
  writes the times again; `--free` plans as before (slot search).
- **Inputs** (`tools/timetables/kerala_round_the_clock.gd`): `MOVES` (id -> minutes from the
  fixed time), `FREE` (ids planned with a 30-minute slot search around the fixed time; empty now),
  `CUT` (ids left out; the others keep their numbers).
- **Moves** (from the fixed time): L196 -45 (MEMU Palakkad-Ernakulam, out of the southbound
  bunch at Thrissur), M134 -60 (Venad, its Ernakulam Jn reversal out of the 16:00-17:20 leg
  crush), M132 -20 (Palaruvi, out of V008's path on Shoranur's Thrissur leg), and two of the
  day's own: M015 -10 and L171 +10 (both met V012 at Shoranur's Thrissur leg, 40 min each).
- **Cut** (main line, extras of the new day): L188 (Ernakulam-Thrissur MEMU 17:40, 20 min behind
  L225 over the same stations; 49-61 min at Angamaly; moved 80 min earlier it upset the Kottayam
  leg's 16:00-16:30), L191 and L192 (Ernakulam-Kottayam MEMUs over the D cabin leg at 16:05 and
  18:45, in the hours its trains stood up to 46 min there).
- **Shortened:** L226 (Guruvayur-Ernakulam passenger 20:25) ends at Thrissur (its own route row,
  last among the locals, so it keeps its id): from Thrissur on it stood 25 min, then 52 with its
  hold re-planned and 50 at Aluva moved 75 min later. The Guruvayur branch keeps its 16 trains.
- **Tried and dropped:** the Ernakulam Jn-D cabin leg planned as single line (every via-Kottayam
  train re-planned; the normal trial jammed at 08:49, V001 45 min on the coast single line);
  L223 40 min earlier (it left Ernakulam Jn into the Kottayam leg's 07:00-07:30 and the day jammed
  at 14:12 on the Nagercoil single line); L226 75 min later (above). After round 6: L223 planned
  with a slot search and no credit for being passed (07:40, booked hold 10 min instead of 36 +
  24): the normal day then had L106 40 min at Kollam by 12:00 (the change rippled down the coast;
  trial stopped, dropped); L089 15 min earlier or 10 min later: its plan on the coast single line
  went to 72 and 43-minute booked holds (not run). The coast's own long waits on the delayed day
  (L089 39.4, K1 39.3) stay: L089 waits at Cherthala for V011 to pass, K1 is the delayed train.

### Result (round 6: 445 services, both days 445/445, 0 events, 12 of 12 reversals)

| | 448 normal | r6 normal | 448 delayed | r6 delayed |
|---|---:|---:|---:|---:|
| Longest wait (min) | 60.7 (L196, Aluva) | 33.6 (L223, Angamaly) | 60.5 (L188, Angamaly) | 39.4 (L089, Cherthala) |
| Waits over 20 / 30 min (station and signal) | 30 / 9 | 18 / 2 | 32 / 15 | 21 / 4 |
| Station calls waiting over 10 / 20 / 30 min | 110 / 20 / 6 | 92 / 14 / 1 | 106 / 19 / 9 | 96 / 13 / 3 |
| Overtakes (detector) | 538 | 512 | 539 | 550 |
| Crossings (detector) | 3,566 | 3,542 | 3,528 | 3,540 |

Waits still over 30 min: L223 33.6 (normal; booked to stand 36 min at Angamaly for M122 and
S051: the overtakes it is there for), M092 33.5 / 33.3 (Thiruvananthapuram depot rake waiting for
a platform), L089 39.4 (delayed; coast single line at Cherthala, overtaken by V011), K1 39.3
(delayed; the delayed train itself, 110 min late after its 10 minutes at 07:30 on the coast single
line, overtaken by M063, M069, M007 at Kadakavur), L106 30.8 (delayed; Kollam, routes). The rest
over 20: overtakes of locals (L027, L140, L225, L015, L168, L161, L162, L054, M027), the coast
single line (M068, L082, M005, L081, L159, L157, L160, M103), Shoranur's Thrissur leg (S017 / V002,
21.8 / 20.0, each held for the other), Ernakulam's depot road that cannot reach the Kottayam line
(M053 22.9 normal, S041 25.1 delayed), L136's depot rake at Ernakulam (29.7 delayed), L100 at D
cabin (20.0 delayed), L063 at Thiruvananthapuram Central, M009 at Kollam.

## Known issues

- **Longest waits** since the waits pass: 33.6 min normal (L223), 39.4 delayed (L089 on the coast
  single line; K1 39.3, the delayed train itself). The 448-service day had 60-61 (above).
- **Dispatcher, left alone:** on the two single legs (Shoranur-B cabin, Ernakulam Jn-D cabin) a
  train at each end can wait for the other for 20-45 minutes; Ernakulam's depot rakes are put on a
  road that cannot reach the Kottayam line (23-25 min); Thiruvananthapuram's depot rakes wait for
  a platform (33 min). **Planner:** the Ernakulam Jn-D cabin leg is booked as double line.
- The planner books the new lines with a simple model (junction legs at fixed speeds, the ghat
  at its limits on line A's stretch, line B 12% longer); the day runs to it but some new
  trains run early or late against their booking by a few minutes.
- Overtakes on the new lines are few (Palakkad line 3-4, branches none): the branches are single
  with crossings only, and the Palakkad line's stations have few faced loops.
- The authored real-train times are a guide only: the planner moves new trains by up to 90
  minutes to fit them round the day's own.
- With the five lines on, the installed day (R101) no longer matches the railway: the main PC
  must make and install the new day before building.
- 22 of the day's own services end more than 30 minutes earlier or later than in R101 (holds
  re-planned on the changed railway); see the list above.

## Progress entry (for the lead to put at the top of docs/progress.md)

## 5 December 2026, morning - other PC: the new day, Kerala Round the Clock on the whole map (M5, rest/shoranur)
Branch `rest/shoranur` (local), from `route/rest-of-map` with the frames fix merged. Details:
`docs/new-day.md`. **READY for the main PC to make and install the day.**
- **The railway of the new day:** the five further lines on by default (one commit, `77739b25`);
  today's railway with `TRAIN_GAME_TODAYS_RAILWAY=1` or `Kerala.todays_railway()`. The test runner
  starts every test on today's railway.
- **The day: 448 services** (356 + 92): the 356 keep their ids and R101 departures where they
  can (263 unchanged, 93 moved, most by 5-15 min; K1 now 06:50), 18 more on the lines of the day,
  74 over the new lines: Palakkad line 42 (Kerala-Chennai/Bengaluru/north expresses over the
  Shoranur chord, Mangaluru/Kannur-Coimbatore/Chennai through Shoranur, Shoranur-Coimbatore
  MEMUs, the Ernakulam-Bengaluru Vande Bharat), Nilambur 16 (8 each way), Guruvayur 16 (8 each
  way), Ernakulam chord 22; 12 reversing calls (8 at Shoranur, 4 at Ernakulam Jn). Night ghat
  trains booked at 45 km/h, day at 65.
- **Authoring tools for several lines:** route rows over any lines, per-node directions,
  single-line blocks by station pairs, junction legs, time-of-day limits, reversing calls; the
  day's own trains planned first as before. `--check` REPRODUCED.
- **Dispatcher (guarded to the new railway, tests added):** a full-length express may run over
  the single leg into Ernakulam D cabin (room towards its own signal); the coast's own single
  lines keep their old rules (the several-lines rules jammed Ernakulam-Ambalappuzha).
- **Trials (native, no snapshots):** normal and delayed 448/448, 0 events; longest waits 60.7
  (L196 at Aluva) / 60.5 min (L188 at Angamaly); overtakes 538 / 539 (detector), crossings
  3,566 / 3,528. Tables in `docs/new-day.md`.
- **Main PC:** make both days with snapshots, verify, install, register 448 in
  `persistence/operating_days.gd`, `service-traffic.mjs`, `reseal-day.mjs --bootstrap`, full
  suite, build (commands in `docs/new-day.md`). Nothing seen rendered.
