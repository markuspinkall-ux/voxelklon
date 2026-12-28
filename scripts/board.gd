class_name Board
extends Control
## Eine Tafel über dem ganzen Bild mit Schild, Knopfzeile, Liste und Blättern. Forum und Verwaltung bauen darauf auf,
## im Startmenü und im Spiel.

signal closed
var game: Game             # null im Startmenü
var box: VBoxContainer     # hier baut jede Seite ihren Inhalt hinein
var note: Label            # Antwort des Forums, unten
var turn := 0              # zählt die Seiten: Antworten auf eine verlassene Seite gelten nicht mehr

func _ready() -> void:
	theme = Style.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if game == null:
		var bg := TextureRect.new()
		bg.texture = load("res://ui/titel.jpg")
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.self_modulate = Color(0.62, 0.6, 0.68)
		add_child(bg)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Style.box(Color(Style.PANEL, 0.96), 10, 22))
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.offset_left = 130
	p.offset_right = -130
	p.offset_top = 62
	p.offset_bottom = -26
	add_child(p)
	var pic := TextureRect.new()
	pic.texture = load("res://ui/schild_%s.png" % sign_name())
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.set_anchors_preset(Control.PRESET_CENTER_TOP)
	pic.offset_left = -180
	pic.offset_right = 180
	pic.offset_top = 4
	pic.offset_bottom = 104
	add_child(pic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var gap := Control.new()
	gap.custom_minimum_size.y = 26
	v.add_child(gap)
	box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(box)
	note = text(v, "", 16, Color(1, 0.7, 0.55))
	note.visible = false
	start()

func sign_name() -> String:
	return ""

func start() -> void:
	pass

## Esc: eine Seite zurück. Am Anfang schließt sich die Tafel
func back() -> void:
	closed.emit()

func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		back()

# --- Bausteine ---------------------------------------------------------------------

func fresh() -> void:
	turn += 1
	note.visible = false
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()

func tell(why: String, c := Color(1, 0.7, 0.55)) -> void:
	note.text = why
	note.visible = why != ""
	note.add_theme_color_override("font_color", c)

## Fragt das Forum. then bekommt die Antwort nur, wenn sie gelungen ist und man noch auf derselben Seite ist
func ask(what: String, data: Dictionary, then: Callable, wait: Button = null) -> void:
	var now := turn
	var title := ""
	if wait:
		title = wait.text
		wait.text = "Einen Moment …"
		wait.disabled = true
	Account.ask(what, data, func(d: Dictionary):
		if turn != now:
			return
		if wait and is_instance_valid(wait):
			wait.text = title
			wait.disabled = false
		tell("" if d.ok else d.fehler)
		if d.ok:
			then.call(d))

func row(v: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)
	return h

func space(h: Control) -> void:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(c)

func text(v: Control, t: String, size := 17, c := Style.INK) -> Label:
	var l := Style.label(t, size, c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(l)
	return l

## Eine Zeile Text, zu lange wird gekürzt
func cell(v: Control, t: String, wide := 0.0, size := 16, c := Style.INK) -> Label:
	var l := Style.label(t, size, c)
	l.custom_minimum_size.x = wide
	if wide > 0.0 or v is VBoxContainer:   # sonst bliebe in einer Zeile kein Platz übrig
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(l)
	return l

func stack(v: Control) -> VBoxContainer:
	var s := VBoxContainer.new()
	s.add_theme_constant_override("separation", 0)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(s)
	return s

func scroll() -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(sc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	return v

func card(v: Control) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Style.box(Color(0.23, 0.155, 0.09, 0.9), 8, 11))
	v.add_child(p)
	return p

func field(v: Control, title: String, most: int) -> LineEdit:
	if title != "":
		v.add_child(Style.label(title, 15, Style.MUTED))
	var e := LineEdit.new()
	e.max_length = most
	v.add_child(e)
	return e

func area(v: Control, title: String, tall: float) -> TextEdit:
	v.add_child(Style.label(title, 15, Style.MUTED))
	var e := TextEdit.new()
	e.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	e.custom_minimum_size.y = tall
	e.add_theme_stylebox_override("normal", Style.box(Color(0.06, 0.04, 0.025)))
	e.add_theme_color_override("font_color", Style.INK)
	v.add_child(e)
	return e

func tick(v: Control, title: String) -> CheckBox:
	var c := CheckBox.new()
	c.text = title
	c.button_pressed = true
	c.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	c.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	c.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	c.add_theme_stylebox_override("hover_pressed", StyleBoxEmpty.new())
	v.add_child(c)
	return c

## Knopf, der erst beim zweiten Klick handelt
func twice(title: String, sure: String, f: Callable) -> Button:
	var b := Style.button(title, Callable())
	b.pressed.connect(func():
		if b.text == sure:
			f.call()
		else:
			b.text = sure)
	return b

## Knopf zum Schließen links, rechts das Blättern
func foot(hint: String, d := {}, go := Callable()) -> void:
	var h := row(box)
	h.add_child(Style.button("Schließen", func(): closed.emit()))
	text(h, hint, 14, Style.MUTED).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if int(d.get("seiten", 1)) > 1:
		var at := int(d.seite)
		var older := Style.button("Zurückblättern", func(): go.call(at - 1))
		older.disabled = at <= 1
		h.add_child(older)
		cell(h, "Seite %d von %d" % [at, int(d.seiten)], 0, 15, Style.MUTED).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var newer := Style.button("Weiterblättern", func(): go.call(at + 1))
		newer.disabled = at >= int(d.seiten)
		h.add_child(newer)

const MONTHS := ["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember"]

## Zeitpunkt in der Zeit dieses Rechners: „heute 13:40“, „gestern 20:05“, „26. Dezember“
static func when(unix: float) -> String:
	if unix <= 0.0:
		return "noch nie"
	var shift := int(Time.get_time_zone_from_system().bias) * 60
	var at := int(unix) + shift
	var days := floori((Time.get_unix_time_from_system() + shift) / 86400.0) - floori(at / 86400.0)
	var t := Time.get_datetime_dict_from_unix_time(at)
	if absi(days) <= 1:
		return "%s %02d:%02d" % [{0: "heute", 1: "gestern", -1: "morgen"}[days], t.hour, t.minute]
	return "%d. %s" % [t.day, MONTHS[t.month - 1]] + ("" if absi(days) < 300 else " %d" % t.year)
