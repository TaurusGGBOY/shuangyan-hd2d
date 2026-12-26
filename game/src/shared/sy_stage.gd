extends "res://src/shared/sy_actions.gd"
## Display-list playback and event routing. Frame jumps are drained after the
## source action finishes. Changes to existing instances retain local state.
var part: String
var library: Dictionary
var timelines: Dictionary
var programs: Dictionary
var paths: Dictionary
var tick := 0
var rate := 12
var transitions := 0
var visited := {}
var sound_cues := {}
var stream_ids := {}
var cursor := Vector2(-1000,-1000)
var hit_filter: Callable

func load_part(selected: String) -> void:
	part = selected
	duplicate_clip = clone_sprite
	sound_cues.clear()
	stream_ids.clear()
	functions.clear()
	load_actions(part)
	library = read_table(part,"library")
	timelines = read_table(part,"timelines")
	programs = read_table(part,"programs")
	paths = read_table(part,"collision").paths
	rate = 12 if part=="part1" else 13
	hit_query = hit_test
	labels_for = label_frame
	for cue in read_table(part,"audio").events:
		var key := Vector2i(int(cue.sprite),int(cue.frame))
		if not sound_cues.has(key):
			sound_cues[key] = []
		sound_cues[key].append(cue)

func clone_sprite(owner: Clip, source: Clip, name: String, depth: int) -> void:
	var previous: Clip = owner.layers.get(depth)
	if previous!=null and previous.instance.has("name"):
		owner.named.erase(previous.instance.name)
	var child := Clip.new(source.id)
	child.instance = source.instance.duplicate()
	child.instance.merge({"dynamic":true,"depth":depth,"name":name,"placed":-1},true)
	child.parent = weakref(owner)
	owner.layers[depth]=child
	owner.named[name]=child
	if timelines.has(str(child.id)):
		seek(child,1)

func label_frame(id: int, label: String) -> int:
	return int(timelines[str(id)].labels.get(label,1))

func start(frame := 1) -> void:
	root = Clip.new()
	# The decompiler emits a bare initial label in 105/196. Only bind
	# a label actually present on this episode's dialogue timeline.
	var dialogue := "659" if part=="part1" else "1201"
	if timelines[dialogue].labels.has("lab_ta1"):
		root.fields.lab_ta1="lab_ta1"
	requested.clear()
	keys.clear()
	events.clear()
	seek(root,frame)
	flush()

func seek(c: Clip, number_: int) -> void:
	var placed: Array[Clip] = []
	place(c,number_,placed)
	# Frame actions run on the owner first, then on newly placed children.
	# In frame 550 the parent's gotoAndPlay(1) must not override the
	# blank enemy slot's frame 1 stop and accidentally load enemy 2.
	for obj in placed:
		for key in timelines[str(obj.id)].scripts.get(str(obj.frame),[]):
			run(key,obj)
		if stream_ids.has(obj.id):
			events.append(["stream",obj,obj.frame])
		for cue in sound_cues.get(Vector2i(obj.id,obj.frame),[]):
			events.append(["sound",cue])

func place(c: Clip, number_: int, placed: Array[Clip]) -> void:
	var timeline: Dictionary = timelines[str(c.id)]
	var dest := clampi(number_,1,int(timeline.length))
	if c.frame == dest:
		return
	var state := {}
	var begin := 1
	if dest>c.frame:
		begin = c.frame+1
	for depth in c.layers:
		var instance: Dictionary = c.layers[depth].instance
		if dest>c.frame or instance.has("dynamic"):
			state[depth]=instance
	for n in range(begin,dest+1):
		var diff: Variant = timeline.changes.get(str(n))
		if diff == null:
			continue
		for d in diff[0]:
			state.erase(int(d))
		for obj in diff[1]:
			state[int(obj.depth)] = obj
	var fresh: Array[Clip] = []
	var active := {}
	var order := state.keys()
	order.sort()
	c.named.clear()
	c.frame = dest
	c.last_tick = tick
	for d in order:
		var obj: Dictionary = state[d]
		var child: Clip = c.layers.get(d)
		if child==null or child.id!=int(obj.id) or obj.placed!=child.instance.placed:
			child = Clip.new(int(obj.id))
			child.parent = weakref(c)
			if timelines.has(str(child.id)):
				fresh.append(child)
		child.instance = obj
		active[d] = child
		if obj.has("name"):
			c.named[obj.name] = child
	c.layers = active
	placed.append(c)
	for child in fresh:
		place(child,1,placed)
	if c==root:
		visited[dest] = true

func flush() -> void:
	var count := 0
	while not requested.is_empty():
		var c: Clip = requested.pop_front()
		var dest := c.next
		c.next = 0
		if dest>0 and timelines.has(str(c.id)):
			seek(c,dest)
		count += 1
		if count>1000:
			faults.append("No stable frame at "+str(root.frame))
			requested.clear()
			return

func step() -> void:
	tick += 1
	events.clear()
	root.fields._xmouse = cursor.x
	root.fields._ymouse = cursor.y
	# Dispatch enterFrame before frame actions. Higher display depths
	# receive the event first. The NPC and exit on 757 maps 22 and 24
	# both write talk_fn, so display order here can block the entire story.
	dispatch_frame(root)
	advance(root)
	flush()

