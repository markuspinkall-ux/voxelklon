class_name FlagFace
extends Control
## Zeichnet das Tuch einer Flagge: Stoff, Zeichen, Gemaltes und Name. Dasselbe Bild steht am Mast, auf der Seekarte und beim Gestalten.
## Entwurf: ground, sign und ink sind Nummern in COLORS und SIGNS, named: mit Name, paint: gepacktes Bild, je Bildpunkt 0 oder Farbe + 1.
## Ein leerer Entwurf ist die Flagge, die jedes Bündnis von Anfang an hat.

const SIZE := Vector2(768, 480)
const W := 256
const H := 160
const HEAVY := 16000   # so viel Speicher darf Gemaltes gepackt höchstens brauchen
const COLORS := [Color(0.045, 0.04, 0.045), Color(0.93, 0.89, 0.78), Color(0.42, 0.05, 0.05), Color(0.78, 0.13, 0.08), Color(0.86, 0.42, 0.08), Color(0.89, 0.67, 0.18),
	Color(0.1, 0.27, 0.14), Color(0.13, 0.5, 0.47), Color(0.06, 0.13, 0.3), Color(0.25, 0.47, 0.75), Color(0.29, 0.12, 0.34), Color(0.33, 0.21, 0.12)]
const SIGNS := ["Kein Zeichen", "Totenkopf", "Gekreuzte Säbel", "Anker", "Krake", "Steuerrad", "Sanduhr", "Stern", "Herz"]
static var PLAIN := {"ground": 0, "sign": 1, "ink": 1, "named": true, "paint": PackedByteArray()}

var design := {}
var text := ""
var foe := false
var art: ImageTexture

## Prüft, was ein Mitspieler geschickt hat. Leer: unbrauchbar
static func clean(d: Dictionary) -> Dictionary:
	for k in ["ground", "sign", "ink"]:
		if not d.get(k) is int:
			return {}
	if d.ground < 0 or d.ground >= COLORS.size() or d.ink < 0 or d.ink >= COLORS.size() or d.sign < 0 or d.sign >= SIGNS.size() or not d.get("paint") is PackedByteArray:
		return {}
	if not d.paint.is_empty() and (d.paint.size() > HEAVY or unpack(d.paint).is_empty()):
		return {}
	return {"ground": d.ground, "sign": d.sign, "ink": d.ink, "named": d.get("named") == true, "paint": d.paint}

static func pack(dots: PackedByteArray) -> PackedByteArray:
	return PackedByteArray() if dots.count(0) == dots.size() else dots.compress(FileAccess.COMPRESSION_DEFLATE)

static func unpack(b: PackedByteArray) -> PackedByteArray:
	var dots := b.decompress(W * H, FileAccess.COMPRESSION_DEFLATE)
	if dots.size() != W * H:
		return PackedByteArray()
	for c in dots:
		if c > COLORS.size():
			return PackedByteArray()
	return dots

## Durchsichtige Stellen tragen die Farbe des Stoffs, sonst bekämen gemalte Ränder beim Vergrößern einen dunklen Saum
static func picture(dots: PackedByteArray, ground: Color) -> Image:
	var all := PackedByteArray()
	all.resize(W * H * 4)
	var table := [Color(ground, 0.0)] + COLORS
	for i in dots.size():
		all.encode_u32(i * 4, table[dots[i]].to_abgr32())
	return Image.create_from_data(W, H, false, Image.FORMAT_RGBA8, all)

func _init() -> void:
	size = SIZE
	custom_minimum_size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func show_design(d: Dictionary, name_: String, foe_ := false) -> void:
	design = d if not d.is_empty() else PLAIN
	text = name_
	foe = foe_ and d.is_empty()   # nur die Flagge ohne eigenen Entwurf ist bei Fremden rot
	art = null
	if not design.paint.is_empty():
		var dots := unpack(design.paint)
		if not dots.is_empty():
			art = ImageTexture.create_from_image(picture(dots, _ground()))
	queue_redraw()

func _ground() -> Color:
	return COLORS[2] if foe else COLORS[design.ground]

func _draw() -> void:
	if design.is_empty():
		return
	draw_rect(Rect2(Vector2.ZERO, SIZE), _ground())
	var named: bool = design.named and text != ""
	draw_set_transform(Vector2(384, 176 if named else 240), 0.0, Vector2.ONE * (0.93 if named else 1.3))
	sign_on(self, design.sign, COLORS[design.ink], _ground())
	draw_set_transform(Vector2.ZERO)
	if art:
		draw_texture_rect(art, Rect2(Vector2.ZERO, SIZE), false)
	if named:
		var f := get_theme_default_font()
		var h := 74
		while h > 30 and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, h).x > 720:
			h -= 4
		draw_string(f, Vector2(0, 395 + h * 0.36), text, HORIZONTAL_ALIGNMENT_CENTER, SIZE.x, h, COLORS[design.ink])

