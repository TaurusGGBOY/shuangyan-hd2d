extends CanvasLayer
## F10 inspector. Only a mutation isolates the current stage. Merely opening the
## inspector leaves the player's pause state, save callback and slots intact.
const FONT = preload("res://fonts/WenKai.ttf")
const Assets = preload("res://view/sy_debug_assets.gd")
const INK := Color("0d2129f2")
const GOLD := Color("e6c587")
const JADE := Color("9edaca")
const BOSSES := {"zy":"织炎", "dragon":"紫翼龙兽", "vine":"藤妖", "lord":"魔界首领",
	"possessed":"魔化李吉", "flame":"炎形 · 借首领数值", "frost":"冰霜 · 借首领数值"}
const SLOTS := ["ema","emb","emc"]
const PARTY := ["yh","hh","wj","yx","lj"]
const BIOMES := {"":"随地图","grove":"竹林山道","chamber":"室内厅堂","mist":"云海仙山",
	"grotto":"幽冥洞窟","frost":"寒冰雪域","courtyard":"山庄庭院","bank":"水岸桥亭",
	"ember":"熔岩赤炎","forge":"铸剑炉"}
const LIGHT := {"":"自然光","day":"白昼","dawn":"晨曦","dusk":"黄昏","interior":"室内",
	"cave":"洞窟","cold":"冷光","ember":"火光"}
const WEATHER := {"":"随生态","mist":"云雾","grove":"竹叶","courtyard":"枫叶","bank":"雨丝",
	"frost":"飞雪","ember":"火星","chamber":"浮尘","grotto":"流萤","forge":"炉火"}
const STATS := {"lif":"气血 HP","mag":"灵力 MP","pow":"怒气","lev":"等级","dd":"物攻",
	"dr":"物防","fd":"炎攻","fr":"炎防","cd":"霜攻","cr":"霜防","itm_mon":"金钱"}
var view: Variant
var session: WeakRef
var invincible := false
var infinite_mp := false
var infinite_rage := false
var one_hit_kill := false
var damage_mult := 1.0
var infinite_items := false
var exp_mult := 1.0
var game_speed := 1.0
var move_speed_mult := 1.0
var no_encounters := false
var noclip := false
var endless := false
var panel: PanelContainer
var tabs: TabContainer
var status: Label
var heading: Label
var old_pause := false
var old_page := ""
var part_select: OptionButton
var map_number: LineEdit
var mode_select: OptionButton
var map_type: OptionButton
var selectors := {}
var enemies: Array[OptionButton] = []
var boss_select: OptionButton
var form_select: OptionButton
var partner: OptionButton
var actor: OptionButton
var stat: OptionButton
var amount: LineEdit
var flag: OptionButton
var flag_value: LineEdit
var movie: OptionButton
var assets: Assets
var sprites: Dictionary
var spec_part := ""
var silent_cli := false
var _switch_widgets := {}
var _mult_widgets := {}
var _toast_layer: CanvasLayer
var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_ttl := 0.0

const SPEED_OPTIONS := [1.0, 1.5, 2.0, 3.0, 5.0]
const SPEED_CYCLE := [1.0, 2.0, 3.0, 5.0]
const MOVE_OPTIONS := [1.0, 1.5, 2.0, 3.0]
const DMG_OPTIONS := [1.0, 2.0, 5.0, 10.0]
const EXP_OPTIONS := [1.0, 2.0, 5.0, 10.0]
const HOTKEY_LABELS := {
	"invincible": "无限生命 (Ctrl+1)",
	"infinite_mp": "无限灵力 (Ctrl+2)",
	"infinite_rage": "无限怒气 (Ctrl+3)",
	"one_hit_kill": "一击必杀 (Ctrl+4)",
	"infinite_items": "物品不减 (Ctrl+5)",
	"no_encounters": "野外免遇敌 (Ctrl+7)",
	"noclip": "穿墙模式 (Ctrl+8)",
	"endless": "无限回合",
}

static func enabled(args: PackedStringArray, _debug := OS.is_debug_build()) -> bool:
	return "--no-debug-modifier" not in args

static func mount(host: Node, source: Control) -> void:
	var args := OS.get_cmdline_user_args()
	if not enabled(args):
		return
	var inspector: CanvasLayer=load("res://view/sy_debug_modifier.gd").new()
	inspector.name="DebugModifier"
	inspector.layer=120
	inspector.visible=false
	host.add_child(inspector)
	inspector.setup(source,args)

func setup(source: Control, args: PackedStringArray) -> void:
	view=source
	view.debug_layer=self
	bind_stage(view.stage)
	var host := get_parent()
	if host != null and _toast_layer == null:
		_toast_layer = CanvasLayer.new()
		_toast_layer.name = "TrainerToast"
		_toast_layer.layer = 121
		_toast_layer.visible = false
		host.add_child(_toast_layer)
	# Direct headless CLI runs have no sound output and --quit-after skips
	# asynchronous drain. Recording scripts and graphical hosts keep their rack.
	silent_cli=DisplayServer.get_name()=="headless" and AudioServer.get_driver_name()=="Dummy" \
			and "--script" not in OS.get_cmdline_args()
	for arg in args:
		if arg.begins_with("--mod-") and not command(arg):
			printerr("[SY_MOD] 参数无效 ",arg)

