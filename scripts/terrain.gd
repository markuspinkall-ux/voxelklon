class_name Terrain
extends StaticBody3D
## Eine Insel im Meer. Der Server erzeugt sie, die Clients bekommen die fertigen Höhen,
## damit alle dieselbe Insel sehen. Orte sind Weltkoordinaten, Winkel gelten von der Mitte der Insel aus.

const HALF := 100
const STEP := 2.0
const N := 101
const WATER := 0.0
const LIMIT := 92.0   # weiter hinaus kommt niemand
const LOOKS := [
	[Color(0.22, 0.34, 0.12), Color(0.36, 0.43, 0.17)],
	[Color(0.26, 0.35, 0.13), Color(0.43, 0.44, 0.2)],
	[Color(0.24, 0.3, 0.17), Color(0.36, 0.35, 0.24)],
	[Color(0.4, 0.42, 0.14), Color(0.52, 0.47, 0.2)],
]
var heights := PackedFloat32Array()
var look := 0
var mid := Vector2.ZERO   # Mitte in der Welt, die Heimatinsel liegt im Ursprung
var mine := {}            # Stollen: at (Eingang, von der Mitte aus), yaw. Leer: Hier gibt es keinen
var form := {}            # Bauplan einer unbewohnten Insel aus Isles.plan, bei der Heimatinsel leer

enum {ASLEEP, LOADING, AWAKE}
var state := ASLEEP
var task := -1            # rechnet gerade im Hintergrund
var found := []           # Server: Fundstücke beim ersten Besuch, von Isles.stock
var fresh := false
var stored := []          # Server: Dinge der schlafenden Insel
var known := false        # Server: war schon einmal wach, stored gilt
var left := 0.0           # Server: Uhrzeit, als sie einschlief
var seen := false         # jemand hat sie betreten
var far: MeshInstance3D   # grobes Bild für den Horizont
var soil: MeshInstance3D
var parts := []           # [Netz, Dreiecke] aus dem Hintergrund
var decorated := false
var pits := Pits.new()    # was Spieler gegraben haben
var buried_found := {}    # bereits ausgegrabene Zufallsschätze, je 6-m-Feld
var late := []            # Client: Stiche, die ankamen, während die Insel noch entstand
var corners := PackedInt32Array()   # Ecken der groben Dreiecke, um ein zugeschüttetes Feld zurückzuholen
var skin := []            # das ganze Netz, daraus nimmt Pits Farben und Schattierung
var nets := {}            # Feld → feines Netz, siehe Pits.net
var gates := []           # Felder, die für den Eingang des Stollens fehlen
var floors := []          # Zusammenstoß je Stück Gelände
var patches := {}         # Stück → Bild der feinen Netze darin

func generate(map_seed: int) -> void:
	var f := _shaper(map_seed)
	heights.resize(N * N)
	for z in N:
		for x in N:
			heights[z * N + x] = f.call(x * STEP - HALF, z * STEP - HALF)
	mine = {}
	if form.is_empty():
		dig([], true)
	elif has_mine():
		dig([[Isles.beach(self), 24.0]] if form.kind < 0 else [], form.kind < 0)
	unpack(pack())

## Höhe an einem Ort, gemessen von der Mitte der Insel
func _shaper(map_seed: int) -> Callable:
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed
	look = rng.randi() % 2
	var noise := FastNoiseLite.new()
	noise.seed = map_seed
	noise.frequency = rng.randf_range(0.014, 0.019)
	noise.fractal_octaves = 3
	var coast := FastNoiseLite.new()
	coast.seed = map_seed + 1
	coast.frequency = 0.9
	var radius := rng.randf_range(58.0, 63.0)
	var tall := rng.randf_range(9.0, 13.0)
	var k := 1.0
	if not form.is_empty():
		radius = form.radius
		tall = form.tall
		look = form.look
		k = radius / 60.0
	return func(px: float, pz: float) -> float:
		var p := Vector2(px, pz)
		var a := p.angle()
		# Abstand zum Ufer: innen positiv, im Wasser negativ
		var d := radius + coast.get_noise_2d(cos(a), sin(a)) * 26.0 * k - p.length()
		var h := d * 0.085 if d > 0.0 else maxf(d * 0.13, -7.0)
		h = minf(h, 1.5) + smoothstep(13.0 * k, 40.0 * k, d) * (3.0 + noise.get_noise_2d(p.x, p.y) * tall)
		if form.has("navy") or form.has("harbor"):
			h = lerpf(3.0, h, smoothstep(36.0, 48.0, p.length()))
		return maxf(h, 0.35) if d > 4.0 else h

## Größter Höhenunterschied im Umkreis r
func slope(x: float, z: float, r: float) -> float:
	var out := 0.0
	for k in 8:
		var d := Vector2.from_angle(k * TAU / 8) * r
		out = maxf(out, absf(height(x + d.x, z + d.y) - height(x, z)))
	return out

## Boden rund um einen Ort einebnen
func flatten(p: Vector3, r: float) -> void:
	var y := height(p.x, p.z)
	for iz in N:
		for ix in N:
			var d := Vector2(ix * STEP - HALF + mid.x - p.x, iz * STEP - HALF + mid.y - p.z).length()
			if d < r + 4.0:
				heights[iz * N + ix] = lerpf(y, heights[iz * N + ix], smoothstep(r, r + 4.0, d))

## Radius der Wasserlinie in dieser Richtung
func shore(angle: float) -> float:
	var d := Vector2.from_angle(angle)
	var r := 96.0
	while r > 5.0 and height(mid.x + d.x * r, mid.y + d.y * r) < WATER:
		r -= 0.25
	return r

## Richtung eines Orts von der Mitte aus
func angle_of(p: Vector3) -> float:
	return Vector2(p.x - mid.x, p.z - mid.y).angle()

