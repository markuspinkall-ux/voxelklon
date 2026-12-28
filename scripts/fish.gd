class_name Fish
extends StaticBody3D
## Fische und Haie rund um die Insel. Der Server bewegt sie, die Clients zeigen sie nur an.

const KINDS := ["fish", "tuna", "shark"]
const COUNT := {"fish": 32, "tuna": 5, "shark": 2}
const ABROAD := {"fish": 14, "tuna": 3, "shark": 1}   # an unbewohnten Inseln
const SPEED := {"fish": 0.9, "tuna": 1.6, "shark": 2.0}
const FLEE := {"fish": 3.4, "tuna": 4.6}
const BITE := 26.0

var id := 0
var kind := "fish"
var game: Game
var isle: Terrain    # die Insel, um die er schwimmt
var hp := 1.0
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var goal := Vector3.ZERO
var level := 0.0     # wie tief er schwimmt, von 0 oben bis 1 am Grund
var speed := 1.0
var scare := 0.0     # Fisch: Restzeit der Flucht
var tired := 0.0     # Fisch: danach kurz erschöpft. Hai: Pause nach Biss oder Treffer
var prey := 0        # Hai: verfolgter Spieler
var mats: Array = []
var swim := 0.0
var flash := 0.0
var anim: AnimationPlayer      # Hai: bewegt sich mit Skelett, die kleinen Fische mit dem Shader
var skin: BaseMaterial3D
var shy := false      # Fisch: hält sich weiter draussen auf
var _last := Vector3.ZERO

const SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform float swim = 0.0;
uniform float len = 1.0;
uniform float flash = 0.0;
void vertex() {
	float k = VERTEX.z / len + 0.5;   // 0 am Kopf, 1 am Schwanz
	VERTEX.x += sin(swim - k * 3.4) * k * k * len * 0.11;
}
void fragment() {
	vec4 c = texture(tex, UV);
	if (c.a < 0.4) discard;
	ALBEDO = c.rgb + vec3(flash * 0.5, 0.0, 0.0);
	ROUGHNESS = 0.45;
}
"""
static var shader: Shader

func _ready() -> void:
	collision_layer = Catalog.L_CRAB
	collision_mask = 0
	var size: Vector3 = {"fish": Vector3(0.4, 0.45, 0.7), "tuna": Vector3(0.5, 0.6, 1.3), "shark": Vector3(0.9, 1.1, 3.8)}[kind]
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	c.shape = b
	add_child(c)
	hp = {"fish": 1.0, "tuna": 30.0, "shark": 90.0}[kind]
	net_pos = position
	goal = position
	_last = position
	if not game.visual:
		return
	var m := Catalog.scene(kind)
	m.position.y = -size.y / 2.0
	add_child(m)
	if kind == "shark":
		return _rig(m)
	if shader == null:
		shader = Shader.new()
		shader.code = SHADER
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 40.0
		for i in mi.mesh.get_surface_count():
			var sm := ShaderMaterial.new()
			sm.shader = shader
			sm.set_shader_parameter("tex", mi.mesh.surface_get_material(i).albedo_texture)
			sm.set_shader_parameter("len", mi.mesh.get_aabb().size.z)
			mi.set_surface_override_material(i, sm)
			mats.append(sm)

func _rig(m: Node3D) -> void:
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 120.0
		skin = mi.mesh.surface_get_material(0).duplicate()
		skin.roughness = 0.55
		mi.material_override = skin
	anim = m.find_child("AnimationPlayer", true, false)
	anim.get_animation("swim").loop_mode = Animation.LOOP_LINEAR
	anim.play("swim")
	anim.seek(randf() * 2.0)

## Maul auf, dann weiter schwimmen
func bite() -> void:
	if anim:
		anim.play("bite", 0.15)
		anim.queue("swim")

func _process(dt: float) -> void:
	if not game.is_server:
		position = position.lerp(net_pos, minf(1, dt * 12))
		rotation.y = lerp_angle(rotation.y, net_yaw, minf(1, dt * 10))
	if mats.is_empty() and anim == null:
		return
	var v := minf(position.distance_to(_last) / maxf(dt, 0.001), 6.0)
	_last = position
	swim += dt * (2.0 + v * 4.0)
	flash = maxf(0.0, flash - dt * 4.0)
	if anim:
		anim.speed_scale = 1.4 if anim.current_animation == "bite" else 0.7 + v * 0.35
		skin.albedo_color = Color(0.72 + flash * 0.28, 0.72 - flash * 0.4, 0.72 - flash * 0.4)
		return
	for m in mats:
		m.set_shader_parameter("swim", swim)
		m.set_shader_parameter("flash", flash)

## Abstand vom Ufer, in dem er sich aufhält. Flaches Wasser zum Waten reicht bis etwa 8 m hinaus.
func out() -> float:
	match kind:
		"fish": return game.rng.randf_range(8.0, 15.0) if shy else game.rng.randf_range(3.5, 8.0)
		"tuna": return game.rng.randf_range(9.0, 24.0)
	return game.rng.randf_range(16.0, 32.0)

## Ort im Wasser vor der Küste. out: Abstand vom Ufer
func _sea(a: float, out: float) -> Vector3:
	return _depth(isle.coast_at(a, out))

func _depth(p: Vector3) -> Vector3:
	var ground := isle.height(p.x, p.z)
	var want := lerpf(Terrain.WATER - 0.55, ground + 0.5, level)
	if kind == "shark":
		# Auf der Jagd auf Höhe der Beute, bei Schwimmern oben schaut die Flosse heraus
		var q: Player = game.players.get(prey)
		want = minf(q.net_pos.y + 0.8, Terrain.WATER - 0.45) if q else Terrain.WATER - 1.6
	return Vector3(p.x, maxf(want, minf(ground + 0.35, Terrain.WATER - 0.35)), p.z)

func roam() -> void:
	level = game.rng.randf()
	var a := isle.angle_of(position) + game.rng.randf_range(-0.5, 0.5)
	goal = _sea(a, out())

func hurt(dmg: float, by: Vector3) -> void:
	hp -= dmg
	if kind == "shark":
		# Ein Treffer hält ihn auf Abstand, nach mehreren verschwindet er für längere Zeit
		prey = 0
		tired = 7.0
		if hp <= 0.0:
			hp = 90.0
			tired = 240.0
		_away(by, 30.0)
	else:
		scare = 0.0
		_flee(by)

func _away(from: Vector3, d: float) -> void:
	var dir := (position - from) * Vector3(1, 0, 1)
	var p := position + dir.normalized() * d
	goal = _wet(p)

func _wet(p: Vector3) -> Vector3:
	var a := isle.angle_of(p)
	return _sea(a, clampf(isle.from_mid(p) - isle.shore(a), 3.5 if kind != "shark" else 6.0, 45.0))

func _flee(by: Vector3) -> void:
	if scare > 0.0 or tired > 0.0:
		return
	scare = 1.3
	_away(by + Vector3(game.rng.randf_range(-1.5, 1.5), 0, game.rng.randf_range(-1.5, 1.5)), 8.0)

## Haie greifen nur an, wer tief genug im Wasser ist
func _in_reach(p: Player) -> bool:
	return game.stats.has(p.peer) and game.stats[p.peer].alive and p.net_pos.y < Terrain.WATER - 0.75 \
		and isle.height(p.net_pos.x, p.net_pos.z) < Terrain.WATER - 0.75

func think(dt: float) -> void:
	scare -= dt
	tired -= dt
	speed = SPEED[kind]
	if kind == "shark":
		_hunt()
	else:
		for p in game.players.values():
			if p.net_pos.distance_to(position) < (1.9 if kind == "fish" else 2.8) and p.net_pos.y < Terrain.WATER:
				_flee(p.net_pos)
		if scare > 0.0:
			speed = FLEE[kind]
			if scare < dt * 1.5:
				tired = 2.5
	var step := (goal - position) * Vector3(1, 0, 1)
	if step.length() < 0.6:
		if prey == 0:
			roam()
		return
	# In einem Bogen schwimmen statt auf der Stelle zu drehen
	var yaw := atan2(-step.x, -step.z)
	rotation.y = lerp_angle(rotation.y, yaw, minf(1.0, dt * (5.0 if scare > 0.0 or prey != 0 else 2.0)))
	var dir := -global_basis.z if absf(angle_difference(rotation.y, yaw)) < 1.2 else step.normalized()
	var to := position + dir * minf(speed * dt, step.length())
	to.y = move_toward(position.y, _depth(to).y, dt * 1.2)
	position = to

func _hunt() -> void:
	if tired > 0.0:
		speed = 4.5 if tired > 4.0 else 2.0
		return
	var p: Player = game.players.get(prey)
	if p == null or not _in_reach(p) or p.net_pos.distance_to(position) > 28.0:
		prey = 0
		for q in game.players.values():
			if _in_reach(q) and q.net_pos.distance_to(position) < 20.0:
				prey = q.peer
				game.warn_shark(q.peer)
				break
		p = game.players.get(prey)
	if p == null:
		return
	speed = 4.0
	goal = p.net_pos
	var flat := (p.net_pos - position) * Vector3(1, 0, 1)
	if flat.length() < 2.3 and absf(p.net_pos.y + 0.8 - position.y) < 1.6:
		game.shark_bites(self, prey)
		prey = 0
		tired = 7.0
		_away(p.net_pos, 18.0)
