extends Node
## Event sounds follow StartSound and stopAllSounds. Streaming sounds belong to
## an individual display-list instance, even when two use the same sprite.
var folder := ""
var mix := {}
var spans := {}
var voices := {}
var tracks := {}
const Steps = preload("res://view/sy_footsteps.gd")
const Companion = preload("res://view/sy_companion.gd")
const Speech = preload("res://view/sy_voice_player.gd")
const Director = preload("res://view/sy_battle_director.gd")
var levels := {"master":1., "music":.75, "effects":.85, "voice":.9}
var bank: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Steps.BANK))
var music := Steps.MusicTransition.new()
var voice_player := Speech.new()
var steps := Steps.new()
var retro := false
var part := ""
var score := {}
var _last_action := ""
var _rage := {}
var _boss := false
var _won := false
var _dialogue_frame := 0
var _story_section := ""
var _story_id := ""
var _fallback := false
var _soft_stop := false
var _ice_wall := false
var _draining := false
# Mute the game's final mix without stopping the current line or changing any
# track fader. A capture or test may already have muted Master before startup.
var _master_was_muted := false
var silent := false:
	set(value):
		if value == silent:
			return
		silent = value
		if silent:
			_master_was_muted = AudioServer.is_bus_mute(0)
		AudioServer.set_bus_mute(0, silent or _master_was_muted)
var frozen := false
var retired: Array[WeakRef]=[]
var closing := false
var drained := false
var released := false
signal drain_finished

func _ready() -> void:
	add_child(voice_player)

func _process(delta: float) -> void:
	if not closing:
		music.advance(self,delta)

func load_part(stage: Variant) -> void:
	if closing:
		return
	stop_all()
	part=stage.part
	voice_player.current_part=part
	_last_action=""
	_dialogue_frame=0
	_rage.clear()
	_boss=false
	_won=false
	_fallback=false
	_ice_wall=false
	steps.reset()
	folder="res://data/"+str(stage.part)+"/audio48/"
	mix=stage.read_table(stage.part,"mix")
	spans.clear()
	for row in stage.read_table(stage.part,"audio").tracks:
		var id := int(row.sprite)
		var offsets := {}
		for i in row.blocks.size():
			offsets[int(row.blocks[i][0])]=float(i)/stage.rate
		spans[id]=offsets
		stage.stream_ids[id]=true

func controls(ui: Variant, paused: bool) -> void:
	levels.master=float(ui.master)/100 if "master" in ui else 1.
	levels.voice=float(ui.voice)/100 if "voice" in ui else .9
	levels.music=float(ui.music)/100
	levels.effects=float(ui.effects)/100
	silent=ui.muted
	frozen=paused
	# The voice player's own mute stops playback. Keep it on the story clock.
	voice_player.set_voice_volume(levels.master * levels.voice, false)
	if "retro_audio" in ui and retro!=ui.retro_audio:
		retro=ui.retro_audio
		steps.reset()
		if not score.is_empty():
			var player := music._target
			var position := player.get_playback_position() if is_instance_valid(player) else 0.
			select_score(position)
	for player in voices:
		apply_level(player)

func apply_level(player: AudioStreamPlayer) -> void:
	var info: Dictionary=voices[player]
	var gain: float=levels.master*levels[info.group]*info.get("fade",1.)
	if info.group=="music":
		gain*=db_to_linear(voice_player.bgm_duck_db)
	player.volume_db=linear_to_db(gain) if gain>0 else -100.0
	player.stream_paused=frozen and voices[player].group!="music" and not voices[player].get("menu",false)

func recording(path: String) -> AudioStreamOggVorbis:
	if path.ends_with(".bin"):
		return AudioStreamOggVorbis.load_from_buffer(FileAccess.get_file_as_bytes(path))
	return load(path) as AudioStreamOggVorbis

func select_score(offset: float) -> void:
	var path := ""
	if not score.is_empty():
		path=score.path
		if retro:
			path=folder+score.label+".bin" if score.label!="" else ""
	music.change(self,path,offset)

func start_voice(label: String, loops: int, offset: float, clip: Variant=null, route := "") -> void:
	if closing:
		return
	var path: String=bank[part][label] if route=="" else route
	if "/bgm/" in path:
		score={"label":label,"path":path,"clip":clip,"frame":0}
		select_score(offset)
		return
	var song := recording(folder+label+".bin" if retro else path)
	if song==null:
		push_error("Invalid Vorbis recording "+label)
		return
	var player := AudioStreamPlayer.new()
	add_child(player)
	player.stream=song
	voices[player]={"label":label,"group":"effects","loops":loops,"clip":clip}
	if clip!=null:
		tracks[clip]=player
	player.finished.connect(finished.bind(player))
	apply_level(player)
	play_tracked(player,offset)

