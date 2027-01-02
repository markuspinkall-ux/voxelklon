class_name Thing
extends StaticBody3D
## Alles, was auf der Insel liegt, wächst, brennt oder gebaut wird.

var game: Game
var id := 0
var type := ""
var def := {}
var pot_buoy:MeshInstance3D
var pot_rope:MeshInstance3D
var trap_contacts := {} # transient cooldowns per creature / player
var hp := 0.0        # bei Fundstücken die Anzahl
var parent_id := 0
var crew := 0        # Bündnis, dem es gehört. 0: niemandem
var sill := false    # Wand auf einer Wand: eine Leiste schliesst die Fuge dazwischen
var data = null      # Tür: offen. Feuer: [Gegenstand, Restzeit] je Stück. Tisch: Blaupause liegt aus. Schiff: Bauabschnitt und Material. Truhe: Uhrzeit beim Öffnen. Hängematte: Länge und Wände. Boot: wer darin sitzt. Passstück am Haus: Umriss, siehe Fit
var model: Node3D
var gate_right:Node3D
var gate_open_shapes:Array[CollisionShape3D]=[]
var door: Node3D
var door_shape: CollisionShape3D
var lid: Node3D
var level := 0.0      # Höhe ohne Seegang. position.y und die Neigung enthalten bei Schiff, Boot und Treibgut die Wellen, siehe Waves
var afloat := false   # Fundstück, das auf offener See treibt
var net_pos := Vector3.ZERO   # Boot: Ort und Richtung vom Server
var net_yaw := 0.0
var net_speed := 0.0          # Einmaster: Fahrt und Ruder
var net_turn := 0.0
var heard := 0.0              # Zeit seit der letzten Meldung
var heard_at := 0             # Server: wann sie kam
var spray := []
var reef := 0.0               # aufgeholte Segel, unten und oben
var furl := 0.0
var cloth: ShaderMaterial
var wheel: Node3D             # animated original steering wheel
var inside: Node3D            # Einrichtung des Einmasters
var hook: Node3D              # sein Anker und das Seil daran
var line: MeshInstance3D
var surge: Breaker            # Brecher und Gischt
var sunk := 0.0               # wie weit der Anker unten ist
var roll := 0.0
var drown := 0.0              # seit wann das Schiff sinkt
var shake := 0.0
var crabs := []      # Feuer: [Modell, Restzeit, Gegenstand]
var light: OmniLight3D
var ghost_mat: StandardMaterial3D
static var faint_mat: ShaderMaterial
static var wheel_mesh: ArrayMesh
static var deck_without_wheel: ArrayMesh
static var wheel_center: Vector3

func trap_hit(at:Vector3,target:Vector2i,now:float)->bool:
	if type!="spike_trap" or position.distance_squared_to(at)>9.0:return false
	var q:=to_local(at)
	if absf(q.x)>1.08 or absf(q.z)>1.005 or q.y<-.4 or q.y>1.45:return false
	if now<float(trap_contacts.get(target,-1e9)):return false
	trap_contacts[target]=now+Catalog.TRAP_COOLDOWN
	return true

