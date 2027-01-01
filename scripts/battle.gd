class_name Battle
extends Node3D
## Seegefecht: Kanonen, Kugeln, Lecks, die Vorratskiste und die Werkbank unter Deck, dazu feindliche Schiffe.
## Im Schiff stehen dafür in data: guns (gebaute Plätze), leaks (Orte im Schiff), water (0 bis 1) und store (Kiste).

const SPEED := 46.0        # Mündungsgeschwindigkeit
const FALL := 9.8
const RELOAD := 6.0
const LEAKS := 6
const HULL := 9            # Rumpfpunkte eines Spielerschiffs
const FLOOD := 1.0 / 420.0 # je Leck und Sekunde
const PUMP := 1.0 / 45.0   # so schnell läuft es ab, wenn alles dicht ist
const WASH := 0.03        # so viel drückt ein Brecher je Meter Höhe in den Laderaum
const WASHED := 0.5        # mehr wird es durch Brecher allein nie, ohne Leck sinkt also kein Schiff
const SOLO_REPAIR_DELAY := 3.0
const SOLO_BOARD_HP := 55.0
const PATCH := 2           # Holz je Leck
const STORE := 18
const DOWN := 9.0          # Sekunden bis zum Untergang

var game: Game
var guards := {}
var raiders := {}          # Nummer → Raider
var shots := []            # fliegende Kugeln: [Ort, Tempo, Zeit, Schiff, Kugel im Bild]
var washed := {}           # Server: Schiff → letzter Brecher, der es getroffen hat
var going := {}            # Server: sinkende Schiffe und wie viele Sekunden ihnen bleiben
var repair_at := {}       # solo repair cooldown per ship
var loading := {}          # "Schiff/Platz" → Zeitpunkt, ab dem wieder geschossen werden kann
var next_raider := 1
var calm := 200.0          # Server: Sekunden bis zum nächsten Feind
var tick := 0.0
var sync_t := 0.0

# --- Was man unter Deck tun kann ----------------------------------------------------

static func solo_mode() -> bool:
	return not Net.online and not Net.dedicated

static func hull(s: Thing) -> int:
	return clampi(int(s.data.get("hull", HULL)), 0, HULL)

static func leak_at(s: Thing, deck: Vector3) -> int:
	var list: Array = s.data.get("leaks", [])
	if deck.y > 3.6:
		return -1
	for i in list.size():
		if Vector2(list[i].x - deck.x, list[i].z - deck.z).length() < 1.5:
			return i
	return -1

func ready_in(s: Thing, i: int) -> float:
	return maxf(0.0, (loading.get("%d/%d" % [s.id, i], 0) - Time.get_ticks_msec()) / 1000.0)

## Only actual ship storage counts, not players' backpacks or crates ashore.
static func supplies(s: Thing,item: String) -> int:
	var n:=0
	var stores:Array=[s.data.get("store",[])]
	for box in s.data.get("boxes",[]):
		if Crate.kind(box)=="box":stores.append(box[3])
	for store in stores:
		for e in store:
			if e!=null and e[0]==item:
				n+=int(e[1])
	return n

static func spend_supply(s:Thing,item:String,n:int) -> Dictionary:
	if n<=0 or supplies(s,item)<n:
		return {}
	var store:Array=s.data.get("store",[]).duplicate(true)
	var boxes:Array=s.data.get("boxes",[]).duplicate(true)
	var stores:Array=[store]
	for box in boxes:
		if Crate.kind(box)=="box":stores.append(box[3])
	for cells in stores:
		for i in cells.size():
			if n<=0:
				break
			if cells[i]!=null and cells[i][0]==item:
				var take:=mini(n,int(cells[i][1]))
				cells[i][1]-=take
				n-=take
				if cells[i][1]<=0:
					cells[i]=null
	return {"store":store,"boxes":boxes}

func _balls(_id: int,s:Thing) -> int:
	return supplies(s,"ball")

func _take_ball(_id:int,s:Thing) -> bool:
	var stock:=spend_supply(s,"ball",1)
	if stock.is_empty():
		return false
	_change(s,stock)
	return true

func _change(s: Thing, what: Dictionary) -> void:
	var d: Dictionary = s.data.duplicate(true)
	d.merge(what, true)
	game._set_data(s.id, d)

## Wer etwas unter Deck will, und sein Schiff. Leer, wenn es nicht geht
func _below(at: Vector3, reach := 2.4) -> Array:
	var id := game._acting()
	var s := game.ship_of(id) if id != 0 else null
	if s == null or s.data.get("boarding_hp", 0.0) > 0.0 or game.players[id].deck.distance_to(at) > reach:
		return []
	return [id, s]

## Kanone bauen oder abfeuern. yaw und pitch: Blick des Schützen, gemessen von der Schussrichtung der Luke
@rpc("any_peer", "call_local", "reliable")
func srv_gun(i: int, yaw: float, pitch: float) -> void:
	if i < 0 or i >= ShipDeck.GUNS.size() or not is_finite(yaw) or not is_finite(pitch):
		return
	var who := _below(ShipDeck.GUNS[i])
	if who.is_empty():
		return
	var id: int = who[0]
	var s: Thing = who[1]
	if game.neutral_at(s.net_pos):
		return
	if game.foreign(s, game.stats[id].crew):
		return
	var guns: Dictionary = s.data.get("guns", {}).duplicate()
	if not guns.has(i):
		var inv: Inv = game.stats[id].inv
		if not inv.has_all(Catalog.GUN_COST):
			var have := {}
			for k in Catalog.GUN_COST:
				have[k] = inv.count(k)
			game._tell(id, "Für eine Kanone fehlt noch etwas: %s." % Catalog.cost_text(Catalog.GUN_COST, have))
			return
		for k in Catalog.GUN_COST:
			inv.take(k, Catalog.GUN_COST[k])
		guns[i] = true
		_change(s, {"guns": guns})
		game._send_inv(id)
		game._all("cl_sound", ["build", s.to_global(ShipDeck.GUNS[i])])
		game._say_crew(game.stats[id].crew, "%s hat eine Kanone gebaut, %d von %d stehen." % [game.roster[id].name, guns.size(), ShipDeck.GUNS.size()], Color(0.7, 1, 0.8))
		return
	if ready_in(s, i) > 0.0:
		return
	if not _take_ball(id, s):
		game._tell(id, "Keine Kanonenkugeln in den Bordkisten. Lege hergestellte Kugeln dort hinein.")
		return
	_fire(s, i, clampf(yaw, -0.4, 0.4), clampf(pitch, -0.2, 0.35), true)

