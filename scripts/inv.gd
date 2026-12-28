class_name Inv
extends RefCounted
## Inventar eines Spielers. Liegt auf dem Server, die Anzeige bekommt nur die Plätze.
## 0 bis 8 Schnellleiste, 9 bis 35 Rucksack, 36 bis 44 Handwerksfeld (3 x 3), 45 am Mauszeiger.

const BAR := 9
const PACK := 36
const GRID := 36
const HAND := 45
const SIZE := 46

var spill := []   # passte nirgends mehr hin, das Spiel legt es auf den Boden
var slots := []   # leer: null, sonst [Gegenstand, Anzahl]

func _init(from := []) -> void:
	slots.resize(SIZE)
	for i in mini(from.size(), SIZE):
		var s = from[i]
		if s is Array and s.size() == 2 and Catalog.ITEMS.has(s[0]) and int(s[1]) > 0:
			slots[i] = [s[0], int(s[1])]

static func limit(item: String) -> int:
	return Catalog.ITEMS[item].max

## Legt ab und gibt zurück, was nicht mehr passt.
func add(item: String, n: int) -> int:
	for fresh in [false, true]:
		for i in PACK:
			if n <= 0:
				return 0
			var s = slots[i]
			if not fresh and s != null and s[0] == item and s[1] < limit(item):
				var k := mini(n, limit(item) - s[1])
				s[1] += k
				n -= k
			elif fresh and s == null:
				var k := mini(n, limit(item))
				slots[i] = [item, k]
				n -= k
	return n

func count(item: String) -> int:
	var n := 0
	for i in PACK:
		if slots[i] != null and slots[i][0] == item:
			n += slots[i][1]
	return n

func has_all(cost: Dictionary) -> bool:
	for k in cost:
		if count(k) < cost[k]:
			return false
	return true

func take(item: String, n: int) -> void:
	for i in range(PACK - 1, -1, -1):
		if n <= 0:
			return
		if slots[i] != null and slots[i][0] == item:
			var k := mini(n, slots[i][1])
			n -= k
			use_slot(i, k)

func use_slot(i: int, n := 1) -> void:
	slots[i][1] -= n
	if slots[i][1] <= 0:
		slots[i] = null

func item_at(i: int) -> String:
	return slots[i][0] if i >= 0 and i < SIZE and slots[i] != null else ""

## Mausklick wie in Minecraft: links alles, rechts die Hälfte aufnehmen oder ein Stück ablegen.
func click(i: int, right: bool) -> void:
	if i < 0 or i >= HAND:
		return
	var s = slots[i]
	var h = slots[HAND]
	if h == null:
		if s == null:
			return
		var n: int = ceili(s[1] / 2.0) if right else s[1]
		slots[HAND] = [s[0], n]
		use_slot(i, n)
	elif s == null or s[0] == h[0]:
		var have: int = 0 if s == null else s[1]
		var n: int = mini(1 if right else h[1], limit(h[0]) - have)
		if n > 0:
			slots[i] = [h[0], have + n]
			use_slot(HAND, n)
	else:
		slots[i] = h
		slots[HAND] = s

## Umschalt und Klick: zwischen Schnellleiste, Rucksack und Handwerksfeld verschieben
func quick(i: int) -> void:
	if i < 0 or i >= HAND or slots[i] == null:
		return
	var s = slots[i]
	slots[i] = null
	var span := range(0, PACK) if i >= GRID else (range(BAR, PACK) if i < BAR else range(0, BAR))
	for fresh in [false, true]:
		for k in span:
			var t = slots[k]
			if not fresh and t != null and t[0] == s[0]:
				var n: int = mini(s[1], limit(s[0]) - t[1])
				t[1] += n
				s[1] -= n
			elif fresh and t == null and s[1] > 0:
				slots[k] = s
				return
			if s[1] <= 0:
				return
	slots[i] = s

func _pattern() -> Array:
	var rows := []
	for y in 3:
		var r := []
		for x in 3:
			r.append(item_at(GRID + y * 3 + x))
		rows.append(r)
	return trim(rows)

static func trim(rows: Array) -> Array:
	var x0 := 9
	var x1 := -1
	var y0 := 9
	var y1 := -1
	for y in rows.size():
		for x in rows[y].size():
			if rows[y][x] != "":
				x0 = mini(x0, x)
				x1 = maxi(x1, x)
				y0 = mini(y0, y)
				y1 = maxi(y1, y)
	var out := []
	for y in range(y0, y1 + 1):
		out.append(rows[y].slice(x0, x1 + 1))
	return out

