class_name Sealife
extends Node3D
## Delfine und ein Blauwal draussen vor der nächsten Insel und eine Meerjungfrau am Riff, friedlich und nicht jagdbar.
## Ihr Weg folgt allein aus der Spielzeit. So sehen alle Mitspieler dasselbe, ohne dass der Server etwas dafür tut.

const POD := 4
const DOLPHIN_R := 93.0
const WHALE_R := 150.0
const JUMP := 1.3        # Dauer eines Sprungs
const LEAP := 6.0        # Zeit von Sprung zu Sprung

var game: Game
var animals := []        # [Knoten, Materialien, Nummer], Nummer -1 ist der Wal
var clock := 0.0
var swim := 0.0
var wet := []            # war beim letzten Bild unter Wasser
var mermaid: Node3D
var isle: Terrain

func _ready() -> void:
	var sh := Shader.new()
	sh.code = Fish.SHADER.replace("VERTEX.x += ", "VERTEX.y += ")   # Wale schlagen auf und ab
	for i in range(-1, POD):
		var m := Catalog.scene("whale" if i < 0 else "dolphin")
		m.position.y = -3.2 if i < 0 else -0.3
		var n := Node3D.new()
		n.add_child(m)
		add_child(n)
		var mats := []
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			for k in mi.mesh.get_surface_count():
				var sm := ShaderMaterial.new()
				sm.shader = sh
				sm.set_shader_parameter("tex", mi.mesh.surface_get_material(k).albedo_texture)
				sm.set_shader_parameter("len", mi.mesh.get_aabb().size.z)
				mi.set_surface_override_material(k, sm)
				mats.append(sm)
		animals.append([n, mats, i])
		wet.append(true)
	mermaid = Catalog.scene("mermaid")
	add_child(mermaid)

## Der Wal taucht alle vier Minuten für eine Weile auf
static func whale(t: float) -> Vector3:
	var a := t * 2.6 / WHALE_R
	var up := smoothstep(0.0, 14.0, fmod(t, 240.0)) - smoothstep(60.0, 76.0, fmod(t, 240.0))
	return Vector3(cos(a) * WHALE_R, lerpf(-16.0, -0.9, up) + sin(t * 0.45) * 0.7, sin(a) * WHALE_R)

## Die Meerjungfrau schwebt vier Minuten an einer Stelle über dem Grund, taucht ab und erscheint woanders
static func mermaid_at(ground: Terrain, t: float) -> Vector3:
	var a := fmod(int(t / 240.0) * 2.4 + 0.7, TAU)
	var d := ground.coast_at(a, 25.0)
	var k := fmod(t, 240.0)
	var up := smoothstep(0.0, 8.0, k) - smoothstep(232.0, 240.0, k)
	return d + Vector3.UP * (lerpf(-2.4, 0.25, up) + sin(t * 0.7) * 0.12)

## Die Delfine springen eine halbe Minute lang, dann schwimmen sie ebenso lange ruhig
static func dolphin(i: int, t: float) -> Vector3:
	var a := -t * 5.0 / DOLPHIN_R - i * 0.035
	var r := DOLPHIN_R + sin(t * 0.05) * 5.0 + (i % 2) * 2.4
	var k := fmod(t + i * 1.7, LEAP)
	var y := -0.55
	if k < JUMP and fmod(t + i * 1.7 - k, 60.0) < 30.0:
		var u := k / JUMP
		y += 4.0 * 2.5 * u * (1.0 - u)
	else:
		y -= 1.1 * sin(clampf((k - JUMP) / (LEAP - JUMP), 0.0, 1.0) * PI)
	return Vector3(cos(a) * r, Terrain.WATER + y, sin(a) * r)

func _process(dt: float) -> void:
	if not game.ready_to_play:
		return
	# Die Zeit vom Server kommt nur jede Sekunde, dazwischen läuft die eigene Uhr weiter
	clock += dt
	clock = game.clock if absf(clock - game.clock) > 3.0 else lerpf(clock, game.clock, minf(1.0, dt * 2.0))
	swim += dt * 5.0
	var cam := get_viewport().get_camera_3d()
	if cam:
		var near := game.isle_of(cam.global_position)
		if near.state == Terrain.AWAKE and near != isle:
			isle = near
			position = Vector3(isle.mid.x, 0, isle.mid.y)
	if isle == null:
		return
	for k in animals.size():
		var n: Node3D = animals[k][0]
		var i: int = animals[k][2]
		var p := whale(clock) if i < 0 else dolphin(i, clock)
		var q := whale(clock + 0.15) if i < 0 else dolphin(i, clock + 0.15)
		n.position = p
		if q.distance_to(p) > 0.05:
			n.look_at(n.global_position + (q - p))
		for m in animals[k][1]:
			m.set_shader_parameter("swim", swim * (0.25 if i < 0 else 1.0))
		var far := cam.global_position.distance_to(n.global_position) if cam else 999.0
		var under := p.y < Terrain.WATER
		if i >= 0 and under != wet[k] and far < 160.0:
			game.fx.puff(position + Vector3(p.x, Terrain.WATER + 0.1, p.z), Color(0.9, 0.96, 1.0), 16)
			if far < 45.0:
				game.fx.sound("splash", position + p)
		wet[k] = under
	mermaid.position = mermaid_at(isle, clock) - position
	if cam:   # sie wendet sich dem Betrachter zu
		var to := cam.global_position - mermaid.global_position
		mermaid.rotation.y = lerp_angle(mermaid.rotation.y, atan2(to.x, to.z) if to.length() < 14.0 else clock * 0.2, minf(1.0, dt * 1.5))
	# Der Blas des Wals
	var beat := int(clock / 9.0)
	if beat != _beat:
		_beat = beat
		var w := whale(clock)
		if w.y > -2.0:
			for h in 5:
				game.fx.puff(animals[0][0].to_global(Vector3(0, 1.6 + h * 1.1, -6.5)), Color(0.92, 0.97, 1.0), 14)

var _beat := 0
