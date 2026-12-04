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
## Where a southbound train joins the day when it cannot leave Kozhikode after midnight.
const NORTH_ORIGINS := ["CLT", "SRR", "TCR", "AWY"]
## Journey names that are stations of the line north of Ernakulam.
const NORTH_TERMINALS := {"Kozhikode": "CLT", "Shoranur": "SRR", "Thrissur": "TCR"}
## Calls north of Ernakulam (R73, the line continued to Kozhikode), by class.
const N_MAIL := ["CLT","FK","PGI","TIR","KTU","PTB","SRR","WKI","TCR","IJK","CKI","AFK","AWY","ERN"]
const N_SUPERFAST := ["CLT","TIR","SRR","TCR","AWY"]
const N_VB := ["CLT","SRR","TCR"]
const PRIORITIES := {local=30,mail=55,superfast=75,vb=95}
## Booked running-time factor by class (R62 calibration with curves and work
## sites, 35-train trial): the shared allowance gave median actual/booked of
## VB .98, superfast 1.01, mail .95, local .88. These factors leave about 5%
## recovery margin for Vande Bharats (clear road) and 8% for everything else.
const PACE := {vb=1.035, superfast=1.095, mail=1.04, local=.96}
const KOTTAYAM := ["Kottayam","Chengannur","Thiruvalla","Guruvayur","Thrissur","Palakkad","Coimbatore","Chennai"]
const Frames := preload("res://sim/line_frames.gd")
## Via Kottayam (R71: the line is on the map). Calls north of Kayamkulam; the
## coast calls of the same class apply south of it.
const K_MAIL := ["ERS","TRTR","PVRD","ETM","KTYM","CGY","TRVL","CNGR","MVLK","KYJ"]
const K_SUPERFAST := ["ERS","KTYM","TRVL","CNGR","KYJ"]
const K_PATTERNS := ["kottayam","kottayam_sf","k_intercity","k_local"]
## Off (R72 and earlier maps) leaves out the trains of the line north of Ernakulam.
static var north_services := false
const N_UNITS := {"CLT-SRR": ["memu3","memu3","demu","memu3","memu3","memu3"], "SRR-ERS": ["memu3","demu","memu3","memu3","memu3","demu"], "TCR-ERS": ["memu3","memu3","demu","memu3"]}
const N_INTERCITY := ["ddeck", "lhb_wap5", "tejas"]
## False builds the R70 pattern on the two-line map: nothing runs the Kottayam
## line and "via Kottayam" trains start or end at Kayamkulam. A fallback day.
static var via_kottayam := true
## True (R71's shipped day) keeps every coast train exactly on its R70 booked
## times, which the dispatcher is proven against, and attaches the Kottayam
## line to them: the 38 "via Kottayam" trains gain a leg between Ernakulam and
## their unchanged Kayamkulam times, and the line's own trains are booked last.
static var pinned := false

## Fleet variety (R72, the gj94 passenger stock). `stock` is the train that
## runs; `booked` is the family its path is timed for, and in the day it runs
## to that family's performance (`booked` in the pack, sim/service_pack.gd).
## Another locomotive on the same rake performs identically anyway. The named
## rakes and the Kottayam units run to the timings of the heavier rake they
## replace, so every train keeps the booked times, and the running behaviour,
## the dispatcher is proven against. `units_as_built` lets the units use
## their own acceleration between the same booked times.
static var units_as_built := false
const LHB_FLEET := ["lhb","lhb_wap5","lhb_wap4","lhb","lhb_wdp4d","lhb_wap5","lhb","lhb_wap4","lhb_wdp4b","lhb_vista","lhb_wap5","lhb_wdp4"]
const ICF_FLEET := ["icf","icf","icf_wdm3a","icf","icf","icf_wdm3d","icf","icf_wdm3a"]
## Named rakes: [pattern, first, last, departure index] -> family, both directions.
const NAMED := [
	["superfast","NORTH","TVC",1,"tejas"], ["superfast","NORTH","SOUTH",2,"humsafar"], ["superfast","NORTH","TVC",3,"garibrath"],
	["mail","NORTH","TVC",2,"antyodaya"], ["mail","NORTH","SOUTH",1,"humsafar"], ["mail","TVC","SOUTH",1,"garibrath"],
	["intercity","ERS","TVC",0,"ddeck"], ["intercity","ERS","TVC",2,"tejas"], ["kottayam_sf","ERS","TVC",2,"humsafar"],
	["kottayam","ERS","TVC",4,"antyodaya"], ["kottayam","ERS","TVC",8,"ddeck"]]
const NAMED_LABELS := {tejas="Tejas Express", humsafar="Humsafar Express", garibrath="Garib Rath Express", antyodaya="Antyodaya Express", ddeck="Double Decker Express"}
## The Kottayam line's own stopping trains are units: [first, last] -> families by departure.
const K_UNITS := {"ERS-KTYM": ["memu3","memu3","demu","memu3","memu3"], "KTYM-QLN": ["memu3","demu","memu3","memu3"], "ERS-KYJ": ["memu3","demu","memu3"]}

