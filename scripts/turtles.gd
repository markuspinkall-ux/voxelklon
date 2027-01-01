class_name Turtles
extends Node3D
## Meeresschildkröten an den Riffen der nächsten Insel, friedlich und nicht jagdbar. Sie ziehen ihre Runden über den Korallen und
## tauchen zum Luftholen auf. Ihr Weg folgt allein aus der Spielzeit, so sehen alle Mitspieler dasselbe.

const COUNT := 3
const ROUND := 130.0       # Sekunden für eine Runde um das Riff
const BREATH := 75.0       # Sekunden von einem Luftholen zum nächsten
const UP := 9.0            # so lange bleibt sie oben
const CLEAR := 0.42        # Abstand über Grund und Fels
const SEEN := 60.0
const SHY := 1.6           # näher lässt sie niemanden heran

const SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D bump : hint_normal, filter_linear_mipmap_anisotropic;
uniform float beat = 0.0;
uniform float power = 1.0;
uniform float steer = 0.0;
uniform float nod = 0.0;
vec2 turn(vec2 v, float a) { return vec2(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a)); }
void vertex() {
	float side = VERTEX.x < 0.0 ? -1.0 : 1.0;
	// Vorderflossen: großer Schlag um die Schulter, die Spitze folgt später, dabei kippt das Blatt
	float r = COLOR.r;
	float grip = smoothstep(0.0, 0.3, r);
	float a = (sin(beat - r * 1.1) * 0.62 * power + 0.12) * grip * side;
	float twist = cos(beat - r * 1.1) * 0.45 * power * grip;
	vec3 hub = vec3(0.235 * side, 0.004, -0.235);
	vec3 v = VERTEX - hub;
	v.yz = turn(v.yz, -twist);
	v.xy = turn(v.xy, a);
	v.xz = turn(v.xz, (cos(beat - 0.6) * 0.2 * power + 0.1) * grip * side);
	VERTEX = mix(VERTEX, v + hub, step(0.0001, r));
	NORMAL.yz = turn(NORMAL.yz, -twist);
	NORMAL.xy = turn(NORMAL.xy, a);
	// Hinterflossen steuern
	float h = smoothstep(0.0, 1.0, COLOR.g);
	VERTEX.x += (steer * 0.12 + side * sin(beat * 0.5 + side) * 0.012) * h;
	VERTEX.y += sin(beat * 0.5 + side * 0.8) * 0.035 * h;
	// Kopf
	VERTEX.x += steer * 0.09 * COLOR.b * COLOR.b;
	VERTEX.y += nod * COLOR.b * COLOR.b;
}
void fragment() {
	ALBEDO = texture(tex, UV).rgb;
	NORMAL_MAP = texture(bump, UV).xyz;
	NORMAL_MAP_DEPTH = 0.9;
	ROUGHNESS = 0.5;
	SPECULAR = 0.35;
}
"""

class Turtle:
	var node: Node3D
	var mat: ShaderMaterial
	var beat := 0.0
	var side := Vector3.ZERO      # weicht einem Schwimmer aus
	var y := 0.0
	var steer := 0.0

var game: Game
var isle: Terrain
var clock := 0.0
var list: Array[Turtle] = []

func _ready() -> void:
	var sh := Shader.new()
	sh.code = CelLook.shader_code(SHADER)
	for i in COUNT:
		var t := Turtle.new()
		t.node = Catalog.scene("turtle")
		t.node.scale = Vector3.ONE * [1.0, 0.8, 1.15][i % 3]
		t.node.rotation_order = EULER_ORDER_YXZ
		t.beat = i * 2.0
		t.mat = ShaderMaterial.new()
		t.mat.shader = sh
		for mi in t.node.find_children("*", "MeshInstance3D", true, false):
			var skin: BaseMaterial3D = mi.mesh.surface_get_material(0)
			t.mat.set_shader_parameter("tex", skin.albedo_texture)
			t.mat.set_shader_parameter("bump", skin.normal_texture)
			mi.material_override = t.mat
			mi.visibility_range_end = SEEN
			mi.extra_cull_margin = 0.4
		t.node.visible = false
		add_child(t.node)
		list.append(t)

## 0 unten, 1 zum Luftholen an der Oberfläche
static func rise(i: int, t: float) -> float:
	var k := fmod(t + i * 27.0, BREATH)
	return smoothstep(0.0, 7.0, k) - smoothstep(7.0 + UP, 15.0 + UP, k)

## Ort über dem Riff, y zählt hier nicht
static func track(on: Terrain, i: int, t: float) -> Vector2:
	var r: Reef = on.reefs()[i * 2 % Reef.COUNT]
	var a := t * TAU / ROUND + i * 2.1
	return on.mid + r.spot(cos(a) * 0.95, sin(a) * 0.62 + sin(a * 2.0) * 0.16)

static func height(on: Terrain, i: int, t: float, at: Vector2) -> float:
	var r: Reef = on.reefs()[i * 2 % Reef.COUNT]
	var floor_y := on.ground(at.x, at.y) + r.lump(at - on.mid) + CLEAR
	var top := Terrain.WATER - 0.13
	return maxf(minf(lerpf(minf(floor_y + 0.85 + 0.2 * sin(t * 0.21 + i), top - 0.25), top, rise(i, t)), top), minf(floor_y, top))

func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if not game.ready_to_play or cam == null:
		return
	clock += dt
	clock = game.clock if absf(clock - game.clock) > 3.0 else lerpf(clock, game.clock, minf(1.0, dt * 2.0))
	var near := game.isle_of(cam.global_position)
	var fresh := near.state == Terrain.AWAKE and near != isle
	if fresh:
		isle = near
	var awake := isle != null and isle.state == Terrain.AWAKE
	for i in list.size():
		var t := list[i]
		if not awake:
			t.node.visible = false
			continue
		var p := track(isle, i, clock)
		t.node.visible = Vector2(cam.global_position.x, cam.global_position.z).distance_to(p) < SEEN + 5.0
		if not t.node.visible:
			t.y = 1.0   # beim nächsten Mal gleich an die richtige Höhe
			continue
		var y := height(isle, i, clock, p)
		if fresh or t.y > 0.0:
			t.y = y
		var ahead := track(isle, i, clock + 0.6)
		var way := (ahead - p) / 0.6
		var climb := clampf((y - t.y) * 1.2, -0.45, 0.45)
		t.y += climb * dt
		# Schwimmern weicht sie sanft aus
		var push := Vector3.ZERO
		var body := Vector3(p.x, t.y, p.y)
		for q in game.players.values():
			var d: Vector3 = body + t.side - q.position
			if d.length() < SHY + 1.0 and q.position.y < Terrain.WATER + 0.3:
				push = Vector3(d.x, 0, d.z).normalized() * SHY
		t.side = t.side.lerp(push, minf(1.0, dt * (1.2 if push != Vector3.ZERO else 0.3)))
		var speed := way.length()
		var yaw := atan2(-way.x, -way.y)
		var later := track(isle, i, clock + 2.5) - track(isle, i, clock + 1.9)
		var bend := angle_difference(yaw, atan2(-later.x, -later.y))
		t.steer = lerpf(t.steer, clampf(bend * 2.0, -1.0, 1.0), minf(1.0, dt * 2.0))
		t.node.position = body + t.side
		t.node.rotation = Vector3(clampf(atan2(climb, maxf(speed, 0.3)) * 0.7, -0.5, 0.5), yaw, t.steer * 0.3)
		# Drei, vier Schläge, dann gleitet sie
		var glide := smoothstep(-0.2, 0.5, sin(clock * 0.55 + i * 1.9))
		var power := lerpf(0.3, 1.0, maxf(glide, clampf(climb * 3.0, 0.0, 1.0)))
		t.beat = fmod(t.beat + dt * lerpf(0.9, 2.3, power), TAU * 2.0)
		t.mat.set_shader_parameter("beat", t.beat)
		t.mat.set_shader_parameter("power", power)
		t.mat.set_shader_parameter("steer", -t.steer)
		t.mat.set_shader_parameter("nod", 0.05 * rise(i, clock))
