extends RefCounted
## Category precedence for dispatch decisions, modelled on Indian Railways
## practice: Vande Bharat > superfast > mail/express > passenger > empty stock.
## A waiting train gains priority with time, but only inside its own category,
## so a sidelined passenger never outranks a mail and nothing outranks a VB.
## Pure functions of numbers; no world or scene access.

## Lowest base priority of each category, highest first.
const TIERS := [
	{name="vb", floor=90, hold_budget=600.0},
	{name="superfast", floor=70, hold_budget=1200.0},
	{name="mail", floor=50, hold_budget=2400.0},
	{name="passenger", floor=20, hold_budget=3600.0},
	{name="empty", floor=0, hold_budget=3600.0},
]
## Priority gained per waiting second (one point every 20 s, as before).
const AGING_RATE := 1.0/20.0
const TOP_AGING := 110.0

static func tier_index(priority: int) -> int:
	for i in TIERS.size():
		if priority>=TIERS[i].floor:return i
	return TIERS.size()-1

static func tier(priority: int) -> String:
	return TIERS[tier_index(priority)].name

## Base priority plus waiting age, capped just below the next category up.
static func effective(priority: int, waited_seconds: float) -> float:
	var i:=tier_index(priority)
	var cap:=TOP_AGING
	if i>0:cap=maxf(0.0,float(TIERS[i-1].floor)-1.0-priority)
	return priority+minf(cap,maxf(0.0,waited_seconds)*AGING_RATE)

## True when a outranks b by category, not by waiting age.
static func outranks(a: int, b: int) -> bool:
	return tier_index(a)<tier_index(b)

## How long a train of this category may be held at one station for
## successive optional overtakes before it is released to run on.
static func hold_budget(priority: int) -> float:
	return TIERS[tier_index(priority)].hold_budget
