class_name Waves
## Seegang. Rund um jede Insel bleibt das Wasser ruhig, auf offener See laufen hohe Wellen, bei Gewitter noch höhere.
## Alles folgt allein aus Welt, Uhrzeit und Ort. Deshalb sehen alle Mitspieler dieselben Wellen, der Server kennt sie auch,
## und nichts davon wird übertragen oder gespeichert. Dieselbe Rechnung steht im Shader von Sea.

const TRAINS := [[72.0, 1.15, 0.0], [45.0, 0.72, 0.38], [28.0, 0.36, -0.5], [17.0, 0.15, 0.85]]   # Länge, Höhe, Abweichung von der Windrichtung
const PEAK := 0.17                # macht die Kämme spitzer als die Täler
const CALM := [55.0, 175.0]       # so weit vor dem Strand beginnt der Seegang, und hier ist er voll da
const TURN := [11.0, 7.5]         # alle so viele Sekunden kann ein Brecher kommen: sonst, bei Gewitter
const SPEED := 11.0               # Tempo eines Brechers

static var clock := 0.0
static var world := 0
static var wind := 1.0            # 1 bei Sonne bis 1,7 im Gewitter
static var storm := 0.0
static var heading := 0.0
static var isles := []            # [Mitte, Radius]
static var trains := PackedVector4Array()   # Richtung mal Wellenzahl (x, z), Phase, Höhe

static func tick(g: Game, dt: float) -> void:
	# Die Zeit vom Server kommt nur jede Sekunde, dazwischen läuft die eigene Uhr weiter
	clock += dt
	clock = g.clock if absf(clock - g.clock) > 3.0 or g.is_server else lerpf(clock, g.clock, minf(1.0, dt * 2.0))
	if world != g.world or isles.size() != g.isles.size():
		world = g.world
		isles = g.isles.map(func(t): return [t.mid, t.form.get("radius", 60.0)])
		heading = float(absi(hash("%d Wind" % world)) % 628) / 100.0
	var m := Weather.mood(world, g.clock)
	storm = m.z
	wind = (1.0 + 0.1 * m.x + 0.15 * m.y + 0.45 * m.z) * float(Net.args.get("seegang", "1"))
	trains.resize(TRAINS.size())
	for i in TRAINS.size():
		var e: Array = TRAINS[i]
		var k: float = TAU / e[0]
		var d := Vector2.from_angle(heading + e[2]) * k
		trains[i] = Vector4(d.x, d.y, fmod(sqrt(9.81 * k) * clock, TAU), e[1] * wind)

## 0: ruhiges Wasser vor einer Insel, 1: offene See
static func open(x: float, z: float) -> float:
	var o := 1.0
	for e in isles:
		var d: float = Vector2(x - e[0].x, z - e[0].y).length() - e[1]
		if d < CALM[1]:
			o = minf(o, smoothstep(CALM[0], CALM[1], d))
	return o

## Höhe des Wassers über dem Meeresspiegel
static func at(x: float, z: float) -> float:
	var o := open(x, z)
	return o * _swell(x, z) if o > 0.0 else 0.0

## So tief liegen dort die tiefsten Täler
static func trough(x: float, z: float) -> float:
	return -open(x, z) * trains[0].w * 2.0 if trains.size() > 0 else 0.0

static func _swell(x: float, z: float) -> float:
	var h := 0.0
	for t in trains:
		var c := sin(x * t.x + z * t.y - t.z)
		h += t.w * (c + PEAK * (2.0 * c * c - 1.0))
	return h

## Wie ein Rumpf auf den Wellen liegt: Hub, Neigung um x, Neigung um z
static func pose(p: Vector3, yaw: float, long: float, wide: float, stiff := 1.0) -> Vector3:
	var o := open(p.x, p.z)
	if o <= 0.0:
		return Vector3.ZERO
	var f := Vector2(sin(yaw), cos(yaw))
	var r := Vector2(cos(yaw), -sin(yaw))
	var bow := _swell(p.x + f.x * long, p.z + f.y * long)
	var aft := _swell(p.x - f.x * long, p.z - f.y * long)
	var a := _swell(p.x + r.x * wide, p.z + r.y * wide)
	var b := _swell(p.x - r.x * wide, p.z - r.y * wide)
	return Vector3((_swell(p.x, p.z) * 2.0 + bow + aft + a + b) / 6.0 - 0.12 * long / 2.5, -atan((bow - aft) / (2.0 * long)) * stiff, atan((a - b) / (2.0 * wide)) * stiff * stiff) * o

## Der Brecher, der gerade auf ein Schiff zuläuft: Sekunden seit dem Aufschlag (davor negativ), Richtung, Höhe. Leer, wenn keiner kommt
static func breaker(id: int, p: Vector3) -> Dictionary:
	var span: float = TURN[1] if storm > 0.5 else TURN[0]
	var n := int(clock / span)
	var h := absi(hash("%d Brecher %d %d" % [world, id, n]))
	if h % 100 >= (90 if storm > 0.5 else 60):
		return {}
	var o := open(p.x, p.z)
	if o < 0.55:
		return {}
	var hit := 4.0 + float(h / 100 % 100) / 100.0 * (span - 7.0)
	var a := heading + (float(h / 10000 % 100) / 50.0 - 1.0) * 0.5
	return {"nr": n, "since": fmod(clock, span) - hit, "dir": Vector2.from_angle(a), "tall": o * (2.0 + 0.7 * storm + 0.5 * float(h / 1000000 % 100) / 100.0)}

## Stoß eines Brechers: Neigung um x und z
static func jolt(b: Dictionary, yaw: float) -> Vector2:
	if b.is_empty() or b.since < 0.0:
		return Vector2.ZERO
	var k: float = exp(-b.since * 1.1) * sin(b.since * 2.4) * 0.055 * b.tall
	var d: Vector2 = b.dir
	return Vector2(d.x * sin(yaw) + d.y * cos(yaw), -(d.x * cos(yaw) - d.y * sin(yaw))) * k * Vector2(0.4, 1.0)
