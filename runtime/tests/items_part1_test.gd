extends SceneTree
const VM = preload("res://src/shared/sy_actions.gd")
const SLOTS := ["we","he","ar","gl","bo","ay"]
var vm := VM.new()
var errors := 0
var checks := 0

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		errors+=1
		if errors<=10:
			printerr("FAIL ",label)

func equip(row: Dictionary, permission: int, back: int) -> void:
	var slot: String = row.slot
	var actor: String = row.actor
	var key := actor+"_"+slot
	var index := str(int(row.index))
	var prefix := "itm_"+slot+"_"
	var v := {"p_itm":SLOTS.find(slot),"clue":""}
	v[key]=1
	v[slot+"_num"]=1
	v[slot+"_nam"]="无"
	v[slot+"_r"]=0
	v[prefix+"n"+index]=2
	v[prefix+"m"+index]=""
	v[prefix+"r"+index]=permission
	vm.root.fields=v
	vm.root.next=0
	vm.run(row.source)
	var label := str([actor,slot,index,permission])
	# 2097 and 3845 mirror the qs restrictions only for the last four categories.
	var fourth := index=="4" and slot in ["ar","gl","bo","ay"]
	var allowed := permission==0 or permission==(1 if actor=="qs" or fourth else 2)
	check(allowed==row.allowed.has(float(permission)),"rule "+label)
	if allowed:
		check(v[key]==2 and v[prefix+"n"+index]==1,"swap "+label)
		check(v[prefix+"m"+index]=="无" and v[prefix+"r"+index]==0,"attributes "+label)
		check(vm.root.next==back,"return "+label)
	else:
		check(v[key]==1 and v[prefix+"n"+index]==2 and v[prefix+"r"+index]==permission,"blocked "+label)
		check(v.clue=="此角色不能装备。" and vm.root.next==0,"clue "+label)

func medicine(actor: String, action: int, stock: int) -> void:
	var field := "itm_zxc" if action==21 else "itm_hld"
	var id := (1037 if actor=="qs" else 1099)+(action-21)
	var v := {field:stock}
	vm.root.fields=v
	vm.root.next=0
	vm.run("DefineButton2_%d/BUTTONCONDACTION on(press).as"%id)
	check(v.get(actor+"_act",0)==(action if stock else 0),"action "+str(id))
	check(vm.root.next==((559 if actor=="qs" else 569) if stock else 0),"select")
	if stock:
		vm.root.playing=true
		vm.run("frame_%d/DoAction.as"%(588 if actor=="qs" else 608))
		check(v[field]==(0 if action==21 else 1) and not vm.root.playing,"cost "+str(id))

func gear(part: String, count: int, back: int) -> void:
	vm.load_actions(part)
	var equipment: Array = vm.read_table(part,"equipment")
	check(equipment.size()==count,"entries")
	for entry in equipment:
		vm.root.fields={}
		vm.run(entry.source,VM.Clip.new())
		for stat in entry.stats:
			check(vm.root.fields.get(entry.slot+"_"+stat)==entry.stats[stat],entry.source+" "+stat)
	var rules: Array = vm.read_table(part,"items").restrictions
	check(rules.size()==72,"rules")
	for row in rules:
		for permission in 3:
			equip(row,permission,back if row.actor=="qs" else back+7)

func _init() -> void:
	gear("part1",16,4189)
	for actor in ["qs","yh"]:
		for action in [21,22]:
			for stock in 2:
				medicine(actor,action,stock)
	check(vm.faults.is_empty(),str(vm.faults))
	print("SY_ITEMS_P1 checks=",checks," errors=",errors)
	quit(1 if errors else 0)
