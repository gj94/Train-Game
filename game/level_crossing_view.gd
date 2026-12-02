extends RefCounted
## Level-crossing gates at the crossings the map records (data/terrain/level_crossings.json,
## tools/maps/build_level_crossings.gd): on each side of the railway a red-and-white
## lifting barrier across the road from a post at its edge, warning lamps on the post, and
## the gatekeeper's lodge by one corner. The barriers come down while a train is near and
## go up once it has passed. Render only: road traffic is not simulated and nothing here
## changes how trains run.
const PATH := "res://data/terrain/level_crossings.json"
const CLEAR := 4.2           # barrier this far beyond the outermost track centre
const PIVOT_HEIGHT := 1.05
const OPEN := deg_to_rad(82.0)
const NEAR := 700.0          # a train approaching within this distance closes the gates
const SPEED := deg_to_rad(9.0)   # radians each refresh (about ten a second)
## Deck top over the assembly origin: rail top (graph height + .5) less 3 cm, and the
## assembly stands .2 below the graph height (lineside_furniture_view.gd).
const DECK_TOP := .67

## Gate sites as lineside jobs.
static func jobs() -> Array:
	var out:=[]
	if not FileAccess.file_exists(PATH):return out
	var data=JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not data is Dictionary:return out
	for row: Dictionary in data.get("crossings",[]):
		out.append({id=str(row.id),kind="lineside",item="level_crossing",point=Vector3(row.point[0],row.point[1],row.point[2]),
			road=Vector2(row.road[0],row.road[1]),track=Vector2(row.track[0],row.track[1]),span=float(row.span),
			width=float(row.width),lodge=row.get("lodge",[]),forward=Vector3(row.road[0],0,row.road[1]),rail_y=float(row.point[1])})
		var n:=0
		for board: Dictionary in row.get("boards",[]):
			out.append({id="%s:wl%d" % [row.id,n],kind="lineside",item="whistle_board",point=Vector3(board.point[0],board.point[1],board.point[2]),
				forward=Vector3(board.forward[0],0,board.forward[1]),rail_y=float(board.point[1])})
			n+=1
	return out

## The W/L board ("whistle, level crossing ahead"): black letters on yellow, facing the
## driver, on a post beside the line.
static func build_whistle_board(assembly: Node3D, batch) -> void:
	batch.box("black",Vector3(0,1.1,0),Vector3(.09,2.2,.09))
	# The assembly's -Z runs with the traffic; the driver approaches from +Z.
	batch.box("black",Vector3(0,2.45,.045),Vector3(.66,.66,.02))
	batch.box("lc_yellow",Vector3(0,2.45,.06),Vector3(.62,.62,.03))
	var label:=Label3D.new()
	label.text="W/L";label.font_size=72;label.pixel_size=.0052
	label.modulate=Color("121212");label.outline_size=0;label.double_sided=false;label.shaded=true
	label.position=Vector3(0,2.45,.08)
	label.visibility_range_end=320
	assembly.add_child(label)

## Places along the road (local -Z) and across it (local +X) for one gate.
static func gate_spots(job: Dictionary) -> Array:
	var reach: float=float(job.span)*.5+CLEAR
	var half: float=float(job.width)*.5+.7
	# Diagonally opposite posts, as at most Indian gates: each barrier on its traffic's left.
	return [{z=-reach,x=-half,swing=1.0},{z=reach,x=half,swing=-1.0}]

