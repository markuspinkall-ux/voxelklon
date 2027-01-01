class_name Isles
## Die Welt rund um die Heimatinsel: Lage, Form, Name und Fundstücke der unbewohnten Inseln.
## Alles folgt aus einer Zahl, die im Spielstand steht. So kennt jeder Rechner dieselbe Karte.

const COUNT := 30
const WIDE := 2.0       # so viel weiter als bis 0.3.1 liegt alles auseinander, siehe Game._widen
const GAP := 270.0 * WIDE     # Abstand der Mittelpunkte, mindestens
const EDGE := 1500.0 * WIDE   # weiter hinaus fährt kein Schiff
const WAKE := 200.0     # so nah an der Mitte erwacht eine Insel
const DOZE := 260.0     # und so weit weg schläft sie wieder ein

const HOMES := 7        # weitere Heimatinseln für Bündnisse, neben der Insel in der Mitte
const HARBOR := 1
const HARBOR_GAP := 310.0 # the central safe harbor occupies an intentional smaller gap
const NAVY := 2         # neue Marineinseln, nach sämtlichen bestehenden Inseln
const HOME_NAMES := ["Strandgut", "Treibholz", "Nordstern", "Kompassrose", "Salzkrone", "Laternenfels", "Südwind"]

const NAMES := ["Möweninsel", "Schädelbucht", "Rumfass", "Krabbennest", "Einaugeninsel", "Papageienfels", "Galgenhügel", "Perlenriff", "Alte Kanone",
	"Haifischzahn", "Bambuswald", "Kokosgrund", "Goldsand", "Sturmkap", "Nebelinsel", "Schildkrötenrücken", "Teufelsdaumen", "Meuterers Rast",
	"Korsarenruh", "Seemannsgrab", "Flaschenpost", "Drei Palmen", "Windflüchter", "Ankerplatz", "Schatzinsel", "Smaragdinsel", "Klabauterfels",
	"Letzte Hoffnung", "Walbucht", "Morgenrot"]

## Landschaften: Radius von und bis, Hügel, Farben (Terrain.LOOKS), Häufigkeit der Dinge
const KINDS := [
	{"r": [44.0, 60.0], "tall": 10.0, "look": 0, "palm": 1.4, "bamboo": 1.0, "pile": 0.6, "tuft": 1.0},   # Palmenwald
	{"r": [36.0, 54.0], "tall": 21.0, "look": 2, "palm": 0.35, "bamboo": 0.4, "pile": 3.0, "tuft": 0.5},  # Felsen
	{"r": [38.0, 56.0], "tall": 9.0, "look": 1, "palm": 0.5, "bamboo": 3.2, "pile": 0.7, "tuft": 0.9},    # Bambus
	{"r": [24.0, 32.0], "tall": 3.0, "look": 1, "palm": 0.9, "bamboo": 0.0, "pile": 0.4, "tuft": 0.4},    # Sandbank
	{"r": [42.0, 58.0], "tall": 8.0, "look": 3, "palm": 0.5, "bamboo": 0.7, "pile": 0.8, "tuft": 2.0},    # Grasland
]

