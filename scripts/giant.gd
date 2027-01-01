class_name Giant
extends Node3D
## Der Riesenkrake der ersten Seemonster-Zone. Der Server entscheidet, wo er ist und was seine Arme tun. Alle anderen bekommen nur
## Ort, Leben und die laufenden Schläge und rechnen daraus dieselbe Haltung aus. Jeder Arm ist eine Kette aus 16 Gelenken,
## die einer Kurve folgt: im Leerlauf wiegt sie sich, beim Schlag geht sie über das Deck, bei der Umklammerung um den Rumpf.

enum {LURK, RISE, FIGHT, DIVE, DIE}
enum {SLAM, GRIP}

const HP := 24             # für ein Schiff mit einer Person
const MORE := 8            # für jede weitere
const WIDE := 36.0         # Abstand zur Schiffsmitte
const SPEED := 9.5
const DEEP := 44.0         # so tief liegt er, wenn er abgetaucht ist
const UP := 5.0            # Sekunden zum Auftauchen
const DOWN := 18.0         # so lange bleibt er nach einem Viertel seines Lebens weg
const DEATH := 13.0
const RAISE := 2.9         # Schlag: so lange holt er aus, dann kann man ausweichen oder den Arm treffen
const HITS := 3.25         # jetzt trifft der Arm das Deck
const OFF := 4.4
const SLAM_END := 6.6
const WRAP := 3.4          # Umklammerung: so lange, bis sie sitzt
const HOLD := 20.0
const LET := 2.4
const FREE := 3            # so viele Treffer lösen sie
const PULL := 1.0 / 95.0   # Wasser je Sekunde, während er das Schiff unter die Wellen drückt
const PAIN := 18.0
const N := 16
const BASES := [Vector3(6.2, -2.8, 10.1), Vector3(12.4, -3.8, 4.7), Vector3(9.8, -3.2, -6.7), Vector3(4.8, -4.6, -14.7), Vector3(-4.8, -4.6, -14.7), Vector3(-9.8, -3.2, -6.7), Vector3(-12.4, -3.8, 4.7), Vector3(-6.2, -2.8, 10.1)]
const LONG := [42.4, 42.4, 45.8, 43.6, 43.6, 45.8, 42.4, 42.4]
const THICK := 1.7
const GRIPS := [[7.7, 7.2], [3.6, 6.4], [-9.4, 9.4]]   # Ort am Schiff der Länge nach, Höhe über dem Kiel
const LOOT := [["gold", 80, 120], ["ink", 3, 4], ["powder", 10, 16], ["ore", 8, 12], ["ball", 6, 10], ["rum", 1, 2]]

var game: Game
var zone: Dictionary
var hp := HP
var top := HP
var mode := LURK
var mode_t := 0.0
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var net_speed := 0.0       # nur damit Battle vorhalten kann
var prey := 0              # Nummer des Schiffs
var acts := {}             # Nummer → {arm, kind, t, z, end}: end ist der Zeitpunkt, an dem der Griff nachlässt
var next_act := 1
var wait := 8.0
var side := 1.0            # auf welcher Seite des Schiffs, in dessen Richtung x
var gripes := 0            # Treffer während der Umklammerung
var last_grip := false
var crowd := 1
var dues := {}             # Server: bereits erledigte Schläge
var time := 0.0
var flash := 0.0

var skel: Skeleton3D
var bones := []            # je Arm die Nummern seiner Gelenke
var heads := []
var body_bone := 0
var skin: ShaderMaterial
var felt := {}             # Anzeige: Schläge, deren Wucht man schon gesehen hat
var was := LURK

func _ready() -> void:
	net_pos = Vector3(zone.mid.x, 0, zone.mid.y)
	position = net_pos + Vector3.DOWN * DEEP
	if game.visual:
		_dress()

# --- Zustand ------------------------------------------------------------------------

## 0: oben, 1: ganz abgetaucht
func sunk() -> float:
	match mode:
		RISE: return 1.0 - smoothstep(0.4, UP, mode_t)
		FIGHT: return 0.0
		DIVE: return smoothstep(0.0, 4.0, mode_t)
		DIE: return smoothstep(4.0, DEATH, mode_t)
	return 1.0

