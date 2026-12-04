extends RefCounted
## Boundaries on outer platforms only; islands and entrances stay unobstructed.
static func outer_face(station: Dictionary,face: Dictionary) -> bool:
	var position: float=face.get("offset",0)+face.platform_side*(2.02+face.platform_width)
	for road in station.operating_roads:
		if (road.offset-position)*face.platform_side>0:return false
	return true

## Drawn faces (station_platform_bands) take the fence when they are outer, or
## when open ground at least 2 x 2.02 m wide lies behind them (Kollam P2 and P4).
## Island halves never do. Where a generic stand-in building (no surveyed
## assembly, so no laid-out entrances) stands behind a fenced face, the fence
## opens on a flight of steps and a paved path to the building's front (Aluva
## and the other northern and Kottayam-line stations).
static func draw(batch,geo,world: RailWorld,station: Dictionary,origin: Vector3) -> void:
	var sites=preload("res://game/coastal_station_sites.gd")
	var Bands:=preload("res://game/station_platform_bands.gd")
	var entrance:=building_entrance(world,station,geo)
	for face in Bands.faces(station):
		if not Bands.fenced(face):continue
		var span:=preload("res://sim/berth_clearance.gd").platform_span(world,face.edge)
		var gate:=INF
		if not entrance.is_empty() and entrance.edge==face.edge and is_equal_approx(float(entrance.side),float(face.platform_side)):
			gate=entrance.s
			_steps(batch,geo,world,face,entrance,origin)
		for s in range(ceili(span.x+4),floori(span.y-4),3):
			if absf(s+1.5-gate)<3.0:continue
			var a:=world.graph.position_relative(face.edge,s,origin)
			var b:=world.graph.position_relative(face.edge,minf(s+3,span.y-4),origin)
			var right:=world.graph.tangent(face.edge,s,1).cross(Vector3.UP)
			var shift: Vector3=right*face.platform_side*(2.02+face.platform_width-.14)
			a+=shift;b+=shift
			var mid: Vector3=(a+b)*.5+origin
			if sites.contains(geo.station_sites,mid.x,mid.z,3):continue
			preload("res://game/station_boundary_mesh.gd").section(batch,a+Vector3.UP*1.26,b+Vector3.UP*1.26)

## The generic station building (geographic_railway_chunk.build_station) and the
## face whose rear looks at it, for stations with no surveyed assembly (whose
## sites carry no entrances). {} for an authored building, or when no fenced
## face lies between the building and the tracks.
## {edge, side, s, front: building front centre (world), building: centre (world)}
static func building_entrance(world: RailWorld,station: Dictionary,geo=null) -> Dictionary:
	if station.get("platform_tracks",[]).is_empty() or preload("res://game/authored_station.gd").available(station.code):return {}
	var graph: TrackGraph=world.graph
	var road: String=station.platform_tracks[0]
	var midpoint: float=graph.edges[road].length*.5
	var f:=graph.tangent(road,midpoint,1)
	var right:=f.cross(Vector3.UP)
	var left_extent:=0.0
	for detail in station.get("operating_roads",[]):left_extent=minf(left_extent,detail.offset)
	var centre: Vector3=graph.position(road,midpoint)+right*(left_extent-26)
	var depth:=17.0 if station.get("major",false) or station.code in ["SRTL","VAK","NYY","KZT","ERL"] else 8.0
	var front: Vector3=centre+right*depth*.5
	var Bands:=preload("res://game/station_platform_bands.gd")
	var best:={}
	for face in Bands.faces(station):
		if not Bands.fenced(face) or not Bands.usable(face):continue
		var s:=Bands.closest_s(graph,face.edge,front)
		var span:=preload("res://sim/berth_clearance.gd").platform_span(world,face.edge)
		if s<span.x+8 or s>span.y-8:continue
		var out:=graph.tangent(face.edge,s,1).cross(Vector3.UP)*float(face.platform_side)
		var back: Vector3=graph.position(face.edge,s)+out*(2.02+face.platform_width)
		# The face's rear must look at the building, and be the nearest such rear.
		var gap: float=(front-back).dot(out)
		if gap<2.0 or gap>60:continue
		if best.is_empty() or gap<best.gap:best={edge=face.edge,side=face.platform_side,s=s,front=front,building=centre,gap=gap}
	return best

## A flight of steps down the rear wall of the face and a paved path to the
## building's front.
static func _steps(batch,geo,world: RailWorld,face: Dictionary,entrance: Dictionary,origin: Vector3) -> void:
	var graph: TrackGraph=world.graph
	var s: float=entrance.s
	var f:=graph.tangent(face.edge,s,1)
	var out:=f.cross(Vector3.UP)*float(face.platform_side)
	var back: Vector3=graph.position_relative(face.edge,s,origin)+out*(2.02+face.platform_width)
	var top: float=back.y+1.26
	var ground:=func(p: Vector3)->float:return geo.ground_at(p.x+origin.x,p.z+origin.z)
	var basis:=Basis(f,Vector3.UP,out)
	var g: float=ground.call(back+out*2.0)
	var count:=clampi(ceili((top-g)/.17),0,12)
	var rise: float=(top-g)/maxi(count,1)
	for i in count:
		var step_top: float=top-(i+1)*rise
		var at: Vector3=back+out*(.15+i*.30)
		var bottom: float=minf(ground.call(at),step_top)-.3
		batch.box("concrete",Vector3(at.x,(step_top+bottom)*.5,at.z),Vector3(3.0,step_top-bottom,.30),Color.WHITE,basis)
	for signum in [-1.0,1.0]:
		# Low cheek walls either side of the flight.
		var a: Vector3=back+f*signum*1.6
		var b: Vector3=back+f*signum*1.6+out*(count*.30)
		batch.quad("concrete",Vector3(a.x,ground.call(a)-.3,a.z),Vector3(b.x,ground.call(b)-.3,b.z),Vector3(b.x,maxf(g,ground.call(b))+.25,b.z),Vector3(a.x,top+.25,a.z),f*signum)
		batch.quad("concrete",Vector3(b.x,ground.call(b)-.3,b.z),Vector3(a.x,ground.call(a)-.3,a.z),Vector3(a.x,top+.25,a.z),Vector3(b.x,maxf(g,ground.call(b))+.25,b.z),-f*signum)
	# Paved path from the foot of the steps to the building's front.
	var foot: Vector3=back+out*(count*.30)
	var front: Vector3=entrance.front-origin
	var length: float=(front-foot).dot(out)
	if length<=.5:return
	var pieces:=maxi(1,ceili(length/1.5))
	for i in pieces:
		var a: Vector3=foot+out*(length*i/pieces)
		var b: Vector3=foot+out*(length*(i+1)/pieces)
		var ya: float=ground.call(a)+.05;var yb: float=ground.call(b)+.05
		batch.quad("platform",Vector3(a.x,ya,a.z)-f*1.5,Vector3(b.x,yb,b.z)-f*1.5,Vector3(b.x,yb,b.z)+f*1.5,Vector3(a.x,ya,a.z)+f*1.5,Vector3.UP)
