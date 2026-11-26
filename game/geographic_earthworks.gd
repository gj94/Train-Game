extends RefCounted
## Render-only formation grading. Absolute chainage keeps tile borders identical;
## smooth station transitions avoid the old 500 m width steps. No track is moved.
const RUNNING_HALF_WIDTH := 14.0
const STATION_TAPER := 280.0
const CELL := 500.0

static func regions(route: Dictionary,operations: Dictionary) -> Array:
	var result:=[]
	for i in operations.stations.size():
		var width:=32.0
		for road in operations.stations[i].roads:width=maxf(width,absf(road.offset)+28)
		var s: float=route.stations[i].s
		# Retain the complete previously protected station/ladder envelope. Only
		# the outside transition changes; detailed precinct grading applies last.
		result.append({start=floorf((s-850)/CELL)*CELL,end=(ceili((s+850)/CELL)+1)*CELL,width=width})
	return result

static func index(regions: Array) -> Dictionary:
	var bins:={}
	for region in regions:
		for key in range(floori((region.start-STATION_TAPER)/CELL),floori((region.end+STATION_TAPER)/CELL)+1):
			if not bins.has(key):bins[key]=[]
			bins[key].append(region)
	return bins

static func include_running_roads(regions: Array,edges: Dictionary,nodes: Dictionary) -> void:
	# Some mapped parallel lines are 16 m from the route reference. Retain the
	# terrain grid around their real position without broadening every rural bank.
	for id: String in edges:
		if "_DEPOT_" in id:continue
		var edge: Dictionary=edges[id]
		var lateral: float=maxf(absf(edge.lateral),maxf(absf(nodes[edge.a].lateral),absf(nodes[edge.b].lateral)))
		if lateral<=6:continue
		var start: float=minf(edge.chainage_start,edge.chainage_end)
		var end: float=maxf(edge.chainage_start,edge.chainage_end)
		var width:=lateral+12.0
		if regions.any(func(region):return region.start<=start and region.end>=end and region.width>=width):continue
		regions.append({start=start,end=end,width=width})

static func half_width(bins: Dictionary,s: float) -> float:
	var width:=RUNNING_HALF_WIDTH
	for region in bins.get(floori(s/CELL),[]):
		var outside:=maxf(region.start-s,s-region.end)
		var weight:=1.0-smoothstep(0,STATION_TAPER,outside)
		width=maxf(width,lerpf(RUNNING_HALF_WIDTH,region.width,weight))
	return width

const Tunnels := preload("res://game/geographic_tunnels.gd")

static func grade(natural: float,rail: Dictionary,width: float) -> float:
	var shaped_ground:=_grade(natural,rail,width)
	if rail.has("s") and not rail.get("bridge",false):
		return Tunnels.cover(shaped_ground,natural,rail.height-.15,rail.s,rail.distance)
	return shaped_ground

static func _grade(natural: float,rail: Dictionary,width: float) -> float:
	if rail.get("bridge",false):
		# Preserve open space beneath bridge decks, including noisy radar returns.
		return minf(natural,lerpf(rail.height-.8,natural,smoothstep(width,width+58,rail.distance)))
	var formation: float=rail.height-.15
	var d: float=rail.distance
	if d<=width:return formation
	# Gentle blend for low ground differences, depots and yards (pre-26 Nov 2026).
	var run:=clampf(12.0+absf(natural-formation)*2.5,18.0,90.0)
	if rail.get("depot",false) or rail.get("yard",false):run=58.0
	var gentle:=lerpf(formation,natural,smoothstep(width,width+run,d))
	if rail.get("depot",false) or rail.get("yard",false):return gentle
	var depth:=natural-formation
	if depth>0:
		# Cutting: a lined side drain, then a cut face. Shallow cuts are 1:1.5
		# earth slopes; deeper ones stand nearly vertical in laterite (2:1).
		var shaped:=cutting(formation,natural,d-width)
		return lerpf(gentle,shaped,smoothstep(1.0,2.5,depth))
	# Embankment: 1:2 side slopes with a lightly rounded top and toe.
	var t:=clampf((d-width)/(-depth*2.0),0.0,1.0)
	var bank:=lerpf(formation,natural,lerpf(t,smoothstep(0.0,1.0,t),.4))
	return lerpf(gentle,bank,smoothstep(.8,2.0,-depth))

const DRAIN_WIDTH := 1.6
const DRAIN_DEPTH := .55

## Lateral offset beyond the formation edge -> ground height in a cutting.
static func cutting(formation: float,natural: float,offset: float) -> float:
	var depth:=natural-formation
	if offset<DRAIN_WIDTH:return formation-DRAIN_DEPTH*sin(PI*offset/DRAIN_WIDTH)
	var slope:=lerpf(1.5,.5,smoothstep(3.0,8.0,depth)) # horizontal per vertical
	var t:=clampf((offset-DRAIN_WIDTH)/maxf(.01,depth*slope),0.0,1.0)
	# Slightly convex crest where the weathered top meets the land.
	return lerpf(formation,natural,lerpf(t,1.0-(1.0-t)*(1.0-t),.25))

## Ground-height difference worth refining to 2 m. Shallower cuts and banks
## read well enough on the 8 m terrain grid and are not worth the triangles.
static func shaped(natural: float,formation: float) -> bool:
	return natural-formation>3.0 or formation-natural>2.5

## Lateral reach of the shaped earthwork beyond the formation edge.
static func reach(natural: float,formation: float) -> float:
	var depth:=natural-formation
	if depth>0:return DRAIN_WIDTH+depth*lerpf(1.5,.5,smoothstep(3.0,8.0,depth))
	return -depth*2.0