static func plan(world: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = world
	var out := []
	var names := NAMES.duplicate()
	var spots: Array[Vector2] = [Vector2.ZERO]
	# Gerechnet wird mit den alten Maßen, damit jede Welt ihre Anordnung behält
	var gap := GAP / WIDE
	var edge := EDGE / WIDE
	var reach := gap + 20.0
	while out.size() < COUNT:
		reach = minf(reach + 1.2, edge - 160.0)   # erst die Nachbarn, dann immer weiter draussen
		var p := Vector2(rng.randf_range(-reach, reach), rng.randf_range(-reach, reach))
		if p.length() > reach or spots.any(func(q): return q.distance_to(p) < gap):
			continue
		spots.append(p)
		var nr := out.size()
		var k: Dictionary = KINDS[(nr + int(rng.randi() % 2)) % KINDS.size()]
		out.append({"nr": nr + 1, "mid": p.round() * WIDE, "seed": int(rng.randi() % 1000000), "name": names.pop_at(rng.randi() % names.size()),
			"radius": rng.randf_range(k.r[0], k.r[1]), "tall": k.tall, "look": k.look, "kind": KINDS.find(k)})
	# Die Heimatinseln kommen zuletzt, damit in älteren Spielständen alle anderen an ihrem Platz bleiben
	var homes: Array[Vector2] = [Vector2.ZERO]
	var apart := 640.0
	while homes.size() <= HOMES:
		apart = maxf(apart - 0.1, gap)
		var p := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * (edge - 160.0)
		if spots.any(func(q): return q.distance_to(p) < gap) or homes.any(func(q): return q.distance_to(p) < apart):
			continue
		spots.append(p)
		homes.append(p)
		out.append({"nr": out.size() + 1, "mid": p.round() * WIDE, "seed": int(rng.randi() % 1000000), "name": HOME_NAMES[homes.size() - 2],
			"radius": rng.randf_range(58.0, 63.0), "tall": rng.randf_range(9.0, 13.0), "look": int(rng.randi() % 2), "kind": -1})
	# Append without changing any existing island ID or position in old saves.
	for n in NAVY:
		var best := Vector2.ZERO
		var distance := -1.0
		for i in 720:
			var candidate := Vector2.from_angle(i * TAU / 720.0) * (edge - 95.0)
			var nearest := INF
			for q in spots:
				nearest = minf(nearest, q.distance_squared_to(candidate))
			if nearest > distance:
				distance = nearest
				best = candidate
		spots.append(best)
		out.append({"nr": out.size()+1, "mid": best.round()*WIDE, "seed": int(rng.randi()%1000000),
			"name": ["Fort Crown", "Port Royal Navy"][n], "radius": 72.0, "tall": 8.0, "look": 3, "kind": 4, "navy": n})
	# Neutral harbor near the geographical center; no existing island is moved.
	var harbor := Vector2.ZERO
	var chosen := false
	var best_clearance := -1.0
	for radius in range(170,501,5):
		for step in 180:
			var candidate := Vector2.from_angle(step*TAU/180.0)*float(radius)
			var clearance := INF
			for q in spots:
				clearance = minf(clearance, q.round().distance_to(candidate.round())*WIDE)
			if clearance > best_clearance:
				best_clearance = clearance
				harbor = candidate
			if clearance >= HARBOR_GAP:
				harbor=candidate
				chosen=true
				break
		if chosen:break
	out.append({"nr":out.size()+1,"mid":harbor.round()*WIDE,"seed":world%999983+71,"name":"Pirates Bar","radius":58.0,"tall":7.0,"look":3,"kind":4,"harbor":true})
	return out

## Strand, an dem ein Bündnis aufwacht
static func beach(t: Terrain) -> Vector3:
	return t.coast_at(float(t.form.seed % 628) / 100.0, -7.0)

## Freie Plätze auf einer Insel, in Weltkoordinaten: [Art, Ort, Drehung]
static func spread(t: Terrain, rng: RandomNumberGenerator, taken: Array, type: String, count: int, lo: float, hi: float, gap: float, reach := 74.0) -> Array:
	var out := []
	var tries := 0
	while count > 0 and tries < 6000:
		tries += 1
		var p := t.mid + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * reach
		var at := t.at(p.x, p.y)
		if at.y < lo or at.y > hi or absf(t.height(p.x + 1, p.y) - at.y) > 0.75 or absf(t.height(p.x, p.y + 1) - at.y) > 0.75 or t.at_mouth(p.x, p.y):
			continue
		if type == "spring" and tries < 4000 and t.slope(p.x, p.y, 2.6) > 0.3:
			continue   # das Becken braucht ebenen Boden
		var free := true
		for q in taken:
			if Vector2(q.x - at.x, q.z - at.z).length_squared() < gap * gap:
				free = false
				break
		if not free:
			continue
		taken.append(at)
		out.append([type, at, rng.randf() * TAU])
		count -= 1
	return out

## One permanent ruin on unprotected islands. Its footprint must be dry,
## sufficiently level, and clear of all saved construction and mine entrances.
static func ruin(t: Terrain, occupied: Array) -> Array:
	if t.form.has("harbor"):return []
	var rand:=RandomNumberGenerator.new()
	rand.seed=int(t.form.get("seed",7))+74051
	for attempt in 5000:
		var q:=t.mid+Vector2.from_angle(rand.randf()*TAU)*sqrt(rand.randf())*float(t.form.get("radius",64.0))
		var at:=t.at(q.x,q.y)
		if at.y<.85 or t.at_mouth(q.x,q.y):continue
		if occupied.any(func(p):return Vector2(p.x-at.x,p.z-at.z).length()<7.5):continue
		var flat:=true
		for x in [-3.3,0.0,3.3]:
			for z in [-3.3,0.0,3.3]:
				var h:=t.height(q.x+x,q.y+z)
				if absf(h-at.y)>.85 or h<.45 or t.at_mouth(q.x+x,q.y+z):flat=false
		if flat:return ["abandoned_house",at,0.0]
	return []

static func reserve_ruin(t: Terrain, taken: Array, out: Array) -> void:
	var record:=ruin(t,taken+out.map(func(o):return o[1]))
	if record.is_empty():return
	out.append(record)
	for x in [-3.0,0.0,3.0]:
		for z in [-3.0,0.0,3.0]:
			taken.append(record[1]+Vector3(x,0,z))

## Ein Skelett je Insel: im Sand oder sitzend an einer Palme. others: [Art, Ort] von allem, was dort schon steht.
static func bones(t: Terrain, rng: RandomNumberGenerator, others: Array) -> Array:
	var reach: float = t.form.get("radius", 64.0) + 12.0
	var sitting := rng.randf() < 0.5
	for how in [sitting, not sitting]:
		var palms := others.filter(func(o): return o[0] == "palm")
		for tries in 600:
			var yaw := rng.randf() * TAU
			var ahead := Vector3.BACK.rotated(Vector3.UP, yaw)
			var p := t.mid + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * reach
			var tree := Vector3.INF
			if how:
				if palms.is_empty():
					break
				tree = palms[rng.randi() % palms.size()][1]
				p = Vector2(tree.x + ahead.x * 0.56, tree.z + ahead.z * 0.56)
			var at := t.at(p.x, p.y)
			if at.y < 0.8 or at.y > (30.0 if how else 1.5) or t.slope(p.x, p.y, 1.0) > (0.16 if how else 0.3) or t.at_mouth(p.x, p.y):
				continue
			var mid := at + ahead * (0.4 if how else 0.0)
			if others.all(func(o): return o[1] == tree or Vector2(o[1].x - mid.x, o[1].z - mid.z).length() > (4.5 if o[0].begins_with("h_") else 1.0 if o[0] in ["tuft", "p_stone", "p_wood", "p_coconut"] else 2.2)):
				return [["bones_tree" if how else "bones", at, yaw]]
	return []

## Der Stollen und das Schwarzpulver darin
static func mine(t: Terrain) -> Array:
	if t.mine.is_empty():
		return []
	var out := [["mine", t.mine_spot(Vector3.ZERO), t.mine.yaw]]
	for o in Mine.ORE:
		out.append(["powder", t.mine_spot(o[0]), o[1]])
	return out + kegs(t)

## Fässer und Kiste vor dem Stollen
static func kegs(t: Terrain) -> Array:
	return [] if t.mine.is_empty() else Mine.KEGS.map(func(e):
		var p := t.mine_spot(e[1])
		return [e[0], Vector3(p.x, t.height(p.x, p.z), p.z), t.mine.yaw + e[2]])

## Was auf einer unbewohnten Insel steht und liegt, wenn zum ersten Mal jemand kommt
static func stock(t: Terrain) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = t.form.seed + 7
	if t.form.kind < 0:
		return _home(t, rng)
	var k: Dictionary = KINDS[t.form.kind]
	var size: float = pow(t.form.radius / 60.0, 2.0)
	var taken := NavyOutpost.reserved(t) if t.form.has("navy") else []
	if t.form.has("harbor"):
		for x in range(-65,66,2):
			for z in range(-65,66,2):
				if PiratesHarbor.clear_path(Vector2(x,z)):
					taken.append(t.at(t.mid.x+x,t.mid.y+z))
		var trees := spread(t,rng,taken,"palm",110,1.0,20.0,3.8,t.form.radius+2.0)
		trees.append_array(spread(t,rng,taken,"bamboo",55,1.5,20.0,2.8,t.form.radius))
		trees.append_array(spread(t,rng,taken,"tuft",65,1.6,20.0,1.8,t.form.radius))
		return trees
	var out := mine(t)
	reserve_ruin(t,taken,out)
	var put := func(type: String, count: float, lo: float, hi: float, gap: float) -> void:
		out.append_array(spread(t, rng, taken, type, roundi(count), lo, hi, gap, t.form.radius + 14.0))
	if t.form.radius > 40.0:
		put.call("spring", 1, 1.9, 8.0, 5.0)
	if t.form.has("navy"):
		out.append_array(NavyOutpost.loot_spots(t))
	else:
		put.call("chest", 3 if t.form.kind == 3 else rng.randi_range(1, 3), 1.1, 30.0, 9.0)
	var greenery := 1.9 if t.form.has("navy") else 1.0
	if t.form.has("navy"):
		out.append_array(NavyOutpost.gardens(t))
	put.call("palm", (26 * size * k.palm + 3)*greenery, 0.9, 1.7, 4.5)
	put.call("palm", 34 * size * k.palm * greenery, 1.7, 30.0, 4.5)
	put.call("bamboo", 20 * size * k.bamboo * greenery, 1.5, 30.0, 3.4)
	put.call("pile", 12 * size * k.pile + 1, 1.0, 30.0, 5.0)
	put.call("ore_pile", (5 if t.form.kind == 1 else 3) * size, 1.4, 30.0, 5.0)
	put.call("tuft", 60 * size * k.tuft * (1.4 if t.form.has("navy") else 1.0), 1.6, 30.0, 2.4)
	put.call("p_stone", 20 * size, 0.5, 30.0, 2.4)
	put.call("p_wood", 14 * size, 0.3, 1.2, 2.6)
	put.call("p_coconut", 12 * size * k.palm, 0.5, 5.0, 2.4)
	put.call(["barrel", "crate", "anchor"][rng.randi() % 3], rng.randi_range(1, 3), 0.4, 1.4, 3.0)
	return out if t.form.has("navy") else out + bones(t, rng, out)

## Heimatinsel: Angeschwemmtes am Strand und so viel von allem wie auf der Insel in der Mitte
static func _home(t: Terrain, rng: RandomNumberGenerator, camp_ := Vector3.INF) -> Array:
	var camp := camp_ if camp_.is_finite() else beach(t)
	var a := t.angle_of(camp)
	var taken := [camp]
	var out := mine(t)
	for e in [["barrel", -0.09, 4.0], ["barrel", -0.13, 6.5], ["crate", 0.08, 5.0], ["crate", 0.11, 7.5], ["anchor", 0.16, 2.5], ["p_wood", 0.05, 9.0], ["p_wood", -0.05, 9.5], ["p_pitcher", 0.03, 5.0]]:
		var p := t.coast_at(a + e[1], -e[2])
		taken.append(p)
		out.append([e[0], p, rng.randf() * TAU])
	reserve_ruin(t,taken,out)
	for e in [["spring", 1, 2.4, 6.0, 6.0], ["chest", Catalog.CHESTS, 1.4, 30.0, 14.0], ["palm", 34, 0.9, 1.7, 4.5], ["palm", 46, 1.7, 30.0, 4.5], ["bamboo", 26, 1.5, 30.0, 4.0], ["pile", 14, 1.0, 30.0, 6.0],
			["ore_pile", Catalog.ORES, 1.4, 30.0, 6.0], ["tuft", 80, 1.7, 30.0, 2.4], ["p_stone", 40, 0.5, 30.0, 2.4], ["p_wood", 22, 0.3, 1.2, 2.6], ["p_coconut", 16, 0.5, 5.0, 2.4]]:
		out.append_array(spread(t, rng, taken, e[0], e[1], e[2], e[3], e[4]))
	return out + bones(t, rng, out + [["camp", camp]])
