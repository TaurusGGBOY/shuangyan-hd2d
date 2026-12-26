extends SceneTree
const Stage = preload("res://src/shared/sy_stage.gd")
const DECISIONS := {555:1024,556:1071,565:1096,566:1106,648:1205,653:1227,662:1227,
	689:1096,690:1255,693:1256,746:1096,747:1255,750:1256}
var stage := Stage.new()
var errors := 0
var checks := 0

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		errors+=1
		printerr("FAIL ",label)

func press(id: int) -> bool:
	for obj in stage.root.layers.values():
		if obj.id==id:
			return stage.button_event(obj,"press")
	return false

func play(boss: int, party: int, encounter: int) -> void:
	stage.start(86)
	stage.visited.clear()
	stage.rng.seed=3248
	for tick in 40:
		stage.step()
	var r := stage.root
	var v := r.fields
	check(v.get("qs_min_lif")==45 and v.get("yh_min_lif")==40,"initial HP")
	v.jiaose=party
	v.talk_fn=0
	if boss==0:
		stage.run("DefineSprite_733/frame_%d/DoAction.as"%encounter,Stage.Clip.new())
	else:
		v.sel_tp=5
		v.boss=boss
	stage.seek(r,531)
	stage.flush()
	var history := []
	var last := -1
	for tick in 2500:
		if last!=r.frame:
			last=r.frame
			history.append(last)
		if r.frame<548 or r.frame>=772 or (r.frame>=674 and r.frame<684):
			break
		if not r.playing:
			if DECISIONS.has(r.frame):
				check(press(DECISIONS[r.frame]),"button "+str(r.frame))
			elif r.frame in [560,570]:
				for i in 3:
					if v[["ema_del","emb_del","emc_del"][i]]==0:
						check(press((1092 if r.frame==560 else 1124)+i),"target")
						break
		stage.step()
	if boss:
		check(r.frame==(2715 if boss==1 else 3031),"after boss "+str([boss,r.frame]))
		check(history.has(695 if boss==1 else 764),"attack")
		if boss==2:
			check(v.boss_lif<=90 and v.qs_min_lif==v.qs_n_lif,"scripted return")
	else:
		var total := 15 if encounter==39 else 10
		check(history.has(647) and r.frame==546,"battle won "+str(history.slice(-8)))
		check(v.all_exp==total,"exp with empty slots "+str([encounter,v.all_exp]))
		var share := total/2.0 if party==3 else float(total)
		check(v.qs_exp==(0.0 if party==2 else share) and v.yh_exp==(0.0 if party==1 else share),"split "+str([party,v.qs_exp,v.yh_exp]))

func _init() -> void:
	stage.load_part("part1")
	play(1,1,0)
	play(2,1,0)
	for n in range(1,4):
		play(0,n,76)
	play(0,3,39)
	play(0,3,239)
	play(0,3,276)
	check(stage.faults.is_empty(),str(stage.faults))
	print("SY_BATTLE_P1 checks=",checks," errors=",errors)
	quit(1 if errors else 0)