func from_mid(p: Vector3) -> float:
	return Vector2(p.x - mid.x, p.z - mid.y).length()

## Ort am Ufer, out: Abstand ins Meer hinaus
func coast_at(angle: float, out: float) -> Vector3:
	var d := mid + Vector2.from_angle(angle) * (shore(angle) + out)
	return at(d.x, d.y)

var navy_revision := 0
var navy_edit_revision:=0
var harbor_revision := 0
var ruin_revision := 0

func pack() -> Dictionary:
	var b := PackedByteArray()
	b.resize(N * N * 2)
	for i in N * N:
		b.encode_s16(i * 2, roundi(heights[i] * 100))
	var out := {"h": b, "look": look, "mine": mine, "navy_revision":navy_revision,"navy_edit_revision":navy_edit_revision,"harbor_revision":harbor_revision,"ruin_revision":ruin_revision}
	if not pits.is_empty():
		out.pits = pits.pack()
	if not buried_found.is_empty():
		out.buried_found = buried_found.duplicate()
	return out

func unpack(d: Dictionary) -> void:
	heights.resize(N * N)
	for i in N * N:
		heights[i] = d.h.decode_s16(i * 2) / 100.0
	look = d.look
	navy_revision = d.get("navy_revision",0)
	navy_edit_revision=d.get("navy_edit_revision",0)
	harbor_revision = d.get("harbor_revision",0)
	ruin_revision = d.get("ruin_revision",0)
	mine = d.get("mine", {})
	pits.unpack(d.get("pits", PackedByteArray()))
	buried_found = d.get("buried_found", {}).duplicate()
	late.clear()

# --- Stollen ------------------------------------------------------------------------

## Heimatinseln haben immer einen Stollen, von den anderen zwei von fünf. Eine Sandbank ist zu flach dafür.
func has_mine() -> bool:
	return not form.has("navy") and not form.has("harbor") and (form.is_empty() or form.kind < 0 or (form.kind != 3 and hash("%d Stollen" % form.seed) % 100 < 40))

## Ort im Stollen, gemessen vom Eingang aus
func in_mine_at(x: float, z: float) -> Vector2:
	return Vector2(x - mid.x - mine.at.x, z - mid.y - mine.at.z).rotated(mine.yaw)

func mine_spot(p: Vector3) -> Vector3:
	return Vector3(mid.x, Mine.LIFT, mid.y) + mine.at + p.rotated(Vector3.UP, mine.yaw)

## Steht jemand unter der Erde?
func inside_mine(p: Vector3) -> bool:
	if mine.is_empty() or absf(p.x - mid.x - mine.at.x) > 30.0 or absf(p.z - mid.y - mine.at.z) > 30.0:
		return false
	var q := in_mine_at(p.x, p.z)
	return q.y < 0.3 and Mine.gap(q.x, q.y) < 2.0 and p.y < mine.at.y + 2.0 and (q.y > -2.0 or p.y < height(p.x, p.z) - 0.8)

## Vorplatz und Eingang, dort wächst und steht nichts
func at_mouth(x: float, z: float, more := 0.0) -> bool:
	if mine.is_empty():
		return false
	var q := in_mine_at(x, z)
	return absf(q.x) < 3.4 + more and q.y > -2.6 - more and q.y < Mine.PAD + 1.0 + more

## Sucht den Platz, an dem am wenigsten Erde bewegt werden muss, und schüttet den Hügel über dem Gang auf.
## blocked: [Ort, Abstand] von allem, was bleiben soll, wie es ist. must: notfalls auch an einem schlechteren Platz.
func dig(blocked: Array, must: bool) -> bool:
	var best := 1e9
	var ground_ := PackedVector3Array()   # Prüfpunkte: x, z und ob dort der Vorplatz liegt
	for z in range(-24, 9, 4):
		for x in range(-4, 17, 4):
			if z >= 0 and absi(x) <= 4:
				ground_.append(Vector3(x, 1, z))
			elif z < 0 and Mine.gap(x, z) < 3.0:
				ground_.append(Vector3(x, 0, z))
	var far_: Array = blocked.map(func(b): return [Vector2(b[0].x - mid.x, b[0].z - mid.y), b[1]])
	for lo in ([1.9, 1.2] if must else [1.9]):
		for iz in range(10, N - 10, 2):
			for ix in range(10, N - 10, 2):
				var y := heights[iz * N + ix]
				if y < lo or y > 7.0:
					continue
				var p := Vector2(ix * STEP - HALF, iz * STEP - HALF)
				for turn in 4:
					var cost := 0.0
					for g in ground_:
						var q := p + Vector2(g.x, g.z).rotated(-turn * PI / 2)
						var h := heights[clampi(roundi((q.y + HALF) / STEP), 0, N - 1) * N + clampi(roundi((q.x + HALF) / STEP), 0, N - 1)]
						if h < 0.9:
							cost = 1e9
							break
						cost += absf(h - y) * 2.0 if g.y > 0.0 else maxf(y + Mine.ROOF - h, 0.0)
						if cost > best:
							break
					if cost >= best:
						continue
					var free := true
					for b in far_:
						var l: Vector2 = (b[0] - p).rotated(turn * PI / 2)
						if minf(Mine.gap(l.x, l.y), Vector2(maxf(absf(l.x) - 3.0, 0.0), maxf(absf(l.y - 3.0) - 3.0, 0.0)).length()) < b[1]:
							free = false
							break
					if free:
						best = cost
						mine = {"at": Vector3(p.x, y, p.y), "yaw": turn * PI / 2}
		if not mine.is_empty():
			break
	if mine.is_empty():
		return false
	var top: float = mine.at.y
	for iz in N:
		for ix in N:
			var q := in_mine_at(ix * STEP - HALF + mid.x, iz * STEP - HALF + mid.y)
			var i := iz * N + ix
			var flat := Vector2(maxf(absf(q.x) - 3.0, 0.0), maxf(absf(q.y - 3.0) - 3.0, 0.0)).length()
			var over: float = Mine.gap(q.x, q.y)
			if q.y < -0.5 or absf(q.x) > 3.0:   # der Hügel
				if over < 9.0:
					heights[i] = maxf(heights[i], lerpf(top + Mine.ROOF, heights[i], smoothstep(1.0, 9.0, over)))
			if q.y > -0.5 and flat < 6.0:         # der Vorplatz
				heights[i] = lerpf(top, heights[i], smoothstep(0.0, 6.0, flat))
	return true

