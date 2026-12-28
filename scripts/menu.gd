class_name Menu
extends CanvasLayer

var main: Node
var notice := ""
var status: Label
var name_edit: LineEdit
var addr: LineEdit
var pass_edit: LineEdit
var pass_box: VBoxContainer
var skull: Node3D
var skull_light: OmniLight3D
var play: Button
var load_new: Button
var up_box: PanelContainer
var up_text: Label
var up_bar: ProgressBar
var up_btn: Button
var foot: Label
const DOWNLOAD := "https://github.com/markuspinkall-ux/voxelklon/releases/tag/v"

func _ready() -> void:
	var root := Control.new()
	root.theme = Style.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var bg := TextureRect.new()
	bg.texture = load("res://ui/titel.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.self_modulate = Color(0.62, 0.6, 0.68)   # abgedunkelt, damit Totenkopf und Logo leuchten
	root.add_child(bg)
	root.add_child(_skull())
	var logo := TextureRect.new()
	logo.texture = load("res://ui/logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.set_anchors_preset(Control.PRESET_FULL_RECT)
	logo.offset_left = 440 + 90
	logo.offset_right = -90
	logo.offset_top = 285
	logo.offset_bottom = -8
	root.add_child(logo)
	var side := PanelContainer.new()
	side.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	side.custom_minimum_size.x = 440
	side.add_theme_stylebox_override("panel", Style.box(Style.PANEL, 0, 32))
	root.add_child(side)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 9)
	sc.add_child(v)
	var sub := Style.label("Gestrandet. Baut ein Schiff und verschwindet.", 19, Style.ACCENT)
	v.add_child(sub)
	if notice != "":
		var why := Style.label(notice, 16, Color(1, 0.6, 0.45))
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(why)
	_update_box(v)
	name_edit = _field(v, "Dein Name", Cfg.player_name, 16)
	pass_box = VBoxContainer.new()
	v.add_child(pass_box)
	pass_edit = _field(pass_box, "Passwort des Servers", Cfg.server_password, 60)
	pass_edit.secret = true
	status = Style.label("", 16)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y = 46
	v.add_child(status)
	play = _btn(v, "Mitspielen", _play, true)
	load_new = _btn(v, "Neue Version laden", func(): OS.shell_open(DOWNLOAD + str(Net.info.get("version", ""))), true)
	v.add_child(HSeparator.new())
	var old := Game.saved()
	if old.is_empty():
		_btn(v, "Allein spielen", func(): _save(); _own(); main.play_solo())
	else:
		_btn(v, "Allein weiterspielen (Tag %d)" % (int(old.clock / Catalog.DAY) + 1), func(): _save(); _own(); main.play_solo())
		var again := _btn(v, "Neue Insel", Callable())
		again.pressed.connect(func():
			if again.has_meta("sure"):
				_save()
				_own()
				main.play_solo(true)
			else:
				again.set_meta("sure", true)
				again.text = "Alte Insel wirklich verwerfen?")
	var more := FoldableContainer.new()
	more.title = "Einstellungen"
	more.folded = true
	var box := VBoxContainer.new()
	box.add_child(Style.settings())
	addr = _field(box, "Anderer Server (leer: der eingebaute)", Cfg.server, 100)
	var other := func(): _save(); Net.seek()
	addr.text_submitted.connect(func(_t): other.call())
	addr.focus_exited.connect(func():
		if addr.text.strip_edges() != Cfg.server:
			other.call())
	_btn(box, "Selbst hosten", func(): _save(); _own(); main.play_host(Net.PORT))
	if Startmenu.possible():
		var entry := CheckButton.new()
		entry.text = "Im Startmenü anzeigen"
		entry.button_pressed = Cfg.menu_entry
		entry.toggled.connect(func(on): Cfg.menu_entry = on; Cfg.save(); Startmenu.update())
		box.add_child(entry)
	more.add_child(box)
	v.add_child(more)
	var cred := FoldableContainer.new()
	cred.title = "Modelle und Lizenzen"
	cred.folded = true
	var cl := Style.label(FileAccess.get_file_as_string("res://ui/lizenzen.txt"), 13, Style.MUTED)
	cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cred.add_child(cl)
	v.add_child(cred)
	_btn(v, "Beenden", func(): get_tree().quit())
	foot = Style.label("", 13, Style.MUTED)
	v.add_child(foot)

func _field(v: Control, title: String, value: String, n: int) -> LineEdit:
	v.add_child(Style.label(title, 14, Style.MUTED))
	var e := LineEdit.new()
	e.text = value
	e.max_length = n
	v.add_child(e)
	return e

## Hinweis auf eine neue Version, nur sichtbar, wenn es eine gibt
func _update_box(v: Control) -> void:
	up_box = PanelContainer.new()
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", 8)
	up_box.add_child(b)
	up_text = Style.label("", 17, Style.GLOW)
	up_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_child(up_text)
	up_bar = ProgressBar.new()
	up_bar.max_value = 1.0
	up_bar.custom_minimum_size.y = 22
	b.add_child(up_bar)
	up_btn = _btn(b, "", _update, true)
	v.add_child(up_box)

func _update() -> void:
	if main.updater.state == Updater.READY:
		_save()
		main.updater.restart()
	else:
		Net.wanted = false   # nicht mitten im Laden ins Spiel springen
		main.updater.start()

func _show_update() -> void:
	var u: Updater = main.updater
	up_box.visible = u.state != Updater.NONE
	up_bar.visible = u.state == Updater.LOADING
	up_btn.visible = u.state != Updater.LOADING
	foot.text = "Version %s%s" % [Net.version, ", die neueste" if u.current else ""]
	match u.state:
		Updater.FOUND:
			up_text.text = "Update %s ist da, du hast %s.%s" % [u.version, Net.version, "\n" + u.error if u.error != "" else ""]
			up_btn.text = "Jetzt aktualisieren" if u.error == "" else "Noch einmal versuchen"
		Updater.LOADING:
			up_bar.value = u.progress()
			up_text.text = "Update %s wird %s …" % [u.version, "geladen" if up_bar.value < 1.0 else "eingesetzt"]
		Updater.READY:
			up_text.text = "Update %s ist fertig." % u.version
			up_btn.text = "Spiel neu starten"

func _btn(v: Control, text: String, f: Callable, primary := false) -> Button:
	var b := Style.button(text, f, primary)
	v.add_child(b)
	return b

## Grosser Totenkopf als 3D-Modell hinter dem Logo
func _skull() -> Control:
	var box := SubViewportContainer.new()
	box.stretch = true
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 440
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var view := SubViewport.new()
	view.transparent_bg = true
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	box.add_child(view)
	var cam := Camera3D.new()
	cam.position = Vector3(0, -0.24, 2.95)
	cam.fov = 40
	view.add_child(cam)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(0.55, 0.55, 0.75)
	we.environment.ambient_light_energy = 0.55
	view.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1, 0.86, 0.72)
	sun.light_energy = 1.1
	sun.rotation_degrees = Vector3(-28, -55, 0)
	view.add_child(sun)
	skull_light = OmniLight3D.new()   # flackert wie eine Fackel von unten
	skull_light.light_color = Color(1, 0.6, 0.25)
	skull_light.position = Vector3(1.2, -1.1, 1.3)
	skull_light.omni_range = 5
	view.add_child(skull_light)
	skull = Node3D.new()
	var m := Catalog.scene("skull_big")
	m.position.y = -1.0
	skull.add_child(m)
	view.add_child(skull)
	return box

