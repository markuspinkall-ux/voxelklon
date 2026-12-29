class_name NavyArchitecture
extends RefCounted
## Reusable, original Royal Navy-inspired colonial architecture kit.
## Models have a local ground origin; the caller positions them on terrain.
## Static bodies are constructed on both client and dedicated server.

const KINDS := ["fort", "watchtower", "barracks", "headquarters", "warehouse", "chapel"]
const STONE := Color("#d5c5a6")
const TRIM := Color("#aba08b")
const ROOF := Color("#a25a3e")
const SLATE := Color("#455965")
const WOOD := Color("#73543c")
const BLUE := Color("#293f57")
const GLASS := Color("#303338")

static func build(kind: String) -> Node3D:
	var root := Node3D.new()
	root.name = kind.capitalize()
	match kind:
		"fort":
			_fort(root)
		"watchtower":
			_tower(root)
		"headquarters":
			_house(root, 12.0, 7.0, 8.0, SLATE, 2)
		"barracks":
			_house(root, 15.0, 3.8, 6.0, ROOF, 1)
		"warehouse":
			_house(root, 11.0, 4.5, 8.0, ROOF, 1)
			_box(root, Vector3(0, 1.5, -4.08), Vector3(2.8, 3, 0.18), WOOD, false)
		"chapel":
			_house(root, 6.0, 4.5, 10.0, ROOF, 1)
			_box(root, Vector3(0, 6.0, -4.0), Vector3(2.5, 3.0, 2.0), STONE)
			_box(root, Vector3(0, 7.75, -4.0), Vector3(0.18, 1.5, 0.18), WOOD, false)
			_box(root, Vector3(0, 8.0, -4.0), Vector3(0.9, 0.18, 0.18), WOOD, false)
	return root

static func _mat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material

static func _box(root: Node3D, at: Vector3, size: Vector3, color: Color, solid := true, bank := 0.0) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _mat(color)
	node.position = at
	node.rotation.z = bank
	root.add_child(node)
	if solid:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		body.position = at
		body.rotation.z = bank
		body.add_child(shape)
		root.add_child(body)

static func _house(root: Node3D, w: float, h: float, d: float, roof: Color, floors: int) -> void:
	_box(root, Vector3(0, h * 0.5, 0), Vector3(w, h, d), STONE)
	_box(root, Vector3(0, 0.24, 0), Vector3(w + 0.35, 0.48, d + 0.35), TRIM)
	_box(root, Vector3(0, h - 0.15, 0), Vector3(w + 0.4, 0.3, d + 0.4), TRIM)
	var rise := w * 0.22
	var angle := atan2(rise, w * 0.5)
	var slope := sqrt(pow(w * 0.5 + 0.3, 2) + pow(rise, 2))
	_box(root, Vector3(-w * 0.25, h + rise * 0.5, 0), Vector3(slope, 0.28, d + 0.6), roof, true, angle)
	_box(root, Vector3(w * 0.25, h + rise * 0.5, 0), Vector3(slope, 0.28, d + 0.6), roof, true, -angle)
	_box(root, Vector3(0, 1.15, -d * 0.5 - 0.07), Vector3(1.35, 2.3, 0.14), WOOD, false)
	for floor_no in floors:
		var y := (float(floor_no) + 0.6) * h / floors
		for i in [-2, -1, 1, 2]:
			var x := float(i) * w / 5.2
			for side in [-1, 1]:
				var z := float(side) * (d * 0.5 + 0.08)
				_box(root, Vector3(x, y, z), Vector3(0.92, 1.2, 0.16), BLUE, false)
				_box(root, Vector3(x, y, z + float(side) * 0.09), Vector3(0.55, 0.9, 0.04), GLASS, false)
				_box(root, Vector3(x, y, z + float(side) * 0.12), Vector3(0.07, 0.9, 0.05), TRIM, false)
				_box(root, Vector3(x, y, z + float(side) * 0.12), Vector3(0.55, 0.07, 0.05), TRIM, false)

static func _tower(root: Node3D) -> void:
	_box(root, Vector3(0, 3.0, 0), Vector3(4.0, 6.0, 4.0), STONE)
	_box(root, Vector3(0, 6.0, 0), Vector3(5.0, 0.5, 5.0), TRIM)
	for x in [-2.0, 2.0]:
		for z in [-2.0, 2.0]:
			_box(root, Vector3(x, 6.8, z), Vector3(0.65, 1.5, 0.65), STONE)
	_box(root, Vector3(0, 7.65, 0), Vector3(5.1, 0.35, 5.1), ROOF)
	_box(root, Vector3(0, 1.1, -2.05), Vector3(1.0, 2.2, 0.12), WOOD, false)

static func _fort(root: Node3D) -> void:
	# Leave a gateway between two front walls; parapets have actual collision.
	for side in [-1, 1]:
		var s := float(side)
		_box(root, Vector3(s * 5.3, 2.5, -8.0), Vector3(7.4, 5, 1.8), STONE)
		_box(root, Vector3(s * 8.0, 2.5, 0), Vector3(1.8, 5, 16), STONE)
	_box(root, Vector3(0, 2.5, 8.0), Vector3(16, 5, 1.8), STONE)
	_box(root, Vector3(0, 4.15, -8.0), Vector3(3.2, 1.6, 1.8), TRIM)
	for i in range(-3, 4):
		_box(root, Vector3(float(i) * 2.2, 5.4, 8), Vector3(1.0, 0.8, 1.8), TRIM)
		if i != 0:
			_box(root, Vector3(float(i) * 2.2, 5.4, -8), Vector3(1.0, 0.8, 1.8), TRIM)
	for x in [-8.0, 8.0]:
		for z in [-8.0, 8.0]:
			_box(root, Vector3(x, 3.3, z), Vector3(3.4, 6.6, 3.4), STONE)
			_box(root, Vector3(x, 6.7, z), Vector3(3.8, 0.4, 3.8), TRIM)
