class_name Pits
extends RefCounted
## Löcher, die Spieler in eine Insel gegraben haben. Die Insel selbst besteht aus Feldern von 2 m. Wo gegraben wurde, bekommt ein Feld
## ein feines Netz mit 25 cm Abstand, gespeichert wird je Punkt nur die Tiefe in Zentimetern. Alles andere bleibt, wie es war,
## deshalb kosten Löcher nur dort etwas, wo welche sind.
## Kein Loch ist tiefer als DEEP und keine Wand steiler als STEEP, sonst rutscht die Erde nach: So kommt man überall wieder heraus.

const FINE := 8                       # so viele feine Felder liegen auf einem groben
const D := Terrain.STEP / FINE
const WIDE := (Terrain.N - 1) * FINE  # feine Punkte je Seite
const DEEP := 2.4
const STEEP := 1.0
const DRY := 0.5                      # so hoch bleibt der Grund über dem Meer
const STAB := 0.22                    # so viel tiefer geht es mit jedem Stich
const CORE := 0.3                     # so breit ist der flache Grund, halb
const CHUNK := 10                     # grobe Felder je Seite eines Stücks Gelände, siehe Terrain._faces

var cells := {}   # grobes Feld → 64 Tiefen
var fine := {}    # grobe Felder mit feinem Netz: auch die Nachbarn, deren Rand schon tiefer liegt

func is_empty() -> bool:
	return cells.is_empty()

## Tiefe an einem feinen Punkt in Zentimetern
func point(x: int, z: int) -> int:
	if x < 0 or z < 0 or x >= WIDE or z >= WIDE:
		return 0
	var c = cells.get(z / FINE * (Terrain.N - 1) + x / FINE)
	return 0 if c == null else c[(z % FINE) * FINE + x % FINE]

## Tiefe an einem Ort in Metern, von der Mitte der Insel aus gemessen
func at(x: float, z: float) -> float:
	var fx := (x + Terrain.HALF) / D
	var fz := (z + Terrain.HALF) / D
	if fx < 0.0 or fz < 0.0 or fx >= WIDE or fz >= WIDE or not fine.has(int(fz) / FINE * (Terrain.N - 1) + int(fx) / FINE):
		return 0.0
	var ix := int(fx)
	var iz := int(fz)
	fx -= ix
	fz -= iz
	var b := point(ix + 1, iz)
	var c := point(ix, iz + 1)
	if fx + fz <= 1.0:
		var a := point(ix, iz)
		return (a + (b - a) * fx + (c - a) * fz) / 100.0
	var d := point(ix + 1, iz + 1)
	return (d + (c - d) * (1.0 - fx) + (b - d) * (1.0 - fz)) / 100.0

## Übernimmt ein Rechteck neuer Tiefen. Liefert die groben Felder, die jetzt anders aussehen
func put(x0: int, z0: int, w: int, depths: PackedByteArray) -> Array:
	var h := depths.size() / w
	for i in depths.size():
		var x := x0 + i % w
		var z := z0 + i / w
		if x < 0 or z < 0 or x >= WIDE or z >= WIDE:
			continue
		var key := z / FINE * (Terrain.N - 1) + x / FINE
		if not cells.has(key):
			if depths[i] == 0:
				continue
			var fresh := PackedByteArray()
			fresh.resize(FINE * FINE)
			cells[key] = fresh
		cells[key][(z % FINE) * FINE + x % FINE] = depths[i]
	var out := []
	for cz in range(maxi(floori((z0 - 2.0) / FINE), 0), mini((z0 + h + 1) / FINE, Terrain.N - 2) + 1):
		for cx in range(maxi(floori((x0 - 2.0) / FINE), 0), mini((x0 + w + 1) / FINE, Terrain.N - 2) + 1):
			var key := cz * (Terrain.N - 1) + cx
			if cells.has(key) and cells[key].count(0) == FINE * FINE:
				cells.erase(key)
			out.append(key)
	for key in out:
		_judge(key)
	return out

## Braucht dieses Feld das feine Netz?
func _judge(key: int) -> void:
	var cx := key % (Terrain.N - 1)
	var cz := key / (Terrain.N - 1)
	var need := cells.has(key)
	for i in FINE + 1:
		need = need or point((cx + 1) * FINE, cz * FINE + i) > 0 or point(cx * FINE + i, (cz + 1) * FINE) > 0
	if need:
		fine[key] = true
	else:
		fine.erase(key)

func pack() -> PackedByteArray:
	var b := PackedByteArray()
	for key in cells:
		var n := b.size()
		b.resize(n + 2)
		b.encode_u16(n, key)
		b.append_array(cells[key])
	return b.compress(FileAccess.COMPRESSION_DEFLATE) if not b.is_empty() else b

