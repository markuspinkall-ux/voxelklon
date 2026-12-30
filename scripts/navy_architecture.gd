class_name NavyArchitecture
extends RefCounted
## Original Caribbean naval architecture. Geometry is batched by material,
## collision uses simplified solids; origin is at local ground level.

const KINDS := ["fort", "watchtower", "barracks", "headquarters", "warehouse", "chapel", "townhouse", "shop", "pier"]
const STONE := Color("#b5a68e")
const MORTAR := Color("#77766b")
const TRIM := Color("#bfb3a0")
const ROOF := Color("#8e4935")
const SLATE := Color("#384954")
const WOOD := Color("#644832")
const BLUE := Color("#294456")
const GLASS := Color("#232b2e")
const IRON := Color("#383b3c")
const GOLD := Color("#a27d46")
const WHITE := Color("#e8dfce")
const RED := Color("#9b292b")

static var _visual := true
static var _batches: Dictionary = {}
static var _maps: Dictionary = {}
const MAP_DIR := "res://textures/navy/"

static func build(kind: String, visual := true) -> Node3D:
	_visual = visual
	var root := Node3D.new()
	root.name = kind.capitalize()
	_batches = {}
	match kind:
		"fort":
			_fort(root)
		"watchtower":
			_tower(root)
		"headquarters":
			_house(root, 12.0, 7.0, 8.0, SLATE, 2, kind)
			_steps(root, Vector3(0, 0, -4.0), 2.4)
			_flag(root, Vector3(-5, 0, -5.7), 8)
		"barracks":
			_house(root, 15.0, 3.8, 6.0, ROOF, 1, kind)
		"warehouse":
			_house(root, 11.0, 4.5, 8.0, ROOF, 1, kind)
			_crates(root, Vector3(4, 0, -5.2))
		"chapel":
			_house(root, 6.0, 4.5, 10.0, ROOF, 1, kind)
			_bell_tower(root, Vector3(0, 4.7, -4.0))
		"townhouse":
			_house(root,6.0,4.2,6.0,SLATE,1,kind)
		"shop":
			_house(root,6.0,3.8,6.0,ROOF,1,kind)
		"pier":
			_pier(root)
	_flush(root)
	return root

## Tiled photographic PBR materials, prepared by tools/fetch_navy_textures.py.
## No network access during gameplay. Missing optional files fall back gracefully.
static func _family(color: Color) -> String:
	for c in [STONE, MORTAR, TRIM]:
		if color == c or color == c.lightened(.06) or color == c.darkened(.11):
			return "stone"
	for c in [ROOF, SLATE, WOOD]:
		if color == c or color == c.lightened(.06) or color == c.lightened(.13) or color == c.darkened(.11) or color == c.darkened(.18) or color == c.darkened(.15) or color == c.darkened(.2) or color == c.darkened(.1):
			return "roof" if c == ROOF else ("slate" if c == SLATE else "wood")
	if color == BLUE or color == BLUE.lightened(.10):
		return "wood"
	return ""

static func _map(family: String, kind: String) -> Texture2D:
	var filename := MAP_DIR + family + "_" + kind + ".jpg"
	if not _maps.has(filename):
		_maps[filename] = load(filename) if ResourceLoader.exists(filename) else null
	return _maps[filename] as Texture2D

static func _textured(family: String) -> bool:
	return not _visual or _map(family, "albedo") != null

static func _mat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.88
	var family := _family(color)
	if not family.is_empty() and _textured(family):
		material.albedo_texture = _map(family, "albedo")
		material.albedo_color = {"stone":Color(.91,.83,.72),"roof":Color(.86,.61,.48),"slate":Color(.65,.72,.82),"wood":Color(.85,.72,.57)}[family]
		if color in [BLUE, BLUE.lightened(.10)]:
			material.albedo_color = Color(.46,.59,.78)
		var normal := _map(family, "normal")
		if normal != null:
			material.normal_enabled = true
			material.normal_texture = normal
			material.normal_scale = .85
		var rough := _map(family, "roughness")
		if rough != null:
			material.roughness_texture = rough
			material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return material