## Lücke im Gelände für den Eingang, zwei Felder breit
func _gate(x: int, z: int) -> bool:
	if mine.is_empty():
		return false
	var q := in_mine_at((x + 0.5) * STEP - HALF + mid.x, (z + 0.5) * STEP - HALF + mid.y)
	return absf(q.x) < 2.0 and q.y < 0.0 and q.y > -2.0

func height(x: float, z: float) -> float:
	return ground(x, z) if pits.fine.is_empty() else ground(x, z) - pits.at(x - mid.x, z - mid.y)

## Höhe ohne die Löcher
func ground(x: float, z: float) -> float:
	if heights.is_empty():   # schläft noch: nur ungefähr, damit niemand hineinfährt
		return -7.0 if Vector2(x, z).distance_to(mid) > form.get("radius", 60.0) + 32.0 else 0.5
	var fx := clampf((x - mid.x + HALF) / STEP, 0, N - 1.001)
	var fz := clampf((z - mid.y + HALF) / STEP, 0, N - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	fx -= ix
	fz -= iz
	var a := heights[iz * N + ix]
	var b := heights[iz * N + ix + 1]
	var c := heights[(iz + 1) * N + ix]
	var d := heights[(iz + 1) * N + ix + 1]
	if fx + fz <= 1.0:
		return a + (b - a) * fx + (c - a) * fz
	return d + (c - d) * (1.0 - fx) + (b - d) * (1.0 - fz)

func at(x: float, z: float) -> Vector3:
	return Vector3(x, height(x, z), z)

func _ready() -> void:
	collision_layer = Catalog.L_TERRAIN
	collision_mask = 0
	position = Vector3(mid.x, 0, mid.y)

func _exit_tree() -> void:
	if task >= 0:
		WorkerThreadPool.wait_for_task_completion(task)
		task = -1

## Sofort fertig bauen, für die Heimatinsel
func build(visual: bool) -> void:
	parts = _net()
	finish(visual, false)
	if visual:
		decorate(false)

## Im Hintergrund rechnen. Danach holt Game mit finish() das Ergebnis ab.
func prepare(stock: bool) -> void:
	state = LOADING
	task = WorkerThreadPool.add_task(func():
		if heights.is_empty():
			generate(form.seed)
		parts = _net()
		if stock:
			found = Isles.stock(self))

func done() -> bool:
	if task < 0 or not WorkerThreadPool.is_task_completed(task):
		return false
	WorkerThreadPool.wait_for_task_completion(task)
	task = -1
	return true

func finish(visual: bool, native_navy := true) -> void:
	floors.clear()
	for f in parts[1]:
		var shape := CollisionShape3D.new()
		shape.shape = ConcavePolygonShape3D.new()
		shape.shape.set_faces(f)
		add_child(shape)
		floors.append(shape)
	state = AWAKE
	if form.has("navy"):
		NavyOutpost.build(self, visual, not native_navy)
	elif form.has("harbor"):
		PiratesHarbor.build(self,visual)
	if visual:
		soil = _show(parts[0])
		var todo := {}
		for key in pits.fine:
			todo[_chunk(key)] = true
		for c in todo:
			_patch(c)
		if far:
			far.visible = false
	parts = []

func sleep() -> void:
	if task >= 0:
		WorkerThreadPool.wait_for_task_completion(task)
		task = -1
	for c in get_children():
		if c != far:
			c.queue_free()
	plants.clear()
	parts = []
	soil = null
	skin = []
	nets.clear()
	floors.clear()
	patches.clear()
	turf.clear()
	late.clear()
	decorated = false
	_reefs.clear()
	state = ASLEEP
	if far:
		far.visible = true

func _color(p: Vector3, tint: FastNoiseLite, steep: float) -> Color:
	var t := tint.get_noise_2d(p.x, p.z) * 0.5 + 0.5
	var col: Color = LOOKS[look][0].lerp(LOOKS[look][1], t)
	col = col.lerp(Color(0.42, 0.39, 0.34), smoothstep(1.7, 2.6, steep))
	var c := (col * 1.35).srgb_to_linear()
	c.a = 1.0 - smoothstep(1.35, 2.1, p.y + t * 0.5 - 0.25)   # Anteil Sand, siehe GROUND
	return c

## Netz und Dreiecke für den Zusammenstoss
func _net() -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tint := FastNoiseLite.new()
	tint.seed = 9
	tint.frequency = 0.05
	for z in N:
		for x in N:
			var p := Vector3(x * STEP - HALF, heights[z * N + x], z * STEP - HALF)
			var steep := 0.0
			if x > 0 and z > 0 and x < N - 1 and z < N - 1:
				steep = (absf(heights[z * N + x + 1] - heights[z * N + x - 1]) + absf(heights[(z + 1) * N + x] - heights[(z - 1) * N + x])) / STEP
			st.set_color(_color(p, tint, steep))
			st.set_uv(Vector2(p.x, p.z) * 0.25)
			st.add_vertex(p)
	gates.clear()
	for z in N - 1:
		for x in N - 1:
			if _gate(x, z):
				gates.append(z * (N - 1) + x)
				continue
			for k in _corners(z * (N - 1) + x):
				st.add_index(k)
	st.generate_normals()
	st.generate_tangents()
	var arrays := st.commit_to_arrays()
	corners = arrays[Mesh.ARRAY_INDEX].duplicate()
	skin = _sorted(arrays)
	nets.clear()
	for key in pits.fine:
		nets[key] = pits.net(self, key, [] if Net.dedicated else skin)
		for i in 6:
			arrays[Mesh.ARRAY_INDEX][_slot(key) + i] = 0
	var faces := []
	for c in CHUNKS * CHUNKS:
		faces.append(_faces(c))
	return [arrays, faces]

## SurfaceTool legt die Ecken in eigener Reihenfolge ab. Hier stehen sie wieder wie in heights
func _sorted(arrays: Array) -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedFloat32Array()
	var c := PackedColorArray()
	v.resize(N * N)
	n.resize(N * N)
	t.resize(N * N * 4)
	c.resize(N * N)
	for i in arrays[Mesh.ARRAY_VERTEX].size():
		var p: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
		var k := roundi((p.z + HALF) / STEP) * N + roundi((p.x + HALF) / STEP)
		v[k] = p
		n[k] = arrays[Mesh.ARRAY_NORMAL][i]
		c[k] = arrays[Mesh.ARRAY_COLOR][i]
		t[k * 4 + 3] = arrays[Mesh.ARRAY_TANGENT][i * 4 + 3]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = v
	out[Mesh.ARRAY_NORMAL] = n
	out[Mesh.ARRAY_TANGENT] = t
	out[Mesh.ARRAY_COLOR] = c
	return out

const CHUNKS := (N - 1) / Pits.CHUNK

func _corners(key: int) -> Array:
	var i := key / (N - 1) * N + key % (N - 1)
	return [i, i + 1, i + N, i + 1, i + N + 1, i + N]

## Stelle eines Felds in der Liste der Ecken
func _slot(key: int) -> int:
	return (key - gates.filter(func(g): return g < key).size()) * 6

func _chunk(key: int) -> int:
	return key / (N - 1) / Pits.CHUNK * CHUNKS + key % (N - 1) / Pits.CHUNK

func _cells(chunk: int) -> Array:
	var out := []
	for z in Pits.CHUNK:
		for x in Pits.CHUNK:
			out.append((chunk / CHUNKS * Pits.CHUNK + z) * (N - 1) + chunk % CHUNKS * Pits.CHUNK + x)
	return out

## Dreiecke eines Stücks Gelände für den Zusammenstoß
func _faces(chunk: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for key in _cells(chunk):
		if nets.has(key):
			out.append_array(nets[key].faces)
		elif not key in gates:
			for k in _corners(key):
				out.append(skin[Mesh.ARRAY_VERTEX][k])
	return out

## Zeigt die feinen Netze eines Stücks als ein einziges
func _patch(chunk: int) -> void:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedFloat32Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var index := PackedInt32Array()
	for key in _cells(chunk):
		if nets.has(key):
			var e: Dictionary = nets[key]
			var from := v.size()
			for k in Pits.weave():
				index.append(from + k)
			v.append_array(e.v)
			n.append_array(e.n)
			t.append_array(e.t)
			c.append_array(e.c)
			uv.append_array(e.uv)
			uv2.append_array(e.uv2)
	if patches.has(chunk):
		patches[chunk].queue_free()
		patches.erase(chunk)
	if v.is_empty():
		return
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TANGENT] = t
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	a[Mesh.ARRAY_INDEX] = index
	patches[chunk] = _show(a)

## Ein Stich oder eine Schaufel Erde: neue Tiefen übernehmen und nur die betroffenen Stücke neu bauen
func carve(x: int, z: int, w: int, depths: PackedByteArray) -> void:
	var chunks := {}
	var had := pits.fine.duplicate()
	for key in pits.put(x, z, w, depths):
		if state != AWAKE or not (had.has(key) or pits.fine.has(key)):
			continue
		chunks[_chunk(key)] = true
		if pits.fine.has(key):
			nets[key] = pits.net(self, key, skin if soil else [])
		else:
			nets.erase(key)
		if soil and had.has(key) != pits.fine.has(key):
			var b := PackedByteArray()
			b.resize(12)
			if not pits.fine.has(key):
				for i in 6:
					b.encode_u16(i * 2, corners[_slot(key) + i])
			RenderingServer.mesh_surface_update_index_region(soil.mesh.get_rid(), 0, _slot(key) * 2, b)
	for c in chunks:
		floors[c].shape.set_faces(_faces(c))
		if soil:
			_patch(c)
	if soil:
		_mow(Vector2(x, z) * Pits.D - Vector2.ONE * HALF, Vector2(x + w, z + depths.size() / w) * Pits.D - Vector2.ONE * HALF)

## Wo jetzt ein Loch ist, wächst nichts mehr
func _mow(lo: Vector2, hi: Vector2) -> void:
	for i in range(plants.size() - 1, -1, -1):
		var o: Vector3 = plants[i][1]
		if o.x > lo.x and o.x < hi.x and o.z > lo.y and o.z < hi.y and pits.at(o.x, o.z) > 0.05:
			for mm in plants[i][2]:
				mm.set_instance_transform(plants[i][0], GONE)
			plants.remove_at(i)
	for tz in range(floori(lo.y / 12.0), floori(hi.y / 12.0) + 1):
		for tx in range(floori(lo.x / 12.0), floori(hi.x / 12.0) + 1):
			var e: Array = turf.get(Vector2i(tx, tz), [])
			for i in (e[1].size() if e else 0):
				var o: Vector2 = e[1][i]
				if o.x > lo.x and o.x < hi.x and o.y > lo.y and o.y < hi.y and pits.at(o.x, o.y) > 0.03:
					e[0].set_instance_transform(i, GONE)

const GONE := Transform3D(Vector3(0.0001, 0, 0), Vector3(0, 0.0001, 0), Vector3(0, 0, 0.0001), Vector3.ZERO)
var turf := {}   # Kachel → [MultiMesh, Orte der Halme]

## Gras kommt aus den Farben der Ecken. Wo Sand liegt, steht im Alphawert, dort zeigt sich die Sandtextur
## in zwei Drehungen übereinander, damit sich das Muster nicht sichtbar wiederholt.
const GROUND := """
shader_type spatial;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float soaked = 0.0;
uniform sampler2D lawn : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lawn_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 at;
void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float rough = texture(noise, UV).r;
	vec2 a = at.xz * 0.42;
	vec2 b = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * at.xz * 0.27 + 0.37;
	float m = smoothstep(0.35, 0.65, texture(noise, at.xz * 0.021).r);
	// Die Farbe der Ecken färbt die Rasentextur, das Rauschen macht hellere und dunklere Flecken
	vec3 g = mix(texture(lawn, a * 1.2).rgb, texture(lawn, b * 1.2).rgb, m);
	float light = dot(g, vec3(0.3, 0.6, 0.1)) / 0.145;
	float patch_ = texture(noise, at.xz * 0.037 + 0.2).r;
	vec3 grass = mix(COLOR.rgb * light * 0.5, g, 0.6) * mix(0.55, 1.1, rough * 0.4 + patch_ * 0.6);
	vec3 s = mix(texture(sand, a).rgb, texture(sand, b).rgb, m);
	float dune = texture(noise, at.xz * 0.05).r * 0.6 + texture(noise, at.xz * 0.23).r * 0.4;
	s *= vec3(0.80, 0.72, 0.58) * mix(0.72, 1.12, dune);
	float wet = 1.0 - smoothstep(-0.05, 0.24, at.y + (rough - 0.5) * 0.12);
	s = mix(s, s * vec3(0.52, 0.5, 0.5), wet);
	float edge = clamp(COLOR.a + (rough - 0.5) * 0.5 * (1.0 - abs(COLOR.a * 2.0 - 1.0)), 0.0, 1.0);
	edge = smoothstep(0.25, 0.75, edge);
	// Gegrabenes: UV2.x sagt, ob hier Erde offen liegt, UV2.y, wie tief
	// Am Rand des Lochs rundet die Grafikkarte zwischen den Ecken knapp unter null. pow() macht daraus einen ungültigen
	// Wert, und das Leuchten (glow) zieht ihn zu einem weißen Schein auseinander. Deshalb die Grenzen
	vec2 dug = clamp(UV2, 0.0, 1.0);
	float bare = smoothstep(0.12, 0.5, dug.x + (rough - 0.5) * 0.5 * (1.0 - dug.x));
	vec3 crumb = texture(sand, b * 3.1).rgb;
	float grain = dot(crumb, vec3(0.3, 0.6, 0.1)) * mix(1.3, 2.9, rough);
	vec3 soil = mix(vec3(0.115, 0.075, 0.047), vec3(0.185, 0.128, 0.082), clamp(dug.y + (patch_ - 0.5) * 0.6, 0.0, 1.0)) * grain;
	soil = mix(soil, s * vec3(0.60, 0.54, 0.48), edge) * mix(1.0, 0.34, pow(dug.y, 0.75));   // unten ist es dunkler
	ALBEDO = mix(mix(grass, s, edge), soil, bare) * mix(1.0, 0.7, soaked);
	vec3 n = mix(texture(sand_n, a).xyz, texture(sand_n, b).xyz, m);
	n = mix(mix(texture(lawn_n, a * 1.2).xyz, texture(lawn_n, b * 1.2).xyz, m), n, edge);
	NORMAL_MAP = mix(n, texture(sand_n, b * 3.1).xyz, bare);
	NORMAL_MAP_DEPTH = mix(0.9, 1.6, bare);
	ROUGHNESS = mix(1.0, 0.45, wet * edge);
	ROUGHNESS *= mix(1.0, 0.7, soaked);
	SPECULAR = mix(0.1, 0.4, max(wet * edge, soaked * 0.5));
}
"""
static var ground_mat: ShaderMaterial

func _show(arrays: Array) -> MeshInstance3D:
	if ground_mat == null:
		var nt := NoiseTexture2D.new()
		nt.seamless = true
		nt.width = 512
		nt.height = 512
		nt.generate_mipmaps = true
		var fn := FastNoiseLite.new()
		fn.frequency = 0.03
		fn.fractal_octaves = 5
		nt.noise = fn
		ground_mat = ShaderMaterial.new()
		ground_mat.shader = Shader.new()
		ground_mat.shader.code = CelLook.shader_code(GROUND)
		ground_mat.set_shader_parameter("noise", nt)
		ground_mat.set_shader_parameter("lawn", load("res://textures/ground_grass.jpg"))
		ground_mat.set_shader_parameter("lawn_n", load("res://textures/ground_grass_n.jpg"))
		ground_mat.set_shader_parameter("sand", load("res://textures/sand.jpg"))
		ground_mat.set_shader_parameter("sand_n", load("res://textures/sand_n.jpg"))
	if arrays[Mesh.ARRAY_TEX_UV2] == null:
		arrays = arrays.duplicate()
		var none := PackedVector2Array()
		none.resize(arrays[Mesh.ARRAY_VERTEX].size())
		arrays[Mesh.ARRAY_TEX_UV2] = none
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = ground_mat
	add_child(mi)
	return mi

## Grobe Insel für den Blick aus der Ferne, mit ein paar Palmen
func sketch() -> void:
	var f := _shaper(form.seed)
	var tint := FastNoiseLite.new()
	tint.seed = 9
	tint.frequency = 0.05
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const M := 21
	for z in M:
		for x in M:
			var p := Vector3((x - 10) * 9.0, 0, (z - 10) * 9.0)
			p.y = f.call(p.x, p.z)
			st.set_color(_color(p, tint, 0.0))
			st.set_uv(Vector2(p.x, p.z) * 0.25)
			st.add_vertex(p)
	for z in M - 1:
		for x in M - 1:
			var i := z * M + x
			for k in [i, i + 1, i + M, i + 1, i + M + 1, i + M]:
				st.add_index(k)
	st.generate_normals()
	st.generate_tangents()
	far = _show(st.commit_to_arrays())
	far.visible = state != AWAKE
	var src := Catalog.scene("palm")
	var palm: MeshInstance3D = src.find_children("*", "MeshInstance3D", true, false)[0]
	var rng := RandomNumberGenerator.new()
	rng.seed = form.seed
	var xf := []
	for i in 60:
		var q: Vector2 = Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * form.radius
		var h: float = f.call(q.x, q.y)
		if h > 0.9 and xf.size() < 24 * (Isles.KINDS[form.kind].palm if form.kind >= 0 else 1.0):
			xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.9, 1.2)), Vector3(q.x, h, q.y)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = palm.mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far.add_child(mi)
	src.free()

