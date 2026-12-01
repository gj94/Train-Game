extends RefCounted
## Real OSM coastal alignment; operational loops/signals are a reconstruction.
## Pure data/simulation: no scene nodes, GPU resources or view state.
const ROOT := "res://data/routes/kerala_coast/"
const Stock := preload("res://sim/stock/ported_stock.gd")
const Busy := preload("res://sim/timetables/kerala_busy.gd")
const SERVICE_COUNT := 32
static var _source := {}
## Second line (Ernakulam–Kottayam–Kayamkulam). It has its own chainage axis,
## LINE_BASE onwards, and joins the coast line at the north throats of
## Ernakulam and Kayamkulam. Coast-only tools and tests turn it off.
const LINE_ROOT := "res://data/routes/kerala_coast/lines/"
const LINE_BASE := 400000.0
static var branch_lines := true
## The coast line continued north of Ernakulam to Kozhikode (lines/kozhikode.json,
## R73). It is not another axis: its positions are negative coast chainages and
## its stations come first, so the map's north end is Kozhikode. Needs
## branch_lines; `north_line = false` keeps Ernakulam as the north end.
static var north_line := true
static var _merged := {}
var data: Dictionary
var distance := PackedFloat64Array()
var line_start := 0 # first alignment index of the second line; 0 when absent
var branch := {}
var northern := {} # the continuation north of Ernakulam, when built
var adjacent := {} # station code -> {L: tracks, R: tracks}
var by_code := {}
var junction_switches := {}
var operations: Dictionary
## Crossover switches registered explicitly (straight road is always "normal").
var crossover_switches := {}
var crossover_diagonals: Array = []
## Kozhikode, Shoranur and Thrissur are on the line continued north (R73):
## trains that start or end there need stabling of their own, 100 km from any other.
const DEPOT_STATIONS := ["ERS","ALLP","KYJ","QLN","TVCN","TVC","NCJ","CLT","SRR","TCR"]
## Depot groups whose roads have an exit signal reading towards the station, so
## that a service can start from the depot (Job C Stage 2, docs/depot-audit.md):
## the groups that serve starts, by the shortest move. Each road's signal stands
## EXIT_SIGNAL_OFFSET metres in from its fan points, facing out; it is named
## after its road with "-X" (TVC_DEPOT_RM_ROAD1-X).
const DEPOT_EXITS := {TVC=["LU","RM"],ERS=["LD","RK"],KYJ=["LU","RD"],SRR=["LU","RD"],QLN=["LU","RD"],
	NCJ=["RD"],CLT=["LU"],TCR=["LU"],ALLP=["RM"]}
const EXIT_SIGNAL_OFFSET := 205.0

static func source() -> Dictionary:
	if _source.is_empty(): _source = JSON.parse_string(FileAccess.get_file_as_string(ROOT+"route.json"))
	return _source

## Coast data with the second line appended: alignment and chainage (offset by
## LINE_BASE), stations, sections, spans and station operations.
static func merged() -> Dictionary:
	if not _merged.is_empty() and _merged.north==north_line:return _merged
	var route: Dictionary=source()
	var operations: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"operations.json"))
	var line: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(LINE_ROOT+"kottayam.json"))
	# The northern continuation is already in coast order and coast chainage.
	var north: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(LINE_ROOT+"kozhikode.json")) if north_line else {}
	var data:=route.duplicate(false)
	var chain: Array=north.get("chainage",[])+route.chainage
	for s in line.chainage:chain.append(float(s)+LINE_BASE)
	data.chainage=chain
	data.alignment=north.get("alignment",[])+route.alignment+line.alignment
	data.coast_start=north.get("alignment",[]).size()
	data.line_start=data.coast_start+route.alignment.size()
	var stations: Array=north.get("stations",[])+route.stations
	for st: Dictionary in line.stations:
		var copy:=st.duplicate(true);copy.s=float(st.s)+LINE_BASE;stations.append(copy)
	data.stations=stations
	var sections: Array=north.get("sections",[])+operations.sections
	for section: Dictionary in line.sections:
		var copy:=section.duplicate(true);copy.start=float(section.start)+LINE_BASE;copy.end=float(section.end)+LINE_BASE;sections.append(copy)
	data.sections=sections
	var spans: Array=north.get("spans",[])+route.spans
	for span: Dictionary in line.spans:
		var copy:=span.duplicate(true);copy.start=float(span.start)+LINE_BASE;copy.end=float(span.end)+LINE_BASE;spans.append(copy)
	data.spans=spans
	var bridges: Array=north.get("bridges",[]).duplicate(true)
	for bridge: Dictionary in line.bridges:
		var copy:=bridge.duplicate(true);copy.start=float(bridge.start)+LINE_BASE;copy.end=float(bridge.end)+LINE_BASE;bridges.append(copy)
	var signs: Dictionary=line.signs.duplicate();signs.merge(north.get("signs",{}))
	var north_operations: Array=north.operations.stations if north_line else []
	_merged={route=data,stations=north_operations+operations.stations+line.operations.stations,signs=signs,bridges=bridges,
		north=north_line,north_stations=north_operations.size(),north_info={} if north.is_empty() else {id=north.id,name=north.name,length=float(north.length_m),join=north.join,codes=north.stations.map(func(st):return st.code)},
		line={id=line.id,name=line.name,base=LINE_BASE,length=float(line.length_m),junctions=line.junctions,codes=line.stations.map(func(st):return st.code),
			terminal_depots=line.get("terminal_depots",[]),
			km_offset=float(line.stations[0].km_from_ers)*1000.0-float(line.stations[0].s)}}
	data.frames=[{base=LINE_BASE,length=float(line.length_m),north=float(line.junctions.north.coast_s),south=float(line.junctions.south.coast_s)}]
	return _merged

## A station of the original coast line, Ernakulam to Nagercoil: not on the
## Kottayam line and not on the continuation north of Ernakulam. The earlier
## scenarios (K1-K7, the busy and network days) run on these.
static func coastal(station: Dictionary) -> bool:
	return not station.has("line") and not station.get("north",false)

static func build(boundary_network: bool=false) -> RailWorld:
	var builder = load("res://sim/layouts/kerala_coast.gd").new()
	return builder._build(boundary_network)