func setup(d: Array, visual: bool) -> void:
	id = d[0]
	type = d[1]
	def = Catalog.thing(type)
	position = d[2]
	rotation.y = d[3]
	level = position.y
	net_pos = position
	net_yaw = d[3]
	hp = d[4]
	parent_id = d[5]
	crew = d[7]
	name = "T%d" % id
	collision_mask = 0
	if def.kind=="test_build":
		collision_layer=Catalog.L_STRUCT
		data=d[6]
		_shape(TestBuild.collision(type),Vector3.ZERO)
		if visual:
			model=TestBuild.model(type)
			add_child(model)
		return
	if def.kind=="harbor_furniture":
		collision_layer=0
		data=d[6]
		model=PiratesHarbor.furniture(type,visual)
		add_child(model)
		if visual:_admin_pick_model()
		return
	if def.kind=="navy_build":
		collision_layer=0
		data=d[6]
		model=NavyOutpost.model(type,visual,float(data.get("width",6.0)))
		add_child(model)
		return
	match def.kind:
		"pickup":
			collision_layer = Catalog.L_PICKUP
			afloat = position.y < Terrain.WATER - 1.0 and Waves.open(position.x, position.z) > 0.0
			if Catalog.LONG.has(def.item):   # greifbar über die ganze Länge
				var bar := BoxShape3D.new()
				bar.size = Vector3(0.6, 0.6, Catalog.LONG[def.item] + 0.3)
				_shape(bar, Vector3.ZERO).transform = _lie()
			else:
				var s := SphereShape3D.new()
				s.radius = 0.35
				_shape(s, Vector3(0, 0.15, 0))
		"hammock", "trap", "crab_pot":   # man stösst nicht dagegen
			collision_layer = Catalog.L_PICKUP
		"build":
			collision_layer = Catalog.L_STRUCT
		_:
			collision_layer = Catalog.L_PICKUP if def.has("soft") else Catalog.L_PROP
	if type == "mine":
		_shape(Mine.collision(), Vector3.ZERO)
	var fit: PackedVector2Array = d[6].fit if def.kind == "build" and d[6] is Dictionary and d[6].has("fit") else PackedVector2Array()
	if not fit.is_empty():
		var body := ConvexPolygonShape3D.new()
		body.points = Fit.solid(type, fit)
		_shape(body, Vector3.ZERO)
	if fit.is_empty() and def.get("slot", "") == "wall" and game:
		var below: Thing = game.things.get(parent_id)
		sill = below != null and below.def.get("slot", "") == "wall"
	if sill:
		var bar := BoxShape3D.new()
		bar.size = Vector3(3, 0.12, 0.2)
		_shape(bar, Vector3(0, -0.05, 0))
	var harbor_scale:Vector3=d[6].get("harbor_scale",Vector3.ONE) if d[6] is Dictionary and def.kind=="build" else Vector3.ONE
	for c in (def.get("col", []) if fit.is_empty() else []):
		var b := BoxShape3D.new()
		b.size = c[1]*harbor_scale
		door_shape = _shape(b, c[0]*harbor_scale)
	if type=="h_palisade_gate":
		for side in [-1,1]:
			var wing:=BoxShape3D.new()
			wing.size=Vector3(.34,2.95,1.08)
			var col:=_shape(wing,Vector3(side*1.17,1.35,-.52))
			col.disabled=true
			gate_open_shapes.append(col)
	if type == "h_pier":
		for x in [-1.4,1.4]:
			for z in [-1.4,1.4]:
				var post := BoxShape3D.new()
				post.size = Vector3(.20,4.8,.20)
				_shape(post,Vector3(x,-2.4,z))
	for k in ["hull", "hull_z"]:
		if def.has(k) and fit.is_empty():
			var v := ConvexPolygonShape3D.new()
			var pts := PackedVector3Array()
			for p in def[k]:
				pts.append(p*harbor_scale)
				pts.append(p * harbor_scale * (Vector3(-1, 1, 1) if k == "hull" else Vector3(1, 1, -1)))
			v.points = pts
			_shape(v, Vector3.ZERO)
	if type=="crab_pot":
		var buoy_shape:=SphereShape3D.new()
		buoy_shape.radius=.30
		_shape(buoy_shape,Vector3(0,Terrain.WATER-position.y+.13,0))
	if visual:
		_visual(fit)
		if model and def.kind=="build":model.scale *= harbor_scale
		if def.kind=="deco" and def.get("col",[]).is_empty():_admin_pick_model()
	if type in Palisade.TYPES and d[6] is Dictionary:
		var faces:PackedVector3Array=d[6].get("earth_fill",PackedVector3Array())
		if not faces.is_empty():
			var fill:=ConcavePolygonShape3D.new()
			fill.set_faces(faces)
			fill.backface_collision=true
			_shape(fill,Vector3.ZERO)
			if visual:add_child(Palisade.foundation_model(faces))
	set_data(d[6])

# Pickable only by the admin ray; decoration stays non-solid for walking.
func _admin_pick_model() -> void:
	var area:=Area3D.new()
	area.collision_layer=Catalog.L_ADMIN_PICK
	area.collision_mask=0
	area.monitoring=false
	area.monitorable=false
	var bounds:=AABB()
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		var tr:=Transform3D.IDENTITY
		var n:Node3D=mesh
		while n!=self:
			tr=n.transform*tr
			n=n.get_parent()
		var b:AABB=tr*mesh.get_aabb()
		bounds=b if bounds.size==Vector3.ZERO else bounds.merge(b)
	if bounds.size==Vector3.ZERO:
		area.free()
		return
	var shape:=BoxShape3D.new()
	shape.size=bounds.size.max(Vector3(.15,.15,.15))
	var col:=CollisionShape3D.new()
	col.shape=shape
	col.position=bounds.get_center()
	area.add_child(col)
	add_child(area)

func _shape(s: Shape3D, p: Vector3) -> CollisionShape3D:
	var c := CollisionShape3D.new()
	c.shape = s
	c.position = p
	add_child(c)
	return c

func _slope() -> Vector3:
	return Vector3(game.height(position.x - 0.5, position.z) - game.height(position.x + 0.5, position.z), 1.0, game.height(position.x, position.z - 0.5) - game.height(position.x, position.z + 0.5))

## Lage eines langen Fundstücks: am Hang geneigt, im Haus flach
func _lie() -> Transform3D:
	var up := Vector3.UP
	if game and absf(position.y - game.height(position.x, position.z)) < 0.3:
		up = _slope() * Basis(Vector3.UP, rotation.y)
	return Transform3D(Basis(Quaternion(Vector3.UP, up.normalized())), Vector3(0, 0.1, 0))

static func make_model(t: String) -> Node3D:
	var d := Catalog.thing(t)
	if t in Palisade.TYPES:return Palisade.model(t)
	if t==Crate.BRINE:
		return Crate.brine_model()
	if t==Crate.STOVE:return Crate.stove_model()
	if d.kind == "pickup":
		return Catalog.item_model(d.item)
	if d.has("clay"):
		return Stonework.clay(d)
	if d.has("hole"):
		return Stonework.model(d.hole, d.get("top", Catalog.WALL_H))
	if t == "mine":
		return Mine.model()
	if t == "spring":
		return Spring.model()
	if t == "powder":
		return Mine.rock(Color(0.42, 0.41, 0.44))
	var m := Catalog.scene(d.model)
	if t == "ship":
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			mi.scale *= ShipDeck.SIZE
	if t == "h_pier":
		var legs := Catalog.scene("house#h_stilts")
		legs.scale.y = 2.0
		m.add_child(legs)
	if t == "h_doorway":
		m.add_child(_leaf())
	return m

