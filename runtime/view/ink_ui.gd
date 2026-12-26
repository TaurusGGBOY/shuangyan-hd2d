extends RefCounted
## Geometry is shared between rendering and picking. Verified saves use
## the original Flash load button. Empty slots keep the current game intact.
const FONT=preload("res://fonts/WenKai.ttf")
const INK := Color("10282bf6")
const GOLD := Color("dbb678")
const PAPER := Color("faedcc")
const JADE := Color("94d3c0")
const RED := Color("a03e2b")
const START := {"part1":28,"part2":91}
const LOAD := {"part1":32,"part2":96}
var page := ""
var hot := ""
var held := ""
var music := 75
var effects := 85
var muted := false
var shake := true
const GROUPS := ["we","he","ar","gl","bo","ay","esp"]
const TITLES := ["手拿","头带","身穿","手饰","脚穿","法宝","特殊"]
var category := 0
var selected := 0
var names := {}
var intros := {}
var limits := {}
var special := {}
var logbook: Array[Dictionary]=[]
var first := 0
var talk_sprite := 0
var dialogue_frame := 0
const Gallery = preload("res://view/portrait_gallery.gd")
const HUD = preload("res://view/sy_hud_overlay.gd")
var hud := HUD.new()
var episode := ""
var voice := 90
var master := 100
var retro_audio := false
var voice_replay_request := {}
var slot_cards := []
const Session = preload("res://view/sy_session_menu.gd")
var session := Session.new()
var title_index := 0
var menu_index := 0
var equip_zone := 0
var equip_index := 0
var pending_gear := -1
var equip_notice := ""
var equip_notice_until := 0
var equip_rects := {}
var equip_mouse := false
var history_row := 0
var cutscene_index := 0
var menu_bg: Texture2D
var wordmark: Texture2D
const CUTINS := {
	"qs":"res://assets/hd2d/cutins/cutin_qs.png",
	"qs2":"res://assets/hd2d/cutins/cutin_qs2.png",
	"yh":"res://assets/hd2d/cutins/cutin_yh.png",
	"boss":"res://assets/hd2d/cutins/cutin_boss.png"
}
var cutins := {}
const LINES_PER_PAGE := 3

func setup(stage: Variant) -> void:
	page=""
	held=""
	hot=""
	names.clear()
	intros.clear()
	limits.clear()
	special.clear()
	# Some awards change only the icon frame. Its original label is still visible in Z.
	var icons: Dictionary=stage.timelines["2001" if stage.part=="part1" else "3729"]
	for frame in icons.changes:
		for placed in icons.changes[frame][1]:
			var symbol: Dictionary=stage.library.get(str(placed.id),{})
			if symbol.get("type")=="text" and not special.has(frame):
				special[frame]=symbol.text
	category=0
	selected=0
	for row in stage.read_table(stage.part,"items").restrictions:
		var cell := str(row.slot)+str(int(row.index))
		if not limits.has(cell):
			limits[cell]={}
		limits[cell][row.actor]=row.allowed
	logbook.clear()
	dialogue_frame=0
	first=0
	talk_sprite=659 if stage.part=="part1" else 1201
	episode=stage.part
	hud.setup(stage)
	session=Session.new()
	voice_replay_request={}
	slot_cards.clear()
	title_index=0
	menu_index=0
	equip_zone=0
	equip_index=0
	pending_gear=-1
	equip_notice=""
	equip_rects.clear()
	equip_mouse=false
	history_row=0
	cutscene_index=0
	stage.dialogue_observer=remember
	for row in stage.read_table(stage.part,"equipment"):
		if row.stats.has("nam"):
			var key := str(row.slot)+str(int(row.frame))
			names[key]=row.stats.nam
			intros[key]=row.stats.get("intro","")

func should_suppress_flash_node(stage: Variant, clip: Variant) -> bool:
	return hud.should_suppress_flash_node(stage,clip)

func set_voice_playing(active: bool) -> void:
	hud.voice_playing=active

func take_voice_replay_request() -> Dictionary:
	var request := voice_replay_request
	voice_replay_request={}
	return request

# Called from the battle renderer's draw pass. It owns the timing and move name.
# Progress is normalized to 0..1 and never changes the Flash timeline.
func draw_cutin(v: CanvasItem, actor: String, move: String, progress: float,
		frame := Rect2(94,6,271,55)) -> void:
	if not CUTINS.has(actor) or progress<=0 or progress>=1:
		return
	if not cutins.has(actor):
		cutins[actor]=load(CUTINS[actor])
	var art: Texture2D=cutins[actor]
	var amount := smoothstep(0.0,.16,minf(progress,1-progress))
	frame.position.x-=minf(64.,frame.position.x+58.)*(1-amount)
	var source := art.get_size()
	var height := minf(source.y,source.x*frame.size.y/frame.size.x)
	var crop := Rect2(0,(source.y-height)*.5,source.x,height)
	v.draw_rect(frame,Color(.02,.04,.06,.85*amount))
	v.draw_texture_rect_region(art,frame,crop,Color(1,1,1,amount))
	v.draw_line(frame.position,Vector2(frame.end.x,frame.position.y),GOLD,1.2,true)
	v.draw_line(Vector2(frame.position.x,frame.end.y),frame.end,GOLD,1.2,true)
	if not move.is_empty():
		label(v,frame,move,23,GOLD)

func remember(sprite: int, frame: int, portrait: Variant, words: Variant, story_e: Variant) -> void:
	if sprite!=talk_sprite:
		return
	dialogue_frame=frame
	if words==null or str(words)=="":
		hud.clear_talk()
		return
	var entry := profile(portrait,frame,story_e)
	entry.merge({"part":episode,"frame":frame,"toux":portrait,"words":str(words)})
	logbook.append(entry)
	hud.speak(entry)

# Resolve at the time of the speech. Later costume changes must not alter history.
func profile(portrait: Variant, frame: int, story_e: Variant) -> Dictionary:
	var choice := Gallery.choice_for(episode,portrait,frame)
	var entry := {"key":choice.get("key",""),"right":choice.get("side","l")=="r",
		"shape":int(choice.get("shape",0)),"system_toast":choice.get("system_toast",false)}
	if story_e!=null and int(story_e)==0 and choice.has("scen_e_zero"):
		entry.key=choice.scen_e_zero
		entry.shape=int(choice.alternate_shape)
	entry.name=choice.get("name",Gallery.data.portraits.get(entry.key,{}).get("name",""))
	entry.speaker=choice.get("speaker",null)
	return entry