## Vom Steuer aus, für alle, die allein segeln: die ganze Breitseite auf einmal
@rpc("any_peer", "call_local", "reliable")
func srv_broadside(right: bool) -> void:
	var id := game._acting()
	var s := game.ship_of(id) if id != 0 else null
	if s == null or game.helmsman(s) != id or s.data.has("sinking") or s.data.get("boarding_hp", 0.0) > 0.0:
		return
	if game.neutral_at(s.net_pos):
		return
	if s.data.aboard.size() > 1:
		game._tell(id, "Mit Mannschaft feuert ihr unter Deck, jeder an seiner Kanone.")
		return
	if solo_mode():
		_solo_volley(id,s)
		return
	var side := 1.0 if right else -1.0
	var built := 0
	var fired := 0
	for i in ShipDeck.GUNS.size():
		if signf(ShipDeck.GUNS[i].x) != side or not s.data.get("guns", {}).has(i):
			continue
		built += 1
		if ready_in(s, i) > 0.0:
			fired += 1
			continue
		if not _take_ball(id, s):
			game._tell(id, "Keine Kanonenkugeln mehr in den Bordkisten.")
			return
		var a := _aim(s, i)
		_fire(s, i, a.x, a.y)
		fired += 1
	if built == 0:
		game._tell(id, "Auf dieser Seite steht noch keine Kanone. Gebaut wird unter Deck.")

## Solo: select the nearest valid target on a flank before spending ammunition.
func _solo_volley(id: int, s: Thing) -> void:
	var aims := {}
	var nearest := INF
	var side := 0.0
	for i in ShipDeck.GUNS.size():
		if not s.data.get("guns", {}).has(i):
			continue
		var aim := _aim_target(s,i)
		if aim.is_empty():
			continue
		aims[i] = aim
		if aim.distance < nearest:
			nearest = aim.distance
			side = signf(ShipDeck.GUNS[i].x)
	if aims.is_empty():
		game._tell(id,"Kein Gegner in Reichweite einer gebauten Breitseite.")
		return
	var fired := 0
	for i in aims:
		if signf(ShipDeck.GUNS[i].x) != side or ready_in(s,i)>0.0:
			continue
		if not _take_ball(id,s):
			game._tell(id,"Keine Kanonenkugeln mehr in den Bordkisten.")
			break
		var a: Vector2 = aims[i].angle
		_fire(s,i,a.x,a.y)
		fired += 1
	if fired > 0:
		game._tell(id,"Breitseite: %d Kanonen abgefeuert." % fired,Color(1,.9,.6))

## Solo repair at the helm. Inventory and the actual ship supply chest are consumed.
@rpc("any_peer","call_local","reliable")
func srv_solo_patch() -> void:
	var id := game._acting()
	var s := game.ship_of(id) if id != 0 else null
	if not solo_mode() or s == null or game.helmsman(s) != id or s.data.aboard.size()!=1 or s.data.has("sinking") or s.data.get("boarding_hp",0.0)>0.0:
		return
	var leaks: Array = s.data.get("leaks", []).duplicate()
	if leaks.is_empty() and hull(s) >= HULL:
		return
	if Time.get_ticks_msec() < repair_at.get(s.id,0):
		return
	var stock:=spend_supply(s,"wood",PATCH)
	if stock.is_empty():
		game._tell(id,"Für eine Reparatur brauchst du %d Holz in den Bordkisten." % PATCH)
		return
	var at := Vector3.ZERO
	var was_leak := not leaks.is_empty()
	if was_leak:
		at = leaks.pop_front()
	var repaired := HULL if was_leak and leaks.is_empty() else mini(HULL,hull(s)+1)
	_change(s,stock.merged({"leaks":leaks,"hull":repaired},true))
	repair_at[s.id] = Time.get_ticks_msec()+int(SOLO_REPAIR_DELAY*1000)
	game._all("cl_sound",["build",s.to_global(at)])
	game._tell(id,"Repariert: Rumpf %d/%d, Lecks %d." % [repaired,HULL,leaks.size()],Color(.7,1,.8))

## Werkbank: ein Schwung Kanonenkugeln
@rpc("any_peer", "call_local", "reliable")
func srv_bench() -> void:
	var who := _below(ShipDeck.BENCH)
	if who.is_empty():
		return
	var id: int = who[0]
	var inv: Inv = game.stats[id].inv
	if not inv.has_all(Catalog.BALL_COST):
		var have := {}
		for k in Catalog.BALL_COST:
			have[k] = inv.count(k)
		game._tell(id, "Für Kanonenkugeln brauchst du: %s." % Catalog.cost_text(Catalog.BALL_COST, have))
		return
	for k in Catalog.BALL_COST:
		inv.take(k, Catalog.BALL_COST[k])
	game._give(id, "ball", Catalog.BALLS)
	game._all("cl_sound", ["craft", who[1].to_global(ShipDeck.BENCH)])

