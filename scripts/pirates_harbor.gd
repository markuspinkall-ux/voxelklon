class_name PiratesHarbor
## Original tavern, assembled from the game's actual house and pier pieces.
const SAFE_RADIUS := 112.0
const DRINKS := {"beer":[2,"+20 Durst · +5 Hunger · 2 s leichter Rausch"],"wine":[3,"+12 Durst · 4 s mittlerer Rausch"],"rum":[4,"+10 Durst · 6 s starker Rausch"]}
const WIDTH := 21.0
const DEPTH := 15.0
const TABLES := [Vector2(-6.0,3.8),Vector2(-6.0,-.8),Vector2(5.8,3.8),Vector2(5.8,-1.0)]
const POKER := Vector2(0,-2.5)
const SEATS := [Vector2(0,1.30),Vector2(1.42,0),Vector2(0,-1.30),Vector2(-1.42,0)]
static var _wood:StandardMaterial3D
static var _dark:StandardMaterial3D
static var _green:StandardMaterial3D
static var _brass:StandardMaterial3D

static func _material(color:Color,wood:bool=false)->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=color
	m.roughness=.84
	if wood:
		m.albedo_texture=load("res://textures/ship_deck.jpg")
		m.uv1_triplanar=true
		m.uv1_scale=Vector3.ONE*.65
	return m

static func _materials()->void:
	if _wood!=null:return
	_wood=_material(Color(.88,.70,.47),true)
	_dark=_material(Color(.48,.32,.20),true)
	_green=_material(Color("#175c43"))
	_brass=_material(Color("#d8a34c"))

static func _solid(parent:Node3D,p:Vector3,s:Vector3,yaw:float=0.0)->void:
	var body:=StaticBody3D.new()
	body.position=p
	body.rotation.y=yaw
	body.collision_layer=Catalog.L_STRUCT
	body.collision_mask=0
	var c:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=s
	c.shape=shape
	body.add_child(c)
	parent.add_child(body)

static func _box(parent:Node3D,p:Vector3,s:Vector3,m:Material,visual:bool,solid:bool=false,yaw:float=0.0)->void:
	if visual:
		var mesh:=MeshInstance3D.new()
		var b:=BoxMesh.new()
		b.size=s
		b.material=m
		mesh.mesh=b
		mesh.position=p
		mesh.rotation.y=yaw
		parent.add_child(mesh)
	if solid:_solid(parent,p,s,yaw)

static func _asset(parent:Node3D,id:String,p:Vector3,visual:bool,yaw:float=0.0,scale_:Vector3=Vector3.ONE)->void:
	if not visual:return
	var part:=Catalog.scene(id)
	part.position=p
	part.rotation.y=yaw
	part.scale=scale_
	if id=="tavern_glasses":
		var glass:=StandardMaterial3D.new()
		glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.albedo_color=Color(.72,.86,.88,.29)
		glass.roughness=.08
		for m in part.find_children("*","MeshInstance3D",true,false):m.material_override=glass
	if id=="tavern_torch":
		var iron:=StandardMaterial3D.new()
		iron.albedo_color=Color("#554030")
		iron.metallic=.63
		iron.roughness=.62
		for m in part.find_children("*","MeshInstance3D",true,false):m.material_override=iron
	parent.add_child(part)

static func _piece(parent:Node3D,type:String,p:Vector3,visual:bool,yaw:float=0.0,scale_:Vector3=Vector3.ONE)->void:
	_asset(parent,Catalog.THINGS[type].model,p,visual,yaw,scale_)
	for c in Catalog.THINGS[type].get("col",[]):
		var d:Vector3=c[0]*scale_
		# Doorways are open in the neutral tavern.
		if type=="h_doorway" and absf(d.x)<.1 and d.y<1.6:continue
		_solid(parent,p+d.rotated(Vector3.UP,yaw),c[1]*scale_,yaw)

static func _label(parent:Node3D,caption:String,p:Vector3,sz:float,visual:bool)->void:
	if not visual:return
	var l:=Label3D.new()
	l.text=caption
	l.position=p
	l.font_size=96
	l.pixel_size=sz/96.0
	l.modulate=Color("#f5d69c")
	l.outline_size=8
	l.outline_modulate=Color("#3a2515")
	l.no_depth_test=false
	parent.add_child(l)

static func _lantern(parent:Node3D,p:Vector3,visual:bool)->void:
	if not visual:return
	# Original uploaded oil lamp, scaled and grounded for the hanging fixture.
	_asset(parent,"tavern_oil_lamp",p-Vector3.UP*.24,true)
	var lamp:=OmniLight3D.new()
	lamp.position=p
	lamp.light_color=Color("#ffb861")
	lamp.light_energy=2.2
	lamp.omni_range=7.6
	lamp.shadow_enabled=false
	parent.add_child(lamp)

