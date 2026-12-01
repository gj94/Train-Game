extends RefCounted
const Stopping := preload("res://game/stopping_audio.gd")
const Sound := preload("res://game/platform_audio.gd")

func test_icf_and_locomotive_couplings_have_full_slack():
	return is_equal_approx(Stopping.slack("wap7","icf_gs"),1.0) and is_equal_approx(Stopping.slack("icf_sl","icf_gs"),1.0)

func test_close_coupled_units_barely_knock():
	if Stopping.slack("vb_dtc","vb_mc")>.3:return "Vande Bharat couplings should be nearly slack-free"
	if Stopping.slack("lhb_ac3","lhb_ac2")>=1.0 or Stopping.slack("lhb_ac3","lhb_ac2")<=Stopping.slack("vb_dtc","vb_mc"):return "LHB centre couplers sit between ICF and multiple units"
	return true

func test_run_in_travels_front_to_back_and_settle_back_to_front():
	var run_in:=Stopping.cascade(20,Vector2(.07,.16),false,1)
	var settle:=Stopping.cascade(20,Vector2(.1,.24),true,1)
	if run_in[0].coupling!=0 or run_in[-1].coupling!=19:return "Run-in must start at the front coupling"
	if settle[0].coupling!=19 or settle[-1].coupling!=0:return "Rebound must start at the rear"
	for i in range(1,run_in.size()):
		if run_in[i].at<=run_in[i-1].at:return "Cascade times must increase"
	var span: float=run_in[-1].at
	return true if span>1.2 and span<3.2 else "A 21-car run-in should take 1-3 s, got %.2f" % span

func test_run_out_is_slower_than_run_in():
	var out:=Stopping.cascade(20,Vector2(.22,.42),false,3)
	var run_in:=Stopping.cascade(20,Vector2(.07,.16),false,3)
	return out[-1].at>run_in[-1].at*2

func test_squeal_character_is_stable_and_varies_between_wheels():
	var a:=Sound.squeal_character("B12/3")
	if a.hash()!=Sound.squeal_character("B12/3").hash():return "Same wheelset must keep its note"
	var notes:={}
	for i in 40:notes[snappedf(Sound.squeal_character("K1/%d"%i).note,.001)]=true
	if notes.size()<10:return "Wheelsets should ring at varied notes"
	for i in 40:
		var c:=Sound.squeal_character("K1/%d"%i)
		if c.note<.87 or c.note>1.13 or c.floor<=0 or c.floor>.25:return "Character out of range: "+str(c)
	return true
