class_name Style
## Gemeinsames Aussehen von Menü und Anzeige.

## Farben aus dem Logo: dunkles Holz, goldene Schrift, türkises Meer
const ACCENT := Color(0.36, 0.78, 0.8)
const GLOW := Color(0.96, 0.75, 0.32)
const INK := Color(0.96, 0.92, 0.82)
const MUTED := Color(0.76, 0.69, 0.58)
const SEA := Color(0.02, 0.07, 0.1, 0.72)   # Flächen im Startbildschirm
const PANEL := Color(0.1, 0.066, 0.04, 0.9)
const WOOD := Color(0.23, 0.155, 0.09)
const WOOD_HOVER := Color(0.32, 0.22, 0.12)
const WOOD_EDGE := Color(0.5, 0.36, 0.2)

static func box(c: Color, r := 6, pad := 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(r)
	s.set_content_margin_all(pad)
	return s

static func edged(c: Color, edge: Color) -> StyleBoxFlat:
	var s := box(c, 9)
	s.border_color = edge
	s.set_border_width_all(1)
	s.border_width_left = 4
	return s

static func theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 17
	t.set_color("font_color", "Label", INK)
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 8, 16))
	for e in [["normal", WOOD], ["hover", WOOD_HOVER], ["pressed", Color(0.16, 0.11, 0.07)], ["disabled", Color(0.15, 0.12, 0.09)]]:
		t.set_stylebox(e[0], "Button", edged(e[1], ACCENT if e[0] == "hover" else WOOD_EDGE))
	var f := box(Color(0, 0, 0, 0))
	f.draw_center = false
	f.border_color = ACCENT
	f.set_border_width_all(2)
	t.set_stylebox("focus", "Button", f)
	t.set_stylebox("focus", "LineEdit", f)
	t.set_stylebox("normal", "LineEdit", box(Color(0.06, 0.04, 0.025)))
	t.set_color("font_color", "Button", INK)
	return t

## Das Forum und die braunen Unterseiten verwenden denselben Hintergrund.
static func forum_panel(pad := 22) -> StyleBoxFlat:
	return box(Color(PANEL, .96), 10, pad)

static func forum_theme() -> Theme:
	var t := theme()
	t.set_stylebox("panel", "PanelContainer", forum_panel(16))
	for control in ["Button", "OptionButton", "CheckButton"]:
		for state in ["normal", "hover", "pressed", "disabled"]:
			var skin := t.get_stylebox(state, "Button").duplicate() as StyleBoxFlat
			if state == "hover":
				skin.border_color = GLOW
			t.set_stylebox(state, control, skin)
		var focus := t.get_stylebox("focus", "Button").duplicate() as StyleBoxFlat
		focus.border_color = GLOW
		t.set_stylebox("focus", control, focus)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			t.set_color(state, control, INK)
	var input_focus := t.get_stylebox("focus", "LineEdit").duplicate() as StyleBoxFlat
	input_focus.border_color = GLOW
	t.set_stylebox("focus", "LineEdit", input_focus)
	var track := box(Color(.06, .04, .025), 6, 4)
	track.set_content_margin(SIDE_TOP, 3)
	track.set_content_margin(SIDE_BOTTOM, 3)
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", box(WOOD_EDGE, 6, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(GLOW, 6, 3))
	t.set_stylebox("panel", "PopupMenu", forum_panel(8))
	t.set_stylebox("hover", "PopupMenu", box(WOOD_HOVER, 4, 5))
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", INK)
	return t

## Startbildschirm: kein Holzton hinter den Schildern, Schrift mit Rand direkt auf dem Bild
static func menu_theme() -> Theme:
	var t := theme()
	t.set_stylebox("panel", "PanelContainer", box(SEA, 10, 16))
	for e in [["normal", 0.72], ["hover", 0.9], ["pressed", 0.95]]:
		var s := edged(Color(SEA, e[1]), ACCENT if e[0] == "hover" else Color(ACCENT, 0.45))
		s.border_width_left = 1
		t.set_stylebox(e[0], "Button", s)
	var line := box(SEA, 8)
	line.border_color = Color(ACCENT, 0.45)
	line.set_border_width_all(1)
	t.set_stylebox("normal", "LineEdit", line)
	t.set_constant("outline_size", "Label", 6)
	t.set_color("font_outline_color", "Label", Color(0.01, 0.04, 0.06, 0.85))
	return t

static func label(text: String, size := 17, color := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

static func button(text: String, f: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 44
	if f.is_valid():
		b.pressed.connect(f)
	if primary:
		b.add_theme_stylebox_override("normal", box(GLOW, 9))
		b.add_theme_stylebox_override("hover", box(GLOW.lightened(0.15), 9))
		b.add_theme_stylebox_override("pressed", box(GLOW.darkened(0.15), 9))
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(c, Color(0.15, 0.08, 0.02))
	return b

static func slider(from: float, to: float, step: float, value: float, f: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = from
	s.max_value = to
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(200, 28)
	s.value_changed.connect(f)
	return s

## Einstellungen, im Menü und in der Pause gleich
static func settings() -> Control:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 18)
	g.add_child(label("Maus", 16, MUTED))
	g.add_child(slider(0.2, 3.0, 0.05, Cfg.sensitivity, func(v): Cfg.sensitivity = v; Cfg.save()))
	g.add_child(label("Musik im Menü", 16, MUTED))
	g.add_child(slider(0, 1, 0.05, Cfg.music, func(v): Cfg.music = v; Cfg.apply(); Cfg.save()))
	g.add_child(label("Musik im Spiel", 16, MUTED))
	g.add_child(slider(0, 1, 0.05, Cfg.game_music, func(v): Cfg.game_music = v; Cfg.apply(); Cfg.save()))
	g.add_child(label("Geräusche und Meer", 16, MUTED))
	g.add_child(slider(0, 1, 0.05, Cfg.volume, func(v): Cfg.volume = v; Cfg.apply(); Cfg.save()))
	g.add_child(label("Sichtfeld", 16, MUTED))
	g.add_child(slider(65, 100, 1, Cfg.fov, func(v): Cfg.fov = v; Cfg.save()))
	g.add_child(label("Grafik", 16, MUTED))
	var o := OptionButton.new()
	for n in ["Niedrig", "Mittel", "Hoch"]:
		o.add_item(n)
	o.selected = Cfg.quality
	o.item_selected.connect(func(i): Cfg.quality = i; Cfg.apply(); Cfg.save())
	g.add_child(o)
	g.add_child(label("Vollbild", 16, MUTED))
	var c := CheckButton.new()
	c.button_pressed = Cfg.fullscreen
	c.toggled.connect(func(v): Cfg.fullscreen = v; Cfg.apply(); Cfg.save())
	g.add_child(c)
	return g
