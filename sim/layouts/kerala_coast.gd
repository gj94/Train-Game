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
## Further lines (docs/rest-of-map.md, "several lines"): each on its own axis in
## its slot, from lines/<file>.json, behind its own switch. A line is built only
## when branch_lines is on and every line it joins (`requires`) is built. With
## every one of them off the railway is the two-line railway, bit for bit.
const EXTRA_LINES := {palakkad_line="palakkad",nilambur_line="nilambur",guruvayur_line="guruvayur",
	shoranur_chord="shoranur_chord",ernakulam_chord="ernakulam_chord"}
## On by default since the new day (M5, 5 Dec 2026, docs/new-day.md). Today's
## (R101) railway: set all five false (tests use `todays_railway()`), or run with
## the environment variable TRAIN_GAME_TODAYS_RAILWAY=1.
static var palakkad_line := not OS.has_environment("TRAIN_GAME_TODAYS_RAILWAY")
static var nilambur_line := not OS.has_environment("TRAIN_GAME_TODAYS_RAILWAY")
static var guruvayur_line := not OS.has_environment("TRAIN_GAME_TODAYS_RAILWAY")
static var shoranur_chord := not OS.has_environment("TRAIN_GAME_TODAYS_RAILWAY")
static var ernakulam_chord := not OS.has_environment("TRAIN_GAME_TODAYS_RAILWAY")
## Tests and tools: switch every further line off (true) or on (false) at once.
static func todays_railway(on: bool = true) -> void:
	palakkad_line = not on; nilambur_line = not on; guruvayur_line = not on
	shoranur_chord = not on; ernakulam_chord = not on
## Tests only: further line files (res:// paths) built as if switched on.
static var test_lines: Array = []
static var _merged := {}
var data: Dictionary
var distance := PackedFloat64Array()
var line_start := 0 # first alignment index of the second line; 0 when absent
var axis_ranges := {} # slot -> [first, last] alignment index, with further lines only
var branch := {}
var extras: Array = [] # further lines (merged().extras), slot order
var line_ends := {} # line id -> {start: {D, U, M}, end: {...}}: the nodes its sections begin from at junctions
var depot_stations: Array = DEPOT_STATIONS
var depot_exits: Dictionary = DEPOT_EXITS
var northern := {} # the continuation north of Ernakulam, when built
var depot_rules := {} # station code -> {no_depot, setback, exits} from its override (merged().depot_rules)
var yards: Array = [] # mapped yards (merged().yards), built by _yard
var links: Array = [] # links of further lines (merged().links), built by _links
var lines_by_id := {} # further line id -> its merged().extras entry
var fan_junctions := {} # station code -> {throat+lane: junction spec} for junctions with `anchor: "fan"`
var line_zones: Array = [] # fixed speed zones of further lines: {from, to, lane ("" all), limit km/h}
var timed_zones: Array = [] # time-of-day speed zones of further lines: {from, to, lane, id, variants}
var plain_lanes := {} # plain-line piece -> lane, with timed zones only
var through_lines := {} # cabin code -> the `kind: "through"` junction of a line running on through its junction throat
var throats: Array = [] # junction throats built (_junction_throat), for _register_throats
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
static func switch_on(name: String) -> bool:
	match name:
		"palakkad_line":return palakkad_line
		"nilambur_line":return nilambur_line
		"guruvayur_line":return guruvayur_line
		"shoranur_chord":return shoranur_chord
		"ernakulam_chord":return ernakulam_chord
		"branch_lines":return branch_lines
		"north_line":return north_line
	return false

## The files of the further lines switched on (before `requires` is checked).
static func extra_line_paths() -> Array:
	var paths := []
	if not branch_lines:return paths
	for name: String in EXTRA_LINES:
		if switch_on(name):paths.append(LINE_ROOT+EXTRA_LINES[name]+".json")
	return paths+test_lines

static func merged() -> Dictionary:
	var paths:=extra_line_paths()
	if not _merged.is_empty() and _merged.north==north_line and _merged.get("paths",[])==paths:return _merged
	var route: Dictionary=source()
	var operations: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"operations.json"))
	var line: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(LINE_ROOT+"kottayam.json"))
	# With the Ernakulam chord its north end is laid along the mapped track (docs/ernakulam-chord.md).
	if LINE_ROOT+"ernakulam_chord.json" in paths:line=_kottayam_north(line,LINE_ROOT+"ernakulam_chord.json")
	# The northern continuation is already in coast order and coast chainage.
	var north: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(LINE_ROOT+"kozhikode.json")) if north_line else {}
	# With the chord the main line north of Ernakulam Jn is laid on the mapped track too.
	if north_line and LINE_ROOT+"ernakulam_chord.json" in paths:north=_coast_north(north,LINE_ROOT+"ernakulam_chord.json")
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
	_merged.paths=paths
	_merged.extras=[]
	if not paths.is_empty():_merge_extras(_merged,paths)
	return _merged

## The Kottayam line with its north end re-laid (docs/ernakulam-chord.md): the chord
## file's `kottayam_north` block replaces the alignment up to `cut_old` (old chainage)
## by its own (0 .. `cut_new`), the north junction, the first section and the spans
## there, and puts its stations (D cabin) first; everything beyond moves by
## cut_new - cut_old. Only with `ernakulam_chord` on.
static func _kottayam_north(line: Dictionary, path: String) -> Dictionary:
	var chord=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not chord is Dictionary or not chord.has("kottayam_north"):return line
	var o: Dictionary=chord.kottayam_north
	var cut: float=float(o.cut_old);var shift: float=float(o.cut_new)-cut
	var out:=line.duplicate(false)
	var alignment: Array=o.alignment.duplicate(true);var chainage: Array=o.chainage.duplicate()
	for i in line.chainage.size():
		if float(line.chainage[i])<=cut+.001:continue
		alignment.append(line.alignment[i]);chainage.append(float(line.chainage[i])+shift)
	out.alignment=alignment;out.chainage=chainage
	out.length_m=float(line.length_m)+shift
	var stations: Array=o.stations.duplicate(true)
	for st: Dictionary in line.stations:
		var copy:=st.duplicate(true);copy.s=float(st.s)+shift;stations.append(copy)
	out.stations=stations
	var operations: Dictionary=line.operations.duplicate(false)
	operations.stations=o.operations.duplicate(true)+line.operations.stations
	out.operations=operations
	var sections: Array=o.sections.duplicate(true)
	for section: Dictionary in line.sections.slice(1):
		var copy:=section.duplicate(true);copy.start=float(section.start)+shift;copy.end=float(section.end)+shift;sections.append(copy)
	out.sections=sections
	for key in ["spans","bridges"]:
		var list: Array=o.get(key,[]).duplicate(true)
		for item: Dictionary in line.get(key,[]):
			if float(item.start)<cut:continue
			var copy:=item.duplicate(true);copy.start=float(item.start)+shift;copy.end=float(item.end)+shift;list.append(copy)
		out[key]=list
	var junctions: Dictionary=line.junctions.duplicate(true)
	junctions.north=o.junction.duplicate(true)
	out.junctions=junctions
	return out

## The continuation north of Ernakulam with a stretch of its alignment re-laid
## (docs/ernakulam-chord.md): the chord file's `coast_north` block replaces the
## alignment points with chainage from_s..to_s by its own (the mapped Up main north
## of Ernakulam Jn, where the game had a straight and a curve round its west
## stabling fan). Its chainage keeps both ends, so every station, section and
## junction keeps its chainage. Only with `ernakulam_chord` on.
static func _coast_north(north: Dictionary, path: String) -> Dictionary:
	var chord=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not chord is Dictionary or not chord.has("coast_north"):return north
	var o: Dictionary=chord.coast_north
	var lo: float=float(o.from_s);var hi: float=float(o.to_s)
	var out:=north.duplicate(false)
	var alignment:=[];var chainage:=[]
	for i in north.chainage.size():
		if float(north.chainage[i])<lo-.001:alignment.append(north.alignment[i]);chainage.append(north.chainage[i])
	alignment.append_array(o.alignment);chainage.append_array(o.chainage)
	for i in north.chainage.size():
		if float(north.chainage[i])>hi+.001:alignment.append(north.alignment[i]);chainage.append(north.chainage[i])
	out.alignment=alignment;out.chainage=chainage
	return out

