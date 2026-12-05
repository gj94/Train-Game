extends RefCounted
## Sweeps the rendered axles over the same contacts used by sound and track gaps.
const Body := preload("res://sim/ride_dynamics.gd")
const Sweep := preload("res://game/contact_sweep.gd")
var bodies := []
var sweep := Sweep.new()
var _view: WeakRef
var view:
	get: return _view.get_ref()
var axles := []
var last_speed := 0.0
var last_cab := 0
var last_distance := 0.0
var ready := false
var contact_count := 0
## Grows with every update that moved a body (ported_train_view.gd keeps still poses).
var version := 0
## At a stand with every body at rest (within a micrometre and a microradian, then put
## exactly at rest): nothing moves until the train does, so nothing is worked out.
var settled := false
const REST := 1e-6

func _init(vehicle) -> void:
	_view=weakref(vehicle)
	for car in view.cars: bodies.append(Body.new())

func reset(at: float) -> void:
	axles=view.sound_axles()
	_axle_backs.clear()
	sweep.reset()
	for i in bodies.size(): bodies[i].reset(at-view._center(i))
	last_speed=view.train.speed; last_cab=view.train.cab_end
	last_distance=at; ready=true
	settled=false; version+=1

## Reused each update: the axles' distances behind the head and the bodies' curvature
## (the same for every slice of one update: it depends on where each body is, not when).
var _axle_backs := []
var _body_curves := PackedFloat64Array()
var _curves_ready := false

func update(delta: float,layout) -> void:
	if delta<=0 or layout==null: return
	var v=view
	var P=v.get_script()
	var prof: bool=P.get("profiling")==true
	var _p:=Time.get_ticks_usec() if prof else 0
	var at: float=v.motion.odometer() if v.motion!=null else v.train.odometer
	if not ready or last_cab!=v.train.cab_end or absf(at-last_distance)>40: reset(at)
	var standing: bool=v.train.speed==0.0 and last_speed==0.0 and at==last_distance
	if settled and standing: return
	settled=false
	version+=1
	var locations := []
	if v.motion!=null and v.motion.has_method("locate_into"):
		if _axle_backs.size()!=axles.size():
			_axle_backs.clear()
			for axle in axles:_axle_backs.append(axle.x)
		v.motion.locate_into(_axle_backs,locations)
	else:
		for axle in axles:
			locations.append(v.motion.locate(axle.x) if v.motion!=null else v.train.locate_behind(v.graph,axle.x))
	_curves_ready=false
	if prof:_p=P._part("ride_locate",_p)
	var hits := sweep.advance(locations,layout,delta)
	if prof:_p=P._part("ride_sweep",_p)
	if sweep.discontinuity: reset(at); return
	hits.sort_custom(func(a,b): return a.relative<b.relative)
	var acceleration := clampf((v.train.speed-last_speed)/delta,-1.5,1.5)
	var elapsed := 0.0
	for hit in hits:
		var next: float=clampf(delta+hit.relative,elapsed,delta)
		_advance(next-elapsed,lerpf(last_distance,at,next/delta),acceleration,layout)
		var axle: Dictionary=axles[hit.axle]
		var car: int=axle.car
		var along: float=(v._center(car)-axle.x)/maxf(1,v.Stock.geometry(v.formation[car].model).bogie)
		bodies[car].contact(v.train.speed,hit.contact.strength,along*v._direction(car),hit.contact.side*locations[hit.axle].dir*v._direction(car))
		contact_count+=1; elapsed=next
	_advance(delta-elapsed,at,acceleration,layout)
	last_distance=at; last_speed=v.train.speed
	if standing and hits.is_empty() and _at_rest():
		for body in bodies:
			body.displacement=Vector3.ZERO;body.velocity=Vector3.ZERO
			body.angles=Vector3.ZERO;body.angular_velocity=Vector3.ZERO
		settled=true
	if prof:P._part("ride_bodies",_p)

func _advance(delta: float,at: float,acceleration: float,layout) -> void:
	if delta<=0: return
	var v=view
	if not _curves_ready:
		_curves_ready=true
		_body_curves.resize(bodies.size())
		var backs:=[]
		for i in bodies.size():backs.append(v._center(i))
		var locs:=[]
		if v.motion!=null and v.motion.has_method("locate_into"):v.motion.locate_into(backs,locs)
		else:
			for back in backs:locs.append(v.motion.locate(back) if v.motion!=null else v.train.locate_behind(v.graph,back))
		for i in bodies.size():
			var loc: Dictionary=locs[i]
			_body_curves[i]=layout.curvature(loc.edge,loc.s)*loc.dir*v._direction(i)
	var speed: float=v.train.speed
	_springs(delta)
	for i in bodies.size():
		var back: float=v._center(i)
		_advance_body(bodies[i],delta,at-back,speed,acceleration*v._direction(i),speed*speed*_body_curves[i])