func play_tracked(player: AudioStreamPlayer, offset: float) -> void:
	collect()
	player.play(offset)
	if player.playing:
		var playback := player.get_stream_playback()
		if playback!=null:
			retired.append(weakref(playback))
	player.stream_paused=frozen and voices[player].group!="music" and not voices[player].get("menu",false)

func finished(player: AudioStreamPlayer) -> void:
	if not voices.has(player):
		return
	voices[player].loops-=1
	if not closing and voices[player].loops>0:
		play_tracked(player,0.0)
	else:
		retire(player)

func retire(player: AudioStreamPlayer) -> void:
	var clip: Variant=voices[player].clip
	if clip!=null:
		tracks.erase(clip)
	voices.erase(player)
	player.finished.disconnect(finished.bind(player))
	player.stop()
	player.stream=null
	player.queue_free()

func stop_all() -> void:
	score.clear()
	music.change(self,"")
	for player in voices.keys():
		if not _soft_stop or voices[player].group!="music":
			retire(player)
	if not _soft_stop:
		music=Steps.MusicTransition.new()
		_dialogue_frame=0
		_story_section=""
		_story_id=""
		voice_player.stop_voice()

func effect(path: String, menu := false) -> void:
	if closing or silent or retro or levels.master*levels.effects<=0:
		return
	var player := Steps.Voice.start(self,load(path),path,"effects")
	voices[player].menu=menu
	apply_level(player)

func menu_sound(confirm: bool) -> void:
	effect(bank.actions.ui_confirm if confirm else bank.actions.ui_hover,true)

func dialogue(frame: int, replay: Dictionary, section := "", id := "") -> void:
	if closing:
		return
	# Movie text loops from char to check on every typewriter tick. Only
	# change the audio when the source row changes, including on a skip.
	if not section.is_empty():
		if section!=_story_section or id!=_story_id:
			_story_section=section
			_story_id=id
			_dialogue_frame=0
			voice_player.on_movie_frame(section,id)
	elif not _story_section.is_empty() or _dialogue_frame!=frame:
		_story_section=""
		_story_id=""
		_dialogue_frame=frame
		voice_player.on_dialogue_frame(part,frame)
		var row: Dictionary=voice_player.line(part,frame)
		if row.get("kind")=="system_notice":
			if row.text.begins_with("得到"):
				effect(bank.actions.pickup)
			elif row.text.begins_with("打开机关"):
				effect(bank.actions.mechanism)
	if not replay.is_empty():
		voice_player.replay_dialogue(replay.part,int(replay.frame))

func battle_audio(stage: Variant) -> void:
	voice_player.companion_actor=Companion.voice(Companion.actor(stage))
	var r: Variant=stage.root
	var f: Dictionary=r.fields
	var battle: bool=r.named.has("qs_img")
	var ice_wall: bool=part=="part2" and battle and f.get("qs_bb_fn",0)>0
	if _ice_wall and battle and not ice_wall:
		effect(bank.actions.crystal_break)
	_ice_wall=ice_wall
	var boss: bool=battle and (r.named.has("boss_v") or (part=="part1" and r.frame>=688)
		or (part=="part2" and 13 in [f.get("ema_n"),f.get("emb_n"),f.get("emc_n")]))
	if boss and not _boss:
		voice_player.play_combat_bark("boss",0)
	_boss=boss
	var won: bool=battle and r.frame>=stage.label_frame(0,"my_win") and r.frame<stage.label_frame(0,"war_end")
	if won and not _won:
		voice_player.play_combat_bark("yh" if f.get("jiaose")==2 or f.get("qs_del_fn",0)>0 else "qs",Speech.VICTORY)
	_won=won
	for hero in ["qs","yh"]:
		var powered: bool=battle and stage.number(f.get(hero+"_pow_fn"))>0
		if powered and not _rage.get(hero,false):
			effect(bank.actions.rage)
			voice_player.play_combat_bark(hero,Speech.POWER)
		_rage[hero]=powered
	var actor: String=Director.WINDUP[part].get(r.frame,"") if battle else ""
	if actor!=_last_action and actor!="":
		if actor.begins_with("em"):
			if boss and (part=="part1" or f.get(actor+"_n")==13):
				voice_player.play_combat_bark("boss",1)
		else:
			var act := int(f.get(actor+"_act",1))
			voice_player.play_combat_bark(actor,act,_rage[actor])
			if r.frame in bank.context[part].potion_frames:
				effect(bank.context.potion)
			elif part=="part2" and actor=="yh" and act in [1,2,11,12]:
				effect(bank.casts.part2.yh[str(act)])
	_last_action=actor