static func _surface(color: Color) -> SurfaceTool:
	if not _batches.has(color):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(_mat(color))
		_batches[color] = st
	return _batches[color]

static func _flush(root: Node3D) -> void:
	for color in _batches:
		var node := MeshInstance3D.new()
		var surface: SurfaceTool = _batches[color]
		surface.generate_tangents()
		node.mesh = surface.commit()
		root.add_child(node)
	_batches.clear()

static func _box(root: Node3D, at: Vector3, size: Vector3, color: Color, solid := false, bank := 0.0, yaw := 0.0) -> void:
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, bank)
	if _visual:
		var st := _surface(color)
		var scale_m := 2.0
		# All faces use physical UVs, not an atlas repeated over every tiny block.
		# Clockwise vertex order is Godot's outward front face.
		for face in [[Vector3.RIGHT, Vector3.BACK, Vector3.UP], [Vector3.LEFT, Vector3.FORWARD, Vector3.UP],
			[Vector3.BACK, Vector3.LEFT, Vector3.UP], [Vector3.FORWARD, Vector3.RIGHT, Vector3.UP],
			[Vector3.UP, Vector3.BACK, Vector3.LEFT], [Vector3.DOWN, Vector3.BACK, Vector3.RIGHT]]:
			var n: Vector3 = face[0]
			var u: Vector3 = face[1]
			var v: Vector3 = face[2]
			var origin := at + basis * (n * size * 0.5)
			var U := basis * (u * size * .5)
			var V := basis * (v * size * .5)
			for corner in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,-1),Vector2(1,1),Vector2(-1,1)]:
				var p: Vector3 = origin + U * corner.x + V * corner.y
				st.set_normal(basis * n)
				st.set_uv(Vector2(p.dot(basis * u), -p.dot(basis * v)) / scale_m)
				st.add_vertex(p)
	if solid:
		var body := StaticBody3D.new()
		body.collision_layer = 2
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		body.transform = Transform3D(basis, at)
		body.add_child(shape)
		root.add_child(body)

static func _tone(c: Color, seed: int) -> Color:
	# A small fixed palette keeps the number of draw calls low.
	return c.lightened(0.06) if posmod(seed, 5) == 0 else (c.darkened(0.11) if posmod(seed, 5) == 1 else c)

# Stone facing on a plane, with staggered courses. Decorative only.
static func _masonry(root: Node3D, at: Vector3, width: float, height: float, yaw: float, stone: Color = STONE, course: float = 0.43) -> void:
	if _textured("stone"):
		return
	var dir := Vector3.RIGHT.rotated(Vector3.UP, yaw)
	var up := Vector3.UP
	var depth := Vector3.BACK.rotated(Vector3.UP, yaw)
	var rows := maxi(1, ceili(height / course))
	var h := height / rows
	for r in rows:
		var cursor := -width * 0.5
		var col := 0
		while cursor < width * 0.5 - 0.015:
			var length := minf(0.52 if col == 0 and r % 2 == 1 else 0.98, width * 0.5 - cursor)
			if length > 0.055:
				var p := at + dir * (cursor + length * 0.5) + up * ((r + 0.5) * h)
				_box(root, p + depth * 0.018, Vector3(length - 0.045, h - 0.038, 0.072), _tone(stone, r * 11 + col * 3), false, 0, yaw)
			cursor += length
			col += 1

static func _wall(root: Node3D, at: Vector3, w: float, h: float, thickness: float, yaw := 0.0) -> void:
	_box(root, at + Vector3.UP * h * 0.5, Vector3(w, h, thickness), MORTAR, true, 0, yaw)
	var n := Vector3.BACK.rotated(Vector3.UP, yaw)
	_masonry(root, at + n * (thickness * 0.5), w, h, yaw)
	_masonry(root, at - n * (thickness * 0.5), w, h, yaw + PI)

