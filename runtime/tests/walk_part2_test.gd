extends "res://tests/route_part2_test.gd"
## Walk the normal map lattice using 1199 and 349/350. The six battle
## zones still use the contact fixtures from the base route.
const DIR := [Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT]
const NAMES := ["Up","Right","Down","Left"]
const CODES := [38,39,40,37]
var walked := 0
var walked_maps := {}

func enter(row: Array) -> bool:
	# The edge of NPC 319 can be reached without stepping into exit 203.
	if row==[15,199] and stage.root.fields.map_n==13 and stage.root.fields.scen==6:
		return true
	if row==[43,199]:
		return super.enter([43,201,0])
	if row==[47,203] or row==[48,203]:
		return super.enter([row[0],207])
	return super.enter(row)

func approach(trigger: Stage.Clip) -> bool:
	var r := stage.root
	if r.frame==359:
		return super.approach(trigger)
	var rw: Stage.Clip = r.named.rw
	var bg: Stage.Clip = r.named.bj_d
	var walls := [bg.named.don]
	if bg.named.has("rw_layer") and bg.named.rw_layer.named.has("don"):
		walls.append(bg.named.rw_layer.named.don)
	var start := rw.local_transform().origin
	var body := stage.bounds(rw)
	body.position-=start
	var target := stage.bounds(trigger)
	var avoid := []
	for zone in bg.layers.values():
		if zone==trigger or (bg.frame==17 and zone.instance.depth==203 and r.fields.scen!=4):
			continue
		if bg.frame in [19,20] and zone.instance.depth==201 and r.fields.scen!=9:
			continue
		if bg.frame==19 and zone.instance.depth==199 and r.fields.scen==10:
			continue
		for key in zone.instance.get("events",[]):
			if "sel_tp" in str(stage.actions[key]):
				avoid.append(stage.bounds(zone))
	# Some exit rectangles sit beyond y=350. Bound the search by the
	# authored entrance, viewport and destination, not the viewport alone.
	var limits := Rect2(0,0,500,350).expand(start).merge(target)
	var previous := {start:[]}
	var todo := {0:[start]}
	var costs := {}
	var path := []
	var goal := target.get_center()
	var found := false
	while not todo.is_empty():
		var priority: int = todo.keys().min()
		var p: Vector2 = todo[priority].pop_back()
		if todo[priority].is_empty():
			todo.erase(priority)
		var box := Rect2(body.position+p,body.size)
		if box.intersects(target,true):
			found=true
			while p!=start:
				if not previous.has(p) or path.size()>previous.size():
					return false
				var move: int = previous[p][0]
				path.push_front(move)
				p=previous[p][1]
			break
		if p!=start and avoid.any(func(a):return a.intersects(box,true)):
			continue
		for n in 4:
			var q: Vector2 = p+5*DIR[n]
			if previous.has(q) or not Rect2(q+body.position,body.size).intersects(limits):
				continue
			var sample: Vector2 = q+5*DIR[n]
			if not costs.has(sample):
				costs[sample]=walls.any(func(w): return stage.contains(w,sample))
			if costs[sample]:
				continue
			previous[q]=[n,p]
			var h := roundi(q.distance_to(goal))
			if not todo.has(h):
				todo[h]=[]
			todo[h].append(q)
	if not found:
		print("UNREACHED ",[start,target,previous.size(),avoid])
		return false
	var i := 0
	while i<path.size():
		var n: int = path[i]
		var length := 1
		while i+length<path.size() and path[i+length]==n:
			length+=1
		var begin := rw.local_transform().origin
		if not stage.keypress(NAMES[n],CODES[n]):
			return false
		for tick in length:
			stage.step()
		stage.keypress(NAMES[n],CODES[n],false)
		stage.step()
		i+=length
		walked+=length
		if r.frame!=348 or not rw.local_transform().origin.is_equal_approx(begin+5*length*DIR[n]):
			print("DETOUR ",[n,length,begin,rw.local_transform().origin,r.frame])
			return false
	walked_maps[bg.frame]=true
	if bg.frame==72:
		if walked_maps.size()!=69:
			return false
		print("SY_WALK_P2 maps=",walked_maps.size()," steps=",walked)
	return stage.bounds(rw).intersects(target,true)
