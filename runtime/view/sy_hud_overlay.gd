extends RefCounted
## Draw and pick in SourceView's local 500 × 350 coordinates.
## The host calls should_suppress_flash_node before paint, only in HD mode.
const Gallery = preload("res://view/portrait_gallery.gd")
const GOLD := Color("edcc8a")
const JADE := Color("a4e1cb")
const PAPER := Color("fff1cf")
const PLACES := {
	"part1": [
		"飞仙台","竹影径","望仙坡","迎客坪","听竹坞","后园石阵","曲竹廊","青霜居","藏珍阁","冰星室",
		"赤日堂","迎仙堂","扫云阶","浮岚径","候仙台","落霞岭","望月崖","炎武场","议武堂","寒镜湖",
		"翠微林","问道津","流霞渡","栖云峰","临风台","赤焰谷","幽篁径","霜石窟","玄冰洞","松涛岭",
		"正厅","东厢","西厢","辞亲台","山门古洞","寒溪桥","镇魔关","人界隘口"],
	"part2": [
		"人界山口","竹溪径","隐云小径","静修林","青藤坡","石竹涧","风篁岭","古木坡","柳荫道","野渡林",
		"田畴小路","村东竹舍","莲花炉","藏书斋","丹房","东厢书室","草庐","东市","青石街","长柳桥",
		"集市口","百草堂","铸剑坊","锦衣铺","西郊","学堂","南郊竹径","山腹石窟","渡口林","云津渡",
		"古驿道","梦中书斋","东厢客舍","西厢客舍","野岭","故村遗址","东郊猎径","猎户人家","碧云山麓","隐山旧道",
		"冥界之瞳","禁地石扉","血池","碧云别院","陷阱林","山门庭院","守山堂","云中殿","听雪阁","问道坪",
		"望雪庭","寒山径","霜林","冰河谷","雪松岭","凝霜台","玉壶隘","千仞雪关","藏剑石室","雪庐",
		"议事堂","道会雪庭","北门雪道","云天雪岭","踏雪长阶","会客厅","客栈","丹派药庐","符派经阁","焚城道",
		"临江城楼","焰海尽头"],
	"field": ["幽冥隘道","地脉深窟","东郊荒林","猎径深处","碧云山道","苍松险岭"]
}
const Companion = preload("res://view/sy_companion.gd")
const TEAM = Companion.TEAM
const ARENA := Rect2(0,0,500,350)
var skills := {}
var pressed_button: Variant
var pressed_key := 0
var hover_id := -1
var cursor_index := 0
var last_command_ids: Array = []
var active_target_role := ""
var active_target_foe := -1
var active_target_ally := ""
var warning := ""
var warning_until := 0
var preview_partner := ""
var last_speaker := {}
var listener := {}
var voice_playing := false
var wide_arena := false

func setup(stage: Variant) -> void:
	skills.clear()
	for row in stage.read_table(stage.part,"skills"):
		skills[int(row.button)]=row
	pressed_button=null
	pressed_key=0
	hover_id=-1
	cursor_index=0
	last_command_ids.clear()
	active_target_role=""
	active_target_foe=-1
	active_target_ally=""
	warning=""
	warning_until=0
	clear_talk()
	voice_playing=false

func should_suppress_flash_node(stage: Variant, clip: Variant) -> bool:
	if clip==null or clip==stage.root:
		return false
	var upper: bool=stage.part=="part1"
	var id: int=clip.id
	var at_root: bool=clip.parent!=null and clip.parent.get_ref()==stage.root
	# The opening ident includes a URL assembled from separate glyphs (52).
	# Its entire drawing is replaced by the native opening, never its scripts.
	if at_root and stage.root.frame<(41 if upper else 132):
		return true
	if at_root and is_battle(stage):
		# The complete combat display is rendered by the 3D stage and this HUD.
		# Keep every Flash control in the stage for the native command dispatcher.
		return true
	if at_root and (stage.root.named.has("bj_d") or stage.root.named.has("zd_map")):
		if id in ([37,40] if upper else [34,36,1197]) or clip.instance.get("name","") in ["bj_d","bj_u","zd_map","rw","rw2"]:
			return true
		if (upper and (id in range(614,629) or id in range(636,640))) or (not upper and (id in range(1166,1181) or id in range(1188,1192))):
			return true
	if stage.root.frame>=(4189 if upper else 7847) and clip.parent!=null and clip.parent.get_ref()==stage.root:
		return true
	# URL banners, save flash, dialogue controller, text, frame, portraits, and bottom popups.
	if upper:
		if id in [629,631,632,633,634,635,640,642,644,645,647,648,649,651,652,656,659,661,662,663,708,709,792,1658,1985]:
			return true
	elif id in [199,200,1157,1159,1161,1162,1163,1164,1165,1181,1183,1184,1185,1186,1187,1195,1201,1203,1290,1291,1385,1386,1387,1388,1646,3693]:
		return true
	return false