func _exit_tree() -> void:
	if is_instance_valid(_toast_layer):
		_toast_layer.queue_free()
		_toast_layer = null

func bind_stage(stage: Variant) -> void:
	if stage == null:
		return
	stage.value_filter = Callable(self, "_filter_value")
	stage.hit_filter = Callable(self, "_filter_hit")

func _filter_value(stage: Variant, name: String, before: Variant, value: Variant) -> Variant:
	if not endless and before != null:
		var enemy_hp: bool = name in ["ema_n_lif", "emb_n_lif", "emc_n_lif"] \
				or (name == "boss_lif" and stage.part == "part1" and stage.root.named.has("boss_v"))
		if enemy_hp:
			var prev: float = stage.number(before)
			var next_v: float = stage.number(value)
			if next_v < prev:
				if one_hit_kill:
					return 0.0
				if damage_mult > 1.0:
					return maxf(0.0, prev - (prev - next_v) * damage_mult)
	if exp_mult > 1.0:
		var victory_frame: bool = (stage.root.frame in [646, 647, 648]) if stage.part == "part1" \
				else (stage.root.frame in [467, 468, 469])
		if victory_frame:
			if name in ["qs_exp", "yh_exp"] and before != null:
				var prev_e: float = stage.number(before)
				var next_e: float = stage.number(value)
				if next_e > prev_e:
					return prev_e + (next_e - prev_e) * exp_mult
			elif name in ["qs_exp_show", "yh_exp_show"]:
				var show_e: float = stage.number(value)
				if show_e > 0.0:
					return show_e * exp_mult
	if infinite_items:
		var in_save_load: bool = (stage.root.frame >= 41 and stage.root.frame <= 113) if stage.part == "part1" \
				else (stage.root.frame >= 132 and stage.root.frame <= 204)
		if not in_save_load and name in ["itm_zxc", "itm_hld", "itm_tyf"] and before != null:
			var prev_i: float = stage.number(before)
			var next_i: float = stage.number(value)
			if prev_i > 0.0 and next_i < prev_i:
				return before
	return value

func _filter_hit(c: Variant, args: Array) -> bool:
	if noclip and c.instance.get("name") == "don":
		return true
	if no_encounters and view != null and view.stage != null \
			and view.stage.root.named.has("zd_map") \
			and c == view.stage.root.named.get("rw") and args.size() >= 2:
		return true
	return false

func _process(delta: float) -> void:
	if _toast_ttl > 0.0:
		_toast_ttl -= delta
		if _toast_ttl <= 0.0 and is_instance_valid(_toast_layer):
			_toast_layer.visible = false

func _show_toast(message: String) -> void:
	if not is_instance_valid(_toast_layer):
		return
	if not is_instance_valid(_toast_panel):
		_toast_panel = PanelContainer.new()
		_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_toast_panel.anchor_left = 1.0
		_toast_panel.anchor_right = 1.0
		_toast_panel.anchor_top = 0.0
		_toast_panel.anchor_bottom = 0.0
		_toast_panel.offset_left = -360.0
		_toast_panel.offset_right = -24.0
		_toast_panel.offset_top = 20.0
		_toast_panel.offset_bottom = 64.0
		_toast_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		var box := _box(Color("0d2129e8"), GOLD)
		box.set_content_margin_all(10)
		_toast_panel.add_theme_stylebox_override("panel", box)
		_toast_label = Label.new()
		_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_toast_label.add_theme_font_override("font", FONT)
		_toast_label.add_theme_font_size_override("font_size", 20)
		_toast_label.add_theme_color_override("font_color", GOLD)
		_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_toast_panel.add_child(_toast_label)
		_toast_layer.add_child(_toast_panel)
	_toast_label.text = message
	_toast_ttl = 1.8
	_toast_layer.visible = true

func _handle_hotkey(keycode: int) -> bool:
	var toggled_on := true
	var msg := ""
	match keycode:
		KEY_1:
			invincible = not invincible
			toggled_on = invincible
			msg = "无限生命：%s" % ("开启" if invincible else "关闭")
		KEY_2:
			infinite_mp = not infinite_mp
			toggled_on = infinite_mp
			msg = "无限灵力：%s" % ("开启" if infinite_mp else "关闭")
		KEY_3:
			infinite_rage = not infinite_rage
			toggled_on = infinite_rage
			msg = "无限怒气：%s" % ("开启" if infinite_rage else "关闭")
		KEY_4:
			one_hit_kill = not one_hit_kill
			toggled_on = one_hit_kill
			msg = "一击必杀：%s" % ("开启" if one_hit_kill else "关闭")
		KEY_5:
			infinite_items = not infinite_items
			toggled_on = infinite_items
			msg = "物品不减：%s" % ("开启" if infinite_items else "关闭")
		KEY_6:
			var idx := SPEED_CYCLE.find(game_speed)
			game_speed = SPEED_CYCLE[(idx + 1) % SPEED_CYCLE.size()]
			toggled_on = game_speed > 1.0
			msg = "游戏变速：%sx" % str(game_speed).trim_suffix(".0")
		KEY_7:
			no_encounters = not no_encounters
			toggled_on = no_encounters
			msg = "野外免遇敌：%s" % ("开启" if no_encounters else "关闭")
		KEY_8:
			noclip = not noclip
			toggled_on = noclip
			msg = "穿墙模式：%s" % ("开启" if noclip else "关闭")
		KEY_0:
			_reset_cheats()
			return true
		_:
			return false
	if view and view.rack:
		view.rack.menu_sound(toggled_on)
	_sync_trainer_ui()
	_show_toast(msg)
	_note(msg)
	return true