## The Wheel material includes the stationary wooden stand and axle.
## The rotor occupies its own narrow Z slab in the original ship.glb.
static func steering_wheel(ship: Node3D) -> Node3D:
	var deck := ship.find_child("deck",true,false) as MeshInstance3D
	if deck == null or deck.mesh == null or deck.mesh.get_surface_count()!=2:
		return null
	if wheel_mesh == null:
		var source := deck.mesh
		var candidate := -1
		for i in source.get_surface_count():
			var points: PackedVector3Array = source.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			if points.is_empty():
				continue
			var bounds := AABB(points[0],Vector3.ZERO)
			for p in points:
				bounds = bounds.expand(p)
			if bounds.size.x<1.0 and bounds.size.y<1.0 and bounds.size.z<.3 and bounds.get_center().z< -2.0:
				candidate = i
		if candidate<0:
			return null
		var arrays := source.surface_get_arrays(candidate)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var rotor := PackedInt32Array()
		var stand := PackedInt32Array()
		for i in range(0,indices.size(),3):
			var tri := indices.slice(i,i+3)
			var turns := true
			for v in tri:
				if points[v].z < -2.36 or points[v].z > -2.30:
					turns = false
			if turns:
				rotor.append_array(tri)
			else:
				stand.append_array(tri)
		if rotor.is_empty() or stand.is_empty():
			return null # do not accidentally animate the entire stand on changed assets
		var bounds := AABB(points[rotor[0]], Vector3.ZERO)
		for v in rotor:
			bounds = bounds.expand(points[v])
		wheel_center = bounds.get_center()
		wheel_mesh = ArrayMesh.new()
		wheel_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,_wheel_subset(arrays,rotor))
		wheel_mesh.surface_set_material(0,source.surface_get_material(candidate))
		deck_without_wheel = ArrayMesh.new()
		for i in source.get_surface_count():
			var kept := _wheel_subset(arrays,stand) if i==candidate else source.surface_get_arrays(i)
			deck_without_wheel.add_surface_from_arrays(source.surface_get_primitive_type(i),kept)
			deck_without_wheel.surface_set_material(deck_without_wheel.get_surface_count()-1,source.surface_get_material(i))
	deck.mesh = deck_without_wheel
	var pivot := Node3D.new()
	pivot.name = "SteeringWheel"
	pivot.position = wheel_center
	deck.add_child(pivot)
	var part := MeshInstance3D.new()
	part.name = "WheelMesh"
	part.mesh = wheel_mesh
	part.position = -wheel_center
	pivot.add_child(part)
	return pivot

static func _wheel_subset(arrays: Array, indices: PackedInt32Array) -> Array:
	var result := arrays.duplicate()
	var remap := {}
	var idx := PackedInt32Array()
	for v in indices:
		if not remap.has(v):
			remap[v] = remap.size()
		idx.append(remap[v])
	var count: int = arrays[Mesh.ARRAY_VERTEX].size()
	for a in arrays.size():
		if a == Mesh.ARRAY_INDEX or arrays[a] == null:
			continue
		var stride: int = arrays[a].size() / count
		var kept = arrays[a].slice(0,0)
		kept.resize(remap.size()*stride)
		for v in remap:
			for k in stride:
				kept[remap[v]*stride+k] = arrays[a][v*stride+k]
		result[a] = kept
	result[Mesh.ARRAY_INDEX] = idx
	return result

## Türblatt, dreht sich um die linke Kante
static func _leaf() -> Node3D:
	var hinge := Node3D.new()
	hinge.name = "Door"
	hinge.position = Vector3(-0.62, 0.02, 0)
	hinge.add_child(Catalog.scene("house#Door"))
	return hinge