## Appends the further lines to merged data (docs/rest-of-map.md): each line's
## alignment, stations, sections, spans and bridges on its own axis (base 400 km
## times its slot), and its split lanes' axes; inserts its cabins into the lines
## they stand on; compiles the frames of all the lines.
static func _merge_extras(all: Dictionary, paths: Array) -> void:
	const Frames := preload("res://sim/line_frames.gd")
	var data: Dictionary=all.route
	var loaded := []
	for path: String in paths:
		var l=JSON.parse_string(FileAccess.get_file_as_string(path))
		if not l is Dictionary:
			push_error("Line file unreadable: "+path);continue
		loaded.append(l)
		# A line built with another (the Ernakulam chord's second track, its own axis).
		for companion in l.get("companions",[]):
			var c=JSON.parse_string(FileAccess.get_file_as_string(LINE_ROOT+str(companion)+".json"))
			if c is Dictionary:loaded.append(c)
			else:push_error("Companion line file unreadable: "+str(companion))
	loaded.sort_custom(func(a,b):return int(a.slot)<int(b.slot))
	var built:={"":0,"kottayam":1}
	var lines := []
	for l: Dictionary in loaded:
		var missing: Array=l.get("requires",[""]).filter(func(r):return not built.has(str(r)))
		if int(l.slot)<2 or built.values().has(int(l.slot)) or not missing.is_empty():
			push_warning("Line %s not built (slot %s, missing %s)" % [l.get("id","?"),str(l.slot),str(missing)]);continue
		built[str(l.id)]=int(l.slot);lines.append(l)
	var stations: Array=data.stations
	var operations: Array=all.stations
	var sections: Array=data.sections
	var bases:={"":0.0,"kottayam":LINE_BASE}
	var starts:=[[1,int(data.line_start)]]
	var axes:=[]
	var specs:=[{slot=1,base=LINE_BASE,length=float(all.line.length),links=[
		{end="start",slot=0,s=float(all.line.junctions.north.coast_s),out=-1.0 if all.line.junctions.north.end=="L" else 1.0},
		{end="end",slot=0,s=float(all.line.junctions.south.coast_s),out=-1.0 if all.line.junctions.south.end=="L" else 1.0}]}]
	for l: Dictionary in lines:
		var base: float=Frames.SLOT_BASE*int(l.slot)
		bases[str(l.id)]=base
		axes.append({slot=int(l.slot),base=base,chainage=l.chainage,alignment=l.alignment})
		for st: Dictionary in l.stations:
			var copy:=st.duplicate(true);copy.s=float(st.s)+base;copy.line=str(l.id);stations.append(copy)
		operations.append_array(l.get("operations",{}).get("stations",[]))
		for section: Dictionary in l.sections:
			var copy:=section.duplicate(true);copy.start=float(section.start)+base;copy.end=float(section.end)+base;copy.line=str(l.id)
			# The Down line's mapped lateral along the section ([s, lateral]), where it is not
			# a constant spacing (the Shoranur chord's west track).
			if copy.has("down_profile"):copy.down_profile=copy.down_profile.map(func(k):return [float(k[0])+base,float(k[1])])
			sections.append(copy)
		for span: Dictionary in l.get("spans",[]):
			var copy:=span.duplicate(true);copy.start=float(span.start)+base;copy.end=float(span.end)+base;data.spans.append(copy)
		for bridge: Dictionary in l.get("bridges",[]):
			var copy:=bridge.duplicate(true);copy.start=float(bridge.start)+base;copy.end=float(bridge.end)+base;all.bridges.append(copy)
		all.signs.merge(l.get("signs",{}))
		# Split lanes: their own axes, after the line's.
		for split: Dictionary in l.get("splits",[]):
			var leg: float=Frames.SLOT_BASE*int(split.slot)
			axes.append({slot=int(split.slot),base=leg,chainage=split.chainage,alignment=split.alignment})
			for span: Dictionary in split.get("spans",[]):
				var copy:=span.duplicate(true);copy.start=float(span.start)+leg;copy.end=float(span.end)+leg;data.spans.append(copy)
			for bridge: Dictionary in split.get("bridges",[]):
				var copy:=bridge.duplicate(true);copy.start=float(bridge.start)+leg;copy.end=float(bridge.end)+leg;all.bridges.append(copy)
	# Every axis in slot order, so that chainage rises along the whole list.
	axes.sort_custom(func(a,b):return a.slot<b.slot)
	for axis: Dictionary in axes:
		starts.append([axis.slot,data.alignment.size()])
		for s in axis.chainage:data.chainage.append(float(s)+axis.base)
		data.alignment.append_array(axis.alignment)
	# Cabins: block stations without platforms in the lines they stand on.
	for l: Dictionary in lines:
		for cabin: Dictionary in l.get("cabins",[]):
			var host: String=str(cabin.get("line",""))
			if not bases.has(host):
				push_error("Cabin %s on unbuilt line %s" % [cabin.code,host]);continue
			_insert_cabin(stations,operations,sections,cabin,host,bases[host]+float(cabin.s))
	# Station overrides (station_overrides/<code>.json): a real yard that replaces
	# today's when one of the switches it names builds its line.
	all.depot_rules={}
	var built_switches:=[]
	for name: String in EXTRA_LINES:
		if built.has(str(EXTRA_LINES[name])) and switch_on(name):built_switches.append(name)
	if not built_switches.is_empty():
		for file in DirAccess.get_files_at(ROOT+"station_overrides"):
			if not str(file).ends_with(".json"):continue
			var o: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"station_overrides/"+str(file)))
			if not o.get("applies_with",[]).any(func(n):return str(n) in built_switches):continue
			_apply_override(stations,operations,o,built_switches,all.depot_rules)
	# Stabling rules a line brings for stations it changes (`depot_rules`: code ->
	# {no_depot, setback, exits}; Ernakulam's east fan, which the real chord crosses).
	for l: Dictionary in lines:
		for code: String in l.get("depot_rules",{}):
			var given: Dictionary=l.depot_rules[code]
			var rule: Dictionary=all.depot_rules.get(code,{no_depot=[],setback={},exits=null})
			for group in given.get("no_depot",[]):
				if group not in rule.no_depot:rule.no_depot.append(str(group))
			for group in given.get("setback",{}):rule.setback[group]=float(given.setback[group])
			if given.has("exits"):rule.exits=given.exits.duplicate()
			all.depot_rules[code]=rule
	# Mapped yards a line brings (`yards`: Ernakulam Jn's, docs/ernakulam-chord.md).
	all.yards=[]
	for l: Dictionary in lines:all.yards.append_array(l.get("yards",[]))
	all.links=[]
	for l: Dictionary in lines:all.links.append_array(l.get("links",[]))
	var line_of:={}
	for st: Dictionary in stations:line_of[st.code]=str(st.get("line",""))
	for l: Dictionary in lines:
		var base: float=bases[str(l.id)]
		var junctions:=[]
		var links:=[]
		for spec: Dictionary in l.get("junctions",[]):
			var host: String=line_of.get(str(spec.station),"")
			var j:=spec.duplicate(true)
			j.other_s=bases[host]+float(spec.other_s);j.host=host;j.host_slot=built[host];j.host_base=bases[host]
			junctions.append(j)
			links.append({end=str(spec.end),slot=built[host],s=j.other_s,out=-1.0 if spec.throat=="L" else 1.0})
		var length: float=float(l.length_m)
		specs.append({slot=int(l.slot),base=base,length=length,links=links})
		var splits:=[]
		for split: Dictionary in l.get("splits",[]):
			var leg: float=Frames.SLOT_BASE*int(split.slot)
			var info:={lane=str(split.lane),a=str(split.a),b=str(split.b),slot=int(split.slot),base=leg,length=float(split.length_m),
				diverge=base+float(split.diverge_s),converge=base+float(split.converge_s),line=str(l.id),
				station_start=str(split.get("station_start","")),station_end=str(split.get("station_end",""))}
			splits.append(info)
			specs.append({slot=info.slot,base=leg,length=info.length,split={host=int(l.slot),diverge=info.diverge,converge=info.converge},links=[
				{end="start",slot=int(l.slot),s=info.diverge,out=1.0},{end="end",slot=int(l.slot),s=info.converge,out=-1.0}]})
		var first: Dictionary=l.stations[0] if not l.stations.is_empty() else {s=0.0}
		var used: Array=junctions.map(func(j):return str(j.end))
		var at: String="" if l.get("terminus",{}).is_empty() else ("end" if "end" not in used else ("start" if "start" not in used else ""))
		# Speed restrictions of the line and its split legs: fixed ones (mapped
		# maxspeed) and time-of-day ones (`variants`, the ghat's elephant limits),
		# on the merged chainage, per lane ("" every lane).
		var zones:=[]
		var timed:=[]
		var axes_of:=[[base,l.get("speed_zones",[])]]
		for split: Dictionary in l.get("splits",[]):axes_of.append([Frames.SLOT_BASE*int(split.slot),split.get("speed_zones",[])])
		for pair: Array in axes_of:
			for z: Dictionary in pair[1]:
				for lane in z.get("lanes",[""]):
					var zone:={from=float(pair[0])+float(z.start),to=float(pair[0])+float(z.end),lane=str(lane),kind=str(z.get("kind","limit"))}
					if z.has("variants"):
						zone.id=str(z.get("id",""));zone.variants=z.variants.duplicate(true)
						timed.append(zone)
					elif z.has("limit"):
						zone.limit=float(z.limit);zones.append(zone)
		all.extras.append({terminus_at=at,id=str(l.id),name=str(l.get("name",l.id)),base=base,length=length,slot=int(l.slot),junctions=junctions,
			codes=l.stations.map(func(st):return st.code),terminus=l.get("terminus",{}),splits=splits,
			terminal_depots=l.get("terminal_depots",[]),
			capacity_loops=bool(l.get("capacity_loops",true)),line_speed=float(l.get("line_speed",l.get("line_speed_kmh",0.0))),
			speed_zones=zones,timed_zones=timed,
			km_offset=float(first.get("km",float(first.s)/1000.0))*1000.0-float(first.s)})
	data.axis_starts=starts
	specs.sort_custom(func(a,b):return a.slot<b.slot)
	var net:=Frames.network(specs)
	var frames:=[]
	for spec: Dictionary in specs:
		var frame:={base=spec.base,length=spec.length,slot=spec.slot,net=net}
		if spec.has("split"):frame.split=spec.split
		if spec.slot==1:
			frame.north=float(all.line.junctions.north.coast_s);frame.south=float(all.line.junctions.south.coast_s)
		frames.append(frame)
	data.frames=frames

## A cabin inserted into its host line between the stations either side of it,
## splitting that line's section there. It has the section's two running lines
## and no platforms (docs/rest-of-map.md).
static func _insert_cabin(stations: Array, operations: Array, sections: Array, cabin: Dictionary, host: String, s: float) -> void:
	var at:=-1
	for i in stations.size():
		if str(stations[i].get("line",""))!=host:continue
		if float(stations[i].s)>s:
			at=i;break
	if at<0:
		push_error("Cabin %s is not between two stations of its line" % cabin.code);return
	var after: Dictionary=stations[at]
	# The section of the host line that ends at `after`: from the station before it
	# on the same line, or (on a further line) from the junction it leaves at.
	var index:=-1
	for i in sections.size():
		if sections[i].b==after.code and str(sections[i].get("line",""))==host:index=i
	if index<0 or int(sections[index].tracks)!=2:
		push_error("Cabin %s needs a double section before %s" % [cabin.code,after.code]);return
	var section: Dictionary=sections[index]
	var before: Dictionary=stations[at-1] if at>0 and str(stations[at-1].get("line",""))==host else {}
	var half: float=float(cabin.get("yard_half",600.0))
	var st:={code=str(cabin.code),name=str(cabin.get("name",cabin.code)),s=s,cabin=true,halt=false,major=false}
	if not host.is_empty():st.line=host
	if before.get("north",false):st.north=true
	var down: float=float(section.get("down_offset",0.0));var up: float=float(section.get("up_offset",section.parallel_offset))
	var roads:=[{offset=down,road=1,lane="D",service="main",platform_side=-1,platform_width=0.0},
		{offset=up,road=2,lane="U",service="main",platform_side=1,platform_width=0.0}]
	stations.insert(at,st)
	var entry:={code=st.code,through=false,roads=roads,passenger_open=false,minimum_yard_half=half,cabin_yard_half=half,cabin=true,
		register_name=st.name,source="Junction cabin (docs/rest-of-map.md): block station, no platforms"}
	# Crossovers at one end only (`crossovers: ["R"]`), when the other is not needed.
	if cabin.has("crossovers"):entry.crossovers=cabin.crossovers.duplicate()
	operations.insert(at,entry)
	var first:=section.duplicate(true);first.b=st.code;first.end=s-half
	var second:=section.duplicate(true);second.a=st.code;second.start=s+half
	# A plain-line junction (docs/rest-of-map.md, "Plain-line junctions"): the
	# line from the station before is single up to the cabin (`single_before`, the
	# Shoranur legs), and the cabin's L end is the mapped junction (`throat`).
	if bool(cabin.get("single_before",false)):first.tracks=1
	if cabin.has("roads"):
		for road: Dictionary in roads:road.offset=float(cabin.roads.get(road.lane,road.offset))
	if cabin.has("throat"):
		var base: float=s-float(cabin.s)
		var throat: Dictionary=cabin.throat.duplicate(true)
		for lane: String in throat.lanes:
			for knot: Array in throat.lanes[lane]:knot[0]=float(knot[0])+base
		throat.crossover.near=float(throat.crossover.near)+base;throat.crossover.far=float(throat.crossover.far)+base
		throat.junction_s=float(throat.junction_s)+base
		entry.junction_throat=throat
	sections[index]=first;sections.insert(index+1,second)

