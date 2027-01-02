class_name Zones
extends Node3D
## Seemonster-Zonen auf offener See. Rundherum liegt eine rot leuchtende Linie. Wer mit dem Einmaster hinein will, wird gefragt,
## ohne Kanonen geht es nicht, und immer nur ein Bündnis kämpft darin. Alles weitere macht das Monster der Zone.
## Eine neue Zone ist eine neue Zeile in KINDS, ein neues Monster ein Skript wie Giant, eingetragen in BEASTS.
## Die Lage folgt wie die der Inseln aus der Zahl der Welt. So kennt sie jeder Rechner, auch in alten Spielständen.

const KINDS := [
	{"name": "Krakengrund", "beast": "giant", "foe": "Riesenkrake", "r": 190.0, "far": 760.0},   # far: so weit etwa von der Mitte der Welt
	{"name": "Megalodonriff", "beast": "megalodon", "foe": "Megalodon", "r": 210.0, "far": 1500.0},
]
const BEASTS := {"giant": "res://scripts/giant.gd", "megalodon": "res://scripts/megalodon.gd"}

const SHORE := 190.0       # so weit bleibt die Linie von jeder Insel weg
const RING_RANGE := 2600.0  # visible from farther away, including the second arena
const BOW := 14.0          # so weit vor der Linie hält ein Schiff, gemessen von seiner Mitte
const ASK := 34.0          # ab hier wird gefragt
const OUT := 22.0          # so weit hinter der Linie ist man wirklich draußen
const REST := 20.0         # Sekunden Ruhe zwischen zwei Kämpfen
const LONELY := 45.0       # niemand mehr an Bord: so lange bleibt die Zone reserviert
const IDLE := 300.0        # so lange ohne Treffer, dann treibt die Strömung das Schiff hinaus
const LINGER := 120.0      # nach dem Sieg
const AGAIN := Catalog.DAY # nach einem Sieg kommt der Krake für dasselbe Bündnis erst einen Tag später wieder

var game: Game
var list := []             # {nr, name, foe, beast, r, mid}
var state := {}            # Nummer → {crew, free, won}: wer drin ist (0: niemand), ab welcher Uhrzeit sie frei ist, ob gesiegt wurde
var again := {}            # "Nummer/Bündnis" → Uhrzeit, ab der es wieder darf. Steht im Spielstand
var beasts := {}           # Nummer → Monster, nur während eines Kampfs
var idle := {}             # Server: Nummer → Sekunden ohne Treffer oder ohne Besatzung
var no := -1               # die Zone, für die man gerade Nein gesagt hat
var rings := {}
var tick := 0.0
var sync_t := 0.0
var told := false

# --- Lage ---------------------------------------------------------------------------

static func plan(world: int, isles: Array) -> Array:
	var out := []
	for nr in KINDS.size():
		var k: Dictionary = KINDS[nr]
		var best := Vector2.INF
		var score := 1e9
		# Ein Gitter, das jede Welt anders gegen die Mitte verschiebt. Genommen wird der Platz, der am besten zu far passt
		var shift := Vector2(absi(hash("%d Zone %d" % [world, nr])) % 80, absi(hash("%d Zonen %d" % [world, nr])) % 80)
		for x in range(-2800, 2801, 80):
			for y in range(-2800, 2801, 80):
				var p := Vector2(x, y) + shift
				if p.length() > Isles.EDGE - k.r - 60.0:
					continue
				var s := absf(p.length() - k.far)
				if s >= score or out.any(func(z): return z.mid.distance_to(p) < z.r + k.r + 120.0) or isles.any(func(e): return e[0].distance_to(p) < e[1] + k.r + SHORE):
					continue
				score = s
				best = p
		if best != Vector2.INF:
			out.append({"nr": nr, "name": k.name, "foe": k.foe, "beast": k.beast, "r": k.r, "mid": best})
		else:
			break  # preserve persistent arena IDs if a placement is impossible
	return out

func build(world: int) -> void:
	for nr in beasts.keys():
		_drop(nr)
	for r in rings.values():
		r.queue_free()
	rings.clear()
	state.clear()
	idle.clear()
	no = -1
	list = plan(world, game.isles.map(func(t): return [t.mid, t.form.get("radius", 70.0)]))
	for z in list:
		state[z.nr] = {"crew": 0, "free": 0.0, "won": false}
		if game.visual:
			rings[z.nr] = _ring(z)

## Abstand zur Linie, drinnen negativ
static func edge(z: Dictionary, p: Vector3) -> float:
	return Vector2(p.x - z.mid.x, p.z - z.mid.y).length() - z.r

