# R73 release notes (draft, 30 November 2026)

R72 plus **the main line north of Ernakulam: Ernakulam Town, Aluva, Thrissur, Shoranur
and Kozhikode**. The map now runs 470 km from Kozhikode to Nagercoil, with the Kottayam loop.

## The line

- **192 km, 34 new stations, double line**, from the same map data as the rest. Kozhikode is
  the new north end; trains enter and leave the map 4.7 km beyond it.
- **Big stations:** Thrissur (4 platforms), Shoranur Junction (7), Kozhikode (4), with
  Aluva, Angamali, Chalakudi, Mulankunnathukavu, Tirur and Tanur at 3 and Vallathol Nagar at 4.
- **It runs straight on from Ernakulam Junction's north end.** Ernakulam Town is 1.8 km up
  the line, between the stabling yards.
- **Terrain:** from 4.5 m at Ernakulam to 61 m near Mullurkara, steepest 1.25%. Station
  heights are within 3 m of the published ones.
- **Scenery:** 3,081 map tiles (about 97,000 buildings, 42,000 road pieces), seven bridges
  over 150 m including the Periyar at Aluva, the Bharathapuzha before Shoranur and the
  Chaliyar at Feroke.
- **Speeds:** 130 km/h line. 92 curves post their own limits: a run of 80 km/h curves
  between Thrissur and Shoranur, 75 km/h into Kozhikode.
- **Stabling** at Thrissur, Shoranur and Kozhikode, so trains can start and end there.

## The day: Kerala Overtakes 256

- **256 services** (R72: 218).
- **Every R72 train keeps its times at and south of Ernakulam.** The 52 trains that used to
  appear just north of Ernakulam now run the line: 30 through the Kozhikode portal, the
  rest starting or ending at Kozhikode, Shoranur or Thrissur as their names say.
- **38 new trains** on the line itself: MEMUs and DEMUs Kozhikode–Shoranur,
  Shoranur–Ernakulam and Thrissur–Ernakulam, and three intercity pairs
  Kozhikode–Ernakulam (Double Decker, LHB, Tejas).
- A Vande Bharat takes about 2 h 10 min from Kozhikode to Ernakulam.
- Trains due at Ernakulam just after midnight join the day at the furthest station they
  can leave after 00:10.

Full-day check: RUNSUMMARY

## Not built

- Shoranur's lines to Palakkad and Nilambur and the B-cabin chord; the Guruvayur branch;
  the Vallarpadam line; the chord from the Kottayam line to Ernakulam Town.
- Station buildings on the new line; level-crossing gates.

## Simulation cost

One 1/60 s step with the machine otherwise quiet: 2.3 ms at 03:00, 4.7–4.8 ms with 46–50
trains (R72: 1.7 and 3.4 ms). One step in a hundred takes 8–23 ms.

## Not compatible with R72

The railway changed, so **R72 saves and exported service files do not load in R73**.

## What to test

1. **Ride north from Ernakulam:** M072 (Double Decker, 06:40 to Kozhikode) or L120 (MEMU to
   Shoranur). Watch Ernakulam Town, the Periyar bridge at Aluva and the climb after Thrissur.
2. **Shoranur:** seven platforms; watch a MEMU terminate and go to the stabling roads.
3. **Kozhikode:** arrive on a through train and watch it leave the map northwards.
4. **A whole run:** V001 from beyond Kozhikode to Nagercoil, about 5 hours.
5. **Dispatcher (D):** the route strip now starts at Kozhikode; Ernakulam is at 196 km.
6. **Report:** frame rate north of Ernakulam, floating or sunk roads and buildings near the
   track, anything odd where the line meets Ernakulam, and long waits at Ernakulam.
