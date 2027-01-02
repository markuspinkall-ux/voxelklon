class_name Breaker
extends Node3D
## Ein Brecher trifft den Einmaster: Der Kamm läuft im Meer auf das Schiff zu (Sea zeichnet ihn), an der Bordwand
## schießt Gischt hoch, und Wasser läuft über das Hauptdeck. Wann das geschieht, sagt Waves.breaker, für alle gleich.

const LONG := 11.0     # Hauptdeck, das überspült wird
const MID := 1.5
const FLOW := 5.5      # so lange läuft das Wasser ab

var ship: Thing
var crest := []        # für Sea.crash, leer ohne Brecher
var last := -1
var film: MeshInstance3D
var wet := ShaderMaterial.new()
var mist: CPUParticles3D
var drops: CPUParticles3D
static var spray_mat: Array[ShaderMaterial] = []

const SPRAY := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
uniform sampler2D froth : repeat_enable, filter_linear_mipmap;
uniform vec4 ship[3];    // von der Welt ins Schiff: Unter Deck fliegt keine Gischt
uniform sampler2D hull : repeat_disable, filter_linear;
uniform float light = 1.0;
uniform bool fine = false;
varying float id;
varying float dry;
varying float close;   // ganz nah vor den Augen fast durchsichtig
void vertex() {
	id = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
	vec4 at = vec4(MODEL_MATRIX[3].xyz, 1.0);
	vec3 q = vec3(dot(ship[0], at), dot(ship[1], at), dot(ship[2], at));
	float room = q.z < -4.0 ? 6.3 : 4.3;
	dry = abs(q.x) < 3.1 && abs(q.z) < 9.8 && q.y < room ? 0.0 : 1.0;
	float s = length(MODEL_MATRIX[0].xyz) * dry;
	float a = id * 6.28;
	close = smoothstep(0.6, fine ? 1.2 : 4.5, length(at.xyz - CAMERA_POSITION_WORLD));
	vec2 v = fine ? VERTEX.xy * vec2(0.55, 2.2) : mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(1.0, 0.0, 0.0, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), at);
	VERTEX = (inverse(mat3(MODELVIEW_MATRIX)) * vec3(v * s, 0.0));
}
void fragment() {
	vec4 at = INV_VIEW_MATRIX * vec4(VERTEX, 1.0);   // auch der Rand einer Wolke ragt nicht durch die Bordwand
	vec3 q = vec3(dot(ship[0], at), dot(ship[1], at), dot(ship[2], at));
	if (abs(q.z) < 11.0 && q.y > 0.0 && q.y < (q.z < -4.0 ? 6.2 : 4.3) && abs(q.x) < textureLod(hull, vec2(q.z / 22.0 + 0.5, q.y / 7.0), 0.0).r + 0.12) discard;
	float r = length(UV * 2.0 - 1.0);
	float a = 1.0 - smoothstep(0.2, 1.0, r);
	float shade = 1.0;
	if (!fine) {
		float n = texture(froth, UV * 0.4 + id * 7.0).r * 0.4 + texture(froth, UV * 1.7 + id * 3.0).r * 0.6;
		a *= smoothstep(0.38, 0.68, n + a * 0.1 - (1.0 - COLOR.a) * 0.06);
		shade = mix(0.7, 1.0, smoothstep(0.4, 0.65, n));
	}
	ALBEDO = COLOR.rgb * light * shade;
	ALPHA = clamp(a * COLOR.a, 0.0, 1.0) * dry * close;
}
"""

const FILM := """
shader_type spatial;
render_mode cull_disabled, shadows_disabled;
uniform sampler2D froth : repeat_enable, filter_linear_mipmap;
uniform sampler2D hull : repeat_disable, filter_linear;
uniform vec2 from;       // Richtung, in die das Wasser über das Deck läuft
uniform float since = 0.0;
uniform float light = 1.0;
varying vec3 at;
void vertex() {
	at = VERTEX + vec3(0.0, 0.0, 1.5);
}
void fragment() {
	if (abs(at.x) > textureLod(hull, vec2(at.z / 22.0 + 0.5, 0.63), 0.0).r - 0.22) discard;
	if (abs(at.x) < 0.72 && at.z > 1.55 && at.z < 5.0) discard;   // Luke
	float way = dot(at.xz - vec2(0.0, 1.5), from);
	float reach = abs(from.x) * 3.1 + abs(from.y) * 5.5;
	float front = -reach + since * 7.5;
	float n = texture(froth, at.xz * 0.16 - from * since * 0.22).r * 0.6 + texture(froth, at.xz * 0.6 - from * since * 0.45).r * 0.4;
	float there = smoothstep(0.0, 1.6, front - way + (n - 0.5) * 3.0);
	float gone = 1.0 - smoothstep(1.2, 5.5, since);
	float foam = there * smoothstep(0.6 - gone * 0.16, 0.84 - gone * 0.16, n) * gone;
	vec2 g = vec2(dFdx(n), dFdy(n)) * 3.0;
	NORMAL = normalize(NORMAL + vec3(-g, 0.0));
	ALBEDO = mix(vec3(0.02, 0.07, 0.08), vec3(0.9), foam);
	ROUGHNESS = mix(0.06, 0.8, foam);
	SPECULAR = 0.6;
	ALPHA = there * max(foam * 0.7, 0.42 * (1.0 - smoothstep(2.5, 5.5, since)));
}
"""

static func froth() -> NoiseTexture2D:
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.generate_mipmaps = true
	var n := FastNoiseLite.new()
	n.seed = 11
	n.frequency = 0.03
	n.fractal_octaves = 4
	t.noise = n
	return t

func _ready() -> void:
	if spray_mat.is_empty():
		var tex := froth()
		for fine in [false, true]:
			var m := ShaderMaterial.new()
			m.shader = Shader.new()
			m.shader.code = SPRAY
			m.set_shader_parameter("froth", tex)
			m.set_shader_parameter("fine", fine)
			m.set_shader_parameter("hull", ShipDeck.breadth())
			spray_mat.append(m)
	mist = _burst(spray_mat[0], [140, 240, 360][Cfg.quality], 2.1, 1.3, 3.6, Color(0.9, 0.95, 0.98, 0.55))
	drops = _burst(spray_mat[1], [400, 1000, 1800][Cfg.quality], 2.2, 0.03, 0.11, Color(0.95, 0.98, 1.0, 0.85))
	wet.shader = Shader.new()
	wet.shader.code = FILM
	wet.set_shader_parameter("froth", spray_mat[0].get_shader_parameter("froth"))
	wet.set_shader_parameter("hull", ShipDeck.breadth())
	film = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(6.8, LONG)
	pm.material = wet
	film.mesh = pm
	film.position = Vector3(0, ShipDeck.MAIN + 0.06, MID)
	film.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	film.visible = false
	add_child(film)

func _burst(m: Material, n: int, life: float, small: float, big: float, c: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.material = m
	p.mesh = q
	p.amount = n
	p.lifetime = life
	p.lifetime_randomness = 0.4
	p.one_shot = true
	p.explosiveness = 0.78
	p.emitting = false
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = small
	p.scale_amount_max = big
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.45))
	grow.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = grow
	p.color = c
	var ramp := Gradient.new()
	ramp.set_color(0, Color.WHITE)
	ramp.add_point(0.45, Color(1, 1, 1, 0.8))
	ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0))
	p.color_ramp = ramp
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p

func update(b: Dictionary, _dt: float) -> void:
	crest = []
	film.visible = not b.is_empty() and b.since > 0.0 and b.since < FLOW
	if b.is_empty():
		return
	var g := ship.game
	var t: float = b.since
	var yaw := ship.rotation.y
	var d := Vector2(b.dir.x * cos(yaw) - b.dir.y * sin(yaw), b.dir.x * sin(yaw) + b.dir.y * cos(yaw))   # im Schiff: x rechts, y zum Bug
	var reach := absf(d.x) * 3.2 + absf(d.y) * 9.6
	if t > -4.0 and t < 2.0:
		var way := -reach + (t * Waves.SPEED if t < 0.0 else t * 3.0)
		var tall: float = b.tall * smoothstep(-4.0, -1.6, t) * (1.0 if t < 0.0 else exp(-t * 2.6))
		crest = [Vector4(ship.position.x + b.dir.x * way, ship.position.z + b.dir.y * way, b.dir.x, b.dir.y), Vector4(tall, 17.0, smoothstep(-2.6, -0.8, t), 0)]
	var light := lerpf(1.0, 0.28, smoothstep(0.6, 1.0, g.env.night)) * lerpf(1.0, 0.72, g.weather.cloud) + g.weather.flash * 0.5
	var rows := Sea.rows(ship.model.global_transform)
	if mist.emitting or drops.emitting or film.visible:
		for m in spray_mat:
			m.set_shader_parameter("light", light)
			m.set_shader_parameter("ship", rows)
	wet.set_shader_parameter("since", t)
	wet.set_shader_parameter("from", d)
	if t < 0.0 or t > 1.0 or last == b.nr:
		return
	last = b.nr
	# Aufschlag an der Seite, die der See zugewandt ist
	var broad := absf(d.x) * 9.6 > absf(d.y) * 3.2 * 1.4
	var at := Vector3(-signf(d.x) * 3.7, 3.4, 0.5) if broad else Vector3(0, 3.6, -signf(d.y) * 10.2)
	var size := Vector3(0.4, 1.0, 7.5) if broad else Vector3(2.2, 1.0, 0.6)
	var drift := Vector3(sin(yaw), 0, cos(yaw)) * ship.net_speed
	for p in [mist, drops]:
		p.position = at
		p.emission_box_extents = size
		var up: float = 8.4 + b.tall * 1.2 + (1.5 if p == drops else 0.0)
		var v: Vector3 = ship.global_basis.inverse() * (Vector3(b.dir.x, 0, b.dir.y) * 3.6 + drift + Vector3.UP * up)
		p.direction = v.normalized()
		p.spread = 17.0 if p == mist else 26.0
		p.initial_velocity_min = v.length() * 0.35
		p.initial_velocity_max = v.length() * 1.05
		p.restart()
	for m in spray_mat:
		m.set_shader_parameter("ship", rows)
		m.set_shader_parameter("light", light)
	var own: Player = g.players.get(g.me)
	var below := own != null and g.ship_of(g.me) == ship and own.deck.y < 3.6
	Sfx.at("breaker", ship.to_global(at), g, -7.0 if below else 1.0)
	if own and g.ship_of(g.me) == ship:
		own.shake = maxf(own.shake, 0.22 if below else 0.4)
		# Only the exposed local camera on the moving, affected ship gets wet.
		if g.visual and own.alive() and own.cam != null and own.cam.current \
			and absf(ship.net_speed) >= 0.65 and own.deck.y >= ShipDeck.MAIN - 0.35 \
			and own.deck.y < 9.0 and not Crate.cabin(own.deck) and not ship.data.has("sinking"):
			g.sea_splash.emit(clampf(float(b.tall) * lerpf(0.8, 1.25, Waves.storm), 0.5, 3.5))