func near(p: Vector3) -> Dictionary:
	var best := {}
	for z in list:
		if best.is_empty() or edge(z, p) < edge(best, p):
			best = z
	return best

## Liegt ein Ort in einer Zone oder so nah daran?
func inside(p: Vector3, more := 0.0) -> bool:
	return list.any(func(z): return edge(z, p) < more)

## Ein Ort knapp außerhalb, in derselben Richtung
func outside(p: Vector3, more := OUT + 12.0) -> Vector3:
	var z := near(p)
	if z.is_empty() or edge(z, p) >= more:
		return p
	var d: Vector2 = Vector2(p.x, p.z) - z.mid
	d = (d.normalized() if d.length() > 1.0 else Vector2.RIGHT) * (z.r + more)
	return Vector3(z.mid.x + d.x, p.y, z.mid.y + d.y)

# --- Wer darf hinein ----------------------------------------------------------------

## Warum ein Schiff nicht hinein darf. Leer: Es darf
func why(s: Thing, z: Dictionary) -> String:
	if s.data.get("guns", {}).is_empty():
		return "Ohne Kanonen kommt ihr nicht in die Seemonster-Zone.\nBaut unter Deck mindestens eine, nur damit lässt sich der %s verletzen." % z.foe
	var e: Dictionary = state[z.nr]
	if e.crew != 0 and e.crew != s.crew:
		return "Die Seemonster-Zone ist besetzt: „%s“ kämpft gerade%s.\nSobald der Kampf vorbei ist, seid ihr an der Reihe." % [game.crews.get(e.crew, {}).get("name", "Ein anderes Bündnis"), _score(z.nr)]
	var rest: float = again.get("%d/%d" % [z.nr, s.crew], 0.0) - game.clock
	if e.crew != s.crew and rest > 0.0:
		return "Den %s habt ihr besiegt.\nFür euch kommt der nächste in %s." % [z.foe + "n", _span(rest)]
	if e.crew == 0 and e.free > game.clock:
		return "Nach dem letzten Kampf beruhigt sich die See.\nIn %s ist die Seemonster-Zone wieder frei." % _span(e.free - game.clock)
	return ""

func _score(nr: int) -> String:
	return " (Leben des Monsters: %d %%)" % ceili(100.0 * beasts[nr].hp / beasts[nr].top) if beasts.has(nr) else ""

static func _span(s: float) -> String:
	return "%d Sekunden" % ceili(s) if s < 90.0 else "%d Minuten" % ceili(s / 60.0)

func holds(s: Thing, z: Dictionary) -> bool:
	return state[z.nr].crew == s.crew

## Hält ein Schiff vor der Linie auf. Zurück und an ihr entlang geht immer
func hold(s: Thing, from: Vector3, to: Vector3) -> Vector3:
	var z := near(to)
	if z.is_empty() or holds(s, z) or edge(z, to) >= BOW or edge(z, to) >= edge(z, from):
		return to
	var d: Vector2 = (Vector2(to.x, to.z) - z.mid).normalized() * (z.r + minf(edge(z, from), BOW))
	return Vector3(z.mid.x + d.x, to.y, z.mid.y + d.y)

## Die Frage an der Linie, für das eigene Schiff: {z, why, mine}. Leer: gerade nicht. mine: Man entscheidet selbst
func asking() -> Dictionary:
	var s := game.ship_of(game.me)
	if s == null or s.data.has("sinking"):
		return {}
	var z := near(s.position)
	if z.is_empty() or holds(s, z) or edge(z, s.position) > ASK + 40.0:
		no = -1
		return {}
	if no == z.nr or edge(z, s.position) > ASK or edge(z, s.position) < 0.0:
		return {}
	return {"z": z, "why": why(s, z), "mine": game.helmsman(s) in [0, game.me]}

func answer(yes: bool) -> void:
	var a := asking()
	if a.is_empty() or not a.mine:
		return
	no = a.z.nr   # die Frage verschwindet, bei Ja mit der Antwort des Servers
	if yes and a.why == "":
		srv_enter.rpc_id(1, a.z.nr)

@rpc("any_peer", "call_local", "reliable")
func srv_enter(nr: int) -> void:
	var id := game._acting()
	var s := game.ship_of(id) if id != 0 else null
	if s == null or nr < 0 or nr >= list.size() or not game.helmsman(s) in [0, id] or edge(list[nr], s.net_pos) > ASK + 25.0:
		return
	var z: Dictionary = list[nr]
	if why(s, z) != "":
		game._tell(id, why(s, z).replace("\n", " "))
		return
	if state[nr].crew == s.crew:
		return
	state[nr] = {"crew": s.crew, "free": 0.0, "won": false}
	idle[nr] = 0.0
	_all("cl_beast", [nr, true])
	_share()
	for o in s.data.aboard:
		game._tell(o, "Ihr fahrt in den %s. Haltet die Kanonen bereit!" % z.name, Color(1, 0.5, 0.4))
	for r in game.roster:
		if game.stats[r].crew != s.crew:
			game._tell(r, "„%s“ ist in die Seemonster-Zone gesegelt." % game.crews[s.crew].name, Color(1, 0.75, 0.5))

