# R105: tree flicker gone, three kinds of hitch removed (5 December 2026)

Same railway and day as R104 (Kerala Round the Clock with terminal limits).

- **Trees no longer flicker as they change between billboard and model.** The old hand-over
  faded through the engine, which draws a fading tree with no depth: trees in the band drew
  over each other and blinked. Models now switch outright and each billboard appears over
  its own tree through a fine stipple, at about 150-175 m. Houses use the same hand-over.
  See `detail-hand-over.md`.
- **A 200-250 ms freeze beside some bridges is gone.** A speed board or signal near a bridge
  asked the terrain for a height on the main thread, which read the map tiles around it the
  first time. A worker now does that reading ahead of the train.
- **The stutter every ten seconds or so is gone.** Each 220 m the eight scenery builders all
  started at once and everything else ran two to five times slower for half a second
  (frames of 33-54 ms). Scenery well ahead is now built two at a time.
- **Distant hills** are made on a worker (they cost 30-60 ms on the main thread now and then).
- **Shaders are compiled when the game is built**, not the first time you see a thing
  (new in this build; it should remove the one-off 300-400 ms stalls on first passing a place).
- Measured on your slot 5 save (V011, 4K): frames over 33 ms in a minute 36 -> 7, the
  longest game hitch 412 -> under 50 ms.

Groundwork from the other PC: Shoranur junction, the Palakkad Gap, Nilambur, Guruvayur and
the Ernakulam chord are in the data, all switched off. The railway and the day are unchanged
(re-made and compared call for call).

Known:
- At 4K with everything on, the graphics card needs 15-17 ms a frame, so on a 144 Hz
  screen frames arrive unevenly (two refreshes, then three). Graphics > 3D render scale 85%
  gives it room; variable refresh (G-Sync) on the screen hides it. Being worked on.
- Fast-forward x16 is about 12 fps (as R104).
