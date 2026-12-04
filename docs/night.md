# Night

How the railway looks after dark, and why (night pass, 5 December 2026). The
reference is cab-view night footage of electric trains in Kerala: a long narrow
beam down the track, rails, sleepers and ballast shining in it, boards and signal
posts flashing back, the nearest lineside catching a little spill, the country
beyond black, and other trains' headlights seen as dazzling points from far off.

## The headlight (`game/train_night_lights.gd`)
Two spot lights per lit cab end, as before, but shaped differently:

- **Main beam**: a 12 degree cone (half angle) dipped 0.7 degrees, shaped by a
  projector image made once at start (`_beam_pattern`, 64 x 64): a hot core under
  2 degrees either side of the axis, a faint shoulder to 5, a cut-off about 1.5
  degrees above the axis (nothing climbs the trees) and less light into the near
  ground. Energy 105 bright, 35 dim (was 42 / 14 over a 34 degree cone). Specular
  .25, so the rail heads shine back.
- **Flood**: 40 degree half angle dipped 38 degrees, so its top edge is about level
  with the lamp and it never reaches the tree crowns; range 75 m; a soft, centre
  weighted cone (`spot_angle_attenuation` 5.0). Energy 13. No shadow.

Godot 4.7 quirks found on the way (both checked in small test scenes):
- A spot light's **projector only lights anything while the light casts a
  shadow**. With no shadow the lamp gives no light at all. So the projector is on
  only when the beam casts its shadow: at night (`night > .3`) and within 140 m of
  the camera (the shadow's own fade distance). Otherwise the beam is a plain
  5 degree cone (`_shape`, `set_near`; the train view checks the distance of its
  lit lamp once a frame).
- `spot_angle_attenuation` works the other way round from the docs' wording: a
  **larger value gives a softer, centre-weighted cone**; at .2 the edge is a hard
  line.

Retro-reflective boards (`game/shaders/speed_board_plate.gdshader`) answer any
non-directional light near the eye, so they still flash back in the narrower beam.

## Train lamps seen from outside (`game/shaders/train_lamp_glare.gdshader`)
One additive, camera-facing, depth-tested sprite shader for:
- the headlight's glare on a drawn train (the `HeadlightGlare` child of the lamp),
- the red tail lamp on the outer end of the last vehicle (`tail_lamp`, shown by
  `game/ported_train_view.gd`; flashes about once a second, as IR LED tail lamps do),
- the lamps of trains too far away to be drawn (`game/far_train_lights.gd`).

The sprite keeps at least 22 px (tail lamp 13 px) on screen at night and dims with
distance instead of shrinking away; it is brightest head-on and nothing from behind.
A lamp beyond the camera's far plane is drawn at 97 % of it along its own line of
sight, the same size on screen. Lamps are dark by day, as the lens always was.

### Far lamps (`game/far_train_lights.gd`)
A node made by `game/day_night.gd` that binds itself to the running game (current
scene's `world`, `train_views`, `wv`). Every 0.5 s it finds the active trains without
a drawn model within 9 km (one track position each); every 0.1 s it places a
headlight and a tail lamp for each of at most 32 of them in one MultiMesh. A train
that gets a model (loads at 3.2 km, `traffic_presentation.gd`) shows its own lamps
with the same shader, so nothing jumps.

Before: an oncoming train's lamp existed only once its model had loaded (3.2 km),
popped in with it, and was a 1.1 m quad with no minimum size: under a pixel beyond
about 0.9 km at 1600 x 900 (about 2 km at 4K); its light faded out at 450-600 m.

## Stations (`game/station_lighting.gd`)
Lamp posts on the open platform beyond the shed are now dimmer (4.5) than the
fittings under it (6): pools under the shed, dimmer open ends.

## Houses (`game/shaders/night_window.gdshader`)
Not every room of a lived-in house is lit: 3 m cells of the house model are dark
(about a third) or lit to their own level.

## Tools
- `tools/night_light_count.gd`: `tools/look.gd` with a `LOOKLIGHTS` line after each
  `LOOKGPU` (omni and spot lights on and in view, and how many cast shadows).
- `tools/night_trains.gd`: the same with trains: `--train=<stock>` standing at the
  place, `--oncoming=<m>,...` on the other line facing the camera, `--far-only` for
  far lamps alone.