func is_battle(stage: Variant) -> bool:
	return stage.root.named.has("qs_img") or (stage.part=="part1" and stage.root.frame==696)

func place_name(stage: Variant) -> String:
	var nodes: Dictionary=stage.root.named
	var field := nodes.has("zd_map")
	var table: Array=PLACES["field" if field else stage.part]
	var node: Variant=nodes.get("zd_map" if field else "bj_d")
	var n: int=node.frame if node!=null else int(stage.root.fields.get("map_n",0))
	return table[n-1] if n>0 and n<=table.size() else ""

func party(stage: Variant) -> Array:
	var f: Dictionary=stage.root.fields
	var mode := int(f.get("jiaose",1))
	var result := []
	var alternate: bool=stage.part=="part2" and not is_battle(stage) and mode==2
	if mode!=2 or alternate:
		result.append(["qs","qs2" if alternate or (stage.part=="part2" and f.get("scen_e")==0) else "qs"])
	if (mode==2 and not alternate) or mode==3:
		var key := "yh"
		if stage.part=="part2":
			key=Companion.actor(stage)
			if key=="lj" and preview_partner!="":
				key=preview_partner
		result.append(["yh",key])
	return result

func clear_talk() -> void:
	last_speaker={}
	listener={}

func speak(entry: Dictionary) -> void:
	if entry.system_toast:
		clear_talk()
		return
	if not last_speaker.is_empty() and last_speaker.right!=entry.right and last_speaker.name!=entry.name:
		listener=last_speaker
	if not listener.is_empty() and (listener.right==entry.right or listener.name==entry.name):
		listener={}
	last_speaker=entry

func ornament(v: CanvasItem, at: Vector2, radius: float, ink: Color) -> void:
	var x := Vector2(radius,0)
	var y := Vector2(0,radius)
	v.draw_colored_polygon(PackedVector2Array([at-x,at-y,at+x,at+y]),ink)
	v.draw_circle(at,radius*.31,Color("24373b"),true,-1,true)

func cloud(v: CanvasItem, at: Vector2, sign_x: float) -> void:
	for i in 3:
		var points := PackedVector2Array()
		for j in 54:
			var t := float(j)/53
			var r := (1-t)*7.0
			points.append(at+Vector2(sign_x*(i*11+r*sin(t*TAU*1.6)),i*2+r*cos(t*TAU*1.6)))
		v.draw_polyline(points,Color("ecc580a1"),.48,true)
	v.draw_line(at+Vector2(-14*sign_x,7),at+Vector2(51*sign_x,7),Color("ecc58089"),.5,true)

func meter(v: CanvasItem, box: Rect2, ratio: float, ink: Color, glow:=false) -> void:
	v.draw_rect(box.grow(.5),Color("b4945c99"))
	v.draw_rect(box,Color("081519"))
	var fill := Rect2(box.position,Vector2(box.size.x*clampf(ratio,0,1),box.size.y))
	if fill.size.x<=0:
		return
	v.draw_rect(fill,ink.darkened(.32))
	v.draw_rect(Rect2(fill.position,fill.size*Vector2(1,.68)),ink)
	v.draw_line(fill.position,Vector2(fill.end.x,fill.position.y),ink.lightened(.55),.55,true)
	if glow:
		var t := Time.get_ticks_msec()*.001
		v.draw_rect(fill.grow(1),Color(1,.72,.23,.22+.15*sin(t*5)))
		var p := fill.position+Vector2(fill.size.x*fposmod(t*.85,1.0),fill.size.y*.5)
		v.draw_circle(p,2.8,Color("fff2ad68"),true,-1,true)
		ornament(v,p,2.0,PAPER)

