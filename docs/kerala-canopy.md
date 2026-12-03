# Kerala canopy (night graphics pass, 4 December 2026)

Survey item 1: the land read as African savanna (single trees 20-40 m apart on tan
lawn, trees ending 1.1-1.3 km from the line, dark umbrella-pine impostors, pale
13.6 m palms). Real Kerala lowland is an almost closed canopy of coconut, areca,
jackfruit/mango and banana over the homesteads, with paddy and water as the open
ground. All of this is rendering only (`game/`): no sim, route data or road change.

## Bands, from the line outwards

| Band | What draws it | Where |
|---|---|---|
| 14-110 m from the line | full-mesh trees with LODs (as before, palms now 18-25 m) | `geographic_scenery_chunk.gd` `_planting` |
| 60-110 m | sparse billboard broadleaf/banana understorey | `_outer_canopy(..., UNDERSTOREY_RAIL)` |
| 110 m to the tile edge | dense billboard canopy (groves of 3-8 trees) | `_outer_canopy`, also on landscape tiles |
| far 512 m patches (about 1.2-3 km) | billboard canopy, two species per patch | `_far_canopy` |
| beyond (distant hills) | SRTM horizon lifted by the canopy height on the plains | `geographic_horizon.gd` `canopy_lift` |

- `IMPOSTOR_RAIL` (110 m): no full-mesh tree beyond it. Trees there used to be LOD2
  meshes (jackfruit LOD2 is 63k triangles) to 190 m; they are billboards now, which
  pays for the denser canopy.
- Billboards are batched one MultiMesh per species per tile (`scenery_library.gd`
  `FAR_CELL` 512 m) instead of 128 m cells: draw calls fell although trees rose.
- The canopy uses the same baked trackside atlases as the near trees
  (`FAR_ALIASES`: coconut -> `KL_LS_Coconut_Tall_A`, mango/rain tree -> jackfruit,
  young palm -> leaning coconut, banana). An areca palm is the coconut atlas at
  0.5 width. The old dark rain-tree/mango atlases now only show 75-110 m from the
  line and are lifted to the jackfruit green.
- Land cover: classes 4 (water), 5 (beach), 8 (platform) stay open; 2 (paddy,
  meadow) keeps palms on bunds only. Roads and buildings (6, 7) cover whole 8 m
  cells in town; there trees go between the exact footprints (occupancy). Far
  patches read the tile mask straight out of the tile JSON (`_tile_mask`, no
  feature parse); beyond the mapped tiles, ground below 1.2 m stays open.
- `canopy_openness` (absolute metres) thins some land into open compounds.

## Colour

- Coconut fronds and jackfruit leaves are darker and less sky-glossy
  (`scenery_library.gd` `tune_mesh`, `FROND_TINT`, `LEAF_TINT`); the impostor
  shader applies the same tint to green texels only (`albedo_tint`, `foliage`),
  with a little per-tree variation, so far trees match near ones.
- Garden ground beyond 25-55 m from the line is tinted `GARDEN_FLOOR` (dark green);
  `geographic_ground.gdshader` reads the darker tint as "under canopy": shaded
  understorey and leaf litter, fewer sunlit bald patches.

## Cost

Measured with `tools/look.gd --gpu` back to back against the pre-canopy files
(`.local/night/canopy/ab.sh`); see the night notes for the numbers. The
`vegetation_density` setting thins billboards too (they are vegetation MultiMeshes).

## Not done

- The coconut model's fronds droop like a weeping crown ("feather duster"); fixing
  the shape needs the model, its LODs, batched meshes and impostors re-made.
- The locomotive headlight flood (55 degrees, 170 m) lights the palms beside the
  line at night like floodlights (`train_night_lights.gd`).
