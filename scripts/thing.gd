class_name Thing
extends StaticBody3D
## Alles, was herumliegt, abgebaut oder gebaut wird.

var id := 0
var type := ""
var def := {}
var hp := 0.0
var parent_id := 0
var open := false
var door_shape: CollisionShape3D
var model: Node3D
var head: Node3D
var door: Node3D
var aim := Vector3.ZERO
var cool := 0.0
var shake := 0.0

func setup(d: Array, visual: bool) -> void:
	id = d[0]
	type = d[1]
	def = Catalog.THINGS[type]
	position = d[2]
	rotation.y = d[3]
	hp = d[4]
	parent_id = d[5]
	name = "T%d" % id
	collision_mask = 0
	match def.kind:
		"pickup":
			collision_layer = Catalog.L_PICKUP
			var s := SphereShape3D.new()
			s.radius = 0.75 if def.has("lean") else 0.5
			_shape(s, Vector3(0, 0.3, 0))
		"node":
			collision_layer = Catalog.L_PROP
		"build":
			collision_layer = Catalog.L_STRUCT
	for c in def.get("col", []):
		var b := BoxShape3D.new()
		b.size = c[1]
		door_shape = _shape(b, c[0])
	if def.has("ramp"):
		var v := ConvexPolygonShape3D.new()
		var pts := PackedVector3Array()
		for x in [-0.9, 0.9]:
			for p in [Vector3(x, 0, 1.7), Vector3(x, 1.4, -0.5), Vector3(x, 1.4, -1.7), Vector3(x, 0, -1.7)]:
				pts.append(p)
		v.points = pts
		_shape(v, Vector3.ZERO)
	if def.has("trap"):
		# Nur zum Anvisieren, blockiert niemanden
		collision_layer = Catalog.L_PICKUP
		var b := BoxShape3D.new()
		b.size = def.size
		_shape(b, Vector3(0, 0.3, 0))
	if visual:
		_visual()
	set_open(d[6])

func _shape(s: Shape3D, p: Vector3) -> CollisionShape3D:
	var c := CollisionShape3D.new()
	c.shape = s
	c.position = p
	add_child(c)
	return c

static var stone_mat: StandardMaterial3D

static func make_model(t: String) -> Node3D:
	var d: Dictionary = Catalog.THINGS[t]
	var m := Catalog.fitted(d.model, d.size) if d.has("size") else Catalog.scene(d.model)
	if d.has("textured"):
		stone_look(m)
	return m

## Legt die Steintextur des Sketchfab-Steins über selbst gebautes Mauerwerk.
static func stone_look(m: Node3D) -> void:
	if stone_mat == null:
		var src := Catalog.scene("stone")
		var from: MeshInstance3D = src.find_children("*", "MeshInstance3D", true, false)[0]
		stone_mat = from.mesh.surface_get_material(0).duplicate()
		stone_mat.vertex_color_use_as_albedo = true
		stone_mat.uv1_triplanar = true
		stone_mat.uv1_scale = Vector3.ONE * 0.8
		stone_mat.albedo_color = Color(1.5, 1.5, 1.5)
		src.free()
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = stone_mat

func _visual() -> void:
	model = make_model(type)
	add_child(model)
	if def.has("zoom"):
		model.scale = Vector3.ONE * def.zoom
	model.position.y += def.get("lift", 0.0)
	if def.has("lean"):
		model.rotation_degrees.x = -90
		model.position.y = 0.12
	if def.kind == "node":
		for mi in model.find_children("*", "GeometryInstance3D", true, false):
			mi.visibility_range_end = 170.0
	head = model.find_child("Head", true, false)
	door = model.find_child("Door", true, false)

func set_open(v: bool) -> void:
	open = v
	if def.has("door"):
		door_shape.set_deferred("disabled", v)

func is_wall() -> bool:
	return def.has("wall")

func punch() -> void:
	shake = 0.18

func _process(dt: float) -> void:
	if model == null:
		return
	if shake > 0.0:
		shake -= dt
		model.position.x = sin(shake * 90.0) * 0.03 * maxf(shake, 0) / 0.18
	if door:
		door.rotation.y = lerp_angle(door.rotation.y, 1.75 if open else 0.0, minf(1, dt * 8))
	if head and aim != Vector3.ZERO:
		var want := head.global_transform.looking_at(aim, Vector3.UP).basis.orthonormalized()
		head.global_basis = head.global_basis.orthonormalized().slerp(want, minf(1, dt * 12))
	if def.has("zoom"):
		model.rotation.y += dt * 0.8