# Flash retains fractional HP and only considers HP <= 0 defeated.
# Use the same whole points for the badge, targeting and combat labels.
static func display_hp(hp: float) -> int:
	return maxi(1, int(hp)) if hp > 0.0 else 0

func capacity(f: Dictionary, actor: String, stat: String) -> int:
	var value := int(f.get(actor+"_n_"+stat,0))
	return value if value>0 else int(f.get(actor+"_"+stat,0))

func badge(v: Variant, ui: Variant, who: Array, origin: Vector2) -> void:
	var f: Dictionary=v.stage.root.fields
	var actor: String=who[0]
	var key: String=who[1]
	var name: String=Gallery.data.portraits[key].name
	var level := str(int(f.get(actor+"_lev",1)))
	var center := origin+Vector2(21,21)
	ui.panel(v,Rect2(origin+Vector2(15,1),Vector2(123,40)),Color("10282bec"))
	v.draw_circle(center,21,Color("0b2225"),true,-1,true)
	v.draw_circle(center,19,Color("295153"),true,-1,true)
	v.draw_arc(center,19.8,0,TAU,64,GOLD,1.0,true)
	v.draw_arc(center,21.7,-PI*.67,PI*.77,60,Color("d9ad66b0"),.6,true)
	ui.bust(v,key,Rect2(center-Vector2(19,20),Vector2(38,39)))
	ornament(v,center+Vector2(0,19.8),2.4,GOLD)
	ui.label(v,Rect2(origin+Vector2(43,2),Vector2(35,13)),name,11,PAPER)
	ui.label(v,Rect2(origin+Vector2(86,2),Vector2(48,13)),"等级 "+level,9,GOLD)
	for i in 3:
		var suffix: String=["lif","mag","pow"][i]
		var raw: float = f.get(actor+("_min_" if i<2 else "_")+suffix,0)
		var val := display_hp(raw) if i==0 else int(raw)
		var cap := 100 if i==2 else capacity(f,actor,suffix)
		var point := origin+Vector2(45,17+i*8)
		meter(v,Rect2(point,Vector2(50,3.6)),float(val)/maxi(1,cap),
			[Color("d75142"),Color("36baa7"),Color("ecaf3c")][i],i==2 and val>=100)
		ui.label(v,Rect2(point+Vector2(51,-3),Vector2(39,9)),"%d/%d"%[val,cap] if cap>0 else str(val),8,PAPER)

# Keep the HUD in its original lane, shifting only when it covers a
# contact. The menu button and its hit target use the same resolved box.
func _avoid_portals(v: Variant, box: Rect2) -> Rect2:
	var preview: Variant=v.get("environment_preview")
	if preview==null:
		return box
	var areas: Array=preview.portal_areas
	for i in areas.size():
		var previous := box.position.y
		for area: Rect2 in areas:
			if area.intersects(box):
				box.position.y=area.end.y+2.
		if box.position.y==previous:
			break
	return box

func _notice(v: Variant) -> String:
	for entry in [["core","core_talk"],["show_itm","itm_inf"]]:
		var clip: Variant=v.stage.root.named.get(entry[0])
		if clip!=null and clip.frame>1:
			var text := str(v.stage.root.fields.get(entry[1],"")).strip_edges()
			# Only pickup 6 credits two elixirs (1384:23) but reuses
			# pickup 5's herb notice (1384:26). Keep the raw AS intact.
			if entry[0]=="show_itm" and v.stage.part=="part2" and text=="得到三株“止血草”":
				var pickup: Variant=v.stage.root.named.get("itm_dat")
				if pickup!=null and pickup.id==1384 and pickup.frame==26:
					return "得到两粒“还灵丹”"
			if not text.is_empty():
				return text
	return ""

func menu_hint_rect(v: Variant) -> Rect2:
	if not _notice(v).is_empty():
		return Rect2()
	return _avoid_portals(v,Rect2(158,8,184,17))

