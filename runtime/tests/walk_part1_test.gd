extends "res://tests/route_part1_test.gd"
## Search the original 5 px movement lattice and replay the chosen direction
## keys through 657. No writes to avatar coordinates or story fields.
const DIR := [Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT]
const NAMES := ["Up","Right","Down","Left"]
const CODES := [38,39,40,37]
var walked := 0

func approach(trigger: Stage.Clip) -> bool:
	var r := stage.root
	var rw: Stage.Clip = r.named.rw
	var start := rw.local_transform().origin
	var footprint := stage.bounds(rw)
	footprint.position-=start
	var target := stage.bounds(trigger)
	var avoid := []
	var bg: Stage.Clip = r.named.bj_d
	for zone in bg.layers.values():
		if zone==trigger:
			continue
		for key in zone.instance.get("events",[]):
			if "sel_tp" in str(stage.actions[key]):
				avoid.append(stage.bounds(zone))
	var wall: Stage.Clip = bg.named.don
	var costs := {}
	var todo := {0:[start]}
	var previous := {start:-1}
	var path := []
	var goal := target.get_center()
	var found := false
	while not todo.is_empty():
		var priority: int = todo.keys().min()
		var p: Vector2 = todo[priority].pop_back()
		if todo[priority].is_empty():
			todo.erase(priority)
		var body := Rect2(p+footprint.position,footprint.size)
		if body.intersects(target,true):
			found=true
			while p!=start:
				var move: int = previous[p]
				path.push_front(move)
				p-=5*DIR[move]
			break
		if p!=start and avoid.any(func(box):return body.intersects(box,true)):
			continue
		for n in 4:
			var q: Vector2 = p+5*DIR[n]
			if previous.has(q) or not Rect2(q+footprint.position,footprint.size).intersects(Rect2(0,0,500,350)):
				continue
			var sample: Vector2 = q+5*DIR[n]
			if not costs.has(sample):
				costs[sample]=stage.contains(wall,sample)
			if costs[sample]:
				continue
			previous[q]=n
			var h := roundi(q.distance_to(goal))
			if not todo.has(h):
				todo[h]=[]
			todo[h].append(q)
	if not found:
		print("SY_UNREACHED ",[start,footprint,target,previous.size()])
		return false
	var index := 0
	while index<path.size():
		var n: int = path[index]
		var length := 1
		while index+length<path.size() and path[index+length]==n:
			length+=1
		var begin := rw.local_transform().origin
		if not stage.keypress(NAMES[n],CODES[n]):
			return false
		for tick in length:
			stage.step()
		stage.keypress(NAMES[n],CODES[n],false)
		stage.step()
		index+=length
		walked+=length
		if r.frame!=535 or not rw.local_transform().origin.is_equal_approx(begin+5*length*DIR[n]):
			print("SY_DETOUR ",[n,length,begin,rw.local_transform().origin,r.frame])
			return false
	if r.fields.map_n==23:
		print("SY_WALK steps=",walked)
	return stage.bounds(rw).intersects(target,true)
