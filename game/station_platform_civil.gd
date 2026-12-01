extends RefCounted
## Closed platform retaining faces and correctly connected footbridge stairways.
const RAMP_LENGTH:=10.0   # platform-end ramp, about 1:8 like Indian Railways ramps

static func edge(batch,geo,a: Vector3,b: Vector3,right: Vector3,side: float,width: float,origin: Vector3,cap_start: bool,cap_end: bool,right_b=null) -> void:
	var near: Vector3=right*side*2.02
	var far_edge: Vector3=right*side*(2.02+width)
	var far_end: Vector3=far_edge if right_b==null else (right_b as Vector3)*side*(2.02+width)
	var near_end: Vector3=near if right_b==null else (right_b as Vector3)*side*2.02
	var far_a:=a+far_edge;var far_b:=b+far_end
	var ground_a: float=minf(a.y-.18,geo.ground_at(far_a.x+origin.x,far_a.z+origin.z)-.2)
	var ground_b: float=minf(b.y-.18,geo.ground_at(far_b.x+origin.x,far_b.z+origin.z)-.2)
	batch.quad("concrete",Vector3(far_a.x,ground_a,far_a.z),Vector3(far_b.x,ground_b,far_b.z),far_b+Vector3.UP*1.26,far_a+Vector3.UP*1.26,right*side)
	# Close the formerly open strip below the track-facing coping as well.
	batch.quad("concrete",a+near-Vector3.UP*.18,b+near_end-Vector3.UP*.18,b+near_end+Vector3.UP*.21,a+near+Vector3.UP*.21,-right*side)
	for end in [0,1]:
		if (end==0 and not cap_start) or (end==1 and not cap_end):continue
		var p: Vector3=a if end==0 else b
		var low: float=ground_a if end==0 else ground_b
		batch.quad("concrete",Vector3(p.x+near.x,low,p.z+near.z),Vector3(p.x+far_edge.x,low,p.z+far_edge.z),p+far_edge+Vector3.UP*1.26,p+near+Vector3.UP*1.26,(a-b).normalized()*(1 if end==0 else -1))

## Sloping ramp from the platform deck down to the ground beyond one end
## (direction -1 = before the start, +1 = after the end), replacing the old
## sheer concrete end wall. The track-facing side keeps its coping line.
static func ramp(batch,geo,graph: TrackGraph,road: String,s: float,direction: float,side: float,width: float,origin: Vector3) -> void:
	var length: float=graph.edges[road].length
	var s_low:=clampf(s+direction*RAMP_LENGTH,0,length)
	if absf(s_low-s)<1:return
	var steps:=4
	var top:=[];var near:=[];var far:=[];var ground:=[]
	for i in steps+1:
		var t:=float(i)/steps
		var at:=lerpf(s,s_low,t)
		var p:=graph.position_relative(road,at,origin)
		var r:=graph.tangent(road,at,1).cross(Vector3.UP)*side
		var n:=p+r*2.02;var f:=p+r*(2.02+width)
		var g:=minf(geo.ground_at(f.x+origin.x,f.z+origin.z),geo.ground_at(n.x+origin.x,n.z+origin.z))
		g=minf(g,p.y+.1)
		var h:=lerpf(p.y+1.26,g+.04,t)
		near.append(Vector3(n.x,h,n.z));far.append(Vector3(f.x,h,f.z));ground.append(minf(g-.2,p.y-.18));top.append(t)
	for i in steps:
		var face_up:=Vector3.UP
		if direction<0:
			batch.quad("platform",near[i+1],near[i],far[i],far[i+1],face_up)
		else:
			batch.quad("platform",near[i],near[i+1],far[i+1],far[i],face_up)
		for pair in [[near,-1.0],[far,1.0]]:
			var line: Array=pair[0]
			var a: Vector3=line[i];var b: Vector3=line[i+1]
			batch.quad("concrete",Vector3(a.x,ground[i],a.z),Vector3(b.x,ground[i+1],b.z),b,a,(b-a).cross(Vector3.UP).normalized()*pair[1]*direction*side)
	# Low toe where the ramp meets the ground.
	var last: int=steps
	batch.quad("concrete",Vector3(near[last].x,ground[last],near[last].z),Vector3(far[last].x,ground[last],far[last].z),far[last],near[last],graph.tangent(road,s_low,1)*direction)

