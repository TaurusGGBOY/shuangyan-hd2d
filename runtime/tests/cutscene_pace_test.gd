extends "res://tests/dialogue_advance_test.gd"
## Record original and presented seconds without player-controlled waits.
## Do not seek past any child action, subtitle or dialogue.
const Blocking=preload("res://view/sy_cutscene_blocking.gd")

func start_at(n:int) -> void:
	prepare()
	view.elapsed=0.
	stage.root.playing=true
	stage.seek(stage.root,n)
	stage.flush()

func run() -> void:
	root.add_child(view)
	view.hd=true
	view.set_process(false)
	for part in ["part1","part2"]:
		upper=part=="part1"
		view.initialize(part,folder)
		view.completed=true
		stage=view.stage
		var count:=0
		var lines:={}
		var pages:={}
		var labels:Dictionary=stage.timelines["0"].labels.duplicate()
		labels.opening=114 if upper else 205
		for label:String in labels:
			if not label.begins_with("mv") and label!="opening": continue
			count+=1
			start_at(labels[label])
			var sequence:=[]
			var prev:={}
			var still:=0.
			var raw:=0.
			var longest:=0.
			var before:=0.
			var max_f:=0
			for tick in 8000:
				if not Movie.story_motion(stage) and not Movie.is_opening_storyboard(stage): break
				var line:=Movie.movie_line_entry(stage)
				var page:=Movie.static_line_entry(stage)
				var n:=stage.root.frame
				var shot:=Movie.Cues.at(part,n)
				var pose:={}
				if not line.is_empty() or not page.is_empty():
					check(is_equal_approx(view.tick_seconds(),1./stage.rate),"readable line "+str(n))
					if not line.is_empty():
						lines[line.init]=true
						sequence.append(int(line.init))
					if not page.is_empty():
						pages[page.id]=true
						if sequence.is_empty() or sequence.back()!=-int(page.id):
							sequence.append(-int(page.id))
					raw=0.
					still=0.
					prev.clear()
					if not line.is_empty():
						tap()
						continue
				elif not shot.is_empty():
					var f:=n
					if shot.size()>4:
						for child in stage.root.layers.values():
							if child.id==shot[4]: f=maxi(1,child.frame)
					for role in shot[3]:
						var m:=Blocking.sample(shot[3][role],f)
						if m.is_empty(): continue
						pose[role]=[m.foot,m.action]
						if m.action=="practice": pose[role].append(f)
					if upper and Blocking.Lake.on_back(n):
						pose.yh[0]=Blocking.Lake.course(n)
					if upper and n==1792:
						for clip in stage.root.layers.values():
							if clip.id==1504: pose["growth"]=clip.frame
					if prev!=pose:
						raw=0.
						still=0.
					raw+=1./stage.rate
					still+=view.tick_seconds()
					prev=pose
					if still>longest:
						longest=still
						max_f=n
					before=maxf(before,raw)
				stage.step()
			print("PACE ",part," ",label," ",snappedf(before,.01)," ",snappedf(longest,.01)," ",max_f)
			check(not Movie.story_motion(stage) and not Movie.is_opening_storyboard(stage),"exit "+label)
			check(longest<5.0,"hold "+label+" "+str(max_f))
			check(stage.faults.is_empty(),"fault "+label)
			var destination:=stage.root.frame
			start_at(labels[label])
			var pressed:=[]
			for action in 500:
				if not Movie.story_motion(stage) and not Movie.is_opening_storyboard(stage): break
				var line:=Movie.movie_line_entry(stage)
				var page:=Movie.static_line_entry(stage)
				if not line.is_empty(): pressed.append(int(line.init))
				elif not page.is_empty(): pressed.append(-int(page.id))
				tap()
			check(sequence==pressed and stage.root.frame==destination,"input route "+part+" "+label+" "+str([destination,stage.root.frame,sequence,pressed]).left(230))
			await process_frame
		check(count==(14 if upper else 30),"all movie entrances")
		check(lines.size()==(142 if upper else 460),"all spoken events")
		check(pages.size()==(22 if upper else 66),"all page events")
		if upper:
			for fps in [30,60]:
				start_at(949)
				var frames:=0
				var alone:=0
				while stage.root.frame<1638 and frames<fps*25:
					if stage.root.frame>=1258 and stage.root.frame<1496: alone+=1
					view._process(1./fps)
					frames+=1
				print("FLUTE fps=",fps," until_first_line=",float(frames)/fps," solo=",float(alone)/fps)
				check(stage.root.frame==1638 and alone<=fps*4 and frames<fps*16,"flute")
				check(view.rack._story_id=="1638","first voice")
			start_at(949)
			tap()
			check(stage.root.frame==1638,"skip motion to first word")
			tap()
			check(Movie.static_line_entry(stage).get("id")==1476,"short reaction survives")
	check(await view.rack.drain(),"drain")
	view.queue_free()
	await process_frame
	await process_frame
	print("SY_PACE checks=",checks," errors=",errors)
	quit(1 if errors else 0)