## Leck mit Holz abdichten
@rpc("any_peer", "call_local", "reliable")
func srv_patch() -> void:
	var id := game._acting()
	var s := game.ship_of(id) if id != 0 else null
	var i := leak_at(s, game.players[id].deck) if s else -1
	if i < 0 or s.data.has("sinking") or game.helmsman(s) == id:
		return
	var stock:=spend_supply(s,"wood",PATCH)
	if stock.is_empty():
		game._tell(id,"Zum Abdichten brauchst du %d Holz in den Bordkisten." % PATCH)
		return
	var leaks: Array = s.data.leaks.duplicate()
	var at: Vector3 = leaks.pop_at(i)
	_change(s, stock.merged({"leaks": leaks, "hull": HULL if leaks.is_empty() else mini(HULL, hull(s) + 1)},true))
	game._all("cl_sound", ["build", s.to_global(at)])
	if leaks.is_empty():
		for o in s.data.aboard:
			game._tell(o, "Alle Lecks sind dicht, der Rumpf ist repariert und das Wasser läuft ab.", Color(0.7, 1, 0.8))

## Vorratskiste: "swap" tauscht mit dem Mauszeiger, "out" holt einen Stapel in den Rucksack, "in" legt einen hinein
@rpc("any_peer", "call_local", "reliable")
func srv_store(op: String, i: int) -> void:
	var who := _below(ShipDeck.STORE, 3.0)
	if who.is_empty():
		return
	var inv: Inv = game.stats[who[0]].inv
	var store: Array = who[1].data.get("store", []).duplicate(true)
	store.resize(STORE)
	var mine: String = inv.item_at(Inv.HAND if op == "swap" else i) if op in ["swap", "in"] else ""
	if mine != "" and Inv.stuck(mine):
		game._tell(who[0], "%s wirst du nicht mehr los." % Catalog.ITEMS[mine].name)
		return
	if op in ["swap","in"] and Crate.food(inv.item_at(Inv.HAND if op=="swap" else i)):
		game._tell(who[0],"Lebensmittel gehören ins Salzlakefass.")
		return
	if not game._take_found_gold(who[0], store, op, i) and not Crate.move(inv, store, op, i):
		return
	_change(who[1], {"store": store})
	game._send_inv(who[0])

# --- Schießen -----------------------------------------------------------------------

## Mündung und Richtung: yaw und pitch weichen von der Achse der Luke ab
static func muzzle(i: int) -> Vector3:
	var g: Vector3 = ShipDeck.GUNS[i]
	return Vector3(signf(g.x) * 3.75, 2.45, g.z)

static func heading(i: int, yaw: float, pitch: float) -> Vector3:
	return Vector3(signf(ShipDeck.GUNS[i].x), 0, 0).rotated(Vector3.UP, yaw) * cos(pitch) + Vector3.UP * sin(pitch)

## Zielt auf den nächsten Gegner auf dieser Seite und hält vor. Ohne Ziel geht es geradeaus.
func _aim(s: Node3D, i: int) -> Vector2:
	var a := _aim_target(s,i)
	return a.get("angle",Vector2(0,0.06))

func _aim_target(s: Node3D,i: int) -> Dictionary:
	var best := {}
	var near := 110.0
	var from := s.to_global(muzzle(i))
	for t in _targets(s):
		var speed: Vector3 = Vector3(sin(t.rotation.y), 0, cos(t.rotation.y)) * t.net_speed - Vector3(sin(s.rotation.y), 0, cos(s.rotation.y)) * s.net_speed
		var to: Vector3 = t.global_position
		var d := Vector2(to.x - from.x, to.z - from.z).length()
		to += speed * d / SPEED
		d = Vector2(to.x - from.x, to.z - from.z).length()
		var v: Vector3 = (to - from).rotated(Vector3.UP, -s.rotation.y) * signf(ShipDeck.GUNS[i].x)
		var yaw := -atan2(v.z, v.x)
		if d < near and absf(yaw) < 0.4:
			near = d
			best = {"distance":d,"angle":Vector2(yaw, clampf(0.5 * asin(clampf(FALL * d / (SPEED * SPEED), 0.0, 1.0)) + atan2(t.position.y - s.position.y, d), -0.1, 0.3))}
	return best

## Worauf ein Schiff schießen kann
func _targets(s: Node3D) -> Array:
	var out: Array = raiders.values().filter(func(r): return r != s and r.sinking <= 0.0)
	if s is Raider:
		out = []
	else:
		for b in game.zones.beasts.values():
			if b.shown() and b.hp > 0 and game.zones.state[b.zone.nr].crew == s.crew:
				out.append(b)
	for o in game.ships.values():
		if o != s and not o.data.has("sinking") and o.data.stage >= Catalog.SHIP.size() and (s is Raider or o.crew != s.crew) and not o.data.get("aboard", []).is_empty():
			out.append(o)
	return out

## by_eye: von Hand gezielt, dann neigt sich der Schuss mit dem Schiff
func _fire(s: Node3D, i: int, yaw: float, pitch: float, by_eye := false) -> void:
	var from := s.to_global(muzzle(i))
	var way := heading(i, yaw, pitch)
	var v: Vector3 = (s.global_basis * way if by_eye else way.rotated(Vector3.UP, s.rotation.y)) * SPEED + Vector3(sin(s.rotation.y), 0, cos(s.rotation.y)) * s.net_speed
	for r in game.roster:
		if r != 1:
			cl_fire.rpc_id(r, s.id if s is Thing else -s.id, i, from, v)
	cl_fire(s.id if s is Thing else -s.id, i, from, v)

