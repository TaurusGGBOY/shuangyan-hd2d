extends RefCounted
## Executes only the operations emitted by sy_compile.py. Flash numbers use doubles.
## Movie clips share their parent scope for button events but own local variables.

class Clip:
	var id: int
	var frame := 0
	var playing := true
	var next := 0
	var fields := {}
	var named := {}
	var layers := {}
	var instance := {}
	var last_tick := -1
	var parent: WeakRef
	var hover := false
	var down := false

	func _init(symbol := 0) -> void:
		id = symbol

	func local_transform() -> Transform2D:
		var m: Array = instance.get("matrix", [1,0,0,1,0,0])
		var t := Transform2D(Vector2(m[0],m[1]),Vector2(m[2],m[3]),Vector2(m[4],m[5]))
		t.origin = Vector2(fields.get("_x",m[4]),fields.get("_y",m[5]))
		if fields.has("_xscale"):
			t.x = t.x.normalized() * float(fields._xscale) / 100
		if fields.has("_yscale"):
			t.y = t.y.normalized() * float(fields._yscale) / 100
		if fields.has("_rotation"):
			var angle := deg_to_rad(float(fields._rotation))-t.get_rotation()
			t.x=t.x.rotated(angle)
			t.y=t.y.rotated(angle)
		return t

var root := Clip.new()
var actions: Dictionary
var buttons: Dictionary
var keys := {}
var shared := {"data":{}}
var rng := RandomNumberGenerator.new()
var faults: Array[String] = []
var requested: Array[Clip] = []
var events: Array = []
var hit_query: Callable
var labels_for: Callable
var runs := 0
var saved: Callable
var life_observer: Callable
var value_filter: Callable
var dialogue_observer: Callable
var payment_observer: Callable
var functions := {}
var parameters := {}
var duplicate_clip: Callable

func load_actions(part: String) -> void:
	actions = read_table(part,"actions")
	buttons = read_table(part,"buttons")