## Ein Zeichen rund um den Ursprung, etwa 300 hoch. c: Farbe, dark: was dahinter liegt
static func sign_on(on: CanvasItem, nr: int, c: Color, dark: Color) -> void:
	match nr:
		1: _skull(on, c, dark)
		2:
			for side in [-1.0, 1.0]:
				_saber(on, side, c, dark)
		3: _anchor(on, c)
		4: _kraken(on, c, dark)
		5: _wheel(on, c, dark)
		6: _glass(on, c, dark)
		7:
			var pts := PackedVector2Array()
			for i in 10:
				pts.append(Vector2.from_angle(-PI / 2 + i * PI / 5) * (145.0 if i % 2 == 0 else 60.0) + Vector2(0, 10))
			_fill(on, pts, c)
		8:
			var pts := PackedVector2Array()
			for i in 64:
				var a := i * TAU / 64
				pts.append(Vector2(16.0 * pow(sin(a), 3.0), -(13.0 * cos(a) - 5.0 * cos(2 * a) - 2.0 * cos(3 * a) - cos(4 * a))) * 8.6)
			_fill(on, pts, c)

## Fläche mit weichem Rand
static func _fill(on: CanvasItem, all: PackedVector2Array, c: Color) -> void:
	var pts := PackedVector2Array()
	for p in all:   # doppelte Punkte lassen sich nicht füllen
		if pts.is_empty() or (pts[-1].distance_to(p) > 0.05 and pts[0].distance_to(p) > 0.05):
			pts.append(p)
	on.draw_colored_polygon(pts, c)
	pts.append(pts[0])
	on.draw_polyline(pts, c, 2.0, true)

static func _dot(on: CanvasItem, at: Vector2, r: float, c: Color) -> void:
	on.draw_circle(at, r, c, true, -1.0, true)

## Linie, die von a nach b dünner wird, entlang der Punkte
static func _taper(on: CanvasItem, line: PackedVector2Array, a: float, b: float, c: Color) -> void:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in line.size():
		var way := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized().orthogonal() * lerpf(a, b, float(i) / (line.size() - 1)) / 2.0
		left.append(line[i] + way)
		right.append(line[i] - way)
	for i in line.size() - 1:   # einzeln, damit sich auch eng Gerolltes füllen lässt
		for tri in [[left[i], left[i + 1], right[i + 1]], [left[i], right[i + 1], right[i]]]:
			on.draw_primitive(PackedVector2Array(tri), PackedColorArray([c, c, c]), PackedVector2Array())
	on.draw_polyline(left, c, 1.5, true)
	on.draw_polyline(right, c, 1.5, true)

## Totenkopf mit gekreuzten Knochen
static func _skull(on: CanvasItem, bone: Color, dark: Color) -> void:
	for side in [-1.0, 1.0]:
		var a := Vector2(-190 * side, 2)
		var b := Vector2(190 * side, 112)
		on.draw_line(a, b, bone, 24.0, true)
		for end in [[a, -1.0], [b, 1.0]]:
			for k in [-1.0, 1.0]:
				_dot(on, end[0] + Vector2(12 * side * end[1], 15 * k), 18.0, bone)
	_dot(on, Vector2(0, -48), 118.0, dark)
	_dot(on, Vector2(0, -60), 98.0, bone)
	on.draw_style_box(Style.box(dark, 26), Rect2(-68, 2, 136, 104))
	on.draw_style_box(Style.box(bone, 20), Rect2(-58, 2, 116, 94))
	for x in [-38.0, 38.0]:
		_dot(on, Vector2(x, -46), 29.0, dark)
	on.draw_colored_polygon(PackedVector2Array([Vector2(0, -12), Vector2(15, 18), Vector2(-15, 18)]), dark)
	for x in [-29.0, 0.0, 29.0]:
		on.draw_line(Vector2(x, 48), Vector2(x, 96), dark, 7.0, true)

## Säbel von unten außen nach oben innen, side spiegelt ihn
static func _saber(on: CanvasItem, side: float, c: Color, dark: Color) -> void:
	var at := func(p: Vector2) -> Vector2:
		p = p.rotated(0.84)
		return Vector2(p.x * side, p.y)
	var edge := PackedVector2Array()
	for i in 17:   # Rücken der Klinge bis zur Spitze, die Schneide zurück
		var k := i / 16.0
		edge.append(Vector2(-16 - 34 * k * k, 92 - 270 * k))
	for i in 17:
		var k := 1.0 - i / 16.0
		edge.append(Vector2(14 - 64 * k * k + 26 * sin(k * PI), 92 - 270 * k))
	for wide in [9.0, 0.0]:   # dunkler Saum, wo sich die Klingen kreuzen
		var pts := PackedVector2Array()
		for p in edge:
			pts.append(at.call(p))
		if wide > 0.0:
			pts.append(pts[0])
			on.draw_polyline(pts, dark, wide * 2.0, true)
		else:
			_fill(on, pts, c)
	on.draw_line(at.call(Vector2(-42, 96)), at.call(Vector2(40, 96)), c, 15.0, true)
	on.draw_line(at.call(Vector2(-1, 96)), at.call(Vector2(-1, 158)), c, 20.0, true)
	var guard := PackedVector2Array()
	for i in 13:
		guard.append(at.call(Vector2(38, 98).lerp(Vector2(2, 156), i / 12.0) + Vector2(24, 10) * sin(i / 12.0 * PI)))
	on.draw_polyline(guard, c, 9.0, true)
	_dot(on, at.call(Vector2(-1, 162)), 14.0, c)