func point(s: float, offset: float = 0.0) -> Array:
	var lo:=0
	var hi:=distance.size()-1
	if line_start>0:
		if s>=LINE_BASE-20000.0:lo=line_start
		else:hi=line_start-1
	var index := clampi(distance.bsearch(clampf(s,distance[lo],distance[hi]))-1,lo,hi-1)
	var h: float=distance[index+1]-distance[index]
	var t: float=(s-distance[index])/h
	var a: Array=data.alignment[index]
	var b: Array=data.alignment[index+1]
	var left:=maxi(lo,index-1)
	var right:=mini(hi,index+2)
	var before: Array=data.alignment[left]
	var after: Array=data.alignment[right]
	var ax: float=(b[0]-before[0])/(distance[index+1]-distance[left])
	var az: float=(b[2]-before[2])/(distance[index+1]-distance[left])
	var bx: float=(after[0]-a[0])/(distance[right]-distance[index])
	var bz: float=(after[2]-a[2])/(distance[right]-distance[index])
	var x: float
	var z: float
	var dx: float
	var dz: float
	if t<0 or t>1:
		# Buffer ends may extend outside the imported polyline: no cubic extrapolation.
		dx=(b[0]-a[0])/h;dz=(b[2]-a[2])/h
		x=a[0]+t*h*dx;z=a[2]+t*h*dz
	else:
		var t2:=t*t;var t3:=t2*t
		# Local differences avoid cancellation in 200 km geographic coordinates.
		x=a[0]+(-2*t3+3*t2)*(b[0]-a[0])+(t3-2*t2+t)*h*ax+(t3-t2)*h*bx
		z=a[2]+(-2*t3+3*t2)*(b[2]-a[2])+(t3-2*t2+t)*h*az+(t3-t2)*h*bz
		dx=(-6*t2+6*t)*(b[0]-a[0])/h+(3*t2-4*t+1)*ax+(3*t2-2*t)*bx
		dz=(-6*t2+6*t)*(b[2]-a[2])/h+(3*t2-4*t+1)*az+(3*t2-2*t)*bz
	var length:=sqrt(dx*dx+dz*dz)
	return [x-dz/length*offset,lerpf(a[1],b[1],t),z+dx/length*offset]

func _node(w: RailWorld, id: String, s: float, offset: float) -> void:
	w.graph.add_metric_node(id,point(s,offset))
	w.graph.nodes[id].chainage = s
	w.graph.nodes[id].lateral = offset

func _edge(w: RailWorld, id: String, a: String, b: String, speed: float = 80, direction: int = 0, middle_offset: float = INF, parent: Array = []) -> void:
	var sa: float = w.graph.nodes[a].chainage
	var sb: float = w.graph.nodes[b].chainage
	var oa: float = w.graph.nodes[a].lateral
	var ob: float = w.graph.nodes[b].lateral
	# A junction point lies on both lines: use the other end's chainage axis.
	if (sa>=LINE_BASE-20000.0)!=(sb>=LINE_BASE-20000.0):
		if w.graph.nodes[a].has("alias"):sa=w.graph.nodes[a].alias.s;oa=w.graph.nodes[a].alias.lateral
		else:sb=w.graph.nodes[b].alias.s;ob=w.graph.nodes[b].alias.lateral
	# Curves impose their permanent limit on any track laid through them.
	speed = minf(speed, _zone_limit(sa, sb, "", true))
	var middle := []
	for sample in range(ceili(sa/2.5),floori(sb/2.5)+1):
		var s: float=sample*2.5
		if s<=sa+.001 or s>=sb-.001: continue
		# A piece of a split plain-line block follows its parent block's transition.
		var off := lerpf(oa,ob,smoothstep(sa,sb,s)) if parent.is_empty() else lerpf(parent[2],parent[3],smoothstep(parent[0],parent[1],s))
		if not is_inf(middle_offset):
			off = lerpf(oa,middle_offset,smoothstep(sa,sa+195,s)) if s<(sa+sb)*.5 else lerpf(middle_offset,ob,smoothstep(sb-195,sb,s))
		middle.append(point(s,off))
	w.graph.add_metric_edge(id,a,b,middle,speed/3.6,direction)
	w.graph.edges[id].chainage_start = sa
	w.graph.edges[id].chainage_end = sb
	w.graph.edges[id].lateral = middle_offset if not is_inf(middle_offset) else (oa+ob)*.5

