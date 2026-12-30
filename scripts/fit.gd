class_name Fit
## Passstücke: Teile, die sich beim Bauen in eine Lücke einpassen. Jede Fläche (Wand, Boden, Dach) ist eine Ebene mit Raster.
## Alles Gebaute wird mit der Ebene geschnitten, und vom Rasterfeld bleibt übrig, was rund um den Blick noch frei ist.
## Die Form ist immer konvex. Bei verwinkelten Löchern schliesst der nächste Klick den Rest.
## Gespeichert wird sie in Thing.data als {"fit": Umriss im Rasterfeld}.

const SLOPE := 0.6944     # Dach: Steigung, und Höhe seiner Mitte über dem Ursprung
const RISE := 1.143
const THIN := 0.07        # schmalere Ritzen sind keine Lücke
const CLOSED := 0.45      # so viel vom Rand muss an etwas grenzen
## Ist das alles frei, passt das normale Teil
const WHOLE := {"wall": Rect2(-1.45, 0.02, 2.9, 2.52), "floor": Rect2(-1.45, -1.45, 2.9, 2.9), "roof": Rect2(-1.45, -1.45, 2.9, 2.95)}
const CELLS := {"wall": Rect2(-1.5, -0.1, 3.0, 2.7), "floor": Rect2(-1.5, -1.5, 3.0, 3.0), "roof": Rect2(-1.5, -1.5, 3.0, 3.24)}
const SIZE := {"wall": 7.8, "floor": 9.0, "roof": 9.72}

static func kind(type: String) -> String:
	var s: String = Catalog.THINGS[type].slot
	return "wall" if s in ["wall", "gable", "stone"] else s

## Teile, die sich anpassen. Türen und Fenster haben eine feste Größe
static func bends(type: String) -> String:
	return {"h_wall": "h_wall", "h_gable": "h_wall", "h_floor": "h_floor", "h_roof": "h_roof", "h_clay_fill": "h_clay_fill", "h_clay_gable": "h_clay_fill"}.get(type, "")

static func shape(t: Thing) -> PackedVector2Array:
	return t.data.fit if t.data is Dictionary and t.data.has("fit") else PackedVector2Array()

static func fitted(t: Thing) -> bool:
	return t.data is Dictionary and t.data.has("fit")

# --- Ebenen -----------------------------------------------------------------------

## Ebene: o Ursprung, u und v spannen sie auf, w misst v, n steht senkrecht darauf
static func frame(what: String, pos: Vector3, yaw: float) -> Dictionary:
	var b := Basis(Vector3.UP, yaw)
	match what:
		"floor": return {"o": pos, "u": b.x, "v": b.z, "w": b.z, "n": Vector3.UP, "yaw": yaw, "pos": pos}
		"roof":
			var v := b * Vector3(0, -SLOPE, 1)
			return {"o": pos + Vector3.UP * RISE, "u": b.x, "v": v, "w": b.z, "n": (b * Vector3(0, 1, SLOPE)).normalized(), "yaw": yaw, "pos": pos}
	return {"o": pos, "u": b.x, "v": Vector3.UP, "w": Vector3.UP, "n": b.z, "yaw": yaw, "pos": pos}

static func flat(f: Dictionary, p: Vector3) -> Vector2:
	return Vector2((p - f.o).dot(f.u), (p - f.o).dot(f.w))

static func deep(f: Dictionary, p: Vector2) -> Vector3:
	return f.o + f.u * p.x + f.v * p.y

static func rect(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])

static func outline(t: Thing) -> PackedVector2Array:
	if fitted(t):
		return shape(t)
	match t.def.slot:
		"pier": return rect(Rect2(-1.5,-1.5,3.0,3.0))
		"gable": return PackedVector2Array([Vector2(-1.5, 0), Vector2(1.5, 0), Vector2(-1.5, 2.1)])
		"wall":
			var foot := 0.1 if t.sill else 0.0
			return rect(Rect2(-1.5, -foot, 3, foot + (2.7 if t.def.has("solid") else 2.6)))
	return rect(CELLS[t.def.slot])