const MOST := (Terrain.N - 1) * (Terrain.N - 1) * (FINE * FINE + 2)

func unpack(b: PackedByteArray) -> void:
	cells.clear()
	fine.clear()
	if b.is_empty():
		return
	b = b.decompress_dynamic(MOST, FileAccess.COMPRESSION_DEFLATE)
	for i in range(0, b.size() - FINE * FINE - 1, FINE * FINE + 2):
		cells[b.decode_u16(i)] = b.slice(i + 2, i + 2 + FINE * FINE)
	for key in cells:
		for k in [key, key - 1, key - Terrain.N + 1, key - Terrain.N]:
			if k >= 0:
				_judge(k)

# --- Graben und Zuschütten, rechnet nur der Server ------------------------------------

## Was ein Stich an diesem Ort (von der Mitte aus) verändert: {x, z, w, depths, moved (Kubikmeter), why}.
## keep: was stehen bleiben muss, siehe gap. to: Tiefe in der Mitte, sonst einen Stich tiefer als jetzt
func stab(isle: Terrain, p: Vector2, keep: Array, core := CORE, to := 0.0) -> Dictionary:
	var goal := minf(to if to > 0.0 else at(p.x, p.y) + STAB, DEEP)
	var out := _window(p, core + goal / STEEP)
	var fresh := 0.0   # so viel würde ein Stich hier bewegen, wenn nichts im Weg wäre
	for i in out.depths.size():
		var q := _spot(out, i)
		var want := goal - maxf(q.distance_to(p) - core, 0.0) * STEEP
		var old: float = out.depths[i] / 100.0
		if want <= old:
			continue
		fresh += want - old
		want = minf(want, isle.ground(q.x + isle.mid.x, q.y + isle.mid.y) - DRY)
		for k in keep:
			want = minf(want, gap(k, q) * STEEP)
		var new := maxi(roundi(want * 100.0), out.depths[i])
		out.moved += (new - out.depths[i]) / 100.0
		out.depths[i] = new
	out.moved *= D * D
	fresh *= D * D
	if out.moved < 0.02 or out.moved < fresh * 0.35:
		out.why = "Tiefer geht es hier nicht. Grab daneben weiter."
		for k in keep:
			if gap(k, p) * STEEP < goal:
				out.why = "Zu nah: %s. Hier kannst du nicht graben." % k[4]
	return out

## Schüttet zu: füllt rund um den Ort auf, aber nie höher als der Boden früher war
func fill(p: Vector2, keep: Array) -> Dictionary:
	var out := _window(p, 1.5)
	var old: PackedByteArray = out.depths.duplicate()
	var w: int = out.w
	var d := PackedFloat32Array()
	for i in old.size():
		var q := _spot(out, i)
		var lift := STAB * 100.0 * 1.15 * (1.0 - smoothstep(0.9, 1.5, q.distance_to(p)))
		for k in keep:
			lift *= clampf(gap(k, q) * 2.0, 0.0, 1.0)
		d.append(maxf(old[i] - lift, 0.0))
	# Kein neuer Rand darf zu steil werden: zweimal hin und zurück über das Rechteck reicht für jeden Weg
	for pass_ in 2:
		for i in old.size():
			for k in [[-1, 0, 1.0], [0, -1, 1.0], [-1, -1, 1.4142], [1, -1, 1.4142]]:
				_slide(d, i, w, k[0], k[1], k[2])
		for i in range(old.size() - 1, -1, -1):
			for k in [[1, 0, 1.0], [0, 1, 1.0], [1, 1, 1.4142], [-1, 1, 1.4142]]:
				_slide(d, i, w, k[0], k[1], k[2])
	for i in old.size():
		var new := mini(roundi(d[i]), old[i])
		if new <= 3:
			new = 0
		out.moved += (old[i] - new) / 100.0 * D * D
		out.depths[i] = new
	if out.moved < 0.004 or at(p.x, p.y) == 0.0:
		out.why = "Hier ist kein Loch."
		for k in keep:
			if at(p.x, p.y) > 0.03 and gap(k, p) < 0.5:
				out.why = "Im Weg: %s." % k[4]
	return out

static func _slide(d: PackedFloat32Array, i: int, w: int, dx: int, dz: int, far: float) -> void:
	var x := i % w + dx
	var n := i + dz * w + dx
	if x >= 0 and x < w and n >= 0 and n < d.size():
		d[i] = maxf(d[i], d[n] - far * D * STEEP * 100.0)