## A station's real yard from station_overrides/<code>.json (docs/shoranur-junction.md):
## its roads (with `platform_numbers`/`platform_sides`), a different fan distance at
## its R end (`yard_half_R`), and its stabling per switch built (`depots`: a group
## `build: false` is left out, `depot_setback` moves its junction out; `exits` the
## groups with exit signals).
static func _apply_override(stations: Array, operations: Array, o: Dictionary, switches: Array, rules: Dictionary) -> void:
	var i:=-1
	for k in stations.size():
		if stations[k].code==o.code:i=k
	if i<0:
		push_error("Station override for unknown station "+str(o.code));return
	var op: Dictionary=operations[i].duplicate(true)
	op.roads=o.roads.duplicate(true)
	if o.has("yard_half_R"):op.yard_half_R=float(o.yard_half_R)
	if o.has("yard_half_L"):op.yard_half_L=float(o.yard_half_L)
	if o.has("register_platforms"):op.register_platforms=int(o.register_platforms)
	if o.has("building_side"):op.building_side=int(o.building_side)
	op.override=true
	# Fields that hold only with some switches (`switch_fields`: switch -> {field:
	# value}; Shoranur's east end with the Palakkad line: the real single legs).
	for name: String in o.get("switch_fields",{}):
		if name in switches:op.merge(o.switch_fields[name].duplicate(true),true)
	operations[i]=op
	var rule:={no_depot=[],setback={},exits=null}
	var depots: Dictionary=o.get("depots",{})
	for group: String in depots:
		if group=="exits":continue
		for name: String in depots[group]:
			if not name in switches:continue
			var spec: Dictionary=depots[group][name]
			if not bool(spec.get("build",true)) and group not in rule.no_depot:rule.no_depot.append(group)
			if spec.has("depot_setback") and spec.depot_setback!=null:rule.setback[group]=float(spec.depot_setback)
	for name: String in depots.get("exits",{}):
		if name in switches:rule.exits=depots.exits[name].duplicate()
	rules[str(o.code)]=rule

## A station of the original coast line, Ernakulam to Nagercoil: not on the
## Kottayam line and not on the continuation north of Ernakulam. The earlier
## scenarios (K1-K7, the busy and network days) run on these.
static func coastal(station: Dictionary) -> bool:
	return not station.has("line") and not station.get("north",false) and not station.get("cabin",false)

static func build(boundary_network: bool=false) -> RailWorld:
	var builder = load("res://sim/layouts/kerala_coast.gd").new()
	return builder._build(boundary_network)

func point(s: float, offset: float = 0.0) -> Array:
	var lo:=0
	var hi:=distance.size()-1
	if not axis_ranges.is_empty():
		var k:=0 if s<LINE_BASE-20000.0 else int(floor((s+20000.0)/LINE_BASE))
		if axis_ranges.has(k):
			lo=axis_ranges[k][0];hi=axis_ranges[k][1]
	elif line_start>0:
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

static func _axis(s: float) -> int:
	return 0 if s<LINE_BASE-20000.0 else int(floor((s+20000.0)/LINE_BASE))

func _node(w: RailWorld, id: String, s: float, offset: float) -> void:
	w.graph.add_metric_node(id,point(s,offset))
	w.graph.nodes[id].chainage = s
	w.graph.nodes[id].lateral = offset

## Chainages and laterals of two nodes on one axis: a junction point lies on both
## lines (an `alias` on the other), so where the nodes' own axes differ the alias
## that brings them onto one axis is used (a's, else b's, else both: a line that
## runs through two junction throats on two other lines, the Shoranur chord).
## [sa, sb, lateral a, lateral b].
func _pair_s(w: RailWorld, a: String, b: String) -> Array:
	var na: Dictionary=w.graph.nodes[a];var nb: Dictionary=w.graph.nodes[b]
	var sa: float=na.chainage;var sb: float=nb.chainage
	var oa: float=na.lateral;var ob: float=nb.lateral
	if (sa>=LINE_BASE-20000.0)!=(sb>=LINE_BASE-20000.0) or (sa>=LINE_BASE-20000.0 and _axis(sa)!=_axis(sb)):
		if na.has("alias") and (not nb.has("alias") or _axis(float(na.alias.s))==_axis(sb)):sa=na.alias.s;oa=na.alias.lateral
		elif nb.has("alias") and (not na.has("alias") or _axis(float(nb.alias.s))==_axis(sa)):sb=nb.alias.s;ob=nb.alias.lateral
		else:
			sa=na.alias.s;oa=na.alias.lateral;sb=nb.alias.s;ob=nb.alias.lateral
	return [sa,sb,oa,ob]

func _edge(w: RailWorld, id: String, a: String, b: String, speed: float = 80, direction: int = 0, middle_offset: float = INF, parent: Array = []) -> void:
	var pair:=_pair_s(w,a,b)
	var sa: float = pair[0]
	var sb: float = pair[1]
	var oa: float = pair[2]
	var ob: float = pair[3]
	# Curves impose their permanent limit on any track laid through them.
	speed = minf(speed, _zone_limit(sa, sb, "", true))
	var middle := []
	for sample in range(ceili(sa/2.5),floori(sb/2.5)+1):
		var s: float=sample*2.5
		if s<=sa+.001 or s>=sb-.001: continue
		# A piece of a split plain-line block follows its parent block's transition.
		var off := lerpf(oa,ob,smoothstep(sa,sb,s)) if parent.is_empty() else (lerpf(parent[2],parent[3],smoothstep(parent[0],parent[1],s)) if parent.size()<5 else _profile_at(parent[4],s))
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
		extras=all.extras
		if not extras.is_empty():
			# Cabins on the coast line count among its stations.
			coast_stations=data.stations.filter(func(st):return not st.has("line")).size()
			var starts: Array=data.axis_starts
			axis_ranges[0]=[0,line_start-1]
			for k in starts.size():
				axis_ranges[int(starts[k][0])]=[int(starts[k][1]),(int(starts[k+1][1]) if k+1<starts.size() else data.chainage.size())-1]
			for line: Dictionary in extras:
				var end: Dictionary=line.terminus
				if not bool(end.get("depot",false)) or line.terminus_at.is_empty():continue
				var code: String=line.codes[-1] if line.terminus_at=="end" else line.codes[0]
				var side: String="R" if line.terminus_at=="end" else "L"
				depot_stations=depot_stations+[code]
				depot_exits=depot_exits.duplicate();depot_exits[code]=end.get("exits",[side+"D",side+"U"])
			depot_rules=all.get("depot_rules",{})
			yards=all.get("yards",[])
			links=all.get("links",[])
			for code: String in depot_rules:
				if depot_rules[code].exits!=null:
					depot_exits=depot_exits.duplicate();depot_exits[code]=depot_rules[code].exits
			for line: Dictionary in extras:
				lines_by_id[line.id]=line
				line_zones.append_array(line.speed_zones)
				timed_zones.append_array(line.timed_zones)
				for spec: Dictionary in line.junctions:
					if str(spec.get("kind",""))=="through":through_lines[str(spec.station)]=spec
					if str(spec.get("anchor",""))=="fan":
						if not fan_junctions.has(spec.station):fan_junctions[spec.station]={}
						fan_junctions[spec.station][str(spec.throat)+str(spec.lane)]=spec
	# The Kottayam line's two junctions in a line file's form. Its north end re-laid
	# with the Ernakulam chord leaves Ernakulam's fan as a single line (`anchor`, `single`).
	var kottayam_junctions:=[]
	if not branch.is_empty():
		for key in ["north","south"]:
			var spec: Dictionary=branch.junctions[key]
			var normal:={end="start" if key=="north" else "end",station=spec.station,throat=spec.end,lane=spec.lane,stem=spec.stem,
				other_s=spec.coast_s,other_lateral=spec.coast_lateral,tag="K",single=bool(spec.get("single",false)),down_lateral=-LOOP_SPACING,up_lateral=0.0}
			if spec.has("depot_setback"):normal.depot_setback=spec.depot_setback
			for extra in ["anchor","lead_kmh"]:
				if spec.has(extra):normal[extra]=spec[extra]
			if str(spec.get("anchor",""))=="fan":
				if not fan_junctions.has(spec.station):fan_junctions[spec.station]={}
				fan_junctions[spec.station][str(spec.end)+str(spec.lane)]=normal
			kottayam_junctions.append(normal)
	distance = PackedFloat64Array(data.chainage)
	var on_branch:={}
	for st: Dictionary in data.stations:
		adjacent[st.code]={L=0,R=0};on_branch[st.code]=str(st.get("line",""))
	for section: Dictionary in data.sections:
		# A junction station's own entry is its coast section; the other line's
		# section starts at the junction points, outside the station.
		if str(section.get("line",""))==on_branch[section.a]:adjacent[section.a].R=int(section.tracks)
		if str(section.get("line",""))==on_branch[section.b]:adjacent[section.b].L=int(section.tracks)
	var w := RailWorld.new()
	w.scenery = {geographic=true,layout_id="kerala_coast",route=data,route_root=ROOT,
		corridor=false,x_min=-2000.0,x_max=130000.0}
	if not branch.is_empty():
		# Chainage frames for comparing positions on different lines (sim/line_frames.gd).
		var north: Dictionary=branch.junctions.north;var south: Dictionary=branch.junctions.south
		w.scenery.frames=data.frames
		w.scenery.lines=[branch]+extras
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
		if not extras.is_empty():_further_station(st,station_operations[i])
		if capacity_loops and mapped_roads_requests==0 and _on_single_line(i) and st.through_halt and _line_capacity_loops(st):_capacity_loop(st)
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
		# A cabin's two roads end where its file says (docs/rest-of-map.md: yard_half + 245 m of room).
		if station_operations[i].has("cabin_yard_half"):st.yard_half=float(station_operations[i].cabin_yard_half)
		# A station whose fans an override sets (yard_half_fixed, Ernakulam Jn with the chord).
		if station_operations[i].has("yard_half_fixed"):st.yard_half=float(station_operations[i].yard_half_fixed)
		st.platform_details={}
		st.adjacent_tracks=adjacent[st.code]
		w.stations.append(st)
		by_code[st.code]=st
		_station(w,st,i)
	if not northern.is_empty():by_code[northern.join.station].north_join=true
	if not branch.is_empty():
		for normal: Dictionary in kottayam_junctions:_junction(w,normal,branch)
		for depot: Dictionary in branch.get("terminal_depots",[]):
			var station: Dictionary=by_code[depot.station]
			station.line_depot=depot.end
			station.no_depot=station.get("no_depot",[])+[str(depot.replaces)]
		for line: Dictionary in extras:
			for spec: Dictionary in line.junctions:_junction(w,spec,line)
			for depot: Dictionary in line.get("terminal_depots",[]):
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
	for line: Dictionary in extras:_terminus(w,line,boundary_network)
	for yard: Dictionary in yards:_yard(w,yard)
	if not links.is_empty():_links(w)
	_register_crossovers(w)
	_register_junctions(w)
	if not throats.is_empty():_register_throats(w)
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
		if group in depot_exits.get(entry.station,[]):w.add_signal(road+"-X",road,-int(entry.direction),EXIT_SIGNAL_OFFSET)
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
	if not timed_zones.is_empty():_timed_limits(w)
	w._update_automatic_blocks()
	return w

