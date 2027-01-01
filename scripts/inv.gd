class_name Inv
extends RefCounted
## Inventar eines Spielers. Liegt auf dem Server, die Anzeige bekommt nur die Plätze.
## 0 bis 8 Schnellleiste, 9 bis 35 Rucksack, 36 am Mauszeiger.

const BAR := 9
const PACK := 36
const HAND := 36
const EQUIP := 37
const GEAR_COUNT := 4
const BACKPACK := 41
const EXTRA := 42
const EXTRA_COUNT := 10
const SIZE := EXTRA + EXTRA_COUNT
const WEAPONS := ["pistol","saber","spear","harpoon","crystal_sword"]
const TOOLS := ["pick","shovel","grapple","spyglass","bucket","bucket_full","bucket_salt"]
const EQUIP_NAMES := ["Waffe 1","Waffe 2","Werkzeug 1","Werkzeug 2"]

static func gear_slot(i: int) -> bool:
	return i >= EQUIP and i < BACKPACK

static func selectable(i: int) -> bool:
	return (i >= 0 and i < BAR) or gear_slot(i)

static func accepts(i: int,item: String) -> bool:
	return item != "gold" and (item == "leather_backpack" if i == BACKPACK else (not gear_slot(i) or item in (WEAPONS if i<EQUIP+2 else TOOLS)))

func has_backpack() -> bool:
	return slots.size() > BACKPACK and slots[BACKPACK] != null and slots[BACKPACK][0] == "leather_backpack"

func storage_slots() -> Array:
	return range(PACK) + (range(EXTRA, SIZE) if has_backpack() else [])

func storage_slot(i: int) -> bool:
	return (i >= 0 and i < PACK) or (i >= EXTRA and i < SIZE and has_backpack())

func available(i: int) -> bool:
	return i >= 0 and i < SIZE and (i < EXTRA or has_backpack())

func extra_occupied() -> bool:
	return range(EXTRA, SIZE).any(func(i): return slots[i] != null)

func carried_slots() -> Array:
	return storage_slots() + range(EQUIP, BACKPACK + 1)
const VESSELS := ["bucket", "pitcher"]

var spill := []   # passte nirgends mehr hin, das Spiel legt es auf den Boden
var gold: int = 0  # persönliches Münzkonto, niemals ein Inventarplatz
var slots := []   # leer: null, sonst [Gegenstand, Anzahl]

func _init(from := [], equipment := false) -> void:
	slots.resize(SIZE)
	if equipment and from.size() > BACKPACK and from[BACKPACK] is Array and from[BACKPACK].size() == 2 and from[BACKPACK][0] == "leather_backpack" and int(from[BACKPACK][1]) == 1:
		slots[BACKPACK] = from[BACKPACK].duplicate()
	var leftovers:=[]
	for i in from.size():
		if i == BACKPACK and has_backpack():
			continue
		var s = from[i]
		if s is Array and s.size() == 2 and Catalog.ITEMS.has(s[0]) and int(s[1]) > 0:
			if s[0] == "gold":
				gold += int(s[1])
			elif i < PACK or (equipment and storage_slot(i)) or (equipment and gear_slot(i) and accepts(i,s[0]) and int(s[1])==1):
				slots[i] = [s[0], int(s[1])]
			else:   # hing am Mauszeiger oder lag bis 0.2.3 im Handwerksfeld
				leftovers.append([s[0],int(s[1])])
	for e in leftovers:
		_stow(e[0],e[1])

static func limit(item: String) -> int:
	return Catalog.ITEMS[item].max

## Legt ab und gibt zurück, was nicht mehr passt.
func add(item: String, n: int) -> int:
	if item == "gold":
		gold += maxi(n, 0)
		return 0
	for fresh in [false, true]:
		for i in storage_slots():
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
	if item == "gold":
		return gold
	var n := 0
	for i in carried_slots():
		if slots[i] != null and slots[i][0] == item:
			n += slots[i][1]
	return n

## Auch am Mauszeiger
func owns(item: String) -> bool:
	return slots.any(func(s): return s != null and s[0] == item)

## Für Handwerk sind Süß- und Salzwasser gleichwertig, beim Trinken nicht.
func material_count(item: String) -> int:
	return count(item) + (count("bucket_salt") if item == "bucket_full" else 0)