func _build(boundary_network: bool=false) -> RailWorld:
	data = source()
	operations=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"operations.json"))
	var signs: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"station-signs.json"))
	data=data.duplicate(false)
	data.sections=operations.sections
	var station_operations: Array=operations.stations
	var coast_stations: int=data.stations.size()
	if branch_lines:
		var all: Dictionary=merged()
		data=all.route.duplicate(false)
		station_operations=all.stations
		operations.stations=station_operations
		signs=signs.duplicate();signs.merge(all.signs)
		line_start=data.line_start
		branch=all.line
		coast_stations+=all.north_stations
		northern=all.north_info
	distance = PackedFloat64Array(data.chainage)
	var on_branch:={}
	for st: Dictionary in data.stations:
		adjacent[st.code]={L=0,R=0};on_branch[st.code]=st.has("line")
	for section: Dictionary in data.sections:
		# A junction station's own entry is its coast section; the other line's
		# section starts at the junction points, outside the station.
		if section.has("line")==on_branch[section.a]:adjacent[section.a].R=int(section.tracks)
		if section.has("line")==on_branch[section.b]:adjacent[section.b].L=int(section.tracks)
	var w := RailWorld.new()
	w.scenery = {geographic=true,layout_id="kerala_coast",route=data,route_root=ROOT,
		corridor=false,x_min=-2000.0,x_max=130000.0}
	if not branch.is_empty():
		# Chainage frames for comparing positions on different lines (sim/line_frames.gd).
		var north: Dictionary=branch.junctions.north;var south: Dictionary=branch.junctions.south
		w.scenery.frames=data.frames
		w.scenery.lines=[branch]
		if not northern.is_empty():w.scenery.north=northern
		w.scenery.extra_bridges=merged().bridges
	if boundary_network:
		w.scenery.boundary_network=true
		w.scenery.network_portals={}
	for i in data.stations.size():
		var st: Dictionary = data.stations[i].duplicate(true)
		st.merge(signs.get(st.code,{}),true)
		var p := point(st.s)
		st.origin = Vector3(p[0],p[1],p[2])
		st.platforms = []
		st.platform_tracks = []
		st.track_z = []
		st.building = st.origin
		# Real station names/locations; road numbering here belongs to the game.
		st.operating_roads=station_operations[i].roads.duplicate(true)
		st.passenger_open=station_operations[i].get("passenger_open",true)
		st.name=station_operations[i].get("register_name",st.name)
		st.official_km=station_operations[i].get("register_km",null)
		st.through_halt=station_operations[i].through
		if capacity_loops and mapped_roads_requests==0 and _on_single_line(i) and st.through_halt:_capacity_loop(st)
		st.roads=st.operating_roads.size()
		# Extra ladder turnouts need extra throat length, not progressively shorter
		# passenger roads. Retain a full 1 km road beyond the innermost turnouts.
		var ladder_length:=0.0
		for lane in ["D","U"]:
			var roads: Array=st.operating_roads.filter(func(r):return r.lane==lane and not r.get("storage",false))
			var length:=0.0
			for j in maxi(0,roads.size()-2):length+=_ladder_span(roads[j].offset,roads[j+1].offset)
			ladder_length=maxf(ladder_length,length)
		st.yard_half=maxf(520.0+ladder_length,station_operations[i].get("minimum_yard_half",0.0))
		st.platform_details={}
		st.adjacent_tracks=adjacent[st.code]
		w.stations.append(st)
		by_code[st.code]=st
		_station(w,st,i)
	if not northern.is_empty():by_code[northern.join.station].north_join=true
	if not branch.is_empty():
		for key in ["north","south"]:_junction(w,branch.junctions[key],key=="north")
		for depot: Dictionary in branch.get("terminal_depots",[]):
			var station: Dictionary=by_code[depot.station]
			station.line_depot=depot.end
			station.no_depot=station.get("no_depot",[])+[str(depot.replaces)]
	for i in data.sections.size():
		_section(w,data.sections[i],i)
	_single_line_groups(w)
	# End approaches terminate outside the station platform ends.
	for i in [0,coast_stations-1]:
		var st: Dictionary = w.stations[i]
		for lane in ["D","U"]:
			var station_node: String = _outer(st,"L" if i==0 else "R",lane)
			station_node=_depot_exit(w,st,station_node,-1 if i==0 else 1,lane,80 if boundary_network else 30)
			if boundary_network:
				_boundary(w,st,station_node,i==0,lane)
				continue
			var buffer: String = st.code+"_BUFFER_"+lane
			_node(w,buffer,w.graph.nodes[station_node].chainage+(-300 if i==0 else 300),st.operating_roads[0 if lane=="D" else 1].offset)
			_edge(w,st.code+"_END_"+lane,buffer if i==0 else station_node,station_node if i==0 else buffer,30)
	_register_crossovers(w)
	_register_junctions(w)
	# Register all 3-edge station forks after connecting the adjacent sections.
	for id in w.graph.nodes:
		var roads: Array = w.graph.nodes[id].edges
		if roads.size()!=3: continue
		if crossover_switches.has(id): continue
		var forward := []
		var backward := []
		for eid in roads:
			if w.graph.edges[eid].a==id: forward.append(eid)
			else: backward.append(eid)
		var trunk: String = forward[0] if forward.size()==1 else backward[0]
		var branches: Array = backward if forward.size()==1 else forward
		branches.sort_custom(func(a,b): return absf(w.graph.edges[a].lateral)<absf(w.graph.edges[b].lateral))
		w.graph.add_switch(id,trunk,branches[0],branches[1],195)
	for id in crossover_switches:
		var legs: Array=crossover_switches[id]
		w.graph.add_switch(id,legs[0],legs[1],legs[2],195)
	for road: String in w.depots:
		var entry: Dictionary=w.depots[road]
		var group: String=road.get_slice("_ROAD",0).trim_prefix(str(entry.station)+"_DEPOT_")
		if group in DEPOT_EXITS.get(entry.station,[]):w.add_signal(road+"-X",road,-int(entry.direction),EXIT_SIGNAL_OFFSET)
	data.depot_alignment=[]
	for eid: String in w.graph.edges:
		if "_DEPOT_" not in eid:continue
		var e: Dictionary=w.graph.edges[eid]
		var points:=[]
		for k in range(0,ceili(e.length),25):
			var p:=w.graph.position(eid,float(k));points.append([p.x,p.y,p.z])
		var end:=w.graph.position(eid,e.length);points.append([end.x,end.y,end.z])
		data.depot_alignment.append({points=points,s=e.chainage_start})
	# A shared depot access is running line: give it and the adjoining plain
	# line one limit, so a curve split between them never reads as a depot limit.
	for id: String in w.graph.edges.keys():
		if "_DEPOT_" not in id or not id.ends_with("_ACCESS"):continue
		var junction:=id.trim_suffix("_ACCESS")+"_J"
		if not w.graph.nodes.has(junction):continue
		for other: String in w.graph.nodes[junction].edges:
			if "_DEPOT_" in other:continue
			var limit: float=minf(w.graph.edges[id].speed_limit,w.graph.edges[other].speed_limit)
			w.graph.edges[id].speed_limit=limit;w.graph.edges[other].speed_limit=limit
	# Restrictions as data for planners and views: [{from, to, limit, lane?, work?}].
	w.scenery.curve_zones=curve_zones()
	w.scenery.works=WORKS
	w._update_automatic_blocks()
	return w

func _boundary(w: RailWorld, st: Dictionary, station_node: String, north: bool, lane: String) -> void:
	var outward:= -1 if north else 1
	var direction:=1 if lane=="D" else -1
	var offset: float=w.graph.nodes[station_node].lateral
	var chainage: float=w.graph.nodes[station_node].chainage
	var gate: String=st.code+"_BOUNDARY_"+lane
	var outer: String=st.code+"_NETWORK_"+lane
	_node(w,gate,chainage+outward*2000,offset)
	_node(w,outer,chainage+outward*3200,offset)
	var approach: String=st.code+"_END_"+lane
	var road: String=st.code+"_PORTAL_"+lane
	_edge(w,approach,gate if north else station_node,station_node if north else gate,80,direction)
	_edge(w,road,outer if north else gate,gate if north else outer,80,direction)
	var entering: bool=direction!=outward
	w.scenery.network_portals[road]={kind="entry" if entering else "exit",boundary="north" if north else "south",direction=direction,station=st.code}
	# Entry starts at rest on a separate full-rake reception. Both signals still
	# require the ordinary dispatcher/interlocking route before any movement.
	if entering:
		w.add_signal(road+"-E",road,direction,60)
		w.add_signal(approach+"-H",approach,direction,60)

func _ladder_span(a: float,b: float) -> float:
	var offset:=absf(b-a)
	return maxf(100.0,maxf(offset*13.0,sqrt(6.0*offset*250.0)))