## Time-of-day speed zones (the Walayar ghat's elephant limits, docs/walayar-ghat.md):
## every edge of the zone's axis that overlaps it (station roads too, when the zone
## covers both lanes; else the zone's lane of plain line) goes in
## `w.timed_limits`, which RailWorld applies at the simulated clock time
## (RailWorld.apply_timed_limits). The edges are built at the least restrictive
## variant (`static_limit`, what the layout signature reads); `base_limit` is the
## limit without the zone.
func _timed_limits(w: RailWorld) -> void:
	var groups:={}
	for z: Dictionary in timed_zones:
		var key: String="%s@%d" % [z.id,_axis(z.from)]
		if not groups.has(key):groups[key]={id=z.id,from=z.from,to=z.to,lanes=[],variants=z.variants}
		groups[key].lanes.append(z.lane)
		groups[key].from=minf(groups[key].from,z.from);groups[key].to=maxf(groups[key].to,z.to)
	for key: String in groups:
		var g: Dictionary=groups[key]
		var every: bool="" in g.lanes or ("D" in g.lanes and "U" in g.lanes)
		var variants:=[]
		var loosest:=0.0
		for v: Dictionary in g.variants:
			var limit: float=float(v.get("passenger_kmh",v.get("limit",INF)))
			variants.append({variant=str(v.get("variant","")),from=_minutes(str(v.from_time)),to=_minutes(str(v.to_time)),
				limit=limit/3.6,goods=float(v.get("goods_kmh",limit))/3.6})
			loosest=maxf(loosest,limit)
		var edges:=[]
		var axis:=_axis(g.from)
		for id: String in w.graph.edges:
			var e: Dictionary=w.graph.edges[id]
			if not e.has("chainage_start") or _axis(e.chainage_start)!=axis or _axis(e.chainage_end)!=axis:continue
			if "_DEPOT_" in id:continue
			var lo: float=minf(e.chainage_start,e.chainage_end);var hi: float=maxf(e.chainage_start,e.chainage_end)
			if hi<=g.from+1.0 or lo>=g.to-1.0:continue
			if not every and str(plain_lanes.get(id,"")) not in g.lanes:continue
			if not e.has("base_limit"):e.base_limit=e.speed_limit
			e.speed_limit=minf(e.speed_limit,loosest/3.6)
			e.static_limit=e.speed_limit
			edges.append(id)
		w.timed_limits.append({id=g.id,variants=variants,edges=edges})

static func _minutes(text: String) -> float:
	var parts:=text.split(":")
	return float(parts[0])*60.0+(float(parts[1]) if parts.size()>1 else 0.0)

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
			var at: Array=_lane_at(st,lane)
			_node(w,c+"_"+end+lane,float(at[0])+signum*_half(st,end),float(st.operating_roads[0 if lane=="D" else 1].offset)-float(at[1]))
		if str(st.get("junction_throat",{}).get("end",""))==end:
			_junction_throat(w,st,end);continue
		if not single and end in st.get("crossover_ends",["L","R"]):_crossovers(w,st,end)
		elif not single and fan_junctions.has(c):_fan_joints(w,st,end,{})
		if single:
			_node(w,c+"_"+end+"M",s+signum*(_half(st,end)+float(st.get("lead",{}).get(end,200.0))),0)
			for lane in ["D","U"]:
				# `single_lanes`: the single line feeds only these lanes (D cabin: the
				# Kottayam leg joins the Up line, as the mapped one does).
				if st.has("single_lanes") and lane not in st.single_lanes:continue
				var a: String = c+"_"+end+"M" if end=="L" else c+"_"+end+lane
				var b: String = c+"_"+end+lane if end=="L" else c+"_"+end+"M"
				# The lead continuing straight from the single line (same lateral as
				# the line) is plain track at line speed; only the diverging one is a
				# turnout speed. A VB running through on the main must not slow.
				var straight: bool=absf(float(st.operating_roads[0 if lane=="D" else 1].offset))<.5
				_edge(w,c+"_"+end+"LEAD_"+lane,a,b,_line_speed(str(st.get("line","")),1) if straight else 60)
	for lane in ["D","U"]:
		var roads: Array=st.operating_roads.filter(func(r):return r.lane==lane and not r.get("storage",false))
		var left: String=c+"_L"+lane
		var right: String=c+"_R"+lane
		var ladder_distance:=0.0
		var lane_at: Array=_lane_at(st,lane)
		var ls: float=lane_at[0];var ref: float=lane_at[1]
		for j in roads.size():
			var road: Dictionary=roads[j]
			var id: String="%s_P%d" % [c,road.road]
			_edge(w,id,left,right,_station_speed(index) if road.road<=2 else 35,0,float(road.offset)-ref)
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
				_node(w,next_left,ls-_half(st,"L")+ladder_distance,float(roads[j+1].offset)-ref)
				_node(w,next_right,ls+_half(st,"R")-ladder_distance,float(roads[j+1].offset)-ref)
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

## Where a lane's roads stand: [station point on their axis, offset reference];
## the station's own point and 0 except for a `lane_axis` (Walayar's Down roads).
func _lane_at(st: Dictionary, lane: String) -> Array:
	if not st.has("lane_axis") or not st.lane_axis.has(lane):return [st.s,0.0]
	return [st.lane_axis[lane].s,st.lane_axis[lane].ref]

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
	var fan: float=st.s+signum*_half(st,end)
	var arrive:="D" if end=="L" else "U"
	var other:="U" if end=="L" else "D"
	var offsets:={D=float(st.operating_roads[0].offset),U=float(st.operating_roads[1].offset)}
	var span:=_ladder_span(offsets.D,offsets.U)
	var at:={}
	# Distances outward from the fan: arrive lane at 25 and 45+2L, other at 25+L and 45+L.
	at[arrive]=[25.0,45.0+2.0*span];at[other]=[25.0+span,45.0+span]
	if not st.has("outer"):st.outer={}
	var joints:={}
	if fan_junctions.has(c):joints=_fan_joints(w,st,end,{D=at.D[0],U=at.U[0]})
	for lane in ["D","U"]:
		var previous: String=joints.get(lane,c+"_"+end+lane)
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

## Junction joints just outside a station's fan, before its crossovers (`anchor:
## "fan"`, Shoranur's Palakkad junction): the joint stands `stem` metres beyond the
## lane's fan node; the lane's crossover chain (if any) continues from it.
## `room`: per lane, the distance from the fan to the first crossover node.
## Returns lane -> joint.
func _fan_joints(w: RailWorld, st: Dictionary, end: String, room: Dictionary) -> Dictionary:
	var c: String=st.code
	var joints:={}
	var signum:=-1.0 if end=="L" else 1.0
	for lane in ["D","U"]:
		var spec: Dictionary=fan_junctions[c].get(end+lane,{})
		if spec.is_empty():continue
		var stem: float=float(spec.stem)
		if room.has(lane) and stem>float(room[lane])-10.0:push_error("Fan junction %s at %s: stem %.0f m reaches the crossovers" % [spec.tag,c,stem])
		var fan_node: String=c+"_"+end+lane
		var joint: String=c+"_"+str(spec.tag)+"J"
		_node(w,joint,w.graph.nodes[fan_node].chainage+signum*stem,w.graph.nodes[fan_node].lateral)
		_edge_between(w,c+"_"+str(spec.tag)+"STEM",fan_node,joint,DOUBLE_LINE_SPEED)
		joints[lane]=joint
		st.fan_leads=st.get("fan_leads",[])+[c+"_"+str(spec.tag)+"LEAD"]
		if not st.has("outer"):st.outer={}
		st.outer[end+lane]=joint
	return joints