func shown() -> bool:
	return sunk() < 0.62

func report() -> Array:
	var list := []
	for id in acts:
		var a: Dictionary = acts[id]
		list.append([id, a.arm, a.kind, a.t, a.z, a.end])
	return [net_pos, net_yaw, mode, mode_t, hp, top, prey, side, list]

func follow(d: Array) -> void:
	net_pos = d[0]
	net_yaw = d[1]
	mode = d[2]
	mode_t = d[3]
	flash = 1.0 if d[4] < hp else flash
	hp = d[4]
	top = d[5]
	prey = d[6]
	side = d[7]
	var seen := {}
	for e in d[8]:
		seen[e[0]] = true
		if not acts.has(e[0]):
			acts[e[0]] = {"arm": e[1], "kind": e[2], "t": e[3], "z": e[4], "end": e[5]}
		elif absf(acts[e[0]].t - e[3]) > 0.25:
			acts[e[0]].t = e[3]
		acts[e[0]].end = e[5]
	for id in acts.keys():
		if not seen.has(id):
			acts.erase(id)

func ship() -> Thing:
	var s = game.things.get(prey)
	return s if s is Thing and is_instance_valid(s) else null

func grips(s: Thing) -> bool:
	return s.id == prey and acts.values().any(func(a): return a.kind == GRIP and a.t > WRAP and a.t < a.end)

func sway(s: Thing) -> Vector2:
	if s.id != prey:
		return Vector2.ZERO
	var v := Vector2.ZERO
	var held := 0.0
	for a in acts.values():
		if a.kind == SLAM and a.t > HITS:
			var t: float = a.t - HITS
			v += Vector2(a.z * 0.006, -side * 0.12) * exp(-1.5 * t) * cos(t * 3.6) * smoothstep(0.0, 0.12, t)
		elif a.kind == GRIP:
			held = maxf(held, smoothstep(WRAP - 0.8, WRAP + 1.5, a.t) * (1.0 - smoothstep(a.end, a.end + LET, a.t)))
	return v + Vector2(sin(time * 0.9) * 0.03, -side * (0.13 + sin(time * 1.4) * 0.035)) * held

# --- Server -------------------------------------------------------------------------

func _set_mode(m: int) -> void:
	mode = m
	mode_t = 0.0

func _find_prey() -> Thing:
	var best: Thing = null
	for s in game.zones.fighters(zone.nr):
		if s.data.get("aboard", []).is_empty() or s.data.has("sinking") or Zones.edge(zone, s.net_pos) > 0.0:
			continue
		if best == null or s.net_pos.distance_to(net_pos) < best.net_pos.distance_to(net_pos):
			best = s
	return best

func think(dt: float) -> void:
	_advance(dt)
	if mode == DIE:
		if mode_t > DEATH:
			game.zones._all("cl_beast", [zone.nr, false])
		return
	var s := _find_prey()
	if s and s.id != prey:
		prey = s.id
		acts.clear()
	if s:   # mit jeder Person mehr hält er mehr aus
		var n := 0
		for o in game.zones.fighters(zone.nr):
			n += o.data.get("aboard", []).size()
		if n > crowd:
			hp += MORE * (n - crowd)
			top += MORE * (n - crowd)
			crowd = n
	match mode:
		LURK:
			if s and (Zones.edge(zone, s.net_pos) < -45.0 or mode_t > 14.0):
				_emerge(s)
			elif s == null:
				mode_t = 0.0
		RISE:
			_swim(s, dt)
			if mode_t > UP:
				_set_mode(FIGHT)
				wait = 1.5
		FIGHT:
			if s == null:
				_let_go()
				_set_mode(DIVE)
				return
			_swim(s, dt)
			_attack(s, dt)
		DIVE:
			if mode_t > DOWN or (mode_t > 4.0 and s == null):
				_set_mode(LURK)
				mode_t = 14.0

