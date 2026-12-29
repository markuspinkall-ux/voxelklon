extends Node
func _ready() -> void:
	var model := NavyUniform.build(1)
	var source := Figure.build(Figure.clean({"model":"captain","hat":"own","tone":1}))
	var a: MeshInstance3D = model.find_children("*","MeshInstance3D",true,false)[0]
	var b: MeshInstance3D = source.find_children("*","MeshInstance3D",true,false)[0]
	assert(a.mesh == b.mesh)
	for i in a.mesh.get_surface_count():
		var m := a.get_surface_override_material(i) as ShaderMaterial
		assert(m != null and m.shader.code.contains("red_cloth"))
		assert(m.get_shader_parameter("tex") == (b.get_surface_override_material(i) as ShaderMaterial).get_shader_parameter("tex"))
	print("Navy uniform retains original captain body and texture.")
	source.free()
	model.free()
	get_tree().quit()
