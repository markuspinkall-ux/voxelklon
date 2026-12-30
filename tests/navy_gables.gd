extends SceneTree
const Navy = preload("res://scripts/navy_architecture.gd")
func _initialize():
	for kind in ["barracks","warehouse","headquarters","chapel","watchtower","townhouse","shop"]:
		var n := Navy.build(kind)
		var count := 0
		var textured := 0
		for c in n.find_children("*","CollisionShape3D",true,false):
			if c.shape is ConvexPolygonShape3D and c.shape.points.size() == 6:
				count += 1
		for m in n.find_children("*","MeshInstance3D",true,false):
			var mat: StandardMaterial3D = m.mesh.surface_get_material(0)
			if mat.albedo_texture != null:
				assert(mat.albedo_texture.get_width() == 4096)
				assert(mat.normal_texture.get_width() == 2048)
				textured+=1
		print(kind,": ",count," closed gables, ",textured," textured batches")
		assert(count == 2 and textured > 1)
		n.free()
	quit()
