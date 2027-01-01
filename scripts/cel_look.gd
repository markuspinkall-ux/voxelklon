class_name CelLook
extends Node
## Material-based cel shading. No screen-space filter: the ocean, water films,
## glass, particles, sky and HUD retain their original rendering.
var world: Node
const DIFFUSE := BaseMaterial3D.DIFFUSE_TOON

static func shader_code(code: String) -> String:
	# Called only by shaders for solid objects, foliage and animated figures.
	# Keep their original vertex motion, textures, transparency and uniforms.
	if "diffuse_toon" in code:
		return code
	if "render_mode " in code:
		return code.replace("render_mode ", "render_mode diffuse_toon, ")
	return code.replace("shader_type spatial;", "shader_type spatial;\nrender_mode diffuse_toon;")

func _ready() -> void:
	world = get_parent()
	get_tree().node_added.connect(_added)

func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_added):
		get_tree().node_added.disconnect(_added)

func _added(node: Node) -> void:
	if (node is MeshInstance3D or node is MultiMeshInstance3D) and world.is_ancestor_of(node):
		# Most assets create materials before attaching their meshes. Deferred
		# application also covers code that assigns an override in _ready().
		_style.call_deferred(node)

static func _keep(node: Node) -> bool:
	var n := node
	while n:
		if n.has_meta("cel_keep") or n is Sea or n is Breaker or n is DayNight or n is Weather or n is Fx:
			return true
		n = n.get_parent()
	return false

static func material(mat: Material) -> void:
	if not mat is BaseMaterial3D:
		return
	var m := mat as BaseMaterial3D
	if m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		return
	if m.transparency not in [BaseMaterial3D.TRANSPARENCY_DISABLED, BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR, BaseMaterial3D.TRANSPARENCY_ALPHA_HASH]:
		return
	var name_ := m.resource_name.to_lower()
	for word in ["water", "glass", "foam", "liquid", "brine", "wasser"]:
		if word in name_:
			return
	if m.diffuse_mode != DIFFUSE:
		m.diffuse_mode = DIFFUSE
		m.specular_mode = BaseMaterial3D.SPECULAR_TOON

static func _style(node: Node) -> void:
	if not is_instance_valid(node) or not node.is_inside_tree() or _keep(node):
		return
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.material_override:
			material(mi.material_override)
		elif mi.mesh:
			for i in mi.mesh.get_surface_count():
				material(mi.get_active_material(i))
	elif node is MultiMeshInstance3D:
		var mi := node as MultiMeshInstance3D
		if mi.material_override:
			material(mi.material_override)
		elif mi.multimesh and mi.multimesh.mesh:
			var mesh := mi.multimesh.mesh
			for i in mesh.get_surface_count():
				material(mesh.surface_get_material(i))
