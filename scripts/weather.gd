class_name Weather
extends Node3D
## Wechselndes Wetter: klar, bewölkt, Regen, Gewitter. Es folgt allein aus der Welt und der Uhrzeit,
## deshalb haben alle Mitspieler dasselbe Wetter und sehen dieselben Blitze, ohne dass etwas übertragen wird.

enum {CLEAR, CLOUDS, RAIN, STORM}
const NAMES := ["", "bewölkt", "Regen", "Gewitter"]
const SPAN := 200.0    # so lange hält ein Wetter an, in Sekunden
const TURN := 35.0     # und so lange dauert der Wechsel
const LOOK := [[0.0, 0.0, 0.0], [0.6, 0.0, 0.0], [0.82, 0.7, 0.0], [1.0, 1.0, 1.0]]   # Wolken, Regen, Gewitter
const WINDOW := 7.0    # in jedem dieser Abschnitte höchstens ein Blitz
const BOX := 24        # Kantenlänge des Raums um die Kamera, in dem Tropfen fallen

var game: Game
var cloud := 0.0
var rain := 0.0
var storm := 0.0
var flash := 0.0
var drops: MultiMeshInstance3D
var mat := ShaderMaterial.new()
var roofs := PackedFloat32Array()   # Höhe des Dachs oder Bodens über jedem Quadratmeter rund um die Kamera
var roof_tex: ImageTexture
var scan := 0
var covered := 0.0
var soaked := 0.0       # nasser Boden, trocknet langsam
var sound: AudioStreamPlayer
var last_window := -1
var bolt: MeshInstance3D
var due := []           # Donner unterwegs: [Zeit bis dahin, Name, Lautstärke]

## Wetter zu einer Uhrzeit
static func kind(world: int, clock: float) -> int:
	if Net.args.has("wetter"):   # zum Ausprobieren: --wetter=3
		return clampi(int(Net.args.wetter), 0, 3)
	var slot := int(clock / SPAN)
	if slot < 2:
		return CLEAR   # wer strandet, wacht in der Sonne auf
	var n := absi(hash("%d Wetter %d" % [world, slot])) % 100
	return CLEAR if n < 52 else (CLOUDS if n < 68 else (RAIN if n < 88 else STORM))

## Wolken, Regen und Gewitter von 0 bis 1, mit weichem Übergang
static func mood(world: int, clock: float) -> Vector3:
	var a: Array = LOOK[kind(world, maxf(clock - SPAN, 0.0))]
	var b: Array = LOOK[kind(world, clock)]
	var f := smoothstep(0.0, TURN, fmod(clock, SPAN))
	return Vector3(a[0], a[1], a[2]).lerp(Vector3(b[0], b[1], b[2]), f)