## Bewuchs, Korallen und Kleintiere, nur zur Zierde. calm: über mehrere Bilder verteilt, damit das Spiel nicht stockt
func decorate(calm: bool) -> void:
	if decorated:
		return
	decorated = true
	for f in [_cover, _flora, _reef, _shore_life]:
		await f.call(calm)
		if not decorated:
			return

var slice := 0

## Pause bis zum nächsten Bild, wenn die Zeit für dieses verbraucht ist. Nein: Die Insel ist inzwischen weg.
func _breathe(calm: bool) -> bool:
	if calm and Time.get_ticks_usec() - slice > 2500:
		await get_tree().process_frame
		slice = Time.get_ticks_usec()
	return decorated and is_inside_tree()

func _seed() -> int:
	return hash(heights)

const GRASS := """
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec3 tint = vec3(1.0);
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bend = max(VERTEX.y, 0.0);
	VERTEX.xz += vec2(sin(TIME * 1.6 + w.x * 0.7 + w.z * 0.4), cos(TIME * 1.3 + w.z * 0.6)) * bend * bend * 0.12;
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	vec4 c = texture(tex, UV);
	ALBEDO = c.rgb * COLOR.rgb * tint;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.3;
	ROUGHNESS = 1.0;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }   // Rückseiten so hell wie der Boden
}
"""