func _visual(fit: PackedVector2Array) -> void:
	model = make_model(type) if fit.is_empty() else Fit.model(type, fit)
	if sill:
		var bar := Fit.model("h_clay_fill" if def.has("clay") else "h_wall", Fit.rect(Rect2(-1.5, 2.48, 3, 0.12)))
		bar.position.y = -2.59
		model.add_child(bar)
	add_child(model)
	if type=="crab_pot":
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color(.38,.86,.75)
		mat.emission_enabled=true
		mat.emission=Color(.16,.68,.48)
		mat.emission_energy_multiplier=.85
		var ball:=SphereMesh.new()
		ball.radius=.23
		ball.height=.46
		pot_buoy=MeshInstance3D.new()
		pot_buoy.mesh=ball
		pot_buoy.material_override=mat
		pot_buoy.position.y=Terrain.WATER-position.y+.13
		add_child(pot_buoy)
		var cord:=CylinderMesh.new()
		cord.top_radius=.015
		cord.bottom_radius=.015
		cord.height=maxf(.1,pot_buoy.position.y-.4)
		var rope_mat:=StandardMaterial3D.new()
		rope_mat.albedo_color=Color(.5,.36,.19)
		pot_rope=MeshInstance3D.new()
		pot_rope.mesh=cord
		pot_rope.material_override=rope_mat
		pot_rope.position.y=.4+cord.height*.5
		add_child(pot_rope)
	if def.kind == "pickup" and Catalog.LONG.has(def.item):
		var size: float = Catalog.LONG[def.item]
		model.transform = _lie() * Transform3D(Basis(Vector3.RIGHT, PI / 2).scaled(model.scale), Vector3(0, 0, -size / 2))
		if def.item == "harpoon":   # ihr Modell liegt schon, sie kippt nur auf die Seite
			model.transform = _lie() * Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0, 0.06, 0.17))
	if def.kind == "node":
		var rng := RandomNumberGenerator.new()
		rng.seed = id
		model.scale = Vector3.ONE if type=="abandoned_house" else Vector3.ONE * rng.randf_range(0.85, 1.15)
		var far := 160.0 if type != "tuft" else 70.0
		if def.has("far"):
			var f := Catalog.scene(def.far)
			model.add_child(f)
			for mi in f.find_children("*", "GeometryInstance3D", true, false):
				mi.visibility_range_begin = 28.0
				mi.visibility_range_end = far
				mi.set_meta("far", true)
			far = 28.0
		for mi in model.find_children("*", "GeometryInstance3D", true, false):
			if not mi.has_meta("far"):
				mi.visibility_range_end = far
	elif def.has("lean"):   # schmiegt sich an den Hang
		if game:
			model.quaternion = Quaternion(Vector3.UP, (_slope() * Basis(Vector3.UP, rotation.y)).normalized())
	elif type == "h_floor":
		if game and game.neutral_at(position):PiratesHarbor.floor_surface(model)
		if game and fit.is_empty() and position.y - game.height(position.x, position.z) < 2.2:
			model.add_child(Catalog.scene("house#h_stilts"))
	elif def.kind == "fire":
		_flames()
	elif def.kind == "furnace":
		_embers()
	elif def.kind == "ship":
		wheel = steering_wheel(model)
		cloth = ShipLook.apply(model)
		inside = ShipDeck.furnish(model, ShipLook.plain())
		hook = Catalog.scene(Catalog.THINGS.anchor.model)
		hook.position = Vector3(3.42, 3.1, 7.4)
		hook.rotation.y = PI / 2
		model.add_child(hook)
		line = MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.035
		c.bottom_radius = 0.035
		c.height = 1.0
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.42, 0.32, 0.2)
		c.material = m
		line.mesh = c
		model.add_child(line)
	door = model.find_child("Door", true, false)
	gate_right=model.find_child("GateRight",true,false)
	if type == "treasure":
		_heap()
	if def.kind == "chest":   # der Deckel klappt um die hintere Kante
		var top: Node3D = model.find_child("lid", true, false)
		lid = Node3D.new()
		lid.position = Vector3(0, 0.5, -0.32)
		model.add_child(lid)
		top.owner = null
		top.reparent(lid, false)
		top.position = -lid.position

## Frisch ausgehobene Erde rund um die ausgegrabene Truhe
func _heap() -> void:
	model.position.y = -0.14
	var rng := RandomNumberGenerator.new()
	rng.seed = id
	for i in 22:
		var clod := Catalog.item_model("earth")
		var a := i * TAU / 22 + rng.randf_range(-0.12, 0.12)
		var r := rng.randf_range(0.78, 1.05) if i % 2 else rng.randf_range(0.62, 0.8)
		clod.position = Vector3(cos(a) * r * 1.1, 0.0, sin(a) * r)
		clod.position.y = (game.height(position.x + clod.position.rotated(Vector3.UP, rotation.y).x, position.z + clod.position.rotated(Vector3.UP, rotation.y).z) - position.y if game else 0.0) - 0.05
		clod.rotation = Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))
		clod.scale *= Vector3(1.0, 0.8, 1.0) * rng.randf_range(0.9, 1.7)
		add_child(clod)

func _flames() -> void:
	light = OmniLight3D.new()
	light.light_color = Color(1, 0.62, 0.28)
	light.omni_range = 13
	light.position.y = 0.9
	light.shadow_enabled = Cfg.quality > 1
	add_child(light)
	add_child(Sfx.fire())
	_burn([[Color(1, 0.55, 0.12), 0.16, 26, 0.75, 1.5], [Color(1, 0.85, 0.35), 0.09, 14, 0.5, 1.2], [Color(0.25, 0.25, 0.25, 0.35), 0.22, 10, 2.6, 1.3]], Vector3(0, 0.3, 0), 0.22)

## Glut im Schmelzofen und Rauch aus dem Schornstein
func _embers() -> void:
	light = OmniLight3D.new()
	light.light_color = Color(1, 0.5, 0.2)
	light.omni_range = 7
	light.position = Vector3(0, 0.8, 0.9)
	add_child(light)
	add_child(Sfx.fire())
	_burn([[Color(0.3, 0.3, 0.3, 0.4), 0.2, 14, 3.4, 1.2]], Vector3(0, 1.65, -0.36), 0.07)
	_burn([[Color(1, 0.5, 0.12), 0.09, 12, 0.6, 0.6]], Vector3(0, 0.62, 0.15), 0.3)