static func _anchor(on: CanvasItem, c: Color) -> void:
	on.draw_arc(Vector2(0, -122), 24, 0, TAU, 40, c, 13.0, true)
	on.draw_line(Vector2(0, -98), Vector2(0, 132), c, 24.0, true)
	on.draw_line(Vector2(-68, -66), Vector2(68, -66), c, 20.0, true)
	for x in [-68.0, 68.0]:
		_dot(on, Vector2(x, -66), 14.0, c)
	for side in [-1.0, 1.0]:
		var bow := PackedVector2Array()
		for i in 21:
			var a := lerpf(PI / 2, 0.12, i / 20.0)
			bow.append(Vector2(cos(a) * 120 * side, 20 + sin(a) * 116))
		_taper(on, bow, 32, 16, c)
		_fill(on, PackedVector2Array([Vector2(122 * side, -28), Vector2(158 * side, 44), Vector2(84 * side, 40)]), c)

static func _kraken(on: CanvasItem, c: Color, dark: Color) -> void:
	for side in [-1.0, 1.0]:
		for e in [[24.0, 160.0, -36.0, 1.5], [40.0, 122.0, 52.0, 1.35], [22.0, 66.0, 112.0, 1.2]]:   # Ansatz, Bogen nach außen und unten, Einrollen
			var arm := PackedVector2Array()
			var from := Vector2(e[0] * 0.8, 24)
			var out := Vector2(e[1], e[2])
			for i in 11:
				var k := i / 10.0
				arm.append(from.lerp(out, k) + Vector2(0, 62 * sin(k * PI)))
			var way := (arm[10] - arm[9]).angle()
			var tip := arm[10]
			for i in 16:   # die Spitze rollt sich ein
				way -= e[3] * 0.2 + i * 0.016
				tip += Vector2.from_angle(way) * (11.0 - i * 0.42)
				arm.append(tip)
			for i in arm.size():
				arm[i].x *= side
			_taper(on, arm, 34, 5, c)
	var head := PackedVector2Array()
	for i in 48:
		var a := i * TAU / 48
		head.append(Vector2(sin(a) * (66 + 14 * cos(a)), -62 - cos(a) * 92))
	_fill(on, head, c)
	on.draw_style_box(Style.box(c, 30), Rect2(-54, -20, 108, 72))
	for x in [-27.0, 27.0]:
		_dot(on, Vector2(x, -8), 15.0, dark)
		_dot(on, Vector2(x * 0.86, -12), 5.0, c)

static func _wheel(on: CanvasItem, c: Color, dark: Color) -> void:
	for i in 8:
		var d := Vector2.from_angle(i * TAU / 8 + PI / 8)
		on.draw_line(d * 20, d * 138, c, 13.0, true)
		on.draw_line(d * 112, d * 146, c, 20.0, true)
		_dot(on, d * 146, 12.0, c)
	on.draw_arc(Vector2.ZERO, 92, 0, TAU, 96, c, 24.0, true)
	on.draw_arc(Vector2.ZERO, 92, 0, TAU, 96, dark, 4.0, true)
	_dot(on, Vector2.ZERO, 34.0, c)
	_dot(on, Vector2.ZERO, 12.0, dark)

static func _glass(on: CanvasItem, c: Color, dark: Color) -> void:
	for y in [-136.0, 136.0]:
		on.draw_style_box(Style.box(c, 8), Rect2(-86, y - 14, 172, 28))
	for x in [-70.0, 70.0]:
		on.draw_line(Vector2(x, -130), Vector2(x, 130), c, 10.0, true)
	var side := func(k: float) -> float: return 8.0 + 46.0 * pow(absf(k), 0.62)   # halbe Breite des Glases, k von -1 bis 1
	var shape := PackedVector2Array()
	for i in 33:
		shape.append(Vector2(side.call(i / 16.0 - 1.0), (i / 16.0 - 1.0) * 116))
	for i in range(32, -1, -1):
		shape.append(Vector2(-side.call(i / 16.0 - 1.0), (i / 16.0 - 1.0) * 116))
	_fill(on, shape, c)
	for e in [[-0.93, -0.5], [0.12, 0.5]]:   # leer: oben über dem Sand, unten rund um den Strahl
		var gap := PackedVector2Array()
		for i in 13:
			var k := lerpf(e[0], e[1], i / 12.0)
			gap.append(Vector2(side.call(k) - 8.0, k * 116))
		for i in range(12, -1, -1):
			var k := lerpf(e[0], e[1], i / 12.0)
			gap.append(Vector2(-side.call(k) + 8.0, k * 116))
		_fill(on, gap, dark)
	on.draw_line(Vector2(0, 0), Vector2(0, 62), c, 6.0, true)
