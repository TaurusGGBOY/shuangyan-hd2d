class_name SYFoliageCards
extends RefCounted

const SHADER = preload("res://view/shaders/sy_foliage_card.gdshader")
const SPECIES := {
	"Juniper":"pine", "Tallow":"maple", "Bamboo":"bamboo",
	"Willow":"green", "SnowPine":"snow", "BlossomTree":"blossom",
	"BushCluster":"green"
}
var crowns := {}

func material(id: String) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader=SHADER
	paint.set_shader_parameter("leaves", load("res://assets/hd2d/foliage/leaf_%s.png"%SPECIES[id]))
	return paint

# Curved radial sprays. Each grid has its own normals so grazing light
# travels across the crown rather than revealing a stack of flat cutouts.
func spray(out: SurfaceTool, p: Vector3, angle: float, span: float, aspect: float, lift: float) -> void:
	var radial := Vector3(cos(angle),0,sin(angle))
	var side := Vector3(-sin(angle),0,cos(angle))
	var front := (radial*.72+Vector3.UP).normalized()
	var rise := side.cross(front)
	for j in 3:
		for i in 3:
			for corner in [0,1,3,0,3,2]:
				var uv := Vector2(i+(corner&1),j+(corner>>1))/3.
				var q := uv*2.-Vector2.ONE
				var normal := (front+side*q.x*.42+rise*q.y*.52).normalized()
				var shade := clampf(lift+.22*q.y,.16,1.)
				out.set_normal(normal)
				out.set_color(Color(.86+.14*shade,.91+.09*shade,.99-.11*shade,shade))
				out.set_uv(Vector2(uv.x,1.-uv.y))
				out.add_vertex(p+span*(side*q.x+rise*q.y*aspect-front*q.length_squared()*.22))

func mesh(id: String) -> ArrayMesh:
	if crowns.has(id):
		return crowns[id]
	var out := SurfaceTool.new()
	out.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pine := id in ["Juniper","SnowPine"]
	if id=="Bamboo":
		for i in 9:
			for j in range(4,10):
				if j%2!=i%2:
					continue
				var p := Vector3(.68*cos(i*2.4)*(1.+(j+1)*.043),(j+1)*(.305+i*.018),.51*sin(i*2.4))
				p+=Vector3(.39*cos(j+i),.28,.33*sin(i+j))
				spray(out,p,i+j,.86,.6,.26+.07*j)
	elif id=="BushCluster":
		for i in 8:
			spray(out,Vector3(.34*cos(i*2.4),.4,.31*sin(i*2.4)),i*2.4,.57,.7,.62)
	else:
		for i in 13:
			var a := i*2.4
			var r := 1.48-.092*i if pine else 1.35-.048*i
			var h := 1.74+.207*i if pine else 2.22+.117*i
			var p := Vector3(r*cos(a),h,r*sin(a))
			for offset in [-.49,.48]:
				var size := 1.13-.047*i if pine else 1.08+.13*cos(i)
				spray(out,p+Vector3.UP*.14,a+offset,size,.62 if pine else .83,.34+.047*i)
		for i in 5:
			spray(out,Vector3(0,4.42 if pine else 3.95,0),i*1.257,.74 if pine else 1.28,.8,1.)
	out.index()
	crowns[id]=out.commit()
	return crowns[id]
