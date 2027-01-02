class_name ShipVariant
## Player ship model, exclusively the selected new asset and functional fittings.
## Existing deck coordinates/cargo and network save data remain unchanged.
const START := "pinnace"
const REWARD := "voc"
const UPGRADE_COST := {"wood": 70, "rope": 20, "leaf": 30}
const SHELL := """
shader_type spatial;
render_mode diffuse_toon, cull_disabled;
uniform sampler2D painted : source_color, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
varying vec3 at;
void vertex() { at = VERTEX; }
void fragment() {
	// Only openings needed by the playable interior. Leave the entire new
	// bulwark, stern and rail visible, including the upper hull.
	if (abs(at.x) < 0.62 && at.z > 1.6 && at.z < 4.9 && at.y > 3.8 && at.y < 4.4) discard;
	if (abs(at.x) < 0.52 && at.z > -4.45 && at.z < -3.95 && at.y > 4.0 && at.y < 5.9) discard;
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

# The supplied Pinnace has only furled sail meshes; the VOC also contains
# two furled main sails. Generate the missing open canvas at their actual yards.
static func create(kind_: String) -> Node3D:
	var path := "ship_voc" if kind_ == REWARD else "ship_pinnace"
	if not Catalog.has_model(path):
		return null
	var root := Catalog.scene(path)
	root.name = "VariantExterior"
	root.set_meta("variant", kind_)
	var rolled_meshes:Array[MeshInstance3D]=[]
	for mi: MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
		var n:=String(mi.name)
		if n.begins_with("Shell_"):
			mi.set_meta("build_stage",2)
			for i in mi.mesh.get_surface_count():
				var original := mi.get_active_material(i) as BaseMaterial3D
				if original == null:continue
				var m := ShaderMaterial.new()
				m.shader = Shader.new()
				m.shader.code = SHELL
				var image := original.albedo_texture
				if image == null:image = ImageTexture.create_from_image(_white())
				m.set_shader_parameter("painted",image)
				m.set_shader_parameter("tint",original.albedo_color)
				mi.set_surface_override_material(i,m)
		elif n.begins_with("Canvas_"):
			mi.set_meta("build_stage",5)
			var box:=mi.get_aabb()
			if kind_==START or n.contains("MainCourse") or n.contains("MainTop"):
				rolled_meshes.append(mi)
			else:
				mi.set_meta("sail_rest",mi.transform)
				mi.set_meta("sail_top",box.end.y)
		else:
			mi.set_meta("build_stage",4)
	for mi in rolled_meshes:
		var b:=mi.get_aabb()
		var n:=String(mi.name).to_lower()
		var height:=b.size.x*.72
		if "gallant" in n:height=minf(height,3.0)
		elif "sprit" in n:height=minf(height,1.8)
		elif "course" in n:height=minf(height,4.7)
		else:height=minf(height,3.8)
		if kind_==REWARD:height=4.8 if "course" in n else 3.9
		var canvas:=_canvas(b.size.x,height)
		canvas.name="Set_"+mi.name
		canvas.position=mi.transform*Vector3(b.get_center().x,b.end.y,b.get_center().z)
		canvas.set_meta("build_stage",5)
		canvas.set_meta("open_canvas",true)
		canvas.set_meta("sail_rest",canvas.transform)
		canvas.set_meta("sail_top",0.0)
		mi.set_meta("rolled_canvas",true)
		root.add_child(canvas)
	# Geometry around the shared movement and action coordinates, not any
	# mesh or texture projection from the former ship.glb exterior.
	var fittings:=_deck(kind_)
	root.add_child(fittings)
	trim(root,0.0,0.0)
	return root

static func _white() -> Image:
	var img:=Image.create(1,1,false,Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	return img

static var _wood := {}
static var _linen: StandardMaterial3D

static func wood(kind_:String)->Material:
	if not _wood.has(kind_):
		var m:=StandardMaterial3D.new()
		m.albedo_texture=load("res://textures/ship_deck.jpg")
		m.albedo_color=Color(.57,.48,.39) if kind_==START else Color(.77,.57,.40)
		m.uv1_triplanar=true
		m.uv1_scale=Vector3.ONE*.65
		m.roughness=.91
		m.diffuse_mode=BaseMaterial3D.DIFFUSE_TOON
		_wood[kind_]=m
	return _wood[kind_]

static func _canvas(width:float,height:float)->MeshInstance3D:
	if _linen==null:
		_linen=StandardMaterial3D.new()
		_linen.albedo_texture=load("res://textures/ship_sail.jpg")
		_linen.albedo_color=Color(.88,.81,.65)
		_linen.roughness=.95
		_linen.cull_mode=BaseMaterial3D.CULL_DISABLED
		_linen.diffuse_mode=BaseMaterial3D.DIFFUSE_TOON
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const U:=20
	const V:=12
	for iy in V:
		for ix in U:
			for corner in [Vector2(0,0),Vector2(0,1),Vector2(1,0),Vector2(1,0),Vector2(0,1),Vector2(1,1)]:
				var u:float=(ix+corner.x)/U
				var v:float=(iy+corner.y)/V
				var x:float=(u-.5)*width*(1.0-.12*v)
				var y:float=-height*v+.16*sin(PI*u)*v
				var z:float=sin(PI*u)*sin(PI*v)*height*.20+.055*sin(u*TAU*8)*v
				st.set_uv(Vector2(u*4,v*3))
				st.add_vertex(Vector3(x,y,z))
	st.generate_normals()
	var mi:=MeshInstance3D.new()
	mi.mesh=st.commit()
	mi.material_override=_linen
	mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# Deck cross-sections matched to the common walkable deck; clip the hatch and
# keep the original model's full hull and rails. All panels use new fittings.
static func _deck(kind_:String)->Node3D:
	var root:=Node3D.new()
	root.name="VariantDeck"
	var material:=wood(kind_)
	var surface:=ShipDeck._tool()
	for limits in [[-10.0,-4.1],[ -4.1,1.6],[1.6,4.9],[4.9,6.1],[6.1,7.0],[7.0,9.9]]:
		var span:float=limits[1]-limits[0]
		var count:=ceili(span/.5)
		for i in count:
			var a:float=lerpf(limits[0],limits[1],float(i)/count)
			var b:float=lerpf(limits[0],limits[1],float(i+1)/count)
			var z:float=(a+b)*.5
			var half_width:=_width(z,kind_)
			var y:=_deck_y(z)
			var tilt:=0.0
			if z < -4.1:tilt=atan(1.2/5.9)
			elif z>6.1 and z<7.0:tilt=-atan((4.95-ShipDeck.MAIN)/.9)
			var depth:float=(b-a)/cos(tilt)
			if z>1.6 and z<4.9:
				for side in [-1.0,1.0]:
					ShipDeck._box(surface,Vector3(side*(half_width+.62)*.5,y-.08,z),Vector3(maxf(.02,half_width-.62),.16,depth),Basis(Vector3.RIGHT,tilt))
			else:
				ShipDeck._box(surface,Vector3(0,y-.08,z),Vector3(half_width*2,.16,depth),Basis(Vector3.RIGHT,tilt))
	# Existing stairs and cabin entry must remain unobstructed.
	for side in [-1.0,1.0]:
		for i in 8:
			var v:float=(i+.5)/8.0
			ShipDeck._box(surface,Vector3(side*2.45,lerpf(ShipDeck.MAIN,5.95,v)-.06,lerpf(-2.4,-4.1,v)),Vector3(1.13,.12,.25))
		ShipDeck._box(surface,Vector3(side*1.86,5.0,-4.17),Vector3(2.56,1.74,.12))
	# Cabin floor as well as a visible ceiling/deck, separate from the hull.
	for i in 12:
		var z:float=-4.15-(i+.5)*.47
		ShipDeck._box(surface,Vector3(0,lerpf(4.0,5.08,(-z-4.1)/5.8)-.09,z),Vector3(2*minf(2.8,_width(z,kind_)),.18,.48),Basis(Vector3.RIGHT,.18))
	var mi:=ShipDeck._mesh(root,surface,material)
	mi.set_meta("build_stage",3)
	# Steering wheel, with a fixed base and a separately animated rotor.
	var base:=ShipDeck._tool()
	ShipDeck._box(base,Vector3(0,6.43,-5.1),Vector3(.88,.20,.43))
	for x in [-.33,.33]:
		ShipDeck._box(base,Vector3(x,6.77,-5.10),Vector3(.16,.76,.25))
	ShipDeck._box(base,Vector3(0,6.98,-5.10),Vector3(.82,.18,.27))
	mi=ShipDeck._mesh(root,base,material)
	mi.set_meta("build_stage",3)
	var rotor:=Node3D.new()
	rotor.name="SteeringWheel"
	rotor.position=Vector3(0,7.02,-5.33)
	root.add_child(rotor)
	var circle:=TorusMesh.new()
	circle.inner_radius=.46
	circle.outer_radius=.56
	circle.rings=32
	circle.ring_segments=12
	mi=MeshInstance3D.new()
	mi.name="WheelMesh"
	mi.mesh=circle
	mi.rotation.x=PI*.5
	mi.material_override=material
	mi.set_meta("build_stage",3)
	rotor.add_child(mi)
	var spokes:=ShipDeck._tool()
	for i in 8:
		var a:float=i*TAU/8
		ShipDeck._box(spokes,Vector3(-sin(a),cos(a),0)*.32,Vector3(.075,.69,.075),Basis(Vector3.BACK,a))
	ShipDeck._box(spokes,Vector3.ZERO,Vector3(.25,.25,.16))
	mi=ShipDeck._mesh(rotor,spokes,material)
	mi.set_meta("build_stage",3)
	# Accessible crow's nest and ladder at the established gameplay positions.
	var nest:=ShipDeck._tool()
	ShipDeck._box(nest,Vector3(0,12.9,-.97),Vector3(2.6,.2,2.05))
	for side in [-1.0,1.0]:
		var a:=ShipDeck.FOOT*Vector3(side,1,1)
		var b:=ShipDeck.NEST*Vector3(side,1,1)
		for j in [-.24,.24]:
			var rope:=MeshInstance3D.new()
			var tube:=CylinderMesh.new()
			tube.top_radius=.045
			tube.bottom_radius=.045
			tube.height=a.distance_to(b)
			rope.mesh=tube
			rope.position=(a+b)*.5+Vector3(0,0,j)
			rope.quaternion=Quaternion(Vector3.UP,(b-a).normalized())
			var mat:=StandardMaterial3D.new()
			mat.albedo_color=Color(.25,.15,.07)
			rope.material_override=mat
			rope.set_meta("build_stage",4)
			root.add_child(rope)
		for i in range(1,18):
			ShipDeck._box(nest,a.lerp(b,float(i)/18.0),Vector3(.06,.06,.52))
	mi=ShipDeck._mesh(root,nest,material)
	mi.set_meta("build_stage",4)
	return root

static func _deck_y(z:float)->float:
	if z < -4.1:return lerpf(5.95,7.15,clampf((-z-4.1)/5.9,0,1))
	if z > 6.1:return lerpf(ShipDeck.MAIN,4.95,clampf((z-6.1)/.9,0,1))
	return ShipDeck.MAIN

static func _width(z:float,kind_:String)->float:
	# Measured from the new asset hulls at main/quarterdeck height.
	var widths:=[2.15,2.25,2.85,3.0,3.0,2.8,3.2,3.25,3.3,3.35,3.4,3.45,3.45,3.45,3.45,3.4,3.25,3.05,2.85,2.1,1.0] if kind_==START else [2.4,2.6,2.8,3.0,3.1,3.15,3.4,3.4,3.45,3.45,3.4,3.4,3.4,3.4,3.3,3.1,2.9,2.4,1.75,1.05,.35]
	var t:=clampf(z+10.0,0.0,19.999)
	return lerpf(widths[floori(t)],widths[floori(t)+1],fposmod(t,1.0))

static func show_stage(root:Node3D,stage:int,ghost:Material)->void:
	if not is_instance_valid(root):return
	root.set_meta("stage",stage)
	for mi:MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
		var required:int=mi.get_meta("build_stage",3)
		mi.visible=stage>=required-1 or required==2
		if mi.visible:
			# Preserve original custom canvas material when built.
			if not mi.has_meta("build_material"):mi.set_meta("build_material",[mi.material_override])
			mi.material_override=ghost if stage<required else mi.get_meta("build_material")[0]
			mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if stage<required else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

static func trim(root: Node3D, reef: float, furl: float) -> void:
	if not is_instance_valid(root):return
	var stage:int=root.get_meta("stage",5)
	var amount:=clampf(maxf(reef,furl),0.0,1.0)
	for mi: MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
		if mi.has_meta("rolled_canvas"):
			mi.visible=stage>=4 and amount>=.90
			continue
		if not mi.has_meta("sail_rest"):continue
		var rest:Transform3D=mi.get_meta("sail_rest")
		var top:float=mi.get_meta("sail_top")
		var f:=lerpf(1.0,.10,amount)
		mi.transform=rest.scaled_local(Vector3(1,f,1))
		mi.position=rest.origin+rest.basis.y*top*(1.0-f)
		mi.visible=stage>=4 and (not mi.has_meta("open_canvas") or amount<.90)