func _window(p: Vector2, r: float) -> Dictionary:
	var lo := ((p + Vector2.ONE * (Terrain.HALF - r)) / D).floor()
	var hi := ((p + Vector2.ONE * (Terrain.HALF + r)) / D).ceil()
	var out := {"x": int(lo.x), "z": int(lo.y), "w": int(hi.x - lo.x) + 1, "depths": PackedByteArray(), "moved": 0.0, "why": ""}
	for z in range(int(lo.y), int(hi.y) + 1):
		for x in range(int(lo.x), int(hi.x) + 1):
			out.depths.append(point(x, z))
	return out

static func _spot(o: Dictionary, i: int) -> Vector2:
	return Vector2((o.x + i % o.w) * D - Terrain.HALF, (o.z + i / o.w) * D - Terrain.HALF)

## Abstand zu etwas, das stehen bleibt: [Mitte, halbe Größe, Drehung, Rand rundherum, Name]
static func gap(k: Array, q: Vector2) -> float:
	var l: Vector2 = (q - k[0]).rotated(k[2])
	return maxf(Vector2(maxf(absf(l.x) - k[1].x, 0.0), maxf(absf(l.y) - k[1].y, 0.0)).length() - k[3], 0.0)

# --- Netz ---------------------------------------------------------------------------

## Feines Netz für ein Feld: {faces, v, n, t, c, uv, uv2}. skin: Netz der ganzen Insel, von dort kommen Farbe und Schattierung,
## damit am Rand keine Naht zu sehen ist. Leer: nur Dreiecke für den Zusammenstoß
func net(isle: Terrain, key: int, skin: Array) -> Dictionary:
	const S := FINE + 1
	const G := FINE + 3
	var cx := key % (Terrain.N - 1)
	var cz := key / (Terrain.N - 1)
	var deep := PackedFloat32Array()   # mit einer Reihe Nachbarn rundherum
	for z in range(-1, S + 1):
		for x in range(-1, S + 1):
			deep.append(point(cx * FINE + x, cz * FINE + z) / 100.0)
	var ids := [cz * Terrain.N + cx, cz * Terrain.N + cx + 1, (cz + 1) * Terrain.N + cx, (cz + 1) * Terrain.N + cx + 1]
	var out := {"v": PackedVector3Array(), "n": PackedVector3Array(), "t": PackedFloat32Array(), "c": PackedColorArray(), "uv": PackedVector2Array(), "uv2": PackedVector2Array()}
	for z in S:
		for x in S:
			var fx := float(x) / FINE
			var fz := float(z) / FINE
			# Anteile der drei Ecken des groben Dreiecks, wie in Terrain.ground
			var part := [1.0 - fx - fz, fx, fz, 0.0] if x + z <= FINE else [0.0, 1.0 - fz, 1.0 - fx, fx + fz - 1.0]
			var i := (z + 1) * G + x + 1
			var y := 0.0
			for k in 4:
				y += isle.heights[ids[k]] * part[k]
			var p := Vector3((cx + fx) * Terrain.STEP - Terrain.HALF, y - deep[i], (cz + fz) * Terrain.STEP - Terrain.HALF)
			out.v.append(p)
			if skin.is_empty():
				continue
			var n := Vector3.ZERO
			var c := Color(0, 0, 0, 0)
			for k in 4:
				n += skin[Mesh.ARRAY_NORMAL][ids[k]] * part[k]
				c += skin[Mesh.ARRAY_COLOR][ids[k]] * part[k]
			n = n.normalized()
			n = Vector3(n.x / n.y + (deep[i + 1] - deep[i - 1]) / (2.0 * D), 1.0, n.z / n.y + (deep[i + G] - deep[i - G]) / (2.0 * D)).normalized()
			out.n.append(n)
			var t := (Vector3.RIGHT - n * n.x).normalized()
			out.t.append_array([t.x, t.y, t.z, skin[Mesh.ARRAY_TANGENT][ids[0] * 4 + 3]])
			out.c.append(c)
			out.uv.append(Vector2(p.x, p.z) * 0.25)
			out.uv2.append(Vector2(minf(deep[i] / 0.16, 1.0), deep[i] / DEEP))
	var faces := PackedVector3Array()
	for k in weave():
		faces.append(out.v[k])
	out.faces = faces
	return out

static var _weave := PackedInt32Array()

## Reihenfolge der Ecken für ein Feld
static func weave() -> PackedInt32Array:
	if _weave.is_empty():
		const S := FINE + 1
		var w := PackedInt32Array()
		for z in FINE:
			for x in FINE:
				var i := z * S + x
				w.append_array([i, i + 1, i + S, i + 1, i + S + 1, i + S])
		_weave = w
	return _weave