func exploration(v: Variant, ui: Variant) -> void:
	var members := party(v.stage)
	var badges := _avoid_portals(v,Rect2(9,8,140,45*members.size()))
	for i in members.size():
		badge(v,ui,members[i],badges.position+Vector2(0,45*i))
	var place := place_name(v.stage)
	var lower: bool=v.stage.part=="part2"
	var label_box := _avoid_portals(v,Rect2(375,9,116,50 if lower else 30))
	var top := label_box.position.y
	if place!="":
		ui.panel(v,Rect2(375,top,116,30))
		ui.label(v,Rect2(385,top,96,30),place,14,GOLD)
		for x in [383,483]:
			ornament(v,Vector2(x,top+15),2.5,GOLD)
	if lower:
		var n := int(v.stage.root.fields.get("itm_mon",0))
		ui.panel(v,Rect2(408,top+32,82,17))
		ui.label(v,Rect2(409,top+32,80,17),"铜钱   %d"%n,10,GOLD)
	var notice := _notice(v)
	if not notice.is_empty():
		var box := _avoid_portals(v,Rect2(105,maxf(36.,maxf(badges.end.y,label_box.end.y)+3.),290,26))
		ui.panel(v,box,Color("0d2328f2"))
		ui.label(v,box.grow_individual(-8,-2,-8,-2),notice,11,GOLD)

func draw_dialogue(v: Variant, ui: Variant, text: String, entry: Dictionary) -> void:
	var seconds := Time.get_ticks_msec()*.001
	if entry.system_toast:
		ui.panel(v,Rect2(99,148,302,54),Color("102629f8"))
		for x in [100,400]:
			v.draw_rect(Rect2(x-2,144,4,62),Color("a17d48"))
			ornament(v,Vector2(x,144),3,GOLD)
			ornament(v,Vector2(x,206),3,GOLD)
		ui.label(v,Rect2(107,154,286,24),text,14,GOLD)
		ui.label(v,Rect2(107,181,286,13),"空格 / Enter  继续",9,JADE)
		return
	if not listener.is_empty() and entry.name!=listener.name and listener.right!=entry.right:
		ui.bust(v,listener.key,Rect2(343 if listener.right else 18,89,139,154),listener.right,Color(.52,.60,.59,.78))
	var right: bool=entry.right
	var y := 52.0+1.4*sin(seconds*2.1)
	ui.bust(v,entry.key,Rect2(300 if right else 10,y,190,197),right)
	ui.panel(v,Rect2(12,224,476,98),Color("0c2529f5"))
	var x := 365 if right else 35
	ui.panel(v,Rect2(x,210,100,25),Color("71342b"))
	ui.label(v,Rect2(x,210,100,25),entry.name,14,GOLD)
	cloud(v,Vector2(353 if right else 147,217),-1 if right else 1)
	ui.paragraph(v,Rect2(36,239,428,57),text,13,18)
	ui.label(v,Rect2(292,299,181,16),"空格/Enter 继续 · R 重听 · H 回看",9,JADE)

# Unlabelled Flash buttons, indexed by symbol (including upper scripted duels).
const COMMANDS := {
	1024:"攻击",1030:"仙术",1036:"防御",1039:"怒气爆发",1071:"挥剑",
	1096:"攻击",1097:"仙术",1098:"防御",1101:"怒气爆发",1106:"出招",
	1321:"防御",1253:"防御",1255:"挥剑",1256:"选定对手",
	1944:"剑诀",1950:"仙术",1956:"防御",1959:"怒气爆发",2000:"挥剑",
	2037:"符法",2038:"仙术",2039:"防御",2040:"怒气爆发"
}
const FOES := ["ema","emb","emc"]
const NUMERALS := ["甲","乙","丙"]
const FRIEND_QS := [1089,1120,1122,2028,2030,2062]
const FRIEND_YH := [1090,1121,1123,2029,2031,2063]
const STOCK := {21:["止血草","itm_zxc"],22:["还灵丹","itm_hld"],23:["天浴符","itm_tyf"]}

# In part 1 both commands are queued before either actor pays the cost.
# Show the partner only the stock that is still available this turn.
func medicine_left(v: Variant, action: int) -> int:
	var stage: Variant=v.stage
	var f: Dictionary=stage.root.fields
	var count := int(f.get(STOCK[action][1],0))
	if stage.part=="part1" and stage.root.frame==565 and f.get("jiaose")==3 \
			and f.get("qs_del_fn")==0 and f.get("qs_gd_fn")==0 and f.get("qs_act")==action \
			and not (v.debug_layer!=null and v.debug_layer.infinite_items):
		count-=1
	return maxi(0,count)

