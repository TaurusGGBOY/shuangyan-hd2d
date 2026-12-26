extends RefCounted
## Compatibility for the HD battle path only. The source player and
## extracted AS remain independently replayable.

static func after_step(stage: Variant) -> void:
	var root: Variant=stage.root
	if stage.part!="part1" or root.frame not in [588,608]:
		return
	var f: Dictionary=root.fields
	var actor := "qs" if root.frame==588 else "yh"
	if f.get(actor+"_act")!=22:
		return
	# Part 1 offers 1038/1100 and both targets but stops at 588/608
	# without a restore clip. Match the same item in part 2 (408,
	# DefineSprite_2203 frames 13/20) with the acting hero's target.
	var frame: int=stage.tick-root.last_tick+1
	if frame==1:
		if f.get("itm_hld",0)<=0:
			root.playing=true
			return
		stage.assign(root,"itm_hld",f.itm_hld-1)
	elif frame==13:
		var target := "qs" if f[actor+"_obj"]==1 else "yh"
		if f[target+"_del_fn"]<1:
			# In the source SWF the clip's unqualified cap check after
			# +=60/100 yields a full refill for either hero, even at 5/300.
			stage.assign(root,target+"_min_mag",f[target+"_n_mag"])
	elif frame==19:
		# A child calling play() on frame 20 advances its parent in
		# that same tick. Arm the same transition before the next step.
		root.playing=true