func _process(_dt: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	skull.rotation = Vector3(sin(t * 0.43) * 0.06, sin(t * 0.31) * 0.28, sin(t * 0.5) * 0.03)
	skull_light.light_energy = 1.5 + sin(t * 9.0) * 0.2 + sin(t * 23.0) * 0.15
	var i := Net.info
	var ready := Net.link == Net.ON and not i.is_empty()
	var old := ready and not Net.fits()
	var c := Style.MUTED
	if Net.server_address() == "":
		status.text = "Es ist kein Server eingetragen."
	elif old:
		c = Color(1, 0.75, 0.4)
		status.text = "Der Server hat Version %s, du hast %s. Beide müssen gleich sein." % [str(i.version).left(20), Net.version]
	elif ready:
		c = Style.GLOW
		status.text = "Mit dem Server verbunden. "
		if i.count == 0:
			status.text += "Gerade spielt niemand."
		else:
			status.text += "%d von %d spielen%s\n%s" % [i.count, i.max, ": " + ", ".join(i.names) if i.names else "",
				"Tag %d, Schiff %d von %d Teilen" % [i.get("day", 1), i.get("stage", 0), Catalog.SHIP.size()]]
	elif Net.tries < 2:
		status.text = "Verbinde mit dem Server …"
	else:
		c = Color(1, 0.75, 0.4)
		status.text = "Der Server ist gerade nicht erreichbar. "
		status.text += "Neuer Versuch läuft …" if Net.link == Net.SEARCH else "Neuer Versuch in %d s." % ceili(Net.link_t)
	if Net.wanted and not ready:
		status.text += "\nDu kommst automatisch ins Spiel, sobald er antwortet."
	status.add_theme_color_override("font_color", c)
	play.text = "Nicht mehr warten" if Net.wanted and not ready else "Mitspielen"
	_show_update()
	play.visible = not old and not main.updater.state in [Updater.LOADING, Updater.READY]
	load_new.visible = old and main.updater.state == Updater.NONE
	pass_box.visible = i.get("locked", false)

func _play() -> void:
	_save()
	if Net.wanted:
		Net.wanted = false
	else:
		Net.enter()

func _save() -> void:
	Cfg.player_name = name_edit.text.strip_edges() if name_edit.text.strip_edges() != "" else "Spieler"
	Cfg.server = addr.text.strip_edges()
	Cfg.server_password = pass_edit.text
	Cfg.save()

func _own() -> void:
	Net.password = ""