## Closed triangular prism; both sides and all three edges are solid.
## The old single triangle was lost in an indexed surface and was not a wall.
static func _gable(root: Node3D, w: float, rise: float, y: float, z: float, color: Color) -> void:
	var depth := .40
	var p := PackedVector3Array([
		Vector3(-w*.5,y,z-depth*.5), Vector3(w*.5,y,z-depth*.5), Vector3(0,y+rise,z-depth*.5),
		Vector3(-w*.5,y,z+depth*.5), Vector3(w*.5,y,z+depth*.5), Vector3(0,y+rise,z+depth*.5)])
	if _visual:
		var st := _surface(color)
		for face in [[0,1,2], [5,4,3], [3,4,1], [3,1,0], [1,4,5], [1,5,2], [0,2,5], [0,5,3]]:
			var first: Vector3 = p[face[0]]
			var second: Vector3 = p[face[1]]
			var third: Vector3 = p[face[2]]
			var normal := -((second-first).cross(third-first)).normalized()
			for q in [first,second,third]:
				st.set_normal(normal)
				var uv: Vector2 = Vector2(q.x,-q.y) if absf(normal.z)>.1 else (Vector2(q.x,q.z) if absf(normal.y)>.99 else Vector2(q.z,-q.y))
				st.set_uv(uv/2.0)
				st.add_vertex(q)
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var convex := ConvexPolygonShape3D.new()
	convex.points = p
	shape.shape = convex
	body.add_child(shape)
	root.add_child(body)