const DROPS := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
uniform sampler2D roofs : filter_nearest, repeat_enable;
uniform float rain = 0.0;
uniform float light = 1.0;
uniform vec3 eye;
varying float fade;
float h(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
void vertex() {
	float id = float(INSTANCE_ID);
	vec3 box = vec3(24.0, 16.0, 24.0);
	float speed = 15.0 + h(id + 3.0) * 4.0;
	vec3 p = vec3(h(id) * 24.0, h(id + 7.7) * 16.0 - TIME * speed, h(id + 1.3) * 24.0);
	p.x += TIME * 1.5;
	p = mod(p - eye, box) - box * 0.5 + eye;
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), p - eye) + vec3(0.0001));
	float far = length(p.xz - eye.xz);
	float roof = texture(roofs, floor(p.xz) / 24.0 + 0.5 / 24.0).r;
	bool dry = p.y - 0.15 < roof || p.y < 0.0 || h(id + 5.1) > rain;
	fade = (1.0 - smoothstep(8.0, 12.0, far)) * smoothstep(0.3, 1.2, far);
	VERTEX = dry ? vec3(0.0, -1000.0, 0.0) : p + side * VERTEX.x * (0.6 + far * 0.12) + vec3(0.1, 1.0, 0.0) * VERTEX.y;
}
void fragment() {
	ALBEDO = vec3(0.72, 0.8, 0.88) * light;
	ALPHA = fade * 0.34 * (1.0 - abs(UV.x * 2.0 - 1.0));
}
"""

func _ready() -> void:
	roofs.resize(BOX * BOX)
	roofs.fill(-100.0)
	roof_tex = ImageTexture.create_from_image(_roof_image())
	mat.shader = Shader.new()
	mat.shader.code = DROPS
	mat.set_shader_parameter("roofs", roof_tex)
	var q := QuadMesh.new()
	q.size = Vector2(0.014, 0.62)
	q.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.instance_count = [1500, 3600, 6500][Cfg.quality]
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
	drops = MultiMeshInstance3D.new()
	drops.multimesh = mm
	drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drops.custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
	drops.visible = false
	add_child(drops)
	bolt = MeshInstance3D.new()
	bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bolt)
	if DisplayServer.get_name() != "headless":
		sound = AudioStreamPlayer.new()
		sound.stream = load("res://sounds/rain.ogg")
		sound.stream.loop = true
		sound.bus = "Ton"
		add_child(sound)

func _roof_image() -> Image:
	return Image.create_from_data(BOX, BOX, false, Image.FORMAT_RF, roofs.to_byte_array())

func _process(dt: float) -> void:
	var m := mood(game.world, game.clock)
	cloud = m.x
	rain = m.y
	storm = m.z
	flash = maxf(0.0, flash - dt * 3.5)
	bolt.visible = flash > 0.55
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	drops.visible = rain > 0.01 and cam.global_position.y > Terrain.WATER
	mat.set_shader_parameter("rain", rain)
	soaked = move_toward(soaked, float(rain > 0.3), dt / 25.0)
	if Terrain.ground_mat:
		Terrain.ground_mat.set_shader_parameter("soaked", soaked)
	mat.set_shader_parameter("eye", cam.global_position)
	mat.set_shader_parameter("light", lerpf(1.0, 0.3, smoothstep(0.6, 1.0, game.env.night)) + flash)
	if sound:
		var loud := rain * lerpf(1.0, 0.32, covered) * lerpf(1.0, 0.12, game.env.cave)
		sound.volume_db = linear_to_db(maxf(loud, 0.0001)) - 4.0
		if (loud > 0.01) != sound.playing:
			sound.playing = loud > 0.01
	_lightning(dt, cam.global_position)

func _physics_process(dt: float) -> void:
	if rain <= 0.01:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	var x0 := floori(eye.x) - BOX / 2
	var z0 := floori(eye.z) - BOX / 2
	var space := get_world_3d().direct_space_state
	for i in 40:   # in einer Viertelsekunde ist der ganze Umkreis abgetastet
		scan = (scan + 1) % (BOX * BOX)
		var x := x0 + scan % BOX
		var z := z0 + scan / BOX
		roofs[posmod(z, BOX) * BOX + posmod(x, BOX)] = _roof(space, x + 0.5, z + 0.5, eye.y)
	roof_tex.update(_roof_image())
	covered = move_toward(covered, float(_roof(space, eye.x, eye.z, eye.y) > eye.y + 0.2), dt * 2.0)

func _roof(space: PhysicsDirectSpaceState3D, x: float, z: float, y: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, y + 26.0, z), Vector3(x, y - 10.0, z), Catalog.SOLID)
	var hit := space.intersect_ray(q)
	return hit.position.y if not hit.is_empty() else -100.0

## Blitze stehen mit der Uhrzeit fest. Der Donner kommt so viel später, wie der Schall braucht.
func _lightning(dt: float, eye: Vector3) -> void:
	for i in range(due.size() - 1, -1, -1):
		due[i][0] -= dt
		if due[i][0] <= 0.0:
			Sfx.thunder(due[i][1], due[i][2] - 9.0 * maxf(covered, game.env.cave))
			due.remove_at(i)
	if storm < 0.5:
		return
	var n := int(game.clock / WINDOW)
	var h := absi(hash("%d Blitz %d" % [game.world, n]))
	if n == last_window or h % 100 >= 55 or fmod(game.clock, WINDOW) < float(h / 100 % 60) / 10.0:
		return
	last_window = n
	var far := 90.0 + float(h / 7000 % 1000)
	strike(eye, float(h / 11 % 628) / 100.0, far)

func strike(eye: Vector3, a: float, far: float) -> void:
	flash = lerpf(1.0, 0.7, clampf(far / 1100.0, 0.0, 1.0))
	due.append([far / 343.0, "thunder" if far < 420.0 else "rumble", lerpf(2.0, -11.0, clampf(far / 1100.0, 0.0, 1.0))])
	# Ein gezackter Blitz mit ein paar Ästen
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(far * 100.0)
	var foot := eye + Vector3(cos(a), 0, sin(a)) * far
	foot.y = 0.0
	var side := Vector3(-sin(a), 0, cos(a))
	var top := far * 0.55 + 90.0
	_branch(st, rng, foot + Vector3.UP * top + side * rng.randf_range(-0.2, 0.2) * top, foot, side, far * 0.0035 + 0.25, 0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.6, 1.7, 2.0)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	st.set_material(m)
	bolt.mesh = st.commit()

func _branch(st: SurfaceTool, rng: RandomNumberGenerator, from: Vector3, to: Vector3, side: Vector3, wide: float, depth: int) -> void:
	var n := 16 if depth == 0 else 7
	var last := from
	var bend := from.distance_to(to) * 0.035
	for i in range(1, n + 1):
		var f := float(i) / n
		var p := from.lerp(to, f) + (side * rng.randf_range(-1, 1) + Vector3.UP * rng.randf_range(-0.4, 0.4)) * bend * float(i < n)
		var w := side * wide * lerpf(1.0, 0.35, f)
		for v in [last - w, last + w, p + w, last - w, p + w, p - w]:
			st.add_vertex(v)
		if depth < 2 and i > 2 and i < n and rng.randf() < 0.3:
			_branch(st, rng, p, p + (Vector3.DOWN + side * rng.randf_range(-1.3, 1.3)) * from.distance_to(to) * rng.randf_range(0.14, 0.3), side, wide * 0.5, depth + 1)
		last = p
