extends RefCounted
## Read-only preview on the currently selected route, never authority to proceed.
const Assists := preload("res://game/assists.gd")

## The facts: {grade (‰), next_limit (m/s, or -1), limit_in (m), platform ("left",
## "right", "both" or "")}.
static func parts(world: RailWorld, train: Train) -> Dictionary:
	var out:={grade=0.0,next_limit=-1.0,limit_in=-1.0,platform=""}
	if train.path.is_empty():return out
	var current: Dictionary=train.path[0];var graph:=world.graph
	var tangent:=graph.tangent(current.edge,train.head_s,current.dir)
	out.grade=tangent.y/maxf(.001,Vector2(tangent.x,tangent.z).length())*1000
	var distance:=absf(graph.exit_s(current.edge,current.dir)-train.head_s)
	var limit: float=graph.edges[current.edge].speed_limit
	var visited:={}
	for i in 32:
		if distance>5000:break
		var next: Dictionary=graph.next(current.edge,current.dir)
		if next.is_empty() or visited.has(next.edge):break
		visited[next.edge]=true
		var next_limit: float=graph.edges[next.edge].speed_limit
		if absf(next_limit-limit)>.1:
			out.next_limit=next_limit;out.limit_in=distance;break
		current=next;distance+=graph.edges[current.edge].length
	var tt=train.timetable
	if tt!=null and not tt.complete():
		var index: int=mini(tt.index+1,tt.stops.size()-1) if tt.at_stop else tt.index
		var road: String=tt.stops[index].block
		var station:=preload("res://sim/priority_dispatch.gd").station(world,road)
		var detail: Dictionary=station.get("platform_details",{}).get(road,{})
		if not detail.is_empty():
			var side: float=detail.get("platform_side",0)*int(tt.stops[index].direction)
			out.platform="both" if detail.get("platform_sides",[]).size()>1 else ("right" if side>0 else "left")
	return out

## The line under the driver's strip, with only the parts the player's assists allow.
static func text_for(facts: Dictionary, show: Callable=Callable()) -> String:
	if not show.is_valid():show=Assists.on
	var pieces:=[]
	if show.call("gradient"):pieces.append("Grade %+.1f‰" % float(facts.grade))
	if float(facts.limit_in)>=0.0:
		var value: bool=show.call("limit_next_value");var far: bool=show.call("limit_next_distance")
		if value and far:pieces.append("%d km/h in %d m" % [roundi(float(facts.next_limit)*3.6),roundi(float(facts.limit_in))])
		elif far:pieces.append("Limit change in %d m" % roundi(float(facts.limit_in)))
		elif value:pieces.append("Next limit %d km/h" % roundi(float(facts.next_limit)*3.6))
	if show.call("platform_side") and not str(facts.platform).is_empty():
		pieces.append("Booked platform "+("both sides" if facts.platform=="both" else str(facts.platform)))
	return " · ".join(pieces)

## Everything, as the line always read before assists (kept for tools and tests).
static func describe(world: RailWorld, train: Train) -> String:
	if train.path.is_empty():return ""
	return text_for(parts(world,train),func(_id):return true)