func dispatch_frame(c: Clip) -> void:
	if c.last_tick==tick:
		return
	var children := c.layers.values()
	children.reverse()
	for child in children:
		dispatch_frame(child)
	for key in c.instance.get("events",[]):
		run(key,c)

func advance(c: Clip) -> void:
	if c.last_tick==tick:
		return
	if c.id!=0 and not timelines.has(str(c.id)):
		return
	for child in c.layers.values():
		advance(child)
	if c.playing and c.next==0:
		var n := 1 if c.frame>=int(timelines[str(c.id)].length) else c.frame+1
		seek(c,n)

func keypress(key: String, code := 0, pressed := true) -> bool:
	if code:
		if pressed:
			keys[code] = true
		else:
			keys.erase(code)
	if not pressed:
		return false
	var ok := dispatch_key(root,key)
	flush()
	return ok

func dispatch_key(c: Clip, key: String) -> bool:
	for child in c.layers.values():
		if buttons.has(str(child.id)):
			for k in buttons[str(child.id)].events:
				var event: String = programs[k][0].event
				if event.begins_with("on(keyPress") and event.to_lower().replace("<","").replace(">","") == 'on(keypress "'+key.to_lower()+'")':
					run(k,c)
					return true
		elif dispatch_key(child,key):
			return true
	return false

func button_event(button: Clip, event: String) -> bool:
	if button==null or not buttons.has(str(button.id)):
		return false
	var child := button
	while child!=root:
		var owner: Clip = child.parent.get_ref() if child.parent else null
		if not owner or owner.layers.get(int(child.instance.depth))!=child:
			return false
		child=owner
	var handled := false
	for key in buttons[str(button.id)].events:
		var names: String = programs[key][0].event.trim_prefix("on(").trim_suffix(")")
		if event in names.split(", "):
			run(key,button.parent.get_ref())
			handled = true
	flush()
	return handled

func global_matrix(c: Clip) -> Transform2D:
	if c==root:
		return Transform2D.IDENTITY
	var owner: Clip = c.parent.get_ref() if c.parent else null
	return (global_matrix(owner) if owner else Transform2D.IDENTITY) * c.local_transform()

func symbol_rect(symbol: Dictionary) -> Rect2:
	var r: Array = symbol.rect
	return Rect2(r[0],r[1],r[2]-r[0],r[3]-r[1])

func bounds(c: Clip) -> Rect2:
	var m := global_matrix(c)
	var key := str(c.id)
	if library.has(key) and library[key].has("rect"):
		return m * symbol_rect(library[key])
	var result := Rect2()
	for child in c.layers.values():
		var r := bounds(child)
		if r.has_area():
			result = result.merge(r) if result.has_area() else r
	return result

func hit_test(c: Clip, args: Array) -> bool:
	if hit_filter.is_valid() and hit_filter.call(c,args):
		return false
	if args.size()==1:
		return args[0] is Clip and bounds(c).intersects(bounds(args[0]),true)
	return contains(c,Vector2(args[0],args[1]))

func contains(c: Clip, point: Vector2) -> bool:
	var id := str(c.id)
	if library.has(id) and library[id].has("rect"):
		var transform := global_matrix(c)
		if is_zero_approx(transform.determinant()):
			return false
		var q := transform.affine_inverse()*point
		if not symbol_rect(library[id]).has_point(q):
			return false
		if not paths.has(id):
			return true
		return filled(paths[id],q)
	for child in c.layers.values():
		if contains(child,point):
			return true
	return false

# Horizontal ray crossing for straight and quadratic segments. Maintain separate
# parity per fill; adjacent regions can share an edge with two different fills.
static func filled(contours: Array, q: Vector2) -> bool:
	var parity := {}
	for path in contours:
		var pts: Array = path.points
		var a := Vector2(pts[0][0],pts[0][1])
		var odd := false
		for i in range(1,pts.size()):
			var v: Array = pts[i]
			var b := Vector2(v[-2],v[-1])
			if v.size()==2:
				if (a.y>q.y)!=(b.y>q.y) and q.x<a.x+(b.x-a.x)*(q.y-a.y)/(b.y-a.y):
					odd = not odd
			else:
				var h := Vector2(v[0],v[1])
				var aa := a.y-2*h.y+b.y
				var bb := 2*(h.y-a.y)
				var cc := a.y-q.y
				var roots := []
				if absf(aa)<1e-8:
					if absf(bb)>1e-8:
						roots.append(-cc/bb)
				elif bb*bb>4*aa*cc:
					var delta := sqrt(bb*bb-4*aa*cc)
					roots = [(-bb+delta)/(2*aa),(-bb-delta)/(2*aa)]
				for t in roots:
					if t<0 or t>1 or (t==0 and bb<0) or (t==1 and bb+2*aa>0):
						continue
					if q.x < (1-t)*(1-t)*a.x+2*t*(1-t)*h.x+t*t*b.x:
						odd = not odd
			a = b
		if odd:
			for side in path.fill:
				if side>0:
					parity[side] = not parity.get(side,false)
	return parity.values().has(true)