static func _house(root: Node3D, w: float, h: float, d: float, roof: Color, floors: int, kind: String) -> void:
	var door := 2.6 if kind == "warehouse" else 1.45
	var door_h := 2.65 if kind == "warehouse" else 2.15
	var thick := 0.45
	var segment := (w - door) * 0.5
	_box(root, Vector3(0, 0.12, 0), Vector3(w + 0.25, 0.24, d + 0.25), TRIM, true)
	_wall(root, Vector3(0, 0.24, d * 0.5), w, h - 0.24, thick)
	for side in [-1, 1]:
		var s := float(side)
		_wall(root, Vector3(s * w * 0.5, 0.24, 0), d, h - 0.24, thick, PI * 0.5)
		_wall(root, Vector3(s * (door + segment) * 0.5, 0.24, -d * 0.5), segment, h - 0.24, thick)
	_wall(root, Vector3(0, door_h, -d * 0.5), door, h - door_h, thick)
	_box(root, Vector3(0, h - 0.07, 0), Vector3(w + 0.52, 0.22, d + 0.52), TRIM, true)
	# Gabled roof: solid gables, staggered overlapping tile courses.
	var rise := w * 0.28
	var angle := atan2(rise, w * 0.5)
	var slope := sqrt(pow(w * 0.5 + 0.3, 2) + pow(rise, 2))
	_gable(root, w, rise, h, -d * 0.5, STONE)
	_gable(root, w, rise, h, d * 0.5, STONE)
	for side in [-1, 1]:
		var s := float(side)
		_box(root, Vector3(s * w * 0.25, h + rise * 0.5, 0), Vector3(slope, 0.16, d + 0.65), roof.darkened(0.18), true, -s * angle)
		if _textured("slate" if roof == SLATE else "roof"):
			continue
		var count := ceili(slope / 0.42)
		var row_width := slope / count
		var zcount := ceili((d + 0.62) / 0.57)
		var zw := (d + 0.62) / zcount
		for r in count:
			var t := (r + 0.5) / count
			var x := s * t * (w * 0.5 + 0.30)
			var y := h + rise * (1.0 - t) + 0.1
			for i in zcount:
				var z := -(d + 0.62) * 0.5 + (i + 0.5) * zw
				_box(root, Vector3(x, y, z), Vector3(row_width + 0.055, 0.07, zw - 0.035), _tone(roof, r * 7 + i), false, -s * angle)
	_box(root, Vector3(0, h + rise + 0.10, 0), Vector3(0.27, 0.24, d + 0.7), roof.darkened(.1))
	# Lintel, jambs and open wooden doors, window shutters and frames.
	_door(root, Vector3(0, 0, -d * 0.5 - 0.27), door, door_h, kind == "warehouse")
	for side in [-1, 1]:
		for floor_no in floors:
			var y := (float(floor_no) + 0.55) * h / floors
			for i in [-2, -1, 1, 2]:
				if kind == "chapel" and abs(i) == 1:
					continue
				_window(root, Vector3(float(i) * w / 5.2, y, float(side) * (d * 0.5 + 0.27)), 0.76, 1.22, PI if side < 0 else 0)
			for i in [-1, 1]:
				_window(root, Vector3(float(side) * (w * 0.5 + 0.27), y, float(i) * d * 0.25), 0.78, 1.2, PI * 0.5 * float(side))
	for side in [-1, 1]:
		for z in [-d * 0.5 - 0.24, d * 0.5 + 0.24]:
			for r in ceili(h / 0.5):
				_box(root, Vector3(float(side) * (w * .5 + .13), (r + .5) * h / ceili(h / .5), z), Vector3(.35 if r % 2 else .49, .43, .14), TRIM)
	if kind != "warehouse":
		_box(root, Vector3(w * .29, h + rise * .57, d * .26), Vector3(.65, 1.9, .7), STONE, true)
		_box(root, Vector3(w * .29, h + rise * .57 + .97, d * .26), Vector3(.82, .18, .86), TRIM)

	# Period facade details: cornice, lintel and iron lanterns; no obstruction of doors.
	_box(root,Vector3(0,h-.32,-d*.5-.34),Vector3(w+.24,.18,.28),TRIM)
	_box(root,Vector3(0,door_h+.52,-d*.5-.40),Vector3(door+1.05,.14,.40),WOOD)
	for side in [-1,1]:
		var x := float(side)*(door*.5+.52)
		var p := Vector3(x,door_h-.25,-d*.5-.42)
		_box(root,p,Vector3(.34,.48,.32),IRON)
		_box(root,p+Vector3(0,0,-.17),Vector3(.24,.30,.045),GOLD)
		_box(root,p+Vector3(0,.29,0),Vector3(.43,.11,.41),IRON)
	if kind in ["townhouse","shop"]:
		for side in [-1,1]:
			var x := float(side)*(w*.5-.62)
			_box(root,Vector3(x,h*.58,-d*.5-.3),Vector3(.20,h*.76,.13),WOOD)
		_box(root,Vector3(0,h*.79,-d*.5-.31),Vector3(w-.75,.20,.14),WOOD)
		if kind == "shop":
			_box(root,Vector3(0,2.95,-d*.5-.88),Vector3(w-.35,.15,1.5),ROOF)
			_box(root,Vector3(0,3.49,-d*.5-.45),Vector3(2.0,.62,.18),BLUE)
			_box(root,Vector3(0,3.49,-d*.5-.56),Vector3(.63,.10,.045),GOLD)
	# Furniture is placed against the walls, leaving an unobstructed central aisle.
	for side in [-1,1]:
		var x := float(side)*(w*.5-.85)
		if floors == 2 and side == 1:
			continue
		if kind == "barracks":
			for z in [-1.6,1.0]:
				_box(root,Vector3(x,.48,z),Vector3(1.0,.48,1.9),WOOD,true)
				_box(root,Vector3(x,.76,z),Vector3(.88,.1,1.75),WHITE)
		elif kind == "warehouse":
			_box(root,Vector3(x,.72,1.7),Vector3(1.1,.96,1.3),WOOD,true)
			_box(root,Vector3(x,1.6,1.7),Vector3(.9,.8,1.0),WOOD,true)
		else:
			_box(root,Vector3(x,.99,1.4),Vector3(1.0,.15,1.55),WOOD,true)
			for z in [.8,2.0]:
				_box(root,Vector3(x,.59,z),Vector3(.17,.70,.17),WOOD,true)
	if floors == 2:
		# Mezzanine with stairway beside the right wall. Top at y=3.5.
		_box(root,Vector3(-1.0,3.38,0),Vector3(w-2.8,.24,d-.5),WOOD,true)
		for i in 13:
			var top := .24+(i+1)*(.26 if i<12 else .14)
			if i == 12:
				top = 3.5
			_box(root,Vector3(w*.5-1.0,top-.12,-3.0+i*.46),Vector3(1.35,.24,.48),WOOD,true)
		_box(root,Vector3(w*.5-1.55,3.38,3.25),Vector3(2.4,.24,1.25),WOOD,true)

