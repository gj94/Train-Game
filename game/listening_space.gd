extends RefCounted
## Cheap moving acoustic compartments. No render geometry ray casts or sim writes.
const Tunnels := preload("res://game/geographic_tunnels.gd")
static func doppler(source: Vector3, ear: Vector3, velocity: Vector3, receiver_velocity: Vector3) -> float:
	var away := (source-ear).normalized()
	return clampf((343.0+receiver_velocity.dot(away))/maxf(200,343.0+velocity.dot(away)),.65,1.5)

static func compartment(model: String, position: Vector3, pitch: float, doors: float, outside: bool=false) -> Dictionary:
	if outside:return {inside=false,exposure=1.0,room=0.0,model=model,position=position}
	var end := absf(position.z)
	var vestibule := smoothstep(pitch*.5-3.0,pitch*.5-1.0,end)
	var window := smoothstep(.35,1.35,absf(position.x))*smoothstep(1.2,1.8,position.y)*(1-smoothstep(3.1,3.5,position.y))
	var open_stock := model.begins_with("icf_") and model.get_slice("_",1) in ["gs","2s","sl"]
	var exposure := .04 + (.46*window if open_stock else .03*window)
	exposure=maxf(exposure,(0.0 if model=="wap7" else doors)*vestibule*.92)
	var machinery := (1-smoothstep(5,7,end)) if model=="wap7" else 0.0
	return {inside=true,exposure=clampf(exposure,0,1),room=lerpf(.055,.025,vestibule),model=model,position=position,machinery=machinery,vestibule=vestibule}

static func directional_cutoff(source: Vector3, ear: Vector3, forward: Vector3) -> float:
	# Modest front/back coloration for headphones, not a measured HRTF.
	return lerpf(6500,18000,smoothstep(-.7,.3,(source-ear).normalized().dot(forward)))

static func response(space: Dictionary, own: bool, layer: String) -> Vector2:
	# A bore throws the rolling and air noise back at the train: louder, brighter.
	var bore: float=float(space.get("tunnel",0.0))
	if layer in ["track","wind"] and bore>0:
		var plain:=response(space.merged({tunnel=0.0},true),own,layer)
		return Vector2(plain.x*lerpf(1.0,1.45 if space.get("inside",false) else 1.7,bore),lerpf(plain.y,maxf(plain.y,5000),bore*.6))
	if not space.get("inside",false):return Vector2(1,18000)
	var open: float=space.exposure
	var sealed: bool=str(space.model).begins_with("vb_")
	var vestibule: float=space.get("vestibule",0.0) if str(space.model)!="wap7" else 0.0
	if layer=="traction" and own:
		return Vector2(lerpf(.36,.85,float(space.get("machinery",0))),lerpf(2300,6500,float(space.get("machinery",0))))
	if own and layer=="track":
		# Thin end floors/bellows transmit the nearby pair of bogies more readily
		# than a saloon. Keep their actual source distances and contact timing;
		# a closed gangway is not an open side door or a new wind source.
		return Vector2(lerpf(.72,1.0,open)*lerpf(1.0,1.5,vestibule),lerpf(lerpf(3300,8000,vestibule),16500,open))
	var response:=Vector2(lerpf(.12 if sealed else .20,1,open),lerpf(1050 if sealed else 1700,18000,open))
	if layer=="wind":
		# Airborne rush is sheltered by the occupied coach; rail impacts must
		# remain distinct. Open windows/doors gradually restore the outside mix.
		response.x*=lerpf(.35,1.0,open)
	elif layer=="track":
		response.x*=lerpf(1.0,1.25,vestibule)*(1.0-open)+open
		response.y=lerpf(response.y,maxf(response.y,4500),vestibule)
	return response

static func sample(game, delta: float=1.0/60) -> Dictionary:
	if game==null or game.cam==null or game.tv==null:return {inside=false,exposure=1.0,room=0.0}
	var outside: bool=game.cam.mode in [0,3] or game.cam.get_meta("on_platform",false)
	var car:=0
	if game.walker!=null and game.walker.active and not game.walker.platform.outside:car=game.walker.car
	elif game.cam.mode==2 or (game.cam.mode==3 and game.tv.passenger_head_out):car=game.tv.passenger_coach
	elif game.train.cab_end==2:car=game.tv.cars.size()-1
	car=clampi(car,0,game.tv.cars.size()-1)
	var local: Vector3=game.tv.cars[car].to_local(game.cam.global_position)
	var doors: float=game.train.passengers.get("door_open",0.0)
	var space:=compartment(game.tv.formation[car].model,local,game.tv.formation[car].pitch,doors,outside)
	space.car=car;space.service=game.train.id
	var loc: Dictionary=game.train_motions[game.train.id].locate(0)
	space.velocity=game.world.graph.tangent(loc.edge,loc.s,loc.dir)*game.train.speed if not outside or game.cam.mode==3 else Vector3.ZERO
	var absolute: Vector3=game.cam.global_position+(game.wv.coordinate_origin if game.geographic_drive else Vector3.ZERO)
	if outside and game.cam.mode!=3 and game.audio_previous_eye.is_finite():
		var velocity: Vector3=(absolute-game.audio_previous_eye)/maxf(.001,delta*game.time_scale)
		space.velocity=velocity if velocity.length()<100 else Vector3.ZERO
	game.audio_previous_eye=absolute
	# A short canopy response only where the pedestrian platform geometry exists.
	if outside and game.walker!=null and game.walker.active and game.walker.platform.outside:
		var surface=game.walker.platform.surface
		var midpoint: float=game.world.graph.edges[surface.edge].length*.5
		space.room=.035*(1-smoothstep(150,190,absf(game.walker.platform.position.x-midpoint)))
	space.tunnel=tunnel_weight(game)
	if space.tunnel>0:
		space.room=lerpf(float(space.room),.16 if space.inside else .32,space.tunnel)
	return space

## 0..1 enclosure of the listener's place on the followed train by a bore:
## ramps in over the first 15 m past a portal. Render-only tunnel data.
static func tunnel_weight(game) -> float:
	if not game.geographic_drive or Tunnels.all().is_empty():return 0.0
	var motion=game.train_motions.get(game.train.id)
	if motion==null:return 0.0
	var eye: Vector3=game.cam.global_position
	var best:=INF;var back:=0.0
	var step:=25.0
	for i in int(game.train.length/step)+1:
		var d: float=motion.point(i*step).distance_squared_to(eye)
		if d<best:best=d;back=i*step
	if best>900:return 0.0 # camera is not on or beside this train
	var loc: Dictionary=motion.locate(back)
	var e: Dictionary=game.world.graph.edges[loc.edge]
	if not e.has("chainage_start"):return 0.0
	var s:=lerpf(e.chainage_start,e.chainage_end,loc.s/e.length)
	var t:=Tunnels.at(s)
	if t.is_empty():return 0.0
	return smoothstep(-5.0,15.0,minf(s-float(t.start),float(t.end)-s))
