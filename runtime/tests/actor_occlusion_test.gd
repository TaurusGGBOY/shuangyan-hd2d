extends SceneTree
## Run with --headless --path game --script res://tests/actor_occlusion_test.gd.
## Real display-list follower swaps, then subpixel intersections in the same renderer.
const Stage = preload("res://src/shared/sy_stage.gd")
const Figures = preload("res://view/figures.gd")
const Preview = preload("res://view/environment_preview.gd")
const Puppet = preload("res://view/sy_puppet_3d.gd")
var figs := Figures.new()
var lens := Camera3D.new()
var errors := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		if errors < 12:
			printerr("FAIL ",label)
		errors += 1

func z(actor: Puppet) -> float:
	return actor.paint.get_shader_parameter("sole_z")

func trail(part: String, n: int, state: int) -> void:
	var upper := part=="part1"
	var stage := Stage.new()
	stage.load_part(part)
	# Run frame 1. It defines the lower episode's follower functions.
	stage.start()
	stage.seek(stage.root,86 if upper else 177)
	stage.flush()
	for i in 40:
		stage.step()
	stage.root.fields.merge({"map_n":15 if upper else 1,"map_x":250,"map_y":215,
		"jiaose":3,"jiaose2":n,"scen_e":state,"talk_fn":0,"f":4,"mou_con":"off","scen":1},true)
	stage.seek(stage.root,534 if upper else 347)
	stage.flush()
	stage.step()
	var follower: Puppet
	var sides := {}
	var source_role: String = ["yh","hh","wj","yx"][n-1]
	var partner := "lj" if not upper and n==1 else source_role
	var lead := "qs2" if state==0 else "qs"
	for direction in ["Up","Down"]:
		var code := 38 if direction=="Up" else 40
		stage.keypress(direction,code)
		for step in 16:
			stage.step()
			var projected := {}
			figs.refresh(stage,projected)
			var party := {}
			for actor: Puppet in figs.pool.values():
				if actor.role.ends_with("_shw"):
					check(not party.has(actor.key),"duplicate "+actor.role)
					party[actor.key]=actor
			check(party.has(lead) and party.has(partner),"cast "+str(party.keys()))
			if not party.has(lead) or not party.has(partner):
				continue
			var leader: Puppet = party[lead]
			if not follower:
				follower=party[partner]
			check(follower==party[partner],"follower recreated")
			for role in [source_role+"_shw",source_role+"2_shw"]:
				var clip: Variant=stage.root.named[role]
				# The upper episode parks the duplicate offstage on entry.
				if Figures.STAGE.has_point(clip.local_transform().origin) and figs.actor_alpha(clip)>0.:
					check(projected.has(clip),"unprojected "+role)
			for subframe in [.25,.5,.75,1.]:
				figs.advance(1./(stage.rate*4.),subframe,Vector3.ZERO,false)
				figs.sort_at_feet(lens)
				var dz := follower.visual_anchor.z-leader.visual_anchor.z
				sides[signf(dz)]=true
				check((z(follower)>z(leader))==(dz>0.),"lagged follower depth "+part+" "+partner)
				check(absf(z(follower)-z(leader))>2.*Figures.LAYER_GAP,"body separation")
		stage.keypress(direction,code,false)
		stage.step()
	check(sides.size()==3,"missing pass "+part+" "+partner+" "+str(sides))
	check(stage.faults.is_empty(),str(stage.faults))
	figs.clear_actors()

func close_crossing() -> void:
	# Two independently weaponed characters at nearly identical depth plus
	# a shorter third person on a raised landing, with a moving camera.
	var direction_seen := {}
	var weapon_seen := {}
	# Exercise a rear weapon without editing the on-disk front-only tracks.
	var track: Dictionary=figs.animations.info.yh_attack.duplicate(true)
	for frame in track.frame_meta:
		frame.z_order="behind_body"
	figs.animations.info.yh_attack=track
	for key: String in ["qs","yh","hh"]:
		var actor := Puppet.new()
		figs.add_child(actor)
		figs.pool[key]=actor
		actor.dress(key,figs.atlas(key),figs.catalog.sprites[key],4,figs.elevation,figs.animations)
	for i in 96:
		lens.position.x=.4*sin(i*.07)
		lens.look_at(Vector3.ZERO)
		var step := (i-48)*.0003
		var prev := -INF
		for key: String in figs.pool:
			var actor: Puppet=figs.pool[key]
			var foot := Vector3(0,0,step) if key=="qs" else Vector3.ZERO
			if key=="hh":
				foot=Vector3(.1,.176,-.06)
			actor.place(foot,Figures.canonical_height(key)*Preview.UNIT,"idle",1.,i%2==1,false)
			actor.offset(Vector3.ZERO,Color.WHITE,"attack",i/96.)
		figs.sort_at_feet(lens)
		for key: String in (["qs","yh","hh"] if i<=48 else ["yh","qs","hh"]):
			var actor: Puppet=figs.pool[key]
			var body := z(actor)
			var blade := body
			if actor.weapon_node.visible:
				blade=actor.weapon_node.material_override.get_shader_parameter("sole_z")
				var front: bool=actor._cell.weapon.z_order=="in_front"
				weapon_seen[key]=true
				direction_seen[front]=true
				check((blade>body)==front,"weapon side")
			check(minf(body,blade)>prev,"interleaved weapons or elevated actor")
			prev=maxf(body,blade)
	check(weapon_seen.has("qs") and weapon_seen.has("yh"),"real sword assets")
	check(direction_seen.size()==2,"front and rear weapons")
	print("SY_OCCLUSION_WEAPONS ",weapon_seen," front=",direction_seen)
	figs.clear_actors()

func cinematics() -> void:
	var shots := 0
	var samples := 0
	var props := 0
	for part: String in ["part1","part2"]:
		var stage := Stage.new()
		stage.load_part(part)
		stage.start()
		for shot in Figures.Blocking.Cues.SHOTS[part]:
			shots += 1
			for frame in [shot[0],int((shot[0]+shot[1])*.5),shot[1]]:
				Figures.Blocking.play(figs,stage,shot,{"init":frame})
				figs.advance(.04,1.,Vector3.ZERO,true)
				figs.sort_at_feet(lens)
				for actor: Puppet in figs.pool.values():
					samples += 1
					var last := z(actor)
					check(last<0.,"missing scene depth "+part+" "+str(frame))
					for prop in actor.front_props:
						props += 1
						var current: float=prop.get_shader_parameter("sole_z")
						check(current>last,"handheld parts")
						last=current
					for other: Puppet in figs.pool.values():
						if z(other)>z(actor):
							check(z(other)>last,"prop behind foreground actor")
			figs.clear_actors()
	check(props>0,"flute seen")
	print("SY_OCCLUSION_SCENES shots=",shots," actor_samples=",samples," prop_samples=",props)

func run() -> void:
	var screen := Control.new()
	root.add_child(screen)
	root.add_child(figs)
	figs.setup(screen,Preview.UNIT,Preview.SIN_ELEVATION)
	root.add_child(lens)
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.position=Vector3(0,13.5,22.4)
	lens.look_at(Vector3.ZERO)
	trail("part1",1,1)
	for state in 2:
		for n in range(1,5):
			trail("part2",n,state)
	cinematics()
	close_crossing()
	figs.free()
	screen.free()
	lens.free()
	await process_frame
	print("SY_ACTOR_OCCLUSION checks=",checks," errors=",errors)
	quit(1 if errors else 0)