func _station(w: RailWorld, st: Dictionary, index: int) -> void:
	var c: String = st.code
	var s: float = st.s
	if st.through_halt:
		for p in range(1,st.roads+1):
			var lane: String="M" if st.roads==1 else st.operating_roads[p-1].lane
			var offset: float=st.operating_roads[p-1].offset
			_node(w,c+"_L"+lane,s-500,offset)
			_node(w,c+"_R"+lane,s+500,offset)
			var id: String="%s_P%d" % [c,st.operating_roads[p-1].road]
			_edge(w,id,c+"_L"+lane,c+"_R"+lane,_station_speed(index),0 if st.roads==1 else (1 if lane=="D" else -1))
			st.platform_tracks.append(id)
			st.track_z.append(offset)
			st.platform_details[id]=st.operating_roads[p-1]
		return
	for end in ["L","R"]:
		var signum := -1 if end=="L" else 1
		var single: bool = adjacent[c][end]==1
		for lane in ["D","U"]:
			_node(w,c+"_"+end+lane,s+signum*st.yard_half,st.operating_roads[0 if lane=="D" else 1].offset)
		if not single:_crossovers(w,st,end)
		if single:
			_node(w,c+"_"+end+"M",s+signum*(st.yard_half+200),0)
			for lane in ["D","U"]:
				var a: String = c+"_"+end+"M" if end=="L" else c+"_"+end+lane
				var b: String = c+"_"+end+lane if end=="L" else c+"_"+end+"M"
				# The lead continuing straight from the single line (same lateral as
				# the line) is plain track at line speed; only the diverging one is a
				# turnout speed. A VB running through on the main must not slow.
				var straight: bool=absf(float(st.operating_roads[0 if lane=="D" else 1].offset))<.5
				_edge(w,c+"_"+end+"LEAD_"+lane,a,b,SINGLE_LINE_SPEED if straight else 60)
	for lane in ["D","U"]:
		var roads: Array=st.operating_roads.filter(func(r):return r.lane==lane and not r.get("storage",false))
		var left: String=c+"_L"+lane
		var right: String=c+"_R"+lane
		var ladder_distance:=0.0
		for j in roads.size():
			var road: Dictionary=roads[j]
			var id: String="%s_P%d" % [c,road.road]
			_edge(w,id,left,right,_station_speed(index) if road.road<=2 else 35,0,road.offset)
			st.platform_tracks.append(id)
			st.track_z.append(road.offset)
			st.platform_details[id]=road
			# Keep a train waiting at its starter inside the 195 m fouling limit.
			w.add_signal(c+"-S"+str(int(road.road)),id,1,210)
			w.add_signal(c+"-N"+str(int(road.road)),id,-1,210)
			if j<roads.size()-2:
				var next_left: String=c+"_L"+lane+str(j)
				var next_right: String=c+"_R"+lane+str(j)
				ladder_distance+=_ladder_span(road.offset,roads[j+1].offset)
				_node(w,next_left,s-st.yard_half+ladder_distance,roads[j+1].offset)
				_node(w,next_right,s+st.yard_half-ladder_distance,roads[j+1].offset)
				_edge(w,c+"_LADDER_L"+lane+str(j),left,next_left,25)
				_edge(w,c+"_LADDER_R"+lane+str(j),next_right,right,25)
				left=next_left;right=next_right
	for road in st.operating_roads:
		if not road.get("storage",false):continue
		var id: String="%s_P%d" % [c,road.road]
		_node(w,id+"_STORAGE_A",s-350,road.offset)
		_node(w,id+"_STORAGE_B",s+350,road.offset)
		_edge(w,id,id+"_STORAGE_A",id+"_STORAGE_B",15)
		st.platform_tracks.append(id);st.track_z.append(road.offset);st.platform_details[id]=road
	st.platform_tracks.sort_custom(func(a,b):return int(a.split("_P")[1])<int(b.split("_P")[1]))

## Outermost node of a station's running line at one end (crossovers sit
## between the platform fan and the line beyond).
func _outer(st: Dictionary, end: String, lane: String) -> String:
	return st.get("outer",{}).get(end+lane,st.code+"_"+end+lane)

## Two crossovers between the Down and Up running lines outside the platform
## fan at a double-line station end, so every platform road is reachable from
## both lines (as on Indian Railways) without any diamond crossing:
## - outer: the arriving line crosses over towards the station;
## - inner: a train leaving from the other side's road regains its own line.
## Arrivals at the L end run on D, at the R end on U.
func _crossovers(w: RailWorld, st: Dictionary, end: String) -> void:
	var c: String=st.code
	var signum:=-1.0 if end=="L" else 1.0
	var fan: float=st.s+signum*st.yard_half
	var arrive:="D" if end=="L" else "U"
	var other:="U" if end=="L" else "D"
	var offsets:={D=float(st.operating_roads[0].offset),U=float(st.operating_roads[1].offset)}
	var span:=_ladder_span(offsets.D,offsets.U)
	var at:={}
	# Distances outward from the fan: arrive lane at 25 and 45+2L, other at 25+L and 45+L.
	at[arrive]=[25.0,45.0+2.0*span];at[other]=[25.0+span,45.0+span]
	if not st.has("outer"):st.outer={}
	for lane in ["D","U"]:
		var previous: String=c+"_"+end+lane
		for k in 2:
			var node: String="%s_X%s%s%d" % [c,end,lane,k]
			_node(w,node,fan+signum*at[lane][k],offsets[lane])
			_edge_between(w,"%s_X%s%s%d" % [c,end,lane,k],previous,node,DOUBLE_LINE_SPEED)
			previous=node
		st.outer[end+lane]=previous
	# Inner crossover: other lane (k=0 at 25+L) to arrive lane (k=0 at 25).
	# Outer crossover: arrive lane (k=1 at 45+2L) to other lane (k=1 at 45+L).
	var diagonals:=[["%s_X%s%s0" % [c,end,other],"%s_X%s%s0" % [c,end,arrive],"%s_XOVER_%s0" % [c,end]],
		["%s_X%s%s1" % [c,end,arrive],"%s_X%s%s1" % [c,end,other],"%s_XOVER_%s1" % [c,end]]]
	for pair in diagonals:
		_edge_between(w,pair[2],pair[0],pair[1],30)
		crossover_diagonals.append(pair)

## After every edge exists: trunk is the straight leg on the side away from the
## diagonal, normal the straight leg towards it, reverse the diagonal.
func _register_crossovers(w: RailWorld) -> void:
	for pair in crossover_diagonals:
		for k in 2:
			var node: String=pair[k]
			var far: String=pair[1-k]
			var diagonal: String=pair[2]
			var toward_far: float=signf(w.graph.nodes[far].chainage-w.graph.nodes[node].chainage)
			var straight:=[]
			for eid in w.graph.nodes[node].edges:
				if eid!=diagonal:straight.append(eid)
			var normal: String="";var trunk: String=""
			for eid in straight:
				var e: Dictionary=w.graph.edges[eid]
				var neighbour: String=e.b if e.a==node else e.a
				if signf(w.graph.nodes[neighbour].chainage-w.graph.nodes[node].chainage)==toward_far:normal=eid
				else:trunk=eid
			crossover_switches[node]=[trunk,normal,diagonal]