## The rake profile a family is formed and timed with.
static func _rake(row: Dictionary, family: String) -> String:
	return "fixed" if Stock.profiles(family) == ["fixed"] else ("passenger" if row.category == "local" else "express")

static func _via(row: Dictionary) -> bool:
	return via_kottayam and row.pattern in K_PATTERNS and row.first != "KYJ"
## Minutes a southbound via-Kottayam train now needs from Ernakulam to its old
## starting point at Kayamkulam: its Ernakulam departure is that much earlier.
const K_LEAD_MINUTES := {kottayam=105, kottayam_sf=90}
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
	["kottayam","ERS","TVC",["01:10","04:00","06:20","07:30","09:40","10:50","12:40","15:20","18:20","19:10","23:00"],["03:30","05:50","08:00","10:00","13:20","14:20","16:40","18:50","20:00","21:20","23:50"]],
	["kottayam_sf","ERS","TVC",["02:40","07:10","11:20","14:00","20:20"],["06:40","11:30","15:45","17:50","22:10"]],
	["kottayam","ERS","SOUTH",["05:00","17:00"],["08:10","20:00"]],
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
	["kottayam","ERS","TVC",["08:40"],["17:20"]],
	["local","ERS","KYJ",["10:30","13:30"],["11:20","14:20"]],
	["local","TVC","NCJ",["10:30"],["11:50"]],
	# Denser single lines (every halt is now a crossing station): more
	# Alappuzha MEMUs and Nagercoil locals, and a midday express each way on
	# both single-line sections.
	["local","ERS","ALLP",["07:05","12:10"],["09:40","15:10"]],
	["local","TVC","NCJ",["07:15","13:30"],["09:10","16:40"]],
	["mail","NORTH","TVC",["10:10"],["12:30"]],
	["mail","TVC","SOUTH",["09:00"],["16:20"]],
	# R71: the Kottayam line. Via-Kottayam trains above now run it from
	# Ernakulam; these are its own intercities and all-stations MEMUs.
	["k_intercity","ERS","TVC",["06:50","16:10"],["06:00","15:00"]],
	["k_local","ERS","KTYM",["06:10","09:20","13:10","17:20","19:40"],["06:30","08:20","12:20","16:30","18:40"]],
	["k_local","KTYM","QLN",["05:40","08:30","14:10","18:10"],["06:20","10:40","15:40","19:10"]],
	["k_local","ERS","KYJ",["07:40","11:40","15:10"],["07:00","11:00","16:10"]],
	# R73: the line continued to Kozhikode. Its own stopping trains and
	# intercities; long-distance trains reach it as legs of the trains above.
	["n_local","CLT","SRR",["05:30","07:10","09:20","12:30","15:20","17:40"],["05:50","07:50","10:30","13:40","16:10","18:30"]],
	["n_local","SRR","ERS",["05:10","06:50","09:10","12:10","15:40","17:50"],["06:00","08:10","10:50","13:30","16:30","19:00"]],
	["n_local","TCR","ERS",["06:20","08:30","14:10","18:20"],["07:10","11:20","15:50","20:10"]],
	["n_intercity","CLT","ERS",["06:10","10:40","16:50"],["06:40","12:50","17:30"]]]

## Another day's pattern in the same row form (kerala_round_the_clock.gd); empty: PATTERN.
static var pattern_override: Array = []
## Terminal stations whose platforms the planner fills (code -> most trains at
## once; see path_planner.gd terminal_capacity). Empty: as before.
static var terminals: Dictionary = {}
## Book each planned hold as time in hand before its call instead of as dwell
## there (see service()). False: as before.
static var holds_as_slack := false
## With holds_as_slack, where: at calls with single line on either side, on the
## coast line (Ernakulam-Ambalappuzha) or on the Nagercoil line (Thiruvananthapuram
## Central southwards), where the holds are crossings and a late train's crossing
## has usually gone by; and at calls with double line both sides, where the holds
## are overtakes, which a late train standing its hold often still gets. False
## keeps that kind as dwell.
static var slack_coast_line := true
static var slack_nagercoil_line := true
static var slack_double_line := true
## Planner settings for this day, set by name on the path planner (path_planner.gd
## face_limits, terminal_lead, terminal_clear). Empty: as before.
static var planner_tuning: Dictionary = {}

