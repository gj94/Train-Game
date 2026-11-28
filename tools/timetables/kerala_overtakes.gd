extends RefCounted
## Coastal Overtakes (26 Nov 2026): an authored, overtake-led operating day for
## the predictive (V2) dispatcher. Not a published Indian Railways timetable.
## Every Vande Bharat runs the whole map, beyond ERS to beyond NCJ. Long-distance
## trains are night-heavy, locals run in day peaks, and slower trains carry
## booked waits wherever the path planner books a faster train past them.
const Stock := preload("res://sim/stock/ported_stock.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const Pack := preload("res://sim/service_pack.gd")
const Clock := preload("res://sim/world_clock.gd")
const Network := preload("res://sim/timetables/kerala_network.gd")
const Planner := preload("res://tools/timetables/path_planner.gd")
const MAIL := ["ERS","SRTL","ALLP","AMPA","HAD","KYJ","KPY","QLN","PVU","VAK","KZK","TVCN","TVC","NYY","PASA","KZT","ERL","NCJ"]
const INTERCITY := ["ERS","TUVR","SRTL","ALLP","AMPA","HAD","KYJ","KPY","STKT","QLN","PVU","VAK","KVU","KZK","TVCN","TVC"]
const SUPERFAST := ["ERS","ALLP","KYJ","QLN","VAK","TVC","KZT","NCJ"]
const VB := ["ERS","ALLP","KYJ","QLN","TVC","NCJ"]
const PRIORITIES := {local=30,mail=55,superfast=75,vb=95}
## Booked running-time factor by class (R62 calibration with curves and work
## sites, 35-train trial): the shared allowance gave median actual/booked of
## VB .98, superfast 1.01, mail .95, local .88. These factors leave about 5%
## recovery margin for Vande Bharats (clear road) and 8% for everything else.
const PACE := {vb=1.035, superfast=1.095, mail=1.04, local=.96}
const KOTTAYAM := ["Kottayam","Chengannur","Thiruvalla","Guruvayur","Thrissur","Palakkad","Coimbatore","Chennai"]
const NAMES := {
	north=["Mangaluru","Kannur","Kozhikode","Shoranur","Thrissur","Bengaluru","Chennai","Mumbai","Pune","New Delhi","Hyderabad","Ahmedabad"],
	south=["Kanniyakumari","Tirunelveli","Madurai","Tuticorin","Rameswaram","Tiruchirappalli"]}

## Rows: [category, first, last, southbound departures, northbound departures].
## Departures are at the first point in the running direction (portal entry
## times for NORTH/SOUTH). Direction 1 runs ERS -> NCJ.
const PATTERN := [
	# Vande Bharat: daytime, whole map, both ends beyond the railway.
	# R62: six pairs. New pairs are appended so the first eight keep their numbers.
	["vb","NORTH","SOUTH",["05:25","09:55","13:40","17:10","07:40","19:30"],["05:00","08:40","12:50","16:30","10:40","19:10"]],
	# Superfast: long-distance, mostly overnight arrivals and evening departures.
	["superfast","NORTH","TVC",["00:30","02:10","03:40","22:30"],["06:20","19:00","20:50","23:30"]],
	["superfast","NORTH","SOUTH",["01:20","04:30","08:20","20:30"],["03:10","07:00","16:00","21:40"]],
	# Mail / express.
	["mail","NORTH","TVC",["00:00","01:45","03:00","04:20","14:30"],["04:40","11:40","18:10","20:10","21:50"]],
	["mail","NORTH","SOUTH",["02:40","22:00"],["01:30","19:20"]],
	["mail","TVC","SOUTH",["03:30","11:00","15:30","20:00"],["02:20","06:20","13:10","18:00"]],
	# Via Kottayam: these join the coast line at Kayamkulam (the Kottayam line is
	# off the map), so they start or end at KYJ and share the double line.
	["kottayam","KYJ","TVC",["01:10","04:00","06:20","07:30","09:40","10:50","12:40","15:20","18:20","19:10","23:00"],["03:30","05:50","08:00","10:00","13:20","14:20","16:40","18:50","20:00","21:20","23:50"]],
	["kottayam_sf","KYJ","TVC",["02:40","07:10","11:20","14:00","20:20"],["06:40","11:30","15:45","17:50","22:10"]],
	["kottayam","KYJ","SOUTH",["05:00","17:00"],["08:10","20:00"]],
	["intercity","ERS","TVC",["05:40","08:50","13:00","17:50"],["05:20","09:10","14:50","17:00"]],
	# Locals and MEMUs (all stations). The first row's southbound train is K1.
	["local","ERS","NCJ",["06:00"],["15:40"]],
	["local","ERS","KYJ",["04:50","07:30","15:20"],["10:05","08:40","16:00"]],
	
	["local","KYJ","TVC",["05:10","07:50","09:30","11:40","13:20","15:40","17:30"],["06:10","08:20","10:30","12:10","14:40","15:50","19:40"]],
	["local","KYJ","QLN",["06:15","11:10","16:10"],["07:40","12:40","18:30"]],
	["local","QLN","TVC",["06:40","07:25","08:10","10:20","12:00","14:10","16:30","17:40","18:40"],["07:20","08:35","09:50","11:00","13:40","15:20","17:20","18:55","20:30"]],
	["local","TVC","NCJ",["05:50","12:40","17:30","19:30"],["06:30","10:00","13:50","17:40"]],
	# R62 additions, appended so existing train numbers stay put: a midday
	# superfast pair across the map, Alappuzha MEMUs (possible once every
	# single-line halt became a crossing station) and more Kollam and Nagercoil
	# locals.
	["superfast","NORTH","SOUTH",["11:30"],["10:20"]],
	["local","ERS","ALLP",["09:30","14:00","16:20"],["08:10","11:30","17:00"]],
	["local","KYJ","QLN",["09:00","13:50"],["10:10","15:00"]],
	["local","TVC","NCJ",["08:30","14:40"],["08:00","15:30"]],
	# R62 (130 km/h line): daytime long-distance trains for slower trains to
	# step aside for, and more locals between them.
	["mail","NORTH","TVC",["08:00","16:40"],["07:30","15:10"]],
	["superfast","NORTH","TVC",["12:20"],["13:30"]],
	["kottayam","KYJ","TVC",["08:40"],["17:20"]],
	["local","ERS","KYJ",["10:30","13:30"],["11:20","14:20"]],
	["local","TVC","NCJ",["10:30"],["11:50"]],
	# Denser single lines (every halt is now a crossing station): more
	# Alappuzha MEMUs and Nagercoil locals, and a midday express each way on
	# both single-line sections.
	["local","ERS","ALLP",["07:05","12:10"],["09:40","15:10"]],
	["local","TVC","NCJ",["07:15","13:30"],["09:10","16:40"]],
	["mail","NORTH","TVC",["10:10"],["12:30"]],
	["mail","TVC","SOUTH",["09:00"],["16:20"]]]

static func definitions() -> Array:
	var rows := []
	var counts := {}
	for p in PATTERN:
		var category: String = {intercity="mail", kottayam="mail", kottayam_sf="superfast"}.get(p[0], p[0])
		for i in p[3].size():
			for direction in [1, -1]:
				var prefix: String = {local="L",mail="M",superfast="S",vb="V"}[category]
				counts[prefix] = counts.get(prefix, 0) + 1
				var id := "%s%03d" % [prefix, counts[prefix]]
				if category == "local" and rows.filter(func(r):return r.category == "local").is_empty():id = "K1"
				var n: int = counts[prefix]
				var north: String = NAMES.north[n % NAMES.north.size()] if p[1] == "NORTH" else p[1]
				if p[0].begins_with("kottayam"):north = KOTTAYAM[n % KOTTAYAM.size()]
				var south: String = NAMES.south[n % NAMES.south.size()] if p[2] == "SOUTH" else p[2]
				var stock := "vb16" if category == "vb" else ("icf" if category == "local" or (category == "mail" and n % 3 == 1) else "lhb")
				rows.append({id=id, category=category, pattern=p[0], first=p[1], last=p[2], direction=direction,
					origin=north if direction > 0 else south, destination=south if direction > 0 else north,
					departure=p[3][i] if direction > 0 else p[4][i], stock=stock})
	return rows

static func world_stations(w) -> Array:
	# Roads a train can actually use when running through a station in each
	# direction: long enough for a 16-car train, reachable from the previous
	# station and leading on to the next. Loops without a platform still take
	# a crossing or overtaken train; a booked halt needs a platform face.
	var out := []
	var n: int = w.stations.size()
	for i in n:
		var st: Dictionary = w.stations[i]
		var roads := {1:0, -1:0}; var faces := {1:0, -1:0}; var loops := {1:0, -1:0}; var total := 0
		var usable_any := {}
		var usable := {1:{}, -1:{}}
		for d in [1, -1]:
			for r in st.platform_tracks:
				var face: bool = st.platform_details[r].platform_width > 0 and Berth.capacity(w, r) >= 384.0
				if not face and (st.platform_details[r].platform_width > 0 or w.graph.edges[r].length < 420.0):continue
				if not w.graph.allows(r, d):continue
				if not _reachable(w, i - d, r, d, true) or not _reachable(w, i + d, r, d, false):continue
				roads[d] += 1; usable_any[r] = true; usable[d][r] = true
				if face:
					faces[d] += 1
					if r != _main_road(st, d):loops[d] += 1
		total = usable_any.size()
		# Station crossovers (Nov 2026) let both directions use the same roads:
		# then Up and Down trains draw on one shared pool, as at a single-line
		# crossing station, instead of two separate ones.
		var shared := false
		for r in usable[1]:
			if usable[-1].has(r):shared = true
		out.append({code=st.code, s=st.s, roads=roads, faces=faces, loops=loops, total=total, shared=shared})
	return out

static func _main_road(st: Dictionary, direction: int) -> String:
	var lane := "D" if direction > 0 else "U"
	var best := ""; var low := 99
	for r in st.platform_tracks:
		var x: Dictionary = st.platform_details[r]
		if x.lane == lane and int(x.road) < low:low = int(x.road); best = r
	return best if not best.is_empty() else st.platform_tracks[0]

# Can a train reach road r from neighbour station j (before=true), or reach
# station j from road r (before=false), running in direction d?
static func _reachable(w, j: int, r: String, d: int, before: bool) -> bool:
	if j < 0 or j >= w.stations.size():return true
	var other: Dictionary = w.stations[j]
	for o in other.platform_tracks:
		if not w.graph.allows(o, d):continue
		var a: String = o if before else r
		var b: String = r if before else o
		var goal := {block=b, direction=d, s=w.graph.edges[b].length * .5}
		if is_finite(w._stop_distance(a, d, w.graph.edges[a].length * .5, goal, [])):return true
	return false
static func planner_for(w) -> Planner:
	var single := []; var speeds := []; var lines := []
	var Layout := preload("res://sim/layouts/kerala_coast.gd")
	for i in w.stations.size() - 1:
		var tracks: int = w.scenery.route.sections[i].tracks
		single.append(tracks == 1)
		# R62: the allowance is a share of the section's line speed (130 double,
		# 110 single), scaled down for a train capped below it. The shares came
		# from the 26 Nov trial (0.867 of the 100 km/h double line, 0.80 of the
		# 90 km/h single line) and are recalibrated in RUNNING_SHARE.
		var line: float = (Layout.SINGLE_LINE_SPEED if tracks == 1 else Layout.DOUBLE_LINE_SPEED) / 3.6
		lines.append(line)
		speeds.append(line * (RUNNING_SHARE.single if tracks == 1 else RUNNING_SHARE.double))
	var planner := Planner.new(world_stations(w), single, speeds, lines)
	# Curves restrict both directions; a work site only its own line.
	for z in w.scenery.get("curve_zones", []):
		for d in [1, -1]:planner.restrictions[d].append([z.from, z.to, z.limit / 3.6])
	for z in w.scenery.get("works", []):
		for d in [1, -1]:
			if z.lane == "M" or z.lane == ("D" if d > 0 else "U"):planner.restrictions[d].append([z.from, z.to, z.limit / 3.6])
	return planner

## Booked running speed as a share of line speed (includes recovery margin).
## R62 calibration (35-train trial at 130/110): with .867/.80 trains ran their
## legs in a median 0.84-0.87 of booking (VB 0.93), so the shares rise by 1/0.935.
## Others keep about 8% recovery margin, Vande Bharats about 5%.
const RUNNING_SHARE := {double=.927, single=.856}
## Booked maximum permissible speeds (km/h) by class.
const SPEED_CAP := {vb=130.0, superfast=110.0, mail=110.0, local=110.0}

## Build calls for a row: codes, roads and chainage, without times.
static func calls(w, row: Dictionary, t: Train) -> Dictionary:
	var codes: Array = w.stations.map(func(s):return s.code)
	var first: int = 0 if row.first == "NORTH" else codes.find(row.first)
	var last: int = codes.size() - 1 if row.last == "SOUTH" else codes.find(row.last)
	var requested: Array = codes if row.category == "local" else ({mail=MAIL, intercity=INTERCITY, kottayam=MAIL, kottayam_sf=SUPERFAST, superfast=SUPERFAST, vb=VB}[row.pattern])
	var list := []
	for i in range(first, last + 1):
		var st: Dictionary = w.stations[i]
		if not st.passenger_open or (st.code not in requested and i not in [first, last]):continue
		if not st.platform_tracks.any(func(r):return st.platform_details[r].platform_width > 0 and w.graph.allows(r, row.direction) and Berth.capacity(w, r) >= t.length):continue
		list.append(st.code)
	if row.first == "NORTH":list.push_front("NORTH")
	if row.last == "SOUTH":list.append("SOUTH")
	if row.direction < 0:list.reverse()
	var out := []
	for i in list.size():
		var code: String = list[i]
		var boundary := ""
		if code in ["NORTH", "SOUTH"]:
			var road: String = ("ERS" if code == "NORTH" else "NCJ") + "_PORTAL_" + ("D" if row.direction > 0 else "U")
			boundary = "entry" if i == 0 else "exit"
			var marker := Berth.marker(w, t, road, row.direction)
			var edge: Dictionary = w.graph.edges[road]
			out.append({code=code, station=-1, road=road, marker=marker, s=lerpf(edge.chainage_start, edge.chainage_end, marker / edge.length), boundary=boundary, dwell=0.0})
			continue
		var index: int = codes.find(code)
		var dwell := 0.0 if i == 0 or i == list.size() - 1 else (3.0 if code == "TVC" else (2.0 if code in ["ERS","ALLP","KYJ","QLN","TVCN","NCJ"] or row.category == "vb" else 1.0))
		if row.category in ["mail", "superfast"] and code in ["ERS", "QLN", "TVC"] and i > 0 and i < list.size() - 1:dwell = 5.0
		out.append({code=code, station=index, s=w.stations[index].s, boundary="", dwell=dwell * 60.0})
	return {ok=true, calls=out}

static func choose_road(w, t: Train, code: String, direction: int, origin: bool, held: bool, previous: Dictionary) -> Dictionary:
	var index: int = w.stations.map(func(s):return s.code).find(code)
	var st: Dictionary = w.stations[index]
	var candidates: Array = st.platform_tracks.filter(func(r):return st.platform_details[r].platform_width > 0 and w.graph.allows(r, direction) and Berth.capacity(w, r) >= t.length)
	var lane := "D" if direction > 0 else "U"
	var score := func(r):
		var x: Dictionary = st.platform_details[r]
		var main: bool = r == _main_road(st, direction)
		return (0 if x.lane == lane else 100) + (0 if (origin or held) != main else 10) + (1000 if held and main else 0) + int(x.road)
	candidates.sort_custom(func(a, b):return score.call(a) < score.call(b))
	for candidate in candidates:
		if origin and not preload("res://sim/depot_workings.gd").terminal_road_compatible(w, st, candidate, direction):continue
		if not _reachable(w, index + direction, candidate, direction, false):continue
		var goal := {block=candidate, direction=direction, s=Berth.marker(w, t, candidate, direction)}
		if not previous.is_empty() and is_inf(w._stop_distance(previous.block, direction, previous.position_m, goal, [])):continue
		return {road=candidate, marker=goal.s}
	return {}

static func plan(w) -> Dictionary:
	var planner := planner_for(w)
	var entries := []
	for row in definitions():
		var t := Train.new(row.id, 1)
		Stock.configure(t, row.stock, "fixed" if row.category == "vb" else ("passenger" if row.category == "local" else "express"))
		var built := calls(w, row, t)
		var cruise: float = SPEED_CAP[row.category] * .75 / 3.6
		var acceleration := maxf(.05, minf(t.max_accel, t.max_power / (t.mass * cruise)) * .78 - .006 - .00004 * cruise * cruise)
		entries.append({row=row, train=t, calls=built.calls, accel_s=cruise * .5 / acceleration, decel_s=cruise * .5 / (t.service_decel * .4) + 8.0})
	# Precedence order: VB, superfast, mail, local; earlier departures first.
	entries.sort_custom(func(a, b):
		var pa: int = PRIORITIES[a.row.category]; var pb: int = PRIORITIES[b.row.category]
		if pa != pb:return pa > pb
		# K1, the default playable service, is booked first among locals (R62).
		if (a.row.id == "K1") != (b.row.id == "K1"):return a.row.id == "K1"
		return Clock.parse_time(a.row.departure) < Clock.parse_time(b.row.departure))
	var plans := {}
	for e in entries:
		plans[e.row.id] = planner.add({id=e.row.id, direction=e.row.direction, priority=PRIORITIES[e.row.category], pace=PACE[e.row.category], cap=SPEED_CAP[e.row.category] / 3.6, accel=.55 if e.row.category == "vb" else .28,
			departure=Clock.parse_time(e.row.departure), fixed=e.row.id == "K1", calls=e.calls, accel_s=e.accel_s, decel_s=e.decel_s})
	return {planner=planner, entries=entries, plans=plans}

static func pack(w, predictive: bool=true) -> Dictionary:
	var planned := plan(w)
	var services := []
	for e in planned.entries:
		var result := service(w, e, planned.plans[e.row.id])
		if not result.ok:return result
		services.append(result.data)
	services.sort_custom(func(a, b):return a.id.naturalnocasecmp_to(b.id) < 0 if a.id != "K1" and b.id != "K1" else a.id == "K1")
	return {ok=true, dropped=dropped, overtakes=planned.planner.overtakes(), unresolved=planned.planner.unresolved, log=planned.planner.log, data={format="train-game-services",version=1,layout="kerala_coast",boundary_network=true,layout_signature=Pack.signature(w),
		name="Coastal Overtakes · Predictive V2",world_start="00:00",day=1,
		dispatcher="predictive" if predictive else "classic",services=services,
		provenance={kind="authored representative operating day",notice="Not a published Indian Railways timetable. Portal times are corridor entry or exit times; distant journey names are off-map continuations. Vande Bharat through workings beyond Thiruvananthapuram and all frequencies are fictional. Booked waits come from an offline path plan in precedence order.",reference="Calling patterns informed by Southern Zone timetable 2018 tables 12-13; times are newly authored."}}}

static var dropped: Array = []

static func service(w, e: Dictionary, p: Dictionary) -> Dictionary:
	var row: Dictionary = e.row; var t: Train = e.train
	var nodes: Array = p.nodes
	var stops := []
	var start: float = p.dep[0]
	var previous := {}
	for i in nodes.size():
		var n: Dictionary = nodes[i]
		if not n.call:continue
		var c: Dictionary = {}
		for x in e.calls:
			if x.station == n.station and (n.station >= 0 or absf(x.s - n.s) < 1.0):c = x
		if c.is_empty():c = {code=w.stations[n.station].code, station=n.station, s=n.s, boundary="", dwell=0.0}
		var held: float = p.holds.get(i, 0.0)
		var road := ""; var marker := 0.0
		if c.boundary.is_empty():
			var choice := choose_road(w, t, c.code, row.direction, i == 0, held >= 60.0, previous)
			if choice.is_empty() and n.get("technical", false):
				dropped.append(row.id + "@" + c.code)
				continue
			if choice.is_empty():return {ok=false, reason=row.id + ": no passenger face for " + c.code}
			road = choice.road; marker = choice.marker
		else:
			road = c.road; marker = c.marker
		var arrival: float = p.arr[i]; var departure: float = p.dep[i]
		var minutes := 0.0 if stops.is_empty() else snappedf((arrival - start) / 60.0, .1)
		if not stops.is_empty():minutes = maxf(minutes, stops[-1].minutes_from_origin + stops[-1].dwell_minutes + .1)
		var dwell := 0.0 if stops.is_empty() or i == nodes.size() - 1 or not c.boundary.is_empty() else snappedf((departure - arrival) / 60.0, .1)
		var name: String = Network.station_name(w, c.code) if c.boundary.is_empty() else ("Enters railway north of ERS" if c.code == "NORTH" and c.boundary == "entry" else ("Continues north beyond ERS" if c.code == "NORTH" else ("Enters railway south of NCJ" if c.boundary == "entry" else "Continues south beyond NCJ")))
		var stop := {name=name, block=road, direction=row.direction, position_m=marker, minutes_from_origin=minutes, dwell_minutes=dwell}
		if held >= 60.0 and i > 0:stop.booked_wait_minutes = snappedf(held / 60.0, .1)
		if n.get("technical", false):stop.technical = true
		if not c.boundary.is_empty():stop.boundary = c.boundary
		stops.append(stop); previous = {block=road, position_m=marker}
	var origin := Network.station_name(w, row.origin); var destination := Network.station_name(w, row.destination)
	if row.pattern.begins_with("kottayam"):
		# Journey names say the train runs via Kottayam; its map end is KYJ.
		if row.direction > 0:origin += " (via Kottayam)"
		else:destination += " (via Kottayam)"
	var category: String = {local="Passenger", mail="Mail / Express", superfast="Superfast", vb="Vande Bharat"}[row.category]
	if row.pattern == "intercity":category = "Intercity Express"
	elif row.pattern == "kottayam":category = "Express"
	var hh := int(fposmod(start, 86400.0) / 3600.0); var mm := int(fposmod(start, 3600.0) / 60.0)
	return {ok=true, data={id=row.id, name=origin + "–" + destination + " " + category, stock=row.stock, rake="fixed" if row.category == "vb" else ("passenger" if row.category == "local" else "express"),
		priority=PRIORITIES[row.category], speed_limit_kmh=SPEED_CAP[row.category], scheduled_entry=true, departure="%02d:%02d" % [hh, mm], day=1, stops=stops,
		journey={origin=origin, destination=destination, category=row.category, representative=true}}}