## Single-lead junction with the second line, just outside a station's
## crossovers: a short stem of the coast line (worked in both directions inside
## station limits), a lead to the junction point, and a turnout there onto the
## line's Down and Up tracks. Every platform reaches the line through the
## existing crossovers. Positions come from the line data; the line's alignment
## starts or ends exactly at the junction point.
func _junction(w: RailWorld, spec: Dictionary, north: bool) -> void:
	var st: Dictionary=by_code[spec.station]
	var c: String=st.code
	var key: String=str(spec.end)+str(spec.lane)
	var anchor: String=_outer(st,spec.end,spec.lane)
	var outward:=-1.0 if spec.end=="L" else 1.0
	var joint: String=c+"_KJ"
	_node(w,joint,w.graph.nodes[anchor].chainage+outward*float(spec.stem),w.graph.nodes[anchor].lateral)
	_edge_between(w,c+"_KSTEM",anchor,joint,DOUBLE_LINE_SPEED)
	if not st.has("outer"):st.outer={}
	st.outer[key]=joint
	# The stabling fan on this side of the throat moves out beyond the point
	# where the second line has curved clear of it (R71). Dropping it instead
	# sent terminating trains across the throat and delayed departures.
	if spec.has("depot_setback"):
		if not st.has("depot_setback"):st.depot_setback={}
		st.depot_setback[key]=float(spec.depot_setback)
	else:st.no_depot=st.get("no_depot",[])+[key]
	var at: float=LINE_BASE+(0.0 if north else float(branch.length))
	var point_node: String=c+"_KS"
	_node(w,point_node,at,0)
	w.graph.nodes[point_node].alias={s=float(spec.coast_s),lateral=float(spec.coast_lateral)}
	_edge_between_alias(w,c+"_KLEAD",point_node,joint,60)
	var inward: float=100.0 if north else -100.0
	_node(w,c+"_KD",at+inward,-LOOP_SPACING)
	_node(w,c+"_KU",at+inward,0)
	for lane in ["D","U"]:
		var far: String=c+"_K"+lane
		_edge(w,c+"_KTURN_"+lane,point_node if north else far,far if north else point_node,60 if lane=="D" else 80,1 if lane=="D" else -1)
	junction_switches[joint]=[c+"_KSTEM",c+"_KLEAD"]
	crossover_switches[point_node]=[c+"_KLEAD",c+"_KTURN_U",c+"_KTURN_D"]

## Edge between a junction point (second line) and a coast node, in coast chainage.
func _edge_between_alias(w: RailWorld, id: String, point_node: String, coast_node: String, speed: float) -> void:
	if w.graph.nodes[point_node].alias.s<=w.graph.nodes[coast_node].chainage:_edge(w,id,point_node,coast_node,speed)
	else:_edge(w,id,coast_node,point_node,speed)

## After the sections exist: the stem is the trunk, the coast line the normal
## road and the lead to the second line the reverse road.
func _register_junctions(w: RailWorld) -> void:
	for node: String in junction_switches:
		var legs: Array=junction_switches[node]
		var onward: String=""
		for eid: String in w.graph.nodes[node].edges:
			if eid not in legs:onward=eid
		crossover_switches[node]=[legs[0],onward,legs[1]]

## Sectional speeds (R62): the double line is cleared for 130 km/h, the
## single line for 110. Timetabled services carry their own caps (Vande
## Bharat 130, everything else 110), as booked maximum permissible speeds.
const DOUBLE_LINE_SPEED := 130.0
const SINGLE_LINE_SPEED := 110.0

## Single-line capacity (R62): as on Indian single lines, every station is a
## crossing station. A halt gains one loop with its own platform; stations that
## already have two or more roads keep their mapped layout. The loop goes on the side
## whose outermost road has no platform outside it (5.3 m track spacing, new
## platform outside); if both sides have one, it forms an island with the
## outermost road (12.5 m). Mapped roads are unchanged; added roads carry
## `added: "capacity loop"`.
## Dispatcher scenario tests written for the mapped (R61) station roads turn
## them off for their own suite by counting themselves in `mapped_roads_requests`.
static var capacity_loops := true
static var mapped_roads_requests := 0
const LOOP_SPACING := 5.3
const ISLAND_SPACING := 12.5

func _on_single_line(index: int) -> bool:
	var tracks: Dictionary=adjacent[data.stations[index].code]
	return tracks.L==1 or tracks.R==1

func _capacity_loop(st: Dictionary) -> void:
	var roads: Array=st.operating_roads
	var best: Dictionary={}
	for side in [1.0,-1.0]:
		var outer: Dictionary=roads[0]
		for r in roads:
			if float(r.offset)*side>float(outer.offset)*side:outer=r
		# A face on this side, its only one or one of two (Dhanuvachapuram's single
		# road has one each side): the loop then stands clear of it, as an island.
		var outward: bool=float(r_width(outer))>0 and int(side) in outer.get("platform_sides",[outer.platform_side]).map(func(v):return int(v))
		var option:={side=side,outer=outer,island=outward}
		if best.is_empty() or (best.island and not outward):best=option
	var side: float=best.side
	var outer: Dictionary=best.outer
	var number:=0
	for r in roads:number=maxi(number,int(r.road))
	var lane: String="U" if roads.size()==1 else str(outer.lane)
	roads.append({offset=float(outer.offset)+side*(ISLAND_SPACING if best.island else LOOP_SPACING),road=number+1,lane=lane,
		service="loop",platform_side=int(-side if best.island else side),platform_width=3.43,added="capacity loop"})
	st.through_halt=false

static func r_width(road: Dictionary) -> float:
	return float(road.get("platform_width",0))

## Plain-line speed through station index: the slower adjacent section.
func _station_speed(index: int) -> float:
	return SINGLE_LINE_SPEED if _on_single_line(index) else DOUBLE_LINE_SPEED

## Permanent restrictions on curves (Indian Railways broad gauge: V = 0.27 *
## sqrt((cant 165 + deficiency 75 mm) * R) = 4.18 sqrt(R) km/h, posted in 5 km/h
## steps) and temporary restrictions at engineering work sites (R62). A work
## site restricts one line of a double line ("D"/"U"), or the single line ("M").
const CANT_SPEED := 4.18
const CURVE_STEP := 10.0
const CURVE_CHORD := 50.0
const WORKS := [
	{from=29500.0,to=30300.0,lane="M",limit=30.0,work="track renewal"},
	{from=84000.0,to=84700.0,lane="D",limit=45.0,work="deep screening"},
	{from=103500.0,to=104300.0,lane="U",limit=30.0,work="sleeper renewal"},
	{from=120000.0,to=120700.0,lane="D",limit=50.0,work="bridge strengthening"},
	{from=120000.0,to=120700.0,lane="U",limit=50.0,work="bridge strengthening"},
	{from=162500.0,to=163200.0,lane="D",limit=30.0,work="rail renewal"},
	{from=194500.0,to=195200.0,lane="U",limit=45.0,work="deep screening"},
	{from=210500.0,to=211200.0,lane="M",limit=50.0,work="formation repair"},
	{from=268800.0,to=269500.0,lane="D",limit=30.0,work="track renewal"}]
static var _curves := {}

