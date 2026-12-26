extends Node2D
## HP observation is synchronous, presentation runs after the preview sync.
## No AS writes, display-list mutations, event interception or timer changes.
const HUD = preload("res://view/sy_hud_overlay.gd")
const Director = preload("res://view/sy_battle_director.gd")
const FONT = preload("res://fonts/WenKai.ttf")
const HITS := {
	"part1":{576:"qs",597:"yh",617:"ema",627:"emb",637:"emc"},
	"part2":{396:"qs",418:"yh",438:"ema",448:"emb",458:"emc"}
}
const VICTIM := {"ema_n_lif":"ema_v","emb_n_lif":"emb_v","emc_n_lif":"emc_v","qs_min_lif":"qs_img","yh_min_lif":"yh_img"}
const RESTORE := {"part1":{588:"qs",605:"yh",608:"yh"},"part2":{408:"qs",426:"yh",429:"yh"}}
const DYES := [Color("ffdc84"),Color("ff7328"),Color("80edff"),Color("64ffb5")]
var bursts: Array[Dictionary] = []
var enabled := true
var director := Director.new()
var _preview: Variant
var _tick := -1
var _part := ""
var _changes := {}

func _exit_tree() -> void:
	director.reset()

func reset() -> void:
	director.reset()
	bursts.clear()
	_changes.clear()
	_tick = -1
	_part = ""
	_preview=null
	queue_redraw()

func observe(stage: Variant, field: String, before: Variant, after: Variant) -> void:
	if before==null or after==null:
		return
	var frame: int = stage.root.frame
	var duel: bool = stage.part=="part1" and frame in [754,764]
	if not VICTIM.has(field) and not (duel and field=="boss_lif"):
		return
	if _tick!=stage.tick or _part!=stage.part:
		_changes.clear()
		_tick = stage.tick
		_part = stage.part
	# Keep the first pre-write value even after cancellation. A heal may
	# overshoot and be clamped by a second assignment in this very tick.
	var item: Dictionary = _changes.get(field,{})
	if item.is_empty():
		if float(before)==float(after):
			return
		var attacker: String = HITS[stage.part].get(frame,"")
		if duel:
			attacker = "qs" if frame==754 else "emb"
		var ally := field in ["qs_min_lif","yh_min_lif"]
		var healing := ally and float(after)>float(before)
		if healing:
			attacker = RESTORE[stage.part].get(frame,attacker)
			if attacker.is_empty():
				return
		elif float(before)<=0 or float(after)>=float(before) or attacker.is_empty() or attacker.begins_with("em")!=ally:
			# HP spent by the caster (e.g. 394, 415, 427) is not damage.
			return
		var role: String = VICTIM.get(field,"boss_v")
		var target: Variant = stage.root.named.get(role)
		if target==null or not target.fields.get("_visible",true) or target.layers.is_empty():
			return
		var move := Director.action(stage,attacker)
		if duel:
			move.target = role
			move.role = "boss_v" if frame==764 else "qs_img"
			move.cutin = "boss" if frame==764 else move.cutin
		var hero := field.left(2) if attacker.begins_with("em") else attacker
		var powered: bool = stage.number(stage.root.fields.get(hero+"_pow_fn"))>0
		var prefix := attacker+("_n_" if attacker.begins_with("em") else "_end_")
		var kind := 0
		var strongest := 0.
		for i in 3:
			var amount: float = stage.number(stage.root.fields.get(prefix+["dd","fd","cd"][i]))
			if amount>strongest:
				strongest = amount
				kind = i
		if move.effect=="huofu_inferno":
			kind = 1
		elif move.effect in ["banyue_crescent","huanying_barrage","chongtian_pillar","tianzhu_judgement"]:
			kind = 2
		item = {"age":0.,"part":stage.part,"tick":stage.tick,"field":field,"role":role,
			"before":float(before),"move":move,"kind":kind,"powered":powered and not healing,
			"center":Director.center_for(stage,role),"presented":false,"listed":false}
		_changes[field] = item
	var delta: float = float(after)-item.before
	if delta==0.:
		if item.listed:
			bursts.erase(item)
			item.listed = false
		return
	item.after = float(after)
	item.delta = delta
	item.heal = delta>0.
	# Subtract the displayed endpoints after every write (including heal caps).
	# Two guarded 5.5 hits display 6 then 5, not 6 twice. Keep full overkill.
	var points := absi(HUD.display_hp(item.after) - HUD.display_hp(item.before))
	if item.after < 0.0 or (points == 0 and absf(delta) >= 1.0):
		points = maxi(1, roundi(absf(delta)))
	item.amount = ("+" if item.heal else "") + (str(points) if points else "<1")
	item.effect = "tiliao_emerald" if item.heal else item.move.effect
	if not item.listed:
		bursts.append(item)
		item.listed = true
	queue_redraw()