func foe_for(id: int) -> int:
	for base in [1092,1124,2033,2064]:
		if id>=base and id<base+3:
			return id-base
	return -1

func alive(f: Dictionary, slot: String) -> bool:
	return f.get(slot+"_n",0)>1 and f.get(slot+"_del",0)==0 and f.get(slot+"_n_lif",0)>0

func command(v: Variant, clip: Variant) -> Dictionary:
	var id: int=clip.id
	var stage: Variant=v.stage
	var b: Dictionary=stage.buttons[str(id)]
	if b.events.is_empty() or not clip.fields.get("_visible",true):
		return {}
	var hits := Rect2()
	for state in b.states:
		if "HitTest" in state.states:
			var bounds: Rect2=stage.bounds(v.make_button_child(clip,state))
			if bounds.has_area():
				hits=bounds if not hits.has_area() else hits.merge(bounds)
	if not ARENA.intersects(hits):
		return {}
	var f: Dictionary=stage.root.fields
	var foe := foe_for(id)
	var name: String=COMMANDS.get(id,"")
	var cost := ""
	var skill: Dictionary=skills.get(id,{})
	if foe>=0:
		if not alive(f,FOES[foe]):
			return {}
		name="敌方 "+NUMERALS[foe]
		cost="气血 "+str(display_hp(f[FOES[foe]+"_n_lif"]))
	elif id in FRIEND_QS or id in FRIEND_YH:
		var actor := "qs" if id in FRIEND_QS else "yh"
		for who in party(stage):
			if who[0]==actor:
				name=Gallery.data.portraits[who[1]].name
		if name=="":
			return {}
		cost="选定同伴"
	elif not skill.is_empty() and STOCK.has(int(skill.action)):
		var item: Array=STOCK[int(skill.action)]
		name=item[0]
		cost="余 "+str(medicine_left(v,int(skill.action)))
	elif name=="":
		for word in b.labels:
			var label: String=word.replace(" ","")
			if label.length()>1 or label=="返":
				name="返回" if label=="返" else label
				break
		if name=="" and not b.labels.is_empty():
			name="术式"+str(b.labels[0])
	if name=="":
		return {}
	if skill.get("mag")!=null and skill.mag>0:
		cost="灵 "+str(int(skill.mag))
	if skill.get("lif")!=null and skill.lif>0:
		cost+="体 "+str(int(skill.lif))
	if id==1115:
		cost="灵 10"
	if name=="怒气爆发":
		cost="怒 100"
	if skill.get("target")==4:
		cost+=" · 全体"
	return {"clip":clip,"title":name,"cost":cost,"foe":foe,"hits":hits}

func commands(v: Variant) -> Array:
	var items := []
	var seen := {}
	if not is_battle(v.stage):
		return items
	for clip in v.stage.root.layers.values():
		if v.stage.buttons.has(str(clip.id)) and not seen.has(clip.id):
			var item := command(v,clip)
			if not item.is_empty():
				seen[clip.id]=true
				items.append(item)
	# Keep the order independent of SWF painting depth when navigating by number.
	items.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		if (a.title=="返回")!=(b.title=="返回"):
			return b.title=="返回"
		return a.clip.id<b.clip.id)
	var cols := mini(4,items.size())
	var rows := ceili(items.size()/4.0)
	for i in items.size():
		var w := 326.0/cols
		var h := 40. if rows==1 else 72.0/rows
		items[i].rect=Rect2(155+(i%cols)*w,336-h*rows+floori(float(i)/cols)*h,w-3,h-3)
	return items

func foe_rect(_stage: Variant, index: int) -> Rect2:
	# Painted bounds include offscreen FX and shift as enemies change pose.
	# Use fixed target rows, leaving the central stage free for the camera.
	return Rect2(-49 if wide_arena else 5,52+78*index,88,19)