func _burn(list: Array, at: Vector3, wide: float) -> void:
	for e in list:
		var p := CPUParticles3D.new()
		var q := QuadMesh.new()
		q.size = Vector2.ONE * e[1] * 2.0
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = Fx.blob()
		if e[0].a == 1.0:
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		q.material = m
		p.mesh = q
		p.color = e[0]
		var fade := Curve.new()
		fade.add_point(Vector2(0, 1))
		fade.add_point(Vector2(1, 0.1 if e[0].a == 1.0 else 2.0))
		p.scale_amount_curve = fade
		var ramp := Gradient.new()
		ramp.set_color(0, Color.WHITE)
		ramp.set_color(1, Color(1, 1, 1, 0))
		p.color_ramp = ramp
		p.amount = e[2]
		p.lifetime = e[3]
		p.direction = Vector3.UP
		p.spread = 12
		p.gravity = Vector3.ZERO
		p.initial_velocity_min = e[4] * 0.6
		p.initial_velocity_max = e[4]
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = wide
		p.position = at
		add_child(p)

func door_open() -> bool:
	return bool(data.get("open",false)) if data is Dictionary else data == true

func set_data(v) -> void:
	data = v
	match def.kind:
		"build":
			if def.has("door"):
				door_shape.set_deferred("disabled", door_open())
				for c in gate_open_shapes:c.set_deferred("disabled",not door_open())
		"fire":
			for c in crabs:
				if c[0]:
					c[0].queue_free()
			crabs.clear()
			for i in (v if v is Array else []).size():
				var m: Node3D = null
				if model:
					m = _food(v[i][0], v[i][1])
					m.position = Vector3(0.36, 0.34, 0).rotated(Vector3.UP, i * PI / 2)
					m.rotation.y = i * PI / 2 + PI / 2
					add_child(m)
				crabs.append([m, v[i][1], v[i][0]])
		"hammock":
			if model and v is Dictionary:
				model.scale.x = v.len / 3.0
		"ship":
			if v.get("aboard", []).is_empty():
				net_speed = 0.0
				net_turn = 0.0
			if model:
				_show_ship()
				_leaks()
				_boxes()
		"desk":
			if model and v == true and not model.has_node("Plan"):
				var plan := Catalog.item_model("blueprint")
				plan.name = "Plan"
				plan.rotation_degrees = Vector3(0, 74, 0)
				plan.position = Vector3(0, 0.84, 0)
				model.add_child(plan)

static func _food(raw: String, rest: float) -> Node3D:
	var m := Catalog.item_model(raw if rest > 0.0 else Catalog.ITEMS[raw].cooks)
	m.scale *= 0.6 if raw == "crab_raw" else 0.8
	return m

## Noch nicht gebaut: Der erste Durchgang merkt sich nur die Tiefe. So zeigt der zweite allein die vordersten
## Flächen, und man erkennt die Form.
const FAINT := """
shader_type spatial;
render_mode depth_draw_always, shadows_disabled;
void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 1.6);
	ALBEDO = vec3(0.55, 0.8, 0.95);
	EMISSION = vec3(0.2, 0.45, 0.6) * (0.15 + rim);
	ROUGHNESS = 0.7;
	ALPHA = PASS == 1 ? 0.16 + 0.55 * rim : 0.0;
}
"""

var variant_exterior: Node3D
var variant_shell: ShaderMaterial

func _show_variant(stage: int) -> void:
	var requested := ShipVariant.kind(data)
	if is_instance_valid(variant_exterior) and variant_exterior.get_meta("variant") != requested:
		model.remove_child(variant_exterior)
		variant_exterior.queue_free()
		variant_exterior=null
	if stage >= Catalog.SHIP.size() and not is_instance_valid(variant_exterior):
		variant_exterior=ShipVariant.create(requested)
		if variant_exterior:
			model.add_child(variant_exterior)
	var active := is_instance_valid(variant_exterior) and stage >= Catalog.SHIP.size()
	if is_instance_valid(variant_exterior):
		variant_exterior.visible=active
	var hull_mesh := model.find_child("hull",true,false) as MeshInstance3D
	if hull_mesh and active and variant_shell==null:
		var old:=hull_mesh.get_active_material(0) as ShaderMaterial
		if old:
			variant_shell=old.duplicate()
			variant_shell.set_shader_parameter("hide_outer_shell",true)
			hull_mesh.set_surface_override_material(0,variant_shell)
	if variant_shell:
		variant_shell.set_shader_parameter("hide_outer_shell",active)
	if active:
		for part in ["keel","mast","sail"]:
			var n:=model.find_child(part,true,false) as MeshInstance3D
			if n:n.hide()