static func definitions() -> Array:
	var rows := []
	var counts := {}
	for p in (PATTERN if pattern_override.is_empty() else pattern_override):
		var category: String = {intercity="mail", kottayam="mail", kottayam_sf="superfast", k_intercity="mail", k_local="local", n_local="local", n_intercity="mail"}.get(p[0], p[0])
		if not via_kottayam and p[0].begins_with("k_"):continue
		if not north_services and p[0].begins_with("n_"):continue
		for i in p[3].size():
			for direction in [1, -1]:
				var prefix: String = {local="L",mail="M",superfast="S",vb="V"}[category]
				counts[prefix] = counts.get(prefix, 0) + 1
				var id := "%s%03d" % [prefix, counts[prefix]]
				if category == "local" and rows.filter(func(r):return r.category == "local").is_empty():id = "K1"
				var n: int = counts[prefix]
				var first: String = p[1]
				if not via_kottayam and p[0].begins_with("kottayam"):first = "KYJ"
				var north: String = NAMES.north[n % NAMES.north.size()] if p[1] == "NORTH" else first
				if not via_kottayam and p[0].begins_with("kottayam"):north = KOTTAYAM[n % KOTTAYAM.size()]
				var departure: String = p[3][i] if direction > 0 else p[4][i]
				if via_kottayam and direction > 0 and K_LEAD_MINUTES.has(p[0]):
					# The authored time was at Kayamkulam; keep that slot.
					var at: int = maxi(5, int(Clock.parse_time(departure) / 60.0) - int(K_LEAD_MINUTES[p[0]]))
					departure = "%02d:%02d" % [at / 60, at % 60]
				var south: String = NAMES.south[n % NAMES.south.size()] if p[2] == "SOUTH" else p[2]
				var stock := "vb16" if category == "vb" else ("icf" if category == "local" or (category == "mail" and n % 3 == 1) else "lhb")
				# The Kottayam intercities are Amrit Bharat push-pull rakes.
				if p[0] == "k_intercity":stock = "ab2"
				var booked := stock
				if id != "K1" and stock == "lhb":stock = LHB_FLEET[n % LHB_FLEET.size()]
				elif id != "K1" and stock == "icf":stock = ICF_FLEET[n % ICF_FLEET.size()]
				if booked == "lhb":
					for named in NAMED:
						if named[0] == p[0] and named[1] == p[1] and named[2] == p[2] and named[3] == i:stock = named[4]
				if p[0] == "k_local" and K_UNITS.has(p[1] + "-" + p[2]):
					# Units keep the booked times of the stopping rake they replace.
					var units: Array = K_UNITS[p[1] + "-" + p[2]]
					stock = units[i % units.size()]
				if p[0] == "n_local":
					# The line north of Ernakulam is new: its units are timed as themselves.
					var units: Array = N_UNITS[p[1] + "-" + p[2]]
					stock = units[i % units.size()]; booked = stock
				elif p[0] == "n_intercity":
					stock = N_INTERCITY[i % N_INTERCITY.size()]; booked = "lhb"
				rows.append({id=id, category=category, pattern=p[0], first=first, last=p[2], direction=direction,
					origin=north if direction > 0 else south, destination=south if direction > 0 else north,
					departure=departure, stock=stock, booked=booked})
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
				var before: Dictionary = Frames.neighbour(w, st, -d); var after: Dictionary = Frames.neighbour(w, st, d)
				if not (before.is_empty() or _reachable(w, i - d, r, d, true)) or not (after.is_empty() or _reachable(w, i + d, r, d, false)):continue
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
	# One entry per section. With the second line the list runs on past the
	# coast: entry 55 is Ernakulam to its first station, the last one its final
	# section into Kayamkulam (see path_planner.gd).
	for i in w.scenery.route.sections.size():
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
	if not Frames.of(w).is_empty():planner.axis_limit = float(Frames.of(w)[0].base) - 20000.0
	for i in w.stations.size():
		if terminals.has(w.stations[i].code):planner.terminal_capacity[i] = int(terminals[w.stations[i].code])
	for key in planner_tuning:planner.set(key, planner_tuning[key])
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
	var via: bool = _via(row)
	var coast: Array = range(codes.size()).filter(func(i):return not w.stations[i].has("line"))
	# Stations in north-to-south running order along this train's route.
	var order: Array = coast
	if via:
		order = [codes.find("ERS")] + range(codes.size()).filter(func(i):return w.stations[i].get("line", "") == "kottayam") + coast.slice(coast.find(codes.find("KYJ")))
	var first: int = 0 if row.first == "NORTH" else order.find(codes.find(row.first))
	var last: int = order.size() - 1 if row.last == "SOUTH" else order.find(codes.find(row.last))
	var requested: Array = codes if row.category == "local" else ({mail=MAIL, intercity=INTERCITY, kottayam=K_MAIL + MAIL, kottayam_sf=K_SUPERFAST + SUPERFAST, k_intercity=K_MAIL + INTERCITY, superfast=SUPERFAST, vb=VB, n_intercity=["ERS"]}[row.pattern])
	if row.category != "local":requested = requested + {mail=N_MAIL, superfast=N_SUPERFAST, vb=N_VB}[row.category]
	var list := []
	var path := []
	var frames: Array = Frames.of(w)
	for position in range(first, last + 1):
		var i: int = order[position]
		var st: Dictionary = w.stations[i]
		if via:
			var passed := {station=i, s=st.s}
			if not st.has("line"):passed.s_k = Frames.seen(frames, st.s, float(frames[0].base))
			# Ernakulam is entered and left by its other (north) end, and a train
			# that starts or ends at Kayamkulam on the line only shares platforms
			# there: neither follows coast trains through the station.
			if st.code == "ERS" or (st.code == "KYJ" and position in [first, last]):passed.apart = true
			path.append(passed)
		if not st.passenger_open or (st.code not in requested and position not in [first, last]):continue
		var here: int = -row.direction if via and st.code == "ERS" else row.direction
		if not st.platform_tracks.any(func(r):return st.platform_details[r].platform_width > 0 and w.graph.allows(r, here) and Berth.capacity(w, r) >= t.length):continue
		list.append(st.code)
	if row.direction < 0:path.reverse()
	if row.first == "NORTH":list.push_front("NORTH")
	if row.last == "SOUTH":list.append("SOUTH")
	if row.direction < 0:list.reverse()
	var out := []
	for i in list.size():
		var code: String = list[i]
		var boundary := ""
		if code in ["NORTH", "SOUTH"]:
			var road: String = str(w.stations[coast[0] if code == "NORTH" else coast[-1]].code) + "_PORTAL_" + ("D" if row.direction > 0 else "U")
			boundary = "entry" if i == 0 else "exit"
			var marker := Berth.marker(w, t, road, row.direction)
			var edge: Dictionary = w.graph.edges[road]
			out.append({code=code, station=-1, road=road, marker=marker, s=lerpf(edge.chainage_start, edge.chainage_end, marker / edge.length), boundary=boundary, dwell=0.0})
			continue
		var index: int = codes.find(code)
		var dwell := 0.0 if i == 0 or i == list.size() - 1 else (3.0 if code == "TVC" else (2.0 if code in ["ERS","ALLP","KYJ","QLN","TVCN","NCJ"] or row.category == "vb" else 1.0))
		if row.category in ["mail", "superfast"] and code in ["ERS", "QLN", "TVC"] and i > 0 and i < list.size() - 1:dwell = 5.0
		if via and code == "KTYM" and i > 0 and i < list.size() - 1:dwell = maxf(dwell, 3.0 if row.category != "local" else 2.0)
		out.append({code=code, station=index, s=w.stations[index].s, boundary="", dwell=dwell * 60.0})
	return {ok=true, calls=out, path=path}

