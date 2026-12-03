extends SceneTree
## Level-crossing gate sites for the lineside furniture (render only).
## For every crossing the map records (game/geographic_level_crossings.gd: a road and a
## railway way that meet at grade), it finds where that same road crosses the game's
## own tracks within RADIUS, and writes one gate site per crossing: the road's centre
## line over the railway, its direction and width, and how far the tracks span along it.
## The simulation never reads this file.
##   Godot --headless --path . --script res://tools/maps/build_level_crossings.gd [-- --fit-only]
## Each gate line is then fitted to every track really there (level_crossing_view.gd fit_row:
## barriers and booms clear of all tracks, none left outside the gates). --fit-only refits
## the existing file without re-reading the map, after the railway changes.
const Level := preload("res://game/geographic_level_crossings.gd")
const WIDTHS := preload("res://game/geographic_road_surface.gd").WIDTHS
const OUT := "res://data/terrain/level_crossings.json"
const STEP := 4.0
const BIN := 64.0
const Boards := preload("res://game/level_crossing_boards.gd")
var clearance
var index   # Boards: the game's tracks, segment by segment

func _initialize() -> void:call_deferred("run")

## Map roads that pass over the railway within BRIDGE_NEAR of a crossing: the crossing is
## under a road overbridge, where the map's at-grade road is the old road the bridge
## replaced (or a service road beside it), not a level crossing.
const BRIDGE_NEAR := 50.0
var tiles := {}
## Parsed tiles are large: keep only the last few (crossings are visited in route order).
const TILE_CACHE := 24
var tile_order := []
func _tile(geo, key: Vector2i) -> Array:
	if not tiles.has(key):
		if tile_order.size()>=TILE_CACHE:tiles.erase(tile_order.pop_front())
		tiles[key]=geo.tile(key).get("features",[]);tile_order.append(key)
	return tiles[key]

func _under_bridge(geo, row: Dictionary) -> bool:
	var p:=Vector2(row.point[0],row.point[2])
	for x in range(floori((p.x-90)/Level.TILE),floori((p.x+90)/Level.TILE)+1):
		for z in range(floori((p.y-90)/Level.TILE),floori((p.y+90)/Level.TILE)+1):
			var offset:=Vector2(x,z)*Level.TILE
			for f: Dictionary in _tile(geo,Vector2i(x,z)):
				if f.kind!="road" or f.tags.get("highway","") in ["footway","path","steps","pedestrian","cycleway","proposed","construction"]:continue
				if f.tags.get("bridge","no")=="no" and float(f.tags.get("layer","0"))<=0:continue
				for line in Level._lines(f.geometry):
					for i in range(1,line.size()):
						var a:=Vector2(line[i-1][0],line[i-1][1])+offset;var b:=Vector2(line[i][0],line[i][1])+offset
						if Geometry2D.get_closest_point_to_segment(p,a,b).distance_to(p)>BRIDGE_NEAR+40.0:continue
						for h: Dictionary in index.hits(a,b):
							if h.point.distance_to(p)<=BRIDGE_NEAR:return true
	return false

## A road the game raises over the railway from its surveyed profiles (road-surfaces.json,
## game/geographic_road_profiles.gd: road overbridges and their approaches) within
## BRIDGE_NEAR of the crossing.
var profiles
func _profile_bridge(row: Dictionary) -> bool:
	if profiles==null:profiles=preload("res://game/geographic_road_profiles.gd").new()
	var p:=Vector2(row.point[0],row.point[2]);var rail_y: float=row.point[1]
	var seen:={}
	for x in range(floori((p.x-BRIDGE_NEAR)/profiles.CELL),floori((p.x+BRIDGE_NEAR)/profiles.CELL)+1):
		for z in range(floori((p.y-BRIDGE_NEAR)/profiles.CELL),floori((p.y+BRIDGE_NEAR)/profiles.CELL)+1):
			for item: Dictionary in profiles.cells.get(Vector2i(x,z),[]):
				if seen.has(item):continue
				seen[item]=true
				if not item.bridge and minf(float(item.ya),float(item.yb))<rail_y+3.0:continue
				for h: Dictionary in index.hits(item.a,item.b):
					if h.point.distance_to(p)<=BRIDGE_NEAR:return true
	return false