static func _chair(parent:Node3D,p:Vector3,yaw:float,visual:bool)->void:
	_asset(parent,"tavern_chair",p,visual,yaw)
	_solid(parent,p+Vector3.UP*.43,Vector3(.50,.12,.58),yaw)

static func _table(parent:Node3D,p:Vector3,poker:bool,visual:bool)->void:
	_asset(parent,"tavern_table",p,visual,PI/2,Vector3(1.38,1.0,1.09 if poker else .93))
	_solid(parent,p+Vector3.UP*.87,Vector3(1.92 if poker else 1.65,.14,1.48))
	for seat in SEATS:
		var point:=p+Vector3(seat.x,0,seat.y)
		# The imported chair faces +Z (its backrest is on -Z).
		# Aim the seat towards the centre and the backrest away from it.
		_chair(parent,point,atan2(-seat.x,-seat.y),visual)
	if poker:
		_box(parent,p+Vector3.UP*.95,Vector3(1.80,.025,1.38),_green,visual)
		for j in 5:
			var card:=_material(Color("#e8d8b8"))
			_box(parent,p+Vector3((j-2)*.22,.976,0),Vector3(.17,.012,.27),card,visual)
		for k in 4:
			_box(parent,p+Vector3(-.72+k*.13,.99,.43),Vector3(.1,.06,.10),_brass,visual)
	else:
		_asset(parent,"tavern_glasses",p+Vector3(-.21,.95,.1),visual)
		_asset(parent,"tavern_wine",p+Vector3(.41,.95,-.2),visual,1.2)

static var floor_material:StandardMaterial3D
static func floor_surface(parent:Node3D)->void:
	if floor_material==null:
		floor_material=StandardMaterial3D.new()
		floor_material.albedo_texture=load("res://textures/tavern_floor.webp")
		floor_material.roughness=.88
	var m:=MeshInstance3D.new()
	var plane:=PlaneMesh.new()
	plane.size=Vector2(3.0,3.0)
	plane.material=floor_material
	m.mesh=plane
	m.position.y=.109
	parent.add_child(m)

static func _wall_torch(parent:Node3D,visual:bool)->void:
	if not visual:return
	_asset(parent,"tavern_torch",Vector3.ZERO,true)
	var flame:=MeshInstance3D.new()
	var mesh:=SphereMesh.new()
	mesh.radius=.058
	mesh.height=.22
	var m:=StandardMaterial3D.new()
	m.albedo_color=Color("#ffb63c")
	m.emission_enabled=true
	m.emission=Color("#ff6b0d")
	m.emission_energy_multiplier=1.8
	mesh.material=m
	flame.mesh=mesh
	flame.position=Vector3(0,.68,.09)
	parent.add_child(flame)
	var l:=OmniLight3D.new()
	l.position=flame.position
	l.light_color=Color("#ffb45c")
	l.light_energy=2.2
	l.omni_range=7.8
	parent.add_child(l)

static func seat_local(table:int,seat:int)->Vector3:
	var t:Vector2=POKER if table==4 else TABLES[table]
	var s:Vector2=SEATS[seat]
	return Vector3(t.x+s.x,.64,t.y+s.y)

static func bar(t:Terrain,visual:bool)->Node3D:
	_materials()
	var root:=Node3D.new()
	root.name="PiratesBar"
	root.position.y=3.12
	for x in [-9.7,-4.5,4.5,9.7]:
		_box(root,Vector3(x,1.4,10.25),Vector3(.22,2.8,.22),_dark,visual,true)
		_lantern(root,Vector3(x,2.65,7.91),visual)
	# Canopy and low veranda rails, central entrance remains wide open.
	for s in [-1,1]:
		for x in [5.1,8.5]:
			_box(root,Vector3(s*x,.88,10.35),Vector3(3.0,.14,.15),_dark,visual,true)
		_asset(root,"flotsam#barrel",Vector3(s*8.6,.12,8.8),visual)
	# Beams across the room below the open roof.
	for x in [-7.5,-2.5,2.5,7.5]:
		_box(root,Vector3(x,5.0,0),Vector3(.26,.26,15),_dark,visual)
	t.add_child(root)
	return root

