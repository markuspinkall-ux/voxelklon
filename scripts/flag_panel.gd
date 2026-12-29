class_name FlagPanel
extends PanelContainer
## Flagge gestalten: Stoff, Zeichen und Name wählen und mit dem Pinsel darauf malen. Erst das Hissen kostet eine Tinte.

const BACK := 20   # so oft geht „Rückgängig“

var game: Game
var hud: Hud
var face: FlagFace
var brush: Control            # Kreis unter dem Mauszeiger
var hoist: Button
var move: Button
var note: Label
var undo: Button
var rows := {}                # "ground", "ink", "paint" → Knöpfe der Farbreihe
var signs: Array[Button] = []
var named: CheckBox
var title: LineEdit            # Name des Bündnisses, gilt überall und kostet nichts
var rename: Button
var title_was := ""
var design := {}
var dots := PackedByteArray()
var tex: ImageTexture
var past: Array[PackedByteArray] = []
var color := 1                # Pinsel: Nummer in COLORS, -1 ist der Radierer
var wide := 7.0
var last := Vector2.INF
var painting := false
var stale := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	v.add_child(Style.label("Flagge gestalten", 26, Style.GLOW))
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 22)
	v.add_child(cols)
	var frame := Control.new()   # das Tuch in vier Fünfteln seiner Größe
	frame.custom_minimum_size = FlagFace.SIZE * 0.8
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	frame.clip_contents = true
	frame.mouse_default_cursor_shape = Control.CURSOR_CROSS
	frame.gui_input.connect(_paint)
	frame.mouse_exited.connect(func(): brush.visible = false)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	cols.add_child(left)
	left.add_child(frame)
	face = FlagFace.new()
	face.scale = Vector2.ONE * 0.8
	frame.add_child(face)
	brush = Control.new()
	brush.mouse_filter = Control.MOUSE_FILTER_IGNORE
	brush.visible = false
	brush.draw.connect(func():
		var r := wide * 3.0 * 0.8
		brush.draw_arc(Vector2.ZERO, r + 1.0, 0, TAU, 40, Color(0, 0, 0, 0.8), 1.5, true)
		brush.draw_arc(Vector2.ZERO, r, 0, TAU, 40, Color.WHITE, 1.5, true))
	frame.add_child(brush)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 10)
	cols.add_child(side)
	side.add_child(Style.label("Stoff", 17, Style.GLOW))
	side.add_child(_colors("ground"))
	side.add_child(Style.label("Zeichen", 17, Style.GLOW))
	var g := GridContainer.new()
	g.columns = 5
	g.add_theme_constant_override("h_separation", 5)
	g.add_theme_constant_override("v_separation", 5)
	for i in FlagFace.SIGNS.size():
		var b := _tile(Vector2(58, 56), FlagFace.SIGNS[i], func(): _choose("sign", i))
		b.draw.connect(func():
			b.draw_set_transform(b.size / 2, 0.0, Vector2.ONE * 0.125)
			if i == 0:
				b.draw_line(Vector2(-70, 70), Vector2(70, -70), Style.MUTED, 14.0, true)
			else:
				FlagFace.sign_on(b, i, Style.INK, Color(0.12, 0.08, 0.05)))
		signs.append(b)
		g.add_child(b)
	side.add_child(g)
	side.add_child(_colors("ink"))
	named = CheckBox.new()
	named.text = "Name des Bündnisses zeigen"
	named.focus_mode = Control.FOCUS_NONE
	named.toggled.connect(func(on): _choose("named", on))
	side.add_child(named)
	title = LineEdit.new()
	title.placeholder_text = "Name des Bündnisses"
	title.max_length = 24
	title.text_changed.connect(func(_t): _show())
	title.text_submitted.connect(func(_t): _rename())
	side.add_child(title)
	rename = Style.button("Bündnis umbenennen", _rename)
	rename.add_theme_stylebox_override("disabled", Style.box(Color(0.15, 0.12, 0.09), 9))
	side.add_child(rename)
	left.add_child(Style.label("Pinsel: mit der Maus auf die Flagge malen", 17, Style.GLOW))
	left.add_child(_colors("paint", 13))
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 10)
	tools.add_child(Style.label("Dicke", 16, Style.MUTED))
	var s := Style.slider(2.0, 26.0, 1.0, wide, func(x): wide = x; brush.queue_redraw())
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tools.add_child(s)
	undo = Style.button("Rückgängig", _undo)
	tools.add_child(undo)
	tools.add_child(Style.button("Gemaltes löschen", _wipe))
	left.add_child(tools)
	note = Style.label("", 16, Style.MUTED)
	v.add_child(note)
	var end := HBoxContainer.new()
	end.add_theme_constant_override("separation", 10)
	v.add_child(end)
	hoist = Style.button("Flagge hissen (1 Tinte)", _save, true)
	var off := Style.box(Color(0.15, 0.12, 0.09), 9)
	hoist.add_theme_stylebox_override("disabled", off)
	hoist.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	end.add_child(hoist)
	move = Style.button("Flagge versetzen", func():
		hud.show_flag(false)
		game.players[game.me].lift_flag(true))
	move.add_theme_stylebox_override("disabled", off)
	end.add_child(move)
	var back := Style.button("Zurück", func(): hud.show_flag(false))
	back.custom_minimum_size.x = 160
	end.add_child(back)
	visible = false