func _emerge(s: Thing) -> void:
	# Er kommt auf der Seite hoch, die weiter in der Zone liegt
	var right := Vector3(cos(s.net_yaw), 0, -sin(s.net_yaw))
	side = 1.0 if right.dot(Vector3(zone.mid.x, 0, zone.mid.y) - s.net_pos) > 0.0 else -1.0
	net_pos = _spot(s)
	net_yaw = atan2(s.net_pos.x - net_pos.x, s.net_pos.z - net_pos.z)
	_set_mode(RISE)
	for o in s.data.aboard:
		game._tell(o, "Der %s taucht auf! Feuert mit den Kanonen auf ihn." % zone.foe if hp == top else "Er kommt wieder hoch!", Color(1, 0.5, 0.4))

func _spot(s: Thing) -> Vector3:
	var p := s.net_pos + Vector3(cos(s.net_yaw), 0, -sin(s.net_yaw)) * side * WIDE + Vector3(sin(s.net_yaw), 0, cos(s.net_yaw)) * 1.5
	var d: Vector2 = Vector2(p.x, p.z) - zone.mid   # über die Linie kommt er nicht
	if d.length() > zone.r:
		d = d.normalized() * zone.r
	return Vector3(zone.mid.x + d.x, 0, zone.mid.y + d.y)

func _swim(s: Thing, dt: float) -> void:
	if s == null:
		return
	var way := (net_pos - s.net_pos).rotated(Vector3.UP, -s.net_yaw)
	if acts.is_empty() and absf(way.x) > 8.0:
		side = signf(way.x)
	var to := _spot(s) - net_pos
	net_pos += to.limit_length(minf(SPEED, to.length() * 0.8) * dt)
	var gap := (net_pos - s.net_pos) * Vector3(1, 0, 1)
	if gap.length() < 25.0:   # ein Schiff, das auf ihn zuhält, schiebt ihn vor sich her
		net_pos = s.net_pos * Vector3(1, 0, 1) + gap.normalized() * 25.0
	net_yaw = lerp_angle(net_yaw, atan2(-gap.x, -gap.z), minf(1.0, dt * 1.2))

func _attack(s: Thing, dt: float) -> void:
	for id in acts:
		var a: Dictionary = acts[id]
		if a.kind == SLAM and a.t >= HITS and not dues.has(id):
			dues[id] = true
			_smash(s, a)
	wait -= dt
	if wait > 0.0 or net_pos.distance_to(s.net_pos * Vector3(1, 0, 1)) > WIDE + 7.0 or acts.size() > (1 if crowd < 3 else 2):
		return
	if acts.values().any(func(a): return a.kind == GRIP):
		wait = 1.0
		return
	var near := _nearest(s)
	if not last_grip and hp < top * 0.8 and acts.is_empty() and game.rng.randf() < 0.45:
		last_grip = true
		gripes = 0
		for i in GRIPS.size():
			_act(near[i], GRIP, i, HOLD)
		wait = HOLD + 6.0
		for o in s.data.aboard:
			game._tell(o, "Er umklammert das Schiff und drückt es unter Wasser! %d Treffer, und er lässt los." % FREE, Color(1, 0.45, 0.35))
		return
	last_grip = false
	var busy := acts.values().map(func(a): return a.arm)
	for k in near.slice(0, 4):
		if not k in busy:
			_act(k, SLAM, game.rng.randf_range(2.6, 6.4) if game.rng.randf() < 0.8 else game.rng.randf_range(-9.6, -8.8), 0.0)
			break
	wait = game.rng.randf_range(9.0, 13.0) / (1.0 + 0.22 * (crowd - 1))

func _act(arm: int, kind: int, z: float, end: float) -> void:
	acts[next_act] = {"arm": arm, "kind": kind, "t": 0.0, "z": z, "end": end}
	next_act += 1

## Seine Arme, die dem Schiff nächsten zuerst
func _nearest(s: Thing) -> Array:
	var list := range(8)
	var b := Basis(Vector3.UP, net_yaw)
	var d := list.map(func(k): return (net_pos + b * BASES[k]).distance_to(s.net_pos))
	list.sort_custom(func(x, y): return d[x] < d[y])
	return list