## The railway in a cutting deep enough that the game carries this road over it on a
## bridge (geographic_road_surface.gd cut_decks): no crossing at rail level there.
func _in_deep_cut(geo, row: Dictionary) -> bool:
	var Surface:=preload("res://game/geographic_road_surface.gd")
	var x: float=row.point[0];var z: float=row.point[2]
	var rail: Dictionary=geo.nearest_rail(x,z)
	if rail.is_empty() or rail.distance>6.0 or rail.get("bridge",false) or rail.get("depot",false) or rail.get("yard",false):return false
	if not preload("res://game/geographic_tunnels.gd").at(rail.s,40.0).is_empty():return false
	return geo.height_at(x,z)-(float(rail.height)-.15)>=Surface.CUT_BRIDGE_DEPTH

## The road's centre line each side of the crossing as the map draws it (roads bend, and
## the approach furniture follows them): [-Z side, +Z side], each [[x, z], ...] in the
## crossing's frame every APPROACH_STEP metres outwards to APPROACH_REACH, ending where
## the mapped road does. Across the railway itself (the map's road may stop at a track,
## its far piece start beyond) the line runs straight on for up to APPROACH_BRIDGE metres.
const APPROACH_REACH := 40.0
const APPROACH_STEP := 2.0
const APPROACH_BRIDGE := 14.0
func _approaches(geo, row: Dictionary) -> Array:
	var p:=Vector2(row.point[0],row.point[2]);var road:=Vector2(row.road[0],row.road[1]).normalized()
	var segments:=[]
	for x in range(floori((p.x-70)/Level.TILE),floori((p.x+70)/Level.TILE)+1):
		for z in range(floori((p.y-70)/Level.TILE),floori((p.y+70)/Level.TILE)+1):
			var offset:=Vector2(x,z)*Level.TILE
			for f: Dictionary in _tile(geo,Vector2i(x,z)):
				if f.kind!="road" or not Level.road_at_grade(f.tags) or f.tags.get("highway","") in ["footway","path","pedestrian","cycleway"]:continue
				for line in Level._lines(f.geometry):
					for i in range(1,line.size()):
						var a:=Vector2(line[i-1][0],line[i-1][1])+offset;var b:=Vector2(line[i][0],line[i][1])+offset
						if Geometry2D.get_closest_point_to_segment(p,a,b).distance_to(p)<=APPROACH_REACH+25.0:segments.append([a,b])
	var inverse:=Basis.looking_at(Vector3(road.x,0,road.y),Vector3.UP).inverse()
	var out:=[]
	for side in [-1.0,1.0]:
		# Local +Z is the world's -road.
		var pos: Vector2=p;var dir: Vector2=-side*road;var points:=[];var travelled:=0.0;var mapped:=0
		# Bounded: a step that gets nowhere (a dead end, where the nearest road point is the
		# one already reached) ends the line, and so does the step count.
		for step_index in ceili(APPROACH_REACH/APPROACH_STEP)+4:
			if travelled>=APPROACH_REACH:break
			var guess: Vector2=pos+dir*APPROACH_STEP
			var best:=3.0;var hit:=Vector2.INF;var heading: Vector2=dir
			for s: Array in segments:
				var along: Vector2=(s[1]-s[0]).normalized()
				if along.dot(dir)<0:along=-along
				if along.dot(dir)<.6:continue
				var q:=Geometry2D.get_closest_point_to_segment(guess,s[0],s[1])
				if q.distance_to(guess)<best:best=q.distance_to(guess);hit=q;heading=along
			var on_road:=hit!=Vector2.INF and pos.distance_to(hit)>=APPROACH_STEP*.5
			if not on_road:
				if travelled>=APPROACH_BRIDGE:break
				hit=guess
			travelled+=pos.distance_to(hit);pos=hit;dir=(dir*.35+heading*.65).normalized()
			var local:=inverse*Vector3(pos.x-p.x,0,pos.y-p.y)
			# With the ground's height there, in the crossing's frame (its origin .2 m under
			# the rail level), for the ramps and furniture (level_crossing_view.gd road_ground).
			points.append([snappedf(local.x,.01),snappedf(local.z,.01),snappedf(float(geo.ground_at(pos.x,pos.y))-(float(row.point[1])-.2),.01)])
			if on_road:mapped=points.size()
		# Points run straight on past the end of the mapped road are not a road.
		points.resize(mapped)
		out.append(points)
	return out

## W/L boards for every crossing (game/level_crossing_boards.gd), never in a station.
func _boards(rows: Array, sites_at) -> void:
	var stations:=preload("res://game/coastal_station_sites.gd")
	var allowed:=func(q: Vector3)->bool:return clearance.clear_point(q,3.0) and not stations.contains(sites_at,q.x,q.z,8.0)
	for row: Dictionary in rows:
		var reach:=8.0
		for g in row.get("gates",[]):reach=maxf(reach,absf(float(g[0])))
		row.boards=index.boards(Vector2(row.point[0],row.point[2]),Vector2(row.road[0],row.road[1]),reach,allowed)