func command(arg: String) -> bool:
	var pair := arg.split("=",true,1)
	if pair.size()!=2:
		return false
	var v := pair[1].split(":")
	if pair[0]=="--mod-preview" and v.size()==2:
		open_panel(4)
		return assets.select_pose(v[0],v[1])
	if v.size()<3 or v[0] not in ["part1","part2"]:
		return false
	if pair[0]=="--mod-battle" and v.size()==3 and v[1]=="boss":
		return boss(v[0],v[2])
	if pair[0]!="--mod-jump" or not v[2].is_valid_int() or v.size()>4:
		return false
	var mode := 1
	if v.size()==4:
		if v[3] not in ["mode=1","mode=2","mode=3"]:
			return false
		mode=int(v[3].right(1))
	return jump(v[0],v[1],int(v[2]),mode)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode==KEY_F10:
		if event.pressed and not event.echo:
			if visible:
				close_panel()
			else:
				open_panel()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
		var focus := get_viewport().gui_get_focus_owner()
		if panel and focus is LineEdit and panel.is_ancestor_of(focus):
			return
		if _handle_hotkey(event.keycode):
			get_viewport().set_input_as_handled()

# SourceView uses _input before Godot dispatches GUI events. Leave the event
# available to embedded controls, but prevent a second click on the game.
func panel_input(event: InputEvent) -> bool:
	if not visible:
		return false
	if event is InputEventMouse:
		return panel.get_global_rect().has_point(event.position)
	var focus := get_viewport().gui_get_focus_owner()
	return event is InputEventKey and focus is LineEdit and panel.is_ancestor_of(focus)

func open_panel(tab := -1) -> void:
	if not panel:
		_build()
	if not visible:
		old_pause=view.paused
		old_page=view.ui.page
		view.paused=true
		view.stage.keys.clear()
		if view.rack:
			view.rack.controls(view.ui,true)
		visible=true
	_refresh()
	if tab>=0:
		tabs.current_tab=tab

func close_panel() -> void:
	assets.stop_audio()
	var focus := get_viewport().gui_get_focus_owner()
	if focus and panel.is_ancestor_of(focus):
		focus.release_focus()
	visible=false
	view.paused=old_pause if old_page==view.ui.page else view.ui.page!=""
	if view.rack:
		view.rack.controls(view.ui,view.paused)
	view.queue_redraw()

func isolated() -> bool:
	return session!=null and session.get_ref()==view.stage

func reset_projection() -> void:
	view.ui.hud.preview_partner=""
	if assets:
		assets.stop_audio()
	if view.environment_preview:
		view.environment_preview.figures.preview_roles.clear()
		view.environment_preview.preview_options.clear()
		view.environment_preview.scene_key="__reload"
		for item in selectors.values():
			item.select(0)

func _isolate() -> void:
	session=weakref(view.stage)
	view.jump_save=true
	view.stage.saved=Callable()
	view.transfer={}
	view.importing=false

func _prepare(part: String) -> void:
	if view.stage.part!=part:
		view.initialize(part,view.save_root)
	_isolate()
	var stage: Variant=view.stage
	var f: Dictionary=stage.root.fields
	if not f.has("qs_n_lif") or view.at_title():
		stage.start(86 if part=="part1" else 177)
		for i in 40:
			stage.step()
		f=stage.root.fields
		f.scen=1
	else:
		# Re-entering the same frame must also recreate its child clips.
		stage.start()
		stage.root.fields=f
	stage.events.clear()
	f.merge({"talk_fn":0,"sel_tp":0,"all_talk":"","f":3,"mou_con":"off"},true)
	if part=="part2" and int(f.get("jiaose2",0))==0:
		f.jiaose2=1
	view.down=null
	view.hover=null
	view.completed=false
	view.elapsed=0.
	view.ui.page=""
	view.ui.hud.clear_talk()
	if view.rack:
		if assets:
			assets.stop_audio()
		view.rack.stop_all()
		view.battle.reset()
		view.battle.visible=true
		view.environment_preview.figures.preview_roles.erase("emb_v")
		view.environment_preview.scene_key="__reload"

func _seek(frame: int) -> void:
	var stage: Variant=view.stage
	stage.tick+=1
	stage.root.playing=true
	stage.seek(stage.root,frame)
	stage.flush()

func _sync(message: String) -> void:
	if view.rack:
		if silent_cli:
			view.stage.events.clear()
			view.rack.silent=true
			view.rack.voice_player.set_voice_volume(0.,true)
		view.rack.consume(view.stage)
		view.sync_speech()
		view.environment_preview.sync()
	view.queue_redraw()
	if visible:
		_refresh()
		_note(message)
	print("[SY_MOD] ",message," frame=",view.stage.root.frame)

