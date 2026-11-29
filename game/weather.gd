extends RefCounted
## Presentation-only weather (graphics setting). Never touches the railway,
## timetables or adhesion. Each preset scales the day-night lighting:
##   cover    sky cumulus coverage (day_night_sky.gdshader cloud_cover)
##   overcast grey sky veil, sun disc hidden
##   sun      direct sunlight multiplier
##   ambient  sky ambient multiplier (overcast skies are bright and shadowless)
##   fog      distance-haze range multiplier (<1 = thicker)
##   haze     volumetric (near) haze density multiplier
##   wet      ground/road wetness (global shader parameter weather_wetness)
##   rain     rain particle density 0..1
const PRESETS := {
	"clear":    {cover=.45,overcast=0.0,sun=1.0, ambient=1.0, fog=1.0, haze=1.0,wet=0.0, rain=0.0},
	"hazy":     {cover=.30,overcast=.25,sun=.80, ambient=1.05,fog=.62, haze=1.8,wet=0.0, rain=0.0},
	"overcast": {cover=.95,overcast=.75,sun=.30, ambient=1.25,fog=.70, haze=1.4,wet=.15, rain=0.0},
	"monsoon":  {cover=1.0,overcast=1.0,sun=.12, ambient=1.10,fog=.38, haze=2.6,wet=1.0, rain=1.0},
}
const NAMES := ["clear","hazy","overcast","monsoon"]
const LABELS := ["Clear","Humid haze","Overcast","Monsoon rain"]

static func preset(name: String) -> Dictionary:
	return PRESETS.get(name,PRESETS.clear)

## Apply to the running game: lighting, distance haze, wetness and rain.
static func apply(game, name: String, haze: Dictionary) -> void:
	var w:=preset(name)
	RenderingServer.global_shader_parameter_set("weather_wetness",float(w.wet))
	if game==null or game.wv==null:return
	var dn=game.wv.get("day_night")
	if dn!=null:
		dn.weather=w
		if game.wv.world!=null:dn.update(game.wv.world.clock_seconds(),true)
	var rain=game.get_node_or_null("WeatherRain")
	if w.rain>0 and rain==null:
		rain=preload("res://game/weather_rain.gd").new();rain.name="WeatherRain";rain.game=game
		game.add_child(rain)
	if rain!=null:rain.set_intensity(float(w.rain))

## Distance-haze range for the weather (graphics_options applies it).
static func haze_range(haze: Dictionary, name: String) -> Vector2:
	var f: float=preset(name).fog
	return Vector2(haze.begin*f,lerpf(haze.begin*f+200.0,haze.end,f))