## Builds the crossing into `assembly` (its basis faces along the road). Returns the
## barrier pivots, to be swung by refresh().
static func build(assembly: Node3D, batch, job: Dictionary) -> Array:
	var pivots:=[]
	var width: float=float(job.width)
	for spot: Dictionary in gate_spots(job):
		var base:=Vector3(spot.x,0,spot.z)
		# Post with its counterweight housing and twin red lamps facing the road.
		batch.box("lc_white",base+Vector3(0,.55,0),Vector3(.32,1.1,.32))
		batch.box("lc_red",base+Vector3(0,.2,0),Vector3(.34,.12,.34))
		batch.box("lc_shade",base+Vector3(0,1.1,0),Vector3(.5,.22,.42))
		for z in [-.18,.18]:
			batch.box("lc_lamp",base+Vector3(0,1.55,z*spot.swing*-1.0),Vector3(.16,.16,.06))
		batch.box("lc_shade",base+Vector3(0,1.35,0),Vector3(.08,.6,.08))
		# A receiving post where the boom rests, across the road.
		var rest:=Vector3(-spot.x,0,spot.z)
		batch.box("lc_white",rest+Vector3(0,.45,0),Vector3(.16,.9,.16))
		batch.box("lc_red",rest+Vector3(0,.86,0),Vector3(.22,.08,.22))
		# The boom: its own node, pivoting at the post; red and white bands.
		var pivot:=Node3D.new()
		pivot.position=base+Vector3(0,PIVOT_HEIGHT,0)
		pivot.rotation.z=OPEN*spot.swing
		pivot.set_meta("open",OPEN*spot.swing)
		assembly.add_child(pivot)
		var length:=width+1.4
		var boom:=preload("res://game/geographic_mesh.gd").new()
		var bands:=maxi(4,roundi(length/.9))
		for i in bands:
			var x0:=length*i/bands;var x1:=length*(i+1)/bands
			boom.box("lc_red" if i%2==0 else "lc_white",Vector3((x0+x1)*.5*spot.swing,0,0),Vector3(x1-x0,.11,.09))
		pivot.set_meta("batch",boom)
		pivots.append(pivot)
	# The road over the railway: a deck at rail level between the rails' outer edges,
	# ramped down to the road on each side.
	var top:=DECK_TOP
	var deck_length: float=float(job.span)+4.4
	batch.box("lc_deck",Vector3(0,top-.15,0),Vector3(width,.3,deck_length))
	for side in [-1.0,1.0]:
		var drop:=top-.04;var run:=3.2
		var slope:=atan2(drop,run)
		var middle:=Vector3(0,top*.5-.12,side*(deck_length*.5+run*.5))
		batch.box("lc_deck",middle,Vector3(width,.3,sqrt(run*run+drop*drop)),Color.WHITE,Basis(Vector3.RIGHT,slope*side))
	# The gatekeeper's lodge by a corner clear of the tracks (found by the map tool).
	if (job.get("lodge",[]) as Array).size()<2:return pivots
	var lodge:=Vector3(job.lodge[0],0,job.lodge[1])
	batch.box("lc_lodge",lodge+Vector3(0,1.2,0),Vector3(2.4,2.4,2.2))
	batch.box("lc_roof",lodge+Vector3(0,2.5,0),Vector3(2.9,.18,2.7))
	batch.box("lc_shade",lodge+Vector3(-1.21,1.0,0),Vector3(.02,1.9,.8))
	batch.box("lc_shade",lodge+Vector3(0,1.5,-1.11),Vector3(.9,.7,.02))
	return pivots

## Swings each loaded crossing's barriers towards closed while a train is near.
## `crossings`: id -> {pivots, point (absolute), track (Vector2)}.
static func refresh(crossings: Dictionary, world: RailWorld) -> void:
	if crossings.is_empty():return
	var trains:=[]
	for t: Train in world.trains.values():
		if t.lifecycle!="active" or t.path.is_empty():continue
		var head: Vector3=world.graph.position(t.path[0].edge,t.head_s)
		var heading: Vector3=world.graph.tangent(t.path[0].edge,t.head_s,t.path[0].dir)
		trains.append({head=Vector2(head.x,head.z),heading=Vector2(heading.x,heading.z).normalized(),length=t.length,moving=t.speed>.3})
	for id: String in crossings.keys():
		var entry: Dictionary=crossings[id]
		if entry.pivots.is_empty() or not is_instance_valid(entry.pivots[0]):crossings.erase(id);continue
		var closed:=false
		for t: Dictionary in trains:
			var to: Vector2=(entry.point as Vector2)-(t.head as Vector2)
			var distance: float=to.length()
			if distance>NEAR+t.length:continue
			# On this railway: running along the crossing's track, not a line nearby.
			if absf(t.heading.dot(entry.track))<.8:continue
			if absf(t.heading.x*to.y-t.heading.y*to.x)>25.0:continue
			var ahead: float=t.heading.dot(to)
			if (ahead>0 and ahead<NEAR and t.moving) or (ahead<=0 and -ahead<t.length+15.0):closed=true;break
		for pivot: Node3D in entry.pivots:
			var target: float=0.0 if closed else float(pivot.get_meta("open"))
			pivot.rotation.z=move_toward(pivot.rotation.z,target,SPEED)