func run() -> void:
	var began:=Time.get_ticks_msec()
	var world:=preload("res://sim/layouts/kerala_coast.gd").build()
	var geo:=preload("res://game/geographic_data.gd").new(world.scenery.route)
	var sites_at:=preload("res://game/coastal_station_sites.gd").build(world)
	clearance=preload("res://game/scenery_clearance.gd").new(world.graph)
	index=Boards.new(world.graph)
	if "--fit-only" in OS.get_cmdline_user_args():
		# Without re-reading the map's crossings: refit the gates, deck and tracks, drop
		# those under a road overbridge, and place the W/L boards again.
		var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OUT))
		# --first=N: only the first N rows, and nothing written (a trial of the tool).
		var first:=-1
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--first="):first=int(arg.trim_prefix("--first="))
		if first>=0:data.crossings=data.crossings.slice(0,first)
		geo.install_railway(world)
		geo.station_sites=preload("res://game/coastal_station_sites.gd").build(world,geo)
		var rows:=_finish(world,geo,sites_at,data.crossings)
		for row: Dictionary in rows:row.tracks=int(row.tracks)
		data.crossings=rows
		print("LEVEL_CROSSINGS peak static memory %.0f MB" % (OS.get_static_memory_peak_usage()/1048576.0))
		if first>=0:
			print("LEVEL_CROSSINGS trial of %d rows, approaches %s; nothing written" % [rows.size(),rows.map(func(r):return [r.approaches[0].size(),r.approaches[1].size()])])
			quit();return
		var out:=FileAccess.open(OUT,FileAccess.WRITE)
		out.store_string(JSON.stringify(data,"	"));out.close()
		print("LEVEL_CROSSINGS refitted %d in %.1f s" % [rows.size(),(Time.get_ticks_msec()-began)*.001])
		quit();return
	geo.install_railway(world)
	var sites:=[]
	var mapped:=0;var unmatched:=0
	for key: Vector2i in geo.tile_keys:
		var features: Array=geo.tile(key).get("features",[])
		if not features.any(func(f):return f.kind=="rail"):continue
		var offset:=Vector2(key)*Level.TILE
		var roads:={}
		for f in features:
			if f.kind=="road":roads[f.id]=f
		for crossing: Dictionary in Level.scan(features,offset):
			mapped+=1
			var road: Dictionary=roads.get(crossing.way,{})
			if road.is_empty():continue
			# The same road where it meets the game's tracks near the mapped point.
			var hits:=[];var direction:=Vector2.ZERO
			for line in Level._lines(road.geometry):
				for i in range(1,line.size()):
					var a:=Vector2(line[i-1][0],line[i-1][1])+offset;var b:=Vector2(line[i][0],line[i][1])+offset
					if Geometry2D.get_closest_point_to_segment(crossing.point,a,b).distance_to(crossing.point)>Level.RADIUS:continue
					var found: Array=index.hits(a,b)
					if not found.is_empty() and direction==Vector2.ZERO:direction=(b-a).normalized()
					hits.append_array(found)
			if hits.is_empty() or direction==Vector2.ZERO:unmatched+=1;continue
			# Crossings that meet the track at a shallow angle are road-beside-rail, not a crossing.
			if absf(direction.dot(hits[0].track))>.94:continue
			var centre:=Vector2.ZERO;var y:=0.0
			for h in hits:centre+=h.point;y+=h.y
			centre/=hits.size();y/=hits.size()
			var near:=-INF;var far:=INF
			for h in hits:
				var along: float=(h.point-centre).dot(direction)
				near=maxf(near,along);far=minf(far,along)
			# Centre the gates between the outermost tracks, not on the mean of them.
			centre+=direction*(near+far)*.5;var half_span:=(near-far)*.5;near=half_span;far=-half_span
			# A road over a platform road beside its platform meets the platform and its fence.
			var on_platform:=false
			for h in hits:
				for st in world.stations:
					if h.edge in st.platform_tracks:
						var span:=preload("res://sim/berth_clearance.gd").platform_span(world,h.edge)
						if h.s>span.x-25.0 and h.s<span.y+25.0:on_platform=true
			if on_platform:continue
			sites.append({point=centre,y=y,direction=direction,track=hits[0].track,span=near-far,tracks=hits.size(),
				width=float(WIDTHS.get(str(road.tags.get("highway","")),4.5)),highway=str(road.tags.get("highway","")),way=str(crossing.way),hits=hits})
	# One site per crossing: the map often has it in two tiles, or the road twice.
	var kept:=[]
	for s: Dictionary in sites:
		var duplicate:=false
		for k: Dictionary in kept:
			if k.point.distance_to(s.point)<20.0:duplicate=true;break
		if not duplicate:kept.append(s)
	var rows:=[];var in_station:=0
	for s: Dictionary in kept:
		if s.highway in ["footway","path","steps"]:continue
		# Inside a station the game builds platforms and fences across the old road.
		if preload("res://game/coastal_station_sites.gd").contains(sites_at,s.point.x,s.point.y,12.0):in_station+=1;continue
		var rail: Dictionary=geo.nearest_rail(s.point.x,s.point.y)
		# The gatekeeper's lodge by whichever corner is clear of every track.
		var lodge:=[]
		var across:=Vector2(-s.direction.y,s.direction.x)
		for corner in [Vector2(1,1),Vector2(-1,1),Vector2(1,-1),Vector2(-1,-1)]:
			var local:=Vector2(corner.x*(s.width*.5+3.3),corner.y*(s.span*.5+6.6))
			# Local frame: -Z runs along the road, +X across it.
			var at: Vector2=s.point-s.direction*local.y+across*local.x
			if index.clear(at,6.0):lodge=[snappedf(local.x,.01),snappedf(local.y,.01)];break
		rows.append({boards=[],lodge=lodge,id="lc:%d:%d" % [roundi(s.point.x),roundi(s.point.y)],point=[snappedf(s.point.x,.01),snappedf(s.y,.01),snappedf(s.point.y,.01)],
			road=[snappedf(s.direction.x,.0001),snappedf(s.direction.y,.0001)],track=[snappedf(s.track.x,.0001),snappedf(s.track.y,.0001)],
			span=snappedf(s.span,.01),tracks=s.tracks,width=s.width,highway=s.highway,way=s.way,km=snappedf(float(rail.get("s",0.0))*.001,.01)})
	rows.sort_custom(func(a,b):return a.km<b.km)
	rows=_finish(world,geo,sites_at,rows)
	var file:=FileAccess.open(OUT,FileAccess.WRITE)
	file.store_string(JSON.stringify({source="Mapped road/railway crossings at grade (OSM tiles, ODbL) matched to the game's tracks by tools/maps/build_level_crossings.gd. Render only.",crossings=rows},"\t"))
	file.close()
	print("LEVEL_CROSSINGS mapped=%d unmatched=%d sites=%d in_station=%d written=%d in %.1f s" % [mapped,unmatched,sites.size(),in_station,rows.size(),(Time.get_ticks_msec()-began)*.001])
	quit()

