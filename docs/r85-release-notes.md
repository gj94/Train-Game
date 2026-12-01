# R85 release notes (1 December 2026)

**This is the build to play.** R84 with the sea and the hills brought in: under the
dispatcher's map, and in the distance of the 3D world north of Ernakulam. The simulation
is R84's exactly; R73 to R84 saves load.

## The dispatcher's map has ground under it

The map now lies on the land it runs through: the Arabian Sea with the shore picked out
as a thin lighter line, Vembanad and the backwaters between the coast line and the
Kottayam line, the low hills behind the coast, the Ghats, and the gap at Palakkad east of
Shoranur. The hills are shaded as if lit from the north-west. It is kept dark and quiet
so the track, signals and train tags stay the things you read.

- It is there at every scale and turns with the map when you press Turn. With the map
  turned, the sea runs along the foot of the desk and the hills along the top.
- Zoomed in to a station the picture fades towards plain ground: one of its pixels is
  128 m, which is too coarse to be worth showing at that scale. The backwaters round
  Ernakulam are still hinted at.
- The locator in the corner carries the same picture, so it is the shape of Kerala.
- The speckled wet ground east of Alappuzha is Kuttanad: the paddy land there really is
  below sea level, and the data says so.

## The far hills north of Ernakulam are real

The distant terrain in the 3D world was built when the railway ended at Ernakulam. North
of there it was a flat placeholder with a straight coast, and the sea south of Cape
Comorin was drawn as land. It is rebuilt for all three lines from the same survey, so the
real ranges should now stand inland of the line to Kozhikode. This is the far backdrop
only; the ground near the track was already real.

Seen so far in two places only, in the benchmark's views from source: at Shoranur the
ranges are there behind the station where there was one flat ridge, and at Kozhikode the
sea lies to the west. The rest of the northern line and the view south from Nagercoil
have not been looked at.

## Where the data comes from

NASA/USGS SRTM (the Shuttle Radar Topography Mission), public domain, the same source as
the rest of the game's terrain. Eight of the ten one-degree tiles were already here from
the Kozhikode work; two more (the Palakkad side) were downloaded for this. Details and
checksums are in the asset register.

## What to test

1. **Open the desk (D)** and zoom out with the wheel until the whole railway shows. Is the
   ground readable but out of the way? Press Turn. Zoom into Ernakulam, Alappuzha and
   Shoranur: does the fade towards plain ground feel right, or would you rather keep more
   of the water at station scale?
2. **Ride north of Ernakulam** in daylight (Thrissur, Shoranur, towards Kozhikode) and
   look inland: hills in the distance where there were none. Anything floating, cut off
   or wrongly coloured at the edge of the detailed ground is worth a screenshot.
3. **Ride to Nagercoil** and look south: sea beyond the Cape, not land.
4. Everything listed for R84.