func _show_ship() -> void:
	if ghost_mat == null:
		ghost_mat = StandardMaterial3D.new()
		ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ghost_mat.albedo_color = Color(0.6, 0.9, 1.0, 0.42)
		ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if faint_mat == null:
		faint_mat = ShaderMaterial.new()
		faint_mat.shader = Shader.new()
		faint_mat.shader.code = FAINT.replace("PASS", "0")
		faint_mat.render_priority = -1
		faint_mat.next_pass = ShaderMaterial.new()
		faint_mat.next_pass.shader = Shader.new()
		faint_mat.next_pass.shader.code = FAINT.replace("PASS", "1")
	var stage: int = data.stage if data is Dictionary else 0
	inside.visible = stage >= 3
	for i in ShipDeck.GUNS.size():   # ungebaute Kanonen sieht man durchscheinend
		var built: bool = data.get("guns", {}).has(i)
		for mi in inside.get_node("Gun%d" % i).find_children("*", "MeshInstance3D", true, false):
			mi.material_override = null if built else faint_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if built else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in Crate.CABIN_BRINE.size():
		var marker:=inside.get_node("BrineSlot%d"%i) as Node3D
		marker.visible=not data.get("boxes",[]).any(func(b):return b[1].distance_to(Crate.CABIN_BRINE[i])<.9)
		for mi in marker.find_children("*","MeshInstance3D",true,false):
			mi.material_override=faint_mat
			mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var stove:=inside.get_node("StoveSlot") as Node3D
	stove.visible=not data.get("boxes",[]).any(func(b):return Crate.kind(b)==Crate.STOVE)
	for mi in stove.find_children("*","MeshInstance3D",true,false):
		mi.material_override=faint_mat
		mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hook.visible = stage >= Catalog.SHIP.size()
	line.visible = hook.visible
	for i in Catalog.SHIP.size():
		var n: MeshInstance3D = model.find_child(Catalog.SHIP[i].part, true, false)
		n.visible = i <= maxi(stage, 1)   # ganz am Anfang zeigt der Umriss schon den Rumpf
		n.material_override = ghost_mat if i >= stage else null
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if i >= stage else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_show_variant(stage)
	if wheel:
		var deck := wheel.get_parent() as MeshInstance3D
		var part := wheel.get_node("WheelMesh") as MeshInstance3D
		part.material_override = deck.material_override
		part.cast_shadow = deck.cast_shadow

## Holzkisten unter Deck, siehe Crate
func _boxes() -> void:
	var list: Array = data.get("boxes", [])
	for b in list:
		if inside.has_node("Box%d" % b[0]):
			if Crate.kind(b)==Crate.STOVE:
				inside.get_node("Box%d/FireGlow"%b[0]).visible=Crate.stove_active(b[3])
			continue
		var m := make_model(Crate.kind(b))
		m.name = "Box%d" % b[0]
		m.position = b[1]
		m.rotation.y = b[2]
		inside.add_child(m)
	for c in inside.get_children():
		if c.name.begins_with("Box") and Crate.find(self, int(c.name.trim_prefix("Box"))) < 0:
			c.name = "Weg"
			c.queue_free()

var worn := 0.0      # Risse, siehe Crate
var worn_at := 0

## Zeigt den Schaden. Ohne weitere Schläge verschwindet er wieder, auf dem Server genauso
func crack(share: float) -> void:
	worn = share
	worn_at = Time.get_ticks_msec()
	if model == null:
		return
	wear(model, share)
	if share > 0.0:
		var stamp := worn_at
		await get_tree().create_timer(Game.HEAL).timeout
		if worn_at == stamp:
			crack(0.0)

static func wear(node: Node, share: float) -> void:
	if node == null:
		return
	var mat: Material = Crate.cracks(share) if share > 0.0 else null
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		mi.material_overlay = mat

var holes := {}      # Schiff: Ort des Lecks → Wasserstrahl und Loch

## Lecks: ein gesplittertes Loch, aus dem Wasser schießt
func _leaks() -> void:
	var list: Array = data.get("leaks", [])
	for at in holes.keys():
		if not at in list:
			holes[at].queue_free()
			holes.erase(at)
	for at in list:
		if holes.has(at):
			continue
		var n := Node3D.new()
		n.position = at
		n.rotation = Vector3(0, -signf(at.x) * PI / 2, 0)   # -z zeigt nach draußen
		n.rotate_object_local(Vector3.RIGHT, 0.62)
		var dark := StandardMaterial3D.new()
		dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dark.albedo_color = Color(0.02, 0.05, 0.06)
		var st := ShipDeck._tool()
		for k in 9:   # Splitter rund um das Loch
			var a := k * TAU / 9.0 + fmod(at.z * 3.7 + k * 1.3, 0.4)
			ShipDeck._box(st, Vector3(cos(a) * 0.23, sin(a) * 0.19, 0.03), Vector3(0.05, 0.17, 0.03), Basis(Vector3.BACK, a - PI / 2 + sin(k * 5.0) * 0.4) * Basis(Vector3.RIGHT, 0.5))
		ShipDeck._mesh(n, st, ShipLook.plain())
		var disc := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.2
		c.bottom_radius = 0.2
		c.height = 0.02
		c.radial_segments = 9
		c.material = dark
		disc.mesh = c
		disc.rotation.x = PI / 2
		disc.scale.z = 0.8
		n.add_child(disc)
		var p := CPUParticles3D.new()
		var drop := SphereMesh.new()
		drop.radius = 0.035
		drop.height = 0.12
		drop.radial_segments = 6
		drop.rings = 3
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.72, 0.88, 0.94, 0.75)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.1
		drop.material = m
		p.mesh = drop
		p.amount = 90
		p.lifetime = 0.55
		p.direction = Vector3(0, 0.25, 1)
		p.spread = 9.0
		p.gravity = Vector3(0, -9.0, 0)
		p.initial_velocity_min = 2.0
		p.initial_velocity_max = 3.0
		p.particle_flag_align_y = true
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.09
		n.add_child(p)
		inside.add_child(n)
		holes[at] = n

