extends "res://tests/items_part1_test.gd"

func _init() -> void:
	gear("part2",22,7847)
	for action in [21,22,23]:
		var field: String = ["itm_zxc","itm_hld","itm_tyf"][action-21]
		var id: int = [1957,1958,1960][action-21]
		for stock in 2:
			var v := {field:stock}
			vm.root.fields=v
			vm.root.next=0
			vm.run("DefineButton2_%d/BUTTONCONDACTION on(press).as"%id)
			check(v.get("qs_act",0)==(action if stock else 0),"action "+str(id))
			check(vm.root.next==(379 if stock else 0),"select "+str(id))
		for actor in ["qs","yh"]:
			if actor=="yh" and action==23:
				continue
			for target in [1,2]:
				var v := {"itm_zxc":2,"itm_hld":2,"itm_tyf":2}
				v[actor+"_act"]=action
				v[actor+"_obj"]=target
				vm.root.fields=v
				vm.root.playing=true
				vm.run("frame_%d/DoAction.as"%(408 if actor=="qs" else 429))
				check(v[field]==1 and v.itm_zxc+v.itm_hld+v.itm_tyf==5 and not vm.root.playing,"cost "+str([actor,action,target]))
	check(vm.faults.is_empty(),str(vm.faults))
	print("SY_ITEMS_P2 checks=",checks," errors=",errors)
	quit(1 if errors else 0)