static func _window(root: Node3D, at: Vector3, w: float, h: float, yaw: float) -> void:
	var d := Vector3.RIGHT.rotated(Vector3.UP, yaw)
	var n := Vector3.BACK.rotated(Vector3.UP, yaw)
	_box(root, at, Vector3(w+.24,h+.22,.15), TRIM, false, 0, yaw)
	_box(root, at+n*.10, Vector3(w,h,.09), GLASS, false, 0, yaw)
	_box(root, at+n*.17, Vector3(.055,h,.06), WOOD, false, 0, yaw)
	_box(root, at+n*.17, Vector3(w,.055,.06), WOOD, false, 0, yaw)
	_box(root, at-Vector3.UP*(h*.5+.11)+n*.07, Vector3(w+.38,.12,.32), TRIM, false, 0, yaw)
	for side in [-1,1]:
		var center := at + d*float(side)*(w*.75+.10)+n*.07
		_box(root, center, Vector3(w*.5,h+.05,.10), BLUE, false, 0, yaw)
		for j in 5:
			_box(root, center+Vector3.UP*((j-2)*h/6)+n*.07, Vector3(w*.47,.055,.055), BLUE.lightened(.10), false, 0, yaw)

static func _door(root: Node3D, at: Vector3, w: float, h: float, wide: bool) -> void:
	# Portal with carved sandstone surround, timber doors standing open.
	for s in [-1,1]:
		_box(root, at+Vector3(float(s)*(w*.5+.12),h*.5,0), Vector3(.25,h,.25), TRIM)
		var hinge := at+Vector3(float(s)*w*.47,h*.5,-.05)
		var yaw := -float(s)*1.12
		var half := w*.46
		var dir := Vector3.RIGHT.rotated(Vector3.UP,yaw)
		var p := hinge-dir*float(s)*half*.5
		_box(root,p,Vector3(half,h-.13,.12),WOOD,false,0,yaw)
		for j in 3:
			_box(root,p+Vector3.UP*((j-1)*h*.29)+Vector3.FORWARD*.09,Vector3(half,.10,.10),WOOD.darkened(.2),false,0,yaw)
	_box(root,at+Vector3(0,h+.1,0),Vector3(w+.54,.31,.32),TRIM)
	if wide:
		_box(root,at+Vector3(0,h+.48,0),Vector3(w+.22,.16,.29),WOOD)

static func _steps(root: Node3D, p: Vector3, width: float) -> void:
	for i in 3:
		_box(root,p+Vector3(0,.045*(i+1),-.48+.16*i),Vector3(width,.09*(i+1),.18),TRIM,true)