func draw_history(v: Variant) -> void:
	panel(v,Rect2(19,15,462,320))
	label(v,Rect2(48,21,404,23),"前 尘   ·   对 白 回 看",16,GOLD)
	if logbook.is_empty():
		label(v,Rect2(80,152,340,30),"暂无对白",14)
	else:
		for i in mini(LINES_PER_PAGE,logbook.size()-first):
			var entry: Dictionary=logbook[first+i]
			var y := 49+i*78
			var row_focus: bool=(i==clampi(history_row,0,maxi(0,mini(LINES_PER_PAGE,logbook.size()-first)-1)))
			panel(v,Rect2(30,y,440,74),Color("254e50") if row_focus else Color("183638"))
			if row_focus:
				v.draw_rect(Rect2(30,y,440,74),GOLD,false,1.3)
			if entry.system_toast:
				hud.ornament(v,Vector2(68,y+34),8,GOLD)
			else:
				bust(v,entry.key,Rect2(35,y+3,64,67),false)
			label(v,Rect2(105,y+4,100,16),entry.name if not entry.system_toast else "江湖纪事",11,GOLD,HORIZONTAL_ALIGNMENT_LEFT)
			paragraph(v,Rect2(105,y+23,354,47),entry.words,11,15)
		label(v,Rect2(145,280,210,15),"%d – %d  /  %d · ↑↓ 换行 · R/Enter 重听"%[first+1,mini(logbook.size(),first+LINES_PER_PAGE),logbook.size()],9,JADE)

func bust(v: Variant, key: String, bounds: Rect2, right:=false, tint:=Color.WHITE) -> void:
	var icon: Texture2D=v.gallery.portrait(key)
	if icon==null:
		return
	var extent := icon.get_size()
	var box := extent*minf(bounds.size.x/extent.x,bounds.size.y/extent.y)
	var corner := Vector2(bounds.get_center().x-box.x*.5,bounds.end.y-box.y)
	# Keep Qing Shuang's asymmetric heterochromia (right eye ice-blue, left eye obsidian) unmirrored.
	if right and key not in ["qs","qs2","qs_echo","qs_side","qs2_side","qs_echo_side"]:
		box.x=-box.x
	v.draw_set_transform_matrix(Transform2D.IDENTITY.scaled(Vector2.ONE/4))
	v.draw_texture_rect(icon,Rect2(corner*4,box*4),false,tint)
	v.draw_set_transform_matrix(Transform2D.IDENTITY)

func panel(c: CanvasItem, box: Rect2, tint:=INK, opacity:=1.0) -> void:
	var a := Color(1,1,1,opacity)
	var tl := box.position
	var br := box.end
	var tr := Vector2(br.x,tl.y)
	var bl := Vector2(tl.x,br.y)
	var light := tint.lightened(.055)*a
	var dark := tint.darkened(.26)*a
	c.draw_rect(Rect2(tl+Vector2(.6,1.1),box.size),Color("040e11a0")*a)
	c.draw_polygon(PackedVector2Array([tl,tr,br,bl]),PackedColorArray([light,tint*a,dark,tint.darkened(.13)*a]))
	# Echo the title landscape as a pale ink wash beneath the larger scrolls.
	if box.size.x>=300 and box.size.y>=70 and menu_bg!=null:
		var source := menu_bg.get_size()
		var height := minf(source.y,source.x*box.size.y/box.size.x)
		var region := Rect2(0,(source.y-height)*.68,source.x,height)
		c.draw_texture_rect_region(menu_bg,box.grow(-2),region,Color(1,1,1,.20)*a)
	c.draw_rect(box.grow(-.8),Color("dbba79bb")*a,false,.52)
	if minf(box.size.x,box.size.y)<24:
		return
	c.draw_rect(box.grow(-2.2),Color("ebc88247")*a,false,.35)
	for point: Vector2 in [tl,tr,br,bl]:
		var x := Vector2(1 if point.x==tl.x else -1,0)
		var y := Vector2(0,1 if point.y==tl.y else -1)
		var p := point+(x+y)*2.3
		c.draw_polyline(PackedVector2Array([p+y*7,p+y*3,p+(x+y)*3,p+x*3,p+x*8]),GOLD*a,.72,true)
		hud.ornament(c,p,1.35,GOLD*a)

func label(c: CanvasItem, box: Rect2, line: String, px:=12, ink:=PAPER, align:=HORIZONTAL_ALIGNMENT_CENTER) -> void:
	if line.is_empty():
		return
	c.draw_set_transform_matrix(Transform2D.IDENTITY.scaled(Vector2.ONE/3))
	var size := px*3
	var width := FONT.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	if width>box.size.x*3:
		size=maxi(1,floori(size*box.size.x*3/width))
	var at := (box.position+Vector2(0,box.size.y*.5))*3+Vector2(0,size*.33)
	c.draw_string(FONT,at,line,align,box.size.x*3,size,ink)
	c.draw_set_transform_matrix(Transform2D.IDENTITY)

func paragraph(v: CanvasItem, box: Rect2, words: String, px: int, spacing: int) -> void:
	var lines := PackedStringArray()
	var limit := floori(box.size.x/px)
	for segment in words.replace("\n"," ").split(" ",false):
		for k in range(0,segment.length(),limit):
			lines.append(segment.substr(k,limit))
	var dy := minf(spacing,box.size.y/maxi(1,lines.size()))
	for j in lines.size():
		label(v,Rect2(box.position+Vector2(0,j*dy),Vector2(box.size.x,dy)),lines[j],mini(px,int(dy)),PAPER,HORIZONTAL_ALIGNMENT_LEFT)

func cells(v: Variant) -> Array:
	if page=="history":
		var actions := [["close",Rect2(196,298,108,25),"返回    Esc"]]
		if first>0:
			actions.append(["older",Rect2(60,298,96,25),"上一页"])
		if first+LINES_PER_PAGE<logbook.size():
			actions.append(["newer",Rect2(344,298,96,25),"下一页"])
		for i in mini(LINES_PER_PAGE,logbook.size()-first):
			if v.rack.voice_player.has_line(episode,logbook[first+i].frame):
				actions.append(["replay"+str(i),Rect2(358,53+i*78,103,17),"R/Enter 重听配音"])
		return actions
	if page in ["settings","confirm"]:
		return session.cells(v)
	if page in ["save","load"]:
		var actions := [["confirm",Rect2(130,267,111,25),"存入   Enter" if page=="save" else "读取   Enter"],
			["close",Rect2(255,267,111,25),"返回   Esc"]]
		for i in 3:
			actions.append(["slot"+str(i+1),Rect2(93,78+i*59,314,49),"第 %d 槽    ·    %s      F%d"%[i+1,slot_cards[i],i+1]])
		return actions
	if page=="party":
		return [["bag",Rect2(113,280,118,27),"行 囊   →"],["close",Rect2(266,280,118,27),"返 回    Esc"]]
	if page=="bag":
		var tabs := [["party",Rect2(51,291,123,26),"队 伍"],["close",Rect2(326,291,123,26),"返 回    Esc"]]
		if GROUPS[category]!="esp":
			tabs.append(["equip",Rect2(188,291,124,26),"换 装    Z"])
		for i in GROUPS.size():
			tabs.append(["group"+str(i),Rect2(42+60*i,60,56,24),TITLES[i]])
		return tabs
	var list := []
	if v.at_title():
		list=[["new",Rect2(59,138,146,28),"初入江湖   Enter"],
			["load",Rect2(59,172,146,28),"读取存档    L"],
			["switch",Rect2(59,206,146,28),"切换下部   Tab" if episode=="part1" else "切换上部   Tab"]]
		if episode=="part2":
			list.append(["inherit",Rect2(59,240,146,28),"继承上部    I"])
		list.append(["settings",Rect2(59,274 if episode=="part2" else 240,146,26),"设 置    Esc"])
	return list