func jump(part: String, kind: String, index: int, mode := 1) -> bool:
	if part not in ["part1","part2"] or kind not in ["field","map"] or mode not in [1,2,3]:
		return false
	var field := kind=="field"
	var limit := (6 if part=="part2" else 0) if field else (38 if part=="part1" else 72)
	if index<1 or index>limit:
		return false
	_prepare(part)
	var stage: Variant=view.stage
	var f: Dictionary=stage.root.fields
	var key := "bmap_n" if field else "map_n"
	f.merge({"jiaose":mode,"map_x":250,"map_y":175,"del_n":0},true)
	for portal in stage.read_table(part,"portals"):
		if portal.name!=key or portal.value!=index:
			continue
		for name in portal.fields:
			# Portals may also carry story and party changes. Only borrow coordinates.
			if (name in ["map_x","map_y","f","bmap_x","bmap_y","rw_x","rw_y"] or name.begins_with("gw")) and portal.fields[name] is float:
				f[name]=portal.fields[name]
		break
	f[key]=index
	f.sel_tp=0
	if part=="part2" and mode!=3:
		f.scen_e=0 if mode==2 else 1
	_seek(358 if field else (534 if part=="part1" else 347))
	stage.step()
	var node: Variant=stage.root.named.get("zd_map" if field else "bj_d")
	if not node or node.frame!=index:
		return false
	_sync("%s:%s:%d mode=%d  %s"%[part,kind,index,mode,view.ui.hud.place_name(stage)])
	return true

func _catalog() -> Dictionary:
	if sprites.is_empty():
		sprites=JSON.parse_string(FileAccess.get_file_as_string("res://data/hd2d_sprites.json"))
	return sprites

func boss(part: String, key: String) -> bool:
	if not BOSSES.has(key) or part!=("part1" if key in ["zy","dragon"] else "part2"):
		return false
	if part=="part1":
		_prepare(part)
		var f: Dictionary=view.stage.root.fields
		f.merge({"boss":1 if key=="dragon" else 2,"jiaose":1,"sel_tp":5},true)
		_seek(531)
		_sync(part+":boss:"+key)
		return true
	var skin := key in ["flame","frost"]
	var slot: Array=_catalog().part2.enemies.emb_v
	return fight(part,[1,slot.find("lord" if skin else key)+1,1],key)

func fight(part: String, lineup: Array, key := "") -> bool:
	if part not in ["part1","part2"] or lineup.size()!=3 or lineup==[1,1,1]:
		return false
	var rules: Dictionary=_catalog()[part].enemies
	for i in 3:
		var row: Array=rules[SLOTS[i]+"_v"]
		var n := int(lineup[i])
		if n<1 or n>row.size() or (n!=1 and row[n-1]==""):
			return false
	_prepare(part)
	var stage: Variant=view.stage
	var f: Dictionary=stage.root.fields
	f.jiaose=3
	f.bat_bj_n=2
	for i in 3:
		f[SLOTS[i]+"_n"]=lineup[i]
	if key in ["frost","flame"] and view.environment_preview:
		view.environment_preview.figures.preview_roles.emb_v=key
	# Let the original slot clips populate life, defences, experience and AI.
	_seek(548 if part=="part1" else 368)
	var choice: int=stage.label_frame(0,"qs_sel")
	for tick in 48:
		if stage.root.frame==choice:
			break
		stage.step()
	_sync(part+(":boss:"+key+" "+BOSSES[key] if key!="" else ":enemies:"+str(lineup)))
	return stage.root.frame==choice

func _editable() -> Dictionary:
	if not view.stage.root.fields.has("qs_n_lif") or view.at_title():
		jump(view.stage.part,"map",1)
	return view.stage.root.fields

func after_step() -> void:
	var stage: Variant=view.stage
	var f: Dictionary=stage.root.fields
	if isolated():
		if silent_cli:
			stage.events.clear()
		if view.environment_preview:
			var roles: Dictionary=view.environment_preview.figures.preview_roles
			if stage.root.frame<368 or stage.root.frame>=494:
				roles.erase("emb_v")
			# An original story event may have reassigned the companion.
			if roles.has("yh_img") and f.get("jiaose")==3 and roles.yh_img!=view.ui.hud.party(stage).back()[1]:
				for role in ["yh_shw","yh2_shw","yh_img"]:
					roles.erase(role)
				view.ui.hud.preview_partner=""
	if invincible or (endless and view.ui.hud.is_battle(stage)):
		var scripted_zy_hit: bool = stage.part=="part1" and stage.root.frame in [761,762,763,764,765,766] and int(f.get("boss_act",0))==2
		if not scripted_zy_hit:
			for who in ["qs","yh"]:
				if f.has(who+"_n_lif"):
					f[who+"_min_lif"]=f[who+"_n_lif"]
	if infinite_mp:
		for who in ["qs","yh"]:
			if f.has(who+"_n_mag"):
				f[who+"_min_mag"]=f[who+"_n_mag"]
	if infinite_rage:
		if f.has("qs_pow"):
			f.qs_pow=100
		if f.has("yh_pow"):
			f.yh_pow=100
	if endless:
		if stage.part=="part1" and stage.root.frame==754:
			f.boss_lif=130
		if stage.part=="part1" and stage.root.frame==2715 and f.get("boss")==1:
			_seek(688)
		if not view.ui.hud.is_battle(stage):
			return
		for slot in SLOTS:
			if f.get(slot+"_n",1)>1 and f.has(slot+"_lif"):
				f[slot+"_n_lif"]=f[slot+"_lif"]