## `direction` is the running direction at this station on its own line;
## `onward` is the next station on the train's route ({} when the route ends
## here) with the direction there.
static func choose_road(w, t: Train, code: String, direction: int, origin: bool, held: bool, previous: Dictionary, onward: Dictionary = {}, side: String = "") -> Dictionary:
	var index: int = w.stations.map(func(s):return s.code).find(code)
	var st: Dictionary = w.stations[index]
	var candidates: Array = st.platform_tracks.filter(func(r):return st.platform_details[r].platform_width > 0 and w.graph.allows(r, direction) and Berth.capacity(w, r) >= t.length)
	var lane := "D" if direction > 0 else "U"
	if not side.is_empty():lane = side
	var score := func(r):
		var x: Dictionary = st.platform_details[r]
		var main: bool = r == _main_road(st, direction)
		return (0 if x.lane == lane else 100) + (0 if (origin or held) != main else 10) + (1000 if held and main else 0) + int(x.road)
	candidates.sort_custom(func(a, b):return score.call(a) < score.call(b))
	for candidate in candidates:
		if origin and not preload("res://sim/depot_workings.gd").terminal_road_compatible(w, st, candidate, direction):continue
		if not onward.is_empty() and not _leads_on(w, candidate, direction, onward.station, onward.direction):continue
		var goal := {block=candidate, direction=direction, s=Berth.marker(w, t, candidate, direction)}
		if not previous.is_empty() and is_inf(w._stop_distance(previous.block, previous.get("direction", direction), previous.position_m, goal, [])):continue
		return {road=candidate, marker=goal.s}
	return {}

## Can a train on road r (running `direction`) reach some road of a station
## in the direction it will have there?
static func _leads_on(w, r: String, direction: int, station: int, there: int) -> bool:
	for o in w.stations[station].platform_tracks:
		if not w.graph.allows(o, there):continue
		if is_finite(w._stop_distance(r, direction, w.graph.edges[r].length * .5, {block=o, direction=there, s=w.graph.edges[o].length * .5}, [])):return true
	return false

static func _entry(w, row: Dictionary) -> Dictionary:
	var t := Train.new(row.id, 1)
	Stock.configure(t, row.booked, _rake(row, row.booked))
	var built := calls(w, row, t)
	var cruise: float = SPEED_CAP[row.category] * .75 / 3.6
	var acceleration := maxf(.05, minf(t.max_accel, t.max_power / (t.mass * cruise)) * .78 - .006 - .00004 * cruise * cruise)
	return {row=row, train=t, calls=built.calls, path=built.path, accel_s=cruise * .5 / acceleration, decel_s=cruise * .5 / (t.service_decel * .4) + 8.0}