@rpc("authority", "reliable")
func cl_fire(sid: int, i: int, from: Vector3, v: Vector3) -> void:
	loading["%d/%d" % [sid, i]] = Time.get_ticks_msec() + int(RELOAD * 1000)
	var ball: Node3D = null
	if game.visual:
		ball = Catalog.item_model("ball")
		ball.position = from
		add_child(ball)
		game.fx.sound("cannon", from)
		game.fx.flash(from)
		for k in 3:
			game.fx.smoke(from + v.normalized() * (0.4 + k * 0.7))
		var gun: Node3D = null
		if sid > 0 and game.things.has(sid) and game.things[sid].inside:
			gun = game.things[sid].inside.get_node("Gun%d" % i)
		if gun:   # Rückstoß
			var home: Vector3 = ShipDeck.GUNS[i]
			gun.position = home - Vector3(signf(home.x) * 0.45, 0, 0)
			gun.create_tween().tween_property(gun, "position", home, 1.6).set_trans(Tween.TRANS_SINE)
		var p: Player = game.players.get(game.me)
		if p and p.position.distance_to(from) < 8.0:
			p.shake = 0.3
	shots.append([from, v, 0.0, sid, ball])

## Welches Schiff eine Kugel gerade trifft
func _struck(p: Vector3, sid: int) -> Node3D:
	for s in game.ships.values() + raiders.values():
		if (s.id if s is Thing else -s.id) == sid or (s is Thing and (s.data.stage < 2 or s.data.has("sinking"))) or (s is Raider and s.sinking > 0.0):
			continue
		var d: float = p.y - s.position.y
		if d > 0.2 and d < 6.0 and ShipDeck.gap(s.position, s.rotation.y, p) < 0.35:
			return s
	for b in game.zones.beasts.values():
		if b.struck(p):
			return b
	return null

func _fly(dt: float) -> void:
	for n in range(shots.size() - 1, -1, -1):
		var e: Array = shots[n]
		var over := false
		for step in 3:   # in kleinen Schritten, sonst fliegt sie durch ein Schiff hindurch
			e[1].y -= FALL * dt / 3.0
			e[0] += e[1] * dt / 3.0
			var s := _struck(e[0], e[3])
			if s:
				over = true
				if game.is_server:
					_hit(s, e[0], e[3])
			elif e[0].y < minf(game.water(e[0]), Waves.trough(e[0].x, e[0].z)):   # flache Schüsse gehen durch einen Wellenkamm hindurch
				over = true
				game.fx.sound("plunge", e[0])
				game.fx.puff(Vector3(e[0].x, game.water(e[0]) + 0.2, e[0].z), Color(0.92, 0.97, 1.0), 26)
			elif e[0].y < game.height(e[0].x, e[0].z):
				over = true
				game.fx.puff(e[0], Color(0.7, 0.6, 0.42), 20)
			if over:
				break
		e[2] += dt
		if e[4]:
			e[4].position = e[0]
		if over or e[2] > 6.0:
			if e[4]:
				e[4].queue_free()
			shots.remove_at(n)

func _hit(s: Node3D, p: Vector3, by: int) -> void:
	if game.neutral_at(s.global_position):
		return
	if (s is Thing and s.data.has("sinking")) or (s is Raider and s.sinking > 0.0):
		return
	if not (s is Thing or s is Raider):   # ein Seemonster
		for r in game.roster:
			if r != 1:
				cl_flesh.rpc_id(r, p)
		cl_flesh(p)
		if game.things.has(by) and game.things[by].crew == game.zones.state[s.zone.nr].crew:
			s.wound(p, by)
		return
	for r in game.roster:
		if r != 1:
			cl_struck.rpc_id(r, p)
	cl_struck(p)
	if s is Raider:
		# Marine is neutral at sea until a player ship actually hits it.
		# Never nominate a passing or closer vessel as a replacement target.
		if s.navy >= 0 and by > 0 and game.ships.has(by):
			var attacker: Thing = game.ships[by]
			if not attacker.data.has("sinking") and not game.neutral_at(attacker.net_pos):
				s.prey = attacker
		s.hp -= 1
		if s.disabled:
			s.net_speed = 0.0
		if s.hp <= 0:
			_sink(s, by)
		return
	_change(s, {"hull": maxi(0, hull(s) - 1)})
	if hull(s) == 0:
		_founder(s)
		return
	leak(s, s.to_local(p), "Treffer! Unter Deck dringt Wasser ein, dichtet das Leck mit Holz ab.")

## Ein Leck nahe einem Ort im Schiff
func leak(s: Thing, at: Vector3, text: String) -> void:
	if game.neutral_at(s.net_pos):
		return
	if s.data.has("sinking"):
		return
	var leaks: Array = s.data.get("leaks", []).duplicate()
	if leaks.size() >= LEAKS:
		return
	var side := 1.0 if at.x > 0.0 else -1.0
	var from := clampf(at.z, -3.3, 6.3)
	var free := false
	for i in 200:   # die nächste Stelle neben Kanonen und anderen Lecks, damit man immer herankommt
		var z := from + 0.05 * ((i + 1) / 2) * (1.0 if i % 2 else -1.0)
		at = Vector3(side * (2.72 if z < 5.0 else 2.45), 2.05, z)
		free = z >= -3.4 and z <= 6.7 and not ShipDeck.GUNS.any(func(g): return signf(g.x) == side and absf(g.z - z) < 0.9) \
			and not leaks.any(func(o): return o.distance_to(at) < 0.6)
		if free:
			break
	if not free:
		return
	leaks.append(at)
	_change(s, {"leaks": leaks})
	for o in s.data.get("aboard", []):
		game._tell(o, text, Color(1, 0.5, 0.4))

