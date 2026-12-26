extends VBoxContainer
## Read-only atlas inspector. Manual hand anchors stay local to the current
## preview and never change the character's sole pivot or the source artwork.
const Voice = preload("res://view/sy_footsteps.gd").Voice
# Grip centres read from the shipped attack cells, in source pixels. Future
# rig metadata overrides these readings. Click a cell to refine the current grip.
const GRIPS := {
	"imp_attack":[[132,146],[116,29],[185,113],[105,121]],
	"zy_attack":[[166,190],[175,106],[145,162],[141,180]],
	"flame_attack":[[193,214],[214,88],[198,198],[205,203]],
	"frost_attack":[[210,204],[151,73],[238,179],[165,195]],
	"possessed_attack":[[158,206],[237,49],[225,154],[150,186]],
	"lord_attack":[[200,195],[252,66],[222,166],[191,192]]
}
var host: Variant
var sprites: Dictionary
var clips: Dictionary
var character: OptionButton
var phase: OptionButton
var display: Control
var caption: Label
var play: Button
var slow: Button
var cross: Button
var player: AudioStreamPlayer
var paused_music: Array[WeakRef]=[]
var suspended_fades := false
var playing := true
var atlas: Texture2D
var cell: Vector2
var columns := 1
var indices := []
var frame := 0
var fps := 8.
var elapsed := 0.
var clip_id := ""
var anchors := {}
var target := Rect2()

func setup(inspector: CanvasLayer, catalog: Dictionary) -> void:
	host=inspector
	sprites=catalog
	clips=JSON.parse_string(FileAccess.get_file_as_string("res://assets/hd2d/anim/manifest.json"))
	var names := {}
	for key in sprites:
		names[key]=sprites[key].name+" · "+key
	var line: HBoxContainer=host.row(self)
	character=host.choice(line,names,250)
	phase=host.choice(line,{},168)
	host.button(line,"动作预览",_pose)
	character.item_selected.connect(func(_i): _phases())
	phase.item_selected.connect(func(_i): _pose())
	display=Control.new()
	display.custom_minimum_size=Vector2(540,254)
	display.draw.connect(_paint)
	display.gui_input.connect(_place)
	add_child(display)
	line=host.row(self)
	play=host.button(line,"暂停",_toggle)
	slow=host.button(line,"0.25×",display.queue_redraw)
	slow.toggle_mode=true
	cross=host.button(line,"挂点",display.queue_redraw)
	cross.toggle_mode=true
	host.button(line,"单帧",_step)
	caption=host.label(line,"")
	var portraits: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/hd2d_portraits.json")).portraits
	var portraits_by_path := {}
	for key in portraits:
		portraits_by_path[portraits[key].path]=portraits[key].name+" · "+key
	line=host.row(self)
	_still_menu(line,portraits_by_path,"立绘",220)
	var cutins := {}
	for key in host.view.ui.CUTINS:
		cutins[host.view.ui.CUTINS[key]]=key
	_still_menu(line,cutins,"Cut-in",148)
	var tracks := {}
	var bank: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/hd2d_audio_map.json"))
	for path in bank.measurements:
		if "/bgm/" in path:
			tracks[path]=path.get_file().get_basename().trim_prefix("bgm_")
	var speech := {}
	var book: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/hd2d_voice_manifest.json"))
	for part in ["part1","part2","barks"]:
		for id in book[part]:
			var entry: Dictionary=book[part][id]
			if entry.get("path","")!="":
				speech[entry.path]="%s · %s %s  %s"%[part,id,entry.speaker,str(entry.text).left(10)]
	line=host.row(self)
	_audio_menu(line,tracks,"配乐","music",210)
	host.button(line,"停止试听",stop_audio)
	_audio_menu(host.row(self),speech,"语音","voice",449)
	_phases()

func _still_menu(line: Node, rows: Dictionary, title: String, width: int) -> void:
	var menu: OptionButton=host.choice(line,rows,width)
	host.button(line,title,func():
		atlas=load(menu.get_selected_metadata())
		clip_id=""
		cell=atlas.get_size()
		columns=1
		indices=[0]
		frame=0
		display.queue_redraw())

func _audio_menu(line: Node, rows: Dictionary, title: String, group: String, width: int) -> void:
	var menu: OptionButton=host.choice(line,rows,width)
	host.button(line,"试听"+title,func(): audition(menu.get_selected_metadata(),group))

func audition(path: String, group: String) -> void:
	stop_audio()
	var rack: Variant=host.view.rack
	if not rack or rack.closing:
		host._note("试听需要 HD 模式")
		return
	# MusicTransition.advance reapplies stream_paused on every fade tick.
	suspended_fades=rack.is_processing()
	rack.set_process(false)
	player=Voice.start(rack,load(path),path,group)
	rack.voices[player].menu=true
	rack.apply_level(player)
	for other in rack.voices:
		if other!=player and rack.voices[other].group=="music" and not other.stream_paused:
			paused_music.append(weakref(other))
			other.stream_paused=true
	player.finished.connect(stop_audio,CONNECT_ONE_SHOT)
	host._note("试听  ·  "+path.get_file())

