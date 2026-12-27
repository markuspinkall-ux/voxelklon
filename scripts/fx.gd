class_name Fx
extends Node3D
## Kurzlebige Effekte. Auf dem Server ohne Grafik passiert hier nichts.

var visual := true
var ships: Array = []

func sound(n: String, p: Vector3) -> void:
	if visual:
		Sfx.at(n, p, self)

func _flat(c: Color, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m

func puff(p: Vector3, c: Color, n: int) -> void:
	if not visual:
		return
	var e := CPUParticles3D.new()
	var b := BoxMesh.new()
	b.size = Vector3.ONE * 0.07
	b.material = _flat(c)
	e.mesh = b
	e.amount = n
	e.one_shot = true
	e.explosiveness = 0.95
	e.lifetime = 0.8
	e.direction = Vector3.UP
	e.spread = 75
	e.initial_velocity_min = 1.0
	e.initial_velocity_max = 4.0
	e.gravity = Vector3(0, -9, 0)
	e.position = p
	add_child(e)
	e.emitting = true
	e.finished.connect(e.queue_free)

func tracer(from: Vector3, to: Vector3, c: Color) -> void:
	if not visual or from.distance_to(to) < 0.3:
		return
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.018, 0.018, from.distance_to(to))
	b.material = _flat(c, 3.0)
	b.material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.mesh = b
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	var up := Vector3.UP if absf((to - from).normalized().y) < 0.98 else Vector3.RIGHT
	m.look_at_from_position((from + to) / 2, to, up)
	get_tree().create_timer(0.05).timeout.connect(m.queue_free)

func flash(p: Vector3) -> void:
	if not visual:
		return
	var l := OmniLight3D.new()
	l.light_color = Color(1, 0.8, 0.45)
	l.light_energy = 3.0
	l.omni_range = 6.0
	l.position = p
	add_child(l)
	get_tree().create_timer(0.05).timeout.connect(l.queue_free)

func bolt(p: Vector3) -> Node3D:
	if not visual:
		return null
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.13
	s.height = 0.26
	s.radial_segments = 8
	s.rings = 4
	s.material = _flat(Color(0.4, 1, 0.5), 4.0)
	m.mesh = s
	var l := OmniLight3D.new()
	l.light_color = Color(0.4, 1, 0.5)
	l.omni_range = 5
	m.add_child(l)
	m.position = p
	add_child(m)
	return m

func missile(p: Vector3) -> Node3D:
	if not visual:
		return null
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.11, 0.11, 0.6)
	b.material = _flat(Color(0.75, 0.75, 0.72), 0.3)
	m.mesh = b
	var fire := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.12
	s.height = 0.5
	s.radial_segments = 8
	s.rings = 4
	s.material = _flat(Color(1, 0.6, 0.2), 5.0)
	fire.mesh = s
	fire.rotation.x = PI / 2
	fire.position.z = 0.45
	m.add_child(fire)
	var l := OmniLight3D.new()
	l.light_color = Color(1, 0.6, 0.25)
	l.omni_range = 7
	l.position.z = 0.6
	m.add_child(l)
	m.position = p
	add_child(m)
	return m

func boom(p: Vector3) -> void:
	if not visual:
		return
	puff(p, Color(1, 0.6, 0.2), 26)
	puff(p, Color(0.25, 0.24, 0.23), 18)
	var l := OmniLight3D.new()
	l.light_color = Color(1, 0.65, 0.3)
	l.light_energy = 7.0
	l.omni_range = 13.0
	l.position = p + Vector3.UP * 0.5
	add_child(l)
	var t := l.create_tween()
	t.tween_property(l, "light_energy", 0.0, 0.35)
	t.tween_callback(l.queue_free)
	sound("boom", p)

func ufos(places: Array) -> void:
	if not visual:
		return
	for s in ships:
		s.queue_free()
	ships.clear()
	for p in places:
		var u := Catalog.scene("ufo")
		u.position = p + Vector3.UP * 15
		var spot := SpotLight3D.new()
		spot.rotation_degrees.x = -90
		spot.light_color = Color(0.5, 1, 0.6)
		spot.light_energy = 14
		spot.spot_range = 26
		spot.spot_angle = 28
		u.add_child(spot)
		add_child(u)
		ships.append(u)

func _process(dt: float) -> void:
	for s in ships:
		s.rotation.y += dt * 0.6