func _full_recover() -> void:
	var f := _editable()
	for who in ["qs","yh"]:
		if f.has(who+"_n_lif"):
			f[who+"_min_lif"]=f[who+"_n_lif"]
		if f.has(who+"_n_mag"):
			f[who+"_min_mag"]=f[who+"_n_mag"]
	f.qs_pow=100
	f.yh_pow=100
	var msg := "全员气血、灵力、怒气已满"
	_show_toast(msg)
	_note(msg)

func _add_money(delta := 10000) -> void:
	var f := _editable()
	if f.has("itm_mon"):
		f.itm_mon=mini(9999999,int(f.itm_mon)+delta)
		var msg := "铜钱 +%d（当前 %d）"%[delta,int(f.itm_mon)]
		_show_toast(msg)
		_note(msg)
	else:
		var msg := "上部没有金钱系统"
		_show_toast(msg)
		_note(msg)

func _level_up() -> void:
	var f := _editable()
	for who in ["qs","yh"]:
		if not f.has(who+"_lev"):
			continue
		var lv := mini(99,int(f[who+"_lev"])+1)
		f[who+"_lev"]=lv
		f[who+"_dex"]=lv*5
		var base_lif := maxi(int(f.get(who+"_lif",45)),25+20*lv)
		var base_mag := maxi(int(f.get(who+"_mag",30)),15+15*lv)
		f[who+"_lif"]=base_lif
		f[who+"_n_lif"]=maxi(base_lif,int(f.get(who+"_n_lif",0)))
		f[who+"_min_lif"]=f[who+"_n_lif"]
		f[who+"_mag"]=base_mag
		f[who+"_n_mag"]=maxi(base_mag,int(f.get(who+"_n_mag",0)))
		f[who+"_min_mag"]=f[who+"_n_mag"]
		for stat_k in ["dd","dr","fd","fr","cd","cr"]:
			var next_v := mini(99 if stat_k in ["dr","fr","cr"] else 9999,int(f.get(who+"_"+stat_k,0))+4)
			for s in ["","n_","end_"]:
				f[who+"_"+s+stat_k]=maxi(next_v,int(f.get(who+"_"+s+stat_k,0)))
	var msg := "全员已升 1 级（青霜 Lv.%d）"%int(f.get("qs_lev",1))
	_show_toast(msg)
	_note(msg)

func _reset_cheats() -> void:
	for k in ["invincible","infinite_mp","infinite_rage","one_hit_kill","infinite_items","no_encounters","noclip","endless"]:
		set(k,false)
	game_speed=1.0
	move_speed_mult=1.0
	damage_mult=1.0
	exp_mult=1.0
	_sync_trainer_ui()
	var msg := "已重置全部修改器开关"
	_show_toast(msg)
	_note(msg)

func _sync_trainer_ui() -> void:
	for setting in _switch_widgets:
		var on := bool(get(setting))
		for btn in _switch_widgets[setting]:
			if is_instance_valid(btn) and btn.button_pressed!=on:
				btn.set_pressed_no_signal(on)
	var mult_map := {
		"game_speed": SPEED_OPTIONS,
		"move_speed_mult": MOVE_OPTIONS,
		"damage_mult": DMG_OPTIONS,
		"exp_mult": EXP_OPTIONS,
	}
	for prop in mult_map:
		var w: OptionButton = _mult_widgets.get(prop)
		if is_instance_valid(w):
			var opts: Array = mult_map[prop]
			var idx := opts.find(float(get(prop)))
			if idx>=0 and w.selected!=idx:
				w.select(idx)

func _team() -> void:
	var selected := _value(partner)
	var form := form_select.selected
	var f := _editable()
	_isolate()
	var lower: bool=view.stage.part=="part2"
	if lower:
		f.scen_e=form
		f.jiaose2=1 if selected=="lj" else PARTY.find(selected)+1
		view.ui.hud.preview_partner=selected if selected in ["lj","yh"] else ""
		if view.environment_preview:
			var roles: Dictionary=view.environment_preview.figures.preview_roles
			for role in ["yh_shw","yh2_shw","yh_img"]:
				roles.erase(role)
				if selected in ["lj","yh"] or role=="yh_img":
					roles[role]=selected
	f.jiaose=3
	if view.stage.root.named.has("bj_d"):
		var pos: Vector2=view.stage.root.named.rw.local_transform().origin
		f.map_x=pos.x
		f.map_y=pos.y
		_seek(534 if not lower else 347)
		view.stage.step()
	_sync("已切换同行与形态，沿用原版伙伴槽")

func _set_stat(f: Dictionary, who: String, key: String, value: int) -> void:
	var prefix := who+"_"
	match key:
		"itm_mon":
			if f.has(key):
				f[key]=value
		"pow","lev":
			f[prefix+key]=clampi(value,1 if key=="lev" else 0,100 if key=="pow" else 99)
		"lif","mag":
			f[prefix+"min_"+key]=value
			for s in ["","n_"]:
				f[prefix+s+key]=maxi(value,int(f.get(prefix+s+key,0)))
		_:
			for s in ["","n_","end_"]:
				f[prefix+s+key]=value

