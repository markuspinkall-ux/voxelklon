class_name ShipVariant
## New exterior assets fitted to the existing, tested deck coordinate system.
## The structural deck, cabin, weapons, storage, climb points and collision
## replica remain shared, so the variant is save- and multiplayer-compatible.
const START := "pinnace"
const REWARD := "voc"
const UPGRADE_COST := {"wood": 70, "rope": 20, "leaf": 30}
const SHELL := """
shader_type spatial;
render_mode diffuse_toon, cull_back;
uniform sampler2D painted : source_color, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
varying vec3 at;
void vertex() { at = VERTEX; }
void fragment() {
	// Expose the common walkable deck and existing gunports. The original
	// inner shell is retained for the cabin and gun deck.
	if (at.y > (at.z > 7.0 ? 4.95 : 4.27)) discard;
	if (abs(at.x) > 2.3 && at.y > 2.2 && at.y < 2.95 &&
	    (abs(at.z+2.25)<0.36 || abs(at.z-0.5)<0.36 || abs(at.z-5.8)<0.36)) discard;
	ALBEDO = texture(painted, UV).rgb * tint.rgb;
	ROUGHNESS = 0.85;
	SPECULAR = 0.16;
}
"""
static func kind(data_: Dictionary) -> String:
	return REWARD if data_.get("variant", START) == REWARD else START

static func title(data_: Dictionary) -> String:
	return "VOC-Ostindienfahrer" if kind(data_) == REWARD else "Pinnace"

static func cost(stage: int, data_: Dictionary) -> Dictionary:
	var out: Dictionary = Catalog.SHIP[stage].cost.duplicate()
	if kind(data_) == REWARD:
		for item in out:
			out[item] = ceili(float(out[item]) * 1.5)
	return out

static func create(kind_: String) -> Node3D:
	var path := "ship_voc" if kind_ == REWARD else "ship_pinnace"
	if not Catalog.has_model(path):
		return null
	var root := Catalog.scene(path)
	root.name = "VariantExterior"
	root.set_meta("variant", kind_)
	for mi: MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
		if String(mi.name).begins_with("Shell_"):
			for i in mi.mesh.get_surface_count():
				var original := mi.get_active_material(i) as BaseMaterial3D
				if original == null:
					continue
				var m := ShaderMaterial.new()
				m.shader = Shader.new()
				m.shader.code = SHELL
				var image := original.albedo_texture
				if image == null:
					image = ImageTexture.create_from_image(_white())
				m.set_shader_parameter("painted",image)
				m.set_shader_parameter("tint",original.albedo_color)
				mi.set_surface_override_material(i,m)
		elif String(mi.name).begins_with("Canvas_"):
			mi.set_meta("sail_rest",mi.transform)
			mi.set_meta("sail_top",mi.get_aabb().end.y)
	# The variant rig doesn't define a playable crow's nest. Build the
	# common nest floor and visible shrouds at the actual climb coordinates.
	var floor_mesh := MeshInstance3D.new()
	var floor_box := BoxMesh.new()
	floor_box.size = Vector3(2.6,.2,2.05)
	floor_mesh.mesh = floor_box
	floor_mesh.position = Vector3(0,12.9,-.97)
	floor_mesh.material_override = ShipLook.plain()
	root.add_child(floor_mesh)
	for side in [-1.0,1.0]:
		var a := ShipDeck.FOOT * Vector3(side,1,1)
		var b := ShipDeck.NEST * Vector3(side,1,1)
		for j in [-.24,.24]:
			var rope := MeshInstance3D.new()
			var tube := CylinderMesh.new()
			tube.top_radius=.045
			tube.bottom_radius=.045
			tube.height=a.distance_to(b)
			rope.mesh=tube
			rope.position=(a+b)*.5+Vector3(0,0,j)
			rope.quaternion=Quaternion(Vector3.UP,(b-a).normalized())
			var mat:=StandardMaterial3D.new()
			mat.albedo_color=Color(.25,.15,.07)
			rope.material_override=mat
			root.add_child(rope)
		for i in range(1,18):
			var rung := MeshInstance3D.new()
			var box:=BoxMesh.new()
			box.size=Vector3(.06,.06,.52)
			rung.mesh=box
			rung.position=a.lerp(b,float(i)/18.0)
			rung.material_override=ShipLook.plain()
			root.add_child(rung)
	return root

static func _white() -> Image:
	var img:=Image.create(1,1,false,Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	return img

static func trim(root: Node3D, reef: float, furl: float) -> void:
	if not is_instance_valid(root):
		return
	for mi: MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
		if not mi.has_meta("sail_rest"):
			continue
		var rest: Transform3D = mi.get_meta("sail_rest")
		var top: float = mi.get_meta("sail_top")
		var amount:=reef if top<11.0 else furl
		var f:=lerpf(1.0,.13,amount)
		mi.transform=rest.scaled_local(Vector3(1,f,1))
		mi.position=rest.origin+rest.basis.y*top*(1.0-f)
