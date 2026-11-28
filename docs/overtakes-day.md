# Coastal Overtakes day (Predictive V2 only)

An authored operating day built around passing, on the predictive (V2) dispatcher. Since 28 November 2026 it is the only day that ships; it was re-authored for the station crossovers (`docs/station-crossovers.md`), where a double-line station's roads form one shared pool for both directions.

## What runs

| Group | Pattern |
|---|---|
| Vande Bharat | 4 pairs, 16 cars, daytime. Every one enters beyond Ernakulam and leaves beyond Nagercoil, or the reverse. Calls: ERS, ALLP, KYJ, QLN, TVC, NCJ. |
| Superfast | Night-heavy long-distance via Alappuzha, plus via-Kottayam workings. |
| Mail / express | Long-distance via Alappuzha, Thiruvananthapuram–south workings, Ernakulam–Thiruvananthapuram intercities, and via-Kottayam expresses. |
| Locals / MEMU | K1 (all stations, Ernakulam–Nagercoil, about 06:00), plus peak MEMUs on Ernakulam–Kayamkulam, Kayamkulam–Kollam, Kayamkulam/Kollam–Thiruvananthapuram and Thiruvananthapuram–Nagercoil. |

The Kottayam line is not on the map. Trains that would run via Kottayam join the coast line at Kayamkulam, so they start or end there and share the double line to Thiruvananthapuram. Their journey names say "via Kottayam".

The day is authored for the game and is not a published Indian Railways timetable. Vande Bharat through running beyond Thiruvananthapuram is fictional.

## How it is built

`tools/timetables/kerala_overtakes.gd` lists the service pattern. `tools/timetables/path_planner.gd` books paths in precedence order: Vande Bharat, superfast, mail, local. Earlier departures go first within each class.

A later train never moves an earlier one. Instead it gets booked waits:
- **Overtakes:** a slower train waits in a platform loop until the faster one has passed.
- **Crossings:** on the single lines (Ernakulam–Ambalappuzha and Thiruvananthapuram–Eraniel), a train waits at a crossing station until the opposing train has cleared the block.
- **Headway:** a train keeps about three minutes behind the train ahead.

Where a train does not normally call at the waiting station, the planner books a technical halt.

The planner uses the real railway to decide where waiting is possible. It counts roads long enough for 16 cars that are reachable from the previous station and lead on to the next. An overtake needs a platform loop that is not the main line; a crossing only needs a second road.

Each train tries departure slots up to 90 minutes either side of its authored time, and keeps the best one. Every planned pass counts in a slot's favour, and booked waiting counts against it. Waiting beyond the class budget (VB 10, superfast 20, mail 40, local 60 min) counts four times over. K1 stays within 20 minutes of 06:00.

Running times are calibrated on measured trial runs: unimpeded trains needed about 0.85 of the old shared allowance. The booking uses 0.9, keeping a small recovery margin.

## Rebuilding

```
& $g --headless --path . --script res://tools/author_overtake_timetable.gd      # writes the pack and plan
& $g --headless --path . --script res://tools/author_overtake_timetable.gd -- --check
```

The pack is `art/timetables/kerala-coast-overtakes-v2.json`. The planned passes are in `art/timetables/kerala-coast-overtakes-plan.json`.

Prepare and install the day:

```
& $g --headless --path . --script res://tools/prepare_timetable_variant.gd -- --pack=res://art/timetables/kerala-coast-overtakes-v2.json --output=res://.local/overtakes/final --predictive --network --lively --snapshots
& $g --headless --path . --script res://tools/prepare_timetable_variant.gd -- --pack=res://art/timetables/kerala-coast-overtakes-v2.json --output=res://.local/overtakes/final_delayed --predictive --network --lively --delay=600 --delay-at=27000
node tools/install_overtake_day.mjs .local/overtakes/final .local/overtakes/final_delayed data/timetables/overtakes_v2
node tools/summarize_overtake_run.mjs .local/overtakes/final art/timetables/kerala-coast-overtakes-plan.json
```

The installer requires both runs to complete every service with zero safety events, every Vande Bharat to run boundary to boundary, and at least 80 real overtakes at 12 or more stations. Long waits are recorded, not gated.

The authoring code lives in `tools/` rather than `sim/`. Prepared timetables fingerprint every file under `sim/`, so adding files there would make the other installed days stale.
