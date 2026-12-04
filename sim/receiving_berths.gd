extends RefCounted
const Reversal := preload("res://sim/reversal.gd")
## Shared compatibility rule for admission and crossing/overtake predictions.
## A platform must fit this service and permit its following booked call.
## `arrive`: the direction on the station's roads when it differs from the one
## on `edge` (a line that joins with the sense reversed); 0 for the same.
static func roads(w,t: Train,st: Dictionary,edge: String,direction: int,free: Array,arrive: int=0) -> Array:
	var on_road: int=direction if arrive==0 else arrive
	var call:={}
	var final_call:=false
	var following:={}
	if t.timetable!=null:
		for i in range(t.timetable.index+(1 if t.timetable.at_stop else 0),t.timetable.stops.size()):
			var stop: Dictionary=t.timetable.stops[i]
			if str(stop.block).get_slice("_P",0)==st.code:
				call=stop;final_call=i==t.timetable.stops.size()-1
				if not final_call:following=t.timetable.stops[i+1]
				break
		# Non-stop services still need a way out toward their next booked call.
		# Counting an enterable but wrong-direction road as spare capacity can
		# admit a follower into a single line with no usable receiving berth.
		if call.is_empty():following=t.timetable.stop_ahead()
	var result:=[]
	for road: String in free:
		if not w.graph.allows(road,on_road):continue
		if not call.is_empty() and st.get("platform_details",{}).get(road,{}).get("platform_width",1)<=0:continue
		if final_call and road!=call.block and not (w.scenery.get("geographic",false) and st.get("platform_details",{}).get(call.block,{}).get("platform_width",0)>0):continue
		if final_call and not preload("res://sim/depot_workings.gd").terminal_road_compatible(w,st,road,on_road,[{edge=edge}] if st.has("fan_leads") else []):continue
		if preload("res://sim/berth_clearance.gd").capacity(w,road,not call.is_empty())<t.length:continue
		var goal:={block=road,direction=on_road,s=preload("res://sim/berth_clearance.gd").marker(w,t,road,on_road,not call.is_empty())}
		if is_inf(w._stop_distance(edge,direction,w.graph.entry_s(edge,direction),goal,[])):continue
		# A reversing call: the following call the other way (sim/reversal.gd).
		if not following.is_empty() and Reversal.is_reversal(call):
			if not Reversal.serves(w,t,road,on_road,following):continue
		elif not following.is_empty() and is_inf(w._stop_distance(road,on_road,w.graph.entry_s(road,on_road),following,[])):continue
		result.append(road)
	return result