## Platform shelters of one drawn face (station_platform_bands.faces): a row of
## columns every 12 m down the face's middle. An island gets ONE wider canopy on
## its midline, drawn by its primary face; strips too narrow to use get none.
static func shelters(batch,graph: TrackGraph,station: Dictionary,face: Dictionary,origin: Vector3) -> void:
	var Bands:=preload("res://game/station_platform_bands.gd")
	if not Bands.usable(face) or (face.island and not face.primary):return
	var road: String=face.edge
	var side: float=face.platform_side
	var width: float=face.platform_width
	var length: float=graph.edges[road].length
	var shelter_half:=48.0 if station.get("through_halt",false) else 180.0
	if station.code=="VRLR":shelter_half=0.0 # Exact authored open shelters.
	var lateral:=2.02+(width if face.island else width*.5)
	var roof:=width*2.0+1.0 if face.island else minf(4.8,width+1.0)
	var reach:=roof*.5-.3 if face.island else 2.1
	for s in range(ceili(length*.5-shelter_half),floori(length*.5+shelter_half),12):
		if near_bridge(graph,station,road,s,-10,22):continue
		var p:=graph.position_relative(road,s,origin)
		var f:=graph.tangent(road,s,1)
		var right:=f.cross(Vector3.UP)
		var centre: Vector3=p+right*side*lateral
		var basis:=Basis.looking_at(f)
		batch.box("metal",centre+Vector3.UP*3.8,Vector3(.16,5.15,.16),Color.WHITE,basis)
		batch.box("roof",centre+Vector3.UP*6.35,Vector3(roof,.10,12.25),Color.WHITE,basis)
		batch.beam("metal",centre+Vector3.UP*5.1,centre+right*reach+Vector3.UP*6.27,.07)
		batch.beam("metal",centre+Vector3.UP*5.1,centre-right*reach+Vector3.UP*6.27,.07)
		var purlins:=maxi(2,roundi(roof/1.2))
		for i in purlins:
			var off:=lerpf(-roof*.5+.4,roof*.5-.4,float(i)/(purlins-1))
			batch.beam("metal",centre+right*off-f*6+Vector3.UP*6.24,centre+right*off+f*6+Vector3.UP*6.24,.045)
		if posmod(s,36)<12:
			batch.box("metal",centre+Vector3.UP*1.85,Vector3(2.1,.09,.48),Color.WHITE,basis)
			for x in [-.8,.8]: batch.box("metal",centre+right*x+Vector3.UP*1.54,Vector3(.07,.50,.38),Color.WHITE,basis)

static func perimeter(batch,geo,world: RailWorld,station: Dictionary,origin: Vector3) -> void:
	preload("res://game/station_platform_boundary.gd").draw(batch,geo,world,station,origin)

static func has_bridge(station: Dictionary) -> bool:
	var offsets: Array[float]=[]
	for face in preload("res://sim/platform_faces.gd").entries(station):
		if face.platform_width<2.6:continue
		var offset: float=face.get("offset",0)+face.platform_side*(2.02+face.platform_width*.5)
		var duplicate:=false
		for old: float in offsets:
			if absf(offset-old)<2:duplicate=true
		if not duplicate:offsets.append(offset)
	return offsets.size()>1

static var _bridge_plans:={}
## The station footbridge crosses square to the first platform road on ONE line,
## and every stairway lands where that line meets its own platform (on a curve
## the roads' own "middle + 60 m" points lie up to 108 m apart along the track).
## The line is moved, from that road's middle + 60 m, to the nearest place where
## every stair still lands on its platform. Islands get one stair, on the
## midline. Shared with everything that keeps clear of the stairs.
## {p, f, r: on the line (world coordinates); landings: {edge: {s, dir, lateral}}}
static func bridge_plan(graph,station: Dictionary) -> Dictionary:
	var key:=str(graph.get_instance_id())+"/"+str(station.get("code",""))
	if _bridge_plans.has(key):return _bridge_plans[key]
	var plan:={}
	if has_bridge(station):plan=_plan_bridge(graph,station)
	_bridge_plans[key]=plan
	return plan

static func _plan_bridge(graph,station: Dictionary) -> Dictionary:
	var Bands:=preload("res://game/station_platform_bands.gd")
	var faces:=Bands.faces(station).filter(func(face):return face.platform_width>=2.6 or (face.island and face.platform_width*2.0>=2.6))
	var road: String=station.platform_tracks[0]
	var length: float=graph.edges[road].length
	var best:={}
	for k in 61:
		# 60, 64, 56, 68, 52 ... metres past the middle: nearest valid first.
		var shift:=60.0+(4.0*ceilf(k*.5))*(1.0 if k%2==1 else -1.0)
		var s_ref:=length*.5+shift
		var p: Vector3=graph.position(road,s_ref)
		var f: Vector3=graph.tangent(road,s_ref,1);f=Vector3(f.x,0,f.z).normalized()
		var landings:={};var valid:=true
		for face: Dictionary in faces:
			if face.island and not face.primary:continue
			var s:=Bands.closest_s(graph,face.edge,p)
			var own: Vector3=graph.tangent(face.edge,s,1)
			var dir:=1.0 if own.dot(f)>=0 else -1.0
			var span:=_span(graph,face.edge)
			# The stair runs 1.6-12.9 m along the track from the landing.
			var lo:=s+dir*-2.0;var hi:=s+dir*14.0
			if minf(lo,hi)<span.x+4 or maxf(lo,hi)>span.y-4:valid=false;break
			var lateral: float=2.02+face.platform_width*(1.0 if face.island else .5)
			landings[face.edge+"/"+str(int(face.platform_side))]={edge=face.edge,s=s,dir=dir,lateral=lateral,side=face.platform_side}
		if valid:
			if landings.size()<2:return {}
			best={p=p,f=f,r=f.cross(Vector3.UP),landings=landings,windows={}}
			break
	return best