static func _fort(root: Node3D) -> void:
	for side in [-1,1]:
		var s := float(side)
		_wall(root,Vector3(s*5.25,0,-8),7.2,5,1.8)
		_wall(root,Vector3(s*8,0,0),16,5,1.8,PI*.5)
	_wall(root,Vector3(0,0,8),16,5,1.8)
	_box(root,Vector3(0,4.2,-8),Vector3(3.3,1.55,1.8),TRIM,true)
	# Voussoirs around the opening.
	for i in 9:
		var a := PI*i/8
		_box(root,Vector3(cos(a)*1.7,3.35+sin(a)*1.3,-8.96),Vector3(.32,.44,.28),TRIM,false,a-PI*.5)
	for x in [-8.0,8.0]:
		for z in [-8.0,8.0]:
			_bastion(root,Vector3(x,0,z))
		for i in range(-3,4):
			_box(root,Vector3(x,5.4,i*2.15),Vector3(1.8,.85,1.05),STONE,true)
	for i in range(-3,4):
		_box(root,Vector3(i*2.15,5.4,8),Vector3(1.05,.85,1.8),STONE,true)
		if i != 0:
			_box(root,Vector3(i*2.15,5.4,-8),Vector3(1.05,.85,1.8),STONE,true)
	_flag(root,Vector3(-8,6.6,-8),4.8)

static func _bastion(root: Node3D, p: Vector3) -> void:
	_box(root,p+Vector3.UP*3.25,Vector3(3.8,6.5,3.8),MORTAR,true)
	for s in [-1,1]:
		_masonry(root,p+Vector3(0,0,float(s)*1.91),3.8,6.5,0 if s>0 else PI)
		_masonry(root,p+Vector3(float(s)*1.91,0,0),3.8,6.5,PI*.5*float(s))
	_box(root,p+Vector3.UP*6.6,Vector3(4.1,.28,4.1),TRIM,true)
	for x in [-1.6,1.6]:
		for z in [-1.6,1.6]:
			_box(root,p+Vector3(x,7.02,z),Vector3(.85,.65,.85),STONE,true)

static func _tower(root: Node3D) -> void:
	_box(root,Vector3(0,.12,0),Vector3(6.5,.24,6.5),TRIM,true)
	_wall(root,Vector3(0,.24,3.1),6.2,4.96,.42)
	for side in [-1,1]:
		var s := float(side)
		_wall(root,Vector3(s*3.1,.24,0),6.2,4.96,.42,PI*.5)
		_wall(root,Vector3(s*1.95,.24,-3.1),2.3,4.96,.42)
	_wall(root,Vector3(0,2.25,-3.1),1.6,2.95,.42)
	_door(root,Vector3(0,0,-3.37),1.6,2.25,false)
	# Hollow ground floor and solid upper watch deck.
	_box(root,Vector3(0,5.35,0),Vector3(6.9,.30,6.9),TRIM,true)
	# Two external stair flights; every riser is only 25 cm.
	for i in 11:
		var y := (i+1)*.25
		_box(root,Vector3(4.2,y-.12,-2.7+i*.45),Vector3(1.35,.24,.47),WOOD,true)
	_box(root,Vector3(4.2,2.63,3.1),Vector3(1.5,.24,2.5),WOOD,true)
	for i in 11:
		var y := 2.75+(i+1)*.25
		_box(root,Vector3(4.2-(i+1)*.45,y-.12,4.2),Vector3(.47,.24,1.35),WOOD,true)
	_box(root,Vector3(-.75,5.38,3.75),Vector3(1.35,.24,1.2),WOOD,true)
	for x in [-3.15,3.15]:
		for z in [-3.15,3.15]:
			_box(root,Vector3(x,6.85,z),Vector3(.3,2.7,.3),WOOD,true)
		_box(root,Vector3(x,6.0,0),Vector3(.14,.95,6.5),WOOD,true)
	_box(root,Vector3(0,6.0,-3.15),Vector3(6.5,.95,.14),WOOD,true)
	for x in [-2.4,1.6]:
		_box(root,Vector3(x,6.0,3.15),Vector3(2.2,.95,.14),WOOD,true)
	_box(root,Vector3(0,8.35,0),Vector3(7.2,.20,7.2),ROOF,true)
	for side in [-1,1]:
		_box(root,Vector3(float(side)*1.8,9.05,0),Vector3(3.9,.22,7.3),ROOF,true,-float(side)*.38)
	_gable(root,7.2,1.4,8.35,-3.5,STONE)
	_gable(root,7.2,1.4,8.35,3.5,STONE)
	_flag(root,Vector3(0,9.75,0),2.3)