func settings_order(v: Variant) -> Array:
	return session.order(v)

# Keep one clickable menu target in exploration, dialogue, cutscenes and battle.
# Match the HUD's portal avoidance offset in both the draw and input passes.
func menu_rect(v: Variant) -> Rect2:
	if page!="" or v.at_title() or in_equipment(v.stage) or v.completed:
		return Rect2()
	if v.in_exploration():
		var hint: Rect2=hud.menu_hint_rect(v)
		if not hint.has_area():
			return Rect2()
		return Rect2(hint.position,Vector2(64,hint.size.y))
	return Rect2(426,8,64,20)

func cutscene_buttons(v: Variant) -> Array:
	var out := []
	if not v.Cutscene.active(v.stage):
		return out
	var upper: bool=v.stage.part=="part1"
	var restart_id := 98 if upper else 163
	var stack := [[v.stage.root,Transform2D.IDENTITY]]
	while not stack.is_empty():
		var pair: Array=stack.pop_back()
		var clip: Variant=pair[0]
		var base: Transform2D=pair[1]
		if not clip.fields.get("_visible",true) or clip.instance.has("mask_to"):
			continue
		var alpha: float=clip.fields.get("_alpha",clip.instance.get("color",{}).get("alphaMultTerm",256))
		if alpha<=0.0:
			continue
		var m: Transform2D=base*clip.local_transform()
		var sym: Dictionary=v.stage.library.get(str(clip.id),{})
		if sym.is_empty():
			for child in clip.layers.values():
				stack.append([child,m])
		elif sym.type=="button":
			var is_restart: bool=clip.id==restart_id
			var is_travel: bool=upper and v.Cutscene.TRAVEL.has(clip.id)
			if is_restart or is_travel:
				var hit := Rect2()
				for state in sym.states:
					if "HitTest" in state.states:
						hit=v.stage.bounds(v.make_button_child(clip,state))
						break
				if hit.has_area():
					out.append([clip,hit,"重新开始" if is_restart else v.Cutscene.TRAVEL[clip.id]])
	out.sort_custom(func(a: Array, b: Array) -> bool:
		if absf(a[1].position.y-b[1].position.y)>8.0:
			return a[1].position.y<b[1].position.y
		return a[1].position.x<b[1].position.x)
	return out

func equip_buttons(v: Variant) -> Dictionary:
	var upper := episode=="part1"
	var partner: bool=v.stage.root.frame>=(4196 if upper else 7854)
	var base := 2062 if upper else 3794
	var inventory := (2094 if upper else 3842) if partner else base+6
	var slots := {}
	var items := {}
	var switcher: Variant=null
	for clip in v.stage.root.layers.values():
		if not v.stage.buttons.has(str(clip.id)):
			continue
		var i: int=clip.id-base
		var j: int=clip.id-inventory
		if i>=0 and i<6:
			slots[i]=clip
		elif j>=0 and j<6:
			items[j]=clip
		elif clip.id in ([2074,2100] if upper else [3806,3848]):
			switcher=clip
	return {"slots":slots,"items":items,"switch":switcher}

func story_paper(canvas: CanvasItem, bounds: Rect2) -> void:
	if menu_bg==null:
		menu_bg=load("res://assets/hd2d/ui/menu_scroll_bg.png")
	canvas.draw_texture_rect(menu_bg,bounds,false,Color(.87,.91,.95))

