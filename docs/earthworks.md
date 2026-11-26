# Cuttings and embankments

Added 26 November 2026, rendering only. The track, its heights and the simulation are unchanged.

## Where

The elevation data puts the cuttings where the real ones are: Thiruvananthapuram–Nagercoil. About 20% of that section is more than 5 m deep on both sides. The deepest are near Balaramapuram (km 217–218), Parassala (232–237), Kuzhithurai (241–244), Palliyadi (254) and Eraniel (259–262). North of Thiruvananthapuram the line is nearly flat. There, the embankments across the backwaters are the main earthworks.

SRTM measures tree tops, so some cuts may look a few metres deeper than they really are. A bare-earth source (FABDEM) would fix that; its host was unreachable on 26 November.

## Shape (`game/geographic_earthworks.gd`)

- **Cuttings:** the formation, then a 1.6 m side drain, then a cut face up to the land. Shallow cuts are 1:1.5 earth slopes; from about 8 m deep the face stands at 2:1, as laterite does. The crest is slightly rounded. Under 1–2.5 m deep, the old gentle blend is kept.
- **Embankments:** 1:2 side slopes with a lightly rounded top and toe.
- Depots, yards and bridges keep their previous grading.

## Geometry and look

- `game/geographic_formation_support.gd` marks the 8 m terrain cells along cuts deeper than 3 m and fills higher than 2.5 m (`earth_cells`). They are drawn at 2 m through the existing shoreline refinement, which stitches them to the 8 m grid. Steep cells next to a marked band are refined too. Marking takes about 0.9 s at load and covers about 98,000 cells.
- Marked cells get 2 m normals. Steep quads pass a laterite weight in vertex alpha (.975–1). `geographic_ground.gdshader` then draws the face with a triplanar soil texture, vertical water staining, horizontal banding, and grass and creepers on the crest and foot.

## Roads

A road crossing a cutting more than 5.5 m deep stays at land level on a deck (`cut_decks()` in `game/geographic_road_surface.gd`). The deck is at least 6.5 m above rail for the overhead wires, with 25 m approaches. The existing bridge renderer draws the slab, guardrails and piers, and keeps piers off the track. Shallower crossings stay level crossings.

## Checking

`tools/capture_earthworks.gd -- --km=217.7,236.9,243.3,254.5` captures a cab-height and an elevated view at each route kilometre. It also prints the marking time.
