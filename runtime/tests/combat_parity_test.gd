extends SceneTree
const VM = preload("res://src/shared/sy_actions.gd")
const HEROES = ["qs","yh"]
const FOES = ["ema","emb","emc"]
var vm := VM.new()
var checks := 0
var errors := 0

func ok(test: bool, detail: String) -> void:
	checks += 1
	if not test:
		errors += 1
		if errors < 8:
			printerr("FAIL ",detail)

func hit(n: int) -> void:
	vm.run("frame_%s/DoAction.as" % n)

func attacks(part: String, first: int, second: int, incoming: int) -> void:
	vm.load_actions(part)
	var v := vm.root.fields
	for actor in HEROES:
		for power in [0,1]:
			for obj in range(1,5):
				v.clear()
				v[actor+"_obj"] = obj
				v[actor+"_end_dd"] = 10
				v[actor+"_end_fd"] = 20
				v[actor+"_end_cd"] = 15
				v[actor+"_n_cd"] = 15
				v[actor+"_pow_fn"] = power
				for foe in FOES:
					v[foe+"_n_dr"] = 25
					v[foe+"_n_fr"] = 50
					v[foe+"_n_cr"] = 80
					v[foe+"_n_lif"] = 100
				hit(first if actor=="qs" else second)
				for j in range(3):
					var expected := 100.0
					if obj == 4 or j+1 == obj:
						expected -= 61.5 if power else 20.5
					ok(v[FOES[j]+"_n_lif"] == expected, "out "+str(v))
	for j in range(3):
		for actor in HEROES:
			for mask in range(8):
				for rage in [0,98,100]:
					v.clear()
					var foe: String = FOES[j]
					v[foe+"_obj"] = HEROES.find(actor)+1
					v[foe+"_n_dd"] = 24
					v[foe+"_n_fd"] = 18
					v[foe+"_n_cd"] = 12
					v[actor+"_end_dr"] = 25
					v[actor+"_end_fr"] = 0
					v[actor+"_end_cr"] = 50
					v[actor+"_min_lif"] = 100
					v[actor+"_pow"] = rage
					v[actor+"_gd_fn"] = mask & 1
					v[actor+"_pow_fn"] = mask & 2
					v[actor+"_sb_fn"] = mask & 4
					hit(incoming+10*j)
					ok(v[actor+"_min_lif"] == [58,79,86,93,100,100,100,100][mask],"in "+str(v))
					ok(v[actor+"_pow"] == (rage if mask>=4 else min(100,rage+5)),"rage")

# Verify each resistance independently and in mixed, fractional cases.
# In particular, rage must saturate on the first hit crossing 100 and
# evasion must bypass both HP and rage changes, including under guard.
func incoming_matrix(part: String, first: int) -> void:
	vm.load_actions(part)
	for stats in [[0,0,0],[100,0,0],[0,100,0],[0,0,100],[100,100,100],[7,53,92],[85,90,75]]:
		var damage: float = (19.*(100-stats[0])+13.*(100-stats[1])+7.*(100-stats[2]))/100.
		for j in FOES.size():
			var foe: String = FOES[j]
			for target in HEROES.size():
				var actor: String = HEROES[target]
				for mask in 8:
					for rage in [0,94,95,96,100]:
						var v := vm.root.fields
						v.clear()
						v[foe+"_obj"] = target+1
						v[foe+"_n_dd"] = 19
						v[foe+"_n_fd"] = 13
						v[foe+"_n_cd"] = 7
						v[actor+"_end_dr"] = stats[0]
						v[actor+"_end_fr"] = stats[1]
						v[actor+"_end_cr"] = stats[2]
						v[actor+"_gd_fn"] = mask&1
						v[actor+"_pow_fn"] = (mask>>1)&1
						v[actor+"_sb_fn"] = mask>>2
						v[actor+"_min_lif"] = 64.
						v[actor+"_pow"] = rage
						hit(first+j*10)
						var loss: float = damage * [1.,.5,1./3.,1./6.,0.,0.,0.,0.][mask]
						var case_id := str([part,stats,foe,actor,mask,rage])
						ok(is_equal_approx(v[actor+"_min_lif"],64.-loss),"HP "+case_id)
						ok(v[actor+"_pow"]==(rage if mask>=4 else mini(100,rage+5)),"rage "+case_id)

func _init() -> void:
	attacks("part1",576,597,617)
	var v := vm.root.fields
	for party in [1,2,3]:
		for flags in range(4):
			v.clear()
			v.merge({"jiaose":party,"all_exp":17,"qs_exp":1,"yh_exp":1,"qs_del_fn":flags&1,"yh_del_fn":flags&2})
			hit(647)
			for j in range(2):
				var award := 17.0 if party==j+1 else 0.0
				if party==3 and not (flags & (1<<j)):
					award = 8.5
				ok(v[HEROES[j]+"_exp"] == 1+award,"experience")
	for n in range(2,101):
		v.qs_lev=n-1
		v.yh_lev=n-1
		hit(652)
		hit(661)
		ok([v.qs_lev,v.qs_lif,v.qs_mag,v.qs_dex,v.qs_cd,v.qs_cr]==[float(n),25+20.0*n,15+15.0*n,n*5.0,n*2.0,n*2.0],"qs growth")
		ok([v.yh_lev,v.yh_lif,v.yh_mag,v.yh_dex,v.yh_dr]==[float(n),25+15.0*n,30+20.0*n,n*5.0,1+2.0*n],"yh growth")
	v.merge({"yh_min_mag":30,"yh_act":11,"yh_obj":1},true)
	hit(605)
	ok(v.yh_min_mag==20,"frame 605 healing cost")
	ok(vm.faults.is_empty(),str(vm.faults))
	incoming_matrix("part1",617)
	incoming_matrix("part2",438)
	ok(vm.faults.is_empty(),str(vm.faults))
	print("SY_COMBAT checks=",checks," errors=",errors)
	quit(1 if errors else 0)
