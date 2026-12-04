# Trackside details (5 December 2026)

The user: "You can search for photos of Indian trackside scenery and implement them as
well." What real Kerala photos show is in `docs/trackside-reference.md`. This note ranks
what the game lacks against them, says what was built, and what is left.

## What is missing, ranked by how much it shows from the cab at speed

Judged on look.gd cab, low and aerial pictures of the game at KYJ-OCR, the paddy at
xz:20999,82756, level crossings lc#60/#150/#240, Thuravur (TUVR), Aroor (AROR), ERS, CLT,
KTYM and TVC (`.local/night2/trackside/before/`) against the photos.

1. **Rank grass and weeds to the ballast toe** (the lineside is a mown lawn with tufts;
   every photo shows 0.6-1.5 m rank grass and bushes on the cess and banks). The largest
   single difference, but it is ground cover: the trees agent's files tonight
   (`coastal_groundcover.gd`, `scenery_library.gd`). Left for that work.
2. **The railway land boundary**: house compound walls (laterite or limewashed plaster)
   and the railway's concrete post-and-wire fence, 12-16 m from the line. They are the
   long horizontal lines that frame the view in every village and town; the game had open
   lawn up to the shrubs. **Built.**
3. **Culverts**: a pair of low parapets every few hundred metres, whitewashed or damp grey
   concrete with a painted number, the most frequent structure on the line; the game had
   none (only mapped bridges of 6 m and more). They pass close beside the cab, so they
   give the sense of speed that open lawn does not. **Built.**
4. **Permanent-way material on the cess**: concrete sleeper stacks and released rails.
   Close to the track, seen on every IR line. Cheap. **Built.**
5. A wider, worn red-earth cess path beside the ballast (the game's red strip is too
   narrow and too clean). Ground texture: earthworks/railway chunk files, not mine.
6. Relay/IPS huts by stations and level crossings (small brick or concrete huts, flat
   roof). Not built (time).
7. Level-crossing lodge in the newer Kerala style (flat roof, sky-blue and white, water
   tank, raised winch platform). The game's tiled-gable lodge is a real older type: a
   matter of variety, not an error. Not built.
8. Concrete side drains in station throats and cuttings; hoardings and wall adverts
   facing the line; shrines; people and cattle on the cess (the chunk has some life).

## What was built: `game/trackside_details.gd`

Built per detailed 512 m scenery tile on the builder thread, called from
`geographic_scenery_chunk.gd build()` (two lines, after `trackside_dressing.gd`, before
the tile's merged geometry is finished and before planting). Everything goes into the
tile's existing `architecture_detail` surface (one merged mesh per tile, already
present wherever there are buildings), so it adds no draw call where the tile already
had that surface and no new material; it ends with that surface at 650 m. Positions come
from route chainage hashes, never from the chunk's random sequence, so tree placement
is not reshuffled and the same place always shows the same things. It reads only data
the tile build already has (alignment segments, track clearance, land-cover mask, tile
features); no file reads.

- **Culverts.** At every mapped stream that crosses the running line off a bridge, and
  one per 420 m bin at 82% chance otherwise (about two a kilometre). Both headwalls or
  none. Each wall stands where the track clearance (`vegetation_clearance`, 3.15 m round
  every track centre) leaves 1.05 m more, i.e. from about 4.2 m off the outer track
  centre: clear of OHE mast footings (3.1 m), signals and speed boards (in the same
  clearance). Top 0.35 m over rail, 3.6-6 m long, 0.36 m thick with a coping; 45%
  limewashed with a black number patch, the rest damp grey concrete with a white panel
  and black number. Where the bank is more than 1.3 m high: splayed wing walls, a dark
  culvert mouth at the toe, a dark wet outfall. Not within 60 m of a station site or 25 m
  of a bridge.
- **Boundary.** Along each side in 6 m pieces at 13.2-15.6 m from the alignment (about
  10.5-13 m beyond the outer track), in runs of up to 150 m broken by 6-27 m gaps.
  Compound walls only where houses stand within 48 m (laterite 62%, limewashed or
  painted plaster 28%, none 10%), 1.3-1.7 m high, pillars every 3 m, coping. In open land
  without houses, the railway's precast-post fence with three strands on 30% of runs,
  nothing elsewhere (the chunk's boundary hedges remain). Never on paddy, water, beach,
  platforms, roads (tile occupancy), within 25 m of a station site, on a bridge, near a
  mapped yard track, or more than 3.5 m above or below the track. Walls register in the
  tile's occupancy, so the planting that follows keeps clear of them.
- **Cess material.** Per 700 m bin: a sleeper stack (55%: 4-8 layers of 4-7 PSC
  sleepers on timber packing, at least 2.2 m beyond the track clearance) and released
  rails (45%: 2-4 rusty 13 m rails lying in the cess).

`TRAIN_GAME_NO_TRACKSIDE_DETAILS=1` leaves all of it out (before/after pictures and
measurements with the same code).

Tests: `tests/test_trackside_details.gd` (clear of both tracks, walls only with homes
behind them, rebuilt the same, the switch).

## Night

Nothing here carries a light. Limewashed parapets catch the headlight; no light was
added (the night agent's files).

## Roads and railway geometry

Nothing stands on a road (the tile's occupancy includes every mapped and border road with
a metre's margin) or moves one; the level-crossing geometry, the railway and precinct
geometry are unchanged. **Road surfaces need no regenerating for this work.**