@rpc("authority", "reliable")
func cl_flesh(p: Vector3) -> void:
	game.fx.sound("snap", p)
	game.fx.sound("splash", p)
	game.fx.puff(p, Color(0.16, 0.05, 0.1), 40)
	game.fx.spout(p, 0.5, Color(0.12, 0.05, 0.12, 0.8))

@rpc("authority", "reliable")
func cl_struck(p: Vector3) -> void:
	game.fx.sound("hull", p)
	game.fx.puff(p, Color(0.45, 0.3, 0.17), 30)
	var me: Player = game.players.get(game.me)
	if me and me.position.distance_to(p) < 12.0:
		me.shake = 0.5

# --- Wasser im Schiff ---------------------------------------------------------------

func _flood(dt: float) -> void:
	for s in game.ships.values():
		var w: float = s.data.get("water", 0.0)
		var n: int = s.data.get("leaks", []).size()
		if s.data.has("sinking") or w >= 1.0:
			_founder(s)
			continue
		if n > 0 and s.data.get("aboard", []).is_empty():
			continue   # ein verlassenes Schiff bleibt liegen, wie es ist, auch mit Lecks
		# Im Gewitter läuft das Wasser auf offener See nur langsam ab, die Brecher sind schneller
		var rough := Waves.storm * Waves.open(s.net_pos.x, s.net_pos.z)
		var pulled := game.zones.gripped(s)   # Fangarme drücken es unter die Wellen
		var to := clampf(w + ((n * FLOOD if n > 0 else 0.0) + Giant.PULL if pulled else n * FLOOD if n > 0 else -PUMP * lerpf(1.0, 0.2, rough)) * dt, 0.0, 1.0)
		var b := Waves.breaker(s.id, s.net_pos) if not s.data.get("aboard", []).is_empty() else {}
		if not b.is_empty() and b.since >= 0.0 and b.since < 2.5 and washed.get(s.id, -1) != b.nr:
			washed[s.id] = b.nr
			var most := 1.0 if n > 0 else maxf(WASHED, to)
			to = minf(to + b.tall * WASH * (1.0 + Waves.storm * 0.4), most)
			if w < 0.25 and to >= 0.25 and n == 0:
				for o in s.data.aboard:
					game._tell(o, "Brecher drücken Wasser in den Laderaum, das Schiff wird langsamer. In ruhigem Wasser läuft es wieder ab.", Color(1, 0.75, 0.5))
		if to != w:
			s.data["water"] = to
			for r in game.roster:
				if r != 1:
					cl_water.rpc_id(r, s.id, to)
			if w < 0.6 and to >= 0.6:
				for o in s.data.get("aboard", []):
					game._tell(o, "Der Laderaum läuft voll! Dichtet die Lecks ab, sonst sinkt das Schiff.", Color(1, 0.5, 0.4))
			if to >= 1.0:
				_founder(s)

## Vollgelaufen: Das Schiff geht mit Mann und Maus unter. Kanonen und Ladung sind weg, die Blaupause auf dem Tisch bleibt.
func _founder(s: Thing) -> void:
	if not s.data.has("sinking"):
		game._halt(s)
		_change(s, {"sinking": true, "helm": 0, "water": 1.0, "hull": 0})
		going[s.id] = DOWN
		game._all("cl_sound", ["timber", s.net_pos])
		game._say_crew(s.crew, "Euer Einmaster sinkt!", Color(1, 0.5, 0.4))
		return
	going[s.id] = going.get(s.id, DOWN) - 1.0
	if going[s.id] > 0.0:
		return
	going.erase(s.id)
	for id in s.data.aboard.duplicate():
		if game.stats.has(id) and game.stats[id].alive:
			game._die(id, "ist mit dem Schiff untergegangen")
	game._say_crew(s.crew, "Das Schiff ist verloren, mit allen Kanonen und der Ladung. Die Blaupause habt ihr noch.", Color(1, 0.7, 0.5))
	game._all("cl_gone", [s.id, false])

@rpc("authority", "unreliable_ordered")
func cl_water(sid: int, w: float) -> void:
	if game.ships.has(sid) and game.ships[sid].data is Dictionary:
		game.ships[sid].data["water"] = w

# --- Feindliche Schiffe ---------------------------------------------------------------

func _physics_process(dt: float) -> void:
	_fly(dt)
	if not game.is_server or game.roster.is_empty():
		return
	tick -= dt
	if tick <= 0.0:
		tick = 1.0
		_flood(1.0)
		_lookout()
		_navy_watch()
	for g in guards.values():
		g.think(dt)
	for r in raiders.values():
		if r.sinking <= 0.0:
			_steer(r, dt)
	sync_t -= dt
	if sync_t <= 0.0:
		sync_t = 0.1
		var crew_state := []
		for g in guards.values():
			crew_state.append([g.id,g.island,g.slot,g.position,g.rotation.y,g.hp,g.net_speed])
		for id in game.roster:
			if id != 1:
				cl_guards.rpc_id(id,crew_state)
		if not raiders.is_empty() or told:
			told = not raiders.is_empty()
			var list := []
			for r in raiders.values():
				if r.sinking <= 0.0:
					list.append([r.id, r.net_pos, r.net_yaw, r.net_speed, r.hp, r.navy])
			for id in game.roster:
				if id != 1:
					cl_raiders.rpc_id(id, list)

var told := false

@rpc("authority", "unreliable_ordered")
func cl_raiders(list: Array) -> void:
	var seen := {}
	for e in list:
		seen[e[0]] = true
		if not raiders.has(e[0]):
			_add(e[0], e[1], e[2], e[5] if e.size() > 5 else -1)
		var r: Raider = raiders[e[0]]
		r.net_pos = e[1]
		r.net_yaw = e[2]
		r.net_speed = e[3]
		r.hp = e[4]
	for id in raiders.keys():
		if not seen.has(id) and raiders[id].sinking <= 0.0:
			_drop(id)

