extends "res://tests/dialogue_harness.gd"
## godot --headless --audio-driver Dummy --path game --script res://tests/dialogue_advance_test.gd
## Dispatch through the viewport, including the opening's presentation node.
## Saves stay inside a unique nonexistent test directory. No OS input.
const View = preload("res://src/shared/source_view.gd")
const Movie = preload("res://view/sy_cutscene_stage.gd")
var view := View.new()
var folder := "/tmp/codextmp/sy-dialogue-%d" % OS.get_process_id()
var upper := true

func _initialize() -> void:
	if AudioServer.get_driver_name()!="Dummy" or DirAccess.dir_exists_absolute(folder):
		quit(2)
		return
	AudioServer.set_bus_mute(0,true)
	run.call_deferred()

func key(code: Key, down: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode=code
	event.pressed=down
	event.echo=echo
	root.push_input(event,true)

func tap(code := KEY_SPACE) -> void:
	key(code,true)
	key(code,false)

func begin_map(label: String) -> void:
	prepare()
	stage.root.fields.merge({"talk_fn":1,"word_lab":label},true)
	tap()

func map_lines() -> void:
	var groups := {}
	for row in stage.read_table(stage.part,"dialogue"):
		if row.text==null or row.text=="":
			continue
		if not groups.has(row.label):
			groups[row.label]=[]
		groups[row.label].append(row)
	var total := 0
	for label: String in groups:
		begin_map(label)
		for row: Dictionary in groups[label]:
			var f := int(row.frame)
			check(view.ui.dialogue_frame==f and stage.root.fields.get("all_talk")==row.text, label+" line "+str(f))
			check(view.rack._dialogue_frame==f, "line audio "+str(f))
			if not upper and f in [162,178,254]:
				check(stage.root.fields.itm_mon==500-{162:100,178:300,254:50}[f],"price "+str(f))
			tap()
			total+=1
		check(not stage.root.named.has("a_talk_dat"),"empty end marker "+label)
		check(view.rack._dialogue_frame==0,"voice cleared "+label)
		if upper and label=="lab_ta1":
			check(stage.root.fields.scen==1 and stage.root.frame==535,"first plot flag")
		if upper and label=="lab_ta20":
			check(stage.root.fields.sel_tp==3 and stage.root.fields.mov_n==10,"movie branch")
		if upper and label=="lab_ta21":
			check(stage.root.fields.scen==10 and stage.root.fields.itm_gl_n1==2,"rewards and plot")
		await process_frame
	check(total==(143 if upper else 316),"map count")
	print("SY_MAP_TAPS ",stage.part," labels=",groups.size()," lines=",total)

func timing() -> void:
	# First text tick, before box placement, typing, check and stopped loop.
	for delay in range(19):
		begin_map("lab_ta1")
		for i in delay:
			view.step_game()
		var f:=view.ui.dialogue_frame
		tap([KEY_SPACE,KEY_ENTER,KEY_KP_ENTER][delay%3])
		check(view.ui.dialogue_frame==f+1, "map delay "+str(delay))
		tap()
		check(view.ui.dialogue_frame==f+2,"rapid map delay "+str(delay))
	begin_map("lab_ta1")
	var speech:=view.rack.voice_player
	speech._process(.03)
	check(speech.is_speaking(),"opening speech")
	tap(KEY_ESCAPE)
	tap()
	check(view.paused and view.ui.page=="settings" and view.ui.dialogue_frame==3,"menu isolates Space")
	tap(KEY_ESCAPE)
	tap(KEY_H)
	tap()
	check(view.ui.page=="history" and view.ui.dialogue_frame==3,"history isolates Space")
	tap(KEY_ESCAPE)
	view.paused=true
	tap()
	check(view.ui.dialogue_frame==3 and not stage.keys.has(32),"paused")
	view.paused=false
	key(KEY_SPACE,true)
	for i in 5:
		key(KEY_SPACE,true,true)
	key(KEY_SPACE,false)
	check(view.ui.dialogue_frame==4 and not stage.keys.has(32),"hold one key")
	speech._process(.03)
	check(speech.is_speaking() and speech._player.stream.resource_path==speech.line(stage.part,4).path,"new voice after press")
	tap()
	tap()
	speech._process(.03)
	check(speech.is_speaking() and speech._player.stream.resource_path==speech.line(stage.part,6).path,"newest voice wins")
	tap()
	tap()
	if not upper:
		tap()
	speech._process(.03)
	check(not speech.is_speaking() and speech._pending=="","no stale voice")
	var cue := 917 if upper else 257
	for delay in [0,1,2,32]:
		stage.start(cue)
		for i in delay:
			view.step_game()
		tap()
		check(stage.root.frame==(921 if upper else 260),"movie delay "+str(delay))
		tap()
		check(stage.root.frame==(925 if upper else 275),"rapid movie delay "+str(delay))

func thoughts() -> void:
	var rows: Dictionary=view.rack.voice_player._book["core_p1" if upper else "core_p2"]
	prepare()
	var r:=stage.root
	for id in rows:
		r.fields.core_talk=rows[id].text
		r.named.core.playing=true
		view.step_game()
		check(view.rack._story_id==id,"core start "+id)
		tap()
		check(r.named.core.frame==1 and view.rack._story_id.is_empty(),"core dismissed "+id)
	r.fields.core_talk=rows.values()[0].text
	r.named.core.playing=true
	view.step_game()
	r.fields.merge({"talk_fn":1,"word_lab":"lab_ta1"},true)
	tap()
	check(view.ui.dialogue_frame==3 and r.named.has("a_talk_dat"),"NPC remains interactive")
	print("SY_CORE_TAPS ",stage.part," lines=",rows.size())

func movies() -> void:
	var labels: Dictionary=stage.timelines["0"].labels.duplicate()
	labels.opening=114 if upper else 205
	var spoken := {}
	var pages := {}
	for label: String in labels:
		if not label.begins_with("mv") and label!="opening":
			continue
		prepare()
		var r:=stage.root
		r.playing=true
		stage.seek(r,int(labels[label]))
		stage.flush()
		var end:=4131 if upper else 7840
		var start:=774 if upper else 506
		for tick in 8000:
			if label=="opening":
				if not Movie.is_opening_storyboard(stage):
					break
			elif r.frame<start or r.frame>=end:
				break
			var line:=Movie.movie_line_entry(stage)
			var page:=Movie.static_line_entry(stage)
			if not line.is_empty():
				spoken[line.init]=true
				tap()
				check(r.frame>line.check or r.frame<line.init,"movie stuck "+str(line.init))
			elif not page.is_empty():
				pages[page.id]=true
				tap()
				check(Movie.static_line_entry(stage).get("id")!=page.id,"static stuck "+str(page.id))
			elif label=="opening":
				tap()
			else:
				view.step_game()
		check(r.frame<start or r.frame==end,"dispatch stuck "+label)
		if not upper and label in ["mv_2","mv_4","mv_15","mv_16","mv_24"]:
			check(r.frame==368,"battle transition "+label)
		await process_frame
	check(spoken.size()==(142 if upper else 460),"movie line count "+str(spoken.size()))
	# Two pairs of identical subtitles share a frame. 1621 is an unskippable
	# battle interjection, controlled by combat rather than the movie stage.
	for id in Movie._static_speakers[stage.part].static:
		if not upper and int(id) in [1621,2927,2929]:
			continue
		check(pages.has(int(id)),"missing static "+id)
	print("SY_MOVIE_TAPS ",stage.part," unique=",spoken.size()," static=",pages.size())

func run() -> void:
	root.add_child(view)
	view.hd=true
	view.set_process(false)
	var presentation:=Movie.new()
	presentation._bound_view=view
	root.add_child(presentation)
	for part in ["part1","part2"]:
		upper=part=="part1"
		view.initialize(part,folder)
		view.completed=true # No clear-save creation when the last movie ends.
		stage=view.stage
		timing()
		await map_lines()
		thoughts()
		await movies()
		check(stage.faults.is_empty(),"AS "+str(stage.faults.slice(0,2)))
	check(not DirAccess.dir_exists_absolute(folder),"no save writes")
	check(await view.rack.drain(),"audio drain")
	presentation.queue_free()
	view.queue_free()
	await process_frame
	await process_frame
	print("SY_DIALOGUE_ADVANCE checks=",checks," errors=",errors)
	quit(1 if errors else 0)
