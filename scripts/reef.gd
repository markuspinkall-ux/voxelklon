class_name Reef
extends RefCounted
## Die großen Korallenriffe vor einer Insel, nur zur Zierde. Jedes folgt der Küste: Orte darin sind (längs der Küste, hinaus) in
## Metern von seiner Mitte. Alles folgt aus der Form der Insel, deshalb liegen sie auf jedem Rechner gleich.

const COUNT := 6
const KINDS := ["coral", "coral_piece", "coral_tubes", "coral_brain", "corals#c0", "corals#c1", "corals#c2", "corals#c3",
	"corals#c4", "corals#c5", "corals#c6", "corals#c7"]
const DENSE := [0.7, 1.15, 1.6]     # Korallen je Quadratmeter
const TILE := 7.0                    # in solchen Stücken wird gezeichnet
const STEPS := [[0.0, 1000], [8.0, 420], [15.0, 130]]   # ab welcher Entfernung, Dreiecke je Koralle
const TOP := 0.55                    # so viel Wasser bleibt mindestens darüber

var isle: Terrain
var turn := 0.0        # Richtung von der Inselmitte aus
var far := 0.0         # Abstand der Mitte von der Inselmitte
var out := 0.0         # Abstand der Mitte vom Ufer
var long := 0.0        # halbe Länge
var wide := 0.0        # halbe Breite
var rocks := []        # [Ort von der Inselmitte aus, Radius, Höhe über dem Grund, Drehung]

static func plan(t: Terrain, map_seed: int) -> Array[Reef]:
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed + 7
	var list: Array[Reef] = []
	var first := rng.randf() * TAU
	for i in COUNT:
		var r := Reef.new()
		r.isle = t
		r.turn = first + (i + rng.randf_range(-0.2, 0.2)) * TAU / COUNT
		r.out = rng.randf_range(15.0, 19.0)
		r.far = t.shore(r.turn) + r.out
		r.long = rng.randf_range(13.0, 19.0)
		r.wide = rng.randf_range(6.0, 8.0)
		for k in rng.randi_range(9, 13):   # Felsen, auf denen die Korallen in die Höhe wachsen
			var a := rng.randf() * TAU
			var p := r.spot(cos(a) * sqrt(rng.randf()) * 0.85, sin(a) * sqrt(rng.randf()) * 0.8)
			var big := rng.randf_range(1.0, 2.3)
			var high := minf(big * rng.randf_range(0.6, 0.95), -t._h(p.x, p.y) - TOP - 0.45)
			var yaw := rng.randf() * TAU
			if high > 0.35:
				r.rocks.append([p, big, high, yaw])
		list.append(r)
	return list

## Ort von der Inselmitte aus, u längs und v hinaus, beide von -1 bis 1. Der Abstand zum Ufer bleibt auch in Buchten gleich.
func spot(u: float, v: float) -> Vector2:
	var a := turn + u * long / far
	return Vector2.from_angle(a) * minf(isle.shore(a) + out + v * wide, 95.0)

## So hoch ragen die Felsen an diesem Ort über den Grund
func lump(p: Vector2) -> float:
	var h := 0.0
	for r in rocks:
		var d: float = p.distance_squared_to(r[0]) / (r[1] * r[1])
		if d < 1.0:
			h = maxf(h, r[2] * sqrt(1.0 - d))
	return h

## Was hier wächst: Art → Stellen. Jede Art hat ihre Ecken, dazwischen mischen sie sich.
func grow(rng: RandomNumberGenerator, dense: float) -> Dictionary:
	var list := {}
	for r in rocks:
		var g := isle._h(r[0].x, r[0].y)
		var b := Basis(Vector3.UP, r[3]).scaled(Vector3(r[1] * 2.5, r[2] / 0.5, r[1] * 2.1))
		_put(list, "powder_rock", Transform3D(b, Vector3(r[0].x, g - 0.1, r[0].y)))
	var beds := []
	var some := KINDS.duplicate()
	for i in 14:
		beds.append([Vector2(rng.randf_range(-1, 1) * long, rng.randf_range(-1, 1) * wide), some.pop_at(rng.randi() % some.size()) if i < 9 else beds[rng.randi() % i][1]])
	var many := int(PI * long * wide * dense)
	for i in many + rocks.size() * int(16 * dense):
		var a := rng.randf() * TAU
		var s := pow(rng.randf(), 0.62)   # zur Mitte hin dichter
		var at := Vector2(cos(a), sin(a)) * s
		var on := Vector2.ZERO
		if i >= many:   # die Felsen sind dicht bewachsen
			var r: Array = rocks[(i - many) % rocks.size()]
			on = r[0] + at * r[1]
			at = Vector2(wrapf(on.angle() - turn, -PI, PI) * far / long, 0.0)
			s = 0.4
		var k := int(rng.randi() % beds.size())
		var mixed := rng.randf() < 0.42
		var size := rng.randf_range(0.65, 1.25) + pow(rng.randf(), 5.0) * 1.3
		var yaw := rng.randf() * TAU
		var tilt := rng.randf_range(-0.12, 0.12)
		if not mixed:
			for j in beds.size():
				if beds[j][0].distance_squared_to(at * Vector2(long, wide)) < beds[k][0].distance_squared_to(at * Vector2(long, wide)):
					k = j
		var p := spot(at.x, at.y) if i < many else on
		var up := lump(p)
		var y := isle._h(p.x, p.y) + up
		size *= 1.15 - s * 0.45   # zum Rand hin kleiner
		size = minf(size, (-TOP - y) / 1.6)
		if size < 0.3:
			continue
		_put(list, beds[k][1] if i % 17 else "urchin", Transform3D((Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt)).scaled(Vector3.ONE * size), Vector3(p.x, y - 0.12 * size - up * 0.06, p.y)))
	return list

static func _put(list: Dictionary, kind: String, t: Transform3D) -> void:
	if not list.has(kind):
		list[kind] = []
	list[kind].append(t)

static var stone: StandardMaterial3D

## Bewachsener Fels: wärmer als der Schwarzpulver-Felsen, von dem die Form stammt
static func rock(mesh: Mesh) -> StandardMaterial3D:
	if stone == null:
		stone = mesh.surface_get_material(0).duplicate()
		stone.albedo_color = Color(1.0, 0.8, 0.72)
	return stone

static var looks := {}

## Netz einer Art für eine Entfernung, einmal berechnet
static func look(kind: String, mesh: Mesh, step: int) -> Mesh:
	var key := "%s %d %d" % [kind, mesh.get_surface_count(), step]
	if not looks.has(key):
		looks[key] = Coarse.of(mesh, STEPS[step][1] * (2 if kind == "powder_rock" else 1))
	return looks[key]