## Curve zones along the route: [{from, to, limit (km/h)}], computed once.
func curve_zones() -> Array:
	var north: bool = distance[0] < 0.0
	var key := ("lines" if line_start>0 else "coast") + ("+north" if north else "")
	if _curves.has(key):return _curves[key]
	var runs := []
	var extents := [[0.0, distance[line_start-1] if line_start>0 else distance[-1]]]
	if line_start>0:extents.append([LINE_BASE, distance[-1]])
	# The continuation north of Ernakulam: coast chainage below zero. Scanned
	# on its own so the original coast's restrictions stay exactly as they were.
	if north:extents.push_front([distance[0], 0.0])
	for extent in extents:
		var run := {}
		var s: float = extent[0] + CURVE_CHORD
		while s < extent[1] - CURVE_CHORD:
			var p0: Array = point(s - CURVE_CHORD); var p1: Array = point(s); var p2: Array = point(s + CURVE_CHORD)
			var a := Vector2(p0[0], p0[2]); var b := Vector2(p1[0], p1[2]); var c := Vector2(p2[0], p2[2])
			var area := absf((b - a).cross(c - a)) * .5
			var radius := INF if area < 1e-6 else a.distance_to(b) * b.distance_to(c) * c.distance_to(a) / (4.0 * area)
			var limit := maxf(30.0, floorf(CANT_SPEED * sqrt(radius) / 5.0) * 5.0)
			if limit < DOUBLE_LINE_SPEED:
				if run.is_empty():run = {from=s, to=s, limit=limit}
				run.to = s; run.limit = minf(run.limit, limit)
			elif not run.is_empty():
				runs.append(run); run = {}
			s += CURVE_STEP
		if not run.is_empty() and extent[0] > 0:runs.append(run)
	# Extend each over its transitions and merge curves in quick succession.
	var merged := []
	for r in runs:
		var z := {from=r.from - 40.0, to=r.to + 40.0, limit=r.limit}
		if not merged.is_empty() and z.from - merged[-1].to < 200.0:
			merged[-1].to = z.to; merged[-1].limit = minf(merged[-1].limit, z.limit)
		else:merged.append(z)
	_curves[key] = merged
	return merged

## Lowest restriction over chainage sa..sb on a lane (curves only if asked).
func _zone_limit(sa: float, sb: float, lane: String, curves_only: bool = false) -> float:
	var limit := INF
	var lo := minf(sa, sb); var hi := maxf(sa, sb)
	for z in curve_zones():
		if z.from < hi and z.to > lo:limit = minf(limit, z.limit)
	if not curves_only:
		for z in WORKS:
			if z.lane == lane and z.from < hi and z.to > lo:limit = minf(limit, z.limit)
	return limit

## Plain-line block from node `from` to node `to`, split into pieces where a
## curve or work site needs a lower limit. The piece carrying the block signal
## (exit end in `direction`; both ends for the single line) keeps the block id.
## Returns the piece ids in chainage order.
func _plain(w: RailWorld, base: String, from: String, to: String, line: float, direction: int, lane: String) -> Array:
	var sa: float = w.graph.nodes[from].chainage; var sb: float = w.graph.nodes[to].chainage
	var parent := [sa, sb, w.graph.nodes[from].lateral, w.graph.nodes[to].lateral]
	var cuts := [sa, sb]
	var zones: Array = curve_zones() + WORKS.filter(func(z):return z.lane == lane)
	for z in zones:
		for x in [z.from, z.to]:
			if x > sa + 1.0 and x < sb - 1.0:cuts.append(x)
	cuts.sort()
	var pieces := []
	for k in cuts.size() - 1:
		if cuts[k + 1] - cuts[k] < .5:continue
		pieces.append([cuts[k], cuts[k + 1], minf(line, _zone_limit(cuts[k], cuts[k + 1], lane))])
	# Join equal neighbours, then fold short pieces into a neighbour (keeping
	# the lower limit), so a block has few pieces and none under 120 m.
	var k := 0
	while k < pieces.size() - 1:
		if pieces[k][2] == pieces[k + 1][2]:
			pieces[k][1] = pieces[k + 1][1]; pieces.remove_at(k + 1)
		else:k += 1
	var changed := true
	while changed and pieces.size() > 1:
		changed = false
		for i in pieces.size():
			if pieces[i][1] - pieces[i][0] >= 120.0:continue
			var j := i - 1 if i == pieces.size() - 1 or (i > 0 and pieces[i - 1][2] <= pieces[i + 1][2]) else i + 1
			var lo := mini(i, j)
			pieces[lo] = [pieces[lo][0], pieces[lo + 1][1], minf(pieces[lo][2], pieces[lo + 1][2])]
			pieces.remove_at(lo + 1)
			changed = true
			break
	var ids := []
	var previous := from
	for i in pieces.size():
		var last := i == pieces.size() - 1
		var node: String = to if last else "%s_N%d" % [base, i]
		if not last:_node(w, node, pieces[i][1], lerpf(parent[2], parent[3], smoothstep(sa, sb, pieces[i][1])))
		var keeps: bool = (i == 0) if direction == -1 else last
		var id: String = base if keeps else "%s_C%d" % [base, i]
		_edge(w, id, previous, node, pieces[i][2], direction, INF, parent)
		var works := ""
		for z in WORKS:
			if z.lane == lane and z.from < pieces[i][1] and z.to > pieces[i][0] and is_equal_approx(z.limit, pieces[i][2]):works = z.work
		w.graph.edges[id].restriction = ("works:" + works) if not works.is_empty() else ("curve" if pieces[i][2] < line else "")
		ids.append(id)
		previous = node
	return ids

func _edge_between(w: RailWorld, id: String, a: String, b: String, speed: float) -> void:
	if w.graph.nodes[a].chainage<=w.graph.nodes[b].chainage:_edge(w,id,a,b,speed)
	else:_edge(w,id,b,a,speed)