func _add(id: int, at: Vector3, yaw: float, navy := -1) -> Raider:
	var r := Raider.new()
	r.id = id
	r.navy = navy
	r.top = Raider.NAVY_HITS if navy >= 0 else Raider.HITS
	r.hp = r.top
	r.game = game
	r.net_pos = at
	r.net_yaw = yaw
	r.position = at
	r.rotation.y = yaw
	raiders[id] = r
	add_child(r)
	return r

func _drop(id: int) -> void:
	if raiders.has(id):
		raiders[id].queue_free()
		raiders.erase(id)

func clear() -> void:
	for id in guards.keys():
		_remove_guard(id)
	for id in raiders.keys():
		_drop(id)
	for e in shots:
		if e[4]:
			e[4].queue_free()
	shots.clear()
	loading.clear()
	repair_at.clear()
	going.clear()
	washed.clear()

## Tiefes Wasser, weit genug von jeder Insel
func open_sea(p: Vector3) -> bool:
	var t := game.isle_at(p.x, p.z)
	return t.from_mid(p) > t.form.get("radius", 60.0) + 48.0 and Vector2(p.x, p.z).length() < Isles.EDGE and not game.zones.inside(p, 40.0)

## Einmal je Sekunde: Ein Feind greift nur Schiffe an, die sich wehren können
func _lookout() -> void:
	for r in raiders.values():
		if r.navy < 0 and r.sinking <= 0.0 and (not is_instance_valid(r.prey) or r.prey.data.get("aboard", []).is_empty() or r.prey.data.get("water", 0.0) >= 1.0 or r.prey.net_pos.distance_to(r.net_pos) > (110.0 if game.zones.inside(r.prey.net_pos) else 340.0)):
			_drop(r.id)
	var hunted := raiders.values().map(func(r): return r.prey)
	var able := game.ships.values().filter(func(s): return not s in hunted and not s.data.get("aboard", []).is_empty() and not s.data.get("guns", {}).is_empty() and open_sea(s.net_pos))
	if able.is_empty():
		return
	calm -= 1.0
	if calm > 0.0:
		return
	calm = game.rng.randf_range(260.0, 480.0)
	attack(able.pick_random())

## Schickt einem Schiff einen Feind entgegen
func attack(s: Thing) -> Raider:
	if game.neutral_at(s.net_pos):
		return null
	for tries in 40:
		var a := s.net_yaw + game.rng.randf_range(-1.6, 1.6)
		var p := s.net_pos + Vector3(sin(a), 0, cos(a)) * game.rng.randf_range(150.0, 210.0)
		p.y = Catalog.SHIP_Y
		if not open_sea(p):
			continue
		var r := _add(next_raider, p, atan2(s.net_pos.x - p.x, s.net_pos.z - p.z))
		next_raider += 1
		r.prey = s
		for o in s.data.aboard:
			game._tell(o, "Ein Piratenschiff mit schwarzen Segeln hält auf euch zu! An die Kanonen.", Color(1, 0.5, 0.4))
			game._one(o, "cl_sound", ["shark", game.players[o].net_pos])
		return r
	return null

## Hält erst auf die Beute zu und legt sich dann mit der Breitseite daneben
func _steer(r: Raider, dt: float) -> void:
	if r.disabled:
		r.net_speed = 0.0
		return
	if r.navy >= 0:
		# Retaliate only against the actual attacking ship. Disengage if it
		# escapes, sinks, is abandoned or enters the neutral harbour.
		if is_instance_valid(r.prey) and (r.prey.data.get("aboard",[]).is_empty() or r.prey.data.has("sinking") or r.prey.data.get("water",0.0)>=1.0 or r.prey.net_pos.distance_to(r.net_pos)>180.0 or game.neutral_at(r.prey.net_pos) or game.neutral_at(r.net_pos)):
			r.prey = null
			r.side = 0.0
		if not is_instance_valid(r.prey):
			_navy_sail(r,dt)
			return
	if not is_instance_valid(r.prey):
		return
	var to: Vector3 = r.prey.net_pos - r.net_pos
	var dist := Vector2(to.x, to.z).length()
	var head := atan2(to.x, to.z)
	var want := head
	if dist < 75.0:   # querab bleiben, je näher, desto weiter weg gedreht
		if r.side == 0.0:
			r.side = 1.0 if angle_difference(head, r.net_yaw) > 0.0 else -1.0
		want = head + r.side * lerpf(2.2, 1.2, clampf((dist - 22.0) / 40.0, 0.0, 1.0))
	elif dist > 110.0:
		r.side = 0.0
	var t := game.isle_at(r.net_pos.x, r.net_pos.z)
	if t.from_mid(r.net_pos) < t.form.get("radius", 60.0) + 60.0:   # weg vom flachen Wasser
		want = atan2(r.net_pos.x - t.mid.x, r.net_pos.z - t.mid.y)
	r.net_yaw = wrapf(r.net_yaw + clampf(angle_difference(r.net_yaw, want), -0.34 * dt, 0.34 * dt), -PI, PI)
	r.net_speed = move_toward(r.net_speed, 7.5 if dist > 60.0 else 5.5, dt)
	var step := Vector3(sin(r.net_yaw), 0, cos(r.net_yaw)) * r.net_speed * dt
	if Vector2(r.net_pos.x+step.x,r.net_pos.z+step.z).length() > Isles.EDGE:
		r.net_speed = 0.0
		r.net_yaw = atan2(-r.net_pos.x,-r.net_pos.z)
	elif game.zones.inside(r.net_pos + step, 16.0) and not game.zones.inside(r.net_pos, 14.0):   # in die Seemonster-Zone wagt es sich nicht
		r.net_speed = 0.0
	elif ShipDeck.gap(r.prey.net_pos, r.prey.net_yaw, r.net_pos + step) > 8.0 or (r.net_pos + step).distance_to(r.prey.net_pos) > dist:
		r.net_pos += step
	r.wait -= dt
	if r.wait > 0.0 or dist > 85.0:
		return
	var aft := angle_difference(r.net_yaw, head)   # links positiv
	if absf(absf(aft) - PI / 2) > 0.38:
		return
	r.wait = 11.0
	r.volley += 1
	for i in ShipDeck.GUNS.size():
		if signf(ShipDeck.GUNS[i].x) == signf(aft) and (i / 2 + r.volley) % 3 != 0:   # zwei von drei Kanonen
			var a := _aim(r, i)
			_fire(r, i, a.x + game.rng.randf_range(-0.16, 0.16), a.y + game.rng.randf_range(-0.045, 0.05))