func command_at(stage: Variant, items: Array, point: Vector2) -> Variant:
	for item in items:
		if item.rect.has_point(point):
			return item.clip
	for item in items:
		if item.foe>=0 and foe_rect(stage,item.foe).has_point(point):
			return item.clip
		if (item.foe>=0 or item.clip.id in FRIEND_QS or item.clip.id in FRIEND_YH) and item.hits.has_point(point):
			return item.clip
	return null

func local_point(v: CanvasItem, event: InputEventMouse) -> Vector2:
	return v.get_global_transform_with_canvas().affine_inverse()*event.position

func sync_cursor(items: Array) -> void:
	var ids := []
	for item in items:
		ids.append(item.clip.id)
	if ids.is_empty():
		cursor_index=0
		last_command_ids.clear()
		active_target_role=""
		active_target_foe=-1
		active_target_ally=""
		return
	if ids!=last_command_ids:
		var prev_id: int = last_command_ids[cursor_index] if cursor_index>=0 and cursor_index<last_command_ids.size() else -1
		var kept := ids.find(prev_id)
		cursor_index=kept if kept>=0 else 0
		last_command_ids=ids
	cursor_index=clampi(cursor_index,0,items.size()-1)
	var focused: Dictionary=items[cursor_index]
	active_target_foe=int(focused.foe)
	active_target_ally=""
	active_target_role=""
	if active_target_foe>=0 and active_target_foe<FOES.size():
		active_target_role=FOES[active_target_foe]+"_v"
	elif focused.clip.id in FRIEND_QS:
		active_target_ally="qs"
		active_target_role="qs_img"
	elif focused.clip.id in FRIEND_YH:
		active_target_ally="yh"
		active_target_role="yh_img"

func _press_command(v: Variant, hit: Variant, keycode: int) -> void:
	var stage: Variant=v.stage
	var skill: Dictionary=skills.get(hit.id,{})
	var action := int(skill.get("action",0))
	if STOCK.has(action) and medicine_left(v,action)==0:
		warning="青霜已选用最后一份" if stage.root.fields.get(STOCK[action][1],0)>0 else "道具不足"
		warning_until=Time.get_ticks_msec()+1700
		v.queue_redraw()
		return
	pressed_key=keycode
	pressed_button=hit
	var before: int=stage.root.frame
	stage.button_event(hit,"press")
	var f: Dictionary=stage.root.fields
	warning=""
	if before==stage.root.frame:
		if not skill.is_empty():
			if (skill.get("mag")!=null and skill.mag>f.get(skill.actor+"_min_mag",0)) or (skill.get("lif")!=null and skill.lif>f.get(skill.actor+"_min_lif",0)):
				warning=str(f.get("tsk",""))
		if hit.id in [1039,1101,1959,2040] and f.get("yh_pow_fn" if hit.id in [1101,2040] else "qs_pow_fn",0)<=0:
			warning="怒气未满"
		warning_until=Time.get_ticks_msec()+1700
	v.queue_redraw()