func punch() -> void:
	shake = 0.22

func _process(dt: float) -> void:
	for i in crabs.size():   # läuft auf dem Client nur zur Anzeige mit
		var c: Array = crabs[i]
		if c[1] > 0.0:
			c[1] -= dt
			if c[1] <= 0.0 and c[0]:
				var m := _food(c[2], 0.0)
				m.transform = c[0].transform
				add_child(m)
				c[0].queue_free()
				c[0] = m
	if def.kind == "boat" and game:
		if not game.is_server and (data.is_empty() or data[0] != game.me):
			position.y = level
			position = position.lerp(net_pos, minf(1, dt * 10)) if position.distance_to(net_pos) < 6.0 else net_pos
			level = position.y
			rotation.y = lerp_angle(rotation.y, net_yaw, minf(1, dt * 10))
		_ride(Waves.pose(position, rotation.y, 1.6, 0.6))
		roll += dt
		if model:
			model.position.y = sin(roll * 1.3) * 0.015
			model.rotation = Vector3(sin(roll * 0.9) * 0.015, 0, sin(roll * 1.1) * 0.025)
	if afloat:
		position.y = level + Waves.at(position.x, position.z)
	if def.kind == "ship" and game and data.stage >= Catalog.SHIP.size():
		_sail(dt)
	if model == null:
		return
	if shake > 0.0:
		shake -= dt
		model.rotation.z = sin(shake * 60.0) * 0.05 * maxf(shake, 0.0) / 0.22
	if door:
		door.rotation.y = lerp_angle(door.rotation.y, 1.75 if door_open() else 0.0, minf(1, dt * 8))
		if gate_right:gate_right.rotation.y=-door.rotation.y
	if lid:
		lid.rotation.x = lerpf(lid.rotation.x, -1.75 if (data.get("opened",false) if type=="admin_chest" else data!=null) else 0.0, minf(1, dt * 5))
	if light:
		light.light_energy = 2.2 + sin(Time.get_ticks_msec() * 0.011) * 0.25 + sin(Time.get_ticks_msec() * 0.027) * 0.2

## Ort ohne Seegang, so wird er gespeichert und gemeldet
func rest() -> Vector3:
	return Vector3(position.x, level, position.z)

func _ride(wave: Vector3) -> void:
	position.y = level + wave.x
	rotation.x = wave.y
	rotation.z = wave.z

