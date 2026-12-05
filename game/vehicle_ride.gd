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

## Reused each update: the axles' distances behind the head and the bodies' curvature
## (the same for every slice of one update: it depends on where each body is, not when).
var _axle_backs := []
var _body_curves := PackedFloat64Array()
var _curves_ready := false

func update(delta: float,layout) -> void:
	if delta<=0 or layout==null: return
	var v=view
	var at: float=v.motion.odometer() if v.motion!=null else v.train.odometer
	if not ready or last_cab!=v.train.cab_end or absf(at-last_distance)>40: reset(at)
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
	var hits := sweep.advance(locations,layout,delta)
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
	for i in bodies.size():
		var back: float=v._center(i)
		bodies[i].advance(delta,at-back,speed,acceleration*v._direction(i),speed*speed*_body_curves[i])

func offset(index: int) -> Transform3D:
	return Transform3D(Basis.from_euler(bodies[index].angles),bodies[index].displacement)
