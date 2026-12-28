class_name Parrots
extends Node3D
## Papageien auf der Insel, an der man gerade ist: Sie sitzen in den Palmen, rufen und fliegen von Krone zu Krone.
## Reine Zierde, deshalb rechnet jeder Rechner seine eigenen.

const COUNT := 5
const CROWN := 7.15      # so hoch sitzt man auf einer Palme
const SPEED := 7.0
const SHY := 5.5         # wer näher kommt, scheucht sie auf

var game: Game
var isle: Terrain
var birds := []
var call_t := 6.0

class Bird:
	var node: Node3D
	var anim: AnimationPlayer
	var tree := 0
	var wait := 0.0
	var way: Curve3D      # leer: er sitzt
	var gone := 0.0       # so weit ist er schon geflogen

	func show_(flying: bool) -> void:
		if anim == null:
			return
		for w in (["fly"] if flying else ["iddle01", "iddle", "idle"]):
			for n in anim.get_animation_list():
				if w in n.to_lower():
					anim.play(n, 0.25)
					return

static func present() -> bool:
	return ResourceLoader.exists("res://models/parrot.glb")

func _ready() -> void:
	for i in COUNT:
		var b := Bird.new()
		b.node = Catalog.scene("parrot") if present() else Node3D.new()
		b.anim = b.node.find_child("AnimationPlayer", true, false)
		if b.anim:
			for n in b.anim.get_animation_list():
				b.anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		for mi in b.node.find_children("*", "GeometryInstance3D", true, false):
			mi.visibility_range_end = 130.0
		add_child(b.node)
		birds.append(b)

func _palms() -> Array:
	return game.things.values().filter(func(t): return t.type == "palm" and game.isle_of(t.position) == isle)

static func perch(palm: Thing) -> Vector3:
	return palm.to_global(Vector3(0, CROWN, 0))

## Auf eine Insel setzen
func settle(on: Terrain) -> void:
	isle = on
	var palms := _palms()
	palms.shuffle()
	for i in birds.size():
		var b: Bird = birds[i]
		b.node.visible = i < palms.size()
		b.way = null
		b.wait = randf_range(3.0, 25.0)
		b.tree = palms[i].id if b.node.visible else 0
		if b.node.visible:
			b.node.position = perch(palms[i])
			b.node.rotation = Vector3(0, randf() * TAU, 0)
		b.show_(false)

func fly(b: Bird) -> void:
	var from := b.node.position
	var free := _palms().filter(func(t): return t.id != b.tree and birds.all(func(o): return o.tree != t.id) and t.position.distance_to(from) > 12.0)
	if free.is_empty():
		b.wait = 5.0
		return
	var palm: Thing = free.pick_random()
	b.tree = palm.id
	var to := perch(palm)
	var side := (to - from).cross(Vector3.UP).normalized() * randf_range(-14.0, 14.0)
	var high := Vector3.UP * randf_range(4.0, 9.0)
	b.way = Curve3D.new()
	b.way.add_point(from, Vector3.ZERO, (to - from) * 0.15 + high * 0.6)
	b.way.add_point(from.lerp(to, 0.5) + side + high, (from - to) * 0.2, (to - from) * 0.2)
	b.way.add_point(to, (from - to) * 0.15 + Vector3.UP * 2.0, Vector3.ZERO)
	b.gone = 0.0
	b.show_(true)

## Ein Schuss scheucht alle in der Nähe auf
func scare(at: Vector3, r: float) -> void:
	for b in birds:
		if b.node.visible and b.way == null and b.node.position.distance_to(at) < r:
			fly(b)

func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if not game.ready_to_play or cam == null:
		return
	var near := game.isle_of(cam.global_position)
	if near.state == Terrain.AWAKE and near != isle:
		settle(near)
	if isle == null:
		return
	var dark := game.daytime() > 0.52
	for b in birds:
		if b.node.visible:
			_bird(b, dt, cam.global_position, dark)
	call_t -= dt
	if call_t <= 0.0:
		call_t = randf_range(9.0, 28.0)
		var some := birds.filter(func(b): return b.node.visible and b.node.position.distance_to(cam.global_position) < 70.0)
		if not dark and not some.is_empty():
			Sfx.at("parrot", some.pick_random().node.position, game, -6.0)

func _bird(b: Bird, dt: float, eye: Vector3, dark: bool) -> void:
	if b.way == null:
		b.wait -= dt
		if not game.things.has(b.tree) or b.node.position.distance_to(eye) < SHY or (b.wait <= 0.0 and not dark):
			fly(b)
		return
	b.gone += dt * SPEED
	var full := b.way.get_baked_length()
	var p := b.way.sample_baked(minf(b.gone, full))
	var ahead := b.way.sample_baked(minf(b.gone + 0.6, full)) - p
	b.node.position = p
	if ahead.length() > 0.05:
		b.node.rotation.y = lerp_angle(b.node.rotation.y, atan2(ahead.x, ahead.z), minf(1.0, dt * 6.0))
	if b.gone >= full:
		b.way = null
		b.wait = randf_range(12.0, 45.0)
		b.show_(false)
