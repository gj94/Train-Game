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
var clearance
var segments := {}   # Vector2i -> [[a: Vector2, b: Vector2, y: float, edge: String]]

func _initialize() -> void:call_deferred("run")

func _index(world: RailWorld) -> void:
	for id: String in world.graph.edges:
		if "_DEPOT_" in id:continue
		var edge: Dictionary=world.graph.edges[id]
		var count:=maxi(1,ceili(edge.length/STEP))
		var last: Vector3=world.graph.position(id,0.0)
		for i in range(1,count+1):
			var s_mid: float=edge.length*(i-.5)/count
			var p: Vector3=world.graph.position(id,edge.length*i/count)
			var a:=Vector2(last.x,last.z);var b:=Vector2(p.x,p.z)
			var box:=Rect2(a,Vector2.ZERO).expand(b)
			for x in range(floori(box.position.x/BIN),floori(box.end.x/BIN)+1):
				for z in range(floori(box.position.y/BIN),floori(box.end.y/BIN)+1):
					var key:=Vector2i(x,z)
					if not segments.has(key):segments[key]=[]
					segments[key].append([a,b,(last.y+p.y)*.5,id,s_mid])
			last=p

## Whistle boards: WARN m before the crossing on each running line, for trains coming
## either way, on the driver's left, clear of every track. [{point, forward}].
const WARN := 600.0
func _whistle_boards(world: RailWorld, hits: Array) -> Array:
	var out:=[]
	var t0: Vector3=world.graph.tangent(hits[0].edge,float(hits[0].s),1)
	for sense in [1.0,-1.0]:
		# One direction of travel in the world; each line's own edge may run either way.
		var way: Vector3=t0*sense
		var left0:=Vector3.UP.cross(way).normalized()
		# Left-hand running: trains this way use the line furthest to their left.
		var best:={};var most:=-INF;var d:=1
		for h: Dictionary in hits:
			var lateral:=Vector2(left0.x,left0.z).dot(h.point)
			if best.is_empty() or lateral>most+.5:
				most=lateral;best=h
				d=1 if world.graph.tangent(h.edge,float(h.s),1).dot(way)>0 else -1
		var at:=_walk(world,best.edge,float(best.s),-d,WARN)
		if at.is_empty():continue
		var forward: Vector3=world.graph.tangent(at.edge,at.s,d)
		var p: Vector3=world.graph.position(at.edge,at.s)
		var left:=Vector3.UP.cross(forward).normalized()
		for offset in [3.4,3.9,4.4,5.0,5.6]:
			var q: Vector3=p+left*offset
			if _clear(Vector2(q.x,q.z),3.0) and clearance.clear_point(q,3.0) and not "_P" in str(at.edge):
				out.append({point=[snappedf(q.x,.01),snappedf(p.y,.01),snappedf(q.z,.01)],forward=[snappedf(forward.x,.0001),snappedf(forward.z,.0001)]});break
	return out

func _walk(world: RailWorld, edge: String, s: float, dir: int, distance: float) -> Dictionary:
	var left:=distance
	for i in 64:
		var to_end: float=absf(world.graph.exit_s(edge,dir)-s)
		if left<=to_end:return {edge=edge,s=s+dir*left}
		left-=to_end
		var next: Dictionary=world.graph.next(edge,dir)
		if next.is_empty() or "_DEPOT_" in str(next.edge):return {}
		edge=next.edge;dir=next.dir;s=world.graph.entry_s(edge,dir)
	return {}

func _clear(p: Vector2, metres: float) -> bool:
	for x in range(floori((p.x-metres)/BIN),floori((p.x+metres)/BIN)+1):
		for z in range(floori((p.y-metres)/BIN),floori((p.y+metres)/BIN)+1):
			for s: Array in segments.get(Vector2i(x,z),[]):
				if p.distance_to(Geometry2D.get_closest_point_to_segment(p,s[0],s[1]))<metres:return false
	return true

func _hits(a: Vector2, b: Vector2) -> Array:
	var out:=[];var seen:={}
	var box:=Rect2(a,Vector2.ZERO).expand(b)
	for x in range(floori(box.position.x/BIN),floori(box.end.x/BIN)+1):
		for z in range(floori(box.position.y/BIN),floori(box.end.y/BIN)+1):
			for s: Array in segments.get(Vector2i(x,z),[]):
				var hit=Geometry2D.segment_intersects_segment(a,b,s[0],s[1])
				if hit==null:continue
				var key:="%d,%d" % [roundi(hit.x*10),roundi(hit.y*10)]
				if seen.has(key):continue
				seen[key]=true
				out.append({point=hit,y=s[2],edge=s[3],s=s[4],track=(s[1]-s[0]).normalized()})
	return out

func run() -> void:
	var began:=Time.get_ticks_msec()
	var world:=preload("res://sim/layouts/kerala_coast.gd").build()
	if "--fit-only" in OS.get_cmdline_user_args():
		var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OUT))
		_fit(world,data.crossings)
		for row: Dictionary in data.crossings:row.tracks=int(row.tracks)
		var out:=FileAccess.open(OUT,FileAccess.WRITE)
		out.store_string(JSON.stringify(data,"	"));out.close()
		print("LEVEL_CROSSINGS refitted %d in %.1f s" % [data.crossings.size(),(Time.get_ticks_msec()-began)*.001])
		quit();return
	var geo:=preload("res://game/geographic_data.gd").new(world.scenery.route)
	geo.install_railway(world)
	var sites_at:=preload("res://game/coastal_station_sites.gd").build(world)
	clearance=preload("res://game/scenery_clearance.gd").new(world.graph)
	_index(world)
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
					var found:=_hits(a,b)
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
			if _clear(at,6.0):lodge=[snappedf(local.x,.01),snappedf(local.y,.01)];break
		var boards:=_whistle_boards(world,s.hits).filter(func(b):return not preload("res://game/coastal_station_sites.gd").contains(sites_at,b.point[0],b.point[2],8.0))
		rows.append({boards=boards,lodge=lodge,id="lc:%d:%d" % [roundi(s.point.x),roundi(s.point.y)],point=[snappedf(s.point.x,.01),snappedf(s.y,.01),snappedf(s.point.y,.01)],
			road=[snappedf(s.direction.x,.0001),snappedf(s.direction.y,.0001)],track=[snappedf(s.track.x,.0001),snappedf(s.track.y,.0001)],
			span=snappedf(s.span,.01),tracks=s.tracks,width=s.width,highway=s.highway,way=s.way,km=snappedf(float(rail.get("s",0.0))*.001,.01)})
	rows.sort_custom(func(a,b):return a.km<b.km)
	_fit(world,rows)
	var file:=FileAccess.open(OUT,FileAccess.WRITE)
	file.store_string(JSON.stringify({source="Mapped road/railway crossings at grade (OSM tiles, ODbL) matched to the game's tracks by tools/maps/build_level_crossings.gd. Render only.",crossings=rows},"\t"))
	file.close()
	print("LEVEL_CROSSINGS mapped=%d unmatched=%d sites=%d in_station=%d written=%d in %.1f s" % [mapped,unmatched,sites.size(),in_station,rows.size(),(Time.get_ticks_msec()-began)*.001])
	quit()

func _fit(_world: RailWorld, rows: Array) -> void:
	# Against the railway as the game runs it, with the portal tracks beyond the ends.
	var tracks:=preload("res://game/scenery_clearance.gd").new(preload("res://sim/layouts/kerala_coast.gd").build(true).graph)
	for row: Dictionary in rows:preload("res://game/level_crossing_view.gd").fit_row(row,tracks)