func _section(w: RailWorld, section: Dictionary, _index: int) -> void:
	var a: Dictionary = by_code[section.a]
	var b: Dictionary = by_code[section.b]
	var lined: bool = section.has("line")
	if section.tracks==1:
		var start: String=a.code+"_RM"
		var end: String=b.code+"_LM"
		if a.get("line_depot","")=="R":start=_line_depot(w,a,start)
		start=_depot_exit(w,a,start,1,"M",SINGLE_LINE_SPEED)
		end=_depot_exit(w,b,end,-1,"M",SINGLE_LINE_SPEED)
		var sa: float=w.graph.nodes[start].chainage
		var sb: float=w.graph.nodes[end].chainage
		var blocks:=maxi(1,ceili((sb-sa)/1000))
		var previous:=start
		for block in blocks:
			var node: String=end if block==blocks-1 else "%s_%s_M%d" % [a.code,b.code,block]
			if node!=end:_node(w,node,lerpf(sa,sb,(block+1)/float(blocks)),0)
			var id: String="%s_%s_M%d" % [a.code,b.code,block]
			var pieces:=_plain(w,id,previous,node,SINGLE_LINE_SPEED,0,"M")
			for direction in [1,-1]:
				var destination: Dictionary=b if direction==1 else a
				var automatic: bool=(block<blocks-1 if direction==1 else block>0) or destination.through_halt
				var sid:=id+("-S" if direction==1 else "-N")+("A" if automatic else "H")
				w.add_signal(sid,pieces[-1] if direction==1 else pieces[0],direction,60)
				if automatic:w.automatic_signals.append(sid)
			previous=node
		return
	for lane in ["D","U"]:
		var start: String = _outer(a,"R",lane)
		var end: String = _outer(b,"L",lane)
		# Where the northern continuation meets Ernakulam its two tracks run
		# straight into the throat. The junction's own lane names are mirrored
		# there (its Down stem is the west track), so each lane takes the stem
		# in front of it: no track crosses another.
		var joins: bool=section.get("north",false) and not b.get("north",false)
		var stem: String=("U" if lane=="D" else "D") if joins else lane
		if joins:end=_outer(b,"L",stem)
		if lined:
			# The second line runs between junction points, not station throats.
			if not a.has("line"):start=a.code+"_K"+lane
			if not b.has("line"):end=b.code+"_K"+lane
		else:
			var lane_offset: float=section.get("down_offset",0) if lane=="D" else section.get("up_offset",section.parallel_offset)
			start=_depot_exit(w,a,start,1,lane,DOUBLE_LINE_SPEED,lane_offset)
			# The join keeps the throat exactly as it stood behind the old portal.
			end=_depot_exit(w,b,end,-1,stem,80.0 if joins else DOUBLE_LINE_SPEED,INF if joins else lane_offset)
		var sa: float = w.graph.nodes[start].chainage
		var sb: float = w.graph.nodes[end].chainage
		var blocks := maxi(1,ceili((sb-sa)/1000))
		var previous := start
		for block in blocks:
			var node := end if block==blocks-1 else "%s_%s_%d_%s" % [a.code,b.code,block,lane]
			if node!=end: _node(w,node,lerpf(sa,sb,(block+1)/float(blocks)),section.get("down_offset",0) if lane=="D" else section.get("up_offset",section.parallel_offset))
			var id := "%s_%s_%s%d" % [a.code,b.code,lane,block]
			var direction := 1 if lane=="D" else -1
			_plain(w,id,previous,node,DOUBLE_LINE_SPEED,direction,lane)
			# Final block has its exit at the next station starter; all other
			# blocks get an automatic signal, with no fictitious signal at halts.
			var destination: Dictionary=b if direction==1 else a
			if (direction==1 and block<blocks-1) or (direction==-1 and block>0) or destination.through_halt:
				w.add_signal(id+"-A",id,direction,60)
				w.automatic_signals.append(id+"-A")
			else:
				# The last plain-line block ends at a controlled station home.
				# Its onward route can select a platform through entry points;
				# the preceding automatic signal never operates those points.
				w.add_signal(id+"-H",id,direction,60)
			previous = node

func _single_line_groups(w: RailWorld) -> void:
	var group:=""
	for i in data.sections.size():
		if data.sections[i].tracks!=1:
			group=""
			continue
		var st: Dictionary=by_code[data.sections[i].a]
		var following: Dictionary=by_code[data.sections[i].b]
		if group.is_empty() or not st.through_halt:group=st.code+"_single"
		var prefix: String=st.code+"_"+following.code+"_M"
		for eid in w.graph.edges:
			if eid.begins_with(prefix):w.single_line_sections[eid]=group
		# A depot access off a single line (TVC RM, the LM accesses) is not part of
		# the single line's group (R89): every through train also runs onto the
		# single line beyond the depot junction, which is in it, while a move into
		# or out of the depot needs only its own route over the access. In the
		# group, each such move locked the whole line its way, and a rake coming
		# out of Thiruvananthapuram Central's south depot waited up to 30 minutes
		# for traffic to Nemom (combined candidate, 1 Dec 2026).
		if st.through_halt:w.single_line_sections[st.platform_tracks[0]]=group

func _depot_exit(w: RailWorld, st: Dictionary, start: String, dir: int, lane: String, through_speed: float, lane_offset: float=INF) -> String:
	if st.code not in DEPOT_STATIONS:return start
	# The second line leaves through this side of the throat, or this side has
	# a line depot clear of the single line instead.
	if ("R" if dir==1 else "L")+lane in st.get("no_depot",[]):return start
	# Explicitly reconstructed depot approaches, separate from CSV passenger
	# roads. Each reception has four finite, full-rake stabling roads.
	var key: String=st.code+"_DEPOT_"+("R" if dir==1 else "L")+lane
	var s: float=w.graph.nodes[start].chainage
	var offset: float=w.graph.nodes[start].lateral
	var side:=1.0
	if lane in ["D","U"]:
		var other: float=st.operating_roads[1 if lane=="D" else 0].offset
		side=signf(offset-other)
	var junction: String=key+"_J"
	var back: float=float(st.get("depot_setback",{}).get(("R" if dir==1 else "L")+lane,220.0))
	# A set-back junction sits out on the plain line, at that line's own
	# lateral position: the access then eases in to the station's, clear of
	# the other running line all the way.
	var beside: float=lane_offset if back>220.0 and is_finite(lane_offset) else offset
	_node(w,junction,s+dir*back,beside)
	# This is the shared RUNNING line. Only the diverging lead/yard is slow.
	# Speed look-ahead follows the selected points, so it anticipates 25 km/h
	# only when taking the depot branch; the full rake clears it on return.
	_depot_edge(w,key+"_ACCESS",start,junction,dir,through_speed)
	_depot_fan(w,st,key,junction,s+dir*(back-220.0),beside,side,dir,lane)
	return junction

## Four stabling roads fanning from a depot junction 220 m beyond chainage s.
func _depot_fan(w: RailWorld, st: Dictionary, key: String, junction: String, s: float, offset: float, side: float, dir: int, lane: String) -> void:
	var gate: String=key+"_G0"
	_node(w,gate,s+dir*600,offset+side*80)
	_depot_edge(w,key+"_LEAD",junction,gate,dir,25)
	for road in range(1,5):
		var end: String=key+"_B"+str(road)
		var lateral: float=offset+side*(80+(5-road)*9)
		_node(w,end,s+dir*(1800+road*30),lateral)
		var id: String=key+"_ROAD"+str(road)
		_depot_edge(w,id,gate,end,dir,15,lateral)
		w.depots[id]={name=st.name+" depot · "+("south" if dir==1 else "north")+" "+lane+str(road),direction=dir,station=st.code,reconstructed=true}
		w.graph.edges[id].depot=true
		if road>=3:continue
		var next: String=key+"_G"+str(road)
		_node(w,next,s+dir*(600+road*30),offset+side*80)
		_depot_edge(w,key+"_FAN"+str(road),gate,next,dir,15)
		gate=next

## Stabling for trains of the second line that terminate here. They arrive
## facing the coast single line; the ordinary depot on that side hangs off the
## single line itself, so every empty-stock move would lock it against arriving
## coast trains (the 30 Nov 2026 delayed-day gridlock). This fan leaves from a
## short stem in the station throat instead, on the other side of the line,
## and replaces the single-line depot.
func _line_depot(w: RailWorld, st: Dictionary, anchor: String) -> String:
	var key: String=st.code+"_DEPOT_RK"
	var junction: String=key+"_J"
	var s: float=w.graph.nodes[anchor].chainage
	var offset: float=w.graph.nodes[anchor].lateral
	_node(w,junction,s+60,offset)
	_edge(w,st.code+"_RSTEM",anchor,junction,SINGLE_LINE_SPEED)
	_depot_fan(w,st,key,junction,s+60-220,offset,-1.0,1,"K")
	return junction