static func _flat(rows: Array) -> Array:
	var out := []
	for r in rows:
		for v in r:
			if v != "":
				out.append(v)
	out.sort()
	return out

## Nummer des Rezepts, das im Handwerksfeld liegt, oder -1
func recipe() -> int:
	var i := _match()
	if i >= 0:
		for k in range(GRID, GRID + 9):
			if slots[k] != null and slots[k][1] < Catalog.RECIPES[i].get("each", 1):
				return -1
	return i

func _match() -> int:
	var p := _pattern()
	if p.is_empty():
		return -1
	for i in Catalog.RECIPES.size():
		var r: Dictionary = Catalog.RECIPES[i]
		if r.has("any"):
			if _flat(p) == _flat(r.grid):
				return i
			continue
		var want := trim(r.grid)
		var mirror := []
		for row in want:
			var m: Array = row.duplicate()
			m.reverse()
			mirror.append(m)
		if p == want or p == mirror:
			return i
	return -1

## Ergebnis an den Mauszeiger nehmen, mit all so oft wie möglich direkt in den Rucksack.
func craft(all: bool) -> int:
	var made := 0
	while true:
		var i := recipe()
		if i < 0:
			break
		var r: Dictionary = Catalog.RECIPES[i]
		if all:
			if not _fits(r.out, r.n):
				break
			add(r.out, r.n)
		else:
			var h = slots[HAND]
			if h != null and (h[0] != r.out or h[1] + r.n > limit(r.out)):
				# Am Mauszeiger hängt noch etwas, zum Beispiel die erste Spitzhacke: ab damit in den Rucksack
				if not _fits(h[0], h[1]):
					break
				add(h[0], h[1])
				h = null
			slots[HAND] = [r.out, r.n + (0 if h == null else h[1])]
		for k in range(GRID, GRID + 9):
			if slots[k] != null:
				use_slot(k, r.get("each", 1))
		made += r.n
		if not all:
			break
	return made

func _fits(item: String, n: int) -> bool:
	for i in PACK:
		if slots[i] == null:
			return true
		if slots[i][0] == item:
			n -= limit(item) - slots[i][1]
			if n <= 0:
				return true
	return false

## Rezeptbuch: Zutaten einmal ins Feld legen. Liegt das Rezept schon da, kommt eine Lage dazu.
func fill(i: int) -> bool:
	if i < 0 or i >= Catalog.RECIPES.size():
		return false
	if _match() != i:
		clear_grid()
	var r: Dictionary = Catalog.RECIPES[i]
	var each: int = r.get("each", 1)
	var need := {}
	for v in _flat(r.grid):
		need[v] = need.get(v, 0) + each
	if not has_all(need):
		return false
	var same := _match() == i
	var cells := []
	if same:
		for k in range(GRID, GRID + 9):
			if slots[k] != null:
				cells.append([k, slots[k][0]])
	else:
		for y in r.grid.size():
			for x in r.grid[y].size():
				if r.grid[y][x] != "":
					cells.append([GRID + y * 3 + x, r.grid[y][x]])
	for c in cells:
		if slots[c[0]] != null and slots[c[0]][1] + each > limit(c[1]):
			return false
	for c in cells:
		take(c[1], each)
		slots[c[0]] = [c[1], each + (0 if slots[c[0]] == null else slots[c[0]][1])]
	return true

## Was für ein Rezept noch fehlt, mit Anzahl
func missing(i: int) -> Dictionary:
	var r: Dictionary = Catalog.RECIPES[i]
	var out := {}
	for v in _flat(r.grid):
		out[v] = out.get(v, 0) + r.get("each", 1)
	for v in out.keys():
		out[v] -= count(v)
		if out[v] <= 0:
			out.erase(v)
	return out

func clear_grid() -> void:
	_put_back(range(GRID, GRID + 9))

## Beim Schliessen wandert alles zurück.
func close() -> void:
	_put_back(range(GRID, SIZE))

func _put_back(list: Array) -> void:
	for i in list:
		if slots[i] != null:
			var s = slots[i]
			slots[i] = null
			var n := add(s[0], s[1])
			if n > 0:
				spill.append([s[0], n])
