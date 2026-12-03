# Real bridges (researched bridge types)

The map's 198 rail bridges were all drawn by one generic builder: a 1.35 m concrete
slab on wall piers. Since 3 December 2026 the larger crossings are drawn as what the
real bridges are built as, from research per bridge. Display only: track, speed
limits and the operating day are unchanged.

- **Data:** `data/routes/kerala_coast/bridge_types.json`, keyed by the bridge's first
  OpenStreetMap way id. Each running line (D, U, or M on single line) gets its own
  single-track bridge: double-line crossings are usually two bridges of different ages.
  A platform road on a bridge (Feroke, Piravom Road) takes its station's record of the
  line it serves; ladder roads (`XLD0`, `XRU1`) their line letter.
- **Builder:** `game/geographic_bridge_styles.gd`, called from
  `game/geographic_bridge_deck.gd` for a styled span; every other span keeps the
  generic deck exactly. Piers stand on a span grid from the bridge start, so both
  bridges of a pair line up.
- **Types:** steel deck plate girders with an open deck (web stiffeners, cross frames,
  walkways), steel through Warren trusses (Feroke), prestressed concrete T-girders and
  box girders (ballasted, kerbs, pipe railings). Piers: stone masonry with cutwaters,
  twin round columns with cap beam and pile cap, portal frames, cylinder pairs,
  hammerheads, walls. Paint: Indian Railways aluminium-grey, blue at Piravom Road.
- **Fitting the terrain:** the game's ground under a bridge is the 32 m survey and the
  span's water level, often nearer the deck than the real river bed. Girders keep
  their researched depth where there is room and are made shallower (to 1.0-1.1 m)
  where the ground or water would meet them.

## The bridges done (13 spans)

| Bridge | Length | Built as (evidence) |
|---|---:|---|
| Aroor-Kumbalam (backwater) | 928 m | PSC girders, ~30 m, twin columns (photos) |
| Tirunettur x2, Aroor (same 1989 coastal line) | 187-197 m | as Aroor-Kumbalam (by line) |
| Kuttippuram (Bharathapuzha) | 341 m | two bridges: steel plate girders on cylinder pairs / masonry (OSM beam, photos) |
| Shoranur (Bharathapuzha) | 298 m | two bridges: steel plate girders on tall masonry piers with cutwaters (photos) |
| Kadalundi river x2 | 282 m, 200 m | old steel plate girders on masonry; new PSC box 33 x 20.011 m (bridge board) |
| Aluva, Thuruth (Periyar) | 263 m | steel plate girders on portal piers / masonry (photos) |
| Feroke (Chaliyar) | 255 m | steel through trusses on cylinder pairs; PSC on hammerheads (photos) |
| Kappil, Paravur (backwaters) | 212 m, 187 m | steel plate girders on laterite masonry; PSC box alongside (photos) |
| Perumon (Ashtamudi Lake) | 206 m | steel plate girders, open deck, masonry piers (OSM name, photos) |
| Piravom Road (Muvattupuzha) | 199 m | blue steel plate girders on capped piers; PSC alongside (photos) |

Span lengths not on a bridge board are estimated from photos against coach length
(standard 18.3 / 24.4 / 30.5 m spans). Which line of a pair is the older bridge is not
verified. Photos were reference only (Google Images: Trainspo, Flickr, YouTube and
Facebook stills, Alamy and Dreamstime previews; Wikimedia Commons); no pixels are used.

## Next

The remaining 185 spans are shorter (most under 100 m). Next candidates: the other
spans over 100 m, then a rule by line and age for the small ones (19th-century lines:
plate girders on masonry; the 1989 coastal line: PSC on twin columns) if approved.
To look at them in the game, ride or fly over Kadalundi, Feroke, Shoranur or
Aroor-Kumbalam.