func advance(preview: Node3D, dt: float) -> void:
	_preview=preview
	var view: Variant=get_parent()
	director.enabled=enabled
	for hit in bursts:
		if not hit.presented and not hit.heal and hit.role in Director.ALLIES:
			view.rack.voice_player.play_combat_bark(hit.role.left(2),view.rack.Speech.HURT)
	director.update(view.stage,preview.get("decor"),preview.get("figures"),bursts,dt)
	view.queue_redraw()
	for i in range(bursts.size()-1,-1,-1):
		bursts[i].age += dt
		if bursts[i].age>=.82:
			bursts.remove_at(i)
	queue_redraw()

func _draw() -> void:
	if not director.shot.is_empty():
		_draw_move(director.shot)
	elif director.rage_progress<1.:
		get_parent().get("ui").draw_cutin(self,director.rage_actor,"",director.rage_progress)
	for item in bursts:
		var p: Vector2 = item.center
		if is_instance_valid(_preview):
			var lens: Camera3D = _preview.lens
			var screen := lens.unproject_position(Director.ground_point(p))
			p = get_global_transform_with_canvas().affine_inverse()*screen
		var age: float = item.age
		var alpha := 1.-smoothstep(.53,.82,age)
		var size := 72 if item.powered else 57
		var color := Color(DYES[3 if item.heal else item.kind],alpha)
		var slide := -54. if item.role in Director.FOES or director.duel_view else 48.
		# A large centre target is staggered to the right of the upper
		# flanker. Keep the number beside its chest as it floats upwards.
		if item.role=="emb_v" and p.x>155.:
			slide=-105.
		var anchor := Vector2(clampf(p.x+slide,63,454),maxf(83. if item.move.cutin!="" else 30.,p.y-22.-37.*sqrt(age)))
		var pop := 1.+.27*(1.-smoothstep(.045,.17,age))
		var text: String = item.amount
		var width := FONT.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
		var scale_x := minf(pop,309./maxf(1.,width))
		draw_set_transform(anchor,-.064,Vector2(scale_x,pop)/3.)
		draw_string_outline(FONT,Vector2(-width*.5,0),text,HORIZONTAL_ALIGNMENT_LEFT,-1,size,8,Color(.078,.052,.076,alpha))
		draw_string(FONT,Vector2(-width*.5,0),text,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)
	_draw_target_reticle()
	draw_set_transform_matrix(Transform2D.IDENTITY)

func _draw_target_reticle() -> void:
	var view: Variant=get_parent()
	if view==null or view.get("ui")==null:
		return
	var hud: Variant=view.ui.hud
	if view.ui.page!="" or not hud.is_battle(view.stage):
		return
	var role: String=hud.active_target_role
	if role=="":
		return
	var p := Director.center_for(view.stage,role)
	if is_instance_valid(_preview):
		var lens: Camera3D=_preview.lens
		var screen := lens.unproject_position(Director.ground_point(p))
		p=get_global_transform_with_canvas().affine_inverse()*screen
	var t := Time.get_ticks_msec()*0.006
	var pulse := 0.5+0.5*sin(t)
	var r := 22.0+pulse*4.5
	var gold := Color("ffd98a",0.82+0.18*pulse)
	var shadow := Color("0a1820",0.65)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	draw_arc(p,r,0,TAU,48,shadow,4.0,true)
	draw_arc(p,r,0,TAU,48,gold,1.8,true)
	for i in 4:
		var ang := i*PI*0.5+t*0.35
		var dir := Vector2(cos(ang),sin(ang))
		draw_line(p+dir*(r-5.0),p+dir*(r+6.5),gold,2.0,true)
	# Overhead bounce chevron for instant spatial readability.
	var tip := p+Vector2(0,-r-10.0-pulse*5.0)
	draw_colored_polygon(PackedVector2Array([tip+Vector2(-7,-9),tip+Vector2(7,-9),tip]),gold)
	draw_polyline(PackedVector2Array([tip+Vector2(-7,-9),tip+Vector2(7,-9),tip,tip+Vector2(-7,-9)]),shadow,1.2,true)