static func _request(e: Dictionary, departure: float) -> Dictionary:
	var request := {id=e.row.id, direction=e.row.direction, priority=PRIORITIES[e.row.category], pace=PACE[e.row.category], cap=SPEED_CAP[e.row.category] / 3.6, accel=.55 if e.row.category == "vb" else .28,
		departure=departure, fixed=e.row.id == "K1", calls=e.calls, accel_s=e.accel_s, decel_s=e.decel_s}
	if not e.path.is_empty():request.path = e.path
	return request

static func _precedence(a: Dictionary, b: Dictionary) -> bool:
	var pa: int = PRIORITIES[a.row.category]; var pb: int = PRIORITIES[b.row.category]
	if pa != pb:return pa > pb
	# K1, the default playable service, is booked first among locals (R62).
	if (a.row.id == "K1") != (b.row.id == "K1"):return a.row.id == "K1"
	return Clock.parse_time(a.row.departure) < Clock.parse_time(b.row.departure)

## Coast trains first, exactly as R70 planned them; then the Kottayam legs of
## the via-Kottayam trains, pinned to their Kayamkulam times; then the line's
## own trains. Nothing planned later can move anything planned earlier.
static func plan_pinned(w) -> Dictionary:
	var planner := planner_for(w)
	via_kottayam = false
	var base_rows := definitions()
	via_kottayam = true
	var full := {}
	for row in definitions():full[row.id] = row
	var entries := []; var plans := {}
	var base := []
	for row in base_rows:base.append(_entry(w, row))
	base.sort_custom(_precedence)
	for e in base:plans[e.row.id] = planner.add(_request(e, Clock.parse_time(e.row.departure)))
	# Kottayam legs. Southbound: arrive at Kayamkulam two minutes before the
	# pinned departure, with three minutes in hand. Northbound: leave two
	# minutes after the pinned arrival.
	var legs := base.filter(func(e):return e.row.pattern.begins_with("kottayam"))
	for e in legs:
		var row: Dictionary = full[e.row.id].duplicate()
		row.last = "KYJ"; row.id = e.row.id + "@K"
		var leg := _entry(w, row)
		var p: Dictionary = plans[e.row.id]
		var request := _request(leg, 0.0)
		request.slots = [0]; request.ignore = [e.row.id]; request.fixed = false
		var merged: Dictionary
		if row.direction > 0:
			var nodes: Array = planner._nodes(request)
			var free: Dictionary = planner._times(request, nodes, {}, 0.0)
			var target: float = p.dep[0] - 120.0
			request.departure = floorf((target - 180.0 - free.arr[-1]) / 60.0) * 60.0
			# Its Ernakulam departure would fall before the day begins: it stays
			# a train that joins at Kayamkulam, as in R70.
			if request.departure < 600.0:continue
			var k: Dictionary = planner.add(request)
			if k.arr[-1] > target:
				# Booked waits on the line used up the margin: start that much earlier.
				planner.planned.pop_back()
				request.departure = maxf(60.0, request.departure - ceilf((k.arr[-1] - target) / 60.0) * 60.0)
				k = planner.add(request)
			var count: int = k.nodes.size() - 1
			var holds := {}
			for i in k.holds:holds[i] = k.holds[i]
			for i in p.holds:
				if i > 0:holds[i + count] = p.holds[i]
			var join: Dictionary = p.nodes[0].duplicate(); join.call = true
			merged = {nodes=k.nodes.slice(0, count) + [join] + p.nodes.slice(1), arr=k.arr.slice(0, count) + [k.arr[-1]] + p.arr.slice(1),
				dep=k.dep.slice(0, count) + p.dep, holds=holds}
		else:
			request.departure = p.arr[-1] + 120.0
			var k: Dictionary = planner.add(request)
			var count: int = p.nodes.size() - 1
			var holds := {}
			for i in p.holds:holds[i] = p.holds[i]
			for i in k.holds:
				if i > 0:holds[i + count] = k.holds[i]
			if k.holds.has(0) or k.start_shift > 0.0:holds[count] = holds.get(count, 0.0) + k.holds.get(0, 0.0) + k.start_shift
			var join: Dictionary = p.nodes[-1].duplicate(); join.call = true
			merged = {nodes=p.nodes.slice(0, count) + [join] + k.nodes.slice(1), arr=p.arr.slice(0, count) + [p.arr[-1]] + k.arr.slice(1),
				dep=p.dep.slice(0, count) + k.dep, holds=holds}
		plans[e.row.id] = merged
		e.row = full[e.row.id]; e.calls = leg.calls + e.calls
	entries.append_array(base)
	# The line's own trains, booked last. The Amrit Bharat expresses turn back
	# at Kayamkulam here: booked last, they could not pass the coast's locals.
	var own := []
	for row in full.values():
		if not row.pattern.begins_with("k_"):continue
		if row.pattern == "k_intercity":
			if row.last == "TVC":row.last = "KYJ"
			if row.direction > 0:row.destination = "KYJ"
			else:
				row.origin = "KYJ"
				# Authored northbound times were Thiruvananthapuram departures.
				var at: int = int(Clock.parse_time(row.departure) / 60.0) + 110
				row.departure = "%02d:%02d" % [at / 60, at % 60]
		own.append(_entry(w, row))
	own.sort_custom(_precedence)
	for e in own:plans[e.row.id] = planner.add(_request(e, Clock.parse_time(e.row.departure)))
	entries.append_array(own)
	return {planner=planner, entries=entries, plans=plans}