static func _span(graph,road: String) -> Vector2:
	var midpoint: float=graph.edges[road].length*.5
	var half:=maxf(0,minf(320,midpoint-200))
	return Vector2(midpoint-half,midpoint+half)

## True when s on `road` lies in the window (from..to metres along the stair's
## run, measured from its landing) that the stairs of the footbridge occupy.
static func near_bridge(graph,station: Dictionary,road: String,s: float,from: float,to: float) -> bool:
	var plan:=bridge_plan(graph,station)
	if plan.is_empty():return false
	if not plan.windows.has(road):
		# Landings on this road, or on its island partner mapped onto it: [s, dir].
		var list:=[]
		for landing in plan.landings.values():
			if landing.edge!=road and not _island_partner_of(station,road,landing.edge):continue
			var s0: float=landing.s
			if landing.edge!=road:s0=preload("res://game/station_platform_bands.gd").closest_s(graph,road,graph.position(landing.edge,landing.s))
			list.append([s0,float(landing.dir)])
		plan.windows[road]=list
	for window: Array in plan.windows[road]:
		var along: float=(s-float(window[0]))*float(window[1])
		if along>from and along<to:return true
	return false

static func _island_partner_of(station: Dictionary,road: String,other: String) -> bool:
	for face in preload("res://game/station_platform_bands.gd").faces(station):
		if face.edge==road and face.island and face.partner==other:return true
	return false

static func bridge(batch,world: RailWorld,station: Dictionary,origin: Vector3) -> void:
	var plan:=bridge_plan(world.graph,station)
	if plan.is_empty():return
	var f: Vector3=plan.f
	var r: Vector3=plan.r
	var line_p: Vector3=plan.p-origin
	var landings: Array[Vector3]=[]
	for landing in plan.landings.values():
		var at:=world.graph.position_relative(landing.edge,landing.s,origin)
		var own:=world.graph.tangent(landing.edge,landing.s,1).cross(Vector3.UP)
		at+=own*float(landing.side)*float(landing.lateral)
		# Onto the crossing line itself, so the deck meets every stair square.
		var across:=(at-line_p).dot(r)
		at=Vector3(line_p.x,at.y,line_p.z)+r*across
		var duplicate:=false
		for previous in landings:
			if absf((at-previous).dot(r))<2.0:duplicate=true
		if not duplicate:landings.append(at)
	if landings.size()<2:return
	landings.sort_custom(func(a,b):return a.dot(r)<b.dot(r))
	var start:=landings[0];var end:=landings[-1]
	var deck:=8.2
	batch.beam("concrete",start+Vector3.UP*(deck-.16),end+Vector3.UP*(deck-.16),3.2,Color.WHITE,.32)
	for signum in [-1,1]:
		batch.beam("station_fence",start+f*signum*1.52+Vector3.UP*(deck+1.05),end+f*signum*1.52+Vector3.UP*(deck+1.05),.055)
		for i in range(ceili(start.distance_to(end)/.32)+1):
			var at: Vector3=start.lerp(end,minf(1,i*.32/maxf(.01,start.distance_to(end))))+f*signum*1.52
			batch.box("station_fence",at+Vector3.UP*(deck+.52),Vector3(.026,1.05,.026))
	for base: Vector3 in landings:
		var basis:=Basis.looking_at(f)
		for signum in [-1,1]:
			var column: Vector3=base+r*signum*.88
			batch.box("metal",column+Vector3.UP*4.55,Vector3(.17,6.6,.17),Color.WHITE,basis)
			batch.box("concrete",column+Vector3.UP*1.38,Vector3(.48,.24,.48),Color.WHITE,basis)
		var steps:=39;var rise: float=(deck-1.26)/steps
		for i in steps:
			var top: float=deck-(i+1)*rise
			var centre: Vector3=base+f*(1.6+(i+.5)*.29)
			batch.box("concrete",centre+Vector3.UP*(top-.065),Vector3(2.12,.13,.30),Color.WHITE,basis)
			batch.box("concrete",centre-f*.14+Vector3.UP*(top+rise*.5),Vector3(2.12,rise,.07),Color.WHITE,basis)
		for signum in [-1,1]:
			var top: Vector3=base+f*1.6+r*signum*1.1+Vector3.UP*(deck+.98)
			var bottom: Vector3=base+f*(1.6+steps*.29)+r*signum*1.1+Vector3.UP*(1.26+.98)
			batch.beam("station_fence",top,bottom,.06)
			batch.beam("metal",top-Vector3.UP*1.2,bottom-Vector3.UP*1.2,.15,Color.WHITE,.24)
			for i in range(0,steps,3):
				var at:=top.lerp(bottom,float(i)/steps)
				batch.box("station_fence",at-Vector3.UP*.48,Vector3(.04,.96,.04))
