extends RefCounted
## Save, load and leave the current chapter. The current stage remains live
## but paused until the player accepts a destructive action.
const TRACKS := ["master","music","effects","voice"]
const SLOT_ORDER := ["slot1","slot2","slot3","confirm","close"]
const LABELS := {"save":"存档","load":"读档","title":"返回主菜单","quit":"结束游戏"}
const ACCEPT := {"save":"覆盖存档","load":"确认读档","title":"返回主菜单","quit":"结束游戏"}
var parent_index := -1
var original_slot := 1
var slot_times: Array[String]=[]
var previous_page := ""
var pending := ""
var accept_selected := false

func save_reason(v: Variant) -> String:
	var root: Variant=v.stage.root
	if v.at_title():
		return "请进入游戏后再存档"
	if not v.stage.saved.is_valid() and not v.jump_save:
		return "当前存档服务不可用"
	if v.ui.hud.is_battle(v.stage):
		return "战斗中不能存档"
	var box: Variant=root.named.get("dia_box")
	if str(root.fields.get("all_talk",""))!="" or (box!=null and box.fields.get("_visible",true)):
		return "对话中不能存档"
	if v.Cutscene.active(v.stage):
		return "过场中不能存档"
	if v.importing or not v.transfer.is_empty():
		return "继承进度时不能存档"
	if not root.named.has("gamesave") or v.find_id(root,658 if v.stage.part=="part1" else 1200)==null:
		return "请回到可自由行动的地图后再存档"
	return ""

func actions(v: Variant) -> Array:
	return ["load","quit"] if v.at_title() else ["save","load","title","quit"]

func order(v: Variant) -> Array:
	return TRACKS+["mute","retro","shake"]+actions(v)+["history","close"]

func cells(v: Variant) -> Array:
	var ui: Variant=v.ui
	if ui.page=="confirm":
		return [["cancel",Rect2(117,193,122,30),"取消   Esc"],
			["accept",Rect2(261,193,122,30),"确认保存" if pending=="save" and v.jump_save else ACCEPT[pending]]]
	var buttons := [["mute",Rect2(44,218,66,25),"取消静音" if ui.muted else "静音"],
		["retro",Rect2(116,218,66,25),"怀旧音源" if ui.retro_audio else "重制音源"],
		["shake",Rect2(188,218,66,25),"震动 开" if ui.shake else "震动 关"],
		["history",Rect2(44,267,210,31),"对白回看    H"],
		["close",Rect2(289,267,165,31),"关闭设置    Esc" if v.at_title() else "继续游戏    Esc"]]
	var choices := actions(v)
	for i in choices.size():
		var y := 88+i*40 if choices.size()==4 else 106+i*63
		buttons.append([choices[i],Rect2(289,y,165,32),LABELS[choices[i]]])
	for i in TRACKS.size():
		buttons.append([TRACKS[i]+"-",Rect2(91,90+i*31,22,22),"−"])
		buttons.append([TRACKS[i]+"+",Rect2(230,90+i*31,22,22),"+"])
	return buttons

func draw_settings(v: Variant, focus: String) -> void:
	var ui: Variant=v.ui
	ui.panel(v,Rect2(24,20,452,310))
	ui.label(v,Rect2(112,28,276,29),"设 置" if v.at_title() else "游 戏 菜 单",19,ui.GOLD)
	for x in [171,329]:
		ui.hud.ornament(v,Vector2(x,43),3,ui.GOLD)
	v.draw_line(Vector2(271,65),Vector2(271,299),Color(ui.GOLD,.52),.6)
	v.draw_line(Vector2(44,257),Vector2(454,257),Color(ui.GOLD,.52),.6)
	ui.label(v,Rect2(44,61,210,20),"声音与画面",13,ui.JADE)
	ui.label(v,Rect2(289,61,165,20),"上部" if v.stage.part=="part1" else "下部",13,ui.JADE)
	for i in TRACKS.size():
		var amount := int(ui.get(TRACKS[i]))
		var y := 90+i*31
		var selected: bool=focus==TRACKS[i]
		if selected:
			v.draw_rect(Rect2(41,y-3,216,28),Color("7d412c66"))
			v.draw_rect(Rect2(41,y-3,216,28),Color(ui.GOLD,.8),false,.8)
		ui.label(v,Rect2(45,y,41,22),["总音量","配 乐","音 效","配 音"][i],12,ui.PAPER)
		ui.hud.meter(v,Rect2(120,y+9,74,4),amount*.01,ui.GOLD if selected else ui.JADE)
		ui.label(v,Rect2(196,y,31,22),str(amount),11,ui.PAPER)
	var reason := "" if v.at_title() else save_reason(v)
	var help := "方向键选择  ·  左右调音量  ·  Tab 切栏  ·  Enter 确认  ·  Esc "
	help+="关闭设置" if v.at_title() else "继续游戏"
	if v.jump_save:
		help="直跳进度可手动保存，剧情可能不完整，建议选空槽。"
	ui.label(v,Rect2(36,303,428,20),reason if reason!="" else help,10,ui.JADE if reason=="" else Color("ffcf99"))

