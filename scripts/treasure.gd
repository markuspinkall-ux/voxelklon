class_name Treasure
extends Node
## Schatzkarten. Zu jeder Karte eines Bündnisses gehört eine vergrabene Truhe auf einer unbewohnten Insel, immer nur eine zurzeit:
## Wer eine Karte ansieht, sieht die Truhe seines Bündnisses. Beim Ausgraben ist eine Karte verbraucht, die nächste zeigt eine neue Stelle.
## Der Server merkt sie sich im Spielstand beim Bündnis, unter "map".

const DIGS := 5         # Spatenstiche bis zur Truhe
const REACH := 2.4      # so genau muss man die Stelle treffen
const CLOSE := 12       # gewählt wird unter so vielen Inseln, die am nächsten liegen
const SHORE := 120      # Wert der Wasserlinie im Höhenbild, siehe _relief
const MARKS := {"palm": 20, "bamboo": 6, "pile": 4, "spring": 1, "mine": 1, "bones": 1, "bones_tree": 1}   # so viel davon zeichnet die Karte höchstens ein

signal arrived

var game: Game
var here := {}          # Karte des eigenen Bündnisses: nr, at, name, half, relief, marks, coast. Leer: keine

# --- Server -------------------------------------------------------------------------

## Legt fest, wo die Truhe liegt, falls das Bündnis noch keine sucht
func ensure(id: int) -> void:
	var c: Dictionary = game.crews[game.stats[id].crew]
	if not c.get("map", {}).is_empty():
		return
	c.map = _bury(c)
	if c.map.is_empty():
		game._tell(id, "Auf der Karte ist nichts zu erkennen. Versuch es später noch einmal.")
		return
	_share(game.stats[id].crew)
	game._say_crew(game.stats[id].crew, "Die Schatzkarte zeigt „%s“. Dort liegt eine Truhe vergraben, ihr braucht einen Spaten." % c.map.name, Color(1, 0.85, 0.45))

func _bury(c: Dictionary) -> Dictionary:
	var home := game.isles[c.isle].mid
	var last: int = c.get("map_was", 0)
	var list := range(1, Isles.COUNT + 1).filter(func(nr): return nr != last and game.owner_of(nr) == 0 and game.isles[nr].state != Terrain.LOADING)
	list.sort_custom(func(a, b): return game.isles[a].mid.distance_squared_to(home) < game.isles[b].mid.distance_squared_to(home))
	list = list.slice(0, CLOSE)
	while not list.is_empty():
		var nr: int = list.pop_at(game.rng.randi() % list.size())
		var t := game.isles[nr]
		if t.heights.is_empty():
			t.generate(t.form.seed)
		var there := _things(t)
		for gap in [4.0, 2.6]:
			for tries in 12:   # spread prüft den Hang nur nach zwei Seiten, eine Truhe soll rundum eben stehen
				var spot := Isles.spread(t, game.rng, there.map(func(e): return e[1]), "", 1, 1.0, 14.0, gap, t.form.radius)
				if spot.is_empty():
					break
				var p := Vector2(spot[0][1].x - t.mid.x, spot[0][1].z - t.mid.y)
				if Game.shaft(t).any(func(k): return Pits.gap(k, p) < 0.7):   # am Stollen bliebe die Truhe oben liegen
					continue
				if t.slope(spot[0][1].x, spot[0][1].z, 1.0) < 0.95 and t.pits.at(p.x, p.y) == 0.0:
					return _draw_up(nr, spot[0][1], there)
	return {}

## Was auf einer Insel steht und liegt: [Art, Ort]. War noch niemand dort, steht es trotzdem schon fest
func _things(t: Terrain) -> Array:
	if t.state == Terrain.AWAKE:
		return game._belongings(t).map(func(d): return [d[1], d[2]])
	return t.stored.map(func(d): return [d[1], d[2]]) if t.known else Isles.stock(t).map(func(e): return [e[0], e[1]])

func _draw_up(nr: int, at: Vector3, there: Array) -> Dictionary:
	var t := game.isles[nr]
	var marks := []
	var left := MARKS.duplicate()
	there = there.duplicate()
	there.sort_custom(func(a, b): return a[1].distance_squared_to(at) < b[1].distance_squared_to(at))   # Nahes hilft beim Suchen am meisten
	there = there.filter(func(e): return MARKS.get(e[0], 0) == 1) + there   # was es nur einmal gibt, zuerst
	for e in there:
		if left.get(e[0], 0) > 0 and marks.all(func(m): return m[1].distance_to(Vector2(e[1].x, e[1].z)) > (6.5 if e[1].distance_to(at) < 18.0 else 10.0)):
			left[e[0]] -= 1
			marks.append([e[0], Vector2(e[1].x, e[1].z)])
	var a := t.angle_of(at) + game.rng.randf_range(-0.9, 0.9)
	var coast := t.coast_at(a, 0.0)
	return {"nr": nr, "at": at, "name": t.form.name, "half": minf(t.form.radius * 1.42 + 8.0, 98.0), "relief": _relief(t), "marks": marks, "coast": Vector2(coast.x, coast.z), "left": DIGS}

## Höhen in einem Byte: am Ufer fein, oben grob
static func _relief(t: Terrain) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(Terrain.N * Terrain.N)
	for i in b.size():
		b[i] = clampi(roundi(relief_of(t.heights[i])), 0, 255)
	return b.compress(FileAccess.COMPRESSION_DEFLATE)

