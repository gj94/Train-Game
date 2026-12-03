# Kerala Round the Clock (candidate day, 356 services)

A new operating day for the whole map, Kozhikode to beyond Nagercoil and the
Kottayam line, made on the other PC on 3 December 2026. It is not derived from the
Coastal Overtakes day (256 services): every departure is newly authored, and the
whole day is planned from scratch. Not a published Indian Railways timetable.

- **Source:** `tools/timetables/kerala_round_the_clock.gd` (the pattern: 178 pairs of
  departures by class and end points), planned by the path planner of
  `tools/timetables/kerala_overtakes.gd` in free mode (`pattern_override`; with it
  empty the Coastal Overtakes day is generated exactly as before).
- **Author:** `<godot> --headless --path . --script res://tools/author_round_the_clock_timetable.gd`
  writes `art/timetables/kerala-round-the-clock.json` (about 8 minutes).
- **Make the day:** `tools/prepare_timetable_variant.gd -- --pack=res://art/timetables/kerala-round-the-clock.json
  --predictive --network --lively --native-core` (add `--delay=600 --delay-at=27000` for the
  delayed day, `--snapshots` for the installed one).

## What is in it

| | Coastal Overtakes | Round the Clock |
|---|---:|---:|
| Services | 256 | 356 |
| Departures 22:00-05:00 | 28 | 83 |
| Departures per hour, 21:00-24:00 | 3, 2, 2 | 18, 18, 13 |
| Trains over Ernakulam-Ambalappuzha (single line) | 82 | 90 |
| Trains over Thiruvananthapuram-Eraniel (single line) | 60 | 66 |
| Overtakes booked by the planner | | 602 at 64 places |
| **Made day** (native core, normal): services finished | 256 | 356 |
| Safety events | 0 | 0 |
| Overtakes (traffic detector) | 250 at 46 places | 490 at 50 places (105 overnight) |
| Longest wait | 35.2 min | 35.8 min |
| Calls waiting over 10 min | 22 | 58 |
| Peak trains on the map | 64 | 78 |

Classes (made day): 176 locals and MEMUs, 120 mail/express (with via-Kottayam and intercity
trains), 46 superfast, 14 Vande Bharat (seven pairs, daytime, whole map). The night
carries long-distance mail, superfast and via-Kottayam trains in both directions; the
first locals start before 05:00 and the last leave after 22:00. K1, the default
playable service, is a 05:45 Ernakulam-Nagercoil local.

Not registered in `persistence/operating_days.gd`: installing it as a playable day
(and choosing whether it replaces or sits beside Coastal Overtakes) is for the main PC.

## History and open points

- First cut (178 pairs, much of the growth on the coast) gridlocked at 09:56 on both days: 130 trains over the Ernakulam-Ambalappuzha single line. The pattern was re-cut to put the growth on double line (via Kottayam, the line north of Ernakulam, locals south of Kayamkulam).
- Long waits: mostly overtake holds on locals (396 min of the 58 long calls; 139 min in Coastal Overtakes), then occupied track (221), platforms (125) and single-line locks (119). Spread: Ernakulam 8, Aroor 7, Kayamkulam 7.
- Cost: the headless day run took 48% longer than Coastal Overtakes to 19:50 (+90% overnight, +34% by day; peak trains 64 -> 78). Not measured at x16 here: the main PC's re-make with saved states can run tools/benchmark_fast_forward_frames.gd on them.
