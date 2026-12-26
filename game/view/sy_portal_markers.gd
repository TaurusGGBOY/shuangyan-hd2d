extends RefCounted
## A marker belongs to a live contact, including the branch that starts a movie
## instead of writing map_n. Never execute an action or change the display list.
const Stage = preload("res://src/shared/sy_stage.gd")
const Builder = preload("res://view/sy_map_builder_3d.gd")
const PLAY_AREA := Rect2(0,0,500,350)
const MARGIN := Vector2(20,13)

# The two map symbols wrap every door program in if (this.hitTest(_root.rw)).
# Read the inner branch predicates with the game's own AS comparison rules.
# Only a real refusal gets a seal. A dormant trigger has no visible effect.
static func _branch(stage: Stage, clip: Stage.Clip, commands: Array) -> String:
	for cmd in commands:
		if cmd[0]=="if":
			for i in range(1,cmd.size()):
				if stage.evaluate(cmd[i][0],clip):
					var result := _branch(stage,clip,cmd[i][1])
					if result!="":
						return result
					break
		elif cmd[0]=="=":
			if cmd[1]=="_root.sel_tp" and int(cmd[2]) in [1,2,3]:
				return "open"
			if cmd[1]=="_root.core_talk":
				return "locked"
	return ""

static func status(stage: Stage, clip: Stage.Clip) -> String:
	for key in clip.instance.get("events",[]):
		for cmd in stage.actions.get(key,[]):
			if cmd[0]=="if" and cmd[1][0]==["fn","this.hitTest",["read","_root.rw"]]:
				return _branch(stage,clip,cmd[1][1])
	return ""

static func collect(stage: Stage, map: Stage.Clip, row: Dictionary) -> Array:
	var result := []
	var id := 193 if stage.part=="part1" else 277
	var excluded: Array=row.get("excluded_exit_depths",[])
	var field: bool=map==stage.root.named.get("zd_map")
	var body := Rect2()
	if field:
		body=stage.bounds(stage.root.named.rw)
		body.position-=stage.global_matrix(stage.root.named.rw).origin
	for door: Stage.Clip in map.layers.values():
		if door.id!=id or not door.fields.get("_visible",true) or door.instance.depth in excluded:
			continue
		var state := status(stage,door)
		if state=="":
			continue
		var box := stage.bounds(door)
		# On field 2 the door itself starts at y=357.8, but its contact
		# includes the final row of this page. Show the direction before
		# the forced scroll lands the player one step from the transition.
		if field and not PLAY_AREA.intersects(contact(box,body),true):
			continue
		result.append({"depth":int(door.instance.depth),"state":state,"box":box})
	return result

static func direction(point: Vector2) -> Vector2:
	var borders := [point.x,500.-point.x,point.y,350.-point.y]
	if borders.min()<=45.:
		return [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN][borders.find(borders.min())]
	return Vector2.ZERO

static func contact(box: Rect2, body: Rect2) -> Rect2:
	# AS hitTest(rw) tests intersecting bounds, not a point at the feet.
	return Rect2(box.position-body.end,box.size+body.size)

static func anchor(box: Rect2, body: Rect2, transform: Transform2D, row: Dictionary, reserved: Array[Rect2]=[]) -> Vector2:
	# Choose a visible ground cell inside the effective contact range. For
	# edge events outside the 500x350 aperture, follow their approach lane
	# to its last visible cell. Never alter the AS hitbox to fit the artwork.
	var hit := contact(box,body)
	var aim := box.get_center().clamp(MARGIN,PLAY_AREA.end-MARGIN)
	var inverse := transform.affine_inverse()
	var local := inverse*aim
	var origin := Vector2(row.origin[0],row.origin[1])
	var cell := float(row.cell)
	var area := inverse*hit
	var start := Vector2i(((area.position.min(local)-origin)/cell).floor())-Vector2i(2,2)
	var end := Vector2i(((area.end.max(local)-origin)/cell).ceil())+Vector2i(2,2)
	var cost := INF
	var choice := Vector2.INF
	for j in range(maxi(0,start.y),mini(row.grid.size(),end.y)):
		for i in range(maxi(0,start.x),mini(row.grid[0].length(),end.x)):
			if Builder.level(row,i,j)!=0.:
				continue
			var sample := origin+(Vector2(i,j)+Vector2(.5,.5))*cell
			var point := transform*sample
			var safe := point.clamp(MARGIN,PLAY_AREA.end-MARGIN)
			# At a corner, pulling a valid edge cell into the camera
			# aperture can move it onto an adjacent wall (19, 31).
			var index := Vector2i(((inverse*safe-origin)/cell).floor())
			if Builder.level(row,index.x,index.y)!=0.:
				continue
			var closest := safe.clamp(hit.position,hit.end)
			var distance := safe.distance_squared_to(closest)*80.+safe.distance_squared_to(aim)
			var footprint := Rect2(safe-Vector2(20,11),Vector2(40,22))
			for obstacle: Rect2 in reserved:
				distance+=footprint.intersection(obstacle).get_area()*12.
			if distance<cost:
				cost=distance
				choice=inverse*safe
	return choice