func _sink(r: Raider, by: int) -> void:
	if r.navy >= 0:
		game.slain["navyship:%d"%r.navy] = game.clock
	for id in game.roster:
		if id != 1:
			cl_sunk.rpc_id(id, r.id)
	cl_sunk(r.id)
	var s: Thing = game.things.get(by)
	if s and r.navy < 0:
		game._say_crew(s.crew, "Das Piratenschiff sinkt! Gold wird verteilt, die übrige Ladung liegt in eurer Vorratskiste.", Color(1, 0.9, 0.5))
		stow(s, [["gold", 20, 45], ["powder", 4, 8], ["wood", 8, 14], ["ball", 3, 6]])

## Gold aufs Bündniskonto, übrige Beute in die Vorratskiste: [Gegenstand, mindestens, höchstens]
func stow(s: Thing, loot: Array) -> void:
	var store: Array = s.data.get("store", []).duplicate(true)
	store.resize(STORE)
	for l in loot:
		var n := game.rng.randi_range(l[1], l[2])
		if l[0] == "gold":
			game._share_gold(s.crew, n)
			continue
		for k in STORE:
			if n > 0 and (store[k] == null or store[k][0] == l[0]):
				var have: int = 0 if store[k] == null else store[k][1]
				var m := mini(n, Inv.limit(l[0]) - have)
				if m > 0:
					store[k] = [l[0], have + m]
					n -= m
	_change(s, {"store": store})

@rpc("authority", "reliable")
func cl_sunk(id: int) -> void:
	if raiders.has(id):
		raiders[id].hp = 0
		raiders[id].sinking = 0.01
		game.fx.sound("timber", raiders[id].position)

# --- Royal Navy garrison ------------------------------------------------------------
func _make_guard(id: int, nr: int, slot: int, p: Vector3) -> NavyGuard:
	var g := NavyGuard.new()
	g.game = game
	g.id = id
	g.island = nr
	g.slot = slot
	g.position = p
	g.net_pos = p
	guards[id] = g
	add_child(g)
	return g

func _remove_guard(id: int) -> void:
	if guards.has(id):
		guards[id].queue_free()
		guards.erase(id)

func _navy_watch() -> void:
	_navy_ships()
	for g in guards.values():
		if g.ship_id != 0:
			if not game.ships.has(g.ship_id) or game.ships[g.ship_id].data.get("boarding_hp",0.0)<=0.0 or game.ships[g.ship_id].data.has("sinking"):
				_remove_guard(g.id)
			continue
		if game.isles[g.island].state != Terrain.AWAKE:
			_remove_guard(g.id)
	for s in game.ships.values():
		if s.data.get("boarding_hp",0.0)>0.0 and not s.data.has("sinking") and not s.data.get("aboard",[]).is_empty():
			_board_guard(s)
	for nr in range(Isles.COUNT+Isles.HOMES+1,game.isles.size()):
		var t: Terrain = game.isles[nr]
		if t.state != Terrain.AWAKE or not t.form.has("navy"):
			continue
		for slot in NavyGuard.NUMBER:
			var id := -(nr*10+slot)
			if guards.has(id) or game.clock-game.slain.get("navy:%d"%id,-1e9)<Catalog.DAY:
				continue
			var q := NavyGuard.post(fmod(game.daytime()*24+6,24),slot,int(game.clock/18))
			_make_guard(id,nr,slot,t.at(t.mid.x+q.x,t.mid.y+q.y))

@rpc("authority","unreliable_ordered")
func cl_guards(list: Array) -> void:
	var seen := {}
	for e in list:
		seen[e[0]] = true
		var g: NavyGuard = guards.get(e[0])
		if g == null:
			g = _make_guard(e[0],e[1],e[2],e[3])
		g.net_pos = e[3]
		g.net_yaw = e[4]
		g.hp = e[5]
		g.net_speed = e[6]
	for id in guards.keys():
		if not seen.has(id):
			_remove_guard(id)

func hurt_guard(id: int, cid: int, damage: float, reach: float) -> void:
	var g: NavyGuard = guards.get(cid)
	if g == null or damage <= 0.0 or not game.stats.has(id):
		return
	var p: Vector3 = game.players[id].net_pos
	if g.ship_id != 0:
		var s: Thing = game.ships.get(g.ship_id)
		if s == null or game.ship_of(id) != s or game.players[id].deck.distance_to(g.ship_deck)>reach or absf(game.players[id].deck.y-ShipDeck.MAIN)>1.0:
			return
		g.hp = maxf(0,g.hp-damage)
		_change(s,{"boarding_hp":g.hp})
		if g.hp<=0:
			_remove_guard(cid)
			_navy_loot(s)
			game._tell(id,"Der letzte Verteidiger ist besiegt. Schiff und Beute gehören dir!",Color(1,.9,.5))
		return
	if p.distance_to(g.position)>reach or not g.sight(p):
		return
	g.hp -= damage
	g.alarm = 20.0
	if g.hp <= 0:
		game.slain["navy:%d"%cid] = game.clock
		game._give(id,"gold",game.rng.randi_range(2,6))
		_remove_guard(cid)

