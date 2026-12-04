# Dispatching the new single lines (rest/core, 5 December 2026)

The five new lines (`Kerala.palakkad_line`, `nilambur_line`, `shoranur_chord`, `guruvayur_line`,
`ernakulam_chord`, all off by default) brought single lines the dispatcher had not met: a
branch that leaves the double main line at a plain-line junction (Guruvayur at Punkunnam), a
65 km branch with three crossing stations and a terminus (Nilambur), a station on two single
legs whose trains reverse (Shoranur), and a single leg into a cabin (Ernakulam D cabin). Before a
full day is authored over them the dispatcher must not jam at any headway. This note gives the
root causes found and the rules added. **Every rule below applies only on a railway of several
lines (a frame network, `Planner._network`)**: with every new switch off the dispatcher is
today's to the bit (A/B against base5 IDENTICAL at 22:00 and 08:00).

## Root causes

1. **Punkunnam: a junction home inside the points' clearance.** The Guruvayur branch's
   junction home `MGK_PNQ_U7-H` stands 60 m from the crossover points `PNQ_GX0` (their clearance
   zone is 195 m; the road `MGK_PNQ_U7` is only 117 m long, so no signal on it can be clear). A
   train for Guruvayur waiting there for the branch fouls the way off the branch (trunk to
   crossover), so the branch train waited for it while it waited for the branch: a deadlock in
   the interlocking itself (T13/T14, then T23 and everything behind). Thrissur's starters let the
   train go because the single line begins only beyond Punkunnam.
2. **Receiving roads seen the wrong way round.** Callers of `receiving_berths.roads` without an
   arrival direction passed the edge's own direction; on a line that joins with its sense reversed
   (Nilambur into Shoranur) no road matched, so a claim had no road and the matching never
   succeeded: trains off the branch stood at Shoranur's home for ever ("Preserve a compatible
   receiving road ...").
3. **A train in a section held for the trains behind it.** The home-signal check counted the
   claims of trains following it in the same single section; they can only arrive after it.
4. **Crossing stations filled with trains facing the same way** (Melattur and Vaniyambalam both
   full, each waiting for the other), and termini filled with starters while a train for them was
   out on the line (Nilambur Road, Guruvayur).
5. **No turn-taking.** The trains of one end took the single line each time it cleared (a
   Thrissur train waited three hours while Guruvayur's starters ran one after another; the same
   at Ernakulam's Kottayam leg and at Shoranur).
6. **A train on the other line's last road at a double-line station** (two Ernakulam trains on
   both of Tripunithura's roads; Ottapalam's and Mannanur's faced roads) so the other line's
   trains queued back to the station those two were waiting for.
7. **A road taken from a train already on a single line** (`_frees_a_standing_train`, R72): at
   Shoranur the "standing train" could not leave because the admitted train, waiting at the other
   leg's home 60 m from the common points, fouled its way out.
8. **A non-stop train whose next call is a halt inside the section** before a crossing station
   had its way out at that station judged towards the halt behind it: no road.

## Rules (sim/dispatch_planner.gd unless named)

- **Junction gates** (`gates`, `gate_ahead`, `gate_reason`, `gate_committed`): a controlled
  signal out on plain line (not at a station's roads) whose routes run onto a single line. A
  train bound onto that line there is decided at the controlled signal before it (through
  automatic signals only): it leaves only when the junction route can be set for it at once, and
  the dispatcher sets both routes together (`dispatch_engine._evaluate`, journal
  `junction_route`). The gate's route counts as the train's committed route (claims, origin
  entry).
- **keep_crossing_road**: at a station at the end of a single line S, the trains there that go on
  into S (found from their next call: `onward_section`) may between them hold all but one of the
  faced roads a train off S can be received on. Applied on entering a single line, at a home
  signal (not to a train already on a single line into the station) and to starters
  (`service_lifecycle.can_enter`).
- **alternate**: a train about to enter a single line waits while a train for the other way has
  waited longer for it, standing ready at its station or before its gate; never longer than
  `ALTERNATE_LIMIT` (30 min) of its own wait.
- **other_side_road**: at a double-line station a train running through may take a road on the
  other line's side only while another road there, long enough and faced where it calls, stays
  free for that line's trains.
- **Arrival direction** (`receiving_berths.arrival_direction`): with no direction given, the one
  the track gives.
- **Followers' claims** dropped at the home of a train already on the single line
  (`_not_following`); **no road taken from a train on a single line** (`_frees_a_standing_train`
  off).
- **First call beyond** (`receiving_berths._first_call_beyond`) for a train not calling at the
  station.

## Stress trials

`tools/trial_new_lines.gd --stress` (options `--lines`, `--headways`, `--clocks`, `--hours`,
`--mixed`) runs every new single line at 5, 10, 20 and 40 minute headways both ways for 6 hours
from 22:00 and 08:00, and the mixed all-lines trial at 24 and 48 services, and prints one row
each. Tests: `tests/test_new_line_dispatch.gd`.
