extends Node
## Zeichnet die Symbole für Inventar und Bauleiste aus den Modellen nach ui/icons/.
## xvfb-run godot --path . --rendering-method gl_compatibility -- --bot=res://tools/make_icons.gd
const TURN := {"spear": Vector3(0, 0, -45), "pick": Vector3(0, 90, -30), "saber": Vector3(-40, 90, 0), "cartridge": Vector3(0, 0, -35), "paper": Vector3(50, 30, 0), "bullet": Vector3(25, 30, 0), "map": Vector3(62, 0, 0), "blueprint": Vector3(0, 15, 35), "pistol": Vector3(0, 90, 0), "harpoon": Vector3(0, 90, 25), "shark_raw": Vector3(58, 25, 0), "shark_cooked": Vector3(58, 25, 0), "shovel": Vector3(0, 25, -40), "bamboo": Vector3(0, 0, -40),
	"boat": Vector3(20, 60, 0), "spyglass": Vector3(0, 70, 25), "hammock": Vector3(0, 20, 0), "fish_raw": Vector3(0, 90, 15), "fish_cooked": Vector3(0, 90, 15), "tuna_raw": Vector3(0, 90, 15), "tuna_cooked": Vector3(0, 90, 15)}

func _ready() -> void:
	var main := get_node("/root/Main")
	await get_tree().process_frame
	for n in [main.menu, main.game, main.hud]:   # sonst zeichnet das Spiel im Hintergrund mit
		if n:
			n.queue_free()
	var view := SubViewport.new()
	view.size = Vector2i(256, 256)
	view.transparent_bg = true
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	view.add_child(cam)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color.WHITE
	we.environment.ambient_light_energy = 0.7
	view.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 30, 0)
	sun.light_energy = 1.3
	view.add_child(sun)
	for n in Catalog.ITEMS.keys() + Catalog.BUILD_BAR:
		if Net.args.has("only") and Net.args.only != n:
			continue
		var part: bool = n in Catalog.BUILD_BAR
		var m := Thing.make_model(n) if part else Catalog.item_model(n)
		var hold := Node3D.new()
		hold.add_child(m)
		hold.rotation_degrees = TURN.get(n, Vector3(0, 30, 0))
		view.add_child(hold)
		cam.rotation_degrees = Vector3(0 if TURN.has(n) else -25, 0, 0)
		# Ausschnitt aus den Eckpunkten bestimmen
		var lo := Vector2.INF
		var hi := -Vector2.INF
		for mi in hold.find_children("*", "MeshInstance3D", true, false):
			var t: Transform3D = Transform3D(cam.basis.inverse(), Vector3.ZERO) * mi.global_transform
			for i in mi.mesh.get_surface_count():
				for v in mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
					var q: Vector3 = t * v
					lo = lo.min(Vector2(q.x, q.y))
					hi = hi.max(Vector2(q.x, q.y))
		cam.size = maxf(hi.x - lo.x, hi.y - lo.y) * 1.08
		cam.position = cam.basis * Vector3((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, 20)
		for i in 3:
			await get_tree().process_frame
		var img := view.get_texture().get_image()
		img.resize(128, 128, Image.INTERPOLATE_LANCZOS)
		img.save_png("res://ui/icons/%s.png" % n)
		hold.queue_free()
	get_tree().quit()