func draw(v: Variant) -> void:
	# The old stage is narrower than a 16:9 window. Extend the backdrop only.
	var opening: bool=v.stage.root.frame<(41 if episode=="part1" else 132)
	var wide: bool=v.Cutscene.active(v.stage) or v.at_title() or in_equipment(v.stage) or page!="" or hud.is_battle(v.stage)
	if v.clip_contents==wide:
		v.clip_contents=not wide
		v.queue_redraw.call_deferred()
	var width := maxf(500,v.get_viewport_rect().size.x/v.scale.x)
	var screen := Rect2(250-width*.5,0,width,350)
	if menu_bg==null:
		menu_bg=load("res://assets/hd2d/ui/menu_scroll_bg.png")
	if opening or v.at_title():
		if wordmark==null:
			wordmark=load("res://assets/hd2d/ui/title_calligraphy.png")
		if not opening:
			v.draw_texture_rect(menu_bg,screen,false)
		v.draw_texture_rect(wordmark,Rect2(21,37,228,85),false)
		panel(v,Rect2(234,97,19,34),RED)
		label(v,Rect2(236,100,15,14),"上" if episode=="part1" else "下",11)
		label(v,Rect2(236,114,15,14),"部",11)
		if opening:
			label(v,Rect2(28,142,210,20),"原作   ·   汗青",13,GOLD)
		else:
			label(v,Rect2(28,307 if episode=="part2" else 273,210,17),"第 %d 槽   ·   %s"%[v.store.slot,"空" if v.stage.shared.data.is_empty() else "已有存档"],10)
			if v.debug_layer!=null:
				label(v,Rect2(360,10,132,16),"F10  内置修改器",9,JADE,HORIZONTAL_ALIGNMENT_RIGHT)
	elif v.completed and not in_equipment(v.stage):
		panel(v,Rect2(370,6,124,22))
		label(v,Rect2(370,6,124,22),"切换下部    Tab")
	elif in_equipment(v.stage):
		v.draw_texture_rect(menu_bg,screen,false,Color(.58,.66,.69))
		draw_equipment(v)
	else:
		hud.draw(v,self)
	if page!="":
		v.draw_rect(screen,Color(.01,.04,.07,.68))
	var pulse := 0.5+0.5*sin(Time.get_ticks_msec()*0.008)
	var focused_id := ""
	if page=="" and v.at_title():
		var tlist := cells(v)
		if not tlist.is_empty():
			title_index=clampi(title_index,0,tlist.size()-1)
			focused_id=tlist[title_index][0]
	elif page=="settings":
		var order := settings_order(v)
		menu_index=clampi(menu_index,0,order.size()-1)
		focused_id=order[menu_index]
	elif page=="confirm":
		focused_id="accept" if session.accept_selected else "cancel"
	elif page in ["save","load"]:
		var sorder := Session.SLOT_ORDER
		menu_index=clampi(menu_index,0,sorder.size()-1)
		focused_id=sorder[menu_index]
	elif page=="party":
		var porder := ["bag","close"]
		menu_index=clampi(menu_index,0,porder.size()-1)
		focused_id=porder[menu_index]
	match page:
		"settings":
			session.draw_settings(v,focused_id)
		"confirm":
			session.draw_question(v)
		"party":
			draw_party(v)
		"history":
			draw_history(v)
		"bag":
			draw_bag(v)
		"save","load":
			panel(v,Rect2(75,34,350,275))
			var chapter := "上部" if episode=="part1" else "下部"
			label(v,Rect2(95,43,310,25),chapter+"   ·   "+Session.LABELS[page],17,GOLD)
			label(v,Rect2(95,294,310,13),"WASD/方向键 选择 · F1-F3 快选 · Enter 确认 · Esc 返回",8,JADE)
	if page=="" and v.Cutscene.active(v.stage):
		var cbtns := cutscene_buttons(v)
		if not cbtns.is_empty():
			cutscene_index=clampi(cutscene_index,0,cbtns.size()-1)
			for i in cbtns.size():
				cbtns[i][0].hover=(i==cutscene_index)
			var fbox: Rect2=cbtns[cutscene_index][1]
			v.draw_rect(fbox.grow(1.5),Color(GOLD,0.72+0.28*pulse),false,1.5)
			hud.ornament(v,Vector2(fbox.position.x-5.0,fbox.get_center().y),3.0+0.8*pulse,GOLD)
			if not v.Cutscene.is_travel_map(v.stage):
				label(v,Rect2(130,308,240,15),"方向键/WASD 选择 · Enter/空格 确认",9,GOLD)
	var menu := menu_rect(v)
	var top_notice: bool=Time.get_ticks_msec()<v.tip_until
	if menu.has_area():
		panel(v,menu,RED if hot=="settings" else INK)
		label(v,menu,"菜单  Esc",10,PAPER)
		if v.in_exploration():
			var hint := Rect2(menu.end.x+3,menu.position.y,117,menu.size.y)
			panel(v,hint,Color("0b2023c8"))
			var text := "Z 换装 · F10 修改器" if v.debug_layer else "Z 换装 · H 对白回看"
			label(v,hint,v.tip if top_notice else text,9,JADE)
			top_notice=false
	for entry in cells(v):
		var is_focus: bool=(entry[0]==focused_id) or (focused_id in ["master","music","effects","voice"] and (entry[0]==focused_id+"-" or entry[0]==focused_id+"+"))
		var active: bool=entry[0]==hot or entry[0]=="slot"+str(v.store.slot) or is_focus
		if page=="bag" and entry[0]=="group"+str(category):
			active=true
		var blocked: bool=entry[0]=="save" and session.save_reason(v)!=""
		var base := Color("213133") if blocked else (Color("27524e") if entry[0]=="close" and page=="settings" else INK)
		panel(v,entry[1],RED if active and not blocked else base)
		if is_focus:
			v.draw_rect(entry[1].grow(0.8),Color(GOLD,0.72+0.28*pulse),false,1.4)
			hud.ornament(v,Vector2(entry[1].position.x-4.0,entry[1].get_center().y),2.6+0.6*pulse,GOLD)
		elif active or (page=="" and entry[0]=="new"):
			var r: Rect2=entry[1]
			var t := fposmod(Time.get_ticks_msec()*.0005,1.0)
			hud.ornament(v,Vector2(lerpf(r.position.x+4,r.end.x-4,t),r.position.y+1),1.8,PAPER)
		var text_color := Color("959f9d") if blocked else (PAPER if active or entry[0]=="close" else GOLD)
		var text_size := 10 if entry[0].begins_with("replay") else 12
		if page=="settings" and Session.LABELS.has(entry[0]):
			text_size=14
			if entry[0] in ["save","load"]:
				label(v,Rect2(entry[1].end.x-36,entry[1].position.y,29,32),"F5" if entry[0]=="save" else "L",10,text_color)
		var text_box: Rect2=entry[1]
		if page in ["save","load"] and entry[0].begins_with("slot"):
			var stamp: String=session.slot_times[int(entry[0].right(1))-1]
			if stamp!="":
				text_box.size.y=32
				label(v,Rect2(text_box.position+Vector2(0,27),Vector2(text_box.size.x,17)),stamp,9,PAPER if active else JADE)
		label(v,text_box,entry[2],text_size,text_color)
	if top_notice:
		var tip_box := Rect2(143,42 if page=="" and hud.is_battle(v.stage) else 4,214,22)
		panel(v,tip_box)
		label(v,tip_box,v.tip,12,JADE)

# F4, B and Z show the same read-only stock. The numbered pickup flags
# (itm_1..8) and special quest items are not additional consumables.
func medicine_stock(stage: Variant) -> String:
	var fields: Dictionary=stage.root.fields
	var medicines := PackedStringArray()
	for action in HUD.STOCK:
		var item: Array=HUD.STOCK[action]
		if fields.has(item[1]):
			medicines.append("%s × %s"%[item[0],stage.as_string(fields[item[1]])])
	var line := "战斗用药   "+"    ".join(medicines)
	if stage.part=="part2":
		line+="     ·     铜钱 "+stage.as_string(fields.get("itm_mon","—"))
	return line

func draw_party(v: Variant) -> void:
	var fields: Dictionary=v.stage.root.fields
	panel(v,Rect2(30,28,440,295))
	label(v,Rect2(50,39,400,25),"队 伍   ·   装 备",17,GOLD)
	var members := hud.party(v.stage)
	for j in members.size():
		var who: String=members[j][0]
		var x := 148 if members.size()==1 else 43+210*j
		hud.badge(v,self,members[j],Vector2(x+32,72))
		for i in 6:
			var slot: String=GROUPS[i]
			var item := int(fields.get(who+"_"+slot,0))
			var y := 128+floori(i*.5)*24
			var equipped := _gear_name(slot,item)
			label(v,Rect2(x+102*(i%2),y,102,22),TITLES[i]+"  "+("未装备" if equipped.is_empty() else equipped),11,GOLD)
	label(v,Rect2(40,218,420,23),medicine_stock(v.stage),13)
	label(v,Rect2(40,249,420,20),"Enter 进袋 · 左右切换 · Z 换装 · F5 存档 · Esc 返回",11,JADE)

# Z menu. The AS display list still handles presses, restrictions and hover.
func in_equipment(stage: Variant) -> bool:
	return stage.root.frame>=(4189 if stage.part=="part1" else 7847)

func equip_paper(v: Variant, id: int, rect: Rect2) -> void:
	# Compatibility hook for SourceView before the root suppression hook is installed.
	if id==(1989 if episode=="part1" else 3707):
		v.draw_set_transform_matrix(Transform2D.IDENTITY)
		panel(v,rect,Color("102628"))

func equip_region(v: Variant, clip: Variant, symbol: Dictionary, base: Transform2D) -> Rect2:
	var sheet := 650 if episode=="part1" else 1198
	if symbol.states.size()!=1 or int(symbol.states[0].id)!=sheet:
		return Rect2()
	var piece: Variant=v.make_button_child(clip,symbol.states[0])
	return base*piece.local_transform()*v.stage.symbol_rect(v.stage.library[str(sheet)])

func equip_button(v: Variant, clip: Variant, symbol: Dictionary, base: Transform2D) -> bool:
	return equip_region(v,clip,symbol,base).has_area()

func _gear_name(slot: String, number: int) -> String:
	# Both SWFs use 1 for empty, but ay_nam is "" while the initial bag label is "无".
	return "" if number<=1 else str(names.get(slot+str(number),"")).strip_edges()

