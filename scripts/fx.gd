class_name Fx
extends Node3D
## Kurzlebige Effekte. Auf dem Server ohne Grafik passiert hier nichts.

var visual := true

func sound(n: String, p: Vector3) -> void:
	if visual:
		Sfx.at(n, p, self)

func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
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

func smoke(p: Vector3) -> void:
	if not visual:
		return
	var e := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 0.22
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = blob()
	q.material = m
	e.mesh = q
	e.color = Color(0.85, 0.85, 0.82, 0.5)
	var ramp := Gradient.new()
	ramp.set_color(1, Color(1, 1, 1, 0))
	e.color_ramp = ramp
	e.amount = 22
	e.one_shot = true
	e.explosiveness = 0.9
	e.lifetime = 1.6
	e.spread = 60
	e.initial_velocity_min = 0.1
	e.initial_velocity_max = 0.9
	e.gravity = Vector3(0, 0.25, 0)
	e.position = p
	add_child(e)
	e.emitting = true
	e.finished.connect(e.queue_free)

## Gischtfontäne, wo etwas Großes durch das Wasser bricht
func spout(p: Vector3, size: float, c := Color(0.92, 0.96, 1.0, 0.75)) -> void:
	if not visual or Breaker.spray_mat.is_empty():
		return
	if _spray == null:   # wie die Gischt der Brecher, nur ohne Rücksicht auf das Schiff
		_spray = Breaker.spray_mat[0].duplicate()
		_spray.set_shader_parameter("ship", [Vector4(0, 0, 0, 1e6), Vector4(0, 0, 0, 1e6), Vector4(0, 0, 0, 1e6)])
	var g: Game = get_parent()
	_spray.set_shader_parameter("light", lerpf(1.0, 0.28, smoothstep(0.6, 1.0, g.env.night)) * lerpf(1.0, 0.72, g.weather.cloud) + g.weather.flash * 0.5)
	var e := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 1.8 * size
	q.material = _spray
	e.mesh = q
	e.color = c
	var ramp := Gradient.new()
	ramp.set_color(0, Color.WHITE)
	ramp.set_color(1, Color(1, 1, 1, 0))
	e.color_ramp = ramp
	e.amount = 40
	e.one_shot = true
	e.explosiveness = 0.7
	e.lifetime = 2.2
	e.direction = Vector3.UP
	e.spread = 20
	e.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	e.emission_sphere_radius = 0.8 * size
	e.scale_amount_min = 0.4
	e.scale_amount_max = 1.3
	e.initial_velocity_min = 1.0 * size
	e.initial_velocity_max = 4.5 * size
	e.gravity = Vector3(0, -6.0, 0)
	e.position = p
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(e)
	e.emitting = true
	e.finished.connect(e.queue_free)

static var _spray: ShaderMaterial
static var _blob: GradientTexture2D

## Weicher runder Fleck für Feuer und Rauch
static func blob() -> Texture2D:
	if _blob == null:
		_blob = GradientTexture2D.new()
		_blob.width = 64
		_blob.height = 64
		_blob.fill = GradientTexture2D.FILL_RADIAL
		_blob.fill_from = Vector2(0.5, 0.5)
		_blob.fill_to = Vector2(0.5, 0.0)
		_blob.gradient = Gradient.new()
		_blob.gradient.set_color(0, Color.WHITE)
		_blob.gradient.set_color(1, Color(1, 1, 1, 0))
	return _blob
