extends SceneTree
## Route selects original interaction regions. Negative map IDs identify
## scrolling monster zones, a third field selects a nested NPC hitbox.
const Stage = preload("res://src/shared/sy_stage.gd")
const BUTTONS := {375:1944,376:2000,377:2012,385:2037,386:2045,469:2261,474:2283}
const ROUTE := [
	[1,4],[-1,"gw1"],[-1,"gw2"],[-1,"gw3"],[-1,"gw4"],[-1,"gw5"],[-1,"gw6"],[-1,"gw7"],[-1,13],[2,4],[5,199],[6,201],[7,201],[8,201],[9,199],[10,201],[-2,"gw1"],[-2,"gw2"],[-2,"gw3"],[-2,"gw4"],[-2,"gw5"],[-2,"gw6"],[-2,13],
	[11,201],[12,201],[13,207],[17,201],[13,205],[16,3,1118],[16,199],[13,207],[17,203],[17,201],[13,1,319],[15,199],
	[13,199],[12,199],[18,207],[24,1,419],[24,199],[18,209],[26,201],[25,199],[18,207],[24,199],
	[18,203],[23,201,0],[23,199],[18,205],[22,201,0],[22,199],[18,201],[12,201],[13,201],[13,203],[15,199],
	[13,199],[12,199],[18,211],[19,201],[20,201],[20,199],[19,3,371],[19,199],[18,199],[21,201],
	[27,205],[28,199],[14,199],[13,199],[12,199],[18,199],[21,201],[27,207],[-3,13],[-4,13],[-5,13],[29,203],[66,199],[29,205,0],[29,201],[30,203],[67,203,0],[67,201],
	[30,199],[31,201],[32,203,0],[33,201],[34,1,483],[34,199],[33,199],[35,201],[36,201,0],[36,199],[37,199],
	[38,201],[39,199],[41,201],[42,201],[43,199],[44,199],[-6,13],[45,199],[46,199],[47,203],[46,209],[48,203],[46,211],
	[49,207],[50,199],[51,199],[52,199],[53,199],[56,203],[53,201],[54,199],[55,203],[68,203,0],
	[68,199],[55,205],[58,201],[57,199],[69,203,0],[69,203,0],[69,199],[57,205],
	[58,209],[59,203],[61,199],[59,205],[60,199],[59,199],[62,201],[63,201],[64,2,631],[64,201],[65,201],[70,199],[71,199],[72,199]
]
var stage := Stage.new()
var won := 0
var maps := {}
var flags := []
var labels := {}
var index := -1

func click(id: int, event := "press") -> bool:
	for obj in stage.root.layers.values():
		if obj.id==id:
			return stage.button_event(obj,event)
	return false

func find(c: Stage.Clip, id: int) -> Stage.Clip:
	if c.id==id:
		return c
	for x in c.layers.values():
		var match_ := find(x,id)
		if match_!=null:
			return match_
	return null

func events(c: Stage.Clip) -> void:
	for child in c.layers.values():
		if not child.instance.get("events",[]).is_empty():
			print("EV ",[c.id,c.frame,child.id,child.instance.get("depth")])
		events(child)

func fail(detail: String) -> bool:
	var r := stage.root
	var v := r.fields
	print("FAIL ",detail," step ",index," row ",ROUTE[index]," frame ",r.frame," map ",[v.get("map_n"),v.get("bmap_n")]," scene ",flags," efg ",[v.get("scen_e"),v.get("scen_f"),v.get("scen_g")]," sel ",v.get("sel_tp")," word ",v.get("word_lab")," mov ",v.get("mov_n")," xp ",[v.get("qs_exp"),v.get("qs_lev"),v.get("qs_min_lif")]," wins ",won," faults ",stage.faults.slice(0,4))
	if r.frame==348:
		events(r)
		print("layers ",r.named.bj_d.named.keys())
	else:
		print("buttons ",r.layers.values().filter(func(o):return stage.buttons.has(str(o.id))).map(func(o):return o.id))
	quit(1)
	return false

func attack(v: Dictionary) -> int:
	if v.qs_lev>=6 and v.qs_min_mag>=50 and v.emb_n==14:
		return 1988
	return 2000

