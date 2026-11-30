# R75 release notes (30 November 2026)

R74 with train sound taking less of the main thread. Nothing in the simulation, timetable
or map changed; R73 and R74 saves load.

## Why train sound was expensive

The R73 benchmark showed sound control costing 7.2 ms a frame at Ernakulam with live
traffic, more than the simulation. The cause is how thorough it is: every train within
2.2 km of the camera has every axle located every frame, each one's next rail joint
predicted, a rolling voice per bogie positioned, and curve squeal evaluated per bogie with
the sound's travel time solved by iteration. A 22-coach train has 94 axles and 47 bogies and
cost 2.8-5.1 ms a frame on its own, whether it was beside you or two kilometres away.

## What changed

Measured with `tools/profile_station_audio.gd` (the shipped day at 08:00, four trains with
sound near Ernakulam, no rendering):

| Step | ms per frame | What you hear |
|---|---:|---|
| R74 | 9.8 | |
| Squeal skipped on track that has been straight for the whole five-second history | | Identical: its level there is exactly zero |
| Joint look-ahead without building an object per axle | | Identical |
| A standing train's axles not located again | | Identical |
| Squeal travel time solved to 0.1 ms instead of 0.00001 ms | 6.7 | No audible difference expected |
| Trains other than yours controlled every 2nd frame beyond 200 m, every 3rd beyond 700 m | 3.9 | Should be inaudible: listen for it |

Your own train, the train the microphone follows and anything within 200 m are still
controlled every frame. Rail-joint timing does not get coarser at a distance: contacts are
still timed within each interval and predicted ahead.

The mixing of the voices themselves runs on the audio thread and is unchanged.

## What to test

1. **Stand on a platform at Ernakulam** (or ride through) while other trains arrive, leave
   and pass. Do distant and approaching trains still sound continuous, with no stepping,
   pumping or late joint clacks as they come closer than about 700 m and then 200 m?
2. **Curve squeal:** ride a slow train into Ernakulam or through a station's points. It
   should start and stop as before.
3. **A standing train beside you, then departing:** rolling and joints should begin cleanly.
4. **F10** shows the sound's share of the frame, if you want to compare with R74.
