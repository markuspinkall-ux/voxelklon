class_name Crate
## Die Holzkiste zum Selberbauen. An Land ist sie ein eigenes Ding, data sind ihre Fächer.
## Unter Deck gehört sie zum Schiff: data.boxes enthält [Nummer, Ort im Schiff, Richtung, Fächer] und geht mit ihm unter.

const SLOTS := 18
const ABOARD := 8                              # so viele passen höchstens unter Deck
const SIZE := Vector3(1.0, 0.52, 0.55)
const REACH := 1.7

## Verschiebt etwas zwischen Rucksack und Kiste. "swap" tauscht mit dem Mauszeiger, "out" holt einen Stapel
## in den Rucksack, "in" legt einen hinein. Liefert false, wenn sich nichts ändert.
static func move(inv: Inv, store: Array, op: String, i: int) -> bool:
	match op:
		"swap":
			if i < 0 or i >= store.size():
				return false
			var h = inv.slots[Inv.HAND]
			if h != null and store[i] != null and h[0] == store[i][0]:
				var n: int = mini(h[1], Inv.limit(h[0]) - store[i][1])
				store[i][1] += n
				inv.use_slot(Inv.HAND, n)
			else:
				inv.slots[Inv.HAND] = store[i]
				store[i] = h
		"out":
			if i < 0 or i >= store.size() or store[i] == null:
				return false
			var rest: int = inv.add(store[i][0], store[i][1])
			store[i] = [store[i][0], rest] if rest > 0 else null
		"in":
			if i < 0 or i >= Inv.PACK or inv.slots[i] == null:
				return false
			var item: String = inv.slots[i][0]
			var left := put(store, item, inv.slots[i][1])
			if left == inv.slots[i][1]:
				return false
			inv.use_slot(i, inv.slots[i][1] - left)
		_:
			return false
	return true

## Legt etwas in die Kiste und gibt zurück, was nicht mehr passt
static func put(store: Array, item: String, n: int) -> int:
	for fresh in [false, true]:
		for k in store.size():
			if n > 0 and ((fresh and store[k] == null) or (not fresh and store[k] != null and store[k][0] == item)):
				var had: int = 0 if fresh else store[k][1]
				var more := mini(n, Inv.limit(item) - had)
				if more > 0:
					store[k] = [item, had + more]
					n -= more
	return n

static func empty(store) -> bool:
	return not store is Array or store.all(func(s): return s == null)

static func find(ship: Thing, nr: int) -> int:
	var list: Array = ship.data.get("boxes", [])
	for i in list.size():
		if list[i][0] == nr:
			return i
	return -1

## Die Kiste unter Deck, vor der man steht und auf die man schaut, sonst 0. way: Blickrichtung im Schiff
static func facing(ship: Thing, deck: Vector3, way: Vector3) -> int:
	if deck.y > 3.0:
		return 0
	var best := 0
	var most := 0.72
	for b in ship.data.get("boxes", []):
		var d := Vector2(b[1].x - deck.x, b[1].z - deck.z)
		if d.length() > REACH:
			continue
		var fit := 1.0 if d.length() < 0.5 else d.normalized().dot(Vector2(way.x, way.z).normalized())
		if fit > most:
			most = fit
			best = b[0]
	return best

## Warum die Kiste hier nicht stehen kann, sonst "". at: Ort im Schiff
static func room(ship: Thing, at: Vector3, yaw: float) -> String:
	if ship.data.get("boxes", []).size() >= ABOARD:
		return "Unter Deck ist kein Platz für noch eine Kiste."
	var half := box(yaw) / 2.0
	var a := Rect2(at.x - half.x, at.z - half.z, half.x * 2.0, half.z * 2.0)
	for z in [a.position.y, a.end.y]:
		var wide := _wide(z)
		if a.position.x < -wide or a.end.x > wide:
			return "Hier ist die Bordwand im Weg."
	var h := ShipDeck.HATCH
	var solid := [Rect2(-0.75, h.position.y - 0.1, 1.5, h.size.y + 1.0), Rect2(-0.4, -1.35, 0.8, 0.8), _spot(ShipDeck.STORE, 0.6, 0.55), _spot(ShipDeck.BENCH, 0.8, 0.55)]
	for g in ShipDeck.GUNS:
		solid.append(_spot(g, 1.0, 0.5))
	for b in ship.data.get("boxes", []):
		var s := box(b[2]) / 2.0
		solid.append(_spot(b[1], s.x, s.z))
	return "Hier steht schon etwas." if solid.any(func(r): return r.intersects(a)) else ""

static func _spot(p: Vector3, x: float, z: float) -> Rect2:
	return Rect2(p.x - x, p.z - z, x * 2.0, z * 2.0)

## Größe der Kiste im Schiff, sie steht immer längs oder quer
static func box(yaw: float) -> Vector3:
	return Vector3(SIZE.z, SIZE.y, SIZE.x) if absf(sin(yaw)) > 0.7 else SIZE

static func _wide(z: float) -> float:
	var l := ShipDeck.BILGE
	if z > l[0][0] or z < l[-1][0]:
		return 0.0
	for i in l.size() - 1:
		if z >= l[i + 1][0]:
			return lerpf(l[i + 1][1], l[i][1], (z - l[i + 1][0]) / (l[i][0] - l[i + 1][0]))
	return 0.0

# --- Risse ---------------------------------------------------------------------------

const CRACKS := """
shader_type spatial;
render_mode depth_draw_never, shadows_disabled;
uniform sampler2D cells : filter_linear_mipmap, repeat_enable;
uniform float worn = 0.0;
varying vec3 at;
varying vec3 dir;
void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	dir = abs(normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz));
}
void fragment() {
	vec2 uv = dir.y > dir.x && dir.y > dir.z ? at.xz : (dir.x > dir.z ? at.zy : at.xy);
	float wide = 0.12 + worn * 0.16;
	float line = 1.0 - smoothstep(wide * 0.45, wide, texture(cells, uv * 0.42).r);
	float where = smoothstep(0.75 - worn, 1.0 - worn, texture(cells, uv * 0.09 + 0.3).r);
	ALBEDO = vec3(0.035, 0.025, 0.02);
	ROUGHNESS = 1.0;
	ALPHA = line * where * 0.92;
}
"""
static var cells: NoiseTexture2D

## Material für die Risse. worn: Anteil der Schläge, die es schon abbekommen hat
static func cracks(worn: float) -> ShaderMaterial:
	if cells == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_CELLULAR
		n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		n.frequency = 0.02
		n.domain_warp_enabled = true
		n.domain_warp_fractal_type = FastNoiseLite.DOMAIN_WARP_FRACTAL_NONE
		n.domain_warp_amplitude = 18.0
		n.domain_warp_frequency = 0.03
		cells = NoiseTexture2D.new()
		cells.width = 512
		cells.height = 512
		cells.seamless = true
		cells.generate_mipmaps = true
		cells.noise = n
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = CRACKS
	m.set_shader_parameter("cells", cells)
	m.set_shader_parameter("worn", worn)
	return m