func _gear_hint(stage: Variant, group: int, equipped: String, from_bag := false) -> String:
	var f: Dictionary=stage.root.fields
	var slot: String=GROUPS[group]
	if not equipped.is_empty():
		return "选择空位可卸下"+equipped+"，放回行囊。"
	for i in range(1,7):
		if int(f.get("itm_"+slot+"_n"+str(i),1))>1:
			if from_bag:
				return "按 Z 进入换装页，再选法宝即可装备。"
			return "选择下方行囊里的物品即可装备。"
	if slot=="ay":
		for member in hud.party(stage):
			var number := int(f.get(member[0]+"_ay",1))
			if number>1:
				var holder: String=Gallery.data.portraits[member[1]].name
				var instruction := "按 Z 换装可卸下。" if from_bag else "切换到该角色可卸下。"
				return holder+"已装备"+_gear_name(slot,number)+"。"+instruction
	return "行囊里暂无法宝。" if slot=="ay" else "行囊里没有这类装备。"

func press_equipment(v: Variant, target: Variant) -> void:
	# Mouse and keyboard share the same source press, including eligibility and swapping.
	var controls := equip_buttons(v)
	var slot_index: Variant=controls.slots.find_key(target)
	var item_index: Variant=controls.items.find_key(target)
	equip_notice=""
	if slot_index!=null:
		equip_zone=0
		equip_index=slot_index
	elif target==controls.switch and v.stage.root.fields.get("jiaose")==3:
		equip_zone=0
		equip_index=clampi(int(v.stage.root.fields.get("p_itm",0)),0,5)
	if item_index==null:
		v.stage.button_event(target,"press")
		return
	equip_zone=1
	equip_index=item_index
	var f: Dictionary=v.stage.root.fields
	var group := clampi(int(f.get("p_itm",0)),0,5)
	var slot: String=GROUPS[group]
	var who := "yh" if v.stage.root.frame>=(4196 if episode=="part1" else 7854) else "qs"
	var worn := who+"_"+slot
	var old := int(f.get(worn,1))
	var incoming := int(f.get("itm_"+slot+"_n"+str(item_index+1),1))
	if not v.stage.button_event(target,"press"):
		return
	if not v.stage.root.playing or int(f.get(worn,1))!=incoming:
		equip_notice=str(f.get("clue","此角色不能装备。"))
	elif incoming>1:
		equip_notice="已装备"+_gear_name(slot,incoming)
	elif old>1:
		equip_notice="已卸下"+_gear_name(slot,old)
	else:
		equip_notice="空位，装备未变"
	equip_notice_until=Time.get_ticks_msec()+2200

func _open_bag_gear(v: Variant) -> void:
	var from_bag := page=="bag"
	if from_bag and GROUPS[category]=="esp":
		session.notice(v,"特殊物品无需装备")
		return
	if not in_equipment(v.stage):
		v.stage.keypress("z",90,true)
		v.stage.keypress("z",90,false)
	if not in_equipment(v.stage):
		session.notice(v,"请在探索时换装")
		return
	session.show(v,"")
	if from_bag:
		pending_gear=category
		finish_bag_entry(v)

func finish_bag_entry(v: Variant) -> void:
	# Select the requested category as soon as its real Flash button appears.
	# Waiting for the final frame would expose the old (often weapon) category first.
	if not in_equipment(v.stage):
		pending_gear=-1
		return
	var button: Variant=equip_buttons(v).slots.get(pending_gear)
	if button==null and v.stage.root.playing:
		return
	pending_gear=-1
	if button!=null:
		press_equipment(v,button)
		equip_zone=1
		equip_index=selected
		equip_mouse=false

func draw_equipment(v: Variant) -> void:
	var root: Variant=v.stage.root
	var f: Dictionary=root.fields
	var upper := episode=="part1"
	var partner: bool=root.frame>=(4196 if upper else 7854)
	var who := "yh" if partner else "qs"
	# The lower episode reuses yh_* stats for every companion, including Li Ji.
	# Use the same character identities as the party page for names and portraits.
	var members := hud.party(v.stage)
	var active: String=members.back()[1] if partner else members.front()[1]
	var inactive: String=members.front()[1] if partner else members.back()[1]
	var group := pending_gear if pending_gear>=0 else clampi(int(f.get("p_itm",0)),0,5)
	var slot: String=GROUPS[group]
	var worn := int(f.get(who+"_"+slot,1))
	var equipped_name := _gear_name(slot,worn)
	var intro := str(intros.get(slot+str(worn),""))
	var focus := equipped_name if worn>1 else "未装备"
	var permission := ""
	if worn<=1:
		intro=_gear_hint(v.stage,group,equipped_name)
	else:
		permission="选空位可卸下"
	v.draw_rect(Rect2(0,0,500,350),Color("081d22cc"))
	panel(v,Rect2(6,8,109,296))
	panel(v,Rect2(119,8,150,181))
	panel(v,Rect2(119,195,150,109))
	panel(v,Rect2(273,8,144,296))
	panel(v,Rect2(421,8,73,296))
	label(v,Rect2(130,10,127,16),"随 身 六 器",10,GOLD)
	label(v,Rect2(130,197,127,17),"行 囊  ·  "+TITLES[group],10,GOLD)
	label(v,Rect2(423,16,69,18),"特殊",11,GOLD)
	label(v,Rect2(14,16,94,18),Gallery.data.portraits[active].name+"   等级 "+str(int(f.get(who+"_lev",1))),11,GOLD)
	bust(v,active,Rect2(278,26,134,143))
	hud.cloud(v,Vector2(305,166),1)
	hud.cloud(v,Vector2(384,166),-1)
	for i in 6:
		var qty: String=["lif","mag","dex","luk","dd","dr"][i]
		var val := str(int(f.get(who+"_n_"+qty,0)))
		if i<2:
			var maximum := hud.capacity(f,who,qty)
			var raw: float = f.get(who+"_min_"+qty,0)
			val=str(HUD.display_hp(raw) if i==0 else int(raw))+("/"+str(maximum) if maximum>0 else "")
		var line: String=["气血","灵力","敏捷","运势","伤害","防御"][i]
		var y := 43+19*i
		label(v,Rect2(10,y,36,18),line,10,JADE)
		label(v,Rect2(44,y,65,18),val,10,PAPER)
		var pose := str(int(f.get("itm_esp_n"+str(i+1),1)))
		label(v,Rect2(426,42+i*42,62,22),str(special.get(pose,"—")),11)
	for i in 2:
		var element := "火" if i==0 else "霜"
		var prefix := who+("_n_f" if i==0 else "_n_c")
		label(v,Rect2(11,165+i*18,98,18),"%s伤 %d  抗 %d"%[element,int(f.get(prefix+"d",0)),int(f.get(prefix+"r",0))],10,GOLD)
	var pulse := 0.5+0.5*sin(Time.get_ticks_msec()*0.008)
	var controls := equip_buttons(v)
	var preview: Variant=controls.items.find_key(v.hover) if equip_mouse else null
	if preview==null and equip_zone==1:
		preview=equip_index
	for n in (13 if f.get("jiaose")==3 else 12):
		var zone := floori(n/6.0)
		var index := n%6
		var clip: Variant=controls.slots.get(index) if zone==0 else controls.items.get(index) if zone==1 else controls.switch
		# The first frame after a swap temporarily removes every button, including
		# the partner portrait. Reuse only the draw rectangles, never old hit targets.
		if clip!=null:
			equip_rects[n]=equip_region(v,clip,v.stage.buttons[str(clip.id)],clip.local_transform())
		var rect: Rect2=equip_rects.get(n,Rect2())
		if not rect.has_area():
			continue
		var kb_focus := equip_zone==zone and (zone==2 or equip_index==index)
		var highlight: bool=kb_focus or (clip!=null and ((equip_mouse and clip.hover) or clip.down))
		if zone==0:
			var i := index
			var cell: String=GROUPS[i]
			panel(v,rect,RED if highlight else Color("285150") if group==i else INK)
			if kb_focus:
				v.draw_rect(rect.grow(0.8),Color(GOLD,0.72+0.28*pulse),false,1.4)
				hud.ornament(v,Vector2(rect.position.x+2.0,rect.get_center().y),2.4+0.6*pulse,PAPER)
			label(v,Rect2(rect.position,Vector2(38,rect.size.y)),TITLES[i],10,GOLD)
			var equipped := _gear_name(cell,int(f.get(who+"_"+cell,1)))
			label(v,Rect2(rect.position+Vector2(38,0),rect.size-Vector2(38,0)),"未装备" if equipped.is_empty() else equipped,11)
		elif zone==1:
			panel(v,rect,RED if highlight else Color("1b3c3c"))
			if kb_focus:
				v.draw_rect(rect.grow(0.8),Color(GOLD,0.72+0.28*pulse),false,1.4)
				hud.ornament(v,Vector2(rect.position.x+2.0,rect.get_center().y),2.4+0.6*pulse,PAPER)
			var number := int(f.get("itm_"+slot+"_n"+str(index+1),1))
			var item := _gear_name(slot,number)
			if number<=1:
				item="卸至此格" if worn>1 and preview==index else "空位"
			label(v,rect,item,10,JADE if number<=1 and not highlight else PAPER)
			if preview==index:
				focus=item
				intro=_gear_hint(v.stage,group,equipped_name) if number<=1 else str(intros.get(slot+str(number),""))
				permission="" if number<=1 else allowed(slot,index+1,v.stage)
		elif f.get("jiaose")==3:
			panel(v,rect,RED if highlight else Color("225350"))
			if kb_focus:
				v.draw_rect(rect.grow(0.9),Color(GOLD,0.72+0.28*pulse),false,1.5)
			bust(v,inactive,rect.grow(-1))
			label(v,Rect2(72,254,40,18),Gallery.data.portraits[inactive].name,10,GOLD)
			label(v,Rect2(72,272,40,18),"Tab 换人",9,JADE)
	label(v,Rect2(280,181,130,22),focus,14,GOLD)
	paragraph(v,Rect2(285,211,120,62),intro,10,14)
	label(v,Rect2(279,276,132,20),permission,10,JADE)
	var clue := str(f.get("clue",""))
	if not equip_notice.is_empty() and Time.get_ticks_msec()<equip_notice_until:
		clue=equip_notice
	label(v,Rect2(11,208,99,25),clue,10,GOLD)
	panel(v,Rect2(6,311,488,32))
	label(v,Rect2(14,313,340,28),medicine_stock(v.stage),11)
	label(v,Rect2(358,313,130,28),"方向键/Enter · Z/Esc 返回",9,GOLD)