func stop_audio() -> void:
	var rack: Variant=host.view.rack
	if not rack or rack.closing:
		return
	if is_instance_valid(player) and rack.voices.has(player):
		rack.retire(player)
	player=null
	for ref in paused_music:
		var other: Variant=ref.get_ref()
		if other and rack.voices.has(other):
			other.stream_paused=false
	paused_music.clear()
	if suspended_fades:
		rack.set_process(true)
		suspended_fades=false

func _phases() -> void:
	var id: String=character.get_selected_metadata()
	var options := {}
	for pose in sprites[id].frames:
		if not pose.right(1).is_valid_int():
			options[pose]=pose
	for key in clips:
		if key.begins_with(id+"_"):
			var pose: String=key.trim_prefix(id+"_")
			options[pose]=pose
	host.fill(phase,options)
	_pose()

func select_pose(id: String, action: String) -> bool:
	if not sprites.has(id):
		return false
	character.select(sprites.keys().find(id))
	_phases()
	for i in phase.item_count:
		if action==phase.get_item_metadata(i):
			phase.select(i)
			_pose()
			print("[SY_MOD] preview ",clip_id," frames=",indices.size())
			return true
	return false

func _pose() -> void:
	var key: String=character.get_selected_metadata()
	var action: String=phase.get_selected_metadata()
	clip_id=key+"_"+action
	var data: Dictionary=sprites[key]
	indices=[]
	frame=0
	elapsed=0.
	_set_playing(true)
	if clips.has(clip_id):
		data=clips[clip_id]
		columns=int(data.get("cols",data.get("columns",1)))
		indices=range(int(data.frames))
		fps=float(data.fps)
		atlas=load("res://assets/hd2d/anim/"+data.file)
	else:
		columns=int(data.columns)
		for entry in data.get("walk_cycles",{}).get(action,[action]):
			indices.append(int(data.frames[entry][0]))
		fps=8.
		atlas=load("res://assets/hd2d/sprites/%s.png"%key)
	cell=Vector2(data.size[0],data.size[1]) if data.has("size") else Vector2(data.cell_w,data.cell_h)
	display.queue_redraw()

func _toggle() -> void:
	_set_playing(not playing)

func _set_playing(on: bool) -> void:
	playing=on
	play.text="暂停" if on else "播放"

func _step() -> void:
	_set_playing(false)
	frame=(frame+1)%indices.size()
	display.queue_redraw()

func _process(delta: float) -> void:
	if not is_visible_in_tree() or indices.size()<2 or not playing:
		return
	elapsed+=delta*fps*(.25 if slow.button_pressed else 1.)
	if elapsed>=1.:
		frame=(frame+int(elapsed))%indices.size()
		elapsed=fmod(elapsed,1.)
		display.queue_redraw()

func _place(event: InputEvent) -> void:
	if clip_id!="" and cross.button_pressed and event is InputEventMouseButton and event.pressed and target.has_point(event.position):
		anchors[clip_id+"/"+str(frame)]=((event.position-target.position)*cell/target.size).round()
		_set_playing(false)
		display.queue_redraw()

func _paint() -> void:
	if not atlas:
		return
	display.draw_rect(Rect2(Vector2.ZERO,display.size),Color("081b23"))
	var scale_fit := minf(display.size.x/cell.x,display.size.y/cell.y)
	var size_fit := cell*scale_fit
	target=Rect2((display.size-size_fit)*.5,size_fit)
	var i: int=indices[frame]
	var region := Rect2(Vector2(i%columns,i/columns)*cell,cell)
	display.texture_filter=Control.TEXTURE_FILTER_NEAREST if clip_id!="" else Control.TEXTURE_FILTER_LINEAR
	display.draw_texture_rect_region(atlas,target,region)
	caption.text="%d / %d"%[frame+1,indices.size()]
	if cross.button_pressed and clip_id!="":
		var key := clip_id+"/"+str(frame)
		var clip: Dictionary=clips.get(clip_id,{})
		var grips: Array=clip.get("weapon_anchors",GRIPS.get(clip_id,[]))
		var meta: Array=clip.get("frame_meta",[])
		var hand: Array=meta[frame].get("hand_pivot_px",[]) if frame<meta.size() else []
		var pos: Vector2=anchors.get(key,cell*Vector2(.41,.56))
		if not anchors.has(key):
			if hand.size()==2:
				pos=Vector2(hand[0],hand[1])
			elif frame<grips.size():
				pos=Vector2(grips[frame][0],grips[frame][1])
		var point := target.position+pos*scale_fit
		for axis in [Vector2.RIGHT,Vector2.DOWN]:
			display.draw_line(point-axis*13,point+axis*13,Color("ffca58"),2)
		caption.text+="  %d,%d"%[pos.x,pos.y]
		if not anchors.has(key) and hand.is_empty() and frame>=grips.size():
			caption.text+=" · 估算，点击校准"
