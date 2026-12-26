extends SceneTree
## Continuous upper story. Test positioning only moves rw to the selected
## trigger. Every branch, flag, battle, reward and destination is set by AS.
const Stage = preload("res://src/shared/sy_stage.gd")
const Battle = preload("res://tests/battle_part1_test.gd")
const ROUTE := [
	[15,111],[14,111],[13,111],[12,111],[4,115],[12,113],[13,113],[14,115],[16,113],[17,113],
	[18,111],[17,111],[16,111],[14,113],[20,111],[21,111],[1,111],[2,111],[3,113],
	[24,119],[19,113,"lab_ta8"],[19,111],[24,115],[12,113],[25,113],[26,117],
	[27,111],[38,117],[28,113],[29,113],[30,113],[24,117],[5,113],
	[6,113,"lab_ta16"],[6,115,"lab_ta18"],[7,113],[8,113],[9,113,"lab_ta21"],
	[9,111],[8,115],[10,113,"lab_ta20"],[32,111],[8,117],[11,113,"lab_ta23"],
	[33,111],[8,111],[7,111],[5,111],[24,113],[30,111],[31,115,"lab_ta27"],
	[34,119,"lab_ta28"],[34,115],[35,113],[36,113],[37,113],[20,111],[21,111],
	[22,113,"lab_ta31"],[22,111],[21,113],[20,113],[23,111]
]
var stage := Stage.new()
var movies := {}
var won := 0
var steps := 0
var progress := []

func click(parent: Stage.Clip, id: int, event := "press") -> bool:
	for obj in parent.layers.values():
		if obj.id==id:
			return stage.button_event(obj,event)
	return false

func advance() -> bool:
	var r := stage.root
	var v := r.fields
	for i in 6500:
		if r.frame==4131 or (r.frame==535 and not r.playing):
			return true
		if not r.playing:
			if Battle.DECISIONS.has(r.frame):
				if r.frame==648:
					won+=1
				if not click(r,Battle.DECISIONS[r.frame]):
					return false
			elif r.frame in [560,570]:
				for n in 3:
					if v[["ema_del","emb_del","emc_del"][n]]==0:
						click(r,(1092 if r.frame==560 else 1124)+n)
						break
			elif r.frame==546 and not r.named.big_cj.playing:
				var world: Variant = r.named.big_cj
				var id := 717 if v.map_n==20 else 716
				if not click(world,id,"release"):
					print("SY_MAP_CHOICE ",world.frame," ",world.layers.values().map(func(x): return x.id))
					return false
			elif r.frame==677:
				return false
			elif i%4==0:
				stage.keypress("Space")
		stage.step()
		steps+=1
		if v.get("mov_n",0)>1 and stage.visited.has(stage.label_frame(0,"mv_%d"%v.mov_n)):
			movies[int(v.mov_n)]=true
		if v.has("scen") and (progress.is_empty() or progress[-1]!=v.scen):
			progress.append(v.scen)
	return false

func approach(trigger: Stage.Clip) -> bool:
	var p := stage.bounds(trigger).get_center()
	stage.root.named.rw.fields._x=p.x
	stage.root.named.rw.fields._y=p.y
	return true

func enter(row: Array) -> bool:
	var r := stage.root
	var v := r.fields
	if r.frame!=535 or v.map_n!=row[0] or r.named.bj_d.frame!=row[0]:
		return false
	var trigger: Variant = r.named.bj_d.layers.get(row[1])
	if trigger==null:
		return false
	if not approach(trigger):
		return false
	if row.size()==3:
		stage.step()
		if v.word_lab!=row[2] or not stage.keypress("Space"):
			return false
	else:
		stage.keypress("Left",37)
		stage.step()
		stage.keypress("Left",37,false)
	return advance()

func report(index: int) -> void:
	var v := stage.root.fields
	print("SY_ROUTE index=",index," frame=",stage.root.frame," map=",v.get("map_n")," flags=",progress,
		" won=",won," steps=",steps," word=",v.get("word_lab")," hp=",[v.get("qs_min_lif"),v.get("yh_min_lif")]," faults=",stage.faults)
	quit(1)

func _init() -> void:
	stage.load_part("part1")
	stage.rng.seed=3248
	stage.start()
	for tick in 60:
		if stage.root.frame==41:
			break
		stage.step()
	if not click(stage.root,28,"release") or not advance():
		report(-1)
		return
	for i in ROUTE.size():
		if not enter(ROUTE[i]):
			report(i)
			return
	if stage.root.frame!=4131 or stage.root.fields.scen!=15 or not stage.faults.is_empty() or won!=4 or movies.size()!=13 or progress.map(func(n): return int(n))!=range(16):
		report(ROUTE.size())
		return
	print("SY_ROUTE_P1 movies=",movies.size()," steps=",steps," flags=",progress," won=",won," errors=0")
	quit()
