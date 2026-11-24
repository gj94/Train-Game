extends RefCounted
const P:=preload("res://sim/precedence.gd")
const Network:=preload("res://sim/timetables/kerala_network.gd")

func test_network_categories_map_to_expected_tiers():
	var p: Dictionary=Network.PRIORITIES
	for pair in [["local","passenger"],["mail","mail"],["superfast","superfast"],["vb","vb"]]:
		if P.tier(p[pair[0]])!=pair[1]:return "%s -> %s" % [pair[0],P.tier(p[pair[0]])]
	return P.tier(15)=="empty"

func test_aging_never_crosses_into_a_higher_category():
	var p: Dictionary=Network.PRIORITIES
	var day:=24*3600.0
	if P.effective(p.local,day)>=p.mail:return "local aged %.1f" % P.effective(p.local,day)
	if P.effective(p.mail,day)>=p.superfast:return "mail aged %.1f" % P.effective(p.mail,day)
	if P.effective(p.superfast,day)>=p.vb:return "superfast aged %.1f" % P.effective(p.superfast,day)
	return P.effective(15,day)<20

func test_aging_still_orders_trains_within_a_category():
	# Two passengers: the one waiting longer goes first.
	return P.effective(30,600)>P.effective(30,0) and P.effective(30,600)>P.effective(35,0)

func test_unwaited_priority_is_unchanged():
	return P.effective(55,0)==55.0 and P.effective(95,0)==95.0

func test_vb_keeps_ageing_above_everything():
	return P.effective(95,600)>95.0 and P.outranks(95,89) and not P.outranks(75,74)

func test_lower_categories_may_be_held_longer():
	var p: Dictionary=Network.PRIORITIES
	return P.hold_budget(p.local)>P.hold_budget(p.mail) and P.hold_budget(p.mail)>P.hold_budget(p.superfast) and P.hold_budget(p.superfast)>P.hold_budget(p.vb)
