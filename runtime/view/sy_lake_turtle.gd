extends Node3D
## Upper episode, lake. The original wg instance carries Yao Hong during
## frames 1825..1939. The turtle and rider share a single support transform.
const Ground=preload("res://view/sy_map_builder_3d.gd")
const CROWN:=.92
const WATER:=Ground.WATER
const START:=Vector2(251,373)
const END:=Vector2(166,397)
var animal:=Node3D.new()
var head:=Node3D.new()
var limbs:Array[Node3D]=[]
var rings:Array[MeshInstance3D]=[]
var flecks:Array[MeshInstance3D]=[]
var materials:={}
var wave:=0.
var growth:=0.
var wet:=false
var row:=0
var last_pos:=Vector3.INF
var next_pos:=Vector3.INF

static func on_back(f:int) -> bool:
	return f>=1825 and f<=1939

static func aboard(f:int) -> bool:
	return f>=1805 and f<=1939

static func course(f:int) -> Vector2:
	var dock:=START.lerp(END,smoothstep(1833.,1864.,f))
	# Drift out, then the surge that interrupts the crossing.
	dock+=Vector2(-35,21)*smoothstep(1872.,1910.,f)
	dock+=Vector2(75,34)*smoothstep(1914.,1939.,f)
	return dock

func paint(code:String,light:=false) -> StandardMaterial3D:
	if not materials.has(code):
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color(code)
		mat.roughness=.74
		mat.cull_mode=BaseMaterial3D.CULL_DISABLED
		if light:
			mat.emission_enabled=true
			mat.emission=Color(code)
			mat.emission_energy_multiplier=1.8
		materials[code]=mat
	return materials[code]

func piece(parent:Node3D,mesh:Mesh,pos:Vector3,code:String,light:=false) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	node.material_override=paint(code,light)
	node.position=pos
	parent.add_child(node)
	if light: node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

func oval(parent:Node3D,at:Vector3,radii:Vector3,code:String,light:=false) -> MeshInstance3D:
	var sphere:=SphereMesh.new()
	sphere.radial_segments=12
	sphere.rings=6
	var node:=piece(parent,sphere,at,code,light)
	node.scale=radii*2.
	return node

# Voronoi scutes on a vaulted oval shell. Each cell has its own green
# enamel crown, a warm rim and dark seams that follow the surface.
func shell_vertex(q:Vector2,raise_by:float) -> Vector3:
	return Vector3(1.53*q.x,.21+.67*sqrt(maxf(0.,1.-q.length_squared()))+raise_by,1.19*q.y)

func shell() -> void:
	var seeds:Array[Vector2]=[Vector2.ZERO,Vector2(.48,0),Vector2(-.48,0)]
	var boundary:Array[Vector2]=[]
	for s in [-1.,1.]:
		for x in [-.73,-.26,.26,.73]:
			seeds.append(Vector2(x,s*(.43 if absf(x)>.5 else .56)))
	for i in 24:
		var radial:=Vector2.from_angle(TAU*i/24.)
		boundary.append(radial)
		if i%2==0: seeds.append(radial*.97)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for idx in seeds.size():
		var center:=seeds[idx]
		var poly:=boundary.duplicate()
		for other in seeds:
			if other==center: continue
			var normal:=other-center
			var mid:Vector2=(other+center)*.5
			var clipped:Array[Vector2]=[]
			for j in poly.size():
				var a:Vector2=poly[j-1]
				var b:Vector2=poly[j]
				var da:float=(a-mid).dot(normal)
				var db:float=(b-mid).dot(normal)
				if (da<0.)!=(db<0.): clipped.append(a.lerp(b,da/(da-db)))
				if db<=0.: clipped.append(b)
			poly=clipped
		var green:=Color(["61994e","7ba94f","4b884d","71a658"][idx%4])
		if idx>=11: green=Color("356e50")
		var bands:=[1.,.91,.86,.73,.67,.49,.43,0.]
		var colors:=[Color("173f34"),Color("c4b76c"),green.darkened(.17),green.lightened(.16),green,green.darkened(.09),green.lightened(.08)]
		for k in colors.size():
			var outer:float=bands[k]
			var inner:float=bands[k+1]
			for i in poly.size():
				var a:Vector2=poly[i-1]
				var b:Vector2=poly[i]
				var edge:=[center.lerp(a,outer),center.lerp(b,outer),center.lerp(b,inner),center.lerp(a,inner)]
				for vert in ([0,1,2] if inner==0. else [0,1,2,0,2,3]):
					st.set_color(colors[k].srgb_to_linear())
					st.set_smooth_group(-1)
					st.add_vertex(shell_vertex(edge[vert],.04*(1.-(outer if vert<2 else inner))))
	st.generate_normals()
	var mesh:=piece(animal,st.commit(),Vector3.ZERO,"ffffff")
	(mesh.material_override as StandardMaterial3D).vertex_color_use_as_albedo=true