func has_all(cost: Dictionary) -> bool:
	for k in cost:
		if material_count(k) < cost[k]:
			return false
	return true

func take(item: String, n: int) -> void:
	if item == "gold":
		gold = maxi(0, gold - maxi(n, 0))
		return
	var order := storage_slots()
	order.reverse()
	for i in order + range(BACKPACK-1,EQUIP-1,-1):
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
	return slots[i][0] if available(i) and slots[i] != null else ""

## Platz eines leeren Eimers oder Krugs: zuerst der in der Hand, dann irgendeiner im Rucksack. -1: keiner da
func empty_vessel(sel: int) -> int:
	if item_at(sel) in VESSELS:
		return sel
	for v in VESSELS:
		for i in carried_slots():
			if item_at(i) == v:
				return i
	return -1

## Mausklick auf einen Platz: links alles, rechts die Hälfte aufnehmen oder ein Stück ablegen.
func click(i: int, right: bool) -> void:
	if not available(i) or i==HAND or (i==BACKPACK and extra_occupied()):
		return
	var s = slots[i]
	var h = slots[HAND]
	if h!=null and not accepts(i,h[0]):
		return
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

## Umschalt und Klick: zwischen Schnellleiste und Rucksack verschieben
func quick(i: int) -> void:
	if not storage_slot(i) or slots[i] == null:
		return
	var s = slots[i]
	slots[i] = null
	var span := storage_slots().filter(func(k): return k >= BAR) if i < BAR else range(0, BAR)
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

## Stellt etwas aus der Rezeptliste her und legt es in den Rucksack, mit all so oft wie möglich.
## Gibt zurück, wie viele es geworden sind.
func craft(i: int, all := false) -> int:
	if i < 0 or i >= Catalog.RECIPES.size():
		return 0
	var r: Dictionary = Catalog.RECIPES[i]
	var made := 0
	while has_all(r.need):
		var before := slots.duplicate(true)
		var gold_before := gold
		for k in r.need:
			var n: int = r.need[k]
			if k == "bucket_full":
				var salt := mini(n, count("bucket_salt"))
				take("bucket_salt", salt)
				n -= salt
			take(k, n)
		if add(r.out, r.get("n", 1)) > 0 or (r.has("back") and add(r.back, 1) > 0):   # kein Platz
			slots = before
			gold = gold_before
			break
		made += r.get("n", 1)
		if not all:
			break
	return made

## Was für ein Rezept noch fehlt, mit Anzahl
func missing(i: int) -> Dictionary:
	var out := {}
	var need: Dictionary = Catalog.RECIPES[i].need
	for k in need:
		if material_count(k) < need[k]:
			out[k] = need[k] - material_count(k)
	return out

## Beim Schliessen wandert zurück, was am Mauszeiger hängt.
func close() -> void:
	var s = slots[HAND]
	if s != null:
		slots[HAND] = null
		_stow(s[0], s[1])

## Legt ab, was in der Hand hing. Was man nicht loswird, verdrängt notfalls etwas anderes.
func _stow(item: String, n: int) -> void:
	n = add(item, n)
	if n <= 0:
		return
	if stuck(item):
		for i in range(PACK - 1, -1, -1):
			if not stuck(slots[i][0]):
				spill.append(slots[i])
				slots[i] = [item, n]
				return
	spill.append([item, n])

static func stuck(item: String) -> bool:
	return Catalog.ITEMS[item].has("stuck")


func equip_quick(i: int) -> void:
	if not available(i) or i==HAND or slots[i]==null or slots[HAND]!=null or (i==BACKPACK and extra_occupied()):
		return
	var s=slots[i]
	if gear_slot(i) or i == BACKPACK:
		# Unequip to the backpack first, never lose an item when all slots are full.
		for k in (range(BAR,PACK)+range(BAR) if i == BACKPACK else storage_slots()):
			if slots[k]==null:
				slots[k]=s
				slots[i]=null
				return
		return
	for k in range(EQUIP,BACKPACK+1):
		if accepts(k,s[0]) and slots[k]==null:
			slots[k]=[s[0],1]
			use_slot(i)
			return