## Native build objects, created once by the server and persisted in the island save.
## Each record has an independent root so an administrator can selectively renovate.
static func structure(t:Terrain)->Array:
	var out:=[]
	var center:=Vector3(t.mid.x,3.12,t.mid.y)
	var put:=func(type:String,p:Vector3,yaw:float=0.0,scale_:Vector3=Vector3.ONE):
		out.append([type,center+p,yaw,scale_])
	for x in range(-3,4):
		for z in range(-2,3):
			put.call("h_floor",Vector3(x*3,0,z*3))
		put.call("h_floor",Vector3(x*3,0,9))
	for side in [-1,1]:
		for i in range(-3,4):
			for level in 2:
				if side==1 and level==0 and abs(i)<=1:
					if i!=0:put.call("h_doorway",Vector3(i*3,.1,side*7.5))
				else:
					var kind:="h_window" if abs(i)%2==1 or (level==1 and i==0 and side==-1) else "h_wall"
					put.call(kind,Vector3(i*3,.1+level*2.6,side*7.5))
		for j in range(-2,3):
			for level in 2:
				put.call("h_window" if j%2==0 else "h_wall",Vector3(side*10.5,.1+level*2.6,j*3),PI/2)
	for x in range(-3,4):
		for side in [-1,1]:
			for row in 2:
				put.call("h_roof",Vector3(x*3,5.3+row*2.1,side*(5.625-row*3.75)),0.0 if side==1 else PI,Vector3(1,1,1.25))
		put.call("h_roof",Vector3(x*3,2.72,9.1),0.0,Vector3(1,.32,.88))
	for side in [-1,1]:
		for k in [-1,1]:
			put.call("h_gable",Vector3(side*10.5,5.3,k*5.625),-PI/2 if k==1 else PI/2,Vector3(1.25,1,1))
			put.call("h_wall",Vector3(side*10.5,5.3,k*1.875),PI/2,Vector3(1.25,2.1/2.6,1))
			put.call("h_gable",Vector3(side*10.5,7.4,k*1.875),-PI/2 if k==1 else PI/2,Vector3(1.25,1,1))
	for a in [PI*.5,PI*.09,PI*.91]:
		var shore:=t.coast_at(a,-4.0)
		var heading:float=PI/2-a
		for i in 10:
			var p:=shore+Vector3(cos(a),0,sin(a))*float(i*3)
			p.y=Building.PIER_Y
			out.append(["h_pier",p,heading,Vector3.ONE])
			if i==9:
				for side in [-1,1]:
					out.append(["h_pier",p+Vector3(side*3,0,0).rotated(Vector3.UP,heading),heading,Vector3.ONE])
	return out

## Keep the front plaza, access routes and building footprint free of vegetation.
static func clear_path(p:Vector2)->bool:
	if absf(p.x)<14.0 and p.y>-10.0 and p.y<15.0:return true
	for a in [PI*.5,PI*.09,PI*.91]:
		var d:=Vector2.from_angle(a)
		if p.dot(d)>9.0 and absf(p.cross(d))<3.2:return true
	return false

static func build(t:Terrain,visual:bool)->void:
	# The shell and docks are native Things, only furniture remains in this scene.
	bar(t,visual)

# Placeable and removable furniture groups. A table includes its four chairs.
const FURNITURE := ["bar_table","bar_poker","bar_counter","bar_stool","bar_shelf","bar_lantern","bar_sign","bar_barrel","bar_crate","bar_wall_torch","bar_side_table","bar_chandelier","bar_carpet","bar_cue"]
const FURNITURE_NAMES := ["Tisch mit 4 Stühlen","Pokertisch mit 4 Stühlen","Bartheke","Barhocker","Flaschenregal","Laterne","Pirates Bar Schild","Fass","Kiste","Wandfackel","Beistelltisch","Kronleuchter","Teppich","Billardqueue"]
static func definition(kind:String)->Dictionary:
	return {"kind":"harbor_furniture","name":FURNITURE_NAMES[FURNITURE.find(kind)]}

static func furniture_records(t:Terrain)->Array:
	var center:=Vector3(t.mid.x,3.22,t.mid.y)
	var out:=[]
	for i in TABLES.size():
		var p:Vector2=TABLES[i]
		out.append(["bar_table",center+Vector3(p.x,0,p.y),0.0,{"slot":i}])
	out.append(["bar_poker",center+Vector3(POKER.x,0,POKER.y),0.0,{"slot":4}])
	out.append(["bar_counter",center+Vector3(0,-.10,-5.45),0.0,{}])
	for y in [1.35,2.08,2.8]:
		out.append(["bar_shelf",center+Vector3(0,y-.1,-7.12),0.0,{}])
	for x in [-8.65,8.65]:
		for z in [-5.5,-4.6]:
			out.append(["bar_barrel",center+Vector3(x,.02,z),0.0,{}])
		out.append(["bar_crate",center+Vector3(x,.02,-6.8),0.0,{}])
	for x in [-6.0,0.0,6.0]:
		for z in [-3.6,3.2]:
			out.append(["bar_lantern",center+Vector3(x,3.6,z),0.0,{}])
	out.append(["bar_sign",center+Vector3(0,4.17,7.68),0.0,{}])
	return out