## Der Arm kracht auf das Deck
func _smash(s: Thing, a: Dictionary) -> void:
	game.battle.leak(s, Vector3(side * (1.0 if game.rng.randf() < 0.7 else -1.0) * 3.0, 2.0, clampf(a.z, -3.4, 6.4)), "Ein Fangarm hat ein Leck in den Rumpf geschlagen! Dichtet es unter Deck mit Holz ab.")
	for o in s.data.aboard.duplicate():
		var p: Player = game.players[o]
		if p.deck.y > 3.8 and p.deck.y < 9.0 and absf(p.deck.z - a.z) < 2.2:
			game.hurt_player(o, PAIN, s.to_global(Vector3(side * 6.0, 8.0, a.z)), "wurde von einem Fangarm erschlagen")

func _let_go() -> void:
	for a in acts.values():
		if a.kind == GRIP:
			a.end = minf(a.end, a.t)
		elif a.t < HITS:   # abgewehrt: Der Arm sinkt zurück
			a.end = -1.0

## Eine Kanonenkugel hat getroffen
func wound(p: Vector3, by: int) -> void:
	if not mode in [RISE, FIGHT]:
		return
	hp -= 1
	flash = 1.0
	game.zones.stir(zone.nr)
	var s := ship()
	for id in acts:   # ein Treffer in den erhobenen Arm verhindert den Schlag
		var a: Dictionary = acts[id]
		if a.kind == SLAM and a.t < HITS and a.end >= 0.0 and _dist(a.arm, p) < THICK + 1.2:
			a.end = -1.0
			dues[id] = true
			if s:
				for o in s.data.aboard:
					game._tell(o, "Der Arm ist getroffen, der Schlag geht ins Leere!", Color(0.7, 1, 0.8))
	if s and grips(s):
		gripes += 1
		if gripes >= FREE:
			_let_go()
			wait = 7.0
			for o in s.data.aboard:
				game._tell(o, "Er lässt das Schiff los!", Color(0.7, 1, 0.8))
	if hp <= 0:
		hp = 0
		_let_go()
		_set_mode(DIE)
		_reward(by)
		return
	if mode == FIGHT and hp * 4 % top == 0:   # nach jedem Viertel
		_let_go()
		_set_mode(DIVE)
		if s:
			for o in s.data.aboard:
				game._tell(o, "Er taucht ab! Jetzt ist Zeit, Lecks zu flicken und Kugeln zu holen.", Color(0.7, 0.9, 1))

func _reward(by: int) -> void:
	var s: Thing = game.things.get(by)
	if s == null or s.crew != game.zones.state[zone.nr].crew:
		s = ship()
	game.zones.won(zone.nr)
	if s == null:
		return
	game._say_crew(s.crew, "Der %s ist besiegt! Gold wird an euer Bündnis verteilt, die übrige Beute liegt in eurer Vorratskiste." % zone.foe, Color(1, 0.9, 0.5))
	game.battle.stow(s, LOOT)
	for o in s.data.aboard:
		game._one(o, "cl_sound", ["win", game.players[o].net_pos])

# --- Haltung ------------------------------------------------------------------------

func _advance(dt: float) -> void:
	time += dt
	mode_t += dt
	for id in acts.keys():
		var a: Dictionary = acts[id]
		a.t += dt
		if a.t > (SLAM_END if a.kind == SLAM else a.end + LET):
			acts.erase(id)
			dues.erase(id)

