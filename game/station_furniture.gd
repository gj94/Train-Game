extends RefCounted
## Platform furniture for the geographic route: hanging platform-number boards
## and coach-position indicators under the shelters, tea stalls and drinking
## water booths, and benches and paired bins along the open platform between
## the lamp posts. One vertex-coloured batch ("furniture"); alpha < 1 marks
## faces that light up at night. Island platforms are furnished once.
const Lighting := preload("res://game/station_lighting.gd")
const BLUE := Color(.07,.21,.44)
const DARK := Color(.07,.075,.08)
const STEEL := Color(.55,.57,.56)
const BENCH := Color(.16,.33,.47)
const GREEN_BIN := Color(.10,.42,.20)
const BLUE_BIN := Color(.10,.27,.58)
const STALL := Color(.58,.16,.10)
const CREAM := Color(.86,.80,.64)
const AMBER_LIT := Color(1.0,.52,.08,0.0)
const WARM_LIT := Color(1.0,.80,.52,0.0)

## `face` is a drawn face (station_platform_bands.faces): its platform_width is
## the drawn width; stalls and booths still go by the data's own width. On an
## island the open-platform benches stand back to back down the middle.
static func draw(batch,root: Node3D,graph: TrackGraph,station: Dictionary,face: Dictionary,origin: Vector3,placed: Dictionary) -> void:
	var Bands:=preload("res://game/station_platform_bands.gd")
	if face.has("nominal_width") and not Bands.usable(face):return
	var road: String=face.edge
	var side: float=face.platform_side
	var width: float=face.platform_width
	var nominal: float=face.get("nominal_width",width)
	var island: bool=face.get("island",false)
	var length: float=graph.edges[road].length
	var mid:=length*.5
	var half:=48.0 if station.get("through_halt",false) else 180.0
	if station.code=="VRLR":half=0.0
	var span:=_span(length)
	var number: int=station.platform_tracks.find(road)+1
	var major: bool=station.get("major",false)
	var bridge:=func(s: float)->bool:return preload("res://game/station_platform_civil.gd").near_bridge(graph,station,road,s,-20,32)
	var frame:=func(s: float,across: float)->Dictionary:
		var f:=graph.tangent(road,s,1)
		var right:=f.cross(Vector3.UP)
		var centre: Vector3=graph.position_relative(road,s,origin)+right*side*(2.02+width*.5+across)+Vector3.UP*1.26
		return {p=centre,f=f,right=right,basis=Basis.looking_at(f)}
	var claim:=func(p: Vector3,radius: float)->bool:
		var key:=Vector3i(roundi(p.x/radius),roundi(p.y),roundi(p.z/radius))
		if placed.has(key):return false
		placed[key]=true;return true
	if half>0:
		# Hanging platform-number boards, perpendicular to the track.
		var boards:=[mid] if half<60 else [mid-half+30,mid,mid+half-30]
		for s in boards:
			if bridge.call(s):continue
			var at: Dictionary=frame.call(s,0.0)
			_number_board(batch,root,at,number,side)
		if major:
			# Coach position indicators along the platform edge, between fittings.
			for s in range(ceili(mid-half+12),floori(mid+half-12),24):
				if bridge.call(s):continue
				var at: Dictionary=frame.call(s,width*.5-1.0)
				_coach_indicator(batch,at)
		if nominal>=5.2:
			var at: Dictionary=frame.call(mid+half*.42,0.0)
			if claim.call(at.p,6.0) and not bridge.call(mid+half*.42):_tea_stall(batch,at)
		if nominal>=4.2:
			var at: Dictionary=frame.call(mid-half*.46,0.0)
			if claim.call(at.p,6.0) and not bridge.call(mid-half*.46):_water_booth(batch,at)
	# Benches and bins between lamp posts on the open platform.
	var posts:=Lighting.post_positions(span,mid,half)
	var bench_across:=bench_lateral(face)-2.02-width*.5
	for k in range(posts.size()-1):
		if k%2==1:continue
		var s: float=(posts[k]+posts[k+1])*.5
		if posts[k+1]-posts[k]>40 or bridge.call(s):continue
		var at: Dictionary=frame.call(s,bench_across)
		# Back-to-back island benches are two benches, a hand's width apart.
		if not island and not claim.call(at.p,4.0):continue
		if island:
			# Backrest towards the midline, seat facing this face's track.
			at.basis=Basis.looking_at(at.f*side)
		_bench(batch,at)
		if k%4==0:
			var bins: Dictionary=frame.call(s+2.4,bench_across)
			if island:bins.basis=at.basis
			_bins(batch,bins)

## Bench centre, metres out from the track centre: the middle of a face, or on
## an island just in from the midline, back to back with the other face's.
static func bench_lateral(face: Dictionary) -> float:
	var width: float=face.platform_width
	return 2.02+(width-.45 if face.get("island",false) else width*.5)

## Same span rule as berth_clearance.platform_span (no world needed here).
static func _span(length: float) -> Vector2:
	var midpoint:=length*.5
	var half:=maxf(0,minf(320,midpoint-200))
	return Vector2(midpoint-half,midpoint+half)