## Drops the crossings under road overbridges, fits the rest and places their boards.
func _finish(world: RailWorld, geo, sites_at, rows: Array) -> Array:
	var kept:=[]
	for row: Dictionary in rows:
		if _under_bridge(geo,row):print("LEVEL_CROSSINGS under a road bridge, dropped: %s (%s)" % [row.id,row.get("way","")]);continue
		if _profile_bridge(row):print("LEVEL_CROSSINGS under a surveyed road overbridge, dropped: %s (%s)" % [row.id,row.get("way","")]);continue
		if _in_deep_cut(geo,row):print("LEVEL_CROSSINGS road bridged over a deep cutting, dropped: %s (%s)" % [row.id,row.get("way","")]);continue
		kept.append(row)
	_fit(world,kept)
	_boards(kept,sites_at)
	for row: Dictionary in kept:row.approaches=_approaches(geo,row)
	var boards:=0;var both:=0
	for row: Dictionary in kept:
		boards+=row.boards.size()
		if row.boards.size()>=2:both+=1
	print("LEVEL_CROSSINGS kept %d of %d; W/L boards %d, both approaches at %d" % [kept.size(),rows.size(),boards,both])
	return kept

func _fit(_world: RailWorld, rows: Array) -> void:
	# Against the railway as the game runs it, with the portal tracks beyond the ends.
	var tracks:=preload("res://game/scenery_clearance.gd").new(preload("res://sim/layouts/kerala_coast.gd").build(true).graph)
	for row: Dictionary in rows:preload("res://game/level_crossing_view.gd").fit_row(row,tracks)