func _stats(all: bool) -> void:
	if not all and (not amount.text.is_valid_int() or int(amount.text)<0 or int(amount.text)>9999999):
		_note("请输入 0 至 9999999 的整数")
		return
	var f := _editable()
	for who in (["qs","yh"] if all or actor.selected==2 else [_value(actor)]):
		for key in (STATS.keys() if all else [_value(stat)]):
			var cap := 9999999 if key=="itm_mon" else (99 if key in ["dr","fr","cr"] else 9999)
			_set_stat(f,who,key,cap if all else int(amount.text))
	_note("已调整当前数值" if all or _value(stat)!="itm_mon" or f.has("itm_mon") else "上部没有金钱字段")

func _rage() -> void:
	var f := _editable()
	f.qs_pow=100
	f.yh_pow=100
	_note("双方队员怒气已满")

func grant() -> void:
	var f := _editable()
	var stage: Variant=view.stage
	var gear: Dictionary={}
	for row in stage.read_table(stage.part,"equipment"):
		if row.frame<=1 or str(row.stats.nam).is_empty():
			continue
		if not gear.has(row.slot):
			gear[row.slot]=[]
		gear[row.slot].append(row)
	for slot in gear:
		# Eight lower weapons fit exactly in six bag cells plus two hands.
		var rows: Array=gear[slot]
		for who in ["qs","yh"]:
			if rows.size()<=6:
				break
			for row in rows:
				if row.stats.r==(1 if who=="qs" else 2):
					f[who+"_"+slot]=int(row.frame)
					rows.erase(row)
					break
		for i in rows.size():
			var prefix: String="itm_"+slot+"_"
			f[prefix+"n"+str(i+1)]=int(rows[i].frame)
			f[prefix+"m"+str(i+1)]=rows[i].stats.nam
			f[prefix+"r"+str(i+1)]=rows[i].stats.r
	for row in stage.read_table(stage.part,"items").changes:
		var key: String=row.name
		# itm_1..8 mark world pickups, not inventory quantities.
		if key in ["itm_zxc","itm_hld","itm_tyf"]:
			f[key]=99
		elif key.begins_with("itm_esp_n") and row.value is float and row.value>1:
			f[key]=int(row.value)
			f[key.replace("_n","_m")]=view.ui.special.get(str(int(row.value)),"")
		elif key.begins_with("itm_esp_m") and row.value is String and row.value!="无":
			f[key]=row.value
	# Skill buttons in both movies are enabled by level, not saved skill IDs.
	var skills: Array=stage.read_table(stage.part,"skills")
	for skill in skills:
		var level: String=skill.actor+"_lev"
		f[level]=maxi(int(f[level]),20)
	_note("已按装备与物品表发放，等级已满足全部招式条件")

func _play_movie() -> void:
	var label := _value(movie)
	_prepare(view.stage.part)
	_seek(view.stage.label_frame(0,label))
	_sync("过场 "+label)

func _environment() -> void:
	var env: Variant=view.environment_preview
	if not env:
		_note("请使用 HD 模式")
		return
	env.preview_options.clear()
	for key in selectors:
		var choice := _value(selectors[key])
		if choice!="":
			env.preview_options[key]=choice
	env.scene_key="__reload"
	env.sync()
	_note("已应用预览，地图与碰撞数据保持原样")