func cue(entry: Dictionary) -> void:
	var key := "%d_%d_%d"%[entry.sprite,entry.frame,entry.sound]
	var label: String=mix.triggers[key]
	var opts: Dictionary=entry.options
	var stop: bool=opts.syncStop=="true"
	if score.get("label")==label:
		if stop:
			score.clear()
			select_score(0.)
		elif opts.syncNoMultiple=="true":
			return
	for player in voices.keys():
		if voices[player].label==label:
			if stop:
				retire(player)
			elif opts.syncNoMultiple=="true":
				return
	if not stop:
		var route: String=bank.triggers[part].get(key,bank[part][label])
		# The talisman and potion clips share recordings with unrelated moves.
		if not retro and (key=="1833_1_1822" or route.ends_with("/potion.ogg")):
			return
		start_voice(label,maxi(1,int(opts.get("loopCount",1))),0.0,null,route)

func attached(root: Variant, clip: Variant) -> bool:
	while clip!=root:
		if not clip.parent:
			return false
		var parent: Variant=clip.parent.get_ref()
		if parent==null or parent.layers.get(int(clip.instance.depth))!=clip:
			return false
		clip=parent
	return true

func follow(stage: Variant, clip: Variant, frame: int) -> void:
	var span: Dictionary=spans[clip.id]
	var inside := span.has(frame)
	if score.get("clip")==clip:
		if inside:
			# A movie can seek or loop without replacing its display clip.
			if frame!=score.frame+1 and is_instance_valid(music._target):
				var player := music._target
				player.seek(fposmod(span[frame],player.stream.get_length()))
			score.frame=frame
			return
		score.clear()
		select_score(0.)
	if tracks.has(clip):
		var player: AudioStreamPlayer=tracks[clip]
		if inside and frame==int(voices[player].frame)+1:
			voices[player].frame=frame
			return
		retire(player)
	if inside and attached(stage.root,clip):
		start_voice("stream_"+str(clip.id),1,span[frame],clip)
		if score.get("clip")==clip:
			score.frame=frame
		elif tracks.has(clip):
			voices[tracks[clip]].frame=frame

func consume(stage: Variant) -> void:
	if closing:
		return
	for event in stage.events:
		match event[0]:
			"stopAllSounds":
				_soft_stop=true
				stop_all()
				_soft_stop=false
			"sound":
				cue(event[1])
			"stream":
				follow(stage,event[1],event[2])
	stage.events.clear()
	if score.get("clip")!=null and not attached(stage.root,score.clip):
		score.clear()
		select_score(0.)
	var map_node: Variant=stage.root.named.get("bj_d")
	var fallback: bool=part=="part2" and map_node!=null and map_node.frame==4
	if fallback and not _fallback:
		start_voice("",1,0.,null,bank.muc.part2["2"])
	elif not fallback and _fallback and score.get("label")=="":
		score.clear()
		select_score(0.)
	_fallback=fallback
	battle_audio(stage)
	for clip in tracks.keys():
		if not attached(stage.root,clip):
			retire(tracks[clip])


func collect() -> int:
	for i in range(retired.size()-1,-1,-1):
		if retired[i].get_ref()==null:
			retired.remove_at(i)
	return retired.size()

func release() -> void:
	if closing:
		return
	closing=true
	stop_all()
	voice_player.release()
	tracks.clear()
	spans.clear()
	mix.clear()

func drain() -> bool:
	if drained:
		return released
	if _draining:
		await drain_finished
		return released
	_draining=true
	release()
	var speech_ok := await voice_player.drain()
	var until := Time.get_ticks_msec()+2500
	# A close can arrive while the audio server still owns the last playback.
	await get_tree().process_frame
	while collect()>0 and Time.get_ticks_msec()<until:
		await get_tree().process_frame
	released=speech_ok and retired.is_empty() and tracks.is_empty() and voices.is_empty()
	drained=true
	drain_finished.emit()
	if not released:
		push_error("SY_AUDIO unreleased playbacks=%d"%retired.size())
	return released

func _exit_tree() -> void:
	release()
	silent=false
