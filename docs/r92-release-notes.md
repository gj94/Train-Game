# R92 release notes (2 December 2026)

**This is the build to play.** R91 with the 1 FPS at Thiruvananthapuram Central fixed.
The operating day, the dispatcher and the track layout are R91's: **saves from R91 load and
carry on** (saves from R73 to R90 still do not; R90 is kept for those).

## The 1 FPS at Thiruvananthapuram Central

Waiting at Thiruvananthapuram Central in the evening (your L022 wait, 19:25 to 19:40) the
frame rate fell to 1 FPS once the journey resumed, while the menu stayed smooth. The cause
was the train sound: every train within 3.2 km kept all its sounds playing, distant ones
turned down to near silence but still mixed, and the game's audio mixer could no longer keep
up. Our own sound code then waited seconds a frame for it. Paused, nothing plays, so the
menu was fine.

- **A train's own sounds are heard only near you:** rolling, clacks, curve squeal, traction
  and brake hiss in full within 40 m of where you are listening, fading out to 70 m. Beyond
  that the train is silent and costs the mixer nothing. This includes your own train: with
  the free camera 100 m away you hear none of it.
- **Horns carry up to 600 m.**
- Measured on the same L022 wait at 4K: before, frames of 4 to 13 seconds from 19:37; now
  a typical frame of 18 ms, the slowest 1% 31 ms, and our sound work about 1 ms a frame.

## Smaller

- A benchmark no longer pauses itself when its window loses focus.
- The stall recorder (`logs/hang.jsonl`) now also notes freezes from 1.5 s (was 4 s) and
  which sound or mixer call was running.

## Known

- A train coming into view can still cause a short hitch (its model is put together and
  its shaders compiled); a rare single freeze of about 2 seconds has also been seen. Both
  are being looked at; the stall recorder will now catch the second.
- Trains a little way off are silent until they are within about 50 m, apart from the horn.

## What to test

1. **Your L022 wait at Thiruvananthapuram Central** (or any evening wait there): the frame
   rate (F10) while trains come and go, and after resuming from the menu.
2. **Sound on the platform:** trains arriving and leaving beside you, rolling and clacks
   coming in smoothly as they near, horns from further off.
3. **Your own cab:** everything as before; switch to the free camera, fly 100 m away, and
   only the horn should be heard.
4. **Load an R91 save.**
