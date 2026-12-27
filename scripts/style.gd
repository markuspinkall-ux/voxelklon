class_name Style
## Gemeinsames Aussehen von Menü und Anzeige.

const ACCENT := Color(0.95, 0.68, 0.25)
const INK := Color(0.93, 0.92, 0.88)
const MUTED := Color(0.68, 0.69, 0.68)
const PANEL := Color(0.07, 0.085, 0.1, 0.86)

static func box(c: Color, r := 6, pad := 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(r)
	s.set_content_margin_all(pad)
	return s

static func theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 17
	t.set_color("font_color", "Label", INK)
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 8, 16))
	for e in [["normal", Color(0.17, 0.19, 0.21)], ["hover", Color(0.25, 0.27, 0.29)], ["pressed", Color(0.12, 0.13, 0.15)], ["disabled", Color(0.12, 0.13, 0.14)]]:
		t.set_stylebox(e[0], "Button", box(e[1]))
	var f := box(Color(0, 0, 0, 0))
	f.draw_center = false
	f.border_color = ACCENT
	f.set_border_width_all(2)
	t.set_stylebox("focus", "Button", f)
	t.set_stylebox("focus", "LineEdit", f)
	t.set_stylebox("normal", "LineEdit", box(Color(0.04, 0.05, 0.06)))
	t.set_color("font_color", "Button", INK)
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
	b.pressed.connect(f)
	if primary:
		b.add_theme_stylebox_override("normal", box(ACCENT))
		b.add_theme_stylebox_override("hover", box(ACCENT.lightened(0.15)))
		b.add_theme_stylebox_override("pressed", box(ACCENT.darkened(0.15)))
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(c, Color(0.1, 0.08, 0.04))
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
	g.add_child(label("Lautstärke", 16, MUTED))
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