func handle(v: Variant, event: InputEvent) -> bool:
	var stage: Variant=v.stage
	var mouse: bool=event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT
	var num_key: bool=event is InputEventKey and event.keycode>=KEY_1 and event.keycode<=KEY_9
	var nav_key: bool=event is InputEventKey and event.keycode in [KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT,KEY_W,KEY_A,KEY_S,KEY_D,KEY_ENTER,KEY_KP_ENTER,KEY_SPACE,KEY_BACKSPACE,KEY_ESCAPE]
	if pressed_button!=null:
		if (mouse and pressed_key==0) or (event is InputEventKey and pressed_key!=0 and event.keycode==pressed_key):
			if not event.pressed:
				var old: Variant=pressed_button
				pressed_button=null
				pressed_key=0
				var cancel: bool=mouse and stage.root.layers.get(int(old.instance.depth))==old and command_at(stage,commands(v),local_point(v,event))!=old
				stage.button_event(old,"releaseOutside" if cancel else "release")
				v.queue_redraw()
			return true
		# Do not open a modal between a press and its matching release.
		return event is InputEventMouse or (event is InputEventKey and event.pressed)
	if not is_battle(stage) or (not num_key and not nav_key and not event is InputEventMouse):
		return false
	var items := commands(v)
	sync_cursor(items)
	var hit: Variant=null
	if num_key:
		var slot: int=event.keycode-KEY_1
		if event.echo or not event.pressed or slot>=items.size():
			return true
		cursor_index=slot
		sync_cursor(items)
		hit=items[slot].clip
	elif nav_key:
		if not event.pressed or event.echo:
			return event.keycode!=KEY_ESCAPE
		if items.is_empty():
			return false
		var cols := mini(4,items.size())
		match event.keycode:
			KEY_LEFT,KEY_A:
				cursor_index=posmod(cursor_index-1,items.size())
				sync_cursor(items)
				v.queue_redraw()
				return true
			KEY_RIGHT,KEY_D:
				cursor_index=posmod(cursor_index+1,items.size())
				sync_cursor(items)
				v.queue_redraw()
				return true
			KEY_UP,KEY_W:
				var step := cols if items.size()>4 else 1
				cursor_index=posmod(cursor_index-step,items.size())
				sync_cursor(items)
				v.queue_redraw()
				return true
			KEY_DOWN,KEY_S:
				var step := cols if items.size()>4 else 1
				cursor_index=posmod(cursor_index+step,items.size())
				sync_cursor(items)
				v.queue_redraw()
				return true
			KEY_ENTER,KEY_KP_ENTER,KEY_SPACE:
				hit=items[cursor_index].clip
			KEY_BACKSPACE,KEY_ESCAPE:
				for i in items.size():
					if items[i].title=="返回":
						cursor_index=i
						hit=items[i].clip
						break
				if hit==null:
					return false
	else:
		hit=command_at(stage,items,local_point(v,event))
		hover_id=hit.id if hit!=null else -1
		if hit!=null:
			for i in items.size():
				if items[i].clip==hit:
					cursor_index=i
					break
			sync_cursor(items)
		v.queue_redraw()
		if not mouse or not event.pressed or hit==null:
			return true
	_press_command(v,hit,event.keycode if (num_key or nav_key) else 0)
	return true

