extends MultiMeshInstance3D
## Decorative only. One draw call per region, deterministic seeds independent of AS.
const Weather = preload("res://view/shaders/weather.gdshader")
# [kind, count, tint_hex, base_scale, speed]
# Kinds: 0=floating motes/fireflies, 1=falling leaves/petals, 2=rising embers, 3=rain, 4=snow
const PRESETS := {
	"mist": [0, 128, "ffe8b2", .024, .14],
	"grove": [1, 64, "d9c468", .046, .46],
	"courtyard": [1, 38, "eba457", .048, .50],
	"chamber": [0, 52, "ffd584", .017, .09],
	"forge": [2, 68, "ff7e2e", .025, 1.08],
	"bank": [3, 420, "b8e2f8", .020, 6.4],
	"grotto": [0, 64, "6be8e0", .024, .13],
	"frost": [4, 320, "d4f0ff", .034, .64],
	"ember": [2, 124, "ff6a28", .028, 1.24]
}
const WARM_GLOW_MOTE := {
	"mist": [0, 32, "ffcf70", .028, .08],
	"grove": [0, 42, "ffe082", .026, .11],
	"courtyard": [0, 28, "ffb85c", .028, .09],
	"bank": [0, 26, "ffd27a", .024, .10],
	"frost": [0, 24, "a8ecff", .022, .08]
}

func _build_bank(spec: Array, seed_offset: int, span: Vector3) -> void:
	var material := ShaderMaterial.new()
	material.shader = Weather
	material.set_shader_parameter("kind", spec[0])
	material.set_shader_parameter("tint", Color(spec[2]))
	material.set_shader_parameter("speed", spec[4])
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bank := MultiMesh.new()
	bank.transform_format = MultiMesh.TRANSFORM_3D
	bank.use_custom_data = true
	bank.mesh = QuadMesh.new()
	bank.instance_count = spec[1]
	bank.custom_aabb = AABB(Vector3(-15, -1, -18), Vector3(30, 11, 36))
	var random := RandomNumberGenerator.new()
	random.seed = seed_offset + int(spec[1])
	for i in bank.instance_count:
		var r: float = spec[3] * random.randf_range(.65, 1.72)
		var start := Vector3(
			random.randf_range(-span.x, span.x),
			random.randf_range(0, span.y),
			random.randf_range(-span.z, span.z)
		)
		bank.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * r), start))
		bank.set_instance_custom_data(i, Color(random.randf(), random.randf(), random.randf(), 1))
	multimesh = bank

func scatter(style: String) -> void:
	var spec: Array = PRESETS.get(style, PRESETS["grove"])
	_build_bank(spec, 58671, Vector3(11.5, 7.2, 13.5))
	# Secondary warm-gold firefly/dust accent layer to enrich warm-vs-cool depth contrast.
	if WARM_GLOW_MOTE.has(style):
		var accent := MultiMeshInstance3D.new()
		accent.name = "WarmMotes"
		var a_spec: Array = WARM_GLOW_MOTE[style]
		var mat := ShaderMaterial.new()
		mat.shader = Weather
		mat.set_shader_parameter("kind", a_spec[0])
		mat.set_shader_parameter("tint", Color(a_spec[2]))
		mat.set_shader_parameter("speed", a_spec[4])
		accent.material_override = mat
		accent.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mb := MultiMesh.new()
		mb.transform_format = MultiMesh.TRANSFORM_3D
		mb.use_custom_data = true
		mb.mesh = QuadMesh.new()
		mb.instance_count = a_spec[1]
		mb.custom_aabb = AABB(Vector3(-14, -1, -16), Vector3(28, 9, 32))
		var rng := RandomNumberGenerator.new()
		rng.seed = 92411 + style.hash()
		for i in mb.instance_count:
			var r: float = a_spec[3] * rng.randf_range(.75, 1.55)
			var start := Vector3(rng.randf_range(-10.5, 10.5), rng.randf_range(.35, 5.2), rng.randf_range(-12., 10.))
			mb.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * r), start))
			mb.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), 1))
		accent.multimesh = mb
		add_child(accent)