# --- Server: Ablauf eines Kampfs ----------------------------------------------------

func _all(method: String, args: Array) -> void:
	for id in game.roster:
		if id != 1:
			callv("rpc_id", [id, method] + args)
	callv(method, args)

func _share() -> void:
	for id in game.roster:
		send(id)

func send(id: int) -> void:
	if id != 1:
		cl_zones.rpc_id(id, state, again)

## Für jemanden, der gerade dazukommt
func greet(id: int) -> void:
	send(id)
	if id != 1:
		for nr in beasts:
			cl_beast.rpc_id(id, nr, true)

@rpc("authority", "reliable")
func cl_zones(state_: Dictionary, again_: Dictionary) -> void:
	state = state_
	again = again_

@rpc("authority", "reliable")
func cl_beast(nr: int, on: bool) -> void:
	_drop(nr)
	if on and nr < list.size():
		var b: Node3D = load(BEASTS[list[nr].beast]).new()
		b.game = game
		b.zone = list[nr]
		beasts[nr] = b
		add_child(b)

func _drop(nr: int) -> void:
	if beasts.has(nr):
		beasts[nr].queue_free()
		beasts.erase(nr)

## Schiffe eines Bündnisses, die in der Zone sind
func fighters(nr: int) -> Array:
	return game.ships.values().filter(func(s): return s.crew == state[nr].crew and s.data.stage >= Catalog.SHIP.size() and edge(list[nr], s.net_pos) < OUT)

func _physics_process(dt: float) -> void:
	if not game.is_server or game.roster.is_empty():
		return
	for b in beasts.values():
		b.think(dt)
	tick -= dt
	if tick <= 0.0:
		tick = 1.0
		for z in list:
			_judge(z)
	sync_t -= dt
	if sync_t <= 0.0:
		sync_t = 0.1
		for nr in beasts:
			for id in game.roster:
				if id != 1:
					cl_state.rpc_id(id, nr, beasts[nr].report())

@rpc("authority", "unreliable_ordered")
func cl_state(nr: int, d: Array) -> void:
	if beasts.has(nr):
		beasts[nr].follow(d)

## Einmal je Sekunde: Ist der Kampf vorbei?
func _judge(z: Dictionary) -> void:
	var e: Dictionary = state[z.nr]
	if e.crew == 0:
		for s in game.ships.values():   # liegt dort ohne Erlaubnis, zum Beispiel nach einem Neustart
			if edge(z, s.net_pos) < 0.0 and not s.data.has("sinking"):
				_tow(s)
		return
	var ships := fighters(z.nr)
	if ships.is_empty():
		_release(z)
		return
	for s in game.ships.values():
		if s.crew != e.crew and edge(z, s.net_pos) < 0.0:
			_tow(s)
	idle[z.nr] = idle.get(z.nr, 0.0) + 1.0
	var limit := LINGER if e.won else IDLE
	if ships.all(func(s): return s.data.get("aboard", []).is_empty()):
		limit = LONELY
		if not e.get("empty", false):
			e.empty = true
			idle[z.nr] = 0.0
	else:
		if e.get("empty", false):
			idle[z.nr] = 0.0
		e.empty = false
	if ships.any(func(s): return s.data.has("sinking")):
		return
	if idle[z.nr] == limit - 40.0 and not e.empty:
		game._say_crew(e.crew, "Die Strömung wird stärker. %s, sonst treibt sie euch in 40 Sekunden aus der Zone." % ("Segelt hinaus" if e.won else "Trefft den %sn" % z.foe), Color(1, 0.75, 0.5))
	if idle[z.nr] >= limit:
		for s in ships:
			_tow(s)
		_release(z)

## Die Strömung trägt ein Schiff hinaus
func _tow(s: Thing) -> void:
	s.net_pos = outside(s.net_pos)
	game._halt(s)
	game._say_crew(s.crew, "Eine starke Strömung hat euer Schiff aus der Seemonster-Zone getragen.", Color(0.7, 0.9, 1))

func _release(z: Dictionary) -> void:
	var crew: int = state[z.nr].crew
	state[z.nr] = {"crew": 0, "free": game.clock + REST, "won": false}
	_all("cl_beast", [z.nr, false])
	_share()
	for r in game.roster:
		if game.stats[r].crew != crew:
			game._tell(r, "Der Kampf in der Seemonster-Zone ist vorbei. In %s ist sie frei." % _span(REST), Color(1, 0.85, 0.5))