## sim/ride_dynamics.gd advance(), for a whole rake: every body in one update takes the same
## sub-steps, so each spring's decay, sine, cosine and envelope are worked out once a call
## instead of once a body (they were most of the sway's cost). The same expressions in the
## same order: the same numbers (tests/test_ride_sway_rake.gd holds the two together).
const _HZ := [1.15,1.65,1.7]
const _ROTATION_HZ := [1.25,1.0,.95]
var _count := 0
var _dt := 0.0
## Per spring (three body axes, then three rotation axes): decay, frequency, sine, cosine, envelope.
var _terms := PackedFloat64Array()

func _springs(delta: float) -> void:
	_count=clampi(ceili(delta*120),1,64)
	_dt=delta/_count
	_terms.resize(30)
	for k in 6:
		var hz: float=_HZ[k] if k<3 else _ROTATION_HZ[k-3]
		var damping:=.38 if k<3 else .42
		var omega := TAU*hz
		var decay := damping*omega
		var frequency := omega*sqrt(1-damping*damping)
		_terms[k*5]=decay;_terms[k*5+1]=frequency
		_terms[k*5+2]=sin(frequency*_dt);_terms[k*5+3]=cos(frequency*_dt);_terms[k*5+4]=exp(-decay*_dt)

func _advance_body(body,delta: float,to_distance: float,speed: float,acceleration: float,lateral: float) -> void:
	if delta<=0: return
	var count:=_count
	var start: float=body.distance
	var displacement: Vector3=body.displacement
	var velocity: Vector3=body.velocity
	var angles: Vector3=body.angles
	var angular_velocity: Vector3=body.angular_velocity
	var distance:=start
	for i in count:
		distance=lerpf(start,to_distance,float(i+1)/count)
		var rough := clampf(speed/22.222,0,1.6)
		var heave := rough*(.0035*sin(distance*TAU/8.3)+.0016*sin(distance*TAU/2.7+.8))
		var sway := rough*(.004*sin(distance*TAU/17.7)+.0014*sin(distance*TAU/5.1))
		var lateral_force := clampf(lateral,-1.8,1.8)
		var accel := clampf(acceleration,-1.5,1.5)
		var target := Vector3(sway-lateral_force*.014,heave,accel*.012)
		var tilt := Vector3(accel*.006+rough*.0006*sin(distance*TAU/12.3),0,lateral_force*.008+sway*.18)
		for axis in 3:
			var k:=axis*5
			var decay:=_terms[k];var frequency:=_terms[k+1];var sine:=_terms[k+2];var cosine:=_terms[k+3];var envelope:=_terms[k+4]
			var x: float=displacement[axis];var v: float=velocity[axis];var aim: float=target[axis]
			var offset:=x-aim
			var b:=(v+decay*offset)/frequency
			var body_x:=Vector2(aim+envelope*(offset*cosine+b*sine),envelope*(v*cosine-(decay*b+frequency*offset)*sine))
			displacement[axis]=body_x.x;velocity[axis]=body_x.y
			k=(axis+3)*5
			decay=_terms[k];frequency=_terms[k+1];sine=_terms[k+2];cosine=_terms[k+3];envelope=_terms[k+4]
			x=angles[axis];v=angular_velocity[axis];aim=tilt[axis]
			offset=x-aim
			b=(v+decay*offset)/frequency
			var turn:=Vector2(aim+envelope*(offset*cosine+b*sine),envelope*(v*cosine-(decay*b+frequency*offset)*sine))
			angles[axis]=turn.x;angular_velocity[axis]=turn.y
	for axis in 3:
		if absf(displacement[axis])>.045: displacement[axis]=clampf(displacement[axis],-.045,.045); velocity[axis]=0
		if absf(angles[axis])>.024: angles[axis]=clampf(angles[axis],-.024,.024); angular_velocity[axis]=0
	body.distance=distance;body.displacement=displacement;body.velocity=velocity
	body.angles=angles;body.angular_velocity=angular_velocity

func _at_rest() -> bool:
	for body in bodies:
		for axis in 3:
			if absf(body.displacement[axis])>REST or absf(body.velocity[axis])>REST or absf(body.angles[axis])>REST or absf(body.angular_velocity[axis])>REST:return false
	return true

func offset(index: int) -> Transform3D:
	return Transform3D(Basis.from_euler(bodies[index].angles),bodies[index].displacement)