func draw_question(v: Variant) -> void:
	var ui: Variant=v.ui
	ui.panel(v,Rect2(78,98,344,151))
	var title: String=LABELS[pending]+"？"
	var detail := "未保存的进度将丢失。"
	match pending:
		"save":
			title="覆盖第 %d 槽的存档？"%v.store.slot
			detail="原存档将被替换，无法撤销。"
			if v.jump_save:
				var exists:=FileAccess.file_exists(v.store.path())
				title="将直跳进度存入第 %d 槽？"%v.store.slot
				detail="剧情可能不完整。将覆盖原存档！" if exists else "剧情可能不完整。此槽会标为直跳。"
		"load":
			title="读取第 %d 槽的存档？"%v.store.slot
			detail="未保存的进度将丢失。存档本身不会改变。"
		"title":
			detail="未保存的进度将丢失，游戏将回到标题画面。"
		"quit":
			detail="游戏窗口将关闭。" if v.at_title() else "未保存的进度将丢失，游戏窗口将关闭。"
	ui.label(v,Rect2(94,112,312,31),title,17,ui.GOLD)
	ui.label(v,Rect2(94,149,312,24),detail,12,ui.PAPER)
	ui.label(v,Rect2(96,226,308,16),"左右选择  ·  Enter 确认  ·  Esc 取消",9,ui.JADE)

func show(v: Variant, page: String) -> void:
	if page!="":
		v.tip_until=0
	v.ui.page=page
	v.ui.hot=""
	v.ui.held=""
	v.paused=page!=""
	v.stage.keys.clear()
	v.held_dir_codes.clear()
	v.queue_redraw()

func notice(v: Variant, message: String) -> void:
	v.tip=message
	v.tip_until=Time.get_ticks_msec()+2400
	v.queue_redraw()

func ask(v: Variant, action: String) -> void:
	if v.ui.page=="confirm":
		return
	previous_page=v.ui.page
	pending=action
	accept_selected=false
	show(v,"confirm")

func answer(v: Variant, accepted: bool) -> void:
	show(v,previous_page)
	if not accepted:
		return
	match pending:
		"quit": v.quit_requested.emit()
		"title": v.return_to_title()
		"load","save": commit_slot(v,true)

func leave_subpage(v: Variant) -> void:
	if v.ui.page in ["save","load"]:
		v.store.slot=original_slot
	if parent_index>=0:
		v.ui.menu_index=parent_index
		show(v,"settings")
	else:
		show(v,"")
	parent_index=-1

func open_subpage(v: Variant, action: String) -> void:
	parent_index=order(v).find(action) if v.ui.page=="settings" else -1
	original_slot=v.store.slot
	show(v,action)

func commit_slot(v: Variant, accepted := false) -> void:
	# Re-read at confirmation in case the slot disappeared while browsing.
	# Never reset the running game for a missing or incomplete save.
	if v.ui.page=="load":
		var data: Dictionary=v.store.load_slot()
		if data.is_empty():
			notice(v,"存档无法读取" if FileAccess.file_exists(v.store.path()) else "空槽，请选择已有存档")
		elif not v.at_title() and not accepted:
			ask(v,"load")
		else:
			v.return_to_title(data)
		return
	var reason := save_reason(v)
	if reason!="":
		notice(v,reason)
	elif not accepted and (v.jump_save or FileAccess.file_exists(v.store.path())):
		ask(v,"save")
	elif v.save_from_menu(accepted):
		show(v,"")
	else:
		notice(v,"保存失败，请检查磁盘空间与写入权限")
