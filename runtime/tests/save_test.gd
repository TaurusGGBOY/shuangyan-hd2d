extends SceneTree
const Stage = preload("res://src/shared/sy_stage.gd")
const Store = preload("res://src/shared/save_store.gd")
var errors := 0

func check(test: bool, name_: String) -> void:
	if not test:
		printerr("FAIL ",name_)
		errors+=1

func _init() -> void:
	var opts := OS.get_cmdline_user_args()
	var folder := opts[0].replace("\\","/").simplify_path() if opts.size()==2 else ""
	if folder.get_base_dir() not in ["/tmp/codextmp","C:/tmp/codextmp"] or not folder.get_file().begins_with("sy-save.") or opts[1] not in ["write","read"]:
		quit(1)
		return
	var store := Store.new("part1",opts[0])
	var stage := Stage.new()
	stage.load_part("part1")
	var other := Store.new("part2",opts[0])
	if opts[1]=="write":
		stage.saved = func(data): check(store.save(data)==OK,"write")
		stage.start(86)
		for tick in range(700):
			if tick%8==0:
				stage.keypress("Space")
			if stage.root.frame==535 and not stage.root.playing:
				break
			stage.step()
		for slot in range(1,4):
			store.slot=slot
			stage.root.fields.qs_exp=11.5+slot
			stage.root.fields.itm_we_m5="青竹剑"
			stage.root.fields.itm_we_n5=2
			stage.root.named.rw.fields._x=418-5*slot
			check(stage.keypress("s"),"S")
			for j in range(20):
				stage.step()
			check(FileAccess.file_exists(store.path()),"slot")
		check(store.save({"sfz_data":{}})==ERR_INVALID_DATA,"partial save")
	else:
		for slot in range(1,4):
			store.slot=slot
			other.slot=slot
			check(other.load_slot().is_empty(),"part isolation")
			stage.shared.data=store.load_slot()
			check(store.complete(stage.shared.data),"all fields")
			stage.start(41)
			for c in stage.root.layers.values():
				if c.id==32:
					stage.button_event(c,"release")
			for j in range(60):
				stage.step()
			check(stage.root.frame==535,"continue")
			check(stage.resolve(stage.root,"rw._x")==418-5*slot,"position")
			check(stage.root.fields.get("qs_exp")==11.5+slot,"fraction")
			check(stage.root.fields.get("itm_we_m5")=="青竹剑","equipment")
	print("SY_SAVE ",opts[1]," slots=3 errors=",errors)
	quit(1 if errors else 0)
