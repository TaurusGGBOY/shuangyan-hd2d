extends SceneTree
const Stage = preload("res://src/shared/sy_stage.gd")
var stage := Stage.new()
var errors := 0
var checks := 0
var lines := {}
var presented := {}
var seen := {}

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		errors+=1
		printerr("FAIL ",label)

func prepare() -> void:
	if stage.part=="part2":
		stage.start()
		stage.root.fields.merge({"map_n":1,"map_x":319,"map_y":268,"f":1,"jiaose":1,"scen_e":1,
			"sel_tp":0,"scen":0,"talk_fn":0,"itm_mon":500,"temp_v1":0,"temp_v2":0},true)
		stage.seek(stage.root,347)
		stage.flush()
		stage.step()
		return
	stage.start(86)
	stage.root.fields.merge({"map_n":15,"map_x":418,"map_y":211,"f":4,"jiaose":2,
		"sel_tp":0,"scen":1,"talk_fn":0,"temp_v1":0,"temp_v2":0},true)
	stage.seek(stage.root,534)
	stage.flush()
	stage.step()

func conversation(label: String, other := 0) -> void:
	prepare()
	var r := stage.root
	r.fields.merge({"word_lab":label,"talk_fn":1,"temp_v1":other,"temp_v2":other},true)
	stage.keypress("Space")
	var displaying := 0
	var first := 538 if stage.part=="part1" else 351
	for tick in 4000:
		if r.frame<first or r.frame>first+2:
			break
		var f: int = r.named.a_talk_dat.frame
		if lines.has(f):
			var row: Dictionary = lines[f]
			if not seen.has(f):
				check(row.label==label and r.fields.all_talk==row.text,"line "+str([f,label]))
				check(r.fields.get("toux")==row.toux,"portrait "+str([f,r.fields.get("toux"),row.toux]))
				if stage.part=="part2" and f in [162,178,254]:
					check(r.fields.itm_mon==500-{162:100,178:300,254:50}[f],"money "+str(f))
				seen[f]=true
		if r.named.has("dia_box"):
			var box: Variant = r.named.dia_box
			if box.frame==1:
				displaying=f
			if lines.has(displaying) and box.fields.get("show_talk")==lines[displaying].text.replace(" ","\n"):
				presented[displaying]=true
			if not box.playing and stage.tick-box.last_tick>=3:
				stage.keypress("Space")
		stage.step()
	check(r.frame<first or r.frame>first+2,"dialogue stuck "+str([label,r.frame]))
	if other:
		check(r.fields.get("mov_n")==9 and r.fields.sel_tp==3,"paired flags "+label)