func combat(v: Variant, ui: Variant) -> void:
	var stage: Variant=v.stage
	var f: Dictionary=stage.root.fields
	wide_arena=v.get_viewport_rect().size.x/v.scale.x>=606
	var members := party(stage)
	var items := commands(v)
	sync_cursor(items)
	var pulse := 0.5+0.5*sin(Time.get_ticks_msec()*0.008)
	var victory: bool=stage.root.named.has("qs_win_menu")
	var board := ""
	for item in items:
		if item.title=="重新开始":
			board="角色全灭"
		if item.title=="继续":
			board="战斗胜利   ·   经验 "+str(int(f.get("all_exp",0)))
			if item.clip.id in [1227,2283,2296]:
				var actor := "qs" if item.clip.id==2283 or stage.root.frame==653 else "yh"
				var who: String="qs" if actor=="qs" else members.back()[1]
				board=Gallery.data.portraits[who].name+"升级   ·   等级  "+str(int(f.get(actor+"_lev",1)))
	if board!="":
		ui.panel(v,Rect2(127,102,246,60))
		ui.label(v,Rect2(128,113,244,38),board,16,GOLD)
	elif stage.part=="part1" and stage.root.named.has("boss_v") and f.has("boss_lif"):
		# The second duel uses a separate counter initialized at frame 745.
		var hp := display_hp(f.boss_lif)
		ui.panel(v,Rect2(158,10,184,27))
		ui.label(v,Rect2(164,12,172,15),"织炎    %d / 130"%hp,11,GOLD)
		meter(v,Rect2(168,28,164,4),hp/130.0,Color("ce4a32"))
	elif not victory:
		for i in FOES.size():
			var slot: String=FOES[i]
			if not alive(f,slot):
				continue
			var box := foe_rect(stage,i)
			var hp := display_hp(f[slot+"_n_lif"])
			var cap := maxi(1,int(f.get(slot+"_lif",hp)))
			var tag: String=NUMERALS[i]+"  %d/%d"%[hp,cap]
			if f.get(slot+"_hun",0)>0:
				tag+=" 眩晕"
			if f.get(slot+"_dong",0)>0:
				tag+=" 冰冻"
			ui.panel(v,box,Color("5c3424") if active_target_foe==i else Color("10282bf6"))
			if active_target_foe==i:
				v.draw_rect(box.grow(1.4),Color(GOLD,0.65+0.35*pulse),false,1.5)
				ornament(v,Vector2(box.end.x+6.0,box.get_center().y),3.6+pulse*1.0,GOLD)
			ui.label(v,Rect2(box.position,Vector2(88,13)),tag,8)
			meter(v,Rect2(box.position+Vector2(6,13),Vector2(76,2.8)),float(hp)/cap,Color("ce4a32"))
	for i in members.size():
		var b_origin := Vector2(7,343-45*(members.size()-i))
		badge(v,ui,members[i],b_origin)
		if active_target_ally==members[i][0]:
			var ally_box := Rect2(b_origin+Vector2(14,0),Vector2(125,42))
			v.draw_rect(ally_box.grow(1.2),Color(GOLD,0.65+0.35*pulse),false,1.6)
			ornament(v,Vector2(ally_box.end.x+5.5,ally_box.get_center().y),3.4+pulse,GOLD)
	var show_warning := warning!="" and Time.get_ticks_msec()<warning_until
	if not items.is_empty():
		var top: float=items[0].rect.position.y-5
		ui.panel(v,Rect2(149,top,338,340-top),Color("0b2126e9"))
		if not show_warning:
			ui.label(v,Rect2(154,top-13,328,12),"WASD/方向键 选招 · 1-9 快捷 · Enter/空格 确认 · Esc 返回",8,JADE,HORIZONTAL_ALIGNMENT_RIGHT)
		for i in items.size():
			var item: Dictionary=items[i]
			var box: Rect2=item.rect
			var focused: bool=(i==cursor_index)
			var hot: bool=focused or item.clip.id==hover_id or pressed_button==item.clip
			ui.panel(v,box,Color("8c4930") if hot else Color("1a3a3c"))
			if focused:
				v.draw_rect(box.grow(-0.5),Color(GOLD,0.72+0.28*pulse),false,1.4)
				ornament(v,Vector2(box.position.x+2.0,box.get_center().y),2.6+0.6*pulse,PAPER)
			var y := box.get_center().y
			var x := box.position.x
			ui.label(v,Rect2(x+3,y-9,14,18),str(i+1),9,PAPER if focused else GOLD)
			ui.label(v,Rect2(x+14,y-(15 if item.cost!="" else 10),box.size.x-16,20),item.title,11,PAPER)
			if item.cost!="":
				ui.label(v,Rect2(x+12,y+3,box.size.x-14,12),item.cost,8,GOLD if focused else JADE)
	elif not victory and not v.battle.director.shot.is_empty():
		# No buttons are active during the AS animation. Show the actual
		# command in the same rail without creating a clickable command.
		var action: Dictionary=v.battle.director.shot
		var title: String=action.title
		if action.role in ["qs_img","yh_img"]:
			var actor: String="青霜" if action.role=="qs_img" else Companion.NAMES[party(v.stage).back()[1]]
			ui.panel(v,Rect2(171,312,158,25),Color("10282bec"))
			ui.label(v,Rect2(175,313,150,22),actor+"   ·   "+title,12,GOLD)
	if show_warning:
		ui.panel(v,Rect2(184,210,170,23),Color("75362c"))
		ui.label(v,Rect2(184,210,170,23),warning,12,GOLD)

func draw(v: Variant, ui: Variant) -> void:
	var stage: Variant=v.stage
	var r: Variant=stage.root
	if is_battle(stage):
		combat(v,ui)
		return
	var words: String=str(r.fields.get("all_talk",""))
	var box: Variant=r.named.get("dia_box")
	if (box!=null and box.fields.get("_visible",true)) or words!="":
		if words=="" and box!=null:
			words=str(box.fields.get("show_talk",""))
		if words!="":
			var dat: Variant=r.named.get("a_talk_dat")
			var frame: int=dat.frame if dat!=null else 0
			var entry: Dictionary=ui.profile(r.fields.get("toux"),frame,r.fields.get("scen_e"))
			if not ui.logbook.is_empty() and ui.logbook.back().words==words:
				entry=ui.logbook.back()
			draw_dialogue(v,ui,words,entry)
		return
	if ui.page=="" and (r.named.has("bj_d") or r.named.has("zd_map")):
		exploration(v,ui)