func stock_rect(i: int) -> Rect2:
	return Rect2(46+208*floori(i/3.0),96+34*(i%3),199,30)

func allowed(slot: String, index: int, stage: Variant) -> String:
	var cell := slot+str(index)
	var rule: Variant=stage.root.fields.get("itm_"+slot+"_r"+str(index))
	if rule==null or not limits.has(cell):
		return "—"
	var result := PackedStringArray()
	for member in hud.party(stage):
		if float(rule) in limits[cell][member[0]]:
			result.append(Gallery.data.portraits[member[1]].name)
	return " · ".join(result) if not result.is_empty() else "不可装备"

func draw_bag(v: Variant) -> void:
	var fields: Dictionary=v.stage.root.fields
	var slot: String=GROUPS[category]
	var prefix := "itm_"+slot+"_"
	panel(v,Rect2(28,18,444,313))
	label(v,Rect2(50,25,400,26),"行 囊   ·   "+TITLES[category],17,GOLD)
	for i in 6:
		var rect := stock_rect(i)
		var num := str(i+1)
		var name_str := str(fields.get(prefix+"m"+num,"—"))
		if slot!="esp" and int(fields.get(prefix+"n"+num,1))<=1:
			name_str="空位"
		if slot=="esp" and name_str in ["无","—",""]:
			var pose := str(int(fields.get(prefix+"n"+num,1)))
			name_str=special.get(pose,name_str)
		var info := allowed(slot,i+1,v.stage) if slot!="esp" and name_str not in ["","无","—","空位"] else ""
		var focus := i==selected
		panel(v,rect,Color("285d5c") if focus else Color("142d31"))
		if focus:
			v.draw_rect(rect.grow(0.8),GOLD,false,1.4)
		label(v,Rect2(rect.position,Vector2(25,30)),num,12,GOLD)
		label(v,Rect2(rect.position+Vector2(23,0),Vector2(82,30)),name_str,13)
		label(v,Rect2(rect.position+Vector2(106,0),Vector2(89,30)),info,11,JADE)
	var number: Variant=fields.get(prefix+"n"+str(selected+1))
	var intro := ""
	if slot!="esp" and int(number if number!=null else 1)<=1:
		intro="第 %d 格为空。"%[selected+1]
		intro+=_gear_hint(v.stage,category,"",true) if slot=="ay" else "进入换装页后，可把身上的装备卸到这里。"
	elif number!=null:
		intro=str(intros.get(slot+str(int(number)),""))
	label(v,Rect2(40,199,420,23),intro,12,PAPER)
	label(v,Rect2(35,225,430,23),medicine_stock(v.stage),12,GOLD)
	var action := "特殊物品无需装备" if slot=="esp" else "Z 换装"
	label(v,Rect2(35,256,430,20),"AD/左右 切分类 · WS/上下 选物 · "+action+" · Esc/Backspace 返回",10,JADE)

func open_slots(v: Variant, mode: String) -> void:
	slot_cards.clear()
	session.slot_times.clear()
	var store: Variant=v.store.get_script().new(episode,v.save_root)
	var offset := int(Time.get_time_zone_from_system().bias)*60
	for i in range(1,4):
		store.slot=i
		var doc: Dictionary=store.load_slot()
		var stats: Dictionary=doc.get("sfz_data",{})
		var map := int(stats.get("map_n",0))
		var places: Array=HUD.PLACES[episode]
		var area: String=places[map-1] if map>0 and map<=places.size() else "江湖"
		var actor := "yh" if episode=="part1" and stats.get("jiaose")==2 else "qs"
		var who := "摇红" if actor=="yh" else "青霜"
		var summary := "无法读取" if FileAccess.file_exists(store.path()) else "空槽"
		var stamp := ""
		if not doc.is_empty():
			summary="%s    %s  等级 %d"%[area,who,int(stats.get(actor+"_lev",1))]
			var modified := FileAccess.get_modified_time(store.path())
			if modified>0:
				stamp=Time.get_datetime_string_from_unix_time(modified+offset,true)
			if doc.get("sy_jump",false):
				stamp="直跳  "+stamp
		session.slot_times.append(stamp)
		slot_cards.append(summary)
	session.open_subpage(v,mode)
	menu_index=clampi(v.store.slot-1,0,2)