func _draw_move(move: Dictionary) -> void:
	var age: float = move.age
	var arrival := smoothstep(0.,.17,age)
	var end := maxf(2.05,move.lead+.13)
	var alpha := arrival*(1.-smoothstep(.11,.49,move.hit))*(1.-smoothstep(end,end+.41,age))
	if alpha<=0.:
		return
	if move.cutin!="":
		# Slide in at the end of the wind-up, through the actual impact.
		var progress := clampf((age-maxf(0.,move.lead-.57))/.98,0.,1.)
		if move.hit>=0.:
			progress=clampf(.58+move.hit,0.,1.)
		var banner := Rect2(83,5,255,51)
		if director.duel_view:
			# The duel health bar occupies the centre of the top edge.
			banner=Rect2(-43,6,184,37)
		elif move.enemy:
			# Leave room for the attacking boss and the upper party member.
			banner=Rect2(48,5,203,41)
		get_parent().get("ui").draw_cutin(self,move.cutin,"",progress,banner)
	var title: String = move.title
	var height := title.length()*34.+25.
	var right := 527. if move.enemy or move.melee else 321.
	if director.duel_view and not move.enemy:
		right=28.
	var top := 159.-height*.5
	if move.melee and not director.duel_view:
		# Leave space for the rear party member as the camera pushes in.
		top = maxf(24.,minf(top,192.-height))
	var origin := Vector2(right+34.*(1.-arrival),top)
	draw_set_transform(origin,.065)
	# Tapered bristle tracks, deterministic across redraws. Gaps leave
	# paper-coloured dry brush along both edges.
	for i in range(-25,26):
		var edge := absf(i)/25.
		var head := -9.*sin(i*.72)-cos(i*2.89)*4.+edge*edge*24.
		var tail := height+sin(i*2.7)*13.-edge*edge*29.
		var density := (1.-edge**4)*(.92+.07*cos(i*3.1))
		draw_line(Vector2(i,head),Vector2(i-4.,tail),Color(.027,.063,.077,density*alpha),1.85)
	for i in 12:
		var z := i*2.39996
		var p := Vector2(sin(z)*27.,height*(.4+.57*cos(z)))
		draw_circle(p,.4+absf(cos(i*4.))*.78,Color(.77,.51,.19,.79*alpha))
	draw_set_transform(origin,.065,Vector2.ONE/3.)
	for i in title.length():
		var ink := title.substr(i,1)
		var reveal := smoothstep(.038*i,.135+.038*i,age)
		var at := Vector2(-23.+sin(i*3.6)*3.,35.+i*34.-7.*(1.-reveal))
		var size := 35 if i==0 else 32
		draw_string_outline(FONT,at*3,ink,HORIZONTAL_ALIGNMENT_CENTER,126,size*3,5,Color(.08,.04,.01,reveal*alpha))
		draw_string(FONT,at*3,ink,HORIZONTAL_ALIGNMENT_CENTER,126,size*3,Color(Color("ffdd8d") if i==0 else Color("fff2cf"),reveal*alpha))
	draw_set_transform(origin,.065)
	draw_rect(Rect2(-9,height-11.,13.,13.),Color(.72,.104,.044,alpha))
	draw_string(FONT,Vector2(-9,height-.5),"破" if move.powered else "诀",HORIZONTAL_ALIGNMENT_CENTER,13,11,Color(1,.93,.72,alpha))
	draw_set_transform_matrix(Transform2D.IDENTITY)