## Schnitt eines Bauteils mit einer Ebene, leer, wenn es sie nicht berührt
static func section(t: Thing, f: Dictionary, what: String) -> PackedVector2Array:
	var k := kind(t.type)
	if what == "roof" and k == "roof" and absf(cos(t.rotation.y - f.yaw)) < 0.87:
		return PackedVector2Array()   # quer dazu: Kehlen baut man aus überlappenden Dächern
	var own := frame(k, t.position, t.rotation.y)
	var line := outline(t)
	var level := absf(own.n.dot(f.n))
	var out := PackedVector2Array()
	if level > 0.996:
		var mid := Vector2.ZERO
		for p in line:
			mid += p / line.size()
		if absf((deep(own, mid) - f.o).dot(f.n)) > (0.16 if k == "floor" else 0.1):
			return out
		for p in line:
			out.append(flat(f, deep(own, p)))
		return hull(out)
	# Teile, die genau an der Ebene enden, sollen sie sicher treffen
	var half: float = 0.1 if level > 0.9 else 0.03
	var box := Rect2(line[0], Vector2.ZERO)
	for p in line:
		box = box.expand(p)
	var ring := []
	for s in [-half, half]:
		for p in line:
			var q := box.get_center() + (p - box.get_center()) * 1.015
			if k == "wall" and what != "wall":   # Böden und Dächer liegen auf Wänden auf, ohne sie zu schneiden
				q.y = clampf(p.y, box.position.y + 0.05, box.end.y - 0.05)
			ring.append(deep(own, q) + own.n * s)
	var n := line.size()
	for i in n:
		var j := (i + 1) % n
		for e in [[i, j], [i + n, j + n], [i, i + n]]:
			var a: float = (ring[e[0]] - f.o).dot(f.n)
			var b: float = (ring[e[1]] - f.o).dot(f.n)
			if (a <= 0.0) != (b <= 0.0):
				out.append(flat(f, ring[e[0]].lerp(ring[e[1]], a / (a - b))))
	return hull(out)

# --- Vielecke -----------------------------------------------------------------------

static func hull(p: PackedVector2Array) -> PackedVector2Array:
	if p.size() < 3:
		return PackedVector2Array()
	var h := tidy(Geometry2D.convex_hull(p))
	return h if area(h) > 0.0005 else PackedVector2Array()

