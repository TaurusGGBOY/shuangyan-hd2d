extends "res://tests/combat_parity_test.gd"

func buffs() -> void:
	for target in [1,2]:
		for power in [0,1]:
			var v := {"qs_obj":target,"qs_ns_fn":0,"qs_bb_fn":0}
			vm.root.fields=v
			for action in [11,12]:
				v.qs_act=action
				hit(405)
			ok(v.qs_ns_fn==(4 if target==1 else 0) and v.qs_bb_fn==(6 if target==1 else 0),"cast")
			for turn in 8:
				var ice: bool = target==1 and turn<4
				var shield: bool = target==1 and turn<6
				v.merge({"qs_obj":4,"qs_n_cd":15,"qs_end_dd":10,"qs_end_fd":20,"qs_end_dr":25,
					"qs_end_fr":5,"qs_pow_fn":power,"qs_gd_fn":1,"yh_gd_fn":1},true)
				for foe in FOES:
					v[foe+"_n_dr"]=25
					v[foe+"_n_fr"]=50
					v[foe+"_n_cr"]=80
					v[foe+"_n_lif"]=100
				hit(396)
				ok(v.qs_end_cd==(65 if ice else 15),"ice")
				ok(v.qs_end_dr==(65 if shield else 25) and v.qs_end_fr==(65 if shield else 5),"shield")
				for foe in FOES:
					ok(v[foe+"_n_lif"]==100.0-(30.5 if ice else 20.5)*(3 if power else 1),"damage "+foe)
				hit(463)
				ok(vm.root.next==374 and v.qs_pow_fn==0 and v.qs_gd_fn==0 and v.yh_gd_fn==0,"round")
				ok(v.qs_ns_fn==(maxi(3-turn,0) if target==1 else 0) and v.qs_bb_fn==(maxi(5-turn,0) if target==1 else 0),"duration")

func growth() -> void:
	for party in [1,2,3]:
		for fallen in [0,1]:
			var v := {"jiaose":party,"all_exp":17,"qs_exp":1,"yh_exp":1,"qs_del_fn":fallen}
			vm.root.fields=v
			hit(468)
			ok(v.qs_exp==[0,18,1,1 if fallen else 9.5][party] and v.yh_exp==1,"468")
	for n in range(1,100):
		for delta in [-1,0,1]:
			var v := {"qs_lev":n,"qs_exp":50+10*n+delta,"yh_lev":n,"qs_ns_fn":4,"qs_bb_fn":6}
			vm.root.fields=v
			vm.root.playing=false
			vm.root.next=0
			vm.run("DefineButton2_2261/BUTTONCONDACTION on(press).as")
			ok(v.qs_ns_fn==0 and v.qs_bb_fn==0 and v.qs_up_exp==50+10*n,"reset")
			ok(vm.root.next==(0 if delta>0 else 344) and vm.root.playing,"threshold "+str(n))
			if delta<=0:
				continue
			hit(473)
			vm.run("DefineButton2_2283/BUTTONCONDACTION on(press).as")
			var level := float(n+1)
			ok([v.qs_exp,v.qs_lev,v.qs_lif,v.qs_mag,v.qs_dex,v.qs_cd,v.qs_cr]==[1.0,level,25+20*level,15+15*level,level*5,level*2,level*2],"growth")
			hit(482)
			ok([v.yh_lev,v.yh_lif,v.yh_mag,v.yh_dex,v.yh_dr]==[level,25+15*level,30+20*level,level*5,1+2*level],"482")

func _init() -> void:
	attacks("part2",396,418,438)
	buffs()
	growth()
	ok(vm.faults.is_empty(),str(vm.faults))
	print("SY_COMBAT_P2 checks=",checks," errors=",errors)
	quit(1 if errors else 0)