## A plain-line junction at a cabin's end (`junction_throat`, docs/rest-of-map.md,
## "Plain-line junctions": Shoranur's B and A cabins). The host's single line (the
## leg) ends at `<code>_<end>M`, the junction point on the leg lane; each lane runs
## through its mapped knots ([s, lateral], from the junction outwards to the
## cabin's roads) to the fan; the mapped crossover joins the leg lane's knot at
## `near` to the other lane's knot at `far`. A line that runs on through the
## junction (`kind: "through"`, the chord) continues the leg lane from M and the
## other lane from `<code>_<end>O`, its first knot; without it the other lane
## starts at the crossover. Nothing else: no station crossovers at this end.
func _junction_throat(w: RailWorld, st: Dictionary, end: String) -> void:
	var c: String=st.code
	var spec: Dictionary=st.junction_throat
	var leg: String=str(spec.leg_lane)
	var through: bool=through_lines.has(c)
	var speed: float=_line_speed(str(st.get("line","")),2)
	var made:={}
	for lane in ["D","U"]:
		var knots: Array=spec.lanes[lane]
		var first:=0
		if lane!=leg and not through:
			while first<knots.size()-1 and absf(float(knots[first][0])-float(spec.crossover.far))>.01:first+=1
		var previous:=""
		for k in range(first,knots.size()):
			var node: String=(c+"_"+end+("M" if lane==leg else "O")) if k==0 else "%s_K%s%s%d" % [c,end,lane,k]
			_node(w,node,float(knots[k][0]),float(knots[k][1]))
			if absf(float(knots[k][0])-float(spec.crossover.near if lane==leg else spec.crossover.far))<.01:made[lane]=node
			if not previous.is_empty():_edge_between(w,"%s_T%s%s%d" % [c,end,lane,k-1],previous,node,speed)
			previous=node
		_edge_between(w,"%s_T%s%s%d" % [c,end,lane,knots.size()-1],previous,c+"_"+end+lane,speed)
	var other: String="U" if leg=="D" else "D"
	var diagonal: String="%s_XOVER_%s0" % [c,end]
	_edge_between(w,diagonal,made[leg],made[other],30)
	throats.append({station=c,end=end,junction=c+"_"+end+"M",leg_piece="%s_T%s%s0" % [c,end,leg],crossover=[made[leg],made[other],diagonal]})

## After the sections: a throat's junction point (trunk the leg lane towards the
## cabin, normal the line running through, reverse the leg) and its crossover's
## ends that are forks (as _register_crossovers).
func _register_throats(w: RailWorld) -> void:
	for t: Dictionary in throats:
		var m: Dictionary=w.graph.nodes[t.junction]
		if m.edges.size()==3:
			var legs: Array=m.edges.filter(func(e):return e!=t.leg_piece)
			var reverse: String=legs[0] if w.single_line_sections.has(legs[0]) else legs[1]
			crossover_switches[t.junction]=[t.leg_piece,legs[1] if reverse==legs[0] else legs[0],reverse]
		var pair: Array=t.crossover
		for k in 2:
			var node: String=pair[k]
			if w.graph.nodes[node].edges.size()!=3:continue
			var toward_far: float=signf(w.graph.nodes[pair[1-k]].chainage-w.graph.nodes[node].chainage)
			var normal:="";var trunk:=""
			for eid: String in w.graph.nodes[node].edges:
				if eid==pair[2]:continue
				var e: Dictionary=w.graph.edges[eid]
				var neighbour: String=e.b if e.a==node else e.a
				if signf(w.graph.nodes[neighbour].chainage-w.graph.nodes[node].chainage)==toward_far:normal=eid
				else:trunk=eid
			crossover_switches[node]=[trunk,normal,pair[2]]

## A line that runs on through a cabin's junction throat (`kind: "through"`, the
## Shoranur chord at B and A cabins): its Down line continues the throat's leg lane
## from the junction point, its Up line the other lane from its first knot. Both
## nodes stand on the host line and are aliased onto this line's end.
func _through_junction(w: RailWorld, spec: Dictionary, line: Dictionary) -> void:
	var c: String=str(spec.station);var e: String=str(spec.throat)
	var start: bool=str(spec.end)=="start"
	var at: float=float(line.base)+(0.0 if start else float(line.length))
	var m: String=c+"_"+e+"M";var o: String=c+"_"+e+"O"
	w.graph.nodes[m].alias={s=at,lateral=float(spec.leg_lateral)}
	w.graph.nodes[o].alias={s=at,lateral=float(spec.get("other_lateral_here",0.0))}
	var ends: Dictionary=line_ends.get(line.id,{})
	line_ends[line.id]=ends
	ends["start" if start else "end"]={D=m,U=o}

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
				if signf(_along(w,neighbour,node)-w.graph.nodes[node].chainage)==toward_far:normal=eid
				else:trunk=eid
			crossover_switches[node]=[trunk,normal,diagonal]

## A node's chainage on the axis of another node: where a split lane leaves or
## rejoins its line (an alias), the point on that line.
func _along(w: RailWorld, id: String, on: String) -> float:
	var n: Dictionary=w.graph.nodes[id]
	if n.has("alias") and _axis(n.chainage)!=_axis(w.graph.nodes[on].chainage):return float(n.alias.s)
	return n.chainage

## Single-lead junction with another line, just outside a station's crossovers:
## a short stem of the station's line (worked in both directions inside station
## limits), a lead to the junction point, and a turnout there onto the joining
## line's Down and Up tracks (or, for a `single` junction, the point is where the
## single line begins). Every platform reaches the line through the existing
## crossovers. Positions come from the line data; the line's alignment starts or
## ends exactly at the junction point. Node names carry the junction's tag (the
## Kottayam line's is K); a second junction on the same throat lane starts from the
## first one's joint, further out. `spec` is a line file's junction (the Kottayam
## line's two are put in that form by _build).
func _junction(w: RailWorld, spec: Dictionary, line: Dictionary) -> void:
	if str(spec.get("kind",""))=="through":
		_through_junction(w,spec,line);return
	if bool(spec.get("plain",false)):
		_plain_junction(w,spec,line);return
	if str(spec.get("anchor",""))=="road":
		_road_junction(w,spec,line);return
	var st: Dictionary=by_code[spec.station]
	var c: String=st.code
	var tag: String=str(spec.tag)
	var throat: String=str(spec.throat)
	var start: bool=str(spec.end)=="start"
	var key: String=throat+str(spec.lane)
	var anchor: String=_outer(st,throat,spec.lane)
	var outward:=-1.0 if throat=="L" else 1.0
	var joint: String=c+"_"+tag+"J"
	var fan: bool=str(spec.get("anchor",""))=="fan"
	if not fan:
		_node(w,joint,w.graph.nodes[anchor].chainage+outward*float(spec.stem),w.graph.nodes[anchor].lateral)
		_edge_between(w,c+"_"+tag+"STEM",anchor,joint,DOUBLE_LINE_SPEED)
		if not st.has("outer"):st.outer={}
		st.outer[key]=joint
	# The stabling fan on this side of the throat moves out beyond the point
	# where the second line has curved clear of it (R71). Dropping it instead
	# sent terminating trains across the throat and delayed departures. A junction
	# at the fan leaves the stabling beyond the crossovers as it was (the
	# station's override decides).
	if fan:pass
	elif spec.has("depot_setback"):
		if not st.has("depot_setback"):st.depot_setback={}
		st.depot_setback[key]=float(spec.depot_setback)
	else:st.no_depot=st.get("no_depot",[])+[key]
	var at: float=float(line.base)+(0.0 if start else float(line.length))
	var point_node: String=c+"_"+tag+"S"
	_node(w,point_node,at,0)
	w.graph.nodes[point_node].alias={s=float(spec.other_s),lateral=float(spec.other_lateral)}
	_edge_between_alias(w,c+"_"+tag+"LEAD",point_node,joint,float(spec.get("lead_kmh",60.0)))
	var ends: Dictionary=line_ends.get(line.id,{})
	line_ends[line.id]=ends
	junction_switches[joint]=[c+"_"+tag+"STEM",c+"_"+tag+"LEAD"]
	if bool(spec.get("single",false)):
		ends["start" if start else "end"]={M=point_node}
		return
	var inward: float=100.0 if start else -100.0
	_node(w,c+"_"+tag+"D",at+inward,float(spec.get("down_lateral",-LOOP_SPACING)))
	_node(w,c+"_"+tag+"U",at+inward,float(spec.get("up_lateral",0.0)))
	for lane in ["D","U"]:
		var far: String=c+"_"+tag+lane
		_edge(w,c+"_"+tag+"TURN_"+lane,point_node if start else far,far if start else point_node,60 if lane=="D" else 80,1 if lane=="D" else -1)
	ends["start" if start else "end"]={D=c+"_"+tag+"D",U=c+"_"+tag+"U"}
	crossover_switches[point_node]=[c+"_"+tag+"LEAD",c+"_"+tag+"TURN_U",c+"_"+tag+"TURN_D"]

## Edge between a junction point (second line) and a coast node, in coast chainage.
func _edge_between_alias(w: RailWorld, id: String, point_node: String, coast_node: String, speed: float) -> void:
	if w.graph.nodes[point_node].alias.s<=w.graph.nodes[coast_node].chainage:_edge(w,id,point_node,coast_node,speed)
	else:_edge(w,id,coast_node,point_node,speed)

## Junctions on plain line (`plain: true`, C:\w\shared\builder-notes.md): host
## section key "a|b|line" -> {D: [[s, node]], U: [...], both: {D: [[from, to]], U: [...]}}.
var plain_marks := {}
## Turnout node of a plain junction -> {lead, out}: the lead is the reverse road,
## the host track on the side the line leaves towards (`out` along the host) the
## normal road, the other the trunk.
var plain_switches := {}

static func _section_key(section: Dictionary) -> String:
	return "%s|%s|%s" % [section.a,section.b,str(section.get("line",""))]