static func relief_of(h: float) -> float:
	return (h + 3.0) * 40.0 if h < 2.0 else 200.0 + (h - 2.0) * 2.4

func _share(crew: int) -> void:
	for id in game.stats:
		if game.stats[id].crew == crew:
			send(id)

func send(id: int) -> void:
	game._one(id, "cl_treasure", [game.crews[game.stats[id].crew].get("map", {})])

## Wer eine Karte dabeihat: am liebsten der Grabende selbst, sonst jemand aus dem Bündnis, der gerade da ist. 0: niemand
func _bearer(id: int) -> int:
	for o in [id] + game.stats.keys():
		if game.stats[o].crew == game.stats[id].crew and game.stats[o].inv.count("map") > 0:
			return o
	return 0

## Ein Spatenstich. false: hier liegt nichts, es wird ganz normal gegraben
func dig(id: int, pos: Vector3) -> bool:
	var crew: int = game.stats[id].crew
	var m: Dictionary = game.crews[crew].get("map", {})
	if m.is_empty() or Vector2(pos.x - m.at.x, pos.z - m.at.z).length() > REACH or absf(pos.y - m.at.y) > 2.8 or game.isles[m.nr].state != Terrain.AWAKE:
		return false
	var who := _bearer(id)
	if who == 0:
		game._tell(id, "Hier müsste es sein. Aber ohne Schatzkarte findest du die Stelle nicht wieder.")
		return true
	m.left -= 1
	# Das Loch wächst beim Kreuz, am Ende passt die Truhe hinein
	var t := game.isles[m.nr]
	var cross := Vector2(m.at.x - t.mid.x, m.at.z - t.mid.y)
	var hit := cross + Vector2(pos.x - m.at.x, pos.z - m.at.z).limit_length(0.5 * m.left / DIGS)
	var n: int = DIGS - m.left
	game._carve(t, t.pits.stab(t, hit, game.rooted(m.at), 0.25 + 0.12 * n, 0.12 * n + 0.05))
	game._all("cl_dug", [pos])
	if m.left > 0:
		game._tell(id, "Dein Spaten stößt auf Holz!" if m.left == 1 else "Die Erde ist hier ganz locker …", Color(1, 0.85, 0.45))
		return true
	game.crews[crew].map = {}
	game.crews[crew].map_was = m.nr
	game.stats[who].inv.take("map", 1)
	game._send_inv(who)
	game._spawn("treasure", t.at(m.at.x, m.at.z), game.players[id].net_yaw)
	game._all("cl_sound", ["stage", m.at])
	game._say_crew(crew, "%s hat auf „%s“ die Schatztruhe ausgegraben!" % [game.roster[id].name, game.isle_name(game.isles[m.nr])], Color(1, 0.85, 0.45))
	_share(crew)
	game.save()
	return true

# --- Zufällig auffindbare, kartenlose Schätze -------------------------------------
# Ein Fundfeld ist durch Welt und Insel festgelegt. Kein neuer Wurf beim Zuschütten,
# Ausloggen oder Neustart; bereits ausgegrabene Felder bleiben im Inselspielstand.
const BURIED_CELL := 6.0
const BURIED_ODDS := 12

func buried_cell(t: Terrain, pos: Vector3) -> Vector2i:
	return Vector2i((Vector2(pos.x - t.mid.x, pos.z - t.mid.y) / BURIED_CELL).floor())

func buried_depth(t: Terrain, cell: Vector2i) -> float:
	var h := hash("%d|%d|%d|%d|Piratenschatz" % [game.world, game.isles.find(t), cell.x, cell.y])
	if posmod(h, BURIED_ODDS) != 0:
		return 0.0
	return 1.7 + float(posmod(h / BURIED_ODDS, 6)) * 0.1

# Nur nach einem erfolgreichen normalen Spatenstich aufgerufen (Server).
func discover_buried(id: int, t: Terrain, pos: Vector3, before: float) -> bool:
	if t.form.has("navy") or t.form.has("harbor") or game.neutral_at(pos) or game.navy_at(pos):
		return false
	var cell := buried_cell(t, pos)
	if t.buried_found.has(cell):
		return false
	var target := buried_depth(t, cell)
	var q := Vector2(pos.x - t.mid.x, pos.z - t.mid.y)
	var depth := t.pits.at(q.x, q.y)
	if target <= 0.0 or depth < target or depth <= before + 0.001:
		return false
	# Rund um die Truhe muss ausreichend Erde abgetragen sein, nicht nur ein schmaler Rand.
	for offset in [Vector2(0.35, 0), Vector2(-0.35, 0), Vector2(0, 0.35), Vector2(0, -0.35)]:
		if t.pits.at(q.x + offset.x, q.y + offset.y) < target - 0.5:
			return false
	t.buried_found[cell] = true
	var at := t.at(pos.x, pos.z)
	game._spawn("treasure", at, game.players[id].net_yaw)
	game._all("cl_sound", ["stage", at])
	game._tell(id, "Dein Spaten stößt auf Holz – eine vergrabene Schatztruhe! Drücke E zum Öffnen.", Color(1, 0.85, 0.45))
	game.save()
	return true

# --- Anzeige ------------------------------------------------------------------------

## Liegt die Truhe hier unter dem Spaten?
func under(p: Vector3) -> bool:
	return not here.is_empty() and Vector2(p.x - here.at.x, p.z - here.at.z).length() < REACH
