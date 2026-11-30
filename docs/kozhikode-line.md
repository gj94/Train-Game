# Ernakulam–Thrissur–Shoranur–Kozhikode (R73, in progress)

The coast line continued 192 km north of Ernakulam Junction, from the same 6 October 2026
OpenStreetMap extract. Kozhikode becomes the north end of the map.

**Status (30 November 2026):** track, stations, signals and the timetable build and are
tested headless. **Not shippable yet:** terrain and scenery tiles need four SRTM tiles
(N10E075, N10E076, N11E075, N11E076) that are not downloaded. Until then the rail profile
is flat at 4.5 m.

## How it joins

- **Not a second axis.** The mapped main line runs straight on from Ernakulam's north
  throat, so the coast line's chainage continues below zero: Ernakulam Town is at -1.8 km,
  Thrissur -73.3, Shoranur -106.0, Kozhikode -192.0. The dispatcher, planner and frames
  need no new junction logic.
- **Stations come first** in `w.stations` (Kozhikode is index 0), in chainage order.
  Code that meant Ernakulam by `stations[0]` now finds it by code. A station of the
  continuation carries `north = true`; `Kerala.coastal(station)` is true for the original
  Ernakulam–Nagercoil stations only.
- **The first 2.2 km is the straight the game already had** north of Ernakulam, with the
  stabling fans beside it. The mapped track is within 39 m of it (11 m for the first 2 km).
  A reconstructed curve then joins the mapped track 4.5 km out, at most 126 m from it,
  clear of the west stabling roads.
- **Each track takes the stem in front of it.** Ernakulam's own lane names are mirrored
  (its Down stem is the west track). The continuation runs left-handed like the rest of the
  map, so its Down line (southbound, east track) ends on Ernakulam's Up-side stem and its
  Up line starts from the Down-side stem. No track crosses another. Ernakulam keeps its
  "every road serves both directions" platform rule (`north_join`).
- **North portal at Kozhikode**, with 4.7 km of mapped track beyond the station.
- `Kerala.north_line = false` builds the R71/R72 two-line map exactly (signature test).

## Stations

34, platform counts from the route research: Ernakulam Town, Idappally, Kalamassery, Aluva
(3), Chovvara, Angamali (3), Karukutty, Koratti Angadi, Divine Nagar, Chalakudi (3),
Irinjalakuda, Nellayi, Pudukad, Ollur, **Thrissur (4)**, Punkunnam, Mulankunnathukavu (3),
Wadakkanchery, Mullurkara, Vallathol Nagar (4), **Shoranur Junction (7)**, Karakad, Pattambi,
Pallippuram, Kuttippuram, Tirunavaya, Tirur (3), Tanur (3), Parappanangadi, Vallikunnu,
Kadalundi, Feroke, Kallayi, **Kozhikode (4)**.

- Platforms on the running lines only (no loops or crossovers): Ernakulam Town, Idappally,
  Chovvara, Koratti Angadi, Divine Nagar, Nellayi, Punkunnam, Mullurkara, Kallayi.
- Distances agree with the published ones within 0.6 km (Kozhikode 192.75 km against 193.3).
- Seven bridges over 150 m, including the Periyar at Aluva (263 m), Bharathapuzha
  (298 m), Thoothapuzha (341 m), Kadalundi (200 + 282 m) and Chaliyar (255 m).

## Not built

- Shoranur's Palakkad and Nilambur lines and the B-cabin chord; the Guruvayur branch;
  the Vallarpadam line; the chord from the Kottayam line to Ernakulam Town.

## Stabling

Kozhikode, Shoranur and Thrissur are depot stations (`DEPOT_STATIONS`): four stabling
roads off each lane at each end, as at Ernakulam. Without them a train ending at Shoranur
could reach no depot at all, and the search for one (the way to every stabling road on the
map, on every step) slowed a trial run to a crawl. The search is now repeated every
30 seconds and measures the train's own station first (`sim/depot_workings.gd`).

## Kilometres

Kilometre posts, mast plates, the skip map and event locations count outwards from
Ernakulam north of it ("73.3 km north of Ernakulam").

## The day

`tools/author_north_timetable.gd` builds it from the R72 day
(`art/timetables/kerala-coast-overtakes-r72.json`):

- **Every R72 train keeps its times at and south of Ernakulam.**
- **52 trains that used the old portal** gain a leg to or from the Kozhikode portal,
  booked against each other only and pinned to their Ernakulam arrival or departure.
  Calls by class: `N_VB`, `N_SUPERFAST`, `N_MAIL`.
- **Trains due at Ernakulam soon after midnight** join the day at the furthest station
  they can leave after 00:10 (`NORTH_ORIGINS`), or start at Ernakulam.
- **38 new trains** of the line itself: MEMUs and DEMUs Kozhikode–Shoranur,
  Shoranur–Ernakulam and Thrissur–Ernakulam, and three intercity pairs
  Kozhikode–Ernakulam (Double Decker, LHB, Tejas). At Ernakulam they use roads 5 and 6.
- 256 services, none unresolved by the planner. Not yet proven by a full-day run.

## Pipeline

`tools/maps/kozhikode_line.py`: `extract` (wider map box), `plan` (alignment, stations,
sections, bridges to `data/routes/kerala_coast/lines/kozhikode.json`), `terrain`,
`features`, `tiles` (scenery to `data/routes/kerala_north/`). `KERALA_ROUTE_CACHE` points a
git worktree at the main checkout's downloads.
