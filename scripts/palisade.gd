class_name Palisade
extends RefCounted
## A 3 m module with pointed, individually textured logs. The gate uses
## exactly the same timber and posts; only its leaves move.
const TYPES := ["h_palisade","h_palisade_gate"]
const WIDTH := 3.0
const HEIGHT := 3.2
static var wood:StandardMaterial3D
static var iron:StandardMaterial3D
static var bark_mesh:CylinderMesh
static var tip_mesh:CylinderMesh

static func _materials()->void:
	if wood:return
	wood=StandardMaterial3D.new()
	wood.albedo_texture=load("res://textures/ship_mast.jpg")
	wood.normal_enabled=true
	wood.normal_texture=load("res://textures/ship_mast_n.jpg")
	wood.normal_scale=.95
	wood.roughness=.91
	wood.uv1_scale=Vector3(1.0,1.0,1.0)
	iron=StandardMaterial3D.new()
	iron.albedo_color=Color("#413d34")
	iron.roughness=.77
	iron.metallic=.55
	bark_mesh=CylinderMesh.new()
	bark_mesh.top_radius=.173
	bark_mesh.bottom_radius=.183
	bark_mesh.height=2.95
	bark_mesh.radial_segments=12
	bark_mesh.rings=1
	bark_mesh.material=wood
	tip_mesh=CylinderMesh.new()
	tip_mesh.top_radius=.008
	tip_mesh.bottom_radius=.173
	tip_mesh.height=.47
	tip_mesh.radial_segments=12
	tip_mesh.rings=1
	tip_mesh.material=wood

static func _mesh(root:Node3D,m:Mesh,p:Vector3,s:=Vector3.ONE)->MeshInstance3D:
	var n:=MeshInstance3D.new()
	n.mesh=m
	n.position=p
	n.scale=s
	root.add_child(n)
	return n

static func _box(root:Node3D,p:Vector3,s:Vector3,m:Material,roll:=0.0)->void:
	var b:=BoxMesh.new()
	b.size=s
	b.material=m
	_mesh(root,b,p).rotation.z=roll

static func _log(root:Node3D,x:float,z:float,i:int,scale_:=1.0)->void:
	var variation:=1.0+sin(float(i)*2.1)*.025
	var a:=_mesh(root,bark_mesh,Vector3(x,1.22*variation,z),Vector3(scale_,variation,scale_))
	a.rotation.y=float(i)*1.71
	var tip:=_mesh(root,tip_mesh,Vector3(x,2.93*variation,z),Vector3(scale_,variation,scale_))
	tip.rotation.y=a.rotation.y

static func model(type:String)->Node3D:
	_materials()
	var root:=Node3D.new()
	if type=="h_palisade":
		for i in 9:_log(root,-1.333+i*.333,0.0,i)
		for y in [.65,2.05]:
			_box(root,Vector3(0,y,-.235),Vector3(2.98,.2,.16),wood)
		for x in [-1.25,1.25]:
			_box(root,Vector3(x,1.35,-.32),Vector3(.16,2.6,.18),wood)
	else:
		for side in [-1,1]:
			_log(root,side*1.29,0,side+20,1.18)
			for y in [.66,2.12]:
				_box(root,Vector3(side*1.29,y,.0),Vector3(.46,.19,.46),iron)
			var leaf:=Node3D.new()
			leaf.name="Door" if side==-1 else "GateRight"
			leaf.position=Vector3(side*1.08,0,0)
			root.add_child(leaf)
			for i in 4:
				# Hinges are attached to the outer posts, not the middle.
				var x:float=-side*(.14+i*.264)
				var log_scale:=.75
				_log(leaf,x,0,i+side*7,log_scale)
			for y in [.65,2.05]:
				_box(leaf,Vector3(-side*.53,y,-.205),Vector3(1.04,.17,.13),wood)
				_box(leaf,Vector3(-side*.12,y,.17),Vector3(.27,.12,.08),iron)
			_box(leaf,Vector3(-side*.54,1.35,-.265),Vector3(.13,1.53,.1),wood,-side*.61)
			_box(leaf,Vector3(-side*.94,1.35,.20),Vector3(.12,.10,.13),iron)
	return root

static func ground(game:Game,p:Vector3,yaw:float)->Vector2:
	var high:float=-INF
	var low:float=INF
	for x in [-1.42,-.75,0,.75,1.42]:
		var q:=p+Vector3(x,0,0).rotated(Vector3.UP,yaw)
		var h:=game.height(q.x,q.z)
		high=maxf(high,h)
		low=minf(low,h)
	return Vector2(low,high)

static func aim(game:Game,type:String,from:Vector3,dir:Vector3,hit:Vector3,yaw:float)->Dictionary:
	# Snap to either end of a neighbouring panel, both straight and around corners.
	var pos:=hit
	var best:=1.45
	var face:=yaw
	for t in game.things.values():
		if not t.type in TYPES or t.position.distance_to(from)>12.0:continue
		for side in [-1,1]:
			var end:Vector3=t.position+Vector3(side*1.5,0,0).rotated(Vector3.UP,t.rotation.y)
			for bend in [0.0,PI/2,-PI/2]:
				var angle:float=t.rotation.y+bend
				for sign_ in ( [side] if bend==0.0 else [-1,1] ):
					var q:=end+Vector3(sign_*1.5,0,0).rotated(Vector3.UP,angle)
					q.y=ground(game,q,angle).y
					var mid:=q+Vector3.UP*1.45
					var along:float=(mid-from).dot(dir)
					if along<.5 or along>8.5:continue
					var score:=from.distance_to(mid)*.045+(from+dir*along).distance_to(mid)+absf(sin(angle-yaw))*.22
					if score<best and check(game,q,angle)=="":
						best=score
						pos=q
						face=angle
	pos.y=ground(game,pos,face).y
	return {"pos":pos,"yaw":face,"parent":0}

static func _poly(p:Vector3,yaw:float)->PackedVector2Array:
	var out:=PackedVector2Array()
	for q in [Vector2(-1.48,-.17),Vector2(1.48,-.17),Vector2(1.48,.17),Vector2(-1.48,.17)]:
		out.append(Vector2(p.x,p.z)+q.rotated(-yaw))
	return out

static func check(game:Game,p:Vector3,yaw:float)->String:
	var g:=ground(game,p,yaw)
	if g.x<Terrain.WATER+.2:return "Die Palisade braucht trockenes Land."
	if g.y-g.x>.40 or absf(p.y-g.y)>.16:return "Hier ist das Gelände zu uneben."
	for t in game.things.values():
		if absf(t.position.y-p.y)>3.0 or t.position.distance_to(p)>5.0:continue
		if t.type in TYPES:
			for poly in Geometry2D.intersect_polygons(_poly(p,yaw),_poly(t.position,t.rotation.y)):
				if absf(Fit.area(poly))>.04:return "Hier steht schon eine Palisade."
		elif t.def.kind in ["node","spring","chest","box","fire","desk","furnace","navy_build"] and not t.def.has("soft"):
			var q:Vector3=(t.position-p).rotated(Vector3.UP,-yaw)
			if absf(q.x)<1.70 and absf(q.z)<.65:return "%s steht im Weg."%t.def.name
	return ""