## Kurzer Bewuchs in Kacheln, nur zur Zierde. Das hohe Gras zum Ernten sind eigene Dinge.
func _cover(calm: bool) -> void:
	var src := Catalog.scene("grass")
	var mesh: Mesh = src.find_children("*", "MeshInstance3D", true, false)[0].mesh
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = CelLook.shader_code(GRASS)
	mat.set_shader_parameter("tex", mesh.surface_get_material(0).albedo_texture)
	src.free()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for tz in range(-7, 7):
		for tx in range(-7, 7):
			if not await _breathe(calm):
				return
			var xf := []
			for i in [24, 70, 130][Cfg.quality]:
				var x := (tx + rng.randf()) * 12.0
				var z := (tz + rng.randf()) * 12.0
				var y := _h(x, z)
				if (form.has("navy") and Vector2(x,z).length() < 33.0) or (form.has("harbor") and PiratesHarbor.clear_path(Vector2(x,z))) or y < 1.75 or at_mouth(x + mid.x, z + mid.y) or absf(_h(x + 1, z) - y) > 0.8 or absf(_h(x, z + 1) - y) > 0.8:
					continue
				var s := rng.randf_range(0.24, 0.42)
				xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * 1.5, s * 0.8, s * 1.5)), Vector3(x, y - 0.03, z)))
			if xf.is_empty():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = mesh
			mm.instance_count = xf.size()
			var spots := PackedVector2Array()
			for i in xf.size():
				var o: Vector3 = xf[i].origin
				spots.append(Vector2(o.x, o.z))
				mm.set_instance_transform(i, xf[i] if pits.at(o.x, o.z) <= 0.03 else GONE)
				mm.set_instance_color(i, (LOOKS[look][0].lerp(LOOKS[look][1], rng.randf()) * 1.75).srgb_to_linear())
			turf[Vector2i(tx, tz)] = [mm, spots]
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = [30.0, 45.0, 60.0][Cfg.quality]
			add_child(mi)