func _tile(size_: Vector2, hint: String, f: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = size_
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = hint
	b.pressed.connect(f)
	return b

## Reihe mit allen Farben, beim Pinsel steht der Radierer am Ende
func _colors(key: String, columns := 6) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("h_separation", 5)
	g.add_theme_constant_override("v_separation", 5)
	rows[key] = []
	for i in FlagFace.COLORS.size() + int(key == "paint"):
		var rub := i == FlagFace.COLORS.size()
		var b := _tile(Vector2(40, 32), "Radierer" if rub else "", func(): _choose(key, -1 if rub else i))
		b.set_meta("nr", -1 if rub else i)
		if rub:
			b.draw.connect(func():
				b.draw_line(Vector2(11, 7), Vector2(27, 23), Color(1, 0.45, 0.35), 3.0, true)
				b.draw_line(Vector2(27, 7), Vector2(11, 23), Color(1, 0.45, 0.35), 3.0, true))
		rows[key].append(b)
		g.add_child(b)
	return g

func open() -> void:
	visible = true
	var c: Dictionary = game.crew_list().get(game.crew_of(game.me), {})
	design = (c.get("flag", {}) if not c.get("flag", {}).is_empty() else FlagFace.PLAIN).duplicate()
	dots = FlagFace.unpack(design.paint) if not design.paint.is_empty() else PackedByteArray()
	if dots.is_empty():
		dots.resize(FlagFace.W * FlagFace.H)
	past.clear()
	painting = false
	title_was = c.get("name", "")
	title.text = title_was
	_show()

func _choose(key: String, v) -> void:
	if key == "paint":
		color = v
	elif design.get(key) != v:
		design[key] = v
	_show()

## Zeigt den Entwurf und hebt hervor, was gewählt ist
func _show() -> void:
	var was: PackedByteArray = design.paint
	design.paint = PackedByteArray()   # das Gemalte liegt als Bild darüber und wächst mit jedem Strich
	face.show_design(design, title.text.strip_edges() if title.text.strip_edges() != "" else title_was)
	design.paint = was
	tex = ImageTexture.create_from_image(FlagFace.picture(dots, FlagFace.COLORS[design.ground]))
	face.art = tex
	named.set_pressed_no_signal(design.named)
	for key in rows:
		var on: int = color if key == "paint" else design[key]
		for b: Button in rows[key]:
			var nr: int = b.get_meta("nr")
			for state in ["normal", "hover", "pressed"]:
				var s := Style.box(FlagFace.COLORS[nr] if nr >= 0 else Color(0.12, 0.08, 0.05), 5, 2)
				s.set_border_width_all(3 if nr == on else 1)
				s.border_color = Style.GLOW if nr == on else (Style.INK if state == "hover" else Color(0.5, 0.36, 0.2))
				b.add_theme_stylebox_override(state, s)
	for i in signs.size():
		for state in ["normal", "hover", "pressed"]:
			var s := Style.box(Color(0.12, 0.08, 0.05), 5, 2)
			s.set_border_width_all(3 if i == design.sign else 1)
			s.border_color = Style.GLOW if i == design.sign else (Style.INK if state == "hover" else Color(0.5, 0.36, 0.2))
			signs[i].add_theme_stylebox_override(state, s)

func _process(_dt: float) -> void:
	if not visible:
		return
	if stale:   # höchstens einmal je Bild
		stale = false
		tex.update(FlagFace.picture(dots, FlagFace.COLORS[design.ground]))
		face.queue_redraw()
	var rich := game.bag.count("ink") > 0
	var now: String = game.crew_list().get(game.crew_of(game.me), {}).get("name", "")
	if now != title_was:   # umbenannt, von hier oder von jemand anderem
		if title.text.strip_edges() == title_was:
			title.text = now
			_show()
		title_was = now
	var free := not game.name_taken(title.text.strip_edges(), game.crew_of(game.me))
	rename.disabled = not _retitled() or not free
	hoist.disabled = not rich or not free
	move.disabled = game.my_flag() == null or game.aboard(game.me) or game.boat_of(game.me) != null
	undo.disabled = past.is_empty()
	note.text = "So heißt schon ein anderes Bündnis. Such dir einen anderen Namen aus." if not free else "Der neue Name gilt überall und kostet nichts. Er wird mit „Bündnis umbenennen“ oder beim Hissen übernommen." if _retitled() \
		else "Alle auf dem Server sehen eure Flagge, auf eurer Insel und auf der Seekarte." if rich and Net.online \
		else "Sie weht auf deiner Insel und auf der Seekarte." if rich else "Zum Hissen fehlt dir Tinte. Ein Krake im tiefen Wasser gibt welche. Ausprobieren kannst du schon."

func _paint(e: InputEvent) -> void:
	if e is InputEventMouse:
		brush.visible = true
		brush.position = e.position
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		painting = e.pressed
		if painting:
			past.append(dots.duplicate())
			if past.size() > BACK:
				past.pop_front()
			last = Vector2.INF
	if e is InputEventMouse and painting:
		if not e.button_mask & MOUSE_BUTTON_MASK_LEFT:   # außerhalb losgelassen
			painting = false
			return
		var at: Vector2 = e.position / (FlagFace.SIZE * 0.8) * Vector2(FlagFace.W, FlagFace.H)
		stroke(at if last == Vector2.INF else last, at)
		last = at

## Strich mit rundem Pinsel
func stroke(a: Vector2, b: Vector2) -> void:
	var c := color + 1
	var lo := a.min(b) - Vector2.ONE * wide
	var hi := a.max(b) + Vector2.ONE * wide
	for y in range(maxi(0, floori(lo.y)), mini(FlagFace.H, ceili(hi.y) + 1)):
		for x in range(maxi(0, floori(lo.x)), mini(FlagFace.W, ceili(hi.x) + 1)):
			var p := Vector2(x + 0.5, y + 0.5)
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) <= wide:
				dots[y * FlagFace.W + x] = c
	stale = true

func _undo() -> void:
	if not past.is_empty():
		dots = past.pop_back()
		stale = true

func _wipe() -> void:
	if dots.count(0) < dots.size():
		past.append(dots.duplicate())
		dots.fill(0)
		stale = true

func _retitled() -> bool:
	return not title.text.strip_edges() in ["", title_was]

func _rename() -> void:
	if not rename.disabled:
		game.srv_rename.rpc_id(1, title.text)
		title.release_focus()

func _save() -> void:
	var out := design.duplicate()
	out.paint = FlagFace.pack(dots)
	if out.paint.size() > FlagFace.HEAVY:
		note.text = "Das ist zu fein gemalt. Nimm einen dickeren Pinsel."
		return
	if _retitled():
		game.srv_rename.rpc_id(1, title.text)
	if out == game.crew_list().get(game.crew_of(game.me), {}).get("flag", {}):
		hud.show_flag(false)
		return
	game.srv_flag.rpc_id(1, out)
	hud.show_flag(false)