## Richtungen der Armstücke im Leerlauf, in der Welt
func _idle(k: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var ph := k * 1.73
	var b: Vector3 = BASES[k]
	var a := atan2(b.x, b.z) + rotation.y
	a += angle_difference(a, rotation.y + PI * signf(b.x)) * (0.3 if b.z > 0.0 else 0.0)   # vorn bleibt der Blick auf das Schiff frei
	var lift := 0.55 + 0.45 * sin(time * 0.43 + ph * 2.0)
	if mode == DIE:
		lift = lerpf(lift, 1.0, smoothstep(0.0, 1.0, mode_t)) * (1.0 - smoothstep(1.8, 4.5, mode_t)) - 0.5 * smoothstep(1.8, 4.5, mode_t)
	elif mode == RISE:
		lift = lerpf(1.0, lift, smoothstep(2.0, UP, mode_t))
	var wild := 1.0 + 2.2 * flash + (1.5 if mode == DIE else 0.0)
	for i in N:
		var u := (i + 0.5) / N
		var pitch := lerpf(-0.15, lerpf(0.55, 1.45, lift), smoothstep(0.05, 0.45, u))
		pitch -= smoothstep(0.55, 1.0, u) * lerpf(1.2, 2.9, 0.5 + 0.5 * sin(time * 0.6 + ph)) * clampf(lift + 0.4, 0.0, 1.0)
		pitch += sin(time * 1.15 + ph - u * 5.0) * 0.17 * u * wild
		var turn := a + sin(time * 0.7 + ph * 1.3 - u * 3.5) * 0.4 * u * wild
		out.append(Vector3(sin(turn) * cos(pitch), sin(pitch), cos(turn) * cos(pitch)))
	return out

## Läuft eine Kurve durch die Punkte entlang, in Stücken von der Länge der Armglieder
func _path(keys: Array, seg: float) -> PackedVector3Array:
	var fine := PackedVector3Array()
	var n := keys.size()
	for s in n - 1:
		var a: Vector3 = keys[s - 1] if s > 0 else keys[0] * 2.0 - keys[1]
		var d: Vector3 = keys[s + 2] if s + 2 < n else keys[n - 1] * 2.0 - keys[n - 2]
		for q in 6:
			fine.append(keys[s].cubic_interpolate(keys[s + 1], a, d, q / 6.0))
	fine.append(keys[n - 1])
	var out := PackedVector3Array()
	var p: Vector3 = fine[0]
	var j := 1
	for i in N:
		while j < fine.size() and fine[j].distance_to(p) < seg:
			j += 1
		var dir := out[-1] if out.size() > 0 else Vector3.UP
		if j < fine.size():
			var a := fine[j - 1] if j > 1 and fine[j - 1].distance_to(p) < seg else p
			var lo := 0.0
			var hi := 1.0
			for r in 6:
				var m := (lo + hi) / 2.0
				if a.lerp(fine[j], m).distance_to(p) < seg:
					lo = m
				else:
					hi = m
			dir = (a.lerp(fine[j], hi) - p).normalized()
		else:
			dir = (dir + Vector3.DOWN * 0.12).normalized()
		out.append(dir)
		p += dir * seg
	return out

static func _mix(a: PackedVector3Array, b: PackedVector3Array, k: float) -> PackedVector3Array:
	if k <= 0.0:
		return a
	if k >= 1.0:
		return b
	var out := PackedVector3Array()
	for i in N:
		var v := a[i].lerp(b[i], k)
		out.append(v.normalized() if v.length() > 0.05 else a[i])
	return out

func _act_of(k: int) -> Dictionary:
	for a in acts.values():
		if a.arm == k:
			return a
	return {}

func root(k: int) -> Vector3:
	return global_transform * BASES[k]

## Richtungen aller Stücke eines Arms
func dirs(k: int) -> PackedVector3Array:
	var idle := _idle(k)
	var a := _act_of(k)
	var s := ship()
	if a.is_empty() or s == null:
		return idle
	var from := root(k)
	var seg: float = LONG[k] / N
	var on: Transform3D = s.global_transform
	var spot: Array = GRIPS[int(a.z)] if a.kind == GRIP else [a.z, 6.4 if a.z > -4.0 else 9.4]
	var z: float = spot[0]
	var y: float = spot[1]
	var over: Vector3 = on * Vector3(side * 7.0, y, z)
	var flat := (over - from) * Vector3(1, 0, 1)
	var back := sin(smoothstep(1.6, RAISE, a.t) * PI / 2.0) * 4.0 if a.kind == SLAM else 0.0   # vor dem Schlag holt er noch einmal aus
	var high := _path([from, from + flat * 0.22 + Vector3.UP * 11.0, from + flat * 0.3 - flat.normalized() * back + Vector3.UP * 23.0, from + flat * 0.62 - flat.normalized() * back * 1.8 + Vector3.UP * 30.0, from + flat * 0.98 - flat.normalized() * back * 1.5 + Vector3.UP * 25.0], seg)
	var arch := from + flat * 0.42 + Vector3.UP * 11.5
	if a.kind == SLAM:
		var low := _path([from, arch, on * Vector3(side * 5.5, y + 2.4, z), on * Vector3(side * 1.6, y, z), on * Vector3(-side * 3.6, y - 0.1, z), on * Vector3(-side * 6.6, y - 3.2, z)], seg)
		if a.end < 0.0:
			return _mix(high, idle, smoothstep(0.0, 1.0, (a.t - a.get("off", a.t)) / 1.8))
		var raised := _mix(idle, high, smoothstep(0.0, 1.9, a.t))
		return _mix(_mix(raised, low, pow(clampf((a.t - RAISE) / (HITS - RAISE), 0.0, 1.0), 1.7)), idle, smoothstep(OFF, SLAM_END, a.t))
	var wrap := _path([from, arch, on * Vector3(side * 5.3, y + 1.6, z), on * Vector3(side * 1.2, y, z), on * Vector3(-side * 3.7, y - 0.4, z), on * Vector3(-side * 5.6, 2.2, z), on * Vector3(-side * 4.0, -1.8, z), on * Vector3(0, -3.0, z)], seg)
	return _mix(_mix(_mix(idle, high, smoothstep(0.0, 1.7, a.t)), wrap, smoothstep(1.5, WRAP, a.t)), idle, smoothstep(a.end, a.end + LET, a.t))

## Gelenke eines Arms in der Welt, dazu die Spitze
func points(k: int) -> PackedVector3Array:
	var p := root(k)
	var out := PackedVector3Array([p])
	for d in dirs(k):
		p += d * LONG[k] / N
		out.append(p)
	return out

func _dist(k: int, p: Vector3) -> float:
	var best := 1e9
	var q := points(k)
	for i in N:
		best = minf(best, Geometry3D.get_closest_point_to_segment(p, q[i], q[i + 1]).distance_to(p))
	return best

## Trifft eine Kugel ihn an diesem Ort?
func struck(p: Vector3) -> bool:
	if not mode in [RISE, FIGHT] or not shown() or p.distance_squared_to(global_position) > 3600.0:
		return false
	var q := to_local(p)
	if Geometry3D.get_closest_point_to_segment(q, Vector3(0, -2, 3), Vector3(0, 21, -7)).distance_to(q) < 7.0:
		return true
	return range(8).any(func(k): return _dist(k, p) < THICK)

func _process(dt: float) -> void:
	if not game.is_server:
		_advance(dt)
	flash = maxf(0.0, flash - dt * 1.6)
	for a in acts.values():
		if a.kind == SLAM and a.end < 0.0 and not a.has("off"):
			a.off = a.t
	var at := net_pos
	if game.visual and not game.is_server and Vector2(position.x - at.x, position.z - at.z).length() < 15.0:
		at = position.lerp(at, minf(1.0, dt * 6.0))
	var deep := sunk() * DEEP
	position = Vector3(at.x, Terrain.WATER + Waves.at(at.x, at.z) * 0.45 - deep + sin(time * 0.8) * 0.5, at.z)
	rotation.y = lerp_angle(rotation.y, net_yaw, minf(1.0, dt * 6.0)) if game.visual else net_yaw
	if skel == null:
		return
	visible = deep < DEEP - 1.0
	_feel()
	if visible:
		_pose()

# --- Anzeige ------------------------------------------------------------------------

const SKIN := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D eyes : source_color, filter_linear_mipmap;
uniform sampler2D pores : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D blot : repeat_enable, filter_linear_mipmap;
uniform float flash = 0.0;
uniform float pale = 0.0;
varying vec3 rest;   // Ort auf der Haut in Ruhelage, in Metern
varying vec3 face;
void vertex() {
	rest = vec3(UV2.x, CUSTOM0.x, UV2.y);
}
vec3 three(sampler2D t, vec3 p, vec3 k) {
	return texture(t, p.zy).xyz * k.x + texture(t, p.xz).xyz * k.y + texture(t, p.xy).xyz * k.z;
}
void fragment() {
	vec3 k = pow(abs(normalize(cross(dFdx(rest), dFdy(rest)) + vec3(1e-6))), vec3(3.0));
	k /= k.x + k.y + k.z;
	vec3 big = three(pores, rest * 0.16, k);
	vec3 fine = three(pores, rest * 0.75, k);
	float spots = three(blot, rest * 0.09, k).x;
	float grain = three(blot, rest * 0.9, k).x;
	vec3 c = texture(tex, UV).rgb;
	c = mix(c, c * vec3(1.45, 0.8, 0.62), smoothstep(0.42, 0.68, spots) * 0.75);
	c *= mix(0.62, 1.3, grain) * mix(0.8, 1.12, fine.z);
	c = mix(c, vec3(dot(c, vec3(0.33))) * 1.5, pale);
	vec3 e = texture(eyes, UV).rgb;   // rot: Auge, grün: Pupille
	float eye = smoothstep(0.3, 0.6, e.r);
	float pupil = smoothstep(0.35, 0.65, e.g);
	ALBEDO = mix(c * 0.8, vec3(0.55, 0.3, 0.03) * (1.0 - pupil), eye) + vec3(flash * 0.22, 0.0, 0.0);
	EMISSION = vec3(0.9, 0.4, 0.03) * eye * (1.0 - pupil) * 0.5 * (1.0 - pale);
	vec2 n = (big.xy - 0.5) * 0.9 + (fine.xy - 0.5) * 0.45;
	NORMAL_MAP = vec3(0.5 + n * (1.0 - eye), 1.0);
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = mix(0.42, 0.75, grain) * (1.0 - eye * 0.8);   // nass
	SPECULAR = 0.32;
}
"""

static func noise(cells: bool, bump: bool) -> NoiseTexture2D:
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.generate_mipmaps = true
	t.as_normal_map = bump
	t.bump_strength = 9.0
	var n := FastNoiseLite.new()
	n.seed = 23
	n.noise_type = FastNoiseLite.TYPE_CELLULAR if cells else FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.045 if cells else 0.012
	n.fractal_octaves = 3
	t.noise = n
	return t

func _dress() -> void:
	var m: Node3D = load("res://models/giant.glb").instantiate()
	add_child(m)
	skel = m.find_children("*", "Skeleton3D", true, false)[0]
	for k in 8:
		bones.append(range(N).map(func(i): return skel.find_bone("arm%d_%d" % [k, i])))
	heads = range(4).map(func(i): return skel.find_bone("head%d" % i))
	body_bone = skel.find_bone("body")
	skin = ShaderMaterial.new()
	skin.shader = Shader.new()
	skin.shader.code = CelLook.shader_code(SKIN)
	skin.set_shader_parameter("pores", noise(true, true))
	skin.set_shader_parameter("blot", noise(false, false))
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var old: BaseMaterial3D = mi.mesh.surface_get_material(0)
		skin.set_shader_parameter("tex", old.albedo_texture)
		skin.set_shader_parameter("eyes", old.emission_texture)
		mi.material_override = skin
		mi.custom_aabb = AABB(Vector3(-60, -60, -60), Vector3(120, 120, 120))
	visible = false

## Setzt alle Gelenke. Sie haben keine Eltern, jedes bekommt seinen Ort im Modell
func _pose() -> void:
	skin.set_shader_parameter("flash", flash)
	skin.set_shader_parameter("pale", smoothstep(0.5, 6.0, mode_t) * 0.6 if mode == DIE else 0.0)
	# Der Mantel richtet sich auf und atmet
	var bend := 0.27 + 0.03 * sin(time * 0.9) - 0.1 * flash
	var limp := smoothstep(2.0, 7.0, mode_t) if mode == DIE else 0.0
	bend = lerpf(bend, -0.12, limp)
	var at := Transform3D(Basis(Vector3.RIGHT, bend), skel.get_bone_rest(heads[0]).origin)
	for i in 4:
		if i > 0:
			at = at * Transform3D(Basis(Vector3.RIGHT, bend), skel.get_bone_rest(heads[i]).origin - skel.get_bone_rest(heads[i - 1]).origin)
		skel.set_bone_pose_position(heads[i], at.origin)
		skel.set_bone_pose_rotation(heads[i], at.basis.get_rotation_quaternion())
		var puff := 1.0 + 0.045 * sin(time * 1.7 - i * 0.6) * (0.3 + i * 0.35)
		skel.set_bone_pose_scale(heads[i], Vector3(puff, puff, 1.0))
	var inv := global_transform.affine_inverse()
	for k in 8:
		var p: Vector3 = BASES[k]
		var list := dirs(k)
		var up := Vector3.UP
		var seg: float = LONG[k] / N
		for i in N:
			var z := inv.basis * list[i]
			var ahead := (z + inv.basis * list[i - 1]).normalized() if i > 0 else z   # im Gelenk die Mitte zwischen beiden Stücken
			up = (up - ahead * up.dot(ahead)).normalized()
			var x := up.cross(ahead)
			skel.set_bone_pose_position(bones[k][i], p)
			skel.set_bone_pose_rotation(bones[k][i], Basis(x, up, ahead).orthonormalized().get_rotation_quaternion())
			p += z * seg

## Geräusche, Gischt und Erschütterung, bei jedem auf dem eigenen Rechner
func _feel() -> void:
	var s := ship()
	var own: Player = game.players.get(game.me)
	var on: bool = own != null and s != null and game.ship_of(game.me) == s
	if mode != was:
		was = mode
		if mode in [RISE, DIE]:
			game.fx.sound("bellow", net_pos + Vector3.UP * 8.0)
		if mode in [RISE, DIVE, DIE]:
			game.fx.sound("breaker", net_pos)
			for i in 9:
				var a := i * TAU / 9.0
				var q := net_pos + Vector3(cos(a), 0, sin(a)) * 11.0
				game.fx.spout(Vector3(q.x, game.water(q), q.z), 2.6 if mode == RISE else 1.7)
			if on:
				own.shake = maxf(own.shake, 0.6)
	for id in acts:
		var a: Dictionary = acts[id]
		var due := HITS if a.kind == SLAM else WRAP - 0.6
		if a.t < due or a.end < 0.0 or felt.has(id) or s == null:
			continue
		felt[id] = true
		if a.t > due + 0.6:
			continue
		var z: float = a.z if a.kind == SLAM else GRIPS[int(a.z)][0]
		var spot := s.to_global(Vector3(side * 3.0, 5.5, z))
		game.fx.sound("hull" if a.kind == SLAM else "timber", spot)
		if a.kind == SLAM:
			game.fx.sound("breaker", spot)
			game.fx.puff(spot, Color(0.45, 0.3, 0.17), 46)
			for x in [-6.0, 6.0]:
				var q := s.to_global(Vector3(x, 0, z))
				game.fx.spout(Vector3(q.x, game.water(q), q.z), 1.5)
		if on:
			own.shake = maxf(own.shake, 0.9 if a.kind == SLAM else 0.4)
	if mode == DIE and int(mode_t * 5.0) != int((mode_t - get_process_delta_time()) * 5.0) and mode_t < 9.0:   # Tinte im Wasser
		var a := randf() * TAU
		var q := net_pos + Vector3(cos(a), 0, sin(a)) * randf_range(2.0, 16.0)
		game.fx.spout(Vector3(q.x, game.water(q) + 0.3, q.z), 1.2, Color(0.05, 0.03, 0.06, 0.8))