## Sträucher, Farne und Wildgras, nur zur Zierde. Sie stehen in Dickichten mit Lichtungen dazwischen und wachsen in
## Kacheln, jede ein einziger Zeichenaufruf je Sorte. Ferne Kacheln zeigen einfachere Sträucher.
## Wo etwas gebaut wird, verschwinden die Pflanzen.
var plants := []          # [Stelle in der Kachel, Ort, MultiMeshes]
const TILE := 12.0
var taken := {}           # Feld von 4 m → [Ort, Abstand]: Steinhaufen, Truhen und alles, was man sehen soll
const BUSH_LOD := [0.0, 20.0, 46.0]

const LEAVES := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
varying float hue;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bend = max(VERTEX.y - 0.6, 0.0);
	float gust = 0.6 + 0.4 * sin(TIME * 0.5 + w.x * 0.05);
	VERTEX.xz += vec2(sin(TIME * 1.3 + w.x * 0.8 + w.y), cos(TIME * 1.1 + w.z * 0.9 + w.y)) * bend * 0.028 * gust;
	VERTEX.y += sin(TIME * 2.3 + w.x * 3.0 + w.z * 2.0) * 0.015 * bend;
}
void fragment() {
	vec4 c = texture(tex, UV);
	ALBEDO = c.rgb * COLOR.rgb * 0.86;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.35;
	ROUGHNESS = 0.75;
	SPECULAR = 0.25;
	BACKLIGHT = c.rgb * COLOR.rgb * 0.35;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}