func _init() -> void:
	name="LakeTurtle"
	add_child(animal)
	shell()
	oval(animal,Vector3(0,.08,0),Vector3(1.52,.31,1.2),"d9b766")
	oval(animal,Vector3(0,.17,0),Vector3(1.56,.16,1.22),"214b37")
	oval(animal,Vector3(1.46,.11,0),Vector3(.39,.10,.14),"48784d")
	animal.add_child(head)
	head.position=Vector3(-1.36,.21,0)
	oval(head,Vector3(-.18,.02,0),Vector3(.52,.22,.24),"649257")
	oval(head,Vector3(-.65,.13,0),Vector3(.42,.26,.36),"ead18b")
	oval(head,Vector3(-.65,.23,0),Vector3(.43,.27,.365),"76aa5f")
	for s in [-1.,1.]:
		oval(head,Vector3(-.81,.3,.277*s),Vector3(.118,.118,.085),"f7d67d")
		oval(head,Vector3(-.84,.31,.31*s),Vector3(.079,.087,.065),"162e2e")
		oval(head,Vector3(-.866,.352,.348*s),Vector3.ONE*.026,"fcfff4",true)
		oval(head,Vector3(-.56,.22,.36*s),Vector3(.126,.042,.024),"d98043")
		oval(head,Vector3(-1.04,.31,.086*s),Vector3.ONE*.025,"16382a")
		for fore in [-1.,1.]:
			var leg:=Node3D.new()
			animal.add_child(leg)
			limbs.append(leg)
			leg.position=Vector3(fore*.89,.07,s*.68)
			oval(leg,Vector3(fore*.18,0,s*.36),Vector3(.27,.17,.54),"507b42").rotation.y=.36*fore*s
			for claw in [-1.,0.,1.]:
				oval(leg,Vector3(fore*.31+.115*claw,0,s*.83),Vector3(.05,.075,.108),"edc37e")
			for dot in 3:
				oval(leg,Vector3(fore*.21+.085*(dot-1),.15,s*(.4+.046*dot)),Vector3.ONE*.048,"b1b754")
	for j in 3:
		var ring:=TorusMesh.new()
		ring.inner_radius=.979
		ring.outer_radius=1.
		ring.rings=48
		ring.ring_segments=4
		rings.append(piece(self,ring,Vector3.ZERO,"87e9da",true))
	for j in 18:
		flecks.append(oval(self,Vector3.ZERO,Vector3.ONE*.04,"ffdc75",true))

func update_at(figures:Variant,stage:Variant,f:int) -> void:
	last_pos=next_pos if on_back(row) and f>=row and f-row<=5 else Vector3.INF
	row=f
	var t:=float(f)
	# A transformation movie continues while root frame 1792 is stopped.
	if f==1792:
		for clip in stage.root.layers.values():
			if clip.id==1504:
				t+=clampf((clip.frame-6.)/32.,0.,1.)*4.
	elif f>1792:
		# The child has finished growing before the root resumes.
		t=maxf(t,1796.)
	growth=smoothstep(1786.,1796.,t)
	var launch:=smoothstep(1779.,1787.,t)
	var shore:=Vector2(252,339).lerp(START,launch)
	var pos:Vector3=figures.on_ground(course(f) if f>=1787 else shore)
	animal.scale=Vector3.ONE*lerpf(.235,1.,growth)
	pos.y=lerpf(.04,WATER,launch)+sin(PI*launch)*.38
	next_pos=pos
	position=pos
	animal.rotation.y=lerpf(.38,.18,growth)
	wet=launch>.96
	for i in flecks.size():
		var p:=flecks[i]
		p.visible=growth>0. and growth<1.
		if not p.visible: continue
		var radius:=1.75*sqrt(growth)
		var a:=TAU*i/flecks.size()+growth*1.3
		p.position=Vector3(cos(a)*radius,.2+sin(growth*PI)*(.45+(i%5)*.24),sin(a)*radius*.8)
		p.scale=Vector3(.05,.19,.05)*sin(growth*PI)
	animate(0.)

func glide(fraction:float) -> void:
	if fraction>=0. and last_pos.is_finite() and on_back(row):
		position=last_pos.lerp(next_pos,fraction)

func deck() -> Vector3:
	return position+Vector3.UP*CROWN

func animate(dt:float) -> void:
	wave+=dt
	head.rotation.z=-.11-.08*sin(wave*2.6)
	for i in limbs.size():
		var s:=1. if i<2 else -1.
		limbs[i].rotation.y=sin(wave*4.2+PI*(i%2))*.42
		limbs[i].rotation.x=s*(.12+.17*cos(wave*4.2+PI*(i%2)))
	for i in rings.size():
		var ring:=rings[i]
		ring.visible=wet
		if not wet: continue
		var t:=fposmod(wave*.59+i/3.,1.)
		ring.position=Vector3(.43*t,.034,0)
		var radius:=animal.scale.x*(1.54+.82*t)
		ring.scale=Vector3(radius,.31,radius*.8)
		ring.transparency=.24+.76*t