## A junction on plain line between two stations of the host line: the turnout
## (`turnout_s` on `lane`) and, if given, the real crossover between the host's
## lanes stand at their mapped places; the host section's lanes are cut there and
## built by _marked_lane. The joining line is single from the lead's far end
## (`other_s`, `other_lateral`, where its alignment starts or ends). `station`
## names the nodes and is the joining line's section end.
func _plain_junction(w: RailWorld, spec: Dictionary, line: Dictionary) -> void:
	var st: Dictionary=by_code[spec.station]
	var c: String=st.code
	var tag: String=str(spec.tag)
	var host: String=str(spec.get("host",st.get("line","")))
	# A single line leaving at a halt is received there (dispatch_planner._exit_station).
	if st.through_halt:st.plain_junction=true
	var base: float=float(spec.get("host_base",0.0))
	var turnout: float=base+float(spec.turnout_s)
	var section:={}
	for candidate: Dictionary in data.sections:
		if str(candidate.get("line",""))!=host or int(candidate.tracks)!=2:continue
		if float(by_code[candidate.a].s)<turnout and float(by_code[candidate.b].s)>turnout:section=candidate
	if section.is_empty():
		push_error("Plain junction %s at %.1f is not on a double section of its line" % [tag,turnout]);return
	if not bool(spec.get("single",false)):push_error("Plain junction %s: only single leads are built" % tag)
	var key:=_section_key(section)
	if not plain_marks.has(key):plain_marks[key]={D=[],U=[],both={D=[],U=[]}}
	var marks: Dictionary=plain_marks[key]
	var lateral:={D=float(section.get("down_offset",0.0)),U=float(section.get("up_offset",section.parallel_offset))}
	var joint: String=c+"_"+tag+"J"
	_node(w,joint,turnout,lateral[str(spec.lane)])
	marks[str(spec.lane)].append([turnout,joint])
	if spec.has("crossover"):
		var x: Dictionary=spec.crossover
		var a: String=c+"_"+tag+"X0";var b: String=c+"_"+tag+"X1"
		_node(w,a,base+float(x.s),lateral[str(x.lane)])
		_node(w,b,base+float(x.to_s),lateral[str(x.to_lane)])
		marks[str(x.lane)].append([base+float(x.s),a]);marks[str(x.to_lane)].append([base+float(x.to_s),b])
		var diagonal: String=c+"_"+tag+"XOVER"
		_edge_between(w,diagonal,a,b,30)
		crossover_diagonals.append([a,b,diagonal])
	for piece: Dictionary in spec.get("both_ways",[]):
		marks.both[str(piece.lane)].append([base+float(piece.from),base+float(piece.to)])
	var start: bool=str(spec.end)=="start"
	var point_node: String=c+"_"+tag+"S"
	_node(w,point_node,float(line.base)+(0.0 if start else float(line.length)),0)
	w.graph.nodes[point_node].alias={s=float(spec.other_s),lateral=float(spec.other_lateral)}
	_edge_between_alias(w,c+"_"+tag+"LEAD",point_node,joint,float(spec.get("lead_kmh",60.0)))
	plain_switches[joint]={lead=c+"_"+tag+"LEAD",out=-1.0 if str(spec.throat)=="L" else 1.0}
	var ends: Dictionary=line_ends.get(line.id,{})
	line_ends[line.id]=ends
	ends["start" if start else "end"]={M=point_node,plain=true}

## A line's track that runs straight into a station's fan node (`anchor: "road"`:
## D cabin takes the Ernakulam chord's two tracks so): a lead from the line's end
## (`other_s`, `other_lateral` on the station's line, `stem` short of the fan) to
## the fan node of `throat` + `lane`, which becomes a turnout.
func _road_junction(w: RailWorld, spec: Dictionary, line: Dictionary) -> void:
	var c: String=by_code[spec.station].code
	var tag: String=str(spec.tag)
	var start: bool=str(spec.end)=="start"
	var point_node: String=c+"_"+tag+"S"
	_node(w,point_node,float(line.base)+(0.0 if start else float(line.length)),0)
	w.graph.nodes[point_node].alias={s=float(spec.other_s),lateral=float(spec.other_lateral)}
	var lead: String=c+"_"+tag+"LEAD"
	var fan_node: String=c+"_"+str(spec.throat)+str(spec.lane)
	if spec.has("profile"):
		# The lead follows the mapped track's lateral ([s, lateral], host-local s; D cabin's).
		var host_base: float=float(spec.get("host_base",0.0))
		var profile: Array=spec.profile.map(func(k):return [float(k[0])+host_base,float(k[1])])
		var pair:=_pair_s(w,point_node,fan_node)
		if pair[0]<=pair[1]:_edge(w,lead,point_node,fan_node,float(spec.get("lead_kmh",60.0)),0,INF,pair+[profile])
		else:_edge(w,lead,fan_node,point_node,float(spec.get("lead_kmh",60.0)),0,INF,[pair[1],pair[0],pair[3],pair[2],profile])
		w.graph.edges[lead].profile=profile
	else:_edge_between_alias(w,lead,point_node,fan_node,float(spec.get("lead_kmh",60.0)))
	var ends: Dictionary=line_ends.get(line.id,{})
	line_ends[line.id]=ends
	ends["start" if start else "end"]={M=point_node}

## The lanes of a host section cut at plain junctions' nodes, in chainage order.
func _lane_marks(section: Dictionary, lane: String) -> Array:
	if plain_marks.is_empty():return []
	var marks: Array=plain_marks.get(_section_key(section),{}).get(lane,[]).duplicate()
	marks.sort_custom(func(p,q):return float(p[0])<float(q[0]))
	return marks

## A lane of a double section cut at plain-junction nodes. Each run between two
## cuts is blocked as a lane is (about 1 km blocks); the block leading into a
## junction node carries a controlled signal (-H); runs between two junction
## nodes have none, and `both_ways` runs are worked both ways; a short run out of
## a junction into the section's end station carries no signal (the junction's
## route runs on). The rest as _section.
func _marked_lane(w: RailWorld, section: Dictionary, lane: String, start: String, end: String, marks: Array, speed: float) -> void:
	var a: Dictionary=by_code[section.a];var b: Dictionary=by_code[section.b]
	var both: Array=plain_marks[_section_key(section)].both[lane]
	var direction:=1 if lane=="D" else -1
	var offset: float=section.get("down_offset",0) if lane=="D" else section.get("up_offset",section.parallel_offset)
	var nodes:=[start]
	var is_mark:={}
	for m: Array in marks:
		nodes.append(m[1]);is_mark[m[1]]=true
	nodes.append(end)
	var block:=0
	for k in nodes.size()-1:
		var from: String=nodes[k];var to: String=nodes[k+1]
		var sa: float=w.graph.nodes[from].chainage;var sb: float=w.graph.nodes[to].chainage
		var mid:=(sa+sb)*.5
		var two_way:=both.any(func(r):return mid>minf(r[0],r[1]) and mid<maxf(r[0],r[1]))
		var entry: String=from if direction==1 else to
		var exit: String=to if direction==1 else from
		if two_way or (is_mark.has(entry) and is_mark.has(exit)):
			_plain(w,"%s_%s_%s%d" % [a.code,b.code,lane,block],from,to,speed,0 if two_way else direction,lane)
			block+=1
			continue
		var blocks:=maxi(1,ceili((sb-sa)/1000))
		var previous:=from
		for p in blocks:
			var node: String=to if p==blocks-1 else "%s_%s_%d_%s" % [a.code,b.code,block,lane]
			if node!=to:_node(w,node,lerpf(sa,sb,(p+1)/float(blocks)),offset)
			var id:="%s_%s_%s%d" % [a.code,b.code,lane,block]
			block+=1
			_plain(w,id,previous,node,speed,direction,lane)
			previous=node
			var at_exit: bool=(p==blocks-1) if direction==1 else (p==0)
			if at_exit and is_mark.has(exit):
				w.add_signal(id+"-H",id,direction,60)
			elif at_exit and is_mark.has(entry) and sb-sa<150.0:
				continue
			elif not at_exit or (b if direction==1 else a).through_halt:
				w.add_signal(id+"-A",id,direction,60)
				w.automatic_signals.append(id+"-A")
			else:w.add_signal(id+"-H",id,direction,60)

## After the sections exist: the stem is the trunk, the coast line the normal
## road and the lead to the second line the reverse road.
func _register_junctions(w: RailWorld) -> void:
	for node: String in junction_switches:
		var legs: Array=junction_switches[node]
		var onward: String=""
		for eid: String in w.graph.nodes[node].edges:
			if eid not in legs:onward=eid
		crossover_switches[node]=[legs[0],onward,legs[1]]
	for node: String in plain_switches:
		var p: Dictionary=plain_switches[node]
		var trunk:="";var normal:=""
		for eid: String in w.graph.nodes[node].edges:
			if eid==p.lead:continue
			var e: Dictionary=w.graph.edges[eid]
			var other: String=e.b if e.a==node else e.a
			if signf(_along(w,other,node)-w.graph.nodes[node].chainage)==float(p.out):normal=eid
			else:trunk=eid
		crossover_switches[node]=[trunk,normal,p.lead]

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

## A further line may keep its halts as halts (`capacity_loops: false`, the
## Nilambur branch's single-track halts).
func _line_capacity_loops(st: Dictionary) -> bool:
	if not st.has("line") or not lines_by_id.has(st.line):return true
	return bool(lines_by_id[st.line].get("capacity_loops",true))

## What a railway with further lines adds to a station: a fan distance of its
## own at one end (`yard_half_R`/`yard_half_L`), crossovers at named ends only
## (`crossovers`), and its stabling rules from an override.
func _further_station(st: Dictionary, op: Dictionary) -> void:
	for end in ["L","R"]:
		if op.has("yard_half_"+end):
			if not st.has("half"):st.half={}
			st.half[end]=float(op["yard_half_"+end])
	if op.has("crossovers"):st.crossover_ends=op.crossovers.map(func(e):return str(e))
	if op.has("building_side"):st.building_side=int(op.building_side)
	if op.has("junction_throat"):st.junction_throat=op.junction_throat
	# A lane whose roads stand on another axis (`lane_axis`: Walayar's Down roads on
	# line B's split axis): its station point there, and the lane's offsets are
	# taken from `ref` (the lane's main road).
	if op.has("lane_axis"):
		st.lane_axis={}
		for lane: String in op.lane_axis:
			var spec: Dictionary=op.lane_axis[lane]
			st.lane_axis[lane]={s=400000.0*int(spec.slot)+float(spec.s),ref=float(spec.ref)}
	# The lead from a single end's fan to the single line (default 200 m).
	for end in ["L","R"]:
		if op.has("single_lead_"+end):
			if not st.has("lead"):st.lead={}
			st.lead[end]=float(op["single_lead_"+end])
	if op.has("single_lanes"):st.single_lanes=op.single_lanes.map(func(e):return str(e))
	if depot_rules.has(st.code):
		var rule: Dictionary=depot_rules[st.code]
		if not rule.no_depot.is_empty():st.no_depot=st.get("no_depot",[])+rule.no_depot
		if not rule.setback.is_empty():
			if not st.has("depot_setback"):st.depot_setback={}
			st.depot_setback.merge(rule.setback,true)

