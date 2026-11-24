extends RefCounted
## Category precedence: sidelining slow trains before a faster one catches
## them, and holding lower categories off a single line for a higher one.
const Priority:=preload("res://sim/priority_dispatch.gd")
const Planner:=preload("res://sim/dispatch_planner.gd")
const Kerala:=preload("res://sim/layouts/kerala_coast.gd")
const Stock:=preload("res://sim/stock/ported_stock.gd")
const Berth:=preload("res://sim/berth_clearance.gd")

func _long_line(next_loop_at: float) -> Dictionary:
	var w:=RailWorld.new()
	for i in 31:w.graph.add_node(str(i),Vector3(i*1000,0,0))
	for i in 30:
		var id:="E"+str(i)
		w.graph.add_edge(id,str(i),str(i+1))
		w.graph.edges[id].chainage_start=i*1000.0
		w.graph.edges[id].chainage_end=(i+1)*1000.0
	var here:={code="LOOP",s=10000.0,through_halt=false,platform_tracks=["A","B","C"]}
	var next:={code="NEXT",s=next_loop_at,through_halt=false,platform_tracks=["A","B","C"]}
	w.stations=[here,next]
	var slow:=Train.new("LOCAL",100);slow.max_speed=15;slow.speed=15;slow.dispatch_priority=30
	var fast:=Train.new("VB",100);fast.max_speed=40;fast.speed=25;fast.dispatch_priority=95
	w.place_train(slow,"E8",0,1)
	w.place_train(fast,"E0",0,1)
	return {w=w,slow=slow,fast=fast,st=here}

func test_slow_train_is_sidelined_when_express_would_catch_it_before_next_loop():
	# The VB is about 4.5 min behind at this loop: outside the old fixed
	# four-minute window, but it would catch the local long before the next loop.
	var f:=_long_line(25000.0)
	var decision:=Priority.conflict(f.w,f.slow,f.st)
	if decision.get("kind","")!="overtake" or decision.get("other","")!="VB":return "Local was not sidelined: %s" % str(decision)
	return decision.get("window",0.0)>Priority.LOOKAHEAD_SECONDS

func test_slow_train_runs_on_when_it_reaches_the_next_loop_first():
	var f:=_long_line(12000.0)
	return Priority.conflict(f.w,f.slow,f.st).is_empty()

func test_long_overtake_hold_is_not_withdrawn_while_express_approaches():
	var f:=_long_line(25000.0)
	var decision:=Priority.conflict(f.w,f.slow,f.st)
	f.w.scenery={geographic=true}
	f.w.dispatch_holds[f.slow.id]=decision
	Priority.update(f.w)
	return f.w.dispatch_holds.has(f.slow.id)

func _single_line_meet(other_priority: int) -> Dictionary:
	var w:=Kerala.build()
	w.clock_start=9*3600;w.time=1800
	w.dispatcher().future_clearances.enabled=false
	var local:=Train.new("L1",100);Stock.configure(local,"icf","passenger");local.dispatch_priority=30;local.automatic=true
	w.place_train(local,"NYY_P1",Berth.marker(w,local,"NYY_P1",1),1)
	var ok:=w.set_timetable("L1",{departure="09:00",stops=[{block="NYY_P1",direction=1,minutes_from_origin=0},{block="KZT_P1",direction=1,minutes_from_origin=40}]})
	assert(ok.ok,ok.reason)
	var vb:=Train.new("V1",100);Stock.configure(vb,"vb8","fixed");vb.dispatch_priority=other_priority;vb.automatic=true
	w.place_train(vb,"PASA_P1",Berth.marker(w,vb,"PASA_P1",-1),-1)
	ok=w.set_timetable("V1",{departure="09:00",stops=[{block="PASA_P1",direction=-1,minutes_from_origin=0},{block="TVC_P2",direction=-1,minutes_from_origin=40}]})
	assert(ok.ok,ok.reason)
	local.timetable.at_stop=true;vb.timetable.at_stop=true
	var planner:=Planner.new()
	var reasons:=[]
	for option in w.route_options(w.next_signal(local).id):
		if not option.edges.any(func(e):return w.single_line_sections.has(e.edge)):continue
		reasons.append(str(planner.admission_reason(w,local,option).get("reason","")))
	return {w=w,reasons=reasons}

func test_local_waits_in_loop_for_opposing_vb_on_single_line():
	var f:=_single_line_meet(95)
	if f.reasons.is_empty():return "No single-line departure route found"
	if not f.reasons.all(func(r):return r.contains("has precedence")):return "Reasons: %s" % str(f.reasons)
	return true

func test_precedence_hold_ends_at_budget_even_away_from_a_booked_stop():
	var f:=_single_line_meet(95)
	var w: RailWorld=f.w;var local: Train=w.trains.L1
	# Not a booked call here: only the dispatcher's own wait clock applies.
	local.timetable.at_stop=false
	w.dispatcher()._wait_since.L1=w.time-preload("res://sim/precedence.gd").hold_budget(30)-1
	var planner:=Planner.new()
	for option in w.route_options(w.next_signal(local).id):
		if not option.edges.any(func(e):return w.single_line_sections.has(e.edge)):continue
		if str(planner.admission_reason(w,local,option).get("reason","")).contains("has precedence"):return "Still held after its budget"
	return true

func test_local_not_held_when_that_would_trap_a_superfast_behind_it():
	# Neyyattinkara has two roads: the local holds one, the VB needs the other,
	# so a superfast following the local would be stuck behind it.
	var f:=_single_line_meet(95)
	var w: RailWorld=f.w
	var sf:=Train.new("S1",100);Stock.configure(sf,"lhb","express");sf.dispatch_priority=75;sf.automatic=true
	w.place_train(sf,"BRAM_P1",Berth.marker(w,sf,"BRAM_P1",1),1)
	var ok:=w.set_timetable("S1",{departure="09:00",stops=[{block="BRAM_P1",direction=1,minutes_from_origin=0},{block="KZT_P2",direction=1,minutes_from_origin=30}]})
	assert(ok.ok,ok.reason)
	var planner:=Planner.new()
	var local: Train=w.trains.L1
	for option in w.route_options(w.next_signal(local).id):
		if not option.edges.any(func(e):return w.single_line_sections.has(e.edge)):continue
		if str(planner.admission_reason(w,local,option).get("reason","")).contains("has precedence"):return "Local held although it traps the superfast"
	return true

func test_equal_category_opposing_train_does_not_hold_the_local():
	var f:=_single_line_meet(25)
	if f.reasons.is_empty():return "No single-line departure route found"
	if not f.reasons.all(func(r):return not r.contains("has precedence")):return "Reasons: %s" % str(f.reasons)
	return true