static func plan(w) -> Dictionary:
	if pinned:return plan_pinned(w)
	var planner := planner_for(w)
	var entries := []
	for row in definitions():
		var t := Train.new(row.id, 1)
		Stock.configure(t, row.booked, _rake(row, row.booked))
		var built := calls(w, row, t)
		var cruise: float = SPEED_CAP[row.category] * .75 / 3.6
		var acceleration := maxf(.05, minf(t.max_accel, t.max_power / (t.mass * cruise)) * .78 - .006 - .00004 * cruise * cruise)
		entries.append({row=row, train=t, calls=built.calls, path=built.path, accel_s=cruise * .5 / acceleration, decel_s=cruise * .5 / (t.service_decel * .4) + 8.0})
	# Precedence order: VB, superfast, mail, local; earlier departures first.
	entries.sort_custom(func(a, b):
		var pa: int = PRIORITIES[a.row.category]; var pb: int = PRIORITIES[b.row.category]
		if pa != pb:return pa > pb
		# K1, the default playable service, is booked first among locals (R62).
		if (a.row.id == "K1") != (b.row.id == "K1"):return a.row.id == "K1"
		return Clock.parse_time(a.row.departure) < Clock.parse_time(b.row.departure))
	var plans := {}
	for e in entries:
		var request := {id=e.row.id, direction=e.row.direction, priority=PRIORITIES[e.row.category], pace=PACE[e.row.category], cap=SPEED_CAP[e.row.category] / 3.6, accel=.55 if e.row.category == "vb" else .28,
			departure=Clock.parse_time(e.row.departure), fixed=e.row.id == "K1", calls=e.calls, accel_s=e.accel_s, decel_s=e.decel_s}
		if not e.path.is_empty():request.path = e.path
		plans[e.row.id] = planner.add(request)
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
## Set while a train of the line north of Ernakulam is given its Ernakulam road.
static var north_road := ""