## Ein Treffer, der Kampf läuft also noch
func stir(nr: int) -> void:
	idle[nr] = 0.0

func won(nr: int) -> void:
	state[nr].won = true
	idle[nr] = 0.0
	again["%d/%d" % [nr, state[nr].crew]] = game.clock + AGAIN
	_share()

# --- Was das Schiff spürt -----------------------------------------------------------

## Halten Fangarme das Schiff fest?
func gripped(s: Thing) -> bool:
	return beasts.values().any(func(b): return b.grips(s))

## Zusätzliche Neigung durch Schläge und Umklammerung: um x und z
func sway(s: Thing) -> Vector2:
	var v := Vector2.ZERO
	for b in beasts.values():
		v += b.sway(s)
	return v

## Das Monster, gegen das man gerade kämpft oder das man in der Nähe sieht
func foe(p: Vector3, reach := 420.0) -> Node3D:
	for b in beasts.values():
		if b.shown() and b.global_position.distance_to(p) < reach:
			return b
	return null

# --- Rote Linie ---------------------------------------------------------------------

const LINE := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
uniform vec4 trains[4];
uniform vec4 isles[8];
uniform vec2 calm;
uniform vec3 eye;
uniform float power = 1.0;
varying float up;
varying float arc;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 1.0)).xyz;
	float far = length(w.xz - eye.xz);
	float open = 1.0;
	for (int i = 0; i < 8; i++) {
		open = min(open, smoothstep(calm.x, calm.y, length(w.xz - isles[i].xy) - isles[i].z));
	}
	float h = 0.0;
	for (int i = 0; i < 4; i++) {   // dieselben Wellen wie im Meer, siehe Sea
		vec4 t = trains[i];
		float long = 6.2832 / max(length(t.xy), 0.001);
		float s = sin(dot(w.xz, t.xy) - t.z);
		h += t.w * open * (1.0 - smoothstep(long * 4.0, long * 10.0, far)) * (s + 0.17 * (2.0 * s * s - 1.0));
	}
	up = UV.y;
	arc = UV.x;
	float tall = 6.5 * max(1.0, far / 190.0);   // aus der Ferne bleibt sie sichtbar
	VERTEX.y = h + mix(-0.12, 1.0, UV.y) * tall;
}
void fragment() {
	float core = exp(-pow((up - 0.15) * 17.0, 2.0));
	float veil = exp(-max(up - 0.1, 0.0) * 5.0) * smoothstep(0.0, 0.1, up);
	float run = 0.82 + 0.18 * sin(arc * 3.0 - TIME * 2.2) * sin(arc * 1.3 + TIME * 0.9);
	ALBEDO = mix(vec3(1.0, 0.012, 0.008), vec3(1.7, 0.1, 0.06), core) * (0.85 + 0.35 * run);
	ALPHA = clamp(core * 1.4 + veil * 0.62 * run, 0.0, 1.0) * power;
}
"""

func _ring(z: Dictionary) -> MeshInstance3D:
	const N := 480
	var points := PackedVector3Array()
	var uv := PackedVector2Array()
	var index := PackedInt32Array()
	for i in N + 1:
		var a := i * TAU / N
		for up in 2:
			points.append(Vector3(cos(a) * z.r, up, sin(a) * z.r))
			uv.append(Vector2(a * z.r / 6.0, up))
		if i < N:
			var o := i * 2
			index.append_array([o, o + 1, o + 2, o + 1, o + 3, o + 2])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = points
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = index
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = LINE
	mat.set_shader_parameter("calm", Vector2(Waves.CALM[0], Waves.CALM[1]))
	m.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = Vector3(z.mid.x, Terrain.WATER, z.mid.y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-z.r, -12, -z.r), Vector3(z.r * 2, 110, z.r * 2))
	add_child(mi)
	return mi

func _process(_dt: float) -> void:
	if rings.is_empty() or game.sea == null:
		return
	var eye := get_viewport().get_camera_3d()
	if eye == null:
		return
	for nr in rings:
		var mi: MeshInstance3D = rings[nr]
		mi.visible = edge(list[nr], eye.global_position) < RING_RANGE
		if mi.visible:
			var m: ShaderMaterial = mi.mesh.surface_get_material(0)
			m.set_shader_parameter("trains", Waves.trains)
			m.set_shader_parameter("isles", game.sea.mat_.get_shader_parameter("isles"))
			m.set_shader_parameter("eye", eye.global_position)