static func _number_board(batch,root: Node3D,at: Dictionary,number: int,side: float) -> void:
	var b: Basis=at.basis
	# Hang just under the shelter roof (5.04 m above the platform).
	var top: Vector3=at.p+Vector3.UP*4.56
	for x in [-.38,.38]:batch.box("furniture",top+b.x*x+Vector3.UP*.24,Vector3(.025,.48,.025),DARK,b)
	var centre:=top-Vector3.UP*.15
	batch.box("furniture",centre,Vector3(1.0,.62,.07),BLUE,b)
	for z in [-1,1]:
		batch.box("furniture",centre+b.z*z*.036,Vector3(.92,.54,.005),Color(.10,.28,.58,.55),b)
		var label:=Label3D.new()
		label.text=str(number);label.font_size=96;label.pixel_size=.0042
		label.modulate=Color(.97,.96,.9);label.outline_size=0
		label.position=centre+b.z*z*.045
		label.basis=b*Basis(Vector3.UP,0.0 if z>0 else PI)
		label.visibility_range_end=160;label.visibility_range_end_margin=20
		label.shaded=false
		root.add_child(label)

static func _coach_indicator(batch,at: Dictionary) -> void:
	var b: Basis=at.basis
	var centre: Vector3=at.p+Vector3.UP*3.05
	for x in [-.42,.42]:batch.box("furniture",centre+b.x*x+Vector3.UP*.95,Vector3(.02,1.6,.02),DARK,b)
	batch.box("furniture",centre,Vector3(1.05,.34,.12),DARK,b)
	for z in [-1,1]:
		# Two amber digit blocks per face, like the LED "coach no." displays.
		for x in [-.2,.2]:
			batch.box("furniture",centre+b.x*x+b.z*z*.062,Vector3(.28,.2,.004),AMBER_LIT,b)

static func _tea_stall(batch,at: Dictionary) -> void:
	var b: Basis=at.basis
	var p: Vector3=at.p
	batch.box("furniture",p+Vector3.UP*.55,Vector3(1.5,1.1,2.6),STALL,b)
	batch.box("furniture",p+Vector3.UP*1.12,Vector3(1.62,.06,2.72),Color(.42,.38,.33),b)
	for x in [-.7,.7]:
		for z in [-1.22,1.22]:batch.box("furniture",p+b.x*x+b.z*z+Vector3.UP*1.65,Vector3(.06,1.1,.06),DARK,b)
	# Lit interior behind the counter on both long sides.
	for x in [-.69,.69]:batch.box("furniture",p+b.x*x+Vector3.UP*1.6,Vector3(.01,.85,2.3),WARM_LIT,b)
	batch.box("furniture",p+Vector3.UP*2.25,Vector3(1.9,.08,3.0),Color(.82,.62,.14),b)
	batch.box("furniture",p+Vector3.UP*2.42,Vector3(1.6,.3,2.8),CREAM,b)

static func _water_booth(batch,at: Dictionary) -> void:
	# Stainless "drinking water" stand: a low trough cabinet along the platform
	# with a row of push taps each side and a small blue sign on a post.
	var b: Basis=at.basis
	var p: Vector3=at.p
	var steel:=Color(.70,.72,.71)
	batch.box("furniture",p+Vector3.UP*.42,Vector3(.62,.84,1.5),steel,b)
	batch.box("furniture",p+Vector3.UP*.86,Vector3(.7,.04,1.56),Color(.80,.82,.81),b)
	for x in [-.3,.3]:
		batch.box("furniture",p+b.x*x+Vector3.UP*.75,Vector3(.02,.08,1.4),Color(.45,.47,.47),b)
		for z in [-.5,0,.5]:
			batch.box("furniture",p+b.x*x*1.12+b.z*z+Vector3.UP*.98,Vector3(.06,.22,.05),Color(.82,.83,.82),b)
	batch.box("furniture",p+b.z*.7+Vector3.UP*1.3,Vector3(.05,.9,.05),DARK,b)
	batch.box("furniture",p+b.z*.7+Vector3.UP*1.88,Vector3(.04,.32,.62),BLUE,b)

static func _bench(batch,at: Dictionary) -> void:
	var b: Basis=at.basis
	var p: Vector3=at.p
	batch.box("furniture",p+Vector3.UP*.45,Vector3(.46,.05,1.8),BENCH,b)
	batch.box("furniture",p+b.x*.21+Vector3.UP*.72,Vector3(.04,.42,1.8),BENCH,b)
	for z in [-.75,.75]:
		batch.box("furniture",p+b.z*z+Vector3.UP*.22,Vector3(.42,.44,.05),DARK,b)

static func _bins(batch,at: Dictionary) -> void:
	var b: Basis=at.basis
	for pair in [[-.24,GREEN_BIN],[.24,BLUE_BIN]]:
		batch.box("furniture",at.p+b.z*pair[0]+Vector3.UP*.36,Vector3(.4,.72,.4),pair[1],b)
		batch.box("furniture",at.p+b.z*pair[0]+Vector3.UP*.74,Vector3(.42,.04,.42),DARK,b)