func _depot_edge(w: RailWorld, id: String, a: String, b: String, dir: int, speed: float, offset: float=INF) -> void:
	_edge(w,id,a if dir==1 else b,b if dir==1 else a,speed,0,offset)

static func build_traffic(busy: bool = false) -> RailWorld:
	var w := build()
	var calls: Array=w.stations.filter(func(s):return s.passenger_open and coastal(s)).map(func(s):return s.code)
	var definitions := [
		["K1","Coastal Stopping Passenger · Ernakulam to Nagercoil","icf",1,calls,1,1],
		["K2","Northbound Morning LHB","lhb",-1,["TUVR","ERS"],3,4],
		["K3","Coastal Vande Bharat · 8 cars","vb8",1,["KUMM","TUVR","ALLP","KYJ","QLN","TVC","NCJ"],3,5],
		["K4","Northbound Backwater ICF","icf",-1,["AMPA","ALLP","MAKM","SRTL","TUVR","KUMM","ERS"],2,5],
		["K5","Cape Vande Bharat · 16 cars","vb16",1,["SRTL","ALLP","KYJ","QLN","TVC","NCJ"],3,4],
		["K6","Priority Kollam LHB Express","lhb",1,["KYJ","KPY","QLN"],4,5],
		["K7","Northbound Cape LHB","lhb",-1,["ERL","KZT","PASA","NYY","TVC"],2,4]]
	var stations := {}
	for station in w.stations: stations[station.code] = station
	var departures:={"K1":"08:00","K2":"08:00","K3":"08:18","K4":"08:45","K5":"09:08","K6":"10:58","K7":"13:30"}
	var priorities:={"K1":20,"K2":70,"K3":95,"K4":40,"K5":100,"K6":80,"K7":65}
	var profiles := {}
	# Fictional regional workings spread encounters across the full stopping run.
	# Unique origin and terminating loop roads keep through mains available.
	var regional: Array=JSON.parse_string(FileAccess.get_file_as_string("res://sim/timetables/kerala_regional.json"))
	for row in regional:
		definitions.append(row.slice(0,7))
		departures[row[0]]=row[7]
		priorities[row[0]]=int(row[8])
	if busy:
		definitions.clear()
		for row in Busy.definitions(w):
			definitions.append(row.slice(0,7));departures[row[0]]=row[7];priorities[row[0]]=int(row[8])
			profiles[row[0]]=row[9]
	for d in definitions:
		var t := Train.new(d[0],1)
		var profile: String=profiles.get(d[0],"")
		Stock.configure(t,d[2],Busy.PROFILES[profile].formation if busy else ("passenger" if d[0]=="K1" else ""))
		t.service_name=d[1]
		t.dispatch_priority=priorities[t.id]
		var stops := []
		var minutes := 0.0
		for i in d[4].size():
			var station: Dictionary = stations[d[4][i]]
			var road: int = d[5] if i==0 else (d[6] if i==d[4].size()-1 else (1 if d[3]==1 else 2))
			if t.id=="K1":road=1
			if not busy and t.id=="K2" and station.code=="KUMM":road=1
			if not busy and t.id=="K4" and station.code=="MAKM":road=1
			if not busy and t.id=="K7" and station.code=="NYY":road=1
			if i>0 and i<d[4].size()-1 and not w.graph.edges.has("%s_P%d" % [station.code,road]):road=1
			var block := "%s_P%d" % [station.code,road]
			var candidates: Array=station.platform_tracks.filter(func(r):return station.platform_details[r].platform_width>0 and not station.platform_details[r].get("storage",false))
			var lane: String="D" if d[3]>0 else "U"
			candidates.sort_custom(func(a,b):
				var aa: Dictionary=station.platform_details[a];var bb: Dictionary=station.platform_details[b]
				var ac: int=(1000 if not busy and i==0 and w.trains.values().any(func(existing):return existing.timetable.stops[0].block==a) else 0)+(0 if aa.lane==lane else 100)+(0 if not busy and a==block else 20)+(0 if aa.road>2 and t.id!="K1" and (i==0 or i==d[4].size()-1) else 10)+int(aa.road)
				var bc: int=(1000 if not busy and i==0 and w.trains.values().any(func(existing):return existing.timetable.stops[0].block==b) else 0)+(0 if bb.lane==lane else 100)+(0 if not busy and b==block else 20)+(0 if bb.road>2 and t.id!="K1" and (i==0 or i==d[4].size()-1) else 10)+int(bb.road)
				return ac<bc)
			for candidate in candidates:
				if not w.graph.allows(candidate,d[3]):continue
				if i==0 and not preload("res://sim/depot_workings.gd").terminal_road_compatible(w,station,candidate,d[3]):continue
				var goal:={block=candidate,direction=d[3],s=preload("res://sim/berth_clearance.gd").marker(w,t,candidate,d[3])}
				if not stops.is_empty() and is_inf(w._stop_distance(stops[-1].block,d[3],stops[-1].position_m,goal,[])):continue
				block=candidate;break
			# Book an actual passenger face, rather than relying on the dispatcher
			# to repair a placeholder through-road stop after the service starts.
			if station.platform_details[block].platform_width<=0:
				for candidate in station.platform_tracks:
					if station.platform_details[candidate].platform_width<=0:continue
					var goal:={block=candidate,direction=d[3],s=preload("res://sim/berth_clearance.gd").marker(w,t,candidate,d[3])}
					if not stops.is_empty() and is_inf(w._stop_distance(stops[-1].block,d[3],stops[-1].position_m,goal,[])):continue
					block=candidate;break
				assert(station.platform_details[block].platform_width>0,"No reachable passenger face at "+station.code+" for "+t.id+" after "+str(stops))
			if i>0:
				if busy:minutes+=stops[-1].dwell_minutes+Busy.running_minutes(w,profile,stations[d[4][i-1]],station)
				else:minutes+=absf(station.s-stations[d[4][i-1]].s)/1000.0/(45.0 if t.id=="K1" else 75.0)*60.0+1.8
			stops.append({name=station.name,block=block,direction=d[3],minutes_from_origin=snappedf(minutes,.1),
				dwell_minutes=(0.0 if i==0 else Busy.dwell(profile,station.code)) if busy else (1.0 if t.id=="K1" else .5),position_m=preload("res://sim/berth_clearance.gd").marker(w,t,block,d[3])})
		t.path = [{edge=stops[0].block,dir=d[3]}]
		w.trains[t.id] = t
		var result := w.set_timetable(t.id,{name=d[1],departure=departures[t.id],day=1,stops=stops})
		assert(result.ok,str(result))
		w.place_train(t,stops[0].block,stops[0].position_m,d[3])
		t.automatic = true
		t.controller = -1.0
		if t.id!="K1" and (busy or w.trains.values().any(func(existing):return existing.id!=t.id and existing.timetable.stops[0].block==stops[0].block)):
			t.lifecycle = "scheduled"
			t.status = "Scheduled · prepares two minutes before departure"
	if busy: preload("res://sim/service_lifecycle.gd").update(w)
	return w