## R73: the day on the map continued to Kozhikode. `base` is the R72 pack.
## Every train keeps its booked times at and south of Ernakulam. A train that
## entered or left by the old portal north of Ernakulam now runs to or from the
## Kozhikode portal: its northern leg is booked against the other northern
## legs only (the continuation is double line), ending at its unchanged
## Ernakulam arrival or starting at its unchanged departure.
static func north_pack(w, base: Dictionary) -> Dictionary:
	var planner := planner_for(w)
	var rows := {}
	for row in definitions():rows[row.id] = row
	var legs := []
	for s: Dictionary in base.services:
		var inbound: bool = s.stops[0].get("boundary", "") == "entry" and str(s.stops[0].block).begins_with("ERS_PORTAL")
		var outbound: bool = s.stops[-1].get("boundary", "") == "exit" and str(s.stops[-1].block).begins_with("ERS_PORTAL")
		if not inbound and not outbound:continue
		var row: Dictionary = rows[s.id].duplicate()
		# A train named for Kozhikode, Shoranur or Thrissur starts or ends
		# there; the others run through to the portal beyond Kozhikode.
		var named: String = row.origin if row.direction > 0 else row.destination
		row.first = NORTH_TERMINALS.get(named, "NORTH"); row.last = "ERS"
		var e := _entry(w, row)
		e.service = s; e.inbound = inbound
		var at: Dictionary = s.stops[1] if inbound else s.stops[-2]
		if not str(at.block).begins_with("ERS_P"):return {ok=false, reason=s.id + ": no Ernakulam call beside the old portal"}
		# Seconds since midnight of its pinned Ernakulam arrival or departure.
		e.pinned = Clock.parse_time(s.departure) + (float(at.minutes_from_origin) + (0.0 if inbound else float(at.dwell_minutes))) * 60.0
		legs.append(e)
	legs.sort_custom(_precedence)
	var plans := {}; var late := []
	for e in legs:
		var request := _request(e, 0.0)
		request.slots = [0]; request.fixed = false
		if e.inbound:
			var free: Dictionary = planner._times(request, planner._nodes(request), {}, 0.0)
			request.departure = floorf((e.pinned - 60.0 - free.arr[-1]) / 60.0) * 60.0
			# It would have to pass Kozhikode before the day begins: it joins the
			# day at the furthest station it can leave after 00:10 instead.
			for origin: String in NORTH_ORIGINS.slice(NORTH_ORIGINS.find(e.row.first) + 1):
				if request.departure >= 600.0:break
				var shorter: Dictionary = e.row.duplicate(); shorter.first = origin
				var again := _entry(w, shorter)
				e.calls = again.calls; e.path = again.path; e.row = shorter
				request = _request(e, 0.0); request.slots = [0]; request.fixed = false
				free = planner._times(request, planner._nodes(request), {}, 0.0)
				request.departure = floorf((e.pinned - 60.0 - free.arr[-1]) / 60.0) * 60.0
			if request.departure < 600.0:
				e.from_ernakulam = true
				continue
			var k: Dictionary = planner.add(request)
			for attempt in 4:
				if k.arr[-1] <= e.pinned:break
				# Booked waits on the way used up the margin: start that much earlier.
				planner.planned.pop_back()
				request.departure -= ceilf((k.arr[-1] - e.pinned) / 60.0) * 60.0
				k = planner.add(request)
			if k.arr[-1] > e.pinned:late.append(e.row.id)
			plans[e.row.id] = k
		else:
			request.departure = e.pinned
			var k: Dictionary = planner.add(request)
			if k.dep[0] > e.pinned + 1.0:late.append(e.row.id)
			plans[e.row.id] = k
	var by_id := {}
	for e in legs:
		if e.get("from_ernakulam", false):
			# Its Ernakulam arrival is within minutes of midnight: it starts there.
			var starts: Dictionary = e.service.duplicate(true)
			var gone: float = float(starts.stops[1].minutes_from_origin) + float(starts.stops[1].dwell_minutes)
			var at: float = Clock.parse_time(starts.departure) + gone * 60.0
			starts.departure = "%02d:%02d" % [int(at / 3600.0), int(fposmod(at, 3600.0) / 60.0)]
			starts.stops = starts.stops.slice(1)
			for stop: Dictionary in starts.stops:stop.minutes_from_origin = snappedf(maxf(0.0, float(stop.minutes_from_origin) - gone), .1)
			starts.stops[0].dwell_minutes = 0.0
			by_id[starts.id] = starts
			continue
		var built := service(w, e, plans[e.row.id])
		if not built.ok:return built
		var s: Dictionary = e.service.duplicate(true)
		var leg: Array = built.data.stops
		var base_start: float = Clock.parse_time(s.departure)
		var leg_start: float = plans[e.row.id].dep[0]
		if e.inbound:
			var shift: float = snappedf((base_start - leg_start) / 60.0, .1)
			var stops: Array = leg.slice(0, leg.size() - 1)
			for stop: Dictionary in s.stops.slice(1):
				stop.minutes_from_origin = snappedf(float(stop.minutes_from_origin) + shift, .1); stops.append(stop)
			s.stops = stops; s.departure = built.data.departure
		else:
			var stops: Array = s.stops.slice(0, s.stops.size() - 1)
			var shift: float = snappedf((leg_start - base_start) / 60.0, .1)
			# The northern leg could not leave at the pinned minute: a longer stand.
			stops[-1].dwell_minutes = snappedf(maxf(float(stops[-1].dwell_minutes), shift - float(stops[-1].minutes_from_origin)), .1)
			for stop: Dictionary in leg.slice(1):
				stop.minutes_from_origin = snappedf(float(stop.minutes_from_origin) + shift, .1); stops.append(stop)
			s.stops = stops
		by_id[s.id] = s
	var services := []
	for s: Dictionary in base.services:services.append(by_id.get(s.id, s))
	# The continuation's own trains, booked last around everything above. At
	# Ernakulam they use the two bay-side roads the R72 day leaves free.
	north_services = true
	var own := []
	for row in definitions():
		if row.pattern.begins_with("n_"):own.append(_entry(w, row))
	north_services = false
	own.sort_custom(_precedence)
	var turn := 0
	for e in own:
		var k: Dictionary = planner.add(_request(e, Clock.parse_time(e.row.departure)))
		if e.row.last == "ERS":
			north_road = "ERS_P5" if turn % 2 == 0 else "ERS_P6"; turn += 1
		var built := service(w, e, k)
		north_road = ""
		if not built.ok:return built
		services.append(built.data)
	services.sort_custom(func(a, b):return a.id.naturalnocasecmp_to(b.id) < 0 if a.id != "K1" and b.id != "K1" else a.id == "K1")
	var data: Dictionary = base.duplicate(true)
	data.services = services; data.layout_signature = Pack.signature(w)
	return {ok=true, data=data, legs=legs.size(), late=late, overtakes=planner.overtakes(), unresolved=planner.unresolved, log=planner.log}