func settle() -> bool:
	var r := stage.root
	var v := r.fields
	for tick in 9500:
		if v.has("scen") and (flags.is_empty() or flags[-1]!=v.scen):
			flags.append(v.scen)
		if r.frame==351:
			labels[v.word_lab]=true
		if r.frame==7504:
			return true
		if not r.playing:
			if r.frame in [348,359]:
				maps[int(v.map_n if r.frame==348 else -v.bmap_n)]=true
				return true
			if r.frame==497:
				return fail("lost")
			if BUTTONS.has(r.frame):
				if r.frame==469:
					won+=1
				var id: int = BUTTONS[r.frame]
				if r.frame==385 and v.yh_min_mag<50:
					id=2039
				if r.frame==375:
					if v.qs_pow==100:
						click(1959)
					if v.emb_n==14 and ((not v.get("qs_bb_fn") and v.qs_min_mag>=20) or (not v.get("qs_ns_fn") and v.qs_min_mag>=10)):
						id=1950
				elif r.frame==377 and not v.get("qs_bb_fn") and v.qs_min_mag>=20:
					id=2019
				elif r.frame==376:
					id=attack(v)
				if not click(id):
					return fail("action")
			elif r.frame in [380,390]:
				for j in 3:
					var foe: String = ["ema","emb","emc"][j]
					if v[foe+"_n"]>1 and v[foe+"_del"]==0:
						if not click((2033 if r.frame==380 else 2064)+j):
							return fail("target")
						break
			elif tick%4==0:
				stage.keypress("Space")
		stage.step()
	return fail("timeout")

func approach(target: Stage.Clip) -> bool:
	var p := stage.bounds(target).get_center()
	stage.root.named.rw.fields._x=p.x
	stage.root.named.rw.fields._y=p.y
	return true

func enter(row: Array) -> bool:
	var r := stage.root
	var bg: Stage.Clip = r.named.get("bj_d" if row[0]>0 else "zd_map")
	if bg==null or bg.frame!=absi(row[0]):
		return fail("map")
	if row[1] is String:
		var foe: Stage.Clip = r.named[row[1]]
		for i in 10:
			var p := foe.local_transform().origin
			r.named.rw.fields._x=p.x
			r.named.rw.fields._y=p.y
			stage.step()
			if r.frame!=359:
				return settle()
		return fail("chase")
	if row.size()>2 and row[2]:
		for i in 4:
			stage.step()
	if row[0]==63:
		for i in 32:
			stage.step()
	var parent := find(r,row[2]) if row.size()>2 and row[2] else bg
	if parent==null or not parent.layers.has(row[1]):
		return fail("trigger")
	if not approach(parent.layers[row[1]]):
		return fail("path")
	if row.size()>2:
		stage.step()
		if not stage.keypress("Space"):
			return fail("talk")
	else:
		stage.keypress("Left",37)
		stage.step()
		stage.keypress("Left",37,false)
	return settle()

func equip_weapon(number: int, physical: int) -> bool:
	if not stage.keypress("z"):
		return fail("bag")
	for i in 8:
		stage.step()
	if not click(3794):
		return fail("weapon")
	for i in 3:
		stage.step()
	if not click(3805):
		return fail("slot six")
	for i in 8:
		stage.step()
	if stage.root.fields.qs_we!=number or stage.root.fields.qs_n_dd<physical:
		return fail("stats")
	if not stage.keypress("z"):
		return fail("close")
	return settle()

func before_entry(_row: Array) -> bool:
	return true

func victories() -> bool:
	return won==17

func blade() -> bool:
	return false

func _init() -> void:
	stage.load_part("part2")
	stage.rng.seed=3248
	stage.start()
	for i in 240:
		if stage.root.frame==132:
			break
		stage.step()
	if not click(91,"release"):
		fail("title")
		return
	if not settle():
		return
	for i in ROUTE.size():
		index=i
		if not before_entry(ROUTE[i]) or not enter(ROUTE[i]):
			return
	if flags.map(func(n):return int(n))!=[0,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,17,18,19,20,21,22,23]:
		fail("story order")
		return
	for n in range(-6,73):
		if maps.has(n)==(n in [0,3,4,40]):
			fail("coverage "+str(n))
			return
	var movies := 0
	for key in stage.timelines["0"].labels:
		if key.begins_with("mv") and stage.visited.has(stage.label_frame(0,key)):
			movies+=1
	var after := "lab_ta17" if blade() else "lab_ta15e"
	if not labels.has("lab_ta19") or not labels.has(after) or movies!=28 or stage.visited.has(2329)!=blade() or stage.visited.has(2245)==blade() or not victories():
		fail("branch "+str(movies))
		return
	if stage.root.frame!=7504 or not stage.faults.is_empty():
		fail("end")
		return
	print("SY_ROUTE_P2 blade=",blade()," maps=",maps.size()," won=",won," flags=",flags," movies=",movies," words=",labels.size()," ticks=",stage.tick," errors=0")
	quit()