## The fan distance from the station point at one end.
func _half(st: Dictionary, end: String) -> float:
	return float(st.get("half",{}).get(end,st.yard_half))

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
	if lines_by_id.is_empty():return SINGLE_LINE_SPEED if _on_single_line(index) else DOUBLE_LINE_SPEED
	return _line_speed(str(data.stations[index].get("line","")),1 if _on_single_line(index) else 2)

## Line speed of a line (km/h): the sectional speed, or a further line's own
## `line_speed`/`line_speed_kmh` where that is lower (Palakkad 110, Nilambur 85).
func _line_speed(line: String, tracks: int) -> float:
	var speed: float=SINGLE_LINE_SPEED if tracks==1 else DOUBLE_LINE_SPEED
	if lines_by_id.has(line) and float(lines_by_id[line].get("line_speed",0.0))>0.0:speed=minf(speed,float(lines_by_id[line].line_speed))
	return speed

## A section's line speed: its own `line_speed` if it has one, else its line's.
func _section_speed(section: Dictionary) -> float:
	var speed: float=_line_speed(str(section.get("line","")),int(section.tracks))
	if section.has("line_speed"):speed=minf(speed,float(section.line_speed))
	return speed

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
	if not extras.is_empty():key += "+" + str(merged().paths)
	if _curves.has(key):return _curves[key]
	var runs := []
	var extents := [[0.0, distance[line_start-1] if line_start>0 else distance[-1]]]
	if not axis_ranges.is_empty():
		# Every further axis on its own, in slot order (Kottayam's as before).
		var slots: Array=axis_ranges.keys();slots.sort()
		for k: int in slots:
			if k==0:continue
			extents.append([LINE_BASE if k==1 else distance[axis_ranges[k][0]], distance[axis_ranges[k][1]]])
	elif line_start>0:extents.append([LINE_BASE, distance[-1]])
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
		for z in line_zones:
			if (z.lane == "" or z.lane == lane) and z.from < hi and z.to > lo:limit = minf(limit, z.limit)
	return limit

## Plain-line block from node `from` to node `to`, split into pieces where a
## curve or work site needs a lower limit. The piece carrying the block signal
## (exit end in `direction`; both ends for the single line) keeps the block id.
## Returns the piece ids in chainage order.
func _plain(w: RailWorld, base: String, from: String, to: String, line: float, direction: int, lane: String, profile: Array = []) -> Array:
	var pair := _pair_s(w, from, to)
	var sa: float = pair[0]; var sb: float = pair[1]
	var parent := [sa, sb, pair[2], pair[3]]
	if not profile.is_empty():parent.append(profile)
	var cuts := [sa, sb]
	var zones: Array = curve_zones() + WORKS.filter(func(z):return z.lane == lane)
	if not line_zones.is_empty() or not timed_zones.is_empty():
		zones = zones + (line_zones + timed_zones).filter(func(z):return z.lane == "" or z.lane == lane)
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
		if not last:_node(w, node, pieces[i][1], lerpf(parent[2], parent[3], smoothstep(sa, sb, pieces[i][1])) if profile.is_empty() else _profile_at(profile, pieces[i][1]))
		var keeps: bool = (i == 0) if direction == -1 else last
		var id: String = base if keeps else "%s_C%d" % [base, i]
		_edge(w, id, previous, node, pieces[i][2], direction, INF, parent)
		var works := ""
		for z in WORKS:
			if z.lane == lane and z.from < pieces[i][1] and z.to > pieces[i][0] and is_equal_approx(z.limit, pieces[i][2]):works = z.work
		w.graph.edges[id].restriction = ("works:" + works) if not works.is_empty() else ("curve" if pieces[i][2] < line else "")
		if not timed_zones.is_empty():plain_lanes[id] = lane
		ids.append(id)
		previous = node
	return ids

## A lateral profile's value at s ([[s, lateral], ...], s rising; flat beyond its ends).
static func _profile_at(profile: Array, s: float) -> float:
	if s<=float(profile[0][0]):return float(profile[0][1])
	for k in range(1,profile.size()):
		if s<=float(profile[k][0]):return lerpf(float(profile[k-1][1]),float(profile[k][1]),(s-float(profile[k-1][0]))/(float(profile[k][0])-float(profile[k-1][0])))
	return float(profile[-1][1])

func _edge_between(w: RailWorld, id: String, a: String, b: String, speed: float) -> void:
	if w.graph.nodes[a].chainage<=w.graph.nodes[b].chainage:_edge(w,id,a,b,speed)
	else:_edge(w,id,b,a,speed)

func _section(w: RailWorld, section: Dictionary, _index: int) -> void:
	var a: Dictionary = by_code[section.a]
	var b: Dictionary = by_code[section.b]
	var lined: bool = section.has("line")
	if section.tracks==1:
		# A junction on the single line at a station's end (lane "M", Shoranur's
		# Palakkad leg) moves the section's start beyond it.
		var start: String=_outer(a,"R","M")
		var end: String=_outer(b,"L","M")
		# A further line that leaves a station on another line as a single line
		# begins at its junction point (_junction).
		var joined_a: bool=lined and str(a.get("line",""))!=str(section.line)
		var joined_b: bool=lined and str(b.get("line",""))!=str(section.line)
		if joined_a:start=line_ends[section.line].start.M
		if joined_b:end=line_ends[section.line].end.M
		if a.get("line_depot","")=="R" and not joined_a:start=_line_depot(w,a,start)
		var speed: float=_section_speed(section)
		if not joined_a:start=_depot_exit(w,a,start,1,"M",speed)
		if not joined_b:end=_depot_exit(w,b,end,-1,"M",speed)
		var ends_s:=_pair_s(w,start,end)
		var sa: float=ends_s[0]
		var sb: float=ends_s[1]
		var blocks:=maxi(1,ceili((sb-sa)/1000))
		var previous:=start
		# One track of a double line laid on its own axis (`one_way`, the Ernakulam
		# chord's): worked one way only, not a single line to the dispatcher.
		var one_way: int=int(section.get("one_way",0))
		var prefix: String=str(section.get("edge_prefix","%s_%s" % [a.code,b.code]))
		# The block into a junction on plain line is a home even beside a halt.
		var plain_a: bool=joined_a and bool(line_ends[section.line].start.get("plain",false))
		var plain_b: bool=joined_b and bool(line_ends[section.line].end.get("plain",false))
		for block in blocks:
			var node: String=end if block==blocks-1 else "%s_M%d" % [prefix,block]
			if node!=end:_node(w,node,lerpf(sa,sb,(block+1)/float(blocks)),0)
			var id: String="%s_M%d" % [prefix,block]
			var pieces:=_plain(w,id,previous,node,speed,one_way,"M")
			for direction in [1,-1]:
				if one_way!=0 and direction!=one_way:continue
				var destination: Dictionary=b if direction==1 else a
				var automatic: bool=(block<blocks-1 if direction==1 else block>0) or (destination.through_halt and not (plain_b if direction==1 else plain_a))
				var sid:=id+("-S" if direction==1 else "-N")+("A" if automatic else "H")
				w.add_signal(sid,pieces[-1] if direction==1 else pieces[0],direction,60)
				if automatic:w.automatic_signals.append(sid)
			previous=node
		return
	var speed: float=_section_speed(section)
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
			if str(a.get("line",""))!=str(section.line):start=line_ends[section.line].start[lane]
			if str(b.get("line",""))!=str(section.line):end=line_ends[section.line].end[lane]
		else:
			var lane_offset: float=section.get("down_offset",0) if lane=="D" else section.get("up_offset",section.parallel_offset)
			start=_depot_exit(w,a,start,1,lane,speed,lane_offset)
			# The join keeps the throat exactly as it stood behind the old portal.
			end=_depot_exit(w,b,end,-1,stem,80.0 if joins else speed,INF if joins else lane_offset)
		var split:=_split_of(section,lane)
		if not split.is_empty():
			_split_lane(w,section,lane,start,end,split)
			continue
		var marks:=_lane_marks(section,lane)
		if not marks.is_empty():
			_marked_lane(w,section,lane,start,end,marks,speed)
			continue
		var ends_s:=_pair_s(w,start,end)
		var sa: float = ends_s[0]
		var sb: float = ends_s[1]
		var blocks := maxi(1,ceili((sb-sa)/1000))
		var previous := start
		for block in blocks:
			var node := end if block==blocks-1 else "%s_%s_%d_%s" % [a.code,b.code,block,lane]
			if node!=end: _node(w,node,lerpf(sa,sb,(block+1)/float(blocks)),(section.get("down_offset",0) if not section.has("down_profile") else _profile_at(section.down_profile,lerpf(sa,sb,(block+1)/float(blocks)))) if lane=="D" else section.get("up_offset",section.parallel_offset))
			var id := "%s_%s_%s%d" % [a.code,b.code,lane,block]
			var direction := 1 if lane=="D" else -1
			_plain(w,id,previous,node,speed,direction,lane,section.get("down_profile",[]) if lane=="D" else [])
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

## The split of a further line's section for one lane (docs/rest-of-map.md), or {}.
func _split_of(section: Dictionary, lane: String) -> Dictionary:
	if extras.is_empty() or not section.has("line"):return {}
	for line: Dictionary in extras:
		if line.id!=section.line:continue
		for split: Dictionary in line.splits:
			if split.a==section.a and split.b==section.b and split.lane==lane:return split
	return {}

