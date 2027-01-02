class_name LensSpray
extends Control
## Client-only droplets from a real wave impact. Small screen-reading quads
## refract the world below the HUD; no full-screen loop or persistent wetness.
const LIMIT := 32
const DROP_SHADER := """
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float opacity = 1.0;
uniform float run = 0.0;
void fragment() {
	vec2 p = (UV - vec2(0.5, 0.61)) / vec2(0.39, 0.29);
	float d = length(p);
	float body = 1.0 - smoothstep(0.88, 1.01, d);
	vec2 t = (UV - vec2(0.5, 0.30)) / vec2(0.11, 0.29);
	float trail = (1.0 - smoothstep(0.62, 1.0, length(t))) * run;
	float mask = max(body, trail * 0.55);
	vec2 offset = p * vec2(4.5, 6.0) * SCREEN_PIXEL_SIZE
		* (1.0 - smoothstep(0.1, 1.0, d));
	vec3 refracted = texture(screen, clamp(SCREEN_UV + offset, vec2(0.001), vec2(0.999))).rgb;
	float rim = smoothstep(0.62, 0.94, d) * body;
	float gleam = exp(-dot((p+vec2(0.34,0.42))*vec2(4.0,5.0),
		(p+vec2(0.34,0.42))*vec2(4.0,5.0)));
	float bottom = smoothstep(0.12, 0.82, p.y) * rim;
	vec3 color = mix(refracted, vec3(0.03,0.12,0.17), bottom * 0.36);
	color = mix(color, vec3(0.9,0.97,1.0), clamp(gleam*0.85 + rim*(1.0-bottom)*0.27,0.0,0.85));
	COLOR = vec4(color, mask * opacity * (0.50 + rim*0.24 + gleam*0.23));
}
"""
var drops: Array[Dictionary] = []
var shader := Shader.new()
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	shader.code = DROP_SHADER
	rng.randomize()
	set_process(false)

func splash(strength: float) -> void:
	if strength <= 0.0 or size.x < 1.0 or size.y < 1.0:
		return
	var count := clampi(roundi(8.0 + strength * 5.0), 8, 24)
	for i in count:
		if drops.size() >= LIMIT:
			var old: Dictionary = drops.pop_front()
			old.node.hide()
			old.node.queue_free()
		var rect := ColorRect.new()
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := ShaderMaterial.new()
		m.shader = shader
		rect.material = m
		add_child(rect)
		var radius := rng.randf_range(7.0, 17.0) * lerpf(0.85, 1.15, clampf(strength / 3.0, 0.0, 1.0))
		var at := Vector2(rng.randf_range(0.025, 0.975), rng.randf_range(0.025, 0.75))
		var life := rng.randf_range(3.0, 6.3)
		var drop := {"node":rect, "at":at, "age":0.0, "life":life, "radius":radius,
			"delay":rng.randf_range(0.2,0.95), "speed":rng.randf_range(14.0,40.0),
			"slide":rng.randf_range(-4.0,4.0), "alpha":rng.randf_range(0.65,0.96)}
		drops.append(drop)
		_place(drop)
	set_process(true)

func _place(d: Dictionary) -> void:
	var r: ColorRect = d.node
	var run := smoothstep(float(d.delay), float(d.delay)+1.2, float(d.age))
	var fade := 1.0 - smoothstep(float(d.life)*0.65, float(d.life), float(d.age))
	r.size = Vector2(d.radius*2.0, d.radius*lerpf(2.1,4.5,run))
	r.position = d.at * size - r.size * Vector2(0.5,0.61)
	r.material.set_shader_parameter("run", run)
	r.material.set_shader_parameter("opacity", fade * float(d.alpha))

func _process(dt: float) -> void:
	advance(dt)

func advance(dt: float) -> void:
	var extent := size.max(Vector2.ONE)
	for i in range(drops.size()-1,-1,-1):
		var d: Dictionary = drops[i]
		d.age += dt
		if d.age > d.delay:
			var run := smoothstep(float(d.delay),float(d.delay)+1.2,float(d.age))
			d.at += Vector2(d.slide, d.speed * (0.7+run)) * dt / extent
		if d.age >= d.life or d.at.y > 1.15:
			d.node.hide()
			d.node.queue_free()
			drops.remove_at(i)
		else:
			_place(d)
	if drops.is_empty():
		set_process(false)

func clear() -> void:
	for d in drops:
		d.node.hide()
		d.node.queue_free()
	drops.clear()
	set_process(false)