static func _bell_tower(root: Node3D, p: Vector3) -> void:
	for x in [-.8,.8]:
		for z in [-.8,.8]:
			_box(root,p+Vector3(x,1.3,z),Vector3(.55,2.6,.55),STONE,true)
	_box(root,p+Vector3(0,2.7,0),Vector3(2.1,.3,2.1),TRIM,true)
	_box(root,p+Vector3(0,1.65,0),Vector3(.63,.82,.59),GOLD)
	_box(root,p+Vector3(0,3.35,0),Vector3(.15,1.1,.15),WOOD)
	_box(root,p+Vector3(0,3.52,0),Vector3(.8,.15,.15),WOOD)

static func _flag(root: Node3D, p: Vector3, height: float) -> void:
	_box(root,p+Vector3.UP*height*.5,Vector3(.12,height,.12),WOOD,true)
	var a := p+Vector3(.95,height-.65,0)
	_box(root,a,Vector3(1.85,1.12,.035),WHITE)
	_box(root,a+Vector3(0,0,-.024),Vector3(1.85,.21,.025),RED)
	_box(root,a+Vector3(-.2,0,-.024),Vector3(.22,1.12,.025),RED)
	_box(root,a+Vector3(0,0,.024),Vector3(1.85,.21,.025),RED)
	_box(root,a+Vector3(-.2,0,.024),Vector3(.22,1.12,.025),RED)

static func _crates(root: Node3D, p: Vector3) -> void:
	for i in 3:
		var c := p+Vector3(i*.87,.43,0)
		_box(root,c,Vector3(.8,.85,.77),WOOD,true)
		for s in [-1,1]:
			_box(root,c+Vector3(float(s)*.3,0,-.41),Vector3(.11,.85,.09),WOOD.lightened(.13))

static func _pier(root: Node3D) -> void:
	for i in 26:
		_box(root,Vector3(0,.32,float(i)*.46),Vector3(4,.18,.43),_tone(WOOD,i),true)
	for i in 6:
		for s in [-1,1]:
			_box(root,Vector3(float(s)*1.8,-1.05,float(i)*2.3),Vector3(.32,3.1,.32),WOOD.darkened(.15),true)
	_crates(root,Vector3(-1.3,.43,1.5))


static func city_wall(length: float, visual: bool, gate: bool) -> Node3D:
	_visual = visual
	_batches = {}
	var root := Node3D.new()
	root.name = "CityGate" if gate else "CurtainWall"
	if gate:
		var opening := 4.0
		for s in [-1,1]:
			_wall(root,Vector3(s*(opening+length)*.25,0,0),(length-opening)*.5,4.4,1.4)
			_box(root,Vector3(s*2.35,2.4,0),Vector3(.7,4.8,2.1),STONE,true)
		_box(root,Vector3(0,3.9,0),Vector3(length,1.0,1.5),TRIM,true)
	else:
		_wall(root,Vector3.ZERO,length,3.7,1.4)
	var top := 4.4 if gate else 3.7
	_box(root,Vector3(0,top,0),Vector3(length,.24,1.65),TRIM,true)
	for j in maxi(2,floori(length/1.5)):
		var n := maxi(2,floori(length/1.5))
		_box(root,Vector3((j+.5)*length/n-length*.5,top+.45,0),Vector3(.78,.68,1.45),STONE,true)
	_flush(root)
	return root

static func city_corner(visual: bool) -> Node3D:
	_visual = visual
	_batches = {}
	var root := Node3D.new()
	root.name = "WallBastion"
	_bastion(root,Vector3.ZERO)
	_flush(root)
	return root

static func streets(tiles: Array) -> Node3D:
	_visual=true
	_batches={}
	var root:=Node3D.new()
	root.name="CobbledStreets"
	for p in tiles:
		_box(root,p+Vector3.UP*.025,Vector3(1.98,.07,1.98),STONE)
	_flush(root)
	return root