## Der Einmaster unterwegs. Zwischen zwei Meldungen läuft er mit seiner letzten Fahrt weiter.
func _sail(dt: float) -> void:
	if data.get("helm", 0) != game.me or game.me == 0:
		heard += dt
		if heard < 1.0 and net_speed != 0.0 and not (game.is_server and data.get("helm", 0) == 0):   # ohne Steuermann rechnet Game._drift
			net_yaw = wrapf(net_yaw + net_turn * lerpf(0.22, 0.42, clampf(absf(net_speed) / 5.0, 0.0, 1.0)) * dt, -PI, PI)
			net_pos += Vector3(sin(net_yaw), 0, cos(net_yaw)) * net_speed * dt
		if game.visual:
			position.y = level
			position = position.lerp(net_pos, minf(1, dt * 6)) if position.distance_to(net_pos) < 12.0 else net_pos
			level = position.y
			rotation.y = lerp_angle(rotation.y, net_yaw, minf(1, dt * 6))
		else:
			position = net_pos
			level = net_pos.y
			rotation.y = net_yaw
	if data.has("sinking"):
		drown += dt
		level = Catalog.SHIP_Y - 10.0 * smoothstep(0.0, Battle.DOWN + 1.0, drown)
	# Mit dem Seegang heben und neigen. Weil sich das ganze Schiff bewegt, gehen Besatzung, Kanonen und Laderaum mit.
	var wave := Waves.pose(position, rotation.y, 7.5, 2.6, 0.85)
	var hit := Waves.breaker(id, position) if not data.has("sinking") else {}
	var push := Waves.jolt(hit, rotation.y) + game.zones.sway(self)
	_ride((wave + Vector3(0, push.x, push.y)) * (1.0 - smoothstep(0.0, 4.0, drown)))
	if model == null:
		return
	if wheel:
		var turn := net_turn if data.get("helm",0)!=0 and not data.has("sinking") else 0.0
		wheel.rotation.z = move_toward(wheel.rotation.z,-turn*PI*.75,dt*4.5)
	if surge == null:
		surge = Breaker.new()
		surge.ship = self
		add_child(surge)
	surge.update(hit, dt)
	var manned: bool = not data.get("aboard", []).is_empty()
	reef = move_toward(reef, 1.0 if manned or not data.get("sails", true) else 0.0, dt * 0.6)
	var rolled := 1.0 - clampf(absf(net_speed) / 5.0, 0.0, 1.0) if manned else 0.0
	if not data.get("sails", true):
		rolled = 1.0
	var own: Player = game.players.get(game.me)
	if own and own.deck.y > 12.0 and game.ship_of(game.me) == self:   # freie Sicht aus dem Ausguck
		rolled = maxf(rolled, 0.8)
	furl = move_toward(furl, rolled, dt * 0.5)
	sunk = move_toward(sunk, 1.0 if data.get("anchor", false) else 0.0, dt * 0.5)
	hook.position.y = 3.1 - sunk * 8.0
	line.position = Vector3(3.42, (4.4 + hook.position.y + 0.6) / 2.0, 7.4)
	line.scale.y = 4.4 - hook.position.y - 0.6
	ShipLook.trim(cloth, smoothstep(0.0, 1.0, reef), smoothstep(0.0, 1.0, furl))
	ShipVariant.trim(variant_exterior, smoothstep(0.0, 1.0, reef), smoothstep(0.0, 1.0, furl))
	var swims := clampf((Catalog.SHIP_LAND - level) / 0.5, 0.0, 1.0)
	var rough: float = 1.0 + (game.weather.storm * 2.0 + game.weather.rain * 0.5) * (1.0 - Waves.open(position.x, position.z))   # im Gewitter schlingert es
	roll += dt * lerpf(1.0, 1.25, game.weather.storm)
	model.rotation.x = lerpf(model.rotation.x, (sin(roll * 0.8) * 0.014 * rough - net_speed * 0.0016) * swims, minf(1, dt * 3))
	model.rotation.z = lerpf(model.rotation.z, (sin(roll * 0.6) * 0.02 * rough + net_turn * net_speed * 0.006) * swims, minf(1, dt * 2))
	if drown > 0.0:   # der Bug geht zuerst unter
		model.rotation.x = 0.22 * smoothstep(0.0, 6.0, drown)
		model.rotation.z = 0.12 * smoothstep(1.0, 7.0, drown)
	model.position.y = (sin(roll * 1.1) * 0.03 - data.get("water", 0.0) * 0.35) * swims   # voll liegt es tiefer
	var water: float = data.get("water", 0.0)
	var pool: MeshInstance3D = inside.get_node("Bilge")
	pool.visible = water > 0.005
	pool.position = Vector3(0, ShipDeck.HOLD + 0.02 + water * 1.1, 1.55)
	if spray.is_empty():
		for e in [[Vector3(1.1, 0.0, 8.3), 50, 1.3, 0.9], [Vector3(-1.1, 0.0, 8.3), 50, 1.3, 0.9], [Vector3(0, 0.0, -8.6), 110, 5.0, 0.25]]:
			spray.append(_foam(e))
	foam_mat.set_shader_parameter("ship", Sea.rows(model.global_transform))
	for p in spray:
		var at := to_global(Vector3(p.position.x, 0, p.position.z))
		p.position.y = Waves.at(at.x, at.z) - at.y + 0.08
		p.emitting = absf(net_speed) > 1.5
		p.scale_amount_max = 0.6 + absf(net_speed) * 0.2

var foam_mat: ShaderMaterial

## Schaum am Bug und im Kielwasser. Das Schiff fährt über ihn hinweg, im Laderaum darf man ihn nicht sehen
const FOAM := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
uniform sampler2D blob;
uniform sampler2D hull : repeat_disable, filter_linear;
uniform vec4 ship[3];
varying vec3 w;
void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec4 at = vec4(w, 1.0);
	vec3 q = vec3(dot(ship[0], at), dot(ship[1], at), dot(ship[2], at));
	if (abs(q.z) < 11.0 && q.y > 0.0 && abs(q.x) < textureLod(hull, vec2(q.z / 22.0 + 0.5, q.y / 7.0), 0.0).r + 0.05) discard;
	ALBEDO = COLOR.rgb;
	ALPHA = texture(blob, UV).a * COLOR.a;
}
"""

func _foam(e: Array) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 0.9
	q.orientation = PlaneMesh.FACE_Y
	if foam_mat == null:
		foam_mat = ShaderMaterial.new()
		foam_mat.shader = Shader.new()
		foam_mat.shader.code = FOAM
		foam_mat.set_shader_parameter("blob", Fx.blob())
		foam_mat.set_shader_parameter("hull", ShipDeck.breadth())
	q.material = foam_mat
	p.mesh = q
	p.amount = e[1]
	p.lifetime = e[2]
	p.position = e[0]
	p.direction = Vector3(signf(e[0].x), e[3], 0)
	p.spread = 35
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 1.6
	p.gravity = Vector3(0, -3.0 * e[3], 0) if e[0].x != 0.0 else Vector3.ZERO
	p.flatness = 0.0 if e[0].x != 0.0 else 1.0
	if e[0].x == 0.0:
		p.direction = Vector3.RIGHT
		p.spread = 180
	p.scale_amount_min = 0.4
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.95, 0.98, 1.0, 0.55))
	ramp.set_color(1, Color(0.95, 0.98, 1.0, 0.0))
	p.color_ramp = ramp
	add_child(p)
	return p
