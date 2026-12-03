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
| Departures 22:00-05:00 | 28 | 84 |
| Departures per hour, 21:00-24:00 | 3, 2, 2 | 16, 18, 15 |
| Overtakes booked by the planner | | 676 at 67 places |

Classes: 174 locals and MEMUs, 116 mail/express (with via-Kottayam and intercity
trains), 52 superfast, 14 Vande Bharat (seven pairs, daytime, whole map). The night
carries long-distance mail, superfast and via-Kottayam trains in both directions; the
first locals start before 05:00 and the last leave after 22:00. K1, the default
playable service, is a 05:45 Ernakulam-Nagercoil local.

Not registered in `persistence/operating_days.gd`: installing it as a playable day
(and choosing whether it replaces or sits beside Coastal Overtakes) is for the main PC.