"""

func keep_free(at: Vector3, r: float) -> void:
	var c := Vector2i(floori(at.x / 4.0), floori(at.z / 4.0))
	if not taken.has(c):
		taken[c] = []
	taken[c].append([Vector2(at.x, at.z), r])

func _free(p: Vector2, wide: float) -> bool:
	p += mid
	var c := Vector2i((p / 4.0).floor())
	for x in range(-1, 2):
		for z in range(-1, 2):
			for e in taken.get(c + Vector2i(x, z), []):
				if e[0].distance_to(p) < e[1] + wide:
					return false
	return true

func _flora(calm: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed() + 1
	var wood := FastNoiseLite.new()   # wo es dicht wächst
	wood.seed = _seed() + 3
	wood.frequency = 0.035
	var q: int = Cfg.quality
	# Sorte, Versuche, kleinste und größte Größe, Farbe, Sichtweite, ab welcher Dichte
	for e in [["bush", [950, 1900, 2800][q], 0.32, 0.64, Vector3.ONE, [80.0, 120.0, 170.0][q], 0.43],
			["fern", [800, 1700, 2800][q], 0.7, 1.6, Vector3(0.36, 0.44, 0.24), [35.0, 50.0, 70.0][q], 0.25],
			["wildgrass", [400, 800, 1300][q], 0.55, 1.1, Vector3(0.42, 0.5, 0.27), [35.0, 50.0, 70.0][q], 0.0]]:
		var looks := []   # Netz je Entfernung
		var mats := []
		var src := Catalog.scene(e[0])
		for mi in src.find_children("*", "MeshInstance3D", true, false):
			if e[0] != "bush" and not looks.is_empty():
				break
			looks.append(mi.mesh)
		src.free()
		for i in looks[0].get_surface_count():
			var m := ShaderMaterial.new()
			m.shader = Shader.new()
			m.shader.code = CelLook.shader_code(LEAVES if e[0] == "bush" else GRASS)
			m.set_shader_parameter("tex", looks[0].surface_get_material(i).albedo_texture)
			if e[0] != "bush":
				m.set_shader_parameter("tint", e[4])
			mats.append(m)
		for k in looks.size():   # eigene Netze, damit das Material je Fläche gilt
			looks[k] = looks[k].duplicate()
			for i in mats.size():
				looks[k].surface_set_material(i, mats[i])
		var tiles := {}
		for n in roundi(e[1]*(1.75 if form.has("harbor") else (1.35 if form.has("navy") else 1.0))):
			if n % 40 == 0 and not await _breathe(calm):
				return
			var p := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 74.0
			var s := rng.randf_range(e[2], e[3])
			var turn := rng.randf() * TAU
			var pale := rng.randf()
			var y := _h(p.x, p.y)
			if y < (1.95 if e[0] == "bush" else 1.75) or absf(_h(p.x + 1, p.y) - y) > 0.95 or absf(_h(p.x, p.y + 1) - y) > 0.95:
				continue
			if at_mouth(p.x + mid.x, p.y + mid.y, 2.0 if e[0] == "bush" else 0.0):
				continue
			if wood.get_noise_2d(p.x, p.y) * 0.5 + 0.5 < e[6]:
				continue
			if (form.has("harbor") and PiratesHarbor.clear_path(p)) or not _free(p, 1.6 * s if e[0] == "bush" else 0.0):
				continue
			var t := Vector2i((p / TILE).floor())
			if not tiles.has(t):
				tiles[t] = []
			var tilt := Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, rng.randf_range(-0.09, 0.09))
			tiles[t].append([Transform3D(tilt.scaled(Vector3(s, s * rng.randf_range(0.85, 1.15), s)), Vector3(p.x, y - 0.06 * s - 0.03, p.y)), Color(0.82, 0.92, 0.72).lerp(Color(1.12, 1.05, 0.85), pale)])
		for t in tiles:
			if not await _breathe(calm):
				return
			var home := Vector3((t.x + 0.5) * TILE, 0, (t.y + 0.5) * TILE)
			home.y = _h(home.x, home.z)
			var made := []
			for k in looks.size():
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_colors = true
				mm.mesh = looks[k]
				mm.instance_count = tiles[t].size()
				for i in tiles[t].size():
					var o: Vector3 = tiles[t][i][0].origin
					mm.set_instance_transform(i, tiles[t][i][0].translated(-home) if pits.at(o.x, o.z) <= 0.05 else GONE)
					mm.set_instance_color(i, tiles[t][i][1])
				var mi := MultiMeshInstance3D.new()
				mi.multimesh = mm
				mi.position = home
				mi.visibility_range_begin = BUSH_LOD[k]
				mi.visibility_range_end = BUSH_LOD[k + 1] if k + 1 < looks.size() else e[5]
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if e[0] == "bush" and k <= q - 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(mi)
				made.append(mm)
			for i in tiles[t].size():
				plants.append([i, tiles[t][i][0].origin, made, 1.6 * tiles[t][i][0].basis.x.length() if e[0] == "bush" else 0.0])

func _h(x: float, z: float) -> float:
	return ground(x + mid.x, z + mid.y)   # Löcher zählen nicht, sonst wüchse nach jedem Stich alles woanders

## Macht einen Platz frei. Sträucher ragen über ihren Stamm hinaus und weichen deshalb etwas weiter.
func clear(at: Vector3, r: float) -> void:
	at -= position
	for i in range(plants.size() - 1, -1, -1):
		var p: Array = plants[i]
		if Vector2(p[1].x - at.x, p[1].z - at.z).length() < r + p[3]:
			for mm in p[2]:
				mm.set_instance_transform(p[0], GONE)
			plants.remove_at(i)

const SEAHORSE := """
shader_type spatial;
uniform sampler2D tex : source_color, filter_linear_mipmap;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float t = TIME * 0.8 + o.x * 3.0 + o.z;
	float tail = 1.0 - smoothstep(0.0, 0.25, VERTEX.y);
	VERTEX.z += sin(t * 1.7) * tail * 0.03;
	VERTEX += vec3(sin(t * 0.31) * 0.35, sin(t) * 0.12, cos(t * 0.23) * 0.35);
}
void fragment() {
	ALBEDO = texture(tex, UV).rgb;
	ROUGHNESS = 0.7;
}
"""

## Seesterne im flachen Wasser und am Strand, Seepferdchen über dem Grund
func _shore_life(calm: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed() + 2
	for e in [["starfish", 46, -1.0, 9.0], ["seahorse", 40, 8.0, 24.0]]:
		var src := Catalog.scene(e[0])
		var mesh: Mesh = src.find_children("*", "MeshInstance3D", true, false)[0].mesh
		src.free()
		var mat: ShaderMaterial = null
		if e[0] == "seahorse":
			mat = ShaderMaterial.new()
			mat.shader = Shader.new()
			mat.shader.code = CelLook.shader_code(SEAHORSE)
			mat.set_shader_parameter("tex", mesh.surface_get_material(0).albedo_texture)
		for i in e[1]:
			if not await _breathe(calm):
				return
			var a := rng.randf() * TAU
			var p := Vector2.from_angle(a) * (shore(a) + rng.randf_range(e[2], e[3]))
			var y := _h(p.x, p.y)
			var c := MeshInstance3D.new()
			c.mesh = mesh
			if mat:
				c.material_override = mat
				y += rng.randf_range(0.2, 0.7)
				c.extra_cull_margin = 0.6
			else:
				y -= 0.015
			c.transform = Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.2)), Vector3(p.x, y, p.y))
			c.visibility_range_end = [18.0, 28.0, 38.0][Cfg.quality]
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(c)

var _reefs: Array[Reef] = []

## Die großen Riffe rund um die wache Insel
func reefs() -> Array[Reef]:
	if _reefs.is_empty():
		_reefs = Reef.plan(self, _seed())
	return _reefs

## Korallen am Meeresgrund, nur zur Zierde: die großen Riffe und dazwischen kleine Gruppen, auf jedem Rechner gleich.
## Jede Art ist je Stück Meeresgrund ein einziger Zeichenaufruf, in der Ferne mit einfacheren Netzen.
func _reef(calm: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed()
	var beds := []   # je Riff: Art → Stellen
	for r in reefs():
		if not await _breathe(calm):
			return
		beds.append(r.grow(rng, Reef.DENSE[Cfg.quality]))
	var loose := {}
	for group in [18, 30, 40][Cfg.quality]:
		if not await _breathe(calm):
			return
		var a := rng.randf() * TAU
		var r := shore(a) + rng.randf_range(10.0, 32.0)
		var kinds := [Reef.KINDS[rng.randi() % Reef.KINDS.size()], Reef.KINDS[rng.randi() % Reef.KINDS.size()], "urchin" if rng.randf() < 0.2 else Reef.KINDS[rng.randi() % Reef.KINDS.size()]]
		for i in rng.randi_range(6, 13):
			var p := Vector2.from_angle(a) * r + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.3, 3.2)
			var y := _h(p.x, p.y)
			if absf(p.x) > 98.0 or absf(p.y) > 98.0 or y > -1.4:
				continue
			Reef._put(loose, kinds[rng.randi() % 3], Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * minf(rng.randf_range(0.6, 1.5), (-0.4 - y) / 1.6)), Vector3(p.x, y - 0.12, p.y)))
	beds.append(loose)
	var tiles := {}   # Art → Stück → Stellen
	for b in beds:
		for k in b:
			if not tiles.has(k):
				tiles[k] = {}
			for t in b[k]:
				Reef._put(tiles[k], "%d,%d" % [floori(t.origin.x / Reef.TILE), floori(t.origin.z / Reef.TILE)], t)
	for k in tiles:
		var src := Catalog.scene(k)
		var meshes := src.find_children("*", "MeshInstance3D", true, false).map(func(m): return m.mesh)
		src.free()
		for list in tiles[k].values():
			if not await _breathe(calm):
				return
			var home := Vector3.ZERO
			for t in list:
				home += t.origin / list.size()
			for mesh in meshes:
				for step in Reef.STEPS.size():   # je Entfernung ein einfacheres Netz
					var mm := MultiMesh.new()
					mm.transform_format = MultiMesh.TRANSFORM_3D
					mm.mesh = Reef.look(k, mesh, step)
					mm.instance_count = list.size()
					for i in list.size():
						mm.set_instance_transform(i, list[i].translated(-home))
					var mi := MultiMeshInstance3D.new()
					mi.multimesh = mm
					mi.position = home
					mi.visibility_range_begin = Reef.STEPS[step][0]
					mi.visibility_range_end = Reef.STEPS[step + 1][0] if step + 1 < Reef.STEPS.size() else [24.0, 34.0, 46.0][Cfg.quality]
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					if k == "powder_rock":
						mi.material_override = Reef.rock(mesh)
					add_child(mi)