## One lane of a double section on its own alignment and axis between where it
## leaves the line (diverge) and rejoins it (converge): to the dispatcher still
## one track of an ordinary double line, its blocks run one way. The pieces from
## the station throats to those points follow the line's own alignment.
func _split_lane(w: RailWorld, section: Dictionary, lane: String, start: String, end: String, split: Dictionary) -> void:
	var a: Dictionary=by_code[section.a];var b: Dictionary=by_code[section.b]
	var lateral: float=float(section.get("down_offset",0)) if lane=="D" else float(section.get("up_offset",section.parallel_offset))
	# A split that runs through a station's roads on its own axis (Walayar): it
	# begins at that station's far fan (`station_start`, aliased onto this axis'
	# start) or ends at its near fan (`station_end`, the roads on this axis).
	var at_a: bool=str(split.get("station_start",""))==a.code
	var at_b: bool=str(split.get("station_end",""))==b.code
	var leave: String="%s_%s_%sSPLIT0" % [a.code,b.code,lane]
	var rejoin: String="%s_%s_%sSPLIT1" % [a.code,b.code,lane]
	if at_a:
		leave=start
		w.graph.nodes[start].alias={s=float(split.base),lateral=0.0}
	else:
		_node(w,leave,float(split.base),0.0)
		w.graph.nodes[leave].alias={s=float(split.diverge),lateral=lateral}
	if at_b:rejoin=end
	else:
		_node(w,rejoin,float(split.base)+float(split.length),0.0)
		w.graph.nodes[rejoin].alias={s=float(split.converge),lateral=lateral}
	var direction := 1 if lane=="D" else -1
	var chain:=[] if at_a else [[start,leave]]
	var sa: float=float(split.base);var sb: float=sa+float(split.length)
	if at_b:sb=w.graph.nodes[end].chainage
	var blocks:=maxi(1,ceili((sb-sa)/1000))
	var previous:=leave
	for block in blocks:
		var node: String=rejoin if block==blocks-1 else "%s_%s_%sS%d" % [a.code,b.code,lane,block]
		if node!=rejoin:_node(w,node,lerpf(sa,sb,(block+1)/float(blocks)),0.0)
		chain.append([previous,node]);previous=node
	if not at_b:chain.append([rejoin,end])
	for k in chain.size():
		var id := "%s_%s_%s%d" % [a.code,b.code,lane,k]
		if (k==0 and not at_a) or (k==chain.size()-1 and not at_b):
			_edge(w,id,chain[k][0],chain[k][1],_section_speed(section),direction)
			w.graph.edges[id].restriction=""
		else:_plain(w,id,chain[k][0],chain[k][1],_section_speed(section),direction,lane)
		var destination: Dictionary=b if direction==1 else a
		if (direction==1 and k<chain.size()-1) or (direction==-1 and k>0) or destination.through_halt:
			w.add_signal(id+"-A",id,direction,60)
			w.automatic_signals.append(id+"-A")
		else:w.add_signal(id+"-H",id,direction,60)

## The far end of a further line that does not end at a junction: as at the
## coast line's ends, buffers beyond the station throat (with a depot when the
## line file asks for one), or with a boundary network a portal.
func _terminus(w: RailWorld, line: Dictionary, boundary_network: bool) -> void:
	if line.terminus_at.is_empty():return
	var at_start: bool=line.terminus_at=="start"
	var st: Dictionary=by_code[line.codes[0] if at_start else line.codes[-1]]
	var portal: bool=str(line.terminus.get("kind","buffer"))=="portal" and boundary_network
	# Rakes that end here stand on its roads (depot_workings.gd; Guruvayur).
	if bool(line.terminus.get("stable_in_place",false)):st.stable_in_place=true
	for lane in ["D","U"]:
		var station_node: String=_outer(st,"L" if at_start else "R",lane)
		station_node=_depot_exit(w,st,station_node,-1 if at_start else 1,lane,80 if portal else 30)
		if portal:
			_boundary(w,st,station_node,at_start,lane)
			continue
		var buffer: String=st.code+"_BUFFER_"+lane
		# `buffer_m`: the mapped buffer stops (Guruvayur's, 54 m beyond its fan).
		var beyond: float=float(line.terminus.get("buffer_m",300.0))
		_node(w,buffer,w.graph.nodes[station_node].chainage+(-beyond if at_start else beyond),st.operating_roads[0 if lane=="D" else 1].offset)
		_edge(w,st.code+"_END_"+lane,buffer if at_start else station_node,station_node if at_start else buffer,30)

func _single_line_groups(w: RailWorld) -> void:
	var group:=""
	var used:={}
	for i in data.sections.size():
		if data.sections[i].tracks!=1 or int(data.sections[i].get("one_way",0))!=0:
			group=""
			continue
		var st: Dictionary=by_code[data.sections[i].a]
		var following: Dictionary=by_code[data.sections[i].b]
		# A section of another line than the one before starts its own group (the
		# Guruvayur branch, named at the halt Punkunnam, follows the Nilambur branch).
		var other_line: bool=i>0 and str(data.sections[i].get("line",""))!=str(data.sections[i-1].get("line",""))
		if group.is_empty() or not st.through_halt or other_line:
			group=st.code+"_single"
			# Several single lines leave one station (Shoranur's two legs and the
			# Nilambur branch): each its own group.
			if not extras.is_empty() and used.has(group):group=st.code+"_"+following.code+"_single"
			used[group]=true
		var prefix: String=st.code+"_"+following.code+"_M"
		for eid in w.graph.edges:
			if eid.begins_with(prefix):w.single_line_sections[eid]=group
		# A depot access off a single line stays in the line's group: a move into or
		# out of the depot then waits for the line like any train, at the lowest
		# priority. Taking it out (tried 2 Dec 2026) let rakes coming out of
		# Thiruvananthapuram Central's south depot hold up departures to Nemom.
		for lead in [st.code+"_DEPOT_RM_ACCESS",following.code+"_DEPOT_LM_ACCESS"]:
			if w.graph.edges.has(lead):w.single_line_sections[lead]=group
		# Not a halt on another line where this line's junction is (Punkunnam's road).
		if st.through_halt and str(st.get("line",""))==str(data.sections[i].get("line","")):w.single_line_sections[st.platform_tracks[0]]=group

## A mapped yard (a line file's `yards`, docs/rest-of-map.md "Mapped yards";
## Ernakulam Jn's, docs/ernakulam-chord.md): stabling roads on their mapped tracks,
## hung off a running edge that is cut for its turnout (`cut`: {edge, s, piece};
## the piece at the edge's b end keeps its id, the other is `piece`). `nodes`:
## name -> [x, y, z, s, lateral] (s on the axis of slot `slot`, default 1); `edges`:
## {id, a, b, points (a to b, ends included), kmh, road?}, every one from the far
## end (a) to the near (b), so that each road is entered running -1 (towards a)
## and its gates are switches whose trunk faces the station. Roads are depots of
## `station`, group `group` (ids `<station>_DEPOT_<group>_ROAD_<n>`); `turn`: rakes
## may change ends at their platform to reach them (sim/yard_turn.gd).
func _yard(w: RailWorld, y: Dictionary) -> void:
	var c: String=str(y.station)
	var key: String=c+"_DEPOT_"+str(y.group)
	var base: float=LINE_BASE*float(y.get("slot",1))
	var names:={}
	if y.has("cut"):
		names.J=key+"_J"
		_cut_edge(w,str(y.cut.edge),names.J,float(y.cut.s),str(y.cut.piece))
	for n: String in y.nodes:
		var p: Array=y.nodes[n]
		names[n]=key+"_"+n
		w.graph.add_metric_node(names[n],[float(p[0]),float(p[1]),float(p[2])])
		w.graph.nodes[names[n]].chainage=base+float(p[3])
		w.graph.nodes[names[n]].lateral=float(p[4])
	var roads:=[]
	for e: Dictionary in y.edges:
		var id: String=key+"_"+str(e.id)
		var pts: Array=e.points
		w.graph.add_metric_edge(id,names[e.a],names[e.b],pts.slice(1,pts.size()-1),float(e.kmh)/3.6,0)
		var na: Dictionary=w.graph.nodes[names[e.a]];var nb: Dictionary=w.graph.nodes[names[e.b]]
		w.graph.edges[id].chainage_start=na.chainage;w.graph.edges[id].chainage_end=nb.chainage
		w.graph.edges[id].lateral=(float(na.lateral)+float(nb.lateral))*.5 if absf(float(na.chainage)-float(nb.chainage))<LINE_BASE*.5 else float(na.lateral)
		if not bool(e.get("road",false)):continue
		roads.append(id)
		w.depots[id]={name="%s · road %d" % [str(y.name),roads.size()],direction=-1,station=c,mapped=true}
		w.graph.edges[id].depot=true
	if bool(y.get("turn",false)):
		if not w.scenery.has("turn_yards"):w.scenery.turn_yards={}
		w.scenery.turn_yards[c]=w.scenery.turn_yards.get(c,[])+roads

## Cuts edge `id` at chainage s (on the edge's own transition, as _edge lays it)
## with a new node: the piece at the edge's b end keeps the id, the other is
## `piece`. Same limit and direction.
func _cut_edge(w: RailWorld, id: String, node: String, s: float, piece: String) -> void:
	var e: Dictionary=w.graph.edges[id]
	var a: String=e.a;var b: String=e.b
	var pair:=_pair_s(w,a,b)
	var profile: Array=e.get("profile",[])
	_node(w,node,s,lerpf(pair[2],pair[3],smoothstep(pair[0],pair[1],s)) if profile.is_empty() else _profile_at(profile,s))
	var speed: float=float(e.speed_limit)*3.6;var dir: int=int(e.allowed_dir)
	w.graph.nodes[a].edges.erase(id);w.graph.nodes[b].edges.erase(id);w.graph.edges.erase(id)
	var parent: Array=pair if profile.is_empty() else pair+[profile]
	_edge(w,piece,a,node,speed,dir,INF,parent)
	_edge(w,id,node,b,speed,dir,INF,parent)
	if not profile.is_empty():
		w.graph.edges[piece].profile=profile;w.graph.edges[id].profile=profile

## Links a line file adds once every track exists (`links`, docs/rest-of-map.md;
## D cabin's west end): `cut` an edge at s (on the axis of `slot`) with a new node,
## an `edge` between two nodes, or a `crossover` (a diagonal whose ends become
## crossover switches).
func _links(w: RailWorld) -> void:
	for k: Dictionary in links:
		if k.has("cut"):_cut_edge(w,str(k.cut),str(k.node),LINE_BASE*float(k.get("slot",0))+float(k.s),str(k.piece))
		elif k.has("crossover"):
			_edge_between(w,str(k.crossover),str(k.a),str(k.b),float(k.get("kmh",30.0)))
			crossover_diagonals.append([str(k.a),str(k.b),str(k.crossover)])
		elif k.has("edge"):_edge_between(w,str(k.edge),str(k.a),str(k.b),float(k.get("kmh",30.0)))

func _depot_exit(w: RailWorld, st: Dictionary, start: String, dir: int, lane: String, through_speed: float, lane_offset: float=INF) -> String:
	if st.code not in depot_stations:return start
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
