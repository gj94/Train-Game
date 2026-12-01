# R84 release notes (1 December 2026)

R83 with what the first look on the real screen turned up. Until this morning the new UI
had only been seen through pictures the game took of itself, because the PC was locked
overnight. With it unlocked, the packaged R83 was clicked through with real key presses
and the mouse: Home, the benchmark (a run to the end and a run stopped with Esc),
Continue, the driving HUD, the pause menu, and the desk's map with the wheel, Turn, Fit
and the diagram switch. Everything worked; these are the things that looked wrong.

The simulation is R83's exactly: nothing in `sim/` changed, and R73 to R83 saves load.

## Fixed

- **The pause menu after loading a journey** said "Your railway journey", "No scheduled
  stops" and "You are driving" until you resumed and paused again. It was opened before
  the game had told it anything. It now shows your train, the clock, the next call and
  who is driving from the first frame.
- **Two loading screens.** The panel shown while a journey is read from disk was still
  the old plain one, followed by the new one. They now look the same, so it reads as one
  wait.
- **Turn, zoomed in.** The map was turned by the bearing of the whole coast, so a station
  whose own line lies well off that (Thiruvananthapuram is about 45 degrees off) sat
  diagonally across the desk. It now turns to the line under the view: the whole
  railway's bearing when all of it is in view, the station's own when one fills it. As
  you move along the line the map swings gently with it.
- **The desk's buttons jumped sideways** the first time you zoomed, because the distance
  across appeared beside them. It has its place from the start.
- **The map's legend** has a backing, so track running under it no longer cuts through
  the words.
- **Benchmark:**
  - the line saying where the run has got to sat on top of the driver's strip; it is now
    in the lower right corner, which nothing else uses;
  - on the results card the date was pushed out of sight by a packaged build's long
    name; the run's details have a line of their own;
  - a run stopped with Esc no longer counts the view it was stopped in (a second of
    frames is not a measurement), and is not compared with the run before;
  - "since the run before" compares like with like: a full run with the last full run,
    a quick check with the last quick check.

## What to test

1. **Continue** from Home: one continuous loading screen, then a pause menu that already
   names your train.
2. **The desk, turned:** press Turn, then find your train and follow it. The line should
   lie across the desk at every zoom.
3. **Benchmark this PC:** a quick check, then start another and stop it with Esc.
4. Everything listed for R83 and R81.