# Panel construction is deferred until F10 or --mod-preview.
func _box(color: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color=color
	style.border_color=border
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left=12
	style.content_margin_right=12
	style.content_margin_top=8
	style.content_margin_bottom=8
	return style

func _build() -> void:
	panel=PanelContainer.new()
	add_child(panel)
	panel.position=Vector2(32,46)
	var theme := Theme.new()
	theme.default_font=FONT
	theme.default_font_size=22
	var base := _box(Color("173337ed"),Color("577170"))
	var hot := _box(Color("245052"),GOLD)
	for type in ["Button","OptionButton","LineEdit","CheckButton"]:
		theme.set_color("font_color",type,Color("f9edd0"))
		theme.set_stylebox("normal",type,base)
		theme.set_stylebox("hover",type,hot)
		theme.set_stylebox("pressed",type,hot)
	theme.set_stylebox("tab_selected","TabContainer",hot)
	theme.set_stylebox("tab_unselected","TabContainer",base)
	theme.set_color("font_selected_color","TabContainer",GOLD)
	theme.set_stylebox("panel","TabContainer",_box(Color("102a3080"),Color("395556")))
	theme.set_stylebox("panel","PopupMenu",_box(INK,GOLD))
	theme.set_constant("separation","VBoxContainer",12)
	theme.set_constant("separation","HBoxContainer",10)
	panel.theme=theme
	var outer := _box(INK,GOLD)
	outer.set_content_margin_all(19)
	outer.shadow_size=10
	outer.shadow_color=Color("040d1580")
	panel.add_theme_stylebox_override("panel",outer)
	var body := VBoxContainer.new()
	panel.add_child(body)
	var top := row(body)
	var title := label(top,"霜炎 · 内置修改器",GOLD)
	title.add_theme_font_size_override("font_size",29)
	heading=label(top,"")
	heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	heading.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	button(top,"换侧",_switch_side)
	button(top,"收起  F10",close_panel)
	tabs=TabContainer.new()
	tabs.custom_minimum_size.x=664
	tabs.use_hidden_tabs_for_min_size=false
	body.add_child(tabs)
	_trainer(_tab("风灵常用"))
	_maps(_tab("地图与生态"))
	_battles(_tab("战斗与首领"))
	_items(_tab("数值与物品"))
	_story(_tab("剧情与资产直览"))
	status=label(body,"",GOLD)
	status.custom_minimum_size.x=638
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	tabs.tab_changed.connect(_tab_changed)

func _switch_side() -> void:
	var right := get_viewport().get_visible_rect().size.x-panel.size.x-32
	panel.position.x=maxf(0,right) if panel.position.x<=32 else 32.

func _tab_changed(index: int) -> void:
	if index!=4:
		assets.stop_audio()
	panel.reset_size.call_deferred()

func _tab(title: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name=title
	tabs.add_child(box)
	return box

func row(parent: Node) -> HBoxContainer:
	var box := HBoxContainer.new()
	parent.add_child(box)
	return box

func label(parent: Node, text: String, color := JADE) -> Label:
	var item := Label.new()
	item.text=text
	item.add_theme_color_override("font_color",color)
	parent.add_child(item)
	return item

func button(parent: Node, title: String, action: Callable) -> Button:
	var item := Button.new()
	item.text=title
	item.focus_mode=Control.FOCUS_NONE
	item.pressed.connect(action)
	parent.add_child(item)
	return item

func choice(parent: Node, options: Dictionary, width := 140) -> OptionButton:
	var item := OptionButton.new()
	item.fit_to_longest_item=false
	item.clip_text=true
	item.focus_mode=Control.FOCUS_NONE
	item.custom_minimum_size.x=width
	parent.add_child(item)
	fill(item,options)
	return item

func fill(item: OptionButton, options: Dictionary) -> void:
	item.clear()
	for key in options:
		item.add_item(options[key])
		item.set_item_metadata(item.item_count-1,key)

func _value(item: OptionButton) -> String:
	return str(item.get_selected_metadata())

func _number(parent: Node, initial: String, width := 92) -> LineEdit:
	var item := LineEdit.new()
	item.custom_minimum_size.x=width
	item.text=initial
	item.max_length=8
	item.select_all_on_focus=true
	parent.add_child(item)
	return item

func _switch(parent: Node, title: String, setting: String) -> CheckButton:
	var item := CheckButton.new()
	item.text=title
	item.focus_mode=Control.FOCUS_NONE
	item.button_pressed=bool(get(setting))
	item.toggled.connect(func(on: bool):
		set(setting,on)
		_sync_trainer_ui()
		var msg := title+("已开启" if on else "已关闭")
		_show_toast(msg)
		_note(msg))
	if not _switch_widgets.has(setting):
		_switch_widgets[setting]=[]
	_switch_widgets[setting].append(item)
	parent.add_child(item)
	return item

func _mult_picker(parent: Node, caption: String, prop: String, values: Array) -> OptionButton:
	var box := HBoxContainer.new()
	label(box,caption)
	var item := OptionButton.new()
	item.fit_to_longest_item=false
	item.clip_text=true
	item.focus_mode=Control.FOCUS_NONE
	item.custom_minimum_size.x=108
	for v in values:
		item.add_item("%sx"%str(v).trim_suffix(".0"))
		item.set_item_metadata(item.item_count-1,float(v))
	var current_idx := maxi(0,values.find(float(get(prop))))
	item.select(current_idx)
	item.item_selected.connect(func(i: int):
		var chosen := float(item.get_item_metadata(i))
		set(prop,chosen)
		var msg := "%s：%sx"%[caption,str(chosen).trim_suffix(".0")]
		_show_toast(msg)
		_note(msg))
	box.add_child(item)
	parent.add_child(box)
	_mult_widgets[prop]=item
	return item

func _trainer(page: Node) -> void:
	var grid := GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("h_separation",18)
	grid.add_theme_constant_override("v_separation",8)
	page.add_child(grid)
	for key in ["invincible","infinite_mp","infinite_rage","one_hit_kill","infinite_items","no_encounters","noclip"]:
		_switch(grid,HOTKEY_LABELS[key],key)
	page.add_child(HSeparator.new())
	var mgrid := GridContainer.new()
	mgrid.columns=2
	mgrid.add_theme_constant_override("h_separation",18)
	mgrid.add_theme_constant_override("v_separation",8)
	page.add_child(mgrid)
	_mult_picker(mgrid,"游戏变速 (Ctrl+6)","game_speed",SPEED_OPTIONS)
	_mult_picker(mgrid,"移速倍率","move_speed_mult",MOVE_OPTIONS)
	_mult_picker(mgrid,"伤害倍率","damage_mult",DMG_OPTIONS)
	_mult_picker(mgrid,"经验倍率","exp_mult",EXP_OPTIONS)
	page.add_child(HSeparator.new())
	var qrow := row(page)
	button(qrow,"全员满血蓝怒",_full_recover)
	button(qrow,"+10000 铜钱",_add_money.bind(10000))
	button(qrow,"全员升 1 级",_level_up)
	button(qrow,"重置开关 (Ctrl+0)",_reset_cheats)
	label(page,"发布版默认内置，普通开关/倍率/属性/物品均可正常存档。")

func _maps(page: Node) -> void:
	var line := row(page)
	part_select=choice(line,{"part1":"上部","part2":"下部"},110)
	map_type=choice(line,{"map":"地图","field":"野外战区"},150)
	map_number=_number(line,"1")
	mode_select=choice(line,{"1":"队伍 1","2":"队伍 2","3":"双人"},122)
	button(line,"直跳",_jump_ui)
	part_select.item_selected.connect(func(i: int):
		map_type.select(0)
		map_number.text="1"
		map_type.set_item_disabled(1,i==0))
	label(page,"上部 1–38    下部 1–72    下部战区 1–6")
	page.add_child(HSeparator.new())
	for spec in [["style","生态",BIOMES],["light","光照",LIGHT],["weather","天气",WEATHER]]:
		line=row(page)
		label(line,spec[1])
		selectors[spec[0]]=choice(line,spec[2],240)
	line=row(page)
	button(line,"应用场景预览",_environment)
	button(line,"恢复原景",func():
		for item in selectors.values():
			item.select(0)
		_environment())

func _jump_ui() -> void:
	if not map_number.text.is_valid_int() or not jump(_value(part_select),_value(map_type),
			int(map_number.text),mode_select.selected+1):
		_note("地图或战区编号超出范围")

func _battles(page: Node) -> void:
	label(page,"按原版敌位选取  ·  空位可留空")
	var line := row(page)
	for slot in SLOTS:
		enemies.append(choice(line,{},148))
	button(line,"开战",func():
		var ids := enemies.map(func(item): return int(item.get_selected_metadata()))
		if not fight(view.stage.part,ids):
			_note("请选择有效的敌人组合"))
	line=row(page)
	boss_select=choice(line,BOSSES,315)
	button(line,"首领战",func():
		var key := _value(boss_select)
		boss("part1" if key in ["zy","dragon"] else "part2",key))
	line=row(page)
	_switch(line,"无限回合","endless")
	button(line,"怒气全满",_rage)
	page.add_child(HSeparator.new())
	line=row(page)
	form_select=choice(line,{"qs2":"青霜 · 新衣","qs":"青霜 · 常服"},195)
	partner=choice(line,{"yh":"摇红","hh":"慧慧","wj":"猎户姑娘","yx":"摇红（仙装）","lj":"李吉"},155)
	button(line,"切换队伍",_team)
	label(page,"下部李吉复用摇红槽，战斗沿用原版技能。")

func _items(page: Node) -> void:
	var line := row(page)
	actor=choice(line,{"qs":"青霜","yh":"伙伴","both":"两人"},120)
	stat=choice(line,STATS,166)
	amount=_number(line,"100",148)
	button(line,"修改",_stats.bind(false))
	line=row(page)
	button(line,"两人全满",_stats.bind(true))
	_switch(line,"无敌","invincible")
	button(page,"发放全部装备、道具与技能",grant)
	label(page,"下部武器含两件手持装备，技能依原版等级解锁。")

func _story(page: Node) -> void:
	var line := row(page)
	flag=choice(line,{},135)
	flag_value=_number(line,"1",81)
	button(line,"设定",func():
		if flag_value.text.is_valid_int():
			var key := _value(flag)
			_editable()[key]=int(flag_value.text)
			_isolate()
			_note(key+" = "+flag_value.text))
	movie=choice(line,{},135)
	button(line,"播过场",_play_movie)
	assets=Assets.new()
	page.add_child(assets)
	assets.setup(self,_catalog().sprites)

func _note(text: String) -> void:
	if status:
		status.text=text
	view.queue_redraw()

func _refresh() -> void:
	var stage: Variant=view.stage
	var lower: bool=stage.part=="part2"
	var f: Dictionary=stage.root.fields
	heading.text=("下部" if lower else "上部")+" · "+view.ui.hud.place_name(stage)+" · 帧 "+str(stage.root.frame)
	part_select.select(int(lower))
	map_type.set_item_disabled(1,not lower)
	var field: bool=stage.root.named.has("zd_map")
	map_type.select(int(field))
	map_number.text=str(int(f.get("bmap_n" if field else "map_n",1)))
	mode_select.select(clampi(int(f.get("jiaose",1))-1,0,2))
	form_select.disabled=not lower
	form_select.select(clampi(int(f.get("scen_e",1)),0,1))
	partner.disabled=not lower
	var lj: bool=int(f.get("jiaose2",1))==1 and view.ui.hud.preview_partner!="yh"
	partner.select(4 if lower and lj else clampi(int(f.get("jiaose2",1))-1,0,3))
	stat.set_item_disabled(STATS.size()-1,not lower)
	_sync_trainer_ui()
	_note("直跳进度  ·  请在地图上手动保存，建议使用空槽" if isolated() else "普通修改可正常存档  ·  直跳存档会标注，剧情可能不完整")
	if spec_part==stage.part:
		return
	spec_part=stage.part
	var flags := {"scen":"scen"}
	if lower:
		for suffix in "abcdefgh":
			flags["scen_"+suffix]="scen_"+suffix
	fill(flag,flags)
	var labels := {}
	for key in stage.timelines["0"].labels:
		if key.begins_with("mv_") or key.begins_with("mvx_"):
			labels[key]=key
	fill(movie,labels)
	for i in 3:
		var names := {1:"空位"}
		var catalog := _catalog()
		var slots: Array=catalog[spec_part].enemies[SLOTS[i]+"_v"]
		for j in slots.size():
			if slots[j]!="":
				names[j+1]=catalog.sprites[slots[j]].name
		fill(enemies[i],names)
		enemies[i].select(1 if i==1 else 0)
