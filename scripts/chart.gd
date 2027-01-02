class_name Chart
extends Control
## Seekarte: klein als Radar rund ums Schiff, in Fahrtrichtung gedreht, oder gross mit allen Inseln.

const SHIP := Color(1, 0.6, 0.35)
const RANGE := 1200.0
const SEA := Color(0.05, 0.16, 0.2, 0.82)
const LAND := Color(0.76, 0.64, 0.4)
const GREEN := Color(0.42, 0.5, 0.24)
const FOE := Color(1.0, 0.36, 0.26)
const HOME := Color(0.55, 1.0, 0.6)
const POT := Color(.38,.9,.95)
const POT_READY := Color(.55,1.0,.48)
const HARBOR := Color(0.35, 1.0, 0.88)
const NEW := Color(1.0, 0.8, 0.35)

var game: Game
var whole := false     # grosse Karte
var beat := 0.0
var compass_art: Texture2D

func _process(dt: float) -> void:
	if visible:
		beat += dt
		queue_redraw()

func _draw() -> void:
	var p: Player = game.players.get(game.me)
	if p == null or game.isles.is_empty():
		return
	if whole:
		_map(p)
	else:
		_radar(p)

func _write(at: Vector2, text: String, size_: int, c: Color) -> void:
	var f := get_theme_default_font()
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x
	draw_string_outline(f, at - Vector2(w / 2, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, 5, Color(0, 0, 0, 0.85))
	draw_string(f, at - Vector2(w / 2, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, c)

func _arrow(at: Vector2, a: float, r: float, c: Color) -> void:   # a: Richtung, 0 zeigt nach rechts
	var pts := PackedVector2Array()
	for e in [[0.0, 1.0], [2.5, 0.8], [PI, 0.35], [-2.5, 0.8]]:
		pts.append(at + Vector2.from_angle(a + e[0]) * r * e[1])
	draw_colored_polygon(pts, c)

func _isle(t: Terrain, at: Vector2, k: float) -> void:
	var r := maxf(t.form.get("radius", 60.0) * k, 4.0)
	draw_circle(at, r, LAND)
	draw_circle(at, r * 0.68, GREEN)
	if t.form.has("harbor"):
		return
	var o := game.owner_of(game.isles.find(t))
	var ours := o != 0 and o == game.crew_of(game.me)
	if ours:
		draw_arc(at, r + 3.0, 0, TAU, 32, Color.WHITE, 2.0, true)
	elif t.seen and o != 0:
		draw_arc(at, r + 3.0, 0, TAU, 32, FOE, 2.0, true)
	elif not t.seen:
		draw_arc(at, r + 3.0, 0, TAU, 32, Color(NEW, 0.55 + 0.45 * sin(beat * 3.0)), 2.0, true)

## Permanently marked public harbor; the anchor is readable even when zoomed out.
func _harbor(at: Vector2, large: bool) -> void:
	var r := 13.0 if large else 10.0
	draw_circle(at,r,Color(0.04,0.22,0.24))
	draw_arc(at,r,0,TAU,32,HARBOR,2.0,true)
	draw_circle(at+Vector2(0,-r*.45),r*.14,HARBOR,false,1.6,true)
	draw_line(at+Vector2(0,-r*.30),at+Vector2(0,r*.58),HARBOR,2.0,true)
	draw_line(at+Vector2(-r*.34,-r*.15),at+Vector2(r*.34,-r*.15),HARBOR,2.0,true)
	draw_arc(at+Vector2(0,r*.10),r*.50,0,PI,16,HARBOR,2.0,true)
	if large:
		_write(at+Vector2(0,r+16),"Pirates Bar",14,HARBOR)
		_write(at+Vector2(0,r+30),"Friedenszone",12,HARBOR)

## Seemonster-Zone auf der großen Karte: roter Kreis mit Krake
func _zone(at: Vector2, r: float, z: Dictionary) -> void:
	var glow := 0.6 + 0.4 * sin(beat * 2.2)
	draw_circle(at, r, Color(0.75, 0.05, 0.04, 0.22 + 0.08 * glow))
	draw_arc(at, r + 1.5, 0, TAU, 64, Color(1, 0.1, 0.06, 0.35 * glow), 6.0, true)
	draw_arc(at, r, 0, TAU, 64, Color(1, 0.22, 0.14), 2.0, true)
	_arena_icon(at, r * 0.62, z.beast)
	_write(at + Vector2(0, r + 17), z.name, 13, Color(1, 0.45, 0.36))
	var e: Dictionary = game.zones.state.get(z.nr, {})
	var busy := ""
	if e.get("crew", 0) != 0:
		busy = "ihr seid drin" if e.crew == game.crew_of(game.me) else "besetzt: „%s“" % game.crews.get(e.crew, {}).get("name", "")
	elif game.zones.again.get("%d/%d" % [z.nr, game.crew_of(game.me)], 0.0) > game.clock:
		busy = "besiegt, bald wieder da"
	if busy != "":
		_write(at + Vector2(0, r + 32), busy, 12, Color(1, 0.7, 0.55))

func _arena_icon(at: Vector2, r: float, kind: String) -> void:
	if kind != "megalodon":
		_beast(at,r)
		return
	var shape := PackedVector2Array([Vector2(-1, .2), Vector2(-.18, -.12), Vector2(.03, -.95), Vector2(.35, -.18), Vector2(1, .2), Vector2(.93, .4), Vector2(-1, .4)])
	draw_colored_polygon(Transform2D(0, Vector2(r,r), 0, at) * shape, Color(1,.32,.22))

func _beast(at: Vector2, r: float) -> void:
	var c := Color(1, 0.32, 0.22)
	draw_circle(at - Vector2(0, r * 0.3), r * 0.42, c)
	for i in 6:
		var x := (i - 2.5) / 2.5
		var pts := PackedVector2Array()
		for j in 7:
			var u := j / 6.0
			pts.append(at + Vector2(x * r * (0.25 + 0.6 * u) + sin(u * 5.0 + i) * r * 0.1, u * r * 0.85))
		draw_polyline(pts, c, maxf(1.5, r * 0.13), true)
	for s in [-1, 1]:
		draw_circle(at + Vector2(s * r * 0.16, -r * 0.22), maxf(1.0, r * 0.08), Color(0.15, 0.02, 0.02))

## Dasselbe auf dem Radar, am Rand abgeschnitten
func _zone_near(at: Vector2, r: float, c: Vector2, most: float, kind: String) -> void:
	if at.length() > most + r:
		return
	var ring := PackedVector2Array()
	for i in 65:
		ring.append(at + Vector2.from_angle(i * TAU / 64) * r)
	var disc := PackedVector2Array()
	for i in 64:
		disc.append(Vector2.from_angle(i * TAU / 64) * most)
	for part in Geometry2D.intersect_polygons(ring.slice(0, 64), disc):
		draw_colored_polygon(Transform2D(0, c) * part, Color(0.75, 0.05, 0.04, 0.3))
	for i in 64:
		if ring[i].length() < most and ring[i + 1].length() < most:
			draw_line(c + ring[i], c + ring[i + 1], Color(1, 0.22, 0.14, 0.7 + 0.3 * sin(beat * 2.2)), 2.0, true)
	if at.length() < most - 8.0:
		_arena_icon(c + at, 9.0, kind)

## Always mark the bearing to arenas whose centre is beyond the compass.
static func arena_marker(delta: Vector2, radius: float) -> Vector2:
	return delta.limit_length(maxf(0.0, radius - 13.0))

func _arena_bearing(c: Vector2, d: Vector2, radius: float, kind: String) -> void:
	var at := c + arena_marker(d, radius)
	draw_circle(at, 11.0, Color(.15,.06,.04,.96))
	draw_arc(at, 11.0, 0, TAU, 32, FOE, 1.8, true)
	_arena_icon(at, 8.0, kind)
	_arrow(at + d.normalized() * 12.0, d.angle(), 4.0, FOE)

func _pot_icon(at:Vector2,ready:bool,count:int=1)->void:
	var col:=POT_READY if ready else POT
	draw_circle(at,7.5,Color(.03,.13,.16,.95))
	draw_arc(at,6.0,0,TAU,24,col,1.6,true)
	draw_line(at+Vector2(-3,2),at+Vector2(3,2),col,1.5,true)
	draw_line(at+Vector2(-3,2),at+Vector2(-2,-2),col,1.5,true)
	draw_line(at+Vector2(3,2),at+Vector2(2,-2),col,1.5,true)
	if count>1:_write(at+Vector2(10,-6),str(count),12,col)

func _pots(signals:Array)->void:
	# Cluster close markers at chart scale; individual bearings remain on the radar.
	var clusters:Array=[]
	for e in signals:
		var index:=clusters.find_custom(func(c):return c[0].distance_to(e[0])<13.0)
		if index<0:clusters.append([e[0],e[1],1])
		else:
			clusters[index][1]=clusters[index][1] or e[1]
			clusters[index][2]+=1
	for e in clusters:_pot_icon(e[0],e[1],e[2])

func _radar(p: Player) -> void:
	var c := Vector2(size.x / 2, size.x / 2)
	var r := size.x * 0.345
	var k := r / RANGE
	var on := game.aboard(p.peer)
	# Oben liegt die Fahrtrichtung, an Land die Blickrichtung
	var ahead := Vector2(sin(game.big.rotation.y), cos(game.big.rotation.y)) if on else Vector2(-sin(p.rotation.y), -cos(p.rotation.y))
	var spin := 0.0 # The artwork has fixed compass labels: north-up.
	var me := Vector2(p.position.x, p.position.z)
	if compass_art == null:
		compass_art = load("res://ui/pirate_radar.webp")
	if compass_art:
		draw_texture_rect_region(compass_art, Rect2(Vector2.ZERO, Vector2.ONE * size.x), Rect2(960, 21, 364, 365))
	else:
		draw_circle(c, r, SEA)
	var sweep := beat * 1.4
	for i in 14:
		draw_line(c, c + Vector2.from_angle(sweep - i * 0.035) * r, Color(0.23, 0.52, 0.35, 0.18 - i * 0.012), 1.5)
	for z in game.zones.list:
		_zone_near((z.mid - me).rotated(spin) * k, z.r * k, c, r - 4.0, z.beast)
	var next: Terrain = null
	var best := 1e9
	for t in game.isles:
		var d := (t.mid - me).rotated(spin)
		var far := d.length()
		if far * k < r - maxf(9.0, t.form.get("radius",60.0)*k+4.0):
			_isle(t, c + d * k, k)
		if not t.seen and not t.form.has("harbor") and t != game.home and far < best:
			best = far
			next = t
	for v in _others(p):
		var d: Vector2 = (v[0] - me).rotated(spin) * k
		if d.length() < r - 4.0:
			draw_circle(c + d, 3.0, v[1])
	if game.base != Vector3.INF:
		var b := (Vector2(game.base.x, game.base.z) - me).rotated(spin) * k
		_base(c + b.limit_length(r - 12.0))
	for t in game.isles:   # eigene Flagge dort, wo sie steht, fremde über ihrer Insel
		var o := game.owner_of(game.isles.find(t))
		var ours := o != 0 and o == game.crew_of(game.me)
		var face := game.flag_of(o) if ours or (t.seen and o != 0) else null
		if face:
			var based := t == game.home and game.base != Vector3.INF
			var stands := _mast(t, o)
			var d := ((stands if stands != Vector2.INF else Vector2(game.base.x, game.base.z) if based else t.mid) - me).rotated(spin) * k
			if based or d.length() < r - 26.0:
				d = d.limit_length(r - 26.0)
				_flag(c + d + Vector2(0, -9), face, HOME if ours else FOE, 0.48, d.x > r * 0.45)
	var own := _berth(p)
	if own != Vector2.INF:   # auch wenn es weit weg liegt, zeigt der Rand die Richtung
		_boat(c + ((own - me).rotated(spin) * k).limit_length(r - 12.0))
	if not game.treasure.here.is_empty():
		_cross(c + ((_dug() - me).rotated(spin) * k).limit_length(r - 12.0), 5.0)
	var home := (game.home.mid - me).rotated(spin)
	if home.length() * k > r - 5.0:
		_arrow(c + home.normalized() * (r - 13.0), home.angle(), 8.0, Color.WHITE)
	if next:
		var d := (next.mid - me).rotated(spin)
		if best * k > r - 5.0:
			_arrow(c + d.normalized() * (r - 13.0), d.angle(), 8.0, NEW)
		_write(Vector2(c.x, size.x + 16), "Nächste neue Insel: %d m" % (roundi(maxf(best - next.form.get("radius", 60.0), 0.0) / 10.0) * 10), 12, NEW)
	else:
		_write(Vector2(c.x, size.x + 16), "Alle Inseln entdeckt", 12, NEW)
	_write(Vector2(c.x, size.x + 34), "M  Seekarte", 13, Style.MUTED)
	for t in game.isles:
		if t.form.has("harbor"):
			var d := (t.mid-me).rotated(spin)*k
			_harbor(c+d.limit_length(r-13.0),false)
	var pots:Array=[]
	var nearest:=INF
	for e in game.crab_pot_markers:
		var at:=Vector2(e[1].x,e[1].z)
		var d:Vector2=(at-me).rotated(spin)*k
		pots.append([c+d.limit_length(r-14.0),game.clock>=float(e[2])+Catalog.DAY])
		nearest=minf(nearest,at.distance_to(me))
	_pots(pots)
	# Draw distant bosses last so islands and other markers cannot hide them.
	for z in game.zones.list:
		var d: Vector2 = (z.mid - me).rotated(spin) * k
		if d.length() >= r - 12.0:
			_arena_bearing(c, d, r, z.beast)
	if is_finite(nearest):_write(Vector2(c.x,size.x+49),"Krabbenfalle: %d m"%roundi(nearest),13,POT)
	draw_circle(c,10.0,Color(0.13,0.15,0.10,0.93))
	_arrow(c, ahead.angle(), 9.0, Color.WHITE)

## Flagge eines Bündnisses, klein und mit seinem eigenen Bild
func _flag(at: Vector2, face: Texture2D, edge: Color, zoom := 1.0, left := false) -> void:
	draw_line(at + Vector2(-5, 16) * zoom, at + Vector2(-5, -25) * zoom, Color(0.85, 0.75, 0.55), 2.5 * zoom, true)
	var r := Rect2(at + Vector2(-47 if left else -3, -24) * zoom, Vector2(40, 25) * zoom)
	draw_rect(r.grow(1.5), edge)
	draw_texture_rect(face, r, false)

## Wo die Flagge auf einer Insel steht, INF: unbekannt, weil die Insel schläft und niemand sie versetzt hat
func _mast(t: Terrain, crew: int) -> Vector2:
	var nr := game.isles.find(t)
	var f: Flag = game.flags.get(nr)
	var post: Dictionary = game.crews.get(crew, {}).get("posts", {}).get(nr, {})
	var at: Vector3 = f.position if f else post.get("at", Vector3.INF)
	return Vector2(at.x, at.z) if at != Vector3.INF else Vector2.INF

## Rotes Kreuz, wo die Schatzkarte hinführt
func _cross(at: Vector2, r: float) -> void:
	for w in [[7.0, Color(0.1, 0.03, 0.02, 0.9)], [4.0, Color(0.95, 0.16, 0.1)]]:
		for d in [Vector2(1, 1), Vector2(1, -1)]:
			draw_line(at - d * r, at + d * r, w[1], w[0], true)

## Haus an der eigenen Basis, wo man zuletzt geschlafen hat
func _base(at: Vector2) -> void:
	draw_circle(at, 9.0, Color(0.12, 0.08, 0.05, 0.9))
	draw_colored_polygon(PackedVector2Array([at + Vector2(0, -7), at + Vector2(7, -1), at + Vector2(-7, -1)]), HOME)
	draw_rect(Rect2(at + Vector2(-4.5, -1), Vector2(9, 6)), HOME)

## Das eigene Schiff, wenn man nicht darauf steht. INF: keins
func _berth(p: Player) -> Vector2:
	var s := game.ship()
	return Vector2(s.position.x, s.position.z) if s and s != game.ship_of(p.peer) else Vector2.INF

func _dug() -> Vector2:
	return Vector2(game.treasure.here.at.x, game.treasure.here.at.z)

func _boat(at: Vector2) -> void:
	draw_circle(at, 10.0, Color(0.12, 0.08, 0.05, 0.9))
	draw_colored_polygon(PackedVector2Array([at + Vector2(-7, 2), at + Vector2(7, 2), at + Vector2(4, 6), at + Vector2(-4, 6)]), SHIP)
	draw_colored_polygon(PackedVector2Array([at + Vector2(-1, -8), at + Vector2(-1, 0), at + Vector2(-6, 0)]), SHIP)
	draw_colored_polygon(PackedVector2Array([at + Vector2(1, -8), at + Vector2(6, 0), at + Vector2(1, 0)]), SHIP)

## Eigenes Schiff und Mitspieler, von anderen Bündnissen nur Schiffe in Sichtweite
func _others(p: Player) -> Array:
	var out := []
	for s in game.ships.values():
		if game.foreign(s):
			if s.data.stage >= Catalog.SHIP.size() and s.position.distance_to(p.position) < 450.0:
				out.append([Vector2(s.position.x, s.position.z), FOE])
		elif s != game.ship_of(p.peer) and s != game.ship():
			out.append([Vector2(s.position.x, s.position.z), Color(1, 0.55, 0.3)])
	for r in game.battle.raiders.values():
		if r.sinking <= 0.0 and r.position.distance_to(p.position) < 450.0:
			out.append([Vector2(r.position.x, r.position.z), Color(1, 0.15, 0.1)])
	for o in game.players.values():
		if o != p and game.crew_of(o.peer) == game.crew_of(p.peer) and not (game.aboard(o.peer) and game.aboard(p.peer)):
			out.append([Vector2(o.position.x, o.position.z), Color(0.5, 0.9, 1.0)])
	return out

func _label(t: Terrain) -> String:
	if t.form.has("harbor"):
		return "Pirates Bar"
	var o := game.owner_of(game.isles.find(t))
	if o == 0 or o != game.crew_of(game.me):
		return game.isle_name(t) if t.seen else "?"
	if game.allied(o) or game.crews[o].get("titled", false):
		return (("Unsere Insel, „%s“" if t == game.home else "Auch unsere, „%s“") if game.allied(o) else ("Deine Insel, „%s“" if t == game.home else "Auch deine, „%s“")) % game.crews[o].name
	return "Deine Insel" if t == game.home else "Auch deine Insel"

func _tone(t: Terrain) -> Color:
	if t.form.has("harbor"):
		return HARBOR
	if t.form.has("navy") and t.seen:
		return Color(0.42, 0.66, 1.0)
	var o := game.owner_of(game.isles.find(t))
	if o != 0 and o == game.crew_of(game.me):
		return HOME if game.allied(o) else Color.WHITE
	return NEW if not t.seen else FOE if o != 0 else Color.WHITE

func _map(p: Player) -> void:
	var c := size / 2
	var k := (minf(size.x, size.y) / 2 - 34.0) / Isles.EDGE
	draw_style_box(Style.box(Color(0.07, 0.17, 0.2, 0.96), 8, 0), Rect2(Vector2.ZERO, size))
	for i in range(-3000, 3001, 1000):
		draw_line(c + Vector2(i, -3000) * k, c + Vector2(i, 3000) * k, Color(0.6, 0.85, 0.8, 0.1), 1.0)
		draw_line(c + Vector2(-3000, i) * k, c + Vector2(3000, i) * k, Color(0.6, 0.85, 0.8, 0.1), 1.0)
	draw_arc(c, Isles.EDGE * k, 0, TAU, 128, Color(0.72, 0.52, 0.26, 0.7), 2.0, true)
	for z in game.zones.list:
		_zone(c + z.mid * k, z.r * k, z)
	var n := 0
	for t in game.isles:
		var at := c + t.mid * k
		_isle(t, at, k * 2.2)
		n += int(t.seen and t.form.get("kind", -1) >= 0 and not t.form.has("navy") and not t.form.has("harbor"))
		if not t.form.has("harbor"):
			_write(at + Vector2(0, t.form.get("radius", 60.0) * k * 2.2 + 17), _label(t), 13, _tone(t))
	if game.base != Vector3.INF:
		var b := c + Vector2(game.base.x, game.base.z) * k
		_base(b)
		_write(b + Vector2(0, -13), "Basis", 13, HOME)
	var own := _berth(p)
	if own != Vector2.INF:
		_boat(c + own * k)
		_write(c + own * k + Vector2(0, -14), "Euer Schiff", 13, SHIP)
	for v in _others(p):
		draw_circle(c + v[0] * k, 4.0, v[1])
	for t in game.isles:
		var o := game.owner_of(game.isles.find(t))
		var ours := o == game.crew_of(game.me)
		var face := game.flag_of(o) if o != 0 and (ours or t.seen) else null
		if face:
			_flag(c + t.mid * k + Vector2(0.75, -0.75) * maxf(t.form.get("radius", 60.0) * k * 2.2, 4.0) + Vector2(4, -12), face, HOME if ours else FOE)
	if not game.treasure.here.is_empty():
		var t := game.isles[game.treasure.here.nr]
		_cross(c + t.mid * k + (_dug() - t.mid) * k * 2.2, 6.0)
		if not t.seen:
			_write(c + t.mid * k - Vector2(0, t.form.radius * k * 2.2 + 8), "Schatz", 13, Color(1, 0.5, 0.4))
	for t in game.isles:
		if t.form.has("harbor"):
			_harbor(c+t.mid*k,true)
	var pots:Array=[]
	for e in game.crab_pot_markers:
		pots.append([c+Vector2(e[1].x,e[1].z)*k,game.clock>=float(e[2])+Catalog.DAY])
	_pots(pots)
	if not pots.is_empty():_write(Vector2(c.x,size.y-29),"Krabbenfallen: %d · Türkis wartet, Grün fangbereit"%pots.size(),13,POT)
	var yaw := game.big.rotation.y if game.aboard(p.peer) else p.rotation.y + PI
	_arrow(c + Vector2(p.position.x, p.position.z) * k, Vector2(sin(yaw), cos(yaw)).angle(), 11.0, Color.WHITE)
	_write(Vector2(c.x, 24), "Seekarte: %d von %d Inseln entdeckt" % [n, Isles.COUNT], 19, Style.GLOW)
	_write(Vector2(c.x, size.y - 10), "Norden ist oben. M schließt die Karte.", 13, Style.MUTED)