static func tidy(p: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in p:
		if out.is_empty() or (q.distance_to(out[-1]) > 0.008 and q.distance_to(out[0]) > 0.008):
			out.append(q)
	return out

static func area(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		s += p[i].cross(p[(i + 1) % p.size()])
	return absf(s) / 2.0

## Behält, was auf der Seite von n liegt: n * p >= c
static func cut(p: PackedVector2Array, n: Vector2, c: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		var da := n.dot(a) - c
		var db := n.dot(b) - c
		if da >= 0.0:
			out.append(a)
		if (da >= 0.0) != (db >= 0.0):
			out.append(a.lerp(b, da / (da - db)))
	return out

## Kanten als [Normale nach aussen, Abstand]
static func edges(p: PackedVector2Array) -> Array:
	var out := []
	var turn := 0.0
	for i in p.size():
		turn += p[i].cross(p[(i + 1) % p.size()])
	for i in p.size():
		var d := (p[(i + 1) % p.size()] - p[i]).normalized() * signf(turn)
		var n := Vector2(d.y, -d.x)
		out.append([n, n.dot(p[i])])
	return out

static func common(a: PackedVector2Array, b: PackedVector2Array) -> PackedVector2Array:
	var out := a
	for e in edges(b):
		out = cut(out, -e[0], -e[1])
		if out.size() < 3:
			return PackedVector2Array()
	return out

static func holds(p: PackedVector2Array, q: Vector2, slack := 0.0) -> bool:
	for e in edges(p):
		if e[0].dot(q) > e[1] + slack:
			return false
	return p.size() > 2

## Schmalste Breite
static func width(p: PackedVector2Array) -> float:
	var out := 9.0
	for e in edges(p):
		var far := 0.0
		for q in p:
			far = maxf(far, e[1] - e[0].dot(q))
		out = minf(out, far)
	return out

# --- Lücken -------------------------------------------------------------------------

## Schnitte aller Bauteile rund um ein Rasterfeld: [Nummer, Vieleck]
static func around(things: Dictionary, what: String, f: Dictionary, without := 0) -> Array:
	var out := []
	var mid := deep(f, CELLS[what].get_center())
	for t in things.values():
		if t.id == without or t.def.kind != "build" or t.position.distance_squared_to(mid) > 27.0 or not t.def.slot in ["wall", "gable", "floor", "roof"]:
			continue
		var s := section(t, f, what)
		if s.size() > 2:
			out.append([t.id, s])
	return out

## Freie Fläche im Rasterfeld rund um p: {fit, on, closed}, leer, wenn dort etwas steht
static func room(blocks: Array, what: String, p: Vector2) -> Dictionary:
	var free := rect(CELLS[what])
	if not holds(free, p):
		return {}
	var order := []
	for b in blocks:
		var away := -9.0
		for e in edges(b[1]):
			away = maxf(away, e[0].dot(p) - e[1])
		if away < 0.0:
			return {}
		order.append([away, b[1]])
	order.sort_custom(func(a, b): return a[0] < b[0])
	for o in order:
		if area(common(free, o[1])) < 0.004:
			continue
		var best := PackedVector2Array()
		var most := 0.0
		for e in edges(o[1]):
			if e[0].dot(p) < e[1]:
				continue
			var rest := cut(free, e[0], e[1])
			var size := area(rest)
			if size > most:
				most = size
				best = rest
		free = best
		if free.size() < 3:
			return {}
	free = tidy(free)
	if free.size() < 3 or width(free) < THIN or area(free) < 0.02:
		return {}
	var r := rim(free, blocks)
	return {"fit": free, "on": r[0], "closed": r[1], "full": Array(rect(WHOLE[what])).all(func(q): return holds(free, q))}

## Was an einen Umriss grenzt, und welcher Anteil des Rands geschlossen ist
static func rim(free: PackedVector2Array, blocks: Array) -> Array:
	var on := []
	var long := 0.0
	var shut := 0.0
	var side := edges(free)
	for i in free.size():
		var a := free[i]
		var b := free[(i + 1) % free.size()]
		var part := a.distance_to(b) / 8.0
		for k in 8:
			var q: Vector2 = a.lerp(b, (k + 0.5) / 8.0) + side[i][0] * 0.05
			long += part
			var hit := false
			for o in blocks:
				if holds(o[1], q, 0.03):
					hit = true
					if not o[0] in on:
						on.append(o[0])
			if hit:
				shut += part
	return [on, shut / long]

## Nummern der Teile, an denen ein Passstück Halt findet
static func touching(things: Dictionary, t: Thing) -> Array:
	var what := kind(t.type)
	return rim(shape(t), around(things, what, frame(what, t.position, t.rotation.y), t.id))[0]

## Die Ebenen, in denen ein Teil dieser Art stehen könnte, je mit dem Abstand vom Auge.
## Von Ecke zu Ecke geht vor, damit das Stück bündig abschliesst
static func _planes(things: Dictionary, what: String, from: Vector3, dir: Vector3, reach: float) -> Array:
	var raw := []
	var ends := []
	for t in things.values():
		if t.def.kind != "build" or t.position.distance_to(from) > 11.0:
			continue
		var slot: String = t.def.slot
		if slot == what:
			raw.append(frame(what, t.position, t.rotation.y))
			if what == "wall":
				var lo := 9.0
				var hi := -9.0
				for q in outline(t):
					lo = minf(lo, q.x)
					hi = maxf(hi, q.x)
				for x in [lo, hi]:
					ends.append([t, t.position + raw[-1].u * x])
		elif what == "wall" and slot == "gable":
			raw.append(frame(what, t.position + Vector3.UP * 0.1, t.rotation.y))
		elif what == "floor" and slot == "wall" and not fitted(t):
			raw.append(frame(what, t.position + Vector3.UP * 2.6 + Basis(Vector3.UP, t.rotation.y).z * 1.5, t.rotation.y))
	# Zwischen zwei Wandenden, die nicht im selben Raster stehen
	for i in ends.size():
		for k in range(i + 1, ends.size()):
			var d: Vector3 = ends[k][1] - ends[i][1]
			var len := Vector2(d.x, d.z).length()
			if ends[i][0] == ends[k][0] or absf(d.y) > 0.8 or len < THIN or len > 2.98:
				continue
			var at: Vector3 = (ends[i][1] + ends[k][1]) / 2.0
			at.y = minf(ends[i][1].y, ends[k][1].y)
			raw.append(frame("wall", at, atan2(-d.z, d.x)))
			raw[-1]["span"] = len
	var out := []
	var seen := {}
	for f in raw:
		var steep: float = dir.dot(f.n)
		if absf(steep) < 0.04:
			continue
		var along: float = (f.o - from).dot(f.n) / steep
		if along < 0.25 or along > reach:
			continue
		var p := flat(f, from + dir * along)
		var c: Rect2 = CELLS[what]
		var step := Vector2(floorf((p.x + 1.5) / 3.0), floorf((p.y - c.position.y) / c.size.y))
		if f.has("span"):
			if absf(p.x) > f.span / 2.0 + 0.3 or step.y != 0.0:
				continue
			step.x = 0.0
			p.x = clampf(p.x, -f.span / 2.0 + 0.02, f.span / 2.0 - 0.02)
		elif what == "roof":
			step.y = 0.0
		if absf(step.x) > 2.0 or absf(step.y) > 2.0:
			continue
		var pos: Vector3 = f.pos + f.u * step.x * 3.0 + f.v * step.y * c.size.y
		var key := [(pos * 20.0).round(), roundi(absf(f.n.x) * 50.0), roundi(absf(f.n.z) * 50.0)]
		if seen.has(key):
			continue
		seen[key] = true
		out.append([along - (0.8 if f.has("span") else 0.0), frame(what, pos, f.yaw), p - Vector2(step.x * 3.0, step.y * c.size.y), [], f.has("span")])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out

## Die Lücke, auf die man schaut. Knapp daneben zählt auch, sonst träfe man schmale Ritzen kaum.
static func find(things: Dictionary, type: String, from: Vector3, dir: Vector3, hit: float) -> Dictionary:
	var what := kind(type)
	var list := _planes(things, what, from, dir, minf(hit + 0.4, 7.0))
	for e in list:
		e[3] = around(things, what, e[1])
		var r := _gap(e, what, e[2])
		if not r.is_empty():
			return r
	for off in [0.12, 0.28, 0.45]:
		for e in list:
			if e[0] < hit - 0.7:
				continue
			for i in 8:
				var r := _gap(e, what, e[2] + Vector2.from_angle(i * PI / 4.0) * off)
				if not r.is_empty():
					return r
	return {}

static func _gap(e: Array, what: String, p: Vector2) -> Dictionary:
	var r := room(e[3], what, p)
	if r.is_empty() or (r.full and not e[4]) or r.closed < CLOSED or r.on.size() < 2:
		return {}
	return {"pos": e[1].pos, "yaw": e[1].yaw, "parent": 0, "seed": deep(e[1], p), "fit": r.fit, "on": r.on}

## Steht am normalen Platz schon etwas im Weg, bleibt vom Teil der größte freie Rest. Leer: das ganze Teil passt
static func trim(things: Dictionary, type: String, c: Dictionary) -> Dictionary:
	var what := kind(type)
	var f := frame(what, c.pos, c.yaw)
	var blocks := around(things, what, f)
	var best := {}
	var most := 0.0
	for x in 5:
		for y in 5:
			var p := Vector2(-1.4 + x * 0.7, (0.1 + y * 0.6) if what == "wall" else (-1.4 + y * 0.7))
			var r := room(blocks, what, p)
			if r.is_empty():
				continue
			if r.full:
				return {}
			if area(r.fit) > most:
				most = area(r.fit)
				best = {"pos": c.pos, "yaw": c.yaw, "parent": c.parent, "seed": deep(f, p), "fit": r.fit, "on": r.on}
	return best

## Dieselbe Rechnung auf dem Server
static func again(things: Dictionary, type: String, pos: Vector3, yaw: float, parent: int, from: Vector3) -> Dictionary:
	var what := kind(type)
	var f := frame(what, pos, yaw)
	var r := room(around(things, what, f), what, flat(f, from))
	if r.is_empty() or (r.closed < CLOSED or r.on.size() < 2 if parent == 0 else r.full):
		return {}
	return {"fit": r.fit, "on": r.on}

# --- Kosten ---------------------------------------------------------------------------

## Kosten nach Fläche, mindestens eins. Beim Abreissen kommt genau das zurück
static func cost(type: String, line: PackedVector2Array) -> Dictionary:
	var full: Dictionary = Catalog.THINGS[type].cost
	if line.is_empty():
		return full
	var size: float = SIZE[kind(type)]
	if Catalog.THINGS[type].has("top"):
		size = 3.0 * Catalog.THINGS[type].top
		line = cut(line, Vector2(0, -1), -Catalog.THINGS[type].top)
	var out := {}
	for k in full:
		out[k] = clampi(ceili(full[k] * area(line) / size - 0.02), 1, full[k])
	return out

# --- Aussehen und Zusammenstoss ----------------------------------------------------------

## Ecken eines Körpers mit diesem Umriss, passend zum Bauteil
static func solid(type: String, line: PackedVector2Array) -> PackedVector3Array:
	var d: Dictionary = Catalog.THINGS[type]
	var out := PackedVector3Array()
	if d.has("top"):
		line = cut(line, Vector2(0, -1), -d.top)
	for p in line:
		match kind(type):
			"floor":
				out.append_array([Vector3(p.x, -0.1, p.y), Vector3(p.x, 0.1, p.y)])
			"roof":
				var y := RISE - p.y * SLOPE
				out.append_array([Vector3(p.x, y - 0.085, p.y), Vector3(p.x, y + 0.085, p.y)])
			_:
				var box: Array = d.col[0]
				for s in [-0.5, 0.5]:
					out.append(Vector3(p.x, p.y, box[0].z + box[1].z * s))
	return out

static var _core: StandardMaterial3D

## Das Modell des ganzen Teils, auf den Umriss zugeschnitten. Ein Kern schliesst die Schnittkanten.
static func model(type: String, line: PackedVector2Array) -> Node3D:
	var d: Dictionary = Catalog.THINGS[type]
	var what := kind(type)
	var src := Thing.make_model(type)
	var root := Node3D.new()
	# Wandstücke liegen dort in der Vorlage, wo sie auch in der Wand sitzen, aber nie über ihrem Rand
	var lift := 0.0
	var tall := 1.0
	if what == "wall" and d.slot != "stone":
		var lo := 9.0
		var hi := -9.0
		for p in line:
			lo = minf(lo, p.y)
			hi = maxf(hi, p.y)
		tall = maxf(1.0, (hi - lo) / 2.58)
		lift = lo - clampf(lo / tall, 0.01, 2.59 - (hi - lo) / tall) * tall
	var grown := edges(line).map(func(e): return [e[0], e[1] + (0.1 if d.slot == "stone" and absf(e[0].x) > 0.99 else 0.0)])
	for mi in src.find_children("*", "MeshInstance3D", true, false):
		var to := Transform3D.IDENTITY
		var up: Node = mi
		while up != src:
			to = up.transform * to
			up = up.get_parent()
		to = src.transform * to
		if what == "wall":
			to = Transform3D(Basis.from_scale(Vector3(1, tall, 1)), Vector3(0, lift, 0)) * to
		var mesh := ArrayMesh.new()
		for i in mi.mesh.get_surface_count():
			_clip(mesh, mi.mesh.surface_get_arrays(i), to, grown, what, mi.get_active_material(i))
		if mesh.get_surface_count() > 0:
			var part := MeshInstance3D.new()
			part.mesh = mesh
			root.add_child(part)
	src.free()
	if what == "wall" and not d.has("clay") and d.slot != "stone":
		_beams(root, line)
	else:
		_fill(root, type, line, what)
	return root

static var _post: ArrayMesh

## Balken rund um ein Wandstück, wie an den Rändern der ganzen Wand
static func _beams(root: Node3D, line: PackedVector2Array) -> void:
	if _post == null:
		var wall := Thing.make_model("h_wall")
		var mi: MeshInstance3D = wall.find_children("*", "MeshInstance3D", true, false)[0]
		_post = ArrayMesh.new()
		_clip(_post, mi.mesh.surface_get_arrays(0), Transform3D.IDENTITY, edges(rect(Rect2(1.44, 0.15, 0.2, 2.2))), "wall", mi.mesh.surface_get_material(0))
		wall.free()
	var box := _post.get_aabb()
	var mid := Vector2.ZERO
	for p in line:
		mid += p / line.size()
	for i in line.size():
		var a := line[i]
		var b := line[(i + 1) % line.size()]
		var d := b - a
		if d.length() < 0.12:
			continue
		var side := Vector2(d.y, -d.x).normalized()
		if side.dot(mid - a) < 0.0:
			side = -side
		var wide := minf(box.size.x, maxf(side.dot(mid - a) * 1.6, 0.04))
		var b3 := Basis(Vector3(side.x, side.y, 0) * wide / box.size.x, Vector3(d.x, d.y, 0) / box.size.y, Vector3(0, 0, 0.94))
		var mi := MeshInstance3D.new()
		mi.mesh = _post
		mi.transform = Transform3D(b3, Vector3(a.x, a.y, 0) - b3 * Vector3(box.position.x, box.position.y, 0))
		root.add_child(mi)

static func _clip(mesh: ArrayMesh, a: Array, to: Transform3D, sides: Array, what: String, mat: Material) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nor: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	var turn := to.basis.inverse().transposed()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var some := false
	for i in range(0, idx.size(), 3):
		var tri := []
		for k in 3:
			var j := idx[i + k]
			tri.append([to * v[j], (turn * nor[j]).normalized(), uv[j] if not uv.is_empty() else Vector2.ZERO])
		for e in sides:
			var out := []
			for k in tri.size():
				var p: Array = tri[k]
				var q: Array = tri[(k + 1) % tri.size()]
				var dp: float = e[1] - e[0].dot(Vector2(p[0].x, p[0].y if what == "wall" else p[0].z))
				var dq: float = e[1] - e[0].dot(Vector2(q[0].x, q[0].y if what == "wall" else q[0].z))
				if dp >= 0.0:
					out.append(p)
				if (dp >= 0.0) != (dq >= 0.0):
					var s := dp / (dp - dq)
					out.append([p[0].lerp(q[0], s), p[1].lerp(q[1], s).normalized(), p[2].lerp(q[2], s)])
			tri = out
			if tri.size() < 3:
				break
		for k in range(1, tri.size() - 1):
			for p in [tri[0], tri[k], tri[k + 1]]:
				st.set_normal(p[1])
				st.set_uv(p[2])
				st.add_vertex(p[0])
			some = true
	if not some:
		return
	st.index()
	st.generate_tangents()
	st.set_material(mat)
	st.commit(mesh)

## Kern im Inneren, etwas dünner als die Bretter
static func _fill(root: Node3D, type: String, line: PackedVector2Array, what: String) -> void:
	var clay: bool = Catalog.THINGS[type].has("clay")
	var stone: bool = Catalog.THINGS[type].slot == "stone"
	if Catalog.THINGS[type].has("top"):
		line = cut(line, Vector2(0, -1), -Catalog.THINGS[type].top)
	if line.size() < 3:
		return
	var lo := 0.045
	var span := [-lo, lo]
	if stone:
		span = [0.05, 0.1 if clay else 0.13]
	elif clay:
		span = [-0.1, 0.1]
	var at := func(p: Vector2, s: float) -> Vector3:
		match what:
			"floor": return Vector3(p.x, 0.02 + s, p.y)
			"roof": return Vector3(p.x, RISE - 0.04 - p.y * SLOPE + s, p.y)
		return Vector3(p.x, p.y, s)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var tri := func(a: Vector3, b: Vector3, c: Vector3, out: Vector3) -> void:
		var n := (c - a).cross(b - a)
		if n.length_squared() < 1e-12:
			return
		if n.dot(out) < 0.0:
			var x := b
			b = c
			c = x
			n = -n
		n = n.normalized()
		for p in [a, b, c]:
			st.set_normal(n)
			st.set_uv(Vector2(p.x + p.z if absf(n.x) < 0.7 else p.z + p.y, p.y if absf(n.y) < 0.7 else p.z) / Catalog.CELL)
			st.add_vertex(p)
	var mid := Vector2.ZERO
	for p in line:
		mid += p / line.size()
	var heart: Vector3 = at.call(mid, (span[0] + span[1]) / 2.0)
	for i in line.size():
		var a := line[i]
		var b := line[(i + 1) % line.size()]
		var rim: Vector3 = at.call((a + b) / 2.0, (span[0] + span[1]) / 2.0) - heart
		tri.call(at.call(a, span[0]), at.call(b, span[0]), at.call(b, span[1]), rim)
		tri.call(at.call(a, span[0]), at.call(b, span[1]), at.call(a, span[1]), rim)
		for s in span:
			tri.call(at.call(mid, s), at.call(a, s), at.call(b, s), at.call(mid, s) - heart)
	st.generate_tangents()
	if _core == null:
		_core = StandardMaterial3D.new()
		_core.albedo_color = Color(0.27, 0.18, 0.13)
		_core.roughness = 1.0
	st.set_material(Stonework.material("clay" if clay else "stone") if clay or stone else _core)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	root.add_child(mi)