static func torch_records(t:Terrain)->Array:
	var center:=Vector3(t.mid.x,3.22,t.mid.y)
	var out:=[]
	for side in [-1,1]:
		for z in [-6.0,-1.5,3.0,6.0]:
			out.append(["bar_wall_torch",center+Vector3(side*10.25,1.8,z),-side*PI/2,{}])
	for x in [-7.5,7.5]:
		out.append(["bar_wall_torch",center+Vector3(x,1.8,-7.3),0.0,{}])
	return out

# Furnishings on their own persistent records, so existing admin renovations stay intact.
static func decor_records(t:Terrain)->Array:
	var center:=Vector3(t.mid.x,3.22,t.mid.y)
	var out:=[]
	for side in [-1,1]:
		out.append(["bar_side_table",center+Vector3(side*9.65,0,4.9),-side*PI/2,{}])
		out.append(["bar_chandelier",center+Vector3(side*2.5,4.8,0),0.0,{}])
	out.append(["bar_carpet",center+Vector3(0,.025,3.8),0.0,{}])
	out.append(["bar_cue",center+Vector3(10.30,1.05,6.6),0.0,{}])
	return out

static func furniture(kind:String,visual:bool)->Node3D:
	_materials()
	var root:=Node3D.new()
	match kind:
		"bar_table","bar_poker":
			_table(root,Vector3.ZERO,kind=="bar_poker",visual)
			if kind=="bar_poker":
				_box(root,Vector3(0,3.14,0),Vector3(3.3,.8,.16),_dark,visual)
				_label(root,"POKER",Vector3(0,3.14,.11),.47,visual)
		"bar_counter":
			# The supplied bar includes built-in stools and a canopy. Three modules fill the former counter.
			for x in [-4.7,0.0,4.7]:
				_asset(root,"tavern_counter",Vector3(x,0,0),visual,-PI/2,Vector3.ONE*2.0)
			_solid(root,Vector3(0,.51,0),Vector3(14.1,1.02,.88))
			_asset(root,"tavern_keeper",Vector3(0,.1,-1.20),visual)
			for x in [-1.4,1.4]:
				_asset(root,"tavern_glasses",Vector3(x,1.07,.03),visual)
		"bar_stool":
			_chair(root,Vector3.ZERO,0,visual)
		"bar_wall_torch":
			_wall_torch(root,visual)
		"bar_side_table":
			_asset(root,"tavern_side_table",Vector3.ZERO,visual)
			_solid(root,Vector3(0,.525,0),Vector3(.71,1.05,.53))
		"bar_chandelier":
			_asset(root,"tavern_chandelier",Vector3.ZERO,visual)
			if visual:
				var light:=OmniLight3D.new()
				light.position.y=-1.05
				light.light_color=Color("#ffc27a")
				light.light_energy=1.6
				light.omni_range=7.0
				root.add_child(light)
		"bar_carpet":
			_asset(root,"tavern_carpet",Vector3.ZERO,visual)
		"bar_cue":
			_asset(root,"tavern_cue",Vector3.ZERO,visual)
		"bar_shelf":
			_box(root,Vector3.ZERO,Vector3(13.5,.13,.62),_wood,visual,true)
			for i in range(-7,8):
				var bottle: String = ["rum","tavern_wine","tavern_beer"][(i+9)%3]
				_asset(root,bottle,Vector3(i*.87,.12,.08),visual,i*.6,Vector3.ONE*.81 if bottle=="rum" else Vector3.ONE)
		"bar_lantern":
			_lantern(root,Vector3.ZERO,visual)
			# Suspension from the ceiling beams rather than floating lamps.
			if visual:
				for i in 8:
					var link:=MeshInstance3D.new()
					var ring:=TorusMesh.new()
					ring.inner_radius=.025
					ring.outer_radius=.047
					ring.rings=10
					ring.ring_segments=8
					ring.material=_dark
					link.mesh=ring
					link.rotation_degrees=Vector3(90,0 if i%2==0 else 90,0)
					link.position=Vector3(0,.27+i*.105,0)
					root.add_child(link)
			_solid(root,Vector3.ZERO,Vector3(.34,.48,.34))
		"bar_sign":
			_box(root,Vector3.ZERO,Vector3(8.7,1.42,.22),_dark,visual,true)
			_box(root,Vector3(0,.71,.16),Vector3(9.0,.12,.20),_brass,visual)
			_box(root,Vector3(0,-.71,.16),Vector3(9.0,.12,.20),_brass,visual)
			_label(root,"Pirates Bar",Vector3(0,0,.18),.85,visual)
			_label(root,"NEUTRALER HAFEN",Vector3(0,-1.05,.10),.24,visual)
		"bar_barrel","bar_crate":
			_asset(root,"flotsam#barrel" if kind=="bar_barrel" else "flotsam#crate",Vector3.ZERO,visual)
			_solid(root,Vector3(0,.4,0),Vector3(.7,.8,.7))
	return root
