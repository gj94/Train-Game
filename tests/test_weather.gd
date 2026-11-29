extends RefCounted
const Weather := preload("res://game/weather.gd")
const Options := preload("res://game/graphics_options.gd")

func test_every_weather_has_complete_settings_and_clear_changes_nothing():
	for name in Weather.NAMES:
		var w: Dictionary=Weather.preset(name)
		for key in ["cover","overcast","sun","ambient","fog","haze","wet","rain"]:
			if not w.has(key):return name+" lacks "+key
	var clear: Dictionary=Weather.preset("clear")
	if clear.sun!=1.0 or clear.fog!=1.0 or clear.haze!=1.0 or clear.wet!=0.0 or clear.rain!=0.0:return "Clear must leave lighting as before"
	if Options.OPTIONS.weather.default!="clear":return "Weather must default to clear"
	return true

func test_monsoon_is_darker_wetter_and_closer_than_overcast_and_hazy():
	var m: Dictionary=Weather.preset("monsoon");var o: Dictionary=Weather.preset("overcast");var h: Dictionary=Weather.preset("hazy")
	if not (m.sun<o.sun and o.sun<h.sun and h.sun<1.0):return "Sunlight should fall from hazy to overcast to monsoon"
	if not (m.wet==1.0 and m.rain==1.0 and h.rain==0.0):return "Only the monsoon rains"
	var haze:={begin=300.0,end=2200.0}
	var clear_range:=Weather.haze_range(haze,"clear")
	var monsoon_range:=Weather.haze_range(haze,"monsoon")
	if clear_range!=Vector2(300,2200):return "Clear haze range changed: %s" % clear_range
	if monsoon_range.y>=clear_range.y or monsoon_range.x>=clear_range.x:return "Monsoon haze should close in"
	return true