func handle(v: Variant, event: InputEvent) -> bool:
	if event is InputEventMouse and page=="" and not v.at_title() and hud.pressed_button==null and v.down==null:
		var over := menu_rect(v).has_point(hud.local_point(v,event))
		if over or held=="settings" or hot=="settings":
			hot="settings" if over else ""
			v.queue_redraw()
			if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
				if event.pressed:
					held=hot
				elif held=="settings":
					held=""
					if over:
						menu_index=0
						session.show(v,"settings")
					return true
			if over or held=="settings":
				return true
	if page=="" and not v.at_title() and hud.handle(v,event):
		return true
	var action := ""
	if event is InputEventKey and event.pressed and not event.echo:
		if v.down!=null and page=="":
			return false
		var code: int=event.keycode
		if page=="confirm":
			if code in [KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT,KEY_W,KEY_S,KEY_A,KEY_D,KEY_TAB]:
				session.accept_selected=not session.accept_selected
				v.queue_redraw()
			elif code in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
				session.answer(v,session.accept_selected)
			elif code in [KEY_ESCAPE,KEY_BACKSPACE]:
				session.answer(v,false)
			return true
		# Title screen full keyboard navigation (Up/Down/W/S + Enter/Space + Tab + L + I + Esc).
		if page=="" and v.at_title():
			var tlist := cells(v)
			if not tlist.is_empty():
				if code in [KEY_UP,KEY_W]:
					title_index=posmod(title_index-1,tlist.size())
					v.queue_redraw()
					return true
				if code in [KEY_DOWN,KEY_S]:
					title_index=posmod(title_index+1,tlist.size())
					v.queue_redraw()
					return true
				if code in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
					action=tlist[clampi(title_index,0,tlist.size()-1)][0]
		# Z-menu / Equipment full keyboard navigation.
		if action=="" and page=="" and in_equipment(v.stage):
			equip_mouse=false
			var has_switch: bool=int(v.stage.root.fields.get("jiaose",1))==3
			var btns := equip_buttons(v)
			if code in [KEY_UP,KEY_W]:
				if equip_zone==2:
					equip_zone=0
					equip_index=5
				else:
					equip_index=posmod(equip_index-1,6)
				v.queue_redraw()
				return true
			if code in [KEY_DOWN,KEY_S]:
				if equip_zone==2:
					equip_zone=0
					equip_index=0
				else:
					equip_index=posmod(equip_index+1,6)
				v.queue_redraw()
				return true
			if code in [KEY_RIGHT,KEY_D]:
				if equip_zone==0:
					if equip_index!=int(v.stage.root.fields.get("p_itm",0)) and btns.slots.has(equip_index):
						press_equipment(v,btns.slots[equip_index])
					equip_zone=1
					equip_index=0
				elif equip_zone==1:
					equip_zone=2 if has_switch else 0
				else:
					equip_zone=0
				v.queue_redraw()
				return true
			if code in [KEY_LEFT,KEY_A]:
				if equip_zone==1:
					equip_zone=0
					equip_index=clampi(int(v.stage.root.fields.get("p_itm",0)),0,5)
				elif equip_zone==0:
					equip_zone=2 if has_switch else 1
				else:
					equip_zone=1
				v.queue_redraw()
				return true
			if code==KEY_TAB and has_switch and btns.switch!=null:
				press_equipment(v,btns.switch)
				v.queue_redraw()
				return true
			if code in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
				var target: Variant=null
				if equip_zone==0:
					target=btns.slots.get(equip_index)
				elif equip_zone==1:
					target=btns.items.get(equip_index)
				elif has_switch:
					target=btns.switch
				if target!=null:
					press_equipment(v,target)
				v.queue_redraw()
				return true
			if code in [KEY_ESCAPE,KEY_BACKSPACE,KEY_Z]:
				pending_gear=-1
				equip_notice=""
				equip_zone=0
				equip_index=clampi(int(v.stage.root.fields.get("p_itm",0)),0,5)
				v.stage.keypress("z",90,true)
				v.stage.keypress("z",90,false)
				v.queue_redraw()
				return true
		# Cutscene travel choice / restart buttons full keyboard navigation.
		if action=="" and page=="" and v.Cutscene.active(v.stage):
			var cbtns := cutscene_buttons(v)
			if not cbtns.is_empty():
				if code in [KEY_UP,KEY_LEFT,KEY_W,KEY_A]:
					cutscene_index=posmod(cutscene_index-1,cbtns.size())
					v.queue_redraw()
					return true
				if code in [KEY_DOWN,KEY_RIGHT,KEY_S,KEY_D]:
					cutscene_index=posmod(cutscene_index+1,cbtns.size())
					v.queue_redraw()
					return true
				if code in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
					var clip: Variant=cbtns[clampi(cutscene_index,0,cbtns.size()-1)][0]
					v.stage.button_event(clip,"press")
					v.stage.button_event(clip,"release")
					v.queue_redraw()
					return true
		# Save / Load overlay full keyboard navigation.
		if action=="" and page in ["save","load"]:
			var sorder := Session.SLOT_ORDER
			if code in [KEY_F1,KEY_F2,KEY_F3]:
				menu_index=code-KEY_F1
				action="slot"+str(menu_index+1)
			elif code in [KEY_UP,KEY_W]:
				menu_index=posmod(menu_index-1,sorder.size())
				if menu_index<3:
					v.store.slot=menu_index+1
				v.queue_redraw()
				return true
			elif code in [KEY_DOWN,KEY_S]:
				menu_index=posmod(menu_index+1,sorder.size())
				if menu_index<3:
					v.store.slot=menu_index+1
				v.queue_redraw()
				return true
			elif code in [KEY_LEFT,KEY_RIGHT,KEY_A,KEY_D]:
				if menu_index>=3:
					menu_index=4 if menu_index==3 else 3
				v.queue_redraw()
				return true
			elif code in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
				action="close" if menu_index==4 else "confirm"
			elif code==KEY_BACKSPACE:
				action="close"
		# Settings overlay full keyboard navigation.
		elif action=="" and page=="settings":
			var order := settings_order(v)
			menu_index=clampi(menu_index,0,order.size()-1)
			var cur: String=order[menu_index]
			if code==KEY_TAB:
				var first_action := order.find("load" if v.at_title() else "save")
				menu_index=0 if menu_index>=first_action else first_action
				v.queue_redraw()
				return true
			if code==KEY_S and event.ctrl_pressed and not v.at_title():
				action="save"
			elif code in [KEY_UP,KEY_W]:
				menu_index=posmod(menu_index-1,order.size())
				v.queue_redraw()
				return true
			elif code in [KEY_DOWN,KEY_S]:
				menu_index=posmod(menu_index+1,order.size())
				v.queue_redraw()
				return true
			elif code in [KEY_LEFT,KEY_A]:
				if cur in ["master","music","effects","voice"]:
					action=cur+"-"
				else:
					menu_index=posmod(menu_index-1,order.size())
					v.queue_redraw()
					return true
			elif code in [KEY_RIGHT,KEY_D]:
				if cur in ["master","music","effects","voice"]:
					action=cur+"+"
				else:
					menu_index=posmod(menu_index+1,order.size())
					v.queue_redraw()
					return true
			elif code in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
				if cur not in ["master","music","effects","voice"]:
					action=cur
			elif code==KEY_BACKSPACE:
				action="close"
		# Party overlay full keyboard navigation.
		elif action=="" and page=="party":
			if code in [KEY_LEFT,KEY_A,KEY_RIGHT,KEY_D]:
				menu_index=1-clampi(menu_index,0,1)
				v.queue_redraw()
				return true
			elif code in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
				action="bag" if menu_index==0 else "close"
			elif code in [KEY_B,KEY_I]:
				action="bag"
			elif code==KEY_Z:
				action="equip"
			elif code==KEY_BACKSPACE:
				action="close"
		# Bag overlay full keyboard navigation.
		elif action=="" and page=="bag":
			if code in [KEY_LEFT,KEY_A,KEY_RIGHT,KEY_D]:
				action="group"+str(posmod(category+(1 if code in [KEY_RIGHT,KEY_D] else -1),GROUPS.size()))
			elif code in [KEY_DOWN,KEY_S,KEY_UP,KEY_W]:
				selected=posmod(selected+(1 if code in [KEY_DOWN,KEY_S] else -1),6)
				v.queue_redraw()
				return true
			elif code==KEY_BACKSPACE:
				action="party"
			elif code==KEY_Z:
				action="equip"
		# History overlay full keyboard navigation + voice replay.
		elif action=="" and page=="history":
			var vis_count := maxi(0,mini(LINES_PER_PAGE,logbook.size()-first))
			if code in [KEY_LEFT,KEY_A,KEY_PAGEUP]:
				action="older"
			elif code in [KEY_RIGHT,KEY_D,KEY_PAGEDOWN]:
				action="newer"
			elif code in [KEY_UP,KEY_W]:
				if history_row>0:
					history_row-=1
					v.queue_redraw()
					return true
				elif first>0:
					history_row=LINES_PER_PAGE-1
					action="older"
			elif code in [KEY_DOWN,KEY_S]:
				if history_row<vis_count-1:
					history_row+=1
					v.queue_redraw()
					return true
				elif first+LINES_PER_PAGE<logbook.size():
					history_row=0
					action="newer"
			elif code in [KEY_R,KEY_ENTER,KEY_KP_ENTER,KEY_SPACE] and vis_count>0:
				var idx := clampi(history_row,0,vis_count-1)
				if v.rack.voice_player.has_line(episode,logbook[first+idx].frame):
					action="replay"+str(idx)
			elif code==KEY_BACKSPACE:
				action="close"
		# Global hotkeys.
		if action=="":
			if page in ["","settings"] and not v.at_title() and (code==KEY_F5 or (code==KEY_S and event.ctrl_pressed)):
				action="save"
			elif page=="" and not v.at_title() and str(v.stage.root.fields.get("all_talk",""))!="" and code==KEY_R:
				if not logbook.is_empty() and v.rack.voice_player.has_line(episode,logbook.back().frame):
					voice_replay_request=logbook.back().duplicate()
					v.queue_redraw()
					return true
			elif code==KEY_H and page not in ["save","load"]:
				action="close" if page=="history" else "history"
			elif code in [KEY_ESCAPE,KEY_BACKSPACE]:
				action="settings" if page=="" else "close"
			elif code==KEY_F4 and not v.at_title() and page!="settings" and v.stage.root.fields.has("qs_lev"):
				action="party" if page=="" else "close"
			elif code in [KEY_B,KEY_I] and page=="" and not v.at_title() and not in_equipment(v.stage) and v.stage.root.fields.has("qs_lev"):
				action="bag"
			elif page in ["","settings"] and code==KEY_L:
				action="load"
	elif event is InputEventMouse and (page!="" or v.at_title()):
		hot=""
		if page=="bag" and event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
			for i in 6:
				if stock_rect(i).has_point(hud.local_point(v,event)):
					selected=i
		for cell in cells(v):
			if cell[1].has_point(hud.local_point(v,event)):
				hot=cell[0]
		if page=="history" and event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			action="older" if event.button_index==MOUSE_BUTTON_WHEEL_UP else "newer"
		elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
			if event.pressed:
				held=hot
			else:
				if held==hot:
					action=hot
				held=""
		v.queue_redraw()
		if action=="":
			return true
	if action=="":
		return page!=""
	match action:
		"equip":
			_open_bag_gear(v)
		"older","newer":
			first=clampi(first+(-LINES_PER_PAGE if action=="older" else LINES_PER_PAGE),0,maxi(0,logbook.size()-LINES_PER_PAGE))
			history_row=clampi(history_row,0,maxi(0,mini(LINES_PER_PAGE,logbook.size()-first)-1))
		"history":
			first=maxi(0,logbook.size()-LINES_PER_PAGE)
			history_row=maxi(0,mini(LINES_PER_PAGE,logbook.size()-first)-1)
			session.open_subpage(v,action)
		"close":
			if page in ["save","load","history"]:
				session.leave_subpage(v)
			else:
				session.show(v,"")
		"settings","party","bag":
			menu_index=0
			session.show(v,action)
		"master+","master-":
			master=clampi(master+(5 if action.ends_with("+") else -5),0,100)
		"voice+","voice-":
			voice=clampi(voice+(5 if action.ends_with("+") else -5),0,100)
		"retro":
			retro_audio=not retro_audio
		"music+","music-":
			music=clampi(music+(5 if action.ends_with("+") else -5),0,100)
		"effects+","effects-":
			effects=clampi(effects+(5 if action.ends_with("+") else -5),0,100)
		"mute":
			muted=not muted
		"shake":
			shake=not shake
			if v.battle!=null:
				v.battle.set("enabled",shake)
		"save","load":
			var reason := session.save_reason(v) if action=="save" else ""
			if reason!="":
				session.notice(v,reason)
			else:
				open_slots(v,action)
		"title","quit":
			session.ask(v,action)
		"confirm":
			session.commit_slot(v)
		"accept","cancel":
			session.answer(v,action=="accept")
		"new","inherit","switch":
			v.title_action(action)
		_:
			if page=="history" and action.begins_with("replay"):
				var record: Dictionary=logbook[first+int(action.right(1))]
				voice_replay_request=record.duplicate()
			elif page=="bag" and action.begins_with("group"):
				category=int(action.right(1))
				selected=0
			elif action.begins_with("slot"):
				v.store.slot=int(action.right(1))
				menu_index=v.store.slot-1
	v.queue_redraw()
	return true