func trap_hurt_guard(cid:int,damage:float)->void:
	if not game.is_server:return
	var g:NavyGuard=guards.get(cid)
	if g==null or g.ship_id!=0 or g.hp<=0:return
	g.hp=maxf(0.0,g.hp-damage)
	g.alarm=20.0
	if g.hp<=0:
		game.slain["navy:%d"%cid]=game.clock
		game._spawn("p_gold",g.position+Vector3.UP*.1,0.0,0,float(game.rng.randi_range(2,6)))
		_remove_guard(cid)

func _navy_ships() -> void:
	for nr in range(Isles.COUNT+Isles.HOMES+1,game.isles.size()):
		var t: Terrain = game.isles[nr]
		if not t.form.has("navy"):
			continue
		var active := game.players.values().any(func(p): return t.from_mid(p.net_pos)<480.0)
		var present := raiders.values().filter(func(r): return r.navy == nr and not r.admin_anchor.is_finite())
		if not active:
			for r in present:
				if r.hp == r.top and r.sinking<=0.0:
					_drop(r.id)
			continue
		if not present.is_empty() or game.clock-game.slain.get("navyship:%d"%nr,-1e9)<Catalog.DAY:
			continue
		for i in 16:
			var a := i*TAU/16.0
			var q: Vector2 = t.mid+Vector2.from_angle(a)*145.0
			var p := Vector3(q.x,Catalog.SHIP_Y,q.y)
			if open_sea(p):
				_add(next_raider,p,-a,nr)
				next_raider += 1
				break

func _navy_sail(r: Raider,dt: float) -> void:
	var t: Terrain = game.isles[r.navy]
	var center:=r.admin_anchor if r.admin_anchor.is_finite() else t.mid
	var radius:=35.0 if r.admin_anchor.is_finite() else 145.0
	var radial := Vector2(r.net_pos.x,r.net_pos.z)-center
	var a := radial.angle()+.35
	var q := center+Vector2.from_angle(a)*radius
	var way := q-Vector2(r.net_pos.x,r.net_pos.z)
	var want := atan2(way.x,way.y)
	r.net_yaw = wrapf(r.net_yaw+clampf(angle_difference(r.net_yaw,want),-.45*dt,.45*dt),-PI,PI)
	r.net_speed = move_toward(r.net_speed,5.0,dt)
	var to := r.net_pos+Vector3(sin(r.net_yaw),0,cos(r.net_yaw))*r.net_speed*dt
	if open_sea(to) and game.ships.values().all(func(s): return ShipDeck.gap(s.net_pos,s.net_yaw,to)>12.0):
		r.net_pos = to
	else:
		r.net_yaw = wrapf(r.net_yaw+.7*dt,-PI,PI)
		r.net_speed = 0.0

func board_target(p: Player) -> Raider:
	var best: Raider = null
	var near := 12.0
	for r in raiders.values():
		if r.navy < 0 or r.sinking > 0.0:
			continue
		var gap := ShipDeck.gap(r.net_pos,r.net_yaw,p.position)
		if gap < near:
			near = gap
			best = r
	return best

## Boarding captures the existing hull, then switches the player to the normal walkable ship deck.
@rpc("any_peer","call_local","reliable")
func srv_board_navy(rid: int,sel: int) -> void:
	var id := game._acting()
	var r: Raider = raiders.get(rid)
	if id == 0 or r == null or not r.disabled or game._held(id,sel)!="grapple" or not game.aboard(id):
		return
	var p: Player = game.players[id]
	if game.helmsman(game.ship_of(id)) == id or p.deck.y < ShipDeck.MAIN-.25 or ShipDeck.gap(r.net_pos,r.net_yaw,p.net_pos)>12.0 or p.net_pos.distance_to(r.net_pos)>26.0:
		return
	var at := r.net_pos
	var yaw := r.net_yaw
	var nr := r.navy
	var damage := r.top - r.hp
	var remaining := r.hp
	game.slain["navyship:%d"%nr] = game.clock
	_drop(rid)
	var data := {"stage":Catalog.SHIP.size(),"have":{},"aboard":[],"helm":0,"guns":{0:true,1:true,2:true,3:true,4:true,5:true},"anchor":false,"hull":remaining}
	data["boarding_hp"] = SOLO_BOARD_HP if solo_mode() else NavyGuard.HEALTH
	var sid := game._spawn("ship",at,yaw,0,1.0,data,game.stats[id].crew)
	var ship: Thing = game.ships.get(sid)
	if ship == null:
		return
	for i in mini(damage, 2 if solo_mode() else LEAKS):
		leak(ship, Vector3(3.0 if i%2 == 0 else -3.0, 2.0, -3.0 + i), "")
	game._leave_ship(id)
	game._board(id,ship)
	_board_guard(ship)
	game._tell(id,"Marine-Schiff geentert! Besiege den letzten Verteidiger, dann gehört dir die Beute.",Color(1,.9,.5))

func _navy_loot(s: Thing) -> void:
	stow(s,[["gold",35,70],["powder",10,18],["ball",8,15],["wood",12,20],["rum",2,4]])

func _board_guard(s: Thing) -> void:
	var id := -1000000000-s.id
	if guards.has(id):
		return
	var deck := Vector3(1.7,ShipDeck.MAIN,-1.7)
	var g := _make_guard(id,0,0,s.to_global(deck))
	g.ship_id = s.id
	g.ship_deck = deck
	g.hp = s.data.boarding_hp
	g.strike = 2.5