## Which kind of hold a call has (see slack_coast_line): "coast" or "nagercoil" at a
## station with single line on either side (its holds are crossings), north of
## Thiruvananthapuram Central or from it southwards; "double" elsewhere.
static func _hold_line(w, station: int, direction: int) -> String:
	if station < 0:return "double"
	var st: Dictionary = w.stations[station]
	if Frames.tracks_beyond(w, st, direction) != 1 and Frames.tracks_beyond(w, st, -direction) != 1:return "double"
	for other in w.stations:
		if other.code == "TVC" and not st.has("line"):return "nagercoil" if st.s >= other.s else "coast"
	return "coast"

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
		var via: bool = _via(row)
		# Via Kottayam a train leaves Ernakulam northwards: the opposite sense
		# on the coast line's axis to the rest of its run.
		var here: int = -row.direction if via and c.code == "ERS" else row.direction
		if c.boundary.is_empty():
			var onward := {}
			if i + 1 < nodes.size() and nodes[i + 1].station >= 0:
				onward = {station=nodes[i + 1].station, direction=-row.direction if via and w.stations[nodes[i + 1].station].code == "ERS" else row.direction}
			elif not via:
				var beyond: Dictionary = Frames.neighbour(w, w.stations[n.station], row.direction)
				if not beyond.is_empty():onward = {station=w.stations.find(beyond), direction=row.direction}
			# At Ernakulam the Kottayam line joins the Up side of the north
			# throat: its trains use the Up-side platforms in both directions.
			var choice := choose_road(w, t, c.code, here, i == 0, held >= 60.0, previous, onward, "U" if via and c.code == "ERS" else "")
			if c.code == "ERS" and not north_road.is_empty():choice = {road=north_road, marker=Berth.marker(w, t, north_road, here)}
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
		var name: String = Network.station_name(w, c.code) if c.boundary.is_empty() else ("Enters railway north of %s" % w.stations[0].code if c.code == "NORTH" and c.boundary == "entry" else ("Continues north beyond %s" % w.stations[0].code if c.code == "NORTH" else ("Enters railway south of NCJ" if c.boundary == "entry" else "Continues south beyond NCJ")))
		var stop := {name=name, block=road, direction=here, position_m=marker, minutes_from_origin=minutes, dwell_minutes=dwell}
		if held >= 60.0 and i > 0:stop.booked_wait_minutes = snappedf(held / 60.0, .1)
		if holds_as_slack and stop.has("booked_wait_minutes") and {coast=slack_coast_line, nagercoil=slack_nagercoil_line, double=slack_double_line}[_hold_line(w, n.station, here)]:
			# The hold is booked as time in hand before the call, not as dwell:
			# the departure is unchanged and a train on time still stands until
			# it (the overtake or crossing happens as planned), but a late train
			# leaves after its normal dwell instead of standing the whole hold.
			var hold: float = minf(stop.booked_wait_minutes, dwell)
			stop.minutes_from_origin = snappedf(minutes + hold, .1); stop.dwell_minutes = snappedf(dwell - hold, .1)
		if n.get("technical", false):stop.technical = true
		if not c.boundary.is_empty():stop.boundary = c.boundary
		stops.append(stop); previous = {block=road, position_m=marker, direction=here}
	var origin := Network.station_name(w, row.origin); var destination := Network.station_name(w, row.destination)
	var suffix := ""
	if _via(row) and row.pattern != "k_local":suffix = " via Kottayam"
	if not _via(row) and row.pattern.begins_with("kottayam"):
		# Journey names say the train runs via Kottayam; its map end is KYJ.
		if row.direction > 0:origin += " (via Kottayam)"
		else:destination += " (via Kottayam)"
	var category: String = {local="Passenger", mail="Mail / Express", superfast="Superfast", vb="Vande Bharat"}[row.category]
	if row.pattern == "intercity":category = "Intercity Express"
	elif row.pattern == "k_intercity":category = "Amrit Bharat Express"
	elif row.pattern == "kottayam":category = "Express"
	elif row.pattern in ["k_local", "n_local"]:category = "DEMU" if row.stock == "demu" else "MEMU"
	elif row.pattern == "n_intercity":category = "Intercity Express"
	if NAMED_LABELS.has(row.stock):category = NAMED_LABELS[row.stock]
	category += suffix
	var hh := int(fposmod(start, 86400.0) / 3600.0); var mm := int(fposmod(start, 3600.0) / 60.0)
	var data := {id=row.id, name=origin + "–" + destination + " " + category, stock=row.stock, rake=_rake(row, row.stock),
		priority=PRIORITIES[row.category], speed_limit_kmh=SPEED_CAP[row.category], scheduled_entry=true, departure="%02d:%02d" % [hh, mm], day=1, stops=stops,
		journey={origin=origin, destination=destination, category=row.category, representative=true}}
	if Stock.base(row.stock) != row.booked and not (units_as_built and Stock.IR_UNITS.has(row.stock)):
		data.booked = row.booked; data.booked_rake = _rake(row, row.booked)
	return {ok=true, data=data}
