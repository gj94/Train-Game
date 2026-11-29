# Weather (presentation only)

Settings → Graphics → LIGHT & SHADOW → **Weather**: Clear (default, unchanged
lighting), Humid haze, Overcast, Monsoon rain. Never changes the railway,
timetable, adhesion or saves.

`game/weather.gd` presets scale the day-night lighting (`day_night.gd`): sky
cumulus cover and a grey overcast deck with the sun disc hidden
(`day_night_sky.gdshader` `overcast`), direct sun, sky ambient, the distance-haze
range (`graphics_options`) and near volumetric haze. The global shader parameter
`weather_wetness` (project.godot) darkens and glosses the ground
(`geographic_ground.gdshader`) and roads (`scenery_road.gdshader`).

Monsoon rain (`game/weather_rain.gd`): 14,000 GPU streaks in a 60 m box over the
camera, world-space so a moving train drives through them. Inside a cab or coach
the box moves 4 m out along the view, so rain falls past the windscreen/windows
rather than through the roof. Not yet: rain sound, windscreen drops/wipers, wet
rolling stock, puddles. Tests: `tests/test_weather.gd`.