func read_table(part: String, table: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/%s/%s.json" % [part,table]))

func run(key: String, clip: Clip = root) -> void:
	runs += 1
	if actions.has(key):
		execute(actions[key],clip)
	else:
		faults.append("Missing program " + key)

func resolve(clip: Clip, path: String) -> Variant:
	if path in ["_root","/"]:
		return root
	if path in ["this",""]:
		return clip
	if path == "Key.Up":
		return 38
	if path == "true":
		return true
	if path == "false":
		return false
	if path == "undefined":
		return null
	var obj: Variant = clip
	var first := true
	for name in path.split("."):
		if first and parameters.has(name):
			obj=parameters[name]
			first=false
			continue
		first=false
		if name == "_root":
			obj = root
		elif name == "this":
			continue
		elif obj is Clip:
			if obj.named.has(name):
				obj = obj.named[name]
			elif name == "_x" or name == "_y":
				obj = obj.local_transform().origin[0 if name=="_x" else 1]
			else:
				obj = obj.fields.get(name)
		elif obj is Dictionary:
			obj = obj.get(name)
		elif obj is String and name == "length":
			obj = obj.length()
		else:
			return null
	return obj

func assign(clip: Clip, path: String, value: Variant) -> void:
	var pos := path.rfind(".")
	var obj: Variant = clip if pos < 0 else resolve(clip,path.left(pos))
	var name := path.substr(pos+1)
	if obj is Clip:
		if obj==root and value_filter.is_valid():
			value = value_filter.call(self,name,obj.fields.get(name),value)
		if obj==root and name.ends_with("_lif") and life_observer.is_valid():
			life_observer.call(self,name,obj.fields.get(name),value)
		var payment: bool= obj==root and name=="itm_mon" and payment_observer.is_valid()
		var before: Variant=obj.fields.get(name) if payment else null
		obj.fields[name] = value
		if payment and before!=null:
			payment_observer.call(clip.id,clip.frame,before,value)
		if obj==root and name=="all_talk" and dialogue_observer.is_valid():
			dialogue_observer.call(clip.id,clip.frame,root.fields.get("toux"),value,root.fields.get("scen_e"))
	elif obj is Dictionary:
		obj[name] = value
		if path=="myLSO.data.sfz_itm_esp" and saved.is_valid():
			saved.call(shared.data)

func number(x: Variant) -> float:
	if x == null:
		return 0.0
	if x is String:
		return x.to_float()
	return float(x)

func same(x: Variant,y: Variant) -> bool:
	if x == null or y == null:
		return x == null and y == null
	if typeof(x)==typeof(y):
		return x==y
	if x is String and not x.is_valid_float():
		return false
	if y is String and not y.is_valid_float():
		return false
	return number(x)==number(y)

func as_string(v: Variant) -> String:
	if v==null:
		return ""
	if v is float and v==floor(v):
		return str(int(v))
	return str(v)

func calculate(op: String, a: Variant, b: Variant) -> Variant:
	match op:
		"Add","+=": return number(a)+number(b)
		"Sub","-=": return number(a)-number(b)
		"Mult","*=": return number(a)*number(b)
		"Div","/=": return number(a)/number(b)
		"MatMult": return as_string(a)+as_string(b)
		"Gt": return number(a)>number(b)
		"Lt": return number(a)<number(b)
		"GtE": return number(a)>=number(b)
		"LtE": return number(a)<=number(b)
		"Eq": return same(a,b)
		"NotEq": return not same(a,b)
	faults.append("Unknown math " + op)
	return null

func evaluate(expr: Variant, clip: Clip) -> Variant:
	if not expr is Array:
		return expr
	match expr[0]:
		"read":
			return resolve(clip,expr[1])
		"Or","And":
			var want: bool = expr[0]=="Or"
			for i in range(1,expr.size()):
				if (true if evaluate(expr[i],clip) else false)==want:
					return want
			return not want
		"USub":
			return -number(evaluate(expr[1],clip))
		"Not":
			return not evaluate(expr[1],clip)
		"fn":
			var name: String = expr[1]
			var args := []
			for i in range(2,expr.size()):
				args.append(evaluate(expr[i],clip))
			match name:
				"Object": return {}
				"SharedObject.getLocal": return shared
				"Key.isDown": return keys.has(int(args[0]))
				"int": return int(number(args[0]))
				"Math.random": return rng.randf()
				"Number": return number(args[0])
				"random":
					var upper := int(number(args[0]))
					return rng.randi_range(0,upper-1) if upper>0 else 0
				"Math.abs": return absf(number(args[0]))
				"_root.getBytesLoaded","_root.getBytesTotal": return 1
			if name.ends_with(".charAt"):
				var text: Variant = resolve(clip,name.trim_suffix(".charAt"))
				var idx := int(number(args[0]))
				return text[idx] if text is String and idx>=0 and idx<text.length() else ""
			if name.ends_with(".hitTest"):
				var obj: Variant = resolve(clip,name.trim_suffix(".hitTest"))
				return obj is Clip and hit_query.is_valid() and hit_query.call(obj,args)
			faults.append("Unknown function " + name)
			return null
	return calculate(expr[0],evaluate(expr[1],clip),evaluate(expr[2],clip))

func invoke(clip: Clip, name: String, args: Array) -> void:
	var func_name := name.trim_prefix("_root.")
	if functions.has(func_name):
		var spec: Array = functions[func_name]
		var outer := parameters
		parameters={}
		for i in spec[2].size():
			parameters[spec[2][i]]=args[i] if i<args.size() else null
		execute(spec[3],root)
		parameters=outer
		return
	if name=="duplicateMovieClip" and duplicate_clip.is_valid():
		var source: Variant = resolve(clip,args[0]) if args[0] is String else args[0]
		if source is Clip:
			duplicate_clip.call(clip,source,str(args[1]),int(args[2]))
		return
	if name == "setProperty":
		assign(clip,args[0]+"."+args[1],number(args[2]))
		return
	var pos := name.rfind(".")
	var target: Variant = clip if pos<0 else resolve(clip,name.left(pos))
	var method := name.substr(pos+1)
	if method in ["hide","startDrag","stopAllSounds"]:
		events.append([method,clip.id,clip.frame])
		return
	if not target is Clip:
		return # Calls to a movie removed from the stage are inert in Flash.
	match method:
		"removeMovieClip":
			if target.instance.has("dynamic"):
				var parent: Clip = target.parent.get_ref()
				if parent!=null:
					parent.layers.erase(target.instance.depth)
					parent.named.erase(target.instance.name)
		"play","Play": target.playing = true
		"stop": target.playing = false
		"nextFrame","prevFrame","gotoAndPlay","gotoAndStop":
			var dest := 1
			if method=="nextFrame":
				dest = target.frame+1
			elif method=="prevFrame":
				dest = target.frame-1
			elif args[0] is String and not args[0].is_valid_int():
				dest = int(labels_for.call(target.id,args[0])) if labels_for.is_valid() else 1
			elif args[0]!=null:
				dest = maxi(1,int(number(args[0])))
			target.playing = method=="gotoAndPlay"
			target.next = dest
			if not target in requested:
				requested.append(target)
		_:
			faults.append("Unknown call " + method)

func execute(code: Array, clip: Clip) -> bool:
	for cmd in code:
		match cmd[0]:
			"define":
				functions[cmd[1]]=cmd
			"loop":
				while evaluate(cmd[1],clip):
					if execute(cmd[2],clip):
						break
			"indexed":
				var args := []
				for arg in cmd[3]:
					args.append(evaluate(arg,clip))
				invoke(clip,cmd[1]+as_string(resolve(clip,"i"))+"."+cmd[2],args)
			"if":
				for i in range(1,cmd.size()):
					if evaluate(cmd[i][0],clip):
						if execute(cmd[i][1],clip):
							return true
						break
			"switch":
				var key: Variant = evaluate(cmd[1],clip)
				var matched := false
				for item in cmd[2]:
					matched = matched or item[0]==null or same(key,evaluate(item[0],clip))
					if matched and execute(item[1],clip):
						break
			"break":
				return true
			"call":
				var args := []
				for arg in cmd[2]:
					args.append(evaluate(arg,clip))
				invoke(clip,cmd[1],args)
			_:
				var val: Variant = evaluate(cmd[2],clip)
				if cmd[0]!="=":
					val = calculate(cmd[0],resolve(clip,cmd[1]),val)
				assign(clip,cmd[1],val)
	return false
